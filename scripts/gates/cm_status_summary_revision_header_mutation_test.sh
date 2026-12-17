#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Paired §1.1 mutation test for CM-STATUS-SUMMARY-REVISION-HEADER.
# The CONDITION mutated is the document's revision header, on scratch fixture trees
# under a temp root; the tracked docs are never edited (their checksums are asserted
# unchanged at the end).
#   M1  strip the "**Revision:**" line            -> gate MUST FAIL
#   M2  strip the "**Last modified:**" line        -> gate MUST FAIL
#   M3  replace the ISO timestamp with a date-only -> gate MUST FAIL
#   G1  an untouched copy of the same document     -> gate MUST PASS (golden-good /
#      control needle: the detector still SEES a compliant header, so a gate that
#      refuses everything cannot pass itself)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_status_summary_revision_header.sh"
ROOT="$(git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd))"
SRC="$ROOT/docs/codegraph/Status_Summary.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
[ -f "$SRC" ] || { echo "mutation test: BLIND (fixture source absent: $SRC)"; exit 2; }
sum0="$(sha256sum "$SRC" | cut -d' ' -f1)"

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "META OK:   $1"; }
bad() { fail=$((fail+1)); echo "META FAIL: $1"; }
run() { # dir -> gate exit code on stdout (fixture tree)
  HELIX_TEST_MODE=1 PROJECT_ROOT="$1" DOCS_DIR="$1/docs" bash "$GATE" >/dev/null 2>&1
  echo $?
}

mk() { # name sed-expr -> fixture root path
  local d="$T/$1"; mkdir -p "$d/docs/codegraph"
  sed "$2" "$SRC" > "$d/docs/codegraph/Status_Summary.md"
  cmp -s "$SRC" "$d/docs/codegraph/Status_Summary.md" && { bad "$1: mutation did not change the fixture"; return 1; }
  printf '%s' "$d"
}

d="$(mk m1 '/^\*\*Revision:\*\*/d')"  && { [ "$(run "$d")" -eq 0 ] && bad "M1 stripped Revision still PASSes" || ok "M1 stripped Revision FAILs"; }
d="$(mk m2 '/^\*\*Last modified:\*\*/d')" && { [ "$(run "$d")" -eq 0 ] && bad "M2 stripped Last-modified still PASSes" || ok "M2 stripped Last-modified FAILs"; }
d="$(mk m3 's/^\*\*Last modified:\*\* .*/**Last modified:** 2026-12-05/')" && { [ "$(run "$d")" -eq 0 ] && bad "M3 date-only timestamp still PASSes" || ok "M3 date-only timestamp FAILs"; }
d="$T/g1"; mkdir -p "$d/docs/codegraph"; cp "$SRC" "$d/docs/codegraph/Status_Summary.md"
[ "$(run "$d")" -eq 0 ] && ok "G1 untouched copy PASSes (control needle: the header is still seen)" || bad "G1 untouched copy does not PASS"

[ "$(sha256sum "$SRC" | cut -d' ' -f1)" = "$sum0" ] && ok "tracked Status_Summary.md byte-identical after the run" || bad "tracked Status_Summary.md changed"
echo "mutation test: ok=$pass fail=$fail"
[ "$fail" -eq 0 ] && echo "META PASS: CM-STATUS-SUMMARY-REVISION-HEADER is a genuine (non-bluff) gate"
[ "$fail" -eq 0 ]
