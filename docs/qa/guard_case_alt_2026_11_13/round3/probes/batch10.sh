#!/usr/bin/env bash
# batch10.sh - round-3 fixer: the evidence steps after batch9.sh that depend on the final case test.
# batch9.sh's mutant run left R3M02 alive (its killing rows became fail-closed F rows with PE-20), so the case
# test gets the negative controls N39 to N44 (probes/apply_n39.py). This batch then re-runs everything that
# reads the case test: the RED runs and the GREEN run, the RED table, the shell twins (with the timeout and
# capture checks), the mutants that survived batch9 (a mutant killed by the earlier test is still killed: the
# edit only adds rows and every verdict is deterministic), RV02's system stage, and the existing suites. It also
# re-runs probe_devstdin.py (its batch9 run was BLIND: dash exits 2 on a missing file, now an accepted control
# result). Ends with the process-leak count. One step after another, <= 2 processes each.
# Start under nice and systemd-run TasksMax (README).
set -u
W="${1:?usage: batch10.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"; P="$W/probes"
G="$R/scripts/hooks/guard-destructive-paths.py"
L="$O/batch10.load"
export CASEALT_TWINS_PY="$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py"
grep -qx done "$O/batch9.load" || { echo "batch9 not done" > "$L"; exit 2; }
cmp -s "$G" "$W/g/fix10.py" || { echo "repo guard is not g/fix10.py" > "$L"; exit 2; }
{ echo "test before: $(sha256sum "$T")"; } > "$L"
python3 -I "$P/apply_n39.py" "$T" >> "$L" 2>&1 || { echo "apply rc=$?" >> "$L"; exit 2; }
{ sha256sum "$G" "$T" "$R/scripts/hooks/test_guard_bypasses.py" "$W/g/base.py" "$W/g/r2.py" "$W/g/fix_precat.py" \
    "$W/g/fix8.py" "$W/g/fix9.py" "$W/g/fix10.py"; date; uptime; } >> "$L"
for g in base r2 fix_precat fix8 fix9; do
  CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/$g.py" python3 -I "$T" > "$O/case_red7_$g.txt" 2>&1
  echo "red $g rc=$? $(uptime)" >> "$L"
done
( cd "$R" && CASEALT_JOBS=2 python3 -I "$T" ) > "$O/case_green11.txt" 2>&1; echo "green fix10 rc=$? $(uptime)" >> "$L"
python3 -I "$P/red_table5.py" "$T" "base=$O/case_red7_base.txt" "r2=$O/case_red7_r2.txt" \
  "fix_precat=$O/case_red7_fix_precat.txt" "fix8=$O/case_red7_fix8.txt" "fix9=$O/case_red7_fix9.txt" \
  "fix10=$O/case_green11.txt" > "$O/red_table7.tsv" 2>&1
echo "table rc=$?" >> "$L"
TWINS_JOBS=2 python3 -I "$P/twins_pg.py" "$T" "$W/g/base.py" "$G" "$W/sandbox_twins" "$O/twins_fix11.json" \
  > "$O/twins_fix11.txt" 2>&1
echo "twins rc=$? $(uptime)" >> "$L"
python3 -I "$P/twin_timeouts.py" "$T" "$P/twins_pg.py" "$O/twins_fix11.json" "$W/sandbox_twins" \
  > "$O/twin_timeouts_fix11.txt" 2>&1; echo "twin timeouts rc=$? $(uptime)" >> "$L"
ids=$(grep '^CAPTURE ' "$O/twin_timeouts_fix11.txt" | awk '{print $2}' | tr -d ':' | sort -u)
# shellcheck disable=SC2086
python3 -I "$P/capture_check.py" "$T" "$P/twins_pg.py" "$W/sandbox_twins" $ids > "$O/capture_check_fix11.txt" 2>&1
echo "capture rc=$? $(uptime)" >> "$L"
python3 -I "$P/probe_devstdin.py" "$W/sandbox_twins/devstdin_box" base r2 "$W/g/fix9.py" "$W/g/fix10.py" \
  > "$O/probe_devstdin_fix10.txt" 2>&1; echo "devstdin rc=$? $(uptime)" >> "$L"
python3 -I "$P/score_devstdin.py" "$O/probe_devstdin_fix10.txt" > "$O/probe_devstdin_score_fix10.txt" 2>&1
echo "devstdin score rc=$?" >> "$L"
surv=$(awk -F'\t' '$2 == "SURVIVED" {print $1}' "$W/mut/out10/summary.tsv" | tr '\n' ' ')
echo "survivors of out10: $surv" >> "$L"
# shellcheck disable=SC2086
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m10" "$W/mut/out11" $surv > "$W/mut/run11.log" 2>&1
echo "survivors re-run rc=$? $(uptime)" >> "$L"
CASEALT_STAGE=system python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m10" "$W/mut/out11_rv02_system" RV02 \
  > "$W/mut/run11_rv02_system.log" 2>&1
echo "rv02 system rc=$? $(uptime)" >> "$L"
bash "$R/docs/qa/guard_case_alt_2026_11_13/round3/probes/suites_round3.sh" "$R" "$O/suites_c3"
echo "suites done $(uptime)" >> "$L"
leak=0
for d in /proc/[0-9]*; do
  c=$(readlink "$d/cwd" 2>/dev/null) || continue
  case "$c" in "$W"*) [ "${d#/proc/}" != "$$" ] && leak=$((leak + 1));; esac
done
echo "processes left with a cwd under W (this script excluded): $leak" >> "$L"
date >> "$L"
echo done >> "$L"
