#!/usr/bin/env bash
# test_jev_calibrate_adaptive.sh — calibration that can EARN enforcement on a loaded host (§11.4.285).
#
# EVIDENCE CLASS: UNIT / GATE-LOGIC (§11.4.289(C)(1)(2)). Every labeller here is a local fake script (or a fake cma_run in a
# fake alias file); the REAL jev-calibrate.sh and jev-calibrate-schedule.sh are invoked through their real entry points. This
# proves the bookkeeping, the timeout arithmetic, the parallelism bound, the ladder refusal and the starvation bound. It
# NEVER proves that a real model labels well, how long a real labelling call takes, or that systemd fires the timers; a live
# calibration run is owed separately (UNCONFIRMED until one exists).
#
# Forensic root cause this file pins (measured 2026-12-09 on the operator host, read-only):
#   R1 every label failure was one opaque counter: stderr was discarded and timeout, a failing command, unparseable output
#      and an out-of-set label all became "label_errors" (51 of 51), so nobody could tell WHY n stayed 0;
#      a label outside the question's criteria was even counted as a DISAGREEMENT.
#   R2 the label timeout was a fixed 120 s literal while measured interactive labelling took 100-117 s.
#   R3 every call ran serially and the whole run had no budget against the unit's TimeoutStartSec=3600.
#   R4 the scheduler skipped for host-busy forever (03:00-14:20 continuous skips): no starvation bound.
#   A1..A9 calibrator, B1..B5 scheduler, mutant * paired mutations (each must be KILLED by the cases above it).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_SRC_OVERRIDE="${JEV_ADAPTIVE_SRC:-}"; _SKIP_MUT="${JEV_ADAPTIVE_SKIP_MUTANTS:-0}"   # read before lib_assert scrubs JEV_*: lets the RED run point at the pre-fix scripts
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }

# Own fixture: HOME is NEVER reassigned (constitution §11.4.287 / operator rule); JEV_HOME roots every default path.
T="$(mktemp -d)"; _JEV_FIXTURE_DIRS+=("$T"); trap _jev_cleanup_fixtures EXIT
case "$T" in /tmp/*|/var/tmp/*|"${TMPDIR:-/tmp}"/*) ;; *) echo "FATAL: fixture outside a temp root ($T)" >&2; exit 2 ;; esac
export JEV_HOME="$T/home" JEV_STATE_DIR="$T/home/.local/state/jev" JEV_CONFIG_DIR="$T/home/.config/jev" JEV_EVIDENCE_DIR="$T/ev"
export JEV_TEST=1 JEV_NOW_EPOCH=1700000000 JEV_CALIBRATE_MIN_SAMPLE=3 GIT_SSH_COMMAND=/bin/false
mkdir -p "$JEV_STATE_DIR" "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
# hermetic host inputs (no dependence on the live /proc of a loaded host)
printf 'MemTotal:       100000000 kB\nMemAvailable:    90000000 kB\n' > "$T/meminfo_roomy"
printf 'MemTotal:       100000000 kB\nMemAvailable:    30000000 kB\n' > "$T/meminfo_tight"
export JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=unlimited JEV_NPROC_USED=100

SRC="${_SRC_OVERRIDE:-$REPO/scripts/jev}"
cd "$REPO" || exit 2   # A9 asserts the labeller does NOT inherit this cwd
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
samples() { # samples <count> [answer]
  local i; : > "$SMP"
  for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((1000+i)) --arg a "${2:-yes}" '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
fake() { # fake <name> <body> — a labeller script; every call appends one line to $T/calls.<name>
  printf '#!/usr/bin/env bash\ncat >/dev/null\necho x >> "%s/calls.%s"\n%s\n' "$T" "$1" "$2" > "$T/$1"; chmod +x "$T/$1"; : > "$T/calls.$1"; }
fake ok        'echo "{\"label\": \"yes\"}"'
fake quota     'echo "API Error: 429 weekly limit reached" >&2; exit 1'
fake invalid   'echo "{\"label\": \"maybe\"}"'
fake unparse   'echo "I think it is fine"'
fake slow      'sleep "${SLOW_S:-3}"; echo "{\"label\": \"yes\"}"'
fake conc      'echo "$(date +%s%N) 1" >> "$CONC_LOG"; sleep 1; echo "$(date +%s%N) -1" >> "$CONC_LOG"; echo "{\"label\": \"yes\"}"'
max_conc() { sort -n "$1" | awk '{c += $2; if (c > m) m = c} END {print m + 0}'; }   # max overlapping calls (start +1, end -1)
cal() { # cal <dir> [args...] — run the calibrator from <dir>; stdout $T/o, stderr $T/e, rc in $RC
  local d="$1"; shift; RC=0; bash "$d/jev-calibrate.sh" --now "$@" >"$T/o" 2>"$T/e" || RC=$?; }

run_calibrator_cases() { # run_calibrator_cases <scripts dir> -> assertions; also used to prove each mutant is killed
  local D="$1" t1 i
  rm -f "$ST" "$THR"
  # A1 a labeller that fails fast (quota) is classified cmd_failed, never agreement or disagreement, and the
  #    run gives up after JEV_CALIBRATE_FAIL_FAST consecutive failures instead of burning the whole sample.
  samples 20; : > "$T/calls.quota"; export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_FAIL_FAST=4 JEV_CALIBRATE_PARALLEL=1
  cal "$D" --sample 20
  assert_rc 0 "$RC" "A1 calibrator completes (rc 0) with a failing labeller"
  assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A1 failing labeller: n=0 labelled"
  assert_eq 4 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "A1 classified cmd_failed=4"
  assert_eq 4 "$(grep -c . "$T/calls.quota")" "A1 fail-fast: 4 calls, not 20"
  assert_eq true "$(jqn "$THR" '.per_type.gate.labeller_unavailable // false')" "A1 labeller_unavailable recorded"
  assert_eq 16 "$(jqn "$THR" '.per_type.gate.not_attempted // -1')" "A1 16 rows not attempted (never counted as errors)"
  assert_contains "$T/o" "label errors" "A1 report names label errors, not disagreement"
  assert_eq 4 "$(jqn "$ST" '.per_type.gate.label_errors // -1')" "A1 status carries label_errors"
  # A2 out-of-set label = invalid_label error (NOT a disagreement); unparseable output = unparseable
  samples 5; export JEV_CALIBRATE_ALIAS_CMD="$T/invalid" JEV_CALIBRATE_FAIL_FAST=100
  cal "$D" --sample 5
  assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A2 out-of-set label never enters n (was counted as disagreement)"
  assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label // -1')" "A2 classified invalid_label=5"
  export JEV_CALIBRATE_ALIAS_CMD="$T/unparse"; cal "$D" --sample 5
  assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.unparseable // -1')" "A2 classified unparseable=5"
  # A2b golden-FALSE (§11.4.201(1)): a true/false (risky-shape) row answered yes/no is a VALID label, never invalid_label
  : > "$SMP"; for ((i=0;i<5;i++)); do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"risk?",name:"risky",criteria:{"true":"t","false":"f"},state_text:"s",answer:"yes",confidence:0.95,endpoint:"local"}' >> "$SMP"; done
  export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; cal "$D" --sample 5
  assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "A2b yes on true/false criteria is labelled (n=5), not refused"
  assert_eq 0 "$(jqn "$THR" '.per_type.risky.label_error_classes.invalid_label // -1')" "A2b no invalid_label for yes on true/false criteria"
  # A3 timeout is its own class (fixed operator override is honoured and recorded as such)
  export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=3 JEV_CALIBRATE_LABEL_TIMEOUT=1; samples 2
  cal "$D" --sample 2
  assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A3 classified timeout=2"
  assert_eq env "$(jqn "$ST" '.labeller.timeout_source // ""' | cut -d: -f1)" "A3 explicit timeout recorded as source env"
  unset JEV_CALIBRATE_LABEL_TIMEOUT
  # A4 adaptive timeout from MEASURED latency: previous p90=100 s -> ceil(100 x 1.5)=150 s (not the old 120 literal)
  export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; samples 3
  jq -nc '{version:1,labeller:{latency_p90_s:100}}' > "$ST"
  cal "$D" --sample 3 --dry-run
  assert_contains "$T/o" "label_timeout=150s" "A4 timeout derived from measured p90 (100 s x 1.5 = 150 s)"
  rm -f "$ST"; cal "$D" --sample 3 --dry-run
  assert_contains "$T/o" "label_timeout=600s" "A4 no latency history: the timeout starts at its ceiling (600 s), never censoring the first measurement"
  # A5 in-run adaptation: history says 1 s (timeout 2 s), real calls take 3 s -> first wave times out, then the timeout grows
  export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=3 JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1; samples 4
  jq -nc '{version:1,labeller:{latency_p90_s:1}}' > "$ST"
  cal "$D" --sample 4
  assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A5 only the first call timed out"
  assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "A5 the grown timeout lets the remaining 3 calls label"
  t1="$(jqn "$ST" '.labeller.latency_p90_s // 0')"
  if awk -v p="$t1" 'BEGIN{exit !(p+0 >= 2)}'; then ok "A5 recorded p90 ($t1 s) reflects real (censored-inclusive) latency"; else fail "A5 recorded p90 ($t1 s) should be >= 2"; fi
  unset JEV_CALIBRATE_LABEL_TIMEOUT_MIN SLOW_S
  # A6 bounded parallelism: calls really overlap at P=4 (measured from the calls' own start/end stamps, not wall time,
  #    which is noise on a loaded host), never at P=1, and the outcome is identical to the serial run
  export JEV_CALIBRATE_ALIAS_CMD="$T/conc" JEV_CALIBRATE_LABEL_TIMEOUT=30 CONC_LOG="$T/conc1.log"; : > "$T/conc1.log"; samples 8
  JEV_CALIBRATE_PARALLEL=1 cal "$D" --sample 8; jq -S '.per_type' "$THR" > "$T/serial.json"
  assert_eq 1 "$(max_conc "$T/conc1.log")" "A6 P=1: never more than one call at a time"
  export CONC_LOG="$T/conc4.log"; : > "$T/conc4.log"
  JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
  jq -S '.per_type' "$THR" > "$T/par.json"
  assert_eq "$(cat "$T/serial.json")" "$(cat "$T/par.json")" "A6 parallel result is byte-identical to the serial result"
  t1="$(max_conc "$T/conc4.log")"
  if [ "$t1" -ge 2 ] && [ "$t1" -le 4 ]; then ok "A6 P=4: $t1 calls overlapped (2..4)"; else fail "A6 P=4: max overlap $t1 should be 2..4"; fi
  export CONC_LOG="$T/conc_rest.log"
  assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A6 status records the parallelism used"
  # A7 parallelism is bounded by memory headroom (§12.6): MemAvailable 30 of 100 GB -> no headroom -> serial
  JEV_MEMINFO_FILE="$T/meminfo_tight" JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
  assert_eq 1 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 tight memory caps an explicit P=4 to 1"
  JEV_NPROC_LIMIT=200 JEV_NPROC_USED=180 JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
  assert_eq 1 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 thread headroom (§12.12) caps P to 1"
  unset JEV_CALIBRATE_PARALLEL
  cal "$D" --sample 8
  assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 default on a roomy host = the declared maximum (4)"
  # A8 run budget: stop launching calls when the budget cannot hold another one; leftovers are not_attempted, not errors
  export SLOW_S=1 JEV_CALIBRATE_LABEL_TIMEOUT=2 JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_RUN_BUDGET_S=3; samples 10
  cal "$D" --sample 10
  assert_eq true "$(jqn "$ST" '.labeller.budget_exhausted // false')" "A8 budget_exhausted recorded"
  t1="$(jqn "$THR" '.per_type.gate.not_attempted // 0')"
  if [ "$t1" -ge 7 ]; then ok "A8 $t1 rows not attempted"; else fail "A8 expected >= 7 not attempted, got $t1"; fi
  assert_eq 0 "$(jqn "$THR" '.per_type.gate.label_errors')" "A8 unattempted rows are not label errors"
  unset SLOW_S JEV_CALIBRATE_LABEL_TIMEOUT JEV_CALIBRATE_PARALLEL JEV_CALIBRATE_RUN_BUDGET_S JEV_CALIBRATE_ALIAS_CMD
  # A9 the native labeller path (real template, fake cma_run): §11.4.231 ladder, neutral cwd
  cat > "$T/aliases.sh" <<EOS
cma_run() { printf '%s|%s\n' "\$PWD" "\$*" >> "$T/cma.log"; echo '{"label": "yes"}'; }
EOS
  export JEV_CALIBRATE_ALIAS_FILE="$T/aliases.sh"; : > "$T/cma.log"; samples 3
  JEV_CALIBRATE_MODEL=fable cal "$D" --alias claude --sample 3
  assert_rc 2 "$RC" "A9 fable is refused (rc 2): never a labeller tier"
  assert_eq 0 "$(grep -c . "$T/cma.log")" "A9 fable: no call made"
  JEV_CALIBRATE_MODEL=haiku cal "$D" --alias claude --sample 3
  assert_rc 2 "$RC" "A9 haiku refused without JEV_CALIBRATE_ALLOW_HAIKU=1 (§11.4.231(D.1))"
  JEV_CALIBRATE_ALLOW_HAIKU=1 JEV_CALIBRATE_MODEL=haiku cal "$D" --alias claude --sample 3
  assert_rc 0 "$RC" "A9 haiku admitted with the recorded consumer opt-in"
  assert_contains "$T/cma.log" "--model haiku" "A9 the lighter tier is what the labeller is called with"
  : > "$T/cma.log"; cal "$D" --alias claude --sample 3
  assert_contains "$T/cma.log" "--model sonnet" "A9 default tier stays sonnet"
  assert_eq 0 "$(grep -c "^$REPO|" "$T/cma.log")" "A9 the labeller never runs in the repository cwd (no project CLAUDE.md loaded per call)"
  assert_eq 3 "$(grep -c . "$T/cma.log")" "A9 three native calls made"
  unset JEV_CALIBRATE_ALIAS_FILE
}

# ---------------- scheduler ----------------
run_scheduler_cases() { # run_scheduler_cases <scripts dir>
  local D="$1" W
  W="$(mktemp -d "$T/schwrap.XXXXXX")"; cp "$D/"*.sh "$W/"; cp -r "$D/systemd" "$W/"
  printf '#!/usr/bin/env bash\necho "called $* P=${JEV_CALIBRATE_PARALLEL:-} io=$(ionice -p $$ 2>/dev/null | cut -d: -f1)" >> "%s"\n' "$T/fakecal.log" > "$W/jev-calibrate.sh"
  printf 'some avg10=0.00 avg60=0 avg300=0 total=0\n' > "$T/psi_quiet"
  printf 'some avg10=30.00 avg60=0 avg300=0 total=0\n' > "$T/psi_hot"
  echo "40.0 1 1 1/1 1" > "$T/load_busy"; echo "0.1 1 1 1/1 1" > "$T/load_quiet"
  export JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_busy" JEV_NPROC=16
  rm -f "$JEV_STATE_DIR/calibration-schedule.state.json" "$JEV_STATE_DIR/calibration-schedule.log"; : > "$T/fakecal.log"
  # B1 starvation bound: N=3 -> skips 1,2 then the 3rd busy window forces a low-priority serial run
  export JEV_CALIBRATE_MAX_BUSY_SKIPS=3
  bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1
  bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1
  assert_eq 0 "$(grep -c . "$T/fakecal.log")" "B1 two busy windows: still waiting"
  bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1
  assert_eq 1 "$(grep -c called "$T/fakecal.log")" "B1 third busy window: forced run (no starvation)"
  assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "starvation-bound" "B1 the forced run is logged with its reason"
  assert_contains "$T/fakecal.log" "P=1" "B1 forced run is serial (JEV_CALIBRATE_PARALLEL=1)"
  if command -v ionice >/dev/null 2>&1; then assert_contains "$T/fakecal.log" "io=idle" "B1 forced run is in the idle IO class"; fi
  assert_eq 0 "$(jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null)" "B1 counter reset after a run"
  # B2 a memory-PSI emergency is never overridden, however long the starvation
  export JEV_PSI_MEM_FILE="$T/psi_hot"; : > "$T/fakecal.log"
  for _ in 1 2 3 4 5; do bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; done
  assert_eq 0 "$(grep -c . "$T/fakecal.log")" "B2 memory PSI above the hard ceiling: never forced (§12.6)"
  export JEV_PSI_MEM_FILE="$T/psi_quiet"
  # B3 busy skips are counted only when there is work: a trigger below threshold is not a starved window
  rm -f "$JEV_STATE_DIR/calibration-schedule.state.json"; : > "$SMP"
  bash "$W/jev-calibrate-schedule.sh" --run trigger >"$T/so" 2>&1
  assert_contains "$T/so" "new samples" "B3 trigger without work reports below-threshold, not host-busy"
  assert_eq 0 "$(jq -r '.busy_skips // 0' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null || echo 0)" "B3 no busy skip counted without work"
  # B4 quiet host runs normally (not forced), counter stays 0
  export JEV_LOADAVG_FILE="$T/load_quiet"; : > "$T/fakecal.log"
  bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1
  assert_eq 1 "$(grep -c called "$T/fakecal.log")" "B4 quiet host: runs"
  assert_not_contains "$T/fakecal.log" "P=1" "B4 quiet host: parallelism left to the calibrator"
  # B5 the bound is validated consumer DATA
  JEV_CALIBRATE_MAX_BUSY_SKIPS=abc bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 non-integer bound: rc 2"
  JEV_CALIBRATE_MAX_BUSY_SKIPS=0 bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 zero bound: rc 2 (a bound must exist)"
  unset JEV_CALIBRATE_MAX_BUSY_SKIPS JEV_PSI_CPU_FILE JEV_PSI_MEM_FILE JEV_LOADAVG_FILE JEV_NPROC
}

run_calibrator_cases "$SRC"
run_scheduler_cases "$SRC"

# ---------------- paired mutations: each mutant MUST make the cases above fail ----------------
if [ "$_SKIP_MUT" != 1 ]; then
  mutant() { # mutant <name> <file> <old> <new> <calibrator|scheduler>
    local d before_fail="$FAIL" before_pass="$PASS" killed
    d="$(mktemp -d "$T/mut_$1.XXXXXX")"; cp "$SRC/"*.sh "$d/"; cp -r "$SRC/systemd" "$d/"
    if ! python3 - "$d/$2" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PY
    then fail "mutant $1: target text not found in $2 (no-op mutant)"; return 0; fi
    if [ "$5" = calibrator ]; then run_calibrator_cases "$d" >/dev/null 2>&1; else run_scheduler_cases "$d" >/dev/null 2>&1; fi
    killed=$((FAIL - before_fail)); FAIL=$before_fail; PASS=$before_pass
    if [ "$killed" -gt 0 ]; then ok "mutant $1 KILLED ($killed assertion(s) failed)"; else fail "mutant $1 SURVIVED"; fi
  }
  mutant invalid-as-disagreement jev-calibrate.sh 'class=invalid_label' 'class=ok' calibrator
  mutant yes-no-refused         jev-calibrate.sh '($l == "yes" or $l == "no")' 'false' calibrator
  mutant no-fail-fast            jev-calibrate.sh '[ "$consec_failed" -ge "$FAIL_FAST" ]' 'false' calibrator
  mutant fixed-timeout-literal   jev-calibrate.sh 'TO="$(timeout_from_p90 "$prev_p90")"' 'TO=120' calibrator
  mutant no-in-run-growth        jev-calibrate.sh 'TO="$(next_timeout "$TO")"' ':' calibrator
  mutant always-serial           jev-calibrate.sh 'PAR="$(calib_parallelism)"' 'PAR=1' calibrator
  mutant no-mem-cap              jev-calibrate.sh '[ "$p_mem" -lt "$p" ] && p="$p_mem"' ':' calibrator
  mutant no-budget               jev-calibrate.sh '[ "$BUDGET_HIT" = 1 ] && break' ':' calibrator
  mutant fable-admitted          jev-calibrate.sh 'use sonnet or opus" >&2; exit 2 ;;' 'use sonnet or opus" >&2 ;;' calibrator
  mutant repo-cwd                jev-calibrate.sh 'LABEL_CWD="$TMPD/cwd"' 'LABEL_CWD="$PWD"' calibrator
  mutant no-starvation-bound     jev-calibrate-schedule.sh '[ "$cnt" -ge "$MAX_SKIPS" ]' 'false' scheduler
  mutant hard-mem-overridable    jev-calibrate-schedule.sh 'hard=1' 'hard=0' scheduler
  mutant busy-before-work        jev-calibrate-schedule.sh '# WORK-CHECK-BEFORE-BUSY' 'if host_busy >/dev/null; then echo "jev-calibrate-schedule: skipped (busy)"; exit 0; fi # mutant' scheduler
fi
finish
