#!/usr/bin/env python3
"""List literal-class CODE hits of a scan TSV whose line was ADDED by the branch (vs a base commit).

usage: branch_added_literals.py <root> <base> <scan.tsv>
Prints: path:line<TAB>kind<TAB>text for every literal code hit on an added line.
Control: prints to stderr how many added lines were seen and how many literal hits matched them.
"""
import re
import subprocess
import sys

root, base, tsv = sys.argv[1:4]
diff = subprocess.run(["git", "-C", root, "diff", "-U0", base, "--", "."], capture_output=True, text=True, check=True).stdout
added = {}
cur = None
for ln in diff.splitlines():
    if ln.startswith("+++ "):
        cur = ln[6:] if ln.startswith("+++ b/") else None
        continue
    m = re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", ln)
    if m and cur:
        start, cnt = int(m.group(1)), int(m.group(2) or 1)
        added.setdefault(cur, set()).update(range(start, start + cnt))
# untracked-but-staged new files are in the diff as well (git diff base -- . compares the working tree)
n_added = sum(len(v) for v in added.values())
hits = 0
any_hits = 0
with open(tsv, encoding="utf-8") as f:
    for row in f:
        c = row.rstrip("\n").split("\t")
        if len(c) < 7 or ":" not in c[0]:
            continue
        path, _, line = c[0].rpartition(":")
        if not line.isdigit():
            continue
        cls, where = c[3], c[4]
        if int(line) in added.get(path, ()):
            any_hits += 1  # positive control: the path:line join sees added lines (any class)
        if cls == "literal" and where == "code" and int(line) in added.get(path, ()):
            hits += 1
            print(f"{c[0]}\t{c[1]}\t{c[6][:160]}")
print(f"CONTROL added_files={len(added)} added_lines={n_added} literal_code_hits_on_added_lines={hits} any_class_hits_on_added_lines={any_hits}", file=sys.stderr)
