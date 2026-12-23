#!/usr/bin/env bash
# cm_statemachine_diagram_per_stateful_entity_mutation_test.sh — §1.1 paired mutation test
# for CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY (§11.4.258).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate asserts a real CONDITION: a lifecycle that silently loses a
# declared state, or a document that stops drawing a machine at all, must move
# the verdict.
#
#   C1 GOLDEN-GOOD    unmodified copy -> PASS (0)
#   C2 STATE-LOST     every `ClosedOut` occurrence removed -> FAIL (1)
#   C3 WHOLE-STATE    a state kept only as a substring of a longer word
#                     (`Fixed` -> `FixedByOtherName`) -> FAIL (1)  [whole-token rule]
#   C4 CLASS-WRONG    stateDiagram opener changed to flowchart -> FAIL (1)
#   C5 BLIND          empty inventory -> exit 2
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_statemachine_diagram_per_stateful_entity_mutation_test.sh [--root <project-root>]
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates and removes one mktemp -d sandbox only.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sed, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.258, §11.4.115, §11.4.18, §11.4.287.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every case behaves as asserted. 1 — at least one case diverged.
#
# Classification: universal (§11.4.17).

set -u

GATE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/cm_statemachine_diagram_per_stateful_entity.sh"
MANIFEST_REL="docs/diagrams/STATEMACHINE_MANIFEST.tsv"
DOC_REL="docs/diagrams/lifecycles.md"
src_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) src_root="$2"; shift 2 ;;
        -h|--help) sed -n '1,40p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "mutation_test: unknown arg '$1'" >&2; exit 1 ;;
    esac
done

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  case $1: PASS — $2"; }
bad() { fail=$((fail+1)); echo "  case $1: FAIL — $2"; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?}"; }
trap cleanup EXIT

seed() {
    d="${scratch}/$1"
    mkdir -p "${d}/docs/diagrams"
    cp "${src_root}/${DOC_REL}" "${d}/${DOC_REL}"
    cp "${src_root}/${MANIFEST_REL}" "${d}/${MANIFEST_REL}"
    printf '%s' "$d"
}

echo "CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY mutation test"

d="$(seed c1)"; bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1 && ok C1 "unmodified ground truth PASSes (positive control)" || bad C1 "unmodified ground truth did not PASS"

d="$(seed c2)"; sed -i 's/ClosedOut//g' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C2 "a lifecycle that lost a declared state still PASSed"; else ok C2 "lost declared state FAILs"; fi

d="$(seed c3)"; sed -i 's/\bFixed\b/FixedByOtherName/g' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C3 "a state surviving only as a substring still PASSed"; else ok C3 "substring match does not satisfy a whole state token"; fi

d="$(seed c4)"; sed -i 's/stateDiagram-v2/flowchart TD/' "${d}/${DOC_REL}"   # EVERY opener: the document carries several state diagrams, changing only the first leaves the rest standing
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C4 "a flowchart standing in for a state machine still PASSed"; else ok C4 "wrong diagram class FAILs"; fi

d="$(seed c5)"; printf '# nothing declared\n' > "${d}/${MANIFEST_REL}"
bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && ok C5 "empty inventory is BLIND (exit 2), never a vacuous PASS" || bad C5 "empty inventory returned ${rc}, expected 2"

echo "SUMMARY pass=${pass} fail=${fail}"
[ "$fail" -eq 0 ] || exit 1
exit 0
