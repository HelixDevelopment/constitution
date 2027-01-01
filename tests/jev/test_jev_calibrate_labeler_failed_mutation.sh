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
mutant() { # mutant <name> <sed-expr> [file, default jev-calibrate.sh]
  local name="$1" expr="$2" f="${3:-jev-calibrate.sh}" d="$W/$1"
  mkdir -p "$d"; cp "$SRC"/*.sh "$d"/
  sed -i -e "$expr" "$d/$f"
  if cmp -s "$d/$f" "$SRC/$f"; then echo "MUTANT $name did not change the file"; survived=$((survived+1)); return; fi
  if JEV_CALIBRATE_UNDER_TEST="$d/jev-calibrate.sh" nice -n 15 bash "$TEST" >"$W/$name.out" 2>&1; then echo "SURVIVED $name"; survived=$((survived+1)); else echo "killed   $name"; killed=$((killed+1)); fi
}
# baseline must pass
JEV_CALIBRATE_UNDER_TEST="$SRC/jev-calibrate.sh" bash "$TEST" >"$W/base.out" 2>&1 || { echo "baseline FAILED"; tail -5 "$W/base.out"; exit 1; }
mutant exit_code_zero      's/exit 3; }/exit 0; }/'
mutant watermark_advances  's/SAMPLES_WM="\$(prev_wm)"; INPUTS_FP="\$PREV_FP"/INPUTS_FP="$PREV_FP"/'
mutant partial_is_failure  's/\[ "\$LAB_OK" -eq 0 \] \&\& \[ "\$LAB_ERR" -gt 0 \]/[ "$LAB_ERR" -gt 0 ]/'
mutant cause_always_unavail 's/ERR_AUTH=\$((ERR_AUTH + 1)); fi/:; fi/'
mutant reason_not_rewritten 's/mv "\$TMPD\/frags.f" "\$TMPD\/frags.tsv"; mv "\$TMPD\/report.f" "\$TMPD\/report.tsv"/:/'
mutant result_stays_calibrated 's/_res=calibrated; \[ "\$LABELER_JSON" = "null" \] || _res=labeler-failed/_res=calibrated/'
mutant leaks_labeler_output 's/(alias \$ALIAS, source \$ALIAS_SOURCE)" >&2/(alias $ALIAS) $out" >\&2/'
mutant status_key_always   's/(if \$lf == null then {} else {labeler:\$lf} end)/{labeler:{cause:"x",errors:0,alias:"x"}}/'
mutant fingerprint_recorded 's/SAMPLES_WM="\$(prev_wm)"; INPUTS_FP="\$PREV_FP"/SAMPLES_WM="$(prev_wm)"/'
mutant retention_off       's/\[ "\$THR_FP" = "\${INPUTS_FP:-}" \]/[ 0 = 1 ]/'
mutant always_retain       's/if \[ -n "\$THR_FP" \] \&\& \[ "\$THR_FP" != "unknown" \] \&\& \[ "\$THR_FP" = "\${INPUTS_FP:-}" \] \&\& retainable; then/if true; then/'
mutant demote_rewrites    's/elif ! any_promoted; then/elif [ 0 = 1 ]; then/'
mutant last_type_only      's/LAB_OK=\$((LAB_OK + n_labeled)); LAB_ERR=\$((LAB_ERR + n_errors))/LAB_OK=$n_labeled; LAB_ERR=$n_errors/'
mutant alias_dropped       's/--arg a "\$ALIAS" .{cause:\$c/--arg a "x" '"'"'{cause:$c/'
mutant classify_broad      's/credentials? (are |is )?(expired|invalid|rejected)/credential/'
mutant classify_head_only  's/tail -c 2000 "\$TMPD\/label.all"/true/'
mutant n1_demoted_only      's/elif ! any_promoted; then/elif [ -z "$DEMOTED" ]; then/'
mutant n1_endpoint_blind    's/\[\.per_type, (\.per_endpoint \/\/ {} | \.\[\])\]/[.per_type]/'
mutant n1c_fp_not_carried   's/^THR_FP="\$(jq -r .*$/THR_FP="$(jq -r ".inputs_fingerprint \/\/ \\"\\"" "$STATUS" 2>\/dev\/null || true)"/'
mutant n2_not_retainable    's/ && retainable; then/; then/'
mutant n4_no_oauth          's/authentication_error|oauth token (has )?(been )?(revoked|expired)|token (has )?(been )?revoked|(please )?log ?in again|//'
mutant r1_unknown_origin    's/^if \[ -z "\$THR_FP" \] \&\& .*$/:/'
mutant r2_entry_shape       's/ and (\[\.per_type\[\] | type == "object"\] | all)//'
mutant r3_oauth_has_expired 's/oauth token (has )?(been )?(revoked|expired)/oauth token (has been )?(revoked|expired)/'
mutant cause_any_auth      's/\$((ERR_AUTH \* 2)) -ge "\$LAB_ERR"/"$ERR_AUTH" -ge 1/'
mutant banner_no_result    's/ - result labeler-failed (cause/ - x (cause/' jev-banner.sh
mutant report_no_result    's/ - result labeler-failed (cause/ - x (cause/' jev-report.sh
mutant status_no_cause     's/{labeler_cause: (.labeler.cause \/\/ null)}/{}/' jev-status.sh
echo "killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
