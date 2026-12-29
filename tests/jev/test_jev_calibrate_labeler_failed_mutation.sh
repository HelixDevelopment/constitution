#!/usr/bin/env bash
# test_jev_calibrate_labeler_failed_mutation.sh — paired §1.1 mutations for the labeler-failed behaviour of jev-calibrate.sh.
# GATE-LOGIC (unit-class, §11.4.289(C)(2)). Each mutant is a copy of the script in a private scratch dir with ONE behaviour broken;
# (An error-count guard mutant was dropped as equivalent: every sampled row is labeled or counted as an error, so zero-labeled implies errors.)
# test_jev_calibrate_labeler_failed.sh (JEV_CALIBRATE_UNDER_TEST) must FAIL on it. A surviving mutant fails this test.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SRC="$REPO/scripts/jev"; TEST="$HERE/test_jev_calibrate_labeler_failed.sh"
W="$(mktemp -d)"; trap 'rm -rf "${W:?}"' EXIT
killed=0; survived=0
mutant() { # mutant <name> <sed-expr>
  local name="$1" expr="$2" d="$W/$1"
  mkdir -p "$d"; cp "$SRC"/*.sh "$d"/
  sed -i -e "$expr" "$d/jev-calibrate.sh"
  if cmp -s "$d/jev-calibrate.sh" "$SRC/jev-calibrate.sh"; then echo "MUTANT $name did not change the file"; survived=$((survived+1)); return; fi
  if JEV_CALIBRATE_UNDER_TEST="$d/jev-calibrate.sh" nice -n 15 bash "$TEST" >"$W/$name.out" 2>&1; then echo "SURVIVED $name"; survived=$((survived+1)); else echo "killed   $name"; killed=$((killed+1)); fi
}
# baseline must pass
JEV_CALIBRATE_UNDER_TEST="$SRC/jev-calibrate.sh" bash "$TEST" >"$W/base.out" 2>&1 || { echo "baseline FAILED"; tail -5 "$W/base.out"; exit 1; }
mutant exit_code_zero      's/exit 3; }/exit 0; }/'
mutant watermark_advances  's/SAMPLES_WM="\$(prev_wm)"   # not advanced.*/:/'
mutant partial_is_failure  's/\[ "\$LAB_OK" -eq 0 \] \&\& \[ "\$LAB_ERR" -gt 0 \]/[ "$LAB_ERR" -gt 0 ]/'
mutant cause_always_unavail 's/ERR_AUTH=\$((ERR_AUTH + 1)); fi/:; fi/'
mutant reason_not_rewritten 's/mv "\$TMPD\/frags.f" "\$TMPD\/frags.tsv"; mv "\$TMPD\/report.f" "\$TMPD\/report.tsv"/:/'
mutant result_stays_calibrated 's/_res=calibrated; \[ "\$LABELER_JSON" = "null" \] || _res=labeler-failed/_res=calibrated/'
mutant leaks_labeler_output 's/(alias \$ALIAS, source \$ALIAS_SOURCE)" >&2/(alias $ALIAS) $out" >\&2/'
mutant status_key_always   's/(if \$lf == null then {} else {labeler:\$lf} end)/{labeler:{cause:"x",errors:0,alias:"x"}}/'
echo "killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
