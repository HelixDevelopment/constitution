#!/usr/bin/env bash
# test_jev_calibrate_unreadable_matrix.sh — the scheduler's UNUSABLE host inputs, as a GENERATED cross product (operator decision
# 2026-12-16, docs/findings/jev_scheduler_unreadable_psi_policy.md). It replaces the hand-listed T5m cases of
# test_jev_calibrate_schedule.sh, which pinned the instance a review had named and not the class. GATE-LOGIC test (§11.4.289(C)(2)):
# the calibrator is a recording stub, the host inputs are files behind the JEV_TEST seams; it proves what the SCHEDULER decides.
#
# Dimensions (every combination is one cell; the cell count is checked against the arithmetic of these tables, not the loop):
#   inputs   every subset of {cpu PSI, memory PSI, loadavg} that is unusable (the empty subset is the golden-false), times every
#            malformation kind: missing, empty, garbage (no number where one is expected), nonnum, negative, directory, no read
#            permission, read error (/proc/self/mem: -r is true, read() fails), mixed (a different kind per input); plus "nopsi",
#            a kernel with no PSI at all (no /proc/pressure), for the subsets that contain both PSI inputs.
#   kind     daily, weekly, trigger, stale (each set up so that it HAS work)
#   path     quiet, busy-skip, forced (starvation bound reached), each with busy_skips 0, non-zero and >= MAX where the path allows
#            it (busy-skip from >= MAX does not exist: that is the forced path):
#              quiet:0  quiet:5  quiet:16(=MAX)  skip:0  skip:5  forced:0(MAX=1)  forced:5(MAX=6)  forced:16(MAX=16)
#            "busy" is produced by an input that is NOT unusable; with all three unusable there is none (the memory refusal
#            comes first there anyway).
#   files    the persisted artifacts are dimensions too (round-1 review, mutants F7/F8: a refusal that fired only when a state file
#            existed, or only before the first calibration): the STATE file present (valid, holding busy_skips) or ABSENT (only the
#            busy_skips 0 paths), and the calibration STATUS file absent (this file, shard 1) or present with work still to do
#            (test_jev_calibrate_unreadable_matrix_status.sh, shard 2, which sources this file with MATRIX_SHARD=status).
# Expectation per cell: rc 0; nothing on stderr; exactly one note per unusable input on stdout and one warn line in the log,
# naming that input, and none for a usable one; memory unusable: calibrator NOT run, the refusal logged and printed, busy_skips
# unchanged (the state file byte for byte, or still absent), never a starvation override; otherwise quiet runs (and resets busy_skips), busy-skip does not run (busy_skips+1),
# forced runs at parallel 1 (and resets).
# Mutants (round-5 review's, adopted verbatim in effect, plus own and the earlier T5m ones) must each be killed by a cell.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }
make_fixture_env calunr
export JEV_TEST=1 JEV_NPROC=8 JEV_CALIBRATE_TRIGGER_N=1

WR="$T/wrap"; mkdir -p "$WR"; cp "$REPO/scripts/jev/"*.sh "$WR/"; cp -r "$REPO/scripts/jev/systemd" "$WR/"
printf '#!/usr/bin/env bash\necho "called $* par=${JEV_CALIBRATE_PARALLEL:-}" >> "$FAKE_LOG"\n' > "$WR/jev-calibrate.sh"

F="$T/in"; mkdir -p "$F/dir" "$F/nopsi"
: > "$F/empty"
echo 'garbage without a some line' > "$F/garbage_psi"; echo garbage > "$F/garbage_load"
echo 'some avg10=abc avg60=0 avg300=0 total=0' > "$F/nonnum_psi"; echo 'abc 0.1 0.1 1/1 1' > "$F/nonnum_load"
echo 'some avg10=-1.00 avg60=0 avg300=0 total=0' > "$F/negative_psi"; echo '-1.00 0.1 0.1 1/1 1' > "$F/negative_load"
echo 'some avg10=0.00 avg60=0 avg300=0 total=0' > "$F/quiet_psi"; echo '0.10 0.10 0.10 1/1 1' > "$F/quiet_load"
echo 'some avg10=42.00 avg60=1 avg300=1 total=1' > "$F/busy_cpu"; echo '30.0 1 1 1/1 1' > "$F/busy_load"
echo 'some avg10=9.00 avg60=0 avg300=0 total=0' > "$F/busy_mem"   # above MAX_MEM_PSI 5, below HARD_MEM_PSI 20
echo 'some avg10=0.00' > "$F/noperm"; chmod 000 "$F/noperm"
jq -nc '{ts:5000,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' > "$F/sample.jsonl"

KINDS_MAL="missing empty garbage nonnum negative dir noperm readerr mixed"
if [ "$(id -u)" = 0 ]; then KINDS_MAL="missing empty garbage nonnum negative dir readerr mixed"; assert_skip "noperm inputs need a non-root user"; fi
SUBSETS="cpu mem load cpu,mem cpu,load mem,load cpu,mem,load"
RUN_KINDS="daily weekly trigger stale"
PATHS="quiet:0:16 quiet:5:16 quiet:16:16 skip:0:16 skip:5:16 forced:0:1 forced:5:6 forced:16:16"
STATES=("-/none")
for s in $SUBSETS; do
  for m in $KINDS_MAL; do STATES+=("$s/$m"); done
  case "$s" in cpu,mem|cpu,mem,load) STATES+=("$s/nopsi") ;; esac
done

bad_path() { # bad_path <cpu|mem|load> <malformation> -> the path handed to the scheduler
  local form=psi; [ "$1" = load ] && form=load
  case "$2" in
    missing) printf '%s' "$F/no_such_$1" ;;
    nopsi) if [ "$1" = load ]; then printf '%s' "$F/no_such_load"; else printf '%s' "$F/no_pressure_dir/$1"; fi ;;
    empty) printf '%s' "$F/empty" ;;
    garbage|nonnum|negative) printf '%s' "$F/$2_$form" ;;
    dir) printf '%s' "$F/dir" ;;
    noperm) printf '%s' "$F/noperm" ;;
    readerr) printf '%s' /proc/self/mem ;;
    mixed) case "$1" in cpu) printf '%s' "$F/no_such_cpu" ;; mem) printf '%s' "$F/nonnum_psi" ;; load) printf '%s' "$F/dir" ;; esac ;;
  esac
}

MATRIX_SHARD="${MATRIX_SHARD:-nostatus}"   # nostatus | status (set by the shard 2 file; a plain shell variable, never exported)
case "$MATRIX_SHARD" in nostatus|status) ;; *) echo "FATAL: MATRIX_SHARD must be nostatus or status" >&2; exit 2 ;; esac
STATUS_JSON='{"version":1,"samples_watermark_ts":10,"inputs_fingerprint":"older-inputs","last_run_ts":1}'   # trigger and stale still HAVE work

# cell <script> <cell dir> <subset|-> <malformation> <run kind> <path> <start> <max> <state file: valid|absent> — runs one cell and writes <cell dir>/verdict:
# empty = as expected, else one line per mismatch.
cell() {
  local script="$1" d="$2" sub="$3" mal="$4" kind="$5" path="$6" start="$7" max="$8" sf="$9" v="" before="absent"
  local cpu="$F/quiet_psi" mem="$F/quiet_psi" load="$F/quiet_load" bc=0 bm=0 bl=0 in_s=",$3,"
  mkdir -p "$d/state"; : > "$d/fake.log"; : > "$d/state/calibration-schedule.log"
  cp "$F/sample.jsonl" "$d/state/calibration-samples.jsonl"
  if [ "$sf" = valid ]; then before="{\"version\":1,\"busy_skips\":$start,\"updated_ts\":1}"; printf '%s\n' "$before" > "$d/state/calibration-schedule.state.json"; fi
  [ "$MATRIX_SHARD" != status ] || printf '%s\n' "$STATUS_JSON" > "$d/state/jev-calibration-status.json"
  case "$in_s" in *,cpu,*) cpu="$(bad_path cpu "$mal")"; bc=1 ;; esac
  case "$in_s" in *,mem,*) mem="$(bad_path mem "$mal")"; bm=1 ;; esac
  case "$in_s" in *,load,*) load="$(bad_path load "$mal")"; bl=1 ;; esac
  if [ "$path" != quiet ]; then
    if [ "$bc" = 0 ]; then cpu="$F/busy_cpu"; elif [ "$bl" = 0 ]; then load="$F/busy_load"; elif [ "$bm" = 0 ]; then mem="$F/busy_mem"; fi
  fi
  local rc=0
  FAKE_LOG="$d/fake.log" JEV_STATE_DIR="$d/state" JEV_CALIBRATE_MAX_BUSY_SKIPS="$max" JEV_PSI_CPU_FILE="$cpu" JEV_PSI_MEM_FILE="$mem" \
    JEV_LOADAVG_FILE="$load" bash "$script" --run "$kind" >"$d/o" 2>"$d/e" || rc=$?
  local out log calls err state skips line n
  out="$(<"$d/o")"; err="$(<"$d/e")"; calls="$(<"$d/fake.log")"; log="$(<"$d/state/calibration-schedule.log")"
  state=absent; skips=absent
  if [ -f "$d/state/calibration-schedule.state.json" ]; then
    state="$(<"$d/state/calibration-schedule.state.json")"; skips="?"; [[ "$state" =~ \"busy_skips\":([0-9]+) ]] && skips="${BASH_REMATCH[1]}"
  fi
  local want_rc=0; [ "$bm" = 0 ] || want_rc=2   # operator decision 2026-12-16: only the unreadable-memory refusal fails the unit
  [ "$rc" = "$want_rc" ] || v+="rc=$rc want $want_rc"$'\n'
  [ -z "$err" ] || v+="stderr: ${err%%$'\n'*}"$'\n'
  cnt "$out" 'unreadable:'; n=$CN; [ "$n" = $((bc + bm + bl)) ] || v+="stdout notes=$n want $((bc + bm + bl))"$'\n'
  cnt "$log" " warn kind="; n=$CN; [ "$n" = $((bc + bm + bl)) ] || v+="log warn lines=$n want $((bc + bm + bl))"$'\n'
  local one tag what p
  for one in "cpu $bc psi-unreadable cpu_pressure_file $cpu" "mem $bm psi-unreadable memory_pressure_file $mem" "load $bl loadavg-unreadable load_average_file $load"; do
    read -r _ n tag what p <<<"$one"; what="${what//_/ }"
    cnt "$out" "jev-calibrate-schedule: $tag: $what $p cannot be read"; [ "$CN" = "$n" ] || v+="stdout note for '$what' not exactly $n"$'\n'
    cnt "$log" "warn kind=$kind $tag($what $p) cannot be used"; [ "$CN" = "$n" ] || v+="log note for '$what' not exactly $n"$'\n'
  done
  local want_calls want_skips extra=""
  [ "$kind" != weekly ] || extra=" --sample 200"
  if [ "$bm" = 1 ]; then
    want_calls=""; want_skips="$skips"
    [ "$state" = "$before" ] || v+="a refusal changed the state file: [$state] was [$before]"$'\n'
    cnt "$log" "skip kind=$kind reason=fail-closed-memory-ceiling"; [ "$CN" = 1 ] || v+="no single fail-closed log line"$'\n'
    cnt "$out" "skipped (memory pressure cannot be measured: fail closed; the starvation bound never overrides this)"; [ "$CN" -ge 1 ] || v+="stdout lacks the exact refusal line"$'\n'
    cnt "$log" "starvation-bound"; [ "$CN" = 0 ] || v+="starvation override logged over a memory refusal"$'\n'
  else
    cnt "$log" "fail-closed"; [ "$CN" = 0 ] || v+="refused although memory PSI is usable"$'\n'
    case "$path" in
      quiet) want_calls="called --now$extra par="; want_skips=0 ;;
      skip) want_calls=""; want_skips=$((start + 1)); cnt "$out" "skipped ("; [ "$CN" = 1 ] || v+="no busy-skip line"$'\n' ;;
      forced) want_calls="called --now$extra par=1"; want_skips=0
        cnt "$log" "run kind=$kind reason=starvation-bound"; [ "$CN" = 1 ] || v+="forced run not logged"$'\n' ;;
    esac
  fi
  [ "$calls" = "$want_calls" ] || v+="calibrator calls [$calls] want [$want_calls]"$'\n'
  [ "$skips" = "$want_skips" ] || v+="busy_skips=$skips want $want_skips"$'\n'
  printf '%s' "$v" > "$d/verdict"
}
cnt() { # cnt <text> <fixed string> -> CN = the number of lines of <text> that contain it (no subprocess: the cell is the hot path)
  local line; CN=0
  while IFS= read -r line; do case "$line" in *"$2"*) CN=$((CN + 1)) ;; esac; done <<<"$1"
}
count() { cnt "$1" "$2"; printf '%s' "$CN"; }

CELLS=()
for st in "${STATES[@]}"; do for kind in $RUN_KINDS; do for p in $PATHS; do
  CELLS+=("$st $kind $p valid")
  case "$p" in *:0:*) CELLS+=("$st $kind $p absent") ;; esac   # an absent state file reads as busy_skips 0
done; done; done
# matrix <script> <out dir> <stop|all> — runs the cells PAR at a time. "all" runs them in table order. "stop" (mutants) visits the
# same cells in a fixed stride order (every table region early) and ends at the first batch with a mismatch; a surviving mutant
# visits every cell. Sets M_RUN (cells run), M_BAD (cells with a mismatch).
PAR=$(( $(nproc 2>/dev/null || echo 2) / 2 )); [ "$PAR" -ge 1 ] || PAR=1; [ "$PAR" -le 6 ] || PAR=6
STRIDE=797   # prime; that it is coprime with the cell count (so the stride order is a permutation) is checked below
matrix() {
  local script="$1" out="$2" mode="$3" st kind p sf path start max i n d batch=() total=${#CELLS[@]}
  M_RUN=0; M_BAD=0; mkdir -p "$out"
  for (( i = 0; i < total; i++ )); do
    n=$i; [ "$mode" != stop ] || n=$(( (i * STRIDE) % total ))
    read -r st kind p sf <<<"${CELLS[$n]}"; IFS=: read -r path start max <<<"$p"
    d="$out/$n"; mkdir -p "$d"; printf '%s/%s/%s/state-%s/%s\n' "$st" "$kind" "$p" "$sf" "$MATRIX_SHARD" > "$d/id"
    cell "$script" "$d" "${st%/*}" "${st#*/}" "$kind" "$path" "$start" "$max" "$sf" &
    batch+=("$d")
    while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do wait -n || true; done
    if [ "$mode" = stop ] && [ "${#batch[@]}" -ge $((PAR * 4)) ]; then
      tally; batch=(); [ "$M_BAD" = 0 ] || return 0
    fi
  done
  tally
}
tally() { # waits for the cells in flight and counts them; a cell that wrote no verdict is a mismatch
  local d
  wait
  for d in ${batch[@]+"${batch[@]}"}; do
    M_RUN=$((M_RUN + 1))
    if [ ! -f "$d/verdict" ] || [ -s "$d/verdict" ]; then M_BAD=$((M_BAD + 1)); fi
  done
}

matrix "$WR/jev-calibrate-schedule.sh" "$T/real" all
# the count check: 1 golden-false state + 7 subsets x the malformation kinds + 2 nopsi states, x 4 run kinds x 8 path cells
NK=$(wc -w <<<"$KINDS_MAL"); WANT=$(( (1 + 7 * NK + 2) * 4 * (8 + 3) ))
a=$STRIDE; b=$WANT; while [ "$b" -gt 0 ]; do t=$((a % b)); a=$b; b=$t; done
assert_eq 1 "$a" "matrix: the mutants' stride order is a permutation of the cells (stride coprime with the cell count)"
assert_eq "$WANT" "$M_RUN" "matrix ($MATRIX_SHARD): every cell ran ($WANT = (1 + 7 subsets x $NK kinds + 2 nopsi) x 4 run kinds x (8 path cells with a state file + 3 without))"
assert_eq "$WANT" "$(cat "$T/real"/*/id | sort -u | wc -l)" "matrix: the cell ids are all different (no cell stands in for another)"
assert_eq "$WANT" "$(find "$T/real" -name verdict | wc -l)" "matrix: every cell wrote a verdict"
assert_eq 0 "$M_BAD" "matrix: every cell behaves as the policy says"
if [ "$M_BAD" != 0 ]; then
  shown=0
  for d in "$T/real"/*; do
    [ -s "$d/verdict" ] || continue
    printf '# mismatch %s: %s\n' "$(<"$d/id")" "$(tr '\n' ';' < "$d/verdict")"; shown=$((shown + 1)); [ "$shown" -lt 12 ] || break
  done
fi

# control needles (§11.4.273): the instrument can see a line and does not see an absent one; and the CHECKER can report a mismatch:
# a usable cell judged as if its memory input were unusable must NOT come out clean.
assert_eq 2 "$(count $'a needle\nno\nneedle' needle)" "control (positive): the line counter finds a planted needle on 2 lines"
assert_eq 0 "$(count $'a needle\nno' zzqq-absent)" "control (negative): a needle that is not there counts 0"
printf '#!/usr/bin/env bash\nexit 0\n' > "$T/inert.sh"
mkdir -p "$T/ctl"; cell "$T/inert.sh" "$T/ctl" mem missing daily quiet 0 16 valid
if [ -s "$T/ctl/verdict" ]; then ok "control: a scheduler that does nothing is reported as a mismatch"; else fail "control: the checker passed a scheduler that does nothing"; fi

# ---- mutants: each is ONE edit of a copy of the scheduler; a cell must report a mismatch. A target that is not there exactly once,
# or a copy that does not parse, is a MUTANT-SETUP-ERROR (a FAIL) and never a kill.
mutant() { # mutant <name> <old> <new> [<old2> <new2>]
  local name="$1" d="$T/mut_$1" f
  mkdir -p "$d"; cp "$WR"/*.sh "$d/"; cp -r "$WR/systemd" "$d/"; f="$d/jev-calibrate-schedule.sh"; shift
  while [ $# -ge 2 ]; do
    python3 -I - "$f" "$1" "$2" <<'PYM' || { fail "MUTANT-SETUP-ERROR $name: the target text is not there exactly once"; return 0; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
    shift 2
  done
  bash -n "$f" 2>/dev/null || { fail "MUTANT-SETUP-ERROR $name: the mutated file does not parse"; return 0; }
  matrix "$f" "$d/cells" stop
  if [ "$M_BAD" -gt 0 ]; then ok "mutant $name is KILLED ($M_BAD mismatching cell(s) in the first $M_RUN)"; else fail "mutant $name SURVIVED all $M_RUN cells"; fi
}
LOADLINE='  LOAD_V="$(loadavg_1 "$(seam JEV_LOADAVG_FILE /proc/loadavg)")"
'
REFUSE='if [ -z "$MEM_V" ]; then
    log "skip'
refuse_if() { printf 'if %s; then\n    log "skip' "$1"; }
ECHOREF='    echo "jev-calibrate-schedule: skipped (memory pressure cannot'
CPUEND='the cpu-busy check does not apply; the run continues"; fi
  if [ -z "$MEM_V" ]; then _note'
if [ "$MATRIX_SHARD" = status ]; then
  # the persisted-artifact mutants that only a PRESENT status file can see (round-1 review F8 and the same class)
  mutant F8_refuse_only_before_first_calibration "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ ! -f "$STATE/jev-calibration-status.json" ]')"
  mutant own-status-present-mem0 "$LOADLINE" "$LOADLINE"'  if [ -z "$MEM_V" ] && [ -f "$STATE/jev-calibration-status.json" ]; then MEM_V=0; fi
'
  mutant own-refusal-touches-status-state "$ECHOREF" '    [ ! -f "$STATE/jev-calibration-status.json" ] || skips_reset || true
'"$ECHOREF"
  chmod 600 "$F/noperm"
  finish; exit $?
fi
# the round-1 review's state-file mutant (needs the absent-state cells)
mutant F7_refuse_only_with_state_file "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ -f "$SCHED_STATE" ]')"
mutant own-refusal-only-without-state-file "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ ! -f "$SCHED_STATE" ]')"
mutant own-refusal-creates-state "$ECHOREF" '    [ -f "$SCHED_STATE" ] || skips_reset || true
'"$ECHOREF"
# the round-5 review's surviving mutants (scheduler part)
mutant MA_nopsi_mem0 "$LOADLINE" "$LOADLINE"'  if [ -z "$CPU_V" ] && [ -z "$MEM_V" ]; then MEM_V=0; fi
'
mutant MA2_refuse_only_with_cpu "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ -n "$CPU_V" ]')"
mutant MB_weekly_bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$kind" != weekly ]')"
mutant MD_refusal_counts_skip "$ECHOREF" '    skips_incr >/dev/null || true
'"$ECHOREF"
mutant ME_first_note_only "$CPUEND" 'the cpu-busy check does not apply; the run continues"
  elif [ -z "$MEM_V" ]; then _note'
# own: the same class along the other dimensions
mutant own-daily-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$kind" != daily ]')"
mutant own-trigger-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$kind" != trigger ]')"
mutant own-stale-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$kind" != stale ]')"
mutant own-atmax-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$(skips_get)" -lt "$MAX_SKIPS" ]')"
mutant own-nonzero-skips-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$(skips_get)" = 0 ]')"
mutant own-load-unusable-bypass "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ -n "$LOAD_V" ]')"
mutant own-cpu-also-refuses "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] || [ -z "$CPU_V" ]')"
mutant own-load-also-refuses "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] || [ -z "$LOAD_V" ]')"
mutant own-refusal-resets-skips "$ECHOREF" '    skips_reset || true
'"$ECHOREF"
mutant own-refusal-falls-through 'the starvation bound never overrides this)"; exit 2' 'the starvation bound never overrides this)"'
mutant own-refusal-rc1 'the starvation bound never overrides this)"; exit 2' 'the starvation bound never overrides this)"; exit 1'
mutant own-refusal-rc0 'the starvation bound never overrides this)"; exit 2' 'the starvation bound never overrides this)"; exit 0'
mutant own-load-note-needs-mem 'if [ -z "$LOAD_V" ]; then _note_unreadable' 'if [ -z "$LOAD_V" ] && [ -n "$MEM_V" ]; then _note_unreadable'
mutant own-negative-accepted '[[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]' '[[ "$1" =~ ^-?[0-9]+(\.[0-9]+)?$ ]]'
mutant own-load-stderr-not-silenced "awk '{print \$1; exit}' \"\$1\" 2>/dev/null" "awk '{print \$1; exit}' \"\$1\""
# the earlier T5m mutants (round 10), carried over
mutant note-only-on-quiet-path '  note_unreadable_inputs
  # FAIL CLOSED' '  # FAIL CLOSED' '  [ -z "$stale_note" ] || log "run kind=stale reason=$stale_note"' '  [ "$forced" = 1 ] || note_unreadable_inputs
  [ -z "$stale_note" ] || log "run kind=stale reason=$stale_note"'
mutant note-call-removed '  note_unreadable_inputs
  # FAIL CLOSED' '  # FAIL CLOSED'
mutant numeric-check-off '[[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]] && printf' 'printf'
mutant mem-fail-open "$REFUSE" "$(refuse_if false)"
mutant mem-refusal-only-when-quiet "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && ! host_busy >/dev/null')"
mutant mem-refusal-overridden-by-starvation "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$MAX_SKIPS" -gt 1 ]')"
mutant mem-refusal-skipped-on-forced-window "$REFUSE" "$(refuse_if '[ -z "$MEM_V" ] && [ "$MAX_SKIPS" -ne 1 ]')"
mutant cpu-note-dropped 'if [ -z "$CPU_V" ]; then _note_unreadable psi-unreadable' 'if false; then _note_unreadable psi-unreadable'
mutant load-note-dropped 'if [ -z "$LOAD_V" ]; then _note_unreadable loadavg-unreadable' 'if false; then _note_unreadable loadavg-unreadable'
mutant psi-stderr-not-silenced 'print $i; exit}}'"'"' "$1" 2>/dev/null' 'print $i; exit}}'"'"' "$1"'
chmod 600 "$F/noperm"
finish
