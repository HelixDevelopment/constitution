#!/usr/bin/env bash
# survivor_driver.sh <label> <spec.py> <test file> [adaptive case ids...]
# Round 10: shows that a reviewer's mutant SURVIVED the PREVIOUS tests. Builds a throw-away tree from `git archive` with BOTH tests/jev and
# scripts/jev at the previous round's code head (2a2d742a), applies the mutation described by <spec.py> to the scripts, runs the test file
# (adaptive suite: only the listed cases, no mutant table) and prints the verdict. A mutant that survives gives "fail=0".
# <spec.py> defines FILE (path inside the tree) and EDITS (list of (old, new) pairs, each old text present exactly once).
# Needs git, tar, bash, jq, python3. No network; nothing is written outside the mktemp dir.
set -uo pipefail
[ "$#" -ge 3 ] || { echo "usage: survivor_driver.sh <label> <spec.py> <test file> [case ids...]" >&2; exit 2; }
LABEL="$1"; SPEC="$(readlink -f "$2")"; TF="$3"; shift 3
BASE="${SURVIVOR_BASE:-2a2d742a}"
REPO="$(git rev-parse --show-toplevel)" || exit 2
W="$(mktemp -d)" || exit 2
case "$W" in /tmp/*|/var/tmp/*|"${TMPDIR:-/tmp}"/*|/mnt/*) ;; *) echo "refusing odd scratch dir $W" >&2; exit 2 ;; esac
trap 'rm -rf -- "${W:?}"' EXIT
git -C "$REPO" archive "$BASE" tests/jev scripts/jev | tar -x -C "$W" || exit 2
python3 -I - "$W" "$SPEC" <<'PY' || { echo "MUTANT-SETUP-ERROR $LABEL: an edit target is not in the file exactly once"; exit 2; }
import sys, runpy
w, spec = sys.argv[1:3]
ns = runpy.run_path(spec)
p = w + "/" + ns["FILE"]
s = open(p).read()
for old, new in ns["EDITS"]:
    if s.count(old) != 1: sys.exit(1)
    s = s.replace(old, new, 1)
open(p, "w").write(s)
PY
bash -n "$W/$(python3 -I -c 'import runpy,sys; print(runpy.run_path(sys.argv[1])["FILE"])' "$SPEC")" || { echo "MUTANT-SETUP-ERROR $LABEL: mutated file does not parse"; exit 2; }
echo "# SURVIVOR run: label=$LABEL base=$BASE spec=$(basename "$SPEC") file=$TF cases=$*"
if [ "$#" -gt 0 ]; then export JEV_ADAPTIVE_CASES="$*" JEV_ADAPTIVE_SKIP_MUTANTS=1; fi
nice -n 10 bash "$W/tests/jev/$TF" 2>&1 | grep -vE '^ok [0-9]+ - ' | tail -8
exit "${PIPESTATUS[0]}"
