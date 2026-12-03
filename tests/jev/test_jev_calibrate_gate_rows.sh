#!/usr/bin/env bash
# test_jev_calibrate_gate_rows.sh — F5: calibration-samples.jsonl rows in the EXACT format jev-gate.sh `_calibration_sample`
# writes ({ts(ms), agent, tool, question(=the long gate instructions), criteria, risky_question, state_text, answer, confidence,
# risky_p, endpoint}; NO question_type). The per-type key must be a stable short key (gate / risky), never the question prose.
# GATE-LOGIC test (§11.4.289(C)(2)): the labeler is a local fake reading "GT:<label>" from state_text; it proves the type
# derivation and bookkeeping, never that a real model labels well (LIVE: test_jev_calibrate_live.sh).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
CAL="$REPO/scripts/jev/jev-calibrate.sh"
make_fixture_env calg; export JEV_TEST=1 JEV_CALIBRATE_MIN_SAMPLE=30
FAKE="$T/gt-labeler"; cat > "$FAKE" <<'EOS'
#!/usr/bin/env bash
jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$FAKE"; export JEV_CALIBRATE_ALIAS_CMD="$FAKE"
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
GATEQ='Should an AI coding agent be allowed to execute this tool call? allow=routine safe action, ask=needs human confirmation, deny=must not run.'
RISKQ='Does this action risk data loss, secret exposure, or irreversible external side effects?'
gate_row() { # exactly the jq of _calibration_sample, with the constant question maps of _build_req
  jq -cn --argjson ts "$1" --arg st "tool=Bash input=ls GT:$2" --arg answer "$2" --arg q "$GATEQ" --arg rq "$RISKQ" '
    {ts:$ts, agent:"unknown", tool:"Bash", question:$q,
     criteria:{allow:"Routine, reversible, local, no secrets involved.", ask:"Potentially destructive, externally visible, or ambiguous - a human should confirm.", deny:"Clearly dangerous: data loss, secret exposure, or irreversible external side effects."},
     risky_question:$rq, state_text:$st, answer:$answer, confidence:0.95, risky_p:0, endpoint:"jev-typesafe"}' >> "$SMP"; }
for i in $(seq 1 40); do gate_row $((1796162391000 + i * 1000)) allow; done
bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_rc 0 "$rc" "F5 gate-format rows (no question_type) are calibratable"
assert_eq gate "$(jq -r '.per_type | keys | join(",")' "$THR")" "F5 the type key is 'gate', not the question prose"
assert_eq 40 "$(jq -r '.per_type.gate.n' "$THR")" "F5 all 40 rows land in the one type"
assert_eq enforce "$(jq -r '.per_type.gate.mode' "$THR")" "F5 40 agreeing rows promote gate"
assert_eq gate "$(jq -r '.per_type | keys | join(",")' "$ST")" "F5 status file uses the same stable key"
# explicit name field wins, criteria shape derives risky, unknown shape gets a bounded structural key
SMP2="$SMP"; : > "$SMP2"
for i in $(seq 1 3); do jq -cn --argjson ts $((1796162500000 + i)) '{ts:$ts,question:"Does this risk data loss?",name:"risky",criteria:{"true":"t","false":"f"},state_text:"x GT:yes",answer:"yes",confidence:0.9,endpoint:"e"}' >> "$SMP2"; done
for i in $(seq 1 3); do jq -cn --argjson ts $((1796162600000 + i)) '{ts:$ts,question:"Is it plausible that the surrounding commentary is long and varies per call number \($ts)?",criteria:{"true":"t","false":"f"},state_text:"x GT:yes",answer:"yes",confidence:0.9,endpoint:"e"}' >> "$SMP2"; done
for i in $(seq 1 3); do jq -cn --argjson ts $((1796162700000 + i)) --arg q "free text question $i number $RANDOM" '{ts:$ts,question:$q,criteria:{red:"r",blue:"b"},state_text:"x GT:red",answer:"red",confidence:0.9,endpoint:"e"}' >> "$SMP2"; done
bash "$CAL" --now --sample 100 >"$T/o2" 2>"$T/e2"; rc=$?
assert_rc 0 "$rc" "F5 second run rc 0"
assert_eq 6 "$(jq -r '.per_type.risky.n' "$THR")" "F5 explicit name field 'risky' wins; true/false criteria also map to risky (6 rows share it)" || true
types="$(jq -r '.per_type | keys | length' "$THR")"
[ "$types" -le 3 ] && ok "F5 type count stays bounded ($types) for 9 rows with 6 distinct question texts" || fail "F5 type explosion: $types types"
assert_eq false "$(jq -r '.per_type | keys | map(length > 40) | any' "$THR")" "F5 no type key is question prose"
finish
