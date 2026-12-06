#!/usr/bin/env bash
# cm_antimess_loop_is_a_guard_mutation_test.sh — paired §1.1 mutation test for
# CM-ANTIMESS-LOOP-IS-A-GUARD (§11.4.233(E)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail; §11.4.115(F) forbids trusting a guard never observed
# failing. Each case mutates the CONDITION the gate asserts — whether a declared detector
# names a DISTINCT, EXISTING, EXECUTABLE paired test — never a bare literal (D43).
#
#   G0  golden-FALSE: the real catalogue                    -> PASS (0)
#   M1  a row names a GHOST paired test                     -> FAIL (1), naming it
#   M2  a row names a paired test that is not executable    -> FAIL (1)
#   M3  a row names the DETECTOR ITSELF as its paired test  -> FAIL (1) (the §11.4.249
#                                                              gate=verifier collapse)
#   M4  a row declares an empty paired_test                 -> FAIL (1)
#   M5  the catalogue declares zero rows                    -> BLIND (2), never PASS
#   M6  gate mutation: the self-reference check is removed  -> the MUTANT returns 0 on M3's
#                                                              fixture
#   M6b …while the REAL gate FAILs it                        -> 1
#   M7  gate mutation: the executability check is removed   -> the MUTANT returns 0 on M2's
#                                                              fixture
#   M8  --help                                              -> exit 0
#
# ── Usage / Inputs / Outputs / Side-effects ─────────────────────────────────
#   bash scripts/gates/cm_antimess_loop_is_a_guard_mutation_test.sh
#   Fixtures are written under `$(mktemp -d)`; the measured repository is READ (its real
#   detector and paired-test files are what make a ghost a ghost) and never written.
#   exit 0 = every assertion passed, exit 1 = at least one failed.
#
# ── Dependencies / Cross-references ─────────────────────────────────────────
#   bash, python3, mktemp. Gate under test:
#   scripts/gates/cm_antimess_loop_is_a_guard.sh
#   §1.1 · §11.4.115(F) · §11.4.233(E) · §11.4.249 · §11.4.201(6)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_antimess_loop_is_a_guard.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/amlg_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf -- "${tmp:?}"' EXIT

BASE='INV-R-01	R	condition	scripts/gates/cm_hub_engine_no_ownorg_nesting.sh	scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh	auto-safe	exit-code
INV-G-01	G	condition	scripts/gates/cm_anchor_block_integrity.sh	scripts/gates/cm_anchor_block_integrity_mutation_test.sh	auto-safe	verdict-log
INV-S-01	S	condition	scripts/gates/cm_zero_findings_monotone_ratchet.sh	scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh	auto-safe	ratchet-count
INV-P-01	P	condition	scripts/gates/cm_codegraph_single_writer.sh	scripts/gates/cm_codegraph_single_writer_mutation_test.sh	operator-gated	exit-code'
mk() { printf '%s\n%s\n' "$BASE" "$2" >"$tmp/$1.tsv"; }
run() { bash "$gate" --repo "$repo" --config "$1" --quiet >/dev/null 2>&1; echo $?; }

[ "$(run "$repo/config/antimess_invariants.tsv")" -eq 0 ] \
    && ok "G0 golden-FALSE: the real catalogue PASSes" || bad "G0 the real catalogue did not PASS"

mk ghost 'INV-G-02	G	condition	scripts/gates/cm_anchor_seam_coverage.sh	scripts/gates/absent_paired_test.sh	auto-safe	verdict-log'
[ "$(run "$tmp/ghost.tsv")" -eq 1 ] && ok "M1 a ghost paired test FAILs (rc=1)" || bad "M1 ghost gave rc=$(run "$tmp/ghost.tsv"), want 1"
# captured FIRST, then grepped: `| grep -q` closes the pipe early and under `pipefail` the
# gate's SIGPIPE makes the pipeline non-zero even when the needle WAS found.
g_out="$(bash "$gate" --repo "$repo" --config "$tmp/ghost.tsv" --quiet 2>/dev/null)"
printf '%s\n' "$g_out" | grep -q 'does not exist' \
    && ok "M1b the FAIL names the ghost" || bad "M1b the FAIL did not name the ghost"

mk noexec 'INV-G-02	G	condition	scripts/gates/cm_anchor_seam_coverage.sh	config/antimess_invariants.tsv	auto-safe	verdict-log'
[ "$(run "$tmp/noexec.tsv")" -eq 1 ] && ok "M2 a non-executable paired test FAILs (rc=1)" || bad "M2 non-executable gave rc=$(run "$tmp/noexec.tsv"), want 1"

mk selfref 'INV-G-02	G	condition	scripts/gates/cm_anchor_seam_coverage.sh	scripts/gates/cm_anchor_seam_coverage.sh	auto-safe	verdict-log'
[ "$(run "$tmp/selfref.tsv")" -eq 1 ] && ok "M3 a detector naming ITSELF as its paired test FAILs (rc=1)" || bad "M3 self-reference gave rc=$(run "$tmp/selfref.tsv"), want 1"

mk empty 'INV-G-02	G	condition	scripts/gates/cm_anchor_seam_coverage.sh		auto-safe	verdict-log'
[ "$(run "$tmp/empty.tsv")" -eq 1 ] && ok "M4 an empty paired_test FAILs (rc=1)" || bad "M4 empty paired_test gave rc=$(run "$tmp/empty.tsv"), want 1"

printf '# only a comment\n' >"$tmp/zero.tsv"
[ "$(run "$tmp/zero.tsv")" -eq 2 ] && ok "M5 a zero-row catalogue reports BLIND (rc=2), never PASS" || bad "M5 zero rows gave rc=$(run "$tmp/zero.tsv"), want 2"

sed 's|        if os.path.normpath(paired) == os.path.normpath(detector):|        if False:|' "$gate" >"$tmp/mut_self.sh"
if grep -q 'if False:' "$tmp/mut_self.sh"; then
    # A single-site mutant cannot go silently green: the control needle runs the same
    # validator, so a deleted check makes the needle fail and the mutant reports BLIND (2).
    m="$(bash "$tmp/mut_self.sh" --repo "$repo" --config "$tmp/selfref.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M6 the self-reference-check-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                  || bad "M6 the single-site mutant gave rc=$m, want 2"
    # M6c: remove BOTH the check and the needle → GREEN on M3's fixture, which proves the
    # self-reference check itself is the load-bearing line.
    python3 - "$gate" "$tmp/mut_self_twosite.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace("        if os.path.normpath(paired) == os.path.normpath(detector):", "        if False:", 1)
t = t.replace('[ "$n_rc" -eq 0 ] || verdict_blind BLIND', ': "needle disabled"', 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut_self_twosite.sh" --repo "$repo" --config "$tmp/selfref.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with BOTH the check and the needle removed the mutant returns 0 on M3's fixture, so the self-reference check is load-bearing" \
                  || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run "$tmp/selfref.tsv")" -eq 1 ] && ok "M6b the REAL gate FAILs that same fixture (the suite discriminates)" \
                  || bad "M6b the real gate did not FAIL M3's fixture"
else
    bad "M6 the self-reference mutation site was not found (the gate changed shape)"
fi

sed 's|        if not os.access(pp, os.X_OK):|        if False:|' "$gate" >"$tmp/mut_exec.sh"
if grep -q 'if False:' "$tmp/mut_exec.sh"; then
    m="$(bash "$tmp/mut_exec.sh" --repo "$repo" --config "$tmp/noexec.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M7 the executability-check-deleted MUTANT returns 0 on M2's fixture" \
                  || bad "M7 the mutant gave rc=$m, want 0"
else
    bad "M7 the executability mutation site was not found"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M8 --help exits 0" || bad "M8 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
