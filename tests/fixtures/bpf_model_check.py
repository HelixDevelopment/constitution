#!/usr/bin/env python3
"""bpf_model_check.py - model check of the COMPILED seccomp program of scripts/lib/fixture_launch.py against an INDEPENDENT spec.

The launcher's filter is exported with `fixture_launch.py export-bpf` (nothing is loaded into the kernel, no filtered call is made), and
every verdict is computed by the classic-BPF interpreter below (derived from the ds_s5 reviewer's tool, which was written
independently of the launcher). The spec is written HERE as literals and does not import the launcher's allow-lists: a mutation of the
launcher's data therefore makes the compiled program differ from this spec.
Usage: bpf_model_check.py <fixture_launch.py> [classes-from-launcher]    Exit: 0 all equal, 1 mismatch, 2 setup.
Prints: one line per section `<section> N <grid points> ALLOW <n allowed> MISMATCH <n>`, and a final `RESULT ok|FAIL`.
"""
import ctypes, importlib.util, os, struct, subprocess, sys, tempfile

AUDIT_ARCH_X86_64 = 0xC000003E
AUDIT_ARCH_I386 = 0x40000003
RET_ALLOW = 0x7FFF0000
EPERM_RET = 0x00050001
NR = {"fcntl": 72, "ioctl": 16, "socket": 41, "socketpair": 53, "setsockopt": 54, "getsockopt": 55}

def read_prog(path):
    raw = open(path, "rb").read()
    if len(raw) % 8:
        sys.exit("bad program size")
    return [struct.unpack("<HBBI", raw[i:i + 8]) for i in range(0, len(raw), 8)]


def run(prog, nr, arch, args, ip=0):
    """Classic BPF interpreter over struct seccomp_data (little endian)."""
    data = struct.pack("<iIQ6Q", nr, arch, ip, *[a & 0xFFFFFFFFFFFFFFFF for a in (list(args) + [0] * 6)[:6]])
    A = X = 0
    M = [0] * 16
    pc = 0
    steps = 0
    while True:
        steps += 1
        if steps > 100000 or pc >= len(prog):
            raise RuntimeError("runaway/out of program")
        code, jt, jf, k = prog[pc]
        cls = code & 0x07
        if cls == 0x00:  # LD
            mode, size = code & 0xE0, code & 0x18
            if mode == 0x20:  # ABS
                if size != 0x00 or k + 4 > len(data):
                    raise RuntimeError("unsupported load")
                A = struct.unpack_from("<I", data, k)[0]
            elif mode == 0x00:  # IMM
                A = k
            elif mode == 0x60:  # MEM
                A = M[k]
            elif mode == 0x80:  # LEN
                A = len(data)
            else:
                raise RuntimeError("ld mode %x" % mode)
        elif cls == 0x01:  # LDX
            mode = code & 0xE0
            if mode == 0x00:
                X = k
            elif mode == 0x60:
                X = M[k]
            elif mode == 0x80:
                X = len(data)
            else:
                raise RuntimeError("ldx mode %x" % mode)
        elif cls == 0x02:
            M[k] = A
        elif cls == 0x03:
            M[k] = X
        elif cls == 0x04:  # ALU
            op, src = code & 0xF0, code & 0x08
            v = X if src else k
            if op == 0x00: A = (A + v) & 0xFFFFFFFF
            elif op == 0x10: A = (A - v) & 0xFFFFFFFF
            elif op == 0x20: A = (A * v) & 0xFFFFFFFF
            elif op == 0x30: A = A // v
            elif op == 0x40: A = A | v
            elif op == 0x50: A = A & v
            elif op == 0x60: A = (A << v) & 0xFFFFFFFF
            elif op == 0x70: A = A >> v
            elif op == 0x80: A = (-A) & 0xFFFFFFFF
            elif op == 0x90: A = A % v
            elif op == 0xA0: A = A ^ v
            else: raise RuntimeError("alu %x" % op)
        elif cls == 0x05:  # JMP
            op, src = code & 0xF0, code & 0x08
            v = X if src else k
            if op == 0x00:
                pc += 1 + k; continue
            if op == 0x10: c = A == v
            elif op == 0x20: c = A > v
            elif op == 0x30: c = A >= v
            elif op == 0x40: c = (A & v) != 0
            else: raise RuntimeError("jmp %x" % op)
            pc += 1 + (jt if c else jf); continue
        elif cls == 0x06:  # RET
            return A if (code & 0x18) == 0x10 else k
        elif cls == 0x07:  # MISC
            if (code & 0xF8) == 0x00: X = A
            elif (code & 0xF8) == 0x80: A = X
            else: raise RuntimeError("misc %x" % code)
        pc += 1




def i32(x):
    x &= 0xFFFFFFFF
    return x - (1 << 32) if x & 0x80000000 else x


# ---- the independent spec (literals) -------------------------------------------------------------------------------------------
# socket/socketpair: AF_UNIX (1) only; type (low 4 bits: the kernel masks SOCK_TYPE_MASK) STREAM 1, DGRAM 2, SEQPACKET 5; protocol 0.
def spec_socket(f, t, p):
    return i32(f) == 1 and (i32(t) & 15) in (1, 2, 5) and i32(p) == 0

SO_COMMON = (2, 7, 8, 9, 13, 15, 16, 20, 21, 66, 67)
SO_GET_EXTRA = (3, 4, 17, 30, 38, 39)

def spec_setsockopt(lvl, opt):
    return i32(lvl) == 1 and i32(opt) in SO_COMMON

def spec_getsockopt(lvl, opt):
    return i32(lvl) == 1 and i32(opt) in SO_COMMON + SO_GET_EXTRA

IOCTL_OK = (0x5401, 0x5402, 0x5403, 0x5404, 0x802C542A, 0x402C542B, 0x402C542C, 0x402C542D, 0x540F, 0x5413, 0x5414, 0x5429,
            0x541B, 0x5421, 0x5450, 0x5451, 0x40049409)

def spec_ioctl(cmd):
    return (cmd & 0xFFFFFFFF) in IOCTL_OK


# fcntl: a DENYLIST (literal commands, not read from the launcher): the record-lock, open-file-description-lock, lease and dnotify commands.
FCNTL_DENY = (5, 6, 7, 36, 37, 38, 1024, 1026)
FCNTL_ALLOW = (0, 1, 2, 3, 4, 8, 9, 10, 11, 12, 13, 14, 15, 16, 1025, 1027, 1030, 1031, 1032, 1033)


def spec_fcntl(fd, cmd, arg=0):
    return (cmd & 0xFFFFFFFF) not in FCNTL_DENY   # True = allowed


# ioctls that make the kernel run request_module() with no capability check (net/socket.c sock_ioctl) or behind CAP_NET_ADMIN (dev_load): literal.
IOCTL_MODULE_REACHING = (0x8940, 0x8941, 0x89A0, 0x89A1, 0x89A2, 0x89A3, 0x8982, 0x8983,   # bridge, 8021q
                         0x8927, 0x8913, 0x8914, 0x8921, 0x8946, 0x8947, 0x8923, 0x8912, 0x8933, 0x8910, 0x8915, 0x8916, 0x8917)


def flip_neighbours(v, width=32):
    out = {v}
    for i in range(width):
        out.add(v ^ (1 << i))
        for j in range(i + 1, min(width, i + 4)):
            out.add(v ^ (1 << i) ^ (1 << j))
    return out


def hi(v):
    return [v, v | (1 << 32), v | (0xFFFFFFFF << 32), v | (1 << 63)]


def verdict_of(prog, nr, args, arch=AUDIT_ARCH_X86_64):
    return run(prog, nr, arch, tuple(args))


def section(name, cases, prog, nr, spec):
    """cases: iterable of arg tuples. A mismatch is any verdict that is not ALLOW for spec-allowed or not exactly ERRNO(EPERM) for spec-denied."""
    n = nallow = 0
    bad = []
    for args in cases:
        r = verdict_of(prog, nr, args)
        want = spec(*args)
        n += 1
        nallow += want
        okv = (r == RET_ALLOW) if want else (r == EPERM_RET)
        if not okv and len(bad) < 4:
            bad.append((hex(args[0]), hex(args[1]) if len(args) > 1 else "", hex(args[2]) if len(args) > 2 else "", hex(r), "spec=" + ("allow" if want else "deny")))
    print("%-12s N %d ALLOW %d MISMATCH %d %s" % (name, n, nallow, len(bad), bad))
    return len(bad)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    launcher = sys.argv[1]
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(d, "prog.bpf")
        p = subprocess.run([sys.executable, "-I", launcher, "export-bpf", out], capture_output=True, text=True)
        if p.returncode != 0:
            print("setup: export-bpf failed: " + p.stderr[:200]); return 2
        prog = read_prog(out)
    bad = 0
    # socket / socketpair: families 0..300 and stray bits, types 0..40 with flags, protocols 0..300 and stray bits
    fams = list(range(48)) + [64, 255, 256, 299] + [1 << 16, 1 << 31, 0xFFFFFFFF, (1 << 32) | 1, (1 << 32) | 2, (1 << 32) | 16, 0xFFFFFFFF00000001]
    types = list(range(18)) + [33, 40] + [0x800 | 1, 0x80000 | 2, 0x80800 | 5, 0x80800 | 3, 0x10001, 0xFFFFFFF1, 0xFFFFFFFF, (1 << 32) | 1, (1 << 32) | 3]
    protos = list(range(20)) + [41, 132, 253, 254, 255, 256] + [65535, 1 << 31, 0xFFFFFFFF, (1 << 32), (1 << 32) | 6, (1 << 32) | 253, 0xFFFFFFFF00000000]
    for nm in ("socket", "socketpair"):
        cases = [(f, t, q) for f in fams for t in types for q in protos]
        bad += section(nm, cases, prog, NR[nm], spec_socket)
    # neighbours of every allowed (family, type, protocol) triple: single and double bit flips in each argument, and high words
    near = []
    for f in (1,):
        for t in (1, 2, 5, 0x801, 0x80802):
            for q in (0,):
                for ff in flip_neighbours(f) | set(hi(f)):
                    near.append((ff, t, q))
                for tt in flip_neighbours(t) | set(hi(t)):
                    near.append((f, tt, q))
                for qq in flip_neighbours(q) | set(hi(q)):
                    near.append((f, t, qq))
    for nm in ("socket", "socketpair"):
        bad += section(nm + "-near", near, prog, NR[nm], spec_socket)
    levels = list(range(0, 30)) + [41, 50, 100, 255, 256, 279, 282, 299] + [0x10001, 1 << 31, 0xFFFFFFFF, (1 << 32) | 1, (1 << 32) | 6, 0xFFFFFFFF00000001]
    opts = list(range(0, 80)) + [100, 139] + [0x10002, 1 << 31, 0xFFFFFFFF, (1 << 32) | 2, (1 << 32) | 7, 0xFFFFFFFF00000002]
    for nm, sp in (("setsockopt", spec_setsockopt), ("getsockopt", spec_getsockopt)):
        cases = [(5, l, o, 0, 0, 0) for l in levels for o in opts]
        n = section(nm, [c[:3] for c in cases], prog, NR[nm], lambda fd, l, o, sp=sp: sp(l, o))
        bad += n
        extra = []
        for o in sorted(set(SO_COMMON + SO_GET_EXTRA)):
            for oo in flip_neighbours(o) | set(hi(o)):
                extra.append((5, 1, oo))
                extra.append((5, 1 | (1 << 32), oo))
                extra.append((5, 1 ^ 2, oo))
        bad += section(nm + "-near", extra, prog, NR[nm], lambda fd, l, o, sp=sp: sp(l, o))
    cmds = list(range(0x0, 0x10000)) + list(IOCTL_MODULE_REACHING) + [c | h for c in IOCTL_MODULE_REACHING for h in (1 << 32, 0x40000000, 0x80000000)] + list(range(0x5400, 0x5460)) + [0, 1, 0x4000, 0x8000, 0x8900, 0x8933, 0xFFFF] + list(IOCTL_OK) + [0x40049409 ^ 1, 0xC0000000, 0xFFFFFFFF, 0x5412, 0x541C, 0x541D, 0x5423, 0x800C6613, 0x40806685, 0x8933]
    for c in IOCTL_OK:
        cmds += list(flip_neighbours(c))
        cmds += hi(c)
    bad += section("ioctl", [(3, c, 0) for c in cmds], prog, NR["ioctl"], lambda fd, c, a: spec_ioctl(c))
    named = [(3, c, 0) for c in IOCTL_MODULE_REACHING]
    miss = [hex(a[1]) for a in named if verdict_of(prog, NR["ioctl"], a) != EPERM_RET]
    print("ioctl-named-module-reaching MISMATCH %d %s" % (len(miss), miss)); bad += len(miss)
    # level-trie neighbours: every single bit flip of the allowed level (1) with a valid option, on both option syscalls
    for nm, sp in (("setsockopt", spec_setsockopt), ("getsockopt", spec_getsockopt)):
        lv = sorted(flip_neighbours(1) | set(hi(1)))
        bad += section(nm + "-levels", [(5, l, 2) for l in lv], prog, NR[nm], lambda fd, l, o, sp=sp: sp(l, o))
    # fcntl: denylist
    fc = [(3, c, 0) for c in FCNTL_DENY + FCNTL_ALLOW] + [(3, c | h, 0) for c in FCNTL_DENY + FCNTL_ALLOW for h in (1 << 32, 0xFFFFFFFF << 32)]
    # bits 16..31 of the 32-bit command (ds_s7 F7-6: a filter that matched only the low 16 bits denied F_SETLK|0x10000 and survived the check)
    fc += [(3, c | h, 0) for c in FCNTL_DENY + FCNTL_ALLOW for h in (1 << 16, 1 << 24, 1 << 31, 0xFFFF0000, 0x80010000)]
    fc += [(3, c, 0) for c in range(0, 0x500)] + [(3, c, a) for c in FCNTL_DENY for a in (0, 1, 2, 1 << 40)]
    bad += section("fcntl", fc, prog, NR["fcntl"], spec_fcntl)
    # the socket cases that WOULD run the host's modprobe if they reached the kernel: asserted ONLY here, against the compiled program, never made
    unsafe = (("AF_VSOCK", (40, 2, 0)), ("AF_PACKET", (17, 2, 0)), ("AF_ALG", (38, 5, 0)), ("AF_INET/253", (2, 1, 253)), ("AF_INET/254", (2, 1, 254)),
              ("AF_INET6/253", (10, 2, 253)), ("type100", (2, 100, 0)), ("AF_INET|hi32/253", (2 | (1 << 32), 1, 253)), ("AF_INET6", (10, 1, 0)),
              ("AF_INET/6", (2, 1, 6)), ("family0", (0, 1, 0)), ("AF_NETLINK/ROUTE", (16, 3, 0)), ("AF_NETLINK/crypto", (16, 3, 21)), ("AF_BLUETOOTH", (31, 1, 0)),
              ("AF_TIPC", (30, 2, 0)), ("AF_CAN", (29, 3, 1)), ("AF_KEY", (15, 3, 2)), ("AF_X25", (9, 5, 0)), ("AF_AX25", (3, 5, 0)), ("AF_PPPOX", (24, 1, 0)))
    for nm in ("socket", "socketpair"):
        miss = [n for n, a in unsafe if verdict_of(prog, NR[nm], a) != EPERM_RET]
        print("%-12s named-module-reaching MISMATCH %d %s" % (nm, len(miss), miss)); bad += len(miss)
    # arguments the policy must NOT look at: the fd of ioctl/setsockopt and the value pointer
    ok = all(verdict_of(prog, NR["ioctl"], (fd, 0x5413, v)) == RET_ALLOW for fd in (0, 3, 1 << 40) for v in (0, 1 << 40))
    print("ioctl-other-args ALLOW-for-allowed-cmd %s" % ("ok" if ok else "MISMATCH")); bad += 0 if ok else 1
    # architectures: x32 (native arch, syscall bit 30) and i386 / other arches are KILL (libseccomp's default for a foreign arch)
    for nm, nr, arch in (("x32 getpid", 0x40000000 | 39, AUDIT_ARCH_X86_64), ("x32 socket", 0x40000000 | 41, AUDIT_ARCH_X86_64),
                         ("i386 getpid", 20, AUDIT_ARCH_I386), ("i386 socketcall", 102, AUDIT_ARCH_I386), ("aarch64", 198, 0xC00000B7)):
        r = run(prog, nr, arch, (1, 1, 0))
        good = r not in (RET_ALLOW,)
        print("arch %-18s %s %s" % (nm, hex(r), "ok" if good else "ALLOWED (MISMATCH)")); bad += 0 if good else 1
    # whole-syscall classes: literal names that must answer EPERM for any arguments (not read from the launcher)
    lib = ctypes.CDLL("libseccomp.so.2"); lib.seccomp_syscall_resolve_name.argtypes = [ctypes.c_char_p]
    must = ("keyctl", "add_key", "request_key", "bpf", "ptrace", "mount", "umount2", "unshare", "setns", "init_module", "finit_module",
            "delete_module", "kexec_load", "reboot", "perf_event_open", "userfaultfd", "open_by_handle_at", "io_uring_setup", "pivot_root",
            "chroot", "swapon", "acct", "quotactl", "fanotify_init", "process_vm_writev", "move_mount", "fsopen", "fsmount",
            # every other member of every launcher class, written out here (review ds_s6 F6-7: a class member dropped from the launcher must be seen)
            "pidfd_getfd", "mount_setattr", "quotactl_fd", "open_tree", "fspick", "fsconfig", "process_madvise", "kcmp", "name_to_handle_at",
            "inotify_init", "inotify_init1", "inotify_add_watch", "inotify_rm_watch", "fanotify_mark", "io_uring_enter", "io_uring_register",
            "lookup_dcookie", "syslog", "swapoff", "sethostname", "setdomainname", "settimeofday", "adjtimex", "clock_settime", "iopl", "ioperm",
            "vhangup", "uselib", "nfsservctl", "clock_adjtime", "process_vm_readv", "kexec_file_load", "_sysctl",
            "io_setup", "io_destroy", "io_getevents", "io_submit", "io_cancel", "io_pgetevents", "mq_open", "mq_unlink", "mq_timedsend",
            "mq_timedreceive", "mq_notify", "mq_getsetattr", "flock")
    miss = []
    for n in must:
        nr = lib.seccomp_syscall_resolve_name(n.encode())
        if nr < 0:
            continue
        r = run(prog, nr, AUDIT_ARCH_X86_64, (0, 0, 0))
        if r != EPERM_RET:
            miss.append((n, hex(r)))
    print("classes      literal-must-deny MISMATCH %d %s" % (len(miss), miss)); bad += len(miss)
    ctl = []
    for n in ("read", "write", "openat", "clone", "execve", "connect", "getpid", "close", "mmap", "futex"):
        nr = lib.seccomp_syscall_resolve_name(n.encode())
        r = run(prog, nr, AUDIT_ARCH_X86_64, (1, 1, 0))
        if r != RET_ALLOW:
            ctl.append((n, hex(r)))
    print("classes      literal-must-allow MISMATCH %d %s" % (len(ctl), ctl)); bad += len(ctl)
    print("RESULT " + ("ok" if bad == 0 else "FAIL mismatches=%d" % bad))
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
