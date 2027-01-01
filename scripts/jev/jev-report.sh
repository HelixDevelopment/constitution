#!/usr/bin/env bash
# jev-report.sh — dated daily decision-layer report (markdown), J-05.
#   jev-report.sh [--date YYYY-MM-DD] [--no-live-credits] [--no-project]
# Covers the local calendar day (default: today). Written atomically, mode 0600, to
#   ${JEV_REPORT_DIR:-<home>/.local/state/jev/reports}/jev-report-<date>.md   (re-running overwrites the same file)
# and, when run inside a governed project (JEV_PROJECT_DIR, else CLAUDE_PROJECT_DIR, else the git work tree) whose docs/qa/ directory ALREADY EXISTS, a copy is emitted to docs/qa/jev-report-<date>.md
# (the directory is never created; --no-project or JEV_REPORT_NO_PROJECT=1 turns it off).
# Content: decisions per endpoint/result (from decisions.jsonl rows of the day), failover events, credits (OpenRouter exact via
# jev-status.sh --live-credits, 10-min cache; TypeSafe balance UNKNOWN (no API) + logged token usage), calibration + agreement
# per type, local placement/models, active endpoint. A key value is never written. Exit 0 report written, 2 usage/no jq.
# Timer: scripts/jev/hooks/install_report_timer.sh (dry-run by default).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_decide.sh
. "$SCRIPT_DIR/lib_decide.sh"
JEV_STATE_DIR="$(jev_state_dir)"
NOW="$(date +%s)"; [ "${JEV_TEST:-}" != "1" ] || NOW="${JEV_NOW_EPOCH:-$NOW}"
DAY=""; LIVE=1; PROJ=1; [ "${JEV_REPORT_NO_PROJECT:-0}" != 1 ] || PROJ=0
while [ $# -gt 0 ]; do
  case "$1" in
    --date) shift; DAY="${1:-}" ;;
    --no-live-credits) LIVE=0 ;;
    --no-project) PROJ=0 ;;
    --help|-h) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;;
    *) echo "jev-report: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done
command -v jq >/dev/null 2>&1 || { echo "jev-report: jq required" >&2; exit 2; }
[ -n "$DAY" ] || DAY="$(date -d "@$NOW" +%F)"
[[ "$DAY" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "jev-report: --date must be YYYY-MM-DD" >&2; exit 2; }
FROM="$(date -d "$DAY 00:00:00" +%s 2>/dev/null)" || { echo "jev-report: bad date $DAY" >&2; exit 2; }
TO=$((FROM + 86400)); [ "$((FROM + 86400))" -le "$NOW" ] || TO=$((NOW + 1))
ARGS=(--json --no-validate); [ "$LIVE" = 0 ] || ARGS+=(--live-credits)
S="$(bash "$SCRIPT_DIR/jev-status.sh" "${ARGS[@]}" 2>/dev/null)" || S="{}"
printf '%s' "$S" | jq -e . >/dev/null 2>&1 || S="{}"
DEC="$JEV_STATE_DIR/decisions.jsonl"
ROWS='[]'; [ -s "$DEC" ] && ROWS="$(jq -cs --argjson f "$FROM" --argjson t "$TO" '[.[] | objects
    | ((.ts // 0) | if . > 100000000000 then (. / 1000 | floor) else . end) as $s | select($s >= $f and $s < $t)]' "$DEC" 2>/dev/null || echo '[]')"
OUT_DIR="${JEV_REPORT_DIR:-$JEV_STATE_DIR/reports}"
mkdir -p "$OUT_DIR" && chmod 700 "$OUT_DIR" 2>/dev/null || { echo "jev-report: cannot create $OUT_DIR" >&2; exit 2; }
REPORT="$(
  jq -nr --arg day "$DAY" --argjson now "$NOW" --argjson rows "$ROWS" --argjson s "$S" '
    def ev: if ((.attempts | type) == "array" and (.attempts | length) > 0)
            then .attempts[] | {e:(.endpoint // "unknown"), r:(.result // "unrecorded")}
            else {e:(.endpoint // .provider_id // "unknown"), r:(if ((.fallback // null) == null) and ((.http_status // 200) >= 200 and (.http_status // 200) < 300) then "ok" else (.fallback // "http_\(.http_status)") end)} end;
    ([$rows[] | ev]) as $evs
    | "# Jev decision-layer report \($day)\n",
      "Generated (epoch): \($now). Window: local calendar day \($day). Decision rows in window: \($rows | length).\n",
      "## Active endpoint\n",
      ($s.active_endpoint | if . == null then "UNKNOWN (no detection record)" else "\(.id) - \(.why)" end),
      "\n## Decisions per endpoint / result\n",
      "| endpoint | result | count |", "|---|---|---|",
      ($evs | group_by([.e, .r]) | map("| \(.[0].e) | \(.[0].r) | \(length) |") | if length == 0 then ["| (none) | - | 0 |"] else . end | .[]),
      "\n## Failover events\n",
      ([$rows[] | select((.attempts | type) == "array" and (.attempts | length) > 1 and (.attempts[0].result // "ok") != "ok")
         | "- ts \(((.ts // 0) | if . > 100000000000 then (. / 1000 | floor) else . end)): \(.attempts[0].endpoint) -> \(.attempts[0].result // "?"), answered by \(.endpoint // "?")"]
       | if length == 0 then ["(none recorded)"] else . end | .[]),
      "\n## Credits\n",
      (if $s.credits == null then "UNKNOWN (credits not fetched in this run)" else
        "- OpenRouter: " + ($s.credits.openrouter | if .status == "ok" then "total \(.total_credits), used \(.total_usage), remaining \(.remaining)" + (if .exhausted then " - OUT OF CREDITS" else "" end) + (if .cached then " (cached)" else "" end) else "UNKNOWN (\(.reason // "n/a"))" end),
        "- TypeSafe: \($s.credits.typesafe.balance); logged usage: " + ($s.credits.typesafe.tokens_logged | if . == null then "none in logs" else "\(.total_tokens) tokens over \(.rows) rows" end) end),
      "\n## Calibration and agreement\n",
      ($s.calibration_summary | if . == null then "- calibration status: UNKNOWN (no jev-calibration-status.json)"
         elif .schema_ok != true then "- calibration status: UNREADABLE SCHEMA (jev-calibration-status.json lacks last_run_ts/per_type; see docs/jev/calibration-state-schema.md)"
         else "- last run \(.last_run // "?"), promoted: \((.promoted // []) | join(",")), demoted: \((.demoted // []) | join(",")), agreement \(.agreement // "n/a")" + (if .result == "labeler-failed" then " - result labeler-failed (cause \(.labeler_cause // "unknown")): no labels this run, nothing re-calibrated" else "" end) end),
      ($s.thresholds.per_type // {} | to_entries | map("- type \(.key): threshold \(.value.threshold), n \(.value.n), agreement \(.value.agreement), promoted \(.value.promoted), mode \(.value.mode)") | .[]),
      "\n## Local decision models and placement\n",
      ($s.local_models | if . == null then "- UNKNOWN" else (if .status == "ok" then "- status ok: running [\((.running // []) | join(","))], fitting [\((.fitting // []) | join(","))] (source: llmctl capacity --json, \(.source_schema // "?"))" else "- status \(.status): UNKNOWN (\(.reason // "n/a")); running [\((.running // []) | join(","))], fitting UNKNOWN" end) end),
      ($s.placement | if . == null then "- placement: none recorded" else "- placement: profile \(.profile // "?") verdict \(.verdict // "?") route \(.route // "?")" end),
      "\n## Mode\n",
      "- \($s.mode // "unknown") (\($s.mode_reason // "n/a"))",
      "\n## Tokens saved\n",
      ($s.tokens_saved_estimate as $t | if ($t.value // 0) == 0 then "- Tokens saved: 0 measured (shadow mode: decisions replace no model calls; potential estimate \($t.potential_estimate // 0)). \($t.basis // "")" else "- ESTIMATE (not a measurement): ~\($t.value) from \($t.measured_decisions // 0) enforced decisions (potential incl. shadow: \($t.potential_estimate // 0)). \($t.basis // "")" end)')"
F="$OUT_DIR/jev-report-$DAY.md"
( umask 077; printf '%s\n' "$REPORT" | jev_write_atomic "$F" ) && chmod 600 "$F" || { echo "jev-report: write failed: $F" >&2; exit 2; }
echo "jev-report: wrote $F"
if [ "$PROJ" = 1 ]; then
  top="${JEV_PROJECT_DIR:-${CLAUDE_PROJECT_DIR:-}}"; [ -n "$top" ] || top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "$top" ] && [ -d "$top/docs/qa" ]; then
    ( umask 077; printf '%s\n' "$REPORT" | jev_write_atomic "$top/docs/qa/jev-report-$DAY.md" ) && echo "jev-report: wrote $top/docs/qa/jev-report-$DAY.md"
  fi
fi
exit 0
