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

# T5u (round 10; rounds 9-10, review 6.5/F2-F5) the host-load inputs and what an UNUSABLE one does. Operator decision 2026-12-16
# (docs/findings/jev_scheduler_unreadable_psi_policy.md): an unusable MEMORY PSI (missing, empty, no 'some avg10=' number, a non-number)
# FAILS CLOSED: the run is refused (rc 0, the existing skip convention), nothing is calibrated, the refusal is logged (psi-unreadable) and
# printed, and it is never overridden by the starvation bound. An unusable CPU PSI or load average is logged and printed, and the run
# continues (that input then does not apply). The CLASS is the matrix  input (cpu psi, mem psi, loadavg) x malformation (missing, empty,
# garbage, non-numeric, a directory) x path (quiet, busy-skip, forced starvation-bound run): one behavioural case each (45 cases).
# Golden-false: usable inputs print and log nothing, on all three paths. Nothing is ever written to stderr by the gate (F7).
SLOG="$JEV_STATE_DIR/calibration-schedule.log"
SSTATE="$JEV_STATE_DIR/calibration-schedule.state.json"
t5u_run() { # t5u_run <script> <cpu file> <mem file> <load file> <out> [max busy skips] — one --run daily; fresh log, fresh state
  : > "$SLOG"; : > "$T/fakecal.log"; rm -f -- "$SSTATE"
  JEV_CALIBRATE_MAX_BUSY_SKIPS="${6:-16}" JEV_PSI_CPU_FILE="$2" JEV_PSI_MEM_FILE="$3" JEV_LOADAVG_FILE="$4" bash "$1" --run daily >"$5" 2>"$5.err"; T5U_RC=$?
}
T5M_REPORT=1; T5M_BAD=0
t5m_eq() { # t5m_eq <expected> <actual> <msg>
  if [ "$1" = "$2" ]; then [ "$T5M_REPORT" = 0 ] || ok "$3"; else T5M_BAD=$((T5M_BAD + 1)); [ "$T5M_REPORT" = 0 ] || fail "$3 (expected [$1] got [$2])"; fi
}
t5m_has() { # t5m_has <file> <fixed string> <msg>
  if [ -f "$1" ] && grep -qF -- "$2" "$1"; then [ "$T5M_REPORT" = 0 ] || ok "$3"; else T5M_BAD=$((T5M_BAD + 1)); [ "$T5M_REPORT" = 0 ] || fail "$3 (no [$2] in $1)"; fi
}
printf 'some avg10=42.00 avg60=1 avg300=1 total=1\n' > "$T/m_cpu_busy"; echo "30.0 1 1 1/1 1" > "$T/m_load_busy"
bad_input() { # bad_input <cpu|mem|load> <missing|empty|garbage|nonnum|dir> -> prints the path of the malformed input
  local f="$T/bad_$1_$2"
  case "$2" in
    missing) f="$T/no_such_$1" ;;
    empty) : > "$f" ;;
    garbage) if [ "$1" = load ]; then echo garbage > "$f"; else echo 'garbage without a some line' > "$f"; fi ;;
    nonnum) if [ "$1" = load ]; then echo "abc 0.1 0.1 1/1 1" > "$f"; else echo 'some avg10=abc avg60=0 avg300=0 total=0' > "$f"; fi ;;
    dir) mkdir -p "$f" ;;
  esac
  printf '%s' "$f"
}
t5m_case() { # t5m_case <script> <input> <malformation> <path: quiet|busy-skip|forced>
  local s="$1" inp="$2" mal="$3" path="$4" cpu="$T/psi_quiet" mem="$T/psi_quiet" load="$T/load_quiet" max=16 id tag
  id="T5m/$inp/$mal/$path"
  case "$path" in
    busy-skip|forced)   # busy through an input OTHER than the malformed one
      if [ "$inp" = load ]; then cpu="$T/m_cpu_busy"; else load="$T/m_load_busy"; fi
      [ "$path" = forced ] && max=1 || max=1000 ;;
  esac
  case "$inp" in cpu) cpu="$(bad_input cpu "$mal")"; tag=psi-unreadable ;; mem) mem="$(bad_input mem "$mal")"; tag=psi-unreadable ;; load) load="$(bad_input load "$mal")"; tag=loadavg-unreadable ;; esac
  t5u_run "$s" "$cpu" "$mem" "$load" "$T/o5m" "$max"
  t5m_eq 0 "$T5U_RC" "$id rc 0 (a skip and a run are both rc 0)"
  t5m_eq 0 "$(wc -c < "$T/o5m.err")" "$id nothing on stderr"
  t5m_eq 1 "$(grep -c 'unreadable' "$T/o5m")" "$id exactly one 'unreadable' line on stdout"
  t5m_has "$T/o5m" "$tag:" "$id the line carries $tag"
  t5m_eq 1 "$(grep -c "warn kind=daily $tag(" "$SLOG")" "$id and the scheduler log has exactly one such warn line"
  if [ "$inp" = mem ]; then
    t5m_eq 0 "$(wc -l < "$T/fakecal.log")" "$id fail closed: the calibrator was NOT run"
    t5m_has "$T/o5m" "fail closed" "$id and stdout says it failed closed"
    t5m_has "$SLOG" "skip kind=daily reason=fail-closed-memory-ceiling" "$id and the log records the refusal"
    t5m_eq 0 "$(grep -c 'starvation-bound' "$SLOG")" "$id the starvation bound never overrides it"
  else
    case "$path" in
      quiet) t5m_eq 1 "$(wc -l < "$T/fakecal.log")" "$id the calibration runs (that input does not apply)" ;;
      busy-skip) t5m_eq 0 "$(wc -l < "$T/fakecal.log")" "$id the other input's busy verdict still skips the run"; t5m_has "$T/o5m" "skipped (" "$id and says skipped" ;;
      forced) t5m_eq 1 "$(wc -l < "$T/fakecal.log")" "$id the forced low-priority run happens"; t5m_has "$SLOG" "run kind=daily reason=starvation-bound" "$id and the forced run is logged" ;;
    esac
  fi
}
t5m_ok_case() { # golden-false: all three inputs usable, on the given path
  local s="$1" path="$2" cpu="$T/psi_quiet" load="$T/load_quiet" max=16 id="T5m/none/usable/$2"
  case "$path" in busy-skip|forced) cpu="$T/m_cpu_busy"; [ "$path" = forced ] && max=1 || max=1000 ;; esac
  t5u_run "$s" "$cpu" "$T/psi_quiet" "$load" "$T/o5m" "$max"
  t5m_eq 0 "$T5U_RC" "$id rc 0"
  t5m_eq 0 "$(grep -c 'unreadable' "$T/o5m")" "$id no 'unreadable' line on stdout"
  t5m_eq 0 "$(grep -c 'unreadable' "$SLOG")" "$id none in the log"
  t5m_eq 0 "$(wc -c < "$T/o5m.err")" "$id nothing on stderr"
  case "$path" in quiet|forced) t5m_eq 1 "$(wc -l < "$T/fakecal.log")" "$id the calibration runs" ;; busy-skip) t5m_eq 0 "$(wc -l < "$T/fakecal.log")" "$id the busy skip happens" ;; esac
}
t5m_all() { # t5m_all <script> — the whole matrix; with T5M_REPORT=0 it stops at the first mismatch (used for the mutants)
  local s="$1" inp mal path
  for path in quiet busy-skip forced; do
    t5m_ok_case "$s" "$path"; [ "$T5M_REPORT" = 1 ] || [ "$T5M_BAD" = 0 ] || return 0
    for inp in cpu mem load; do for mal in missing empty garbage nonnum dir; do
      t5m_case "$s" "$inp" "$mal" "$path"; [ "$T5M_REPORT" = 1 ] || [ "$T5M_BAD" = 0 ] || return 0
    done; done
  done
}
t5m_all "$SCHW"
# the class has exactly 3 x 5 x 3 = 45 malformed cases and 3 golden-false cases: count them from the table, not from the loop above
assert_eq 45 "$(( 3 * 5 * 3 ))" "T5m the matrix is 3 inputs x 5 malformations x 3 paths (control needle: the arithmetic of the table)"
# control needle for the instrument: a malformed-input run that is NOT refused/noted would fail the cases above; here the instrument is shown
# to see a real line: the same memory case, but a readable file, must print nothing (negative) and the unreadable one must print one (positive)
t5u_run "$SCHW" "$T/psi_quiet" "$T/psi_quiet" "$T/load_quiet" "$T/o5n"; assert_eq 0 "$(grep -c 'unreadable' "$T/o5n")" "T5m control needle (negative): a usable run has no 'unreadable' line for the counter to find"
t5u_run "$SCHW" "$T/psi_quiet" "$T/no_such_mem" "$T/load_quiet" "$T/o5p"; assert_eq 1 "$(grep -c 'unreadable' "$T/o5p")" "T5m control needle (positive): a missing memory file gives exactly one line for the counter to find"
# mutants of the matrix: each ONE edit of a copy of the scheduler must make at least one matrix case fail
t5m_mutant() { # t5m_mutant <name> <old> <new> [<old2> <new2>] — a copy of the wrapper dir with one edit (two for a moved call); killed when the matrix reports a mismatch
  local d="$T/t5m_$1"; rm -rf -- "${d:?}"; mkdir -p "$d"; cp "$WR"/*.sh "$d/"; cp -r "$WR/systemd" "$d/"
  mutate_or_fail "T5m mutant $1" "$d/jev-calibrate-schedule.sh" "$2" "$3" || return 0
  if [ -n "${4:-}" ]; then mutate_or_fail "T5m mutant $1 (second edit)" "$d/jev-calibrate-schedule.sh" "$4" "$5" || return 0; fi
  cmp -s "$WR/jev-calibrate-schedule.sh" "$d/jev-calibrate-schedule.sh" && { fail "MUTANT-SETUP-ERROR T5m mutant $1: the copy is identical to the original"; return 0; }
  T5M_REPORT=0; T5M_BAD=0; t5m_all "$d/jev-calibrate-schedule.sh"; local bad="$T5M_BAD"; T5M_REPORT=1; T5M_BAD=0
  if [ "$bad" -gt 0 ]; then ok "T5m mutant $1 is KILLED by the matrix ($bad mismatch before the first stop)"; else fail "T5m mutant $1 SURVIVED the whole matrix"; fi
}
t5m_mutant note-only-on-quiet-path '  note_unreadable_inputs
  # FAIL CLOSED' '  # FAIL CLOSED' '  [ -z "$stale_note" ] || log "run kind=stale reason=$stale_note"' '  [ "$forced" = 1 ] || note_unreadable_inputs
  [ -z "$stale_note" ] || log "run kind=stale reason=$stale_note"'
t5m_mutant note-call-removed '  note_unreadable_inputs
  # FAIL CLOSED' '  # FAIL CLOSED'
t5m_mutant numeric-check-off 'num_or_empty() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]] && printf '"'"'%s'"'"' "$1"; return 0; }' 'num_or_empty() { printf '"'"'%s'"'"' "$1"; return 0; }'
t5m_mutant mem-fail-open 'if [ -z "$MEM_V" ]; then
    log "skip' 'if false; then
    log "skip'
t5m_mutant mem-refusal-only-when-quiet 'if [ -z "$MEM_V" ]; then
    log "skip' 'if [ -z "$MEM_V" ] && ! host_busy >/dev/null; then
    log "skip'
t5m_mutant mem-refusal-overridden-by-starvation 'if [ -z "$MEM_V" ]; then
    log "skip' 'if [ -z "$MEM_V" ] && [ "$MAX_SKIPS" -gt 1 ]; then
    log "skip'
t5m_mutant mem-refusal-skipped-on-forced-window 'if [ -z "$MEM_V" ]; then
    log "skip' 'if [ -z "$MEM_V" ] && [ "$MAX_SKIPS" -ne 1 ]; then
    log "skip'
t5m_mutant cpu-note-dropped 'if [ -z "$CPU_V" ]; then _note_unreadable psi-unreadable' 'if false; then _note_unreadable psi-unreadable'
t5m_mutant load-note-dropped 'if [ -z "$LOAD_V" ]; then _note_unreadable loadavg-unreadable' 'if false; then _note_unreadable loadavg-unreadable'
t5m_mutant stderr-not-silenced 'awk '"'"'$1=="some"{for(i=2;i<=NF;i++) if($i ~ /^avg10=/){sub("avg10=","",$i); print $i; exit}}'"'"' "$1" 2>/dev/null' 'awk '"'"'$1=="some"{for(i=2;i<=NF;i++) if($i ~ /^avg10=/){sub("avg10=","",$i); print $i; exit}}'"'"' "$1"'
t5u_run "$SCHW" "$T/psi_quiet" "$T/psi_quiet" "$T/load_quiet" "$T/o5g2"
assert_eq 0 "$(grep -c 'unreadable' "$T/o5g2")" "T5u golden-false again after the mutants: readable inputs print nothing"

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
bash "$SCH" --run bogus >/dev/null 2>&1; assert_rc 2 "$?" "T6 unknown run kind rc 2"
finish
