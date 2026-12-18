#!/usr/bin/env python3
"""fixture_launch.py - the pre-exec stage of scripts/lib/fixture_contain.sh (kernel facilities that are not mounts).

Purpose
  A bubblewrap sandbox built from an empty root closes the FILE SYSTEM and the NAMESPACED facilities (network, pid, ipc, uts,
  cgroup). Review rounds S2 and S3 showed that the escapes left are kernel facilities that are NOT a mount or not namespaced:
  the kernel keyring (shared with the host user; request_key runs a host usermode helper), core dumps (a host usermode helper),
  per-user kernel quotas, the terminal ioctls, and every syscall family that reaches the host outside the namespaces. Listing
  those one by one did not converge, so this stage closes them BY PROPERTY, before bwrap runs, in five steps:
    1  every file descriptor above 2 is closed;
    2  the process joins a NEW anonymous session keyring (the host session keyring is not inherited);
    3  RLIMIT_CORE is set to exactly 1 (soft and hard): the kernel does not run a pipe core_pattern helper for a limit of 1;
    4  a seccomp filter is built from the DENY CLASSES below (default allow; each class is a property of a kernel facility, not a
       list of mounts) and handed to bubblewrap with --seccomp;
    5  bubblewrap is exec'd: /usr/bin/bwrap with the arguments after `--`.
  The filter is a DENYLIST: a syscall that is not in a class below is allowed. That is a stated limit (KNOWN_UNCOVERED).

Usage
  fixture_launch.py run [--bwrap <absolute path>] -- <bwrap arguments...>
                                                     steps 1 to 5 (bubblewrap defaults to /usr/bin/bwrap); never returns on success;
                                                     exit 2 on a setup failure
  fixture_launch.py session-id                       print the serial of the caller's session keyring (decimal), -1 if none
  fixture_launch.py selfcheck                        exit 0 when the filter can be built here, 77 when libseccomp is unusable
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
# socket(2) and socketpair(2): the only address families a fixture needs are AF_UNIX (1), AF_INET (2) and AF_INET6 (10); every other
# family (netlink, packet, vsock, bluetooth, can, alg, ...) reaches a kernel subsystem that is not namespaced or is a host channel.
SOCKET_ALLOWED = (1, 2, 10)
SOCKET_FAMILY_RANGE = 64  # families 0..63 are denied unless allowed; the kernel's AF_MAX is below this (a larger value is EAFNOSUPPORT)
# ioctl(2) on the terminal: the command is the low 32 bits of the argument (the kernel's ioctl takes an unsigned int)
IOCTL_DENIED = (("TIOCSTI", 0x5412), ("TIOCLINUX", 0x541C), ("TIOCCONS", 0x541D))

# What this stage does NOT cover (closed list; the inventory repeats it). Everything not in a class above is allowed.
KNOWN_UNCOVERED = [
    "any syscall that is not in a class above (the filter is a denylist; a syscall added by a newer kernel is allowed)",
    "per-user kernel limits shared with the host: process count (RLIMIT_NPROC), open files, memory, CPU, and the disk space of the scratch volume",
    "reads of host information through /proc and /etc (the files are readable by the user; nothing there is meant to be secret)",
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
        for fam in range(SOCKET_FAMILY_RANGE):
            if fam not in SOCKET_ALLOWED:
                add(ACT_EPERM, nr, (ArgCmp(0, SCMP_CMP_MASKED_EQ, 0xFFFFFFFF, fam),))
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


def cmd_run(args):
    bwrap = BWRAP
    if args[:1] == ["--bwrap"] and len(args) >= 2:
        bwrap = args[1]; args = args[2:]
    if args[:1] != ["--"] or len(args) < 2 or not bwrap.startswith("/"):
        _die("usage: run [--bwrap <absolute path>] -- <bwrap arguments...>")
    bargs = args[1:]
    lib = _need_lib()
    # 1: no inherited descriptor above 2 (a caller descriptor must never reach the sandbox)
    os.closerange(3, 4096)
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
        os.execv(bwrap, [bwrap, "--seccomp", str(fd)] + bargs)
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
    print("CLASS socket-family :: AF_UNIX, AF_INET and AF_INET6 only; families 0..%d otherwise EPERM" % (SOCKET_FAMILY_RANGE - 1))
    print("CLASS tty-ioctl :: " + " ".join("%s=0x%x" % x for x in IOCTL_DENIED))
    for k in KNOWN_UNCOVERED:
        print("KNOWN_UNCOVERED " + k)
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
    cmds = {"run": cmd_run, "session-id": cmd_session_id, "selfcheck": cmd_selfcheck, "dump": cmd_dump, "child-test": cmd_child_test}
    if argv[1] not in cmds:
        _die("unknown command %r" % argv[1])
    sys.exit(cmds[argv[1]](argv[2:]) or 0)


if __name__ == "__main__":
    main(sys.argv)
