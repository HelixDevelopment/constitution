#!/usr/bin/env python3
"""census_diff.py <old.tsv> <new.tsv> - review r7 N5 control: every hit of the old scanner is still a hit of the new
scanner with the same (path:line, kind, class, comment). Prints the lost ones (must be none) and counts of the added
ones per kind and class. Exit 0 when nothing is lost, 1 otherwise, 2 on unreadable input."""
import sys
from collections import Counter


def load(p):
    c = Counter()
    with open(p, encoding="utf-8", errors="replace") as fh:
        for ln in fh:
            if ln.startswith(("#", "GAP", "UNREADABLE", "path:line\t")) or not ln.strip():   # header row skipped (r7 fix)
                continue
            # path:line, kind, value, class, comment, direction, text; the value may hold a tab, the text never does
            r = ln.rstrip("\n").rsplit("\t", 4)
            if len(r) != 5:
                continue
            f = r[0].split("\t", 2)
            if len(f) != 3:
                continue
            c[(f[0], f[1], r[1], r[2])] += 1   # path:line, kind, class, comment
    return c


def main():
    if len(sys.argv) != 3:
        print("usage: census_diff.py old.tsv new.tsv", file=sys.stderr)
        return 2
    old, new = load(sys.argv[1]), load(sys.argv[2])
    if not old or not new:
        print("BLIND: an input holds no hit rows", file=sys.stderr)
        return 2
    lost = old - new
    added = new - old
    print(f"old hits {sum(old.values())}, new hits {sum(new.values())}, lost {sum(lost.values())}, added {sum(added.values())}")
    for k, n in sorted(lost.items()):
        print("LOST\t" + "\t".join(k) + f"\t{n}")
    by = Counter()
    for (pl, kind, cls, com), n in added.items():
        by[(kind, cls, com)] += n
    for k, n in sorted(by.items()):
        print("ADDED\t" + "\t".join(k) + f"\t{n}")
    return 0 if not lost else 1


if __name__ == "__main__":
    sys.exit(main())
