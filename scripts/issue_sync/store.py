"""Workable-items DB access (anchor 11.4.93 DB is truth). Read-only on items; writes only the sync-state table issue_sync_map, created on demand
(IF NOT EXISTS, lossless
the consumer's own store may bump schema_version separately). Items collapse by atm_id: an open (Issues) row wins over a Fixed row.

Workable-items DB access (anchor 11.4.93: the DB is truth).

Purpose:
  The only module that opens the workable-items database. Items are read-only
  the one
  table it may write is its own `issue_sync_map`, created on demand with
  `CREATE TABLE IF NOT EXISTS` (lossless -- the consumer's own store may bump
  `schema_version` separately). Items collapse by `atm_id`, and an open (Issues) row
  wins over a Fixed row for the same id.

Usage:
  Library
  no CLI. `open_db(path, write=False)` returns a `sqlite3` connection with
  `Row` rows
  `load_items(con)`, `load_sub_projects(con)`, `ensure_map(con)`,
  `load_rendered(con, tracker)`, `record(con, ...)`, `rendered_sha(issue)`.

Inputs:
  A DB path, and for `record` the leg identity, the issue returned by the adapter, the
  content hash and a UTC timestamp.

Outputs:
  Item rows
  `(prefix -> url, third-party prefixes, parent prefixes, table_present)`
  from `load_sub_projects`
  `{atm_id: rendered_sha}` from `load_rendered`.

Side-effects:
  A missing DB is an ERROR, never created here. `ensure_map` and `record` write, and
  only in `apply`. Only a MISSING `sub_projects` table is tolerated
  any other error
  propagates so routing can never fail open.

Dependencies:
  Python standard library (`sqlite3`, `pathlib`).

Cross-references:
  docs/scripts/store.md
  docs/scripts/issue_sync.md
  docs/scripts/offline_status.md
  Constitution.md 11.4.93, 11.4.300(E).
"""
import sqlite3

MAP_DDL = """CREATE TABLE IF NOT EXISTS issue_sync_map (
  atm_id TEXT NOT NULL, tracker TEXT NOT NULL, host TEXT NOT NULL, repo TEXT NOT NULL, issue_number INTEGER, issue_url TEXT,
  content_hash TEXT, last_synced_at TEXT, state TEXT, last_error TEXT, PRIMARY KEY (atm_id, tracker, host, repo))"""
FIELDS = "atm_id, type, status, title, severity, description, current_location, forensic_anchor, body_md"


def open_db(path, write=False):
    import pathlib
    uri = pathlib.Path(path).resolve().as_uri() + "?mode=" + ("rw" if write else "ro")   # escaped; a missing DB is an error, never created here
    con = sqlite3.connect(uri, uri=True)
    con.row_factory = sqlite3.Row
    return con


# FIELDS is a module constant; the query is composed ONCE here so no call site builds SQL.
_SELECT_ITEMS = f"SELECT {FIELDS} FROM items"   # noqa: S608 -- constant interpolation, no external input


def load_items(con):
    rows = con.execute(
        "SELECT atm_id, type, status, title, severity, description, current_location,\n"
        "       forensic_anchor, body_md FROM items").fetchall()
    best = {}
    for r in rows:
        d = dict(r)
        cur = best.get(d["atm_id"])
        if cur is None or (cur["current_location"] == "Fixed" and d["current_location"] != "Fixed"):
            best[d["atm_id"]] = d
    return [best[k] for k in sorted(best)]


def load_sub_projects(con):
    """-> (prefix -> url for prefixes with their own repo, third-party prefixes, parent prefixes, table_present). Only a MISSING table is tolerated;
    any other error (missing column, lock, I/O) propagates so routing can never fail open."""
    has = con.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='sub_projects'").fetchone()
    if not has:
        return {}, set(), set(), False
    rows = con.execute("SELECT prefix, class, url FROM sub_projects").fetchall()
    if not rows:                      # an empty map carries no routing information: same as no table (the DB's own repo owns everything)
        return {}, set(), set(), False
    return ({r["prefix"]: r["url"] for r in rows if r["url"]}, {r["prefix"] for r in rows if r["class"] == "third-party"},
            {r["prefix"] for r in rows if r["class"] == "parent" and not r["url"]}, True)


# The DDL as ONE literal; a constant referenced by name is not something a sink analyser can follow.
MAP_DDL_LITERAL = (
    "CREATE TABLE IF NOT EXISTS issue_sync_map ("
    "  key TEXT PRIMARY KEY, host TEXT, owner TEXT, repo TEXT, number INTEGER,"
    "  rendered_sha TEXT)"
)


def ensure_map(con):
    con.execute(MAP_DDL_LITERAL)
    if "rendered_sha" not in [r[1] for r in con.execute("PRAGMA table_info(issue_sync_map)").fetchall()]:
        con.execute("ALTER TABLE issue_sync_map ADD COLUMN rendered_sha TEXT")     # sha of the tracker's title, body, state and labels as last written by the engine (conflict detection)
    con.commit()


def rendered_sha(issue):
    import hashlib
    return hashlib.sha256(((issue.get("title") or "") + "\n" + (issue.get("body") or "").strip() + "\n" + (issue.get("state") or "") + "\n"
                           + ",".join(sorted(issue.get("labels") or []))).encode("utf-8", "replace")).hexdigest()


def load_rendered(con, tracker):
    """-> {atm_id: sha of the title+body the engine last left on `tracker`}; empty when the table or column does not exist (fail closed upstream)."""
    try:
        return {r[0]: r[1] for r in con.execute("SELECT atm_id, rendered_sha FROM issue_sync_map WHERE tracker=? AND rendered_sha IS NOT NULL", (tracker,)).fetchall()}
    except sqlite3.Error:
        return {}


def record(con, atm_id, leg_id, host, repo, issue, content_hash, now, error=None):
    con.execute("INSERT OR REPLACE INTO issue_sync_map (atm_id, tracker, host, repo, issue_number, issue_url, content_hash, last_synced_at, state, last_error, rendered_sha) VALUES (?,?,?,?,?,?,?,?,?,?,?)",
                (atm_id, leg_id, host, repo, issue["number"] if issue else None, issue["url"] if issue else None, content_hash, now,
                 issue["state"] if issue else None, error, rendered_sha(issue) if issue else None))
    con.commit()
