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

# Hermetic: the ambient formats switch must not decide any verdict (§11.4.6).
unset DOCS_EXPORT FORMATS_EXPORT_CONF FORMATS_EXPORT_POLICY FORMATS_EXPORT_ROOT

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_readme_export_sync.sh"
D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

printf '# project\n\nthe markdown\n' > "$D/README.md"
printf '<html>export</html>\n' > "$D/README.html"
printf '%%PDF\n' > "$D/README.pdf"
# the fixture repository opts in through the ONE shared switch (docs/context/doc_export.policy, scripts/formats_export_lib.sh)
mkdir -p "$D/docs/context"; printf 'enabled=1\n' > "$D/docs/context/doc_export.policy"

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

# ---- WP-S5: the gate obeys the shared formats_export switch -------------------------------------------------
# S1 switch OFF (no policy, shipped default false) + stale twin => SKIP citing the switch, never PASS, never FAIL
SW="$D/sw"; mkdir -p "$SW"
printf '# p\n' > "$SW/README.md"; printf '<html/>\n' > "$SW/README.html"; printf '%%PDF\n' > "$SW/README.pdf"
touch -t 202001010000 "$SW/README.html" "$SW/README.pdf"
bash "$gate" --root "$SW" >"$OUT" 2>&1; rc=$?
if [ "$rc" -eq 3 ] && grep -qF 'formats_export' "$OUT" && grep -qF 'VERDICT: SKIP' "$OUT"; then
    note "S1 switch off + stale twin SKIPs citing formats_export (rc=3)"
else
    note "S1 switch off + stale twin INCORRECT rc=${rc} (expected 3 citing formats_export) — output:"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
fi
# S2 switch ON by the one-run override + stale twin => FAIL STALE
DOCS_EXPORT=1 bash "$gate" --root "$SW" >"$OUT" 2>&1; rc=$?
if [ "$rc" -eq 1 ] && grep -qF 'reason=STALE' "$OUT"; then note "S2 switch on (DOCS_EXPORT=1) + stale twin FAILs STALE (rc=1)"
else note "S2 INCORRECT rc=${rc} (expected 1 STALE) — output:"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1)); fi
# S3 negative control: DOCS_EXPORT=0 wins over a repository opt-in => SKIP
DOCS_EXPORT=0 bash "$gate" --root "$D" >"$OUT" 2>&1; rc=$?
if [ "$rc" -eq 3 ]; then note "S3 DOCS_EXPORT=0 over a repository opt-in SKIPs (rc=3)"
else note "S3 INCORRECT rc=${rc} (expected 3) — output:"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1)); fi
# S4 switch source unreadable (no env, no policy, conf missing => fail-closed source) => BLIND, never SKIP/PASS
FORMATS_EXPORT_CONF="$D/no-such.conf" bash "$gate" --root "$SW" >"$OUT" 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then note "S4 unreadable switch file is BLIND (rc=2)"
else note "S4 INCORRECT rc=${rc} (expected 2) — output:"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1)); fi
# S5 PAIRED MUTATION: a copy of the gate that ignores the switch (resolves to enabled) must break S1's expectation
MG="$D/mut"; mkdir -p "$MG/scripts/gates" "$MG/scripts/lib" "$MG/config"
cp "$here/../lib/gate_env_override.sh" "$MG/scripts/lib/"; cp "$here/../formats_export_lib.sh" "$MG/scripts/"
cp "$here/../../config/formats_export.conf" "$MG/config/"
sed 's/^\( *\)exports_switch_resolved=.*/\1exports_switch_resolved=enabled/' "$gate" > "$MG/scripts/gates/gate.sh"
if cmp -s "$gate" "$MG/scripts/gates/gate.sh"; then
    note "S5 mutation could not be applied (marker line absent) — the gate does not resolve the switch"; fail_count=$((fail_count + 1))
else
    bash "$MG/scripts/gates/gate.sh" --root "$SW" >"$OUT" 2>&1; rc=$?
    if [ "$rc" -ne 3 ]; then note "S5 mutant (switch ignored) is caught: S1 expectation broken (rc=${rc})"
    else note "S5 mutant (switch ignored) still SKIPs — S1 does not prove the switch is load-bearing"; fail_count=$((fail_count + 1)); fi
fi

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-README-EXPORT-SYNC is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; a stale HTML, a backdated PDF and an absent export each FAIL citing their own reason; a declared-disabled export and a missing README SKIP; an unparsable declaration is BLIND; restore PASSes"
exit 0
