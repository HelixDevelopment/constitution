#!/usr/bin/env bash
# scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh
#
# Purpose : LIVE regression guard for CON-018 — codegraph_guard.sh's mask rule
#           (`codegraph … || true`) saw only a BARE-WORD subcommand, so the
#           undecidable form `codegraph "$OP" . || true` slipped past it
#           completely (review r1 F-CG3). The defect is a property of the REAL
#           scanner's decision on REAL fixture bytes, never of the source text,
#           so this guard builds a fixture tree and runs the DEPLOYED guard as a
#           process, reading its own exit status and its own report.
#
#           Two needles are mandatory and both are here (§11.4.201(7)(b), §11.4.273):
#             positive   `codegraph sync . || true` — a bare-word masked failure.
#                        The pre-fix scanner already saw this, so a zero from the
#                        variable form CANNOT be read as "the instrument is
#                        blind" — the same instrument reports the positive.
#             negative   a quoted message that only MENTIONS the launcher
#                        (`hs_run_codegraph "codegraph $op (writer entry)" … || true`).
#                        It must stay a carrier, never an offender (§11.4.201(1)).
#
# Usage   : con018_codegraph_guard_variable_subcommand_live.sh [--artifact <path>]
#           --artifact   the codegraph_guard.sh under test (the live target hands
#                        it the DEPLOYED bytes). Default: this repository's own.
#
# Inputs  : the artifact, bash, python3 (the artifact's own scanner dependency),
#           mktemp.
# Outputs : one `<case-id> PASS|FAIL <detail>` line per assertion, then a
#           `VERDICT: PASS|FAIL` line. Every verdict-bearing line carries its own
#           case id so the harness can compare verdict signatures across
#           iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent/unreadable, python3 or the
#           delete helper missing) — a refusal, never a PASS.
# Side-effects: one mktemp fixture tree, removed on exit through `safe_rm_rf`
#           (§11.4.287). The artifact is never modified.
# Deps    : bash, python3, mktemp, grep.
# Cross-refs: CON-018 (review r1 F-CG3; the fix landed in ff5f6e16, so
#           `ff5f6e16^` holds the artifact the guard never passed);
#           scripts/codegraph/codegraph_guard.sh (MASK_CMD_VAR — the rule this
#           guard observes); docs/scripts/con018_codegraph_guard_variable_subcommand_live.md
#           (§11.4.18 guide); §11.4.115(F), §11.4.50, §11.4.289(D), §11.4.292,
#           §11.4.273, §11.4.201(1), §11.4.287.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/codegraph/codegraph_guard.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL scripts/lib/safe_rm.sh is missing (§11.4.287)"; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/con018.XXXXXX")" || { echo "VERDICT: FAIL could not create the fixture tree"; exit 2; }
trap 'safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT

mkdir -p "$T/scripts"

# The defect's own shape: an UNDECIDABLE (variable) subcommand with failure masking.
printf '#!/bin/sh\nOP=sync\ncodegraph "$OP" . || true\n' > "$T/scripts/maskvar.sh"  # codegraph-guard: allow CON-018 guard fixture text
# Positive control needle: a bare-word masked failure. The pre-fix scanner DID see this.
printf '#!/bin/sh\ncodegraph sync . || true\n' > "$T/scripts/maskbare.sh"  # codegraph-guard: allow CON-018 guard fixture text
# Negative control: a quoted message that only MENTIONS the launcher — a carrier.
printf '#!/bin/sh\nhs_run_codegraph "codegraph $op (writer entry)" x || true\n' > "$T/scripts/carrier.sh"  # codegraph-guard: allow CON-018 guard fixture carrier text
# Clean file: nothing to flag.
printf '#!/bin/sh\necho ok\n' > "$T/scripts/clean.sh"

OUT="$(bash "$ARTIFACT" --root "$T" 2>&1)"; RC=$?

fail=0
assert() { # $1 case id, $2 PASS|FAIL, $3 detail
    echo "$1 $2 $3"
    [ "$2" = PASS ] || fail=1
}

# A1 — the item's fix: the variable-subcommand form is reported at its real line.
if printf '%s\n' "$OUT" | grep -q 'scripts/maskvar\.sh:3:'; then
    assert A1 PASS "variable-subcommand masking reported at scripts/maskvar.sh:3"
else
    assert A1 FAIL "variable-subcommand masking NOT reported (rc=$RC): $(printf '%s' "$OUT" | tail -1)"
fi
# A2 — positive control needle: the SAME scanner still reports a bare-word masked failure.
if printf '%s\n' "$OUT" | grep -q 'scripts/maskbare\.sh:2:'; then
    assert A2 PASS "control needle: bare-word masking reported at scripts/maskbare.sh:2"
else
    assert A2 FAIL "control needle LOST: bare-word masking not reported; the scan is blind (rc=$RC)"
fi
# A3 — negative control: a carrier is never an offender.
if printf '%s\n' "$OUT" | grep -q 'scripts/carrier\.sh'; then
    assert A3 FAIL "carrier flagged (false positive): $(printf '%s' "$OUT" | grep 'carrier\.sh')"
else
    assert A3 PASS "carrier not flagged"
fi
# A4 — a clean file is not flagged, and the run is not BLIND (it scanned files).
if printf '%s\n' "$OUT" | grep -q 'scripts/clean\.sh'; then
    assert A4 FAIL "clean file flagged"
elif printf '%s\n' "$OUT" | grep -q 'GUARD BLIND'; then
    assert A4 FAIL "the scan was BLIND: $(printf '%s' "$OUT" | grep 'GUARD BLIND')"
else
    assert A4 PASS "clean file not flagged, scan not blind"
fi
# A5 — the exit status agrees with the report (an offender set means non-zero).
if [ "$RC" -eq 1 ]; then
    assert A5 PASS "exit status 1 with offenders present"
else
    assert A5 FAIL "exit status $RC with offenders present (expected 1)"
fi

if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
