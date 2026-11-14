#!/usr/bin/env bash
# batch7.sh - round-3 fixer, final batch on the final guard (fix9): RED runs of the case test on bd0036bd (base),
# da3ac484 (r2), the round-3 guard before PE-13 (fix_precat) and before PE-15 (fix8); the GREEN run; the RED/GREEN
# table; the twins oracle; the producer-side and consumer-side inventories and the earlier probe sets on fix9;
# then every mutant. Every step uses <= 2 processes and the steps run one after another.
set -u
W="${1:?usage: batch7.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"; P="$W/probes"
G="$R/scripts/hooks/guard-destructive-paths.py"
L="$O/batch7.load"
cp "$G" "$W/g/fix9.py"
{ sha256sum "$G" "$T" "$W/g/base.py" "$W/g/r2.py" "$W/g/fix_precat.py" "$W/g/fix8.py" "$W/g/fix9.py"; date; uptime; } > "$L"
for g in base r2 fix_precat fix8; do
  CASEALT_STAGE=system CASEALT_JOBS=2 GUARD="$W/g/$g.py" python3 -I "$T" > "$O/case_red5_$g.txt" 2>&1
  echo "red $g rc=$? $(uptime)" >> "$L"
done
CASEALT_JOBS=2 python3 -I "$T" > "$O/case_fix9.txt" 2>&1; echo "green fix9 rc=$? $(uptime)" >> "$L"
python3 -I "$P/red_table5.py" "$T" "base=$O/case_red5_base.txt" "r2=$O/case_red5_r2.txt" \
  "fix_precat=$O/case_red5_fix_precat.txt" "fix8=$O/case_red5_fix8.txt" "fix9=$O/case_fix9.txt" > "$O/red_table5.tsv" 2>&1
echo "table rc=$?" >> "$L"
mkdir -p "$W/sandbox_twins"
TWINS_JOBS=2 python3 -I "$R/docs/qa/guard_case_alt_2026_11_13/probes/twins.py" "$T" "$W/g/base.py" "$G" \
  "$W/sandbox_twins" "$O/twins_r3.json" > "$O/twins_r3.txt" 2>&1
echo "twins rc=$? $(uptime)" >> "$L"
( cd "$P" || exit 1
  python3 -I producers.py twins
  python3 -I producers.py guard base r2 "$W/g/fix_precat.py" "$W/g/fix8.py" "$W/g/fix9.py"
  python3 -I producers.py score base r2 fix_precat fix8 fix9 > "$O/producers_score_fix9.txt" 2>&1
  python3 -I inventory.py guard "$W/g/fix9.py"
  SCORE=-v python3 -I score.py base r2 fix6 fix8 fix9 > "$O/score_fix9.txt" 2>&1
  for s in explore0 extra1 extra2 mix surv1 surv2; do
    python3 -I "$s.py" base r2 "$W/g/fix9.py" > "$O/${s}_fix9.txt" 2>&1
  done
  python3 -I pe15.py base r2 "$W/g/fix8.py" "$W/g/fix9.py" > "$O/pe15_final.txt" 2>&1
) >> "$L" 2>&1
echo "inventories done $(uptime)" >> "$L"
rm -rf "${W:?}/mut/m"
python3 -I "$W/mut/mutants3.py" "$G" "$W/mut/m" > "$W/mut/mutants_list.txt" 2>&1
echo "gen rc=$?" >> "$L"
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m" "$W/mut/out5" > "$W/mut/run5.log" 2>&1
echo "mutants rc=$? $(uptime)" >> "$L"
date >> "$L"
echo done >> "$L"
