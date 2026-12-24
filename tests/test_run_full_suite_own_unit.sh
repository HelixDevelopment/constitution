#!/usr/bin/env bash
# tests/test_run_full_suite_own_unit.sh -- review R2-2 of PR 129: --verify-manifest must require the
# `# fastcycle-own-unit:` header (run_all.sh skips such a test) and the manifest class `entry` to agree.
# Oracle: SPECIFIED (that sentence). Cases run the real engine against a synthetic git root under mktemp; a paired
# mutation removes the check from a COPY of the runner tree and the matching case must then fail (section 1.1).
# EVIDENCE CLASS  gate-logic only (section 11.4.289). EXIT 0 all pass, 1 any FAIL line, 2 setup error.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 2
T=$(mktemp -d) || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
# mk DIR: a git root with run_all.sh and two members x, y, manifest generated
mk(){ mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  cp "$HERE/scripts/fastcycle/tests/run_all.sh" "$1/tests/a/run_all.sh"
  printf '#!/bin/sh\nexit 0\n' > "$1/tests/a/test_x.sh"; printf '#!/bin/sh\nexit 0\n' > "$1/tests/a/test_y.sh"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init
  bash "$2" --root "$1" --generate-manifest --write >/dev/null 2>&1; gitc "$1" add -A && gitc "$1" commit -q -m manifest; }
vfy(){ bash "$1" --root "$2" --verify-manifest >"$T/out" 2>&1; RC=$?; }
want(){ # name runner root expect(0|3) pattern
  vfy "$2" "$3"
  if [ "$RC" = "$4" ] && { [ -z "${5:-}" ] || grep -q -- "$5" "$T/out"; }; then ok "$1"; else ko "$1 (rc $RC, want $4; pattern '${5:-}')"; tail -3 "$T/out"; fi; }
R=$HERE/scripts/run_full_suite.sh
mk "$T/r" "$R" || exit 2
want "control: no header, members: MANIFEST-OK" "$R" "$T/r" 0 "MANIFEST-OK"
# a header on a member: the test would be skipped and no unit runs it
sed -i '1a # fastcycle-own-unit: x test' "$T/r/tests/a/test_x.sh"
want "header on a member is refused" "$R" "$T/r" 3 "own-unit"
# the header with the row reclassified as an entry is consistent
python3 - "$T/r/config/full_suite_manifest.tsv" <<'PY'
import sys
p=sys.argv[1]; L=open(p).read().split("\n")
for i,l in enumerate(L):
    c=l.split("\t")
    if len(c)==7 and c[0].endswith("test_x.sh"):
        L[i]="\t".join([c[0],"sh","entry","default","sh","-","override: own unit (fastcycle-own-unit header)"])
open(p,"w").write("\n".join(L))
PY
want "header plus entry row is accepted" "$R" "$T/r" 0 "MANIFEST-OK"
# an entry whose note claims an own unit but whose file has no header
sed -i '2d' "$T/r/tests/a/test_x.sh"
want "own-unit note without the header is refused" "$R" "$T/r" 3 "own-unit"
# an empty reason is not a header
sed -i '1a # fastcycle-own-unit:' "$T/r/tests/a/test_y.sh"
want "an empty own-unit marker is not a header (member stays fine)" "$R" "$T/r" 3 "test_x.sh"   # only x is still refused
# paired mutation: remove the check from a copy of the runner tree
mkdir -p "$T/m/scripts"; cp -r "$HERE/scripts/run_full_suite.sh" "$HERE/scripts/full_suite" "$HERE/scripts/lib" "$T/m/scripts/"
python3 - "$T/m/scripts/full_suite/run_full_suite.py" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
a=s.index("            if has_hdr and cls != \"entry\":"); b=s.index("        if cls in (\"fixture\", \"excluded\"):",a)
open(p,"w").write(s[:a]+"            pass\n"+s[b:])
PY
python3 -m py_compile "$T/m/scripts/full_suite/run_full_suite.py" || { echo "mutant does not compile"; exit 2; }
mk "$T/r2" "$R" || exit 2
sed -i '1a # fastcycle-own-unit: x test' "$T/r2/tests/a/test_x.sh"
vfy "$T/m/scripts/run_full_suite.sh" "$T/r2"
if [ "$RC" = 0 ]; then ok "mutant without the check accepts a header on a member (so the case above has teeth)"; else ko "mutant still refused (rc $RC): the check is not what refuses"; fi
echo "test_run_full_suite_own_unit: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
