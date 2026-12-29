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
#     "result": "calibrated" | "nothing-calibratable" | "no-decisions" | "labeler-failed",
#     "floor": <num>, "min_sample": <int>,
#     "rows": {"total": <int>, "calibratable": <int>, "skipped_uncalibratable": <int>},
#     "per_type": { "<type>": {"n": <labeled>, "agreement": <num>, "promoted": <bool>, "mode": "shadow"|"enforce", "reason": "<str>"} },
#     "demoted": ["<type>", ...],             # previously promoted, now reverted to shadow (also printed loudly on stderr)
#     "samples_watermark_ts": <epoch>,        # max ts of calibratable calibration-samples rows seen; the sample-size trigger counts rows newer than this
#     "next_due_ts": <epoch>,                 # last_run_ts + JEV_CALIBRATE_INTERVAL_S (default 86400); advisory, the timers decide
#     "trigger_n": <int> }                    # JEV_CALIBRATE_TRIGGER_N (default 200)
#   labeler-failed (every label call of the run failed: zero labeled, at least one error) additionally carries
#     "labeler": {"cause": "authentication"|"unavailable", "errors": <int>, "alias": "<name>"}
#   (a cause CLASS only; labeler output is never stored), every per_type reason reads "labeler-failed (<cause>)", and
#   samples_watermark_ts is NOT advanced, so the same samples are labeled again once the labeler works. A PARTIAL failure
#   (at least one label succeeded) is unchanged: result calibrated, reason insufficient-sample, exit 0.
#
# Exit codes: 0 report produced (promotion is data, not an exit code);
#             1 nothing to calibrate (no decisions / no calibratable rows);
#             3 labeler-failed: every label call failed (thresholds earned against unchanged inputs are kept untouched; with changed inputs a promoted entry is demoted as before; the report names the cause);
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
#   JEV_CALIBRATE_MODEL (native alias labeler tier, default sonnet), JEV_CALIBRATE_LABEL_TIMEOUT (default 120 s per label)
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
# The inputs the CURRENT thresholds were earned against. Carried forward by runs that do not touch the thresholds (no labels,
# no rows), so a run that merely records a new fingerprint cannot make old thresholds look current (PR 168 round 2, N1c).
THR_FP="$(jq -r '.thresholds_inputs_fingerprint // .inputs_fingerprint // ""' "$STATUS" 2>/dev/null || true)"
# thresholds on disk whose inputs nobody recorded (status lost, unreadable or older) are of UNKNOWN origin, never "current" (round 3, R1)
if [ -z "$THR_FP" ] && { [ -f "$JEV_CONFIG_DIR/jev-thresholds.json" ] || [ -f "$JEV_EVIDENCE_DIR/jev-thresholds.json" ]; }; then THR_FP=unknown; fi
INTERVAL_S="${JEV_CALIBRATE_INTERVAL_S:-86400}"; TRIGGER_N="${JEV_CALIBRATE_TRIGGER_N:-200}"
case "$INTERVAL_S$TRIGGER_N" in ''|*[!0-9]*) echo "jev-calibrate: JEV_CALIBRATE_INTERVAL_S / JEV_CALIBRATE_TRIGGER_N must be integers" >&2; exit 2 ;; esac

# write_status <result> <total> <cal> <skipped> <per_type-json> <demoted-text> <watermark> [labeler-json] — atomic, 0600, never on --dry-run
write_status() {
  [ "$DRY_RUN" = "0" ] || return 0
  mkdir -p "$JEV_STATE_DIR"
  jq -cn --argjson now "$NOW" --arg result "$1" --argjson floor "$FLOOR" --argjson min "$MIN_SAMPLE" \
        --argjson total "$2" --argjson cal "$3" --argjson skip "$4" --argjson pt "$5" --arg dem "$6" \
        --argjson wm "$7" --argjson interval "$INTERVAL_S" --argjson trig "$TRIGGER_N" \
        --arg fp "${INPUTS_FP:-unknown}" --arg tfp "${THR_FP:-}" --argjson lf "${8:-null}" \
    '{version:1, last_run_ts:$now, result:$result, floor:$floor, min_sample:$min,
      rows:{total:$total, calibratable:$cal, skipped_uncalibratable:$skip}, per_type:$pt,
      demoted:($dem | split(" ") | map(select(length>0))), samples_watermark_ts:$wm,
      next_due_ts:($now+$interval), trigger_n:$trig, inputs_fingerprint:$fp}
     + (if $tfp == "" or $tfp == $fp then {} else {thresholds_inputs_fingerprint:$tfp} end)
     + (if $lf == null then {} else {labeler:$lf} end)' | jev_write_atomic "$STATUS"
  chmod 600 "$STATUS" 2>/dev/null || true
}
prev_wm() { jq -r '.samples_watermark_ts // 0' "$STATUS" 2>/dev/null || echo 0; }

if [ ! -s "$DECISIONS" ] && [ ! -s "$SAMPLES" ]; then
  echo "jev-calibrate: no decisions at $DECISIONS and no samples at $SAMPLES — nothing to calibrate" >&2
  write_status no-decisions 0 0 0 '{}' "" "$(prev_wm)"
  exit 1
fi

if [ -n "${JEV_CALIBRATE_ALIAS_CMD:-}" ]; then
  LABEL_CMD="$JEV_CALIBRATE_ALIAS_CMD"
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
  case "$ALIAS" in
    claude|claude[0-9]*)
      # NATIVE main-LLM alias (aliases.sh defines `claudeN` as CLAUDE_CONFIG_DIR=~/.claude-claudeN cma_run): lightest capable
      # tier, Sonnet (JEV_CALIBRATE_MODEL), headless, no stdin (a labeling call uses no tools, so the gate hook never fires).
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); d=\"\$HOME/.claude-\$2\"; [ -d \"\$d\" ] && export CLAUDE_CONFIG_DIR=\"\$d\"; cma_run -p \"\$JEV_LABEL_PREFIX\$p\" --model \"\$3\" </dev/null' _ $ALIAS_FILE $ALIAS ${JEV_CALIBRATE_MODEL:-sonnet}" ;;
    *)  # provider alias
      LABEL_CMD="bash -c 'source \"\$1\" >/dev/null 2>&1; p=\$(cat); cma_run_provider \"\$2\" -p \"\$JEV_LABEL_PREFIX\$p\" </dev/null' _ $ALIAS_FILE $ALIAS" ;;
  esac
fi

TMPD="$(mktemp -d)"
trap 'rm -rf "${TMPD:?}"' EXIT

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
DEMOTED=""; : > "$TMPD/demote.msgs"
LAB_OK=0; LAB_ERR=0; ERR_AUTH=0   # run-wide label tallies: all-failed (LAB_OK 0, LAB_ERR > 0) is the labeler-failed outcome

while IFS= read -r type; do
  [ -n "$type" ] || continue
  # deterministic sample: sort by ts, every k-th to reach SAMPLE
  awk -F'\t' -v t="$type" '$2==t' "$TMPD/all.tsv" | sort -n -k1,1 > "$TMPD/type.tsv"
  n_total="$(wc -l < "$TMPD/type.tsv" | tr -d ' ')"
  k=$(( n_total / SAMPLE )); [ "$k" -lt 1 ] && k=1
  awk -v k="$k" '(NR - 1) % k == 0' "$TMPD/type.tsv" > "$TMPD/sample.tsv"

  : > "$TMPD/labeled.tsv"   # conf \t agree(0|1) \t endpoint|model
  n_labeled=0; n_errors=0
  while IFS=$'\x1f' read -r _ts _qt conf prompt answer epm; do
    # LABEL_CMD is a command template: intentional word splitting via eval of a
    # string the OPERATOR supplied (env/arg), never of decision data.
    out="$(printf '%s' "$prompt" | timeout "${JEV_CALIBRATE_LABEL_TIMEOUT:-120}" bash -c "$LABEL_CMD" 2>"$TMPD/label.err" || true)"
    # the reply may carry banner lines (decision-layer notice): take the last {...} object; plain JSON output is the same object
    label="$(printf '%s' "$out" | grep -o '{[^{}]*}' | tail -1 | jq -r '.label // empty' 2>/dev/null || true)"
    if [ -z "$label" ]; then
      n_errors=$((n_errors + 1))   # parse failure: counted, never guessed
      # cause class only (never the text), from the labeler's own error text: bounded head and tail of its stdout and stderr,
      # read from a FILE (a closed pipe must not turn a match into a miss). Narrow phrases only: prose that merely mentions a
      # credential file, a request time limit or "in region" is NOT an authentication failure.
      { printf '%s\n' "$out"; cat "$TMPD/label.err" 2>/dev/null; } > "$TMPD/label.all"
      { head -c 2000 "$TMPD/label.all"; printf '\n'; tail -c 2000 "$TMPD/label.all"; } > "$TMPD/label.ht"
      if grep -qiE 'failed to authenticate|authentication (failed|error|required)|not logged in|auth login|login (has )?(expired|reached its time limit)|authentication_error|oauth token (has )?(been )?(revoked|expired)|token (has )?(been )?revoked|(please )?log ?in again|unauthori[sz]ed|invalid (x-)?api[ -]?key|(http|status)[ :=]*40[13]\b|\b40[13] (unauthorized|forbidden)|credentials? (are |is )?(expired|invalid|rejected)' "$TMPD/label.ht"; then ERR_AUTH=$((ERR_AUTH + 1)); fi
      continue
    fi
    n_labeled=$((n_labeled + 1))
    agree=0; [ "$label" = "$answer" ] && agree=1
    printf '%s\t%s\t%s\n' "$conf" "$agree" "${epm:-unknown|unknown}" >> "$TMPD/labeled.tsv"
  done < <(tr '\t' '\037' < "$TMPD/sample.tsv")

  LAB_OK=$((LAB_OK + n_labeled)); LAB_ERR=$((LAB_ERR + n_errors))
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
  if [ "$n_labeled" -lt "$MIN_SAMPLE" ]; then
    reason="insufficient-sample ($n_labeled < $MIN_SAMPLE)"
  elif [ "$rec_threshold" = "null" ]; then
    reason="no-confidence-bin-meets-floor ($FLOOR)"
  else
    promoted=true
  fi
  mode="shadow"; [ "$promoted" = "true" ] && mode="enforce"

  was="$(prev_promoted "$type")"
  if [ "$was" = "true" ] && [ "$promoted" = "false" ]; then
    DEMOTED="$DEMOTED$type "
    printf "jev-calibrate: DEMOTED type '%s' — reverts to shadow (%s)\n" "$type" "$reason" >> "$TMPD/demote.msgs"   # printed after the labeler-failed decision
  fi

  frag="$(jq -cn --argjson thr "$rec_threshold" --argjson n "$n_labeled" --argjson le "$n_errors" \
            --argjson agr "$agreement" --argjson floor "$FLOOR" --argjson promoted "$promoted" \
            --arg mode "$mode" --arg reason "$reason" \
            '{threshold:$thr, n:$n, label_errors:$le, agreement:$agr, floor:$floor, promoted:$promoted, mode:$mode, reason:$reason}')"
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


# labeler-failed: EVERY label call of the run failed. Promotion logic is untouched; a run with zero labels is no evidence about
# agreement, so (a) the cause is a CLASS only, never labeler output, (b) the sample watermark AND the recorded inputs
# fingerprint stay as they were (the samples and the stale trigger are not used up), (c) thresholds already earned are kept
# while the inputs they were earned against are unchanged (nothing is written, nothing is demoted), and (d) when the inputs
# changed (constitution revision or decision model, §11.4.285) a stale enforce threshold must not keep running, so the existing
# demotion applies - but only when something is promoted, so a repeated failed run rewrites nothing.
# any_promoted: a type OR an endpoint group is promoted in a thresholds file on disk, or a file is unreadable/mis-shaped (then the
# normal write path replaces it, as before). retainable: the file is absent or has an object per_type.
any_promoted() {
  local f; for f in "$JEV_CONFIG_DIR/jev-thresholds.json" "$JEV_EVIDENCE_DIR/jev-thresholds.json"; do
    [ -f "$f" ] || continue
    jq -e '((.per_type | type) == "object") and ([.per_type, (.per_endpoint // {} | .[])] | [.[] | .[]? | .promoted == true] | any | not)' "$f" >/dev/null 2>&1 || return 0
  done; return 1; }
retainable() { local f="$JEV_CONFIG_DIR/jev-thresholds.json"; [ -f "$f" ] || f="$JEV_EVIDENCE_DIR/jev-thresholds.json"; [ ! -f "$f" ] || jq -e '(.per_type | type == "object") and ([.per_type[] | type == "object"] | all)' "$f" >/dev/null 2>&1; }
LABELER_JSON="null"; SKIP_THRESHOLDS_WRITE=0; RETAINED=""
if [ "$LAB_OK" -eq 0 ] && [ "$LAB_ERR" -gt 0 ]; then
  if [ $((ERR_AUTH * 2)) -ge "$LAB_ERR" ]; then LF_CAUSE=authentication; else LF_CAUSE=unavailable; fi
  LF_REASON="labeler-failed ($LF_CAUSE)"
  PREV_FP="$(jq -r '.inputs_fingerprint // ""' "$STATUS" 2>/dev/null || true)"
  if [ -n "$THR_FP" ] && [ "$THR_FP" != "unknown" ] && [ "$THR_FP" = "${INPUTS_FP:-}" ] && retainable; then
    : > "$TMPD/demote.msgs"; DEMOTED=""; SKIP_THRESHOLDS_WRITE=1
    RETAINED="$JEV_CONFIG_DIR/jev-thresholds.json"; [ -f "$RETAINED" ] || RETAINED="$JEV_EVIDENCE_DIR/jev-thresholds.json"
    [ -f "$RETAINED" ] || RETAINED=""
  elif ! any_promoted; then
    SKIP_THRESHOLDS_WRITE=1   # nothing promoted anywhere on disk: nothing to demote, nothing to rewrite
  fi
  jq -Rr --arg r "$LF_REASON" 'split("\t") as $a | $a[0] + "\t" + ($a[1] | fromjson | .reason = $r | tojson)' "$TMPD/frags.tsv" > "$TMPD/frags.f"
  awk -F'\t' -v OFS='\t' -v r="$LF_REASON" '{ $6 = r } 1' "$TMPD/report.tsv" > "$TMPD/report.f"
  mv "$TMPD/frags.f" "$TMPD/frags.tsv"; mv "$TMPD/report.f" "$TMPD/report.tsv"
  LABELER_JSON="$(jq -cn --arg c "$LF_CAUSE" --argjson e "$LAB_ERR" --arg a "$ALIAS" '{cause:$c, errors:$e, alias:$a}')"
  SAMPLES_WM="$(prev_wm)"; INPUTS_FP="$PREV_FP"
  echo "jev-calibrate: labeler-failed ($LF_CAUSE): all $LAB_ERR label call(s) failed; nothing labeled, sample watermark and inputs fingerprint NOT advanced (alias $ALIAS, source $ALIAS_SOURCE)" >&2
  [ -z "$RETAINED" ] || echo "jev-calibrate: thresholds earned against the same inputs are kept unchanged ($RETAINED)" >&2
fi
cat "$TMPD/demote.msgs" >&2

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

if [ "$DRY_RUN" = "0" ]; then
  mkdir -p "$JEV_CONFIG_DIR" "$JEV_EVIDENCE_DIR"
  if [ "$SKIP_THRESHOLDS_WRITE" = "0" ]; then
    write_thresholds "$JEV_CONFIG_DIR/jev-thresholds.json"
    write_thresholds "$JEV_EVIDENCE_DIR/jev-thresholds.json"
  fi
  _res=calibrated; [ "$LABELER_JSON" = "null" ] || _res=labeler-failed
  [ "$_res" != "calibrated" ] || THR_FP="$INPUTS_FP"   # fresh thresholds were just written against these inputs
  _pt="$(jq -c '.per_type | map_values({n, agreement, promoted, mode, reason})' <<<"$OUTPUT")"
  if [ -n "$RETAINED" ]; then   # retained thresholds: the status reports what is really in force
    _pt="$(jq -c --slurpfile r "$RETAINED" 'with_entries(.value += (($r[0].per_type[.key] // {}) | {n, agreement, promoted, mode} | with_entries(select(.value != null))))' <<<"$_pt")"
  fi
  write_status "$_res" "$TOTAL_ROWS" "$CAL_ROWS" "$SKIPPED" "$_pt" "$DEMOTED" "$SAMPLES_WM" "$LABELER_JSON"
fi

echo "jev-calibrate report (calibrated_at=$NOW floor=$FLOOR min_sample=$MIN_SAMPLE sample=$SAMPLE)"
echo "  sampling: deterministic sorted-ts every-k-th; rows skipped as uncalibratable: $SKIPPED of $TOTAL_ROWS"
while IFS=$'\x1f' read -r t n agr thr prom reason; do
  line="  - $t: n=$n agreement=$agr recommended_threshold=$thr promoted=$prom"
  [ -n "$reason" ] && line="$line ($reason)"
  echo "$line"
done < <(tr '\t' '\037' < "$TMPD/report.tsv")
[ -n "$DEMOTED" ] && echo "  !!! DEMOTED (reverted to shadow): $DEMOTED"
[ "$DRY_RUN" = "1" ] && echo "  (dry-run: no files written)"
[ "$LABELER_JSON" = "null" ] || { echo "  !!! labeler-failed: no label call succeeded; fix the labeler alias ($ALIAS) and re-run"; exit 3; }
exit 0
