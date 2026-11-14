#!/usr/bin/env bash
# batch5.sh - round-3 fixer: producer-side inventory (twins, then base / r2 / pre-PE-13 fix / fix), then the
# consumer-side inventory v2 and the earlier probe sets on the final guard (each step <= 2 processes; sequential)
set -u
W="${1:?usage: batch5.sh W}"
P="$W/probes"; O="$W/out"
cp "$W/repo/scripts/hooks/guard-destructive-paths.py" "$W/g/fix8.py"
sha256sum "$W/g/fix8.py" > "$O/batch5.load"
uptime >> "$O/batch5.load"
python3 -I "$P/producers.py" twins >> "$O/batch5.load" 2>&1
python3 -I "$P/producers.py" guard base r2 "$W/g/fix_precat.py" "$W/g/fix8.py" >> "$O/batch5.load" 2>&1
python3 -I "$P/producers.py" score base r2 fix_precat fix8 > "$O/producers_score.txt" 2>&1
uptime >> "$O/batch5.load"
python3 -I "$P/inventory.py" guard "$W/g/fix8.py" >> "$O/batch5.load" 2>&1
SCORE=-v python3 -I "$P/score.py" base r2 fix6 fix8 > "$O/score_fix8.txt" 2>&1
for s in explore0 extra1 extra2 mix surv1 surv2; do
  python3 -I "$P/$s.py" base r2 "$W/g/fix8.py" > "$O/${s}_fix8.txt" 2>&1
done
uptime >> "$O/batch5.load"
echo done >> "$O/batch5.load"
