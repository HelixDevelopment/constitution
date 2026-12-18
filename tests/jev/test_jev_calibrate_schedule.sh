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

# mutate_or_fail (round 10): ONE helper for every inline mutant of this file. A target that is not there exactly once, or a mutated file
# that does not parse, is its own loud MUTANT-SETUP-ERROR (a FAIL), never a quiet no-op mutant that 'survives' for the wrong reason.
mutate_or_fail() { # mutate_or_fail <label> <file> <old> <new> — exactly one occurrence; a miss is its own loud setup error, never a quiet no-op
  python3 -I - "$2" "$3" "$4" <<'PYM' || { fail "MUTANT-SETUP-ERROR $1: the target text is not in $(basename "$2") exactly once (the mutant would be a no-op; fix the mutant, not the test)"; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
  bash -n "$2" 2>/dev/null || { fail "MUTANT-SETUP-ERROR $1: the mutated file does not parse (a syntax error would 'kill' every case for the wrong reason)"; return 1; }
}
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
mutate_or_fail "T4b mutant" "$T4B_M/jev-calibrate-schedule.sh" 'sctl disable --now "$u" || echo "jev-calibrate-schedule: warning: could not disable $u; its unit file is removed anyway - if the timer is still active run: systemctl --user disable --now $u" >&2 ;; esac' 'sctl disable --now "$u" || true ;; esac'
t4b_run "$T4B_M" "$T/o4bm"
assert_eq 0 "$(grep -c 'warning: could not disable' "$T/o4bm.err")" "T4b mutant (the old '|| true') is KILLED: it prints no warning although every disable failed"
T4B_M2="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T4B_M2"); cp "$REPO/scripts/jev/"*.sh "$T4B_M2/"; cp -r "$REPO/scripts/jev/systemd" "$T4B_M2/"
mutate_or_fail "T4b mutant J" "$T4B_M2/jev-calibrate-schedule.sh" 'systemctl --user disable --now $u" >&2 ;; esac' 'systemctl --user disable --now $u" ;; esac'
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

# T5u/T5m (unusable host inputs) moved to test_jev_calibrate_unreadable_matrix.sh (2026-12-16): a generated cross product replaces
# the hand-listed cases here, which pinned the named instance and not the class.
SLOG="$JEV_STATE_DIR/calibration-schedule.log"
SSTATE="$JEV_STATE_DIR/calibration-schedule.state.json"

# T5h (O3) the HARD memory ceiling holds whatever MAX_MEM_PSI is: MAX_MEM_PSI may be set above HARD_MEM_PSI, and a value between
# the two must not run "quiet" (or be overridden by the starvation bound). Grid: mem PSI {below both, between 5 and HARD, = HARD,
# above HARD} x MAX_MEM_PSI {5, 50} x cpu {quiet, busy} x busy_skips {0, 16 = MAX (forced window)}; HARD_MEM_PSI = 20 (default).
printf 'some avg10=42.00 avg60=1 avg300=1 total=1\n' > "$T/h_cpu_busy"
t5h_bad() { # t5h_bad <script> -> prints one line per grid cell that does not behave; prints nothing when all 32 do
  local mem max cpu start busy hard wc ws rc got sk f="$T/h_mem"
  for mem in 4 10 20 30; do for max in 5 50; do for cpu in quiet busy; do for start in 0 16; do
    printf 'some avg10=%s.00 avg60=0 avg300=0 total=0\n' "$mem" > "$f"
    : > "$T/fakecal.log"; printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$start" > "$SSTATE"
    local cf="$T/psi_quiet"; [ "$cpu" = quiet ] || cf="$T/h_cpu_busy"
    rc=0; JEV_CALIBRATE_MAX_MEM_PSI="$max" JEV_PSI_CPU_FILE="$cf" JEV_PSI_MEM_FILE="$f" JEV_LOADAVG_FILE="$T/load_quiet" bash "$1" --run daily >"$T/o5h" 2>&1 || rc=$?
    hard=0; [ "$mem" -le 20 ] || hard=1
    busy=$hard; [ "$cpu" = quiet ] || busy=1; [ "$mem" -le "$max" ] || busy=1
    if [ "$busy" = 0 ]; then wc=1; ws=0
    elif [ "$hard" = 1 ] || [ "$start" = 0 ]; then wc=0; ws=$((start + 1))
    else wc=1; ws=0; fi
    got="$(grep -c '^called ' "$T/fakecal.log")"; sk="$(jq -r .busy_skips "$SSTATE")"
    [ "$rc/$got/$sk" = "0/$wc/$ws" ] || echo "mem=$mem max=$max cpu=$cpu skips=$start: rc/calls/busy_skips=$rc/$got/$sk want 0/$wc/$ws"
    echo . >> "$T/h.count"
  done; done; done; done
}
: > "$T/h.count"; t5h_bad "$SCHW" > "$T/h.bad"
assert_eq 32 "$(wc -l < "$T/h.count")" "T5h control: all 32 grid cells ran"
assert_eq "" "$(head -n 4 "$T/h.bad")" "T5h the hard memory ceiling is never passed, whatever MAX_MEM_PSI ($(wc -l < "$T/h.bad") bad cells)"
T5H_M="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T5H_M"); cp "$WR"/*.sh "$T5H_M/"; cp -r "$WR/systemd" "$T5H_M/"
mutate_or_fail "T5h mutant hard-ceiling-inclusive" "$T5H_M/jev-calibrate-schedule.sh" 'over "$mem" "$HARD_MEM"; then hard=1; fi' '! over "$HARD_MEM" "$mem"; then hard=1; fi'
t5h_bad "$T5H_M/jev-calibrate-schedule.sh" > "$T/h.mbad"
if [ -s "$T/h.mbad" ]; then ok "T5h mutant (mem = HARD treated as above it) is KILLED"; else fail "T5h mutant (mem = HARD treated as above it) SURVIVED"; fi

# T8 (round 10, F5) the scheduler's reset warning. It is a WARNING emitter, so it needs all three: present when the reset fails (control:
# the needle can see it), ABSENT when the reset worked (golden-false), and a mutant that always warns is killed.
t8_run() { # t8_run <script> <out> — one quiet run whose calibrator exits 0 (the reset happens); fresh log and state
  : > "$SLOG"; : > "$T/fakecal.log"; printf '{"version":1,"busy_skips":5,"updated_ts":1}\n' > "$SSTATE"
  JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_quiet" bash "$1" --run daily >"$2" 2>"$2.err"; T8_RC=$?
}
t8_run "$SCHW" "$T/o8"
assert_eq 0 "$T8_RC" "T8 golden-false: a working reset, rc 0"
assert_eq 0 "$(jq -r .busy_skips "$SSTATE")" "T8 control: the reset really happened (busy_skips 5 -> 0)"
assert_eq 0 "$(cat "$T/o8" "$T/o8.err" | grep -c 'could not take the schedule state lock')" "T8 golden-false: no reset warning on stdout or stderr after a successful reset"
assert_eq 0 "$(grep -c 'could-not-reset' "$SLOG")" "T8 golden-false: no reset warning in the log"
if [ "$(id -u)" = 0 ]; then assert_skip "T8 control (a failing reset) needs a non-root user"; else
  T8D="$T/t8state"; mkdir -p "$T8D"; : > "$T8D/calibration-schedule.lock"; : > "$T8D/calibration-schedule.log"
  printf '{"version":1,"busy_skips":5,"updated_ts":1}\n' > "$T8D/calibration-schedule.state.json"; chmod 500 "$T8D"
  JEV_STATE_DIR="$T8D" JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_quiet" bash "$SCHW" --run daily >"$T/o8c" 2>"$T/o8c.err"; T8C=$?
  assert_eq 0 "$T8C" "T8 control: a reset that cannot be stored still exits 0 (the run happened)"
  assert_contains "$T/o8c.err" "could not take the schedule state lock or write busy_skips to reset it" "T8 control (positive needle): the failing reset IS reported, on stderr"
  assert_contains "$T8D/calibration-schedule.log" "warn kind=daily could-not-reset-busy_skips" "T8 control: and logged"
  chmod 700 "$T8D"
fi
T8M="$T/t8_always"; rm -rf -- "${T8M:?}"; mkdir -p "$T8M"; cp "$WR"/*.sh "$T8M/"; cp -r "$WR/systemd" "$T8M/"
if mutate_or_fail "T8 mutant always-warn" "$T8M/jev-calibrate-schedule.sh" '0|1) skips_reset || {' '0|1) { skips_reset; false; } || {'; then
  t8_run "$T8M/jev-calibrate-schedule.sh" "$T/o8m"
  assert_eq 1 "$(cat "$T/o8m" "$T/o8m.err" | grep -c 'could not take the schedule state lock')" "T8 mutant (the reset always reports failure) is KILLED by the golden-false: the warning appears after a working reset"
fi

# T9 (round 10, F5) the warning-emitter census: every line that can print a warning is known and has its own golden-false test (listed in
# the r10 evidence README). A NEW emitter changes this count and fails here until it is tested. Control needles: the instrument finds a
# phrase that is present (positive) and none for a phrase that is not (negative).
census() { cat "$REPO/scripts/jev/jev-calibrate.sh" "$REPO/scripts/jev/jev-calibrate-schedule.sh" "$REPO/scripts/jev/lib_calibrate_rows.sh" | grep -v '^[[:space:]]*#' | grep -cE "$1" || true; }
assert_eq 1 "$(census 'warning: could not disable')" "T9 census control (positive): the instrument finds the one 'could not disable' emitter"
assert_eq 0 "$(census 'warning: could not frobnicate')" "T9 census control (negative): a phrase that is not there is not found"
assert_eq 6 "$(census 'warning:|warn kind=')" "T9 warning emitters in the calibrator + scheduler + rows lib: 6 (scratch dir, staged copy, prune, could not disable, reset, unreadable note); a new one needs its tests"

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
mutate_or_fail "T6d mutant" "$MUT/jev-calibrate-schedule.sh" 'jev_cal_new_count "$f" "${wm:-0}"' "jq -r --argjson wm \"\${wm:-0}\" 'select((.question|type)==\"string\" and (.criteria|type)==\"object\" and (.state_text|type)==\"string\") | ((.ts // 0) | if type==\"string\" then (try fromdateiso8601 catch 0) else floor end) | select(. > \$wm)' \"\$f\" 2>/dev/null | grep -c . || true"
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
  mutate_or_fail "T7 mutant $1" "$d/$2" "$3" "$4" || return 0
  local got; got="$(wm_scenario "$d")"
  assert_ne "1 0 1 0" "$got" "T7 mutant $1 is KILLED (scenario gave [$got])"
}
wm_mut sched-gte           lib_calibrate_rows.sh '$1 + 0 > wm + 0' '$1 + 0 >= wm + 0'
wm_mut sched-wrong-key     jev-calibrate-schedule.sh '.samples_watermark_ts // 0' '.watermark // 0'
wm_mut cal-watermark-min   jev-calibrate.sh 'cut -f1 | sort -n | tail -1' 'cut -f1 | sort -n | head -1'
wm_mut cal-watermark-unset jev-calibrate.sh '[ -z "$_wm" ] || SAMPLES_WM="$_wm"' ': # mutant: watermark never advanced'
wm_mut sched-ignores-wm    jev-calibrate-schedule.sh 'jev_cal_new_count "$f" "${wm:-0}"' 'jev_cal_new_count "$f" 0'
# T10 (operator decision 2026-12-16): a memory pressure that cannot be read is a VISIBLE unit failure (exit 2). Every other skip keeps
# the exit 0 convention. The units must not turn status 2 back into success.
t10() { # t10 <script> — prints "<case>=<rc>" for each run
  local c d rc sch="$1" mem cpu kind start max out=""
  for c in nomem:daily:0:16 nomem:weekly:0:16 nomem:trigger:0:16 nomem:stale:0:16 nomem:daily:16:16 busy:daily:0:16 busymem:daily:0:16 hardmem:daily:0:16 forced:daily:16:16 unchanged:stale:0:16 below:trigger:0:16 quiet:daily:0:16 nocpu:daily:0:16; do
    IFS=: read -r name kind start max <<<"$c"
    d="$T/t10/$name-$kind-$start"; rm -rf -- "${d:?}"; mkdir -p "$d"
    printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$start" > "$d/calibration-schedule.state.json"
    cp "$T/t10.sample" "$d/calibration-samples.jsonl"
    mem="$T/psi_quiet"; cpu="$T/psi_quiet"
    case "$name" in
      nomem) mem="$T/t10/absent" ;;
      nocpu) cpu="$T/t10/absent" ;;
      busy|forced) cpu="$T/psi_cpu_busy" ;;
      busymem) mem="$T/psi_mem_busy" ;;
      hardmem) mem="$T/t10.hard" ;;
      unchanged) jq -cn --arg f "$(. "$REPO/scripts/jev/lib_decide.sh" >/dev/null 2>&1; jev_inputs_fingerprint)" '{inputs_fingerprint:$f}' > "$d/jev-calibration-status.json" ;;
    esac
    local trig=1; [ "$name" != below ] || trig=1000
    rc=0; JEV_STATE_DIR="$d" JEV_CALIBRATE_TRIGGER_N="$trig" JEV_CALIBRATE_MAX_BUSY_SKIPS="$max" JEV_PSI_CPU_FILE="$cpu" JEV_PSI_MEM_FILE="$mem" \
      JEV_LOADAVG_FILE="$T/load_quiet" bash "$sch" --run "$kind" >"$d/o" 2>&1 || rc=$?
    out+="$name-$kind-$start=$rc "
  done
  printf '%s' "$out"
}
mkdir -p "$T/t10"
echo 'some avg10=30.00 avg60=0 avg300=0 total=0' > "$T/t10.hard"
jq -nc '{ts:5000,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' > "$T/t10.sample"
T10_WANT="nomem-daily-0=2 nomem-weekly-0=2 nomem-trigger-0=2 nomem-stale-0=2 nomem-daily-16=2 busy-daily-0=0 busymem-daily-0=0 hardmem-daily-0=0 forced-daily-16=0 unchanged-stale-0=0 below-trigger-0=0 quiet-daily-0=0 nocpu-daily-0=0 "
assert_eq "$T10_WANT" "$(t10 "$SCHW")" "T10 exit status: 2 only when the memory pressure cannot be read; every other skip and run 0"
assert_contains "$T/t10/unchanged-stale-0/o" "inputs-unchanged" "T10 control: the unchanged-inputs skip really was that skip"
assert_contains "$T/t10/hardmem-daily-0/o" "never overridden" "T10 control: the hard-ceiling skip really was that skip"
units_ok() { # units_ok <dir of installed units> — prints what would hide exit status 2 (nothing = systemd marks the unit failed)
  local f n=0
  for f in "$1"/*.service; do
    n=$((n + 1))
    grep -qx 'Type=oneshot' "$f" || printf '%s: not Type=oneshot\n' "${f##*/}"
    grep -nE '^[[:space:]]*(SuccessExitStatus|RestartForceExitStatus|RemainAfterExit)[[:space:]]*=|^[[:space:]]*ExecStart[[:space:]]*=[[:space:]]*[@:+!]*-' "$f" | sed "s|^|${f##*/}: |"
    grep -nE '^[[:space:]]*ExecStart[[:space:]]*=.*(\|\||; *(true|exit))' "$f" | sed "s|^|${f##*/}: |"
  done
  [ "$n" = 4 ] || printf 'services found: %s, want 4\n' "$n"
}
HELP="$(bash "$SCH" --help 2>&1)"
assert_contains_text() { case "$1" in *"$2"*) ok "$3" ;; *) fail "$3 (help text lacks [$2])" ;; esac; }
assert_contains_text "$HELP" 'daily|weekly|trigger|stale' "T10 help lists all four run kinds, stale included"
assert_contains_text "$HELP" 'enable --now the 4 timers' "T10 help says 4 timers"
mkdir -p "$T/t10u"; JEV_SYSTEMD_USER_DIR="$T/t10u" JEV_SYSTEMCTL=true bash "$SCH" --apply >/dev/null 2>&1
assert_eq "" "$(units_ok "$T/t10u")" "T10 the four installed services leave exit status 2 a failure"
cp -r "$T/t10u" "$T/t10um"; printf 'SuccessExitStatus=2\n' >> "$T/t10um/jev-calibrate.service"; sed -i 's/^ExecStart=/ExecStart=-/' "$T/t10um/jev-calibrate-weekly.service"
assert_eq 2 "$(units_ok "$T/t10um" | wc -l)" "T10 golden-bad: a masking SuccessExitStatus and an ignored ExecStart are both reported"
cp -r "$T/t10u" "$T/t10us"; printf 'SuccessExitStatus = 2\n' >> "$T/t10us/jev-calibrate.service"
assert_eq 1 "$(units_ok "$T/t10us" | wc -l)" "T10 golden-bad: a spaced 'SuccessExitStatus = 2' is reported (systemd parses it)"
cp -r "$T/t10u" "$T/t10ui"; printf '  SuccessExitStatus=2\n' >> "$T/t10ui/jev-calibrate.service"
assert_eq 1 "$(units_ok "$T/t10ui" | wc -l)" "T10 golden-bad: an indented 'SuccessExitStatus=2' is reported (systemd parses it)"
cp -r "$T/t10u" "$T/t10ue"; sed -i 's/^ExecStart=/  ExecStart = -/' "$T/t10ue/jev-calibrate-weekly.service"
assert_eq 1 "$(units_ok "$T/t10ue" | wc -l)" "T10 golden-bad: a spaced and indented ExecStart with the ignore-failure prefix is reported"
assert_eq 4 "$(grep -l 'exit status 2' "$T/t10u"/*.service | wc -l)" "T10 each installed service says why status 2 fails it"
t10m() { # t10m <name> <old> <new>
  local d="$T/t10_$1"; mkdir -p "$d"; cp -r "$WR/." "$d/"
  mutate_or_fail "T10 mutant $1" "$d/jev-calibrate-schedule.sh" "$2" "$3" || return 0
  assert_ne "$T10_WANT" "$(t10 "$d/jev-calibrate-schedule.sh")" "T10 mutant $1 is KILLED"
}
t10m refusal-exits-0 'the starvation bound never overrides this)"; exit 2' 'the starvation bound never overrides this)"; exit 0'
t10m hard-ceiling-exits-2 'is never overridden)"; exit 0' 'is never overridden)"; exit 2'
t10m busy-skip-exits-2 'before a forced low-priority run)"; exit 0' 'before a forced low-priority run)"; exit 2'

bash "$SCH" --run bogus >/dev/null 2>&1; assert_rc 2 "$?" "T6 unknown run kind rc 2"
finish
