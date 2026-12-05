"""Offline pending-change report (no network): compares each item's current content hash with issue_sync_map. Used by the pre-commit hook.
pending = item not mapped on a recorded leg, or its mapped hash differs. Counts only
ids are listed only when --ids is given.

Offline pending-change report: no network, counts and optionally ids.

Purpose:
  Compares each routed item's current content hash with what `issue_sync_map` records
  for the legs already synced, so a pre-commit hook can tell -- without a token, a host
  or a network -- whether the mirror is behind the DB. Pending means: the item is not
  mapped on a recorded leg, or its mapped hash differs on any leg.

Usage:
  `python3 -m issue_sync.offline_status [DB] [--ids]` (default DB
  `docs/workable_items.db`). `--ids` is the only option
  without it, counts only.

Inputs:
  The DB path and, when called as a library, `status(db_path, ids=False, items=None)`.

Outputs:
  `{"items": N, "legs": N, "pending": N}` and, with `--ids`, `"ids": [...]`. Exit 1 when
  anything is pending, 0 when nothing is. Item ids are printed ONLY on request.

Side-effects:
  Opens the DB read-only. Writes nothing, contacts nothing.

Dependencies:
  `payload` (the content hash), `store` (item load, read-only open).

Cross-references:
  docs/scripts/offline_status.md
  docs/scripts/store.md
  docs/scripts/issue_sync.md
  Constitution.md 11.4.300(E).
"""
import sys

from . import payload as pl
from . import store


def status(db_path, ids=False, items=None):
    con = store.open_db(db_path)
    items = store.load_items(con) if items is None else items
    try:
        rows = con.execute("SELECT atm_id, tracker, content_hash FROM issue_sync_map").fetchall()
    except Exception:  # noqa: BLE001 — a missing/unreadable map table is simply no mapping yet, never a crash
        rows = []
    legs = sorted({r["tracker"] for r in rows})
    mapped = {}
    for r in rows:
        mapped.setdefault(r["atm_id"], {})[r["tracker"]] = r["content_hash"]
    pending = []
    for it in items:
        res = pl.prepare(it)
        h = res.get("hash")
        m = mapped.get(it["atm_id"], {})
        if not legs or any(m.get(leg) != h for leg in legs):
            pending.append(it["atm_id"])
    return {"items": len(items), "legs": len(legs), "pending": len(pending), **({"ids": pending} if ids else {})}


def main(argv):
    import json
    db = argv[0] if argv else "docs/workable_items.db"
    r = status(db, ids="--ids" in argv)
    print(json.dumps(r))
    return 1 if r["pending"] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
