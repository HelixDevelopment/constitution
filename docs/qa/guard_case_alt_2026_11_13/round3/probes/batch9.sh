#!/usr/bin/env bash
# batch9.sh - round-3 fixer, the final evidence chain on the final guard (fix10: PE-20 and PE-21 fixed). RED runs
# of the case test (system stage) on bd0036bd (base), da3ac484 (r2), the round-3 guard before PE-13 (fix_precat),
# before PE-15 (fix8) and before PE-20 (fix9); the GREEN run; the RED/GREEN table; the PE-20 probe; the twins
# oracle, the twin-timeout and capture checks, all with the process-group-safe runner (twins_pg.py); the
# producer-side and consumer-side inventories; the earlier probe sets; the reviewer's sets A/B; the boundary and
# RV12 probes; the verdict-change list; every mutant; the existing suites and gates; the guard diff against
# da3ac484; the survey of the 1257 tracked shell files of da3ac484 on bd0036bd and on fix10.
# One step after another, <= 2 processes each. Start it under nice and systemd-run TasksMax (README).
set -u
W="${1:?usage: batch9.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"; P="$W/probes"
G="$R/scripts/hooks/guard-destructive-paths.py"
L="$O/batch9.load"
export CASEALT_TWINS_PY="$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py"
cmp -s "$G" "$W/g/fix10.py" || { echo "repo guard is not g/fix10.py" > "$L"; exit 2; }
{ sha256sum "$G" "$T" "$R/scripts/hooks/test_guard_bypasses.py" "$W/g/base.py" "$W/g/r2.py" "$W/g/fix_precat.py" \
    "$W/g/fix8.py" "$W/g/fix9.py" "$W/g/fix10.py"; date; uptime; } > "$L"
for g in base r2 fix_precat fix8 fix9; do
  CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/$g.py" python3 -I "$T" > "$O/case_red6_$g.txt" 2>&1
  echo "red $g rc=$? $(uptime)" >> "$L"
done
( cd "$R" && CASEALT_JOBS=2 python3 -I "$T" ) > "$O/case_green10.txt" 2>&1; echo "green fix10 rc=$? $(uptime)" >> "$L"
python3 -I "$P/red_table5.py" "$T" "base=$O/case_red6_base.txt" "r2=$O/case_red6_r2.txt" \
  "fix_precat=$O/case_red6_fix_precat.txt" "fix8=$O/case_red6_fix8.txt" "fix9=$O/case_red6_fix9.txt" \
  "fix10=$O/case_green10.txt" > "$O/red_table6.tsv" 2>&1
echo "table rc=$?" >> "$L"
mkdir -p "$W/sandbox_twins"
python3 -I "$P/probe_devstdin.py" "$W/sandbox_twins/devstdin_box" base r2 "$W/g/fix9.py" "$W/g/fix10.py" \
  > "$O/probe_devstdin_fix10.txt" 2>&1; echo "devstdin rc=$? $(uptime)" >> "$L"
TWINS_JOBS=2 python3 -I "$P/twins_pg.py" "$T" "$W/g/base.py" "$G" "$W/sandbox_twins" "$O/twins_fix10.json" \
  > "$O/twins_fix10.txt" 2>&1
echo "twins rc=$? $(uptime)" >> "$L"
python3 -I "$P/twin_timeouts.py" "$T" "$P/twins_pg.py" "$O/twins_fix10.json" "$W/sandbox_twins" \
  > "$O/twin_timeouts_fix10.txt" 2>&1; echo "twin timeouts rc=$? $(uptime)" >> "$L"
ids=$(grep '^CAPTURE ' "$O/twin_timeouts_fix10.txt" | awk '{print $2}' | tr -d ':' | sort -u)
# shellcheck disable=SC2086
python3 -I "$P/capture_check.py" "$T" "$P/twins_pg.py" "$W/sandbox_twins" $ids > "$O/capture_check_fix10.txt" 2>&1
echo "capture rc=$? $(uptime)" >> "$L"
( cd "$P" || exit 1
  python3 -I producers.py twins
  python3 -I producers.py guard base r2 "$W/g/fix9.py" "$W/g/fix10.py"
  python3 -I producers.py score base r2 fix9 fix10 > "$O/producers_score_fix10.txt" 2>&1
  python3 -I inventory.py twins
  python3 -I inventory.py guard base r2 "$W/g/fix9.py" "$W/g/fix10.py"
  python3 -I inventory.py dump
  SCORE=-v python3 -I score.py base r2 fix9 fix10 > "$O/score_fix10.txt" 2>&1
  for s in explore0 extra1 extra2 mix surv1 surv2; do
    python3 -I "$s.py" base r2 "$W/g/fix10.py" > "$O/${s}_fix10.txt" 2>&1
  done
  python3 -I pe15.py base r2 "$W/g/fix8.py" "$W/g/fix10.py" > "$O/pe15_fix10.txt" 2>&1
) >> "$L" 2>&1
echo "inventories done $(uptime)" >> "$L"
: > "$O/rv_sets_fix10.tsv"
for e in 1 2 3 4 5; do
  ( cd "$P/rv" && python3 -s -E "explore$e.py" base r2 fix ) | sed "s/^/explore$e\t/" >> "$O/rv_sets_fix10.tsv"
done
python3 -I "$P/sets_table.py" "$O/rv_sets_fix10.tsv" > "$O/sets_table_fix10.md" 2>&1; echo "sets rc=$? $(uptime)" >> "$L"
rm -rf "${W:?}/mut/m10"
python3 -I "$W/mut/mutants3.py" "$G" "$W/mut/m10" > "$W/mut/mutants10_list.txt" 2>&1; echo "gen rc=$?" >> "$L"
( cd "$P" && python3 -I probe_extra.py base r2 fix ) > "$O/probe_extra.txt" 2>&1; echo "extra rc=$?" >> "$L"
( cd "$P" && python3 -I risk_names.py "$W/mut/m10/RV12.py" ) > "$O/risk_names.txt" 2>&1; echo "risk names rc=$?" >> "$L"
python3 -I "$P/changes.py" "$O" > "$O/changes.tsv" 2> "$O/changes.read.txt"; echo "changes rc=$?" >> "$L"
python3 -I "$P/twins_pg_check.py" "$W/sandbox_twins" > "$O/twins_pg_check.txt" 2>&1; echo "pg check rc=$?" >> "$L"
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m10" "$W/mut/out10" > "$W/mut/run10.log" 2>&1
echo "mutants rc=$? $(uptime)" >> "$L"
bash "$R/docs/qa/guard_case_alt_2026_11_13/round3/probes/suites_round3.sh" "$R" "$O/suites_c2"
echo "suites done $(uptime)" >> "$L"
git -C "$R" diff da3ac484 -- scripts/hooks/guard-destructive-paths.py > "$O/guard_diff_r2.txt"
mkdir -p "$O/survey"
if [ ! -d "$W/tree_r2" ]; then git -C "$R" worktree add --detach "$W/tree_r2" da3ac484 >> "$L" 2>&1; fi
S="$R/docs/qa/guard_case_alt_2026_11_13/round3/probes/survey_round3.py"
for g in base fix10; do
  SURVEY_JOBS=2 python3 -I "$S" "$W/tree_r2" "$O/survey/survey_$g.tsv" "$W/g/$g.py"
  echo "survey $g rc=$? $(uptime)" >> "$L"
done
git -C "$R" worktree remove "$W/tree_r2" >> "$L" 2>&1; echo "worktree removed rc=$?" >> "$L"
leak=0
for d in /proc/[0-9]*; do
  c=$(readlink "$d/cwd" 2>/dev/null) || continue
  case "$c" in "$W"*) [ "${d#/proc/}" != "$$" ] && leak=$((leak + 1));; esac
done
echo "processes left with a cwd under W (this script excluded): $leak" >> "$L"
date >> "$L"
echo done >> "$L"
