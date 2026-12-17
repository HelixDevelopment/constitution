#!/usr/bin/env bash
# cm_readme_export_sync_mutation_test.sh — §1.1 paired mutation test for
# CM-README-EXPORT-SYNC.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) in a disposable scratch TREE: the
# CONDITION is the mtime relationship between README.md and its exports, so each
# sub-case re-times real files (never rewrites the gate or this repository's own
# README.html/PDF), deletes one export, and declares export disabled. The gate is
# run against the scratch tree each time (D43 — the condition moves, not the
# artefact the gate reads).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_readme_export_sync_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.59 · §11.4.60 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_readme_export_sync.sh · Guide: docs/scripts/cm_readme_export_sync.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_readme_export_sync.sh"
D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

printf '# project\n\nthe markdown\n' > "$D/README.md"
printf '<html>export</html>\n' > "$D/README.html"
printf '%%PDF\n' > "$D/README.pdf"

expect_rc() {                          # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$D" >"$OUT" 2>&1
    rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

expect_rc "T1 golden-GOOD (exports at least as new as the Markdown)" 0 "VERDICT: PASS"

# T2 — the CONDITION: the Markdown advanced past its HTML export
sleep 1
printf '# project\n\nthe markdown moved on\n' > "$D/README.md"
expect_rc "T2 mutation (README.md newer than README.html)" 1 "reason=STALE"

# T3 — restore HTML, but the PDF is the stale one
printf '<html>export</html>\n' > "$D/README.html"
touch -t 202001010000 "$D/README.pdf"
expect_rc "T3 mutation (README.pdf backdated behind README.md)" 1 "reason=STALE"

# T4 — an enabled export that was never produced
rm -f "$D/README.pdf"
expect_rc "T4 mutation (README.pdf absent while export is enabled)" 1 "reason=ABSENT"

# T5 — disabled export is a declared SKIP, never a silent PASS (declared via the guarded test seam: the
# env knob is honoured only under HELIX_TEST_MODE=1, §11.4.201(6)-(8), so a stray `disabled` cannot hide a real FAIL)
printf '%%PDF\n' > "$D/README.pdf"; touch "$D/README.pdf"
HELIX_TEST_MODE=1 CM_README_EXPORT_SYNC_EXPORTS=disabled bash "$gate" --root "$D" >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 3 ] || ! grep -qF 'disabled' "$OUT"; then
    note "T5 export declared disabled INCORRECT rc=${rc} (expected 3 citing 'disabled') — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
else
    note "T5 export declared disabled SKIPs (never a PASS) (rc=3, cited 'disabled')"
fi
# T5b — the SAME ambient value without the test switch must be IGNORED (fail closed: export stays enabled, so the
# freshly-touched siblings PASS instead of being excused as disabled)
CM_README_EXPORT_SYNC_EXPORTS=disabled bash "$gate" --root "$D" >"$OUT" 2>&1
rc=$?
if [ "$rc" -eq 0 ] && ! grep -qF 'disabled' "$OUT"; then
    note "T5b an ambient CM_README_EXPORT_SYNC_EXPORTS=disabled without HELIX_TEST_MODE=1 is IGNORED (rc=0, export still enabled)"
else
    note "T5b an ambient CM_README_EXPORT_SYNC_EXPORTS=disabled STEERED the verdict without the test switch (rc=${rc}) — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
fi
bash "$gate" --root "$D" --exports disabled >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 3 ]; then
    note "T5b explicit --exports disabled INCORRECT rc=${rc} (expected 3)"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
else
    note "T5b explicit --exports disabled behaved as required (rc=3)"
fi

# T6 — no README at all → SKIP, not a vacuous PASS
rm -f "$D/README.md"
expect_rc "T6 no README SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T7 — an unparsable export declaration is BLIND, never a pass
printf '# project\n' > "$D/README.md"
bash "$gate" --root "$D" --exports maybe >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 2 ]; then
    note "T7 unknown export declaration INCORRECT rc=${rc} (expected 2)"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
else
    note "T7 unknown export declaration treated as BLIND (rc=2)"
fi

# T8 — restore → PASS again
touch "$D/README.html" "$D/README.pdf"
expect_rc "T8 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-README-EXPORT-SYNC is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; a stale HTML, a backdated PDF and an absent export each FAIL citing their own reason; a declared-disabled export and a missing README SKIP; an unparsable declaration is BLIND; restore PASSes"
exit 0
