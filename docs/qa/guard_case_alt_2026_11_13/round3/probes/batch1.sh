#!/usr/bin/env bash
# batch1.sh - round-3 fixer: re-run the probe sets on the final fix (sequential; each set <= 2 guard processes)
set -u
W="${1:?usage: batch1.sh W}"
P="$W/probes"; O="$W/out"
cd "$P" || exit 2
uptime > "$O/batch1.load"
python3 -I inventory.py guard fix > "$O/inventory_run_fix4.log" 2>&1
cp "$O/inventory_fix.tsv" "$O/inventory_fix4.tsv"
SCORE=-v python3 -I score.py base r2 fix > "$O/score_fix4.txt" 2>&1
python3 -I explore0.py base r2 fix > "$O/explore0_fix4.txt" 2>&1
python3 -I extra1.py base r2 fix > "$O/extra1_fix4.txt" 2>&1
python3 -I extra2.py base r2 fix > "$O/extra2_fix4.txt" 2>&1
python3 -I mix.py base r2 fix > "$O/mix_fix4.txt" 2>&1
python3 -I surv1.py base r2 fix > "$O/surv1_fix4.txt" 2>&1
python3 -I surv2.py base r2 fix > "$O/surv2_fix4.txt" 2>&1
: > "$O/rv_sets_fix4.tsv"
for e in 1 2 3 4 5; do
  ( cd "$P/rv" && python3 -s -E "explore$e.py" base r2 fix ) | sed "s/^/explore$e\t/" >> "$O/rv_sets_fix4.tsv"
done
uptime >> "$O/batch1.load"
echo done
