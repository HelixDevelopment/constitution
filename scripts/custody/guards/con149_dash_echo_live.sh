#!/usr/bin/env bash
# scripts/custody/guards/con149_dash_echo_live.sh
#
# Purpose : LIVE regression guard for CON-149 — the R6 regression test piped its
#           python `repr()` payload through `echo`, and dash's echo interprets the
#           literal `\n` that repr() prints, so check 4 ("normal stdout/stderr
#           capture") failed under /bin/sh while passing under bash. The defect is
#           a property of a REAL shell process, so this guard OBSERVES that: it
#           runs the DEPLOYED test under the host's real /bin/sh and reads that
#           test's own verdict. Nothing here is inferred from the source text —
#           `echo "$RESULT"` reads identically in bash and in dash, and only a
#           live shell says which one expands the backslash.
#
#           The deployed test resolves its library from its own location
#           (`$(dirname "$0")/../lib`), so this guard lays out a station: the
#           artifact BYTE-IDENTICALLY (sha256 verified) under
#           <station>/scripts/fastcycle/tests/ beside the repository's own
#           scripts/fastcycle/lib. The library is a dependency, not the subject:
#           measured with `git diff af4924e2^ af4924e2 -- scripts/fastcycle/lib/`,
#           which is empty — the fix touched the test alone.
#
# Usage   : con149_dash_echo_live.sh [--artifact <path>]
#           --artifact   the regression test under test. Default: the repository's
#                        own scripts/fastcycle/tests/
#                        test_fc_common_run_gate_reaped_r6_regression.sh. The
#                        CON-149 custody pair points this at the artifact the live
#                        deployment target has installed, so the guard runs the
#                        DEPLOYED bytes, not the working tree.
#
# Inputs  : the artifact file; the host's real /bin/sh (it must be a shell whose
#           echo expands backslash escapes, because otherwise the pre-fix defect
#           cannot be observed here); the repository's scripts/fastcycle/lib.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 the deployed test passed under the real /bin/sh | 1 it did not |
#           2 environment/usage error (the artifact is absent, the support tree is
#           absent, or the host's /bin/sh does not expand backslash escapes in
#           echo, in which case a PASS would be a bluff and this guard refuses).
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete).
# Deps    : bash, sh (dash), sha256sum, mktemp, grep, sed.
# Cross-refs: CON-149 (formerly CON-111/CON-119 on the vehicle); the subject
#           scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273, §11.4.289(D),
#           §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the support tree this repository declares.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh}"
SUPPORT="${REPO}/scripts/fastcycle/lib"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -d "$SUPPORT" ] || { echo "VERDICT: FAIL the support tree is absent: $SUPPORT"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

# ── control needle: is the live shell's echo escape-expanding? ──────────────
# The whole defect exists only on a shell whose echo expands `\n`. A zero here
# means this host cannot host the observation and a PASS would be a bluff.
SH_PATH="$(command -v sh || true)"
SH_REAL=""
[ -n "$SH_PATH" ] && SH_REAL="$(readlink -f "$SH_PATH" 2>/dev/null || printf '%s' "$SH_PATH")"
ECHO_LINES="$(sh -c 'echo "a\nb"' 2>/dev/null | wc -l | tr -d ' ')"
case "${ECHO_LINES:-}" in
    2) ok "E0: control needle -- the live /bin/sh (${SH_REAL:-unknown}) expands the backslash-n that repr() prints (echo produced 2 lines)" ;;
    *) bad "E0: the live /bin/sh (${SH_REAL:-unknown}) does NOT expand backslash escapes in echo (produced '${ECHO_LINES:-?}' line(s)) -- the pre-fix defect cannot be observed here, refusing rather than passing" ;;
esac

# ── the station: the artifact BYTE-IDENTICALLY, beside its support tree ─────
STATION="$(mktemp -d "${TMPDIR:-/tmp}/con149-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "${STATION}/scripts/fastcycle/tests" || {
    echo "VERDICT: FAIL could not lay out the station"; exit 2; }
cp -a "$SUPPORT" "${STATION}/scripts/fastcycle/lib" || {
    echo "VERDICT: FAIL could not copy the support tree into the station"; exit 2; }
DEPLOYED="${STATION}/scripts/fastcycle/tests/$(basename "$ARTIFACT")"
cp "$ARTIFACT" "$DEPLOYED" || {
    echo "VERDICT: FAIL could not copy the artifact into the station"; exit 2; }

WANT_SHA="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"
GOT_SHA="$(sha256sum "$DEPLOYED" | cut -d' ' -f1)"
if [ "$WANT_SHA" = "$GOT_SHA" ]; then
    ok "E1: the station holds the artifact BYTE-IDENTICALLY (sha256 ${WANT_SHA})"
else
    bad "E1: the station's copy does not match the artifact (${GOT_SHA} != ${WANT_SHA})"
fi

# ── the observation: the DEPLOYED test under the real /bin/sh ───────────────
OUT="$(cd "$STATION" && sh "$DEPLOYED" 2>&1)"
RC=$?
printf '%s\n' "$OUT" | sed 's/^/  | /'

case "$RC" in
    0) ok "E2: the deployed test passed under the real /bin/sh (rc 0)" ;;
    *) bad "E2: the deployed test failed under the real /bin/sh (rc ${RC})" ;;
esac

case "$OUT" in
    *"== Summary:"*) ok "E3: the deployed test reported its summary line (it ran to completion)" ;;
    *)               bad "E3: the deployed test printed no summary line -- it did not run to completion" ;;
esac

# The specific case the defect broke, read from the deployed test's own verdict
# and never re-derived here.
if printf '%s\n' "$OUT" | grep -q '^PASS: 4: normal stdout/stderr capture'; then
    ok "E4: case 4 (normal stdout/stderr capture) PASSed under the real /bin/sh -- the repr() payload survived the pipe"
elif printf '%s\n' "$OUT" | grep -q '^FAIL: 4:'; then
    bad "E4: case 4 FAILED under the real /bin/sh -- the repr() payload did not survive the pipe (the CON-149 defect)" "$(printf '%s\n' "$OUT" | grep '^FAIL: 4:')"
else
    bad "E4: case 4 produced neither a PASS nor a FAIL line -- the verdict is absent, not a pass"
fi

echo ""
if [ "${ECHO_LINES:-}" != "2" ]; then
    echo "VERDICT: FAIL (control needle blind: the live /bin/sh does not expand backslash escapes)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; live /bin/sh ${SH_REAL:-unknown})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
