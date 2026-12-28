#!/usr/bin/env bash
# scripts/hooks/test_guard_review_precheck.sh -- WP-S3 seam (b): the reviewer-dispatch guard (unregistered hook).
# CLASS (11.4.289(C)(2)): gate-logic / unit; drives the real hook with real receipts sealed by the real module.
# Env GRP_UNDER_TEST=<hook path> lets the mutation suite point at a mutated copy. Run: bash <this file>
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="${GRP_UNDER_TEST:-$ROOT/scripts/hooks/guard-review-precheck.sh}"
PASS=0; FAIL=0
SBX="$(mktemp -d "${TMPDIR:-/tmp}/grptest.XXXXXX")" || exit 3
: "${SBX:?}"; trap 'case "$SBX" in */grptest.??????) rm -rf -- "${SBX:?}" ;; esac' EXIT
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL $1 (want $3 got $2)"; fi; }
H1="$(printf '%040d' 1)"; H2="$(printf '%040d' 2)"
seal_to() { python3 -I - "$ROOT/scripts/review/lib" "$1" "$2" "$3" <<'PY'
import sys, json
sys.path.insert(0, sys.argv[1]); import precheck_run as p
c = [p.res("trailers", sys.argv[3], "fixture")]
json.dump(p.seal({"schema": 1, "head": sys.argv[2], "base": "b" * 40, "protocol": "old", "checks": c, "result": p.overall(c)}), open(sys.argv[4], "w"))
PY
}
seal_to "$H1" PASS "$SBX/green.json"; seal_to "$H1" FAIL "$SBX/red.json"
run() { printf '%s' "$1" | "$HOOK" >"$SBX/o" 2>"$SBX/e"; RC=$?; ERR="$(cat "$SBX/e")"; }
disp() { python3 -I -c 'import json,sys; print(json.dumps({"tool_name":sys.argv[1],"tool_input":{"description":sys.argv[2],"prompt":sys.argv[3]}}))' "$@"; }
run "$(disp Agent "(T1/main - c - opus - high) code review of PR" "no receipt line")"; ok "G1 review dispatch without receipt line blocked" "$RC" 2
case "$ERR" in *"must carry the line 'PRECHECK-RECEIPT:"*) PASS=$((PASS+1)) ;; *) FAIL=$((FAIL+1)); echo "FAIL G1 message names the missing line (got: $ERR)" ;; esac
run "$(disp Agent "(T1/main - c - opus - high) code review of PR" "PRECHECK-RECEIPT: $SBX/green.json HEAD: $H1")"; ok "G2 review dispatch with green receipt allowed" "$RC" 0
run "$(disp Agent "(T1/main - c - opus - high) code review" "PRECHECK-RECEIPT: $SBX/green.json HEAD: $H2")"; ok "G3 receipt for another head blocked" "$RC" 2
run "$(disp Agent "(T1/main - c - opus - high) code review" "PRECHECK-RECEIPT: $SBX/red.json HEAD: $H1")"; ok "G4 red receipt blocked" "$RC" 2
run "$(disp Agent "(T1/main - c - opus - high) code review" "PRECHECK-RECEIPT: $SBX/none.json HEAD: $H1")"; ok "G5 absent receipt file blocked" "$RC" 2
run "$(disp Agent "(T1/main - c - sonnet - low) fix a typo" "no receipt line")"; ok "G6 non-review dispatch allowed (golden-FALSE)" "$RC" 0
run "$(disp Bash "code review" "x")"; ok "G7 other tool allowed" "$RC" 0
run "not json"; ok "G8 unparseable payload for unknown tool passes" "$RC" 0
PRECHECK_DISPATCH_BYPASS="no head reviewed" run "$(disp Agent "review notes" "no receipt line")"; ok "G9 audited bypass allowed" "$RC" 0
case "$ERR" in *"AUDITED BYPASS"*) PASS=$((PASS+1)) ;; *) FAIL=$((FAIL+1)); echo "FAIL G9 bypass not audited" ;; esac
echo "guard-review-precheck: pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
