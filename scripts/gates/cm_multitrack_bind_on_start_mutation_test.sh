#!/usr/bin/env bash
# cm_multitrack_bind_on_start_mutation_test.sh — §1.1 paired mutation test for
# CM-MULTITRACK-BIND-ON-START.
#
# Purpose: prove the gate CAN fail by mutating the CONDITION it asserts — the
# bind-on-start contract across the real `multitrack_cwd_hook.sh` and
# `multitrack_resolve_worktree.sh` (D43: the mutation changes the condition, not
# an artefact): no install entry ⇒ the hook is never wired; no PATH install
# target ⇒ nothing can call it; no registry write ⇒ no binding is recorded; no
# conductor exclusion ⇒ the conductor gets displaced into a track worktree.
#
# Usage: cm_multitrack_bind_on_start_mutation_test.sh [--engine-dir <dir>]
# Inputs: --engine-dir (default the sibling ../multitrack).
# Outputs: per-case PASS/FAIL lines, summary, `VERDICT: PASS|FAIL`.
# Side-effects: one mktemp -d sandbox, removed with a `${dir:?}` guard (§11.4.287(C)).
# Dependencies: bash, mktemp, sed, grep. Parses clean under bash -n.
#
# Cross-references: §1.1, §11.4.187(4), §11.4.196(F), §11.4.201(1),
# §11.4.273(7)(b), §11.4.287(C). Guide: docs/scripts/cm_multitrack_bind_on_start.md
# Exit codes: 0 = every case as required; 1 = a case misbehaved.
#
# Classification: universal (§11.4.17).

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_multitrack_bind_on_start.sh"
real_engine="${SCRIPT_DIR}/../multitrack"
while [ $# -gt 0 ]; do
    case "$1" in
        --engine-dir) real_engine="$2"; shift 2 ;;
        -h|--help) sed -n '1,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "mutation_test: unknown arg '$1'" >&2; exit 1 ;;
    esac
done
HOOK="multitrack_cwd_hook.sh"
RES="multitrack_resolve_worktree.sh"
for f in "$HOOK" "$RES"; do
    [ -r "${real_engine}/${f}" ] || { echo "❌ mutation_test: BLIND — missing ${real_engine}/${f}"; exit 1; }
done
[ -r "$GATE" ] || { echo "❌ mutation_test: BLIND — missing ${GATE}"; exit 1; }

sandbox="$(mktemp -d "${TMPDIR:-/tmp}/cm_mtbs_mut.XXXXXX")" || { echo "❌ mutation_test: cannot create sandbox"; exit 1; }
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

d=$(mk m1_no_install); sed 's/--install/--noinstall/g' "${real_engine}/${HOOK}" > "${d}/${HOOK}"; cp "${real_engine}/${RES}" "${d}/${RES}"
run_case "M1 install entry removed (hook can never be wired)" FAIL "$d"

d=$(mk m2_no_path_target); sed 's#\.local/bin#.local/sbin#g' "${real_engine}/${HOOK}" > "${d}/${HOOK}"; cp "${real_engine}/${RES}" "${d}/${RES}"
run_case "M2 PATH install target removed" FAIL "$d"

d=$(mk m3_no_registry); sed 's/registry/r3gistry/g' "${real_engine}/${HOOK}" > "${d}/${HOOK}"; cp "${real_engine}/${RES}" "${d}/${RES}"
run_case "M3 registry write removed (no binding recorded)" FAIL "$d"

d=$(mk m4_no_conductor); cp "${real_engine}/${HOOK}" "${d}/${HOOK}"; sed 's/conductor/c0nductor/g' "${real_engine}/${RES}" > "${d}/${RES}"
run_case "M4 conductor exclusion removed from the resolver" FAIL "$d"

d=$(mk m5_benign); { cat "${real_engine}/${HOOK}"; echo '# benign'; } > "${d}/${HOOK}"; cp "${real_engine}/${RES}" "${d}/${RES}"
run_case "M5 benign comment appended (control)" PASS "$d"

d=$(mk m6_empty_resolver); cp "${real_engine}/${HOOK}" "${d}/${HOOK}"; : > "${d}/${RES}"
run_case "M6 empty resolver (needle absent)" BLIND "$d"

d=$(mk m7_missing_hook); cp "${real_engine}/${RES}" "${d}/${RES}"
run_case "M7 hook file missing" BLIND "$d"

echo "----------------------------------------------------------------------"
if [ "$fails" -eq 0 ]; then
    echo "✅ CM-MULTITRACK-BIND-ON-START mutation test: PASS — 8/8 cases as required (4 mutants caught, 2 controls, 2 needle cases)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ CM-MULTITRACK-BIND-ON-START mutation test: FAIL — see cases above"
echo "VERDICT: FAIL"; exit 1
