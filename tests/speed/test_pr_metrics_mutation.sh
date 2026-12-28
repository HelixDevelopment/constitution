#!/usr/bin/env bash
# tests/speed/test_pr_metrics_mutation.sh -- paired mutations for WP-S0: every mutant of
# scripts/speed/pr_metrics.py must make tests/speed/test_pr_metrics.sh FAIL; the unmutated copy
# must PASS (control). Mutants are applied to a scratch copy; the repository file is never touched.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/speed/pr_metrics.py"
SCR_BASE="${SPEED_S0_SCRATCH:-${TMPDIR:-/tmp}/speed_s0}"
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
mut "baseline hash check dropped"    'if (canon_sha(vals) != base.get("values_sha256") or canon_sha(meta)' 'if (False or canon_sha(meta)'
mut "regression not flagged"         'if k in lower and d > 0:' 'if False:'
mut "merge count dropped"            'k["merge_commits"] = len(git(repo, "rev-list", "--merges", rng).split())' 'k["merge_commits"] = 0'
mut "rounds counted as NO-GO only"   'return len(files), nogo, unparsed' 'return nogo, nogo, unparsed'
mut "quoted-hash check off"          'canon_sha(base["quoted"]) != base.get("quoted_sha256")' 'False'
mut "quoted block may be deleted"    'or ("quoted_sha256" in base' 'or ("quoted_sha256" in base and "quoted" in base'
mut "meta hash check off"            'canon_sha(meta) != base.get("meta_sha256")' 'False'
mut "committer time as start"        '%H%x09%at' '%H%x09%ct'
mut "UNKNOWN line dropped"           'print("%-26s baseline=%s current=UNKNOWN" % (k, b))' 'pass'
mut "nothing comparable not BLIND"   'if not lower:' 'if False:'
mut "round ignored when pairing"     'for r in mine if r["round"] == rd and r["event"] in (s, e))' 'for r in mine if r["event"] in (s, e))'
mut "closed set not checked on read" 'if r.get("event") not in EVENTS:' 'if False:'
mut "wall_h dropped from lower-better" 'DEFAULT_LOWER = ("wall_h_median", "wall_h_p75", "merge_commits", "twin_only_commits")' 'DEFAULT_LOWER = ("merge_commits", "twin_only_commits")'
mut "negative seconds on read"       'or sec < 0:' 'or sec < -1e18:'
mut "negative seconds on record"     'if a.seconds is not None and a.seconds < 0:' 'if False:'
mut "missing lower-better not BLIND" 'blind = blind or k in lower' 'blind = False'
mut "unknown lower-better accepted"  'if bad:' 'if False:'
mut "earliest start paired"          'open_t = t' 'open_t = open_t or t'
mut "dead start not counted"         'unpaired += 1 if open_t is not None else 0  # an earlier start never ended' 'pass'
mut "unpaired events not summed"     'summary["unpaired_events"] = sum(v.get(k + "_unpaired", 0) for v in per.values() for k in PAIRS)' 'summary["unpaired_events"] = 0'
mut "ancestor search dropped"        'while anc and not os.path.isdir(anc)' 'while False'
mut ".git path allowed"              'if ".git" in jpath.split(os.sep):' 'if False:'
mut "journal row type unchecked"     'if not isinstance(r, dict):' 'if False:'
mut "journal pr type unchecked"      'if not isinstance(r.get("pr"), int) or isinstance(r.get("pr"), bool):' 'if False:'
mut "journal t unchecked"            'if not isinstance(r.get("t"), str):' 'if False:'
mut "unparsed not counted"           'unparsed += 1' 'pass'
mut "folderless PRs not counted"     'summary["review_prs_without_folder"] = len(per) - len(known)' 'summary["review_prs_without_folder"] = 0'
mut "non-ASCII path quoting"         '"--name-only", "-z", ch' '"--name-only", ch'
mut "non-object report accepted"     'if not isinstance(base, dict) or not isinstance(cur, dict):' 'if False:'
mut "pairing sort tie-breaks start first" 'key=lambda x: x[0])  # time only' 'key=lambda x: x)  # time only'
echo "RESULT: mutation failures=$fails"
[ "$fails" -eq 0 ]
