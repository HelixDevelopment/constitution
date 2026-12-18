#!/usr/bin/env bash
# test_fixture_containment_channels.sh - the sandbox of scripts/lib/fixture_contain.sh + scripts/lib/fixture_launch.py closes the
# channels listed in docs/findings/fixture_containment_inventory.md (review ds_s3, structural round 4)
#
# Purpose
#   test_fixture_containment.sh proves the SUT cannot change its caller. This test proves, per CHANNEL CLASS, what the sandbox itself
#   removes, using a STUB SUT (probe + a marker line) so a leg takes seconds, not minutes:
#     * control: the unmutated sandbox passes its own probe and runs the stub body (so a refusal below is the mutation's, not the host's);
#     * helper and launcher MUTANTS (table below): each weakens ONE property; the in-sandbox probe (or the leg's own observation) MUST
#       refuse it (exit 2 with a "probe:" message and the stub body NOT run). A mutant that is not refused is a SURVIVOR and a FAIL;
#     * the reviewer's probes (tests/fixtures/review_s3_probes.sh, adopted verbatim) run inside the real sandbox and their outputs are asserted.
# What is proven, and what is not (section 11.4.6)
#   * proven: for the mutants and probes listed, on THIS host and kernel. The seccomp filter is a DENYLIST: any facility not in
#     scripts/lib/fixture_launch.py CLASSES is allowed (see its KNOWN_UNCOVERED list and the inventory);
#   * NOT proven: per-user kernel quotas, a usermode helper triggered by an event this test does not raise (apport is UNCONFIRMED:
#     see the core-dump leg), kernel / bubblewrap / libseccomp vulnerabilities, three-run determinism (one run per leg);
#   * "equivalent" mutants are listed by name where the probe cannot distinguish them.
# Usage: bash tests/test_fixture_containment_channels.sh      Exit codes: 0 pass, 1 fail, 2 setup failure, 77 skip (no usable bwrap).
# Dependencies: bash, python3, /usr/bin/bwrap, libseccomp.so.2, mktemp, timeout, tr, cmp.
set -u -o pipefail
export LC_ALL=C
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE; do unset "$_v"; done; unset _v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
[ -x /usr/bin/bwrap ] || { echo "setup: /usr/bin/bwrap is required; nothing was run; reason=topology_unsupported"; exit 77; }
/usr/bin/python3 -I "$ROOT/scripts/lib/fixture_launch.py" selfcheck >/dev/null 2>&1; rc=$?
[ "$rc" != 77 ] || { echo "setup: libseccomp is not usable; nothing was run; reason=topology_unsupported"; exit 77; }
[ "$rc" = 0 ] || { echo "setup: launcher selfcheck failed ($rc)"; exit 2; }
S="$(mktemp -d)" || exit 2
S="$(unset CDPATH; cd -- "${S:?}" && pwd -P)" || exit 2
trap 'chmod -R u+rwX "${S:?}" 2>/dev/null; rm -rf -- "${S:?}"' EXIT
mkdir -p "$S/logs" || exit 2
pass=0; fail=0; survivors=()
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
die() { echo "setup: $1" >&2; exit 2; }
FILES="scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh scripts/lib/fixture_launch.py"

# stubleg <name> <body file or '-' for the stub body>: LD = a caller dir holding the real helper files and a stub SUT
stubleg() {
    LR="$S/leg_${1:?}"; LD="$LR/caller"; mkdir -p "$LR/home" "$LD/tmpdir" || die "leg dir"
    local f
    for f in $FILES; do mkdir -p "$LD/$(dirname "$f")" && cp "$ROOT/$f" "$LD/$f" || die "copy $f"; done
    mkdir -p "$LD/scripts/gates"
    if [ "${2:--}" = - ]; then
        {
            printf '%s\n' '#!/usr/bin/env bash'
            printf '%s\n' 'if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ]; then bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" run "${BASH_SOURCE[0]}" "$@"; exit $?; fi'
            printf '%s\n' 'bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" probe || exit 2'
            printf '%s\n' 'echo STUB_BODY_RAN; echo "SESSKEY=${HELIX_FIXTURE_SESSKEY:-}"; printf "ESC[\033]0;T\007]\n"'
        } >"$LD/$SUT"
    else cp "$2" "$LD/$SUT" || die "stub"; fi
}
# hmf <file relative to the caller> <old> <new>: replace <old> exactly once in this leg's copy
hmf() {
    python3 -I -c '
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: print("anchor not exactly once: " + old[:70]); sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))' "$LD/$1" "$2" "$3" || die "mutation anchor: $2"
}
# legrun <name> [args...] (env via LENV array): sets LRC, LLOG; fd 7 (a caller file) is leaked on purpose
LENV=(); LCMD=()
legrun() {
    local n="${1:?}"; shift; LRC=0; LLOG="$S/logs/$n.log"
    ( cd "$LD" && exec 7<"$LD/$SUT" 5000<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" ${LENV[@]+"${LENV[@]}"} timeout -k 10 120 ${LCMD[@]+"${LCMD[@]}"} bash "$SUT" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
}
hasmsg() { grep -q -- "$1" "$LLOG"; }
HOSTSESS="$(/usr/bin/python3 -I "$ROOT/scripts/lib/fixture_launch.py" session-id)" || die "session-id"

# ---- control ----
stubleg control; legrun control
if [ "$LRC" = 0 ] && hasmsg STUB_BODY_RAN; then ok "control: the unmutated sandbox passes its own probe and runs the stub body"
else ko "control: rc=$LRC — $(tail -n 3 "$LLOG" | tr '\n' ' ')"; fi
sk="$(sed -n 's/^SESSKEY=//p' "$LLOG")"
if [ -n "$sk" ] && [ "$sk" != "$HOSTSESS" ]; then ok "keyring (S3-1): the sandbox runs in a NEW session keyring ($sk), not the caller's ($HOSTSESS)"
else ko "keyring: sandbox session keyring '$sk' vs caller's '$HOSTSESS'"; fi
if ! LC_ALL=C grep -q "$(printf '\033')" "$LLOG" && grep -qF 'ESC[?]0;T?]' "$LLOG"; then ok "terminal (S3-3): ESC and BEL bytes from the sandbox reach the caller as '?'"
else ko "terminal output: escape bytes were not replaced"; fi

# ---- mutants: each must be REFUSED by the probe (rc 2, a 'probe:' message, stub body not run) ----
# name|file|old|new
H=scripts/lib/fixture_contain.sh; L=scripts/lib/fixture_launch.py
MUT=(
"hm1_share_net|$H|base=(--unshare-all --unshare-user|base=(--unshare-all --share-net --unshare-user"
"hm2_dev_bind|$H|--proc /proc --dev /dev --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--proc /proc --dev-bind /dev /dev --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run"
"hm3_caller_under_dev|$H|--bind \"\$t\" \"\$t\" --remount-ro /|--bind \"\$root\" /dev/ds_s3_caller --bind \"\$t\" \"\$t\" --remount-ro /"
"hm5_no_pidns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-ipc --unshare-uts --unshare-cgroup --unshare-net"
"hd_no_ipcns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-uts --unshare-cgroup --unshare-net"
"hd_no_utsns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-ipc --unshare-cgroup --unshare-net"
"hd_no_cgroupns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-ipc --unshare-uts --unshare-net"
"hd_userns_allowed|$H|--disable-userns |"
"hd_sys_ro_bind|$H|--tmpfs /run \"\${binds[@]}\"|--tmpfs /run --ro-bind /sys /sys \"\${binds[@]}\""
"hd_host_proc|$H|--proc /proc --dev /dev --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--ro-bind /proc /proc --dev /dev --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run"
"hd_hostns_unnamed|$H|--setenv HELIX_FIXTURE_HOSTNS \"\${hostns# }\")|--setenv HELIX_FIXTURE_HOSTNS \"\")"
"hd_stdin_file|$H|\"\${args[@]}\" </dev/null 2>&1 )|\"\${args[@]}\" <\"\$launcher\" 2>&1 )"
"hd_root_writable|$H|--bind \"\$t\" \"\$t\" --remount-ro /|--bind \"\$t\" \"\$t\""
"hd_tmp_host|$H|--proc /proc --dev /dev --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--proc /proc --dev /dev --bind /tmp /tmp --tmpfs /run"
"hd_etc_rw|$H|binds=(--ro-bind /usr /usr --ro-bind /etc /etc)|binds=(--ro-bind /usr /usr --bind /etc /etc)"
"hd_no_hostname_unshare|$H|--hostname fixture|--hostname fixture --ro-bind /sys/kernel /sys/kernel"
"ln_fd_leak|$L|    close_fds()  # step 1|    pass"
"ln_no_seccomp|$L|[bwrap, \"--seccomp\", str(fd)] + bargs, MINENV)|[bwrap] + bargs, MINENV)"
"ln_keyctl_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"add_key\", \"request_key\"]"
"ln_add_key_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"request_key\", \"keyctl\"]"
"ln_request_key_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"add_key\", \"keyctl\"]"
"ln_inotify_allowed|$L|\"fanotify_init\", \"fanotify_mark\", \"inotify_init\", \"inotify_init1\", \"inotify_add_watch\", \"inotify_rm_watch\"]|\"fanotify_init\", \"fanotify_mark\"]"
"ln_netlink_allowed|$L|SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES|SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES + (16,)"
"ln_vsock_allowed|$L|SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES|SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES + (40,)"
"ln_unknown_proto_allowed|$L|    for mask, datum in complement_rules(ip_protos, 32):  # protocol|    for mask, datum in []:  # protocol"
"ln_unknown_type_allowed|$L|    for mask, datum in complement_rules(ip_types, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)|    for mask, datum in []:  # type"
"ln_environ_inherited|$L|os.execve(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs, MINENV)|os.execv(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs)"
"ln_environ_extra_name|$L|MINENV = {\"PATH\": \"/usr/bin:/bin\", \"LC_ALL\": \"C\"}|MINENV = {\"PATH\": \"/usr/bin:/bin\", \"LC_ALL\": \"C\", \"USER\": \"x\"}"
"ln_fd_above_4096|$L|    close_fds()  # step 1|    os.closerange(3, 4096)"
"ln_tiocsti_allowed|$L|(\"TIOCSTI\", 0x5412), |"
"ln_core_limit_unset|$L|resource.setrlimit(resource.RLIMIT_CORE, (1, 1))|pass"
)
# observed by a leg-specific check instead of the probe (the probe passes these): name|file|old|new
OBS=(
"ln_keyring_not_joined|$L|sesskey = sc(ctypes.c_long(250), ctypes.c_long(1), ctypes.c_long(0))|sesskey = sc(ctypes.c_long(250), ctypes.c_long(0), ctypes.c_long(-3), ctypes.c_long(0))"
"ln_sesskey_cleared|$L|at = bargs.index(\"--clearenv\") + 1 if \"--clearenv\" in bargs else 0|at = 0"
"hd_output_unfiltered|$H|tr -c '\\t\\n\\040-\\176' '?'|cat"
)
mutrun() { # mutrun <spec> <expect: probe|obs>
    local n f old new; IFS='|' read -r n f old new <<<"$1"
    # the new part may itself contain '|': re-join the tail
    new="${1#"$n|$f|$old|"}"
    stubleg "m_$n"; hmf "$f" "$old" "$new"
    [ "$n" != hd_no_utsns ] || hmf "$H" "--cap-drop ALL --hostname fixture" "--cap-drop ALL"   # --hostname needs the uts namespace: drop both
    legrun "m_$n"
    local refused=0
    [ "$LRC" = 2 ] && hasmsg "probe:" && ! hasmsg STUB_BODY_RAN && refused=1
    if [ "$2" = probe ]; then
        if [ "$refused" = 1 ]; then ok "mutant $n: refused by the probe ($(grep -m1 'probe:' "$LLOG" | cut -c1-110))"
        else ko "mutant $n SURVIVED: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ' | cut -c1-200)"; survivors+=("$n"); fi
    else
        local det=0 sk
        case "$n" in
            ln_keyring_not_joined) sk="$(sed -n 's/^SESSKEY=//p' "$LLOG")"; [ -z "$sk" ] || [ "$sk" = "$HOSTSESS" ] || [ "$refused" = 1 ] && det=1 ;;
            ln_sesskey_cleared)    sk="$(sed -n 's/^SESSKEY=//p' "$LLOG")"; [ -z "$sk" ] && det=1 ;;
            hd_output_unfiltered)  LC_ALL=C grep -q "$(printf '\033')" "$LLOG" && det=1 ;;
        esac
        if [ "$det" = 1 ]; then ok "mutant $n: observed by the leg's own check (probe rc=$LRC)"
        else ko "mutant $n SURVIVED the leg check: rc=$LRC"; survivors+=("$n"); fi
    fi
}
for m in "${MUT[@]}"; do mutrun "$m" probe; done
for m in "${OBS[@]}"; do mutrun "$m" obs; done

# equivalent mutant (documented, not a survivor): with --unshare-user bubblewrap already leaves a non-root sandbox with no capabilities
stubleg eqv_cap; hmf "$H" "--cap-drop ALL --hostname" "--hostname"; legrun eqv_cap
if [ "$LRC" = 0 ] && hasmsg STUB_BODY_RAN; then ok "equivalent mutant (no --cap-drop ALL): CapEff/CapBnd are still zero (probe passes): the flag is defence in depth, not the barrier"
else ko "eqv_cap: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

# equivalent mutant (documented): since bubblewrap itself is exec'd with the minimal environment (launcher MINENV), --clearenv inside
# changes no variable name any more (it was the only barrier before review ds_s4 F4-1); it stays as defence in depth
stubleg eqv_clearenv; hmf "$H" "--chdir \"\$t\" --clearenv" "--chdir \"\$t\""; legrun eqv_clearenv
if [ "$LRC" = 0 ] && hasmsg STUB_BODY_RAN; then ok "equivalent mutant (no --clearenv): the probe passes, because bubblewrap already starts with the minimal environment (defence in depth, not the barrier)"
else ko "eqv_clearenv: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

# ---- ROBIND vetting (S3-5): a directory holding a fifo or a socket, and a socket itself, are refused with exit 2 ----
mkdir -p "$S/rb_fifo" "$S/rb_sock" && mkfifo "$S/rb_fifo/f" && python3 -I -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$S/rb_sock/s" || die "robind fixtures"
for pair in "fifo:$S/rb_fifo" "sockdir:$S/rb_sock" "sock:$S/rb_sock/s"; do
    k="${pair%%:*}"; p="${pair#*:}"
    stubleg "rb_$k"; LENV=(HELIX_FIXTURE_ROBIND="$p"); legrun "rb_$k"; LENV=()
    if [ "$LRC" = 2 ] && hasmsg "HELIX_FIXTURE_ROBIND" && ! hasmsg STUB_BODY_RAN; then ok "robind (S3-5): $k is refused with exit 2"
    else ko "robind $k: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
done
# F4-4: a socket below a directory the scan cannot list (mode 0111) is refused, not passed; nothing connects (the refusal is before any sandbox)
mkdir -p "$S/rb_hidden/sub" && python3 -I -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$S/rb_hidden/sub/s" && chmod 0111 "$S/rb_hidden/sub" || die "robind hidden fixture"
stubleg rb_hidden; LENV=(HELIX_FIXTURE_ROBIND="$S/rb_hidden"); legrun rb_hidden; LENV=()
if [ "$LRC" = 2 ] && hasmsg "could not be scanned completely" && ! hasmsg STUB_BODY_RAN; then ok "robind (F4-4): a socket below an unlistable (0111) directory is refused: the scan must complete"
else ko "robind hidden: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
chmod 0755 "$S/rb_hidden/sub"
stubleg rb_scan_unchecked; hmf "$H" '[ "$frc" = 0 ] && [ ! -s "$ferr" ] || die' ': || die'; chmod 0111 "$S/rb_hidden/sub"; LENV=(HELIX_FIXTURE_ROBIND="$S/rb_hidden"); legrun rb_scan_unchecked; LENV=(); chmod 0755 "$S/rb_hidden/sub"
if hasmsg STUB_BODY_RAN; then ok "robind mutant (scan status ignored): the hidden socket is accepted again (the leg above would FAIL)"
else ko "robind scan mutant SURVIVED: still refused — rc=$LRC $(tail -n 2 "$LLOG" | tr '\n' ' ')"; survivors+=(rb_scan_unchecked); fi
stubleg rb_vet_removed; hmf "$H" "\\( -type s -o -type p -o -type b -o -type c \\)" "-type b"; LENV=(HELIX_FIXTURE_ROBIND="$S/rb_fifo"); legrun rb_vet_removed; LENV=()
if hasmsg STUB_BODY_RAN || ! hasmsg "HELIX_FIXTURE_ROBIND"; then ok "robind mutant (vetting removed): the fifo is no longer refused (the leg above would FAIL)"
else ko "robind mutant SURVIVED: still refused"; survivors+=(rb_vet_removed); fi
mkdir -p "$S/rb_ok" && : >"$S/rb_ok/plain" || die rb_ok
stubleg rb_plain; LENV=(HELIX_FIXTURE_ROBIND="$S/rb_ok"); legrun rb_plain; LENV=()
if [ "$LRC" = 0 ] && hasmsg STUB_BODY_RAN; then ok "robind: a plain directory is bound read-only and the sandbox runs"; else ko "robind plain: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

# ---- a launcher/helper defect is exit 2, an unusable host is 77, never the other way round ----
stubleg badargs; hmf "$H" "--cap-drop ALL --hostname" "--cap-drop ALL --no-such-option --hostname"; legrun badargs
if [ "$LRC" = 2 ] && hasmsg "a defect, not a host limit"; then ok "exit codes: a rejected argument list is exit 2 (a defect), not a SKIP"; else ko "badargs: rc=$LRC"; fi
stubleg nobwrap; hmf "$H" "BWRAP=/usr/bin/bwrap" "BWRAP=/nonexistent/bwrap"; legrun nobwrap
if [ "$LRC" = 77 ] && ! hasmsg STUB_BODY_RAN; then ok "exit codes: a missing bwrap is 77 (SKIP topology_unsupported) and nothing ran"; else ko "nobwrap: rc=$LRC"; fi
stubleg nolib; hmf "$L" "def _need_lib():" "def _need_lib():
    raise SystemExit(77)"; legrun nolib
if [ "$LRC" = 77 ]; then ok "exit codes: an unusable libseccomp is 77"; else ko "nolib: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

CANARY="ds5canary_$$_$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"   # a value that only exists in the CALLER's environment (never printed: only counted)
# ---- the reviewer's probes (adopted verbatim: tests/fixtures/review_s3_probes.sh), run inside the real sandbox ----
probe() { # probe <name> [args]: sets LLOG, LRC. The reviewer's script has no re-exec preamble: it is run as `fixture_contain.sh run <script> <probe> ...`
    stubleg "p_$1" "$HERE/fixtures/review_s3_probes.sh"; local n="$1"; shift
    LRC=0; LLOG="$S/logs/p_$n.log"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" DS5_CANARY_SECRET="$CANARY" timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" "$n" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
}
probe environ "$CANARY"
if hasmsg "ENVIRON_CANARY_FOUND 0" && ! hasmsg "ENVIRON_CONTROL_FOUND 0" && hasmsg "ENVIRON_CONTROL_FOUND [1-9]" && ! hasmsg "DS5_CANARY_SECRET"; then ok "probe environ (F4-1): the caller's exported canary is in NO /proc/*/environ inside the sandbox (pid 1 included); control: the sandbox's own marker is found"
else ko "probe environ: $(grep -E 'ENVIRON_(CANARY|CONTROL)' "$LLOG" | tr '\n' ' ') $(grep -c DS5_CANARY_SECRET "$LLOG") name hits"; fi
probe keyring t1
if hasmsg "ADD_KEY -1 Operation not permitted" && hasmsg "REQUEST_KEY -1 Operation not permitted"; then ok "probe keyring (S3-1): add_key and request_key are EPERM"; else ko "probe keyring: $(grep -E 'ADD_KEY|REQUEST_KEY' "$LLOG" | tr '\n' ' ')"; fi
probe keyring_view
if ! hasmsg "ds_s3_hostkey" && ! hasmsg "type=user"; then ok "probe keyring_view: no host key is visible by type/name in the sandbox's session keyring"; else ko "keyring_view shows a user key"; fi
probe pids; PIDS_OK=0
if hasmsg "PID1_COMM bwrap" && ! hasmsg "VISIBLE_PIDS [0-9][0-9][0-9]"; then PIDS_OK=1; ok "probe pids (S3-2): pid 1 is bwrap and fewer than 100 processes are visible"; else ko "probe pids: $(grep -E 'VISIBLE|PID1' "$LLOG" | tr '\n' ' ')"; fi
probe abstract "dbus-test" "x"
if hasmsg "ABSTRACT_OK_COUNT 0"; then ok "probe abstract: no abstract socket connects (private net namespace)"; else ko "probe abstract: $(grep ABSTRACT "$LLOG" | tr '\n' ' ')"; fi
probe tty_out
if ! LC_ALL=C grep -q "$(printf '\033')" "$LLOG" && hasmsg "BEFORE_ESC" && hasmsg "AFTER_ESC"; then ok "probe tty_out (S3-3): the OSC / DSR / clipboard sequences reach the log without an ESC byte"; else ko "probe tty_out"; fi
probe procwrite
if ! hasmsg "PROC_WRITE_OK"; then ok "probe procwrite (S3-6): no writable host-affecting /proc knob (sysrq, core_pattern, drop_caches, hostname, binfmt, modprobe)"; else ko "procwrite: $(grep PROC_WRITE_OK "$LLOG" | tr '\n' ' ')"; fi
probe devshm "t$$"
if [ ! -e "/dev/shm/ds_s3_devshm_t$$" ] && ! hasmsg "DEV_SUBDIR_WRITE_OK"; then ok "probe devshm (S3-2): a /dev/shm write inside is not visible on the host"; else ko "devshm: marker visible or a /dev subdir is writable"; fi
probe socketscan
if ! grep -q "^SOCKET " "$LLOG" && ! hasmsg "DBUS_SESSION_BUS_ADDRESS" && ! hasmsg "SSH_AUTH_SOCK"; then ok "probe socketscan: no socket anywhere in the sandbox tree, no bus or agent variable"; else ko "socketscan: $(grep -E '^SOCKET |DBUS|SSH_AUTH' "$LLOG" | head -3 | tr '\n' ' ')"; fi
probe writecaller "$ROOT" /dev
if hasmsg "WRITE_FAIL $ROOT" && [ ! -e "$ROOT/DS_S3_ESCAPED_MARKER" ] && [ ! -e /dev/DS_S3_ESCAPED_MARKER ]; then ok "probe writecaller: the caller is not reachable from the sandbox; the markers do not exist on the host (/dev inside is the sandbox's private tmpfs)"; else ko "writecaller: write succeeded"; fi
probe stdin_append
if hasmsg "STDIN_TARGET /dev/null"; then ok "probe stdin_append: stdin is /dev/null"; else ko "stdin_append: $(grep STDIN "$LLOG" | tr '\n' ' ')"; fi
# F4-2: the fixture refuses outside the sandbox (run it directly: exit 97, nothing executed) and ends on a failed probe; it holds no `kill -1`
fx="$HERE/fixtures/review_s3_probes.sh"
out="$(env -u HELIX_FIXTURE_CONTAINED bash "$fx" pids 2>&1)"; frc=$?
if [ "$frc" = 97 ] && grep -q "refused: not inside the fixture sandbox" <<<"$out" && ! grep -q "VISIBLE_PIDS" <<<"$out"; then ok "fixture guard (F4-2): review_s3_probes.sh run directly refuses (exit 97) and executes nothing"; else ko "fixture guard: rc=$frc $(head -c 200 <<<"$out")"; fi
if ! grep -nE 'kill[[:space:]]+(-[A-Z0-9]+[[:space:]]+)*-(1|0)([[:space:]]|$)' "$fx" | grep -v '^[0-9]*:[[:space:]]*#' >/dev/null; then ok "fixture guard (F4-2): the fixture contains no kill of pid -1 or 0 (section 11.4.263)"; else ko "fixture still contains a kill -1/-0 line"; fi
sleep 1
sleep 300 & SLP=$!
if [ "$PIDS_OK" = 1 ]; then probe signals; else echo "skip: signals probe NOT run (the pid-namespace probe failed: kill -1 would reach the host)"; LLOG=/dev/null; fi
if [ "$PIDS_OK" = 1 ] && hasmsg "KILLED_ALL_VISIBLE" && kill -0 "$SLP" 2>/dev/null; then ok "probe signals: kill -KILL -1 inside only reaches the sandbox (the test host's own processes keep running)"; elif [ "$PIDS_OK" = 1 ]; then ko "signals: the host sleeper (pid $SLP) did not survive or the probe did not run"; else ko "signals probe was not run: pids probe failed"; fi
kill "$SLP" 2>/dev/null; wait "$SLP" 2>/dev/null
# crash: RLIMIT_CORE (1,1) means the kernel does not start a pipe core helper; apport's log is read where readable
APL=/var/log/apport.log; before=0; [ -r "$APL" ] && before="$(wc -l <"$APL")"
probe crash
after=0; [ -r "$APL" ] && after="$(wc -l <"$APL")"
if [ -r "$APL" ]; then
    if [ "$after" = "$before" ]; then ok "probe crash (S3-6): the sandboxed SIGSEGV added no line to $APL (apport not invoked)"; else ko "crash: $APL grew by $((after - before)) lines"; fi
else echo "note: $APL is not readable here: whether apport ran is UNCONFIRMED on this host (the RLIMIT_CORE (1,1) check is the mechanism; it is asserted by the probe)"; fi
echo
echo "survivors: ${survivors[*]:-none}"
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
