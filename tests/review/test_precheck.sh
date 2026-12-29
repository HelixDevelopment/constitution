#!/usr/bin/env bash
# shellcheck disable=SC2016 # literal single-quoted fixture script text, not expansions
# tests/review/test_precheck.sh -- WP-S3: the mechanical pre-review check (scripts/review/precheck.sh).
# CLASS (11.4.289(C)(2)): gate-logic / unit test. Every scenario builds a throwaway git repository
# and drives the REAL precheck.sh through its real invocation path; no stand-in answers for the tool.
# Proves: 18 seeded defects (D01-D18) are each RED, the clean twin of each is GREEN, a missing instrument or an
# empty range is BLIND (exit 2, never green; D19 and E-cases), a receipt for another head / an edited receipt /
# a BLIND receipt / a result that does not follow from its checks is refused. Round 2: range = merge-base..head,
# consumer rows, per-commit exceptions, -z paths, tool-bound receipts.
# Env: PC_UNDER_TEST=<dir holding scripts/review> (the mutation suite points it at a mutated copy).
# Run: bash tests/review/test_precheck.sh        Exit 0 all pass / 1 any FAIL.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PC="${PC_UNDER_TEST:-$ROOT}/scripts/review/precheck.sh"
PASS=0; FAIL=0
SBX="$(mktemp -d "${TMPDIR:-/tmp}/pctest.XXXXXX")" || exit 3
: "${SBX:?}"
trap 'case "$SBX" in */pctest.??????) rm -rf -- "${SBX:?}" ;; esac' EXIT

ok()  { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL $1 (want $3 got $2)"; fi; }
has() { case "$2" in *"$3"*) PASS=$((PASS+1)) ;; *) FAIL=$((FAIL+1)); echo "FAIL $1 (missing: $3)"; echo "  out: $2" | head -c 600 ;; esac; }

TRAIL=$'\n\nRoadmap-Item: T-1\nCo-Authored-By: Test <t@example.invalid>'
N=0
# fresh REPO with base commit; sets REPO, BASE
newrepo() {
  N=$((N+1)); REPO="$SBX/r$N"; mkdir -p "$REPO/docs" "$REPO/config" "$REPO/tests"
  git init -q -b main "$REPO"; git -C "$REPO" config user.email t@example.invalid; git -C "$REPO" config user.name t
  printf '# R\n\n[guide](docs/guide.md)\n' >"$REPO/README.md"
  printf '| Revision | 1 |\n|---|---|\n\nguide\n' >"$REPO/docs/guide.md"
  printf '| Revision | 5 |\n|---|---|\n\nother\n' >"$REPO/docs/other.md"
  printf 'tests/old_test.sh\tsh\tentry\n' >"$REPO/config/full_suite_manifest.tsv"
  printf 'tests/*test_*.py\tconfig/full_suite_manifest.tsv\ta new test needs its row\n' >"$REPO/config/precheck_shared_rows.tsv"
  git -C "$REPO" add -A; git -C "$REPO" commit -q -m base; BASE="$(git -C "$REPO" rev-parse HEAD)"
}
commit() { git -C "$REPO" add -A; git -C "$REPO" commit -q -m "$1"; }
clean_change() { printf 'change %s\n' "$RANDOM" >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"; commit "ok$TRAIL"; }
# run precheck: sets RC OUT
pc() { OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack off "$@" 2>&1)"; RC=$?; }
expect_red()   { pc "${@:3}"; ok "$1 exit" "$RC" 1; has "$1 names the check" "$OUT" "$2"; }
expect_green() { pc "$@"; ok "clean twin exit" "$RC" 0; has "clean twin result" "$OUT" "RESULT: GREEN"; }

# ---- 0 the baseline clean change is GREEN -----------------------------------------------------------
newrepo; clean_change; expect_green
# ---- 1..4 trailers ---------------------------------------------------------------------------------
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"; commit "no trailer"
expect_red "D01 no Roadmap-Item" "FAIL  trailers" 
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'blank between\n\nRoadmap-Item: T-1\n\nCo-Authored-By: Test <t@example.invalid>'
expect_red "D02 blank line between trailers" "directly above"
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'wrong order\n\nCo-Authored-By: Test <t@example.invalid>\nRoadmap-Item: T-1'
expect_red "D03 Co-Authored-By above Roadmap-Item" "Co-Authored-By is above"
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'no coauthor\n\nRoadmap-Item: T-1'
expect_green  # D04 (round 2): no Co-Authored-By is fine -- the engine's own commits carry only Roadmap-Item
newrepo; clean_change; printf 'y\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "second without trailer"
expect_red "D05 second commit lacks trailer" "no Roadmap-Item"
newrepo; clean_change; printf 'y\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "second ok$TRAIL"; expect_green
# ---- 6..7 revision headers -------------------------------------------------------------------------
newrepo; printf 'edit\n' >>"$REPO/docs/guide.md"; commit "doc edit, revision kept$TRAIL"
expect_red "D06 revision unchanged" "Revision unchanged"
newrepo; clean_change; printf 'edit\n' >>"$REPO/docs/other.md"; commit "second doc kept$TRAIL"
expect_red "D07 second doc revision unchanged" "docs/other.md"
# ---- 8..10 stated counts ---------------------------------------------------------------------------
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'counts\n\nStated-Files: 3'"$TRAIL"; expect_red "D08 stated files wrong" "Stated-Files stated 3 real 1"
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'counts\n\nStated-Commits: 4'"$TRAIL"; expect_red "D09 stated commits wrong" "Stated-Commits stated 4 real 1"
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'counts\n\nStated-Files: 1\nStated-Commits: 1'"$TRAIL"; expect_green
# ---- 11..12 README reachability --------------------------------------------------------------------
newrepo; clean_change; printf 'orphan\n' >"$REPO/docs/orphan.md"; commit "orphan$TRAIL"
expect_red "D10 new doc not reachable from README" "orphans: docs/orphan.md"
newrepo; clean_change; printf 'a\n[b](b.md)\n' >"$REPO/docs/a.md"; printf 'b\n' >"$REPO/docs/b.md"; commit "two orphans$TRAIL"
expect_red "D11 doc linked only from another orphan" "docs/b.md"
newrepo; clean_change; printf 'new\n' >"$REPO/docs/new.md"; printf '[new](new.md)\n' >>"$REPO/docs/guide.md"
sed -i 's/^| Revision | 2 |/| Revision | 3 |/' "$REPO/docs/guide.md"; commit "linked doc$TRAIL"; expect_green
# ---- 13..14 shared rows ----------------------------------------------------------------------------
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.py"; commit "new test$TRAIL"
expect_red "D12 new test without manifest row" "tests/test_new.py: no row"
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.py"; printf 'tests/test_new.py\tsh\tentry\n' >>"$REPO/config/full_suite_manifest.tsv"; commit "new test with row$TRAIL"; expect_green
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.py"; rm "$REPO/config/full_suite_manifest.tsv"; commit "row file removed$TRAIL"
expect_red "D13 manifest file absent" "row file config/full_suite_manifest.tsv absent"
# ---- 15 size ---------------------------------------------------------------------------------------
newrepo; clean_change; seq 1 50 >"$REPO/docs/big.txt"; commit "big$TRAIL"
expect_red "D14 over size target" "changed lines" --size-target 10
newrepo; clean_change; seq 1 50 >"$REPO/docs/big.txt"; commit "twin ignored$TRAIL"; printf 'p\n' >"$REPO/docs/x.pdf"; expect_green
# ---- 16..19 protocol v3 files ----------------------------------------------------------------------
newrepo; clean_change; expect_red "D15 v3 path not given" "path_not_given" --protocol v3
newrepo; clean_change; expect_red "D16 v3 class inventory absent" "absent:docs/qa/ci.md" --protocol v3 --class-inventory docs/qa/ci.md --scope-manifest docs/qa/sm.md
newrepo; clean_change; mkdir -p "$REPO/docs/qa"; printf 'ci\n' >"$REPO/docs/qa/ci.md"; commit "ci only$TRAIL"
expect_red "D17 v3 scope manifest absent" "absent:docs/qa/sm.md" --protocol v3 --class-inventory docs/qa/ci.md --scope-manifest docs/qa/sm.md
newrepo; clean_change; mkdir -p "$REPO/review"; printf 'sm\n' >"$REPO/review/sm.md"; printf 'ci\n' >"$REPO/review/ci.md"
commit "both$TRAIL"; expect_green --protocol v3 --class-inventory review/ci.md --scope-manifest review/sm.md
# the old protocol never demands them, and says SKIP not PASS
newrepo; clean_change; pc; has "old protocol skip reason" "$OUT" "SKIP  class_inventory"; has "old protocol skip names protocol" "$OUT" "protocol_old"
# ---- 20 receipt contents and written location ------------------------------------------------------
newrepo; clean_change; pc; REC="$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json"
ok "R1 receipt file exists" "$([ -f "$REC" ] && echo y || echo n)" y
has "R1 receipt head" "$(cat "$REC")" "\"head\": \"$(git -C "$REPO" rev-parse HEAD)\""
HEADSHA="$(git -C "$REPO" rev-parse HEAD)"
"$PC" verify --receipt "$REC" --head "$HEADSHA" >/dev/null; ok "R2 verify own head" "$?" 0
OUTV="$("$PC" verify --receipt "$REC" --head "$BASE" 2>&1)"; ok "R3 receipt for another head refused" "$?" 1; has "R3 reason" "$OUTV" "receipt_head_mismatch"
sed 's/"result": "GREEN"/"result": "RED"/' "$REC" >"$SBX/edited.json"
OUTV="$("$PC" verify --receipt "$SBX/edited.json" --head "$HEADSHA" 2>&1)"; ok "R4 edited receipt refused" "$?" 1; has "R4 reason" "$OUTV" "receipt_invalid:sha256"
# forger recomputes sha256 but leaves a FAIL check while claiming GREEN
python3 -I - "$REC" "$SBX/forged.json" <<'PY'
import json,sys,hashlib
sys.path.insert(0,"scripts/review/lib")
r=json.load(open(sys.argv[1])); r["checks"][0]["result"]="FAIL"
b={k:v for k,v in r.items() if k!="sha256"}
r["sha256"]=hashlib.sha256(json.dumps(b,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode()).hexdigest()
json.dump(r,open(sys.argv[2],"w"))
PY
OUTV="$("$PC" verify --receipt "$SBX/forged.json" --head "$HEADSHA" 2>&1)"; ok "R5 GREEN claimed over a FAIL check refused" "$?" 1; has "R5 reason" "$OUTV" "result_not_derived_from_checks"
"$PC" verify --receipt "$SBX/nonexistent.json" --head "$HEADSHA" >/dev/null 2>&1; ok "R6 absent receipt is exit 2" "$?" 2
printf 'not json' >"$SBX/garbage.json"; "$PC" verify --receipt "$SBX/garbage.json" --head "$HEADSHA" >/dev/null 2>&1; ok "R7 unreadable receipt is exit 2" "$?" 2
# a RED run still writes a receipt, and the engine seam must refuse it
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; commit "red"; pc; ok "R8 red run exit" "$RC" 1
REC="$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json"; OUTV="$("$PC" verify --receipt "$REC" --head "$(git -C "$REPO" rev-parse HEAD)" 2>&1)"; ok "R8 red receipt refused" "$?" 1; has "R8 reason" "$OUTV" "precheck_red:RED"
# R9 (review F5) a BLIND receipt is refused by the verifier (a BLIND-is-green mutant must not survive)
newrepo; clean_change; HEADSHA="$(git -C "$REPO" rev-parse HEAD)"
python3 -I - "$(dirname "$PC")/lib" "$HEADSHA" "$BASE" "$SBX/blind.json" <<'PY'
import sys, json
sys.path.insert(0, sys.argv[1])
import precheck_run as p
checks = [p.res("size", "PASS", "x"), p.res("shellcheck_pack", "BLIND", "pack_exit_9")]
json.dump(p.new_receipt(sys.argv[2], sys.argv[3], sys.argv[3], 1, "old", checks, []), open(sys.argv[4], "w"))
PY
OUTV="$("$PC" verify --receipt "$SBX/blind.json" --head "$HEADSHA" 2>&1)"; ok "R9 BLIND receipt refused" "$?" 1; has "R9 reason" "$OUTV" "precheck_red:BLIND"
# R10 a receipt written by another version of the tool is refused
pc; REC="$SBX/rc$N/$HEADSHA.json"
python3 -I - "$REC" "$SBX/oldtool.json" <<'PY'
import json, sys, hashlib
r = json.load(open(sys.argv[1])); r["tool"] = "0" * 64
b = {k: v for k, v in r.items() if k != "sha256"}
r["sha256"] = hashlib.sha256(json.dumps(b, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()).hexdigest()
json.dump(r, open(sys.argv[2], "w"))
PY
OUTV="$("$PC" verify --receipt "$SBX/oldtool.json" --head "$HEADSHA" 2>&1)"; ok "R10 receipt of another tool version refused" "$?" 1; has "R10 reason" "$OUTV" "receipt_invalid:tool_changed"
# R11 a receipt for another range (merge base) is refused when the verifier is told the base
"$PC" verify --receipt "$REC" --head "$HEADSHA" --repo "$REPO" --base "$BASE" >/dev/null 2>&1; ok "R11 right base accepted" "$?" 0
git -C "$REPO" checkout -q -b other "$BASE"; printf 'o\n' >"$REPO/docs/o.txt"; git -C "$REPO" add -A; git -C "$REPO" commit -q -m o; OTHERBASE="$(git -C "$REPO" rev-parse HEAD)"; git -C "$REPO" checkout -q main 2>/dev/null || git -C "$REPO" checkout -q "$HEADSHA"
git -C "$REPO" merge-base "$OTHERBASE" "$HEADSHA" >/dev/null; OUTV="$("$PC" verify --receipt "$REC" --head "$HEADSHA" --repo "$REPO" --base "$HEADSHA" 2>&1)"; ok "R11 base that is the head is refused" "$?" 1; has "R11 reason" "$OUTV" "merge_base_differs"
"$PC" verify --receipt "$REC" --head "$HEADSHA" --base "$BASE" >/dev/null 2>&1; ok "R11b --base without --repo is a usage error" "$?" 2
# ---- 21 shellcheck pack ------------------------------------------------------------------------------
# D19 (always runs): a missing shellcheck is BLIND exit 2, never green. The PATH holds the tools the check
# itself needs and no shellcheck, so the result does not depend on this host having one.
mkdir -p "$SBX/nosc"; for t in git python3 sh sed awk grep cat mktemp rm mkdir dirname basename env readlink; do p="$(command -v "$t" 2>/dev/null)"; [ -n "$p" ] && ln -sf "$p" "$SBX/nosc/$t"; done
newrepo; clean_change; printf '#!/bin/sh\nx="$1"\n' >"$REPO/docs/good.sh"; commit "a shell file$TRAIL"
OUT="$(PATH="$SBX/nosc" "$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
ok "D19 missing shellcheck is BLIND exit 2" "$RC" 2; has "D19 reason" "$OUT" "shellcheck_not_found"
# F9 (always runs): a pack that says BLIND inside a non-zero exit is reported BLIND, not FAIL. A fake shellcheck and
# a fake pack builder under a scratch tool root make this independent of the host (the mapping is what is tested).
FR="$SBX/fakeroot"; mkdir -p "$FR/scripts/fastcycle/review" "$FR/bin"; cp -a "$(dirname "$PC")" "$FR/scripts/review"
printf '#!/bin/sh\nexit 0\n' >"$FR/bin/shellcheck"; chmod +x "$FR/bin/shellcheck"
printf '#!/bin/sh\necho "BLIND (fails closed): no hard memory cap is available"\nexit 1\n' >"$FR/scripts/fastcycle/review/precheck_pack_build.sh"; chmod +x "$FR/scripts/fastcycle/review/precheck_pack_build.sh"
OUT="$(PATH="$FR/bin:$PATH" "$FR/scripts/review/precheck.sh" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
ok "F9 a BLIND pack is exit 2" "$RC" 2; has "F9 reported as BLIND" "$OUT" "BLIND shellcheck_pack"; has "F9 detail carries the pack's words" "$OUT" "no hard memory cap"
printf '#!/bin/sh\necho "some finding"\nexit 1\n' >"$FR/scripts/fastcycle/review/precheck_pack_build.sh"
OUT="$(PATH="$FR/bin:$PATH" "$FR/scripts/review/precheck.sh" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
ok "F9 control: a plain pack failure stays FAIL, exit 1" "$RC" 1; has "F9 control FAIL" "$OUT" "FAIL  shellcheck_pack"
# real shellcheck + real pack: only where the host can really run it (shellcheck AND a user systemd scope for the memory cap)
if [ "${PC_SKIP_PACK:-0}" = 1 ]; then
  echo "SKIP real pack scenarios: PC_SKIP_PACK=1 (mutation suite, reason pack_not_under_mutation)"
elif ! command -v shellcheck >/dev/null 2>&1; then
  echo "SKIP real pack scenarios: shellcheck not found (reason shellcheck_absent)"
elif ! systemd-run --user --scope -q true >/dev/null 2>&1; then
  echo "SKIP real pack scenarios: no user systemd scope for the memory cap (reason no_user_scope)"
else
  newrepo; clean_change; printf '#!/bin/sh\nx=$1\necho $x\n' >"$REPO/docs/bad.sh"; commit "bad shell$TRAIL"
  OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
  ok "D18 shellcheck finding exit" "$RC" 1; has "D18 pack names failure" "$OUT" "FAIL  shellcheck_pack"
  newrepo; clean_change; printf '#!/bin/sh\nx="$1"\necho "$x"\n' >"$REPO/docs/good.sh"; commit "good shell$TRAIL"
  OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
  ok "D18 clean shell twin exit" "$RC" 0; has "D18 clean pack" "$OUT" "PASS  shellcheck_pack"
fi
# ---- 21b round 2: the range, exceptions, consumer data, paths -----------------------------------------
# E1 (review F2) an empty or reversed range is BLIND, writes no receipt, and never turns a RED head green
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; commit "red head"; RED_HEAD="$(git -C "$REPO" rev-parse HEAD)"
OUT="$("$PC" run --repo "$REPO" --base HEAD --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "E1 --base HEAD is BLIND exit 2" "$RC" 2; has "E1 reason" "$OUT" "blind_empty_range"
ok "E1 no receipt written for the empty range" "$([ -f "$SBX/rc$N/$RED_HEAD.json" ] && echo y || echo n)" n
OUT="$("$PC" run --repo "$REPO" --base "$RED_HEAD" --head "$BASE" --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "E1b head older than base is BLIND exit 2" "$RC" 2
# E2 (review F2) --pack off with changed shell files is BLIND, not a quiet green
newrepo; clean_change; printf '#!/bin/sh\necho hi\n' >"$REPO/docs/x.sh"; commit "shell$TRAIL"
OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "E2 pack off over shell files is exit 2" "$RC" 2; has "E2 detail" "$OUT" "pack_off_with_1_changed_shell_files"
# E3 (review F1) the engine's own commit shape: Roadmap-Item, no Co-Authored-By; and V9: other trailers in between
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'engine shaped\n\nRoadmap-Item: T-1'; expect_green
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'other trailers between\n\nRoadmap-Item: T-1\nOut-of-scope: a/b - reason - why\nCo-Authored-By: Test <t@example.invalid>'; expect_green
# E4 (review F3, V5) history behind the base is never judged; a bad commit INSIDE the range is, and only an exception clears it
newrepo; printf 'old\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "old commit with no trailer at all"
BASE="$(git -C "$REPO" rev-parse HEAD)"; clean_change; expect_green
newrepo; printf 'y\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "bad, no trailer"; BADC="$(git -C "$REPO" rev-parse HEAD)"
clean_change; expect_red "E4 bad commit stays RED after a good follow-up" "no Roadmap-Item"
printf '%s\ttrailers\tfixture reason\n' "$BADC" >"$REPO/config/precheck_commit_exceptions.tsv"; commit "exception$TRAIL"
pc; ok "E4 the exception makes it GREEN" "$RC" 0; has "E4 exception is shown" "$OUT" "excepted: fixture reason"
has "E4 exception is in the receipt" "$(cat "$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json")" '"reason": "fixture reason"'
# an exception for the trailers check does not excuse a wrong stated count of the same commit
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'bad count and trailer\n\nStated-Files: 9'; BADC="$(git -C "$REPO" rev-parse HEAD)"
printf '%s\ttrailers\tfixture reason\n' "$BADC" >"$REPO/config/precheck_commit_exceptions.tsv"; commit "exception$TRAIL"
expect_red "E4b a trailers exception does not excuse stated counts" "Stated-Files stated 9"
newrepo; clean_change; printf 'abcdef0123\ttrailers\t\n' >"$REPO/config/precheck_commit_exceptions.tsv"; commit "empty reason$TRAIL"
pc; ok "E4c an exception without a reason is BLIND exit 2" "$RC" 2
newrepo; clean_change; printf 'abcdef0123\tsize\tno\n' >"$REPO/config/precheck_commit_exceptions.tsv"; commit "size exception$TRAIL"
pc; ok "E4d an exception for a check that is not about history is BLIND exit 2" "$RC" 2
# E5 (review V4) a stated count is judged against the range up to its commit, so it stays true after a later commit
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'first\n\nStated-Files: 1\nStated-Commits: 1'"$TRAIL"; printf 'z\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "second$TRAIL"
expect_green
# E6 (review F6) main moved after the PR forked: its changes never count against the PR
newrepo; git -C "$REPO" checkout -q -b pr; clean_change; PRHEAD_BASE="$(git -C "$REPO" rev-parse main)"
git -C "$REPO" checkout -q main; seq 1 300 >"$REPO/docs/main_only.txt"; commit "main moves"
BASE="$(git -C "$REPO" rev-parse main)"; git -C "$REPO" checkout -q pr
pc --size-target 100; ok "E6 only the PR's own lines are judged" "$RC" 0; has "E6 range line" "$OUT" "RANGE: ${PRHEAD_BASE:0:12}"
# E7 (review F7) consumer data: no rows file declared -> SKIP, not RED; a named file that is absent or malformed -> BLIND
newrepo; clean_change; git -C "$REPO" rm -q -f config/precheck_shared_rows.tsv; printf '#!/bin/sh\n' >"$REPO/tests/test_new.py"; commit "no rows file$TRAIL"
pc; ok "E7 consumer without a rows file is GREEN" "$RC" 0; has "E7 says why" "$OUT" "no_shared_rows_file_declared"
newrepo; clean_change; printf 'shared_rows_file=config/nope.tsv\n' >"$SBX/c.conf"; pc --config "$SBX/c.conf"
ok "E7b a named rows file that is absent is BLIND exit 2" "$RC" 2; has "E7b reason" "$OUT" "shared_rows_file_named_but_absent"
newrepo; clean_change; printf 'tests/x\tonly-two-cols\n' >"$REPO/config/precheck_shared_rows.tsv"; commit "malformed rows$TRAIL"
pc; ok "E7c a malformed rows file is BLIND exit 2" "$RC" 2
# E8 (review F8) non-ASCII paths are never read quoted: an orphan with a non-ASCII name is found
newrepo; clean_change; printf 'o\n' >"$REPO/docs/šta.md"; commit "non-ascii orphan$TRAIL"
expect_red "E8 non-ASCII orphan is named" "docs/šta.md"
# E9 (review F9) bad configuration is a usage error, not a traceback or a quiet default
newrepo; clean_change; printf 'size_target=lots\n' >"$SBX/c.conf"; pc --config "$SBX/c.conf"
ok "E9 non-numeric size_target is exit 2" "$RC" 2; case "$OUT" in *Traceback*) ok "E9 no traceback" t f ;; *) ok "E9 no traceback" t t ;; esac
pc --config "$SBX/missing.conf"; ok "E9b a named config that does not exist is exit 2" "$RC" 2
# ---- 21c round 3 (review N1..N8) ---------------------------------------------------------------------
# N1 a renamed AND edited shell file is a changed shell file: --pack off is BLIND and the pack is run (never SKIP)
newrepo; clean_change; printf '#!/bin/sh\necho hi\n' >"$REPO/docs/old.sh"; commit "add shell$TRAIL"; BASE="$(git -C "$REPO" rev-parse HEAD)"
git -C "$REPO" mv docs/old.sh docs/new.sh; printf 'echo more\n' >>"$REPO/docs/new.sh"; commit "rename and edit$TRAIL"
OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "N1 renamed+edited shell, pack off is BLIND exit 2" "$RC" 2; has "N1 names the shell file count" "$OUT" "pack_off_with_1_changed_shell_files"
printf '#!/bin/sh\nexit 0\n' >"$FR/scripts/fastcycle/review/precheck_pack_build.sh"
OUT="$(PATH="$FR/bin:$PATH" "$FR/scripts/review/precheck.sh" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
has "N1 the pack really ran over the renamed file" "$OUT" "PASS  shellcheck_pack"
# an EDITED shell file (status M) is checked too (reviewer mutant RD: AM -> A)
newrepo; clean_change; printf '#!/bin/sh\necho hi\n' >"$REPO/docs/e.sh"; commit "add shell$TRAIL"; BASE="$(git -C "$REPO" rev-parse HEAD)"
printf 'echo more\n' >>"$REPO/docs/e.sh"; commit "edit shell$TRAIL"
OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "N1b edited shell, pack off is BLIND exit 2" "$RC" 2
# receipt range fields are the real range (reviewer mutant RF)
newrepo; clean_change; pc; REC="$(cat "$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json")"
has "N1c receipt range_commits" "$REC" '"range_commits": 1'; has "N1c receipt merge_base" "$REC" "\"merge_base\": \"$BASE\""
# N2 an exception excuses ONLY its own commit (reviewer mutant RE: startswith -> True)
newrepo; printf 'a\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "bad one"; B1="$(git -C "$REPO" rev-parse HEAD)"
printf 'b\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 6 |/| Revision | 7 |/' "$REPO/docs/other.md"; commit "bad two"; B2="$(git -C "$REPO" rev-parse HEAD)"
printf '%s\ttrailers\tfixture reason\n' "$B1" >"$REPO/config/precheck_commit_exceptions.tsv"; commit "exception for one$TRAIL"
pc; ok "N2 one exception, two bad commits: still RED" "$RC" 1; has "N2 names the other bad commit" "$OUT" "${B2:0:10}: no Roadmap-Item"
case "$OUT" in *"${B1:0:10}: no Roadmap-Item"*) ok "N2 the excused commit is not named as bad" t f ;; *) ok "N2 the excused commit is not named as bad" t t ;; esac
# N3 size: a per-PR recorded exception (commit in the range, allowed lines, reason); the key size_target is a config key
newrepo; clean_change; FIRST="$(git -C "$REPO" rev-parse HEAD)"; seq 1 300 >"$REPO/docs/big.txt"; commit "big$TRAIL"
pc --size-target 100; ok "N3 over the limit is RED" "$RC" 1
printf '%s\t400\tfixture: generated listing\n' "$FIRST" >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception$TRAIL"
pc --size-target 100; ok "N3 a recorded size exception makes it GREEN" "$RC" 0; has "N3 exception shown" "$OUT" "excepted: fixture: generated listing"
has "N3 exception in receipt" "$(cat "$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json")" '"check": "size"'
# R3-3 a row that has LANDED (its commit is now behind the base) excuses nothing in a later PR (reviewer mutant RG)
SAVEBASE="$BASE"; BASE="$(git -C "$REPO" rev-parse HEAD)"; seq 1 300 >"$REPO/docs/big2.txt"; commit "second big$TRAIL"
pc --size-target 100; ok "R3-3 a landed size row does not excuse the next oversize change" "$RC" 1; has "R3-3 names the size check" "$OUT" "changed lines"
BASE="$SAVEBASE"; git -C "$REPO" rm -q -f docs/big2.txt; commit "undo second big$TRAIL"
printf '%s\t200\tfixture: too small a limit\n' "$FIRST" >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception too small$TRAIL"
pc --size-target 100; ok "N3 an exception whose limit is below the real size stays RED" "$RC" 1
printf '%s\t400\t\n' "$FIRST" >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception no reason$TRAIL"
pc --size-target 100; ok "N3 a size exception without a reason is BLIND exit 2" "$RC" 2
printf '%s\tmany\tfixture reason\n' "$FIRST" >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception bad number$TRAIL"
pc --size-target 100; ok "N3 a non-numeric allowed size is BLIND exit 2" "$RC" 2
printf 'cafe0123456789\t400\tfixture reason\n' >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception other pr$TRAIL"
pc --size-target 100; ok "N3 a row for a commit outside this PR excuses nothing" "$RC" 1
printf 'size_target=250\n' >"$SBX/c.conf"; git -C "$REPO" rm -q -f config/precheck_size_exceptions.tsv; commit "drop$TRAIL"
pc --config "$SBX/c.conf"; ok "N3 size_target from the config file is honoured (RED at 250)" "$RC" 1
printf 'size_target=2000\n' >"$SBX/c.conf"; pc --config "$SBX/c.conf"; ok "N3 a higher configured target is GREEN" "$RC" 0
# N5 a correct Stated-Files stays true after main is merged into the branch (diff against merge-base(mb, commit))
newrepo; git -C "$REPO" checkout -q -b pr; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'counts\n\nStated-Files: 1'"$TRAIL"
git -C "$REPO" checkout -q main; printf 'm\n' >"$REPO/docs/main_new.txt"; commit "main moves"; BASE="$(git -C "$REPO" rev-parse main)"
git -C "$REPO" checkout -q pr; git -C "$REPO" merge -q --no-edit main >/dev/null 2>&1
pc; ok "N5 stated count stays GREEN after merging main" "$RC" 0
# F9 leftover: an unwritable receipt directory is a usage/BLIND error (exit 2), not a traceback shown as RED
newrepo; clean_change; : >"$SBX/notadir"
OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/notadir/x" --pack off 2>&1)"; RC=$?
ok "F9b unwritable receipt dir is exit 2" "$RC" 2; has "F9b reason" "$OUT" "receipt_dir_unwritable"
case "$OUT" in *Traceback*) ok "F9b no traceback" t f ;; *) ok "F9b no traceback" t t ;; esac
# N8 an exception reason with ; or ] is kept whole in the receipt
newrepo; printf 'a\n' >>"$REPO/docs/other.md"; sed -i 's/^| Revision | 5 |/| Revision | 6 |/' "$REPO/docs/other.md"; commit "bad"; B1="$(git -C "$REPO" rev-parse HEAD)"
printf '%s\ttrailers\tpredates rule; see [note] 12\n' "$B1" >"$REPO/config/precheck_commit_exceptions.tsv"; commit "exception$TRAIL"
pc; ok "N8 exception with ; and ] is GREEN" "$RC" 0
has "N8 receipt keeps the whole reason" "$(cat "$SBX/rc$N/$(git -C "$REPO" rev-parse HEAD).json")" '"reason": "predates rule; see [note] 12"'
# R3-1 a type change (symlink *.sh replaced by a real script) is a changed shell file: pack off is BLIND
newrepo; ln -s guide.md "$REPO/docs/link.sh"; commit "symlink$TRAIL"; BASE="$(git -C "$REPO" rev-parse HEAD)"
git -C "$REPO" rm -q -f docs/link.sh; printf '#!/bin/sh\nrm -rf "$x"/*\n' >"$REPO/docs/link.sh"; commit "typechange$TRAIL"
OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack off 2>&1)"; RC=$?
ok "R3-1 typechange to a real shell script, pack off is BLIND exit 2" "$RC" 2; has "R3-1 names the shell file count" "$OUT" "pack_off_with_1_changed_shell_files"
# R3-2 a range that merges an unrelated root commit does not crash the stated-count check
newrepo; clean_change; git -C "$REPO" checkout -q --orphan other; git -C "$REPO" rm -q -rf . ; printf 'x\n' >"$REPO/imported.txt"; commit "import root$TRAIL"
git -C "$REPO" checkout -q main; git -C "$REPO" merge -q --allow-unrelated-histories --no-edit -m "merge unrelated$TRAIL" other >/dev/null 2>&1
pc; case "$OUT" in *Traceback*) ok "R3-2 unrelated history: no traceback" t f ;; *) ok "R3-2 unrelated history: no traceback" t t ;; esac
ok "R3-2 unrelated history is GREEN" "$RC" 0
# R3-6 an allowed-lines value that is a Unicode digit (4 squared) is BLIND, not a traceback
newrepo; clean_change; FIRST="$(git -C "$REPO" rev-parse HEAD)"; printf '%s\t4\xc2\xb2\tfixture reason\n' "$FIRST" >"$REPO/config/precheck_size_exceptions.tsv"; commit "size exception unicode$TRAIL"
pc; ok "R3-6 a non-ASCII digit as allowed size is BLIND exit 2" "$RC" 2; case "$OUT" in *Traceback*) ok "R3-6 no traceback" t f ;; *) ok "R3-6 no traceback" t t ;; esac
# ---- 22 usage ---------------------------------------------------------------------------------------
"$PC" >/dev/null 2>&1; ok "U1 no subcommand exit 2" "$?" 2
newrepo; OUT="$("$PC" run --repo "$REPO" --base deadbeefdead --out-dir "$SBX/rc$N" 2>&1)"; ok "U2 unresolvable base exit 2" "$?" 2

echo "precheck: pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
