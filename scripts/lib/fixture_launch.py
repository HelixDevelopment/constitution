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
  getsockopt, ioctl) and ONE DENYLIST ARGUMENT POLICY (fcntl: the lock, lease and directory-notification commands): for the five
  everything not named in an allow-list below is refused with EPERM, whatever the arguments are,
  known or not. They are exactly the syscalls through which an unprivileged process can hand the kernel a NAME or a NUMBER that the
  kernel resolves with request_module() (that is, runs the HOST's /sbin/modprobe as root, in the host's namespaces, and may load a
  module into the host kernel). REQUEST_MODULE_TRIGGERS below enumerates that class from the host's own module alias table AND from the kernel's call sites
  (review ds_s4 F4-3, ds_s5 F5-1, structural round ds_s6, ds_s6 F6-3); a syscall that is in no class and no policy is allowed
  (KNOWN_UNCOVERED, which is derived from the kernel's per-user and system-wide counters, not typed from memory).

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
                                                     each denied call. EVERY call it makes is KERNEL-SAFE (see KERNEL_SAFE below): one the
                                                     kernel answers WITHOUT a module lookup and without a host-visible side effect even
                                                     when NO filter is loaded, so a regression of the filter cannot make this command run
                                                     the host's modprobe. Calls that are only safe because the filter denies them (an
                                                     unregistered family, protocol or ioctl that names a module) are NOT made here: the
                                                     pure model check (tests/fixtures/bpf_model_check.py) covers them. Refuses to run with
                                                     capabilities; the tests run it inside bubblewrap anyway (defence in depth)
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
    ("async-io-and-mq-budgets", "a SYSTEM-WIDE counter (fs.aio-nr: io_setup contexts) and a PER-USER byte budget (RLIMIT_MSGQUEUE: POSIX message queues, accounted to the user even across ipc namespaces) that the host's own processes draw on (ds_s6 F6-2, measured)",
     ["io_setup", "io_destroy", "io_getevents", "io_submit", "io_cancel", "io_pgetevents", "mq_open", "mq_unlink", "mq_timedsend",
      "mq_timedreceive", "mq_notify", "mq_getsetattr"]),
    ("shared-inode-locks", "an advisory lock on an inode the sandbox shares with the host (every file bound from the host, the caller's gate file, /usr, /etc) blocks or signals the host's own processes; flock is the whole-syscall member, the fcntl lock, lease and directory-notification commands are in FCNTL_DENIED (ds_s6 F6-2, measured)",
     ["flock"]),
    ("anonymous-shared-memory", "memory that no process's RSS owns and that the OOM killer therefore cannot attribute to a writer: memfd files and SysV shared-memory segments (a segment survives its last attach, `nattch 0`) are charged to the caller's memory cgroup and stay until the sandbox's ipc namespace or fd table dies (ds_s8 F8-2, measured: 64 MiB each raised host Shmem by 64.5 and 65.8 MiB). POSIX shared memory is a file in /dev/shm and is bounded by that tmpfs's size instead",
     ["memfd_create", "memfd_secret", "shmget", "shmat", "shmctl", "shmdt"]),
    ("namespace-and-mount", "creating or entering namespaces, and changing the mount tree, are not needed after the sandbox is built",
     ["unshare", "setns", "mount", "umount2", "pivot_root", "chroot", "move_mount", "open_tree", "fsopen", "fsconfig", "fsmount",
      "fspick", "mount_setattr"]),
    ("system-administration", "machine-wide state: boot, modules, swap, accounting, quota, kernel log, clocks, host names, io privilege",
     ["reboot", "kexec_load", "kexec_file_load", "init_module", "finit_module", "delete_module", "swapon", "swapoff", "acct",
      "quotactl", "quotactl_fd", "syslog", "settimeofday", "clock_settime", "clock_adjtime", "adjtimex", "sethostname",
      "setdomainname", "iopl", "ioperm", "vhangup", "nfsservctl", "_sysctl", "uselib"]),
]
# DEFAULT-DENY ARGUMENT POLICIES (the class "a contained process makes the host run modprobe"). For the five syscalls below a call is refused
# with EPERM unless its arguments are in the allow-list; a value that is not named can never slip through a gap (complement_rules builds the
# deny rules as the exact complement of the allowed set over the 32 bits the kernel reads). What this closes is the SET OF ARGUMENT VALUES of
# those five syscalls; it does not make the filter default-deny over syscalls (see R1) and it proves nothing about a request_module call site
# that is reached through a syscall outside the five (the table below lists the call sites that were found, T17 is the rest). What the SUT's fixtures need was MEASURED, not assumed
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
                      ("FS_IOC_SET_ENCRYPTION_POLICY", 0x800C6613), ("FS_IOC_ENABLE_VERITY", 0x40806685), ("SIOCGIFINDEX", 0x8933),
                      # the ioctls whose kernel path calls request_module() WITH NO CAPABILITY CHECK, on any socket including AF_UNIX
                      # (torvalds/linux master net/socket.c sock_ioctl: br_ioctl_call -> request_module("bridge"), SIOCGIFVLAN/SIOCSIFVLAN ->
                      # request_module("8021q")); derived by reading that function, not from the alias table (ds_s6 F6-3)
                      ("SIOCGIFBR", 0x8940), ("SIOCSIFBR", 0x8941), ("SIOCBRADDBR", 0x89A0), ("SIOCBRDELBR", 0x89A1), ("SIOCBRADDIF", 0x89A2),
                      ("SIOCBRDELIF", 0x89A3), ("SIOCGIFVLAN", 0x8982), ("SIOCSIFVLAN", 0x8983),
                      # the interface-name ioctls that reach dev_load() (netdev-NAME / MODNAME) behind capable(CAP_NET_ADMIN / CAP_SYS_MODULE)
                      ("SIOCGIFHWADDR", 0x8927), ("SIOCGIFFLAGS", 0x8913), ("SIOCSIFFLAGS", 0x8914), ("SIOCGIFMTU", 0x8921), ("SIOCETHTOOL", 0x8946),
                      ("SIOCGMIIPHY", 0x8947), ("SIOCSIFNAME", 0x8923), ("SIOCGIFCONF", 0x8912))
# fcntl: a DENYLIST of commands (fcntl has many harmless commands that libc and every tool use, so a default-deny policy is not applied here).
# The members are the commands that act on an inode or directory the sandbox SHARES with the host (ds_s6 F6-2, measured: a host `flock -n` failed
# and a host O_NONBLOCK open got EAGAIN while the sandbox held a lease; dnotify delivered 6 events although inotify is denied).
SIGPENDING_CAP = 1024   # pending signals the sandbox may add to the caller's per-user count (the host default is ~123000)
FCNTL_DENIED = (("F_GETLK", 5), ("F_SETLK", 6), ("F_SETLKW", 7), ("F_OFD_GETLK", 36), ("F_OFD_SETLK", 37), ("F_OFD_SETLKW", 38),
                ("F_SETLEASE", 1024), ("F_NOTIFY", 1026))

# THE CLASS, ENUMERATED TWO WAYS (review ds_s5 F5-1, ds_s6 F6-3). `request_module()` is the ONLY way an unprivileged process makes the kernel run
# the host's modprobe. (1) FROM THE ALIAS TABLE: most of the strings it is called with are the alias prefixes in the host's module alias table
# (measured: awk '/^alias/{print $2}' /lib/modules/$(uname -r)/modules.alias | sed 's/[-_:*0-9a-fA-F]*$//'); a prefix is reachable only through a
# syscall that carries a name or a number. (2) FROM THE CALL SITES: some call sites pass a LITERAL module name that is in no alias prefix
# (request_module("bridge") in br_ioctl_call, request_module("8021q") in sock_ioctl) or pass a name that is not an alias at all; the alias table
# cannot see them, so they were enumerated by reading the kernel source of the syscall path (torvalds/linux master net/socket.c, net/core/dev_ioctl.c;
# the Ubuntu 7.0.0-48 source of this host was NOT read: UNCONFIRMED for that exact build). Each row: (id, alias prefix, how an unprivileged process reaches it, state, the mechanism that closes it).
# state CLOSED = a mechanism of this stage refuses the call (CLASS / POLICY / CAPABILITY name a mechanism that the tests assert exists);
# state OPEN-HOST = reachable only on a host configured in a particular way; state RESIDUAL = not closed, accepted explicitly (see RESIDUAL_ACCEPTANCE).
REQUEST_MODULE_TRIGGERS = [
    ("T01", "net-pf-N, net-pf-N-proto-P, -type-T", "socket(2) / socketpair(2) with an unregistered family, protocol or type", "CLOSED", "POLICY socket"),
    ("T02", "crypto-ALG", "setsockopt TCP_AO_ADD_KEY / TCP_MD5SIG with an algorithm name (needs a TCP socket)", "CLOSED", "POLICY socket+setsockopt"),
    ("T03", "crypto-ALG", "AF_ALG socket bind (salg_name)", "CLOSED", "POLICY socket"),
    ("T04", "crypto-ALG, key-type", "add_key / request_key / keyctl with a type or algorithm", "CLOSED", "CLASS keyring"),
    ("T05", "crypto-ALG", "FS_IOC_SET_ENCRYPTION_POLICY, FS_IOC_ADD_ENCRYPTION_KEY, FS_IOC_ENABLE_VERITY on a file system that has the feature", "CLOSED", "POLICY ioctl"),
    ("T06", "tty-ldisc-N", "ioctl TIOCSETD on the sandbox's own pty (where dev.tty.ldisc_autoload=1, the kernel default)", "CLOSED", "POLICY ioctl"),
    ("T07", "netdev-NAME, MODNAME", "SIOC* interface-name ioctls (dev_load(): request_module only behind capable(CAP_NET_ADMIN) / capable(CAP_SYS_MODULE) in the INITIAL user namespace, which this process never holds; refused here as well) and SO_BINDTODEVICE", "CLOSED", "POLICY ioctl+setsockopt"),
    ("T07b", "bridge, 8021q (literal names, in no alias prefix)", "SIOCGIFBR, SIOCSIFBR, SIOCBRADDBR, SIOCBRDELBR, SIOCBRADDIF, SIOCBRDELIF (bridge) and SIOCGIFVLAN, SIOCSIFVLAN (8021q) on ANY socket including AF_UNIX: sock_ioctl calls request_module with NO capability check", "CLOSED", "POLICY ioctl"),
    ("T08", "ipt_X, ip6t_X, xt_X, nf-*, nft-*, nfct-*", "netfilter get/setsockopt on an IP socket or nfnetlink", "CLOSED", "POLICY socket+setsockopt"),
    ("T09", "rtnl-*, genl-*, net-pf-16-*", "AF_NETLINK sockets and messages (tc, link, xfrm, crypto_user)", "CLOSED", "POLICY socket"),
    ("T10", "tcp-ulp-NAME", "setsockopt TCP_ULP (tls, mptcp); needs a TCP socket", "CLOSED", "POLICY socket+setsockopt"),
    ("T11", "fs-TYPE", "mount / fsopen / fspick / move_mount with a file-system type", "CLOSED", "CLASS namespace-and-mount"),
    ("T12", "can-*, ppp-*, bt-*, sound-*", "AF_CAN / AF_BLUETOOTH sockets, /dev/ppp, /dev/snd", "CLOSED", "POLICY socket + CAPABILITY (no device node: mknod needs CAP_MKNOD)"),
    ("T13", "char-major-A-B, block-major-A, devname:*", "open of a character or block device node whose driver is not loaded", "CLOSED", "CAPABILITY (the sandbox has only the six --dev nodes and a pty; mknod needs CAP_MKNOD, dropped)"),
    ("T14", "(module load by name)", "init_module / finit_module / delete_module", "CLOSED", "CLASS system-administration"),
    ("T15", "(bpf program types, perf PMUs, io_uring, userfaultfd)", "bpf / perf_event_open / io_uring_* / userfaultfd", "CLOSED", "CLASS kernel-instrumentation"),
    ("T16", "binfmt-XXXX", "execve of a file whose first bytes are no known format (measured on this kernel: ENOEXEC, 0 modprobe runs)", "OPEN-HOST", "none: a host kernel that still autoloads binfmt would run modprobe; see RESIDUAL_ACCEPTANCE R2"),
    ("T17", "(any other request_module call site in a syscall that is in no class and no policy)", "a syscall the tables above do not know; an fscrypt/verity-style OPEN of an already-encrypted file that needs a not-yet-loaded algorithm is a member (the open is not filterable by argument)", "RESIDUAL", "none: see RESIDUAL_ACCEPTANCE R1"),
]
RESIDUAL_ACCEPTANCE = [
    ("R1", "the filter is a denylist of whole syscalls: a syscall outside CLASSES and the five policies is allowed, and this table cannot prove that none of them has a request_module call site; "
           "a default-deny filter over ALL syscalls cannot be derived from the SUT (the set depends on the python, git and coreutils versions on the host)"),
    ("R2", "binfmt autoload (T16): execve cannot be argument-filtered by file content. Measured here: not a trigger (ENOEXEC, 0 modprobe runs); a host kernel that autoloads binfmt would run the host's modprobe for a name that does not exist"),
]
MECHANISMS = ("CLASS", "POLICY", "CAPABILITY")  # the words a CLOSED row may name; the tests assert each named class and policy exists

# What this stage does NOT cover. DERIVED BY ENUMERATION, not typed from memory (ds_s6 F6-2): (a) the kernel's accounting objects that a sandboxed
# process shares with the host are the fields of struct user_struct / struct ucounts (processes, sigpending, epoll_watches, mq_bytes, locked_shm,
# unix_inflight, pipe_bufs, the inotify and fanotify counts, the namespace counts) plus the system-wide counters under /proc/sys/fs (aio-nr,
# file-nr, inode-nr, nr_open ...); (b) the inodes the sandbox shares with the host (every bound path). Each member is either CLOSED (named
# here with its mechanism), OPEN (named in KNOWN_UNCOVERED with its measurement) or UNCONFIRMED (named, not measured). Everything not in a class
# above is allowed. The list is closed only in the sense that every member of (a) and (b) above that this file's author enumerated appears in
# CLOSED_SHARED or KNOWN_UNCOVERED (ds_s7 F7-4: three members were missing from the first version; they are rows below, each with its status).
CLOSED_SHARED = [
    ("inotify instances and watches (ucounts)", "CLASS fs-notification"),
    ("fanotify listeners and marks", "CLASS fs-notification"),
    ("dnotify directory registrations (fcntl F_NOTIFY)", "FCNTL_DENIED"),
    ("memfd files and SysV shared memory (tmpfs-class pages in no process's RSS)", "CLASS anonymous-shared-memory (round 4 of the item): EPERM for memfd_create, memfd_secret, shmget, shmat, shmctl, shmdt; the live leg memfd/shm probes assert EPERM inside the sandbox and the model check lists each name. Before the change both worked and raised host Shmem (reviewer measurement ds_s8, ev/legs/memfd64.* and ev/legs/shm64.*)"),
    ("POSIX shared memory (a file in /dev/shm)", "bounded by the 32 MiB /dev/shm tmpfs (probe: statvfs; effect leg: write stops at ENOSPC)"),
    ("every memory page the sandbox owns that the OOM killer cannot attribute to a process (tmpfs files the sandbox writes, pipe buffers, the scratch dir on a tmpfs)", "fixture_contain.sh runs the sandbox in its OWN transient systemd user scope with MemoryMax (default 2048 MiB, HELIX_FIXTURE_MEMMAX_MIB) and MemorySwapMax=0 when the host provides one: pages are charged to the scope, so a runaway is OOM-killed INSIDE the scope instead of the caller's session (live leg: a 48 MiB cap kills a 64 MiB tmpfs write; mutant hd_no_memscope). Where the host has no usable user scope the helper says so on stderr (exit 77 when HELIX_FIXTURE_REQUIRE_MEMSCOPE=1) and the per-tmpfs caps are the only bound"),
    ("the scratch dir on a tmpfs TMPDIR (ds_s8 F8-2a)", "the helper refuses a scratch dir on ramfs, hugetlbfs or a tmpfs larger than 1 GiB and falls back to HELIX_FIXTURE_SCRATCH_FALLBACK (default /var/tmp), else exit 77; the probe reads the scratch mount's fstype and statvfs size from INSIDE and refuses the same (live leg with TMPDIR on the host /dev/shm; mutant hd_scratch_tmpfs_ok)"),
    ("namespace counts (user, pid, uts, ipc, net, mnt, cgroup)", "--unshare-all and --disable-userns (a nested user namespace: clone3 and clone(CLONE_NEWUSER) fail, MEASURED); unshare and setns are denied by CLASS; plain clone / fork is ALLOWED"),
    ("time namespaces (UCOUNT_TIME_NAMESPACES)", "no capability inside the sandbox: unshare(CLONE_NEWTIME) is denied by CLASS and clone3(CLONE_NEWTIME) fails with EPERM (MEASURED 2026-12-19: docs/qa/fixture_containment_ds9/facts.txt, written by the live leg `facts` of tests/test_fixture_containment_channels.sh)"),
    ("locked memory (user_struct.locked_vm)", "RLIMIT_MEMLOCK 0 and no capability: mlock of one page fails with EPERM (MEASURED 2026-12-19: docs/qa/fixture_containment_ds9/facts.txt, written by the live leg `facts` of tests/test_fixture_containment_channels.sh); perf and bpf are denied by CLASS"),
    ("locked SysV shared memory (user_struct.locked_shm)", "private ipc namespace, RLIMIT_MEMLOCK 0 and no capability (shmctl SHM_LOCK is refused): closed by reading, UNCONFIRMED by experiment"),
    ("keyring watch queues (user_struct.nr_watches)", "reachable only through keyctl(KEYCTL_WATCH_KEY), which is denied by CLASS keyring: closed by reading, UNCONFIRMED by experiment"),
    ("process count (RLIMIT_NPROC, ucounts)", "fixture_contain.sh runs the sandbox under /usr/bin/prlimit --nproc=1024: set INSIDE the sandbox, where it counts only the sandbox's own user namespace (MEASURED: 1021 forks, then EAGAIN; a limit of 64 allowed 62); the probe checks the limit. The host's pids budget is still SHARED: 1024 bounds, it does not reserve"),
    ("POSIX message-queue bytes (RLIMIT_MSGQUEUE, mq_bytes)", "CLASS async-io-and-mq-budgets"),
    ("system-wide AIO contexts (fs.aio-nr)", "CLASS async-io-and-mq-budgets"),
    ("advisory locks, leases and record locks on shared inodes", "CLASS shared-inode-locks + FCNTL_DENIED"),
    ("io_uring, perf and bpf kernel objects", "CLASS kernel-instrumentation"),
    ("pending signals (RLIMIT_SIGPENDING, ucounts, hierarchical: MEASURED shared, sandbox raised the host user's SigQ 6 -> 305)", "setrlimit SIGPENDING_CAP in run_launch (bounds what the sandbox can add)"),
    ("locked memory (RLIMIT_MEMLOCK) and POSIX-mq bytes (RLIMIT_MSGQUEUE)", "setrlimit 0 in run_launch (and the mq syscalls are denied)"),
]
KNOWN_UNCOVERED = [
    "hugetlb: mmap(MAP_HUGETLB) and SysV SHM_HUGETLB draw on the host's huge-page pool. memfd/shm hugetlb is closed by CLASS anonymous-shared-memory; mmap(MAP_HUGETLB) is NOT filtered: it fails here only because vm.nr_hugepages is 0 on this host (OPEN-HOST: a host with a pool lets the sandbox take reserved pages, bounded by the memory scope where one exists)",
    "userfaultfd: not a memory channel by itself (it creates a fault handler, no pages) and not measured here; not filtered by this item, so it is listed by class only (ds_s8 F8-2, UNCONFIRMED)",
    "pseudo-terminals: /dev/pts is a devpts instance without max=; each pty counts against the host-wide kernel.pty.nr (max 4096, 1024 of them reserved for the initial instance), and every devpts instance shares the unreserved part (reviewer measurement ds_s8: 8 ptys raised the host counter 4 to 12). Not closed: bubblewrap offers no option for it",
    "per-sandbox memory: where no systemd user scope with a memory controller is available the sandbox is bounded only by the per-tmpfs caps and its own RSS limits; page-cache of the scratch dir (a disk file system) is reclaimable and is not a channel, an overlay file system whose upper layer is memory-backed is UNCONFIRMED (the scratch check names tmpfs, ramfs and hugetlbfs only)",
    "any syscall that is not in a class above and not one of the six argument policies (the filter is a denylist of whole syscalls; a syscall added by a newer kernel is allowed; RESIDUAL_ACCEPTANCE R1)",
    "execve autoload of a binary format (binfmt-XXXX): not a trigger on the measured kernel (and upstream fs/exec.c has no request_module for it), not filterable by file content (RESIDUAL_ACCEPTANCE R2)",
    "per-user kernel counters shared with the host that this stage does NOT close: open files (nofile), anonymous memory and CPU, the disk space of the scratch volume (a tmpfs the sandbox writes is capped: /tmp, /run and /dev/shm each have a size; the scratch dir is on the caller's TMPDIR), "
    "pipe buffer pages (user_struct.pipe_bufs against fs.pipe-user-pages-soft = 16384 pages on this host: shared per kuid, NOT measured by experiment because exceeding it would degrade the host user's own pipes: UNCONFIRMED), "
    "epoll watches (user_struct.epoll_watches against fs.epoll.max_user_watches = 7049282 on this host: UNCONFIRMED, not measured), "
    "file descriptors in flight in SCM_RIGHTS messages (user_struct.unix_inflight: UNCONFIRMED), and the system-wide pids budget (RLIMIT_NPROC is capped at 1024 INSIDE the sandbox, see CLOSED_SHARED; the host's pids.max is shared with the caller's shell)",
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


def fcntl_rules():
    """fcntl: the command (arg 1, the low 32 bits) must NOT be one of FCNTL_DENIED (a denylist: each rule is one exact command)."""
    return [((1, M, FULL32, cmd),) for _n, cmd in FCNTL_DENIED]


def policies():
    """syscall name -> deny rules (a call that matches no rule is allowed). Six syscalls; the data is what the model check reads."""
    sock = socket_rules()
    return {"socket": sock, "socketpair": sock, "setsockopt": sockopt_rules(SETSOCKOPT_ALLOWED),
            "getsockopt": sockopt_rules(GETSOCKOPT_ALLOWED), "ioctl": ioctl_rules(), "fcntl": fcntl_rules()}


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
    # 3b: the per-USER counters that a user namespace does NOT separate (ucounts are hierarchical: MEASURED 2026-12-19, 300 queued real-time signals
    #     in the sandbox raised the HOST user's SigQ from 6 to 305). The kernel compares the whole user's count with the calling task's limit, so a low
    #     limit bounds what the sandbox can ADD. RLIMIT_NPROC cannot be lowered HERE (before bwrap: the user's existing process count is already above any
    #     useful value, so fork would fail); it is set INSIDE the sandbox instead, by fixture_contain.sh (prlimit --nproc, ds_s7 F7-3: measured, the
    #     sandbox has its own ucount level, so a limit of 64 allowed 62 forks).
    try:
        for res, val in ((resource.RLIMIT_SIGPENDING, SIGPENDING_CAP), (resource.RLIMIT_MEMLOCK, 0), (resource.RLIMIT_MSGQUEUE, 0)):
            cur_soft, cur_hard = resource.getrlimit(res)
            new = min(val, cur_hard) if cur_hard != resource.RLIM_INFINITY else val
            resource.setrlimit(res, (new, new))
    except (OSError, ValueError) as e:
        _die("cannot lower a per-user rlimit: %s" % e)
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
    print("POLICY fcntl :: DENYLIST: " + " ".join("%s=%d" % x for x in FCNTL_DENIED) + "; every other command is allowed (%d rules)" % len(pol["fcntl"]))
    print("POLICY ioctl :: DEFAULT-DENY: only " + " ".join("%s=0x%x" % x for x in IOCTL_ALLOWED) + "; everything else EPERM (%d rules)" % len(pol["ioctl"]))
    for r in REQUEST_MODULE_TRIGGERS:
        print("TRIGGER %s %s :: %s :: %s :: %s" % (r[0], r[3], r[1], r[2], r[4]))
    for r in RESIDUAL_ACCEPTANCE:
        print("RESIDUAL %s %s" % r)
    for k, v in CLOSED_SHARED:
        print("CLOSED_SHARED %s :: %s" % (k, v))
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
    for the whole-syscall classes, sockets of the AF_UNIX, AF_INET (protocol 0), AF_NETLINK (route), family 255 and family 0x10001 kinds
    (each harmless with the filter off), ioctls on /dev/null. Refuses to run with any capability: run it inside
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

    # (name, (family, type, protocol), safe). EVERY case here is KERNEL-SAFE: it cannot reach request_module() even when the filter is absent or
    # mutated (family >= NPROTO and a type nibble >= SOCK_MAX fail before any module lookup; AF_UNIX never loads a module; AF_NETLINK/route and
    # AF_INET protocol 0 are built in). The cases that WOULD run the host's modprobe when unfiltered (AF_VSOCK, AF_PACKET, AF_ALG, AF_INET with
    # protocol 253/254, type 100 ...) are NOT made here at all: they are asserted only against the compiled program by tests/fixtures/bpf_model_check.py
    # (review ds_s6 F6-1). Which cases are in this list is therefore a property of the list, not of a flag.
    cases = (("AF_NETLINK", (16, 2, 0), True), ("AF_UNIX", (1, 1, 0), True), ("AF_UNIX,DGRAM", (1, 2, 0), True), ("AF_UNIX,SEQPACKET", (1, 5, 0), True),
             ("AF_UNIX,STREAM|CLOEXEC|NONBLOCK", (1, 1 | 0x80000 | 0x800, 0), True),
             ("AF_INET", (2, 1, 0), True), ("AF_INET,DGRAM,0", (2, 2, 0), True),
             ("AF_UNIX,STREAM,253", (1, 1, 253), True), ("AF_UNIX,STREAM,1", (1, 1, 1), True),
             ("AF_UNIX,RAW,0", (1, 3, 0), True), ("AF_UNIX,type10,0", (1, 10, 0), True),
             ("family255", (255, 1, 0), True), ("family0x10001", (0x10001, 1, 0), True), ("AF_UNIX,type11", (1, 11, 0), True), ("AF_UNIX,type15", (1, 15, 0), True),
             ("AF_NETLINK|hi32", (16 | (1 << 32), 2, 0), True))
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
    # fcntl on /dev/null: the commands in FCNTL_DENIED answer EPERM from the filter; with a null / release argument the kernel itself answers
    # EFAULT / EINVAL / 0 without creating a lock, a lease or a registration, so the control run is harmless too.
    libc = ctypes.CDLL(None, use_errno=True)
    libc.fcntl.restype = ctypes.c_int
    libc.fcntl.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]
    for nm, cmd in FCNTL_DENIED + (("F_GETFD", 1), ("F_GETFL", 3), ("F_SETFD", 2), ("F_GETPIPE_SZ", 1032), ("F_DUPFD_CLOEXEC", 1030)):
        for hi in (0, 1 << 32):
            r = libc.fcntl(fd, cmd, ctypes.c_void_p(2 if cmd == 1024 else 0))  # F_SETLEASE gets F_UNLCK (2): a release, never a grant
            e = ctypes.get_errno() if r < 0 else 0
            if r >= 0 and cmd == 1030:
                os.close(r)
            print("fcntl(%s%s) %s" % (nm, "|hi32" if hi else "", _res(r, e, "OK")))
            break  # the 32-bit-truncation leg is covered by the model check: libc.fcntl takes an int, so the upper bits cannot be passed here
    os.close(fd)
    return 0


# calls that cannot do harm with zero arguments for an unprivileged, capability-free process even when unfiltered
SAFE_UNFILTERED = {"add_key", "request_key", "keyctl", "inotify_init", "inotify_init1", "inotify_add_watch", "inotify_rm_watch",
                   "io_uring_setup", "io_uring_enter", "io_uring_register", "perf_event_open", "bpf", "userfaultfd", "kcmp",
                   "fanotify_init", "fanotify_mark", "open_by_handle_at", "name_to_handle_at", "process_vm_readv",
                   "process_vm_writev", "pidfd_getfd", "process_madvise", "unshare", "setns", "umount2", "mount",
                   "chroot", "pivot_root", "lookup_dcookie", "syslog", "open_tree", "fsopen", "fspick", "move_mount",
                   # zero-argument forms answer EINVAL / EFAULT / EBADF without creating any object
                   "flock", "mq_getsetattr", "mq_notify", "mq_timedreceive", "mq_timedsend", "mq_unlink", "mq_open", "io_pgetevents", "io_cancel",
                   "io_submit", "io_getevents", "io_destroy", "io_setup"}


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
