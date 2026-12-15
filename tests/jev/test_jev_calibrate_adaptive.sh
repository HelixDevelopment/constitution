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
#   Round-2 review (r1b) classes, each closed class-wide and pinned here:
#   F1 yes/no <-> true/false vocabulary in the prompt, the validity check, the comparison AND per_endpoint (E1, E1b, A2b, A9)
#   F2 no labelling call while the host is over the 60% RAM ceiling / thread headroom, re-measured per wave (H1..H3)
#   F3 one calibrator at a time, stale-safe by liveness (L1..L3); scheduler read-modify-write serialised (C4)
#   F4 every numeric knob validated strictly, loud refusal (K); F5 TAB/newline-safe records (F5); F6 137 vs a real timeout (F6)
#   F7 host-safety seams only under JEV_TEST (S, C1); F10 run-wide labeller-unavailable (U), budget/TimeoutStartSec pin (T)
#   A1..A9 + E1..E9 calibrator, B1..B5 + S1..S3 + C1..C4 scheduler. Every mutant is tied to the cases that must KILL it, so a
#   mutant run costs seconds (the whole file must fit run_all.sh's 600 s per test even on a loaded host, §12.11); the margins of
#   the wall-clock cases scale with a slack measured on THIS host (SL), never a fixed ~1 s.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_SRC_OVERRIDE="${JEV_ADAPTIVE_SRC:-}"; _SKIP_MUT="${JEV_ADAPTIVE_SKIP_MUTANTS:-0}"   # read before lib_assert scrubs JEV_*: lets the RED run point at the pre-fix scripts
_CASES0="${JEV_ADAPTIVE_CASES:-}"   # round 5: run only these case ids (space-separated; for RED runs and diagnosis); empty = all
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
LOCKF="$JEV_STATE_DIR/jev-calibrate.lock"
printf 'MemTotal:       100000000 kB\nMemAvailable:    40700000 kB\n' > "$T/meminfo_one"     # headroom 700000 kB over the 40% reserve = 1 call of 600 MB
printf 'MemTotal:       100000000 kB\nMemAvailable:    41229800 kB\n' > "$T/meminfo_two"     # headroom 1229800 kB = 2 calls
cp "$T/meminfo_roomy" "$T/meminfo_dyn"
CASES="$_CASES0"
samples() { # samples <count> [answer] — gate-type rows (yes/no criteria)
  local i; : > "$SMP"
  for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((1000+i)) --arg a "${2:-yes}" '{ts:$ts,question:"is it safe?",question_type:"gate",criteria:{yes:"y",no:"n"},state_text:"s GT:yes",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
rows() { # rows <count> <type> <criteria-json> <answer> [first-ts]
  local i; : > "$SMP"
  for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((${5:-1000}+i)) --arg t "$2" --argjson c "$3" --arg a "$4" '{ts:$ts,question:"q?",question_type:$t,criteria:$c,state_text:"s",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
more_rows() { # more_rows <count> <type> <criteria-json> <answer> — append rows of another type
  local i; for ((i=0;i<$1;i++)); do
    jq -nc --argjson ts $((5000+i)) --arg t "$2" --argjson c "$3" --arg a "$4" '{ts:$ts,question:"q?",question_type:$t,criteria:$c,state_text:"s",answer:$a,confidence:0.95,endpoint:"local"}' >> "$SMP"
  done; }
TF='{"true":"t","false":"f"}'; YN='{"yes":"y","no":"n"}'; GATE='{"allow":"a","ask":"k","deny":"d"}'
fake() { # fake <name> <body> — a labeller script; every call appends one line to $T/calls.<name>
  # round 3: T is written INTO the script (it is not exported), so a body that names "$T/..." reaches the fixture, not "/..."
  printf '#!/usr/bin/env bash\nT="%s"\ncat >/dev/null\necho x >> "%s/calls.%s"\n%s\n' "$T" "$T" "$1" "$2" > "$T/$1"; chmod +x "$T/$1"; : > "$T/calls.$1"; }
calls() { grep -c . "$T/calls.$1" 2>/dev/null || true; }
fake ok        'echo "{\"label\": \"yes\"}"'
fake keytrue   'echo "{\"label\": \"true\"}"'
fake keyfalse  'echo "{\"label\": \"false\"}"'
fake quota     'echo "API Error: 429 weekly limit reached" >&2; exit 1'
fake invalid   'echo "{\"label\": \"maybe\"}"'
fake unparse   'echo "I think it is fine"'
fake slow      'sleep "${SLOW_S:-3}"; echo "{\"label\": \"yes\"}"'
fake conc      'echo "$(date +%s%N) 1" >> "$CONC_LOG"; sleep "${CONC_S:-1}"; echo "$(date +%s%N) -1" >> "$CONC_LOG"; echo "{\"label\": \"yes\"}"'
fake tabby     'printf "%s\n" "{\"label\": \"yes\\tno\"}"'
fake nlby      'printf "%s\n" "{\"label\": \"yes\\nno\"}"'
fake killself  'kill -9 $$'
fake termign   'trap "" TERM; sleep 9; echo "{\"label\": \"yes\"}"'
fake squeeze   'cp "$T/meminfo_tight" "$MEMDYN"; echo "{\"label\": \"yes\"}"'
# leak: a stray that ESCAPES the call's process group (its own session) and so survives the reap: only 9>&- keeps it off the lock
fake leak      '( setsid sleep "${LEAK_S:-60}" & echo $! > "$T/leak.pid" ) ; echo "{\"label\": \"yes\"}"'
fake keyno     'echo "{\"label\": \"no\"}"'
# round 5 fakes. grpsleep (X1): records its own process group (field 5 of /proc/<pid>/stat, cut after the LAST ") "), then sleeps.
# bigpad / flood / smallpad (O1): 1.5 MiB / 3 MiB / 0.5 MiB of padding, then a newline and the label.
fake grpsleep  '_s="$(cat /proc/$$/stat)"; _s="${_s##*) }"; read -r _ _ _pg _ <<<"$_s"; printf "%s" "$_pg" > "$T/grp.pg.tmp" && mv -f "$T/grp.pg.tmp" "$T/grp.pg"; sleep 60; echo "{\"label\": \"yes\"}"'
fake bigpad    'head -c 1572864 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
fake flood     'head -c 3145728 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
fake smallpad  'head -c 524288 /dev/zero | tr "\0" x; echo; echo "{\"label\": \"yes\"}"'
# S1 bounded-call fakes: holdout answers at once but leaves a stray holding the reply descriptor (the old pipe waited for it);
# hangkeep ignores TERM and never answers, with a TERM-ignoring stray; termstray answers at once with a TERM-ignoring stray
fake holdout   '( sleep "${HOLD_S:-60}" & echo $! > "$T/hold.pid" ) ; echo "{\"label\": \"yes\"}"'
fake hangkeep  'trap "" TERM; ( trap "" TERM; sleep "${HOLD_S:-60}" ) & echo $! > "$T/hold.pid"; sleep "${HOLD_S:-60}"'
fake termstray '( trap "" TERM; sleep "${HOLD_S:-60}" ) & echo $! > "$T/hold.pid"; echo "{\"label\": \"yes\"}"'
# killworker (round 3, S4/T5): the KW_AT-th call (counted across the run, under a lock) SIGKILLs the calibrator's per-call worker
# subshell, so that index gets NO result record. The worker is the ancestor that is a jev-calibrate.sh process whose parent is one
# too and whose grandparent is not (the calibrator's own parent is this test). Every other call answers yes. pid > 1 is checked.
printf '#!/usr/bin/env bash\nT="%s"\n' "$T" > "$T/killworker"
cat >> "$T/killworker" <<'KW'
cat >/dev/null
echo x >> "$T/calls.killworker"
n="$(flock "$T/kw.lk" bash -c 'n=$(( $(cat "$1" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$1"; echo "$n"' _ "$T/kw.n")"
if [ "$n" = "${KW_AT:-0}" ]; then
  is_cal() { tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null | grep -q 'jev-calibrate\.sh'; }
  p=$PPID
  while [ "${p:-0}" -gt 1 ]; do
    pp="$(ps -o ppid= -p "$p" | tr -d ' ')"; ppp="$(ps -o ppid= -p "${pp:-1}" | tr -d ' ')"
    if is_cal "$p" && is_cal "$pp" && ! is_cal "$ppp"; then [ "$p" -gt 1 ] && kill -9 "$p"; exit 0; fi
    p="$pp"
  done
fi
echo '{"label": "yes"}'
KW
chmod +x "$T/killworker"
# skew: the first 7 calls are fast, the last 3 take 2 s (nearest-rank p90 of 10 is a slow call; p50 is a fast one)
printf '#!/usr/bin/env bash\ncat >/dev/null\nn=$(cat "%s/skew.n" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/skew.n"\n[ "$n" -gt 7 ] && sleep 2\necho "{\\"label\\": \\"yes\\"}"\n' "$T" "$T" > "$T/skew"; chmod +x "$T/skew"
max_conc() { sort -n "$1" | awk '{c += $2; if (c > m) m = c} END {print m + 0}'; }   # max overlapping calls (start +1, end -1)
# snap (round 5, W1) — one hash over every file a run may write (both thresholds copies, the status) and the NAMES in the config,
# evidence and state dirs, so a left-over staged temp or a new backup copy shows. Control-needled in W1a (a planted temp must
# change it, removing it must restore it).
snap() {
  { local f; for f in "$THR" "$ST" "$JEV_EVIDENCE_DIR/jev-thresholds.json"; do if [ -e "$f" ]; then sha256sum < "$f"; else echo "absent $f"; fi; done
    ls -1A "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR" "$JEV_STATE_DIR" 2>&1; } | sha256sum | cut -c1-64; }
own_pgid() { local s; s="$(cat "/proc/$BASHPID/stat" 2>/dev/null)" || return 1; s="${s##*) }"; read -r _ _ s _ <<<"$s"; printf '%s' "$s"; }
# w1probe <label> [VAR=value ...] — a run with a NEW clock that cannot write: it must exit 3 and leave the snapshot unchanged
w1probe() {
  local lbl="$1" s0; shift; s0="$(snap)"; RC=0
  env JEV_NOW_EPOCH=1700000777 "$@" bash "$W1D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
  assert_rc 3 "$RC" "W1 $lbl: exit 3 (internal error), never 1 (nothing to calibrate)"
  if [ "$s0" = "$(snap)" ]; then ok "W1 $lbl: thresholds, status and the dirs are unchanged"; else fail "W1 $lbl: something was written or left behind (stderr: $(head -c 200 "$T/e" | tr '\n' ' '))"; fi
}
cal() { # cal <dir> [args...] — run the calibrator from <dir>; stdout $T/o, stderr $T/e, rc in $RC
  local d="$1"; shift; RC=0; bash "$d/jev-calibrate.sh" --now "$@" >"$T/o" 2>"$T/e" || RC=$?; }
begin() { # begin <ID> -> 0 when the case is selected; resets every knob a case may have set
  [ -z "$CASES" ] || case " $CASES " in *" $1 "*) ;; *) return 1 ;; esac
  local v; for v in $(compgen -e | grep '^JEV_CALIBRATE_' || true); do [ "$v" = JEV_CALIBRATE_MIN_SAMPLE ] || unset "$v"; done
  unset SLOW_S CONC_S CONC_LOG MEMDYN LEAK_S HOLD_S KW_AT
  export JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=unlimited JEV_NPROC_USED=100
  # round 3: every per-fake call counter starts at 0 in each case (before, calls.<fake> accumulated across cases, so a case that
  # asserted "no call" saw the earlier cases' calls: H1, H3 and U could never pass)
  local cf; for cf in "$T"/calls.*; do [ -e "$cf" ] && : > "$cf"; done
  rm -f "$ST" "$THR" "$LOCKF"; return 0; }

# slack SL (whole seconds): what ONE calibrator run (spawn + jq pipeline + one fake call) costs on this host right now. Every
# wall-clock margin below is a multiple of it, so a loaded host widens the margins instead of flaking them (§12.11).
slack_probe() {
  local t0 t1 d
  CASES="" begin __slack; samples 1; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
  t0="$(date +%s%N)"; cal "$SRC" --sample 1 --dry-run; t1="$(date +%s%N)"
  d="$(awk -v a="$t0" -v b="$t1" 'BEGIN{c=(b-a)/1e9; i=int(c); if (i<c) i++; if (i<1) i=1; print i}')"
  SL="$d"; unset JEV_CALIBRATE_ALIAS_CMD JEV_CALIBRATE_PARALLEL; }
slack_probe
echo "# slack SL=${SL}s (host-measured; margins scale with it)"

run_calibrator_cases() { # run_calibrator_cases <scripts dir> -> assertions; also used to prove each mutant is killed
  local D="$1" t1 i k kv name
  if begin A1; then
    # A1 a labeller that fails fast (quota) is classified cmd_failed, never agreement or disagreement, and the
    #    run gives up after JEV_CALIBRATE_FAIL_FAST consecutive failures instead of burning the whole sample.
    samples 20; export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_FAIL_FAST=4 JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 20
    assert_rc 0 "$RC" "A1 calibrator completes (rc 0) with a failing labeller"
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A1 failing labeller: n=0 labelled"
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "A1 classified cmd_failed=4"
    assert_eq 4 "$(calls quota)" "A1 fail-fast: 4 calls, not 20"
    assert_eq true "$(jqn "$THR" '.per_type.gate.labeller_unavailable // false')" "A1 labeller_unavailable recorded"
    assert_eq 16 "$(jqn "$THR" '.per_type.gate.not_attempted // -1')" "A1 16 rows not attempted (never counted as errors)"
    assert_contains "$T/o" "label errors" "A1 report names label errors, not disagreement"
    assert_eq 4 "$(jqn "$ST" '.per_type.gate.label_errors // -1')" "A1 status carries label_errors"
  fi
  if begin A2; then
    # A2 out-of-set label = invalid_label error (NOT a disagreement); unparseable output = unparseable
    samples 5; export JEV_CALIBRATE_ALIAS_CMD="$T/invalid" JEV_CALIBRATE_FAIL_FAST=100 JEV_CALIBRATE_PARALLEL=1
    cal "$D" --sample 5
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "A2 out-of-set label never enters n (was counted as disagreement)"
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label // -1')" "A2 classified invalid_label=5"
    export JEV_CALIBRATE_ALIAS_CMD="$T/unparse"; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.label_error_classes.unparseable // -1')" "A2 classified unparseable=5"
  fi
  if begin A2b; then
    # A2b golden-FALSE (§11.4.201(1)): a true/false (risky-shape) row answered yes/no is a VALID label, never invalid_label
    rows 5 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "A2b yes on true/false criteria is labelled (n=5), not refused"
    assert_eq 0 "$(jqn "$THR" '.per_type.risky.label_error_classes.invalid_label // -1')" "A2b no invalid_label for yes on true/false criteria"
  fi
  if begin E1; then
    # E1 (F1, comparison member): the labeller answers the criteria KEY "true", Jev answered "yes": same meaning, agreement 1
    rows 5 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/keytrue" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "E1 key label 'true' is valid on true/false criteria (n=5)"
    assert_eq 1 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'true' agrees with Jev's 'yes' on a true/false question"
    # per_endpoint inherits the SAME comparison (fourth member of the class)
    assert_eq 1 "$(jq -r '[.per_endpoint[] | .risky.agreement] | first + 0' "$THR")" "E1 per_endpoint agreement is the same 1 (not 0)"
    rows 5 risky "$TF" no; cal "$D" --sample 5
    assert_eq 0 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'true' vs Jev 'no' is a real disagreement (0), not an error"
    assert_eq 5 "$(jqn "$THR" '.per_type.risky.n // -1')" "E1 the disagreement is still labelled (n=5)"
    export JEV_CALIBRATE_ALIAS_CMD="$T/keyfalse"; cal "$D" --sample 5
    assert_eq 1 "$(jqn "$THR" '.per_type.risky.agreement')" "E1 label 'false' agrees with Jev's 'no'"
    # a gate question (allow/ask/deny) gets no yes/true aliasing: answer yes with label yes is a plain match
    rows 4 gate "$GATE" allow; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 4
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "E1 'yes' on a gate question is not mapped to anything (invalid_label, n=0)"
  fi
  if begin E6; then
    # E6 yes/no is valid ONLY on true/false criteria; on a gate (allow/ask/deny) question it is invalid_label
    rows 4 gate "$GATE" allow; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_FAIL_FAST=100 JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    assert_eq "0 4" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.invalid_label)"' "$THR")" "E6 'yes' on a gate question is invalid_label, never a disagreement"
  fi
  if begin A3; then
    # A3 timeout is its own class (fixed operator override is honoured and recorded as such)
    export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 2)) JEV_CALIBRATE_LABEL_TIMEOUT=1 JEV_CALIBRATE_PARALLEL=1; samples 2
    cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A3 classified timeout=2"
    assert_eq env "$(jqn "$ST" '.labeller.timeout_source // ""' | cut -d: -f1)" "A3 explicit timeout recorded as source env"
  fi
  if begin A4; then
    # A4 adaptive timeout from MEASURED latency: previous p90=100 s -> ceil(100 x 1.5)=150 s (not the old 120 literal)
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; samples 3
    jq -nc '{version:1,labeller:{latency_p90_s:100}}' > "$ST"
    cal "$D" --sample 3 --dry-run
    assert_contains "$T/o" "label_timeout=150s" "A4 timeout derived from measured p90 (100 s x 1.5 = 150 s)"
    rm -f "$ST"; cal "$D" --sample 3 --dry-run
    assert_contains "$T/o" "label_timeout=600s" "A4 no latency history: the timeout starts at its ceiling (600 s), never censoring the first measurement"
  fi
  if begin A5; then
    # A5 in-run adaptation: history says 1 s (timeout 1 s at factor 1), real calls take SL+2 s -> first call times out, then the
    #    timeout grows (growth factor sized from the host slack: the grown timeout clears the call time by >= 4 x SL + 5 s)
    export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 2)) JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1 \
           JEV_CALIBRATE_TIMEOUT_GROWTH=$((SL + 2 + 4 * SL + 5)) JEV_CALIBRATE_PARALLEL=1; samples 4
    jq -nc '{version:1,labeller:{latency_p90_s:1}}' > "$ST"
    cal "$D" --sample 4
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "A5 only the first call timed out"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "A5 the grown timeout lets the remaining 3 calls label"
    t1="$(jqn "$ST" '.labeller.latency_p90_s // 0')"
    if awk -v p="$t1" 'BEGIN{exit !(p+0 >= 2)}'; then ok "A5 recorded p90 ($t1 s) reflects real (censored-inclusive) latency"; else fail "A5 recorded p90 ($t1 s) should be >= 2"; fi
  fi
  if begin A6; then
    # A6 bounded parallelism: calls really overlap at P=4 (measured from the calls' own start/end stamps, not wall time,
    #    which is noise on a loaded host), never at P=1, and the outcome is identical to the serial run
    export JEV_CALIBRATE_ALIAS_CMD="$T/conc" JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL)) CONC_S=$((SL + 1)) CONC_LOG="$T/conc1.log"; : > "$T/conc1.log"; samples 6
    JEV_CALIBRATE_PARALLEL=1 cal "$D" --sample 6; jq -S '.per_type' "$THR" > "$T/serial.json"
    assert_eq 1 "$(max_conc "$T/conc1.log")" "A6 P=1: never more than one call at a time"
    export CONC_LOG="$T/conc4.log"; : > "$T/conc4.log"
    JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 6
    jq -S '.per_type' "$THR" > "$T/par.json"
    assert_eq "$(cat "$T/serial.json")" "$(cat "$T/par.json")" "A6 parallel result is byte-identical to the serial result"
    t1="$(max_conc "$T/conc4.log")"
    if [ "$t1" -ge 2 ] && [ "$t1" -le 4 ]; then ok "A6 P=4: $t1 calls overlapped (2..4)"; else fail "A6 P=4: max overlap $t1 should be 2..4"; fi
    assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A6 status records the parallelism used"
  fi
  if begin A7; then
    # A7 parallelism is bounded by memory headroom (§12.6): headroom of exactly one call -> P=1 even when P=4 is asked
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; samples 8
    JEV_MEMINFO_FILE="$T/meminfo_one" JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
    assert_eq "1 1" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_mem)"' "$ST")" "A7 headroom of one call caps an explicit P=4 to 1"
    assert_eq 8 "$(jqn "$THR" '.per_type.gate.n')" "A7 the run still labels everything, one call at a time"
    JEV_NPROC_LIMIT=280 JEV_NPROC_USED=180 JEV_CALIBRATE_PARALLEL=4 cal "$D" --sample 8
    assert_eq 1 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 thread headroom (§12.12) of one whole call caps P to 1"
    cal "$D" --sample 8
    assert_eq 4 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 default on a roomy host = the declared maximum (4)"
    JEV_CALIBRATE_PARALLEL=9 JEV_CALIBRATE_PARALLEL_MAX=3 cal "$D" --sample 8
    assert_eq 3 "$(jqn "$ST" '.labeller.parallelism // 0')" "A7 a requested P above PARALLEL_MAX is clamped to it"
  fi
  if begin A8; then
    # A8 run budget: stop launching calls when the budget cannot hold another one; leftovers are not_attempted, not errors.
    #    The margins scale with the host slack: the label timeout LT = 2 + 3 x SL, the kill grace 1 s, the budget LT + 2 x grace
    #    + 1 (round 5, F4: a call's wall bound is timeout + 2 x grace, so that is what admission checks), a call takes 1 s.
    export SLOW_S=1 JEV_CALIBRATE_ALIAS_CMD="$T/slow" JEV_CALIBRATE_LABEL_TIMEOUT=$((2 + 3 * SL)) JEV_CALIBRATE_KILL_GRACE_S=1 JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_RUN_BUDGET_S=$((5 + 3 * SL)); samples 10
    cal "$D" --sample 10
    assert_eq true "$(jqn "$ST" '.labeller.budget_exhausted // false')" "A8 budget_exhausted recorded"
    t1="$(jqn "$THR" '.per_type.gate.not_attempted // 0')"
    if [ "$t1" -ge 7 ]; then ok "A8 $t1 rows not attempted"; else fail "A8 expected >= 7 not attempted, got $t1"; fi
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.label_errors')" "A8 unattempted rows are not label errors"
  fi
  if begin A9; then
    # A9 the native labeller path (real template, fake cma_run): §11.4.231 ladder, neutral cwd, true/false vocabulary in the prompt
    cat > "$T/aliases.sh" <<EOS
cma_run() { printf '%s|%s\n' "\$PWD" "\$*" >> "$T/cma.log"; echo '{"label": "yes"}'; }
EOS
    export JEV_CALIBRATE_ALIAS_FILE="$T/aliases.sh" JEV_CALIBRATE_PARALLEL=1; : > "$T/cma.log"; samples 3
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
    assert_contains "$T/cma.log" '"yes" and "no" mean the same' "A9 the prompt states the true/false <-> yes/no vocabulary (F1, prompt member)"
    assert_eq 0 "$(grep -c "^$REPO|" "$T/cma.log")" "A9 the labeller never runs in the repository cwd (no project CLAUDE.md loaded per call)"
    assert_eq 3 "$(grep -c . "$T/cma.log")" "A9 three native calls made"
  fi
  if begin E2; then
    # E2 carry-over of the measured latency through a run that labels nothing
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    t1="$(jq -r '.labeller.latency_p90_s' "$ST")"
    export JEV_CALIBRATE_ALIAS_CMD="$T/quota"; cal "$D" --sample 4
    assert_ne null "$t1" "E2 control: the first run measured a p90 ($t1)"
    assert_eq "$t1" "$(jq -r '.labeller.latency_p90_s' "$ST")" "E2 a run that labels nothing keeps the previous measured p90"
  fi
  if begin E3; then
    # E3 fast cmd_failed calls are excluded from the latency sample
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 4
    assert_eq 4 "$(jqn "$THR" '.per_type.gate.label_error_classes.cmd_failed // -1')" "E3 control: 4 cmd_failed"
    assert_eq "0 null" "$(jq -r '"\(.labeller.measured_calls) \(.labeller.latency_p90_s)"' "$ST")" "E3 no latency recorded from cmd_failed calls"
  fi
  if begin E4; then
    # E4 the 60% RAM ceiling pinned at its boundary: headroom = exactly 2 calls of 600 MB
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"
    JEV_MEMINFO_FILE="$T/meminfo_two" cal "$D" --sample 4
    assert_eq "2 2" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_mem)"' "$ST")" "E4 memory headroom of 2 calls above the 40% reserve gives P=2"
  fi
  if begin E5; then
    # E5 the half-of-NPROC-headroom thread bound pinned: (500-244)/2/64 = 2
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"
    JEV_NPROC_LIMIT=500 JEV_NPROC_USED=244 cal "$D" --sample 4
    assert_eq "2 2" "$(jq -r '"\(.labeller.parallelism) \(.labeller.parallelism_inputs.p_threads)"' "$ST")" "E5 thread headroom 256, half of it / 64 threads = P 2"
  fi
  if begin E7; then
    # E7 an operator-fixed timeout is never re-derived in-run
    rows 4 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=45; cal "$D" --sample 4
    assert_eq "45 45" "$(jq -r '"\(.labeller.timeout_s) \(.labeller.timeout_final_s)"' "$ST")" "E7 fixed timeout 45 s stays 45 s"
  fi
  if begin E8; then
    # E8 p90 is the 90th percentile: 7 fast + 3 slow calls -> nearest-rank p90 is a slow call
    rm -f "$T/skew.n"; rows 10 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/skew" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)); cal "$D" --sample 10
    t1="$(jq -r '.labeller.latency_p90_s' "$ST")"
    if awk -v p="$t1" 'BEGIN{exit !(p+0 >= 1.5)}'; then ok "E8 p90 ($t1 s) is a slow call"; else fail "E8 p90 ($t1 s) should be >= 1.5 (7 fast + 3 x 2 s)"; fi
  fi
  if begin E9; then
    # E9 a labeller that ignores TERM is killed after the -k grace: rc 137 AFTER the timeout is still class timeout
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/termign" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=1 JEV_CALIBRATE_KILL_GRACE_S=1; cal "$D" --sample 1
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "E9 TERM-ignoring labeller classified timeout (rc 137, elapsed >= timeout)"
  fi
  if begin F6; then
    # F6 rc 137 BEFORE the timeout is an external SIGKILL (OOM killer ...), never a timeout: cmd_failed, latency not inflated
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/killself" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)) JEV_CALIBRATE_FAIL_FAST=100; cal "$D" --sample 2
    assert_eq "0 2" "$(jq -r '"\(.per_type.gate.label_error_classes.timeout) \(.per_type.gate.label_error_classes.cmd_failed)"' "$THR")" "F6 a fast self-SIGKILL (rc 137) is cmd_failed, not timeout"
    assert_eq 0 "$(jqn "$ST" '.labeller.measured_calls')" "F6 so it never enters the latency sample (the timeout is not driven up)"
  fi
  if begin F5; then
    # F5 a label carrying a TAB or a newline never corrupts the result record: it is invalid_label and the latency stays measured
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/tabby" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)); cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label')" "F5 TAB label: invalid_label x2 (records intact)"
    assert_eq 2 "$(jqn "$ST" '.labeller.measured_calls')" "F5 TAB label: both calls enter the latency sample"
    export JEV_CALIBRATE_ALIAS_CMD="$T/nlby"; cal "$D" --sample 2
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.label_error_classes.invalid_label')" "F5 newline label: invalid_label x2"
    assert_eq 2 "$(jqn "$ST" '.labeller.measured_calls')" "F5 newline label: both calls enter the latency sample"
    assert_eq 0 "$(jqn "$THR" '.per_type.gate.n')" "F5 neither label is ever compared"
  fi
  if begin H1; then
    # H1 (F2) a host already over the 60% RAM ceiling: NO labelling call is started; the true negative headroom is recorded
    printf 'MemTotal:       100000000 kB\nMemAvailable:    30000000 kB\n' > "$T/meminfo_tight"
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_MEMINFO_FILE="$T/meminfo_tight" cal "$D" --sample 3
    assert_rc 0 "$RC" "H1 the run completes (a report is produced)"
    assert_eq 0 "$(calls ok)" "H1 no labeller call started while the host is above the 60% RAM ceiling"
    assert_eq true "$(jqn "$ST" '.labeller.host_refused')" "H1 host_refused recorded"
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.not_attempted')" "H1 every row is not_attempted (never an error)"
    if [ "$(jqn "$ST" '.labeller.parallelism_inputs.mem_headroom_kb')" -lt 0 ] && [ "$(jqn "$ST" '.labeller.parallelism_inputs.p_mem')" -lt 0 ]; then ok "H1 the TRUE negative headroom is recorded (not clamped to 1)"; else fail "H1 headroom/p_mem should be negative"; fi
    assert_contains "$T/e" "HOST OVER ITS CEILING" "H1 the refusal is loud on stderr"
    assert_contains "$T/o" "HOST-REFUSED" "H1 the report says so"
    # H1b headroom of exactly one call is NOT a refusal (golden-FALSE: the guard must not fire on a host with room)
    JEV_MEMINFO_FILE="$T/meminfo_one" cal "$D" --sample 3
    assert_eq 3 "$(jqn "$THR" '.per_type.gate.n')" "H1b headroom of one call: labelled (no false refusal)"
    # H1c unreadable meminfo: cannot determine -> refuse
    : > "$T/meminfo_empty"; JEV_MEMINFO_FILE="$T/meminfo_empty" cal "$D" --sample 3
    assert_eq true "$(jqn "$ST" '.labeller.host_refused')" "H1c unreadable memory input: cannot determine, no call started"
  fi
  if begin H4; then
    # H4 (round 3) a host refusal is run-wide AND every row of a later type is counted not_attempted (never 0)
    rows 3 gate "$YN" yes; more_rows 3 risky "$TF" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_MEMINFO_FILE="$T/meminfo_tight" cal "$D" --sample 3
    assert_eq 0 "$(calls ok)" "H4 no call on a host over its ceiling"
    assert_eq "3 3" "$(jq -r '"\(.per_type.gate.not_attempted) \(.per_type.risky.not_attempted)"' "$THR")" "H4 both types: every row not_attempted"
  fi
  if begin H2; then
    # H2 the host is re-measured before EVERY wave: memory that tightens mid-run stops the run at the next wave
    cp "$T/meminfo_roomy" "$T/meminfo_dyn"; export MEMDYN="$T/meminfo_dyn" JEV_MEMINFO_FILE="$T/meminfo_dyn"
    rows 6 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/squeeze" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.squeeze"; cal "$D" --sample 6
    assert_eq 1 "$(calls squeeze)" "H2 exactly one call before the squeeze; no call after the host crossed the ceiling"
    assert_eq "true 5" "$(jq -r '"\(.labeller.host_refused) \(.per_type.gate.not_attempted)"' "$ST")" "H2 host refusal mid-run recorded (status carries both)"
    assert_eq 5 "$(jqn "$THR" '.per_type.gate.not_attempted')" "H2 the five unlabelled rows are not_attempted"
    cp "$T/meminfo_roomy" "$T/meminfo_dyn"
  fi
  if begin H3; then
    # H3 thread headroom smaller than one call: no call (the old clamp to 1 started one anyway)
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    JEV_NPROC_LIMIT=200 JEV_NPROC_USED=180 cal "$D" --sample 3
    assert_eq 0 "$(calls ok)" "H3 RLIMIT_NPROC headroom 20 < 64 threads: no call started"
    assert_eq 20 "$(jqn "$ST" '.labeller.parallelism_inputs.thread_headroom')" "H3 the true thread headroom is recorded"
    JEV_NPROC_LIMIT=100 JEV_NPROC_USED=180 cal "$D" --sample 3
    assert_eq -80 "$(jqn "$ST" '.labeller.parallelism_inputs.thread_headroom')" "H3 negative thread headroom recorded as is"
    assert_eq 0 "$(calls ok)" "H3 and no call"
  fi
  if begin U; then
    # U (F10) a labeller declared unavailable is RUN-WIDE: the second type does not spend its own fail-fast calls
    rows 4 gate "$YN" yes; more_rows 4 risky "$TF" yes
    export JEV_CALIBRATE_ALIAS_CMD="$T/quota" JEV_CALIBRATE_FAIL_FAST=2 JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 4
    assert_eq 2 "$(calls quota)" "U two failing calls in total, not two per type"
    assert_eq "true 4" "$(jq -r '"\(.per_type.risky.labeller_unavailable) \(.per_type.risky.not_attempted)"' "$THR")" "U the second type is unavailable and fully not_attempted"
  fi
  if begin M2; then
    # M2 (round 5, found by the contract suite): the call index starts again at 0 for every question type, so the second type's
    # calls land in call/0.. of the first. Round 5's reply FIFO made that fatal (mkfifo: File exists -> the worker died -> rc 3
    # "missing or unreadable result record") and would let a writer left over from an earlier call write into a later reply.
    # Every call now gets a fresh directory. Two types, four calls each, four per wave: every call must be labelled.
    rows 4 gate "$YN" yes; more_rows 4 risky "$TF" yes
    export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=4; cal "$D" --sample 4
    assert_rc 0 "$RC" "M2 two question types: rc 0"
    assert_eq 8 "$(calls ok)" "M2 eight calls, four per type"
    assert_eq "4 0 4 0" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_errors) \(.per_type.risky.n) \(.per_type.risky.label_errors)"' "$THR" 2>/dev/null)" "M2 both types fully labelled, no label error"
  fi
  if begin K; then
    # K (F4) every numeric knob is validated strictly and refused LOUDLY before any call; none is reset silently
    samples 3; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; : > "$T/calls.ok"
    local -a BAD=(JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1.2.3 JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=abc JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR= JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=0
      JEV_CALIBRATE_LABEL_MEM_MB=0 JEV_CALIBRATE_LABEL_MEM_MB=800MB JEV_CALIBRATE_LABEL_THREADS=0 JEV_CALIBRATE_LABEL_THREADS=-1
      JEV_CALIBRATE_PARALLEL=0 JEV_CALIBRATE_PARALLEL=5x JEV_CALIBRATE_PARALLEL=65 JEV_CALIBRATE_PARALLEL_MAX=0 JEV_CALIBRATE_PARALLEL_MAX=65
      JEV_CALIBRATE_RUN_BUDGET_S=0 JEV_CALIBRATE_RUN_BUDGET_S=1e3 JEV_CALIBRATE_FAIL_FAST=0 JEV_CALIBRATE_FAIL_FAST=05
      JEV_CALIBRATE_LABEL_TIMEOUT=0 JEV_CALIBRATE_LABEL_TIMEOUT=4000 JEV_CALIBRATE_LABEL_TIMEOUT= JEV_CALIBRATE_LABEL_TIMEOUT_MIN=0 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=abc
      JEV_CALIBRATE_FLOOR=1.2.3 JEV_CALIBRATE_FLOOR=2 JEV_CALIBRATE_FLOOR= JEV_CALIBRATE_MIN_SAMPLE=abc JEV_CALIBRATE_MIN_SAMPLE=0
      JEV_CALIBRATE_INTERVAL_S= JEV_CALIBRATE_INTERVAL_S=0 JEV_CALIBRATE_TRIGGER_N=x JEV_CALIBRATE_RAM_RESERVE_PCT=30 JEV_CALIBRATE_RAM_RESERVE_PCT=96
      JEV_CALIBRATE_THREAD_SHARE_PCT=0 JEV_CALIBRATE_THREAD_SHARE_PCT=101 JEV_CALIBRATE_TIMEOUT_GROWTH=1 JEV_CALIBRATE_KILL_GRACE_S=0 JEV_NPROC_LIMIT=abc JEV_NPROC_USED=1.5)
    for kv in "${BAD[@]}"; do
      name="${kv%%=*}"; rm -f "$THR" "$ST"; : > "$T/calls.ok"
      RC=0; env "$kv" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      if [ "$RC" = 2 ] && grep -q "$name" "$T/e" && [ ! -f "$THR" ] && [ "$(calls ok)" = 0 ]; then ok "K refused (rc 2, names the knob, nothing written, no call): $kv"; else fail "K '$kv' should be refused loudly: rc=$RC thr=$([ -f "$THR" ] && echo written || echo none) calls=$(calls ok) err=$(head -c 120 "$T/e" | tr '\n' ' ')"; fi
    done
    RC=0; bash "$D/jev-calibrate.sh" --now --sample abc >"$T/o" 2>"$T/e" || RC=$?; assert_rc 2 "$RC" "K --sample abc refused"
    # positive control: the same knobs with VALID values run, and the values are really in force (not silently reset)
    rm -f "$THR" "$ST"; : > "$T/calls.ok"
    JEV_CALIBRATE_FLOOR=0.85 JEV_CALIBRATE_INTERVAL_S=100 JEV_CALIBRATE_TRIGGER_N=5 JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=60 \
    JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=2.5 JEV_CALIBRATE_TIMEOUT_GROWTH=3 JEV_CALIBRATE_KILL_GRACE_S=2 JEV_CALIBRATE_FAIL_FAST=3 JEV_CALIBRATE_RUN_BUDGET_S=600 \
    JEV_CALIBRATE_PARALLEL=2 JEV_CALIBRATE_PARALLEL_MAX=3 JEV_CALIBRATE_LABEL_MEM_MB=100 JEV_CALIBRATE_LABEL_THREADS=8 JEV_CALIBRATE_RAM_RESERVE_PCT=45 \
    JEV_CALIBRATE_THREAD_SHARE_PCT=60 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq 3 "$(calls ok)" "K control: valid knobs run (3 calls)"
    assert_eq "2.5 3 0.85" "$(jq -r '"\(.labeller.timeout_factor) \(.labeller.fail_fast) \(.floor)"' "$ST")" "K control: factor, fail_fast and floor are the values given"
    assert_eq "100 45 60 8 3" "$(jq -r '.labeller.parallelism_inputs | "\(.per_call_mb) \(.reserve_pct) \(.thread_share_pct) \(.per_call_threads) \(.max // 0)"' "$ST")" "K control: per-call MB/threads, reserve, share and PARALLEL_MAX=3 are in force"
    assert_eq 2 "$(jqn "$ST" '.labeller.parallelism')" "K control: requested P=2 honoured below PARALLEL_MAX=3"
  fi
  if begin S; then
    # S (F7) the host-safety seams are test-only: without JEV_TEST the real /proc inputs are read
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/calls.ok"
    real_mt="$(awk '/^MemTotal:/{print $2}' /proc/meminfo)"
    RC=0; env -u JEV_TEST JEV_MEMINFO_FILE="$T/meminfo_roomy" JEV_NPROC_LIMIT=7777 JEV_NPROC_USED=1 bash "$D/jev-calibrate.sh" --now --sample 2 >"$T/o" 2>"$T/e" || RC=$?
    assert_eq "$real_mt" "$(jqn "$ST" '.labeller.parallelism_inputs.mem_total_kb')" "S without JEV_TEST the meminfo seam is ignored (real MemTotal recorded)"
    assert_ne 7777 "$(jqn "$ST" '.labeller.parallelism_inputs.nproc_limit')" "S without JEV_TEST the RLIMIT_NPROC seam is ignored"
    cal "$D" --sample 2
    assert_eq 100000000 "$(jqn "$ST" '.labeller.parallelism_inputs.mem_total_kb')" "S control: with JEV_TEST=1 the seam is honoured"
  fi
  if begin L1; then
    # L1 (F3) a second calibrator while one runs labels NOTHING (rc 75); the first is unaffected
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/slow" SLOW_S=$((SL + 3)) JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL))
    : > "$T/calls.slow"; ( bash "$D/jev-calibrate.sh" --now --sample 2 >"$T/o1" 2>"$T/e1"; echo $? > "$T/rc1" ) &
    local bg=$! w=0; jev_track_pid "$bg"
    while [ "$(calls slow)" = 0 ] && [ "$w" -lt $((60 + 10 * SL)) ]; do sleep 1; w=$((w + 1)); done
    : > "$T/calls.ok"; JEV_CALIBRATE_ALIAS_CMD="$T/ok" cal "$D" --sample 2
    assert_rc 75 "$RC" "L1 a concurrent run is refused with rc 75"
    assert_eq 0 "$(calls ok)" "L1 the refused run made no labelling call"
    assert_contains "$T/e" "another calibration run holds" "L1 and says why"
    wait "$bg" 2>/dev/null || true
    assert_eq 0 "$(cat "$T/rc1" 2>/dev/null || echo x)" "L1 the first run completed normally"
    assert_eq 2 "$(jqn "$THR" '.per_type.gate.n')" "L1 the first run's result is intact"
  fi
  if begin L2; then
    # L2 a crashed holder leaves nothing stale: the lock is by liveness (kernel), never by age
    rows 2 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; mkdir -p "$JEV_STATE_DIR"
    bash -c 'exec 9>>"$1"; flock 9; exec sleep 600' _ "$LOCKF" & local hp=$!; jev_track_pid "$hp"
    sleep 1; touch -d '3 days ago' "$LOCKF"
    : > "$T/calls.ok"; cal "$D" --sample 2
    assert_rc 75 "$RC" "L2 a LIVE holder blocks the run even when the lock file is 3 days old (age is not liveness)"
    kill -9 "$hp" 2>/dev/null; wait "$hp" 2>/dev/null || true
    cal "$D" --sample 2
    assert_rc 0 "$RC" "L2 after the holder is SIGKILLed the next run takes the lock"
    assert_eq 2 "$(calls ok)" "L2 and labels"
  fi
  if begin L3; then
    # L3 the lock is not inherited by labeller descendants: a stray labeller child never keeps it
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/leak" JEV_CALIBRATE_PARALLEL=1 LEAK_S=60; rm -f "$T/leak.pid"
    cal "$D" --sample 1
    assert_rc 0 "$RC" "L3 control: the leaking-labeller run completes"
    RC=0; JEV_CALIBRATE_ALIAS_CMD="$T/ok" bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "L3 a stray labeller child does not keep the run lock"
    [ ! -s "$T/leak.pid" ] || kill "$(cat "$T/leak.pid")" 2>/dev/null || true
  fi
  if begin S1; then
    # S1 (round 3) the labelling call is BOUNDED in wall time even when a descendant keeps the reply descriptor open. Before, the
    #    reply was read through a pipe to EOF, so a stray that held stdout made the call last as long as the stray (measured: a 2 s
    #    timeout became a 6 s call). Bound asserted: wall <= timeout + kill grace + 3 SL (one SL is the run's own cost).
    local to=$((2 + SL)) hold=$((30 + 10 * SL)) w0 w1 wall lim pid
    lim=$((to + 1 + 3 * SL))
    # S1a answers at once; the stray (same process group) sleeps $hold s holding stdout
    rows 1 gate "$YN" yes; rm -f "$T/hold.pid"
    export JEV_CALIBRATE_ALIAS_CMD="$T/holdout" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT="$to" JEV_CALIBRATE_KILL_GRACE_S=1 HOLD_S="$hold"
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_rc 0 "$RC" "S1a the run completes"
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "S1a the answer given before the stray is labelled (n=1)"
    if [ "$wall" -le "$lim" ]; then ok "S1a wall ${wall}s <= ${lim}s although a stray held stdout ${hold}s"; else fail "S1a wall ${wall}s > ${lim}s: the stray holding stdout made the call unbounded"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1a the stray in the call's group was reaped"; else fail "S1a stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
    # S1b never answers, ignores TERM, and its stray ignores TERM too: class timeout, wall bounded, stray killed
    rm -f "$T/hold.pid"; export JEV_CALIBRATE_ALIAS_CMD="$T/hangkeep"
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.label_error_classes.timeout // -1')" "S1b a TERM-ignoring hang is class timeout"
    if [ "$wall" -le "$lim" ]; then ok "S1b wall ${wall}s <= ${lim}s with a TERM-ignoring labeller and stray"; else fail "S1b wall ${wall}s > ${lim}s"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1b the TERM-ignoring stray was killed"; else fail "S1b stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
    # S1c answers at once; a TERM-ignoring stray is KILLed after the grace (TERM alone would leave it running)
    rm -f "$T/hold.pid"; export JEV_CALIBRATE_ALIAS_CMD="$T/termstray" JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL))
    w0="$(date +%s)"; cal "$D" --sample 1; w1="$(date +%s)"; wall=$((w1 - w0))
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "S1c answered: labelled"
    if [ "$wall" -le $((1 + 3 * SL)) ]; then ok "S1c wall ${wall}s <= grace + 3 SL"; else fail "S1c wall ${wall}s > $((1 + 3 * SL))s"; fi
    pid="$(cat "$T/hold.pid" 2>/dev/null || true)"
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then ok "S1c the TERM-ignoring stray was KILLed after the grace"; else fail "S1c stray '${pid:-no pid file}' still alive (or never recorded)"; [ -z "$pid" ] || [ "$pid" -le 1 ] || kill -9 "$pid" 2>/dev/null || true; fi
  fi
  if begin L4; then
    # L4 (round 3, S2) the run lock is taken BEFORE any status read or write: a run refused by the lock writes nothing, not even the
    #    no-decisions record (it would overwrite the status the lock holder is about to write)
    : > "$SMP"; rm -f "$JEV_STATE_DIR/decisions.jsonl" "$ST"
    ( exec 9>>"$LOCKF"; flock 9; exec sleep $((60 + 10 * SL)) ) & local lh=$! lw=0; jev_track_pid "$lh"
    while flock -n "$LOCKF" true 2>/dev/null && [ "$lw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; lw=$((lw + 1)); done
    cal "$D" --sample 1
    assert_rc 75 "$RC" "L4 no-decisions run while the lock is held: rc 75"
    if [ ! -e "$ST" ]; then ok "L4 and no status file was written"; else fail "L4 a status was written without the lock: $(head -c 120 "$ST")"; fi
    [ "$lh" -gt 1 ] && kill -9 "$lh" 2>/dev/null; wait "$lh" 2>/dev/null || true
    cal "$D" --sample 1
    assert_rc 1 "$RC" "L4 control: with the lock free the no-decisions run says rc 1"
    assert_eq no-decisions "$(jq -r '.result' "$ST" 2>/dev/null)" "L4 control: and records no-decisions"
  fi
  if begin M1; then
    # M1 (round 3, S4/T5) a call whose worker dies before writing its result record is an internal error (rc 3), never a silent rc 1
    #    ("nothing to calibrate") and never a stale record of the previous type at the same index (res/ is cleared per type)
    rows 3 gate "$YN" yes; more_rows 3 risky "$TF" yes; rm -f "$T/kw.n" "$T/kw.lk"
    export JEV_CALIBRATE_ALIAS_CMD="$T/killworker" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL)) KW_AT=4
    cal "$D" --sample 3
    assert_rc 3 "$RC" "M1 a missing result record (4th call = first of the second type) exits 3"
    assert_contains "$T/e" "missing or unreadable result record" "M1 and names the missing record"
    unset KW_AT
  fi
  if begin E10; then
    # E10 (round 3, T3) the label "no" on a true/false question is VALID and means false: Jev's "no" agrees with it
    rows 5 risky "$TF" no; export JEV_CALIBRATE_ALIAS_CMD="$T/keyno" JEV_CALIBRATE_PARALLEL=1; cal "$D" --sample 5
    assert_eq "5 1 0" "$(jq -r '"\(.per_type.risky.n) \(.per_type.risky.agreement + 0) \(.per_type.risky.label_error_classes.invalid_label)"' "$THR")" "E10 label 'no' vs Jev 'no' on true/false: n=5, agreement 1, invalid 0"
    rows 5 risky "$TF" yes; cal "$D" --sample 5
    assert_eq "5 0" "$(jq -r '"\(.per_type.risky.n) \(.per_type.risky.agreement + 0)"' "$THR")" "E10 label 'no' vs Jev 'yes': a real disagreement"
  fi
  if begin S5; then
    # S5 (round 3) an adaptive MIN or MAX above the run budget is refused up front (rc 2, names the knob, nothing written, no call).
    #    Round 5, F4: the bound is a call's whole wall time, timeout + 2 x KILL_GRACE (default grace 5 s): with budget 100, MAX 91
    #    (91 + 10 = 101) is refused and MAX 90 (= 100) runs; the same holds for a FIXED timeout.
    samples 3; export JEV_CALIBRATE_ALIAS_CMD="$T/ok"; : > "$T/calls.ok"
    for kv in "JEV_CALIBRATE_LABEL_TIMEOUT_MAX=200" "JEV_CALIBRATE_LABEL_TIMEOUT_MIN=150 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=200" \
              "JEV_CALIBRATE_LABEL_TIMEOUT_MAX=91" "JEV_CALIBRATE_LABEL_TIMEOUT_MIN=91 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=95" \
              "JEV_CALIBRATE_LABEL_TIMEOUT=91" "JEV_CALIBRATE_KILL_GRACE_S=6 JEV_CALIBRATE_LABEL_TIMEOUT=89"; do
      name="$(printf '%s' "$kv" | awk '{print $1}')"; name="${name%%=*}"; rm -f "$THR" "$ST"
      RC=0; env JEV_CALIBRATE_RUN_BUDGET_S=100 $kv bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      if [ "$RC" = 2 ] && grep -q "$name" "$T/e" && [ ! -f "$THR" ] && [ "$(calls ok)" = 0 ]; then ok "S5 refused above the budget: $kv"; else fail "S5 '$kv' with budget 100: rc=$RC calls=$(calls ok) err=$(head -c 160 "$T/e" | tr '\n' ' ')"; fi
    done
    rm -f "$THR" "$ST"; RC=0
    env JEV_CALIBRATE_RUN_BUDGET_S=100 JEV_CALIBRATE_LABEL_TIMEOUT_MAX=90 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "S5 golden-false: MAX + 2 x grace equal to the budget runs"
    assert_eq 3 "$(calls ok)" "S5 golden-false: and labels"
    rm -f "$THR" "$ST"; RC=0; : > "$T/calls.ok"
    env JEV_CALIBRATE_RUN_BUDGET_S=100 JEV_CALIBRATE_LABEL_TIMEOUT=90 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "S5 golden-false: a FIXED timeout + 2 x grace equal to the budget runs"
    assert_eq 3 "$(calls ok)" "S5 golden-false: fixed, and labels"
  fi
  # ---- round 5 ----
  # W1 (F1) a run that cannot write exits 3 (internal error) and changes NOTHING: never rc 1 ("nothing to calibrate", which the
  #    scheduler reads as an honest outcome and resets its starvation counter on), never new thresholds beside a stale status.
  W1D="$D"
  if begin W1a; then
    # W1a: the snapshot instrument first (control needles), then the evidence dir made read-only after a good run
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    rm -f -- "${JEV_EVIDENCE_DIR:?}/jev-thresholds.json" "${JEV_EVIDENCE_DIR:?}"/jev-thresholds.[0-9]*.json "${JEV_CONFIG_DIR:?}"/jev-thresholds.[0-9]*.json
    cal "$D" --sample 3
    assert_rc 0 "$RC" "W1a setup: a good run"
    local w1s0 w1s1
    w1s0="$(snap)"; : > "$JEV_CONFIG_DIR/.jev-stage.NEEDLE"; w1s1="$(snap)"; rm -f -- "${JEV_CONFIG_DIR:?}/.jev-stage.NEEDLE"
    if [ "$w1s0" != "$w1s1" ] && [ "$w1s0" = "$(snap)" ]; then ok "W1a control needle: a planted staged temp changes the snapshot, removing it restores it"; else fail "W1a the snapshot does not see a left-over staged temp (blind instrument)"; fi
    if [ "$(id -u)" = 0 ]; then assert_skip "W1a running as root: a mode-500 directory does not stop root"; else
      chmod 500 "$JEV_EVIDENCE_DIR"; w1probe "a (evidence dir read-only after a good run)"; chmod 700 "$JEV_EVIDENCE_DIR"
    fi
    # positive control: the same run with the directory writable again DOES change the snapshot, and lands as one consistent set
    w1s0="$(snap)"; RC=0; env JEV_NOW_EPOCH=1700000999 bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 0 "$RC" "W1a control: writable again, the run succeeds"
    if [ "$w1s0" != "$(snap)" ]; then ok "W1a control: a real write changes the snapshot"; else fail "W1a control: a good run did not change the snapshot (blind instrument)"; fi
    assert_eq "1700000999 1700000999 1700000999" "$(jq -r '.last_run_ts' "$ST") $(jq -r '.calibrated_at' "$THR") $(jq -r '.calibrated_at' "$JEV_EVIDENCE_DIR/jev-thresholds.json")" "W1a control: status and both thresholds copies are from the same run"
  fi
  if begin W1b; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/evfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1b setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "b (the evidence dir is a file)" JEV_EVIDENCE_DIR="$T/evfile"
  fi
  if begin W1c; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/cfgfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1c setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "c (the config dir is a file)" JEV_CONFIG_DIR="$T/cfgfile"
  fi
  if begin W1d; then
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1; : > "$T/stfile"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1d setup: a good run (thresholds, status and the run lock exist; they must stay as they are)"
    w1probe "d (the state dir lies under a file)" JEV_STATE_DIR="$T/stfile/st"
  fi
  if begin W1e; then
    # W1e an UNPLANNED failing step (nothing in the script expects it): the status record's per-type summary cannot be built,
    #    after every call was made. The EXIT trap maps it to 3 and says "internal error"; nothing was staged yet, nothing lands.
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/jqshim"
    printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in *"map_values({n, agreement"*) exit 5 ;; esac; done\nexec %q "$@"\n' "$(command -v jq)" > "$T/jqshim/jq"; chmod +x "$T/jqshim/jq"
    cal "$D" --sample 3; assert_rc 0 "$RC" "W1e setup: a good run"
    w1probe "e (an unplanned step fails: jq exits 5)" PATH="$T/jqshim:$PATH"
    assert_contains "$T/e" "internal error" "W1e and the EXIT trap names it an internal error"
  fi
  if begin W1f; then
    # W1f no decisions at all, and the status record cannot be written (state dir read-only, lock file already there): exit 3, not 1
    if [ "$(id -u)" = 0 ]; then assert_skip "W1f running as root"; else
      mkdir -p "$T/st6"; : > "$T/st6/jev-calibrate.lock"; chmod 500 "$T/st6"
      RC=0; env JEV_STATE_DIR="$T/st6" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
      assert_rc 3 "$RC" "W1f no decisions and an unwritable status: exit 3, never 1"
      assert_eq "jev-calibrate.lock" "$(ls -1A "$T/st6" | tr '\n' ' ' | sed 's/ $//')" "W1f and nothing was left in the state dir"
      chmod 700 "$T/st6"
    fi
  fi
  if begin W1g; then
    # W1g the run lock cannot be opened (its path is a directory): exit 3, nothing labelled
    rows 3 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/ok" JEV_CALIBRATE_PARALLEL=1
    mkdir -p "$T/st7/jev-calibrate.lock"; cp "$SMP" "$T/st7/"
    RC=0; env JEV_STATE_DIR="$T/st7" bash "$D/jev-calibrate.sh" --now --sample 3 >"$T/o" 2>"$T/e" || RC=$?
    assert_rc 3 "$RC" "W1g the run lock cannot be opened: exit 3, never 1"
    assert_eq 0 "$(calls ok)" "W1g and no labelling call was made"
  fi
  if begin R1; then
    # R1 (F2a) reap_group's guards (§11.4.263): the group id must be a plain decimal in 2..4194304 and never this run's own group,
    #    and this run's group must be known - else NOTHING is signalled. kill is a bash BUILTIN, so a fake kill on PATH would never
    #    be called: the guards are exercised through a SHELL-FUNCTION shadow of kill (a function wins over a builtin), in a subshell
    #    that also disables the builtin (enable -n kill) and keeps PATH to cat, rm, sleep and tr (no kill binary at all); the extracted
    #    function is refused if it names builtin/command/env/exec kill, a path to kill, or unset. WARNING: never run reap_group, or a
    #    mutant of it, without that shadow: with the guards removed, the group id "1" is `kill -- -1`, every process of this user.
    local rgsrc rgres u c want got
    rgsrc="$(awk '/^reap_group\(\) \{/{f=1} f{print} f && /^}/{exit}' "$D/jev-calibrate.sh")"
    mkdir -p "$T/rgbin"; for u in cat rm sleep tr; do ln -sf "$(command -v "$u")" "$T/rgbin/$u"; done
    rgres="$( (
      set +e
      [ -n "$rgsrc" ] || { echo "REFUSED empty extraction"; exit 0; }
      if printf '%s\n' "$rgsrc" | grep -Eq '(builtin|command|env|exec)[[:space:]]+kill|/kill|unset'; then echo "REFUSED bypass form"; exit 0; fi
      enable -n kill
      # shellcheck disable=SC2123  # deliberate: only the tools rgcase needs, so nothing named kill can come from PATH
      PATH="$T/rgbin"
      kill() { printf '%s\n' "$*" >> "$T/rg.klog"; [ "$1" = -0 ] && return 1; return 0; }
      [ "$(type -t kill)" = function ] || { echo "REFUSED no shadow"; exit 0; }
      eval "$rgsrc"
      [ "$(type -t kill)" = function ] && [ "$(type -t reap_group)" = function ] || { echo "REFUSED shadow lost"; exit 0; }
      rgcase() { # rgcase <pg-file content | @absent> <MY_PGID> <grace> -> the kill log joined by |, or "none"
        : > "$T/rg.klog"; rm -f -- "$T/rg.pg"
        [ "$1" = @absent ] || printf '%s' "$1" > "$T/rg.pg"
        # shellcheck disable=SC2034  # read by the reap_group code loaded with eval above
        MY_PGID="$2"; reap_group "$T/rg.pg" "$3"
        if [ -s "$T/rg.klog" ]; then tr '\n' '|' < "$T/rg.klog"; else printf none; fi
        [ ! -e "$T/rg.pg" ] || printf ' PGFILE-LEFT'
      }
      for c in 1 0 777 "" @absent -1 01 " 5" abc 12345678901 99999999999999999999 4194305 $'5\n6'; do
        printf 'case[%q]=%s\n' "$c" "$(rgcase "$c" 777 1)"
      done
      printf 'own-unknown=%s\n' "$(rgcase 12345 "" 1)"
      printf 'control-grace1=%s\n' "$(rgcase 12345 777 1)"
      printf 'control-grace0=%s\n' "$(rgcase 12345 777 0)"
    ) 2>&1 )"
    if printf '%s\n' "$rgres" | grep -q '^REFUSED'; then fail "R1 not run: $(printf '%s' "$rgres" | grep '^REFUSED')"; else
      for c in 1 0 777 "" @absent -1 01 " 5" abc 12345678901 99999999999999999999 4194305 $'5\n6'; do
        want="case[$(printf '%q' "$c")]=none"
        if printf '%s\n' "$rgres" | grep -qxF -- "$want"; then ok "R1 never signalled: group id $(printf '%q' "$c") (own group 777)"; else fail "R1 group id $(printf '%q' "$c") was signalled or the pid file left: $(printf '%s\n' "$rgres" | grep -F "case[$(printf '%q' "$c")]=" | head -1)"; fi
      done
      got="$(printf '%s\n' "$rgres" | sed -n 's/^own-unknown=//p')"
      assert_eq none "$got" "R1 never signalled while this run's own group is unknown"
      got="$(printf '%s\n' "$rgres" | sed -n 's/^control-grace1=//p')"
      assert_eq "-TERM -- -12345|-0 -- -12345|-KILL -- -12345|" "$got" "R1 control: group 12345 gets TERM, a liveness probe, then KILL (grace 1)"
      got="$(printf '%s\n' "$rgres" | sed -n 's/^control-grace0=//p')"
      assert_eq "-KILL -- -12345|" "$got" "R1 control: grace 0 is KILL at once"
    fi
  fi
  if begin X1; then
    # X1 (F2b) SIGTERM to the calibrator while a call runs reaps that call's process group (EXIT trap -> reap_inflight): no
    #    labeller outlives the run. The labeller records its own group id, then sleeps 60 s.
    local xcp xg xmine xw xrc
    rows 1 gate "$YN" yes; rm -f -- "${T:?}/grp.pg"
    export JEV_CALIBRATE_ALIAS_CMD="$T/grpsleep" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((60 + 10 * SL))
    bash "$D/jev-calibrate.sh" --now --sample 1 >"$T/o" 2>"$T/e" & xcp=$!; jev_track_pid "$xcp"
    xw=0; while [ ! -s "$T/grp.pg" ] && [ "$xw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; xw=$((xw + 1)); done
    xg="$(cat "$T/grp.pg" 2>/dev/null || true)"; xmine="$(own_pgid || true)"
    if [[ "$xg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$xg" -gt 1 ] && [[ "$xmine" =~ ^[1-9][0-9]*$ ]] && [ "$xg" != "$xmine" ] && [ "$xcp" -gt 1 ]; then
      kill -TERM "$xcp"; xrc=0; wait "$xcp" || xrc=$?
      assert_rc 143 "$xrc" "X1 the TERMed calibrator exits 143"
      xw=0; while pgrep -g "$xg" >/dev/null 2>&1 && [ "$xw" -lt $((20 * (1 + SL))) ]; do sleep 0.1; xw=$((xw + 1)); done
      if pgrep -g "$xg" >/dev/null 2>&1; then fail "X1 the labeller's process group $xg outlived the TERMed run"; kill -KILL -- "-$xg" 2>/dev/null || true
      else ok "X1 the labeller's process group was reaped when the run was TERMed"; fi
    else
      fail "X1 the labeller never reported a usable group id (got '$xg', own '$xmine')"
      [ "$xcp" -gt 1 ] && kill -KILL "$xcp" 2>/dev/null; wait "$xcp" 2>/dev/null || true
    fi
  fi
  if begin A10; then
    # A10 (F4) admission uses the CURRENT timeout (grown in-run after a timeout) plus 2 x grace. History says p90 = 1 s, so the run
    #    starts at timeout 1; the labeller takes SL + 2 s, so wave 1 times out and the timeout grows to MAX = budget - 2 x grace.
    #    elapsed + MAX + 2 x grace is then above the budget: no second call. Admission on the start timeout (TO0), or with one grace
    #    (the round-4 code), would start more calls. grace = 5 + 2 SL keeps that difference wider than wave 1's elapsed time.
    local a10g=$((5 + 2 * SL)) a10b=$((30 + 10 * SL))
    rows 4 gate "$YN" yes; mkdir -p "$JEV_STATE_DIR"; printf '{"version":1,"labeller":{"latency_p90_s":1}}\n' > "$ST"
    export SLOW_S=$((SL + 2)) JEV_CALIBRATE_ALIAS_CMD="$T/slow" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT_MIN=1 \
      JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR=1 JEV_CALIBRATE_TIMEOUT_GROWTH=1000 JEV_CALIBRATE_KILL_GRACE_S="$a10g" \
      JEV_CALIBRATE_RUN_BUDGET_S="$a10b" JEV_CALIBRATE_LABEL_TIMEOUT_MAX=$((a10b - 2 * a10g))
    cal "$D" --sample 4
    assert_rc 0 "$RC" "A10 the run completes"
    assert_eq 1 "$(calls slow)" "A10 one call: once the timeout grew, elapsed + timeout + 2 x grace no longer fits the budget"
    assert_eq "0 1 3" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.timeout) \(.per_type.gate.not_attempted)"' "$THR" 2>/dev/null)" "A10 n=0, one timeout, 3 rows not attempted"
    assert_eq "true $((a10b - 2 * a10g))" "$(jq -r '"\(.labeller.budget_exhausted) \(.labeller.timeout_final_s)"' "$ST" 2>/dev/null)" "A10 budget_exhausted, final timeout = MAX"
  fi
  if begin O1; then
    # O1 (F5) the reply is capped where it is WRITTEN (2 MiB, dd count_bytes) and where it is READ (1 MiB)
    rows 1 gate "$YN" yes; export JEV_CALIBRATE_ALIAS_CMD="$T/bigpad" JEV_CALIBRATE_PARALLEL=1 JEV_CALIBRATE_LABEL_TIMEOUT=$((30 + 10 * SL))
    cal "$D" --sample 1
    assert_eq "0 1" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.unparseable)"' "$THR" 2>/dev/null)" "O1 a label after 1.5 MiB of padding is past the 1 MiB read cap: unparseable"
    export JEV_CALIBRATE_ALIAS_CMD="$T/flood"; cal "$D" --sample 1
    assert_eq "0 1" "$(jq -r '"\(.per_type.gate.n) \(.per_type.gate.label_error_classes.cmd_failed)"' "$THR" 2>/dev/null)" "O1 a 3 MiB reply stops at the 2 MiB write cap: the labeller gets SIGPIPE, cmd_failed"
    export JEV_CALIBRATE_ALIAS_CMD="$T/smallpad"; cal "$D" --sample 1
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "O1 control: a label after 0.5 MiB of padding (inside both caps) is read"
  fi
  if begin L3b; then
    # L3b (F5/F8) a labeller child that escaped the call's group (setsid) and keeps the reply FIFO open does not hold the run until
    #    the reader's own deadline: after the call returns the reader gets a short drain window and is then stopped. The label
    #    written before the call returned is kept. Bound: wall <= 3 + 3 SL (the call itself answers at once).
    local lw0 lw1 lpid
    rows 1 gate "$YN" yes; rm -f -- "${T:?}/leak.pid"
    export JEV_CALIBRATE_ALIAS_CMD="$T/leak" JEV_CALIBRATE_PARALLEL=1 LEAK_S=$((60 + 10 * SL)) JEV_CALIBRATE_LABEL_TIMEOUT=$((20 + 5 * SL)) JEV_CALIBRATE_KILL_GRACE_S=1
    lw0="$(date +%s)"; cal "$D" --sample 1; lw1="$(date +%s)"
    assert_rc 0 "$RC" "L3b the run completes"
    assert_eq 1 "$(jqn "$THR" '.per_type.gate.n')" "L3b the label written before the call returned is kept (n=1)"
    if [ $((lw1 - lw0)) -le $((3 + 3 * SL)) ]; then ok "L3b wall $((lw1 - lw0))s <= $((3 + 3 * SL))s although an escaped child held the reply FIFO"; else fail "L3b wall $((lw1 - lw0))s > $((3 + 3 * SL))s: the reader waited for the escaped writer"; fi
    lpid="$(cat "$T/leak.pid" 2>/dev/null || true)"; if [[ "$lpid" =~ ^[1-9][0-9]*$ ]] && [ "$lpid" -gt 1 ]; then kill "$lpid" 2>/dev/null || true; fi
  fi
}

# ---------------- scheduler ----------------
run_scheduler_cases() { # run_scheduler_cases <scripts dir>
  local D="$1" W kv name
  W="$(mktemp -d "$T/schwrap.XXXXXX")"; cp "$D/"*.sh "$W/"; cp -r "$D/systemd" "$W/"
  printf '#!/usr/bin/env bash\necho "called $* P=${JEV_CALIBRATE_PARALLEL:-} nice=$(nice) io=$(ionice -p $$ 2>/dev/null | cut -d: -f1)" >> "%s"\nexit "${FAKECAL_RC:-0}"\n' "$T/fakecal.log" > "$W/jev-calibrate.sh"
  printf 'some avg10=0.00 avg60=0 avg300=0 total=0\n' > "$T/psi_quiet"
  printf 'some avg10=30.00 avg60=0 avg300=0 total=0\n' > "$T/psi_hot"
  printf 'some avg10=8.00 avg60=0 avg300=0 total=0\n' > "$T/psi_mid"
  echo "40.0 1 1 1/1 1" > "$T/load_busy"; echo "0.1 1 1 1/1 1" > "$T/load_quiet"
  sbegin() { # sbegin <ID> -> 0 when selected; quiet CPU/mem PSI, busy load, counters reset
    [ -z "$CASES" ] || case " $CASES " in *" $1 "*) ;; *) return 1 ;; esac
    local v; for v in $(compgen -e | grep '^JEV_CALIBRATE_' || true); do [ "$v" = JEV_CALIBRATE_MIN_SAMPLE ] || unset "$v"; done
    unset FAKECAL_RC JEV_SCHED_RMW_DELAY_S
    export JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_LOADAVG_FILE="$T/load_busy" JEV_NPROC=16
    rm -f "$JEV_STATE_DIR/calibration-schedule.state.json" "$JEV_STATE_DIR/calibration-schedule.log" "$JEV_STATE_DIR/calibration-schedule.lock"; : > "$T/fakecal.log"
    return 0; }
  runs() { bash "$W/jev-calibrate-schedule.sh" --run "${1:-daily}" >"$T/so" 2>&1; }
  fcalls() { grep -c called "$T/fakecal.log" || true; }
  if sbegin B1; then
    # B1 starvation bound: N=3 -> skips 1,2 then the 3rd busy window forces a low-priority serial run
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=3
    runs; runs
    assert_eq 0 "$(fcalls)" "B1 two busy windows: still waiting"
    runs
    assert_eq 1 "$(fcalls)" "B1 third busy window: forced run (no starvation)"
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "starvation-bound" "B1 the forced run is logged with its reason"
    assert_contains "$T/fakecal.log" "P=1" "B1 forced run is serial (JEV_CALIBRATE_PARALLEL=1)"
    assert_contains "$T/fakecal.log" "nice=19" "S1 the forced run runs at nice 19"
    if command -v ionice >/dev/null 2>&1; then assert_contains "$T/fakecal.log" "io=idle" "B1 forced run is in the idle IO class"; fi
    assert_eq 0 "$(jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null)" "B1 counter reset after a run"
  fi
  if sbegin B2; then
    # B2/S2 a memory-PSI emergency is never overridden, however long the starvation (CPU PSI quiet, load busy)
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=2 JEV_PSI_MEM_FILE="$T/psi_hot"
    for _ in 1 2 3 4 5; do runs; done
    assert_eq 0 "$(fcalls)" "B2/S2 memory PSI above the hard ceiling: never forced (§12.6), even with quiet CPU PSI"
  fi
  if sbegin S3; then
    # S3 the SOFT memory gate: memory PSI 8 (> 5, < 20), CPU quiet, load low -> skipped, not run
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=16 JEV_PSI_MEM_FILE="$T/psi_mid" JEV_LOADAVG_FILE="$T/load_quiet"
    runs
    assert_eq 0 "$(fcalls)" "S3 memory PSI 8 > 5 with quiet CPU and low load: skipped"
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "mem-psi-avg10=8.00" "S3 skip reason names memory PSI"
    export JEV_PSI_MEM_FILE="$T/psi_quiet"; : > "$T/fakecal.log"; rm -f "$JEV_STATE_DIR/calibration-schedule.state.json"
    runs
    assert_eq 1 "$(fcalls)" "S3 control: a quiet host runs at once"
  fi
  if sbegin B3; then
    # B3 busy skips are counted only when there is work: a trigger below threshold is not a starved window
    : > "$SMP"; export JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    runs trigger
    assert_contains "$T/so" "new samples" "B3 trigger without work reports below-threshold, not host-busy"
    assert_eq 0 "$(jq -r '.busy_skips // 0' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null || echo 0)" "B3 no busy skip counted without work"
  fi
  if sbegin B4; then
    # B4 quiet host runs normally (not forced), counter stays 0
    export JEV_LOADAVG_FILE="$T/load_quiet"; runs
    assert_eq 1 "$(fcalls)" "B4 quiet host: runs"
    assert_not_contains "$T/fakecal.log" "P=1" "B4 quiet host: parallelism left to the calibrator"
  fi
  if sbegin B5; then
    # B5 the bound is validated consumer DATA
    JEV_CALIBRATE_MAX_BUSY_SKIPS=abc bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 non-integer bound: rc 2"
    JEV_CALIBRATE_MAX_BUSY_SKIPS=0 bash "$W/jev-calibrate-schedule.sh" --run daily >/dev/null 2>&1; assert_rc 2 "$?" "B5 zero bound: rc 2 (a bound must exist)"
  fi
  if sbegin C1; then
    # C1 (F7) the PSI / loadavg / nproc seams are test-only: without JEV_TEST the real host inputs decide
    printf 'some avg10=31.37 avg60=0 avg300=0 total=0\n' > "$T/psi_odd"
    export JEV_PSI_CPU_FILE="$T/psi_odd" JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    env -u JEV_TEST bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || true
    assert_not_contains "$JEV_STATE_DIR/calibration-schedule.log" "cpu-psi-avg10=31.37" "C1 without JEV_TEST the CPU PSI seam is ignored"
    rm -f "$JEV_STATE_DIR/calibration-schedule.log"; runs
    assert_contains "$JEV_STATE_DIR/calibration-schedule.log" "cpu-psi-avg10=31.37" "C1 control: with JEV_TEST=1 the seam is honoured"
  fi
  if sbegin C2; then
    # C2 (F4) every scheduler knob is validated strictly at the start of --run (rc 2, nothing run)
    local -a BADS=(JEV_CALIBRATE_MAX_CPU_PSI=abc JEV_CALIBRATE_MAX_CPU_PSI=-1 JEV_CALIBRATE_MAX_MEM_PSI=1.2.3 JEV_CALIBRATE_MAX_LOAD_PER_CPU= JEV_CALIBRATE_HARD_MEM_PSI=x
      JEV_CALIBRATE_TRIGGER_N=0 JEV_CALIBRATE_WEEKLY_SAMPLE=abc JEV_CALIBRATE_MAX_BUSY_SKIPS=01 JEV_NPROC=0)
    export JEV_LOADAVG_FILE="$T/load_quiet"
    for kv in "${BADS[@]}"; do
      name="${kv%%=*}"; : > "$T/fakecal.log"; rc=0
      env "$kv" bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1 || rc=$?
      if [ "$rc" = 2 ] && grep -q "$name" "$T/so" && [ "$(fcalls)" = 0 ]; then ok "C2 refused (rc 2, names the knob, nothing run): $kv"; else fail "C2 '$kv': rc=$rc calls=$(fcalls) out=$(head -c 100 "$T/so" | tr '\n' ' ')"; fi
    done
    : > "$T/fakecal.log"; runs; assert_eq 1 "$(fcalls)" "C2 control: valid defaults run"
  fi
  if sbegin C3; then
    # C3 a calibrator that reports rc 75 (another run in progress) is a logged skip, not a failed unit
    export JEV_LOADAVG_FILE="$T/load_quiet" FAKECAL_RC=75
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 0 "$?" "C3 rc 75 from the calibrator: the scheduler exits 0"
    assert_contains "$T/so" "another calibration run is in progress" "C3 and says so"
    export FAKECAL_RC=7
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 7 "$?" "C3 control: any other failing rc still fails the unit"
    # round 3, T4: a calibrator killed by a signal (137 SIGKILL, 143 SIGTERM) fails the unit with that rc; it is never a skip
    export FAKECAL_RC=137
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 137 "$?" "C3 rc 137 (killed) fails the unit"
    export FAKECAL_RC=143
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 143 "$?" "C3 rc 143 (terminated) fails the unit"
    # round 5, F1: rc 3 (internal error) fails the unit; rc 1 (nothing to calibrate, ONLY that) is an honest outcome, exit 0
    export FAKECAL_RC=3
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 3 "$?" "C3 rc 3 (internal error) fails the unit with 3"
    export FAKECAL_RC=1
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so" 2>&1; assert_rc 0 "$?" "C3 rc 1 (nothing to calibrate): the scheduler exits 0"
  fi
  if sbegin C4; then
    # C4 (F3) concurrent scheduler windows never lose a busy_skips increment (the read-modify-write is serialised)
    # round 3, T2: JEV_SCHED_RMW_DELAY_S (JEV_TEST only) holds each read-modify-write open for 1 + SL s, wider than the spawn skew
    #   of the windows, so an UNSERIALISED counter loses updates every time (deterministic), not only under unlucky timing
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=1000 JEV_SCHED_RMW_DELAY_S=$((1 + SL)); local n=6 j
    for ((j=0;j<n;j++)); do bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.$j" 2>&1 & done; wait
    assert_eq "$n" "$(jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json")" "C4 $n concurrent busy windows counted exactly $n (no lost update)"
  fi
  seed_skips() { mkdir -p "$JEV_STATE_DIR"; printf '{"version":1,"busy_skips":%s,"updated_ts":1}\n' "$1" > "$JEV_STATE_DIR/calibration-schedule.state.json"; }
  skips_now() { jq -r '.busy_skips' "$JEV_STATE_DIR/calibration-schedule.state.json" 2>/dev/null || echo missing; }
  if sbegin C5; then
    # C5 (round 3, S3) the busy-skip counter is reset ONLY by a run that really happened (calibrator rc 0 or 1); rc 75 (another run
    #    held the lock), rc 2 (refused) and any failure leave it as it was, so the starvation bound keeps counting
    export JEV_LOADAVG_FILE="$T/load_quiet" JEV_CALIBRATE_MAX_BUSY_SKIPS=16
    for kv in 75:5 2:5 3:5 7:5 137:5 0:0 1:0; do
      seed_skips 5; export FAKECAL_RC="${kv%%:*}"; runs || true
      assert_eq "${kv#*:}" "$(skips_now)" "C5 calibrator rc ${kv%%:*}: busy_skips 5 -> ${kv#*:}"
    done
  fi
  if sbegin C6; then
    # C6 (round 3, S3) the reset runs under the schedule lock: a busy window B incrementing while a quiet window A resets must not
    #    resurrect the old count. B holds its read-modify-write open (delay seam); A runs and resets; the result is 0, never 6.
    export JEV_CALIBRATE_MAX_BUSY_SKIPS=1000 JEV_SCHED_RMW_DELAY_S=$((2 + 2 * SL)); seed_skips 5
    bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.b" 2>&1 & local bp=$! bw=0; jev_track_pid "$bp"
    while ! compgen -G "$JEV_STATE_DIR/calibration-schedule.rmw.*" >/dev/null && [ "$bw" -lt $((100 * (1 + SL))) ]; do sleep 0.1; bw=$((bw + 1)); done
    if compgen -G "$JEV_STATE_DIR/calibration-schedule.rmw.*" >/dev/null; then ok "C6 the busy window is inside its read-modify-write"; else fail "C6 the busy window never reached its read-modify-write (marker absent)"; fi
    JEV_SCHED_RMW_DELAY_S=0 JEV_LOADAVG_FILE="$T/load_quiet" FAKECAL_RC=0 bash "$W/jev-calibrate-schedule.sh" --run daily >"$T/so.a" 2>&1 || true
    wait "$bp" 2>/dev/null || true
    assert_eq 0 "$(skips_now)" "C6 the reset is serialised after the increment: 0 (an unlocked reset would leave 6)"
  fi
}

# T the run budget plus slack must sit inside every unit's TimeoutStartSec (a comment tied them before)
bud="$(sed -n 's/.*JEV_CALIBRATE_RUN_BUDGET_S 3300.*/3300/p' "$SRC/jev-calibrate.sh" | head -1)"
if [ -z "$_SRC_OVERRIDE" ] || [ -d "$SRC/systemd" ]; then
  tmin=""; for u in "$SRC"/systemd/*.service.in; do v="$(sed -n 's/^TimeoutStartSec=//p' "$u")"; [ -n "$v" ] || continue; [ -n "$tmin" ] && [ "$tmin" -le "$v" ] || tmin="$v"; done
  if [ -n "$bud" ] && [ -n "$tmin" ] && [ $((bud + 120)) -le "$tmin" ]; then ok "T run budget $bud s + 120 s fits inside the smallest unit TimeoutStartSec=$tmin"; else fail "T budget '$bud' vs smallest TimeoutStartSec '$tmin' (need budget + 120 <= timeout)"; fi
fi

run_calibrator_cases "$SRC"
run_scheduler_cases "$SRC"

# ---------------- paired mutations: each mutant MUST make ITS cases fail ----------------
if [ "$_SKIP_MUT" != 1 ]; then
  mutant() { # mutant <name> <file> <old> <new> <calibrator|scheduler> <case ids> [nth occurrence]
    local d before_fail="$FAIL" before_pass="$PASS" killed
    d="$(mktemp -d "$T/mut_$1.XXXXXX")"; cp "$SRC/"*.sh "$d/"; cp -r "$SRC/systemd" "$d/"
    if ! python3 -I - "$d/$2" "$3" "$4" "${7:-1}" <<'PY'
import sys
p, old, new, nth = sys.argv[1:5]
s = open(p).read()
nth = int(nth)
idx = -1
for _ in range(nth):
    idx = s.find(old, idx + 1)
    if idx < 0: sys.exit(1)
open(p, "w").write(s[:idx] + new + s[idx + len(old):])
PY
    then fail "mutant $1: target text not found in $2 (no-op mutant)"; return 0; fi
    CASES="$6"
    if [ "$5" = calibrator ]; then run_calibrator_cases "$d" >/dev/null 2>&1; else run_scheduler_cases "$d" >/dev/null 2>&1; fi
    CASES=""
    killed=$((FAIL - before_fail)); FAIL=$before_fail; PASS=$before_pass
    if [ "$killed" -gt 0 ]; then ok "mutant $1 KILLED ($killed assertion(s) failed)"; else fail "mutant $1 SURVIVED"; fi
  }
  C=jev-calibrate.sh; S=jev-calibrate-schedule.sh
  mutant invalid-as-disagreement $C 'class=invalid_label' 'class=ok' calibrator "A2"
  mutant yes-no-refused          $C '($l == "yes" or $l == "no")' 'false' calibrator "A2b E1"
  mutant yes-no-on-any-criteria  $C '(((.criteria | keys) == ["false","true"]) and ($l == "yes" or $l == "no"))' '($l == "yes" or $l == "no")' calibrator "E6"
  mutant compare-unmapped        $C '[ "$clab" = "$cans" ] && agree=1' '[ "$label" = "$ans" ] && agree=1' calibrator "E1"
  mutant answer-unmapped         $C 'case "$cans" in yes) cans=true ;; no) cans=false ;; esac' ':' calibrator "E1"
  mutant label-unmapped          $C 'case "$clab" in yes) clab=true ;; no) clab=false ;; esac' ':' calibrator "E1 E10"
  mutant prompt-vocab-dropped    $C '; "yes" and "no" mean the same): ' '): ' calibrator "A9"
  mutant no-fail-fast            $C '[ "$consec_failed" -ge "$FAIL_FAST" ]' 'false' calibrator "A1"
  mutant fixed-timeout-literal   $C 'TO="$(timeout_from_p90 "$prev_p90")"' 'TO=120' calibrator "A4"
  mutant no-in-run-growth        $C 'TO="$(next_timeout "$TO")"' ':' calibrator "A5"
  mutant always-serial           $C 'HOST_MAXP="$p"; HOST_WHY="$why"' 'HOST_MAXP=1; HOST_WHY="$why"' calibrator "A6 A7"
  mutant no-mem-cap              $C '[ "$p_mem" -lt "$p" ] && p="$p_mem"' ':' calibrator "A7 E4"
  mutant no-budget               $C '[ "$BUDGET_HIT" = 1 ] && break' ':' calibrator "A8"
  mutant fable-admitted          $C 'use sonnet or opus" >&2; xit 2 ;;' 'use sonnet or opus" >&2 ;;' calibrator "A9"
  mutant repo-cwd                $C 'LABEL_CWD="$TMPD/cwd"' 'LABEL_CWD="$PWD"' calibrator "A9"
  mutant cmdfailed-in-latency    $C '[ "$cls" = cmd_failed ] || printf' 'printf' calibrator "E3"
  mutant 137-not-timeout         $C '[ "$rc" -eq 137 ] && awk' 'false && awk' calibrator "E9"
  mutant 137-always-timeout      $C "BEGIN{exit !(d+0 >= t+0)}'; }; then timedout=1" "BEGIN{exit 0}'; }; then timedout=1" calibrator "F6"
  mutant ceiling-70pct           $C 'head_kb=$(( ma - mt * RESERVE_PCT / 100 ))' 'head_kb=$(( ma - mt * 30 / 100 ))' calibrator "E4"
  mutant no-half-thread-headroom $C 'p_thr=$(( head_thr * THR_SHARE / 100 / PER_THR ))' 'p_thr=$(( head_thr / PER_THR ))' calibrator "E5"
  mutant fixed-timeout-rederived $C '[ "${TO_SRC%%:*}" = adaptive ] && TO=' 'TO=' calibrator "E7"
  mutant history-dropped         $C 'latency_p90_s:(if $p90 == "" then ($prev.latency_p90_s // null)' 'latency_p90_s:(if $p90 == "" then null' calibrator "E2"
  mutant p90-is-median           $C 'i=int(0.9*NR); if(i<0.9*NR) i++' 'i=int(0.5*NR); if(i<0.5*NR) i++' calibrator "E8"
  mutant host-clamp-to-one       $C '[ "$p" -ge 0 ] || p=0' '[ "$p" -ge 1 ] || p=1' calibrator "H1 H3"
  mutant no-per-wave-remeasure   $C 'host_measure; wcap="$HOST_MAXP"' 'wcap="$PAR"' calibrator "H2"
  mutant thread-clamp-to-one     $C 'head_thr" -ge "$PER_THR" ] && p_thr=1 || p_thr=0' 'head_thr" -ge 0 ] && p_thr=1 || p_thr=0' calibrator "H3"
  mutant labeller-down-per-type  $C '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; }' ':' calibrator "U"
  mutant no-run-lock             $C 'if ! flock -n 9; then' 'if false; then' calibrator "L1 L2"
  mutant lock-leaks-to-labeller  $C '2>/dev/null 9>&- ) &' '2>/dev/null ) &' calibrator "L3"
  mutant knob-uint-unchecked     $C 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then' 'if true; then' calibrator "K"
  mutant knob-num-unchecked      $C 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,5})(\.[0-9]{1,6})?$ ]] && awk' 'if true || awk' calibrator "K"
  mutant seams-in-production     $C 'if [ "${JEV_TEST:-}" = 1 ]; then   # seams' 'if true; then   # seams' calibrator "S"
  mutant no-starvation-bound     $S '[ "$cnt" -ge "$MAX_SKIPS" ]' 'false' scheduler "B1"
  mutant starvation-off-by-one   $S '[ "$cnt" -ge "$MAX_SKIPS" ]' '[ "$cnt" -gt "$MAX_SKIPS" ]' scheduler "B1"
  mutant hard-mem-overridable    $S 'then hard=1; fi' 'then hard=0; fi' scheduler "B2"
  mutant hard-mem-reads-cpu-psi  $S 'hard=0; mem="$(psi_avg10 "$(seam JEV_PSI_MEM_FILE /proc/pressure/memory)")"' 'hard=0; mem="$(psi_avg10 "$(seam JEV_PSI_CPU_FILE /proc/pressure/cpu)")"' scheduler "B2"
  mutant busy-mem-reads-cpu-psi  $S '  mem="$(psi_avg10 "$(seam JEV_PSI_MEM_FILE /proc/pressure/memory)")"' '  mem="$(psi_avg10 "$(seam JEV_PSI_CPU_FILE /proc/pressure/cpu)")"' scheduler "S3"
  mutant forced-run-not-niced    $S 'local lowprio=(nice -n 19)' 'local lowprio=(nice -n 0)' scheduler "B1"
  mutant busy-before-work        $S '# WORK-CHECK-BEFORE-BUSY' 'if host_busy >/dev/null; then echo "jev-calibrate-schedule: skipped (busy)"; exit 0; fi # mutant' scheduler "B3"
  mutant sched-seams-in-production $S '[ "${JEV_TEST:-}" = 1 ] && [ -n "${!n+x}" ]' '[ -n "${!n+x}" ]' scheduler "C1"
  mutant sched-knob-unchecked    $S 'if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then printf' 'if true; then printf' scheduler "C2 B5"
  mutant rc75-is-failure         $S '[ "$rc" -eq 75 ]' 'false' scheduler "C3"
  # round 3: T2 runs rmw-unlocked three times (the delay seam makes each run deterministic, so three of three must be killed)
  mutant rmw-unlocked            $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  mutant rmw-unlocked-2          $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  mutant rmw-unlocked-3          $S 'flock -w 30 8 || exit 1' 'true' scheduler "C4"
  # round 3 mutants (S1-S5, T3-T5); rv-* are the round-2 reviewer's mutants, kept by name
  mutant no-group-reap           $C '  pg="$(cat "$pgf" 2>/dev/null || true)"; rm -f -- "$pgf"' '  return 0' calibrator "S1"
  mutant reap-term-only          $C '  kill -KILL -- "-$pg" 2>/dev/null || true' '  :' calibrator "S1"
  mutant status-before-lock      $C 'command -v setsid >/dev/null 2>&1 ||' 'mkdir -p "$JEV_STATE_DIR"; [ -s "$JEV_STATE_DIR/decisions.jsonl" ] || [ -s "$JEV_STATE_DIR/calibration-samples.jsonl" ] || printf "{\"result\":\"no-decisions\"}" > "$JEV_STATE_DIR/jev-calibration-status.json"; command -v setsid >/dev/null 2>&1 ||' calibrator "L4"
  mutant missing-record-rc1      $C '[ -r "$TMPD/res/$j" ] && { IFS=$'"'"'\t'"'"' read -r cls dur agree < "$TMPD/res/$j" || true; }' 'IFS=$'"'"'\t'"'"' read -r cls dur agree < "$TMPD/res/$j"' calibrator "M1"
  mutant skipped-type-attempted-0 $C '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; }' '[ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; i="$total"; }' calibrator "U"
  mutant refused-type-attempted-0 $C '[ "$HOST_REFUSED" = true ] && skip_type=1' '[ "$HOST_REFUSED" = true ] && { skip_type=1; i="$total"; }' calibrator "H4"
  mutant rv-res-not-cleared      $C 'rm -f "${TMPD:?}/res/"* 2>/dev/null || true' ':' calibrator "M1"
  mutant budget-max-unchecked    $C 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -gt "$BUDGET_S" ]; then' 'if false; then' calibrator "S5"
  mutant empty-timeout-adaptive  $C 'if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT+x}" ]; then' 'if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT:-}" ]; then' calibrator "K"
  mutant rv-label-no-unmapped    $C 'case "$clab" in yes) clab=true ;; no) clab=false ;; esac' 'case "$clab" in yes) clab=true ;; esac' calibrator "E10"
  mutant rv-label-no-invalid     $C '($l == "yes" or $l == "no")' '($l == "yes")' calibrator "E10"
  mutant rv-rc75-swallows-kills  $S '[ "$rc" -eq 75 ]' '{ [ "$rc" -eq 75 ] || [ "$rc" -gt 128 ]; }' scheduler "C3"
  mutant reset-on-75             $S '    0|1) skips_reset' '    0|1|75) skips_reset' scheduler "C5"
  mutant reset-on-any-rc         $S '    0|1) skips_reset' '    *) skips_reset' scheduler "C5"
  mutant reset-before-run        $S '  local rc=0' '  local rc=0; skips_reset' scheduler "C5"
  mutant reset-unlocked          $S 'flock -w 30 8 || exit 1; skips_put 0' 'skips_put 0' scheduler "C6"
  # round 5: rv4-* are the round-4 reviewer's mutants (its harness lived only in a sandbox copy; re-created here by name)
  mutant rv4-rc1-fails-unit      $S '  [ "$rc" -eq 1 ] && exit 0' '  false && exit 0' scheduler "C3"
  mutant rv4-exit-trap-no-reap   $C 'declare -F reap_inflight >/dev/null && reap_inflight;' ':;' calibrator "X1"
  mutant rv4-budget-uses-TO0     $C '- RUN_START + TO + 2 * KILL_GRACE ))' '- RUN_START + TO0 + 2 * KILL_GRACE ))' calibrator "A10"
  mutant rv4-no-read-cap         $C 'out="$(head -c "$READ_CAP" "$cf/out" 2>/dev/null || true)"' 'out="$(cat "$cf/out" 2>/dev/null || true)"' calibrator "O1"
  mutant no-write-cap            $C ' iflag=count_bytes count="$OUT_CAP"' '' calibrator "O1"
  mutant admission-one-grace     $C '- RUN_START + TO + 2 * KILL_GRACE ))' '- RUN_START + TO + KILL_GRACE ))' calibrator "A10"
  mutant budget-ignores-grace    $C 'if [ $(( ${_k#*:} + 2 * KILL_GRACE )) -gt "$BUDGET_S" ]; then' 'if [ $(( ${_k#*:} + KILL_GRACE )) -gt "$BUDGET_S" ]; then' calibrator "S5"
  mutant fixed-ignores-grace     $C '  if [ $(( TO + 2 * KILL_GRACE )) -gt "$BUDGET_S" ]; then' '  if [ $(( TO + KILL_GRACE )) -gt "$BUDGET_S" ]; then' calibrator "S5"
  mutant drain-no-stop           $C 'if [ "$dp" -gt 1 ] && kill -0 "$dp" 2>/dev/null; then kill -TERM "$dp" 2>/dev/null || true; fi' ':' calibrator "L3b"
  mutant rc-unmapped             $C $'    exit 3\n  fi\n  exit "$rc"' $'    exit "$rc"\n  fi\n  exit "$rc"' calibrator "W1e"
  mutant stage-fail-ignored      $C 'stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || xit 3' 'stage_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json" || true' calibrator "W1a"
  mutant stage-no-cleanup        $C 'for f in ${_JEV_STAGED[@]+"${_JEV_STAGED[@]}"}; do rm -f -- "$f"; done' ':' calibrator "W1a"
  mutant nodecisions-write-unchecked $C 'write_status no-decisions 0 0 0 '"'"'{}'"'"' "" "$(prev_wm)" || xit 3' 'write_status no-decisions 0 0 0 '"'"'{}'"'"' "" "$(prev_wm)" || true' calibrator "W1f"
  mutant dirs-mkdir-rc1          $C 'left as they were (exit 3)" >&2; xit 3; }' 'left as they were (exit 3)" >&2; xit 1; }' calibrator "W1b W1c"
  mutant state-mkdir-rc1         $C 'nothing was labelled or written (exit 3)" >&2; xit 3; }' 'nothing was labelled or written (exit 3)" >&2; xit 1; }' calibrator "W1d" 1
  mutant lock-open-rc1           $C 'nothing was labelled or written (exit 3)" >&2; xit 3; }' 'nothing was labelled or written (exit 3)" >&2; xit 1; }' calibrator "W1g" 2
  # R1 mutants run ONLY case R1, which calls reap_group under the kill shadow (never the real kill: see R1)
  mutant r1-pg-gt-0              $C '&& [ "$pg" -gt 1 ] &&' '&& [ "$pg" -gt 0 ] &&' calibrator "R1"
  mutant r1-guard-removed        $C '  [[ "$pg" =~ ^[1-9][0-9]{0,6}$ ]] && [ "$pg" -gt 1 ] && [ "$pg" -le 4194304 ] || return 0' '  :' calibrator "R1"
  mutant r1-own-group-removed    $C '  [ -n "$MY_PGID" ] && [ "$pg" != "$MY_PGID" ] || return 0' '  :' calibrator "R1"
  mutant r1-own-group-fail-open  $C '  [ -n "$MY_PGID" ] && [ "$pg" != "$MY_PGID" ] || return 0' '  [ "$pg" != "$MY_PGID" ] || return 0' calibrator "R1"
  mutant r1-pg-unbounded         $C ' && [ "$pg" -le 4194304 ] || return 0' ' || return 0' calibrator "R1"
  mutant call-dir-reused         $C 'rm -rf -- "${TMPD:?}/call/${idx:?}"; mkdir -p "$cf"' 'mkdir -p "$cf"' calibrator "M2"
fi
finish
