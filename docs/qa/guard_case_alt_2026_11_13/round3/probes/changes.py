"""changes.py - round-3 fixer: every probe row whose verdict on the round-3 guard differs from bd0036bd (base).

Usage: python3 -I changes.py OUT_DIR
Reads the probe-set outputs written by batch7.sh / batch_post.sh (columns: id, [tool,] base, r2, fix, label;
rv_sets_fix10.tsv has the explore script first; probe_extra.txt has a header row). A verdict is
`<exit>/<classes>` (`0/-` allow, `2/P` block class P, ...). Prints one TSV row per change:
set, id, tool, base, fix, kind, label, where kind is one of
  newly-blocked   base allows, round 3 blocks
  newly-allowed   base blocks, round 3 allows
  class-changed   both block (or both allow) with other classes
A file that is missing or has no data rows is reported on stderr as BLIND and the exit status is 1 (a set that
was not read is never counted as "no change").
"""
import os
import sys

SETS = [  # file, set name, has tool column, has explore prefix, has header
    ("explore0_fix10.txt", "explore0", True, False, False),
    ("extra1_fix10.txt", "extra1", False, False, False),
    ("extra2_fix10.txt", "extra2", False, False, False),
    ("mix_fix10.txt", "mix", False, False, False),
    ("surv1_fix10.txt", "surv1", False, False, False),
    ("surv2_fix10.txt", "surv2", False, False, False),
    ("rv_sets_fix10.tsv", "rv", True, True, False),
    ("probe_extra.txt", "extra", False, False, True),
]


def blocked(v):
    return v.startswith("2/")


def main():
    out = sys.argv[1]
    rc = 0
    for fname, name, tool, prefix, header in SETS:
        path = os.path.join(out, fname)
        rows = 0
        try:
            lines = open(path, encoding="utf-8").read().splitlines()
        except OSError:
            lines = []
        for i, ln in enumerate(lines):
            if header and i == 0:
                continue
            f = ln.split("\t")
            if prefix:
                f = f[1:]
            if len(f) < (6 if tool else 5):
                continue
            if tool:
                rid, tl, base, _r2, fix, label = f[0], f[1], f[2], f[3], f[4], f[5]
            else:
                rid, tl, base, _r2, fix, label = f[0], "Bash", f[1], f[2], f[3], f[4]
            if "/" not in base or "/" not in fix:
                continue
            rows += 1
            if base == fix:
                continue
            if blocked(fix) and not blocked(base):
                kind = "newly-blocked"
            elif blocked(base) and not blocked(fix):
                kind = "newly-allowed"
            else:
                kind = "class-changed"
            print("\t".join([name, rid, tl, base, fix, kind, label]))
        if rows == 0:
            print("BLIND %s: no data rows read" % path, file=sys.stderr)
            rc = 1
        else:
            print("read %s: %d rows" % (name, rows), file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
