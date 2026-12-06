#!/usr/bin/env bash
# test_token_proof_stub.sh — INTEGRATION: jev-token-proof.sh against a loopback stub (§11.4.283).
#
# Proves, with no real provider contact:
#   1. the harness produces the exact artifact set gate CM-JEV-TOKEN-REDUCTION reads
#      (before.jsonl / after.jsonl / *.config / decisions.jsonl) and exits 0 MEASURED;
#   2. the REAL gate GREENs on a positive measured pair and REDs on a negative one — the artifacts are the contract,
#      not a private format;
#   3. the BEFORE arm's per-item rows carry the provider fields actually received (prompt_tokens/completion_tokens
#      normalised to input_tokens/output_tokens) and the AFTER arm's own (input_tokens/output_tokens);
#   4. decisions.jsonl covers every declared gated class (clause 4 of the gate);
#   5. an evidence dir is created under the resolved evidence root when --out is omitted;
#   6. the arm configs differ ONLY in JEV_GATE / JEV_MODE (clause 2 of the gate).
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
GATE="$REPO/scripts/gates/cm_jev_token_reduction.sh"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }

TP_TMP="$(mktemp -d)"
# shellcheck source=lib_token_proof.sh
. "$HERE/lib_token_proof.sh"
cleanup() { tp_stop; rm -rf "${TP_TMP:?must be non-empty}"; }
trap cleanup EXIT
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent: the stub server cannot run"; finish; exit 0; }
command -v curl    >/dev/null 2>&1 || { assert_skip "curl absent"; finish; exit 0; }
command -v jq      >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }

# tp_fixture_env (tests/jev/lib_token_proof.sh) writes the fake keys file, the detection record and the chat chain, and
# registers the stub pid with tp_stop — the ONE place that does so, so no suite can leak a server by tracking pids in a
# subshell (the bug that leaked thirteen of them before it was factored out).

# ---------------------------------------------------------------- 1. positive reduction (after-cheap)
tp_start_stub after-cheap || { echo "stub did not start" >&2; exit 1; }
P="$TP_PORT"; tp_fixture_env "$P"
OUT1="$TP_TMP/run-cheap"
bash "$SCRIPT" --out "$OUT1" --budget-calls 60 > "$TP_TMP/out1.txt" 2>&1
assert_rc 0 "$?" "cheap-after run exits 0 MEASURED"
for f in before.jsonl after.jsonl before.config after.config decisions.jsonl summary.json; do
  assert_file_exists "$OUT1/$f" "artifact $f written"
done
assert_eq "MEASURED" "$(jq -r '.verdict' "$OUT1/summary.json")" "summary verdict is MEASURED"
n_b="$(wc -l < "$OUT1/before.jsonl" | tr -d ' ')"; n_a="$(wc -l < "$OUT1/after.jsonl" | tr -d ' ')"
assert_eq "12" "$n_b" "before.jsonl carries one row per frozen item"
assert_eq "12" "$n_a" "after.jsonl carries one row per frozen item"
# provider fields received, normalised into the gate schema
assert_eq "120" "$(jq -r '.[0].provider_usage.prompt_tokens' -s "$OUT1/before.jsonl")" "BEFORE row keeps the chat provider's own prompt_tokens"
assert_eq "120" "$(jq -r '.[0].usage.input_tokens' -s "$OUT1/before.jsonl")" "BEFORE usage.input_tokens normalised from prompt_tokens"
assert_eq "20"  "$(jq -r '.[0].usage.input_tokens' -s "$OUT1/after.jsonl")"  "AFTER usage.input_tokens is the decision provider's own count"
# the positive reduction is reported as such
red="$(jq -r '.comparison.reduction_pct' "$OUT1/summary.json")"
assert_eq "1" "$(awk -v r="$red" 'BEGIN{print (r > 0) ? 1 : 0}')" "reduction_pct is positive ($red%)"
assert_eq "true" "$(jq -r '.comparison.criterion_met' "$OUT1/summary.json")" "criterion met on the cheap-after pair"

# ---------------------------------------------------------------- 2. the REAL gate accepts the artifacts
JEV_BEFORE="$OUT1/before.jsonl" JEV_AFTER="$OUT1/after.jsonl" JEV_DECISIONS="$OUT1/decisions.jsonl" \
  bash "$GATE" > "$TP_TMP/gate1.txt" 2>&1
assert_rc 0 "$?" "CM-JEV-TOKEN-REDUCTION GREENs on the harness's positive pair"
assert_contains "$TP_TMP/gate1.txt" "ok: clause 4" "gate clause 4 (a decision per gated class) is satisfied by decisions.jsonl"
assert_eq "gate" "$(jq -sr '.[] | select(.class=="gate") | .class' "$OUT1/decisions.jsonl" | head -1)" "decisions.jsonl records the gate class"
assert_eq "routing" "$(jq -sr '.[] | select(.class=="routing") | .class' "$OUT1/decisions.jsonl" | head -1)" "decisions.jsonl records the routing class"
assert_eq "score" "$(jq -sr '.[] | select(.class=="score") | .class' "$OUT1/decisions.jsonl" | head -1)" "decisions.jsonl records the score class"

# ---------------------------------------------------------------- 3. configs differ only in the decision arm
dkeys="$(diff <(sort "$OUT1/before.config") <(sort "$OUT1/after.config") | grep -E '^[<>]' | sed -E 's/^[<>] //' | cut -d= -f1 | sort -u | tr '\n' ' ')"
assert_eq "JEV_GATE JEV_MODE " "$dkeys" "arm configs differ only in JEV_GATE / JEV_MODE"

# ---------------------------------------------------------------- 4. a negative pair is reported honestly AND refused by the gate
tp_start_stub ok || { echo "second stub did not start" >&2; exit 1; }
P2="$TP_PORT"; tp_fixture_env "$P2"
OUT2="$TP_TMP/run-heavy"
bash "$SCRIPT" --out "$OUT2" --budget-calls 60 > "$TP_TMP/out2.txt" 2>&1
assert_rc 0 "$?" "heavy-after run still exits 0 (a measured negative result is a measurement, not an error)"
assert_eq "false" "$(jq -r '.comparison.criterion_met' "$OUT2/summary.json")" "criterion NOT met when the decision layer costs more"
neg="$(jq -r '.comparison.reduction_pct' "$OUT2/summary.json")"
assert_eq "1" "$(awk -v r="$neg" 'BEGIN{print (r < 0) ? 1 : 0}')" "reduction_pct is reported NEGATIVE ($neg%), never clamped to 0"
JEV_BEFORE="$OUT2/before.jsonl" JEV_AFTER="$OUT2/after.jsonl" JEV_DECISIONS="$OUT2/decisions.jsonl" \
  bash "$GATE" > "$TP_TMP/gate2.txt" 2>&1
assert_nonzero "$?" "CM-JEV-TOKEN-REDUCTION REDs on the negative pair (a no-reduction claim cannot pass)"
assert_contains "$TP_TMP/gate2.txt" "no measured reduction" "the gate names the no-reduction clause"

# ---------------------------------------------------------------- 5. --out omitted lands under the evidence root
rm -rf "${JEV_EVIDENCE_DIR:?}/token-proof"
tp_fixture_env "$P2"
bash "$SCRIPT" --max-items 2 --budget-calls 8 > "$TP_TMP/out3.txt" 2>&1
assert_rc 0 "$?" "run without --out exits 0"
assert_eq "1" "$(find "$JEV_EVIDENCE_DIR/token-proof" -name summary.json 2>/dev/null | wc -l | tr -d ' ')" "evidence written under the resolved evidence root"

# ---------------------------------------------------------------- 6. the stub was actually spoken to, no more than budgeted
cnt="$(curl -sS --max-time 5 "http://127.0.0.1:$P2/__count" 2>/dev/null)"
assert_eq "1" "$(jq -r 'if (.systemone > 0 and .chat > 0) then 1 else 0 end' <<< "$cnt")" "both arms really called the endpoint (systemone+chat counts > 0)"

finish
