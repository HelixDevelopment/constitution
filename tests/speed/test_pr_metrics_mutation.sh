#!/usr/bin/env bash
# tests/speed/test_pr_metrics_mutation.sh -- paired mutations for WP-S0: every mutant of
# scripts/speed/pr_metrics.py must make tests/speed/test_pr_metrics.sh FAIL; the unmutated copy
# must PASS (control). Mutants are applied to a scratch copy; the repository file is never touched.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/speed/pr_metrics.py"
SCR_BASE="${SPEED_S0_SCRATCH:-/mnt/DATA1TB/claude-tmp-work/speed_s0}"
mkdir -p "${SCR_BASE:?}"
W="$(mktemp -d "${SCR_BASE:?}/m.XXXXXX")" || exit 2
case "$W" in "${SCR_BASE:?}"/m.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'rm -rf -- "${W:?}"' EXIT
fails=0
run() { PR_METRICS="$1" bash "$HERE/test_pr_metrics.sh" >"$W/out.txt" 2>&1; }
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
mut "twin-only all() -> any()"       'if files and all(TWIN.search(f) for f in files):' 'if files and any(TWIN.search(f) for f in files):'
mut "missing pair prints 0"          'out[kind + "_h"] = round(total / 3600, 2) if found else UNKNOWN' 'out[kind + "_h"] = round(total / 3600, 2) if found else 0'
mut "missing queue prints 0"         'out["queue_h"] = round(sum(q) / 3600, 2) if q else UNKNOWN' 'out["queue_h"] = round(sum(q) / 3600, 2) if q else 0'
mut "closed event set not enforced" 'if a.event not in EVENTS:' 'if False:'
mut "journal-in-tree check dropped" 'if top and (jpath == top or jpath.startswith(top + os.sep)):' 'if False:'
mut "empty range not BLIND"          'if not prs:  # control needle' 'if False:  # control needle'
mut "baseline hash check dropped"    'if canon_sha(vals) != base.get("values_sha256") or (' 'if False or ('
mut "regression not flagged"         'if k in lower and d > 0:' 'if False:'
mut "merge count dropped"            'k["merge_commits"] = len(git(repo, "rev-list", "--merges", rng).split())' 'k["merge_commits"] = 0'
mut "rounds counted as NO-GO only"   'return len(files), nogo' 'return nogo, nogo'
echo "RESULT: mutation failures=$fails"
[ "$fails" -eq 0 ]
