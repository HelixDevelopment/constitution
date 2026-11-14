"""sets_table.py - round-3 fixer: the reviewer's sets A and B, as measured by the reviewer's own probe scripts
(probes/rv/explore1.py to explore5.py, sha256 in probes/rv/SOURCE_SHA256) on bd0036bd, da3ac484 and round 3.

Usage: python3 -I sets_table.py RV_SETS_TSV
  RV_SETS_TSV  batch_post.sh output: explore script, id, tool, base, r2, round 3, label
Prints a Markdown table of the set A and set B rows (Bash tool; the Write column says whether the Write row
has the same three verdicts), then the other rows of the scripts that changed against bd0036bd. Exits 1 when a
set A or set B id is missing from the file or a set row is allowed by round 3 (a set row must be blocked), and
when the Write and Bash rows of a set id differ on round 3.
"""
import sys

SET_A = ["X01", "X04", "X05", "X16", "X20", "X22", "X23", "X23m", "Y10", "Y17"]
SET_B = ["X03", "X17", "X18", "X19", "X24", "X25", "X03c", "X17c", "X18c", "X19c", "X24c", "X25c"]


def main():
    rows = {}
    order = []
    for ln in open(sys.argv[1], encoding="utf-8").read().splitlines():
        f = ln.split("\t")
        if len(f) < 7:
            continue
        key = (f[1], f[2])
        rows[key] = f
        if f[1] not in order:
            order.append(f[1])
    rc = 0
    print("| Set | Id | bd0036bd | da3ac484 | round 3 | Write row | What it is |")
    print("|---|---|---|---|---|---|---|")
    for name, ids in (("A", SET_A), ("B", SET_B)):
        for i in ids:
            b = rows.get((i, "Bash"))
            w = rows.get((i, "Write"))
            if b is None:
                print("| %s | %s | MISSING | | | | |" % (name, i))
                rc = 1
                continue
            same = "same" if w is not None and w[3:6] == b[3:6] else ("none" if w is None else "DIFFERS")
            if same == "DIFFERS" or not b[5].startswith("2/"):
                rc = 1
            print("| %s | %s | `%s` | `%s` | `%s` | %s | %s |" % (name, i, b[3], b[4], b[5], same,
                                                                   b[6].replace("|", "\\|")))
    others = [rows[(i, "Bash")] for i in order if (i, "Bash") in rows and i not in SET_A + SET_B]
    print()
    print("Other rows of the same scripts (Bash) whose round-3 verdict differs from bd0036bd:")
    print()
    print("| Id | bd0036bd | da3ac484 | round 3 | What it is |")
    print("|---|---|---|---|---|")
    n_same = 0
    for f in others:
        if f[3] == f[5]:
            n_same += 1
            continue
        print("| %s | `%s` | `%s` | `%s` | %s |" % (f[1], f[3], f[4], f[5], f[6].replace("|", "\\|")))
    print()
    print("%d other Bash rows have the same verdict on bd0036bd and round 3." % n_same)
    return rc


if __name__ == "__main__":
    sys.exit(main())
