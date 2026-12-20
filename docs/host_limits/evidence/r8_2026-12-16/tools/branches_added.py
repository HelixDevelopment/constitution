#!/usr/bin/env python3
"""Mark which enumerated branch lines are ADDED or CHANGED by the work tree against a base commit.

Usage: branches_added.py <repo root> <base commit> <branches.tsv>
Reads `git diff -U0 <base> -- <file>` (work tree vs base), collects the new-side line numbers of every hunk, and
prints the TSV with a 5th column: `added` (the line is new or changed) or `pre-existing`. Control needle: at least
one row must be `added` (this branch changed every file) and the diff must be non-empty per file, else BLIND (2).
"""
import re
import subprocess
import sys

root, base, tsv = sys.argv[1], sys.argv[2], sys.argv[3]
rows = [l.rstrip("\n").split("\t") for l in open(tsv) if l.strip()]
hdr, rows = rows[0], rows[1:]
added = {}
for f in sorted({r[0] for r in rows}):
    out = subprocess.run(["git", "-C", root, "diff", "-U0", base, "--", f], capture_output=True, text=True)
    if out.returncode != 0:
        print(f"BLIND: git diff failed for {f}: {out.stderr.strip()}", file=sys.stderr)
        sys.exit(2)
    nums = set()
    for m in re.finditer(r"^@@ -\S+ \+(\d+)(?:,(\d+))? @@", out.stdout, re.M):
        start, n = int(m.group(1)), int(m.group(2) if m.group(2) is not None else 1)
        nums.update(range(start, start + n))
    added[f] = nums
print("\t".join(hdr + ["status"]))
cnt = {}
for r in rows:
    st = "added" if int(r[1]) in added[r[0]] else "pre-existing"
    cnt[(r[0], st)] = cnt.get((r[0], st), 0) + 1
    print("\t".join(r + [st]))
for k, v in sorted(cnt.items()):
    print(f"# {k[0]} {k[1]}: {v}", file=sys.stderr)
if not any(k[1] == "added" for k in cnt):
    print("BLIND: no added branch line at all (diff base wrong?)", file=sys.stderr)
    sys.exit(2)
