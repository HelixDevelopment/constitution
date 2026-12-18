#!/usr/bin/env bash
# test_jev_calibrate_schedule_production.sh — the host-safety refusals on the PRODUCTION path: NO JEV_TEST, no seam, the scheduler and
# the calibrator read the real /proc paths, which are replaced by overlay files inside an unprivileged mount namespace (bwrap).
# Round-1 review of vehicle/jev-calib-structural, mutant F9: every other test sets JEV_TEST=1, so a refusal that existed only in test
# mode survived. Where bwrap or user namespaces are not available the test SKIPs with the reason and proves nothing (never a PASS).
# GATE-LOGIC test (§11.4.289(C)(2)): recording stubs stand in for the calibrator and the labeller.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }
command -v bwrap >/dev/null 2>&1 || { assert_skip "production path not exercised: bwrap (bubblewrap) absent"; finish; exit $?; }
make_fixture_env calprod
unset JEV_TEST JEV_PSI_CPU_FILE JEV_PSI_MEM_FILE JEV_LOADAVG_FILE JEV_NPROC JEV_MEMINFO_FILE JEV_NPROC_LIMIT JEV_NPROC_USED
export JEV_CALIBRATE_TRIGGER_N=1

F="$T/in"; mkdir -p "$F"
: > "$F/empty"; echo 'garbage' > "$F/garbage"
echo 'some avg10=abc avg60=0 avg300=0 total=0' > "$F/nonnum"
echo 'some avg10=0.00 avg60=0 avg300=0 total=0' > "$F/quiet"
echo 'some avg10=30.00 avg60=0 avg300=0 total=0' > "$F/high"
echo 'full avg10=30.00 avg60=0 avg300=0 total=0' > "$F/fullonly"
echo 'some avg10=100.00 avg60=1 avg300=1 total=1' > "$F/busy"
echo '0.00 0.00 0.00 1/1 1' > "$F/quiet_load"; echo '5000.0 1 1 1/1 1' > "$F/busy_load"
echo 'some avg10=0.00' > "$F/noperm"; chmod 000 "$F/noperm"
jq -nc '{ts:5000,question:"q",criteria:{a:"b"},state_text:"s",answer:"a",confidence:0.9}' > "$F/sample.jsonl"

got="$(bwrap --dev-bind / / --ro-bind "$F/high" /proc/pressure/memory cat /proc/pressure/memory 2>"$T/probe.e" || true)"
if [ "$got" != "$(cat "$F/high")" ]; then
  assert_skip "production path not exercised: bwrap cannot overlay /proc/pressure/memory here ($(head -n 1 "$T/probe.e"))"
  chmod 600 "$F/noperm"; finish; exit $?
fi
ok "control: the overlay is visible inside the namespace (the instrument can see)"

WR="$T/wrap"; mkdir -p "$WR"; cp "$REPO/scripts/jev/"*.sh "$WR/"; cp -r "$REPO/scripts/jev/systemd" "$WR/"
printf '#!/usr/bin/env bash\necho "called $* par=${JEV_CALIBRATE_PARALLEL:-}" >> "$FAKE_LOG"\n' > "$WR/jev-calibrate.sh"

mounts() { # mounts <memform> <cpuform> <loadform> -> M[] = the bwrap overlay arguments
  local m="$1" c="$2" l="$3"
  M=()
  case "$m" in
    nopsi) M+=(--tmpfs /proc/pressure) ;;
    missing) M+=(--tmpfs /proc/pressure --ro-bind "$F/$c" /proc/pressure/cpu) ;;
    *) M+=(--ro-bind "$F/$c" /proc/pressure/cpu --ro-bind "$F/$m" /proc/pressure/memory) ;;
  esac
  M+=(--ro-bind "$F/$l" /proc/loadavg)
}
# cell <script> <memform> <cpuform> <loadform> <kind> <busy_skips start> [NAME=VALUE...] -> appends to $T/bad when the run is wrong
N=0
cell() {
  local script="$1" m="$2" c="$3" l="$4" kind="$5" start="$6"; shift 6
  N=$((N + 1)); local d="$T/c/$N" rc=0 v="" before after calls out want_calls="" hard=0 unusable=0 busy=0 extra="" notes=0 want_skips
  mkdir -p "$d/state"; : > "$d/fake.log"; cp "$F/sample.jsonl" "$d/state/calibration-samples.jsonl"
  printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$start" > "$d/state/calibration-schedule.state.json"
  before="$(cat "$d/state/calibration-schedule.state.json")"
  mounts "$m" "$c" "$l"
  bwrap --dev-bind / / "${M[@]}" env "$@" FAKE_LOG="$d/fake.log" JEV_STATE_DIR="$d/state" bash "$script" --run "$kind" >"$d/o" 2>"$d/e" || rc=$?
  after="$(cat "$d/state/calibration-schedule.state.json")"; calls="$(cat "$d/fake.log")"; out="$(cat "$d/o")"
  case "$m" in quiet) ;; high) hard=1 ;; *) unusable=1; notes=1 ;; esac
  case "$c" in busy) busy=1 ;; quiet) ;; *) notes=$((notes + 1)) ;; esac
  if [ "$m" = nopsi ]; then notes=2; busy=0; fi   # no /proc/pressure at all: both PSI inputs are unusable
  case "$l" in busy_load) busy=1 ;; quiet_load) ;; *) notes=$((notes + 1)) ;; esac
  [ "$kind" != weekly ] || extra=" --sample 200"
  local want_rc=0; [ "$unusable" = 0 ] || want_rc=2
  [ "$rc" = "$want_rc" ] || v+="rc=$rc want $want_rc "
  [ ! -s "$d/e" ] || v+="stderr=$(head -n 1 "$d/e") "
  [ "$(grep -c 'unreadable:' "$d/o")" = "$notes" ] || v+="notes=$(grep -c 'unreadable:' "$d/o")/want $notes "
  if [ "$unusable" = 1 ]; then
    [ "$after" = "$before" ] || v+="state changed "
    case "$out" in *"skipped (memory pressure cannot be measured: fail closed; the starvation bound never overrides this)"*) ;; *) v+="no exact refusal line " ;; esac
  else
    if [ "$hard" = 0 ] && [ "$busy" = 0 ]; then want_calls="called --now$extra par="; want_skips=0
    elif [ "$hard" = 1 ]; then want_skips=$((start + 1)); case "$out" in *"never overridden"*) ;; *) v+="no never-overridden line " ;; esac
    elif [ $((start + 1)) -ge 16 ]; then want_calls="called --now$extra par=1"; want_skips=0
    else want_skips=$((start + 1)); fi
    [ "$(jq -r .busy_skips "$d/state/calibration-schedule.state.json")" = "$want_skips" ] || v+="busy_skips=$(jq -r .busy_skips "$d/state/calibration-schedule.state.json")/want $want_skips "
  fi
  [ "$calls" = "$want_calls" ] || v+="calls=[$calls]/want [$want_calls] "
  [ -z "$v" ] || echo "mem=$m cpu=$c load=$l kind=$kind start=$start $*: $v" >> "$T/bad"
}
MEMFORMS="quiet high empty garbage nonnum fullonly missing nopsi"
[ "$(id -u)" = 0 ] || MEMFORMS="$MEMFORMS noperm"
sched_grid() { # sched_grid <script> <stop|all>
  local s="$1" stop="$2" m k c l x
  : > "$T/bad"
  for m in $MEMFORMS; do for k in daily weekly trigger stale; do
    cell "$s" "$m" quiet quiet_load "$k" 0
    if [ "$m" = nopsi ]; then cell "$s" "$m" quiet busy_load "$k" 16; else cell "$s" "$m" busy quiet_load "$k" 16; fi
    [ "$stop" != stop ] || [ ! -s "$T/bad" ] || return 0
  done; done
  for m in quiet high; do for k in daily weekly trigger stale; do   # cpu / load unusable on the real paths
    cell "$s" "$m" empty quiet_load "$k" 0; cell "$s" "$m" quiet empty "$k" 0; cell "$s" "$m" empty empty "$k" 16
  done; done
  for k in daily weekly trigger stale; do
    # the seams are IGNORED without JEV_TEST: a quiet seam file cannot hide a bad real input, a bad one cannot block a quiet host
    for m in empty high; do cell "$s" "$m" quiet quiet_load "$k" 0 JEV_PSI_MEM_FILE="$F/quiet" JEV_PSI_CPU_FILE="$F/quiet" JEV_LOADAVG_FILE="$F/quiet_load"; done
    cell "$s" quiet quiet quiet_load "$k" 0 JEV_PSI_MEM_FILE="$F/empty" JEV_PSI_CPU_FILE="$F/busy" JEV_LOADAVG_FILE="$F/busy_load"
    cell "$s" quiet quiet busy_load "$k" 0 JEV_NPROC=1000000
  done
}
N=0; sched_grid "$WR/jev-calibrate-schedule.sh" all
NF_=$(wc -w <<<"$MEMFORMS")
assert_eq $(( NF_ * 4 * 2 + 2 * 4 * 3 + 4 * 4 )) "$N" "every production cell ran ($N)"
assert_eq "" "$(head -n 8 "$T/bad")" "production path: unusable or too-high memory pressure never starts the calibrator, a quiet host does ($(wc -l < "$T/bad") bad)"

# ---- the calibrator's own memory bound on the real /proc/meminfo
printf 'MemTotal:       100000000 kB\nMemAvailable:    90000000 kB\n' > "$F/mi_ok"
printf 'MemTotal:       100000000 kB\nMemAvailable:    30000000 kB\n' > "$F/mi_tight"
printf 'MemTotal:       100000000 kB\n' > "$F/mi_noavail"
printf 'MemAvailable:    90000000 kB\n' > "$F/mi_nototal"
printf '#!/usr/bin/env bash\ncat >/dev/null\necho call >> "$MI_CALLS"\necho %s\n' "'{\"label\":\"a\"}'" > "$T/label"; chmod +x "$T/label"
mi_grid() { # mi_grid <calibrator> -> $T/bad
  local script="$1" f want n d i=0
  : > "$T/bad"
  for f in mi_ok mi_tight empty mi_noavail mi_nototal garbage; do
    i=$((i + 1)); d="$T/mi/$i"; mkdir -p "$d"; : > "$d/calls"
    for n in 1 2 3; do jq -c --argjson ts $((5000 + n)) '.ts=$ts' "$F/sample.jsonl" >> "$d/calibration-samples.jsonl"; done
    want=0; [ "$f" != mi_ok ] || want=3
    bwrap --dev-bind / / --ro-bind "$F/$f" /proc/meminfo env MI_CALLS="$d/calls" JEV_STATE_DIR="$d" JEV_CONFIG_DIR="$d/cfg" JEV_EVIDENCE_DIR="$d/ev" \
      JEV_CALIBRATE_ALIAS_CMD="$T/label" JEV_MEMINFO_FILE="$F/mi_ok" JEV_CALIBRATE_PARALLEL=1 bash "$script" --now --sample 3 >"$d/o" 2>"$d/e" || true
    [ "$(grep -c . "$d/calls")" = "$want" ] || echo "meminfo=$f: calls=$(grep -c . "$d/calls") want $want: $(head -n 2 "$d/e" | tr '\n' ' ')" >> "$T/bad"
    rm -rf -- "${d:?}"
  done
}
CAL="$T/cal"; mkdir -p "$CAL"; cp -a "$REPO/scripts/jev/." "$CAL/"
mi_grid "$CAL/jev-calibrate.sh"
assert_eq "" "$(head -n 6 "$T/bad")" "production path: the calibrator starts calls only with a usable, roomy /proc/meminfo (the meminfo seam is ignored)"

# ---- mutants: paired; a target not there exactly once is a setup error, never a kill
mutate() { # mutate <dir> <file> <old> <new>
  python3 -I - "$1/$2" "$3" "$4" <<'PYM' && bash -n "$1/$2"
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
}
mutant() { # mutant <name> <sched|cal> <old> <new>
  local d="$T/mut_$1" f grid
  mkdir -p "$d"; cp -a "$WR/." "$d/"
  if [ "$2" = sched ]; then f=jev-calibrate-schedule.sh; grid=sched_grid; else f=jev-calibrate.sh; grid=mi_grid; cp "$REPO/scripts/jev/$f" "$d/$f"; fi
  mutate "$d" "$f" "$3" "$4" || { fail "MUTANT-SETUP-ERROR $1: target not there exactly once, or the copy does not parse"; return 0; }
  "$grid" "$d/$f" stop
  if [ -s "$T/bad" ]; then ok "mutant $1 is KILLED"; else fail "mutant $1 SURVIVED"; fi
}
REFUSE='if [ -z "$MEM_V" ]; then
    log "skip'
mutant F9_refuse_only_in_test_mode sched "$REFUSE" 'if [ -z "$MEM_V" ] && [ "${JEV_TEST:-}" = 1 ]; then
    log "skip'
mutant own-hard-only-in-test-mode sched '  if over "$mem" "$HARD_MEM"; then hard=1; fi' '  if [ "${JEV_TEST:-}" = 1 ] && over "$mem" "$HARD_MEM"; then hard=1; fi'
mutant own-seam-always-honoured sched 'if [ "${JEV_TEST:-}" = 1 ] && [ -n "${!n+x}" ]; then' 'if [ -n "${!n+x}" ]; then'
mutant own-meminfo-seam-always-honoured cal 'if [ "${JEV_TEST:-}" = 1 ]; then   # seams that feed' 'if true; then   # seams that feed'
mutant own-meminfo-unreadable-allowed-outside-test cal '  else why="memory: MemTotal/MemAvailable unreadable' '  elif [ -z "${JEV_TEST:-}" ]; then p_mem=$p
  else why="memory: MemTotal/MemAvailable unreadable'
chmod 600 "$F/noperm"
finish
