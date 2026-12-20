#!/usr/bin/env python3
"""Review r7: the README class table (class x code-production / code-test / comment) from a scanner --tsv file.
A path is TEST when it starts with `tests/`, its basename starts with `test_`, ends in `_test.sh` / `_test.py`, or
contains `.test.` (the README's own rule, read literally: only the top-level `tests/` directory). Usage: class_table.py <scan.tsv>"""
import collections, os, sys
c = collections.Counter()
for row in open(sys.argv[1], encoding="utf-8"):
    p = row.rstrip("\n").split("\t")
    if p[0] == "path:line":
        continue
    path = p[0].rsplit(":", 1)[0]
    cls = p[3].split(":")[0]
    b = os.path.basename(path)
    parts = path.split("/")
    test = (path.startswith("tests/") or b.startswith("test_") or b.endswith("_test.sh")
            or b.endswith("_test.py") or ".test." in b)
    col = "comment" if p[4] == "comment" else ("test" if test else "prod")
    c[(cls, col)] += 1
for cls in ("derived", "override", "annotated", "literal"):
    print(cls, c[(cls, "prod")], c[(cls, "test")], c[(cls, "comment")])
print("other classes:", sorted({k[0] for k in c} - {"derived", "override", "annotated", "literal"}))
