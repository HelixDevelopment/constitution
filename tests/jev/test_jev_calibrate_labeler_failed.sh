#!/usr/bin/env bash
# test_jev_calibrate_labeler_failed.sh — jev-calibrate.sh must not report a run in which EVERY label call failed as `calibrated`.
# GATE-LOGIC (unit-class) test, §11.4.289(C)(2): the labelers below are local fixtures that fail or succeed on purpose. They prove
# the bookkeeping (result, exit code, reason, watermark), never that a real labeler works (no live calibration run is made here).
#   F1 every label call fails with an authentication message -> rc 3, result labeler-failed, cause authentication, reason names it,
#      watermark NOT advanced, no secret text in status/thresholds/report
#   F2 every label call fails with no output (unavailable)    -> rc 3, cause unavailable
#   F3 labeler works again after F1                            -> rc 0, calibrated, watermark advances (samples retried)
#   F4 PARTIAL failure (some labels fail, some succeed)        -> rc 0, calibrated, no labeler-failed trace, watermark advances
#   F5 --dry-run with a failing labeler                        -> rc 3, writes nothing
#   F6 first run (no prior status) with a failing labeler      -> watermark 0, not the sample max
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_CAL_OVERRIDE="${JEV_CALIBRATE_UNDER_TEST:-}"   # read before lib_assert scrubs JEV_*
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
CAL="${_CAL_OVERRIDE:-$REPO/scripts/jev/jev-calibrate.sh}"

make_fixture_env labf
export JEV_TEST=1 JEV_CALIBRATE_MIN_SAMPLE=30
AUTHF="$T/labeler-auth"; cat > "$AUTHF" <<'EOS'
#!/usr/bin/env bash
cat >/dev/null
echo "Failed to authenticate: this login reached its time limit. Run auth login. TOKEN-SECRET-123"
exit 1
EOS
DOWNF="$T/labeler-down"; printf '#!/usr/bin/env bash\ncat >/dev/null\nexit 1\n' > "$DOWNF"
GOODF="$T/labeler-good"; cat > "$GOODF" <<'EOS'
#!/usr/bin/env bash
jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
# half the rows fail (GT:bad -> no reply), the rest label correctly
HALFF="$T/labeler-half"; cat > "$HALFF" <<'EOS'
#!/usr/bin/env bash
in="$(cat)"
case "$in" in *GT:bad*) exit 1 ;; esac
printf '%s' "$in" | jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$AUTHF" "$DOWNF" "$GOODF" "$HALFF"
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
sample() { # sample <count> <ts0> <gt> <answer>
  local i; for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $(($2+i)) --arg gt "$3" --arg a "$4" '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:("s GT:"+$gt),answer:$a,confidence:0.95,endpoint:"typesafe"}' >> "$SMP"
  done; }
run_cal() { # run_cal <labeler> [args]
  local l="$1"; shift
  JEV_CALIBRATE_ALIAS_CMD="$l" bash "$CAL" --now --sample 100 "$@" >"$T/o" 2>"$T/e"; rc=$?
}

sample 40 2000 yes yes

# F6 first: no status file yet -> a failed run leaves the watermark at 0
assert_file_absent "$ST" "F6 precondition: no prior status"
run_cal "$AUTHF"
assert_rc 3 "$rc" "F6 first failing run: rc 3"
assert_eq 0 "$(jq -r .samples_watermark_ts "$ST")" "F6 no prior status -> watermark stays 0"

# F1 with a prior watermark (a healthy earlier run)
jq -nc '{version:1,last_run_ts:1,result:"calibrated",floor:0.9,min_sample:30,rows:{total:0,calibratable:0,skipped_uncalibratable:0},per_type:{},demoted:[],samples_watermark_ts:1500,next_due_ts:2,trigger_n:200,inputs_fingerprint:"x"}' > "$ST"
run_cal "$AUTHF"
assert_rc 3 "$rc" "F1 all labels fail (auth): rc 3, not 0"
assert_eq labeler-failed "$(jq -r .result "$ST")" "F1 status result=labeler-failed"
assert_eq authentication "$(jq -r .labeler.cause "$ST")" "F1 cause class=authentication"
assert_eq 40 "$(jq -r .labeler.errors "$ST")" "F1 error count recorded"
assert_eq 1500 "$(jq -r .samples_watermark_ts "$ST")" "F1 watermark NOT advanced (samples stay retryable)"
assert_contains "$ST" "labeler-failed" "F1 status names labeler-failed"
case "$(jq -r .per_type.gate.reason "$ST")" in *labeler-failed*authentication*) ok "F1 per-type reason names the cause";; *) fail "F1 per-type reason: $(jq -r .per_type.gate.reason "$ST")";; esac
assert_contains "$T/e" "labeler-failed" "F1 stderr says labeler-failed"
assert_contains "$T/o" "labeler-failed" "F1 report says labeler-failed"
assert_not_contains "$ST" "TOKEN-SECRET-123" "F1 no labeler output in status"
assert_not_contains "$THR" "TOKEN-SECRET-123" "F1 no labeler output in thresholds"
assert_not_contains "$T/o" "TOKEN-SECRET-123" "F1 no labeler output in report"
assert_not_contains "$T/e" "TOKEN-SECRET-123" "F1 no labeler output on stderr"
assert_eq false "$(jq -r .per_type.gate.promoted "$THR")" "F1 nothing promoted"

# F2 unavailable
run_cal "$DOWNF"
assert_rc 3 "$rc" "F2 all labels fail (no reply): rc 3"
assert_eq unavailable "$(jq -r .labeler.cause "$ST")" "F2 cause class=unavailable"
assert_eq 1500 "$(jq -r .samples_watermark_ts "$ST")" "F2 watermark still not advanced"

# F3 labeler recovered: the same samples are labeled now
run_cal "$GOODF"
assert_rc 0 "$rc" "F3 working labeler: rc 0"
assert_eq calibrated "$(jq -r .result "$ST")" "F3 result=calibrated"
assert_eq 40 "$(jq -r .per_type.gate.n "$ST")" "F3 the retried samples were labeled"
assert_eq 2039 "$(jq -r .samples_watermark_ts "$ST")" "F3 watermark advances after a working run"
assert_eq null "$(jq -c '.labeler // null' "$ST")" "F3 no labeler key on a healthy run"

# F4 partial failure stays a normal calibrated run
: > "$SMP"; sample 20 5000 yes yes; sample 20 5100 bad yes
run_cal "$HALFF"
assert_rc 0 "$rc" "F4 partial failure: rc 0 (unchanged)"
assert_eq calibrated "$(jq -r .result "$ST")" "F4 partial failure: result=calibrated (unchanged)"
assert_eq null "$(jq -c '.labeler // null' "$ST")" "F4 no labeler key on partial failure"
assert_eq "insufficient-sample (20 < 30)" "$(jq -r .per_type.gate.reason "$ST")" "F4 reason text unchanged"
assert_eq 20 "$(jq -r .per_type.gate.n "$ST")" "F4 successes counted"
assert_eq 5119 "$(jq -r .samples_watermark_ts "$ST")" "F4 watermark advances"

# F5 dry-run with a failing labeler: rc 3, nothing written
: > "$SMP"; sample 40 9000 yes yes
rm -f "$ST"; cp "$THR" "$T/thr.before"
run_cal "$AUTHF" --dry-run
assert_rc 3 "$rc" "F5 dry-run + failing labeler: rc 3"
assert_file_absent "$ST" "F5 dry-run writes no status"
assert_eq "$(cat "$T/thr.before")" "$(cat "$THR")" "F5 dry-run leaves thresholds untouched"
finish
