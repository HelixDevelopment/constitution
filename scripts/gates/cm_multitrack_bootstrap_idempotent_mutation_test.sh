#!/usr/bin/env bash
# cm_multitrack_bootstrap_idempotent_mutation_test.sh — §1.1 paired mutation
# test for CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT.
#
# Purpose: prove the gate CAN fail by mutating the CONDITION it asserts — the
# idempotence mechanism in the real `multitrack_bootstrap.sh` (D43: the mutation
# changes the condition, not an artefact). `mkdir -p` → `mkdir` is the exact
# mutation that makes a second bootstrap run fail EEXIST; removing the
# existence/no-op guard makes it reapply work unconditionally; an unparsable
# body makes it unable to run twice at all.
#
# Usage: cm_multitrack_bootstrap_idempotent_mutation_test.sh [--engine-dir <dir>]
# Inputs: --engine-dir (default the sibling ../multitrack).
# Outputs: per-case PASS/FAIL lines, summary, `VERDICT: PASS|FAIL`.
# Side-effects: one mktemp -d sandbox, removed with a `${dir:?}` guard (§11.4.287(C)).
# Dependencies: bash, mktemp, sed, grep. Parses clean under bash -n.
#
# Cross-references: §1.1, §11.4.187(4), §11.4.67, §11.4.201(1),
# §11.4.273(7)(b), §11.4.287(C).
# Guide: docs/scripts/cm_multitrack_bootstrap_idempotent.md
# Exit codes: 0 = every case as required; 1 = a case misbehaved.
#
# Classification: universal (§11.4.17).

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_multitrack_bootstrap_idempotent.sh"
real_engine="${SCRIPT_DIR}/../multitrack"
while [ $# -gt 0 ]; do
    case "$1" in
        --engine-dir) real_engine="$2"; shift 2 ;;
        -h|--help) sed -n '1,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "mutation_test: unknown arg '$1'" >&2; exit 1 ;;
    esac
done
FNAME="multitrack_bootstrap.sh"
src="${real_engine}/${FNAME}"
[ -r "$src" ] && [ -r "$GATE" ] || { echo "❌ mutation_test: BLIND — missing '${src}' or '${GATE}'"; exit 1; }

sandbox="$(mktemp -d "${TMPDIR:-/tmp}/cm_mtbi_mut.XXXXXX")" || { echo "❌ mutation_test: cannot create sandbox"; exit 1; }
cleanup() { [ -n "${sandbox:-}" ] && rm -rf "${sandbox:?}"; }
trap cleanup EXIT

fails=0
run_case() {
    local label="$1" expect="$2" dir="$3" out rc verdict
    out="$(bash "$GATE" --engine-dir "$dir" --quiet 2>&1)"; rc=$?
    verdict="$(printf '%s\n' "$out" | sed -n 's/^VERDICT: //p' | tail -n 1)"
    if [ "$verdict" = "$expect" ]; then
        echo "✅ ${label}: VERDICT: ${verdict} (exit ${rc}) as required"
    else
        echo "❌ ${label}: expected VERDICT: ${expect}, got '${verdict}' (exit ${rc})"; fails=1
    fi
}
mk() { local d="${sandbox}/$1"; mkdir -p "$d"; printf '%s\n' "$d"; }

cp -a "$real_engine" "${sandbox}/pristine"
run_case "C1 pristine engine (control)" PASS "${sandbox}/pristine"

d=$(mk m1_bare_mkdir); sed 's/mkdir -p/mkdir/g' "$src" > "${d}/${FNAME}"
run_case "M1 repeatable creation removed (mkdir -p -> mkdir: second run EEXISTs)" FAIL "$d"

d=$(mk m2_no_noop); sed 's/no-op/noopx/g' "$src" > "${d}/${FNAME}"
run_case "M2 no-op marker removed" FAIL "$d"

d=$(mk m3_no_guard); sed 's/already/alr3ady/g' "$src" > "${d}/${FNAME}"
run_case "M3 existence guard removed (work reapplied unconditionally)" FAIL "$d"

d=$(mk m4_unparsable); { cat "$src"; echo 'if [ -n "$x" ]; then'; } > "${d}/${FNAME}"
run_case "M4 unparsable body (cannot run twice at all)" FAIL "$d"

d=$(mk m5_benign); { cat "$src"; echo '# benign trailing comment'; } > "${d}/${FNAME}"
run_case "M5 benign comment appended (control)" PASS "$d"

d=$(mk m6_empty); : > "${d}/${FNAME}"
run_case "M6 empty bootstrap (needle absent)" BLIND "$d"

d=$(mk m7_missing); : > "${d}/README.md"
run_case "M7 bootstrap missing" BLIND "$d"

echo "----------------------------------------------------------------------"
if [ "$fails" -eq 0 ]; then
    echo "✅ CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT mutation test: PASS — 8/8 cases as required (4 mutants caught, 2 controls, 2 needle cases)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT mutation test: FAIL — see cases above"
echo "VERDICT: FAIL"; exit 1
