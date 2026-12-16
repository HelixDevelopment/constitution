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
assert_not_contains "$T/o" "could not disable" "T4 control: a working systemctl disable gives no warning"

# T4b (round 8, class sweep) a failing `systemctl disable` during --uninstall --apply is SAID, not swallowed: the unit files are still
# removed and the exit status is unchanged (disable fails harmlessly for a never-loaded unit), but each timer that could not be
# disabled gets a warning naming the command that finishes the job. A mutant copy with the old `|| true` must not warn.
t4b_run() { # t4b_run <scripts dir> <out file> — install then uninstall with a systemctl that fails every `disable`
  local d="$1" o="$2" u="$T/t4b_units.$$"
  rm -rf -- "${u:?}"; mkdir -p "$u"
  printf '#!/usr/bin/env bash\ncase "$*" in *" disable "*) exit 1 ;; esac\nexit 0\n' > "$T/sctl_fail"; chmod +x "$T/sctl_fail"
  JEV_SYSTEMD_USER_DIR="$u" JEV_SYSTEMCTL="$T/sctl_fail" bash "$d/jev-calibrate-schedule.sh" --apply >/dev/null 2>&1
  T4B_RC=0; JEV_SYSTEMD_USER_DIR="$u" JEV_SYSTEMCTL="$T/sctl_fail" bash "$d/jev-calibrate-schedule.sh" --uninstall --apply >"$o" 2>"$o.err" || T4B_RC=$?
  T4B_LEFT="$(ls -A "$u" | wc -l)"; rm -rf -- "${u:?}"
}
t4b_run "$REPO/scripts/jev" "$T/o4b"
assert_rc 0 "$T4B_RC" "T4b a failing disable keeps the exit status (0)"
assert_eq 4 "$(grep -c 'warning: could not disable' "$T/o4b.err")" "T4b each of the 4 timers that could not be disabled is reported ON STDERR"
assert_eq 0 "$(grep -c 'warning: could not disable' "$T/o4b")" "T4b and none of the warnings is on stdout (round 9: a warning that moved to stdout would be lost to a caller that reads stderr)"
assert_contains "$T/o4b.err" "systemctl --user disable --now jev-calibrate" "T4b the warning names the command that finishes the job"
assert_eq 0 "$T4B_LEFT" "T4b the unit files are still removed"
T4B_M="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T4B_M"); cp "$REPO/scripts/jev/"*.sh "$T4B_M/"; cp -r "$REPO/scripts/jev/systemd" "$T4B_M/"
python3 - "$T4B_M/jev-calibrate-schedule.sh" <<'PY' || fail "T4b mutant: target text not found (no-op mutant)"
import sys,re
p=sys.argv[1]; s=open(p).read()
a=s.index('sctl disable --now "$u" || echo'); b=s.index(' ;; esac', a)
s=s[:a]+'sctl disable --now "$u" || true'+s[b:]
open(p,'w').write(s)
PY
t4b_run "$T4B_M" "$T/o4bm"
assert_eq 0 "$(grep -c 'warning: could not disable' "$T/o4bm.err")" "T4b mutant (the old '|| true') is KILLED: it prints no warning although every disable failed"
T4B_M2="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T4B_M2"); cp "$REPO/scripts/jev/"*.sh "$T4B_M2/"; cp -r "$REPO/scripts/jev/systemd" "$T4B_M2/"
python3 - "$T4B_M2/jev-calibrate-schedule.sh" <<'PY2' || fail "T4b mutant J: target text not found (no-op mutant)"
import sys
p=sys.argv[1]; s=open(p).read()
old='systemctl --user disable --now $u" >&2 ;; esac'
if old not in s: sys.exit(1)
open(p,'w').write(s.replace(old,'systemctl --user disable --now $u" ;; esac',1))
PY2
t4b_run "$T4B_M2" "$T/o4bj"
assert_eq 4 "$(grep -c 'warning: could not disable' "$T/o4bj")" "T4b mutant J setup: the warning now goes to stdout"
assert_eq 0 "$(grep -c 'warning: could not disable' "$T/o4bj.err")" "T4b mutant J (warning to stdout) is KILLED by the stderr assertion: stderr carries no warning"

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

# T5u (round 9, review 6.5) an UNREADABLE host-load input (PSI file, loadavg file) is treated as "not busy" (fail-open policy, an owed
# OPERATOR decision: docs/findings/jev_scheduler_unreadable_psi_policy.md) but it is no longer SILENT: psi-unreadable / loadavg-unreadable
# go to the scheduler log and to stdout, naming the input. Golden-true: each input unreadable on its own. Golden-false: readable
# inputs print nothing and log nothing. The verdict (run, not skip) is unchanged: the policy is not changed here.
SLOG="$JEV_STATE_DIR/calibration-schedule.log"
t5u_run() { # t5u_run <script> <cpu file> <mem file> <load file> <out> — one --run daily with the three inputs; fresh log
  : > "$SLOG"; : > "$T/fakecal.log"
  JEV_PSI_CPU_FILE="$2" JEV_PSI_MEM_FILE="$3" JEV_LOADAVG_FILE="$4" bash "$1" --run daily >"$5" 2>"$5.err"; T5U_RC=$?
}
t5u_run "$SCHW" "$T/psi_quiet" "$T/psi_quiet" "$T/load_quiet" "$T/o5g"
assert_rc 0 "$T5U_RC" "T5u golden-false: readable inputs, rc 0"
assert_eq 0 "$(grep -c 'unreadable' "$T/o5g")" "T5u golden-false: readable inputs print no 'unreadable' line"
assert_eq 0 "$(grep -c 'unreadable' "$SLOG")" "T5u golden-false: readable inputs log no 'unreadable' line"
assert_eq 1 "$(wc -l < "$T/fakecal.log")" "T5u golden-false: readable quiet inputs: the calibration runs"
t5u_run "$SCHW" "$T/psi_quiet" "$T/no_such_psi_mem" "$T/load_quiet" "$T/o5m"
assert_rc 0 "$T5U_RC" "T5u an unreadable memory PSI file: rc 0 (policy unchanged)"
assert_contains "$T/o5m" "psi-unreadable: memory pressure file $T/no_such_psi_mem cannot be read" "T5u unreadable memory PSI: psi-unreadable on stdout, names the file"
assert_contains "$T/o5m" "hard memory ceiling" "T5u and says the hard memory ceiling cannot apply"
assert_contains "$SLOG" "psi-unreadable(memory pressure file $T/no_such_psi_mem)" "T5u and the scheduler log says so"
assert_eq 1 "$(grep -c 'unreadable' "$T/o5m")" "T5u exactly one line (only the memory input is unreadable)"
assert_eq 1 "$(wc -l < "$T/fakecal.log")" "T5u policy unchanged: the run still happens (fail-open, owed decision)"
t5u_run "$SCHW" "$T/no_such_psi_cpu" "$T/psi_quiet" "$T/load_quiet" "$T/o5c"
assert_contains "$T/o5c" "psi-unreadable: cpu pressure file $T/no_such_psi_cpu cannot be read" "T5u unreadable cpu PSI file: psi-unreadable on stdout"
assert_eq 1 "$(grep -c 'unreadable' "$T/o5c")" "T5u exactly one line (only the cpu input is unreadable)"
t5u_run "$SCHW" "$T/psi_quiet" "$T/psi_quiet" "$T/no_such_load" "$T/o5l"
assert_contains "$T/o5l" "loadavg-unreadable: load average file $T/no_such_load cannot be read" "T5u unreadable loadavg file: loadavg-unreadable on stdout"
assert_contains "$SLOG" "loadavg-unreadable(load average file $T/no_such_load)" "T5u and in the scheduler log"
assert_eq 0 "$(grep -c 'psi-unreadable' "$T/o5l")" "T5u an unreadable loadavg reports no psi-unreadable"
printf 'garbage without a some line\n' > "$T/psi_garbage"
t5u_run "$SCHW" "$T/psi_garbage" "$T/psi_quiet" "$T/load_quiet" "$T/o5x"
assert_contains "$T/o5x" "psi-unreadable: cpu pressure file" "T5u a PSI file that exists but carries no 'some avg10' number is unreadable too (the gate gets no number from it)"
# mutants: the call removed, and each input's check removed, must each lose a golden-true assertion above
t5u_mut() { # t5u_mut <name> <old> <new> <out> — a copy of the wrapper dir with ONE edit; returns the count of 'unreadable' lines on <out>
  local d="$T/t5u_$1"; rm -rf -- "${d:?}"; mkdir -p "$d"; cp "$WR"/*.sh "$d/"; cp -r "$WR/systemd" "$d/"
  python3 - "$d/jev-calibrate-schedule.sh" "$2" "$3" <<'PYM' || { fail "T5u mutant $1: target text not found (no-op mutant)"; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
  t5u_run "$d/jev-calibrate-schedule.sh" "$T/no_such_psi_cpu" "$T/no_such_psi_mem" "$T/no_such_load" "$4"
}
if t5u_mut call '  note_unreadable_inputs
  if reason' '  if reason' "$T/o5mc"; then assert_eq 0 "$(grep -c 'unreadable' "$T/o5mc")" "T5u mutant (the note is never called) prints nothing: the unreadable-input cases above are load-bearing"; fi
if t5u_mut mem '[ -n "$(psi_avg10 "$f")" ] || _note_unreadable psi-unreadable "memory' ': || _note_unreadable psi-unreadable "memory' "$T/o5mm"; then assert_eq 0 "$(grep -c 'memory pressure file' "$T/o5mm")" "T5u mutant (memory check dropped) loses the memory line"; fi
if t5u_mut load '[ -n "$(awk '"'"'{print $1}'"'"' "$f" 2>/dev/null || true)" ] || _note_unreadable loadavg-unreadable' ': || _note_unreadable loadavg-unreadable' "$T/o5ml"; then assert_eq 0 "$(grep -c 'loadavg-unreadable' "$T/o5ml")" "T5u mutant (loadavg check dropped) loses the loadavg line"; fi
t5u_run "$SCHW" "$T/psi_quiet" "$T/psi_quiet" "$T/load_quiet" "$T/o5g2"
assert_eq 0 "$(grep -c 'unreadable' "$T/o5g2")" "T5u golden-false again after the mutants: readable inputs print nothing"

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
export JEV_CALIBRATE_ALIAS_CMD="$T/nolabel"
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
bash "$SCH" --run bogus >/dev/null 2>&1; assert_rc 2 "$?" "T6 unknown run kind rc 2"
finish
