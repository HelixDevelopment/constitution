#!/usr/bin/env bash
# shellcheck disable=SC2016 # literal single-quoted fixture script text, not expansions
# tests/review/test_precheck.sh -- WP-S3: the mechanical pre-review check (scripts/review/precheck.sh).
# CLASS (11.4.289(C)(2)): gate-logic / unit test. Every scenario builds a throwaway git repository
# and drives the REAL precheck.sh through its real invocation path; no stand-in answers for the tool.
# Proves: 20 seeded defects are each RED, the clean twin of each is GREEN, a missing instrument is
# BLIND (exit 2, never green), a receipt for another head / an edited receipt / a result that does not
# follow from its checks is refused.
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
expect_red "D03 Co-Authored-By above Roadmap-Item" "directly above"
newrepo; printf 'x\n' >>"$REPO/docs/guide.md"; sed -i 's/^| Revision | 1 |/| Revision | 2 |/' "$REPO/docs/guide.md"
commit $'no coauthor\n\nRoadmap-Item: T-1'
expect_red "D04 no Co-Authored-By" "directly above"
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
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.sh"; commit "new test$TRAIL"
expect_red "D12 new test without manifest row" "tests/test_new.sh: no row"
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.sh"; printf 'tests/test_new.sh\tsh\tentry\n' >>"$REPO/config/full_suite_manifest.tsv"; commit "new test with row$TRAIL"; expect_green
newrepo; clean_change; printf '#!/bin/sh\n' >"$REPO/tests/test_new.sh"; rm "$REPO/config/full_suite_manifest.tsv"; commit "row file removed$TRAIL"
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
# ---- 21 shellcheck pack: real shellcheck, real pack --------------------------------------------------
if [ "${PC_SKIP_PACK:-0}" = 1 ]; then
  echo "SKIP shellcheck scenarios: PC_SKIP_PACK=1 (mutation suite, reason pack_not_under_mutation)"
elif command -v shellcheck >/dev/null 2>&1; then
  newrepo; clean_change; printf '#!/bin/sh\nx=$1\necho $x\n' >"$REPO/docs/bad.sh"; commit "bad shell$TRAIL"
  OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
  ok "D18 shellcheck finding exit" "$RC" 1; has "D18 pack names failure" "$OUT" "FAIL  shellcheck_pack"
  newrepo; clean_change; printf '#!/bin/sh\nx="$1"\necho "$x"\n' >"$REPO/docs/good.sh"; commit "good shell$TRAIL"
  OUT="$("$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
  ok "D18 clean shell twin exit" "$RC" 0; has "D18 clean pack" "$OUT" "PASS  shellcheck_pack"
  # missing shellcheck = BLIND exit 2, never green
  mkdir -p "$SBX/nosc"; for t in git python3 sh sed awk grep cat mktemp rm mkdir dirname basename env readlink; do p="$(command -v "$t" 2>/dev/null)"; [ -n "$p" ] && ln -sf "$p" "$SBX/nosc/$t"; done
  OUT="$(PATH="$SBX/nosc" "$PC" run --repo "$REPO" --base "$BASE" --out-dir "$SBX/rc$N" --pack auto 2>&1)"; RC=$?
  ok "D19 missing shellcheck is BLIND exit 2" "$RC" 2; has "D19 reason" "$OUT" "shellcheck_not_found"
else
  echo "SKIP shellcheck scenarios: shellcheck not found (reason shellcheck_absent)"
fi
# ---- 22 usage ---------------------------------------------------------------------------------------
"$PC" >/dev/null 2>&1; ok "U1 no subcommand exit 2" "$?" 2
newrepo; OUT="$("$PC" run --repo "$REPO" --base deadbeefdead --out-dir "$SBX/rc$N" 2>&1)"; ok "U2 unresolvable base exit 2" "$?" 2

echo "precheck: pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
