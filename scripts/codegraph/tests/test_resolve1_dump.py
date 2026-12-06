#!/usr/bin/env python3
# Purpose     : emit a canonical, sorted dump of resolution results so two index
#               builds can be compared byte-for-byte by the paired mutation test.
# Usage       : test_resolve1_dump.py <db> <outprefix>
# Inputs      : <db> a CodeGraph sqlite database opened read-only; <outprefix> an output path prefix.
# Outputs     : the dump files named by <outprefix>; non-zero exit on an unreadable database.
# Side-effects: writes only the <outprefix> files.
# Dependencies: python3 (sqlite3, hashlib).
# Cross-refs  : §1.1, §11.4.115(F), scripts/codegraph/codegraph_safe.sh (the single writer entry).
"""Canonical sorted dump of resolution results. usage: dump.py <db> <outprefix>"""
import hashlib
import sqlite3
import sys

db, out = sys.argv[1], sys.argv[2]
c = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
edges = c.execute("""SELECT e.source, e.target, e.kind, IFNULL(e.line,''), IFNULL(e.col,''), IFNULL(e.provenance,''), IFNULL(e.metadata,''),
  s.file_path, s.kind, s.name, s.start_line, t.file_path, t.kind, t.name, t.start_line
  FROM edges e JOIN nodes s ON s.id=e.source JOIN nodes t ON t.id=e.target""").fetchall()
refs = c.execute("""SELECT from_node_id, reference_name, reference_kind, line, col, IFNULL(candidates,''), file_path, language, status, name_tail
  FROM unresolved_refs""").fetchall()
nodes = c.execute("SELECT count(*) FROM nodes").fetchone()[0]
res = {}
for name, rows in (("edges", edges), ("refs", refs)):
    lines = sorted("\t".join(str(x) for x in r) for r in rows)
    blob = ("\n".join(lines) + "\n").encode()
    with open(f"{out}.{name}.tsv", "wb") as _fh:
        _fh.write(blob)
    res[name] = (len(lines), hashlib.sha256(blob).hexdigest())
st = c.execute("SELECT status, count(*) FROM unresolved_refs GROUP BY status").fetchall()
print(f"nodes={nodes} edges={res['edges'][0]} edges_sha={res['edges'][1][:16]} refs={res['refs'][0]} refs_sha={res['refs'][1][:16]} status={st}")
