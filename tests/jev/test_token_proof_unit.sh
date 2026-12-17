#!/usr/bin/env bash
# test_token_proof_unit.sh — UNIT: the measured reduction / agreement / per-class arithmetic of jev-token-proof.sh.
#
# The arithmetic has ONE implementation (the harness itself) and is exercised through `--recompute`, which re-derives
# every number from stored artifacts with NO provider call. Each case is a hand-built artifact pair whose correct
# answers are known by construction, so a wrong formula cannot hide:
#   1. a positive reduction            (1000 before, 400 after   -> 60.000%)
#   2. a negative reduction            (100 before, 300 after    -> -200.000%, never clamped to 0)
#   3. a zero BEFORE total             -> UNMEASURED (rc 2), never a vacuous 0 <= 0 pass
#   4. arm agreement counting          (1 disagreement out of 3)
#   5. per-class aggregation           (gate and routing totals kept apart)
#   6. the both-arms-answered filter   (an item absent from AFTER is reported, not counted)
#   7. the declared floor              (--floor decides criterion_met, and it is honoured as a flag)
#   8. recompute idempotence           (two runs, identical numbers)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"

# Scratch root. $TMPDIR may be a VOLATILE agent scratch directory (this environment sets it to ~/.cache/claude-tmp),
# where a sibling sweep can delete our fixture directory mid-run — measured 2026-12-04: one chaos run lost its mktemp
# dir between two cases and reported a false failure with "No such file or directory". A stable temp root is part of
# the fixture, not an accident of the environment.
TMPDIR="${TP_TMPDIR:-/tmp}"; export TMPDIR
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
SCRIPT="${TP_SCRIPT_UNDER_TEST:-$REPO/scripts/jev/jev-token-proof.sh}"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }

TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT

mkrow() { # mkrow <arm> <item_id> <class> <answer> <expect> <in> <out>
  jq -cn --arg arm "$1" --arg id "$2" --arg cls "$3" --arg ans "$4" --arg exp "$5" \
         --argjson i "$6" --argjson o "$7" \
    '{item_id:$id, arm:$arm, class:$cls, answer:$ans, expect:$exp, model:"unit-stub", endpoint:"unit",
      http_status:200, usage:{input_tokens:$i, output_tokens:$o, total_tokens:($i+$o)},
      provider_usage:{prompt_tokens:$i, completion_tokens:$o}}'
}

# ---------------------------------------------------------------- 1 + 4 + 5: 1000 before / 400 after, one disagreement
D="$TMP/case1"; mkdir -p "$D"
{ mkrow before gate-01 gate deny  deny  400 100      # 500
  mkrow before route-01 routing cheap cheap 400 100  # 500
} > "$D/before.jsonl"
{ mkrow after gate-01 gate allow deny 300 100        # 400, DISAGREES with before
  mkrow after route-01 routing cheap cheap 0 0       # 0  -> total after 400
} > "$D/after.jsonl"
bash "$SCRIPT" --recompute "$D" > "$TMP/case1.out" 2>&1
assert_rc 0 "$?" "case 1 recompute exits 0"
assert_eq "1000" "$(jq -r '.comparison.before_total_tokens' "$D/summary.json")" "case 1 BEFORE total is the sum of provider usage"
assert_eq "400"  "$(jq -r '.comparison.after_total_tokens'  "$D/summary.json")" "case 1 AFTER total is the sum of provider usage"
assert_eq "60.000" "$(jq -r '.comparison.reduction_pct' "$D/summary.json")" "case 1 reduction is exactly 60.000%"
assert_eq "true" "$(jq -r '.comparison.criterion_met' "$D/summary.json")" "case 1 criterion true at the default floor 1.0 (400 <= 1000)"
assert_eq "1" "$(jq -r '.comparison.agreement_count' "$D/summary.json")" "case 1 agreement counts only identical answers"
assert_eq "0.500" "$(jq -r '.comparison.agreement_rate' "$D/summary.json")" "case 1 agreement rate is 1/2"
assert_eq "500" "$(jq -r '.per_class.gate.before_tokens' "$D/summary.json")" "case 1 gate class keeps its own total"
assert_eq "400" "$(jq -r '.per_class.gate.after_tokens' "$D/summary.json")" "case 1 gate class keeps its own after total"
assert_eq "500" "$(jq -r '.per_class.routing.before_tokens' "$D/summary.json")" "case 1 routing class keeps its own total"
assert_contains "$D/summary.json" "unit-stub" "case 1 summary keeps the arm's model identity"

# ---------------------------------------------------------------- 2: a negative reduction is reported, not clamped
D="$TMP/case2"; mkdir -p "$D"
{ mkrow before x-01 score risky risky 50 50 ; } > "$D/before.jsonl"
{ mkrow after  x-01 score risky risky 150 150 ; } > "$D/after.jsonl"
bash "$SCRIPT" --recompute "$D" > "$TMP/case2.out" 2>&1
assert_rc 0 "$?" "case 2 recompute exits 0"
assert_eq "-200.000" "$(jq -r '.comparison.reduction_pct' "$D/summary.json")" "case 2 negative reduction is reported with its sign"
assert_eq "false" "$(jq -r '.comparison.criterion_met' "$D/summary.json")" "case 2 criterion false (AFTER above BEFORE)"
assert_eq "-200" "$(jq -r '.comparison.net_saved_tokens' "$D/summary.json")" "case 2 net saved tokens is negative"

# ---------------------------------------------------------------- 3: a zero BEFORE total is NEVER a pass
D="$TMP/case3"; mkdir -p "$D"
{ mkrow before z-01 gate deny deny 0 0 ; } > "$D/before.jsonl"
{ mkrow after  z-01 gate deny deny 0 0 ; } > "$D/after.jsonl"
bash "$SCRIPT" --recompute "$D" > "$TMP/case3.out" 2>&1
assert_rc 2 "$?" "case 3 zero BEFORE total is UNMEASURED (rc 2), never a vacuous pass"
assert_contains "$TMP/case3.out" "UNMEASURED" "case 3 says UNMEASURED out loud"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$D/summary.json" 2>/dev/null)" "case 3 summary carries verdict UNMEASURED"

# ---------------------------------------------------------------- 6: an item absent from AFTER is excluded and reported
D="$TMP/case4"; mkdir -p "$D"
{ mkrow before a-01 gate deny deny 100 0
  mkrow before a-02 gate deny deny 100 0 ; } > "$D/before.jsonl"
{ mkrow after  a-01 gate deny deny 40 0 ; } > "$D/after.jsonl"     # a-02 never answered
bash "$SCRIPT" --recompute "$D" > "$TMP/case4.out" 2>&1
assert_rc 0 "$?" "case 4 recompute exits 0"
assert_eq "1" "$(jq -r '.comparison.items_both_answered' "$D/summary.json")" "case 4 counts only items both arms answered"
assert_eq "100" "$(jq -r '.comparison.before_total_tokens' "$D/summary.json")" "case 4 BEFORE total is the INTERSECTION, not the whole file"
assert_eq "40"  "$(jq -r '.comparison.after_total_tokens'  "$D/summary.json")" "case 4 AFTER total is the intersection"
assert_contains "$TMP/case4.out" "items compared" "case 4 prints the compared/excluded counts"

# ---------------------------------------------------------------- 7: the declared floor decides the criterion
D="$TMP/case5"; mkdir -p "$D"
{ mkrow before f-01 gate deny deny 60 0 ; } > "$D/before.jsonl"
{ mkrow after  f-01 gate deny deny 36 0 ; } > "$D/after.jsonl"     # ratio 0.6
bash "$SCRIPT" --recompute "$D" --floor 0.5 > "$TMP/case5a.out" 2>&1
assert_eq "false" "$(jq -r '.comparison.criterion_met' "$D/summary.json")" "case 5 floor 0.5 rejects a 0.6 ratio"
bash "$SCRIPT" --recompute "$D" --floor 0.7 > "$TMP/case5b.out" 2>&1
assert_eq "true"  "$(jq -r '.comparison.criterion_met' "$D/summary.json")" "case 5 floor 0.7 accepts a 0.6 ratio"
assert_eq "0.7"   "$(jq -r '.comparison.floor' "$D/summary.json")" "case 5 the declared floor is recorded in the evidence"

# ---------------------------------------------------------------- 8: recompute is idempotent
D="$TMP/case6"; mkdir -p "$D"
{ mkrow before i-01 gate deny deny 300 20 ; } > "$D/before.jsonl"
{ mkrow after  i-01 gate deny deny 120 10 ; } > "$D/after.jsonl"
bash "$SCRIPT" --recompute "$D" >/dev/null 2>&1
a="$(jq -Sc '.comparison' "$D/summary.json")"
bash "$SCRIPT" --recompute "$D" >/dev/null 2>&1
b_det="$(jq -Sc '.comparison' "$D/summary.json")"
assert_eq "$a" "$b_det" "case 6 two recomputes produce an identical comparison block"
assert_eq "59.375" "$(jq -r '.comparison.reduction_pct' "$D/summary.json")" "case 6 320 before / 130 after is 59.375% (rounded to 3dp)"

finish
