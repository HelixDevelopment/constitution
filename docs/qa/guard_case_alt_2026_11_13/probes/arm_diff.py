#!/usr/bin/env python3
"""arm_diff.py — differential of case-arm bodies after an alternation: guard before the fix vs after it.

Purpose : the case-alternation fix changes how the guard reads the statement right after the last pattern
          (the arm body) and the words before it. Before the fix that body was a pipeline element (its cwd
          change was put back, its input was "the previous pattern word"); after the fix it is a plain
          statement. This script sends a grid of arm bodies x following commands x layouts x working
          directories to both guards and lists every text the guard before the fix blocks and the fixed
          guard allows (a "flip"), with the classes each reported. For each flip the guard before the fix
          also judges the same text with a single pattern (`a|b)` -> `b)`, `a|b|c)` -> `c)`): a flip is
          EXPLAINED when the old block was class U only and the old guard allows the single-pattern text
          (the bar was the only reason: the false positive this change removes); any other flip is
          UNEXPLAINED and must be fixed. Texts the fixed guard blocks and the old one allowed are listed
          too, with the old guard's single-pattern verdict: "stricter (single-pattern blocked too)" when
          the old guard blocks the same text written with one pattern (the fix makes an alternation read
          like a single pattern), "stricter (beyond single-pattern)" otherwise.
Usage   : python3 -I arm_diff.py BASE_GUARD NEW_GUARD OUT_TSV
          ARMDIFF_JOBS=<n> guard processes in parallel (default 3)
          ARMDIFF_SET=main|extra  the grid (default main: BODIES x CONTS); extra: EXTRA, arm bodies that
                   change the working directory indirectly (a function call, several statements, a group,
                   a subshell, `command cd`, ...), with the delete continuations only
Safety  : every text is built here in Python and sent to the guards as JSON on stdin (§11.4.287(D)); no
          shell runs any of it. Trigger tokens are assembled from fragments.
Exit    : 0 no unexplained flip, 1 at least one (listed in OUT_TSV and on stdout), 2 usage error.
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import concurrent.futures
import json
import os
import subprocess
import sys

RM, RF, HM = "r" + "m", "-r" + "f", "/ho" + "me"
HOME = HM + "/casealt-user"


def D(t):
    return "%s %s %s" % (RM, RF, t)


BODIES = [
    "cd /", "cd /tmp/x", "cd ~", "cd ..", "cd " + HM, "cd " + HOME, "pushd /tmp/x", "popd", 'cd "$m"', "cd -",
    "xargs " + D(""), "xargs -0 " + D(""), "sh", "bash", "bash -s", "sh -s", ". /dev/stdin", "source /dev/stdin",
    'eval "$(cat)"', 'read -r d; ' + D('"$d"'), "HOME=/", "HOME=", "export HOME=/tmp/x", "unset HOME",
    "d=" + HM, "set -- " + HM, D("home"), D("~"), D(".."), D(HM), ":",
]
EXTRA = [  # (text before the case, arm body)
    ("g() { cd /tmp/x; }\n", "g"), ("g() { cd /; }\n", "g"), ("", "cd /tmp/x; :"), ("", ": ; cd /tmp/x"),
    ("", "cd /; :"), ("", "{ cd /tmp/x; }"), ("", "( cd /tmp/x )"), ("", "cd /tmp/x && :"),
    ("", "command cd /tmp/x"), ("", "builtin cd /tmp/x"), ("", "\\cd /tmp/x"), ("", "CDPATH=/tmp cd x"),
    ("", "pushd /tmp/x; popd"), ("", "cd /tmp/x || :"),
]
EXTRA_CONTS = [D("casealt-user"), D("home"), D("~"), D("..")]
CONTS = [D("casealt-user"), D("home"), D('"$HOME"'), D("~"), D(".."), D('"$d"'), D('"$1"'), ""]
LAYOUTS = {
    "one-line": 'case "$m" in a|b) %s ;; esac\n',
    "multi-line": 'case "$m" in\n  a|b) %s ;;\nesac\n',
    "three-alt": 'case "$m" in\n  x) : ;;\n  a|b|c) %s ;;\nesac\n',
}
PLACES = [("Bash", HM), ("Bash", HOME + "/proj"), ("Bash", "/"), ("Write", None)]


def payload(text, tool, cwd):
    if tool == "Bash":
        pl = {"tool_name": "Bash", "tool_input": {"command": text}}
        if cwd:
            pl["cwd"] = cwd
        return pl
    return {"tool_name": "Write", "tool_input": {"file_path": "/tmp/casealt-armdiff.sh", "content": text}}


def judge(guard, text, tool, cwd):
    p = subprocess.run([sys.executable, "-I", guard], input=json.dumps(payload(text, tool, cwd)),
                       capture_output=True, text=True, env={"PATH": "/usr/bin:/bin", "HOME": HOME}, timeout=300)
    cls = sorted(set(l.split("class ")[1][0] for l in p.stderr.splitlines() if "§11.4.287 class " in l))
    return p.returncode, ",".join(cls) or "-"


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    base, new, out = sys.argv[1:]
    jobs = max(1, int(os.environ.get("ARMDIFF_JOBS", "3")))
    which = os.environ.get("ARMDIFF_SET", "main")
    if which not in ("main", "extra"):
        print("ARMDIFF_SET must be main or extra, not %r" % which)
        return 2
    grid = [("", b) for b in BODIES] if which == "main" else EXTRA
    conts = CONTS if which == "main" else EXTRA_CONTS
    cases = []
    for lay, fmt in LAYOUTS.items():
        for pre, body in grid:
            for cont in conts:
                text = pre + fmt % body + (cont + "\n" if cont else "")
                name = (pre.strip() + " ; " if pre else "") + body
                for tool, cwd in PLACES:
                    cases.append((lay, name, cont, tool, cwd, text))
    keys = [(g, c[5], c[3], c[4]) for c in cases for g in (base, new)]
    with concurrent.futures.ThreadPoolExecutor(jobs) as ex:
        res = dict(zip(keys, ex.map(lambda k: judge(*k), keys)))
    flips, allowed, stricter, unexplained = [], 0, 0, 0
    for lay, body, cont, tool, cwd, text in cases:
        rb, cb = res[(base, text, tool, cwd)]
        rn, cn = res[(new, text, tool, cwd)]
        if (rn == 2) == (rb == 2):
            continue
        single = text.replace("a|b|c)", "c)").replace("a|b)", "b)")
        rs, cs = judge(base, single, tool, cwd)
        if rn == 2:
            # stricter: does the old guard block the same text with a single pattern too?
            stricter += 1
            verdict = "stricter (single-pattern blocked too)" if rs == 2 else "stricter (beyond single-pattern)"
        else:
            allowed += 1
            ok = cb == "U" and rs != 2
            unexplained += not ok
            verdict = "explained" if ok else "UNEXPLAINED"
        flips.append((lay, body, cont, tool, cwd or "-", "%d/%s" % (rb, cb), "%d/%s" % (rn, cn),
                      "%d/%s" % (rs, cs), verdict))
    with open(out, "w", encoding="utf-8") as fh:
        fh.write("layout\tbody\tafter\ttool\tcwd\tbefore\tafter-fix\tbefore-single-pattern\tverdict\n")
        for f in flips:
            fh.write("\t".join(f) + "\n")
    for f in flips:
        if not f[-1].startswith("stricter"):
            print("FLIP\t" + "\t".join(f))
    print("cases=%d flips(block->allow)=%d unexplained=%d stricter(allow->block)=%d"
          % (len(cases), allowed, unexplained, stricter))
    return 1 if unexplained else 0


if __name__ == "__main__":
    sys.exit(main())
