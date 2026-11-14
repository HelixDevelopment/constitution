#!/usr/bin/env bash
# batch_post.sh - round-3 fixer, after batch7: the final GREEN run of the case test (after a comment-only edit
# of the test), the reviewer's set A/B scripts on the final guard, the extra boundary probes, the RV12 and
# risky-name probes, the existing
# suites and gates on the commit-1 tree, the twin-timeout control check, the verdict-change list, the survey of the 1257 tracked shell files of da3ac484 on bd0036bd and
# on the final guard, and the guard diff against da3ac484. One step after another, <= 2 processes each.
set -u
W="${1:?usage: batch_post.sh W}"
R="$W/repo"; O="$W/out"; P="$W/probes"; T="$R/scripts/hooks/test_guard_case_alternation.py"
G="$R/scripts/hooks/guard-destructive-paths.py"
L="$O/batch_post.load"
{ sha256sum "$G" "$T" "$R/scripts/hooks/test_guard_bypasses.py" "$W/g/fix9.py"; date; uptime; } > "$L"
CASEALT_JOBS=2 python3 -I "$T" > "$O/case_green_final.txt" 2>&1; echo "green final rc=$? $(uptime)" >> "$L"
: > "$O/rv_sets_fix9.tsv"
for e in 1 2 3 4 5; do
  ( cd "$P/rv" && python3 -s -E "explore$e.py" base r2 fix ) | sed "s/^/explore$e\t/" >> "$O/rv_sets_fix9.tsv"
done
echo "rv sets done $(uptime)" >> "$L"
( cd "$P" && python3 -I probe_extra.py base r2 fix ) > "$O/probe_extra.txt" 2>&1; echo "extra rc=$?" >> "$L"
( cd "$P" && python3 -I risk_names.py "$W/mut/m/RV12.py" ) > "$O/risk_names.txt" 2>&1; echo "risk names rc=$?" >> "$L"
mkdir -p "$W/sandbox_twins"
python3 -I "$P/twin_timeouts.py" "$T" "$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py" \
  "$O/twins_r3.json" "$W/sandbox_twins" > "$O/twin_timeouts.txt" 2>&1; echo "twin timeouts rc=$? $(uptime)" >> "$L"
python3 -I "$P/changes.py" "$O" > "$O/changes.tsv" 2> "$O/changes.read.txt"; echo "changes rc=$?" >> "$L"
bash "$R/docs/qa/guard_case_alt_2026_11_13/round3/probes/suites_round3.sh" "$R" "$O/suites_c1"
echo "suites done $(uptime)" >> "$L"
git -C "$R" diff da3ac484 -- scripts/hooks/guard-destructive-paths.py > "$O/guard_diff_r2.txt"
mkdir -p "$O/survey"
if [ ! -d "$W/tree_r2" ]; then git -C "$R" worktree add --detach "$W/tree_r2" da3ac484 >> "$L" 2>&1; fi
S="$R/docs/qa/guard_case_alt_2026_11_13/round3/probes/survey_round3.py"
for g in base fix9; do
  SURVEY_JOBS=2 python3 -I "$S" "$W/tree_r2" "$O/survey/survey_$g.tsv" "$W/g/$g.py"
  echo "survey $g rc=$? $(uptime)" >> "$L"
done
git -C "$R" worktree remove "$W/tree_r2" >> "$L" 2>&1; echo "worktree removed rc=$?" >> "$L"
date >> "$L"
echo done >> "$L"
