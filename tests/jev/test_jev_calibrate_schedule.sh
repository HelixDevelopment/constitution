#!/usr/bin/env bash
# test_jev_calibrate_schedule.sh — J-04 scheduler. GATE-LOGIC test (§11.4.289(C)(2)): systemctl is a logging stub, so this
# proves the installer's decisions and the gates, never that systemd fires the timers (see UNCONFIRMED in the report).
#   T1 default is dry-run: nothing written, systemctl never called
#   T2 --apply writes 6 units, only `systemctl --user` calls (never system scope), enables 3 timers
#   T3 idempotent: second --apply rewrites nothing and issues no daemon-reload
#   T4 --uninstall dry-run by default; --apply removes only managed units, leaves foreign files
#   T5 --run daily skipped (rc 0) when host busy (cpu PSI, mem PSI, load); runs when quiet
#   T6 --run trigger below threshold skips; at >= N runs; watermark prevents re-trigger
#   T7 unit text carries Nice/idle IO and ExecStart pointing at this checkout
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
SCH="$REPO/scripts/jev/jev-calibrate-schedule.sh"
make_fixture_env calsch
export JEV_TEST=1
export JEV_SYSTEMD_USER_DIR="$T/units"; mkdir -p "$T/units"
cat > "$T/sctl" <<'EOS'
#!/usr/bin/env bash
echo "$*" >> "$STUB_LOG/sctl.log"
EOS
chmod +x "$T/sctl"; export JEV_SYSTEMCTL="$T/sctl"

bash "$SCH" >"$T/o" 2>&1; rc=$?
assert_rc 0 "$rc" "T1 default run rc 0"
assert_eq 0 "$(ls "$T/units" | wc -l)" "T1 dry-run wrote no units"
assert_file_absent "$STUB_LOG/sctl.log" "T1 dry-run never called systemctl"
assert_contains "$T/o" "would write" "T1 dry-run says what it would do"

bash "$SCH" --apply >"$T/o" 2>&1; rc=$?
assert_rc 0 "$rc" "T2 --apply rc 0"
assert_eq 8 "$(ls "$T/units" | wc -l)" "T2 eight unit files written (4 services + 4 timers, incl. the §11.4.285 stale trigger)"
assert_eq 0 "$(grep -vc '^--user ' "$STUB_LOG/sctl.log")" "T2 every systemctl call is --user scope"
assert_eq 4 "$(grep -c '^--user enable --now jev-calibrate.*timer' "$STUB_LOG/sctl.log")" "T2 four timers enabled (daily, weekly, sample-trigger, stale-inputs)"
assert_contains "$T/units/jev-calibrate.service" "Nice=19" "T7 Nice=19"
assert_contains "$T/units/jev-calibrate.service" "IOSchedulingClass=idle" "T7 idle IO class"
assert_contains "$T/units/jev-calibrate.service" "$REPO/scripts/jev/jev-calibrate-schedule.sh --run daily" "T7 ExecStart points at this checkout"
assert_contains "$T/units/jev-calibrate-trigger.timer" "OnUnitActiveSec=15min" "T7 trigger timer cadence"

: > "$STUB_LOG/sctl.log"; bash "$SCH" --apply >"$T/o" 2>&1
assert_eq 0 "$(grep -c daemon-reload "$STUB_LOG/sctl.log")" "T3 idempotent: no daemon-reload when unchanged"
assert_contains "$T/o" "unchanged:" "T3 reports unchanged"

echo "foreign" > "$T/units/other.service"
echo "# not ours" > "$T/units/jev-calibrate-weekly.timer.keep"
bash "$SCH" --uninstall >"$T/o" 2>&1
assert_eq 10 "$(ls "$T/units" | wc -l)" "T4 uninstall dry-run removes nothing (8 managed + 2 foreign)"
bash "$SCH" --uninstall --apply >"$T/o" 2>&1
assert_file_exists "$T/units/other.service" "T4 foreign unit untouched"
assert_file_absent "$T/units/jev-calibrate.timer" "T4 our unit removed"

# T5 host-load gate
printf 'some avg10=42.00 avg60=1 avg300=1 total=1\nfull avg10=0 avg60=0 avg300=0 total=0\n' > "$T/psi_cpu_busy"
printf 'some avg10=0.00 avg60=0 avg300=0 total=0\n' > "$T/psi_quiet"
echo "0.10 0.10 0.10 1/1 1" > "$T/load_quiet"
export JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_quiet" JEV_NPROC=8
FAKECAL="$T/fakecal"; : > "$T/fakecal.log"
export JEV_CALIBRATE_ALIAS_CMD="$T/nolabel"
# replace jev-calibrate via PATH-independent seam: count invocations through a wrapper dir copy
WR="$T/wrap"; mkdir -p "$WR"; cp "$REPO/scripts/jev/"*.sh "$WR/"; cp -r "$REPO/scripts/jev/systemd" "$WR/"
printf '#!/usr/bin/env bash\necho "called $*" >> "%s"\n' "$T/fakecal.log" > "$WR/jev-calibrate.sh"
SCHW="$WR/jev-calibrate-schedule.sh"
export JEV_PSI_CPU_FILE="$T/psi_cpu_busy"
bash "$SCHW" --run daily >"$T/o" 2>&1; rc=$?
assert_rc 0 "$rc" "T5 busy cpu PSI: rc 0 (skip is not a failure)"
assert_eq 0 "$(wc -l < "$T/fakecal.log")" "T5 busy cpu PSI: calibration NOT run"
assert_contains "$T/o" "cpu-psi-avg10=42.00" "T5 skip reports its reason"
export JEV_PSI_CPU_FILE="$T/psi_quiet"; printf 'some avg10=9.00 avg60=0 avg300=0 total=0\n' > "$T/psi_mem_busy"; export JEV_PSI_MEM_FILE="$T/psi_mem_busy"
bash "$SCHW" --run daily >"$T/o" 2>&1
assert_contains "$T/o" "mem-psi-avg10=9.00" "T5 busy memory PSI skips"
export JEV_PSI_MEM_FILE="$T/psi_quiet"; echo "30.0 1 1 1/1 1" > "$T/load_busy"; export JEV_LOADAVG_FILE="$T/load_busy"
bash "$SCHW" --run daily >"$T/o" 2>&1
assert_contains "$T/o" "load1=30.0" "T5 busy load average skips"
export JEV_LOADAVG_FILE="$T/load_quiet"
bash "$SCHW" --run daily >"$T/o" 2>&1; rc=$?
assert_rc 0 "$rc" "T5 quiet host: rc 0"
assert_contains "$T/fakecal.log" "called --now" "T5 quiet host: calibration runs"
bash "$SCHW" --run weekly >/dev/null 2>&1
assert_contains "$T/fakecal.log" "--now --sample 200" "T5 weekly uses the larger sample"

# T6 sample-size trigger
: > "$T/fakecal.log"; SMP="$JEV_STATE_DIR/calibration-samples.jsonl"
for i in $(seq 1 199); do jq -nc --argjson ts $((1000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 0 "$(wc -l < "$T/fakecal.log")" "T6 199 new < 200: no run"
jq -nc '{ts:1300,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"
bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 1 "$(wc -l < "$T/fakecal.log")" "T6 200 new: calibration runs"
jq -nc '{version:1,samples_watermark_ts:1300}' > "$JEV_STATE_DIR/jev-calibration-status.json"
: > "$T/fakecal.log"; bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 0 "$(wc -l < "$T/fakecal.log")" "T6 watermark advanced: no re-trigger"
# T6b (F2, review 2026-12-03): the trigger reads line by line (fromjson?) with the calibrator's OWN row selection (shared
# lib_calibrate_rows.sh), so ONE truncated tail/malformed line never makes it undercount and never stops the trigger.
rm -f "$JEV_STATE_DIR/jev-calibration-status.json"; : > "$SMP"; : > "$T/fakecal.log"
for i in $(seq 1 100); do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
printf '{"ts":2150,"question":"q","criteria":{"a":"b"},"state_te' >> "$SMP"; printf '\n' >> "$SMP"   # a truncated line in the MIDDLE
for i in $(seq 101 200); do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
printf '{"ts":2999,"question":"q","crit' >> "$SMP"   # and a truncated TAIL (no newline: the gate writes detached)
bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 1 "$(wc -l < "$T/fakecal.log")" "T6b 200 valid rows + a truncated middle line + a truncated tail: trigger STILL fires (F2)"
# T6c: the scheduler counts EXACTLY the rows the calibrator treats as calibratable (one selection implementation)
: > "$SMP"
jq -nc '{ts:3001,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"                       # calibratable
jq -nc '{ts:3002,question:"q",criteria:{a:"b"},state_text:"   ",answer:"a",confidence:0.9}' >> "$SMP"                     # blank state_text: NOT
jq -nc '{ts:3003,question:"q",criteria:{a:"b"},state_text:"s",confidence:0.9}' >> "$SMP"                                  # no answer: NOT (old scheduler counted it)
jq -nc '{ts:3004,question:"q",criteria:{},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"                             # empty criteria: NOT
jq -nc '{ts:"1970-01-01T01:00:00Z",question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"     # ISO ts = 3600: calibratable, newer than wm 0
printf 'not json at all\n' >> "$SMP"
. "$REPO/scripts/jev/lib_calibrate_rows.sh"
assert_eq 2 "$(jev_cal_new_count "$SMP" 0)" "T6c shared helper counts exactly the calibratable rows (2 of 6 lines)"
printf '#!/usr/bin/env bash\ncat >/dev/null\n' > "$T/nolabel"; chmod +x "$T/nolabel"
JEV_CALIBRATE_ALIAS_CMD="$T/nolabel" bash "$REPO/scripts/jev/jev-calibrate.sh" --now --dry-run >"$T/cal.o" 2>"$T/cal.e"
assert_contains "$T/cal.o" "rows skipped as uncalibratable: 4 of 6" "T6c the REAL calibrator reports the same split (2 calibratable, 4 skipped of 6 lines) as the scheduler's helper"
export JEV_CALIBRATE_TRIGGER_N=2; : > "$T/fakecal.log"; bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 1 "$(wc -l < "$T/fakecal.log")" "T6c trigger fires at exactly N=2 calibratable rows"
export JEV_CALIBRATE_TRIGGER_N=3; : > "$T/fakecal.log"; bash "$SCHW" --run trigger >"$T/o" 2>&1
assert_eq 0 "$(wc -l < "$T/fakecal.log")" "T6c trigger does NOT fire at N=3 (the 3 non-calibratable rows are not counted: no divergence from the calibrator)"
unset JEV_CALIBRATE_TRIGGER_N
# T6d paired mutation (F2): put the OLD selection back into a COPY of the scheduler (whole-file jq, no fromjson?, own row rules);
# the T6b scenario (valid + truncated lines) MUST then fail to fire, i.e. T6b is genuinely load-bearing.
MUT="$T/wrapmut"; mkdir -p "$MUT"; cp "$WR"/*.sh "$MUT/"; cp -r "$WR/systemd" "$MUT/"
python3 - "$MUT/jev-calibrate-schedule.sh" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
old='jev_cal_new_count "$f" "${wm:-0}"'
assert old in s
new="""jq -r --argjson wm "${wm:-0}" 'select((.question|type)=="string" and (.criteria|type)=="object" and (.state_text|type)=="string") | ((.ts // 0) | if type=="string" then (try fromdateiso8601 catch 0) else floor end) | select(. > $wm)' "$f" 2>/dev/null | grep -c . || true"""
open(p,'w').write(s.replace(old,new))
PY
printf '#!/usr/bin/env bash\necho "called $*" >> "%s"\n' "$T/fakecal.log" > "$MUT/jev-calibrate.sh"
rm -f "$JEV_STATE_DIR/jev-calibration-status.json"; : > "$SMP"; : > "$T/fakecal.log"
for i in $(seq 1 100); do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
printf '{"ts":2150,"question":"q","criteria":{"a":"b"},"state_te\n' >> "$SMP"
for i in $(seq 101 200); do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
bash "$MUT/jev-calibrate-schedule.sh" --run trigger >"$T/o" 2>&1
assert_eq 0 "$(wc -l < "$T/fakecal.log")" "T6d MUTANT (old whole-file jq selection) does NOT fire on the T6b data (so T6b detects the old defect)"
# T7 (surviving mutant M3, round-1 review): the WATERMARK contract between the REAL calibrator (writes samples_watermark_ts) and the REAL
# scheduler (counts rows newer than it). Scenario with TRIGGER_N=1: fire on 4 new rows; NOT again with 0 new rows; fire on 1 new row; NOT
# on a row whose ts EQUALS the watermark. Verdict string = fired? per step, expected "1 0 1 0". Each mutant must give a different string.
SCEN_ST="$JEV_STATE_DIR/jev-calibration-status.json"
wm_scenario() { # wm_scenario <script dir> -> prints the 4 fired flags
  local d="$1" out="" n now
  rm -f "$SCEN_ST" "$JEV_CONFIG_DIR"/jev-thresholds*.json "$JEV_EVIDENCE_DIR"/jev-thresholds*.json; : > "$SMP"
  for i in 1 2 3 4; do jq -nc --argjson ts $((5000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
  step() { n=$1; JEV_CALIBRATE_TRIGGER_N=1 JEV_NOW_EPOCH=$n bash "$d/jev-calibrate-schedule.sh" --run trigger >/dev/null 2>&1; [ "$(jq -r '.last_run_ts // 0' "$SCEN_ST" 2>/dev/null)" = "$n" ] && echo 1 || echo 0; }
  out="$(step 7001)"                                                                                                         # 4 new rows: fires
  out="$out $(step 7002)"                                                                                                    # 0 new rows: must NOT fire
  jq -nc '{ts:5005,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; out="$out $(step 7003)"   # 1 new row: fires
  jq -nc '{ts:5005,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; out="$out $(step 7004)"   # ts == watermark: NOT new
  printf '%s' "$out"
}
# the watermark only advances after a run in which at least one label call worked (an all-failed run is labeler-failed and keeps it);
# this fixture is a gate-logic labeler that always answers, so the watermark contract itself is what is tested
printf '#!/usr/bin/env bash\ncat >/dev/null\necho '"'"'{"label":"a"}'"'"'\n' > "$T/oklabel"; chmod +x "$T/oklabel"
export JEV_CALIBRATE_ALIAS_CMD="$T/oklabel"
assert_eq "1 0 1 0" "$(wm_scenario "$REPO/scripts/jev")" "T7 watermark contract: fire on new rows, not on 0 new, fire on 1 new, not on ts == watermark"
assert_eq 5005 "$(jq -r '.samples_watermark_ts' "$SCEN_ST")" "T7 the calibrator's watermark is the MAX calibratable sample ts (5005)"
wm_mut() { # wm_mut <name> <file> <old> <new>
  local d="$T/wm_$1"; mkdir -p "$d"; cp "$REPO/scripts/jev/"*.sh "$d/"
  python3 - "$d/$2" "$3" "$4" <<'PY' || { fail "T7 mutant $1: target text not found in $2 (no-op mutant)"; return 0; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PY
  local got; got="$(wm_scenario "$d")"
  assert_ne "1 0 1 0" "$got" "T7 mutant $1 is KILLED (scenario gave [$got])"
}
wm_mut sched-gte           lib_calibrate_rows.sh '$1 + 0 > wm + 0' '$1 + 0 >= wm + 0'
wm_mut sched-wrong-key     jev-calibrate-schedule.sh '.samples_watermark_ts // 0' '.watermark // 0'
wm_mut cal-watermark-min   jev-calibrate.sh 'cut -f1 | sort -n | tail -1' 'cut -f1 | sort -n | head -1'
wm_mut cal-watermark-unset jev-calibrate.sh '[ -z "$_wm" ] || SAMPLES_WM="$_wm"' ': # mutant: watermark never advanced'
wm_mut sched-ignores-wm    jev-calibrate-schedule.sh 'jev_cal_new_count "$f" "${wm:-0}"' 'jev_cal_new_count "$f" 0'

# T8 (PR 168 review F1): an ALL-FAILED labeler keeps the watermark, so without a back-off the trigger and stale timers would re-run the
# whole failing calibration on EVERY tick. Gate-logic fixture labeler that fails and counts its calls.
printf '#!/usr/bin/env bash\ncat >/dev/null\necho x >> "%s"\nexit 1\n' "$T/failcalls" > "$T/faillabel"; chmod +x "$T/faillabel"
t8_calls() { wc -l < "$T/failcalls" 2>/dev/null || echo 0; }
rm -f "$SCEN_ST" "$T/failcalls"; : > "$T/failcalls"; : > "$SMP"
for i in 1 2 3 4; do jq -nc --argjson ts $((6000+i)) '{ts:$ts,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' >> "$SMP"; done
export JEV_CALIBRATE_ALIAS_CMD="$T/faillabel" JEV_CALIBRATE_TRIGGER_N=1
tick() { JEV_NOW_EPOCH=$2 bash "$SCH" --run "$1" >"$T/t8.o" 2>&1; echo $?; }   # tick <kind> <epoch> -> rc
assert_eq 3 "$(tick trigger 8000)" "T8 first trigger run fails (rc 3, labeler-failed)"
c1="$(t8_calls)"; assert_ne 0 "$c1" "T8 the first run did call the labeler"
assert_eq labeler-failed "$(jq -r .result "$SCEN_ST")" "T8 status records labeler-failed"
assert_eq 0 "$(tick trigger 8900)" "T8 next trigger tick (15 min later) is skipped, rc 0"
assert_eq 0 "$(tick stale 9800)" "T8 a stale tick inside the back-off is skipped, rc 0"
assert_eq "$c1" "$(t8_calls)" "T8 no new label calls inside the back-off window (no retry storm)"
assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "labeler-failed-backoff" "T8 the skip is logged with its reason"
assert_eq 3 "$(tick daily 10000)" "T8 the daily run still retries inside the window"
c2="$(t8_calls)"; assert_ne "$c1" "$c2" "T8 the daily retry did call the labeler"
assert_eq 3 "$(tick trigger $((10000 + 21600)))" "T8 after the back-off the trigger retries"
assert_ne "$c2" "$(t8_calls)" "T8 and calls the labeler again"
JEV_CALIBRATE_FAILED_BACKOFF_S=0 bash "$SCH" --run trigger >/dev/null 2>&1; rc=$?
assert_rc 3 "$rc" "T8 back-off 0 disables the wait (documented key)"
unset JEV_CALIBRATE_TRIGGER_N
# T8 paired mutations: the back-off is load-bearing. Scenario: trigger tick, +15 min trigger tick, stale tick; a correct scheduler
# makes ONE labeler attempt (4 rows = 4 calls).
t8_scenario() { # t8_scenario <script dir> -> number of labeler calls
  local d="$1"; rm -f "$SCEN_ST" "$T/failcalls"; : > "$T/failcalls"
  JEV_CALIBRATE_TRIGGER_N=1 JEV_NOW_EPOCH=8000 bash "$d/jev-calibrate-schedule.sh" --run trigger >/dev/null 2>&1
  JEV_CALIBRATE_TRIGGER_N=1 JEV_NOW_EPOCH=8900 bash "$d/jev-calibrate-schedule.sh" --run trigger >/dev/null 2>&1
  JEV_CALIBRATE_TRIGGER_N=1 JEV_NOW_EPOCH=9800 bash "$d/jev-calibrate-schedule.sh" --run stale >/dev/null 2>&1
  t8_calls
}
assert_eq 4 "$(t8_scenario "$REPO/scripts/jev")" "T8 scenario: one labeler attempt (4 calls) across trigger, trigger, stale"
t8_mut() { # t8_mut <name> <old> <new>
  local d="$T/t8_$1"; mkdir -p "$d"; cp "$REPO/scripts/jev/"*.sh "$d/"; cp -r "$REPO/scripts/jev/systemd" "$d/" 2>/dev/null || true
  python3 - "$d/jev-calibrate-schedule.sh" "$2" "$3" <<'PY' || { fail "T8 mutant $1: target text not found (no-op mutant)"; return 0; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PY
  local got; got="$(t8_scenario "$d")"
  assert_ne 4 "$got" "T8 mutant $1 is KILLED (scenario made $got calls)"
}
t8_mut no-backoff       '[ "$lr" = labeler-failed ] &&' '[ "$lr" = never-matches ] &&'
t8_mut wrong-direction  '-lt "$bo" ]; then' '-gt "$bo" ]; then'
t8_mut stale-not-covered '[ "$kind" = trigger ] || [ "$kind" = stale ]; then
    local bo' '[ "$kind" = trigger ]; then
    local bo'
t8_mut wrong-key        "jq -r '.result // \"\"'" "jq -r '.resultx // \"\"'"
bash "$SCH" --run bogus >/dev/null 2>&1; assert_rc 2 "$?" "T6 unknown run kind rc 2"
finish
