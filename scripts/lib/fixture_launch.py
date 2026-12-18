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
  The syscall filter is a DENYLIST of whole syscalls plus FIVE DEFAULT-DENY ARGUMENT POLICIES (socket, socketpair, setsockopt,
  getsockopt, ioctl): for those syscalls everything not named in an allow-list below is refused with EPERM, whatever the arguments are,
  known or not. They are exactly the syscalls through which an unprivileged process can hand the kernel a NAME or a NUMBER that the
  kernel resolves with request_module() (that is, runs the HOST's /sbin/modprobe as root, in the host's namespaces, and may load a
  module into the host kernel). REQUEST_MODULE_TRIGGERS below enumerates that class from the host's own module alias table
  (review ds_s4 F4-3, ds_s5 F5-1, structural round ds_s6); a syscall that is in no class and no policy is allowed (KNOWN_UNCOVERED).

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
                                                     each denied call (zero arguments, AF_UNIX sockets, /dev/null: nothing that can reach
                                                     request_module even unfiltered); refuses to run with capabilities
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
# DEFAULT-DENY ARGUMENT POLICIES (the class "a contained process makes the host run modprobe", closed by PROPERTY). A call is refused with
# EPERM unless its arguments are in the allow-list; a value that is not named can never slip through a gap (complement_rules builds the deny
# rules as the exact complement of the allowed set over the 32 bits the kernel reads). What the SUT's fixtures need was MEASURED, not assumed
# (strace -f of the whole contained run, docs/findings/fixture_containment_inventory.md): AF_UNIX stream sockets (the resolver's nscd probe),
# the terminal queries TCGETS2, TIOCGWINSZ and TIOCGPGRP, FIOCLEX, FIONBIO, FIONCLEX and FICLONE (cp's reflink attempt). AF_INET datagram sockets
# (glibc's resolver, which cannot reach anything in the empty network namespace) are NOT needed: git falls back to the host name; the call is
# refused and the lookup fails at once.
#   socket(2), socketpair(2): AF_UNIX (1), protocol 0, type SOCK_STREAM (1), SOCK_DGRAM (2) or SOCK_SEQPACKET (5) (low 4 bits: the kernel's
#                             SOCK_TYPE_MASK; the flag bits above are not part of the type). NOTHING else: no INET, INET6, NETLINK, PACKET, ALG, VSOCK,
#                             CAN, ... so no TCP, UDP, raw, netfilter, crypto or protocol-module socket can exist inside, whatever it is called.
#   setsockopt(2), getsockopt(2): level SOL_SOCKET (1) and an option in the lists below; every other level (SOL_IP, SOL_TCP, SOL_TLS, SOL_ALG,
#                             SOL_XFRM ...) and every other option (SO_ATTACH_FILTER/BPF, SO_BINDTODEVICE ...) is refused. AF_UNIX has no other level.
#   ioctl(2):                 the commands in IOCTL_ALLOWED and no other (this is what excludes TIOCSETD (tty-ldisc-N autoload), TIOCSTI, TIOCLINUX,
#                             TIOCCONS, the file-system encryption and verity commands (crypto algorithm names), the network interface commands ...).
# Every argument is compared as the 32-bit int the kernel reads (stray high bits are ignored here exactly as the kernel ignores them).
SOCKET_UNIX = 1
SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)
SOCKET_ALLOWED_TYPES = (1, 2, 5)  # STREAM, DGRAM, SEQPACKET (low 4 bits)
SOCKET_ALLOWED_PROTOCOLS = (0,)
SOCKET_TYPE_MASK = 0xF
SOL_SOCKET = 1
SETSOCKOPT_ALLOWED = (  # (name, SOL_SOCKET option): flow-control and timeout knobs that cannot name a module, a device or a program
    ("SO_REUSEADDR", 2), ("SO_SNDBUF", 7), ("SO_RCVBUF", 8), ("SO_KEEPALIVE", 9), ("SO_LINGER", 13), ("SO_REUSEPORT", 15), ("SO_PASSCRED", 16),
    ("SO_RCVTIMEO_OLD", 20), ("SO_SNDTIMEO_OLD", 21), ("SO_RCVTIMEO_NEW", 66), ("SO_SNDTIMEO_NEW", 67))
GETSOCKOPT_ALLOWED = SETSOCKOPT_ALLOWED + (("SO_TYPE", 3), ("SO_ERROR", 4), ("SO_PEERCRED", 17), ("SO_ACCEPTCONN", 30), ("SO_PROTOCOL", 38), ("SO_DOMAIN", 39))
IOCTL_ALLOWED = (  # (name, command): queries and flags that cannot select a module; FICLONE is cp's reflink attempt (no crypto, no module)
    ("TCGETS", 0x5401), ("TCSETS", 0x5402), ("TCSETSW", 0x5403), ("TCSETSF", 0x5404), ("TCGETS2", 0x802C542A), ("TCSETS2", 0x402C542B),
    ("TCSETSW2", 0x402C542C), ("TCSETSF2", 0x402C542D), ("TIOCGPGRP", 0x540F), ("TIOCGWINSZ", 0x5413), ("TIOCSWINSZ", 0x5414),
    ("TIOCGSID", 0x5429), ("FIONREAD", 0x541B), ("FIONBIO", 0x5421), ("FIONCLEX", 0x5450), ("FIOCLEX", 0x5451), ("FICLONE", 0x40049409))
# commands that are named in the tests and docs because each one is a known member of the class (all refused: they are in no allow-list)
IOCTL_NAMED_DENIED = (("TIOCSTI", 0x5412), ("TIOCLINUX", 0x541C), ("TIOCCONS", 0x541D), ("TIOCSETD", 0x5423),
                      ("FS_IOC_SET_ENCRYPTION_POLICY", 0x800C6613), ("FS_IOC_ENABLE_VERITY", 0x40806685), ("SIOCGIFINDEX", 0x8933))

# THE CLASS, ENUMERATED (review ds_s5 F5-1: a class decision, not another instance rule). `request_module()` is the ONLY way an unprivileged
# process makes the kernel run the host's modprobe. The strings it is called with are the alias prefixes in the host's module alias table
# (measured: awk '/^alias/{print $2}' /lib/modules/$(uname -r)/modules.alias | sed 's/[-_:*0-9a-fA-F]*$//'). A prefix is reachable only through a
# syscall that carries a name or a number. Each row: (id, alias prefix, how an unprivileged process reaches it, state, the mechanism that closes it).
# state CLOSED = a mechanism of this stage refuses the call (CLASS / POLICY / CAPABILITY name a mechanism that the tests assert exists);
# state OPEN-HOST = reachable only on a host configured in a particular way; state RESIDUAL = not closed, accepted explicitly (see RESIDUAL_ACCEPTANCE).
REQUEST_MODULE_TRIGGERS = [
    ("T01", "net-pf-N, net-pf-N-proto-P, -type-T", "socket(2) / socketpair(2) with an unregistered family, protocol or type", "CLOSED", "POLICY socket"),
    ("T02", "crypto-ALG", "setsockopt TCP_AO_ADD_KEY / TCP_MD5SIG with an algorithm name (needs a TCP socket)", "CLOSED", "POLICY socket+setsockopt"),
    ("T03", "crypto-ALG", "AF_ALG socket bind (salg_name)", "CLOSED", "POLICY socket"),
    ("T04", "crypto-ALG, key-type", "add_key / request_key / keyctl with a type or algorithm", "CLOSED", "CLASS keyring"),
    ("T05", "crypto-ALG", "FS_IOC_SET_ENCRYPTION_POLICY, FS_IOC_ADD_ENCRYPTION_KEY, FS_IOC_ENABLE_VERITY on a file system that has the feature", "CLOSED", "POLICY ioctl"),
    ("T06", "tty-ldisc-N", "ioctl TIOCSETD on the sandbox's own pty (where dev.tty.ldisc_autoload=1, the kernel default)", "CLOSED", "POLICY ioctl"),
    ("T07", "netdev-NAME, MODNAME", "SIOC* interface ioctls and SO_BINDTODEVICE (dev_load; guarded by CAP_NET_ADMIN / CAP_SYS_MODULE, also refused here)", "CLOSED", "POLICY ioctl+setsockopt"),
    ("T08", "ipt_X, ip6t_X, xt_X, nf-*, nft-*, nfct-*", "netfilter get/setsockopt on an IP socket or nfnetlink", "CLOSED", "POLICY socket+setsockopt"),
    ("T09", "rtnl-*, genl-*, net-pf-16-*", "AF_NETLINK sockets and messages (tc, link, xfrm, crypto_user)", "CLOSED", "POLICY socket"),
    ("T10", "tcp-ulp-NAME", "setsockopt TCP_ULP (tls, mptcp); needs a TCP socket", "CLOSED", "POLICY socket+setsockopt"),
    ("T11", "fs-TYPE", "mount / fsopen / fspick / move_mount with a file-system type", "CLOSED", "CLASS namespace-and-mount"),
    ("T12", "can-*, ppp-*, bt-*, sound-*", "AF_CAN / AF_BLUETOOTH sockets, /dev/ppp, /dev/snd", "CLOSED", "POLICY socket + CAPABILITY (no device node: mknod needs CAP_MKNOD)"),
    ("T13", "char-major-A-B, block-major-A, devname:*", "open of a character or block device node whose driver is not loaded", "CLOSED", "CAPABILITY (the sandbox has only the six --dev nodes and a pty; mknod needs CAP_MKNOD, dropped)"),
    ("T14", "(module load by name)", "init_module / finit_module / delete_module", "CLOSED", "CLASS system-administration"),
    ("T15", "(bpf program types, perf PMUs, io_uring, userfaultfd)", "bpf / perf_event_open / io_uring_* / userfaultfd", "CLOSED", "CLASS kernel-instrumentation"),
    ("T16", "binfmt-XXXX", "execve of a file whose first bytes are no known format (measured on this kernel: ENOEXEC, 0 modprobe runs)", "OPEN-HOST", "none: a host kernel that still autoloads binfmt would run modprobe; see RESIDUAL_ACCEPTANCE R2"),
    ("T17", "(any other request_module call site in a syscall that is in no class and no policy)", "a syscall the tables above do not know", "RESIDUAL", "none: see RESIDUAL_ACCEPTANCE R1"),
]
RESIDUAL_ACCEPTANCE = [
    ("R1", "the filter is a denylist of whole syscalls: a syscall outside CLASSES and the five policies is allowed, and this table cannot prove that none of them has a request_module call site; "
           "a default-deny filter over ALL syscalls cannot be derived from the SUT (the set depends on the python, git and coreutils versions on the host)"),
    ("R2", "binfmt autoload (T16): execve cannot be argument-filtered by file content. Measured here: not a trigger (ENOEXEC, 0 modprobe runs); a host kernel that autoloads binfmt would run the host's modprobe for a name that does not exist"),
]
MECHANISMS = ("CLASS", "POLICY", "CAPABILITY")  # the words a CLOSED row may name; the tests assert each named class and policy exists

# What this stage does NOT cover (closed list; the inventory repeats it). Everything not in a class above is allowed.
KNOWN_UNCOVERED = [
    "any syscall that is not in a class above and not one of the five default-deny policies (the filter is a denylist of whole syscalls; a syscall added by a newer kernel is allowed; RESIDUAL_ACCEPTANCE R1)",
    "execve autoload of a binary format (binfmt-XXXX): not a trigger on the measured kernel, not filterable by file content (RESIDUAL_ACCEPTANCE R2)",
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


M = SCMP_CMP_MASKED_EQ
FULL32 = 0xFFFFFFFF


def socket_rules():
    """Deny rules of the socket/socketpair policy as data: a list of rules, each a tuple of (arg index, op, mask, datum) that must ALL match
    (libseccomp's AND; one comparison per argument). A call is denied when ANY rule matches. Every compare is a MASKED_EQ on the low 32 bits."""
    rules = []
    for mask, datum in complement_rules(SOCKET_ALLOWED_FAMILIES, 32):  # family: only AF_UNIX
        rules.append(((0, M, mask, datum),))
    for mask, datum in complement_rules(SOCKET_ALLOWED_TYPES, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)
        rules.append(((1, M, mask, datum),))
    for mask, datum in complement_rules(SOCKET_ALLOWED_PROTOCOLS, 32):  # protocol
        rules.append(((2, M, mask, datum),))
    return rules


def sockopt_rules(allowed):
    """setsockopt/getsockopt: level (arg 1) must be SOL_SOCKET and the option (arg 2) one of `allowed` (a list of (name, number))."""
    rules = []
    for mask, datum in complement_rules((SOL_SOCKET,), 32):
        rules.append(((1, M, mask, datum),))
    for mask, datum in complement_rules([n for _name, n in allowed], 32):
        rules.append(((2, M, mask, datum),))
    return rules


def ioctl_rules():
    """ioctl: the command (arg 1, the low 32 bits) must be in IOCTL_ALLOWED."""
    return [((1, M, mask, datum),) for mask, datum in complement_rules([c for _n, c in IOCTL_ALLOWED], 32)]


def policies():
    """syscall name -> deny rules (a call that matches no rule is allowed). Five syscalls; the data is what the model check reads."""
    sock = socket_rules()
    return {"socket": sock, "socketpair": sock, "setsockopt": sockopt_rules(SETSOCKOPT_ALLOWED),
            "getsockopt": sockopt_rules(GETSOCKOPT_ALLOWED), "ioctl": ioctl_rules()}


def model_denied(rules, args):
    """Pure model of a rule set (no system call): True when ANY rule matches the arguments (64-bit values; missing ones are 0)."""
    args = tuple(args) + (0,) * (6 - len(args))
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
    for n, rules in sorted(policies().items()):
        nr = lib.seccomp_syscall_resolve_name(n.encode())
        if nr < 0:
            raise RuntimeError("syscall %s is unknown to libseccomp" % n)
        for cmps in rules:
            add(ACT_EPERM, nr, tuple(ArgCmp(*c) for c in cmps))
        resolved.append(("policy-" + n, n, nr))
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
    pol = policies()
    print("POLICY socket :: DEFAULT-DENY: AF_UNIX only, protocol 0, type STREAM|DGRAM|SEQPACKET; everything else EPERM (%d rules; also socketpair)" % len(pol["socket"]))
    print("POLICY setsockopt :: DEFAULT-DENY: level SOL_SOCKET and one of " + " ".join("%s=%d" % x for x in SETSOCKOPT_ALLOWED) + "; everything else EPERM (%d rules)" % len(pol["setsockopt"]))
    print("POLICY getsockopt :: DEFAULT-DENY: level SOL_SOCKET and one of " + " ".join("%s=%d" % x for x in GETSOCKOPT_ALLOWED) + "; everything else EPERM (%d rules)" % len(pol["getsockopt"]))
    print("POLICY ioctl :: DEFAULT-DENY: only " + " ".join("%s=0x%x" % x for x in IOCTL_ALLOWED) + "; everything else EPERM (%d rules)" % len(pol["ioctl"]))
    for r in REQUEST_MODULE_TRIGGERS:
        print("TRIGGER %s %s :: %s :: %s :: %s" % (r[0], r[3], r[1], r[2], r[4]))
    for r in RESIDUAL_ACCEPTANCE:
        print("RESIDUAL %s %s" % r)
    for k in KNOWN_UNCOVERED:
        print("KNOWN_UNCOVERED " + k)
    return 0


def cmd_export_bpf(args):
    """Write the compiled program to a file WITHOUT loading it (the model check reads it)."""
    if len(args) != 1:
        _die("usage: export-bpf <file>")
    lib = _need_lib()
    ctx, resolved, _absent = build(lib)
    fd = os.open(args[0], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    if lib.seccomp_export_bpf(ctx, fd) != 0:
        _die("seccomp_export_bpf failed")
    os.close(fd)
    print("exported %d bytes, %d syscalls" % (os.path.getsize(args[0]), len(resolved)))
    return 0


def cmd_policy_sweep(_args):
    """Print `ALLOW family type protocol` for the socket policy over a grid, from the rule data (a pure model: no system call is made),
    then the deny and allow totals. The grid has families 0..255 and large ones (also with stray high bits), types 0..31 and protocols 0..255."""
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


def _res(r, e, ok="OK"):
    return errno.errorcode.get(e, e) if e else ok


def cmd_child_test(args):
    """Make each denied call and print `NAME result`. Every call is one that cannot reach request_module even UNFILTERED: zero arguments
    for the whole-syscall classes, AF_UNIX sockets only, ioctls on /dev/null. Refuses to run with any capability: run it inside
    `bwrap --cap-drop ALL`, or as an ordinary user. `--control` makes the same calls without the filter (the calls that could reach a module
    when unfiltered are skipped) so a result is shown to come from the filter and not from the kernel."""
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
    nrs = {n: lib.seccomp_syscall_resolve_name(n.encode()) for n in ("socket", "socketpair", "setsockopt", "getsockopt", "ioctl")}
    for cls, name, nr in resolved:
        if cls.startswith("policy-"):
            continue
        if control and name not in SAFE_UNFILTERED:
            print("%s SKIPPED" % name); continue
        r = sc(ctypes.c_long(nr), *zero)
        e = ctypes.get_errno() if r < 0 else 0
        if r >= 0 and name in ("inotify_init", "inotify_init1"):
            os.close(r)
        print("%s %s" % (name, _res(r, e, "OK(%d)" % r)))

    def sk(nm, nr, a, safe):  # one socket()/socketpair() call; `safe` = harmless even unfiltered (AF_UNIX with an in-range protocol)
        if control and not safe:
            print("%s(%s) SKIPPED" % (("socket" if nr == nrs["socket"] else "socketpair"), nm)); return
        pair = (ctypes.c_int * 2)()
        extra = [ctypes.cast(pair, ctypes.c_void_p).value] if nr == nrs["socketpair"] else []
        r = sc(ctypes.c_long(nr), *[ctypes.c_long(x) for x in a], *[ctypes.c_long(x) for x in extra])
        e = ctypes.get_errno() if r < 0 else 0
        if r >= 0:
            for fd in ((r,) if nr == nrs["socket"] else (pair[0], pair[1])):
                os.close(fd)
        print("%s(%s) %s" % (("socket" if nr == nrs["socket"] else "socketpair"), nm, _res(r, e)))

    # (name, (family, type, protocol), harmless-when-unfiltered). The unsafe ones are skipped in the control run: unfiltered the kernel would
    # run the host's modprobe (253 and 254 are experimentation protocol numbers and type 100 is no type: no module answers, but modprobe runs)
    cases = (("AF_NETLINK", (16, 2, 0), True), ("AF_VSOCK", (40, 2, 0), False), ("AF_PACKET", (17, 2, 0), False), ("AF_ALG", (38, 5, 0), False),
             ("AF_UNIX", (1, 1, 0), True), ("AF_UNIX,DGRAM", (1, 2, 0), True), ("AF_UNIX,SEQPACKET", (1, 5, 0), True),
             ("AF_UNIX,STREAM|CLOEXEC|NONBLOCK", (1, 1 | 0x80000 | 0x800, 0), True),
             ("AF_INET", (2, 1, 0), True), ("AF_INET6", (10, 1, 0), True), ("AF_INET,DGRAM,UDP", (2, 2, 17), True),
             ("AF_INET,STREAM,253", (2, 1, 253), False), ("AF_INET,STREAM,254", (2, 1, 254), False), ("AF_INET6,DGRAM,253", (10, 2, 253), False),
             ("AF_INET,type100,0", (2, 100, 0), False), ("AF_UNIX,STREAM,253", (1, 1, 253), True), ("AF_UNIX,STREAM,1", (1, 1, 1), True),
             ("AF_UNIX,RAW,0", (1, 3, 0), True), ("AF_UNIX,type10,0", (1, 10, 0), True),
             ("AF_NETLINK|hi32", (16 | (1 << 32), 2, 0), True), ("AF_INET|hi32", (2 | (1 << 32), 1, 253), False))
    for nm, a, safe in cases:
        sk(nm, nrs["socket"], a, safe)
    for nm, a, safe in cases:  # socketpair gets the SAME policy (review ds_s5 F5-2: it had no caller anywhere)
        sk(nm, nrs["socketpair"], a, safe)
    # setsockopt / getsockopt on an AF_UNIX socket (no module is reachable with these arguments even unfiltered: AF_UNIX has only SOL_SOCKET)
    s = sc(ctypes.c_long(nrs["socket"]), ctypes.c_long(1), ctypes.c_long(1), ctypes.c_long(0))
    if s < 0 and not control:
        _die("child-test: cannot create the AF_UNIX socket the option legs need (errno %d)" % ctypes.get_errno())
    val = ctypes.c_int(1)
    ln = ctypes.c_uint(4)
    for nm, lvl, opt in (("SO_REUSEADDR", 1, 2), ("SO_SNDBUF", 1, 7), ("SO_KEEPALIVE", 1, 9), ("SO_ATTACH_FILTER", 1, 26), ("SO_BINDTODEVICE", 1, 25),
                         ("SO_MARK", 1, 36), ("TCP_AO_ADD_KEY", 6, 38), ("TCP_MD5SIG", 6, 14), ("TCP_ULP", 6, 31), ("TCP_CONGESTION", 6, 13),
                         ("SOL_TLS", 282, 1), ("SOL_ALG", 279, 1), ("SOL_IP", 0, 1), ("SOL_IPV6", 41, 1), ("level0x10001", 0x10001, 2),
                         ("SO_REUSEADDR|hi32", 1 | (1 << 32), 2), ("level1,opt|hi32", 1, 2 | (1 << 32)), ("TCP_AO|hi32", 6 | (1 << 32), 38)):
        r = sc(ctypes.c_long(nrs["setsockopt"]), ctypes.c_long(s), ctypes.c_long(lvl), ctypes.c_long(opt), ctypes.c_long(ctypes.addressof(val)), ctypes.c_long(4))
        e = ctypes.get_errno() if r < 0 else 0
        print("setsockopt(%s) %s" % (nm, _res(r, e)))
    buf = ctypes.create_string_buffer(64)
    for nm, lvl, opt in (("SO_SNDBUF", 1, 7), ("SO_TYPE", 1, 3), ("SO_ERROR", 1, 4), ("SO_PEERSEC", 1, 31), ("SO_BINDTODEVICE", 1, 25),
                         ("TCP_CONGESTION", 6, 13), ("TCP_ULP", 6, 31), ("TCP_AO_GET_KEYS", 6, 41), ("SOL_ALG", 279, 1), ("SO_SNDBUF|hi32", 1 | (1 << 32), 7)):
        ln = ctypes.c_uint(64)
        r = sc(ctypes.c_long(nrs["getsockopt"]), ctypes.c_long(s), ctypes.c_long(lvl), ctypes.c_long(opt), ctypes.c_long(ctypes.addressof(buf)), ctypes.c_long(ctypes.addressof(ln)))
        e = ctypes.get_errno() if r < 0 else 0
        print("getsockopt(%s) %s" % (nm, _res(r, e)))
    if s >= 0:
        os.close(s)
    # ioctl on /dev/null: the filter answers EPERM before the driver can answer ENOTTY; an allowed command answers the driver's own errno
    fd = os.open("/dev/null", os.O_RDWR)
    ioctl = lib_ioctl()
    for nm, cmd in IOCTL_NAMED_DENIED + IOCTL_ALLOWED:
        for hi in (0, 1 << 32):  # the kernel reads the command as an unsigned int: the upper 32 bits must not change the verdict
            r = ioctl(fd, ctypes.c_ulong(cmd | hi), ctypes.c_void_p(0))  # a null argument: even unfiltered, /dev/null answers ENOTTY, never a module
            e = ctypes.get_errno() if r < 0 else 0
            print("ioctl(%s%s) %s" % (nm, "|hi32" if hi else "", _res(r, e)))
    os.close(fd)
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
        _die("usage: fixture_launch.py run -- <bwrap args...> | selfcheck | dump | child-test [--control] | export-bpf <file> | policy-sweep")
    cmds = {"run": cmd_run, "session-id": cmd_session_id, "selfcheck": cmd_selfcheck, "policy-sweep": cmd_policy_sweep, "dump": cmd_dump,
            "child-test": cmd_child_test, "export-bpf": cmd_export_bpf}
    if argv[1] not in cmds:
        _die("unknown command %r" % argv[1])
    sys.exit(cmds[argv[1]](argv[2:]) or 0)


if __name__ == "__main__":
    main(sys.argv)
