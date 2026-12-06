#!/usr/bin/env bash
# cm_claim_reality_ledger_complete_mutation_test.sh — paired §1.1 meta-test for
# cm_claim_reality_ledger_complete.sh (CM-CLAIM-REALITY-LEDGER-COMPLETE, §11.4.266).
#
# Mutation class (§1.1) — the condition is the BIJECTION between the advertised surface and the
# ledger, plus the closed-set typing of each row, so each case builds a scratch root and mutates the
# SUBJECT: drops a row (an unchallenged claim), adds an orphan row, invents a bluff type, points a
# challenge at a path that does not exist. No line of the gate is edited.
#
# Cases
#   G1 complete ledger, 2 advertised capabilities     -> exit 0
#   G2 one advertised capability has NO row           -> exit 1
#   G3 an orphan ledger row (~unadvertised claim)     -> exit 1
#   G4 bluff type outside the closed vocabulary       -> exit 1
#   G5 challenge path does not resolve                -> exit 1
#   G6 ledger absent                                  -> exit 2 (never a silent pass)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.266, §11.4.201(1), docs/scripts/cm_claim_reality_ledger_complete.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CLAIM_LEDGER_GATE_UNDER_TEST:-$HERE/cm_claim_reality_ledger_complete.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_ledger_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }
HDR='| Claim (README badge) | Advertised on | Bluff type | Severity | Challenge (repository path) | Tracker item |
|---|---|---|---|---|---|'
root(){ local d="$1"; mkdir -p "$d/docs" "$d/scripts"; : > "$d/scripts/challenge.sh"
  printf '# Fixture\n![Alpha](https://img.shields.io/badge/alpha-1-green) ![Beta](https://img.shields.io/badge/beta-2-red)\n' > "$d/README.md"; }
run(){ bash "$GATE" --root "$1" --quiet >"$TMP/out" 2>&1; echo $?; }

root "$TMP/g1"
{ echo "# ledger"; echo "$HDR"
  echo "| Alpha | README badge row | coverage-theater | critical | scripts/challenge.sh | - |"
  echo "| Beta | README badge row | green-but-broken | major | scripts/challenge.sh | - |"
} > "$TMP/g1/docs/CLAIM_REALITY_LEDGER.md"
[ "$(run "$TMP/g1")" = 0 ] && ok "G1 complete ledger: PASS" || { bad "G1 expected 0"; sed -n '1,5p' "$TMP/out"; }

root "$TMP/g2"
{ echo "# ledger"; echo "$HDR"
  echo "| Alpha | README badge row | coverage-theater | critical | scripts/challenge.sh | - |"
} > "$TMP/g2/docs/CLAIM_REALITY_LEDGER.md"
[ "$(run "$TMP/g2")" = 1 ] && ok "G2 missing row for an advertised capability: FAIL" || bad "G2 expected 1"

root "$TMP/g3"
{ echo "# ledger"; echo "$HDR"
  echo "| Alpha | README badge row | coverage-theater | critical | scripts/challenge.sh | - |"
  echo "| Beta | README badge row | coverage-theater | critical | scripts/challenge.sh | - |"
  echo "| Gamma | README badge row | coverage-theater | critical | scripts/challenge.sh | - |"
} > "$TMP/g3/docs/CLAIM_REALITY_LEDGER.md"
[ "$(run "$TMP/g3")" = 1 ] && ok "G3 orphan row for an unadvertised capability: FAIL" || bad "G3 expected 1"

root "$TMP/g4"
{ echo "# ledger"; echo "$HDR"
  echo "| Alpha | README badge row | mostly-true | critical | scripts/challenge.sh | - |"
  echo "| Beta | README badge row | green-but-broken | major | scripts/challenge.sh | - |"
} > "$TMP/g4/docs/CLAIM_REALITY_LEDGER.md"
[ "$(run "$TMP/g4")" = 1 ] && ok "G4 invented bluff type: FAIL" || bad "G4 expected 1"

root "$TMP/g5"
{ echo "# ledger"; echo "$HDR"
  echo "| Alpha | README badge row | coverage-theater | critical | scripts/nowhere.sh | - |"
  echo "| Beta | README badge row | green-but-broken | major | scripts/challenge.sh | - |"
} > "$TMP/g5/docs/CLAIM_REALITY_LEDGER.md"
[ "$(run "$TMP/g5")" = 1 ] && ok "G5 unresolvable challenge: FAIL" || bad "G5 expected 1"

root "$TMP/g6"
[ "$(run "$TMP/g6")" = 2 ] && ok "G6 ledger absent: BLIND" || bad "G6 expected 2"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
