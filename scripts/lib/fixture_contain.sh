# fixture_contain.sh — containment for scripts that build throwaway git repositories (layer C)
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh builds fixture repositories and commits in them.
#   When a fixture failed, a git or cd command once acted on the CALLER's repository (an empty path stays in the current
#   directory). Rounds 3 to 6 tried to prevent that by reading the script text and each round lost to a new spelling. Round 7
#   ran the script under a read-only view of the whole host; review S2 showed channels that are not a write to a mounted path.
#   Round 8 built the sandbox from an EMPTY root; review S3 showed kernel facilities that are not mounts at all (the kernel
#   keyring, core-dump helpers, terminal output) and a probe that did not check namespaces or /dev. This version closes those
#   by PROPERTY of the facility (see "Channels") where the property could be enumerated, and lists what it does not close (see "Known uncovered").
#     run <script> [args...]   copy the files the script needs into a private root inside a fresh scratch dir, then run the copy
#                              in a bubblewrap sandbox started through scripts/lib/fixture_launch.py (keyring, core limit, seccomp);
#                              wait, remove the scratch dir, and exit with the script's status (2 if the scratch dir could not be removed);
#     probe                    verify from INSIDE that the sandbox is what `run` builds (namespaces, mounts, /dev, /proc, caps,
#                              seccomp, limits, env, fds). The script calls it first and exits 2 on failure.
# Channels this helper CLOSES (a closed list; each row names the property and the check that would notice a regression)
#   file system        empty tmpfs root; only /usr and /etc (read-only), the scratch dir (read-write), /proc, /dev, private tmpfs
#                      /tmp, /run and /dev/shm; the caller's tree and $HOME are not mounted. Probe: every mount is read-only except
#                      the scratch dir and the three size-capped tmpfs; /dev itself is read-only; below /dev only the mounts `--dev`
#                      creates and /dev/shm (checked by device number); below /proc nothing;
#   tmpfs size         EVERY writable tmpfs of the sandbox has a byte cap (/tmp 256 MiB, /run 64 MiB, /dev/shm 32 MiB); the probe walks
#                      /proc/self/mountinfo, refuses a writable tmpfs that is not in that table, and reads each size with statvfs.
#                      tmpfs pages are in no process's RSS and are charged to the CALLER's memory cgroup, so the OOM killer cannot pick the
#                      writer: the cap is the only protection (a hard rlimit does not help: RLIMIT_AS excludes tmpfs and RLIMIT_FSIZE bounds
#                      one file); a per-sandbox memory cgroup needs a delegated cgroup this helper does not have (UNCONFIRMED);
#   process count      RLIMIT_NPROC is 1024 (soft and hard), set INSIDE the sandbox by /usr/bin/prlimit as its first step, so it counts
#                      only the sandbox's own user namespace (measured: a limit set inside stops at the limit; one set before bwrap would
#                      count the caller's processes). Probe: the limit;
#   Unix sockets       no host socket path exists; abstract sockets are scoped to the NEW network namespace. Probe: the network
#                      namespace differs from the host's, only `lo` exists, /proc/net/unix lists no path outside the scratch dir,
#                      the well-known socket paths do not connect;
#   namespaces         user, mount, ipc, pid, net, uts and cgroup namespaces are new. Probe: each inode differs from the one the
#                      helper passes in HELIX_FIXTURE_HOSTNS; pid 1 is bwrap; no SysV IPC object is visible; a nested user
#                      namespace cannot be created (--disable-userns);
#   kernel keyring     a new anonymous session keyring (not the host's), and add_key, request_key and keyctl are denied by seccomp
#                      (EPERM). Probe: the three calls fail with EPERM;
#   other kernel       a seccomp denylist by class (scripts/lib/fixture_launch.py dump): tracing and async-io engines, cross-process
#   facilities         memory access, open-by-handle, fanotify and inotify, namespace and mount changes, machine administration,
#                      the terminal ioctls TIOCSTI, TIOCLINUX and TIOCCONS, and DEFAULT-DENY argument policies (review ds_s5, round 6):
#                      socket and socketpair allow only AF_UNIX stream, dgram or seqpacket with protocol 0; setsockopt and getsockopt
#                      allow only SOL_SOCKET and a short list of options; ioctl allows only a short list of terminal and file commands;
#                      the async-io, POSIX-mq and flock syscalls and the fcntl lock / lease / dnotify commands are denied (shared budgets and
#                      shared-inode locks, ds_s6).
#                      Everything else, known or not, is EPERM, because the kernel's request_module() runs the HOST's modprobe as root
#                      (a network namespace does not prevent it: measured). Probe: seccomp mode 2 and a sample of these calls fail with
#                      EPERM (the whole compiled program is checked against an independent spec by tests/test_fixture_launch_filter.sh);
#   core dumps         RLIMIT_CORE is exactly 1 (soft and hard) so the kernel runs no pipe core_pattern helper. Probe: the limit;
#   capabilities       --cap-drop ALL, no_new_privs. Probe: CapEff and CapBnd are zero;
#   inherited fds      every fd above 2 is closed before bwrap (up to the soft RLIMIT_NOFILE, then /proc/self/fd); stdin is /dev/null;
#                      stdout and stderr are one PIPE. Probe: fds and stdin;
#   environment        bubblewrap itself is exec'd with a MINIMAL environment (PATH, LC_ALL), because it stays pid 1 and its environment is
#                      readable at /proc/1/environ; inside, --clearenv plus an explicit set (PATH, HOME, TMPDIR, LC_ALL, HELIX_FIXTURE_*)
#                      and the names in HELIX_FIXTURE_PASSENV (names that point at buses, agents, loaders or git state are refused).
#                      Probe: every name of EVERY process (/proc/*/environ) is in the expected set, pid 1 included;
#   terminal           --new-session (no controlling terminal; tested with a pty leg and a mutant); the sandbox's output reaches the caller's terminal ONLY through a
#                      filter that replaces every byte that is not tab, newline or printable ASCII with '?' (no escape sequence,
#                      no 8-bit control, no UTF-8 text survives);
#   read-only binds    a HELIX_FIXTURE_ROBIND entry (and a --gate file) must be a regular file or a directory without sockets,
#                      fifos or devices, and the scan must COMPLETE (a directory find cannot list refuses the bind); the vetted,
#                      resolved path is what is bound; anything else is refused;
#   the helper itself  the EXIT trap expands the scratch dir when it RUNS; a failed cleanup is a non-zero exit (also on the exit-77
#                      path); bwrap is /usr/bin/bwrap, never found through PATH; a relative `--gate` path is resolved against the
#                      caller's cwd before entering; an argument regression is exit 2, not a SKIP.
#   lifetime           --die-with-parent: every sandbox process is killed when this helper is killed, even with SIGKILL (tests/test_fixture_
#                      containment_channels.sh: SIGKILL the helper, no sandbox process remains within 5 s; mutant: flag removed);
# Known uncovered: the AUTHORITATIVE list is KNOWN_UNCOVERED (and CLOSED_SHARED) in scripts/lib/fixture_launch.py (both printed by `fixture_launch.py dump`);
# it was derived by enumerating the kernel's shared accounting objects, not typed from memory, and each member is closed, measured-open or
# UNCONFIRMED there. The inventory (docs/findings/fixture_containment_inventory.md) repeats it. The items below are the helper-side ones.
#   * any syscall that is not in a deny class (the filter is a denylist); a kernel, bubblewrap, libseccomp or userns vulnerability;
#   * per-user kernel limits shared with the host: open files, memory (anonymous memory is not capped), CPU, disk space of the scratch volume
#     (the sandbox's own /tmp, /run and /dev/shm tmpfs are size-capped; the scratch dir itself is on the caller's TMPDIR; the process
#     count is capped inside the sandbox but the host pids budget is shared: 1024 is a cap, not a reservation);
#   * reads of /usr, /etc and /proc (host information, user-readable; /proc/keys lists the host's keyrings: visible, not usable);
#   * a socket created later inside a HELIX_FIXTURE_ROBIND directory (the vetting is a one-time scan of live content);
#   * the scratch dir is NOT removed when the helper is killed with SIGKILL (it is removed on exit, TERM, INT and HUP); the
#     sandbox processes still end (--die-with-parent, pid namespace; tested), so nothing keeps writing into it;
#   * a host usermode helper that reacts to an event the sandbox can still cause outside the classes above.
# No bubblewrap, no user namespaces, no usable libseccomp or an unusable /usr/bin/bwrap: `run` exits 77 with
# `reason=topology_unsupported` (the full-suite runner records a SKIP, not a FAIL). There is no switch that runs unprotected.
# A sandbox that works in principle but fails with this helper's own arguments is exit 2 (a defect), never a SKIP.
# Usage: fixture_contain.sh run <script> [args...] | probe | sanitize (stdin to stdout: the output filter, exposed so a test can drive it)
#   Optional host-side inputs (set by the caller of the helper, never by the sandboxed script):
#     HELIX_FIXTURE_PASSENV   space-separated variable names to pass into the sandbox (test shims etc.)
#     HELIX_FIXTURE_ROBIND    colon-separated absolute existing paths to mount read-only at the same path (see "read-only binds")
# Exit: the script's own status for run; 77 no usable sandbox on this host; 2 setup or containment failure; 0/2 for probe.
# Dependencies: bash, /usr/bin/bwrap (bubblewrap), /usr/bin/prlimit (util-linux), python3 and libseccomp.so.2 (launcher, probe), realpath, mktemp, cp, chmod, tr, find.
# Companion doc: docs/scripts/fixture_contain.md. Classification: universal (§11.4.17).
set -u -o pipefail
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
export LC_ALL=C
BWRAP=/usr/bin/bwrap
die() { echo "fixture_contain: $1" >&2; exit 2; }
# the 77 path: every check that can end here runs BEFORE the scratch dir exists, so there is nothing to remove (review S3-10)
# the output filter: stdin to stdout, every byte that is not tab, newline or printable ASCII (0x20-0x7E) becomes '?' (one byte in, one byte
# out: CR, ESC, BEL, NUL, 0x7F, every byte 0x80-0xFF including the UTF-8 form of C1 controls such as U+009B). Also the `sanitize` command.
sanitize() { LC_ALL=C tr -c '\t\n\040-\176' '?'; }
unsupported() { echo "fixture_contain: $1"; echo "fixture_contain: no sandbox on this host; nothing was run; reason=topology_unsupported"; exit 77; }

case "${1:-}" in
probe)
    [ "${HELIX_FIXTURE_CONTAINED:-}" = 1 ] || die "probe: not started by 'run' (HELIX_FIXTURE_CONTAINED is not 1)"
    [ -n "${HELIX_FIXTURE_T:-}" ] && [ -d "$HELIX_FIXTURE_T" ] || die "probe: no scratch dir"
    [ -n "${HELIX_FIXTURE_CALLER:-}" ] || die "probe: HELIX_FIXTURE_CALLER is not set (there is no default: the caller must be named)"
    case "$HELIX_FIXTURE_CALLER" in /*) ;; *) die "probe: HELIX_FIXTURE_CALLER is not absolute" ;; esac
    [ "$(readlink /proc/self/fd/0)" = /dev/null ] || die "probe: stdin is not /dev/null (the python probe reads its script from stdin, so the check is made here)"
    [ -n "${HELIX_FIXTURE_HOSTNS:-}" ] || die "probe: HELIX_FIXTURE_HOSTNS is not set (there is no default: the host's namespaces must be named)"
    exec /usr/bin/python3 -I - "$HELIX_FIXTURE_T" "$HELIX_FIXTURE_CALLER" <<'PY'
import errno, os, resource, socket, stat, sys
t, caller = sys.argv[1:3]
def bad(msg):
    sys.stderr.write("fixture_contain: probe: " + msg + "\n"); sys.exit(2)
def unesc(s):
    out, i = [], 0
    while i < len(s):
        if s[i] == "\\" and s[i + 1:i + 4].isdigit() and len(s[i + 1:i + 4]) == 3:
            out.append(chr(int(s[i + 1:i + 4], 8))); i += 4
        else:
            out.append(s[i]); i += 1
    return "".join(out)
def under(p, base):
    return p == base or p.startswith(base.rstrip("/") + "/")
# 0. namespaces: each one must differ from the host's (the helper names the host's inodes); there is no default
host_ns = {}
for kv in os.environ.get("HELIX_FIXTURE_HOSTNS", "").split():
    k, _, v = kv.partition("=")
    host_ns[k] = v
for k in ("cgroup", "ipc", "mnt", "net", "pid", "user", "uts"):
    if not host_ns.get(k): bad("the host's %s namespace is not named in HELIX_FIXTURE_HOSTNS" % k)
    mine = os.readlink("/proc/self/ns/" + k)
    if mine == host_ns[k]: bad("the %s namespace is the host's (%s): it was not unshared" % (k, mine))
try:
    with open("/proc/1/comm", encoding="utf-8") as f: pid1 = f.read().strip()
except OSError as e: bad("cannot read /proc/1/comm: %s" % e)
if pid1 != "bwrap": bad("pid 1 is %r, not bwrap: this is not a private pid namespace" % pid1)
# 1. mounts. THE WHOLE MOUNT TABLE is checked against an explicit allowlist, every entry (ds_s8 F8-1: an earlier version skipped the mounts
#    below the scratch dir, so an unsized tmpfs or the caller's tree mounted there passed). Allowed, and nothing else: "/" (tmpfs, read-only),
#    /usr and /etc and the merged-/usr directories and the caller's ROBIND entries (read-only), /proc (proc), /dev (tmpfs, read-only), the six
#    --dev nodes and /dev/pts, /tmp /run /dev/shm (tmpfs, writable, each with its byte cap), and the scratch dir itself (one writable mount,
#    whose file system is not ramfs / hugetlbfs and, when a tmpfs, no larger than SCRATCH_TMPFS_MAX). No mount point is mounted twice, none
#    lies strictly below the scratch dir, none below /proc
dev_nodes = {"null": (1, 3), "zero": (1, 5), "full": (1, 7), "random": (1, 8), "urandom": (1, 9), "tty": (5, 0)}
seen_t, seen_dev, seen_pts, seen_proc, dev_binds = False, False, False, False, set()
# EVERY writable tmpfs of the sandbox and its byte cap (ds_s7 F7-1: /dev and /dev/shm were one unsized tmpfs; the table is the property, the loop below
# refuses a writable tmpfs that is not in it, and the size of each is read with statvfs)
TMPFS_CAPS = {"/tmp": 268435456, "/run": 67108864, "/dev/shm": 33554432}
NPROC_CAP = 1024
SCRATCH_TMPFS_MAX = 1 << 30
seen_tmpfs, seen_mps = set(), set()
# the read-only mount points the helper creates: the root, /usr, /etc, the merged-/usr compatibility directories that are real directories
# on this host, and the entries the CALLER of the helper named in HELIX_FIXTURE_ROBIND or --gate (listed in HELIX_FIXTURE_MOUNTS)
expected_ro = {"/", "/usr", "/etc"} | set(m for m in ("/bin", "/lib", "/lib64", "/sbin") if os.path.isdir(m) and not os.path.islink(m)) \
    | set(x for x in os.environ.get("HELIX_FIXTURE_MOUNTS", "").split(":") if x and x != t)
with open("/proc/self/mountinfo", encoding="utf-8") as f:
    for line in f:
        pre, _, post = line.rstrip("\n").partition(" - ")
        a, b = pre.split(), post.split()
        if len(a) < 6 or len(b) < 3: bad("cannot parse mountinfo: " + line.strip())
        root, mp, opts, fstype, sopts = unesc(a[3]), unesc(a[4]), a[5].split(","), b[0], b[2].split(",")
        ro = "ro" in opts or "ro" in sopts
        if mp in seen_mps: bad("mount point %s is mounted twice (an over-mount hides the first entry)" % mp)
        seen_mps.add(mp)
        if mp == t:
            seen_t = True
            if ro: bad("the scratch dir is mounted read-only")
            if fstype in ("ramfs", "hugetlbfs"): bad("the scratch dir is on a %s file system: its pages are memory the OOM killer cannot attribute (ds_s8 F8-2a)" % fstype)
            if fstype == "tmpfs":
                svt = os.statvfs(t)
                if svt.f_blocks * svt.f_frsize > SCRATCH_TMPFS_MAX:
                    bad("the scratch dir is on a tmpfs of %d bytes, above the %d byte cap: the sandbox could fill the host's RAM (ds_s8 F8-2a)" % (svt.f_blocks * svt.f_frsize, SCRATCH_TMPFS_MAX))
            continue
        if under(mp, t): bad("mount %s (%s) lies strictly below the scratch dir: no mount may be there (ds_s8 F8-1)" % (mp, fstype))
        if mp == "/proc":
            if fstype != "proc": bad("/proc is a %s mount, not proc" % fstype)
            seen_proc = True; continue
        if under(mp, "/proc"): bad("mount %s below /proc (%s): nothing may be mounted there" % (mp, fstype))
        if mp in TMPFS_CAPS:
            if fstype != "tmpfs" or ro: bad("%s is a %s mount (ro %s), not a writable size-capped tmpfs" % (mp, fstype, ro))
            seen_tmpfs.add(mp); continue
        if mp == "/dev":
            if fstype != "tmpfs": bad("/dev is a %s mount, not the sandbox's own tmpfs" % fstype)
            if not ro: bad("/dev is writable: it is an unsized tmpfs (ds_s7 F7-1), it must be remounted read-only")
            seen_dev = True; continue
        if mp == "/dev/pts":
            if fstype != "devpts": bad("/dev/pts is a %s mount, not devpts" % fstype)
            seen_pts = True; continue
        if under(mp, "/dev"):
            name = mp[len("/dev/"):]
            if name not in dev_nodes or fstype != "devtmpfs" or root != "/" + name:
                bad("mount %s (%s, root %s) below /dev is not one `--dev` creates" % (mp, fstype, root))
            st = os.stat(mp)
            if not stat.S_ISCHR(st.st_mode) or (os.major(st.st_rdev), os.minor(st.st_rdev)) != dev_nodes[name]:
                bad("/dev/%s is not the character device it must be" % name)
            dev_binds.add(name); continue
        if not ro: bad("mount %s (%s) is not read-only (a writable tmpfs must be in TMPFS_CAPS, with a size cap)" % (mp, fstype))
        if mp == "/" and fstype != "tmpfs": bad("the root is a %s mount, not the sandbox's own tmpfs" % fstype)
        if mp not in expected_ro: bad("mount %s (%s) is not one the helper binds: only %s are expected" % (mp, fstype, ",".join(sorted(expected_ro))))
if not seen_t: bad("the scratch dir is not a mount of its own: this is not the sandbox")
if "/" not in seen_mps: bad("the root of the mount table is not listed")
if seen_tmpfs != set(TMPFS_CAPS): bad("the size-capped tmpfs mounts are %s, expected %s" % (sorted(seen_tmpfs), sorted(TMPFS_CAPS)))
if not (seen_dev and seen_pts and seen_proc) or dev_binds != set(dev_nodes): bad("/dev or /proc is not the mount set `--dev` and `--proc` create")
allowed_dev = set(dev_nodes) | {"core", "fd", "ptmx", "pts", "shm", "stderr", "stdin", "stdout"}
extra_dev = sorted(set(os.listdir("/dev")) - allowed_dev)
if extra_dev: bad("unexpected entries in /dev: " + ",".join(extra_dev[:5]))
# 3b. the scratch dir is the directory the helper created, not another tree bound there (ds_s8 F8-1(b)), and it is not the caller's tree or its .git
tid, cid = os.environ.get("HELIX_FIXTURE_T_ID", ""), os.environ.get("HELIX_FIXTURE_CALLER_ID", "")
if not tid or not cid: bad("HELIX_FIXTURE_T_ID or HELIX_FIXTURE_CALLER_ID is not set (there is no default: the helper names the identities)")
st_t = os.stat(t); got = "%d:%d" % (st_t.st_dev, st_t.st_ino)
if got != tid: bad("the scratch dir is %s, not the directory the helper created (%s): something else is mounted there" % (got, tid))
if got in cid.split(","): bad("the scratch dir is the caller's tree (or its .git)")
# 2. the caller (and its .git) must not be writable from here (it is not even mounted); /usr and /etc likewise
for d in (caller, caller + "/.git", "/usr", "/etc", "/dev"):
    p = d + "/.fixture_probe_%d" % os.getpid()
    try:
        fd = os.open(p, os.O_CREAT | os.O_WRONLY, 0o600)
    except OSError:
        continue
    os.close(fd); os.unlink(p); bad("could write below " + d)
# 3. the scratch dir is writable
p = t + "/.fixture_probe_%d" % os.getpid()
try:
    os.close(os.open(p, os.O_CREAT | os.O_WRONLY, 0o600)); os.unlink(p)
except OSError: bad("the scratch dir is not writable")
# 4. environment: only the explicit set; no bus or agent socket can be connected, by any well-known path
uid = os.getuid()
passed = set((os.environ.get("HELIX_FIXTURE_PASSNAMES", "")).split())
for k in os.environ:
    if k in ("DBUS_SESSION_BUS_ADDRESS", "SSH_AUTH_SOCK", "XDG_RUNTIME_DIR"): bad("environment variable %s is set inside the sandbox" % k)
    if k in ("PATH", "HOME", "TMPDIR", "LC_ALL", "PWD", "OLDPWD", "SHLVL", "_") or k.startswith("HELIX_FIXTURE_") or k in passed: continue
    bad("environment variable %s is set inside the sandbox (it is not in the explicit set)" % k)
# 4b. the environment of EVERY process, not only this one: bubblewrap stays pid 1 with the caller's uid, so an environment it was started with
#     is readable at /proc/1/environ (review ds_s4 F4-1). Only NAMES are looked at, never a value; pid 1 must be readable (no blind spot).
env_names = set(k for k in os.environ)
seen_pids, pid1_read = 0, False
for d in sorted(os.listdir("/proc")):
    if not d.isdigit(): continue
    try:
        with open("/proc/%s/environ" % d, "rb") as f: data = f.read()
    except OSError:
        continue
    seen_pids += 1
    if d == "1": pid1_read = True
    for kv in data.split(b"\0"):
        k = kv.split(b"=", 1)[0].decode("latin-1")
        if not k or k in ("PATH", "HOME", "TMPDIR", "LC_ALL", "PWD", "OLDPWD", "SHLVL", "_") or k.startswith("HELIX_FIXTURE_") or k in passed: continue
        bad("process %s has environment variable %s: the sandbox holds an environment outside the explicit set (pid 1 is bwrap: it must be started with the minimal environment)" % (d, k[:40]))
if not pid1_read: bad("/proc/1/environ cannot be read: the environment of pid 1 cannot be checked")
for c in ("/run/user/%d/bus" % uid, "/run/user/%d/systemd/private" % uid, "/run/user/%d/gnupg/S.gpg-agent" % uid,
          "/run/user/%d/openssh_agent" % uid, "/run/dbus/system_bus_socket", "/var/run/dbus/system_bus_socket",
          "/run/systemd/private", "/run/systemd/journal/socket"):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(2)
    try:
        s.connect(c)
    except OSError:
        s.close(); continue
    bad("could connect to " + c)
# 5. network: a private namespace with only lo; no unix socket outside the scratch dir is listed in it; no SysV IPC object
with open("/proc/net/dev", encoding="utf-8") as f:
    ifs = [ln.split(":")[0].strip() for ln in f.read().splitlines()[2:] if ":" in ln]
if ifs != ["lo"]: bad("network interfaces other than lo are visible: " + ",".join(ifs))
with open("/proc/net/unix", encoding="utf-8") as f:
    for ln in f.read().splitlines()[1:]:
        cols = ln.split(None, 7)
        if len(cols) == 8 and not under(cols[7], t): bad("a unix socket outside the scratch dir is listed: " + cols[7])
for n in ("shm", "msg", "sem"):
    with open("/proc/sysvipc/" + n, encoding="utf-8") as f:
        if len(f.read().splitlines()) > 1: bad("a SysV IPC %s object is visible: this is not a private ipc namespace" % n)
# 5b. /tmp, /run and /dev/shm are private tmpfs: empty, except the first path component that leads to the scratch dir
for d in ("/tmp", "/run", "/dev/shm"):
    leads = set(m[len(d) + 1:].split("/")[0] for m in [t] + [x for x in os.environ.get("HELIX_FIXTURE_MOUNTS", "").split(":") if x] if m.startswith(d + "/"))
    rest = [n for n in os.listdir(d) if n not in leads]
    if rest: bad("%s is not empty (%s): it is not the sandbox's private tmpfs" % (d, ",".join(sorted(rest)[:5])))
# 6. descriptors: none above 2 (the listing's own descriptors are excluded), and stdin is /dev/null
extra = []
for n in os.listdir("/proc/self/fd"):
    if not n.isdigit() or int(n) <= 2: continue
    try: tgt = os.readlink("/proc/self/fd/" + n)
    except OSError: continue
    if tgt.startswith("/proc/") and tgt.endswith("/fd"): continue
    extra.append(n)
if extra: bad("inherited file descriptors above 2: " + ",".join(sorted(extra)))
# 7. privileges, limits, seccomp (ctypes is imported only now: it keeps a library descriptor open)
import ctypes
st = {}
with open("/proc/self/status", encoding="ascii") as f:
    for ln in f:
        k, _, v = ln.partition(":"); st[k] = v.strip()
if int(st.get("CapEff", "1"), 16) != 0 or int(st.get("CapBnd", "1"), 16) != 0: bad("capabilities are not dropped (CapEff %s, CapBnd %s)" % (st.get("CapEff"), st.get("CapBnd")))
if st.get("NoNewPrivs") != "1": bad("no_new_privs is not set")
if st.get("Seccomp") != "2": bad("no seccomp filter is installed (Seccomp: %s)" % st.get("Seccomp"))
for rn, rv in (("RLIMIT_SIGPENDING", 1024), ("RLIMIT_MEMLOCK", 0), ("RLIMIT_MSGQUEUE", 0), ("RLIMIT_NPROC", NPROC_CAP)):
    got = resource.getrlimit(getattr(resource, rn))
    if got[0] > rv or got[1] > rv: bad("%s is %s, above %d: the sandbox could consume the caller's per-user budget (ds_s6 F6-2)" % (rn, got, rv))
if resource.getrlimit(resource.RLIMIT_CORE) != (1, 1): bad("RLIMIT_CORE is %s, not (1, 1): a core dump could run a host helper" % (resource.getrlimit(resource.RLIMIT_CORE),))
libc = ctypes.CDLL(None, use_errno=True); libc.syscall.restype = ctypes.c_long; sc = libc.syscall
def L(x): return ctypes.c_long(x)
def must_eperm(what, r):
    if r >= 0 or ctypes.get_errno() != errno.EPERM:
        bad("%s was not refused with EPERM (rc %d, errno %s): the seccomp deny classes are not in force" % (what, r, errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno())))
# keyring calls with benign arguments: unfiltered they succeed or fail with something else
must_eperm("keyctl(GET_KEYRING_ID)", sc(L(250), L(0), L(-3), L(0)))
must_eperm("add_key", sc(L(248), b"user", b"fixture_probe", b"x", L(1), L(-3)))
must_eperm("request_key", sc(L(249), b"user", b"fixture_probe", None, L(-3)))
r = sc(L(294), L(0))  # inotify_init1
if r >= 0: os.close(r)
must_eperm("inotify_init1", r)
# anonymous shared memory (ds_s8 F8-2): an unfiltered memfd_create returns an fd, an unfiltered shmget a one-byte segment in this PRIVATE ipc namespace
# (both vanish with the sandbox); the filtered answer is EPERM
r = sc(L(319), b"fixture_probe", L(0))  # memfd_create
if r >= 0: os.close(r)
must_eperm("memfd_create", r)
r = sc(L(29), L(0), L(1), L(0o1600))  # shmget(IPC_PRIVATE, 1, IPC_CREAT | 0600)
if r >= 0: sc(L(31), L(r), L(0), L(0))  # shmctl(IPC_RMID)
must_eperm("shmget", r)
# EVERY call below is KERNEL-SAFE: it cannot reach request_module() even if the filter were missing or mutated (family >= NPROTO and a type nibble
# >= SOCK_MAX fail in __sock_create before any module lookup; AF_UNIX never loads a module; AF_NETLINK/route and AF_INET protocol 0 are built in).
# The calls that WOULD run the host's modprobe when unfiltered (AF_VSOCK, AF_PACKET, AF_ALG, AF_INET protocol 253, type 100 ...) are NOT made here:
# they are asserted against the compiled program by tests/fixtures/bpf_model_check.py (review ds_s6 F6-1: a live probe that makes them is a
# host-side modprobe the moment a mutant or a regression lets one through).
for nm, a in (("socket(AF_NETLINK, RAW, 0)", (16, 2, 0)), ("socket(family 255)", (255, 1, 0)), ("socket(family 0x10001)", (0x10001, 1, 0)),
              ("socket(AF_INET, STREAM, 0)", (2, 1, 0)), ("socket(AF_UNIX, STREAM, 253)", (1, 1, 253)), ("socket(AF_UNIX, type 10, 0)", (1, 10, 0)),
              ("socket(AF_UNIX, type 3 RAW, 0)", (1, 3, 0)), ("socket(AF_UNIX, type 11, 0)", (1, 11, 0)), ("socket(AF_UNIX, type 15, 0)", (1, 15, 0))):
    r = sc(L(41), L(a[0]), L(a[1]), L(a[2]))
    if r >= 0: os.close(r)
    must_eperm(nm, r)
# socketpair has the same policy (review ds_s5 F5-2): the same values must be refused
for nm, a in (("socketpair(family 255)", (255, 1, 0)), ("socketpair(AF_UNIX, STREAM, 253)", (1, 1, 253)), ("socketpair(AF_NETLINK, RAW, 0)", (16, 3, 0)),
              ("socketpair(AF_UNIX, type 11)", (1, 11, 0))):
    sv = (ctypes.c_int * 2)()
    r = sc(L(53), L(a[0]), L(a[1]), L(a[2]), ctypes.byref(sv))
    if r >= 0: os.close(sv[0]); os.close(sv[1])
    must_eperm(nm, r)
# the budgets and shared-inode channels (review ds_s6 F6-2), each with a call that is a RELEASE or an invalid-argument form: unfiltered the kernel
# answers EINVAL / EFAULT / 0 and creates nothing, so the call is harmless even when the filter is missing
must_eperm("io_setup(0)", sc(L(206), L(0), L(0)))
must_eperm("mq_open(NULL)", sc(L(240), L(0), L(0), L(0), L(0)))
must_eperm("mq_unlink(NULL)", sc(L(241), L(0)))
gf = os.open("/dev/null", os.O_RDWR)
must_eperm("flock(LOCK_UN)", sc(L(73), L(gf), L(8)))
for nm, cmd, arg in (("F_SETLK(NULL)", 6, 0), ("F_GETLK(NULL)", 5, 0), ("F_OFD_SETLK(NULL)", 37, 0), ("F_SETLEASE(F_UNLCK)", 1024, 2), ("F_NOTIFY(0)", 1026, 0)):
    must_eperm("fcntl(%s)" % nm, sc(L(72), L(gf), L(cmd), L(arg)))
if sc(L(72), L(gf), L(1), L(0)) < 0: bad("fcntl(F_GETFD) is refused: the allowed fcntl commands are not usable")
os.close(gf)
# the tmpfs sizes are capped (a sandbox that writes without limit fills the host's RAM and swap, and tmpfs pages are in no process's RSS)
for mp, cap in sorted(TMPFS_CAPS.items()):
    sv_ = os.statvfs(mp)
    if sv_.f_blocks * sv_.f_frsize > cap: bad("%s is %d bytes, above its cap of %d: the --size option is missing" % (mp, sv_.f_blocks * sv_.f_frsize, cap))
# the allowed members must WORK (a policy that refuses everything would pass the checks above): AF_UNIX stream / dgram / seqpacket, protocol 0
for t in (1, 2, 5):
    sv = (ctypes.c_int * 2)()
    r = sc(L(53), L(1), L(t), L(0), ctypes.byref(sv))
    if r != 0: bad("socketpair(AF_UNIX, type %d, 0) is refused (errno %s): the allowed set is not usable" % (t, errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno())))
    else:
        # setsockopt: allowed SOL_SOCKET options pass; an algorithm-loading option (TCP_AO_ADD_KEY, level 6 option 38) and others are EPERM
        val = ctypes.c_int(1)
        if sc(L(54), L(sv[0]), L(1), L(2), ctypes.byref(val), L(4)) != 0: bad("setsockopt(SOL_SOCKET, SO_REUSEADDR) is refused")
        # an allowed option NUMBER at a denied LEVEL (2 is SO_REUSEADDR at level 1 but TCP_MAXSEG / IP_TTL-class options elsewhere): the level must be checked too
        for nm, lv, op in (("level 6 option 2", 6, 2), ("level 0 option 2", 0, 2), ("level 41 option 2", 41, 2), ("level 279 option 2", 279, 2), ("TCP_AO_ADD_KEY", 6, 38), ("TCP_MD5SIG", 6, 14), ("SO_ATTACH_FILTER", 1, 26), ("SO_BINDTODEVICE", 1, 25), ("SOL_ALG", 279, 1), ("SOL_TLS", 282, 1)):
            must_eperm("setsockopt(%s)" % nm, sc(L(54), L(sv[0]), L(lv), L(op), ctypes.byref(val), L(4)))
        os.close(sv[0]); os.close(sv[1])
fd = os.open("/dev/null", os.O_RDWR)
libc.ioctl.restype = ctypes.c_int; libc.ioctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_void_p]
must_eperm("ioctl(TIOCSTI)", libc.ioctl(fd, 0x5412, None))
for nm, c in (("TIOCSETD", 0x5423), ("TIOCLINUX", 0x541C), ("FS_IOC_ENABLE_VERITY", 0x40806685), ("SIOCGIFINDEX", 0x8933),
              ("SIOCGIFBR", 0x8940), ("SIOCBRADDBR", 0x89A0), ("SIOCGIFVLAN", 0x8982), ("SIOCSIFVLAN", 0x8983)):
    must_eperm("ioctl(%s)" % nm, libc.ioctl(fd, c, None))
if libc.ioctl(fd, 0x5413, None) < 0 and ctypes.get_errno() == errno.EPERM: bad("ioctl(TIOCGWINSZ) is refused with EPERM: the allowed commands are not usable")
os.close(fd)
# a nested user namespace must not be creatable (--disable-userns): clone(CLONE_NEWUSER)
r = sc(L(56), L(0x10000000 | 17), L(0), L(0), L(0), L(0))
if r == 0: os._exit(0)
if r > 0:
    os.waitpid(r, 0); bad("a nested user namespace could be created")
sys.exit(0)
PY
    ;;
run)
    shift
    [ $# -ge 1 ] || die "usage: run <script> [args...]"
    sut="$(realpath -e -- "$1")" || die "script not found: $1"; shift
    name="${sut##*/}"; gates="${sut%/*}"; root="$(realpath -e -- "$gates/../..")" || die "no root above $sut"
    [ "${gates##*/}" = gates ] || die "the script must live in <root>/scripts/gates"
    launcher="$root/scripts/lib/fixture_launch.py"
    # a relative --gate path is resolved against the CALLER's cwd, here, before the sandbox changes the cwd
    args=(); extra_ro=()
    while [ $# -gt 0 ]; do
        if [ "$1" = --gate ] && [ $# -ge 2 ]; then
            g="$2"; case "$g" in /*) ;; *) g="$PWD/$g" ;; esac
            g="$(realpath -m -- "$g")" || die "cannot resolve --gate $2"
            [ -f "$g" ] && extra_ro+=("$g")
            args+=(--gate "$g"); shift 2
        else
            args+=("$1"); shift
        fi
    done
    # is there a sandbox at all on this host? (bubblewrap, user namespaces, libseccomp, a seccomp filter the kernel accepts): the check uses
    # the same launcher but a MINIMAL argument list, so a defect in this helper's own arguments is not mistaken for a host limit
    [ -x "$BWRAP" ] || unsupported "$BWRAP is missing"
    [ -x /usr/bin/prlimit ] || unsupported "/usr/bin/prlimit (util-linux) is missing: the sandbox's process cap cannot be set"
    [ -f "$launcher" ] || die "missing $launcher"
    /usr/bin/python3 -I "$launcher" selfcheck </dev/null >/dev/null 2>&1; src=$?
    [ "$src" != 77 ] || unsupported "libseccomp is not usable here"
    [ "$src" = 0 ] || die "the seccomp launcher self-check failed (rc $src)"
    if ! ( exec /usr/bin/python3 -I "$launcher" run --bwrap "$BWRAP" -- --unshare-all --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
              --proc /proc --dev /dev /usr/bin/true ) </dev/null >/dev/null 2>&1; then
        unsupported "bubblewrap cannot create a sandbox here (user namespaces disabled, nested sandbox or seccomp)"
    fi
    # the sandbox runs `/usr/bin/bash` (its /usr is the host's, read-only): the path must exist and resolve below /usr (a host without the
    # merged-/usr layout is not supported, as the /bin and /lib symlinks above already assume)
    bashreal="$(realpath -e -- /usr/bin/bash 2>/dev/null)" && [ -x "$bashreal" ] && case "$bashreal" in /usr/*) true ;; *) false ;; esac \
        || unsupported "/usr/bin/bash is missing or resolves outside /usr (the merged-/usr layout is required)"
    # the memory scope (ds_s8 F8-2): the sandbox runs in its own transient systemd user scope with a memory cap, so tmpfs-class pages (in no
    # process's RSS, invisible to the OOM killer) are charged to THAT scope and a runaway is killed inside it. The cap is VERIFIED by reading
    # memory.max and memory.swap.max back from a process started the same way; a host without a usable user scope is reported, not hidden
    memmax="${HELIX_FIXTURE_MEMMAX_MIB:-2048}"
    case "$memmax" in ''|*[!0-9]*|0*) die "HELIX_FIXTURE_MEMMAX_MIB='$memmax' is not a positive integer" ;; esac
    [ "$memmax" -ge 32 ] && [ "$memmax" -le 1048576 ] || die "HELIX_FIXTURE_MEMMAX_MIB=$memmax is outside 32..1048576"
    memcap=$((memmax * 1048576)); scope=(); scope_why="/usr/bin/systemd-run is missing"
    if [ -x /usr/bin/systemd-run ]; then
        scope_why="a transient user scope with MemoryMax=$memcap could not be created and read back"
        got="$( ( exec /usr/bin/systemd-run --user --scope --quiet --collect -p MemoryMax="$memcap" -p MemorySwapMax=0 /usr/bin/bash -c \
                  'g=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup); cat "$g/memory.max" "$g/memory.swap.max"' ) </dev/null 2>/dev/null | tr '\n' ' ')"
        if [ "$got" = "$memcap 0 " ]; then
            scope=(/usr/bin/systemd-run --user --scope --quiet --collect -p MemoryMax="$memcap" -p MemorySwapMax=0); scope_why=""
        fi
    fi
    if [ -n "$scope_why" ]; then
        [ "${HELIX_FIXTURE_REQUIRE_MEMSCOPE:-}" != 1 ] || unsupported "no per-sandbox memory scope ($scope_why) and HELIX_FIXTURE_REQUIRE_MEMSCOPE=1"
        echo "fixture_contain: note: no per-sandbox memory scope ($scope_why); only the per-tmpfs caps bound the sandbox's memory" >&2
    fi
    # the scratch dir must not be memory-backed beyond a small cap (ds_s8 F8-2a): on a ramfs, hugetlbfs or a tmpfs above 1 GiB (the default /tmp
    # of many hosts) it would be an unsized tmpfs, so a disk-backed fallback is used (HELIX_FIXTURE_SCRATCH_FALLBACK, default /var/tmp), else 77
    scratch_ok() { local ty bytes; ty="$(/usr/bin/stat -f -c %T -- "${1:?}")" || return 1
        case "$ty" in ramfs | hugetlbfs) return 1 ;;
            tmpfs) bytes="$(/usr/bin/stat -f -c '%b * %S' -- "$1")" || return 1; [ $((bytes)) -le 1073741824 ] ;; esac; }
    t="$(realpath -e -- "$(mktemp -d)")" || die "cannot create the scratch dir"
    if ! scratch_ok "$t"; then
        rmdir -- "${t:?}" || die "cannot remove the rejected scratch dir"
        fb="${HELIX_FIXTURE_SCRATCH_FALLBACK:-/var/tmp}"
        [ -d "$fb" ] && [ -w "$fb" ] || unsupported "the scratch dir would be memory-backed and the fallback '$fb' is not usable"
        t="$(realpath -e -- "$(mktemp -d -p "$fb")")" || die "cannot create the scratch dir in $fb"
        scratch_ok "$t" || { rmdir -- "${t:?}"; unsupported "the scratch dir would be memory-backed in the TMPDIR and in '$fb'"; }
    fi
    # the scratch dir is removed on exit, TERM, INT and HUP (not on SIGKILL); the path is expanded when the function RUNS (review S2-3)
    scrub() { chmod -R u+rwX -- "${t:?}" 2>/dev/null; rm -rf -- "${t:?}" 2>/dev/null; [ ! -e "${t:?}" ] || { echo "fixture_contain: the scratch dir $t could not be removed" >&2; return 1; }; }
    trap 'scrub' EXIT
    priv="$t/priv"
    for f in "scripts/gates/$name" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh \
             scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh; do
        [ -f "$root/$f" ] || die "missing $root/$f"
        mkdir -p -- "$priv/${f%/*}" && cp -- "$root/$f" "$priv/$f" || die "copy $f"
    done
    mkdir -p -- "$t/home" || die "mkdir home"
    # the host's namespaces, by inode: the probe requires each of the sandbox's to differ (review S3-2)
    hostns=""
    for k in cgroup ipc mnt net pid user uts; do hostns="$hostns $k=$(readlink "/proc/self/ns/$k")"; done
    # the explicit environment of the sandbox: nothing else is inherited
    envargs=(--setenv PATH /usr/bin:/bin --setenv HOME "$t/home" --setenv TMPDIR "$t" --setenv LC_ALL C
             --setenv HELIX_FIXTURE_CONTAINED 1 --setenv HELIX_FIXTURE_T "$t" --setenv HELIX_FIXTURE_CALLER "$root"
             --setenv HELIX_FIXTURE_HOSTNS "${hostns# }"
             --setenv HELIX_FIXTURE_T_ID "$(/usr/bin/stat -c '%d:%i' -- "$t")" --setenv HELIX_FIXTURE_CALLER_ID "$(/usr/bin/stat -c '%d:%i' -- "$root"),$(/usr/bin/stat -c '%d:%i' -- "$root/.git" 2>/dev/null || echo 0:0)")
    passnames=""
    for n in ${HELIX_FIXTURE_PASSENV:-}; do
        [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "HELIX_FIXTURE_PASSENV: bad name '$n'"
        case "$n" in
            DBUS_* | XDG_* | SSH_* | GPG_* | LD_* | BASH_ENV | ENV | GIT_* | HELIX_FIXTURE_* | HOME | TMPDIR) die "HELIX_FIXTURE_PASSENV: '$n' is refused" ;;
        esac
        if [ "${!n+x}" = x ]; then envargs+=(--setenv "$n" "${!n}"); passnames="$passnames $n"; fi
    done
    envargs+=(--setenv HELIX_FIXTURE_PASSNAMES "${passnames# }")
    # file system: empty root + /usr + /etc read-only, compat symlinks, private /tmp and /run, the scratch dir read-write
    binds=(--ro-bind /usr /usr --ro-bind /etc /etc)
    for l in bin lib lib64 sbin; do
        if [ -L "/$l" ]; then binds+=(--symlink "$(readlink "/$l")" "/$l"); elif [ -d "/$l" ]; then binds+=(--ro-bind "/$l" "/$l"); fi
    done
    mounts="$t"; ro_list=(); IFS=: read -r -a ro_list <<<"${HELIX_FIXTURE_ROBIND:-}"
    for p in "${ro_list[@]}" "${extra_ro[@]}"; do
        [ -n "$p" ] || continue
        case "$p" in /*) ;; *) die "HELIX_FIXTURE_ROBIND: '$p' is not absolute" ;; esac
        [ -e "$p" ] || die "HELIX_FIXTURE_ROBIND: '$p' does not exist"
        # a read-only mount does not stop connect() on a socket, a write to a fifo, or a device (review S3-5): only plain files and plain directories
        rp="$(realpath -e -- "$p")" || die "HELIX_FIXTURE_ROBIND: cannot resolve '$p'"
        if [ -d "$rp" ]; then
            # the scan must be COMPLETE: find's exit status and stderr are checked, so a directory it cannot list (mode 0111, a read error)
            # refuses the bind instead of passing it with the socket inside unseen (review ds_s4 F4-4)
            ferr="$t/.find_err.$$"
            bad="$(/usr/bin/find "$rp" \( -type s -o -type p -o -type b -o -type c \) -print -quit 2>"$ferr")"; frc=$?
            [ "$frc" = 0 ] && [ ! -s "$ferr" ] || die "HELIX_FIXTURE_ROBIND: '$p' could not be scanned completely (find rc $frc: $(head -c 200 "$ferr" | tr -c '\040-\176' '?')): refused"
            rm -f -- "$ferr"
            [ -z "$bad" ] || die "HELIX_FIXTURE_ROBIND: '$p' holds a socket, fifo or device ($bad): refused"
        else
            [ -f "$rp" ] || die "HELIX_FIXTURE_ROBIND: '$p' is not a regular file or a directory: refused"
        fi
        binds+=(--ro-bind "$rp" "$p"); mounts="$mounts:$p"  # the vetted, resolved path is what is bound (a symlink swapped after the scan is not followed)
    done
    base=(--unshare-all --unshare-user --disable-userns --die-with-parent --new-session --cap-drop ALL --hostname fixture
          --proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run "${binds[@]}" --bind "$t" "$t" --remount-ro / --remount-ro /dev
          --chdir "$t" --clearenv "${envargs[@]}" --setenv HELIX_FIXTURE_MOUNTS "$mounts")
    # the sandbox works here in principle (checked above), so a failure with THESE arguments is a defect of this helper: exit 2, not a SKIP
    if ! ( exec /usr/bin/python3 -I "$launcher" run --bwrap "$BWRAP" -- "${base[@]}" /usr/bin/true ) </dev/null >/dev/null 2>&1; then
        die "the sandbox arguments are rejected by bubblewrap although a minimal sandbox works: a defect, not a host limit"
    fi
    # run: stdin /dev/null; stdout and stderr one pipe; the launcher closes every fd above 2. The output reaches the caller's terminal
    # only through the filter: every byte that is not tab, newline or printable ASCII becomes '?' (no escape sequence, review S3-3)
    ( exec ${scope[@]+"${scope[@]}"} /usr/bin/python3 -I "$launcher" run --bwrap "$BWRAP" -- "${base[@]}" /usr/bin/prlimit --nproc=1024 -- /usr/bin/bash "$priv/scripts/gates/$name" "${args[@]}" </dev/null 2>&1 ) | sanitize
    rc="${PIPESTATUS[0]}"
    trap - EXIT
    scrub || { [ "$rc" != 0 ] || rc=2; }
    exit "$rc"
    ;;
sanitize) sanitize ;;
*) die "usage: fixture_contain.sh run <script> [args...] | probe | sanitize" ;;
esac
