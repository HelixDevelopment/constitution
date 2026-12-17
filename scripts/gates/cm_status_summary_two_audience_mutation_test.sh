#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Paired §1.1 mutation test for CM-STATUS-SUMMARY-TWO-AUDIENCE.
# The CONDITION mutated is the audience-heading pair, on scratch fixture trees; the
# tracked docs are never edited (checksum asserted unchanged at the end).
#   M1  delete the "Page 1" heading        -> gate MUST FAIL
#   M2  delete the "Page 2" heading        -> gate MUST FAIL (kills a gate that only
#                                             checks one of the two headings)
#   M3  move "Page 2" above "Page 1"       -> gate MUST FAIL (order is part of the
#                                             contract: the plain-language page leads)
#   G1  untouched copy                     -> gate MUST PASS (control needle)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_status_summary_two_audience.sh"
ROOT="$(git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd))"
SRC="$ROOT/docs/codegraph/Status_Summary.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
[ -f "$SRC" ] || { echo "mutation test: BLIND (fixture source absent: $SRC)"; exit 2; }
sum0="$(sha256sum "$SRC" | cut -d' ' -f1)"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "META OK:   $1"; }
bad() { fail=$((fail+1)); echo "META FAIL: $1"; }
run() { HELIX_TEST_MODE=1 PROJECT_ROOT="$1" DOCS_DIR="$1/docs" bash "$GATE" >/dev/null 2>&1; echo $?; }

d="$T/m1"; mkdir -p "$d/docs/codegraph"
grep -v '^## Page 1' "$SRC" > "$d/docs/codegraph/Status_Summary.md"
cmp -s "$SRC" "$d/docs/codegraph/Status_Summary.md" && bad "M1: mutation did not change the fixture" || { [ "$(run "$d")" -eq 0 ] && bad "M1 without Page 1 still PASSes" || ok "M1 without Page 1 FAILs"; }

d="$T/m2"; mkdir -p "$d/docs/codegraph"
grep -v '^## Page 2' "$SRC" > "$d/docs/codegraph/Status_Summary.md"
cmp -s "$SRC" "$d/docs/codegraph/Status_Summary.md" && bad "M2: mutation did not change the fixture" || { [ "$(run "$d")" -eq 0 ] && bad "M2 without Page 2 still PASSes" || ok "M2 without Page 2 FAILs"; }

d="$T/m3"; mkdir -p "$d/docs/codegraph"
python3 -I - "$SRC" "$d/docs/codegraph/Status_Summary.md" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
lines = open(src, encoding='utf-8').read().splitlines()
i1 = next(i for i, l in enumerate(lines) if l.startswith('## Page 1'))
i2 = next(i for i, l in enumerate(lines) if l.startswith('## Page 2'))
p1, p2 = lines[i1], lines[i2]
lines[i1], lines[i2] = p2, p1
open(dst, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
cmp -s "$SRC" "$d/docs/codegraph/Status_Summary.md" && bad "M3: mutation did not change the fixture" || { [ "$(run "$d")" -eq 0 ] && bad "M3 swapped page order still PASSes" || ok "M3 swapped page order FAILs"; }

d="$T/g1"; mkdir -p "$d/docs/codegraph"; cp "$SRC" "$d/docs/codegraph/Status_Summary.md"
[ "$(run "$d")" -eq 0 ] && ok "G1 untouched copy PASSes (control needle: both headings still seen)" || bad "G1 untouched copy does not PASS"

[ "$(sha256sum "$SRC" | cut -d' ' -f1)" = "$sum0" ] && ok "tracked Status_Summary.md byte-identical after the run" || bad "tracked Status_Summary.md changed"
echo "mutation test: ok=$pass fail=$fail"
[ "$fail" -eq 0 ] && echo "META PASS: CM-STATUS-SUMMARY-TWO-AUDIENCE is a genuine (non-bluff) gate"
[ "$fail" -eq 0 ]
