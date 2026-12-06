#!/usr/bin/env bash
# cm_antimess_invariant_catalogue_mutation_test.sh — paired §1.1 mutation test for
# CM-ANTIMESS-INVARIANT-CATALOGUE (§11.4.233(A)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail; §11.4.115(F) forbids trusting a guard never observed
# failing; §11.4.194(6)(d) forbids relying on the author's own mutation set alone. Every case
# below mutates a CONDITION the catalogue ASSERTS (its inventory of detectors, its id
# uniqueness, its plane coverage, its closed-set values) — never a string planted for the
# gate to grep (D43).
#
#   G0  golden-FALSE: the real catalogue                        -> PASS (0)
#   M1  a row names a GHOST detector                            -> FAIL (1), naming it
#   M2  a row's detector exists but is NOT executable           -> FAIL (1)
#   M3  the same id is used twice                               -> FAIL (1), naming the reuse
#   M4  a plane carries ZERO rows                               -> FAIL (1), naming the plane
#   M5  reconcile_class outside the closed set                  -> FAIL (1)
#   M6  evidence tag outside the closed set                     -> FAIL (1)
#   M7  a row with six fields                                   -> FAIL (1)
#   M8  the catalogue declares zero rows                        -> BLIND (2), never PASS
#   M9  gate mutation: the plane-coverage check is removed      -> the MUTANT returns 0 on M4's
#                                                                 fixture
#   M9b …while the REAL gate FAILs it                           -> 1 (discriminating)
#   M10 gate mutation: the detector-existence check is removed   -> the MUTANT returns 0 on
#                                                                 M1's fixture
#   M11 --help                                                   -> exit 0
#
# ── Usage / Inputs / Outputs / Side-effects ─────────────────────────────────
#   bash scripts/gates/cm_antimess_invariant_catalogue_mutation_test.sh
#   Catalogue fixtures are written under `$(mktemp -d)`; the measured repository is READ for
#   `--repo` (its detectors are real, which is what makes M1's ghost a ghost) and never
#   written. exit 0 = every assertion passed, exit 1 = at least one failed.
#
# ── Dependencies / Cross-references ─────────────────────────────────────────
#   bash, python3, mktemp. Gate under test:
#   scripts/gates/cm_antimess_invariant_catalogue.sh
#   §1.1 · §11.4.115(F) · §11.4.194(6)(d) · §11.4.233(A) · §11.4.201(6)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_antimess_invariant_catalogue.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/amic_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf -- "${tmp:?}"' EXIT

BASE='INV-R-01	R	condition	scripts/gates/cm_hub_engine_no_ownorg_nesting.sh	scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh	auto-safe	exit-code
INV-G-01	G	condition	scripts/gates/cm_anchor_block_integrity.sh	scripts/gates/cm_anchor_block_integrity_mutation_test.sh	auto-safe	verdict-log
INV-S-01	S	condition	scripts/gates/cm_zero_findings_monotone_ratchet.sh	scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh	auto-safe	ratchet-count
INV-P-01	P	condition	scripts/gates/cm_codegraph_single_writer.sh	scripts/gates/cm_codegraph_single_writer_mutation_test.sh	operator-gated	exit-code'
mk() { printf '%s\n%s\n' "$BASE" "$2" >"$tmp/$1.tsv"; }
run() { bash "$gate" --repo "$repo" --config "$1" --quiet >/dev/null 2>&1; echo $?; }

[ "$(run "$repo/config/antimess_invariants.tsv")" -eq 0 ] \
    && ok "G0 golden-FALSE: the real catalogue PASSes" || bad "G0 the real catalogue did not PASS"

mk ghost 'INV-G-02	G	condition	scripts/gates/no_such_detector_here.sh	-x	auto-safe	verdict-log'
[ "$(run "$tmp/ghost.tsv")" -eq 1 ] && ok "M1 a ghost detector FAILs (rc=1)" || bad "M1 ghost gave rc=$(run "$tmp/ghost.tsv"), want 1"
# captured FIRST, then grepped: `| grep -q` closes the pipe early and under `pipefail` the
# gate's SIGPIPE makes the pipeline non-zero even when the needle WAS found.
g_out="$(bash "$gate" --repo "$repo" --config "$tmp/ghost.tsv" --quiet 2>/dev/null)"
printf '%s\n' "$g_out" | grep -q 'does not exist' \
    && ok "M1b the FAIL names the ghost" || bad "M1b the FAIL did not name the ghost"

mk noexec 'INV-G-02	G	condition	config/antimess_invariants.tsv	-x	auto-safe	verdict-log'
[ "$(run "$tmp/noexec.tsv")" -eq 1 ] && ok "M2 a non-executable detector FAILs (rc=1)" || bad "M2 non-executable gave rc=$(run "$tmp/noexec.tsv"), want 1"

mk dup 'INV-G-01	G	condition	scripts/gates/cm_anchor_block_integrity.sh	-x	auto-safe	verdict-log'
[ "$(run "$tmp/dup.tsv")" -eq 1 ] && ok "M3 a reused id FAILs (rc=1)" || bad "M3 reused id gave rc=$(run "$tmp/dup.tsv"), want 1"

printf '%s\n' 'INV-R-01	R	condition	scripts/gates/cm_hub_engine_no_ownorg_nesting.sh	-x	auto-safe	exit-code' >"$tmp/uncovered.tsv"
[ "$(run "$tmp/uncovered.tsv")" -eq 1 ] && ok "M4 an uncovered plane FAILs (rc=1)" || bad "M4 uncovered plane gave rc=$(run "$tmp/uncovered.tsv"), want 1"

mk klass 'INV-G-02	G	condition	scripts/gates/cm_anchor_block_integrity.sh	-x	reconcile-later	verdict-log'
[ "$(run "$tmp/klass.tsv")" -eq 1 ] && ok "M5 a reconcile_class outside the closed set FAILs (rc=1)" || bad "M5 bad class gave rc=$(run "$tmp/klass.tsv"), want 1"

mk evid 'INV-G-02	G	condition	scripts/gates/cm_anchor_block_integrity.sh	-x	auto-safe	vibes'
[ "$(run "$tmp/evid.tsv")" -eq 1 ] && ok "M6 an evidence tag outside the closed set FAILs (rc=1)" || bad "M6 bad evidence gave rc=$(run "$tmp/evid.tsv"), want 1"

mk six 'INV-G-02	G	condition	scripts/gates/cm_anchor_block_integrity.sh	-x	auto-safe'
[ "$(run "$tmp/six.tsv")" -eq 1 ] && ok "M7 a six-field row FAILs (rc=1)" || bad "M7 six-field row gave rc=$(run "$tmp/six.tsv"), want 1"

printf '# only a comment\n' >"$tmp/empty.tsv"
[ "$(run "$tmp/empty.tsv")" -eq 2 ] && ok "M8 a zero-row catalogue reports BLIND (rc=2), never PASS" || bad "M8 zero rows gave rc=$(run "$tmp/empty.tsv"), want 2"

# gate mutation: delete the plane-coverage check → the mutant accepts M4's fixture
sed 's|    for p in PLANES:|    for p in ():|' "$gate" >"$tmp/mut_noplane.sh"
if grep -q 'for p in ():' "$tmp/mut_noplane.sh"; then
    m="$(bash "$tmp/mut_noplane.sh" --repo "$repo" --config "$tmp/uncovered.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M9 the plane-coverage-deleted MUTANT returns 0 on M4's fixture (the check is load-bearing)" \
                  || bad "M9 the mutant gave rc=$m on M4's fixture, want 0"
    [ "$(run "$tmp/uncovered.tsv")" -eq 1 ] && ok "M9b the REAL gate FAILs that same fixture (the suite discriminates)" \
                  || bad "M9b the real gate did not FAIL M4's fixture"
else
    bad "M9 the plane-coverage mutation site was not found (the gate changed shape)"
fi

# gate mutation: delete the detector-existence check → the mutant accepts M1's fixture
# BOTH detector guards are removed at once: the ghost fixture is caught by the existence
# check AND, redundantly, by the executability check (a non-existent path is not executable),
# so deleting only one of them leaves the mutant still FAILing and proves nothing about which
# line is load-bearing.
python3 - "$gate" "$tmp/mut_nofile.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace("""        if detector and not os.path.isfile(dp):
            row_fail.append((n, "detector", f"'{detector}' does not exist in the measured tree"))
        elif detector and not os.access(dp, os.X_OK):
            row_fail.append((n, "detector", f"'{detector}' is not executable, so it cannot decide anything"))""",
              "        pass", 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
if grep -q '^        pass$' "$tmp/mut_nofile.sh"; then
    # A single-site mutant cannot go silently green: the control needle exercises the same
    # validator, so a deleted check makes the needle fail and the mutant reports BLIND (2).
    m="$(bash "$tmp/mut_nofile.sh" --repo "$repo" --config "$tmp/ghost.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M10 the existence-check-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                  || bad "M10 the single-site mutant gave rc=$m, want 2"
    # M10c: remove BOTH the check and the needle and the mutant goes GREEN on the ghost
    # fixture — that is the proof the existence check itself is the load-bearing line.
    python3 - "$gate" "$tmp/mut_nofile_twosite.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace("""        if detector and not os.path.isfile(dp):
            row_fail.append((n, "detector", f"'{detector}' does not exist in the measured tree"))
        elif detector and not os.access(dp, os.X_OK):
            row_fail.append((n, "detector", f"'{detector}' is not executable, so it cannot decide anything"))""",
              "        pass", 1)
t = t.replace('[ "$n_rc" -eq 0 ] || verdict_blind BLIND', ': "needle disabled"', 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut_nofile_twosite.sh" --repo "$repo" --config "$tmp/ghost.tsv" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M10c with BOTH the check and the needle removed the mutant returns 0 on the ghost fixture, so the existence check is load-bearing" \
                  || bad "M10c the two-site mutant gave rc=$m, want 0"
else
    bad "M10 the existence mutation site was not found"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M11 --help exits 0" || bad "M11 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
