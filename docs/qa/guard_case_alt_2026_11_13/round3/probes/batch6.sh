#!/usr/bin/env bash
# batch6.sh - round-3 fixer, final: RED runs of the case test on da3ac484 (r2), bd0036bd (base) and the round-3
# guard before the producer fix (fix_precat), the GREEN run on the final guard, the RED/GREEN table, the twins
# oracle over every probe, then every mutant (each step <= 2 processes; sequential)
set -u
W="${1:?usage: batch6.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"; P="$W/probes"
G="$R/scripts/hooks/guard-destructive-paths.py"
{ sha256sum "$G" "$T"; uptime; } > "$O/batch6.load"
for g in r2 base fix_precat; do
  CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/$g.py" python3 -I "$T" > "$O/case_red4_$g.txt" 2>&1
  echo "red $g rc=$?" >> "$O/batch6.load"
done
CASEALT_JOBS=2 python3 -I "$T" > "$O/case_fix9.txt" 2>&1; echo "fix rc=$?" >> "$O/batch6.load"
python3 -I "$P/red_table.py" "$T" "$O/case_red4_r2.txt" "$O/case_red4_base.txt" "$O/case_fix9.txt" > "$O/red_table4.tsv" 2>&1
python3 -I "$P/red_table.py" "$T" "$O/case_red4_fix_precat.txt" "$O/case_red4_base.txt" "$O/case_fix9.txt" > "$O/red_table4_precat.tsv" 2>&1
uptime >> "$O/batch6.load"
mkdir -p "$W/sandbox_twins"
TWINS_JOBS=2 python3 -I "$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py" "$T" "$W/g/base.py" "$G" \
  "$W/sandbox_twins" "$O/twins_r3.json" > "$O/twins_r3.txt" 2>&1
echo "twins rc=$?" >> "$O/batch6.load"
uptime >> "$O/batch6.load"
rm -rf "${W:?}/mut/m"
python3 -I "$W/mut/mutants3.py" "$G" "$W/mut/m" > "$W/mut/mutants_list.txt" 2>&1
echo "gen rc=$?" >> "$O/batch6.load"
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m" "$W/mut/out4" > "$W/mut/run4.log" 2>&1
echo "mutants rc=$?" >> "$O/batch6.load"
uptime >> "$O/batch6.load"
echo done >> "$O/batch6.load"
