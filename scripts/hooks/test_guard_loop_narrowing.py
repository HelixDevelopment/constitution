#!/usr/bin/env python3
"""test_guard_loop_narrowing.py — decision table for the loop-convergence narrowing of the §11.4.287 guard (2026-11-14).

Purpose : the PE-1/PE-5 structure walk fails closed (class X) when a loop keeps changing a value the guard must
          read. Three narrowings decide which statements make a value "relevant" (guard-destructive-paths.py,
          _relevant_names / _stmt_info), and one invariant check lets a loop whose values only COMBINE be followed
          (_loop_invariant):
            N1  a statement sensitive only through a $( ) / backtick body: the body's needs count, not the outer reads;
                an assignment keeps an edge from every name it can take its value from (_edge_names);
            N3  a pipe producer read by a data consumer (a plain filter, or a command that never reads stdin);
            P1  the arguments of a function call count only when the body can let a positional reach a relevant place;
            INV the product of the seen keyed values is followed when one more pass from it stays inside it.
          Each DECISION row pins either that a value which reaches a delete target / a directory change / code
          still fails closed (rc 2 with the named class), or that a value which reaches nothing the guard decides
          on no longer blocks (golden-FALSE, rc 0). The UNIT rows pin the predicates the narrowing is built from.
Usage   : python3 -I scripts/hooks/test_guard_loop_narrowing.py
          GUARD=<path>  test another copy (a mutant, or an older revision)
          LN_JOBS=<n>   guard processes in parallel in the system stage (default 2)
Exit    : 0 all rows pass, 1 at least one failed.
Inputs  : none; every payload is built here in Python and sent to the guard as JSON on stdin (§11.4.287(D));
          nothing in this file is executed by a shell. Trigger tokens are assembled from fragments.
Evidence: gate-logic class only (§11.4.289(C)(2)): it proves the guard's decision on given text.
"""
import concurrent.futures
import importlib.util
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GUARD = os.environ.get("GUARD", os.path.join(HERE, "guard-destructive-paths.py"))
RM, RF = "r" + "m", "-r" + "f"
HM = "/ho" + "me"
MARK = "# guardrails:allow loop-narrowing test\n"   # downgrades H/V/U: the rows below judge P and X only
SCR = "/tmp/work/build_x"
ENVH = {"HOME": HM + "/ln-user"}

passed = failed = 0


def ok(cond, label, detail=""):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL [%s] %s" % (label, detail))


# ---------------------------------------------------------------- unit stage: the predicates, in-process
spec = importlib.util.spec_from_file_location("guard_under_test", GUARD)
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
FN = frozenset({"f"})

for seg, want in [
    ("sed 's/^ *//'", True), ("sed -e 's/-/--/g' -e 's#/#%2F#g'", True), ("sort -u", True), ("tr a b", True),
    ("sed 's/x/y/e'", False), ("sed 's/x/y/w out'", False), ("sed -e 1d", False), ("sed -f s.sed", False),
    ("sort --compress-program=sh", False), ("sort --co=sh", False), ("sh", False), ("f", False),
    ("grep $x", False), ("sed 's/a/b/' < in", False), ("X=1 tr a b", False),
]:
    ok(g._plain_filter(seg, FN) is want, "U plain_filter %r" % seg, "want %s" % want)

for seg, want in [
    ('*-amber*) echo "x $out"', True), ("'#'*) continue ", True), ("printf '%s' \"$v\"", True),
    ("echo $(sh)", False), ("echo `sh`", False), ("read v", False), ("*) sh", False), ("*-a*) f", False),
    ("echo hi < f", False), ("bash", False), ("xargs " + RM, False), ("while read l", False),
]:
    ok(g._data_consumer(seg, FN) is want, "U data_consumer %r" % seg, "want %s" % want)

for text, want in [
    ("echo unknown alias 'x'", False), ('"alias":"%s"', False), ("_alias_rank", False), ("echo PATH", False),
    ("alias ll=ls", True), ("x=1; alias", True), ("eval 'alias' \"sed=sh\"", True), ("command alias a=b", True),
    ("shopt -s expand_aliases", True), ("set -o posix", True), ("PATH=/x", True), ("export PATH", True),
    ("$f() { :; }", True), ("hash -p /x/sh sed", True), ("enable -f x y", True), ("BASH_ENV=x", True),
]:
    ok(bool(g._N3_OFF_RE.search(text)) is want, "U N3 switch %r" % text, "want %s" % want)

for seg, want in [
    ('X="$(mktemp "${D:?}/l.$kind.X")"', set()), ('X="mktemp $y $(mktemp $y)"', {"y"}),
    ("X=$(echo $y)", {"y"}), ('X=$(basename "$y")', {"y"}), ('X="${y}$(mktemp $y)"', {"y"}),
    ("X=$($c $y)", {"c", "y"}), ("X=$(timeout 3 echo $y)", {"y"}), ('X="$(cat f | grep $y)"', set()),
    ("X=$(printf %s $y)", {"y"}), ("X=<(cat $y)", {"y"}), ("X=$(command -v $y)", {"y"}),
]:
    got = set(g._edge_names(seg, g._seg_reads(seg)))
    ok(got == want, "U edge_names %r" % seg, "got %s want %s" % (sorted(got), sorted(want)))

# the loop invariant: product of seen values, refused for other differences or more than MAX_WORLDS
W = g._World
rel = frozenset({"A", "B"})
fd = {}
inv = g._loop_invariant([W("/", {"A": "", "B": ""}, fd, None), W("/", {"A": "1", "B": ""}, fd, None),
                         W("/", {"A": "", "B": "1"}, fd, None)], rel)
ok(inv is not None and sorted((w.env["A"], w.env["B"]) for w in inv) == [("", ""), ("", "1"), ("1", ""), ("1", "1")],
   "U loop_invariant product", repr(inv and [w.env for w in inv]))
ok(g._loop_invariant([W("/", {"A": ""}, fd, None), W("/x", {"A": ""}, fd, None)], rel) is None,
   "U loop_invariant refuses a directory difference")
ok(g._loop_invariant([W("/", {"A": ""}, fd, None), W("/", {"A": ""}, {"f": ("x", "brace")}, None)], rel) is None,
   "U loop_invariant refuses a function-definition difference")
big = [W("/", {"A": str(i), "B": str(j)}, fd, None) for i in range(9) for j in range(9)]
ok(g._loop_invariant(big, rel) is None, "U loop_invariant refuses more than MAX_WORLDS combinations")
inv2 = g._loop_invariant([W("/", {"A": "1"}, fd, None), W("/", {}, fd, None)], rel)
ok(inv2 is not None and sorted(("A" in w.env, w.env.get("A")) for w in inv2) == [(False, None), (True, "1")],
   "U loop_invariant keeps an unset variable as a value")

ictx = ({}, frozenset(), True)
for s, want in (('x="$(cd "$acc" && pwd)"', {"acc"}), ('x=$(sh -c "$acc")', {"acc"}),
                ('x="$(echo "$acc")"', set()), ('printf "%s" "$acc"', set())):
    r = g._inner_rel(s, ictx, 0)
    ok(r is not None and set(r[0]) == want, "U inner_rel %r" % s, "got %r want %r" % (r, want))

unit_fail = failed
print("unit stage: pass=%d fail=%d" % (passed, failed))
if unit_fail:
    print("unit stage failed: the system stage is skipped")
    sys.exit(1)

# ---------------------------------------------------------------- system stage: the guard's decisions
D = lambda t: "%s %s %s" % (RM, RF, t)   # a recursive delete of t
ACC = 'acc=""\nfor g in a b c; do acc="$acc $(basename "$g")"; done\n'          # N1 accumulator
OUT = 'out=""\nwhile read -r l; do out="${out:+$out }$l"; done < /tmp/work/list\n'  # accumulator read by a filter
OPT = ('A=""; B=""\nwhile [ $# -gt 0 ]; do\n  case $1 in\n    -a) A=1 ;;\n    -b) B=x ;;\n  esac\n  shift\ndone\n')
LEDGER = 'led() {\n  local kind="$1"\n  shift\n  F="$(mktemp "${T:?}/l.$kind.XXXXXX")" || return 1\n  printf \'%s\\0\' "$@" >"${F:?}"\n}\n'
NAMES = 'names=()\nfor g in a b c; do names+=("$g"); done\n'

ROWS = [
    # golden-FALSE: the value reaches nothing the guard decides on (blocked as class X before the narrowing)
    ("N1 accumulator only printed", 0, None, ACC + 'printf "%s\\n" "$acc"\n' + D(SCR) + "\n"),
    ("N3 accumulator through a plain filter", 0, None, OUT + "r=$(printf '%s' \"$out\" | sed 's/^ *//')\n"
     + 'echo "$r"\n' + D(SCR) + "\n"),
    ("N3 case alternation read as a pipe", 0, None, OUT + 'case "$out" in *-red*|*-amber*) echo "bad $out" ;; esac\n'
     + D(SCR) + "\n"),
    ("P1 arguments of a body that only writes them", 0, None, LEDGER + NAMES + 'led pend "$p" ${names[@]+"${names[@]}"}\n'
     + D(SCR) + "\n"),
    ("INV option parsing with combining values", 0, None, OPT + 'cd "/tmp/work/${A:-0}${B:-y}"\n' + D("./build") + "\n"),
    # fail closed: the value reaches a delete target, a directory change, a shell or a function that uses it
    ("N1 accumulator used as a delete target", 2, "X", ACC + D('"$acc"') + "\n"),
    ("N1 accumulator used by cd", 2, "X", ACC + 'cd "$acc"\n' + D("./build") + "\n"),
    ("N1 outer read kept by the assignment edge", 2, "P",
     "if [ -n \"$1\" ]; then v=%s; else v=/tmp/work/a; fi\ny=\"$v\"; t=\"$(cat \"$v\")\"\n%s\n"
     % (HM, D('"$y"'))),
    ("N1 names beside a modelled body still count", 2, "P",
     "v=%s\ny=\"$v $(echo mktemp $v)\"\n%s\n" % (HM, D("$y"))),
    ("N1 modelled echo output keeps its names", 2, "P", "v=%s\ny=$(echo \"$v\")\n%s\n" % (HM, D('"$y"'))),
    # two layers (relevance and the strict read) each keep these closed; the combined mutants M7 / M8 open them
    ("N1 accumulator read by a cd inside a substitution", 2, "X", ACC + 'x="$(cd "$acc" && pwd)"\n' + D('"$x"') + "\n"),
    ("N1 accumulator run by a shell inside a substitution", 2, "X", ACC + 'x=$(sh -c "$acc")\n' + D(SCR) + "\n"),
    ("N1 accumulator copied by a modelled echo", 2, "X", ACC + 'x="$(echo "$acc")"\n' + D('"$x"') + "\n"),
    ("N3 accumulator piped into a shell", 2, "X", OUT + "printf '%s' \"$out\" | sh\n" + D(SCR) + "\n"),
    ("N3 sed with the e flag reads code", 2, "X", OUT + "r=$(printf '%s' \"$out\" | sed 's/x/y/e')\n" + D(SCR) + "\n"),
    ("N3 off when an alias is defined", 2, "X", "alias sed=sh\n" + OUT + "r=$(printf '%s' \"$out\" | sed 's/^ *//')\n"
     + D(SCR) + "\n"),
    ("N3 off when PATH is changed", 2, "X", "PATH=/tmp/work/bin:$PATH\n" + OUT
     + "r=$(printf '%s' \"$out\" | sed 's/^ *//')\n" + D(SCR) + "\n"),
    ("P1 arguments of a body that deletes them", 2, "X", 'd() { %s; }\n' % D('"$1"') + NAMES + 'd "${names[@]}"\n'),
    ("P1 arguments that reach a delete through a local", 2, "X",
     'd() { local t="$1"; %s; }\n' % D('"$t"') + NAMES + 'd "${names[@]}"\n'),
    ("INV a combination reaches a protected path", 2, "P", OPT + D('"%s/ln-user/${B}"' % HM) + "\n"),
    ("INV a value that keeps growing is not followed", 2, "X",
     'P=""\nwhile [ $# -gt 0 ]; do P="$P $1"; shift; done\nset -- $P\n' + D('"$1"') + "\n"),
]


def guard(text, tool):
    if tool == "Bash":
        payload = {"tool_name": "Bash", "tool_input": {"command": MARK + text}}
    else:
        payload = {"tool_name": "Write", "tool_input": {"file_path": "/tmp/work/ln_case.sh",
                                                        "content": "#!/bin/bash\n" + MARK + text}}
    env = dict(os.environ, **ENVH)
    p = subprocess.run([sys.executable, "-I", GUARD], input=json.dumps(payload), capture_output=True, text=True,
                       env=env, timeout=300)
    cls = sorted(set(l.split("class ")[1][0] for l in p.stderr.splitlines() if "§11.4.287 class " in l
                     and "BLOCKED" in l))
    return p.returncode, cls, p.stderr


jobs = [(r, tool) for r in ROWS for tool in ("Write", "Bash")]
with concurrent.futures.ThreadPoolExecutor(max_workers=int(os.environ.get("LN_JOBS", "2"))) as ex:
    results = list(ex.map(lambda j: guard(j[0][3], j[1]), jobs))
for ((label, want_rc, want_cls, _t), tool), (rc, cls, err) in zip(jobs, results):
    good = rc == want_rc and (want_cls is None or want_cls in cls)
    ok(good, "S %s (%s)" % (label, tool), "rc=%d classes=%s want rc=%d class=%s | %s"
       % (rc, "".join(cls) or "-", want_rc, want_cls, " | ".join(l for l in err.splitlines() if "BLOCKED" in l)[:300]))

# the strict-read layer on a real file: relevance judges `branch` unused there, the strict read of
# `u+=(--branch "$branch")` still fails closed (class X). Mutant M3 (strict always False) allows it.
# Known precision gap (2026-11-14): this file is allowed by the guard without the narrowing.
_real = os.path.join(os.path.dirname(os.path.dirname(HERE)), "scripts/label-sync/hooks/label-sync-prompt.sh")
if not os.path.exists(_real):
    ok(False, "S real file present", _real)
else:
    _b = open(_real, encoding="utf-8", errors="replace").read()
    _h, _, _r = _b.partition("\n")
    _p = subprocess.run([sys.executable, "-I", GUARD], capture_output=True, text=True, timeout=300,
                        input=json.dumps({"tool_name": "Write", "tool_input": {"file_path": _real,
                                          "content": _h + "\n" + MARK + _r}}), env=dict(os.environ, **ENVH))
    ok(_p.returncode == 2 and "class X" in _p.stderr and "judged unused" in _p.stderr,
       "S strict read keeps label-sync-prompt.sh closed", "rc=%d %s" % (_p.returncode, _p.stderr[:200]))

print("loop narrowing tests: pass=%d fail=%d" % (passed, failed))
sys.exit(1 if failed else 0)
