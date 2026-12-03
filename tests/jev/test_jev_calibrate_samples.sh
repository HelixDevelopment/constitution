#!/usr/bin/env bash
# test_jev_calibrate_samples.sh — J-04: jev-calibrate.sh consumes calibration-samples.jsonl and writes jev-calibration-status.json.
# GATE-LOGIC test (§11.4.289(C)(2)): the labeler is a local fake that reads "GT:<label>" from state_text; this proves the
# bookkeeping/arithmetic, never that a real model labels well (the LIVE test is test_jev_calibrate_live.sh).
#   S1 hashed-only decisions.jsonl (203041-row shape) + samples file -> calibratable, rc 0, thresholds written
#   S2 hashed-only and NO samples file -> rc 1, 'nothing calibratable' (never labeled blind), status result recorded
#   S3 promotion semantics unchanged: n>=30 and agreement>=0.90 enforce; below min sample stays shadow
#   S4 status file schema + 0600 + watermark
#   S5 demotion is loud (stderr + report + status.demoted)
#   S6 --dry-run writes neither thresholds nor status
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_CAL_OVERRIDE="${JEV_CALIBRATE_UNDER_TEST:-}"   # read before lib_assert scrubs JEV_*
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
CAL="${_CAL_OVERRIDE:-$REPO/scripts/jev/jev-calibrate.sh}"

make_fixture_env cals
export JEV_TEST=1 JEV_CALIBRATE_MIN_SAMPLE=30
FAKE="$T/gt-labeler"; cat > "$FAKE" <<'EOS'
#!/usr/bin/env bash
# gate-logic fake labeler: label = the GT:<x> token inside state_text
jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$FAKE"; export JEV_CALIBRATE_ALIAS_CMD="$FAKE"
DEC="$JEV_STATE_DIR/decisions.jsonl"; SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
for i in $(seq 1 50); do jq -nc --argjson ts $((1000+i)) '{ts:$ts,question:"gate",answer:"yes",confidence:0.9,state_hash:"abc"}' >> "$DEC"; done
sample() { # sample <count> <ts0> <gt> <answer>
  local i; for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $(($2+i)) --arg gt "$3" --arg a "$4" '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:("s GT:"+$gt),answer:$a,confidence:0.95,endpoint:"typesafe"}' >> "$SMP"
  done; }

# S2 first: no samples file
bash "$CAL" --now >"$T/o" 2>"$T/e"; rc=$?
assert_rc 1 "$rc" "S2 hashed-only rows, no samples: rc 1 (never labeled blind)"
assert_contains "$T/e" "nothing calibratable" "S2 reports nothing calibratable"
assert_eq nothing-calibratable "$(jq -r .result "$ST" 2>/dev/null)" "S2 status records result=nothing-calibratable"
assert_file_absent "$THR" "S2 no thresholds written"

# S1/S3/S4
sample 40 2000 yes yes
bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_rc 0 "$rc" "S1 samples file makes rows calibratable (rc 0)"
assert_eq 40 "$(jq -r .per_type.gate.n "$THR")" "S1 40 sample rows labeled for type gate"
assert_eq enforce "$(jq -r .per_type.gate.mode "$THR")" "S3 n>=30 and agreement>=0.90 enforces"
assert_eq calibrated "$(jq -r .result "$ST")" "S4 status result=calibrated"
assert_eq 1 "$(jq -r .version "$ST")" "S4 status version 1"
assert_eq true "$(jq -r .per_type.gate.promoted "$ST")" "S4 status per_type.gate.promoted"
assert_eq 40 "$(jq -r .per_type.gate.n "$ST")" "S4 status per_type.gate.n"
assert_eq 2039 "$(jq -r .samples_watermark_ts "$ST")" "S4 watermark = max sample ts"
assert_eq 1700000000 "$(jq -r .last_run_ts "$ST")" "S4 last_run_ts = deterministic NOW"
assert_eq 1700086400 "$(jq -r .next_due_ts "$ST")" "S4 next_due_ts = last_run + 86400"
assert_eq 600 "$(stat -c %a "$ST")" "S4 status file is 0600"

# S3 below min sample: other type
for i in $(seq 1 5); do jq -nc --argjson ts $((3000+i)) '{ts:$ts,question:"q",question_type:"rare",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95}' >> "$SMP"; done
bash "$CAL" --now --sample 100 >/dev/null 2>&1
assert_eq shadow "$(jq -r .per_type.rare.mode "$THR")" "S3 type below min sample stays shadow"

# S5 demotion: samples where the answer disagrees with the label
: > "$SMP"; sample 40 5000 yes no
bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_rc 0 "$rc" "S5 run rc 0"
assert_contains "$T/e" "DEMOTED type 'gate'" "S5 demotion is loud on stderr"
assert_contains "$T/o" "!!! DEMOTED" "S5 demotion is loud in the report"
assert_eq gate "$(jq -r '.demoted | join(",")' "$ST")" "S5 status.demoted lists the type"

# S6 dry-run
rm -f "$ST"; cp "$THR" "$T/thr.before"
bash "$CAL" --now --dry-run >/dev/null 2>&1
assert_file_absent "$ST" "S6 --dry-run writes no status"
assert_eq "$(cat "$T/thr.before")" "$(cat "$THR")" "S6 --dry-run leaves thresholds untouched"
finish
