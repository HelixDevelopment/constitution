#!/usr/bin/env bash
# cm_design_doc_provenance_markers_mutation_test.sh — §1.1 paired mutation test
# for cm_design_doc_provenance_markers.sh (§11.4.223).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing (§1.1). Each case mutates the CONDITION — the
# marker on a design document, the registry row, the tree/registry agreement —
# and requires the verdict to move. D43: the mutation adds/removes the real marker
# or the real registry row, never a comment describing one.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD: every document marked, registry tree-verified -> --strict PASS.
#   T2 mutate CONDITION: a marker stripped from a document -> FAIL.
#   T3 restore -> PASS.
#   T4 mutate CONDITION: an [OPEN: id] in the tree that the registry omits -> FAIL
#      (the tree-orphan direction).
#   T5 mutate CONDITION: a registry row naming an id the tree never carries -> FAIL
#      (the registry-GHOST direction — the BOTH-directions rule).
#   T6 mutate CONDITION: a registry row with no owner/state -> FAIL.
#   T7 SKIP: no design area -> rc 3, never PASS.
#   T8 SKIP: no baseline -> rc 3, never PASS.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash cm_design_doc_provenance_markers_mutation_test.sh
#   Creates and removes one mktemp -d sandbox; the real tree is never mutated.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.223, cm_design_doc_provenance_markers.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required. 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_design_doc_provenance_markers.sh"
[ -x "$gate" ] || { echo "MUTATION-TEST: gate not executable: $gate" >&2; exit 1; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-260)"
    fi
}

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/docs/design"
    cat > "${scratch}/proj/docs/design/screen.md" <<'EOF'
# Screen design

The layout is [VERIFIED] from the brand asset. Colour is [DEFAULT — adjustable].
Constraint C-1 is [OPEN: D-004].
EOF
    printf 'D-004\tdocs/design/screen.md\topen\n' > "${scratch}/proj/docs/design/OPEN_ITEMS_REGISTRY.tsv"
    printf '0\n' > "${scratch}/base0.txt"
}

# ---- T1 golden-GOOD
mk_fixture
expect_rc 0 "T1 golden-GOOD: marked document + tree-verified registry -> --strict PASS" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T2 a marker stripped
mk_fixture
printf '# Screen design\n\nNo provenance at all here.\n' > "${scratch}/proj/docs/design/screen.md"
printf '' > "${scratch}/proj/docs/design/OPEN_ITEMS_REGISTRY.tsv"
expect_rc 1 "T2 mutate CONDITION: a document with no provenance marker -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T3 restore
mk_fixture
expect_rc 0 "T3 restore the markers -> PASS again" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T4 tree orphan: an [OPEN: id] the registry omits
mk_fixture
printf 'D-004\tdocs/design/screen.md\topen\n' > "${scratch}/proj/docs/design/OPEN_ITEMS_REGISTRY.tsv"
printf '# Screen design\n\nA constraint is [OPEN: D-009].\n' >> "${scratch}/proj/docs/design/screen.md"
expect_rc 1 "T4 mutate CONDITION: [OPEN: D-009] in the tree but absent from the registry -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T5 registry ghost: a registry row the tree never carries
mk_fixture
printf 'D-004\tdocs/design/screen.md\topen\nD-777\tdocs/design/screen.md\topen\n' > "${scratch}/proj/docs/design/OPEN_ITEMS_REGISTRY.tsv"
expect_rc 1 "T5 mutate CONDITION: a registry GHOST row (D-777) with no tree presence -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T6 a registry row without owner/state
mk_fixture
printf 'D-004\n' > "${scratch}/proj/docs/design/OPEN_ITEMS_REGISTRY.tsv"
expect_rc 1 "T6 mutate CONDITION: a registry row with no owner/state -> FAIL" --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T7 SKIP: no design area
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T7 SKIP: no design area -> rc 3, never PASS" --root "${scratch}/empty" --baseline "${scratch}/base0.txt"

# ---- T8 SKIP: no baseline
mk_fixture
expect_rc 3 "T8 SKIP: no baseline -> rc 3, never PASS" --root "${scratch}/proj" --baseline "${scratch}/nope.txt"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
