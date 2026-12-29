#!/usr/bin/env bash
# tests/pr/test_pr_precheck.sh -- WP-S3 engine seam: `pr_deliver.sh review` needs a GREEN mechanical receipt.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; provider replayed from fixtures, git side a real throwaway repo.
# The engine runs the real scripts/review/precheck.sh for the PR's own base and head; nothing hand-makes a receipt
# except P12, which plants a forged one to prove the engine does not trust a file it did not write.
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
posted() { if pt_called gh 'pr review' || pt_called gh 'pr comment'; then echo 1; else echo 0; fi; }
RECDIR="$(git -C "$PT_WORK" rev-parse --git-common-dir)"; case "$RECDIR" in /*) ;; *) RECDIR="$PT_WORK/$RECDIR" ;; esac
RECDIR="$RECDIR/precheck-receipts"
review() { verdict_file "$(head_of)" "$PT_SBX/v.txt"; pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one; }
commit_as() { git -C "$PT_WORK" add -A; git -C "$PT_WORK" commit -q -m "$1"; }

printf 'review me\n1\n2\n3\n4\n' >"$PT_WORK/rev.txt"
pt_run create --task PC1 --roadmap-item PC1 --message "PC1: review"
pt_ok "P0 create made the engine commit" "$PT_RC" 0
# P1 (review F1) the documented path create -> review works: the ENGINE's own commit (Roadmap-Item, no
# Co-Authored-By) is GREEN because the engine runs the check itself against the PR's own base
review
pt_ok "P1 engine commit passes its own precheck (exit 4 = only the 2-review quorum is unmet)" "$PT_RC" 4
pt_has "P1 precheck line" "$PT_OUT" "PRECHECK: green for"
pt_has "P1 the review landed" "$PT_OUT" "REVIEW: reviewer-one PASS on"

# P14 (review N3) the size limit is a config key the engine passes on: a limit of 1 line refuses this head, naming size
printf 'precheck_size_target=1\n' >>"$PT_CFG"
: >"$PT_SBX/requests.log"
review
pt_ok "P14 a configured size target of 1 refuses (exit refused)" "$PT_RC" 3
pt_has "P14 names the size check" "$PT_OUT" "size"
pt_lacks "P14 the hint no longer sends a size failure to the commit exceptions" "$PT_OUT" "record an exception for an old commit"
sed -i '/^precheck_size_target=/d' "$PT_CFG"
printf 'precheck_size_target=lots\n' >>"$PT_CFG"; pt_run config; pt_ok "P14b a non-numeric size target is refused by the config reader" "$PT_RC" 6
sed -i '/^precheck_size_target=/d' "$PT_CFG"
# P15 (review N4) a failed fetch is BLIND: the engine will not trust a local tracking ref it could not refresh
mv "$PT_SBX/remote.git" "$PT_SBX/remote.git.away"
review
pt_ok "P15 failed fetch refuses" "$PT_RC" 3
pt_has "P15 reason is blind:fetch_failed" "$PT_OUT" "REASON: precheck_blind:fetch_failed"
mv "$PT_SBX/remote.git.away" "$PT_SBX/remote.git"

# P2 a later commit without the trailer -> RED, refused, nothing posted
: >"$PT_SBX/requests.log"
printf 'more\n' >>"$PT_WORK/rev.txt"; commit_as "no trailer here"; BAD="$(head_of)"
review
pt_ok "P2 exit refused" "$PT_RC" 3
pt_has "P2 reason" "$PT_OUT" "REASON: precheck_red"
pt_has "P2 names the failing check" "$PT_OUT" "trailers"
pt_ok "P2 nothing was posted" "$(posted)" 0
# P12 a forged GREEN receipt planted in the receipt directory does not help: the engine overwrites it by running
python3 -I - "$PT_ROOT/scripts/review/lib" "$BAD" "$RECDIR/$BAD.json" <<'PY'
import sys, os
sys.path.insert(0, sys.argv[1])
import precheck_run as p
os.makedirs(os.path.dirname(sys.argv[3]), exist_ok=True)
import json
checks = [p.res("trailers", "PASS", "forged")]
json.dump(p.new_receipt(sys.argv[2], "b" * 40, "c" * 40, 1, "old", checks, []), open(sys.argv[3], "w"))
PY
review
pt_ok "P12 a planted green receipt is ignored, exit refused" "$PT_RC" 3
pt_has "P12 still RED" "$PT_OUT" "REASON: precheck_red"
# P3 (review F3) the unfixable old commit: a tracked per-commit exception with a reason makes the head GREEN again
printf '%s\ttrailers\tfixture: the commit predates the trailer rule\n' "$BAD" >"$PT_WORK/config_exc.tsv"
mkdir -p "$PT_WORK/config"; mv "$PT_WORK/config_exc.tsv" "$PT_WORK/config/precheck_commit_exceptions.tsv"
commit_as $'record the exception\n\nRoadmap-Item: PC1'
review
pt_ok "P3 a recorded exception passes the precheck (exit 4 = quorum only)" "$PT_RC" 4
pt_has "P3 the exception is announced" "$PT_OUT" "exceptions applied"
# P4 an exception row without a reason is refused as BLIND, never silently applied
printf '%s\ttrailers\t\n' "$BAD" >"$PT_WORK/config/precheck_commit_exceptions.tsv"
commit_as $'break the exception\n\nRoadmap-Item: PC1'
review
pt_ok "P4 exception without reason refused" "$PT_RC" 3
pt_has "P4 reason is blind" "$PT_OUT" "REASON: precheck_blind"
# P4b an exception for a check outside the immutable-history set (size) is refused as well
printf '%s\tsize\tnice try\n' "$BAD" >"$PT_WORK/config/precheck_commit_exceptions.tsv"
commit_as $'wrong check\n\nRoadmap-Item: PC1'
review
pt_ok "P4b exception for a non-excusable check refused" "$PT_RC" 3
git -C "$PT_WORK" rm -q -f config/precheck_commit_exceptions.tsv; commit_as $'drop exceptions\n\nRoadmap-Item: PC1'

# P5 (review F2) an empty range is BLIND, never green: head equals the base
git -C "$PT_WORK" checkout -q -B main origin/main 2>/dev/null || git -C "$PT_WORK" checkout -q main
verdict_file "$(head_of)" "$PT_SBX/v.txt"
: >"$PT_SBX/requests.log"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P5 empty range refused" "$PT_RC" 3
pt_has "P5 reason names the empty range" "$PT_OUT" "blind_empty_range"
pt_ok "P5 nothing was posted" "$(posted)" 0
git -C "$PT_WORK" checkout -q task/PC1 2>/dev/null || git -C "$PT_WORK" checkout -q -
# P13 the config command shows both keys
pt_run config
pt_has "P13 config prints precheck_required" "$PT_OUT" "precheck_required=on"
pt_has "P13 config prints precheck_receipt_dir" "$PT_OUT" "precheck_receipt_dir="

# P6 (review F4) the gate OFF must not break recover: a skipped gate is an EVENT on the current state
sed -i 's/^precheck_required=on$/precheck_required=off/' "$PT_CFG"
rm -f "$PT_SBX/v.txt"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_has "P6 the skip is announced" "$PT_OUT" "PRECHECK: skipped (precheck_required=off)"
pt_has "P6 the skip is journalled as an event" "$(cat "$PT_JOURNAL_DIR/PC1.jsonl")" "precheck_required_off"
pt_run recover --task PC1
pt_lacks "P6 recover does not meet an unknown state" "$PT_OUT" "unknown state"
pt_ok "P6 recover is not exit 5" "$([ "$PT_RC" -eq 5 ] && echo 5 || echo ok)" ok
# P6b a dry run with the gate off journals nothing
LINES_BEFORE="$(wc -l <"$PT_JOURNAL_DIR/PC1.jsonl")"
verdict_file "$(head_of)" "$PT_SBX/v.txt"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one --dry-run
pt_ok "P6b dry run with the gate off wrote no journal line" "$(wc -l <"$PT_JOURNAL_DIR/PC1.jsonl")" "$LINES_BEFORE"
pt_run recover --task PC1
pt_lacks "P6b recover after a dry run meets no unknown state" "$PT_OUT" "unknown state"
# P7 control needle: with the gate off a RED head is let through (the documented rollback)
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_lacks "P7 no refusal with the gate off" "$PT_OUT" "REASON: precheck"
# P8 a key outside the closed set is refused by the strict config reader
sed -i 's/^precheck_required=off$/precheck_required=maybe/' "$PT_CFG"
pt_run config
pt_ok "P8 config refuses a non-boolean" "$PT_RC" 6

# P9 the DEFAULT is on: a delivery.conf that never mentions the key still runs the check (a RED head is refused)
pt_base_conf; sed -i '/^precheck_required=/d' "$PT_CFG"
git -C "$PT_WORK" reset -q --hard "$BAD" 2>/dev/null
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
verdict_file "$(head_of)" "$PT_SBX/v.txt"
pt_run review --task PC1 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "P9 default-on exit refused" "$PT_RC" 3
pt_has "P9 default-on reason" "$PT_OUT" "REASON: precheck_red"

pt_done "test_pr_precheck"
