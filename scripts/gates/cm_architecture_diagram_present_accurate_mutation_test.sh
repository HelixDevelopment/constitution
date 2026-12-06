#!/usr/bin/env bash
# cm_architecture_diagram_present_accurate_mutation_test.sh — §1.1 paired mutation test
# for CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE (§11.4.258).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is not decoration: each case CHANGES THE CONDITION the gate
# asserts (the diagram document's real content, or the inventory's contents) and
# asserts the gate notices. Nothing here edits the gate itself; an artefact-only
# mutation would prove nothing about the condition.
#
#   C1 GOLDEN-GOOD       unmodified copy of the real document + inventory -> PASS (0)
#   C2 RESTORED-EXIT     the ground truth the mutation removes is GONE      -> FAIL (1)
#   C3 DECORATION-STUB   every edge line removed (isolated nodes only)      -> FAIL (1)
#   C4 PROSE-ONLY        the declared element kept in prose, stripped from
#                        the Mermaid block                                -> FAIL (1)
#   C5 UNGROUNDED        the verification field removed                     -> FAIL (1)
#   C6 BLIND             empty inventory (nothing declared)                 -> exit 2
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_architecture_diagram_present_accurate_mutation_test.sh [--root <project-root>]
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates and removes one mktemp -d sandbox only; the real tree is never written.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, sed, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.258, §11.4.115 (a guard that never fails is
#   unvalidated instrumentation), §11.4.18, §11.4.287 (sandbox deletion).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every case behaves as asserted. 1 — at least one case diverged.
#
# Classification: universal (§11.4.17).

set -u

GATE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/cm_architecture_diagram_present_accurate.sh"
MANIFEST_REL="docs/diagrams/ARCHITECTURE_MANIFEST.tsv"
DOC_REL="docs/diagrams/architecture.md"
src_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) src_root="$2"; shift 2 ;;
        -h|--help) sed -n '1,45p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "mutation_test: unknown arg '$1'" >&2; exit 1 ;;
    esac
done

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  case $1: PASS — $2"; }
bad() { fail=$((fail+1)); echo "  case $1: FAIL — $2"; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?}"; }
trap cleanup EXIT

seed() { # $1 = case dir name; copies the real ground truth in
    d="${scratch}/$1"
    mkdir -p "${d}/docs/diagrams"
    cp "${src_root}/${DOC_REL}" "${d}/${DOC_REL}"
    cp "${src_root}/${MANIFEST_REL}" "${d}/${MANIFEST_REL}"
    printf '%s' "$d"
}

echo "CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE mutation test"

d="$(seed c1)"; bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1 && ok C1 "unmodified ground truth PASSes (positive control)" || bad C1 "unmodified ground truth did not PASS"

d="$(seed c2)"; sed -i '/scripts\/post_update_hook\.sh/d' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C2 "a declared element removed from the diagram still PASSed"; else ok C2 "declared element removed from the diagram FAILs"; fi

d="$(seed c3)"; sed -i -E 's/-->|---|-\.->|==>//g' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C3 "a stub diagram with no edges still PASSed"; else ok C3 "diagram reduced to isolated nodes FAILs"; fi

d="$(seed c4)"; sed -i '/^architecture\t/s/scripts\/update_constitution\.sh/PROSE-ONLY-PLACEHOLDER/' "${d}/${MANIFEST_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C4 "an element drawn nowhere still PASSed"; else ok C4 "element absent from the Mermaid block FAILs even when the inventory keeps it"; fi

d="$(seed c5)"; sed -i '/Status summary/d;/Grounding/d;/Verification record/d' "${d}/${DOC_REL}"
if bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; then bad C5 "an ungrounded diagram still PASSed"; else ok C5 "verification field removed FAILs"; fi

d="$(seed c6)"; printf '# nothing declared\n' > "${d}/${MANIFEST_REL}"
bash "$GATE_SCRIPT" --root "$d" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && ok C6 "empty inventory is BLIND (exit 2), never a vacuous PASS" || bad C6 "empty inventory returned ${rc}, expected 2"

echo "SUMMARY pass=${pass} fail=${fail}"
[ "$fail" -eq 0 ] || exit 1
exit 0
