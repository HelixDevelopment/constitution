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
assert_not_contains "$T/o" "TOKEN-SECRET-123" "F1 no labeler output in report"
assert_not_contains "$T/e" "TOKEN-SECRET-123" "F1 no labeler output on stderr"
assert_file_absent "$THR" "F1 nothing was promoted before: a failed run writes no thresholds file"
assert_eq x "$(jq -r .inputs_fingerprint "$ST")" "F3 a failed run keeps the PREVIOUS inputs fingerprint (the stale trigger is not used up)"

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

# ---- review round 1 (PR 168) ---------------------------------------------------------------------------------------
fp_status() { jq -r .inputs_fingerprint "$ST"; }
good_run() { : > "$SMP"; sample 40 100 yes yes; JEV_MODEL="$1" JEV_CALIBRATE_ALIAS_CMD="$GOODF" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?; }
fail_run() { # fail_run <model> <labeler>
  JEV_MODEL="$1" JEV_CALIBRATE_ALIAS_CMD="$2" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?; }
rm -f "$ST" "$THR"; rm -f "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json "$JEV_EVIDENCE_DIR"/jev-thresholds.[0-9]*.json
# G1 promoted type + failed run, SAME inputs: thresholds untouched (bytes), no backup, no demotion record, status shows the retained state
good_run modelA
assert_eq enforce "$(jq -r .per_type.gate.mode "$THR")" "G1 precondition: gate promoted"
cp "$THR" "$T/thr.g1"; nb="$(ls "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json 2>/dev/null | wc -l)"
JEV_NOW_EPOCH=1700000100 fail_run modelA "$AUTHF"
assert_rc 3 "$rc" "G1 failed run rc 3"
assert_eq "$(cat "$T/thr.g1")" "$(cat "$THR")" "G1 thresholds file byte-identical after a failed run (same inputs)"
assert_eq "$nb" "$(ls "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json 2>/dev/null | wc -l)" "G1 no backup churn"
assert_eq "[]" "$(jq -c .demoted "$ST")" "G1 no demotion recorded"
assert_not_contains "$T/e" "DEMOTED" "G1 no DEMOTED line on stderr"
assert_eq "true enforce" "$(jq -r '"\(.per_type.gate.promoted) \(.per_type.gate.mode)"' "$ST")" "G1 status reports the RETAINED promotion"
fp_good="$(fp_status)"
# G3 the fingerprint recorded by the good run survives a failed run on another model; a retry on a working labeler is then not 'unchanged'
JEV_NOW_EPOCH=1700000200 fail_run modelB "$AUTHF"
assert_eq "$fp_good" "$(fp_status)" "G3 failed run on a CHANGED model keeps the earlier fingerprint"
# G2 inputs CHANGED + failed run: the existing demotion applies (a stale enforce threshold must not run under changed rules)
assert_eq false "$(jq -r .per_type.gate.promoted "$THR")" "G2 changed inputs + failed labeler: demoted to shadow"
assert_eq '["gate"]' "$(jq -c .demoted "$ST")" "G2 demotion recorded"
assert_contains "$T/e" "DEMOTED type 'gate'" "G2 demotion is loud"
# G7 a second failed run when nothing is promoted any more: no rewrite of thresholds, no backup churn
cp "$THR" "$T/thr.g7"; nb="$(ls "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json 2>/dev/null | wc -l)"
JEV_NOW_EPOCH=1700000300 fail_run modelB "$AUTHF"
assert_eq "$(cat "$T/thr.g7")" "$(cat "$THR")" "G7 repeated failed run leaves the (already demoted) thresholds untouched"
assert_eq "$nb" "$(ls "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json 2>/dev/null | wc -l)" "G7 no backup churn on repeat"

# G4 classification from the labeler's own error text only
cls() { # cls <fixture-body> -> cause
  local f="$T/cls-labeler"; printf '#!/usr/bin/env bash\ncat >/dev/null\n%s\nexit 1\n' "$1" > "$f"; chmod +x "$f"
  : > "$SMP"; sample 3 7000 yes yes; rm -f "$ST"
  JEV_CALIBRATE_ALIAS_CMD="$f" bash "$CAL" --now --sample 3 >"$T/o" 2>"$T/e"; jq -r .labeler.cause "$ST"; }
assert_eq unavailable "$(cls 'echo "the credential file at the usual path is described in the docs"')" "G4 prose about a credential file is NOT authentication"
assert_eq unavailable "$(cls 'echo "request exceeded the time limit"')" "G4 a request time limit is unavailable"
assert_eq unavailable "$(cls 'echo "no such model in catalog in region"')" "G4 'in region' prose is not a login"
assert_eq authentication "$(cls 'echo "Failed to authenticate: this login reached its time limit and cannot be renewed. Run auth login"')" "G4 the real expired-login text is authentication"
assert_eq authentication "$(cls 'echo "Failed to authenticate"; head -c 300000 /dev/zero | tr "\\0" "x"')" "G4 an auth error followed by 300 KB of output is still authentication"
assert_eq authentication "$(cls 'head -c 300000 /dev/zero | tr "\\0" "x"; echo; echo "Failed to authenticate"')" "G4 large output followed by an auth error at the tail is authentication"
assert_eq authentication "$(cls 'echo "HTTP 401 Unauthorized" >&2')" "G4 an error on stderr counts"
assert_not_contains "$ST" "Unauthorized" "G4 no labeler text stored"

# G4b the cause is decided by the majority of the failed calls, not by one row
printf '#!/usr/bin/env bash\ncat >/dev/null\nn=$(cat "%s/cnt" 2>/dev/null || echo 0); echo $((n+1)) > "%s/cnt"\n[ "$n" -eq 0 ] && echo "Failed to authenticate"\nexit 1\n' "$T" "$T" > "$T/mixed"; chmod +x "$T/mixed"
: > "$SMP"; sample 6 7500 yes yes; rm -f "$ST" "$T/cnt"
JEV_CALIBRATE_ALIAS_CMD="$T/mixed" bash "$CAL" --now --sample 6 >"$T/o" 2>"$T/e"
assert_eq unavailable "$(jq -r .labeler.cause "$ST")" "G4b one auth-looking call among six unavailable ones: unavailable"

# G5 two types: one fails entirely, the other labels -> NOT labeler-failed (a run that only tallies the last type is wrong)
: > "$SMP"; sample 5 8000 bad yes; for i in 1 2 3; do jq -nc --argjson ts $((8100+i)) '{ts:$ts,question:"q",question_type:"zzz",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95}' >> "$SMP"; done
rm -f "$ST"; JEV_CALIBRATE_ALIAS_CMD="$HALFF" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_rc 0 "$rc" "G5 one type labeled, another fully failed: rc 0"
assert_eq calibrated "$(jq -r .result "$ST")" "G5 result calibrated"
# and the reverse order of the types (the failing type last)
: > "$SMP"; for i in 1 2 3; do jq -nc --argjson ts $((8100+i)) '{ts:$ts,question:"q",question_type:"aaa",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95}' >> "$SMP"; done; sample 5 8000 bad yes
rm -f "$ST"; JEV_CALIBRATE_ALIAS_CMD="$HALFF" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_eq calibrated "$(jq -r .result "$ST")" "G5 same with the failing type sorted last"

# G6 the alias recorded is the alias used
: > "$SMP"; sample 3 9000 yes yes; rm -f "$ST"
JEV_CALIBRATE_ALIAS_CMD="$AUTHF" bash "$CAL" --now --sample 3 --alias myalias >"$T/o" 2>"$T/e"
assert_eq myalias "$(jq -r .labeler.alias "$ST")" "G6 status names the alias that failed"

# H1 (F5) the failure is visible in the banner and the daily report; a normal result prints as before
SD="$(dirname "$CAL")"; BN="$SD/jev-banner.sh"; RP="$SD/jev-report.sh"
: > "$SMP"; sample 3 9500 yes yes; rm -f "$ST"
JEV_CALIBRATE_ALIAS_CMD="$AUTHF" bash "$CAL" --now --sample 3 >/dev/null 2>&1
bash "$BN" >"$T/b.out" 2>"$T/b.err"
assert_contains "$T/b.out" "labeler-failed" "H1 banner names labeler-failed"
assert_contains "$T/b.out" "authentication" "H1 banner names the cause class"
export JEV_REPORT_DIR="$T/reports" JEV_PROJECT_DIR="$T/proj"; mkdir -p "$T/proj"
( cd "$T/proj" && bash "$RP" --no-live-credits >"$T/r.out" 2>"$T/r.err" )
assert_contains "$(ls "$JEV_REPORT_DIR"/jev-report-*.md | head -1)" "labeler-failed" "H1 daily report names labeler-failed"
JEV_CALIBRATE_ALIAS_CMD="$GOODF" bash "$CAL" --now --sample 3 >/dev/null 2>&1
bash "$BN" >"$T/b2.out" 2>/dev/null
assert_not_contains "$T/b2.out" "labeler-failed" "H1 a healthy run prints no labeler-failed text"
# ---- review round 2 (PR 168) ---------------------------------------------------------------------------------------
zsample() { local i; for ((i=0;i<$2;i++)); do jq -nc --argjson ts $(($1+i)) '{ts:$ts,question:"q",question_type:"zzz",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:"yes",confidence:0.95}' >> "$SMP"; done; }
reset_state() { rm -f "$ST" "$THR" "$JEV_EVIDENCE_DIR/jev-thresholds.json"; rm -f "$JEV_CONFIG_DIR"/jev-thresholds.[0-9]*.json "$JEV_EVIDENCE_DIR"/jev-thresholds.[0-9]*.json; }
# N1a promoted type has NO rows in the failed run on a changed model: main demoted it (file rewritten without it)
reset_state; good_run modelA
: > "$SMP"; zsample 100 40
JEV_NOW_EPOCH=1700001000 fail_run modelB "$AUTHF"
assert_rc 3 "$rc" "N1a failed run rc 3"
assert_eq "null" "$(jq -r '.per_type.gate.promoted' "$THR")" "N1a changed model + promoted type without rows in the run: the stale enforce entry is gone"
# N1a2 same via --question-type other
reset_state; good_run modelA; zsample 5000 40
JEV_NOW_EPOCH=1700001100 JEV_MODEL=modelB JEV_CALIBRATE_ALIAS_CMD="$AUTHF" bash "$CAL" --now --sample 100 --question-type zzz >"$T/o" 2>"$T/e"
assert_eq "null" "$(jq -r '.per_type.gate.promoted' "$THR")" "N1a2 --question-type other on a changed model drops the stale enforce entry"
# N1b a promoted per_endpoint-only entry
reset_state; good_run modelA
jq '.per_type.gate.promoted=false | .per_type.gate.mode="shadow" | .per_endpoint={"epA|m1":{gate:{threshold:0.9,n:40,agreement:1,promoted:true,mode:"enforce"}}}' "$THR" > "$T/thr.b" && cp "$T/thr.b" "$THR" && cp "$T/thr.b" "$JEV_EVIDENCE_DIR/jev-thresholds.json"
JEV_NOW_EPOCH=1700001200 fail_run modelB "$AUTHF"
assert_eq "{}" "$(jq -c '.per_endpoint' "$THR")" "N1b changed model: a promoted per_endpoint entry does not survive a failed run"
# N1b2 same inputs: that per_endpoint entry is retained untouched
reset_state; good_run modelA
jq '.per_endpoint={"epA|m1":{gate:{threshold:0.9,n:40,agreement:1,promoted:true,mode:"enforce"}}}' "$THR" > "$T/thr.b" && cp "$T/thr.b" "$THR"; cp "$THR" "$T/thr.b2"
JEV_NOW_EPOCH=1700001250 fail_run modelA "$AUTHF"
assert_eq "$(cat "$T/thr.b2")" "$(cat "$THR")" "N1b2 same inputs: thresholds including per_endpoint untouched"
# N1c model B first seen by a nothing-calibratable run, then a failed run: the thresholds were earned on model A, so they are stale
reset_state; good_run modelA
fp_a="$(fp_status)"
: > "$SMP"; for i in 1 2 3; do jq -nc --argjson ts $((3000+i)) '{ts:$ts,answer:"yes"}' >> "$SMP"; done
JEV_NOW_EPOCH=1700001300 JEV_MODEL=modelB JEV_CALIBRATE_ALIAS_CMD="$GOODF" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_eq nothing-calibratable "$(jq -r .result "$ST")" "N1c precondition: a no-label run recorded"
: > "$SMP"; sample 40 4000 yes yes
JEV_NOW_EPOCH=1700001400 fail_run modelB "$AUTHF"
assert_eq false "$(jq -r '.per_type.gate.promoted' "$THR")" "N1c thresholds earned on model A are demoted once model B is in use, even after a no-label run"
# N2 unreadable thresholds file with unchanged inputs: still a labeler-failed status (so the backoff starts), never exit 2/5
reset_state; good_run modelA
printf 'not json{' > "$THR"; printf 'not json{' > "$JEV_EVIDENCE_DIR/jev-thresholds.json"
JEV_NOW_EPOCH=1700001500 fail_run modelA "$AUTHF"
assert_rc 3 "$rc" "N2 corrupt thresholds + failed labeler: rc 3 (not 2/5)"
assert_eq labeler-failed "$(jq -r .result "$ST")" "N2 status written, so the scheduler backoff can start"
# N4 further real login failures are authentication
for m in 'API Error: 401 {"type":"error","error":{"type":"authentication_error"}}' 'OAuth token revoked' 'Your session has expired. Please log in again'; do
  assert_eq authentication "$(cls "echo '$m'")" "N4 login failure text is authentication: ${m:0:30}"
done
# ---- review round 3 (PR 168) ---------------------------------------------------------------------------------------
# R1 thresholds earned on model A, status LOST; a run on model B finds nothing to label, then a failing labeler: must end shadow
reset_state; good_run modelA
rm -f "$ST"
: > "$SMP"; for i in 1 2 3; do jq -nc --argjson ts $((3000+i)) '{ts:$ts,answer:"yes"}' >> "$SMP"; done
JEV_NOW_EPOCH=1700002000 JEV_MODEL=modelB JEV_CALIBRATE_ALIAS_CMD="$GOODF" bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"
: > "$SMP"; sample 40 4000 yes yes
JEV_NOW_EPOCH=1700002100 fail_run modelB "$AUTHF"
assert_rc 3 "$rc" "R1 failed run rc 3"
assert_eq false "$(jq -r '.per_type.gate.promoted' "$THR")" "R1 status lost + no-label run on model B: thresholds of unknown origin are demoted, not kept"
# R1b an older status WITHOUT any fingerprint: thresholds of unknown origin are not 'current'
reset_state; good_run modelA
jq 'del(.inputs_fingerprint, .thresholds_inputs_fingerprint)' "$ST" > "$T/st.old" && cp "$T/st.old" "$ST"
JEV_NOW_EPOCH=1700002200 fail_run modelA "$AUTHF"
assert_eq false "$(jq -r '.per_type.gate.promoted' "$THR")" "R1b status without a fingerprint: unknown origin, demoted as main does"
# R2 a thresholds entry that is not an object: repaired like main (rc 3, status written)
reset_state; good_run modelA
jq '.per_type.gate="x"' "$THR" > "$T/thr.r2" && cp "$T/thr.r2" "$THR" && cp "$T/thr.r2" "$JEV_EVIDENCE_DIR/jev-thresholds.json"
JEV_NOW_EPOCH=1700002300 fail_run modelA "$AUTHF"
assert_rc 3 "$rc" "R2 per_type entry that is not an object: rc 3 (not 5)"
assert_eq labeler-failed "$(jq -r .result "$ST")" "R2 status written so the backoff can start"
# R3 bare OAuth expiry text
assert_eq authentication "$(cls "echo 'OAuth token has expired'")" "R3 'OAuth token has expired' is authentication"
finish
