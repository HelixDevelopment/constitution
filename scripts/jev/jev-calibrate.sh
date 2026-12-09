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
#     "trigger_n": <int> }                    # JEV_CALIBRATE_TRIGGER_N (default 200)
#
# Exit codes: 0 report produced (promotion is data, not an exit code);
#             1 nothing to calibrate (no decisions / no calibratable rows);
#             2 usage error or a required tool is missing (cannot determine).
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
#   JEV_CALIBRATE_LABEL_TIMEOUT  fixed per-label timeout (s); unset = ADAPTIVE from the measured latency of the last run:
#        clamp(ceil(p90 x JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR (1.5)), _MIN (30), _MAX (600)); no history = _MAX; grows in-run
#        after a wave that timed out. The old fixed 120 s default sat below measured labelling latency (100-117 s).
#   JEV_CALIBRATE_PARALLEL (requested P) / _PARALLEL_MAX (default 4), JEV_CALIBRATE_LABEL_MEM_MB (600), _LABEL_THREADS (64):
#        P is capped by memory headroom (run stays under 60% of RAM, §12.6) and thread headroom (§12.12); never below 1.
#   JEV_CALIBRATE_FAIL_FAST (default 5) consecutive cmd_failed results stop a type (labeller unavailable)
#   JEV_CALIBRATE_RUN_BUDGET_S (default 3300; the units allow 3600) no call is started that could overrun the budget
#   Label errors are a CLOSED set {timeout, cmd_failed, unparseable, invalid_label}, reported per type and NEVER counted as
#   agreement or as disagreement; rows the budget or fail-fast left unlabelled are not_attempted, not errors.
#   JEV_CALIBRATE_FLOOR (default 0.90), JEV_CALIBRATE_MIN_SAMPLE (default 30)
#   JEV_CALIBRATE_INTERVAL_S (default 86400), JEV_CALIBRATE_TRIGGER_N (default 200) — recorded in the status file
#   JEV_NOW_EPOCH (deterministic-clock seam, honoured ONLY with JEV_TEST=1)

set -euo pipefail

# shellcheck source=lib_decide.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_decide.sh"
JEV_STATE_DIR="$(jev_state_dir)"; JEV_CONFIG_DIR="$(jev_config_dir)"; JEV_EVIDENCE_DIR="$(jev_evidence_dir)"   # the ONE shared resolver (r5 I5-2, r6 I6-2)
NOW="$(date +%s)"; [ "${JEV_TEST:-}" != "1" ] || NOW="${JEV_NOW_EPOCH:-$NOW}"   # clock seam is test-only (r6 n6-1)
FLOOR="${JEV_CALIBRATE_FLOOR:-0.90}"
MIN_SAMPLE="${JEV_CALIBRATE_MIN_SAMPLE:-30}"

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
case "$SAMPLE" in ''|*[!0-9]*) echo "jev-calibrate: --sample must be a positive integer" >&2; exit 2 ;; esac
[ "$SAMPLE" -ge 1 ] || { echo "jev-calibrate: --sample must be >= 1" >&2; exit 2; }
case "$MIN_SAMPLE" in ''|*[!0-9]*) echo "jev-calibrate: JEV_CALIBRATE_MIN_SAMPLE must be an integer" >&2; exit 2 ;; esac
case "$FLOOR" in ''|*[!0-9.]*) echo "jev-calibrate: JEV_CALIBRATE_FLOOR must be a number" >&2; exit 2 ;; esac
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

DECISIONS="$JEV_STATE_DIR/decisions.jsonl"
SAMPLES="$JEV_STATE_DIR/calibration-samples.jsonl"
STATUS="$JEV_STATE_DIR/jev-calibration-status.json"
# §11.4.285: the identity of what this calibration was EARNED against (constitution revision + decision-model id).
# Recorded in the status file so jev-calibrate-schedule.sh --run stale can force a recalibration when either moves.
INPUTS_FP="$(jev_inputs_fingerprint)"
INTERVAL_S="${JEV_CALIBRATE_INTERVAL_S:-86400}"; TRIGGER_N="${JEV_CALIBRATE_TRIGGER_N:-200}"
case "$INTERVAL_S$TRIGGER_N" in ''|*[!0-9]*) echo "jev-calibrate: JEV_CALIBRATE_INTERVAL_S / JEV_CALIBRATE_TRIGGER_N must be integers" >&2; exit 2 ;; esac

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

TMPD="$(mktemp -d)"
trap 'rm -rf "${TMPD:?}"' EXIT
mkdir -p "$TMPD/cwd" "$TMPD/res"

# ---- labeller tuning (2026-12-09 root-cause fix; every value is consumer DATA, never a hidden literal) -------------------
# Label timeout: ADAPTIVE from measured latency unless the operator fixes it (JEV_CALIBRATE_LABEL_TIMEOUT, recorded as
# source env). Adaptive start = clamp(ceil(prev p90 x FACTOR), MIN, MAX) where prev p90 is the labeller.latency_p90_s the
# last run MEASURED (status file); no history -> MAX, so the first measurement is never censored. In-run: after every wave
# the timeout is re-derived from this run's latencies (a timed-out call counts as latency >= its timeout: censored, never
# dropped) and, after a wave with a timeout, grown to at least 2 x the old value (bounded by MAX).
TO_MIN="${JEV_CALIBRATE_LABEL_TIMEOUT_MIN:-30}"; TO_MAX="${JEV_CALIBRATE_LABEL_TIMEOUT_MAX:-600}"
TO_FACTOR="${JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR:-1.5}"
FAIL_FAST="${JEV_CALIBRATE_FAIL_FAST:-5}"              # consecutive cmd_failed results that mark the labeller unavailable
BUDGET_S="${JEV_CALIBRATE_RUN_BUDGET_S:-3300}"         # whole-run labelling budget; the units allow TimeoutStartSec=3600
case "$TO_MIN$TO_MAX$FAIL_FAST$BUDGET_S" in ''|*[!0-9]*) echo "jev-calibrate: JEV_CALIBRATE_LABEL_TIMEOUT_MIN/_MAX, JEV_CALIBRATE_FAIL_FAST and JEV_CALIBRATE_RUN_BUDGET_S must be integers" >&2; exit 2 ;; esac
case "$TO_FACTOR" in ''|*[!0-9.]*) echo "jev-calibrate: JEV_CALIBRATE_LABEL_TIMEOUT_FACTOR must be a number" >&2; exit 2 ;; esac
[ "$TO_MIN" -ge 1 ] && [ "$TO_MAX" -ge "$TO_MIN" ] && [ "$FAIL_FAST" -ge 1 ] || { echo "jev-calibrate: need 1 <= TIMEOUT_MIN <= TIMEOUT_MAX and FAIL_FAST >= 1" >&2; exit 2; }
clamp_to() { local v="$1"; [ "$v" -lt "$TO_MIN" ] && v="$TO_MIN"; [ "$v" -gt "$TO_MAX" ] && v="$TO_MAX"; printf '%s' "$v"; }
timeout_from_p90() { clamp_to "$(awk -v a="$1" -v f="$TO_FACTOR" 'BEGIN{v=a*f; c=int(v); if (c<v) c++; print c}')"; }
p90_of() { sort -g "$1" | awk '{a[NR]=$1} END{if(NR==0){exit} i=int(0.9*NR); if(i<0.9*NR) i++; if(i<1) i=1; printf("%.3f\n", a[i])}'; }
p50_of() { sort -g "$1" | awk '{a[NR]=$1} END{if(NR==0){exit} i=int(0.5*NR); if(i<0.5*NR) i++; if(i<1) i=1; printf("%.3f\n", a[i])}'; }
next_timeout() { # next_timeout <current> — re-derive from this run's latencies; after a timeout, at least double (bounded)
  local cur="$1" v p
  p="$(p90_of "$TMPD/lat.txt" 2>/dev/null || true)"
  if [ -n "$p" ]; then v="$(timeout_from_p90 "$p")"; else v="$cur"; fi
  if [ "${WAVE_TIMEOUTS:-0}" -gt 0 ]; then local g; g="$(clamp_to $((cur * 2)))"; [ "$v" -lt "$g" ] && v="$g"; fi
  printf '%s' "$v"
}
prev_p90="$(jq -r '.labeller.latency_p90_s // empty' "$STATUS" 2>/dev/null || true)"
case "$prev_p90" in ''|*[!0-9.]*) prev_p90="" ;; esac
if [ -n "${JEV_CALIBRATE_LABEL_TIMEOUT:-}" ]; then
  case "$JEV_CALIBRATE_LABEL_TIMEOUT" in ''|*[!0-9]*|0) echo "jev-calibrate: JEV_CALIBRATE_LABEL_TIMEOUT must be a positive integer (seconds)" >&2; exit 2 ;; esac
  TO="$JEV_CALIBRATE_LABEL_TIMEOUT"; TO_SRC="env:JEV_CALIBRATE_LABEL_TIMEOUT"
elif [ -n "$prev_p90" ]; then
  TO="$(timeout_from_p90 "$prev_p90")"; TO_SRC="adaptive:prev-p90=${prev_p90}s x${TO_FACTOR}"
else
  TO="$TO_MAX"; TO_SRC="adaptive:no-history(max)"
fi
TO0="$TO"

# Bounded parallelism (§12.6 memory ceiling, §12.12 thread headroom). P = min(requested-or-max, memory bound, thread bound),
# never below 1 (one call at a time is the pre-existing behaviour). Memory bound: (MemAvailable - 40% MemTotal) / per-call
# MB, i.e. the run never takes the host past 60% of RAM; per-call MB is DATA (default 600, UNCONFIRMED per call: the only
# measurement is a 540 MB whole-run peak). Thread bound: half of the RLIMIT_NPROC headroom / per-call threads (default 64,
# UNCONFIRMED). An unreadable input bounds P to 1 (conservative-safe, §11.4.201(4)).
calib_parallelism() {
  local pmax="${JEV_CALIBRATE_PARALLEL_MAX:-4}" req="${JEV_CALIBRATE_PARALLEL:-}" p mf mt ma p_mem=1 lim used p_thr per_mb per_thr
  case "$pmax" in ''|*[!0-9]*|0) echo "jev-calibrate: JEV_CALIBRATE_PARALLEL_MAX must be a positive integer" >&2; return 2 ;; esac
  case "$req" in '') p="$pmax" ;; *[!0-9]*|0) echo "jev-calibrate: JEV_CALIBRATE_PARALLEL must be a positive integer" >&2; return 2 ;; *) p="$req" ;; esac
  per_mb="${JEV_CALIBRATE_LABEL_MEM_MB:-600}"; per_thr="${JEV_CALIBRATE_LABEL_THREADS:-64}"
  case "$per_mb$per_thr" in ''|*[!0-9]*) per_mb=600; per_thr=64 ;; esac
  mf="${JEV_MEMINFO_FILE:-/proc/meminfo}"
  mt="$(awk '/^MemTotal:/{print $2}' "$mf" 2>/dev/null || true)"; ma="$(awk '/^MemAvailable:/{print $2}' "$mf" 2>/dev/null || true)"
  case "$mt$ma" in ''|*[!0-9]*) p_mem=1 ;; *) p_mem=$(( (ma - mt * 40 / 100) / (per_mb * 1024) )) ;; esac
  [ "$p_mem" -ge 1 ] || p_mem=1
  [ "$p_mem" -lt "$p" ] && p="$p_mem"
  lim="${JEV_NPROC_LIMIT:-$(ulimit -u 2>/dev/null || echo 0)}"
  used="${JEV_NPROC_USED:-$(ps -L -u "$(id -u)" --no-headers 2>/dev/null | wc -l)}"
  p_thr="$p"
  if [ "$lim" != unlimited ]; then
    case "$lim$used" in ''|*[!0-9]*) p_thr=1 ;; *) p_thr=$(( (lim - used) / 2 / per_thr )) ;; esac
    [ "$p_thr" -ge 1 ] || p_thr=1
    [ "$p_thr" -lt "$p" ] && p="$p_thr"
  fi
  jq -cn --arg req "${req:-}" --argjson pmax "$pmax" --arg mt "${mt:-}" --arg ma "${ma:-}" --argjson pmem "$p_mem" \
        --arg lim "$lim" --arg used "$used" --argjson pthr "$p_thr" --argjson mb "$per_mb" --argjson th "$per_thr" \
    '{requested:$req, max:$pmax, mem_total_kb:$mt, mem_available_kb:$ma, per_call_mb:$mb, p_mem:$pmem,
      nproc_limit:$lim, nproc_used:$used, per_call_threads:$th, p_threads:$pthr}' > "$TMPD/par_inputs.json"
  printf '%s' "$p"
}
PAR="$(calib_parallelism)" || exit 2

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
  export JEV_LABEL_PREFIX='Reply with ONLY a JSON object {"label": "<criteria key>"} choosing the correct criteria key for this decision: '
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
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); d=\"\$4/.claude-\$2\"; [ -d \"\$d\" ] && export CLAUDE_CONFIG_DIR=\"\$d\"; cma_run -p \"\$JEV_LABEL_PREFIX\$p\" --model \"\$3\" </dev/null' _ $ALIAS_FILE $ALIAS $CAL_MODEL $(jev_home)" ;;
    *)  # provider alias (its model is the provider record's; §11.4.301 cost-tier default-deny governs it)
      LABEL_KIND="provider:$ALIAS"
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); cma_run_provider \"\$2\" -p \"\$JEV_LABEL_PREFIX\$p\" </dev/null' _ $ALIAS_FILE $ALIAS" ;;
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

# label_one <idx> <timeout> <prompt-json> — one labelling call; writes "$TMPD/res/<idx>": class \t label \t seconds \t rc.
# Closed error-class set (never counted as agreement OR disagreement): timeout | cmd_failed | unparseable | invalid_label.
#   timeout       the call hit its timeout (rc 124, or 137 after the -k grace kill)
#   cmd_failed    non-zero exit and no parseable label (quota, auth, missing tool: the labeller could not answer)
#   unparseable   the call returned but no {"label": ...} object could be read
#   invalid_label a label that is not one of THIS question's criteria keys (it can never be compared with the Jev answer)
# stderr goes to a 0600 scratch file that is deleted with TMPD; only its class reaches the records (no value is logged, §11.4.10).
label_one() {
  local idx="$1" to="$2" prompt="$3" out rc=0 t0 t1 label class
  t0="$(date +%s%N)"
  # LABEL_CMD is a command template the OPERATOR supplied (env/arg), never decision data.
  out="$(cd "$LABEL_CWD" && printf '%s' "$prompt" | timeout -k 5 "$to" bash -c "$LABEL_CMD" 2>"$TMPD/res/$idx.err")" || rc=$?
  t1="$(date +%s%N)"
  # the reply may carry banner lines (decision-layer notice): take the last {...} object; plain JSON output is the same object
  label="$(printf '%s' "$out" | grep -o '{[^{}]*}' | tail -1 | jq -r '.label // empty' 2>/dev/null || true)"
  if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then class=timeout
  elif [ -z "$label" ] && [ "$rc" -ne 0 ]; then class=cmd_failed
  elif [ -z "$label" ]; then class=unparseable
  # valid = a criteria key; for a true/false (risky-shape) question gate rows answer yes/no, so those two are valid too
  # (rejecting them would be a false-positive refusal, §11.4.201(1), and would starve calibration exactly as before).
  elif ! printf '%s' "$prompt" | jq -e --arg l "$label" '(.criteria | type) == "object" and ((.criteria | has($l))
         or (((.criteria | keys) == ["false","true"]) and ($l == "yes" or $l == "no")))' >/dev/null 2>&1; then
    class=invalid_label
  else class=ok; fi
  printf '%s\t%s\t%s\t%s\n' "$class" "$label" "$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf("%.3f", (b-a)/1e9)}')" "$rc" > "$TMPD/res/$idx"
}

RUN_START="$(date +%s)"; BUDGET_HIT=0; : > "$TMPD/lat.txt"
# label_type <sample.tsv> — label in waves of $PAR, in sample order; sets n_labeled n_errors n_not_attempted UNAVAIL and the
# per-class counters; appends to labeled.tsv. Results are folded in INDEX order, so P changes wall time, never the outcome.
label_type() {
  local f="$1" total i j w idx cls lab dur _rc consec_failed=0
  local -a P_ROWS
  mapfile -t P_ROWS < <(tr '\t' '\037' < "$f")
  total="${#P_ROWS[@]}"
  n_labeled=0; n_errors=0; n_not_attempted=0; UNAVAIL=false
  E_timeout=0; E_cmd_failed=0; E_unparseable=0; E_invalid_label=0
  i=0
  while [ "$i" -lt "$total" ]; do
    [ $(( $(date +%s) - RUN_START + TO )) -gt "$BUDGET_S" ] && BUDGET_HIT=1
    [ "$BUDGET_HIT" = 1 ] && break
    w=0; WAVE_TIMEOUTS=0
    while [ "$w" -lt "$PAR" ] && [ $((i + w)) -lt "$total" ]; do
      idx=$((i + w)); IFS=$'\x1f' read -r _ts _qt _c prompt _a _e <<<"${P_ROWS[$idx]}"
      label_one "$idx" "$TO" "$prompt" &
      w=$((w + 1))
    done
    wait
    for ((j = i; j < i + w; j++)); do
      IFS=$'\x1f' read -r _ts _qt conf _p answer epm <<<"${P_ROWS[$j]}"
      IFS=$'\t' read -r cls lab dur _rc < "$TMPD/res/$j"
      case "$cls" in
        ok)
          n_labeled=$((n_labeled + 1)); consec_failed=0
          agree=0; [ "$lab" = "$answer" ] && agree=1
          printf '%s\t%s\t%s\n' "$conf" "$agree" "${epm:-unknown|unknown}" >> "$TMPD/labeled.tsv" ;;
        cmd_failed) n_errors=$((n_errors + 1)); E_cmd_failed=$((E_cmd_failed + 1)); consec_failed=$((consec_failed + 1)) ;;
        timeout) n_errors=$((n_errors + 1)); E_timeout=$((E_timeout + 1)); WAVE_TIMEOUTS=$((WAVE_TIMEOUTS + 1)); consec_failed=0
                 dur="$TO" ;;   # censored: the real latency is >= the timeout
        unparseable) n_errors=$((n_errors + 1)); E_unparseable=$((E_unparseable + 1)); consec_failed=0 ;;
        *) n_errors=$((n_errors + 1)); E_invalid_label=$((E_invalid_label + 1)); consec_failed=0 ;;
      esac
      # latency sample: every call that reached the model (a fast cmd_failed would pull the timeout down)
      [ "$cls" = cmd_failed ] || printf '%s\n' "$dur" >> "$TMPD/lat.txt"
    done
    i=$((i + w))
    if [ "$consec_failed" -ge "$FAIL_FAST" ]; then
      UNAVAIL=true
      echo "jev-calibrate: labeller unavailable: $consec_failed consecutive failing calls (cmd_failed); stopping this type early" >&2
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
  '{kind:$kind, timeout_s:$to0, timeout_final_s:$to, timeout_source:$src, timeout_min_s:$tmin, timeout_max_s:$tmax,
    timeout_factor:($fac|tonumber), measured_calls:$calls,
    latency_p50_s:(if $p50 == "" then ($prev.latency_p50_s // null) else ($p50|tonumber) end),
    latency_p90_s:(if $p90 == "" then ($prev.latency_p90_s // null) else ($p90|tonumber) end),
    latency_censoring:"a timed-out call counts as latency = its timeout (lower bound); fast cmd_failed calls are excluded",
    parallelism:$par, parallelism_inputs:$pin[0], budget_s:$budget, budget_exhausted:$bh, fail_fast:$ff}')"

if [ "$DRY_RUN" = "0" ]; then
  mkdir -p "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
  write_thresholds "$JEV_CONFIG_DIR/jev-thresholds.json"
  write_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json"
  write_status calibrated "$TOTAL_ROWS" "$CAL_ROWS" "$SKIPPED" \
    "$(jq -c '.per_type | map_values({n, agreement, promoted, mode, reason, label_errors, label_error_classes, not_attempted})' <<<"$OUTPUT")" "$DEMOTED" "$SAMPLES_WM"
fi

echo "jev-calibrate report (calibrated_at=$NOW floor=$FLOOR min_sample=$MIN_SAMPLE sample=$SAMPLE)"
echo "  sampling: deterministic sorted-ts every-k-th; rows skipped as uncalibratable: $SKIPPED of $TOTAL_ROWS"
echo "  labeller: $LABEL_KIND label_timeout=${TO0}s ($TO_SRC) final=${TO}s parallelism=$PAR budget=${BUDGET_S}s$([ "$BUDGET_HIT" = 1 ] && echo ' EXHAUSTED') p90=${LAT_P90:-n/a}s"
while IFS=$'\x1f' read -r t n agr thr prom reason; do
  line="  - $t: n=$n agreement=$agr recommended_threshold=$thr promoted=$prom"
  [ -n "$reason" ] && line="$line ($reason)"
  echo "$line"
done < <(tr '\t' '\037' < "$TMPD/report.tsv")
[ -n "$DEMOTED" ] && echo "  !!! DEMOTED (reverted to shadow): $DEMOTED"
[ "$DRY_RUN" = "1" ] && echo "  (dry-run: no files written)"
exit 0
