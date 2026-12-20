#!/usr/bin/env python3
"""table_coverage.py <enumeration.tsv> <branch_table.tsv> - review r7: every enumerated (file, line) has exactly one
row in the branch table and the table has no row the enumeration lacks. Tab split, never the csv module (a branch text
with an unmatched double quote made csv merge rows in a first check). Control needle: one table key is dropped and
must then be reported missing. Exit 0 covered, 1 gap, 2 blind (needle not seen or unreadable input)."""
import sys


def keys(p):
    out = []
    with open(p, encoding="utf-8") as fh:
        for i, ln in enumerate(fh):
            f = ln.rstrip("\n").split("\t")
            if i == 0 or len(f) < 2:
                continue
            out.append((f[0], f[1]))
    return out


def main():
    try:
        e, t = keys(sys.argv[1]), keys(sys.argv[2])
    except (OSError, IndexError) as exc:
        print("BLIND:", exc)
        return 2
    se, st = set(e), set(t)
    print(f"enumerated {len(e)} rows ({len(se)} keys), table {len(t)} rows ({len(st)} keys)")
    if not t:
        print("BLIND: empty table")
        return 2
    drop = t[0]
    if len(se - (st - {drop})) != len(se - st) + (1 if drop in se else 0) or drop not in se:
        print("BLIND: control needle (one dropped table key) not reported missing")
        return 2
    print(f"control needle: dropping {drop[0]}:{drop[1]} is reported missing")
    miss, extra = sorted(se - st), sorted(st - se)
    dup = len(t) - len(st)
    for m in miss:
        print("MISSING", *m)
    for x in extra:
        print("EXTRA", *x)
    print(f"missing {len(miss)}, extra {len(extra)}, duplicate table rows {dup}")
    return 1 if miss or extra or dup else 0


sys.exit(main())
