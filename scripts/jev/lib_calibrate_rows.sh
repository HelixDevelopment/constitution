#!/usr/bin/env bash
# lib_calibrate_rows.sh — the ONE calibratable-row selection shared by jev-calibrate.sh and jev-calibrate-schedule.sh
# (source, do not exec). F2 (review 2026-12-03, D11): the scheduler used to count rows with its own, weaker jq program
# (no line-by-line parse, no answer / state_text rules), so a truncated line made it undercount and it counted rows the
# calibrator would never label. Both now call these functions; there is no second copy of the selection to drift.
#
#   JEV_CAL_JQ_ROWS   jq filter: one input object -> one TSV row (ts, type, conf, prompt-json, answer, endpoint|model), or nothing
#   JEV_CAL_JQ_RAW    the same, preceded by the tolerant per-line parse (use with `jq -R`)
#   jev_cal_rows <file>                 print the calibratable rows (TSV, one per row); never fails on a bad line
#   jev_cal_new_count <file> <wm>       number of calibratable rows whose ts (epoch s) is > <wm>  (0 for a missing/empty file)
JEV_CAL_JQ_ROWS='
  select((.question | type) == "string" and (.criteria | type) == "object" and (.criteria | length) > 0
         and (.answer | type) == "string" and ((.answer | length) > 0 or ((.label_hint | type) == "string" and (.label_hint | length) > 0))
         and (((.state_text | type) == "string" and ((.state_text | gsub("\\s"; "")) | length) > 0)
              or ((.label_hint | type) == "string" and (.label_hint | length) > 0)))
  | [ ((.ts // 0) | if type == "string" then (try (fromdateiso8601) catch 0) else floor end),
      (.question_type // .type // .question_name // .name
        // (if (.criteria | type) == "object" then
              (.criteria | keys | sort) as $k
              | if $k == ["allow","ask","deny"] then "gate"        # the gate choice question (jev-gate.sh _build_req)
                elif $k == ["false","true"] then "risky"            # the gate noul question
                else "crit_" + ($k | map(gsub("[^A-Za-z0-9]"; "_")) | join("_")) end
           else null end)
        // .question),
      (.confidence // 0),
      ({question: .question, criteria: .criteria, state_text: (.state_text // ""), label_hint: (.label_hint // "")} | tojson),
      (.answer | tostring),
      ("\(.endpoint // .provider_id // "unknown")|\(.model // "unknown")") ]
  | map(tostring | gsub("[\t\n\r]"; " ")) | join("\t")'
# Tolerant line reader (D7/D10): the gate writes samples detached AFTER the decision, so the last line can be cut mid-write and
# a line can be malformed; each line is parsed on its own (fromjson?) so one bad line never drops the rows after it. A bad or
# non-object line is simply not calibratable (counted in skipped). state_text is the multi-line allowlist skeleton; tojson keeps
# it on one line (newlines/tabs escaped), the raw text is never printed.
JEV_CAL_JQ_RAW='(fromjson? | select(type == "object")) | '"$JEV_CAL_JQ_ROWS"
jev_cal_rows() { [ -s "${1:-}" ] || return 0; jq -Rr "$JEV_CAL_JQ_RAW" "$1" 2>/dev/null || true; }
jev_cal_new_count() {
  [ -s "${1:-}" ] || { echo 0; return 0; }
  jev_cal_rows "$1" | cut -f1 | awk -v wm="${2:-0}" '$1 + 0 > wm + 0 { n++ } END { print n + 0 }'
}
