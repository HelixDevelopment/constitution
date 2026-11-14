#!/usr/bin/env bash
# batch8.sh - round-3 fixer, after batch7: the case test gained one unit check (reviewer mutant RV12: an
# upper-case risky name in a for loop must turn the labels off) and a comment edit. Re-run, against the
# final test, the five variants that survived batch7 (R3M41, RV01, RV06, RV11, RV12), and RV02 with the
# system stage only (does C14 kill it without the unit stage?). Variants that batch7 killed stay killed:
# every check of the batch7 test is still in the final test. <= 2 processes at a time.
set -u
W="${1:?usage: batch8.sh W}"
R="$W/repo"; T="$R/scripts/hooks/test_guard_case_alternation.py"; O="$W/out"
L="$O/batch8.load"
{ sha256sum "$R/scripts/hooks/guard-destructive-paths.py" "$T"; date; uptime; } > "$L"
python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m" "$W/mut/out5b" R3M41 RV01 RV06 RV11 RV12 > "$W/mut/run5b.log" 2>&1
echo "survivors rc=$? $(uptime)" >> "$L"
CASEALT_STAGE=system python3 -I "$W/mut/run_mut.py" "$T" "$W/mut/m" "$W/mut/out5_rv02_system" RV02 \
  > "$W/mut/run5_rv02_system.log" 2>&1
echo "rv02 system rc=$? $(uptime)" >> "$L"
date >> "$L"
echo done >> "$L"
