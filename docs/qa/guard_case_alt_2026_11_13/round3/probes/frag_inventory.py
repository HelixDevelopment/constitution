"""frag_inventory.py - round-3 fixer: the consumer-side inventory paragraph and table of the round-3 README.

Usage: python3 -I frag_inventory.py SCORE_FILE GUARD=LABEL [GUARD=LABEL ...]
  SCORE_FILE   out/score_fix10.txt (score.py output, one "== <guard>: cells ..." line per guard)
  GUARD=LABEL  a guard name of score.py and the label of its table row, in table order
Reads the cell list from inventory.py (the same code that made the cells) and the twin verdicts from
out/inventory_twins.tsv. Prints Markdown: the cell count by grid and single cells, the oracle's control
needles, and one table row per guard. Exit 1 when a control needle fails, a score row is missing, or the twin
file and the cell list disagree.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import inventory as inv  # noqa: E402

ROW = re.compile(r"^== (\S+): cells (\d+) ok (\d+) MISSED\(silent allow\) (\d+) FALSE-POSITIVE (\d+) "
                 r"fail-closed\(F\) (\d+) class-differs (\d+)$")


def main():
    score = sys.argv[1]
    want = [a.split("=", 1) for a in sys.argv[2:]]
    cs = inv.cells()
    grid = 0  # the same loops as inventory.cells(): the grid comes first, the single cells after it
    for _wid, wt in inv.WRAP:
        for rid0, _rt in inv.ROUTE:
            if rid0 == "heredocpipe" and "\n" in wt:
                continue
            grid += 2 if rid0 == "pipe" else 1
    extra = len(cs) - grid
    tw = {}
    for ln in open(os.path.join(inv.OUT, "inventory_twins.tsv"), encoding="utf-8"):
        i, b, d = ln.rstrip("\n").split("\t")
        tw[i] = (b, d)
    bad = 0
    if set(tw) != {c[0] for c in cs}:
        print("BLIND: inventory_twins.tsv and the cell list differ", file=sys.stderr)
        return 1
    exp = {c[0]: c[2] for c in cs}
    ran = sum(1 for i in tw if tw[i][0] == "ran")
    tmo = sum(1 for i in tw if tw[i][0] == "timeout")
    rid = {c[0]: c[0].split(".")[0] for c in cs}

    def route(r):
        return [i for i in tw if rid[i] == r and i.count(".") == 2 and i.split(".")[1] in dict(inv.WRAP)]

    pos = tw.get("direct.pipe") == ("ran", "ran")
    neg = route("none") + route("file") + route("devstdin_none")
    neg_ok = all(tw[i][0] == "no" for i in neg)
    dev = route("devstdin")
    dev_ran = sum(1 for i in dev if tw[i][0] == "ran")
    pf = route("pathfile")
    pf_no = sum(1 for i in pf if tw[i][0] == "no")
    fcells = [i for i in exp if exp[i] == "F"]
    if not pos or not neg_ok:
        bad = 1
    print("**Consumer side** (`probes/inventory.py`, %d cells): %d compound shapes × %d routes (%d grid cells,"
          " the heredoc-pipe route left out for multi-line shapes and `bash -s` added for the plain pipe), plus"
          " %d single cells." % (len(cs), len(inv.WRAP), len(inv.ROUTE), grid, extra))
    print()
    print("Control needles of the oracle: the twin of `direct.pipe` (`L | sh`) is `%s` in bash and `%s` in dash"
          " (positive control); bash runs %d of the %d twins, does not run %d, and %d timed out (each twin runs in"
          " its own process group, killed on a timeout); all %d grid cells of the routes `none`, `file` and"
          " `C < /dev/stdin` with nothing piped are `%s` in bash (negative controls). PE-20: of the %d grid cells"
          " `L | C < /dev/stdin`, bash runs %d (the path names the pipe); of the %d grid cells `L | C <"
          " /tmp/r3_no_such_file`, bash runs none (%d `no`): these and the single cells with expectation F (%d"
          " cells in all) are blocked by design and counted apart." % (
              tw.get("direct.pipe", ("?", "?"))[0], tw.get("direct.pipe", ("?", "?"))[1], ran, len(tw),
              len(tw) - ran - tmo, tmo, len(neg), "no" if neg_ok else "NOT ALL no", len(dev), dev_ran, len(pf),
              pf_no, len(fcells)))
    print()
    print("| Guard | cells | agree with bash | MISSED (silent allow) | false positive | fail-closed (F) |"
          " blocked with another class |")
    print("|---|---|---|---|---|---|---|")
    rows = {}
    for ln in open(score, encoding="utf-8"):
        m = ROW.match(ln.rstrip("\n"))
        if m:
            rows[m.group(1)] = m.groups()[1:]
    for g, label in want:
        if g not in rows:
            print("BLIND: no score row for %s" % g, file=sys.stderr)
            return 1
        r = rows[g]
        if int(r[0]) != len(cs):
            print("BLIND: %s has %s cells, %d expected" % (g, r[0], len(cs)), file=sys.stderr)
            return 1
        print("| %s | %s |" % (label, " | ".join(r)))
    return bad


if __name__ == "__main__":
    sys.exit(main())
