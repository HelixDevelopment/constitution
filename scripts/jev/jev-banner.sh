#!/usr/bin/env bash
# jev-banner.sh — decision-layer SessionStart banner and UserPromptSubmit periodic line (J-05).
#   jev-banner.sh                 compact (<= 10 lines) session-start banner on stdout (a SessionStart hook's stdout reaches the session)
#   jev-banner.sh --hook-json     the same text as {"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":...}}
#   jev-banner.sh --periodic      ONE line, only when (a) JEV_STATUS_INTERVAL_MIN minutes (default 30) passed since the last line or
#                                 (b) something changed since the last line (active endpoint, endpoint cooldown set, credits
#                                 exhausted, calibration promoted/demoted, local decision model started/stopped); silent otherwise.
#                                 State: $JEV_STATE_DIR/status-line-state.json (atomic write; a corrupt file is rewritten).
# Facts come from jev-status.sh --json (read-only; the periodic path uses --light and never opens decisions.jsonl). The banner fetches credits through jev-status's 10-minute cache
# (--live-credits); the periodic line reads the cache only (never hits the network). A key value is never printed.
# Exit codes: 0 always for a normal run (a hook must not break a session); 2 usage error.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_decide.sh
. "$SCRIPT_DIR/lib_decide.sh"
JEV_STATE_DIR="$(jev_state_dir)"
MODE_OUT=banner
while [ $# -gt 0 ]; do
  case "$1" in
    --hook-json) MODE_OUT=hook ;;
    --periodic) MODE_OUT=periodic ;;
    --help|-h) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;;
    *) echo "jev-banner: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done
command -v jq >/dev/null 2>&1 || { echo "Jev: status unavailable (jq absent)"; exit 0; }
NOW="$(date +%s)"; [ "${JEV_TEST:-}" != "1" ] || NOW="${JEV_NOW_EPOCH:-$NOW}"
ARGS=(--json --no-validate); if [ "$MODE_OUT" = periodic ]; then ARGS+=(--light); else ARGS+=(--live-credits); fi   # F3: the hook path never parses the log
S="$(bash "$SCRIPT_DIR/jev-status.sh" "${ARGS[@]}" 2>/dev/null)" || S=""
printf '%s' "$S" | jq -e . >/dev/null 2>&1 || { echo "Jev: status UNKNOWN (jev-status.sh produced no readable report)"; exit 0; }

summary_lines() { # prints up to 8 lines
  jq -r '
    "Jev decision layer: active endpoint " + (if .active_endpoint then "\(.active_endpoint.id) (\(.active_endpoint.why))" else "UNKNOWN (no detection record)" end),
    "Mode: \(.mode) (\(.mode_reason))",
    ((.endpoint_state // {}) as $es
      | "Endpoints: " + (
          ([(.detection.endpoints // [])[] | .id] | if length == 0 then ["none detected"] else . end)
          | map(if . == "none detected" then . else
                . as $e | ($es[$e] // null) as $x
                | if $x == null then "\($e) unknown"
                  elif $x.state == "cooldown" then "\($e) COOLDOWN(\($x.reason // "?")" + (if $x.remaining_s != null then ", \($x.remaining_s)s left" else "" end) + ")"
                  else "\($e) \($x.state)" end end)
          | join("; "))),
    ("Credits: " + (if .credits == null then "UNKNOWN (not fetched)" else
        ((.credits.openrouter | if .status == "ok" then "OpenRouter remaining \(.remaining) of \(.total_credits)" + (if .exhausted then " (OUT OF CREDITS)" else "" end)
                                else "OpenRouter UNKNOWN (\(.reason // "n/a"))" end)
         + "; TypeSafe " + .credits.typesafe.balance
         + (if .credits.typesafe.tokens_logged then ", \(.credits.typesafe.tokens_logged.total_tokens) tokens logged" else "" end)) end)),
    ("Calibration: " + (if .calibration_summary then
         (if .calibration_summary.schema_ok then
            "last run \(.calibration_summary.last_run // "?"), promoted \((.calibration_summary.promoted // []) | join(",") | if . == "" then "none" else . end), demoted \((.calibration_summary.demoted // []) | join(",") | if . == "" then "none" else . end), agreement \(.calibration_summary.agreement // "n/a")" + (if .calibration_summary.result == "labeler-failed" then " - result labeler-failed (cause \(.calibration_summary.labeler_cause // "unknown")): no labels this run, nothing re-calibrated" else "" end)
          else "UNREADABLE SCHEMA (jev-calibration-status.json lacks last_run_ts/per_type; see docs/jev/calibration-state-schema.md)" end)
       elif .calibration_age_s != null then "thresholds age \(.calibration_age_s)s (no calibration status file)"
       else "UNKNOWN (no calibration status; shadow only)" end)),
    ("Local decision models: " + (.local_models | if .status == "ok" then "running [\(.running | join(","))], fitting [\(.fitting | join(","))]" else "UNKNOWN (\(.reason // .status)); running [\((.running // []) | join(","))], fitting UNKNOWN" end)),
    (.tokens_saved_estimate | if (.value // 0) == 0 then "Tokens saved: 0 measured (shadow mode: decisions replace no model calls; potential estimate \(.potential_estimate // 0))"
                              else "Tokens saved (ESTIMATE, not measured): ~\(.value) from \(.measured_decisions // 0) enforced decisions (potential incl. shadow: \(.potential_estimate // 0))" end)' <<<"$S"
}

facts_json() {
  jq -c '{active:(.active_endpoint.id // null),
          cooldown:([(.endpoint_state // {}) | to_entries[] | select(.value.state == "cooldown") | .key] | sort),
          credits_exhausted:(.credits.openrouter.exhausted // null),
          promoted:((.calibration_summary.promoted // []) | sort), demoted:((.calibration_summary.demoted // []) | sort),
          local_running:(if (.local_models.status // "") == "ok" then ((.local_models.running // []) | sort) else null end)}' <<<"$S"   # null = probe UNKNOWN/skipped: not a change
}

describe_change() { # describe_change <old-facts> <new-facts> -> text
  jq -nr --argjson o "$1" --argjson n "$2" '
    [ (if $o.active != $n.active then "active endpoint \($o.active // "none") -> \($n.active // "none")" else empty end),
      (($n.cooldown - $o.cooldown)[] | "\(.) entered cooldown"),
      (($o.cooldown - $n.cooldown)[] | "\(.) cooldown cleared"),
      (if $o.credits_exhausted != $n.credits_exhausted then "credits exhausted: \($o.credits_exhausted) -> \($n.credits_exhausted)" else empty end),
      (($n.promoted - $o.promoted)[] | "calibration promoted \(.)"), (($o.promoted - $n.promoted)[] | "calibration un-promoted \(.)"),
      (($n.demoted - $o.demoted)[] | "calibration demoted \(.)"),
      (($n.local_running // []) - ($o.local_running // []) | .[] | "local model started: \(.)"), (($o.local_running // []) - ($n.local_running // []) | .[] | "local model stopped: \(.)")
    ] | join("; ")'
}

case "$MODE_OUT" in
  banner) summary_lines ;;
  hook)   jq -Rsc '{hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:.}}' < <(summary_lines) ;;
  periodic)
    STATE="$JEV_STATE_DIR/status-line-state.json"
    iv="${JEV_STATUS_INTERVAL_MIN:-30}"; case "$iv" in ''|*[!0-9]*) iv=30 ;; esac
    NEWF="$(facts_json)" || NEWF=""
    [ -n "$NEWF" ] || exit 0
    OLDF=""; LAST=0
    if [ -f "$STATE" ] && jq -e '.facts and (.last_emit | type == "number")' "$STATE" >/dev/null 2>&1; then
      OLDF="$(jq -c .facts "$STATE")"; LAST="$(jq -r .last_emit "$STATE")"
      # an UNKNOWN local-model probe (timeout, llmctl absent, skipped) carries the last KNOWN set forward: unknown is not "stopped"
      NEWF="$(jq -nc --argjson o "$OLDF" --argjson n "$NEWF" 'if $n.local_running == null then $n + {local_running: $o.local_running} else $n end')"
    fi
    CH=""; EMIT=0
    if [ -z "$OLDF" ]; then EMIT=1
    elif [ "$OLDF" != "$NEWF" ]; then CH="$(describe_change "$OLDF" "$NEWF")"; EMIT=1
    elif [ $((NOW - LAST)) -ge $((iv * 60)) ]; then EMIT=1; fi
    [ "$EMIT" = 1 ] || exit 0
    HEAD="$(jq -r '"active=\(.active_endpoint.id // "unknown") mode=\(.mode) local=[\((.local_models.running // []) | join(","))] cal=" + (if .calibration_summary then (if .calibration_summary.schema_ok then "\(.calibration_summary.agreement // "n/a")" else "SCHEMA-UNREADABLE" end) else "unknown" end)
             + " credits=" + (if .credits == null then "unknown" else (.credits.openrouter | if .status == "ok" then (if .exhausted then "OUT" else "\(.remaining)" end) else "UNKNOWN" end) end)' <<<"$S")"
    if [ -n "$CH" ]; then printf 'Jev changed: %s | %s\n' "$CH" "$HEAD"; else printf 'Jev: %s\n' "$HEAD"; fi
    mkdir -p "$JEV_STATE_DIR" 2>/dev/null
    jq -nc --argjson t "$NOW" --argjson f "$NEWF" '{last_emit:$t, facts:$f}' | jev_write_atomic "$STATE" 2>/dev/null || true
    ;;
esac
exit 0
