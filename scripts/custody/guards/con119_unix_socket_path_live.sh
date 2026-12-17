#!/usr/bin/env bash
# scripts/custody/guards/con119_unix_socket_path_live.sh
#
# Purpose : LIVE regression guard for CON-119 — the spy AF_UNIX socket in
#           `test_fc_supervisor_unit.sh` was bound by an ABSOLUTE path. `sun_path`
#           holds 108 bytes, so under a deep TMPDIR the bind failed with
#           "AF_UNIX path too long" and the whole unit test aborted before a
#           single verdict: the item's fix binds a SHORT RELATIVE NAME after
#           `chdir`, the pattern the lease bind in the same file already used.
#
#           The defect is a property of the KERNEL, not of the source text. The
#           pre-fix line (`sk.bind(os.path.join(sp, "sock"))`) is the ordinary
#           way to bind a socket; whether it works depends on the length of a
#           path the kernel computes at run time. The guard therefore never
#           greps the source: it builds a genuinely over-long TMPDIR, proves with
#           a REAL socket that a path of that length really is refused by this
#           kernel and that the relative-name remedy really works in the same
#           directory, and then runs the DEPLOYED test under that TMPDIR.
#
#           Assertions (§11.4.273 — the kernel probe is the control needle):
#             E0a precondition — the TMPDIR this guard hands the deployed test is
#                 longer than the AF_UNIX limit, and a REAL bind of an absolute
#                 path of that length fails with ENAMETOOLONG.
#             E0b remedy needle — a REAL bind of a short RELATIVE name inside the
#                 SAME directory succeeds, so the deep path is genuinely beyond
#                 the limit while the fix's own mechanism is available here.
#             L1  the defect — the deployed test under that TMPDIR must exit 0.
#             L2  the defect — its own summary must report a NON-ZERO pass count
#                 with zero failures and no "AF_UNIX path too long", so rc 0 is
#                 a real run of the cases and not an early exit.
#
# Usage   : con119_unix_socket_path_live.sh [--artifact <path>] [--root <deployment root>]
#           --artifact   the test_fc_supervisor_unit.sh under test. Default: this
#                        repository's scripts/fastcycle/tests/test_fc_supervisor_unit.sh.
#                        The CON-119 custody pair points this at the artifact the
#                        live deployment target installed, so the guard runs the
#                        DEPLOYED bytes.
#           --root       the deployment root that holds the support trees the
#                        test resolves through its own location
#                        (`<root>/scripts/fastcycle/{cycle,lib,tests/lib}`).
#                        Default: derived from the artifact path by stripping the
#                        subject's own three path components.
#
# Inputs  : the artifact file; the support trees named above (mirrored into the
#           deployment root by the live target); python3; bash; mktemp;
#           sha256sum. The test itself drives the REAL fc_supervisor.py from the
#           deployment root — nothing is stubbed.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50). The
#           deployed test's own output is captured to the station, never mixed
#           into this guard's verdict lines.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent or unreadable, the
#           support trees did not travel with it, python3/bash is missing, or
#           this kernel does not expose the AF_UNIX limit the defect lives in, in
#           which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR holding the deep TMPDIR, the
#           kernel-probe sockets and the captured test output, removed on exit
#           through `safe_rm_rf` (§11.4.287). The test forks its own short-lived
#           children, as it always does; nothing outside the station is written.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-119 (first minted as CON-111, §11.4.214); the subject
#           scripts/fastcycle/tests/test_fc_supervisor_unit.sh; the item's RED
#           evidence docs/qa/fixu_default_tier/u4_supervisor_socket/U4_RED.out;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.199, §11.4.273,
#           §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the artifact path, the deployment root
#           and the socket-length floor are DATA; the mechanism carries no
#           project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
SUBJECT_REL="scripts/fastcycle/tests/test_fc_supervisor_unit.sh"
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/${SUBJECT_REL}}"
ROOT=""
# sun_path on Linux is 108 bytes including the terminating NUL, so an absolute
# path of 108 characters or more can never bind. The guard aims well past it.
SUN_PATH_LIMIT=108
DEEP_MIN=200

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --root)       shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --root needs a value"; exit 2; }; ROOT="$1" ;;
        --root=*)     ROOT="${1#--root=}" ;;
        -h|--help)    sed -n '2,86p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing, so the kernel probe cannot run"; exit 2; }
command -v bash >/dev/null 2>&1 || { echo "VERDICT: FAIL bash is missing; the deployed test is a bash script"; exit 2; }

ARTIFACT_DIR="$(cd "$(dirname "$ARTIFACT")" && pwd)"
ARTIFACT="$ARTIFACT_DIR/$(basename "$ARTIFACT")"
if [ -z "$ROOT" ]; then
    # .../scripts/fastcycle/tests/<artifact> -> .../  (three components stripped)
    ROOT="$(cd "$ARTIFACT_DIR/../../.." && pwd)" || {
        echo "VERDICT: FAIL cannot derive the deployment root from ${ARTIFACT}"; exit 2; }
fi
for need in scripts/fastcycle/cycle/fc_supervisor.py scripts/fastcycle/lib scripts/fastcycle/tests/lib; do
    [ -e "${ROOT}/${need}" ] || {
        echo "VERDICT: FAIL the support tree '${need}' did not travel with the deployed test under ${ROOT}; the test resolves it through its own location and cannot run without it"
        exit 2; }
done

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con119-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── build a genuinely over-long TMPDIR ─────────────────────────────────────
DEEP="${STATION}/tmp"
while [ "${#DEEP}" -lt "$DEEP_MIN" ]; do
    DEEP="${DEEP}/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
done
mkdir -p "$DEEP" || { echo "VERDICT: FAIL could not create the deep TMPDIR ${DEEP}"; exit 2; }

# ── E0a/E0b: ask the KERNEL, not the source text ───────────────────────────
# One python3 process binds (1) an absolute path of exactly the deep length,
# which MUST fail with ENAMETOOLONG, and (2) a short relative name inside the
# same directory, which MUST succeed. Printed as key=value facts.
KERNEL_OUT="${STATION}/kernel.out"
python3 -I - "$DEEP" "$SUN_PATH_LIMIT" > "$KERNEL_OUT" 2>&1 <<'PY'
import errno, os, socket, sys
deep, limit = sys.argv[1], int(sys.argv[2])
print("deep_len=%d" % len(deep))
print("limit=%d" % limit)

absolute = os.path.join(deep, "sock")
print("absolute_len=%d" % len(absolute))
try:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.bind(absolute)
        print("absolute_bind=%s" % "BOUND")
    finally:
        s.close()
        try:
            os.unlink(absolute)
        except OSError:
            pass
except OSError as exc:
    # CPython's socket module raises OSError('AF_UNIX path too long') with NO
    # errno set, so both the code (when the kernel supplies one) and the message
    # are reported and the guard accepts either spelling of the refusal.
    name = errno.errorcode.get(exc.errno, "errno%d" % exc.errno) if exc.errno else "no-errno"
    print("absolute_bind=%s" % name)
    print("absolute_error=%s" % exc)

here = os.getcwd()
os.chdir(deep)
try:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.bind("sock")            # the remedy the fix uses: a short relative name
        print("relative_bind=%s" % "BOUND")
    finally:
        s.close()
        try:
            os.unlink("sock")
        except OSError:
            pass
finally:
    os.chdir(here)
PY

field() { sed -n "s/^$2=//p" "$1" | head -1; }
DEEP_LEN="$(field "$KERNEL_OUT" deep_len)"
ABS_LEN="$(field "$KERNEL_OUT" absolute_len)"
ABS_BIND="$(field "$KERNEL_OUT" absolute_bind)"
ABS_ERROR="$(field "$KERNEL_OUT" absolute_error)"
REL_BIND="$(field "$KERNEL_OUT" relative_bind)"

case "${DEEP_LEN:-}" in
    ''|*[!0-9]*)
        echo "VERDICT: FAIL (the kernel probe produced no path length: ${DEEP_LEN:-unreadable})"
        exit 2 ;;
esac
if [ "$DEEP_LEN" -gt "$SUN_PATH_LIMIT" ] && [ "$ABS_BIND" != "BOUND" ] \
   && { [ "$ABS_BIND" = "ENAMETOOLONG" ] || case "$ABS_ERROR" in *"AF_UNIX path too long"*) true ;; *) false ;; esac; }; then
    ok "E0a: precondition -- the TMPDIR handed to the deployed test is ${DEEP_LEN} characters and a REAL bind of a ${ABS_LEN}-character absolute path is refused by this kernel (${ABS_ERROR:-${ABS_BIND}})"
else
    bad "E0a: the defect's precondition is not reachable here (TMPDIR ${DEEP_LEN} chars, absolute bind returned '${ABS_BIND:-unreadable}' ${ABS_ERROR:-}, want a refusal past ${SUN_PATH_LIMIT} characters)"
fi
if [ "$REL_BIND" = "BOUND" ]; then
    ok "E0b: remedy needle -- a REAL bind of the short relative name 'sock' inside that same directory SUCCEEDS, so the fix's mechanism is available on this host"
else
    bad "E0b: a short relative bind inside the deep directory returned '${REL_BIND:-unreadable}' instead of BOUND, so a failure below could not be attributed to the path length"
fi

# ── L1/L2: run the DEPLOYED test under that TMPDIR ────────────────────────
TEST_OUT="${STATION}/deployed-test.out"
TMPDIR="$DEEP" bash "$ARTIFACT" > "$TEST_OUT" 2>&1
TEST_RC=$?

if [ "$TEST_RC" -eq 0 ]; then
    ok "L1: the deployed test exits 0 under a ${DEEP_LEN}-character TMPDIR"
else
    L1_CAUSE="$(grep -m1 -i "AF_UNIX path too long" "$TEST_OUT" 2>/dev/null)"
    bad "L1: the deployed test exits ${TEST_RC} under a ${DEEP_LEN}-character TMPDIR${L1_CAUSE:+ -- ${L1_CAUSE}} (the CON-119 defect aborts the suite before a single verdict)"
fi

SUMMARY="$(grep -m1 '^SUMMARY ' "$TEST_OUT" 2>/dev/null)"
SUMMARY_PASS="$(printf '%s' "$SUMMARY" | sed -n 's/.*pass=\([0-9]\{1,\}\).*/\1/p')"
SUMMARY_FAIL="$(printf '%s' "$SUMMARY" | sed -n 's/.*fail=\([0-9]\{1,\}\).*/\1/p')"
if [ -n "$SUMMARY_PASS" ] && [ "$SUMMARY_PASS" -gt 0 ] && [ "$SUMMARY_FAIL" = "0" ] \
   && ! grep -qi "AF_UNIX path too long" "$TEST_OUT"; then
    ok "L2: the deployed test really ran its cases under that TMPDIR (${SUMMARY#SUMMARY }, no AF_UNIX failure)"
else
    bad "L2: the deployed test reported '${SUMMARY:-no SUMMARY line}' and $(grep -ci "AF_UNIX path too long" "$TEST_OUT" 2>/dev/null || echo 0) AF_UNIX failure(s) -- rc ${TEST_RC} alone would not prove the cases ran"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact sha256 $(sha256sum "$ARTIFACT" | cut -d' ' -f1), deep TMPDIR ${DEEP_LEN} chars)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
