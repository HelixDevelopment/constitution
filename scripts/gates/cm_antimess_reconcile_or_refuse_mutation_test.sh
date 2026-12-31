#!/usr/bin/env bash
# cm_antimess_reconcile_or_refuse_mutation_test.sh — §1.1 paired mutation test
# for cm_antimess_reconcile_or_refuse.sh (§11.4.233(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# a row's disposition, dedup key, evidence shape or condition text — in a
# disposable scratch tree (§11.4.84). D43: the mutations change the row DATA the
# gate reads; they never touch decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (two fully-decided rows) PASSES.
#   T2 mutate CONDITION: reconcile_class set to an out-of-set word -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: an `owned-by:` owner that resolves to nothing -> FAILs.
#   T5 mutate CONDITION: an `owned-by:` owner that names a real gate -> PASSes
#      (false-positive guard: a resolvable owner must be accepted).
#   T6 mutate CONDITION: two rows share one dedup key -> FAILs.
#   T7 mutate CONDITION: the evidence shape is a prose tag -> FAILs.
#   T8 mutate CONDITION: desired_condition is the detector's own basename -> FAILs.
#   T9 mutate CONDITION: id plane disagrees with the plane field -> FAILs.
#   T10 SKIP path: no catalogue -> exit 3, never PASS.
#   T11 consumer fixture, NO deferral registry at all: an owner that is a real gate script -> PASSes (rc 0), as before S8.
#   T12 consumer fixture, NO deferral registry and no scripts/gates dir: an auto-safe row -> PASSes (rc 0).
#   T13 a registry that exists but cannot load (symlinked deferrals.d) -> BLIND (rc 2), never PASS.
#   T14 owner resolved only through a deferrals.d fragment row -> PASSes (rc 0); same without the fragment -> FAILs.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_reconcile_or_refuse_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.233(C), §11.4.227(A), cm_antimess_reconcile_or_refuse.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_antimess_reconcile_or_refuse.sh"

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
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-220)"
    fi
}

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/config" "${scratch}/proj/scripts/gates"
    printf '#!/usr/bin/env bash\nexit 0\n' > "${scratch}/proj/scripts/gates/cm_owner_gate.sh"
    chmod +x "${scratch}/proj/scripts/gates/cm_owner_gate.sh"
    cat > "${scratch}/proj/config/antimess_invariants.tsv" << 'EOF'
# test catalogue
INV-G-01	G	the anchor block appears exactly once per carrier	scripts/gates/cm_a.sh	scripts/gates/cm_a_mutation_test.sh	auto-safe	verdict-log
INV-S-01	S	the open-item count never exceeds its ceiling	scripts/gates/cm_b.sh	scripts/gates/cm_b_mutation_test.sh	operator-gated	ratchet-count
EOF
    : > "${scratch}/proj/scripts/gates/gate_ledger_deferrals.tsv"
}

# ---- T1 golden-good ----
mk_fixture
expect_rc 0 "T1 golden-GOOD: two fully-decided rows PASS" --root "${scratch}/proj"

# ---- T2 mutate the CONDITION: out-of-set disposition ----
mk_fixture
sed -i 's/\tauto-safe\t/\twhenever-possible\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T2 mutate CONDITION: reconcile_class outside the closed set FAILs" --root "${scratch}/proj"

# ---- T3 restore ----
mk_fixture
expect_rc 0 "T3 restore -> PASSES again" --root "${scratch}/proj"

# ---- T4 mutate the CONDITION: unresolvable owner ----
mk_fixture
sed -i 's/\tauto-safe\t/\towned-by:CM-NO-SUCH-GATE\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T4 mutate CONDITION: owned-by names a gate that does not exist FAILs" --root "${scratch}/proj"

# ---- T5 false-positive guard: a REAL gate owner is accepted ----
mk_fixture
sed -i 's/\toperator-gated\t/\towned-by:CM-OWNER-GATE\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 0 "T5 false-positive guard: owned-by pointing at a real gate script PASSes" --root "${scratch}/proj"

# ---- T6 mutate the CONDITION: duplicate dedup key ----
mk_fixture
sed -i 's/^INV-S-01/INV-G-01/' "${scratch}/proj/config/antimess_invariants.tsv"
sed -i 's/^INV-G-01\tS\t/INV-G-01\tG\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T6 mutate CONDITION: two rows share one dedup key FAILs" --root "${scratch}/proj"

# ---- T7 mutate the CONDITION: prose evidence tag ----
mk_fixture
sed -i 's/\tverdict-log$/\t"we checked it"/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T7 mutate CONDITION: non-machine-readable evidence shape FAILs" --root "${scratch}/proj"

# ---- T8 mutate the CONDITION: condition restates the detector name ----
mk_fixture
sed -i 's/^\(INV-G-01\tG\t\)[^\t]*/\1cm_a/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T8 mutate CONDITION: desired_condition IS the detector basename FAILs" --root "${scratch}/proj"

# ---- T9 mutate the CONDITION: id plane disagrees with the plane field ----
mk_fixture
sed -i 's/^INV-G-01\tG\t/INV-G-01\tS\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T9 mutate CONDITION: id plane contradicts the plane field FAILs" --root "${scratch}/proj"

# ---- T10 SKIP path ----
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T10 SKIP path: no catalogue -> exit 3, never PASS" --root "${scratch}/empty"

# ---- T11 consumer fixture with NO deferral registry: real-gate owner still resolves (R2-1 regression) ----
mk_fixture
rm -f "${scratch}/proj/scripts/gates/gate_ledger_deferrals.tsv"
sed -i 's/\toperator-gated\t/\towned-by:CM-OWNER-GATE\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 0 "T11 no registry, owner is a real gate script: PASS (as before the loader)" --root "${scratch}/proj"

# ---- T12 consumer with no scripts/gates dir at all and only an auto-safe row ----
rm -rf "${scratch}/proj2"; mkdir -p "${scratch}/proj2/config"
printf 'INV-G-01\tG\tthe anchor block appears exactly once per carrier\tscripts/gates/cm_a.sh\tscripts/gates/cm_a_mutation_test.sh\tauto-safe\tverdict-log\n' > "${scratch}/proj2/config/antimess_invariants.tsv"
expect_rc 0 "T12 no scripts/gates dir, auto-safe row: PASS (as before the loader)" --root "${scratch}/proj2"

# ---- T13 a registry that exists but cannot load is BLIND ----
mk_fixture
mkdir -p "${scratch}/real_d"; ln -s "${scratch}/real_d" "${scratch}/proj/scripts/gates/deferrals.d"
expect_rc 2 "T13 symlinked deferrals.d: BLIND (rc 2), never PASS" --root "${scratch}/proj"

# ---- T14 owner resolved only through a fragment row ----
mk_fixture
sed -i 's/\toperator-gated\t/\towned-by:CM-FRAG-ONLY-OWNER\t/' "${scratch}/proj/config/antimess_invariants.tsv"
expect_rc 1 "T14a owner named only in a fragment, fragment absent: FAIL" --root "${scratch}/proj"
mkdir -p "${scratch}/proj/scripts/gates/deferrals.d"
printf 'CM-FRAG-ONLY-OWNER\tOWED-GATE-9990\tfragment owner\n' > "${scratch}/proj/scripts/gates/deferrals.d/0001.tsv"
expect_rc 0 "T14b same owner resolved via a deferrals.d fragment row: PASS" --root "${scratch}/proj"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
