#!/usr/bin/env python3
"""fixture_launch.py - the pre-exec stage of scripts/lib/fixture_contain.sh (kernel facilities that are not mounts).

Purpose
  A bubblewrap sandbox built from an empty root closes the FILE SYSTEM and the NAMESPACED facilities (network, pid, ipc, uts,
  cgroup). Review rounds S2 and S3 showed that the escapes left are kernel facilities that are NOT a mount or not namespaced:
  the kernel keyring (shared with the host user; request_key runs a host usermode helper), core dumps (a host usermode helper),
  per-user kernel quotas, the terminal ioctls, and every syscall family that reaches the host outside the namespaces. Listing
  those one by one did not converge, so this stage closes them BY PROPERTY, before bwrap runs, in five steps:
    1  every file descriptor above 2 is closed (up to the soft RLIMIT_NOFILE, then whatever /proc/self/fd still lists);
    2  the process joins a NEW anonymous session keyring (the host session keyring is not inherited);
    3  RLIMIT_CORE is set to exactly 1 (soft and hard): the kernel does not run a pipe core_pattern helper for a limit of 1;
    4  a seccomp filter is built from the DENY CLASSES below (default allow; each class is a property of a kernel facility, not a
       list of mounts) and handed to bubblewrap with --seccomp;
    5  bubblewrap is exec'd (execve) with a MINIMAL EXPLICIT ENVIRONMENT (MINENV: PATH and LC_ALL): bubblewrap stays pid 1 of the
       sandbox with the caller's uid, so whatever environment it was started with is readable at /proc/1/environ (review ds_s4 F4-1);
       `--clearenv` only clears the child's. The caller's environment must therefore never reach bubblewrap at all.
  The syscall filter is a DENYLIST: a syscall that is not in a class below is allowed. That is a stated limit (KNOWN_UNCOVERED). The
  SOCKET policy inside it is a WHITELIST (SOCKET_POLICY below): everything not named is refused, including every unknown family,
  type and protocol, because an unknown one makes the kernel run the host's modprobe as root (review ds_s4 F4-3).

Usage
  fixture_launch.py run [--bwrap <absolute path>] -- <bwrap arguments...>
                                                     steps 1 to 5 (bubblewrap defaults to /usr/bin/bwrap); never returns on success;
                                                     exit 2 on a setup failure
  fixture_launch.py session-id                       print the serial of the caller's session keyring (decimal), -1 if none
  fixture_launch.py selfcheck                        exit 0 when the filter can be built here, 77 when libseccomp is unusable
  fixture_launch.py policy-sweep                     print the socket rule set's verdict for every family 0..255, type 0..31 and a
                                                     protocol grid, from the rule data alone (NO system call is made; safe anywhere)
  fixture_launch.py dump                             print the classes, the resolved syscall numbers and the known-uncovered list
  fixture_launch.py child-test [--control]           apply the filter to THIS process (or not: --control) and print the errno of
                                                     each denied call made with zero arguments; refuses to run with capabilities
Exit: 0 ok (selfcheck, dump, child-test), 2 setup failure, 77 no usable libseccomp on this host.
Dependencies: python3 (stdlib only), libseccomp.so.2 through ctypes. Classification: universal (section 11.4.17).
"""
import ctypes
import errno
import os
import sys

BWRAP = "/usr/bin/bwrap"
# the ONLY environment bubblewrap itself is started with (a whitelist: nothing of the caller's environment is inherited)
MINENV = {"PATH": "/usr/bin:/bin", "LC_ALL": "C"}
SCMP_ACT_ALLOW = 0x7FFF0000
SCMP_CMP_MASKED_EQ = 7  # enum scmp_compare: NE=1 LT=2 LE=3 EQ=4 GE=5 GT=6 MASKED_EQ=7
EPERM = errno.EPERM
ACT_EPERM = 0x00050000 | EPERM  # SCMP_ACT_ERRNO(EPERM)

# DENY CLASSES. Each class names the PROPERTY that makes the facility an escape channel from a user-namespace sandbox, and lists
# its members. `plain`: the syscall is denied whatever its arguments. A syscall name that this host's libseccomp does not know
# (an older kernel or another architecture) is recorded as absent, never ignored silently (dump shows it).
CLASSES = [
    ("keyring", "the kernel keyring is a per-user kernel object shared with the host; request_key runs a host usermode helper",
     ["add_key", "request_key", "keyctl"]),
    ("kernel-instrumentation", "facilities that are not namespaced and reach the host kernel directly (tracing, bpf, page-fault and async-io engines)",
     ["perf_event_open", "bpf", "userfaultfd", "io_uring_setup", "io_uring_enter", "io_uring_register", "lookup_dcookie", "kcmp"]),
    ("cross-process", "reading, writing or tracing the memory or descriptors of another process (defence in depth: the pid namespace hides host processes)",
     ["ptrace", "process_vm_readv", "process_vm_writev", "process_madvise", "pidfd_getfd"]),
    ("handle-open", "opening a file by handle bypasses the mount namespace",
     ["open_by_handle_at", "name_to_handle_at"]),
    ("fs-notification", "fanotify marks mounts; inotify instances and watches are a per-user kernel quota shared with the host",
     ["fanotify_init", "fanotify_mark", "inotify_init", "inotify_init1", "inotify_add_watch", "inotify_rm_watch"]),
    ("namespace-and-mount", "creating or entering namespaces, and changing the mount tree, are not needed after the sandbox is built",
     ["unshare", "setns", "mount", "umount2", "pivot_root", "chroot", "move_mount", "open_tree", "fsopen", "fsconfig", "fsmount",
      "fspick", "mount_setattr"]),
    ("system-administration", "machine-wide state: boot, modules, swap, accounting, quota, kernel log, clocks, host names, io privilege",
     ["reboot", "kexec_load", "kexec_file_load", "init_module", "finit_module", "delete_module", "swapon", "swapoff", "acct",
      "quotactl", "quotactl_fd", "syslog", "settimeofday", "clock_settime", "clock_adjtime", "adjtimex", "sethostname",
      "setdomainname", "iopl", "ioperm", "vhangup", "nfsservctl", "_sysctl", "uselib"]),
]
# socket(2) and socketpair(2) POLICY, a whitelist: the kernel runs the HOST's /sbin/modprobe (as root, in the host namespaces) when a
# family, a type or a protocol is not registered (request_module "net-pf-F", "net-pf-F-proto-P", "net-pf-F-proto-P-type-T"), so every
# argument of the call is restricted, not only the family. Allowed (and nothing else):
#   AF_UNIX (1)  with protocol 0, any type
#   AF_INET (2) and AF_INET6 (10): SOCK_STREAM (1) with protocol 0 or 6 (TCP), SOCK_DGRAM (2) with protocol 0 or 17 (UDP)
# The type is compared on its low 4 bits (the kernel's SOCK_TYPE_MASK; the flag bits above are not part of the type).
SOCKET_UNIX = 1
SOCKET_IP_FAMILIES = (2, 10)
SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES  # the whole family whitelist
SOCKET_IP_PAIRS = ((1, (0, 6)), (2, (0, 17)))  # (type, protocols)
SOCKET_TYPE_MASK = 0xF
# ioctl(2) on the terminal: the command is the low 32 bits of the argument (the kernel's ioctl takes an unsigned int)
IOCTL_DENIED = (("TIOCSTI", 0x5412), ("TIOCLINUX", 0x541C), ("TIOCCONS", 0x541D))

# What this stage does NOT cover (closed list; the inventory repeats it). Everything not in a class above is allowed.
KNOWN_UNCOVERED = [
    "any syscall that is not in a class above (the filter is a denylist; a syscall added by a newer kernel is allowed)",
    "per-user kernel limits shared with the host: process count (RLIMIT_NPROC), open files, memory, CPU, and the disk space of the scratch volume",
    "reads of host information through /proc and /etc (readable by the user): /proc/keys and /proc/key-users list the host's keyrings (visible, not usable: keyctl is denied); the sandbox's own /proc/*/environ holds only the minimal environment",
    "a socket created later inside a HELIX_FIXTURE_ROBIND directory (the vetting is a one-time scan of live content)",
    "network egress by a host that gives a new network namespace a route (the namespace is empty; no interface but lo)",
    "a kernel, bubblewrap, libseccomp or user-namespace vulnerability",
    "a host usermode helper that acts on an event the sandbox can still cause (for example a filesystem or device event outside the classes above)",
]


def _lib():
    try:
        lib = ctypes.CDLL("libseccomp.so.2", use_errno=True)
    except OSError:
        return None
    lib.seccomp_init.restype = ctypes.c_void_p
    lib.seccomp_init.argtypes = [ctypes.c_uint32]
    lib.seccomp_syscall_resolve_name.argtypes = [ctypes.c_char_p]
    lib.seccomp_rule_add_array.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_int, ctypes.c_uint, ctypes.c_void_p]
    lib.seccomp_export_bpf.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.seccomp_load.argtypes = [ctypes.c_void_p]
    lib.seccomp_release.argtypes = [ctypes.c_void_p]
    lib.seccomp_attr_set.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_uint32]
    return lib


class ArgCmp(ctypes.Structure):
    _fields_ = [("arg", ctypes.c_uint), ("op", ctypes.c_int), ("datum_a", ctypes.c_uint64), ("datum_b", ctypes.c_uint64)]


def complement_rules(values, nbits):
    """A whitelist as the MINIMAL set of (mask, datum) prefix patterns that match EVERY nbits-bit value NOT in `values` (a binary trie:
    at each bit of each allowed value, the sibling branch that is not itself on the path of an allowed value is denied whole). The
    result matches x when (x & mask) == datum; an unknown value can therefore never slip through a gap between listed numbers."""
    vals = set(values)
    prefixes = {(0, 0)}  # (length, prefix value) of every prefix of an allowed value, the empty prefix included
    for v in vals:
        for k in range(1, nbits + 1):
            prefixes.add((k, v >> (nbits - k)))
    out = []
    for k, pre in sorted(prefixes):
        if k == nbits:
            continue
        for bit in (0, 1):
            child = (k + 1, (pre << 1) | bit)
            if child not in prefixes:
                shift = nbits - (k + 1)
                out.append((((1 << (k + 1)) - 1) << shift, child[1] << shift))
    return out


def socket_rules():
    """The deny rules of the socket policy as data: a list of rules, each a tuple of (arg index, op, mask, datum) that must ALL match
    (libseccomp's AND; one comparison per argument, which libseccomp requires). A call is denied when ANY rule matches; a call that
    matches none is allowed. The kernel reads the three arguments as 32-bit ints, so every compare is a MASKED_EQ on the low 32 bits
    (stray high bits are ignored here exactly as they are by the kernel). Every set below is a WHITELIST turned into deny rules by
    complement_rules: no number that is not named is allowed."""
    M = SCMP_CMP_MASKED_EQ
    rules = []
    for mask, datum in complement_rules(SOCKET_ALLOWED, 32):  # family
        rules.append(((0, M, mask, datum),))
    for mask, datum in complement_rules((0,), 32):  # AF_UNIX: protocol 0 only
        rules.append(((0, M, 0xFFFFFFFF, SOCKET_UNIX), (2, M, mask, datum)))
    ip_protos = sorted(set(p for _t, ps in SOCKET_IP_PAIRS for p in ps))
    ip_types = [t for t, _ps in SOCKET_IP_PAIRS]
    for fam in SOCKET_IP_FAMILIES:
        for mask, datum in complement_rules(ip_protos, 32):  # protocol
            rules.append(((0, M, 0xFFFFFFFF, fam), (2, M, mask, datum)))
        for mask, datum in complement_rules(ip_types, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)
            rules.append(((0, M, 0xFFFFFFFF, fam), (1, M, mask, datum)))
        for t, ps in SOCKET_IP_PAIRS:  # a protocol that is allowed for another type but not for this one
            for p in ip_protos:
                if p not in ps:
                    rules.append(((0, M, 0xFFFFFFFF, fam), (1, M, SOCKET_TYPE_MASK, t), (2, M, 0xFFFFFFFF, p)))
    return rules


def model_denied(rules, args):
    """Pure model of the rule set (no system call): True when ANY rule matches the three socket arguments (64-bit values)."""
    for rule in rules:
        for idx, op, a, b in rule:
            v = args[idx]
            if op == SCMP_CMP_MASKED_EQ:
                if (v & a) != (b & a):
                    break
            else:
                raise ValueError("unmodelled op %d" % op)
        else:
            return True
    return False


def build(lib):
    """Return (ctx, resolved, absent): resolved = [(class, name, number)], absent = [(class, name)]. Raises RuntimeError."""
    ctx = lib.seccomp_init(SCMP_ACT_ALLOW)
    if not ctx:
        raise RuntimeError("seccomp_init failed")
    resolved, absent = [], []

    def add(action, nr, cmps=()):
        arr = (ArgCmp * len(cmps))(*cmps) if cmps else None
        rc = lib.seccomp_rule_add_array(ctx, action, nr, len(cmps), ctypes.cast(arr, ctypes.c_void_p) if cmps else None)
        if rc != 0:
            raise RuntimeError("seccomp_rule_add_array failed for syscall %d: %d" % (nr, rc))

    for cls, _why, names in CLASSES:
        for n in names:
            nr = lib.seccomp_syscall_resolve_name(n.encode())
            if nr < 0:
                absent.append((cls, n)); continue
            add(ACT_EPERM, nr); resolved.append((cls, n, nr))
    for n in ("socket", "socketpair"):
        nr = lib.seccomp_syscall_resolve_name(n.encode())
        if nr < 0:
            raise RuntimeError("syscall %s is unknown to libseccomp" % n)
        for cmps in socket_rules():
            add(ACT_EPERM, nr, tuple(ArgCmp(*c) for c in cmps))
        resolved.append(("socket-family", n, nr))
    nr = lib.seccomp_syscall_resolve_name(b"ioctl")
    if nr < 0:
        raise RuntimeError("syscall ioctl is unknown to libseccomp")
    for _name, cmd in IOCTL_DENIED:
        add(ACT_EPERM, nr, (ArgCmp(1, SCMP_CMP_MASKED_EQ, 0xFFFFFFFF, cmd),))
    resolved.append(("tty-ioctl", "ioctl", nr))
    return ctx, resolved, absent


def _die(msg, code=2):
    sys.stderr.write("fixture_launch: %s\n" % msg)
    sys.exit(code)


def _need_lib():
    lib = _lib()
    if lib is None:
        sys.stderr.write("fixture_launch: libseccomp.so.2 is not available; reason=topology_unsupported\n")
        sys.exit(77)
    return lib


def _syscall():
    libc = ctypes.CDLL(None, use_errno=True)
    libc.syscall.restype = ctypes.c_long
    return libc.syscall


def close_fds():
    """Close every descriptor above 2: up to the soft RLIMIT_NOFILE (not a fixed 4096: review ds_s4 F4-8), then whatever
    /proc/self/fd still lists (a descriptor above a limit that was lowered after it was opened)."""
    import resource
    soft = resource.getrlimit(resource.RLIMIT_NOFILE)[0]
    os.closerange(3, soft if 0 < soft < (1 << 24) else (1 << 24))
    try:
        for n in os.listdir("/proc/self/fd"):
            if n.isdigit() and int(n) > 2:
                try: os.close(int(n))
                except OSError: pass
    except OSError:
        pass


def cmd_run(args):
    bwrap = BWRAP
    if args[:1] == ["--bwrap"] and len(args) >= 2:
        bwrap = args[1]; args = args[2:]
    if args[:1] != ["--"] or len(args) < 2 or not bwrap.startswith("/"):
        _die("usage: run [--bwrap <absolute path>] -- <bwrap arguments...>")
    bargs = args[1:]
    lib = _need_lib()
    # 1: no inherited descriptor above 2 (a caller descriptor must never reach the sandbox)
    close_fds()  # step 1
    # 2: a new anonymous session keyring; ENOSYS = a kernel without keyrings (nothing to share). Its serial is handed to the sandbox
    # as HELIX_FIXTURE_SESSKEY so the host side can prove it is not the host's session keyring
    sc = _syscall()
    sesskey = sc(ctypes.c_long(250), ctypes.c_long(1), ctypes.c_long(0))
    if sesskey < 0 and ctypes.get_errno() != errno.ENOSYS:
        _die("cannot join a new session keyring: %s" % os.strerror(ctypes.get_errno()))
    at = bargs.index("--clearenv") + 1 if "--clearenv" in bargs else 0  # --setenv before --clearenv would be cleared again
    bargs = bargs[:at] + ["--setenv", "HELIX_FIXTURE_SESSKEY", str(sesskey)] + bargs[at:]
    # 3: core dumps: exactly 1 byte (soft and hard); the kernel runs no pipe core helper for a limit of 1
    try:
        import resource
        resource.setrlimit(resource.RLIMIT_CORE, (1, 1))
    except (OSError, ValueError) as e:
        _die("cannot set RLIMIT_CORE: %s" % e)
    # 4: the filter, in a memfd that bubblewrap reads
    try:
        ctx, _resolved, _absent = build(lib)
    except RuntimeError as e:
        _die(str(e))
    fd = os.memfd_create("fixture-seccomp", 0)
    if lib.seccomp_export_bpf(ctx, fd) != 0:
        _die("seccomp_export_bpf failed")
    os.lseek(fd, 0, os.SEEK_SET)
    os.set_inheritable(fd, True)
    # 5: bubblewrap
    try:
        os.execve(bwrap, [bwrap, "--seccomp", str(fd)] + bargs, MINENV)
    except OSError as e:
        _die("cannot exec %s: %s" % (bwrap, e))


def cmd_session_id(_args):
    sc = _syscall()
    print(sc(ctypes.c_long(250), ctypes.c_long(0), ctypes.c_long(-3), ctypes.c_long(0)))
    return 0


def cmd_selfcheck(_args):
    lib = _need_lib()
    try:
        ctx, resolved, _absent = build(lib)
    except RuntimeError as e:
        _die(str(e))
    fd = os.open("/dev/null", os.O_WRONLY)
    if lib.seccomp_export_bpf(ctx, fd) != 0:
        _die("seccomp_export_bpf failed")
    if not resolved:
        _die("no syscall resolved")
    return 0


def cmd_dump(_args):
    lib = _need_lib()
    ctx, resolved, absent = build(lib)
    for cls, why, names in CLASSES:
        print("CLASS %s :: %s" % (cls, why))
        for c, n, nr in resolved:
            if c == cls:
                print("  DENY %s %d" % (n, nr))
        for c, n in absent:
            if c == cls:
                print("  ABSENT %s (unknown to this libseccomp or architecture)" % n)
    print("CLASS socket-family :: WHITELIST: AF_UNIX (protocol 0); AF_INET and AF_INET6 with SOCK_STREAM (protocol 0 or 6) or SOCK_DGRAM (protocol 0 or 17); everything else EPERM (%d rules)" % len(socket_rules()))
    print("CLASS tty-ioctl :: " + " ".join("%s=0x%x" % x for x in IOCTL_DENIED))
    for k in KNOWN_UNCOVERED:
        print("KNOWN_UNCOVERED " + k)
    return 0


def cmd_policy_sweep(_args):
    """Print `socket fam type proto -> DENY|ALLOW` for the whole grid, from the rule data (a pure model: no system call is made).
    Families 0..255 and a few large ones (also with stray high bits), types 0..31 (flag bits included), protocols 0..255 and a few
    large ones. Only the ALLOW lines are printed in full; the DENY count is printed as a total."""
    rules = socket_rules()
    fams = list(range(256)) + [1 << 8, 1 << 16, 1 << 31, (1 << 32) | 1, (1 << 32) | 2, (1 << 32) | 10, (1 << 32) | 16]
    types = list(range(32)) + [0x800 | 1, 0x80000 | 2, 0x80800 | 2, 100]
    protos = list(range(256)) + [256, 65535, 1 << 31, (1 << 32) | 6, (1 << 32) | 253, 0xFFFFFFFF]
    n_deny = n_allow = 0
    for f in fams:
        for t in types:
            for p in protos:
                if model_denied(rules, (f, t, p)):
                    n_deny += 1
                else:
                    n_allow += 1
                    print("ALLOW %d %d %d" % (f, t, p))
    print("TOTAL deny=%d allow=%d rules=%d" % (n_deny, n_allow, len(rules)))
    return 0


def _capeff():
    with open("/proc/self/status", encoding="ascii") as f:
        for line in f:
            if line.startswith("CapEff:"):
                return int(line.split()[1], 16)
    return -1


def cmd_child_test(args):
    """Make each denied call with zero arguments and print `NAME errno`. Refuses to run with any capability (a zero-argument call must
    never succeed): run it inside `bwrap --cap-drop ALL`, or as an ordinary user."""
    if _capeff() != 0 or os.geteuid() == 0:
        _die("child-test refuses to run as root or with capabilities")
    control = "--control" in args
    lib = _need_lib()
    ctx, resolved, _absent = build(lib)
    if not control:
        if lib.seccomp_load(ctx) != 0:
            _die("seccomp_load failed")
    sc = _syscall()
    zero = [ctypes.c_long(0)] * 6
    # a call that is harmless with zero arguments even unfiltered; the others are skipped in the control run (see SAFE_UNFILTERED)
    for cls, name, nr in resolved:
        if cls in ("socket-family", "tty-ioctl"):
            continue
        if control and name not in SAFE_UNFILTERED:
            print("%s SKIPPED" % name); continue
        r = sc(ctypes.c_long(nr), *zero)
        e = ctypes.get_errno() if r < 0 else 0
        if r >= 0 and name in ("inotify_init", "inotify_init1"):
            os.close(r)
        print("%s %s" % (name, errno.errorcode.get(e, e) if e else "OK(%d)" % r))
    # socket families: AF_NETLINK (16) must be denied, AF_UNIX (1) allowed
    for fam, nm in ((16, "AF_NETLINK"), (40, "AF_VSOCK"), (17, "AF_PACKET"), (38, "AF_ALG"), (1, "AF_UNIX"), (2, "AF_INET")):
        r = sc(ctypes.c_long(lib.seccomp_syscall_resolve_name(b"socket")), ctypes.c_long(fam), ctypes.c_long(2), ctypes.c_long(0))
        e = ctypes.get_errno() if r < 0 else 0
        if r >= 0:
            os.close(r)
        print("socket(%s) %s" % (nm, errno.errorcode.get(e, e) if e else "OK"))
    # unknown protocol / type on an allowed family: the kernel would run the host's modprobe; 253 and 254 are the experimentation
    # numbers (no module answers to them), type 100 is no type. Never a protocol that has a module (sctp, dccp ...) is used here.
    for nm, args in (("AF_INET,STREAM,253", (2, 1, 253)), ("AF_INET,STREAM,254", (2, 1, 254)), ("AF_INET6,DGRAM,253", (10, 2, 253)),
                     ("AF_INET,type100,0", (2, 100, 0)), ("AF_UNIX,STREAM,253", (1, 1, 253)), ("AF_INET,STREAM,TCP", (2, 1, 6)),
                     ("AF_INET,DGRAM,UDP", (2, 2, 17)), ("AF_INET6,STREAM,0", (10, 1, 0))):
        if control and (args[2] in (253, 254) or args[1] == 100):
            print("socket(%s) SKIPPED" % nm); continue  # unfiltered, the kernel would run the host's modprobe: never done in the control run
        r = sc(ctypes.c_long(lib.seccomp_syscall_resolve_name(b"socket")), *[ctypes.c_long(a) for a in args])
        e = ctypes.get_errno() if r < 0 else 0
        if r >= 0:
            os.close(r)
        print("socket(%s) %s" % (nm, errno.errorcode.get(e, e) if e else "OK"))
    # the upper 32 bits of the family are ignored by the kernel: AF_NETLINK | 1<<32 must still be denied
    r = sc(ctypes.c_long(lib.seccomp_syscall_resolve_name(b"socket")), ctypes.c_long(16 | (1 << 32)), ctypes.c_long(2), ctypes.c_long(0))
    e = ctypes.get_errno() if r < 0 else 0
    if r >= 0:
        os.close(r)
    print("socket(AF_NETLINK|hi32) %s" % (errno.errorcode.get(e, e) if e else "OK"))
    # TIOCSTI on /dev/null (a harmless target): the filter answers EPERM before the driver can answer ENOTTY
    fd = os.open("/dev/null", os.O_RDWR)
    ioctl = lib_ioctl()
    for nm, cmd in IOCTL_DENIED + (("TIOCGWINSZ", 0x5413),):
        for hi in (0, 1 << 32):
            r = ioctl(fd, ctypes.c_ulong(cmd | hi), ctypes.c_void_p(0))
            e = ctypes.get_errno() if r < 0 else 0
            print("ioctl(%s%s) %s" % (nm, "|hi32" if hi else "", errno.errorcode.get(e, e) if e else "OK"))
    return 0


# calls that cannot do harm with zero arguments for an unprivileged, capability-free process even when unfiltered
SAFE_UNFILTERED = {"add_key", "request_key", "keyctl", "inotify_init", "inotify_init1", "inotify_add_watch", "inotify_rm_watch",
                   "io_uring_setup", "io_uring_enter", "io_uring_register", "perf_event_open", "bpf", "userfaultfd", "kcmp",
                   "fanotify_init", "fanotify_mark", "open_by_handle_at", "name_to_handle_at", "process_vm_readv",
                   "process_vm_writev", "pidfd_getfd", "process_madvise", "unshare", "setns", "umount2", "mount",
                   "chroot", "pivot_root", "lookup_dcookie", "syslog", "open_tree", "fsopen", "fspick", "move_mount"}


def lib_ioctl():
    libc = ctypes.CDLL(None, use_errno=True)
    libc.ioctl.restype = ctypes.c_int
    libc.ioctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_void_p]
    return libc.ioctl


def main(argv):
    if len(argv) < 2:
        _die("usage: fixture_launch.py run -- <bwrap args...> | selfcheck | dump | child-test [--control]")
    cmds = {"run": cmd_run, "session-id": cmd_session_id, "selfcheck": cmd_selfcheck, "policy-sweep": cmd_policy_sweep, "dump": cmd_dump, "child-test": cmd_child_test}
    if argv[1] not in cmds:
        _die("unknown command %r" % argv[1])
    sys.exit(cmds[argv[1]](argv[2:]) or 0)


if __name__ == "__main__":
    main(sys.argv)
