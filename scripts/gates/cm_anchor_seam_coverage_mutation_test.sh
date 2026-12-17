#!/usr/bin/env bash
# cm_anchor_seam_coverage_mutation_test.sh — paired §1.1 mutation test for
# CM-ANCHOR-SEAM-COVERAGE (v74 / P4).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §1.1 requires every gate to be paired with a mutation that mutates the
# asserted condition and proves the gate now FAILs. This harness mutates a COPY
# of `scripts/gates/anchor_seam_coverage.tsv` (and, where the case needs it, the
# ancillary inputs) and asserts the gate's REAL exit code for each mutant, so a
# gate that silently stopped checking anything is caught here rather than by
# inspection.
#
# ── Cases (each asserts the gate's exit code) ───────────────────────────────
#   A0  golden-good  the real map                                   → 0
#   A1  verdict outside {a,b,c}                                     → 1
#   A2  class a citing a FABRICATED CM- token                       → 1
#   A3  class a citing a FABRICATED path                            → 1
#   A4  class b citing a token whose gate file is absent            → 1
#   A5  class c citing an OWED id absent from the registry           → 1
#   A6  duplicate anchor row                                        → 1
#   A7  anchor with no block-start heading in the canonical file     → 1
#   A8  empty seam field                                            → 1
#   A9  row with no evidence note                                   → 1
#   A10 map that parses to ZERO rows                                → 2 (BLIND)
#   A11 needle that cannot certify (fabricated --needle-token)      → 2 (BLIND)
#   A12 --selftest on the live tree                                 → 0
#   A13 class b with gate AND §1.1 sibling (fixture --gates-dir)     → 0
#   A14 class b whose §1.1 sibling is MISSING (fixture)              → 1
#
# A4's "gate file exists but the §1.1 mutation sibling is missing" face needs a
# gate with no sibling on disk; when the tree holds none the case is reported
# SKIP with that reason rather than silently dropped (§11.4.3).
#
# Usage   : cm_anchor_seam_coverage_mutation_test.sh
# Outputs : one MUTANT line per case, then a SUMMARY line.
# Exit    : 0 every case matched its expected code; 1 otherwise.
# Deps    : bash, awk, grep, mktemp. Read-only w.r.t. the repository (all
#           fixtures live in a mktemp sandbox, never in the tree).
# Xref    : §1.1 · §11.4.201 · §11.4.227(A) · scripts/gates/cm_anchor_seam_coverage.sh
#           docs/scripts/cm_anchor_seam_coverage_mutation_test.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
GATE="$ROOT/scripts/gates/cm_anchor_seam_coverage.sh"
MAP="$ROOT/scripts/gates/anchor_seam_coverage.tsv"

[ -x "$GATE" ] || { echo "MUTANT A0 FAIL gate not executable: $GATE" >&2; exit 1; }
[ -r "$MAP" ] || { echo "MUTANT A0 FAIL map not readable: $MAP" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT

fails=0
case_no=0
expect() {  # expect <id> <want-exit> <got-exit> <label>
    case_no=$((case_no + 1))
    if [ "$2" -eq "$3" ]; then
        echo "MUTANT $1 MATCHED (want=$2 got=$3) $4"
    else
        echo "MUTANT $1 MISMATCHED (want=$2 got=$3) $4"
        fails=$((fails + 1))
    fi
}

run_gate() {  # run_gate <map> [extra args...] → echoes the exit code
    local map="$1"; shift
    bash "$GATE" --map "$map" "$@" >"$TMP/out" 2>"$TMP/err"
    echo $?
}

# ── A0 golden-good: the real map ───────────────────────────────────────────
got="$(run_gate "$MAP")"
expect A0 0 "$got" "real map resolves every row"

# ── mutant builder: copy the real map and apply one sed/edit ──────────────
mutate() {  # mutate <name> <sed-expr> — the mutant MUST differ from the source
    local name="$1" expr="$2"
    sed -E "$expr" "$MAP" > "$TMP/$name.tsv"
    if [ ! -s "$TMP/$name.tsv" ]; then
        echo "MUTANT $name FAIL the mutant file is empty (a broken mutant proves nothing)" >&2
        fails=$((fails + 1)); return 0
    fi
    if cmp -s "$TMP/$name.tsv" "$MAP"; then
        echo "MUTANT $name FAIL the sed expression changed NOTHING (a no-op mutant proves nothing, §11.4.273(6))" >&2
        fails=$((fails + 1))
    fi
}

mutate a1 's/^11\.4\.2\tc\t/11.4.2\tx\t/'
expect A1 1 "$(run_gate "$TMP/a1.tsv")" "verdict outside the closed set"

mutate a2 's/^11\.4\.15\ta\tCM-DOCS-COMPOSITE-SYNC/11.4.15\ta\tCM-FABRICATED-NEEDLE-DO-NOT-USE/'
expect A2 1 "$(run_gate "$TMP/a2.tsv")" "class a citing a fabricated token"

mutate a3 's#^11\.4\.32\ta\tscripts/verify-all-constitution-rules\.sh#11.4.32\ta\tscripts/no-such-enforcement-path.sh#'
expect A3 1 "$(run_gate "$TMP/a3.tsv")" "class a citing a fabricated path"

mutate a4 's/^11\.4\.83\tb\tCM-QA-EVIDENCE-PRESENT-NONEMPTY/11.4.83\tb\tCM-NO-SUCH-GATE-FILE-FABRICATED/'
expect A4 1 "$(run_gate "$TMP/a4.tsv")" "class b citing a token with no gate file"

mutate a5 's/^11\.4\.13\tc\tOWED-GATE-203/11.4.13\tc\tOWED-GATE-999/'
expect A5 1 "$(run_gate "$TMP/a5.tsv")" "class c citing an unregistered OWED id"

# Fixture needle (§11.4.273(6), §11.4.201(7)(c) — the path is part of the
# instrument). Written with an ANSI-C tab, NOT '\t' inside a single-quoted ERE:
# GNU `grep -E` has no `\t` escape (it searched for a literal 't' and matched
# nothing) while GNU `sed -E` does — measured 2026-12-05, the first version of
# this fixture appended ZERO rows and the A6 case "passed" as a false mutant.
{ cat "$MAP"; grep -E "^11\.4\.32"$'\t' "$MAP"; } > "$TMP/a6.tsv"
rows6="$(grep -cE '^11\.4\.' "$TMP/a6.tsv")"
rows_expected="$(( $(grep -cE '^11\.4\.' "$MAP") + 1 ))"
[ "$rows6" -eq "$rows_expected" ] || { echo "MUTANT A6 FAIL fixture did not grow (rows=$rows6 want=$rows_expected) — a no-op mutant is not a mutation" >&2; fails=$((fails + 1)); }
expect A6 1 "$(run_gate "$TMP/a6.tsv")" "duplicate anchor row"

mutate a7 's/^11\.4\.32\ta\t/11.4.999\ta\t/'
expect A7 1 "$(run_gate "$TMP/a7.tsv")" "anchor with no block-start heading"

mutate a8 's/^11\.4\.15\ta\tCM-DOCS-COMPOSITE-SYNC\t/11.4.15\ta\t\t/'
expect A8 1 "$(run_gate "$TMP/a8.tsv")" "empty seam field"

awk -F'\t' 'BEGIN{OFS="\t"} /^11\.4\.29\t/{print $1,$2,$3; next} {print}' "$MAP" > "$TMP/a9.tsv"
expect A9 1 "$(run_gate "$TMP/a9.tsv")" "row without an evidence note"

printf '# only comments\n' > "$TMP/a10.tsv"
expect A10 2 "$(run_gate "$TMP/a10.tsv")" "map parsing to zero rows is BLIND"

expect A11 2 "$(run_gate "$MAP" --needle-token CM-FABRICATED-NEEDLE-DO-NOT-USE)" "an uncertified token needle is BLIND"

bash "$GATE" --selftest >"$TMP/st" 2>&1; got=$?
expect A12 0 "$got" "--selftest certifies the live instruments"

# ── the sibling-missing face (§1.1 pairing), against an EXPLICIT fixture dir ─
# The real tree has no tracked gate lacking its mutation sibling, so the branch
# is exercised on a fixture gates dir supplied with --gates-dir. That override
# is a TEST SEAM only: the gate reports `tracking=waived-fixture` in its summary,
# so such a run can never be mistaken for a real-tree verdict.
FIX="$TMP/fixture-gates"; mkdir -p "$FIX"
printf '# fixture gate\nGATE=CM-FIXTURE-PAIRING-CASE\n' > "$FIX/cm_fixture_pairing_case.sh"
printf '# fixture mutant\n' > "$FIX/cm_fixture_pairing_case_mutation_test.sh"
# a map row citing whichever token the fixture gate carries
fixture_token="$(grep -oE 'CM-[A-Z0-9-]+' "$FIX/cm_fixture_pairing_case.sh" | head -1)"
mutate a13 "s#^11\\.4\\.83\\tb\\t[A-Z0-9-]+#11.4.83\\tb\\t$fixture_token#"
got="$(run_gate "$TMP/a13.tsv" --gates-dir "$FIX")"
expect A13 0 "$got" "class b with BOTH gate and §1.1 sibling present resolves ($fixture_token)"
rm -f "$FIX/cm_fixture_pairing_case_mutation_test.sh"
expect A14 1 "$(run_gate "$TMP/a13.tsv" --gates-dir "$FIX")" "class b whose §1.1 mutation sibling is missing FAILs"

echo "SUMMARY: cases=$case_no mismatched=$fails verdict=$([ "$fails" -eq 0 ] && echo PASS || echo FAIL)"
[ "$fails" -eq 0 ] && exit 0
exit 1
