#!/usr/bin/env bash
# batch4.sh - round-3 fixer: final RED/GREEN runs of the case test (r2, base, fix), the twins oracle over every
# probe, then all mutants against the final guard and test (each step <= 2 processes; sequential)
set -u
W="${1:?usage: batch4.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"; P="$W/probes"
uptime > "$O/batch4.load"
CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/r2.py" python3 -I "$T" > "$O/case_red3_r2.txt" 2>&1; echo "red r2 rc=$?" >> "$O/batch4.load"
CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/base.py" python3 -I "$T" > "$O/case_red3_base.txt" 2>&1; echo "red base rc=$?" >> "$O/batch4.load"
CASEALT_JOBS=2 python3 -I "$T" > "$O/case_fix7.txt" 2>&1; echo "fix rc=$?" >> "$O/batch4.load"
python3 -I "$P/red_table.py" "$T" "$O/case_red3_r2.txt" "$O/case_red3_base.txt" "$O/case_fix7.txt" > "$O/red_table3.tsv" 2>&1
uptime >> "$O/batch4.load"
mkdir -p "$W/sandbox_twins"
TWINS_JOBS=2 python3 -I "$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py" "$T" "$W/g/base.py" \
  "$R/scripts/hooks/guard-destructive-paths.py" "$W/sandbox_twins" "$O/twins_r3.json" > "$O/twins_r3.txt" 2>&1
echo "twins rc=$?" >> "$O/batch4.load"
uptime >> "$O/batch4.load"
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m" "$W/mut/out3" > "$W/mut/run3.log" 2>&1
echo "mutants rc=$?" >> "$O/batch4.load"
uptime >> "$O/batch4.load"
echo done
