#!/bin/bash
# usage: suites.sh <tree> <outdir>
set -u
T="${1:?tree}"; O="${2:?out}"; mkdir -p "$O"
for s in test_guard_destructive_paths.sh test_guard_nul_regression.sh; do
  ( cd "$T" && bash "scripts/hooks/$s" ) > "$O/$s.log" 2>&1; echo "$s rc=$?" >> "$O/summary.txt"
done
for g in scripts/gates/cm_guard_class_p_not_overridable.sh scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh; do
  ( cd "$T" && bash "$g" ) > "$O/$(basename "$g").log" 2>&1; echo "$(basename "$g") rc=$?" >> "$O/summary.txt"
done
( cd "$T" && python3 -I scripts/hooks/spelling_battery_report.py ) > "$O/spelling.log" 2>&1; echo "spelling rc=$?" >> "$O/summary.txt"
