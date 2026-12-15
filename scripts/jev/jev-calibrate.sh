#!/usr/bin/env bash
# jev-calibrate.sh — §11.4.285 traditional-LLM auto-tuning of Jev thresholds.
#
# This is the CONSTITUTION-side calibration loop (an LLM labels sampled shadow
# decisions; thresholds are earned per question type). It is a different tool
# from claude_toolkit's scripts/jev-calibrate.sh (label|sweep|check subcommands
# over operator-supplied ground truth, lock file decisions.lock.json). The two
# do not share a file format; see docs/jev/governance-guide.md.
#
# Loop:
#   1. Sample  — deterministic: sort calibratable decisions by ts, take every
#                k-th to reach --sample (default 50/type; promotion floor 30).
#   2. Label   — the project's main LLM labels each sampled decision from the
#                question, its criteria and the recorded state text. The Jev
#                answer is NOT shown to the labeler (showing it would anchor
#                the label and inflate agreement). Output is parsed
#                structurally (JSON {"label": ...}); a parse failure counts as
#                label_error and is never guessed.
#   3. Compare — per question type: agreement + 0.1-wide confidence bins.
#                recommended_threshold = lowest bin whose empirical agreement
#                is >= floor (default 0.90, env JEV_CALIBRATE_FLOOR).
#   4. Write   — atomic jev-thresholds.json (tmp + rename); the previous file is
#                preserved as jev-thresholds.<epoch>.json. A type promotes only
#                with n_labeled >= min sample AND a qualifying bin. A previously
#                promoted type that now fails is DEMOTED to shadow, loudly.
#
# A decision row is calibratable only if it records the question text and its
# criteria object AND the state text (field state_text), or carries the
# test-seam field label_hint. Rows without them (for example the rows the
# claude_toolkit gate writes today: question "gate", hash only) are counted as
# skipped_uncalibratable and reported; they are never labeled blind.
#
# CALIBRATION SAMPLES (2026-12-01, J-04): besides decisions.jsonl the calibrator reads
# $JEV_STATE_DIR/calibration-samples.jsonl, written by jev-gate.sh (1-in-N sampled, redacted, 0600). Each row carries
# question, criteria, state_text, answer, confidence, endpoint, ts (question_type optional; the real gate rows carry none, so the
# type key is derived (F5): question_type, else type / question_name / name, else the criteria shape (allow/ask/deny -> gate,
# true/false -> risky, any other shape -> crit_<sorted keys>), never the question prose; only when no criteria exist is the
# question text itself used (legacy)). Same rule: a row without question+criteria+state_text is never labeled.
#
# STATUS FILE (machine-readable, read by jev-status.sh): $JEV_STATE_DIR/jev-calibration-status.json, written atomically on
# every non-dry run (also when nothing was calibratable), schema version 1:
#   { "version": 1,
#     "last_run_ts": <epoch>,                 # NOW of the last run
#     "result": "calibrated" | "nothing-calibratable" | "no-decisions",
#     "floor": <num>, "min_sample": <int>,
#     "rows": {"total": <int>, "calibratable": <int>, "skipped_uncalibratable": <int>},
#     "per_type": { "<type>": {"n": <labeled>, "agreement": <num>, "promoted": <bool>, "mode": "shadow"|"enforce", "reason": "<str>"} },
#     "demoted": ["<type>", ...],             # previously promoted, now reverted to shadow (also printed loudly on stderr)
#     "samples_watermark_ts": <epoch>,        # max ts of calibratable calibration-samples rows seen; the sample-size trigger counts rows newer than this
#     "next_due_ts": <epoch>,                 # last_run_ts + JEV_CALIBRATE_INTERVAL_S (default 86400); advisory, the timers decide
#     "trigger_n": <int>,                     # JEV_CALIBRATE_TRIGGER_N (default 200)
#     "inputs_fingerprint": "<str>",          # what this calibration was earned against (§11.4.285), read by the stale trigger
#     "labeller": { "kind", "timeout_s", "timeout_final_s", "timeout_source", "timeout_min_s", "timeout_max_s", "timeout_factor",
#                   "measured_calls", "latency_p50_s", "latency_p90_s", "latency_censoring", "parallelism", "parallelism_inputs",
#                   "budget_s", "budget_exhausted", "fail_fast", "max_wave", "host_refused", "host_refusal", "labeller_unavailable_run" } }
#   per_type.<t> additionally carries label_errors, label_error_classes {timeout, cmd_failed, unparseable, invalid_label},
#   not_attempted and labeller_unavailable (the status copy carries label_errors, label_error_classes and not_attempted).
#
# Exit codes: 0 report produced (promotion is data, not an exit code);
#             1 nothing to calibrate (no decisions / no calibratable rows);
#             2 usage error or a required tool is missing (cannot determine);
#             3 internal error (a labelling call's result record is missing or unreadable; nothing is written);
#            75 another calibration run holds the run lock (nothing read, labelled or written).
#
# Usage: jev-calibrate.sh [--now] [--sample N] [--question-type T] [--alias A] [--dry-run]
# Env (names only):
#   JEV_STATE_DIR (default ~/.local/state/jev)  decisions.jsonl lives here
#   JEV_CONFIG_DIR (default ~/.config/jev)      thresholds written here
#   JEV_EVIDENCE_DIR (default <state>/evidence) thresholds mirrored here
#   JEV_CALIBRATE_ALIAS_CMD  label command; receives the labeling prompt JSON
#        on stdin and must print JSON {"label": ...}. Default: the toolkit
#        provider alias <A> run headless through cma_run_provider (sourced from
#        JEV_CALIBRATE_ALIAS_FILE or the toolkit default alias file).
#   JEV_CALIBRATE_ALIAS_FILE  alias file defining cma_run_provider
#   MAIN_LLM_ALIAS (labeling alias; also read from $JEV_CONFIG_DIR/env or the file $JEV_CONFIG_DIR/main_llm_alias)
#   JEV_CALIBRATE_MODEL (native alias labeler tier on the §11.4.231 ladder: sonnet (default) | opus; haiku only with
#        JEV_CALIBRATE_ALLOW_HAIKU=1 on the consumer's own evidence; fable is refused, rc 2)
#   Every numeric knob below is validated STRICTLY (plain decimal integer or number inside a stated range, no sign, no unit, no
#   leading zero): an invalid value is a usage error, rc 2, before any labelling call. A value is never reset silently.
#   JEV_CALIBRATE_LABEL_TIMEOUT  fixed per-label timeout (s); unset = ADAPTIVE from the measured latency of the last run:
#        clamp(ceil(p90 x JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR (1.5)), _MIN (30), _MAX (600)); no history = _MAX; grows in-run
#        after a wave that timed out. The old fixed 120 s default sat below measured labelling latency (100-117 s).
#   JEV_CALIBRATE_PARALLEL (requested P, clamped to _PARALLEL_MAX) / _PARALLEL_MAX (default 4, 1..64),
#   JEV_CALIBRATE_LABEL_MEM_MB (600, >= 1), _LABEL_THREADS (64, >= 1), _RAM_RESERVE_PCT (40, 40..95),
#   _THREAD_SHARE_PCT (50, 1..100), _TIMEOUT_GROWTH (2, 2..1000), _KILL_GRACE_S (5, 1..3600):
#        HOST BOUND (§12.6 / §12.12), re-measured before EVERY wave: a wave is sized from what the host reports BEFORE it starts:
#        MemAvailable minus a reserve of RAM_RESERVE_PCT of MemTotal must leave room for at least one call of the ESTIMATED
#        LABEL_MEM_MB, and the RLIMIT_NPROC headroom must leave room for at least one call of the ESTIMATED LABEL_THREADS. This is
#        a start-time admission check against estimates, NOT an enforced ceiling: the calls' real memory is neither measured nor
#        capped, so it does not guarantee the host stays under 100-RESERVE (60%) of RAM while calls run (UNCONFIRMED: the only
#        measurement behind 600 MB is a 540 MB whole-run peak). P = min(requested, memory calls, thread calls (THREAD_SHARE_PCT of the headroom)). When the host is over
#        the ceiling (or an input is unreadable: cannot determine) NO call is started, the rows are not_attempted, the true
#        (possibly negative) headroom is recorded in labeller.parallelism_inputs and the run says so on stderr; it never
#        starts a call "because P must be at least 1". The per-call figures are UNCONFIRMED estimates (DATA).
#   RUN LOCK: one calibrator at a time per state dir ($JEV_STATE_DIR/jev-calibrate.lock, flock; the kernel drops the lock when
#        the holder dies, so a crashed run never leaves a stale lock and liveness, not age, decides). A second run exits rc 75
#        (EX_TEMPFAIL) without labelling anything; the scheduler treats rc 75 as a skip.
#   JEV_CALIBRATE_FAIL_FAST (default 5) consecutive cmd_failed results stop a type (labeller unavailable)
#   JEV_CALIBRATE_RUN_BUDGET_S (default 3300; the units allow TimeoutStartSec=3600, pinned by a test) no call is started that
#        could overrun the budget; a fixed LABEL_TIMEOUT above the budget is refused with a warning (no call could ever start)
#   Label errors are a CLOSED set {timeout, cmd_failed, unparseable, invalid_label}, reported per type and NEVER counted as
#   agreement or as disagreement; rows the budget or fail-fast left unlabelled are not_attempted, not errors.
#   JEV_CALIBRATE_FLOOR (default 0.90), JEV_CALIBRATE_MIN_SAMPLE (default 30)
#   JEV_CALIBRATE_INTERVAL_S (default 86400), JEV_CALIBRATE_TRIGGER_N (default 200) — recorded in the status file
#   JEV_NOW_EPOCH, JEV_MEMINFO_FILE, JEV_NPROC_LIMIT, JEV_NPROC_USED (test seams, honoured ONLY with JEV_TEST=1: they feed the
#        host-safety bound, so production never reads them)

set -euo pipefail

# shellcheck source=lib_decide.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_decide.sh"
JEV_STATE_DIR="$(jev_state_dir)"; JEV_CONFIG_DIR="$(jev_config_dir)"; JEV_EVIDENCE_DIR="$(jev_evidence_dir)"   # the ONE shared resolver (r5 I5-2, r6 I6-2)
NOW="$(date +%s)"; [ "${JEV_TEST:-}" != "1" ] || NOW="${JEV_NOW_EPOCH:-$NOW}"   # clock seam is test-only (r6 n6-1)
# Strict knob validation (round 2, F4): an invalid value is refused loudly (rc 2), never silently reset or passed on to a later
# crash. A knob that is SET but empty is invalid too (only an unset knob takes its default).
knob_uint() { # knob_uint <NAME> <default> <min> <max> -> prints the value; rc 2 + message when invalid
  local n="$1" d="$2" lo="$3" hi="$4" v
  v="${!n-$d}"
  if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then printf '%s' "$v"; return 0; fi
  echo "jev-calibrate: $n must be a plain integer in $lo..$hi (got '$v'); refusing, no silent default" >&2; return 2
}
knob_num() { # knob_num <NAME> <default> <min> <max> -> prints the value (decimal allowed, no sign/exponent)
  local n="$1" d="$2" lo="$3" hi="$4" v
  v="${!n-$d}"
  if [[ "$v" =~ ^(0|[1-9][0-9]{0,5})(\.[0-9]{1,6})?$ ]] && awk -v v="$v" -v a="$lo" -v b="$hi" 'BEGIN{exit !(v+0 >= a+0 && v+0 <= b+0)}'; then printf '%s' "$v"; return 0; fi
  echo "jev-calibrate: $n must be a plain number in $lo..$hi (got '$v'); refusing, no silent default" >&2; return 2
}
FLOOR="$(knob_num JEV_CALIBRATE_FLOOR 0.90 0 1)" || exit 2
MIN_SAMPLE="$(knob_uint JEV_CALIBRATE_MIN_SAMPLE 30 1 1000000)" || exit 2

SAMPLE=50
ONLY_TYPE=""
ALIAS=""; ALIAS_SOURCE=""
DRY_RUN=0
need_val() { [ "$1" -ge 2 ] || { echo "jev-calibrate: $2 needs a value" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --now) shift ;;
    --sample) need_val $# "$1"; SAMPLE="$2"; shift 2 ;;
    --question-type) need_val $# "$1"; ONLY_TYPE="$2"; shift 2 ;;
    --alias) need_val $# "$1"; ALIAS="$2"; ALIAS_SOURCE="arg"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --help|-h) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;;
    *) echo "jev-calibrate: unknown argument: $1" >&2; exit 2 ;;
  esac
done
[[ "$SAMPLE" =~ ^[1-9][0-9]{0,8}$ ]] || { echo "jev-calibrate: --sample must be a positive plain integer (got '$SAMPLE')" >&2; exit 2; }
# main-LLM alias discovery (2026-11-12): --alias > MAIN_LLM_ALIAS (env) > MAIN_LLM_ALIAS in $JEV_CONFIG_DIR/env > $JEV_CONFIG_DIR/main_llm_alias (first line) > "claude".
# The record (main_llm_alias {name, source}) names the alias AND where it came from; nothing is guessed silently.
if [ -z "$ALIAS_SOURCE" ]; then
  _envfile_alias=""; [ -f "$JEV_CONFIG_DIR/env" ] && _envfile_alias="$(jev_env_get "$JEV_CONFIG_DIR/env" MAIN_LLM_ALIAS 2>/dev/null || true)"
  if [ -n "${MAIN_LLM_ALIAS:-}" ]; then ALIAS="$MAIN_LLM_ALIAS"; ALIAS_SOURCE="env:MAIN_LLM_ALIAS"
  elif [ -n "$_envfile_alias" ]; then ALIAS="$_envfile_alias"; ALIAS_SOURCE="envfile:MAIN_LLM_ALIAS"
  elif [ -s "$JEV_CONFIG_DIR/main_llm_alias" ]; then ALIAS="$(head -n1 "$JEV_CONFIG_DIR/main_llm_alias" | tr -d '\r')"; ALIAS_SOURCE="file:$JEV_CONFIG_DIR/main_llm_alias"
  else ALIAS="claude"; ALIAS_SOURCE="default"; fi
fi
case "$ALIAS" in *[!A-Za-z0-9._-]*|"") echo "jev-calibrate: the main-LLM alias ($ALIAS_SOURCE) must be a plain alias name" >&2; exit 2 ;; esac

command -v jq >/dev/null 2>&1 || { echo "jev-calibrate: jq is required (JSON parsing); cannot determine (rc 2)" >&2; exit 2; }

# RUN LOCK (round 2, F3; round 3, S2: taken BEFORE the first read or write of the status file, so a second run never reads a
# status another run is about to rewrite and never writes one, not even the no-decisions record). Two calibrators on one state
# dir would each compute P from the WHOLE memory headroom (measured: 2 runs, headroom of 4 calls, 8 concurrent calls) and race on
# the status/thresholds read-modify-write. flock is released by the kernel when the holder dies, so a SIGKILLed run leaves
# nothing stale (liveness, never age). The lock fd is NOT inherited by labeller calls (9>&- in label_one), so a stray labeller
# descendant cannot keep it.
command -v flock >/dev/null 2>&1 || { echo "jev-calibrate: flock (util-linux) is required for the run lock; cannot determine (rc 2)" >&2; exit 2; }
command -v setsid >/dev/null 2>&1 || { echo "jev-calibrate: setsid (util-linux) is required to bound each labelling call; cannot determine (rc 2)" >&2; exit 2; }
mkdir -p "$JEV_STATE_DIR"
exec 9>>"$JEV_STATE_DIR/jev-calibrate.lock"
chmod 600 "$JEV_STATE_DIR/jev-calibrate.lock" 2>/dev/null || true
if ! flock -n 9; then
  echo "jev-calibrate: another calibration run holds $JEV_STATE_DIR/jev-calibrate.lock; this run labels nothing (rc 75)" >&2
  exit 75
fi
TMPD="$(mktemp -d)"
MY_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ' || true)"
# reap_group <pgid-file> <grace-s> — one labelling call runs in its OWN session/process group (setsid); its leader writes its pid
# (= the group id) to <pgid-file>. After the call returns, every process still in that group (a stray the labeller left behind,
# possibly holding a descriptor) gets TERM, then KILL once <grace-s> has passed (grace 0 = KILL at once, used after a timeout: the
# call already had its whole timeout). The pid file is removed afterwards, so a group is signalled at most once and a stale id is
# never reused. §11.4.263: the id must be a plain integer > 1 and never this run's own group, else NOTHING is signalled.
reap_group() {
  local pgf="$1" grace="$2" pg i=0
  pg="$(cat "$pgf" 2>/dev/null || true)"; rm -f -- "$pgf"
  [[ "$pg" =~ ^[1-9][0-9]*$ ]] && [ "$pg" -gt 1 ] || return 0
  [ -z "$MY_PGID" ] || [ "$pg" != "$MY_PGID" ] || return 0
  if [ "$grace" -gt 0 ]; then
    kill -TERM -- "-$pg" 2>/dev/null || return 0     # ESRCH: the group is already empty
    while kill -0 -- "-$pg" 2>/dev/null && [ "$i" -lt $((grace * 10)) ]; do sleep 0.1; i=$((i + 1)); done
  fi
  kill -KILL -- "-$pg" 2>/dev/null || true
}
# reap_inflight — on any exit (including INT/TERM of this run), reap the calls still in flight (their pid files still exist)
reap_inflight() { local f; for f in "${TMPD:?}"/call/*/pg; do [ -e "$f" ] && reap_group "$f" 0; done; return 0; }
trap 'reap_inflight; rm -rf "${TMPD:?}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$TMPD/cwd" "$TMPD/res" "$TMPD/call"

DECISIONS="$JEV_STATE_DIR/decisions.jsonl"
SAMPLES="$JEV_STATE_DIR/calibration-samples.jsonl"
STATUS="$JEV_STATE_DIR/jev-calibration-status.json"
# §11.4.285: the identity of what this calibration was EARNED against (constitution revision + decision-model id).
# Recorded in the status file so jev-calibrate-schedule.sh --run stale can force a recalibration when either moves.
INPUTS_FP="$(jev_inputs_fingerprint)"
INTERVAL_S="$(knob_uint JEV_CALIBRATE_INTERVAL_S 86400 1 31536000)" || exit 2
TRIGGER_N="$(knob_uint JEV_CALIBRATE_TRIGGER_N 200 1 1000000000)" || exit 2

# write_status <result> <total> <cal> <skipped> <per_type-json> <demoted-text> <watermark> — atomic, 0600, never on --dry-run
write_status() {
  [ "$DRY_RUN" = "0" ] || return 0
  mkdir -p "$JEV_STATE_DIR"
  jq -cn --argjson now "$NOW" --arg result "$1" --argjson floor "$FLOOR" --argjson min "$MIN_SAMPLE" \
        --argjson total "$2" --argjson cal "$3" --argjson skip "$4" --argjson pt "$5" --arg dem "$6" \
        --argjson wm "$7" --argjson interval "$INTERVAL_S" --argjson trig "$TRIGGER_N" \
        --arg fp "${INPUTS_FP:-unknown}" --argjson lab "${LABELLER_JSON:-null}" \
    '{version:1, last_run_ts:$now, result:$result, floor:$floor, min_sample:$min,
      rows:{total:$total, calibratable:$cal, skipped_uncalibratable:$skip}, per_type:$pt,
      demoted:($dem | split(" ") | map(select(length>0))), samples_watermark_ts:$wm,
      next_due_ts:($now+$interval), trigger_n:$trig, inputs_fingerprint:$fp, labeller:$lab}' | jev_write_atomic "$STATUS"
  chmod 600 "$STATUS" 2>/dev/null || true
}
# labeller block (2026-12-09): carried over unchanged by a run that labels nothing, so the measured latency history survives
LABELLER_JSON="$(jq -c '.labeller // null' "$STATUS" 2>/dev/null || true)"; [ -n "$LABELLER_JSON" ] || LABELLER_JSON=null
prev_wm() { jq -r '.samples_watermark_ts // 0' "$STATUS" 2>/dev/null || echo 0; }

if [ ! -s "$DECISIONS" ] && [ ! -s "$SAMPLES" ]; then
  echo "jev-calibrate: no decisions at $DECISIONS and no samples at $SAMPLES — nothing to calibrate" >&2
  write_status no-decisions 0 0 0 '{}' "" "$(prev_wm)"
  exit 1
fi

# ---- labeller tuning (2026-12-09 root-cause fix; every value is consumer DATA, never a hidden literal) -------------------
# Label timeout: ADAPTIVE from measured latency unless the operator fixes it (JEV_CALIBRATE_LABEL_TIMEOUT, recorded as
# source env). Adaptive start = clamp(ceil(prev p90 x FACTOR), MIN, MAX) where prev p90 is the labeller.latency_p90_s the
# last run MEASURED (status file); no history -> MAX, so the first measurement is never censored. In-run: after every wave
# the timeout is re-derived from this run's latencies (a timed-out call counts as latency >= its timeout: censored, never
# dropped) and, after a wave with a timeout, grown to at least 2 x the old value (bounded by MAX).
TO_MIN="$(knob_uint JEV_CALIBRATE_LABEL_TIMEOUT_MIN 30 1 86400)" || exit 2
TO_MAX="$(knob_uint JEV_CALIBRATE_LABEL_TIMEOUT_MAX 600 1 86400)" || exit 2
TO_FACTOR="$(knob_num JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR 1.5 0.1 100)" || exit 2
TO_GROWTH="$(knob_uint JEV_CALIBRATE_TIMEOUT_GROWTH 2 2 1000)" || exit 2          # in-run growth factor after a wave with a timeout
KILL_GRACE="$(knob_uint JEV_CALIBRATE_KILL_GRACE_S 5 1 3600)" || exit 2           # timeout -k grace before SIGKILL
FAIL_FAST="$(knob_uint JEV_CALIBRATE_FAIL_FAST 5 1 1000000)" || exit 2            # consecutive cmd_failed results that mark the labeller unavailable
BUDGET_S="$(knob_uint JEV_CALIBRATE_RUN_BUDGET_S 3300 1 86400)" || exit 2         # whole-run labelling budget; the units allow TimeoutStartSec=3600
[ "$TO_MAX" -ge "$TO_MIN" ] || { echo "jev-calibrate: need JEV_CALIBRATE_LABEL_TIMEOUT_MIN <= JEV_CALIBRATE_LABEL_TIMEOUT_MAX ($TO_MIN > $TO_MAX)" >&2; exit 2; }
clamp_to() { local v="$1"; [ "$v" -lt "$TO_MIN" ] && v="$TO_MIN"; [ "$v" -gt "$TO_MAX" ] && v="$TO_MAX"; printf '%s' "$v"; }
timeout_from_p90() { clamp_to "$(awk -v a="$1" -v f="$TO_FACTOR" 'BEGIN{v=a*f; c=int(v); if (c<v) c++; print c}')"; }
p90_of() { sort -g "$1" | awk '{a[NR]=$1} END{if(NR==0){exit} i=int(0.9*NR); if(i<0.9*NR) i++; if(i<1) i=1; printf("%.3f\n", a[i])}'; }
p50_of() { sort -g "$1" | awk '{a[NR]=$1} END{if(NR==0){exit} i=int(0.5*NR); if(i<0.5*NR) i++; if(i<1) i=1; printf("%.3f\n", a[i])}'; }
next_timeout() { # next_timeout <current> — re-derive from this run's latencies; after a timeout, at least double (bounded)
  local cur="$1" v p
  p="$(p90_of "$TMPD/lat.txt" 2>/dev/null || true)"
  if [ -n "$p" ]; then v="$(timeout_from_p90 "$p")"; else v="$cur"; fi
  if [ "${WAVE_TIMEOUTS:-0}" -gt 0 ]; then local g; g="$(clamp_to $((cur * TO_GROWTH)))"; [ "$v" -lt "$g" ] && v="$g"; fi
  printf '%s' "$v"
}
prev_p90="$(jq -r '.labeller.latency_p90_s // empty' "$STATUS" 2>/dev/null || true)"
case "$prev_p90" in ''|*[!0-9.]*) prev_p90="" ;; esac
if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT+x}" ]; then   # SET (even empty) = fixed: an empty value is refused by knob_uint, never silently adaptive
  TO="$(knob_uint JEV_CALIBRATE_LABEL_TIMEOUT 1 1 86400)" || exit 2; TO_SRC="env:JEV_CALIBRATE_LABEL_TIMEOUT"
  if [ "$TO" -gt "$BUDGET_S" ]; then
    echo "jev-calibrate: JEV_CALIBRATE_LABEL_TIMEOUT=$TO exceeds JEV_CALIBRATE_RUN_BUDGET_S=$BUDGET_S: no call could ever start inside the budget; refusing" >&2; exit 2
  fi
else
  # ADAPTIVE (round 3, S5): every timeout the run can choose lies in MIN..MAX (start, in-run growth and the p90 derivation are all
  # clamped there), so a MIN or MAX above the run budget would let the run pick a timeout with which no call can ever start inside
  # the budget. Refused up front, rc 2, before any call; MAX == budget is allowed (one call can start at the very beginning).
  for _k in JEV_CALIBRATE_LABEL_TIMEOUT_MIN:"$TO_MIN" JEV_CALIBRATE_LABEL_TIMEOUT_MAX:"$TO_MAX"; do
    if [ "${_k#*:}" -gt "$BUDGET_S" ]; then
      echo "jev-calibrate: ${_k%%:*}=${_k#*:} exceeds JEV_CALIBRATE_RUN_BUDGET_S=$BUDGET_S: an adaptive timeout up to it could leave no call able to start inside the budget; refusing" >&2; exit 2
    fi
  done
  if [ -n "$prev_p90" ]; then
    TO="$(timeout_from_p90 "$prev_p90")"; TO_SRC="adaptive:prev-p90=${prev_p90}s x${TO_FACTOR}"
  else
    TO="$TO_MAX"; TO_SRC="adaptive:no-history(max)"
  fi
fi
[ "$TO" -le "$BUDGET_S" ] || { echo "jev-calibrate: internal error: label timeout ${TO}s above the run budget ${BUDGET_S}s" >&2; exit 3; }
TO0="$TO"

# Host bound (§12.6 memory ceiling, §12.12 thread headroom), re-measured before EVERY wave (round 2, F2). Memory: calls that fit =
# floor((MemAvailable - RESERVE% x MemTotal) / per-call MB): a start-time admission check against the ESTIMATED per-call figure
# (reserve 40% of MemTotal); it does not measure or cap what a running call really uses, so it does not by itself keep the host
# under 60% of RAM (round 3, D1).
# The raw figure is kept (it is NEGATIVE when the host is already over the ceiling) and recorded as it is. Threads: calls that fit
# = floor(THREAD_SHARE% x (RLIMIT_NPROC - used threads) / per-call threads); P=1 is still allowed while the whole headroom holds one
# call. A cap of 0 means NO call is started (never "P is at least 1"). An unreadable input is "cannot determine": cap 0, refuse.
# Per-call MB / threads are DATA (600 / 64), UNCONFIRMED per call (the only measurement is a 540 MB whole-run peak).
PER_MB="$(knob_uint JEV_CALIBRATE_LABEL_MEM_MB 600 1 1048576)" || exit 2
PER_THR="$(knob_uint JEV_CALIBRATE_LABEL_THREADS 64 1 1048576)" || exit 2
RESERVE_PCT="$(knob_uint JEV_CALIBRATE_RAM_RESERVE_PCT 40 40 95)" || exit 2
THR_SHARE="$(knob_uint JEV_CALIBRATE_THREAD_SHARE_PCT 50 1 100)" || exit 2
PAR_MAX="$(knob_uint JEV_CALIBRATE_PARALLEL_MAX 4 1 64)" || exit 2
PAR_REQ=""; [ -z "${JEV_CALIBRATE_PARALLEL+x}" ] || PAR_REQ="$(knob_uint JEV_CALIBRATE_PARALLEL 1 1 64)" || exit 2
SEAM_MEMINFO=/proc/meminfo; SEAM_NPROC_LIMIT=""; SEAM_NPROC_USED=""
if [ "${JEV_TEST:-}" = 1 ]; then   # seams that feed the host-safety bound are test-only
  [ -z "${JEV_MEMINFO_FILE+x}" ] || SEAM_MEMINFO="$JEV_MEMINFO_FILE"
  if [ -n "${JEV_NPROC_LIMIT+x}" ]; then
    [ "$JEV_NPROC_LIMIT" = unlimited ] || [[ "$JEV_NPROC_LIMIT" =~ ^(0|[1-9][0-9]{0,8})$ ]] || { echo "jev-calibrate: JEV_NPROC_LIMIT must be an integer or 'unlimited' (got '$JEV_NPROC_LIMIT')" >&2; exit 2; }
    SEAM_NPROC_LIMIT="$JEV_NPROC_LIMIT"
  fi
  if [ -n "${JEV_NPROC_USED+x}" ]; then
    [[ "$JEV_NPROC_USED" =~ ^(0|[1-9][0-9]{0,8})$ ]] || { echo "jev-calibrate: JEV_NPROC_USED must be an integer (got '$JEV_NPROC_USED')" >&2; exit 2; }
    SEAM_NPROC_USED="$JEV_NPROC_USED"
  fi
fi
HOST_MAXP=0   # sets: HOST_MAXP (calls the host can take now, 0..PAR), HOST_INFO_JSON (the measured inputs), HOST_WHY (reason when 0)
host_measure() {
  local p="$PAR_MAX" mt ma head_kb p_mem lim used p_thr head_thr why=""
  [ -z "$PAR_REQ" ] || { p="$PAR_REQ"; [ "$p" -le "$PAR_MAX" ] || p="$PAR_MAX"; }
  mt="$(awk '/^MemTotal:/{print $2}' "$SEAM_MEMINFO" 2>/dev/null || true)"; ma="$(awk '/^MemAvailable:/{print $2}' "$SEAM_MEMINFO" 2>/dev/null || true)"
  p_mem=0; head_kb=0
  if [[ "$mt" =~ ^[0-9]+$ ]] && [[ "$ma" =~ ^[0-9]+$ ]]; then
    head_kb=$(( ma - mt * RESERVE_PCT / 100 ))
    if [ "$head_kb" -ge 0 ]; then p_mem=$(( head_kb / (PER_MB * 1024) )); else p_mem=$(( -((-head_kb) / (PER_MB * 1024)) - 1 )); fi
    [ "$p_mem" -ge 1 ] || why="memory: available ${ma} kB leaves ${head_kb} kB above the ${RESERVE_PCT}% reserve of ${mt} kB, less than one call (${PER_MB} MB); the host is at or over the $((100 - RESERVE_PCT))% RAM ceiling"
  else why="memory: MemTotal/MemAvailable unreadable ($SEAM_MEMINFO); cannot determine"; fi
  lim="${SEAM_NPROC_LIMIT:-$(ulimit -u 2>/dev/null || echo '')}"
  used="${SEAM_NPROC_USED:-$(ps -L -u "$(id -u)" --no-headers 2>/dev/null | wc -l)}"
  p_thr=$p; head_thr=-1
  if [ "$lim" != unlimited ]; then
    if [[ "$lim" =~ ^[0-9]+$ ]] && [[ "$used" =~ ^[0-9]+$ ]]; then
      head_thr=$(( lim - used ))
      if [ "$head_thr" -lt 0 ]; then p_thr=0; else p_thr=$(( head_thr * THR_SHARE / 100 / PER_THR )); [ "$p_thr" -ge 1 ] || { [ "$head_thr" -ge "$PER_THR" ] && p_thr=1 || p_thr=0; }; fi
      [ "$p_thr" -ge 1 ] || why="${why:+$why; }threads: RLIMIT_NPROC headroom ${head_thr} (limit ${lim}, used ${used}) holds less than one call (${PER_THR} threads)"
    else p_thr=0; why="${why:+$why; }threads: RLIMIT_NPROC limit/used unreadable (limit '${lim}', used '${used}'); cannot determine"; fi
  fi
  [ "$p_mem" -lt "$p" ] && p="$p_mem"
  [ "$p_thr" -lt "$p" ] && p="$p_thr"
  [ "$p" -ge 0 ] || p=0
  HOST_MAXP="$p"; HOST_WHY="$why"
  HOST_INFO_JSON="$(jq -cn --arg req "${PAR_REQ:-}" --argjson pmax "$PAR_MAX" --arg mt "${mt:-}" --arg ma "${ma:-}" --argjson hk "$head_kb" \
        --argjson pmem "$p_mem" --argjson rsv "$RESERVE_PCT" --arg lim "$lim" --arg used "$used" --argjson ht "$head_thr" --argjson pthr "$p_thr" \
        --argjson mb "$PER_MB" --argjson th "$PER_THR" --argjson share "$THR_SHARE" \
    '{requested:$req, max:$pmax, mem_total_kb:$mt, mem_available_kb:$ma, reserve_pct:$rsv, mem_headroom_kb:$hk, per_call_mb:$mb, p_mem:$pmem,
      nproc_limit:$lim, nproc_used:$used, thread_headroom:$ht, thread_share_pct:$share, per_call_threads:$th, p_threads:$pthr}')"
}
host_measure
PAR="$HOST_MAXP"; HOST_REFUSED=false; HOST_REFUSAL=""
printf '%s\n' "$HOST_INFO_JSON" > "$TMPD/par_inputs.json"

if [ -n "${JEV_CALIBRATE_ALIAS_CMD:-}" ]; then
  LABEL_CMD="$JEV_CALIBRATE_ALIAS_CMD"
  LABEL_CWD="$PWD"; LABEL_KIND="cmd"   # an operator command may be relative to the caller's cwd: kept
else
  ALIAS_FILE="$(jev_aliases_file)"
  if [ ! -f "$ALIAS_FILE" ]; then
    echo "jev-calibrate: no label command: set JEV_CALIBRATE_ALIAS_CMD or provide the toolkit alias file ($ALIAS_FILE); cannot determine (rc 2)" >&2
    exit 2
  fi
  # cma_run_provider is a shell function from the toolkit alias file, not an
  # executable. The prompt JSON on stdin becomes the headless -p prompt.
  # UNCONFIRMED: the model's reply is expected to be a bare JSON object; replies
  # that are not parse as label_error (counted, never guessed).
  # Vocabulary (F1): when the criteria keys are exactly "true" and "false", the decision's own answers are yes/no; the prompt says
  # the two spellings mean the same, and label_one maps them in the validity check and in the comparison.
  export JEV_LABEL_PREFIX='Reply with ONLY a JSON object {"label": "<criteria key>"} choosing the correct criteria key for this decision (when the criteria keys are "true" and "false", answer "true" or "false"; "yes" and "no" mean the same): '
  # The default labeller runs in an EMPTY scratch cwd: run from a repository, every headless call would also load that
  # project's CLAUDE.md governance context (measured in a consumer: ~421k tokens), which costs latency on every label.
  LABEL_CWD="$TMPD/cwd"; LABEL_KIND="alias"
  case "$ALIAS" in
    claude|claude[0-9]*)
      # NATIVE main-LLM alias (aliases.sh defines `claudeN` as CLAUDE_CONFIG_DIR=~/.claude-claudeN cma_run). §11.4.231 ladder:
      # the cheapest admissible rung is the default (sonnet); opus allowed; fable NEVER; haiku only on the consumer's own
      # recorded evidence (§11.4.231(D.1): a haiku call must receive its full context) via JEV_CALIBRATE_ALLOW_HAIKU=1.
      CAL_MODEL="${JEV_CALIBRATE_MODEL:-sonnet}"
      case "$CAL_MODEL" in
        *[!A-Za-z0-9._-]*) echo "jev-calibrate: JEV_CALIBRATE_MODEL must be a plain model name" >&2; exit 2 ;;
        *fable*) echo "jev-calibrate: model '$CAL_MODEL' refused: fable is never a dispatch tier (§11.4.209/§11.4.231); use sonnet or opus" >&2; exit 2 ;;
        *haiku*) [ "${JEV_CALIBRATE_ALLOW_HAIKU:-0}" = 1 ] || { echo "jev-calibrate: model '$CAL_MODEL' refused: haiku is admitted only with JEV_CALIBRATE_ALLOW_HAIKU=1, set on the consumer's own evidence that a haiku labelling call receives its full context (§11.4.231(D.1))" >&2; exit 2; } ;;
        *sonnet*|*opus*) ;;
        *) echo "jev-calibrate: model '$CAL_MODEL' is not on the §11.4.231 ladder (sonnet < opus; haiku by opt-in)" >&2; exit 2 ;;
      esac
      LABEL_KIND="native:$CAL_MODEL"
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); d=\"\$4/.claude-\$2\"; [ -d \"\$d\" ] && export CLAUDE_CONFIG_DIR=\"\$d\"; cma_run -p \"\$JEV_LABEL_PREFIX\$p\" --model \"\$3\" </dev/null' _$(printf ' %q' "$ALIAS_FILE" "$ALIAS" "$CAL_MODEL" "$(jev_home)")" ;;
    *)  # provider alias (its model is the provider record's; §11.4.301 cost-tier default-deny governs it)
      LABEL_KIND="provider:$ALIAS"
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); cma_run_provider \"\$2\" -p \"\$JEV_LABEL_PREFIX\$p\" </dev/null' _$(printf ' %q' "$ALIAS_FILE" "$ALIAS")" ;;
  esac
fi

# Calibratable rows -> ts \t type \t conf \t prompt-json(compact, no TAB/NL) \t answer \t endpoint|model
# Sources: decisions.jsonl and calibration-samples.jsonl (same row contract; a row never labeled blind).
# shellcheck source=lib_calibrate_rows.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib_calibrate_rows.sh"   # ONE row selection shared with jev-calibrate-schedule.sh (F2)
JQ_ROWS="$JEV_CAL_JQ_ROWS"; JQ_RAW="$JEV_CAL_JQ_RAW"
: > "$TMPD/all.tsv"; TOTAL_ROWS=0
for f in "$DECISIONS" "$SAMPLES"; do
  [ -s "$f" ] || continue
  jq -Rr "$JQ_RAW" "$f" >> "$TMPD/all.tsv" 2>/dev/null || true
  TOTAL_ROWS=$(( TOTAL_ROWS + $(grep -c . "$f" || true) ))
done
SAMPLES_WM="$(prev_wm)"
if [ -s "$SAMPLES" ]; then
  _wm="$(jq -Rr "$JQ_RAW" "$SAMPLES" 2>/dev/null | cut -f1 | sort -n | tail -1 || true)"
  [ -z "$_wm" ] || SAMPLES_WM="$_wm"
fi
CAL_ROWS="$(grep -c . "$TMPD/all.tsv" || true)"
SKIPPED=$(( ${TOTAL_ROWS:-0} - ${CAL_ROWS:-0} ))
if [ "${CAL_ROWS:-0}" -eq 0 ]; then
  echo "jev-calibrate: $SKIPPED of ${TOTAL_ROWS:-0} decision/sample row(s) lack question/criteria/state_text; nothing calibratable (see header)" >&2
  write_status nothing-calibratable "${TOTAL_ROWS:-0}" 0 "$SKIPPED" '{}' "" "$SAMPLES_WM"
  exit 1
fi

prev_promoted() { # prev_promoted <type>
  local f="$JEV_CONFIG_DIR/jev-thresholds.json"
  [ -f "$f" ] || f="$JEV_EVIDENCE_DIR/jev-thresholds.json"
  [ -f "$f" ] || { echo false; return; }
  jq -r --arg t "$1" '.per_type[$t].promoted // false' "$f" 2>/dev/null || echo false
}

# label_one <idx> <timeout> <prompt-json> <jev-answer> — one labelling call; writes "$TMPD/res/<idx>": class \t seconds \t agree(0|1).
# The record holds ONLY values the script itself produced (a closed class word, a number, 0|1): the labeller's reply, which may
# carry a TAB or newline, is reduced to its class and its agreement bit inside this function and never written (round 2, F5).
# Closed error-class set (never counted as agreement OR disagreement): timeout | cmd_failed | unparseable | invalid_label.
#   timeout       the call hit its timeout: rc 124, or rc 137 (the -k kill) ONLY when the measured elapsed time reached the
#                 timeout; a 137 before that is an external SIGKILL (for example the OOM killer) and is cmd_failed (F6)
#   cmd_failed    non-zero exit and no parseable label (quota, auth, missing tool, killed: the labeller could not answer)
#   unparseable   the call returned but no {"label": ...} object could be read
#   invalid_label a label that is not one of THIS question's criteria keys (it can never be compared with the Jev answer)
# Vocabulary (F1): a criteria object with exactly the keys true/false is answered by Jev as yes/no; yes==true and no==false on
# such a question, in the validity check AND in the comparison (and so in per_endpoint, which is folded from the same bit).
# The labeller's stderr is discarded: only the class reaches the records (no value is logged, §11.4.10).
label_one() {
  local idx="$1" to="$2" prompt="$3" ans="$4" out rc=0 t0 t1 dur label class tf=0 clab cans agree=0 cf="$TMPD/call/$1" sp timedout=0
  mkdir -p "$cf"; printf '%s' "$prompt" > "$cf/in"; : > "$cf/out"
  t0="$(date +%s%N)"
  # LABEL_CMD is a command template the OPERATOR supplied (env/arg), never decision data. 9>&- keeps the run lock out of the call.
  # BOUNDED CALL (round 3, S1). The reply goes to a per-call FILE, never a pipe the caller reads to EOF: before, a labeller that
  # answered and left a descendant holding stdout open made "$(... | timeout ...)" wait for that descendant (measured: 2 s
  # timeout, 6 s call; a 60 s stray made a 60 s call), so the timeout bounded nothing. The call runs in its own session and
  # process group (setsid execs the leader in place, which writes its pid = the group id to "$cf/pg"); when it returns, reap_group
  # signals whatever is left in that group. Wall time per call <= timeout + kill grace (+ the reap grace after a normal answer).
  ( cd "$LABEL_CWD" && exec setsid -w bash -c 'printf "%s" "$$" > "$1"; exec timeout -k "$2" "$3" bash -c "$4"' _ \
      "$cf/pg" "$KILL_GRACE" "$to" "$LABEL_CMD" <"$cf/in" >"$cf/out" 2>/dev/null 9>&- ) &
  sp=$!
  { wait "$sp"; } 2>/dev/null || rc=$?
  t1="$(date +%s%N)"
  dur="$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf("%.3f", (b-a)/1e9)}')"
  if [ "$rc" -eq 124 ] || { [ "$rc" -eq 137 ] && awk -v d="$dur" -v t="$to" 'BEGIN{exit !(d+0 >= t+0)}'; }; then timedout=1; fi
  if [ "$timedout" = 1 ]; then reap_group "$cf/pg" 0; else reap_group "$cf/pg" "$KILL_GRACE"; fi
  out="$(head -c 1048576 "$cf/out" 2>/dev/null || true)"
  # the reply may carry banner lines (decision-layer notice): take the last {...} object; plain JSON output is the same object
  label="$(printf '%s' "$out" | grep -o '{[^{}]*}' | tail -1 | jq -r '.label // empty' 2>/dev/null || true)"
  tf="$(printf '%s' "$prompt" | jq -r 'if ((.criteria | type) == "object") and ((.criteria | keys) == ["false","true"]) then 1 else 0 end' 2>/dev/null || echo 0)"
  if [ "$timedout" = 1 ]; then class=timeout
  elif [ -z "$label" ] && [ "$rc" -ne 0 ]; then class=cmd_failed
  elif [ -z "$label" ]; then class=unparseable
  # valid = a criteria key; on a true/false question yes/no are valid too (Jev's vocabulary there; rejecting them would be a
  # false-positive refusal, §11.4.201(1), and would starve calibration)
  elif ! printf '%s' "$prompt" | jq -e --arg l "$label" '(.criteria | type) == "object" and ((.criteria | has($l))
         or (((.criteria | keys) == ["false","true"]) and ($l == "yes" or $l == "no")))' >/dev/null 2>&1; then
    class=invalid_label
  else class=ok; fi
  if [ "$class" = ok ]; then
    clab="$label"; cans="$ans"
    if [ "$tf" = 1 ]; then
      case "$clab" in yes) clab=true ;; no) clab=false ;; esac
      case "$cans" in yes) cans=true ;; no) cans=false ;; esac
    fi
    [ "$clab" = "$cans" ] && agree=1
  fi
  printf '%s\t%s\t%s\n' "$class" "$dur" "$agree" > "$TMPD/res/$idx"
}

RUN_START="$(date +%s)"; BUDGET_HIT=0; LABELLER_DOWN=0; MAX_WAVE=0; : > "$TMPD/lat.txt"
# label_type <sample.tsv> — label in waves, in sample order; sets n_labeled n_errors n_not_attempted UNAVAIL and the per-class
# counters; appends to labeled.tsv. Results are folded in INDEX order, so P changes wall time, never the outcome. Before every wave
# the host is re-measured (host_measure): a wave never exceeds what the host can take now, and a host over the ceiling gets no call.
# A labeller declared unavailable (fail-fast) or a host refusal is RUN-WIDE: later types are not_attempted, not re-tried (F10).
label_type() {
  local f="$1" total i j w idx cls dur agree conf answer epm wcap _ts _qt _p
  local consec_failed=0 skip_type=0
  local -a P_ROWS
  mapfile -t P_ROWS < <(tr '\t' '\037' < "$f")
  total="${#P_ROWS[@]}"
  n_labeled=0; n_errors=0; n_not_attempted=0; UNAVAIL=false
  E_timeout=0; E_cmd_failed=0; E_unparseable=0; E_invalid_label=0
  rm -f "${TMPD:?}/res/"* 2>/dev/null || true   # a missing result file must never read the previous type's record (pinned: M1)
  i=0; skip_type=0
  # round 3: a run-wide stop (labeller down, host refused) skips THIS type's calls while leaving i at 0, so all of its rows are
  # counted not_attempted below; before, i was set to total and the skipped type reported not_attempted 0 (U, H4)
  [ "$LABELLER_DOWN" = 1 ] && { UNAVAIL=true; skip_type=1; }
  [ "$HOST_REFUSED" = true ] && skip_type=1
  while [ "$skip_type" = 0 ] && [ "$i" -lt "$total" ]; do
    [ $(( $(date +%s) - RUN_START + TO )) -gt "$BUDGET_S" ] && BUDGET_HIT=1
    [ "$BUDGET_HIT" = 1 ] && break
    host_measure; wcap="$HOST_MAXP"
    if [ "$wcap" -lt 1 ]; then
      HOST_REFUSED=true; HOST_REFUSAL="$HOST_WHY"
      printf '%s\n' "$HOST_INFO_JSON" > "$TMPD/par_inputs.json"   # the TRUE (possibly negative) headroom that caused the refusal
      echo "jev-calibrate: HOST OVER ITS CEILING: no labelling call started ($HOST_WHY)" >&2
      break
    fi
    w=0; WAVE_TIMEOUTS=0
    while [ "$w" -lt "$wcap" ] && [ $((i + w)) -lt "$total" ]; do
      idx=$((i + w)); IFS=$'\x1f' read -r _ts _qt _p prompt answer _e <<<"${P_ROWS[$idx]}"
      label_one "$idx" "$TO" "$prompt" "$answer" &
      w=$((w + 1))
    done
    wait
    [ "$w" -le "$MAX_WAVE" ] || MAX_WAVE="$w"
    for ((j = i; j < i + w; j++)); do
      IFS=$'\x1f' read -r _ts _qt conf _p _a epm <<<"${P_ROWS[$j]}"
      # round 3, S4: a missing record (the call's worker was killed before it wrote one) must reach the internal-error exit 3;
      # a bare "read < missing-file" is a redirection failure that set -e turns into rc 1 ("nothing to calibrate"), a lie
      cls=missing; dur=0; agree=0
      [ -r "$TMPD/res/$j" ] && { IFS=$'\t' read -r cls dur agree < "$TMPD/res/$j" || true; }
      case "$cls" in
        ok)
          n_labeled=$((n_labeled + 1)); consec_failed=0
          printf '%s\t%s\t%s\n' "$conf" "$agree" "${epm:-unknown|unknown}" >> "$TMPD/labeled.tsv" ;;
        cmd_failed) n_errors=$((n_errors + 1)); E_cmd_failed=$((E_cmd_failed + 1)); consec_failed=$((consec_failed + 1)) ;;
        timeout) n_errors=$((n_errors + 1)); E_timeout=$((E_timeout + 1)); WAVE_TIMEOUTS=$((WAVE_TIMEOUTS + 1)); consec_failed=0
                 dur="$TO" ;;   # censored: the real latency is >= the timeout
        unparseable) n_errors=$((n_errors + 1)); E_unparseable=$((E_unparseable + 1)); consec_failed=0 ;;
        invalid_label) n_errors=$((n_errors + 1)); E_invalid_label=$((E_invalid_label + 1)); consec_failed=0 ;;
        *) echo "jev-calibrate: internal error: missing or unreadable result record $j" >&2; exit 3 ;;
      esac
      # latency sample: every call that reached the model (a fast cmd_failed would pull the timeout down)
      [ "$cls" = cmd_failed ] || printf '%s\n' "$dur" >> "$TMPD/lat.txt"
    done
    i=$((i + w))
    if [ "$consec_failed" -ge "$FAIL_FAST" ]; then
      UNAVAIL=true; LABELLER_DOWN=1
      echo "jev-calibrate: labeller unavailable: $consec_failed consecutive failing calls (cmd_failed); stopping the run's labelling early" >&2
      break
    fi
    [ "${TO_SRC%%:*}" = adaptive ] && TO="$(next_timeout "$TO")"
  done
  n_not_attempted=$((total - i))
}

cut -f2 "$TMPD/all.tsv" | sort -u > "$TMPD/types.txt"
if [ -n "$ONLY_TYPE" ]; then
  grep -Fx -- "$ONLY_TYPE" "$TMPD/types.txt" > "$TMPD/types.f" || true
  mv "$TMPD/types.f" "$TMPD/types.txt"
fi
if [ ! -s "$TMPD/types.txt" ]; then
  echo "jev-calibrate: no calibratable decisions of type '${ONLY_TYPE:-*}'" >&2
  exit 1
fi

: > "$TMPD/frags.tsv"     # type <TAB> compact-json-entry
: > "$TMPD/report.tsv"
DEMOTED=""

while IFS= read -r type; do
  [ -n "$type" ] || continue
  # deterministic sample: sort by ts, every k-th to reach SAMPLE
  awk -F'\t' -v t="$type" '$2==t' "$TMPD/all.tsv" | sort -n -k1,1 > "$TMPD/type.tsv"
  n_total="$(wc -l < "$TMPD/type.tsv" | tr -d ' ')"
  k=$(( n_total / SAMPLE )); [ "$k" -lt 1 ] && k=1
  awk -v k="$k" '(NR - 1) % k == 0' "$TMPD/type.tsv" > "$TMPD/sample.tsv"

  : > "$TMPD/labeled.tsv"   # conf \t agree(0|1) \t endpoint|model
  label_type "$TMPD/sample.tsv"

  read -r agreement rec_threshold <<<"$(awk -F'\t' -v floor="$FLOOR" '
    { bin = int($1 * 10); if (bin > 9) bin = 9; if (bin < 0) bin = 0;
      n[bin]++; hits[bin] += $2; tot++; hitsum += $2 }
    END {
      if (tot == 0) { printf("0.0000 null\n"); exit }
      rec = "null"
      for (b = 0; b <= 9; b++)
        if (n[b] > 0 && hits[b] / n[b] >= floor + 0) { rec = sprintf("%.1f", b / 10); break }
      printf("%.4f %s\n", hitsum / tot, rec)
    }' "$TMPD/labeled.tsv")"
  agreement="${agreement:-0.0000}"; rec_threshold="${rec_threshold:-null}"

  promoted=false; reason=""
  ERR_CLASSES="$(jq -cn --argjson t "$E_timeout" --argjson c "$E_cmd_failed" --argjson u "$E_unparseable" --argjson i "$E_invalid_label" \
                  '{timeout:$t, cmd_failed:$c, unparseable:$u, invalid_label:$i}')"
  if [ "$n_labeled" -lt "$MIN_SAMPLE" ]; then
    reason="insufficient-sample ($n_labeled < $MIN_SAMPLE)"
    if [ "$n_errors" -gt 0 ] || [ "$n_not_attempted" -gt 0 ]; then
      reason="$reason; $n_errors label errors (timeout=$E_timeout cmd_failed=$E_cmd_failed unparseable=$E_unparseable invalid_label=$E_invalid_label; never counted as agreement or disagreement), $n_not_attempted not attempted"
      [ "$UNAVAIL" = true ] && reason="$reason; labeller unavailable"
      [ "$HOST_REFUSED" = true ] && reason="$reason; host over its ceiling, no call started ($HOST_REFUSAL)"
      [ "$BUDGET_HIT" = 1 ] && reason="$reason; run budget ${BUDGET_S}s exhausted"
    fi
  elif [ "$rec_threshold" = "null" ]; then
    reason="no-confidence-bin-meets-floor ($FLOOR)"
  else
    promoted=true
  fi
  mode="shadow"; [ "$promoted" = "true" ] && mode="enforce"

  was="$(prev_promoted "$type")"
  if [ "$was" = "true" ] && [ "$promoted" = "false" ]; then
    DEMOTED="$DEMOTED$type "
    echo "jev-calibrate: DEMOTED type '$type' — reverts to shadow ($reason)" >&2
  fi

  frag="$(jq -cn --argjson thr "$rec_threshold" --argjson n "$n_labeled" --argjson le "$n_errors" \
            --argjson agr "$agreement" --argjson floor "$FLOOR" --argjson promoted "$promoted" \
            --arg mode "$mode" --arg reason "$reason" --argjson lec "$ERR_CLASSES" --argjson na "$n_not_attempted" \
            --argjson ua "$UNAVAIL" \
            '{threshold:$thr, n:$n, label_errors:$le, label_error_classes:$lec, not_attempted:$na, labeller_unavailable:$ua,
              agreement:$agr, floor:$floor, promoted:$promoted, mode:$mode, reason:$reason}')"
  printf '%s\t%s\n' "$type" "$frag" >> "$TMPD/frags.tsv"
  # per (endpoint, model): the SAME labelled sample split by the endpoint|model that answered; each group earns enforce on
  # its own (n >= min sample AND a bin >= floor), so a model that agrees on one endpoint never promotes another
  cut -f3 "$TMPD/labeled.tsv" | sort -u | while IFS= read -r g; do
    [ -n "$g" ] || continue
    awk -F'\t' -v g="$g" -v floor="$FLOOR" -v min="$MIN_SAMPLE" '
      $3 == g { bin = int($1 * 10); if (bin > 9) bin = 9; if (bin < 0) bin = 0; n[bin]++; hits[bin] += $2; tot++; hs += $2 }
      END { rec = "null"; for (b = 0; b <= 9; b++) if (n[b] > 0 && hits[b] / n[b] >= floor + 0) { rec = sprintf("%.1f", b / 10); break }
            printf("%d %.4f %s\n", tot, (tot ? hs / tot : 0), rec) }' "$TMPD/labeled.tsv" > "$TMPD/g.txt"
    read -r gn gagr gthr < "$TMPD/g.txt"
    gmode=shadow; greason=""
    if [ "$gn" -lt "$MIN_SAMPLE" ]; then greason="insufficient-sample ($gn < $MIN_SAMPLE)"
    elif [ "$gthr" = "null" ]; then greason="no-confidence-bin-meets-floor ($FLOOR)"
    else gmode=enforce; fi
    jq -cn --arg g "$g" --arg t "$type" --argjson thr "$gthr" --argjson n "$gn" --argjson agr "$gagr" --arg mode "$gmode" --arg reason "$greason" \
      '{group:$g, type:$t, value:{threshold:$thr, n:$n, agreement:$agr, promoted:($mode=="enforce"), mode:$mode, reason:$reason}}' >> "$TMPD/epfrags.jsonl"
  done
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$type" "$n_labeled" "$agreement" "$rec_threshold" "$promoted" "$reason" >> "$TMPD/report.tsv"
done < "$TMPD/types.txt"

touch "$TMPD/epfrags.jsonl"
OUTPUT="$(jq -Rn --argjson now "$NOW" --argjson floor "$FLOOR" --argjson min "$MIN_SAMPLE" --argjson sample "$SAMPLE" \
  '{version:1, calibrated_at:$now, floor:$floor, min_sample:$min, sample_per_type:$sample,
    per_type: ([inputs | split("\t") | {key:.[0], value:(.[1] | fromjson)}] | from_entries)}' < "$TMPD/frags.tsv")"
OUTPUT="$(jq -c --slurpfile ep "$TMPD/epfrags.jsonl" --arg an "$ALIAS" --arg as "$ALIAS_SOURCE" \
  '. + {main_llm_alias:{name:$an, source:$as},
        per_endpoint:(reduce $ep[] as $f ({}; .[$f.group][$f.type] = $f.value))}' <<<"$OUTPUT")"

write_thresholds() { # atomic write (through a symlink); the previous file is kept as .<epoch>.json, newest 5 copies only
  local target="$1" dir c n=0
  dir="$(dirname "$(jev_real_target "$target")")"
  if [ -f "$target" ]; then
    cp -p -- "$(jev_real_target "$target")" "$dir/jev-thresholds.$NOW.json"
  fi
  printf '%s\n' "$OUTPUT" | jev_write_atomic "$target"
  # cap: keep the 5 newest timestamped copies (names sort by epoch); only files matching the pattern in THIS directory are removed
  for c in $(ls -1r -- "$dir"/jev-thresholds.[0-9]*.json 2>/dev/null); do
    n=$((n+1)); [ "$n" -le 5 ] || rm -f -- "$c"
  done
}

LAT_P50="$(p50_of "$TMPD/lat.txt" 2>/dev/null || true)"; LAT_P90="$(p90_of "$TMPD/lat.txt" 2>/dev/null || true)"
LABELLER_JSON="$(jq -cn --argjson prev "$LABELLER_JSON" --arg kind "$LABEL_KIND" --argjson to0 "$TO0" --argjson to "$TO" --arg src "$TO_SRC" \
    --arg p50 "${LAT_P50:-}" --arg p90 "${LAT_P90:-}" --argjson calls "$(grep -c . "$TMPD/lat.txt" || true)" --argjson par "$PAR" \
    --slurpfile pin "$TMPD/par_inputs.json" --argjson budget "$BUDGET_S" --argjson bh "$([ "$BUDGET_HIT" = 1 ] && echo true || echo false)" \
    --argjson tmin "$TO_MIN" --argjson tmax "$TO_MAX" --arg fac "$TO_FACTOR" --argjson ff "$FAIL_FAST" \
    --argjson hr "$HOST_REFUSED" --arg hwhy "$HOST_REFUSAL" --argjson down "$([ "$LABELLER_DOWN" = 1 ] && echo true || echo false)" --argjson mw "$MAX_WAVE" \
  '{kind:$kind, timeout_s:$to0, timeout_final_s:$to, timeout_source:$src, timeout_min_s:$tmin, timeout_max_s:$tmax,
    timeout_factor:($fac|tonumber), measured_calls:$calls,
    latency_p50_s:(if $p50 == "" then ($prev.latency_p50_s // null) else ($p50|tonumber) end),
    latency_p90_s:(if $p90 == "" then ($prev.latency_p90_s // null) else ($p90|tonumber) end),
    latency_censoring:"a timed-out call counts as latency = its timeout (lower bound); fast cmd_failed calls are excluded",
    parallelism:$par, parallelism_inputs:$pin[0], budget_s:$budget, budget_exhausted:$bh, fail_fast:$ff,
    max_wave:$mw, host_refused:$hr, host_refusal:$hwhy, labeller_unavailable_run:$down}')"

if [ "$DRY_RUN" = "0" ]; then
  mkdir -p "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
  write_thresholds "$JEV_CONFIG_DIR/jev-thresholds.json"
  write_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json"
  write_status calibrated "$TOTAL_ROWS" "$CAL_ROWS" "$SKIPPED" \
    "$(jq -c '.per_type | map_values({n, agreement, promoted, mode, reason, label_errors, label_error_classes, not_attempted})' <<<"$OUTPUT")" "$DEMOTED" "$SAMPLES_WM"
fi

echo "jev-calibrate report (calibrated_at=$NOW floor=$FLOOR min_sample=$MIN_SAMPLE sample=$SAMPLE)"
echo "  sampling: deterministic sorted-ts every-k-th; rows skipped as uncalibratable: $SKIPPED of $TOTAL_ROWS"
echo "  labeller: $LABEL_KIND label_timeout=${TO0}s ($TO_SRC) final=${TO}s parallelism=$PAR budget=${BUDGET_S}s$([ "$BUDGET_HIT" = 1 ] && echo ' EXHAUSTED') p90=${LAT_P90:-n/a}s$([ "$HOST_REFUSED" = true ] && echo " HOST-REFUSED($HOST_REFUSAL)")"
while IFS=$'\x1f' read -r t n agr thr prom reason; do
  line="  - $t: n=$n agreement=$agr recommended_threshold=$thr promoted=$prom"
  [ -n "$reason" ] && line="$line ($reason)"
  echo "$line"
done < <(tr '\t' '\037' < "$TMPD/report.tsv")
[ -n "$DEMOTED" ] && echo "  !!! DEMOTED (reverted to shadow): $DEMOTED"
[ "$DRY_RUN" = "1" ] && echo "  (dry-run: no files written)"
exit 0
