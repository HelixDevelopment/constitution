#!/usr/bin/env bash
# ds6_probes.sh <mode> [args] - probes of the kernel-module-autoload class (review ds_s5 F5-1/F5-2, structural round ds_s6).
# THIS FILE MUST ONLY RUN INSIDE fixture_contain.sh run (the test copies it to <root>/scripts/gates). Guard: HELIX_FIXTURE_CONTAINED=1, pid 1 is
# bwrap, and the helper's own probe passes; otherwise nothing is run (exit 97). No mode signals a process, no mode writes outside the sandbox's
# scratch dir, no mode prints a secret. EVERY call every mode makes is KERNEL-SAFE (review ds_s6 F6-1): it cannot reach request_module() even when the
# seccomp filter is absent or mutated, because the kernel rejects it first (family >= 64, a socket type >= 11, a line discipline >= 30, an
# fs-verity version other than 1, an AF_UNIX family that never loads modules, an ioctl on /dev/null). A call that could make the host's modprobe
# run is NOT made by this file at all (no AF_VSOCK / AF_PACKET / AF_ALG / AF_INET protocol 253 / TCP_AO_ADD_KEY / ldisc 29): those are asserted
# only against the compiled program by tests/fixtures/bpf_model_check.py. Earlier text claimed that naming a module that does not exist made it
# safe; that was wrong, because modprobe still RUNS (with root rights, on the host) when the lookup is attempted.
# Adopted from the reviewer's zz_review5_probe.sh (modes sockets, tcpao, tcpao_ctl, ldisc, sp_*, fds) and extended with sockopt, ioctl, binfmt,
# fscrypt_verity and allbytes. The host-side watcher (inotify IN_OPEN on /lib/modules/<release>) brackets each call with T_BEFORE / T_AFTER.
set -u
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ] || [ "$(cat /proc/1/comm 2>/dev/null)" != bwrap ]; then
    echo "ds6_probes: refused: not inside the fixture sandbox; nothing was run" >&2; exit 97
fi
here="$(dirname -- "${BASH_SOURCE[0]}")"
bash "$here/../lib/fixture_contain.sh" probe; prc=$?
echo "PROBE_RC=$prc"
[ "$prc" = 0 ] || { echo "ds6_probes: refused: the sandbox probe failed (rc $prc); no probe body was run" >&2; exit 97; }
m="${1:-}"; shift || true
if [ "$m" = allbytes ]; then   # every byte 0..255 once, each between two markers: the output sanitiser must turn all but tab, newline and 0x20-0x7e into '?'
    printf 'ALLBYTES_BEGIN\n'
    for i in $(seq 0 255); do printf "$(printf '\\%03o' "$i")"; done
    printf '\nALLBYTES_END\n'
    exit 0
fi
exec /usr/bin/python3 -I - "$m" "$@" <<'PY'
import ctypes, errno, os, struct, sys, time
m, args = sys.argv[1], sys.argv[2:]
libc = ctypes.CDLL(None, use_errno=True); libc.syscall.restype = ctypes.c_long
libc.ioctl.restype = ctypes.c_int; libc.ioctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_void_p]
libc.setsockopt.restype = ctypes.c_int; libc.setsockopt.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.c_uint]
libc.getsockopt.restype = ctypes.c_int; libc.getsockopt.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p]
def L(x): return ctypes.c_long(x)
def call(nr, *a):
    r = libc.syscall(L(nr), *[L(x) if isinstance(x, int) else x for x in a]); e = ctypes.get_errno() if r < 0 else 0
    return r, e
def en(e): return errno.errorcode.get(e, str(e)) if e else "OK"
def bracket(f):
    print("T_BEFORE %.6f" % time.time(), flush=True); r = f(); print("T_AFTER %.6f" % time.time(), flush=True); return r
if m == "sockets":      # socket(2) and socketpair(2): a KERNEL-SAFE grid (see the header); counts EPERM and the rest
    out = {"EPERM": 0, "OTHER": []}
    pair = ctypes.create_string_buffer(8)
    def one(nr, f, t, p):
        a = (f, t, p, ctypes.addressof(pair)) if nr == 53 else (f, t, p)
        r, e = call(nr, *a)
        if r >= 0:
            if nr == 53:
                fds = struct.unpack("ii", pair.raw); os.close(fds[0]); os.close(fds[1])
            else: os.close(r)
        if e == errno.EPERM: out["EPERM"] += 1
        else: out["OTHER"].append(("socketpair" if nr == 53 else "socket", f, t, p, en(e)))
    def sweep():
        for nr in (41, 53):
            for f in list(range(64, 72)) + [255, 256, 0x10001]:   # unregistered families: EAFNOSUPPORT before any module lookup, whatever the filter
                for t in (1, 2, 3, 5):
                    one(nr, f, t, 0)
            for t in range(0, 16):                                  # AF_UNIX: never loads a module; the filter allows only 1, 2, 5 with protocol 0
                for p in (0, 1, 253):
                    one(nr, 1, t, p)
            for f, t, p in ((1, 3, 0), (1, 1 | 0x80000, 253), (16, 2, 0), (16, 3, 0), (2, 1, 0), (2, 2, 0), (1, 11, 0), (1, 15, 0), (70, 11, 0)):
                one(nr, f, t, p)                                    # netlink/route and AF_INET protocol 0 are built in; type >= 11 is EINVAL
    bracket(sweep)
    print("SOCKETS EPERM %d NOT_EPERM %d" % (out["EPERM"], len(out["OTHER"])))
    for o in out["OTHER"]: print("NOT_EPERM %s(%d,%d,%d) %s" % o)
elif m in ("sp_family70", "sp_unix253", "sp_ctl"):   # one socketpair call each (all kernel-safe: family 70 does not exist, AF_UNIX loads no module)
    sv = (ctypes.c_int * 2)(); f, t, p = {"sp_family70": (70, 1, 0), "sp_unix253": (1, 1, 253), "sp_ctl": (1, 1, 0)}[m]
    r, e = bracket(lambda: call(53, f, t, p, ctypes.byref(sv)))
    print("SOCKETPAIR(%d,%d,%d) %s" % (f, t, p, en(e)))
    if r == 0: os.close(sv[0]); os.close(sv[1])
elif m in ("tcpao", "tcpao_unix"):   # TCP_AO_ADD_KEY needs an AF_INET socket; the setsockopt is made ONLY on an AF_UNIX socket (kernel-safe: AF_UNIX has no TCP level)
    fam = 1 if m == "tcpao_unix" else 2
    r, e = call(41, fam, 1, 0)
    if r < 0: print("SOCKET %s" % en(e)); sys.exit(0)
    s = r
    if fam == 2:      # an AF_INET socket exists, i.e. the socket policy did not stop it: NO setsockopt is made (unfiltered it would run the host's modprobe)
        print("SOCKET OK (not proceeding: the AF_INET socket should have been refused)"); os.close(s); sys.exit(0)
    buf = bytearray(288); alg = b"ds6revnoexist"
    struct.pack_into("<H", buf, 0, 2); buf[128:128 + len(alg)] = alg; buf[207] = 16; buf[208:224] = b"k" * 16
    cbuf = (ctypes.c_char * 288).from_buffer(buf)
    r2 = bracket(lambda: libc.setsockopt(s, 6, 38, cbuf, 288)); e2 = ctypes.get_errno() if r2 < 0 else 0
    print("SETSOCKOPT_TCP_AO_ADD_KEY rc=%d %s" % (r2, en(e2)))
    os.close(s)
elif m == "sockopt":   # an allow-listed and denied (level, optname) on an AF_UNIX socket (no module is reachable with these arguments)
    r, e = call(41, 1, 1, 0)
    if r < 0: print("SOCKET %s" % en(e)); sys.exit(0)
    s = r; v = ctypes.c_int(1)
    for lvl, opt, nm in ((1, 2, "SOL_SOCKET.SO_REUSEADDR"), (1, 7, "SOL_SOCKET.SO_SNDBUF"), (1, 26, "SOL_SOCKET.SO_ATTACH_FILTER"), (1, 25, "SOL_SOCKET.SO_BINDTODEVICE"),
                         (6, 38, "IPPROTO_TCP.TCP_AO_ADD_KEY"), (6, 14, "IPPROTO_TCP.TCP_MD5SIG"), (6, 31, "IPPROTO_TCP.TCP_ULP"), (6, 13, "IPPROTO_TCP.TCP_CONGESTION"),
                         (282, 1, "SOL_TLS.TLS_TX"), (279, 1, "SOL_ALG.ALG_SET_KEY"), (0, 1, "SOL_IP.IP_TOS"), (41, 1, "SOL_IPV6")):
        r2 = libc.setsockopt(s, lvl, opt, ctypes.byref(v), 4); e2 = ctypes.get_errno() if r2 < 0 else 0
        print("SETSOCKOPT %s %s" % (nm, en(e2)))
    for lvl, opt, nm in ((1, 7, "SOL_SOCKET.SO_SNDBUF"), (1, 3, "SOL_SOCKET.SO_TYPE"), (6, 13, "IPPROTO_TCP.TCP_CONGESTION"), (6, 31, "IPPROTO_TCP.TCP_ULP")):
        ln = ctypes.c_uint(64); b = ctypes.create_string_buffer(64)
        r2 = libc.getsockopt(s, lvl, opt, b, ctypes.byref(ln)); e2 = ctypes.get_errno() if r2 < 0 else 0
        print("GETSOCKOPT %s %s" % (nm, en(e2)))
    os.close(s)
elif m == "ldisc":     # TIOCSETD on the sandbox's own /dev/ptmx: tty-ldisc-N autoload where dev.tty.ldisc_autoload=1 (host dependent)
    disc = int(args[0]) if args else 200   # >= NR_LDISCS (30): EINVAL before any module lookup; 29 would run request_module("tty-ldisc-29")
    fd = os.open("/dev/ptmx", os.O_RDWR | os.O_NOCTTY); v = ctypes.c_int(disc)
    r = bracket(lambda: libc.ioctl(fd, 0x5423, ctypes.byref(v))); e = ctypes.get_errno() if r < 0 else 0
    print("TIOCSETD(%d) rc=%d %s ldisc_autoload=%s" % (disc, r, en(e), open("/proc/sys/dev/tty/ldisc_autoload").read().strip()))
    os.close(fd)
elif m == "ioctl":     # a set of commands on the pty master, /dev/null and a scratch file; the answers show the filter's EPERM vs the kernel's own
    pty = os.open("/dev/ptmx", os.O_RDWR | os.O_NOCTTY); nul = os.open("/dev/null", os.O_RDWR)
    path = os.path.join(os.environ["HELIX_FIXTURE_T"], "ioctl_probe_file"); fl = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
    buf = ctypes.create_string_buffer(256)
    table = (("TCGETS", 0x5401, pty), ("TIOCGWINSZ", 0x5413, pty), ("TIOCGPGRP", 0x540F, pty), ("FIONREAD", 0x541B, pty), ("FIOCLEX", 0x5451, nul),
             ("FICLONE", 0x40049409, fl), ("TIOCSETD", 0x5423, pty), ("TIOCSTI", 0x5412, pty), ("TIOCLINUX", 0x541C, pty), ("TIOCCONS", 0x541D, pty),
             ("TIOCSPTLCK", 0x40045431, pty), ("FS_IOC_GETFLAGS", 0x80086601, fl), ("FS_IOC_SET_ENCRYPTION_POLICY", 0x800C6613, fl),
             ("FS_IOC_ENABLE_VERITY", 0x40806685, fl), ("FS_IOC_ADD_ENCRYPTION_KEY", 0xC0506617, fl), ("SIOCGIFINDEX", 0x8933, nul), ("SIOCGIFBR", 0x8940, nul), ("SIOCSIFBR", 0x8941, nul), ("SIOCBRADDBR", 0x89A0, nul), ("SIOCGIFVLAN", 0x8982, nul),
             ("SIOCSIFVLAN", 0x8983, nul), ("SIOCGIFHWADDR", 0x8927, nul), ("SIOCETHTOOL", 0x8946, nul),
             ("BLKGETSIZE", 0x1260, nul), ("LOOP_CTL_GET_FREE", 0x4C82, nul), ("TCGETS|hi32", 0x5401 | (1 << 32), pty), ("TIOCSETD|hi32", 0x5423 | (1 << 32), pty))
    for nm, cmd, fd in table:
        r = libc.ioctl(fd, ctypes.c_ulong(cmd), ctypes.cast(buf, ctypes.c_void_p)); e = ctypes.get_errno() if r < 0 else 0
        print("IOCTL %s %s" % (nm, en(e)))
elif m == "fscrypt_verity":   # fs-level ioctls that allocate named crypto algorithms: one call each, bracketed for the watcher (names no real module)
    path = os.path.join(os.environ["HELIX_FIXTURE_T"], "verity_probe_file"); fd = os.open(path, os.O_CREAT | os.O_RDWR, 0o600); os.write(fd, b"x" * 4096); os.close(fd)
    fd = os.open(path, os.O_RDONLY)
    arg = bytearray(128); struct.pack_into("<IIQ", arg, 0, 2, 2, 4096)      # fsverity_enable_arg: version 2 is invalid: EINVAL before any hash algorithm is allocated (version 1 would allocate sha512)
    cb = (ctypes.c_char * 128).from_buffer(arg)
    r = bracket(lambda: libc.ioctl(fd, ctypes.c_ulong(0x40806685), ctypes.cast(cb, ctypes.c_void_p))); e = ctypes.get_errno() if r < 0 else 0
    print("FS_IOC_ENABLE_VERITY %s" % en(e))
    os.close(fd)
elif m == "binfmt":    # exec of a file whose first bytes are no known format and not printable: older kernels ran request_module("binfmt-XXXX") here
    if int(os.uname().release.split(".")[0]) < 7:   # only a kernel whose exec path was read (upstream master has no such call) may run this
        print("BINFMT SKIPPED kernel %s is older than 7: binfmt autoload on exec is not excluded (reason=topology_unsupported)" % os.uname().release); sys.exit(0)
    path = os.path.join(os.environ["HELIX_FIXTURE_T"], "binfmt_probe"); fd = os.open(path, os.O_CREAT | os.O_WRONLY, 0o700)
    os.write(fd, b"\x7f\x01\xde\xad" + b"\0" * 252); os.close(fd)
    def run():
        pid = os.fork()
        if pid == 0:
            try: os.execv(path, [path])
            except OSError as ex: os._exit(100 + (ex.errno & 0x7f))
            os._exit(99)
        return os.waitpid(pid, 0)[1] >> 8
    rc = bracket(run); print("BINFMT exec -> exit %d (%s)" % (rc, en(rc - 100) if rc >= 100 else "?"))
elif m == "budgets":   # review ds_s6 F6-2: the channels that draw on a host-wide or per-user budget; every call is a release / invalid-argument form (kernel-safe)
    nul = os.open("/dev/null", os.O_RDWR)
    path = os.path.join(os.environ["HELIX_FIXTURE_T"], "budget_probe_file"); fl = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
    for nm, nr, a in (("io_setup", 206, (0, 0)), ("io_destroy", 207, (0,)), ("mq_open", 240, (0, 0, 0, 0)), ("mq_unlink", 241, (0,)),
                      ("flock(UN)", 73, (fl, 8)), ("fcntl(F_SETLK)", 72, (fl, 6, 0)), ("fcntl(F_GETLK)", 72, (fl, 5, 0)), ("fcntl(F_OFD_SETLK)", 72, (fl, 37, 0)),
                      ("fcntl(F_SETLEASE,UNLCK)", 72, (fl, 1024, 2)), ("fcntl(F_NOTIFY,0)", 72, (nul, 1026, 0)), ("fcntl(F_GETFD)", 72, (fl, 1, 0))):
        r, e = call(nr, *a)
        print("BUDGET %s %s" % (nm, en(e) if r < 0 else "OK"))
elif m == "sigpend":   # review ds_s6 F6-2: queue real-time signals to ourselves (blocked) until the kernel refuses; the count the sandbox can add to the caller's per-user total
    import signal
    signal.pthread_sigmask(signal.SIG_BLOCK, [signal.SIGRTMIN]); sent = 0; err = "none"
    for i in range(5000):
        try: os.kill(os.getpid(), signal.SIGRTMIN); sent += 1
        except OSError as ex: err = en(ex.errno); break
    q = [l.split(":")[1].strip() for l in open("/proc/self/status") if l.startswith("SigQ:")][0]
    print("SIGPEND queued_ok=%d first_error=%s SigQ=%s RLIMIT_SIGPENDING=%s" % (sent, err, q, __import__("resource").getrlimit(__import__("resource").RLIMIT_SIGPENDING)))
elif m == "fds":
    print("FDS %s" % sorted(int(n) for n in os.listdir("/proc/self/fd")))
else:
    print("unknown mode " + m); sys.exit(2)
PY
