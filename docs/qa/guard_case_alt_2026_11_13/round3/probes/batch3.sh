#!/usr/bin/env bash
# batch3.sh - round-3 fixer: re-run the probe sets after the paren-pattern compound fix (inventory v2) (sequential; each set <= 2 guard processes)
set -u
W="${1:?usage: batch3.sh W}"
P="$W/probes"; O="$W/out"
cd "$P" || exit 2
uptime > "$O/batch3.load"
python3 -I inventory.py guard fix > "$O/inventory_run_fix6.log" 2>&1
cp "$O/inventory_fix.tsv" "$O/inventory_fix6.tsv"
SCORE=-v python3 -I score.py base r2 fix > "$O/score_fix6.txt" 2>&1
python3 -I explore0.py base r2 fix > "$O/explore0_fix6.txt" 2>&1
python3 -I extra1.py base r2 fix > "$O/extra1_fix6.txt" 2>&1
python3 -I extra2.py base r2 fix > "$O/extra2_fix6.txt" 2>&1
python3 -I mix.py base r2 fix > "$O/mix_fix6.txt" 2>&1
python3 -I surv1.py base r2 fix > "$O/surv1_fix6.txt" 2>&1
python3 -I surv2.py base r2 fix > "$O/surv2_fix6.txt" 2>&1
: > "$O/rv_sets_fix6.tsv"
for e in 1 2 3 4 5; do
  ( cd "$P/rv" && python3 -s -E "explore$e.py" base r2 fix ) | sed "s/^/explore$e\t/" >> "$O/rv_sets_fix6.tsv"
done
uptime >> "$O/batch3.load"
echo done
