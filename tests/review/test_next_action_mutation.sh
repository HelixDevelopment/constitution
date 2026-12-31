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
mut "unknown event guessed, not BLIND"  'if r["event"] not in ACTIONS and r["event"] != CLOSED:' 'if False:'
mut "claim not exclusive"               'os.O_WRONLY | os.O_CREAT | os.O_EXCL' 'os.O_WRONLY | os.O_CREAT'
mut "closed PR still printed"           'if r["event"] == CLOSED:' 'if False:'
mut "sort key: round dropped"           'return (r["round"], r["_ts"], r["_n"])' 'return (r["_ts"], r["_n"])'
mut "sort key: time dropped"            'return (r["round"], r["_ts"], r["_n"])' 'return (r["round"], r["_n"])'
mut "sort key: file-order tie-break dropped" 'return (r["round"], r["_ts"], r["_n"])' 'return (r["round"], r["_ts"], 0)'
mut "sort key: oldest wins"             'if cur is None or sort_key(r) > sort_key(cur):' 'if cur is None or sort_key(r) < sort_key(cur):'
mut "empty journal not BLIND"           'if not rows:' 'if False:'
mut "claims dir tree check dropped"     'if top and (real == top or real.startswith(top + os.sep)):' 'if False:'
mut "precheck_end wrong action"         '("dispatch-review", "if receipt' '("run-precheck", "if receipt'
mut "precheck_end text unconditional"   'if receipt GREEN dispatch review, else fix' 'dispatch the independent review'
mut "claim before validating all PRs"   '        todo.append(r)' '        todo.append(r)
        if a.claim: claim(a.claims_dir, r, a.owner)'
mut ".git claims dir allowed"           'if ".git" in real.split(os.sep):' 'if False:'
mut "GIT_ env not scrubbed"             'if not k.startswith("GIT_")}' 'if True}'
mut "loser shown own name"              'return False, str(json.load(f).get("owner", "UNKNOWN"))' 'return False, owner'
mut "item newline not sanitised"        'item = field(r.get("item"))' 'item = str(r.get("item", "UNKNOWN"))'
mut "non-UTF-8 not BLIND"               'except (OSError, UnicodeError) as e:
        die("journal' 'except OSError as e:
        die("journal'
mut "git missing not BLIND"             'except OSError as e:
        die("cannot run git' 'except ZeroDivisionError as e:
        die("cannot run git'
mut "bool accepted as int"              'or isinstance(r.get(k), bool):' ':'
mut "bad timestamp accepted"            'die("bad timestamp %r" % (s,))' 'return datetime(1970, 1, 1, tzinfo=timezone.utc)'
mut "absent --pr not BLIND"             'if a.pr is not None and a.pr not in best:' 'if False:'
mut "malformed line skipped"            'die("journal line %d is not JSON" % n)' 'continue'
mut "claim needs no owner"              'if a.claim and not (a.claims_dir and a.owner and a.owner.strip()):' 'if False:'
mut "all PRs printed with --pr"         'if a.pr is not None and pr != a.pr:' 'if False:'
mut "claim file not creatable not BLIND" 'die("claim file in %s not creatable: %s" % (real, e))' 'return False, "UNKNOWN"'
mut "unreadable claim shows own name"   'return False, "UNKNOWN"' 'return False, owner'
mut "__doc__ guard dropped"             '(__doc__ or "")' '__doc__'
mut "surrogate check dropped"           'journal line %d holds invalid text' 'x'
mut "claim kept when print fails"       'os.unlink(cpath)  # N2-print' 'pass'
mut "claim kept when write fails"       'os.unlink(path)  # N2-write' 'pass'
# review round 5: reviewer mutants RM1..RM8 and mutants for the R4-1/2/3/10/11/12 fixes
mut "RM1 times compared as text"        'r["_ts"] = parse_t(r["t"])' 'parse_t(r["t"]); r["_ts"] = r["t"]'
mut "RM2 symlink not resolved"          'real = os.path.realpath(cdir)' 'real = os.path.abspath(cdir)'
mut "RM3 pr dropped from claim state"   'state = "%d|%d|%s|%s|%s" % (r["pr"], r["round"]' 'state = "%d|%d|%s|%s|%s" % (0, r["round"]'
mut "RM4 time dropped from claim state" 'r["event"], r["t"], r.get("head", ""))' 'r["event"], "", r.get("head", ""))'
mut "RM5 loser unlinks holder claim"    'return False, str(json.load(f).get("owner", "UNKNOWN")), None' 'return False, str(json.load(f).get("owner", "UNKNOWN")), path'
mut "RM6 stdout dup2 dropped"           'os.dup2(os.open(os.devnull, os.O_WRONLY), 1)  # no second failure at interpreter exit' 'pass'
mut "RM7 event dropped from claim state" '(r["pr"], r["round"], r["event"], r["t"]' '(r["pr"], r["round"], "", r["t"]'
mut "RM8 non-object line check dropped" 'if not isinstance(r, dict):' 'if False:'
mut "head dropped from claim state"     'r["event"], r["t"], r.get("head", ""))' 'r["event"], r["t"], "")'
mut "round dropped from claim state"    '(r["pr"], r["round"], r["event"], r["t"]' '(r["pr"], 0, r["event"], r["t"]'
mut "git error read as no work tree"   'die("git cannot tell whether the claims dir is in a work tree (rc %d): %s" % (r.returncode, err[:200]))' 'return None'
mut ".git ancestor not checked"         'and not has_git_entry(anc):' ':'
mut "git stdout decoded strictly"       'os.path.realpath(os.fsdecode(r.stdout).rstrip("\n"))' 'os.path.realpath(r.stdout.decode("utf-8").rstrip("\n"))'
mut "unknown older event ignored"       'if r["event"] not in ACTIONS and r["event"] != CLOSED:' 'if False:'
mut "negative round accepted"           'if r["round"] < 0:' 'if False:'
mut "blank owner accepted"              'a.owner and a.owner.strip())' 'a.owner)'
mut "item spaces kept"                  't = "_".join(str(v).split()) if v is not None else ""' 't = " ".join(str(v).split()) if v is not None else ""'
mut "null item printed as None"         't = "_".join(str(v).split()) if v is not None else ""' 't = "_".join(str(v).split())'
[ $fails -eq 0 ] && { echo "ALL PASS"; exit 0; } || { echo "$fails FAILED"; exit 1; }
