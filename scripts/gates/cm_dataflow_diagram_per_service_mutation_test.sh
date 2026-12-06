#!/usr/bin/env bash
# cm_dataflow_diagram_per_service_mutation_test.sh — §1.1 paired mutation test
# for CM-DATAFLOW-DIAGRAM-PER-SERVICE (§11.4.258).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate asserts a real CONDITION. Each case mutates the ground truth
# (a service's presence in the flow block, the flow's edges, the verification
# field, or the declared set) and asserts the verdict moves.
#
#   C1 GOLDEN-GOOD   unmodified copy -> PASS (0)
#   C2 SERVICE-GONE  a declared service renamed out of the flow block -> FAIL (1)
#   C3 STUB          edges removed, nodes only -> FAIL (1)
#   C4 UNGROUNDED    verification field removed -> FAIL (1)
#   C5 BLIND         empty inventory -> exit 2
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_dataflow_diagram_per_service_mutation_test.sh [--root <project-root>]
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

GATE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/cm_dataflow_diagram_per_service.sh"
MANIFEST_REL="docs/diagrams/DATAFLOW_MANIFEST.tsv"
DOC_REL="docs/diagrams/data_flow.md"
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

echo "CM-DATAFLOW-DIAGRAM-PER-SERVICE mutation test"

d="$(seed c1)"; bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1 && ok C1 "unmodified ground truth PASSes (positive control)" || bad C1 "unmodified ground truth did not PASS"

d="$(seed c2)"; sed -i 's#scripts/badges#scripts/renamed-away#g' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C2 "a declared service removed from the flow still PASSed"; else ok C2 "service absent from every flow block FAILs"; fi

d="$(seed c3)"; sed -i -E 's/-->|---|-\.->|==>//g' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C3 "an isolated-node diagram still PASSed"; else ok C3 "flow reduced to isolated nodes FAILs"; fi

d="$(seed c4)"; sed -i '/Status summary/d;/Grounding/d;/Verification record/d' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C4 "an ungrounded flow document still PASSed"; else ok C4 "verification field removed FAILs"; fi

d="$(seed c5)"; printf '# nothing declared\n' > "${d}/${MANIFEST_REL}"
bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && ok C5 "empty inventory is BLIND (exit 2), never a vacuous PASS" || bad C5 "empty inventory returned ${rc}, expected 2"

echo "SUMMARY pass=${pass} fail=${fail}"
[ "$fail" -eq 0 ] || exit 1
exit 0
