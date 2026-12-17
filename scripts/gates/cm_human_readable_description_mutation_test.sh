#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Paired §1.1 mutation test for CM-HUMAN-READABLE-DESCRIPTION.
# The CONDITION mutated is the heading TITLE of a workable item, on scratch fixture
# trees; the tracked trackers are never edited (checksums asserted unchanged).
#   M1  title -> "TBD"                     -> gate MUST FAIL
#   M2  title removed (id only)            -> gate MUST FAIL
#   M3  title -> the identifier repeated   -> gate MUST FAIL
#   M4  title -> "do it" (2 words, short)  -> gate MUST FAIL
#   M5  a compliant BRACKETED §11.4.54 heading must PASS — the false-positive guard: a
#       gate that only understood one heading shape would refuse a compliant item
#   G1  untouched copy                     -> gate MUST PASS (control needle)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_human_readable_description.sh"
ROOT="$(git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd))"
SRC="$ROOT/docs/Issues.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
[ -f "$SRC" ] || { echo "mutation test: BLIND (fixture source absent: $SRC)"; exit 2; }
sum0="$(sha256sum "$SRC" | cut -d' ' -f1)"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "META OK:   $1"; }
bad() { fail=$((fail+1)); echo "META FAIL: $1"; }
run() { HELIX_TEST_MODE=1 PROJECT_ROOT="$1" DOCS_DIR="$1/docs" bash "$GATE" >/dev/null 2>&1; echo $?; }

# Keep the fixture small: only the first item heading is rewritten, the rest is dropped
# so a single mutated heading is what the gate sees.
first_heading() { grep -m1 -E '^## [A-Z][A-Z0-9]*-[0-9]{3,}' "$SRC"; }

for spec in 'm1|TBD' 'm2|' 'm3|__ID__' 'm4|do it'; do
  name="${spec%%|*}"; repl="${spec#*|}"
  d="$T/$name"; mkdir -p "$d/docs"
  h="$(first_heading)"; id="$(printf '%s' "$h" | sed -E 's/^## ([A-Z][A-Z0-9]*-[0-9]{3,}).*/\1/')"
  [ "$repl" = "__ID__" ] && repl="$id"
  if [ -z "$repl" ]; then newh="## $id"; else newh="## $id — $repl"; fi
  printf '%s\n' "# Issues" "" "$newh" "" "**Status:** Queued" > "$d/docs/Issues.md"
  grep -qxF "$newh" "$d/docs/Issues.md" || { bad "$name: fixture build failed"; continue; }
  if [ "$(run "$d")" -eq 0 ]; then bad "$name: gate still PASSes on a degraded title ($newh)"; else ok "$name: gate FAILs on a degraded title ($newh)"; fi
done

# M5: bracketed §11.4.54 heading, compliant -> must PASS.
d="$T/m5"; mkdir -p "$d/docs"
printf '%s\n' "# Issues" "" "## §11.4.15. [CON-001] Renderer drops the final item on the last page" > "$d/docs/Issues.md"
[ "$(run "$d")" -eq 0 ] && ok "M5 compliant bracketed heading PASSes (false-positive guard)" || bad "M5 compliant bracketed heading is refused"

d="$T/g1"; mkdir -p "$d/docs"; cp "$SRC" "$d/docs/Issues.md"
[ "$(run "$d")" -eq 0 ] && ok "G1 untouched copy PASSes (control needle: headings are still parsed)" || bad "G1 untouched copy does not PASS"

[ "$(sha256sum "$SRC" | cut -d' ' -f1)" = "$sum0" ] && ok "tracked Issues.md byte-identical after the run" || bad "tracked Issues.md changed"
echo "mutation test: ok=$pass fail=$fail"
[ "$fail" -eq 0 ] && echo "META PASS: CM-HUMAN-READABLE-DESCRIPTION is a genuine (non-bluff) gate"
[ "$fail" -eq 0 ]
