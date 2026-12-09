#!/usr/bin/env python3
# Round-5 probe (R4-8): does an immutable=1 read (what lumen_mcp.sh uses) see a row that is still only
# in the WAL? Lumen v0.0.42 opens its registry with journal_mode=WAL (internal/store/shared.go:65-66)
# and only checkpoints PASSIVE after an incremental vacuum (:968-970). This builds the same state in a
# scratch dir: a WAL-mode database whose writer connection stays open with autocheckpoint off, one row
# committed before a checkpoint and one after. Run: python3 -I probe_wal_immutable.py <scratch-base>
import os, sqlite3, sys, tempfile
base = tempfile.mkdtemp(dir=sys.argv[1]); db = os.path.join(base, "index.db")
w = sqlite3.connect(db, isolation_level=None)
print("journal_mode:", w.execute("pragma journal_mode=WAL").fetchone()[0])
w.execute("pragma wal_autocheckpoint=0")
w.execute("create table projects(path text)")
w.execute("insert into projects values('/row/checkpointed')")
print("checkpoint:", w.execute("pragma wal_checkpoint(TRUNCATE)").fetchone())
w.execute("insert into projects values('/row/wal-only')")
print("wal bytes:", os.path.getsize(db + "-wal"))
def rows(uri):
    c = sqlite3.connect(uri, uri=True)
    try:
        return sorted(r for (r,) in c.execute("select path from projects"))
    finally:
        c.close()
print("mode=ro (normal reader):", rows("file:%s?mode=ro" % db))
print("mode=ro&immutable=1    :", rows("file:%s?mode=ro&immutable=1" % db))
w.close()
for f in os.listdir(base): os.unlink(os.path.join(base, f))
os.rmdir(base)
