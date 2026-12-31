#!/usr/bin/env bash
# tests/review/test_next_action_mutation.sh -- paired mutations for WP-S11: every mutant of
# scripts/review/next_action.py must make tests/review/test_next_action.sh FAIL; the unmutated
# copy must PASS (control). Mutants are applied to a scratch copy; the repository file is untouched.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/review/next_action.py"
BASE="${TMPDIR:-/tmp}"; mkdir -p "${BASE:?}"
W="$(mktemp -d "${BASE:?}/nam.XXXXXX")" || exit 2
case "$W" in "${BASE:?}"/nam.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'rm -rf -- "${W:?}"' EXIT
fails=0
run() { NEXT_ACTION="$1" bash "$HERE/test_next_action.sh" >"$W/out.txt" 2>&1; }
cp "$SRC" "$W/control.py"
if run "$W/control.py"; then echo "PASS: control (unmutated copy passes)"; else echo "FAIL: control fails"; fails=$((fails+1)); fi
mut() { # name, exact old text, new text
  python3 -I - "$SRC" "$W/m.py" "$2" "$3" <<'PY'
import sys
s = open(sys.argv[1]).read(); old, new = sys.argv[3], sys.argv[4]
if s.count(old) != 1:
    sys.exit("mutation anchor not unique: %r (%d)" % (old, s.count(old)))
open(sys.argv[2], "w").write(s.replace(old, new))
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 (cannot apply)"; fails=$((fails+1)); return; }
  if run "$W/m.py"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mut "unknown event guessed, not BLIND"  'if r["event"] not in ACTIONS:' 'if False:'
mut "claim not exclusive"               'os.O_WRONLY | os.O_CREAT | os.O_EXCL' 'os.O_WRONLY | os.O_CREAT'
mut "closed PR still printed"           'if r["event"] == CLOSED:' 'if False:'
mut "oldest round wins"                 'if cur is None or key > (cur["round"], cur["_ts"], cur["_n"]):' 'if cur is None or key < (cur["round"], cur["_ts"], cur["_n"]):'
mut "empty journal not BLIND"           'if not rows:' 'if False:'
mut "claims dir tree check dropped"     'if top and (real == top or real.startswith(top + os.sep)):' 'if False:'
mut "precheck_end wrong action"         '("dispatch-review", "dispatch' '("run-precheck", "dispatch'
mut "malformed line skipped"            'die("journal line %d is not JSON" % n)' 'continue'
mut "claim needs no owner"              'if a.claim and not (a.claims_dir and a.owner):' 'if False:'
mut "all PRs printed with --pr"         'if a.pr is not None and pr != a.pr:' 'if False:'
[ $fails -eq 0 ] && { echo "ALL PASS"; exit 0; } || { echo "$fails FAILED"; exit 1; }
