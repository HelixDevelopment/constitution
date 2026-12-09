#!/usr/bin/env bash
# scripts/custody/guards/con044_oracle_basis_line_claim_live.sh
#
# Purpose : LIVE regression guard for CON-044 — the CM-ORACLE-STRATEGY-NAMED-AND-
#           INDEPENDENT gate carried a SELF-FALSIFYING claim about the `# basis:`
#           annotation ('is defined in no anchor, guide or doc') that its own
#           guide refuted, and stale superproject counts. The fix replaced the
#           claim with an honest, measured block that says in the gate's own
#           words that the line is deliberately NOT enforced (and why), so the
#           defect is a property of the DEPLOYED gate's own output. This guard
#           therefore runs the deployed gate as a process and reads the text it
#           prints, never the file's source text.
#
# Usage   : con044_oracle_basis_line_claim_live.sh [--artifact <path>]
#           --artifact   the gate under test (the live target hands it the
#                        DEPLOYED bytes, with scripts/gates/lib mirrored beside
#                        it because the gate sources gate_env_override.sh at load).
#                        Default: this repository's own gate.
#
# Inputs  : the artifact, bash, mktemp.
# Outputs : one `<case-id> PASS|FAIL <detail>` line per assertion, then a
#           `VERDICT: PASS|FAIL` line, each carrying its case id (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent/unreadable, the delete
#           helper missing, or the gate cannot print its help) — a refusal,
#           never a PASS.
# Side-effects: one mktemp station for the captured help text, removed on exit
#           through `safe_rm_rf` (§11.4.287). The artifact is never modified.
# Deps    : bash, mktemp, grep.
# Cross-refs: CON-044 (the fix landed in a3f75277, so `a3f75277^` holds the
#           artifact the guard never passed); scripts/gates/
#           cm_oracle_strategy_named_and_independent.sh (the `# basis:` block it
#           now prints); docs/scripts/con044_oracle_basis_line_claim_live.md
#           (§11.4.18 guide); §11.4.115(F), §11.4.50, §11.4.289(D),
#           §11.4.292, §11.4.273, §11.4.201(1), §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/gates/cm_oracle_strategy_named_and_independent.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL scripts/lib/safe_rm.sh is missing (§11.4.287)"; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/con044.XXXXXX")" || { echo "VERDICT: FAIL could not create the capture station"; exit 2; }
trap 'safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT

bash "$ARTIFACT" --help > "$T/help.txt" 2>&1; RC=$?
if [ ! -s "$T/help.txt" ]; then
    echo "VERDICT: FAIL the gate printed no help text (rc=$RC); the observation cannot be made"
    exit 2
fi
LINES=$(wc -l < "$T/help.txt")

fail=0
assert() { # $1 case id, $2 PASS|FAIL, $3 detail
    echo "$1 $2 $3"
    [ "$2" = PASS ] || fail=1
}

# A1 — the item's fix: the deployed gate states, in its own help, that the basis
# line is deliberately NOT enforced and names the item that pinned the decision.
if grep -q 'basis line (CON-044)' "$T/help.txt" && grep -q 'deliberately NOT enforced' "$T/help.txt"; then
    assert A1 PASS "help states the basis line is deliberately NOT enforced (CON-044)"
else
    assert A1 FAIL "help carries no honest CON-044 non-enforcement statement (help lines=$LINES)"
fi
# A2 — the self-falsifying sentence is gone from the deployed output.
if grep -qi 'defined in no anchor' "$T/help.txt"; then
    assert A2 FAIL "the self-falsifying claim ('defined in no anchor, guide or doc') is still printed"
else
    assert A2 PASS "the self-falsifying claim is not printed"
fi
# A3 — positive control needle: the help pipeline reads the gate's text at all.
if grep -q '11\.4\.245' "$T/help.txt"; then
    assert A3 PASS "control needle: the anchor reference §11.4.245 is present in the captured help"
else
    assert A3 FAIL "control needle LOST: the captured help does not carry §11.4.245; the capture is not reading the gate's text"
fi
# A4 — degeneracy guard: the help is a real block, not a truncated fragment.
if [ "$LINES" -ge 100 ]; then
    assert A4 PASS "captured help is $LINES lines (not a truncated fragment)"
else
    assert A4 FAIL "captured help is only $LINES lines; the observation is degenerate"
fi

if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
