#!/usr/bin/env bash
# tests/pr/test_pr_precheck.sh -- WP-S3 engine seam: `pr_deliver.sh review` needs a GREEN mechanical receipt.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; provider replayed from fixtures, git side a real throwaway repo.
# The receipts are produced by the real scripts/review/precheck_run.py `seal` (never typed by hand); the
# engine verifies them through the real scripts/review/precheck.sh verify path.
# Run: bash tests/pr/test_pr_precheck.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
sed -i 's/^precheck_required=off$/precheck_required=on/' "$PT_CFG"
pt_repo
pt_scenario_file gh_lifecycle
head_of() { git -C "$PT_WORK" rev-parse HEAD; }
verdict_file() { { printf 'VERDICT: PASS\nHEAD: %s\nREVIEWER: reviewer-one\nSUBSTRATE: opus-xhigh\nFINDINGS: 0\n---\n' "$1"; } >"$2"; }
RECDIR="$(git -C "$PT_WORK" rev-parse --git-common-dir)"; case "$RECDIR" in /*) ;; *) RECDIR="$PT_WORK/$RECDIR" ;; esac
RECDIR="$RECDIR/precheck-receipts"
# mkreceipt HEAD RESULT_OF_FIRST_CHECK : a receipt sealed by the real module
mkreceipt() { # mkreceipt HEAD CHECKRESULT [OUTFILE]
  mkdir -p "$RECDIR"
  python3 -I - "$PT_ROOT/scripts/review/lib" "$1" "$2" "${3:-$RECDIR/$1.json}" <<'PY'
import sys, json
sys.path.insert(0, sys.argv[1])
import precheck_run as p
checks = [p.res("trailers", sys.argv[3], "fixture")]
rec = p.seal({"schema": 1, "head": sys.argv[2], "base": "b" * 40, "protocol": "old", "checks": checks, "result": p.overall(checks)})
json.dump(rec, open(sys.argv[4], "w"))
PY
}

printf 'review me\n' >"$PT_WORK/rev.txt"
pt_run create --task PC1 --roadmap-item PC1 --message "PC1: review"
H="$(head_of)"; verdict_file "$H" "$PT_SBX/v.txt"

# P1 no receipt -> refused, nothing posted
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P1 exit refused" "$PT_RC" 3
pt_has "P1 reason" "$PT_OUT" "REASON: precheck_receipt_absent:${H:0:12}"
pt_ok "P1 nothing was posted to the provider" "$(pt_called gh 'pr review' && echo 1 || echo 0)$(pt_called gh 'pr comment' && echo 1 || echo 0)" 00
# P2 a RED receipt -> refused
mkreceipt "$H" FAIL
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P2 exit refused" "$PT_RC" 3
pt_has "P2 reason" "$PT_OUT" "REASON: precheck_red:RED"
# P3 a GREEN receipt for ANOTHER head -> refused (the file is for the right name but the wrong content)
mkreceipt "$(printf '%040d' 7)" PASS "$RECDIR/$H.json"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P3 exit refused" "$PT_RC" 3
pt_has "P3 reason" "$PT_OUT" "REASON: receipt_head_mismatch"
# P4 an edited receipt (result flipped without re-sealing) -> refused
mkreceipt "$H" FAIL; sed -i 's/"result": "RED"/"result": "GREEN"/; s/"result":"RED"/"result":"GREEN"/' "$RECDIR/$H.json"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P4 exit refused" "$PT_RC" 3
pt_has "P4 reason" "$PT_OUT" "REASON: receipt_invalid:sha256"
# P5 garbage receipt -> refused, not a crash and not a pass
printf 'garbage' >"$RECDIR/$H.json"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P5 exit refused" "$PT_RC" 3
pt_has "P5 reason" "$PT_OUT" "REASON: receipt_unreadable"
# P6 a GREEN receipt for this head -> the normal flow proceeds (the review is read back)
mkreceipt "$H" PASS
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_has "P6 precheck line" "$PT_OUT" "PRECHECK: receipt green for ${H:0:12}"
pt_has "P6 the review landed" "$PT_OUT" "REVIEW: reviewer-one PASS on"
# P7 control needle: the same green flow with the gate OFF journals the skip and needs no receipt
rm -f "$RECDIR/$H.json"; sed -i 's/^precheck_required=on$/precheck_required=off/' "$PT_CFG"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_lacks "P7 no refusal with the gate off" "$PT_OUT" "precheck_receipt_absent"
pt_has "P7 the skip is journalled" "$(cat "$PT_JOURNAL_DIR/PC1.jsonl")" "precheck_required_off"
# P8 a key outside the closed set is refused by the strict config reader
sed -i 's/^precheck_required=off$/precheck_required=maybe/' "$PT_CFG"
pt_run config
pt_ok "P8 config refuses a non-boolean" "$PT_RC" 6

# P9 the DEFAULT is on: a delivery.conf that never mentions the key still refuses a review without a receipt
pt_base_conf; sed -i '/^precheck_required=/d' "$PT_CFG"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P9 default-on exit refused" "$PT_RC" 3
pt_has "P9 default-on reason" "$PT_OUT" "REASON: precheck_receipt_absent"

pt_done "test_pr_precheck"
