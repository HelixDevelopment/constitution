#!/usr/bin/env bash
# test_jev_calibrate_hard_ceiling.sh — the scheduler's HARD memory ceiling as a GENERATED cross product (round-1 review of
# vehicle/jev-calib-structural: the ceiling was tested only for kind daily with CPU and load readable, and three mutants survived).
# GATE-LOGIC test (§11.4.289(C)(2)): the calibrator is a recording stub and the host inputs are files behind the JEV_TEST seams; the
# production (no JEV_TEST) path is test_jev_calibrate_schedule_production.sh.
#
# Three grids, one cell function, one expectation rule (nothing here is a per-cell hand expectation):
#   A unusable  memory above HARD (30, default knobs) x every subset of {cpu PSI, loadavg} that is unusable x every malformation kind
#               x 4 run kinds x 8 path cells x state file {present, absent (busy_skips 0 paths)} x status file {absent, present}
#   B knobs     (MAX_MEM_PSI, HARD_MEM_PSI, memory value) profiles, above / below / at the ceiling x 4 run kinds x 8 path cells
#   C context   the other fixture constants, each varied: memory input form {quiet, missing, nonnum, full line only, full line before
#               some, above HARD} x 4 run kinds x context {used state dir, no state dir yet, corrupt state file, empty state file,
#               busy knobs at 0, busy knobs at their maximum, JEV_NPROC 1 and 64, huge MAX_BUSY_SKIPS, JEV_CALIBRATE_PARALLEL set}
#               x busy_skips {0, 16} (the trigger kind has no work without a state dir: that combination does not exist)
# Held constant, with the reason: the calibrator stub exits 0 (no refusal cell ever runs it; its exit codes are the adaptive suite's
# subject), one sample row and TRIGGER_N=1 (the trigger threshold is T6 of test_jev_calibrate_schedule.sh), JEV_TEST=1 (the other
# value is the production test), flock present (its absence is refused before any input is read).
# Expectation: rc 0 (rc 2 when the memory input is unusable), nothing on stderr, one note per unusable input; hard = the memory value is above HARD_MEM_PSI. Memory unusable:
# no run, state file unchanged, "fail closed". Else busy = hard or another input busy or the value above MAX_MEM_PSI: not busy ->
# run, busy_skips 0; hard -> no run, busy_skips+1, "never overridden"; busy_skips+1 >= MAX -> forced run at parallel 1; else skip.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }
make_fixture_env calhard
export JEV_TEST=1 JEV_CALIBRATE_TRIGGER_N=1

WR="$T/wrap"; mkdir -p "$WR"; cp "$REPO/scripts/jev/"*.sh "$WR/"; cp -r "$REPO/scripts/jev/systemd" "$WR/"
printf '#!/usr/bin/env bash\necho "called $* par=${JEV_CALIBRATE_PARALLEL:-}" >> "$FAKE_LOG"\n' > "$WR/jev-calibrate.sh"

F="$T/in"; mkdir -p "$F/dir"
: > "$F/empty"
echo 'garbage without a some line' > "$F/garbage_psi"; echo garbage > "$F/garbage_load"
echo 'some avg10=abc avg60=0 avg300=0 total=0' > "$F/nonnum_psi"; echo 'abc 0.1 0.1 1/1 1' > "$F/nonnum_load"
echo 'some avg10=-1.00 avg60=0 avg300=0 total=0' > "$F/negative_psi"; echo '-1.00 0.1 0.1 1/1 1' > "$F/negative_load"
echo 'some avg10=0.00 avg60=0 avg300=0 total=0' > "$F/quiet_psi"; echo '0.00 0.00 0.00 1/1 1' > "$F/quiet_load"
echo 'some avg10=100.00 avg60=1 avg300=1 total=1' > "$F/busy_cpu"; echo '5000.0 1 1 1/1 1' > "$F/busy_load"
echo 'some avg10=30.00 avg60=0 avg300=0 total=0' > "$F/mem30"
echo 'full avg10=30.00 avg60=0 avg300=0 total=0' > "$F/fullonly"
printf 'full avg10=0.00 avg60=0 avg300=0 total=0\nsome avg10=30.00 avg60=0 avg300=0 total=0\n' > "$F/fullfirst"
echo 'some avg10=0.00' > "$F/noperm"; chmod 000 "$F/noperm"
jq -nc '{ts:5000,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' > "$F/sample.jsonl"
STATUS_JSON='{"version":1,"samples_watermark_ts":10,"inputs_fingerprint":"older-inputs","last_run_ts":1}'

KINDS_MAL="missing empty garbage nonnum negative dir noperm readerr mixed"
if [ "$(id -u)" = 0 ]; then KINDS_MAL="missing empty garbage nonnum negative dir readerr mixed"; assert_skip "noperm inputs need a non-root user"; fi
RUN_KINDS="daily weekly trigger stale"
PATHS="quiet:0:16 quiet:5:16 quiet:16:16 skip:0:16 skip:5:16 forced:0:1 forced:5:6 forced:16:16"

bad_path() { # bad_path <cpu|load> <malformation>
  local form=psi; [ "$1" = load ] && form=load
  case "$2" in
    missing) printf '%s' "$F/no_such_$1" ;;
    empty) printf '%s' "$F/empty" ;;
    garbage|nonnum|negative) printf '%s' "$F/$2_$form" ;;
    dir) printf '%s' "$F/dir" ;;
    noperm) printf '%s' "$F/noperm" ;;
    readerr) printf '%s' /proc/self/mem ;;
    mixed) case "$1" in cpu) printf '%s' "$F/nonnum_psi" ;; load) printf '%s' "$F/dir" ;; esac ;;
  esac
}
cnt() { local line; CN=0; while IFS= read -r line; do case "$line" in *"$2"*) CN=$((CN + 1)) ;; esac; done <<<"$1"; }

# cell <script> <cell dir> <knobs maxmem,hard,memvalue> <others subset> <malformation> <run kind> <path:start:max> <context> <memform>
cell() {
  local script="$1" d="$2" knobs="$3" sub="$4" mal="$5" kind="$6" pp="$7" ctx="$8" form="$9" v=""
  local path start max maxmem hardk val st="$d/state" before="absent" after="absent"
  IFS=: read -r path start max <<<"$pp"; IFS=, read -r maxmem hardk val <<<"$knobs"
  local cpu="$F/quiet_psi" load="$F/quiet_load" mem="$d/mem" bc=0 bl=0 bm=0 other=0 sfile=valid status=0 nproc=8
  local -a envs=()
  mkdir -p "$d"; : > "$d/fake.log"
  case ",$sub," in *,cpu,*) cpu="$(bad_path cpu "$mal")"; bc=1 ;; esac
  case ",$sub," in *,load,*) load="$(bad_path load "$mal")"; bl=1 ;; esac
  case "$form" in
    value) printf 'some avg10=%s avg60=0 avg300=0 total=0\n' "$val" > "$mem" ;;
    quiet) mem="$F/quiet_psi"; val=0.00 ;;
    missing) mem="$F/no_such_mem"; bm=1 ;;
    nonnum) mem="$F/nonnum_psi"; bm=1 ;;
    fullonly) mem="$F/fullonly"; bm=1 ;;
    fullfirst) mem="$F/fullfirst"; val=30.00 ;;
    high) mem="$F/mem30"; val=30.00 ;;
  esac
  if [ "$path" != quiet ]; then
    if [ "$bc" = 0 ]; then cpu="$F/busy_cpu"; other=1; elif [ "$bl" = 0 ]; then load="$F/busy_load"; other=1; fi
  fi
  case "$ctx" in
    plain) ;;
    status) status=1 ;;
    nostate) sfile=absent ;;
    nostate-status) sfile=absent; status=1 ;;
    used) status=1; mkdir -p "$st"; echo '1 run kind=daily' > "$st/calibration-schedule.log"; : > "$st/calibration-schedule.lock"; : > "$st/jev-calibrate.lock"; echo '{}' > "$st/jev-thresholds.json" ;;
    nodir) sfile=nodir ;;
    corrupt) sfile=corrupt ;;
    emptyfile) sfile=empty ;;
    knobs0) envs+=(JEV_CALIBRATE_MAX_CPU_PSI=0 JEV_CALIBRATE_MAX_LOAD_PER_CPU=0) ;;
    knobsmax) envs+=(JEV_CALIBRATE_MAX_CPU_PSI=99 JEV_CALIBRATE_MAX_LOAD_PER_CPU=1000) ;;
    nproc1) nproc=1 ;;
    nproc64) nproc=64 ;;
    hugeskips) max=1000000 ;;
    parallel) envs+=(JEV_CALIBRATE_PARALLEL=4) ;;
  esac
  if [ "$sfile" != nodir ]; then
    mkdir -p "$st"; cp "$F/sample.jsonl" "$st/calibration-samples.jsonl"
    case "$sfile" in
      valid) printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$start" > "$st/calibration-schedule.state.json" ;;
      corrupt) echo 'not json {' > "$st/calibration-schedule.state.json" ;;
      empty) : > "$st/calibration-schedule.state.json" ;;
    esac
    [ "$status" = 0 ] || printf '%s\n' "$STATUS_JSON" > "$st/jev-calibration-status.json"
  fi
  [ "$sfile" = valid ] || start=0   # an absent, empty or corrupt state file reads as busy_skips 0
  [ ! -f "$st/calibration-schedule.state.json" ] || before="x$(<"$st/calibration-schedule.state.json")"
  [ "$maxmem" = - ] || envs+=(JEV_CALIBRATE_MAX_MEM_PSI="$maxmem")
  [ "$hardk" = - ] || envs+=(JEV_CALIBRATE_HARD_MEM_PSI="$hardk")
  local rc=0
  env ${envs[@]+"${envs[@]}"} FAKE_LOG="$d/fake.log" JEV_STATE_DIR="$st" JEV_CALIBRATE_MAX_BUSY_SKIPS="$max" JEV_NPROC="$nproc" \
    JEV_PSI_CPU_FILE="$cpu" JEV_PSI_MEM_FILE="$mem" JEV_LOADAVG_FILE="$load" bash "$script" --run "$kind" >"$d/o" 2>"$d/e" || rc=$?
  local out err calls log="" skips=absent want_calls="" want_skips extra="" hard=0 memhigh=0 n
  out="$(<"$d/o")"; err="$(<"$d/e")"; calls="$(<"$d/fake.log")"
  [ ! -f "$st/calibration-schedule.log" ] || log="$(<"$st/calibration-schedule.log")"
  if [ -f "$st/calibration-schedule.state.json" ]; then
    after="x$(<"$st/calibration-schedule.state.json")"; skips="?"; [[ "$after" =~ \"busy_skips\":([0-9]+) ]] && skips="${BASH_REMATCH[1]}"
  fi
  local want_rc=0; [ "$bm" = 0 ] || want_rc=2
  [ "$rc" = "$want_rc" ] || v+="rc=$rc want $want_rc"$'\n'
  [ -z "$err" ] || v+="stderr: ${err%%$'\n'*}"$'\n'
  n=$((bc + bl + bm))
  cnt "$out" 'unreadable:'; [ "$CN" = "$n" ] || v+="stdout notes=$CN want $n"$'\n'
  cnt "$log" " warn kind="; [ "$CN" = "$n" ] || v+="log warn lines=$CN want $n"$'\n'
  [ "$kind" != weekly ] || extra=" --sample 200"
  if [ "$bm" = 1 ]; then
    [ "$after" = "$before" ] || v+="a refusal changed the state file"$'\n'
    cnt "$log" "skip kind=$kind reason=fail-closed-memory-ceiling"; [ "$CN" = 1 ] || v+="no single fail-closed log line"$'\n'
    cnt "$out" "skipped (memory pressure cannot be measured: fail closed"; [ "$CN" = 1 ] || v+="no single fail-closed skip line on stdout"$'\n'
  else
    awk -v a="$val" -v b="${hardk/#-/20}" 'BEGIN{exit !(a+0 > b+0)}' && hard=1
    awk -v a="$val" -v b="${maxmem/#-/5}" 'BEGIN{exit !(a+0 > b+0)}' && memhigh=1
    want_skips="$skips"
    if [ "$hard" = 0 ] && [ "$other" = 0 ] && [ "$memhigh" = 0 ]; then
      want_calls="called --now$extra par="; [ "$ctx" != parallel ] || want_calls="called --now$extra par=4"; want_skips=0
    elif [ "$hard" = 1 ]; then
      want_skips=$((start + 1))
      cnt "$out" "never overridden"; [ "$CN" = 1 ] || v+="stdout does not say the hard ceiling is never overridden"$'\n'
      cnt "$log" "hard-mem-ceiling"; [ "$CN" = 1 ] || v+="no single hard-mem-ceiling log line"$'\n'
      cnt "$log" "starvation-bound"; [ "$CN" = 0 ] || v+="starvation override logged above the hard ceiling"$'\n'
    elif [ $((start + 1)) -ge "$max" ]; then
      want_calls="called --now$extra par=1"; want_skips=0
    else
      want_skips=$((start + 1))
    fi
    [ "$skips" = "$want_skips" ] || v+="busy_skips=$skips want $want_skips"$'\n'
  fi
  [ "$calls" = "$want_calls" ] || v+="calibrator calls [$calls] want [$want_calls]"$'\n'
  printf '%s' "$v" > "$d/verdict"
}

CELLS=()   # "<knobs> <others> <mal> <kind> <path> <context> <memform>"
# grid A
for s in - cpu load cpu,load; do
  mals="$KINDS_MAL"; [ "$s" != - ] || mals=none
  for m in $mals; do for k in $RUN_KINDS; do for p in $PATHS; do
    CELLS+=("-,-,30.00 $s $m $k $p plain value" "-,-,30.00 $s $m $k $p status value")
    case "$p" in *:0:*) CELLS+=("-,-,30.00 $s $m $k $p nostate value" "-,-,30.00 $s $m $k $p nostate-status value") ;; esac
  done; done; done
done
NA=${#CELLS[@]}
# grid B
KNOBS="50,-,30.00 -,-,20.01 -,8,8.50 100,60,61.00 0,0,0.01 -,-,100.00 90,0,1.00 50,-,20.00 -,8,8.00 100,100,100.00"
for kn in $KNOBS; do for k in $RUN_KINDS; do for p in $PATHS; do CELLS+=("$kn - none $k $p plain value"); done; done; done
NB=$(( ${#CELLS[@]} - NA ))
# grid C
FORMS="quiet missing nonnum fullonly fullfirst high"
CONTEXTS="used nodir corrupt emptyfile knobs0 knobsmax nproc1 nproc64 hugeskips parallel"
for f in $FORMS; do for k in $RUN_KINDS; do for c in $CONTEXTS; do for p in quiet:0:16 quiet:16:16; do
  [ "$k/$c" != trigger/nodir ] || continue
  CELLS+=("-,-,- - none $k $p $c $f")
done; done; done; done
NC=$(( ${#CELLS[@]} - NA - NB ))

PAR=$(( $(nproc 2>/dev/null || echo 2) / 2 )); [ "$PAR" -ge 1 ] || PAR=1; [ "$PAR" -le 6 ] || PAR=6
STRIDE=797
matrix() { # matrix <script> <out dir> <stop|all> — sets M_RUN, M_BAD ("stop": stride order, ends at the first batch with a mismatch)
  local script="$1" out="$2" mode="$3" i n d batch=() total=${#CELLS[@]}
  local kn s m k p c f
  M_RUN=0; M_BAD=0; mkdir -p "$out"
  for (( i = 0; i < total; i++ )); do
    n=$i; [ "$mode" != stop ] || n=$(( (i * STRIDE) % total ))
    read -r kn s m k p c f <<<"${CELLS[$n]}"
    d="$out/$n"; mkdir -p "$d"; printf '%s\n' "${CELLS[$n]}" > "$d/id"
    cell "$script" "$d" "$kn" "$s" "$m" "$k" "$p" "$c" "$f" &
    batch+=("$d")
    while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do wait -n || true; done
    if [ "$mode" = stop ] && [ "${#batch[@]}" -ge $((PAR * 4)) ]; then
      tally; batch=(); [ "$M_BAD" = 0 ] || return 0
    fi
  done
  tally
}
tally() {
  local d
  wait
  for d in ${batch[@]+"${batch[@]}"}; do
    M_RUN=$((M_RUN + 1))
    if [ ! -f "$d/verdict" ] || [ -s "$d/verdict" ]; then M_BAD=$((M_BAD + 1)); fi
  done
}

matrix "$WR/jev-calibrate-schedule.sh" "$T/real" all
NK=$(wc -w <<<"$KINDS_MAL")
assert_eq $(( (1 + 3 * NK) * 4 * (8 * 2 + 3 * 2) )) "$NA" "grid A has every cell of (1 + 3 unusable subsets x $NK kinds) x 4 run kinds x 22 path/file cells"
assert_eq $(( 10 * 4 * 8 )) "$NB" "grid B has 10 knob profiles x 4 run kinds x 8 path cells"
assert_eq $(( (6 * 4 * 10 - 6) * 2 )) "$NC" "grid C has 6 memory forms x 4 run kinds x 10 contexts x 2 starts, less trigger without a state dir"
a=$STRIDE; b=${#CELLS[@]}; while [ "$b" -gt 0 ]; do t=$((a % b)); a=$b; b=$t; done
assert_eq 1 "$a" "the mutants' stride order is a permutation of the cells"
assert_eq "${#CELLS[@]}" "$M_RUN" "every cell ran (${#CELLS[@]})"
assert_eq "${#CELLS[@]}" "$(find "$T/real" -name verdict | wc -l)" "every cell wrote a verdict"
assert_eq 0 "$M_BAD" "every cell behaves as the rule says"
if [ "$M_BAD" != 0 ]; then
  shown=0
  for d in "$T/real"/*; do
    [ -s "$d/verdict" ] || continue
    printf '# mismatch %s: %s\n' "$(<"$d/id")" "$(tr '\n' ';' < "$d/verdict")"; shown=$((shown + 1)); [ "$shown" -lt 12 ] || break
  done
fi
printf '#!/usr/bin/env bash\nexit 0\n' > "$T/inert.sh"
cell "$T/inert.sh" "$T/ctl" -,-,30.00 - none daily quiet:0:16 plain value
if [ -s "$T/ctl/verdict" ]; then ok "control: a scheduler that does nothing is reported as a mismatch"; else fail "control: the checker passed a scheduler that does nothing"; fi

# ---- mutants: each is ONE edit of a copy of the scheduler; a cell must report a mismatch. A target that is not there exactly once,
# or a copy that does not parse, is a MUTANT-SETUP-ERROR (a FAIL) and never a kill.
mutant() { # mutant <name> <old> <new>
  local name="$1" d="$T/mut_$1" f
  mkdir -p "$d"; cp "$WR"/*.sh "$d/"; cp -r "$WR/systemd" "$d/"; f="$d/jev-calibrate-schedule.sh"
  python3 -I - "$f" "$2" "$3" <<'PYM' || { fail "MUTANT-SETUP-ERROR $name: the target text is not there exactly once"; return 0; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
  bash -n "$f" 2>/dev/null || { fail "MUTANT-SETUP-ERROR $name: the mutated file does not parse"; return 0; }
  matrix "$f" "$d/cells" stop
  if [ "$M_BAD" -gt 0 ]; then ok "mutant $name is KILLED ($M_BAD mismatching cell(s) in the first $M_RUN)"; else fail "mutant $name SURVIVED all $M_RUN cells"; fi
}
HARDIF='  if over "$mem" "$HARD_MEM"; then hard=1; fi'
hard_if() { printf '  if %s && over "$mem" "$HARD_MEM"; then hard=1; fi' "$1"; }
# the round-1 review's surviving mutants
mutant H1_hard_needs_cpu_readable "$HARDIF" "$(hard_if '[ -n "$CPU_V" ]')"
mutant H2_hard_not_on_weekly "$HARDIF" "$(hard_if '[ "$kind" != weekly ]')"
mutant H3_hard_needs_load_readable "$HARDIF" "$(hard_if '[ -n "$LOAD_V" ]')"
# the same class along every other dimension
mutant own-hard-not-on-daily "$HARDIF" "$(hard_if '[ "$kind" != daily ]')"
mutant own-hard-not-on-trigger "$HARDIF" "$(hard_if '[ "$kind" != trigger ]')"
mutant own-hard-not-on-stale "$HARDIF" "$(hard_if '[ "$kind" != stale ]')"
mutant own-hard-needs-state-file "$HARDIF" "$(hard_if '[ -f "$SCHED_STATE" ]')"
mutant own-hard-needs-no-status "$HARDIF" "$(hard_if '[ ! -f "$STATE/jev-calibration-status.json" ]')"
mutant own-hard-needs-zero-skips "$HARDIF" "$(hard_if '[ "$(skips_get)" = 0 ]')"
mutant own-hard-only-below-max-skips "$HARDIF" "$(hard_if '[ $(( $(skips_get) + 1 )) -lt "$MAX_SKIPS" ]')"
mutant own-hard-needs-default-maxmem "$HARDIF" "$(hard_if '[ "$MAX_MEM_PSI" = 5 ]')"
mutant own-hard-needs-default-nproc "$HARDIF" "$(hard_if '[ "${JEV_NPROC:-}" = 8 ]')"
mutant own-hard-fixed-at-20 'over "$mem" "$HARD_MEM"; then hard=1' 'over "$mem" 20; then hard=1'
mutant own-hard-inclusive 'over "$mem" "$HARD_MEM"; then hard=1' '! over "$HARD_MEM" "$mem"; then hard=1'
mutant own-o3-revert 'reason=""; [ "$hard" = 0 ] || reason="mem-psi-avg10=$mem"; }' 'reason=""; }'
mutant own-forced-overrides-hard 'if [ "$hard" = 1 ]; then
      log' 'if [ "$hard" = 1 ] && [ "$cnt" -lt "$MAX_SKIPS" ]; then
      log'
mutant F4_some_or_full "awk '\$1==\"some\"{" "awk '(\$1==\"some\"||\$1==\"full\"){"
chmod 600 "$F/noperm"
finish
