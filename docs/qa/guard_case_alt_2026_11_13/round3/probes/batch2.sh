#!/usr/bin/env bash
# batch2.sh - round-3 fixer: inventory v2 (583 cells): twins, then guards base r2 fix, then score
set -u
W="${1:?usage: batch2.sh W}"
P="$W/probes"; O="$W/out"
cd "$P" || exit 2
uptime > "$O/batch2.load"
python3 -I inventory.py dump > "$O/inventory_v2_dump.log" 2>&1
python3 -I inventory.py twins > "$O/inventory_v2_twins.log" 2>&1
python3 -I inventory.py guard base r2 fix > "$O/inventory_v2_guards.log" 2>&1
SCORE=-v python3 -I score.py base r2 fix > "$O/score_v2.txt" 2>&1
uptime >> "$O/batch2.load"
echo done
