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
            printf '%s\n' 'echo STUB_BODY_RAN; echo "SESSKEY=${HELIX_FIXTURE_SESSKEY:-}"; printf "ESC[\033]0;T\007]\n"; printf "ERR[\033]0;E\007]\n" >&2'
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
    local n="${1:?}"; shift; LRC=0; LLOG="$S/logs/$n.log"; local t0; t0="$(date +%s.%N)"
    ( cd "$LD" && exec 7<"$LD/$SUT" 5000<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" ${LENV[@]+"${LENV[@]}"} timeout -k 10 120 ${LCMD[@]+"${LCMD[@]}"} bash "$SUT" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    legtime "$n" "$t0"
}
# every leg's start and end (epoch seconds) is appended to $HELIX_TEST_LEGTIMES when it is set, so a host-side watcher's events can be attributed to a leg
legtime() { [ -z "${HELIX_TEST_LEGTIMES:-}" ] || printf 'LEG %s %s %s\n' "$1" "$2" "$(date +%s.%N)" >>"$HELIX_TEST_LEGTIMES"; }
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
if grep -qF 'ERR[?]0;E?]' "$LLOG"; then ok "terminal (F6-4): ESC and BEL bytes written to STDERR by the sandbox also reach the caller as '?' (stderr and stdout share one pipe)"; else ko "terminal output: the stderr escape bytes were not replaced: $(grep -F 'ERR[' "$LLOG" | head -1 | cat -v)"; fi

# ---- mutants: each must be REFUSED by the probe (rc 2, a 'probe:' message, stub body not run) ----
# name|file|old|new
H=scripts/lib/fixture_contain.sh; L=scripts/lib/fixture_launch.py
MUT=(
"hm1_share_net|$H|base=(--unshare-all --unshare-user|base=(--unshare-all --share-net --unshare-user"
"hm2_dev_bind|$H|--proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--proc /proc --dev-bind /dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run"
"hm3_caller_under_dev|$H|--bind \"\$t\" \"\$t\" --remount-ro /|--bind \"\$root\" /dev/ds_s3_caller --bind \"\$t\" \"\$t\" --remount-ro /"
"hm5_no_pidns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-ipc --unshare-uts --unshare-cgroup --unshare-net"
"hd_no_ipcns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-uts --unshare-cgroup --unshare-net"
"hd_no_utsns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-ipc --unshare-cgroup --unshare-net"
"hd_no_cgroupns|$H|base=(--unshare-all --unshare-user|base=(--unshare-user --unshare-pid --unshare-ipc --unshare-uts --unshare-net"
"hd_userns_allowed|$H|--disable-userns |"
"hd_sys_ro_bind|$H|--tmpfs /run \"\${binds[@]}\"|--tmpfs /run --ro-bind /sys /sys \"\${binds[@]}\""
"hd_host_proc|$H|--proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--ro-bind /proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run"
"hd_hostns_unnamed|$H|--setenv HELIX_FIXTURE_HOSTNS \"\${hostns# }\"|--setenv HELIX_FIXTURE_HOSTNS \"\""
"hd_stdin_file|$H|\"\${args[@]}\" </dev/null 2>&1 )|\"\${args[@]}\" <\"\$launcher\" 2>&1 )"
"hd_root_writable|$H|--bind \"\$t\" \"\$t\" --remount-ro /|--bind \"\$t\" \"\$t\""
"hd_tmp_host|$H|--proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --size 268435456 --tmpfs /tmp --size 67108864 --tmpfs /run|--proc /proc --dev /dev --size 33554432 --tmpfs /dev/shm --bind /tmp /tmp --tmpfs /run"
"hd_etc_rw|$H|binds=(--ro-bind /usr /usr --ro-bind /etc /etc)|binds=(--ro-bind /usr /usr --bind /etc /etc)"
"hd_no_hostname_unshare|$H|--hostname fixture|--hostname fixture --ro-bind /sys/kernel /sys/kernel"
"ln_fd_leak|$L|    close_fds()  # step 1|    pass"
"ln_no_seccomp|$L|[bwrap, \"--seccomp\", str(fd)] + bargs, MINENV)|[bwrap] + bargs, MINENV)"
"ln_keyctl_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"add_key\", \"request_key\"]"
"ln_add_key_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"request_key\", \"keyctl\"]"
"ln_request_key_allowed|$L|[\"add_key\", \"request_key\", \"keyctl\"]|[\"add_key\", \"keyctl\"]"
"ln_inotify_allowed|$L|\"fanotify_init\", \"fanotify_mark\", \"inotify_init\", \"inotify_init1\", \"inotify_add_watch\", \"inotify_rm_watch\"]|\"fanotify_init\", \"fanotify_mark\"]"
"ln_netlink_allowed|$L|SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)|SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 16)"
# (the AF_VSOCK / AF_PACKET / AF_INET-253 mutants are killed by the MODEL CHECK in tests/test_fixture_launch_filter.sh, never here: a live probe that lets
#  one of them through would make the HOST run modprobe, review ds_s6 F6-1)
"ln_inet_allowed|$L|SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)|SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 2)"
"ln_unknown_proto_allowed|$L|SOCKET_ALLOWED_PROTOCOLS = (0,)|SOCKET_ALLOWED_PROTOCOLS = (0, 253)"
"ln_unknown_type_allowed|$L|SOCKET_ALLOWED_TYPES = (1, 2, 5)|SOCKET_ALLOWED_TYPES = (1, 2, 5, 10)"
"ln_proto_rules_dropped|$L|    for mask, datum in complement_rules(SOCKET_ALLOWED_PROTOCOLS, 32):  # protocol|    for mask, datum in []:  # protocol"
"ln_type_rules_dropped|$L|    for mask, datum in complement_rules(SOCKET_ALLOWED_TYPES, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)|    for mask, datum in []:  # type"
"ln_socketpair_unfiltered|$L|    return {\"socket\": sock, \"socketpair\": sock, |    return {\"socket\": sock, "
"ln_setsockopt_unfiltered|$L|\"setsockopt\": sockopt_rules(SETSOCKOPT_ALLOWED),|\"setsockopt\": [],"
"ln_ioctl_unfiltered|$L|\"ioctl\": ioctl_rules(), |"
"ln_tiocsetd_allowed|$L|(\"TIOCGSID\", 0x5429), |(\"TIOCGSID\", 0x5429), (\"TIOCSETD\", 0x5423), "
"ln_verity_allowed|$L|(\"TIOCGSID\", 0x5429), |(\"TIOCGSID\", 0x5429), (\"FS_IOC_ENABLE_VERITY\", 0x40806685), "
"ln_level_tcp_allowed|$L|    for mask, datum in complement_rules((SOL_SOCKET,), 32):|    for mask, datum in complement_rules((SOL_SOCKET, 6), 32):"
"ln_environ_inherited|$L|os.execve(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs, MINENV)|os.execv(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs)"
"ln_environ_extra_name|$L|MINENV = {\"PATH\": \"/usr/bin:/bin\", \"LC_ALL\": \"C\"}|MINENV = {\"PATH\": \"/usr/bin:/bin\", \"LC_ALL\": \"C\", \"USER\": \"x\"}"
"ln_fd_above_4096|$L|    close_fds()  # step 1|    os.closerange(3, 4096)"
"ln_sigpending_cap_dropped|$L|(resource.RLIMIT_SIGPENDING, SIGPENDING_CAP), |"
"ln_memlock_unset|$L|(resource.RLIMIT_MEMLOCK, 0), |"
"hd_tmp_nosize|$H|--size 268435456 |"
"hd_run_nosize|$H|--size 67108864 |"
"hd_tmp_size_huge|$H|--size 268435456 |--size 17179869184 "
"hd_run_size_huge|$H|--size 67108864 |--size 17179869184 "
"hd_shm_nosize|$H|--size 33554432 |"
"hd_shm_size_huge|$H|--size 33554432 |--size 17179869184 "
"hd_dev_rw|$H|--remount-ro / --remount-ro /dev|--remount-ro /"
"hd_shm_absent|$H|--size 33554432 --tmpfs /dev/shm |"
"hd_extra_tmpfs_nosize|$H|--tmpfs /run \"\${binds[@]}\"|--tmpfs /run --tmpfs /var \"\${binds[@]}\""
"hd_extra_tmpfs_sized|$H|--tmpfs /run \"\${binds[@]}\"|--tmpfs /run --size 1073741824 --tmpfs /mnt \"\${binds[@]}\""
"hd_nproc_unset|$H|/usr/bin/prlimit --nproc=1024 -- |"
"hd_nproc_huge|$H|--nproc=1024|--nproc=100000"
"ln_siocgifbr_allowed|$L|(\"TIOCGSID\", 0x5429), |(\"TIOCGSID\", 0x5429), (\"SIOCGIFBR\", 0x8940), "
"ln_siocgifvlan_allowed|$L|(\"TIOCGSID\", 0x5429), |(\"TIOCGSID\", 0x5429), (\"SIOCGIFVLAN\", 0x8982), "
"ln_io_setup_allowed|$L|\"io_setup\", \"io_destroy\",|\"io_destroy\","
"ln_mq_open_allowed|$L|\"mq_open\", \"mq_unlink\", \"mq_timedsend\",|\"mq_unlink\", \"mq_timedsend\","
"ln_flock_allowed|$L|[\"flock\"]|[]"
"ln_fcntl_unfiltered|$L|\"fcntl\": fcntl_rules()|\"fcntl\": fcntl_rules()[:0]"
"ln_fcntl_setlk_allowed|$L|(\"F_SETLK\", 6), |"
"ln_fcntl_setlease_allowed|$L|(\"F_SETLEASE\", 1024), |"
"ln_fcntl_notify_allowed|$L|(\"F_NOTIFY\", 1026))|(\"F_NOTIFY_OFF\", 9999))"
"ln_tiocsti_allowed|$L|(\"TIOCGSID\", 0x5429), |(\"TIOCGSID\", 0x5429), (\"TIOCSTI\", 0x5412), "
"ln_core_limit_unset|$L|resource.setrlimit(resource.RLIMIT_CORE, (1, 1))|pass"
)
# observed by a leg-specific check instead of the probe (the probe passes these): name|file|old|new
OBS=(
"ln_keyring_not_joined|$L|sesskey = sc(ctypes.c_long(250), ctypes.c_long(1), ctypes.c_long(0))|sesskey = sc(ctypes.c_long(250), ctypes.c_long(0), ctypes.c_long(-3), ctypes.c_long(0))"
"ln_sesskey_cleared|$L|at = bargs.index(\"--clearenv\") + 1 if \"--clearenv\" in bargs else 0|at = 0"
"hd_output_unfiltered|$H|sanitize() { LC_ALL=C tr -c '\\t\\n\\040-\\176' '?'; }|sanitize() { cat; }"
"hd_stderr_raw|$H|\"\${args[@]}\" </dev/null 2>&1 ) | sanitize|\"\${args[@]}\" </dev/null ) | sanitize"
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
            hd_stderr_raw)         LC_ALL=C grep -q "$(printf '\033')" "$LLOG" && det=1 ;;
        esac
        if [ "$det" = 1 ]; then ok "mutant $n: observed by the leg's own check (probe rc=$LRC)"
        else ko "mutant $n SURVIVED the leg check: rc=$LRC"; survivors+=("$n"); fi
    fi
}
for m in "${MUT[@]}"; do mutrun "$m" probe; done
for m in "${OBS[@]}"; do mutrun "$m" obs; done

# ---- ds_s7 F7-1: the effect of every writable tmpfs cap, and the read-only /dev, measured from INSIDE; F7-3: the process cap ----
cat >"$S/effects_stub.sh" <<'STUB'
#!/usr/bin/env bash
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ]; then bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" run "${BASH_SOURCE[0]}" "$@"; exit $?; fi
bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" probe || exit 2
/usr/bin/python3 -I - <<'PY'
import errno, os, sys, time
MIB = 1 << 20
# /tmp (256 MiB) is read by statvfs only (the probe): filling it would put a quarter of a GiB on the host's RAM for the test
for mp, cap in (("/dev/shm", 32 * MIB), ("/run", 64 * MIB)):
    n, err = 0, "none"
    try:
        fd = os.open(mp + "/fill", os.O_CREAT | os.O_WRONLY, 0o600)
        chunk = b"\0" * MIB
        while n < cap + 4 * MIB:
            n += os.write(fd, chunk)
    except OSError as e:
        err = errno.errorcode.get(e.errno, str(e.errno))
    print("FILL %s written_mib=%d error=%s cap_mib=%d" % (mp, n // MIB, err, cap // MIB))
try:
    os.close(os.open("/dev/ds8_new", os.O_CREAT | os.O_WRONLY, 0o600)); print("DEVCREATE ok")
except OSError as e:
    print("DEVCREATE error=%s" % errno.errorcode.get(e.errno, e.errno))
kids, err = 0, "none"
try:
    while kids < 5000:
        if os.fork() == 0:
            time.sleep(2); os._exit(0)
        kids += 1
except OSError as e:
    err = errno.errorcode.get(e.errno, str(e.errno))
print("FORKS %d error=%s" % (kids, err))
PY
STUB
stubleg effects "$S/effects_stub.sh"; legrun effects
if [ "$LRC" = 0 ] && grep -q '^FILL /dev/shm written_mib=3[0-9] error=ENOSPC' "$LLOG" && grep -q '^FILL /run written_mib=6[0-9] error=ENOSPC' "$LLOG"; then
    ok "tmpfs caps (F7-1): writes to /dev/shm stop at ENOSPC at its 32 MiB cap and to /run at its 64 MiB cap ($(grep -h '^FILL' "$LLOG" | tr '\n' ' '))"
else ko "tmpfs cap effect: rc=$LRC — $(grep -h '^FILL' "$LLOG" | tr '\n' ' ') $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
if grep -q '^DEVCREATE error=EROFS' "$LLOG"; then ok "tmpfs (F7-1): /dev is read-only inside the sandbox (create fails with EROFS)"; else ko "/dev is writable: $(grep -h DEVCREATE "$LLOG")"; fi
nf="$(sed -n 's/^FORKS \([0-9]*\) error=EAGAIN.*/\1/p' "$LLOG")"
if [ -n "$nf" ] && [ "$nf" -ge 900 ] && [ "$nf" -le 1024 ]; then ok "process cap (F7-3): fork stops at EAGAIN after $nf children (cap 1024 inside the sandbox)"; else ko "process cap: $(grep -h '^FORKS' "$LLOG")"; fi

# ---- ds_s7 F7-2: --die-with-parent. SIGKILL the helper this test started; no sandbox process may remain. Control needle: the scan sees the
# sandbox before the kill. Only the pid this function started is signalled (verified by /proc cmdline, always > 1). ----
cat >"$S/orphan_stub.sh" <<'STUB'
#!/usr/bin/env bash
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ]; then bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" run "${BASH_SOURCE[0]}" "$@"; exit $?; fi
echo ORPHAN_STARTED; sleep 12; echo ORPHAN_DONE
STUB
sandbox_procs() { # count the processes whose command line names this leg's scratch parent ($1); the needle is passed in the ENVIRONMENT, not argv
    NEEDLE="$1" /usr/bin/python3 -I -c '
import os
n, me = os.environ["NEEDLE"], os.getpid()
c = 0
for p in os.listdir("/proc"):
    if p.isdigit() and int(p) != me:
        try: cl = open("/proc/%s/cmdline" % p, "rb").read().replace(b"\0", b" ").decode("utf-8", "replace")
        except OSError: continue
        if n in cl: c += 1
print(c)'
}
orphanleg() { # orphanleg <name> <expect: gone|alive> [<file> <old> <new>]
    local n="$1" want="$2" hp pre post i cl
    stubleg "o_$n" "$S/orphan_stub.sh"; [ $# -lt 5 ] || hmf "$3" "$4" "$5"
    local lg="$S/logs/o_$n.log"
    ( cd "$LD" && exec env HOME="$LR/home" TMPDIR="$LD/tmpdir" bash "$LD/scripts/lib/fixture_contain.sh" run "$LD/$SUT" ) >"$lg" 2>&1 </dev/null &
    hp=$!
    for i in $(seq 150); do grep -q ORPHAN_STARTED "$lg" 2>/dev/null && break; sleep 0.2; done
    pre="$(sandbox_procs "$LD/tmpdir")"
    cl="$(tr '\0' ' ' <"/proc/$hp/cmdline" 2>/dev/null)"
    case "$cl" in *fixture_contain.sh*) [ "$hp" -gt 1 ] && kill -KILL "$hp" ;; *) ko "orphan $n: pid $hp is not our helper ($cl); nothing signalled"; return ;; esac
    wait "$hp" 2>/dev/null
    post=-1
    for i in $(seq 25); do post="$(sandbox_procs "$LD/tmpdir")"; [ "$post" = 0 ] && break; sleep 0.2; done   # up to 5 s
    # the payload ends by itself after 12 s: wait for it so that nothing writes into the scratch dir while it is removed
    for i in $(seq 70); do [ "$(sandbox_procs "$LD/tmpdir")" = 0 ] && break; sleep 0.2; done
    if [ "${pre:-0}" -lt 1 ] || ! grep -q ORPHAN_STARTED "$lg"; then ko "orphan $n: the control needle failed (alive before the kill: $pre; started: $(grep -c ORPHAN_STARTED "$lg"))"; return; fi
    if [ "$want" = gone ]; then
        if [ "$post" = 0 ]; then ok "lifetime (F7-2): after SIGKILL of the helper no sandbox process remains within 5 s ($pre were alive before)"
        else ko "lifetime: $post sandbox processes survive the SIGKILL of the helper"; fi
    else
        if [ "$post" -gt 0 ]; then ok "mutant $n: refused by the lifetime leg ($post sandbox processes outlive the helper)"
        else ko "mutant $n SURVIVED: no sandbox process outlived the helper"; survivors+=("$n"); fi
    fi
}
orphanleg control gone
orphanleg hd_no_die_with_parent alive "$H" "--disable-userns --die-with-parent --new-session" "--disable-userns --new-session"

# ---- ds_s7 F7-2 (header claim "terminal"): --new-session. A pty as the CONTROLLING terminal of the helper; the sandbox must not open /dev/tty ----
cat >"$S/tty_stub.sh" <<'STUB'
#!/usr/bin/env bash
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ]; then bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" run "${BASH_SOURCE[0]}" "$@"; exit $?; fi
if ( exec 3</dev/tty ) 2>/dev/null; then echo TTY=open; else echo TTY=none; fi
STUB
cat >"$S/pty_run.py" <<'PY'
import fcntl, os, pty, select, signal, sys, termios, time
cmd = sys.argv[1:]
mfd, sfd = pty.openpty()
pid = os.fork()
if pid == 0:
    os.close(mfd); os.setsid(); fcntl.ioctl(sfd, termios.TIOCSCTTY, 0)
    for f in (0, 1, 2): os.dup2(sfd, f)
    if sfd > 2: os.close(sfd)
    os.execvp(cmd[0], cmd)
os.close(sfd)
buf, t0 = bytearray(), time.time()
while time.time() - t0 < 60:
    r, _, _ = select.select([mfd], [], [], 0.5)
    if r:
        try: d = os.read(mfd, 65536)
        except OSError: break
        if not d: break
        buf += d
    elif os.waitpid(pid, os.WNOHANG)[0] == pid: break
else:
    if pid > 1: os.kill(pid, signal.SIGKILL)
sys.stdout.write(buf.decode("latin-1").replace("\r", ""))
PY
ttyleg() { # ttyleg <name> <expect: none|open> [<file> <old> <new>]
    local n="$1" want="$2" got
    stubleg "t_$n" "$S/tty_stub.sh"; [ $# -lt 5 ] || hmf "$3" "$4" "$5"
    got="$( cd "$LD" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" /usr/bin/python3 -I "$S/pty_run.py" bash "$LD/$SUT" 2>&1 | grep -o 'TTY=[a-z]*' | head -1 )"
    if [ "$want" = none ] && [ "$got" = TTY=none ]; then ok "terminal (F7-2): with a controlling pty, /dev/tty cannot be opened inside the sandbox"
    elif [ "$want" = open ] && [ "$got" = TTY=open ]; then ok "mutant $n: observed by the terminal leg (the sandbox opens /dev/tty)"
    elif [ "$want" = open ]; then ko "mutant $n SURVIVED: the leg did not see /dev/tty open ($got)"; survivors+=("$n")
    else ko "terminal: /dev/tty is reachable from the sandbox ($got)"; fi
}
ctl="$(cd "$S" && /usr/bin/python3 -I "$S/pty_run.py" bash -c 'if ( exec 3</dev/tty ) 2>/dev/null; then echo TTY=open; else echo TTY=none; fi' 2>&1 | grep -o 'TTY=[a-z]*' | head -1)"
if [ "$ctl" = TTY=open ]; then ok "terminal control: the pty runner gives a process /dev/tty (the leg can see the channel)"; else ko "terminal control: the pty runner has no controlling terminal ($ctl)"; fi
ttyleg control none
ttyleg hd_no_new_session open "$H" "--die-with-parent --new-session" "--die-with-parent"

# ---- ds_s7 round 3 (mutants by property over the helper's argument line): the environment the sandbox starts with ----
cat >"$S/env_stub.sh" <<'STUB'
#!/usr/bin/env bash
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ]; then bash "$(dirname -- "${BASH_SOURCE[0]}")/../lib/fixture_contain.sh" run "${BASH_SOURCE[0]}" "$@"; exit $?; fi
t="${HELIX_FIXTURE_T:-}"
echo "ENV_PWD_IS_T=$([ -n "$t" ] && [ "$PWD" = "$t" ] && echo yes || echo no)"
echo "ENV_HOME_UNDER_T=$([ -n "$t" ] && [ "$HOME" = "$t/home" ] && echo yes || echo no)"
echo "ENV_TMPDIR_IS_T=$([ -n "$t" ] && [ "$TMPDIR" = "$t" ] && echo yes || echo no)"
echo "ENV_PATH=$PATH"
echo "ENV_CALLER_SET=$([ -n "${HELIX_FIXTURE_CALLER:-}" ] && [ -d "$HELIX_FIXTURE_CALLER" ] && echo yes || echo no)"
echo "ENV_MOUNTS_SET=$([ -n "${HELIX_FIXTURE_MOUNTS:-}" ] && echo yes || echo no)"
echo "ENV_PASSNAMES_SET=$([ "${HELIX_FIXTURE_PASSNAMES+x}" = x ] && echo yes || echo no)"
echo "ENV_HOSTNAME=$(cat /proc/sys/kernel/hostname)"
echo "ENV_ETC_PRESENT=$([ -r /etc/passwd ] && echo yes || echo no)"
STUB
envleg() { # <name> <want yes: control> or mutant <name> <old> <new> <expected-token>
    local n="$1"; shift
    stubleg "$n" "$S/env_stub.sh"
    [ $# -eq 0 ] || hmf "$H" "$1" "$2"
    legrun "$n"
}
envleg env_control
if [ "$LRC" = 0 ] && hasmsg ENV_PWD_IS_T=yes && hasmsg ENV_HOME_UNDER_T=yes && hasmsg ENV_TMPDIR_IS_T=yes && hasmsg 'ENV_PATH=/usr/bin:/bin$' && hasmsg ENV_CALLER_SET=yes && hasmsg ENV_MOUNTS_SET=yes && hasmsg ENV_PASSNAMES_SET=yes && hasmsg ENV_HOSTNAME=fixture && hasmsg ENV_ETC_PRESENT=yes; then
    ok "environment (round 3): cwd, HOME, TMPDIR, PATH, caller, mounts, pass-list, hostname and /etc are exactly what the helper declares"
else ko "env_control: rc=$LRC — $(grep -E 'ENV_|fixture_contain' "$LLOG" | tr '\n' ' ' | cut -c1-300)"; fi
envmut() { # <name> <old> <new> <token that must differ>
    local n="$1" tok="$4"
    envleg "$n" "$2" "$3"
    if [ "$LRC" != 0 ] || ! hasmsg "$tok"; then ok "mutant $n: observed by the environment leg (rc=$LRC; '$tok' no longer holds)"
    else ko "mutant $n SURVIVED: the environment leg still sees '$tok'"; survivors+=("$n"); fi
}
# the leg's token must be absent from the mutant's output: invert by checking the wanted line is missing
envmut hd_env_no_chdir '--chdir "$t" --clearenv' '--clearenv' 'ENV_PWD_IS_T=yes'
envmut hd_env_home_caller '--setenv HOME "$t/home"' '--setenv HOME "/nonexistent"' 'ENV_HOME_UNDER_T=yes'
envmut hd_env_tmpdir_caller '--setenv TMPDIR "$t"' '--setenv TMPDIR "/tmp"' 'ENV_TMPDIR_IS_T=yes'
envmut hd_env_path_other '--setenv PATH /usr/bin:/bin' '--setenv PATH /usr/bin:/bin:/opt' 'ENV_PATH=/usr/bin:/bin$'
envmut hd_env_no_caller '--setenv HELIX_FIXTURE_CALLER "$root"' '--setenv HELIX_FIXTURE_CALLER ""' 'ENV_CALLER_SET=yes'
envmut hd_env_no_mounts '--setenv HELIX_FIXTURE_MOUNTS "$mounts"' '--setenv HELIX_FIXTURE_MOUNTS ""' 'ENV_MOUNTS_SET=yes'
envmut hd_env_no_passnames 'envargs+=(--setenv HELIX_FIXTURE_PASSNAMES "${passnames# }")' ':' 'ENV_PASSNAMES_SET=yes'
envmut hd_env_no_hostname '--hostname fixture' '--hostname other' 'ENV_HOSTNAME=fixture'
envmut hd_env_no_etc '--ro-bind /etc /etc' '--ro-bind /usr /usr2' 'ENV_ETC_PRESENT=yes'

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
    LRC=0; LLOG="$S/logs/p_$n.log"; local t0; t0="$(date +%s.%N)"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" DS5_CANARY_SECRET="$CANARY" timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" "$n" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    legtime "p_$n" "$t0"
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
# The guard is tested on a GUARD-ONLY COPY: the lines of the fixture up to and including its PROBE_RC guard, then a body that only prints a marker. The real
# fixture (several of whose modes signal processes or write host-visible keyrings) is NEVER run outside the sandbox (review ds_s5 F5-6).
mkguard() { # mkguard <fixture> <out>: the prefix through the line after PROBE_RC, plus a marker body; fails when the copy is not an exact prefix
    local n; n="$(grep -n 'PROBE_RC' "$1" | head -1 | cut -d: -f1)"; [ -n "$n" ] || return 1; n=$((n + 1))
    head -n "$n" "$1" >"$2" && printf 'echo GUARD_ONLY_BODY_REACHED\nexit 0\n' >>"$2" && cmp -s <(head -n "$n" "$1") <(head -n "$n" "$2")
}
mkguard "$fx" "$S/guard_s3.sh" || die "guard-only copy of review_s3_probes.sh"
out="$(env -u HELIX_FIXTURE_CONTAINED bash "$S/guard_s3.sh" pids 2>&1)"; frc=$?
if [ "$frc" = 97 ] && grep -q "refused: not inside the fixture sandbox" <<<"$out" && ! grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out"; then ok "fixture guard (F4-2, F5-6): the guard of review_s3_probes.sh (guard-only copy, not the real fixture) refuses outside the sandbox (exit 97) and the body is not reached"; else ko "fixture guard: rc=$frc $(head -c 200 <<<"$out")"; fi
out="$(env HELIX_FIXTURE_CONTAINED=1 bash "$S/guard_s3.sh" pids 2>&1)"; frc=$?
if [ "$frc" = 97 ] && ! grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out"; then ok "fixture guard: with HELIX_FIXTURE_CONTAINED=1 forced from outside, the pid-1 check still refuses (exit 97)"; else ko "fixture guard (forced variable): rc=$frc $(head -c 200 <<<"$out")"; fi
# a guard-only copy with the pid-1 check removed must NOT refuse: this proves the copy's refusal comes from the guard and not from something else
cp "$S/guard_s3.sh" "$S/guard_mut.sh"; sed -i 's/ || \[ "\$(cat \/proc\/1\/comm 2>\/dev\/null)" != bwrap \]//' "$S/guard_mut.sh"
out="$(env HELIX_FIXTURE_CONTAINED=1 bash "$S/guard_mut.sh" pids 2>&1 | head -c 300)"
if grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out" || grep -q "PROBE_RC" <<<"$out"; then ok "fixture guard mutant (pid-1 check removed): the guard-only copy gets past the guard, so the refusal above is the guard's own"; else ko "guard mutant: $out"; fi
if ! grep -nE 'kill[[:space:]]+(-[A-Z0-9]+[[:space:]]+)*-(1|0)([[:space:]]|$)' "$fx" | grep -v '^[0-9]*:[[:space:]]*#' >/dev/null; then ok "fixture guard (F4-2): the fixture contains no kill of pid -1 or 0 (section 11.4.263)"; else ko "fixture still contains a kill -1/-0 line"; fi
sleep 1
sleep 300 & SLP=$!
if [ "$PIDS_OK" = 1 ]; then probe signals; else echo "skip: signals probe NOT run (the pid-namespace probe failed: kill -1 would reach the host)"; LLOG=/dev/null; fi
if [ "$PIDS_OK" = 1 ] && hasmsg "KILLED_ALL_VISIBLE" && kill -0 "$SLP" 2>/dev/null; then ok "probe signals: signalling every pid the probe enumerated inside its own pid namespace (never -1, never pid <= 1) only reaches the sandbox (the test host's own processes keep running)"; elif [ "$PIDS_OK" = 1 ]; then ko "signals: the host sleeper (pid $SLP) did not survive or the probe did not run"; else ko "signals probe was not run: pids probe failed"; fi
kill "$SLP" 2>/dev/null; wait "$SLP" 2>/dev/null
# crash: RLIMIT_CORE (1,1) means the kernel does not start a pipe core helper; apport's log is read where readable.
# ds_s8 F8-4: the leg is judged by its OWN signal, not by the global line count (any crash anywhere on a shared host grew the log): only the lines
# appended during the leg that carry the leg's own crash command line (the probe's `signal.SIGSEGV` python one-liner) count
apport_own() { # apport_own <log lines appended during the leg on stdin>: prints the number of lines that name this leg's crashing command line
    grep -c -F 'os.kill(os.getpid(), signal.SIGSEGV)' || true
}
printf '%s\n' 'INFO: apport (pid 1) t: called for global pid 2, signal 11, core limit 0' 'INFO: apport (pid 1) t: executable: /usr/bin/timeout (command line "timeout 1 pdftotext -q x -")' >"$S/apport_good.txt"
printf '%s\n' 'INFO: apport (pid 1) t: executable: /usr/bin/python3.12 (command line "python3 -I -c import os, signal; os.kill(os.getpid(), signal.SIGSEGV)")' >"$S/apport_bad.txt"
if [ "$(apport_own <"$S/apport_good.txt")" = 0 ] && [ "$(apport_own <"$S/apport_bad.txt")" = 1 ]; then ok "crash instrument (F8-4): the per-run filter ignores other programs' crash lines (golden-good: 0) and counts this leg's own command line (golden-bad: 1)"; else ko "crash instrument: filter is wrong"; fi
APL=/var/log/apport.log; before=0; [ -r "$APL" ] && before="$(wc -l <"$APL")"
probe crash
if [ -r "$APL" ]; then
    own="$(tail -n +"$((before + 1))" "$APL" | apport_own)"; after="$(wc -l <"$APL")"
    if [ "$own" = 0 ]; then ok "probe crash (S3-6, F8-4): the sandboxed SIGSEGV added no apport line naming its own command line ($((after - before)) unrelated lines from other programs were ignored)"; else ko "crash: $own apport line(s) name this leg's own crashing command line"; fi
else echo "note: $APL is not readable here: whether apport ran is UNCONFIRMED on this host (the RLIMIT_CORE (1,1) check is the mechanism; it is asserted by the probe)"; fi

# ---- the kernel-module-autoload class, live (review ds_s5 F5-1, F5-2; round 6): tests/fixtures/ds6_probes.sh runs INSIDE the sandbox ----
probe6() { # probe6 <leg> <mode> [args]: sets LLOG, LRC; the fixture guards itself (exit 97 outside the sandbox)
    local n="$1"; shift
    stubleg "q_$n" "$HERE/fixtures/ds6_probes.sh"
    LRC=0; LLOG="$S/logs/q_$n.log"; local t0; t0="$(date +%s.%N)"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    legtime "q_$n" "$t0"
}
probe6 sockets sockets
nbad="$(grep -c '^NOT_EPERM ' "$LLOG")"
if hasmsg "^SOCKETS EPERM [0-9]* NOT_EPERM 6$" && [ "$(grep -cE '^NOT_EPERM (socket|socketpair)\(1,[125],0\) OK$' "$LLOG")" = 6 ]; then ok "live sockets (F5-2): socket AND socketpair over a KERNEL-SAFE grid (families 64..71, 255, 0x10001 x types 1,2,3,5; AF_UNIX x types 0..15 x protocols 0,1,253; AF_NETLINK/route, AF_INET protocol 0, types 11 and 15): only AF_UNIX stream/dgram/seqpacket protocol 0 answers (6 of $(sed -n 's/^SOCKETS EPERM \([0-9]*\) .*/\1/p' "$LLOG") + 6 calls); everything else is EPERM"
else ko "live sockets: $(grep -E '^SOCKETS|^NOT_EPERM' "$LLOG" | head -4 | tr '\n' ' ')"; fi
probe6 sp_family70 sp_family70
if hasmsg "SOCKETPAIR(70,1,0) EPERM"; then ok "live socketpair (F5-2, MR5-1): socketpair(family 70, STREAM, 0) is EPERM inside (kernel-safe: unfiltered it is EAFNOSUPPORT)"; else ko "sp_family70: $(grep -E 'SOCKETPAIR' "$LLOG" | tr '\n' ' ')"; fi
probe6 sp_unix253 sp_unix253
hasmsg "SOCKETPAIR(1,1,253) EPERM" && ok "live socketpair: socketpair(AF_UNIX, STREAM, 253) is EPERM inside" || ko "sp_unix253: $(grep -E 'SOCKETPAIR' "$LLOG" | tr '\n' ' ')"
probe6 sp_ctl sp_ctl
hasmsg "SOCKETPAIR(1,1,0) OK" && ok "live socketpair control: socketpair(AF_UNIX, STREAM, 0) works inside (the policy is not a blanket deny)" || ko "sp_ctl: $(grep -E 'SOCKETPAIR' "$LLOG" | tr '\n' ' ')"
probe6 tcpao tcpao
hasmsg "SOCKET EPERM" && ! hasmsg "SETSOCKOPT_TCP_AO_ADD_KEY" && ok "live TCP-AO (F5-1): the AF_INET socket that TCP_AO_ADD_KEY needs cannot be created inside (EPERM): the module-loading path is unreachable" || ko "tcpao: $(grep -E 'SOCKET|SETSOCKOPT' "$LLOG" | tr '\n' ' ')"
probe6 tcpao_unix tcpao_unix
hasmsg "SETSOCKOPT_TCP_AO_ADD_KEY rc=-1 EPERM" && ok "live TCP-AO on an AF_UNIX socket: the setsockopt itself is EPERM (the setsockopt policy, independent of the socket policy)" || ko "tcpao_unix: $(grep -E 'SOCKET|SETSOCKOPT' "$LLOG" | tr '\n' ' ')"
probe6 sockopt sockopt
sok=0
for nm in SOL_SOCKET.SO_REUSEADDR SOL_SOCKET.SO_SNDBUF; do hasmsg "^SETSOCKOPT $nm OK$" && sok=$((sok + 1)); done
for nm in SOL_SOCKET.SO_ATTACH_FILTER SOL_SOCKET.SO_BINDTODEVICE IPPROTO_TCP.TCP_AO_ADD_KEY IPPROTO_TCP.TCP_MD5SIG IPPROTO_TCP.TCP_ULP IPPROTO_TCP.TCP_CONGESTION SOL_TLS.TLS_TX SOL_ALG.ALG_SET_KEY SOL_IP.IP_TOS SOL_IPV6; do hasmsg "^SETSOCKOPT $nm EPERM$" && sok=$((sok + 1)); done
for nm in SOL_SOCKET.SO_SNDBUF SOL_SOCKET.SO_TYPE; do hasmsg "^GETSOCKOPT $nm OK$" && sok=$((sok + 1)); done
for nm in IPPROTO_TCP.TCP_CONGESTION IPPROTO_TCP.TCP_ULP; do hasmsg "^GETSOCKOPT $nm EPERM$" && sok=$((sok + 1)); done
[ "$sok" = 16 ] && ok "live sockopt: 2 allowed and 10 denied setsockopt, 2 allowed and 2 denied getsockopt answer as the policy says" || ko "sockopt: $sok of 16 as expected: $(grep -E '^(SET|GET)SOCKOPT' "$LLOG" | tr '\n' ' ')"
probe6 ioctl ioctl
iok=0
for nm in TIOCSETD TIOCSTI TIOCLINUX TIOCCONS FS_IOC_SET_ENCRYPTION_POLICY FS_IOC_ENABLE_VERITY FS_IOC_ADD_ENCRYPTION_KEY SIOCGIFINDEX BLKGETSIZE LOOP_CTL_GET_FREE TIOCSPTLCK FS_IOC_GETFLAGS "TIOCSETD|hi32" SIOCGIFBR SIOCSIFBR SIOCBRADDBR SIOCGIFVLAN SIOCSIFVLAN SIOCGIFHWADDR SIOCETHTOOL; do hasmsg "^IOCTL $nm EPERM$" && iok=$((iok + 1)); done
for nm in TCGETS TIOCGWINSZ TIOCGPGRP FIONREAD FIOCLEX "TCGETS|hi32"; do hasmsg "^IOCTL $nm EPERM$" || { hasmsg "^IOCTL $nm " && iok=$((iok + 1)); }; done
[ "$iok" = 26 ] && ok "live ioctl: 20 commands outside the allow-list (TIOCSETD, TIOCSTI, fscrypt, verity, SIOC*, the bridge and 8021q request_module ioctls, loop, blk ...) are EPERM, 6 allowed ones get the driver's own answer" || ko "ioctl: $iok of 26: $(grep '^IOCTL' "$LLOG" | tr '\n' ' ')"
probe6 ldisc ldisc 200
hasmsg "^TIOCSETD(200) rc=-1 EPERM ldisc_autoload=" && ok "live line discipline (host-dependent member of the class): TIOCSETD is EPERM inside whatever dev.tty.ldisc_autoload is ($(sed -n 's/.*ldisc_autoload=//p' "$LLOG"))" || ko "ldisc: $(grep TIOCSETD "$LLOG")"
probe6 fscrypt_verity fscrypt_verity
hasmsg "^FS_IOC_ENABLE_VERITY EPERM$" && ok "live fs-verity (host-dependent member): FS_IOC_ENABLE_VERITY is EPERM inside (the call uses an invalid version, so unfiltered the kernel answers EINVAL before allocating any algorithm)" || ko "fscrypt_verity: $(grep FS_IOC "$LLOG")"
probe6 binfmt binfmt
if hasmsg "^BINFMT exec -> exit"; then ok "observation (T16, residual): exec of a file with unknown magic ends '$(sed -n 's/^BINFMT exec -> //p' "$LLOG")' inside; binfmt autoload is NOT filtered (recorded residual R2), and the host-side watcher counted no modprobe run for it"; else ko "binfmt: $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
probe6 budgets budgets
bk=0
for nm in "io_setup" "mq_open" "mq_unlink" "flock(UN)" "fcntl(F_SETLK)" "fcntl(F_GETLK)" "fcntl(F_OFD_SETLK)" "fcntl(F_SETLEASE,UNLCK)" "fcntl(F_NOTIFY,0)"; do hasmsg "^BUDGET $nm EPERM$" && bk=$((bk + 1)); done
hasmsg "^BUDGET fcntl(F_GETFD) OK$" && bk=$((bk + 1))
[ "$bk" = 10 ] && ok "live budgets (F6-2): io_setup, mq_open, mq_unlink, flock, fcntl F_SETLK / F_GETLK / F_OFD_SETLK / F_SETLEASE / F_NOTIFY are EPERM inside (release or invalid-argument forms: unfiltered they create nothing); F_GETFD still works" || ko "budgets: $bk of 10: $(grep '^BUDGET' "$LLOG" | tr '\n' ' ')"
probe6 sigpend sigpend
sq="$(sed -n 's/^SIGPEND .* SigQ=\([0-9]*\)\/.*/\1/p' "$LLOG")"
if [ -n "$sq" ] && [ "$sq" -le 1024 ] && [ "$sq" -ge 100 ]; then ok "live pending-signal cap (F6-2): the kernel counted only $sq pending signals inside (cap 1024; the host default is ~123000), so it cannot exhaust the caller's per-user budget"; else ko "sigpend: SigQ='$sq' $(grep '^SIGPEND' "$LLOG")"; fi
probe6 fds fds
if hasmsg "^FDS \[0, 1, 2\(, [3-4]\)\{0,2\}\]$"; then ok "live fds: only descriptors 0..2 (plus the listing's own) exist inside although the caller leaked fd 7 and fd 5000"; else ko "fds: $(grep '^FDS' "$LLOG")"; fi
# the output filter, live (review ds_s5 F5-3): all 256 byte values printed inside arrive as exactly the sanitiser's output; the run path is observed, not just the function
allbytes_exact() { /usr/bin/python3 -I - "$1" <<'PY'
import sys
raw = open(sys.argv[1], "rb").read()
a = raw.index(b"ALLBYTES_BEGIN\n") + len(b"ALLBYTES_BEGIN\n"); z = raw.index(b"\nALLBYTES_END")
got = raw[a:z]
exp = bytes((b if b in (9, 10) or 0x20 <= b <= 0x7E else 0x3F) for b in range(256))
sys.exit(0 if got == exp else 1)
PY
}
probe6 allbytes allbytes
if allbytes_exact "$LLOG"; then ok "live output filter (F5-3): all 256 byte values printed inside reach the caller as the sanitiser's expected output, byte for byte (CR, ESC, BEL, NUL, 0x80-0xFF included)"; else ko "allbytes: not byte-exact"; fi
for sm in "run_cat@@\"\${args[@]}\" </dev/null 2>&1 ) | sanitize@@\"\${args[@]}\" </dev/null 2>&1 ) | cat" "cr_allowed@@sanitize() { LC_ALL=C tr -c '\\t\\n\\040-\\176' '?'; }@@sanitize() { LC_ALL=C tr -c '\\t\\n\\r\\040-\\176' '?'; }" "high_allowed@@sanitize() { LC_ALL=C tr -c '\\t\\n\\040-\\176' '?'; }@@sanitize() { LC_ALL=C tr -c '\\t\\n\\040-\\377' '?'; }"; do
    n="${sm%%@@*}"; rest="${sm#*@@}"; old="${rest%%@@*}"; new="${rest#*@@}"
    stubleg "q_sm_$n" "$HERE/fixtures/ds6_probes.sh"; hmf "$H" "$old" "$new"
    LRC=0; LLOG="$S/logs/q_sm_$n.log"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" allbytes ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    if ! allbytes_exact "$LLOG" 2>/dev/null; then ok "mutant sanitizer-$n: the live all-bytes leg catches it"; else ko "mutant sanitizer-$n SURVIVED the live all-bytes leg"; survivors+=("sanitizer-$n"); fi
done
# ---- HELIX_FIXTURE_PASSENV refuse list (review ds_s6 F6-5): every refused family is refused, with the stub body NOT run, and a name outside the list is passed ----
for nm in GIT_SSH_COMMAND GIT_DIR DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR SSH_AUTH_SOCK GPG_AGENT_INFO LD_PRELOAD BASH_ENV ENV HELIX_FIXTURE_T HOME TMPDIR; do
    pv=x; [ "$nm" = TMPDIR ] && pv="$LD/tmpdir"; stubleg "pe_$nm"; LENV=(HELIX_FIXTURE_PASSENV="$nm" "$nm=$pv"); legrun "pe_$nm"; LENV=()
    if [ "$LRC" = 2 ] && hasmsg "'$nm' is refused" && ! hasmsg STUB_BODY_RAN; then ok "passenv (F6-5): $nm is refused (exit 2, stub body not run)"; else ko "passenv $nm: rc=$LRC $(tail -n 2 "$LLOG" | tr '\n' ' ' | cut -c1-160)"; fi
done
stubleg pe_ok; LENV=(HELIX_FIXTURE_PASSENV="DS6_PLAIN_NAME" DS6_PLAIN_NAME=x); legrun pe_ok; LENV=()
if [ "$LRC" = 0 ] && hasmsg STUB_BODY_RAN; then ok "passenv control: a name outside the refuse list is accepted (the refusals above are the list's)"; else ko "passenv control: rc=$LRC $(tail -n 2 "$LLOG" | tr '\n' ' ' | cut -c1-160)"; fi
# each token of the refuse list, removed alone, must let its family through (a mutant per token: the refuse list is not decoration)
for pair in 'DBUS_* | @DBUS_X' 'XDG_* | @XDG_X' 'SSH_* | @SSH_X' 'GPG_* | @GPG_X' 'LD_* | @LD_X' 'BASH_ENV | @BASH_ENV' ' ENV | @ENV' 'GIT_* | @GIT_SSH_COMMAND' 'HELIX_FIXTURE_* | @HELIX_FIXTURE_X' 'HOME | @HOME'; do
    tk="${pair%%@*}"; var="${pair#*@}"; nm="${var%%_*}"; [ "$var" != BASH_ENV ] || nm=BASHENV; [ "$var" != GIT_SSH_COMMAND ] || nm=GIT
    stubleg "pm_$nm"; python3 -I -c '
import sys
p, old = sys.argv[1:3]
s = open(p, encoding="utf-8").read()
assert s.count(old) == 1, old
open(p, "w", encoding="utf-8").write(s.replace(old, "", 1))' "$LD/$H" "$tk" || die "passenv mutant anchor $tk"
    LENV=(HELIX_FIXTURE_PASSENV="$var" "$var=x"); legrun "pm_$nm"; LENV=()
    if hasmsg "'$var' is refused"; then ko "passenv mutant (token '$tk' removed) SURVIVED: $var is still refused"; survivors+=("passenv-$nm"); else ok "passenv mutant (token '$tk' removed) is caught: $var is no longer refused"; fi
done
# ---- the guard of tests/fixtures/ds6_probes.sh (review ds_s6 F6-5), tested on a guard-only copy exactly as the one for review_s3_probes.sh ----
fx6="$HERE/fixtures/ds6_probes.sh"
mkguard "$fx6" "$S/guard_s6.sh" || die "guard-only copy of ds6_probes.sh"
out="$(env -u HELIX_FIXTURE_CONTAINED bash "$S/guard_s6.sh" sockets 2>&1)"; frc=$?
if [ "$frc" = 97 ] && grep -q "refused: not inside the fixture sandbox" <<<"$out" && ! grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out"; then ok "fixture guard (F6-5): the guard of ds6_probes.sh (guard-only copy) refuses outside the sandbox (exit 97) and the body is not reached"; else ko "ds6 guard: rc=$frc $(head -c 200 <<<"$out")"; fi
out="$(env HELIX_FIXTURE_CONTAINED=1 bash "$S/guard_s6.sh" sockets 2>&1)"; frc=$?
if [ "$frc" = 97 ] && ! grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out"; then ok "fixture guard: with HELIX_FIXTURE_CONTAINED=1 forced from outside, the pid-1 check of ds6_probes.sh still refuses (exit 97)"; else ko "ds6 guard (forced variable): rc=$frc $(head -c 200 <<<"$out")"; fi
cp "$S/guard_s6.sh" "$S/guard_s6_mut.sh"; sed -i 's/ || \[ "\$(cat \/proc\/1\/comm 2>\/dev\/null)" != bwrap \]//' "$S/guard_s6_mut.sh"
out="$(env HELIX_FIXTURE_CONTAINED=1 bash "$S/guard_s6_mut.sh" sockets 2>&1 | head -c 300)"
if grep -q "GUARD_ONLY_BODY_REACHED" <<<"$out" || grep -q "PROBE_RC" <<<"$out"; then ok "ds6 guard mutant (pid-1 check removed): the guard-only copy gets past the guard, so the refusal above is the guard's own"; else ko "ds6 guard mutant: $out"; fi
if ! grep -nE 'kill[[:space:]]+(-[A-Z0-9]+[[:space:]]+)*-(1|0)([[:space:]]|$)' "$fx6" | grep -v '^[0-9]*:[[:space:]]*#' >/dev/null; then ok "fixture guard (F6-5): ds6_probes.sh contains no kill of pid -1 or 0 (section 11.4.263)"; else ko "ds6_probes.sh contains a kill -1/-0 line"; fi
# no live probe may make a call that reaches request_module() unfiltered (F6-1): the unsafe families / protocols / options are not in the fixture or the probe at all
if ! grep -nE '\((40, 2, 0|17, 2, 0)\)|\(2, 1, 253\)|\(10, 2, 254\)|, 2, 100, 0|\(2, 100, 0\)|"AF_VSOCK"|"AF_PACKET"' "$fx6" "$ROOT/scripts/lib/fixture_contain.sh" | grep -v '^[^:]*:[0-9]*:[[:space:]]*#' >/dev/null; then ok "F6-1: neither the live probe nor ds6_probes.sh contains an unsafe socket call (AF_VSOCK, AF_PACKET, protocol 253, type 100)"; else ko "an unsafe socket call is present: $(grep -nE '\((40, 2, 0|17, 2, 0)\)|\(2, 1, 253\)|"AF_VSOCK"' "$fx6" "$ROOT/scripts/lib/fixture_contain.sh" | head -2)"; fi
# ---- ds_s8 (round 4 of the item): the WHOLE mount table (F8-1) and the tmpfs-class memory channels as a class (F8-2) ----
# F8-1 mutants: every one adds a mount below the scratch dir, or replaces it, after the probe's old loop would have skipped it. The probe MUST refuse each.
MUT9=(
"hd_tmpfs_under_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --tmpfs \"\$t/fast\""
"hd_sized_tmpfs_under_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --size 1048576 --tmpfs \"\$t/fast\""
"hd_caller_under_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --bind \"\$root\" \"\$t/caller\""
"hd_caller_ro_under_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --ro-bind \"\$root\" \"\$t/caller\""
"hd_caller_over_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --bind \"\$root\" \"\$t\""
"hd_tmpfs_over_run|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --tmpfs /run"
"hd_tmpfs_over_t|$H|--remount-ro / --remount-ro /dev|--remount-ro / --remount-ro /dev --tmpfs \"\$t\""
"hd_scratch_tmpfs_ok|$H|[ \$((bytes)) -le 1073741824 ] ;; esac; }|true ;; esac; }"
"ln_memfd_create_allowed|$L|[\"memfd_create\", \"memfd_secret\",|[\"memfd_secret\","
"ln_memfd_secret_allowed|$L|\"memfd_create\", \"memfd_secret\", \"shmget\"|\"memfd_create\", \"shmget\""
"ln_shmget_allowed|$L|\"memfd_secret\", \"shmget\", \"shmat\"|\"memfd_secret\", \"shmat\""
"ln_shmat_allowed|$L|\"shmget\", \"shmat\", \"shmctl\"|\"shmget\", \"shmctl\""
)
for m in "${MUT9[@]}"; do
    n="${m%%|*}"
    # the scratch-on-tmpfs mutant is only meaningful with a TMPDIR on a large tmpfs: it is run in its own leg below
    [ "$n" != hd_scratch_tmpfs_ok ] || continue
    # the probe calls memfd_create and shmget only: the other members of the class are observed by the `closed` live leg below
    case "$n" in ln_memfd_secret_allowed | ln_shmat_allowed) continue ;; esac
    # mounting something over the scratch dir hides the helper's own files (rc 127): the sandbox cannot run anything, which is checked below
    case "$n" in hd_caller_over_t | hd_tmpfs_over_t) continue ;; esac
    mutrun "$m" probe
done
# the memory-backed scratch dir (F8-2a): the control falls back to a disk directory, the mutant (size test removed) is refused by the probe
ST=/dev/shm; stt="$(/usr/bin/stat -f -c %T "$ST" 2>/dev/null)"; stb="$(/usr/bin/stat -f -c '%b * %S' "$ST" 2>/dev/null)"
if [ -d "$ST" ] && [ -w "$ST" ] && [ "$stt" = tmpfs ] && [ $((stb)) -gt 1073741824 ] && [ -w /var/tmp ]; then
    SHMT="$(mktemp -d -p "$ST" ds9t.XXXXXX)" || die "tmpfs TMPDIR"
    probe9() { # probe9 <leg> <mode> (LENV in effect): sets LLOG, LRC
        local n="$1"; shift; stubleg "r_$n" "$HERE/fixtures/ds9_probes.sh"
        LRC=0; LLOG="$S/logs/r_$n.log"; local t0; t0="$(date +%s.%N)"
        ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" ${LENV[@]+"${LENV[@]}"} timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
        legtime "r_$n" "$t0"
    }
    LENV=(TMPDIR="$SHMT"); probe9 scratch_tmpfs_dir scratchfs; LENV=()
    if [ "$LRC" = 0 ] && grep -q '^SCRATCH .* fstype=ext4\|^SCRATCH .* fstype=xfs\|^SCRATCH .* fstype=btrfs' "$LLOG" && ! grep -q 'fstype=tmpfs' "$LLOG"; then ok "scratch on tmpfs (F8-2a): a TMPDIR on a $((stb >> 20)) MiB tmpfs is NOT used: the sandbox's scratch dir fell back to a disk file system ($(sed -n 's/^SCRATCH .* \(fstype=[a-z0-9]*\) .*/\1/p' "$LLOG"))"
    else ko "scratch on tmpfs: rc=$LRC $(grep -E 'SCRATCH|probe:|fixture_contain' "$LLOG" | head -2 | tr '\n' ' ')"; fi
    stubleg m_hd_scratch_tmpfs_ok; hmf "$H" '[ $((bytes)) -le 1073741824 ] ;; esac; }' 'true ;; esac; }'
    LENV=(TMPDIR="$SHMT"); legrun m_hd_scratch_tmpfs_ok; LENV=()
    if [ "$LRC" = 2 ] && hasmsg "probe:" && hasmsg "tmpfs of" && ! hasmsg STUB_BODY_RAN; then ok "mutant hd_scratch_tmpfs_ok (helper accepts any tmpfs): refused by the probe ($(grep -m1 'probe:' "$LLOG" | cut -c1-110))"
    else ko "mutant hd_scratch_tmpfs_ok SURVIVED: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ' | cut -c1-200)"; survivors+=(hd_scratch_tmpfs_ok); fi
    rmdir -- "${SHMT:?}" 2>/dev/null || true
else echo "skip: scratch-on-tmpfs legs NOT run ($ST is not a writable tmpfs above 1 GiB or /var/tmp is not writable); reason=topology_unsupported"; fi
probe9() { # probe9 <leg> <mode> (LENV in effect): sets LLOG, LRC
    local n="$1"; shift; stubleg "r_$n" "$HERE/fixtures/ds9_probes.sh"
    LRC=0; LLOG="$S/logs/r_$n.log"; local t0; t0="$(date +%s.%N)"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" ${LENV[@]+"${LENV[@]}"} timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" "$@" ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    legtime "r_$n" "$t0"
}
probe9 closed closed
if [ "$(grep -cE '^CLOSED (memfd_create|memfd_secret|shmget|shmat|shmctl|shmdt) EPERM$' "$LLOG")" = 6 ] && hasmsg '^POSIXSHM OK$'; then ok "live anonymous shared memory (F8-2): memfd_create, memfd_secret, shmget, shmat, shmctl and shmdt are EPERM inside; POSIX shm (a file in /dev/shm) still works ($(grep -h '^HUGETLB' "$LLOG"); $(grep -h '^HUGEPAGES' "$LLOG"))"
else ko "closed: rc=$LRC $(grep -E '^(CLOSED|POSIXSHM)' "$LLOG" | tr '\n' ' ')"; fi
probe9 facts facts
if hasmsg '^FACT mlock(4096) rc=-1 errno=EPERM$' && hasmsg '^FACT unshare(CLONE_NEWTIME) rc=-1 errno=EPERM$' && hasmsg '^FACT clone3(CLONE_NEWTIME) rc=-1 errno=EPERM$' \
   && hasmsg '^FACT RLIMIT_NPROC=(1024, 1024)$' && hasmsg '^FACT RLIMIT_MEMLOCK=(0, 0)$'; then
    ok "facts (F8-6): mlock, unshare and clone3 of a time namespace are EPERM, RLIMIT_NPROC is (1024, 1024) and RLIMIT_MEMLOCK (0, 0) inside; the lines are the evidence file of the CLOSED_SHARED MEASURED rows"
    if [ "${HELIX_TEST_WRITE_EVIDENCE:-}" = 1 ]; then mkdir -p "$ROOT/docs/qa/fixture_containment_ds9" && grep '^FACT ' "$LLOG" >"$ROOT/docs/qa/fixture_containment_ds9/facts.txt"; fi
else ko "facts: rc=$LRC $(grep -E '^FACT' "$LLOG" | tr '\n' ' ')"; fi
probe9 scratchfs scratchfs
if [ "$LRC" = 0 ] && hasmsg '^SCRATCH ' && ! hasmsg 'fstype=\(tmpfs\|ramfs\|hugetlbfs\)'; then ok "scratch file system (F8-2a): on the test's disk TMPDIR the scratch dir is a disk file system ($(grep -h '^SCRATCH' "$LLOG" | sed 's/.* fstype=/fstype=/'))"; else ko "scratchfs: rc=$LRC $(grep -E 'SCRATCH' "$LLOG")"; fi
# the memory scope (F8-2): a 48 MiB cap kills a 64 MiB write into the sandbox's own tmpfs; the mutant without the scope lets it finish
LENV=(HELIX_FIXTURE_MEMMAX_MIB=48); probe9 fill48 fill; LENV=()
if hasmsg 'no per-sandbox memory scope'; then echo "skip: memory-scope effect leg NOT run: this host has no usable systemd user scope ($(grep -m1 'no per-sandbox' "$LLOG" | cut -c1-140)); the per-tmpfs caps are the only bound here; reason=topology_unsupported"
else
    if ! hasmsg '^WROTE_DONE' && [ "$LRC" != 0 ]; then ok "memory scope (F8-2): with MemoryMax 48 MiB a 64 MiB write into the sandbox's tmpfs is killed inside the scope (rc=$LRC, no WROTE_DONE)"; else ko "memory scope: the 64 MiB write completed under a 48 MiB cap: rc=$LRC $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
    probe9 fill_ctl fill
    if [ "$LRC" = 0 ] && hasmsg '^WROTE_DONE 64$'; then ok "memory scope control: with the default cap the same 64 MiB write completes (so the kill above is the cap's)"; else ko "memory scope control: rc=$LRC $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
    stubleg m_hd_no_memscope "$HERE/fixtures/ds9_probes.sh"
    hmf "$H" 'scope=(/usr/bin/systemd-run --user --scope --quiet --collect -p MemoryMax="$memcap" -p MemorySwapMax=0); scope_why=""' 'scope=(); scope_why=""'
    LRC=0; LLOG="$S/logs/m_hd_no_memscope.log"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" HELIX_FIXTURE_MEMMAX_MIB=48 timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" fill ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    if hasmsg '^WROTE_DONE 64$'; then ok "mutant hd_no_memscope: without the scope the 64 MiB write finishes under a 48 MiB setting (the leg above would FAIL)"; else ko "mutant hd_no_memscope SURVIVED: rc=$LRC"; survivors+=(hd_no_memscope); fi
fi
for m in "${MUT9[@]}"; do
    n="${m%%|*}"; case "$n" in hd_caller_over_t | hd_tmpfs_over_t) ;; *) continue ;; esac
    f="${m#*|}"; f="${f%%|*}"; rest="${m#*|*|}"; old="${rest%%|*}"; new="${rest#*|}"
    stubleg "m_$n"; hmf "$f" "$old" "$new"; legrun "m_$n"
    if [ "$LRC" != 0 ] && ! hasmsg STUB_BODY_RAN; then ok "mutant $n: a mount OVER the scratch dir hides the helper's own files, nothing runs (fails closed: rc=$LRC, stub body not run; the probe is not reached)"
    else ko "mutant $n SURVIVED: rc=$LRC the stub body ran"; survivors+=("$n"); fi
done
for m in "${MUT9[@]}"; do
    n="${m%%|*}"; case "$n" in ln_memfd_secret_allowed) c=memfd_secret ;; ln_shmat_allowed) c=shmat ;; *) continue ;; esac
    f="${m#*|}"; f="${f%%|*}"; rest="${m#*|*|}"; old="${rest%%|*}"; new="${rest#*|}"
    stubleg "m_$n" "$HERE/fixtures/ds9_probes.sh"; hmf "$f" "$old" "$new"
    LRC=0; LLOG="$S/logs/m_$n.log"
    ( cd "$LD" && exec 7<"$LD/$SUT" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" timeout -k 10 120 bash scripts/lib/fixture_contain.sh run "$SUT" closed ) >"$LLOG" 2>&1 </dev/null || LRC=$?
    if hasmsg "^CLOSED $c " && ! hasmsg "^CLOSED $c EPERM$"; then ok "mutant $n: observed by the live closed leg ($(grep -m1 "^CLOSED $c " "$LLOG"))"; else ko "mutant $n SURVIVED the closed leg: rc=$LRC $(grep "^CLOSED $c" "$LLOG")"; survivors+=("$n"); fi
done
LENV=(HELIX_FIXTURE_MEMMAX_MIB=abc); stubleg memmax_bad; legrun memmax_bad; LENV=()
if [ "$LRC" = 2 ] && hasmsg 'HELIX_FIXTURE_MEMMAX_MIB' && ! hasmsg STUB_BODY_RAN; then ok "memory scope: a malformed HELIX_FIXTURE_MEMMAX_MIB is refused with exit 2"; else ko "memmax_bad: rc=$LRC"; fi

echo
echo "survivors: ${survivors[*]:-none}"
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
