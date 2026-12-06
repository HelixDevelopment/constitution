#!/usr/bin/env bash
# cm_antimess_level_triggered_loop_mutation_test.sh — §1.1 paired mutation test
# for cm_antimess_level_triggered_loop.sh (§11.4.233(B)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# the registry's content and the trigger seams — in a disposable scratch tree
# (§11.4.84). D43: the mutations remove a registry row, a trigger seam or the
# runner itself; they never touch decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (one registry row, runner, cadence seam + pipeline seam)
#      PASSES.
#   T2 mutate CONDITION: the registry keeps only comments (no gate row) FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: the runner script is deleted FAILs.
#   T5 mutate CONDITION: the cadence seam stops invoking the runner -> FAILs
#      (edge-triggered only).
#   T6 mutate CONDITION: the only remaining seam is the pipeline seam, so both
#      classes collapse into ONE seam -> FAILs.
#   T7 mutate CONDITION: the registry file is deleted while the catalogue
#      survives -> FAILs (a control plane with no declared check set).
#   T8 false-positive guard: a non-script mention of the runner (a fixture .txt)
#      is NOT accepted as a cadence seam.
#   T9 SKIP path: neither registry nor catalogue -> exit 3, never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_level_triggered_loop_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.233(B), §11.4.32, cm_antimess_level_triggered_loop.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_antimess_level_triggered_loop.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {  # <expected> <label> [args...]
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-220)"
    fi
}

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/config" "${scratch}/proj/scripts/lib" "${scratch}/proj/scripts/gates"
    cat > "${scratch}/proj/config/antimess_invariants.tsv" << 'EOF'
# test catalogue
INV-R-01	R	a condition stated independently	scripts/gates/cm_x.sh	scripts/gates/cm_x_mutation_test.sh	operator-gated	exit-code
EOF
    cat > "${scratch}/proj/config/constitution_rules_sweep.tsv" << 'EOF'
# test registry
CHECK-ONE	§11.4.32	gate	scripts/gates/cm_x.sh	scripts/gates/cm_x_mutation_test.sh	notes	-
EOF
    printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/scripts/verify-all-constitution-rules.sh"
    chmod +x "${scratch}/proj/scripts/verify-all-constitution-rules.sh"
    printf '#!/usr/bin/env bash\nbash scripts/verify-all-constitution-rules.sh\n' > "${scratch}/proj/scripts/post_update_hook.sh"
    chmod +x "${scratch}/proj/scripts/post_update_hook.sh"
    printf '#!/usr/bin/env bash\nbash scripts/verify-all-constitution-rules.sh\n' > "${scratch}/proj/scripts/lib/constitution_rule_audits.sh"
    chmod +x "${scratch}/proj/scripts/lib/constitution_rule_audits.sh"
}

# ---- T1 golden-good ----
mk_fixture
expect_rc 0 "T1 golden-GOOD: registry + runner + cadence seam + pipeline seam PASSES" --root "${scratch}/proj"

# ---- T2 mutate the CONDITION: the registry declares no gate row ----
mk_fixture
cat > "${scratch}/proj/config/constitution_rules_sweep.tsv" << 'EOF'
# test registry — comments only
EOF
expect_rc 1 "T2 mutate CONDITION: registry with no gate row FAILs" --root "${scratch}/proj"

# ---- T3 restore ----
mk_fixture
expect_rc 0 "T3 restore -> PASSES again" --root "${scratch}/proj"

# ---- T4 mutate the CONDITION: the runner is absent ----
mk_fixture
rm -f "${scratch}/proj/scripts/verify-all-constitution-rules.sh"
expect_rc 1 "T4 mutate CONDITION: runner deleted FAILs" --root "${scratch}/proj"

# ---- T5 mutate the CONDITION: no cadence seam invokes the runner ----
mk_fixture
printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/scripts/post_update_hook.sh"
chmod +x "${scratch}/proj/scripts/post_update_hook.sh"
expect_rc 1 "T5 mutate CONDITION: cadence seam no longer invokes the runner FAILs (edge-triggered only)" --root "${scratch}/proj"

# ---- T6 mutate the CONDITION: only the pipeline seam remains ----
mk_fixture
printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/scripts/post_update_hook.sh"
chmod +x "${scratch}/proj/scripts/post_update_hook.sh"
printf '#!/usr/bin/env bash\nbash scripts/verify-all-constitution-rules.sh\n' > "${scratch}/proj/scripts/lib/constitution_rule_audits.sh"
chmod +x "${scratch}/proj/scripts/lib/constitution_rule_audits.sh"
expect_rc 1 "T6 mutate CONDITION: cadence class collapses into the pipeline seam FAILs (one trigger, not two)" --root "${scratch}/proj"

# ---- T7 mutate the CONDITION: registry gone, catalogue survives ----
mk_fixture
rm -f "${scratch}/proj/config/constitution_rules_sweep.tsv"
expect_rc 1 "T7 mutate CONDITION: registry deleted (catalogue present) FAILs" --root "${scratch}/proj"

# ---- T8 false-positive guard: a non-script mention is not a cadence seam ----
mk_fixture
printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/scripts/post_update_hook.sh"
chmod +x "${scratch}/proj/scripts/post_update_hook.sh"
mkdir -p "${scratch}/proj/scripts/fastcycle/fixtures"
printf 'bash scripts/verify-all-constitution-rules.sh\n' > "${scratch}/proj/scripts/fastcycle/fixtures/baseline.txt"
expect_rc 1 "T8 false-positive guard: a fixture .txt mentioning the runner is NOT a cadence seam -> FAIL (T5 condition still holds)" --root "${scratch}/proj"

# ---- T9 SKIP path ----
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T9 SKIP path: neither registry nor catalogue -> exit 3, never PASS" --root "${scratch}/empty"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
