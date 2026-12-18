#!/usr/bin/env bash
# fixture_contain.sh — containment for scripts that build throwaway git repositories (layer C)
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh builds fixture repositories and commits in them.
#   When a fixture failed, a git or cd command once acted on the CALLER's repository (an empty path stays in the current
#   directory). Rounds 3 to 6 tried to prevent that by reading the script text (a lexical checker over an open set of
#   interpreters) and each round lost to a new spelling. Round 7 ran the script under a read-only view of the WHOLE host
#   (`--ro-bind / /`); review S2 showed that this still lets the script AFFECT the caller through channels that are not a
#   write to a mounted path (the user's D-Bus session bus and systemd user manager, inherited file descriptors, the helper's
#   own trap). So this version does not start from the host and subtract: it starts from an EMPTY root and adds only what the
#   script needs. Nothing is reachable that was not put there.
#     run <script> [args...]   copy the files the script needs into a private root inside a fresh scratch dir, then run the copy
#                              in a bubblewrap sandbox built from minimal binds (see "Channels"); wait, remove the scratch dir,
#                              and exit with the script's status (2 if the scratch dir could not be removed);
#     probe                    verify from INSIDE that the sandbox is what `run` builds (every mount read-only except the
#                              scratch dir and the sandbox's own /dev /proc /tmp /run, no bus socket reachable, clean env,
#                              no caller path writable). The script calls it first and exits 2 on failure.
# Channels (the CLASS this helper closes, by property: every way a sandboxed process can affect the host or the caller)
#   file system        the root is an empty tmpfs; only /usr and /etc (read-only), the scratch dir (read-write), /proc, /dev,
#                      private tmpfs /tmp and /run are mounted; the caller's tree and $HOME are NOT mounted at all;
#   Unix sockets       no host socket path exists (/run is a private tmpfs, $HOME and /var are absent); abstract sockets are
#                      scoped to the network namespace, which is new (--unshare-all); D-Bus, the systemd user manager, ssh and
#                      gpg agents are therefore unreachable; the probe tries the well-known paths and requires failure;
#   inherited fds      every fd above 2 is closed before bwrap; stdin is /dev/null; stdout and stderr are PIPES (merged), so no
#                      caller file descriptor enters the sandbox;
#   environment        --clearenv, then an explicit minimal set (PATH, HOME, TMPDIR, LC_ALL, the HELIX_FIXTURE_* variables)
#                      plus names listed by the host in HELIX_FIXTURE_PASSENV (names that point at buses, agents, loaders or git
#                      state are refused); the probe requires that the bus and agent variables are absent;
#   /proc              new pid namespace and a /proc that belongs to it: host processes, their cwd, fd and mem are invisible;
#   terminal           --new-session: no controlling terminal, so TIOCSTI and /dev/tty are unavailable (the kernel switch
#                      dev.tty.legacy_tiocsti is not relied on);
#   signals            new pid namespace; --die-with-parent; the helper never signals a pid it did not start;
#   mounts/namespaces  user, mount, ipc, pid, net, uts and cgroup namespaces are new; capabilities are dropped;
#   delayed effects    --die-with-parent plus the pid namespace end every sandbox process when the helper exits; no systemd
#                      unit or timer can be started (see sockets); the test looks again after a delay;
#   the helper itself  the trap expands the scratch dir when it RUNS, not when it is set; a failed cleanup is a non-zero exit;
#                      bwrap is /usr/bin/bwrap, never found through PATH; a relative `--gate` path is resolved against the
#                      caller's cwd before entering.
# Honest limits (§11.4.6)
#   * this stops effects that go through a channel above. It does not stop reads of /usr and /etc, CPU and memory use, or
#     anything the script does inside its own scratch dir (that is the point), and it relies on bubblewrap and kernel user
#     namespaces behaving; the proof is tests/test_fixture_containment.sh, which OBSERVES the caller from outside and lists
#     what it did not run;
#   * the host's /etc is readable inside (no secret is meant to live there; a host that keeps one there should say so);
#   * a channel of a kind not listed is possible: the inventory is docs/findings/fixture_containment_inventory.md.
# No bubblewrap, no user namespaces, or an unusable /usr/bin/bwrap: `run` exits 77 with `reason=topology_unsupported` (the
# full-suite runner records a SKIP, not a FAIL). There is no switch that runs unprotected. Setup bugs exit 2.
# Usage: fixture_contain.sh run <script> [args...] | probe
#   Optional host-side inputs (set by the caller of the helper, never by the sandboxed script):
#     HELIX_FIXTURE_PASSENV   space-separated variable names to pass into the sandbox (test shims etc.)
#     HELIX_FIXTURE_ROBIND    colon-separated absolute existing paths to mount read-only at the same path
# Exit: the script's own status for run; 77 no usable sandbox on this host; 2 setup or containment failure; 0/2 for probe.
# Dependencies: bash, /usr/bin/bwrap (bubblewrap), python3 (probe), realpath, mktemp, cp, chmod. Classification: universal (§11.4.17).
set -u -o pipefail
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
export LC_ALL=C
BWRAP=/usr/bin/bwrap
die() { echo "fixture_contain: $1" >&2; exit 2; }
unsupported() { echo "fixture_contain: $1"; echo "fixture_contain: no sandbox on this host; nothing was run; reason=topology_unsupported"; exit 77; }

case "${1:-}" in
probe)
    [ "${HELIX_FIXTURE_CONTAINED:-}" = 1 ] || die "probe: not started by 'run' (HELIX_FIXTURE_CONTAINED is not 1)"
    [ -n "${HELIX_FIXTURE_T:-}" ] && [ -d "$HELIX_FIXTURE_T" ] || die "probe: no scratch dir"
    [ -n "${HELIX_FIXTURE_CALLER:-}" ] || die "probe: HELIX_FIXTURE_CALLER is not set (there is no default: the caller must be named)"
    case "$HELIX_FIXTURE_CALLER" in /*) ;; *) die "probe: HELIX_FIXTURE_CALLER is not absolute" ;; esac
    exec /usr/bin/python3 -I - "$HELIX_FIXTURE_T" "$HELIX_FIXTURE_CALLER" <<'PY'
import os, socket, sys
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
# 1. every mount entry must be read-only, except the scratch dir, /dev, /proc (and below) and private tmpfs /tmp, /run
seen_t = False
with open("/proc/self/mountinfo", encoding="utf-8") as f:
    for line in f:
        pre, _, post = line.rstrip("\n").partition(" - ")
        a, b = pre.split(), post.split()
        if len(a) < 6 or len(b) < 3: bad("cannot parse mountinfo: " + line.strip())
        mp, opts, fstype, sopts = unesc(a[4]), a[5].split(","), b[0], b[2].split(",")
        ro = "ro" in opts or "ro" in sopts
        if mp == t: seen_t = True
        if under(mp, t) or under(mp, "/dev") or under(mp, "/proc"): continue
        if mp in ("/tmp", "/run") and fstype == "tmpfs": continue
        if not ro: bad("mount %s (%s) is not read-only" % (mp, fstype))
if not seen_t: bad("the scratch dir is not a mount of its own: this is not the sandbox")
# 2. the caller (and its .git) must not be writable from here (it is not even mounted); /usr and /etc likewise
for d in (caller, caller + "/.git", "/usr", "/etc"):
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
# 4. no bus or agent socket can be connected, by any well-known path, and no bus variable is set
uid = os.getuid()
for k in ("DBUS_SESSION_BUS_ADDRESS", "SSH_AUTH_SOCK", "XDG_RUNTIME_DIR"):
    if k in os.environ: bad("environment variable %s is set inside the sandbox" % k)
for c in ("/run/user/%d/bus" % uid, "/run/user/%d/systemd/private" % uid, "/run/user/%d/gnupg/S.gpg-agent" % uid,
          "/run/user/%d/openssh_agent" % uid, "/run/dbus/system_bus_socket", "/var/run/dbus/system_bus_socket",
          "/run/systemd/private", "/run/systemd/journal/socket"):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(2)
    try:
        s.connect(c)
    except OSError:
        s.close(); continue
    bad("could connect to " + c)
# 5b. /tmp and /run are private tmpfs: empty, except the first path component that leads to the scratch dir
for d in ("/tmp", "/run"):
    leads = set(m[len(d) + 1:].split("/")[0] for m in [t] + [x for x in os.environ.get("HELIX_FIXTURE_MOUNTS", "").split(":") if x] if m.startswith(d + "/"))
    rest = [n for n in os.listdir(d) if n not in leads]
    if rest: bad("%s is not empty (%s): it is not the sandbox's private tmpfs" % (d, ",".join(sorted(rest)[:5])))
# 5. no inherited descriptor above 2 (the descriptors of the directory listing itself are excluded)
extra = []
for n in os.listdir("/proc/self/fd"):
    if not n.isdigit() or int(n) <= 2: continue
    try: tgt = os.readlink("/proc/self/fd/" + n)
    except OSError: continue
    if tgt.startswith("/proc/") and tgt.endswith("/fd"): continue
    extra.append(n)
if extra: bad("inherited file descriptors above 2: " + ",".join(sorted(extra)))
sys.exit(0)
PY
    ;;
run)
    shift
    [ $# -ge 1 ] || die "usage: run <script> [args...]"
    sut="$(realpath -e -- "$1")" || die "script not found: $1"; shift
    name="${sut##*/}"; gates="${sut%/*}"; root="$(realpath -e -- "$gates/../..")" || die "no root above $sut"
    [ "${gates##*/}" = gates ] || die "the script must live in <root>/scripts/gates"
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
    [ -x "$BWRAP" ] || unsupported "$BWRAP is missing"
    t="$(realpath -e -- "$(mktemp -d)")" || die "cannot create the scratch dir"
    # the scratch dir is always removed; the path is expanded when the function RUNS (review S2-3), a failure is reported
    scrub() { chmod -R u+rwX -- "${t:?}" 2>/dev/null; rm -rf -- "${t:?}" 2>/dev/null; [ ! -e "${t:?}" ]; }
    trap 'scrub' EXIT
    priv="$t/priv"
    for f in "scripts/gates/$name" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh \
             scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh; do
        [ -f "$root/$f" ] || die "missing $root/$f"
        mkdir -p -- "$priv/${f%/*}" && cp -- "$root/$f" "$priv/$f" || die "copy $f"
    done
    mkdir -p -- "$t/home" || die "mkdir home"
    # the explicit environment of the sandbox: nothing else is inherited
    envargs=(--setenv PATH /usr/bin:/bin --setenv HOME "$t/home" --setenv TMPDIR "$t" --setenv LC_ALL C
             --setenv HELIX_FIXTURE_CONTAINED 1 --setenv HELIX_FIXTURE_T "$t" --setenv HELIX_FIXTURE_CALLER "$root")
    for n in ${HELIX_FIXTURE_PASSENV:-}; do
        [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "HELIX_FIXTURE_PASSENV: bad name '$n'"
        case "$n" in
            DBUS_* | XDG_* | SSH_* | GPG_* | LD_* | BASH_ENV | ENV | GIT_* | HELIX_FIXTURE_* | HOME | TMPDIR) die "HELIX_FIXTURE_PASSENV: '$n' is refused" ;;
        esac
        [ "${!n+x}" = x ] && envargs+=(--setenv "$n" "${!n}")
    done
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
        binds+=(--ro-bind "$p" "$p"); mounts="$mounts:$p"
    done
    base=(--unshare-all --die-with-parent --new-session --cap-drop ALL --hostname fixture
          --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run "${binds[@]}" --bind "$t" "$t" --remount-ro /
          --chdir "$t" --clearenv "${envargs[@]}" --setenv HELIX_FIXTURE_MOUNTS "$mounts")
    # does a sandbox work at all here (user namespaces off, nested sandbox, seccomp)? then this host cannot run it: SKIP, not FAIL
    if ! ( exec "$BWRAP" "${base[@]}" /usr/bin/true ) </dev/null >/dev/null 2>&1; then
        unsupported "bubblewrap cannot create a sandbox here (user namespaces disabled, nested sandbox or seccomp)"
    fi
    # run: fds above 2 closed, stdin /dev/null, stdout and stderr one pipe
    (
        for f in /proc/self/fd/*; do n="${f##*/}"; case "$n" in '' | *[!0-9]*) continue ;; esac; [ "$n" -gt 2 ] && eval "exec $n>&-"; done 2>/dev/null
        exec "$BWRAP" "${base[@]}" /usr/bin/bash "$priv/scripts/gates/$name" "${args[@]}" </dev/null 2>&1
    ) | cat
    rc="${PIPESTATUS[0]}"
    trap - EXIT
    if ! scrub; then echo "fixture_contain: the scratch dir $t could not be removed" >&2; [ "$rc" != 0 ] || rc=2; fi
    exit "$rc"
    ;;
*) die "usage: fixture_contain.sh run <script> [args...] | probe" ;;
esac
