#!/usr/bin/env python3
"""Delivery ledger of the context hooks (context-efficiency plan, WP4): append-only, hash-chained, hashes and ids only.

Purpose : keep, per (session, agent key), which anchors reached the context at which level (listed, card, full), so a
          hook can emit a card once and block a high-risk action whose `must` rules are not at level full.
Usage   : delivery_log.py report --session <id> [--state-dir <dir>] [--root <dir>]
          Prints one tab-separated line per missing anchor: agent, anchor id, needed level, level held.
Exit    : 0 report written (also when nothing is missing) / 2 the ledger is unreadable or its chain is broken
          (a ledger that cannot be read is never read as empty by the hooks either).
Library : append(), read_rows(), replay(), level() are used by context_hook.py. Rows hold event, agent key, anchor ids,
          line ranges, byte counts, catalog hash and a sequence number; never prompt, command or path text (plan 2.5).
Side-effects: append() writes one 0600 file per session under the state directory (0700). Nothing else is written.
"""
import argparse
import fcntl
import hashlib
import json
import os
import sys
import time

MAX_LEDGER_BYTES = 16 * 1024 * 1024
LEVELS = ("listed", "card", "full")


class LedgerError(Exception):
    pass


def state_dir(explicit=None):
    d = explicit or os.environ.get("HELIX_CONTEXT_STATE_DIR")
    if not d:
        home = os.environ.get("HOME")
        if not home:
            raise LedgerError("no state directory: HOME and HELIX_CONTEXT_STATE_DIR are unset")
        d = os.path.join(home, ".local", "state", "helix-context")
    return d


def valid_session(s):
    return isinstance(s, str) and 0 < len(s) <= 200 and "\x00" not in s


def ledger_path(sdir, session):
    return os.path.join(sdir, "ledger-" + hashlib.sha256(session.encode("utf-8", "replace")).hexdigest()[:24] + ".jsonl")


def agent_key(agent_id):
    """`main` for the conversation itself, a hash of the agent id for a child (ids are opaque, never logged raw)."""
    if not agent_id:
        return "main"
    return "a-" + hashlib.sha256(str(agent_id).encode("utf-8", "replace")).hexdigest()[:16]


def _chain(prev, row):
    body = json.dumps(row, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return hashlib.sha256((prev + body).encode()).hexdigest()[:16]


def read_rows(path):
    """All rows, chain verified. A missing file is a new session (empty). Anything else wrong raises LedgerError."""
    try:
        st = os.stat(path)
    except FileNotFoundError:
        return []
    except OSError as exc:
        raise LedgerError("ledger not readable: %s" % type(exc).__name__)
    if st.st_size > MAX_LEDGER_BYTES:
        raise LedgerError("ledger too large")
    rows, prev = [], ""
    try:
        with open(path, encoding="utf-8") as fh:
            for n, line in enumerate(fh, 1):
                try:
                    r = json.loads(line)
                    h = r["h"]
                    body = {k: v for k, v in r.items() if k != "h"}
                except (ValueError, KeyError, AttributeError, TypeError, RecursionError):
                    raise LedgerError("ledger row %d is not valid" % n)
                if r.get("seq") != n or _chain(prev, body) != h:
                    raise LedgerError("ledger chain broken at row %d" % n)
                prev = h
                rows.append(r)
    except (OSError, UnicodeDecodeError) as exc:
        raise LedgerError("ledger not readable: %s" % type(exc).__name__)
    return rows


TAIL_BYTES = 1024 * 1024
LOCK_WAIT_SECONDS = 3.0


def tail_row(path):
    """The last row of a ledger without reading the whole file: (seq, h), or (0, "") for a new session.
    Only the last line is checked for shape; the whole chain is verified by read_rows (readers), not here (bounded cost)."""
    try:
        size = os.stat(path).st_size
    except FileNotFoundError:
        return 0, ""
    except OSError as exc:
        raise LedgerError("ledger not readable: %s" % type(exc).__name__)
    if size == 0:
        return 0, ""
    if size > MAX_LEDGER_BYTES:
        raise LedgerError("ledger too large")
    try:
        with open(path, "rb") as fh:
            fh.seek(max(0, size - TAIL_BYTES))
            data = fh.read()
    except OSError as exc:
        raise LedgerError("ledger not readable: %s" % type(exc).__name__)
    if not data.endswith(b"\n"):
        raise LedgerError("ledger last row is not complete")
    last = data[:-1].rsplit(b"\n", 1)[-1]
    if size > TAIL_BYTES and b"\n" not in data[:-1]:
        raise LedgerError("ledger last row is too large")
    try:
        r = json.loads(last.decode("utf-8"))
        return int(r["seq"]), str(r["h"])
    except (ValueError, KeyError, TypeError, AttributeError, UnicodeDecodeError, RecursionError):
        raise LedgerError("ledger last row is not valid")


def _lock(fh):
    """Exclusive lock, waited for at most LOCK_WAIT_SECONDS (a hook must never wait unbounded behind other agents)."""
    end = time.monotonic() + LOCK_WAIT_SECONDS
    while True:
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            return
        except OSError:
            if time.monotonic() >= end:
                raise LedgerError("ledger lock not obtained in %.0f s" % LOCK_WAIT_SECONDS)
            time.sleep(0.02)


def append(path, row, verify=True):
    """Append one row under an exclusive lock; seq and chain are assigned here. Raises LedgerError on any problem.
    verify=True re-reads and checks the whole chain first (exact, O(rows)); verify=False continues from the last row only
    (O(1): used by the dual-mode shadow rows, where the whole ledger is not otherwise needed)."""
    d = os.path.dirname(path) or "."
    try:
        os.makedirs(d, mode=0o700, exist_ok=True)
        fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_APPEND, 0o600)
    except OSError as exc:
        raise LedgerError("ledger not writable: %s" % type(exc).__name__)
    with os.fdopen(fd, "r+", encoding="utf-8") as fh:
        _lock(fh)
        if verify:
            rows = read_rows(path)
            prev = rows[-1]["h"] if rows else ""
            n = len(rows)
        else:
            n, prev = tail_row(path)
        row = dict(row)
        row["seq"] = n + 1
        row["h"] = _chain(prev, {k: v for k, v in row.items() if k != "h"})
        fh.seek(0, os.SEEK_END)
        fh.write(json.dumps(row, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + "\n")
        fh.flush()                    # no fsync: the ledger is session state, a lost row only lowers a credit
    return row["seq"]


def _merge(ranges):
    out = []
    for a, b in sorted(ranges):
        if out and a <= out[-1][1] + 1:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return out


def replay(rows, key):
    """State of one agent key since its last compaction row."""
    st = {"card": set(), "cover": {}, "chars": 0, "pending": [], "want": {"must": [], "should": []},
          "compactions": 0, "started": False, "stale": False, "noted": False}
    for r in rows:
        if r.get("agent") != key:
            continue
        k = r.get("kind")
        if k == "compact":
            st = {"card": set(), "cover": {}, "chars": 0, "pending": [], "want": st["want"],
                  "compactions": st["compactions"] + 1, "started": False, "stale": st["stale"], "noted": False}
        elif k == "start":
            st["started"] = True
        elif k == "stale":
            st["stale"] = True
        elif k == "fresh":
            st["stale"] = False
        elif k == "note":
            st["noted"] = True
        elif k == "card":
            st["card"].update(r.get("ids", []))
        elif k == "emit":
            st["chars"] += int(r.get("chars", 0))
        elif k == "pending":
            st["pending"] = list(r.get("ids", []))
        elif k == "select":
            st["want"] = {"must": list(r.get("must", [])), "should": list(r.get("should", []))}
        elif k == "read":
            for i in r.get("ids", []):
                c = st["cover"].get(i)
                if c is None or c["fsha"] != r.get("fsha") or c["total"] != r.get("total"):
                    c = st["cover"][i] = {"fsha": r.get("fsha"), "total": r.get("total"), "ranges": [], "t": set()}
                c["ranges"] = _merge(c["ranges"] + [list(x) for x in r.get("lines", [])])
                c["t"].add(r.get("tcount"))
    return st


def covers_all(c):
    total = c.get("total")
    return isinstance(total, int) and total > 0 and c["ranges"] == [[1, total]]


def level(st, anchor, key, cur_sha=None, tcount_now=None):
    """(level, why). `full` needs every line, the same rule text as now and, in a child, a proven compaction state."""
    c = st["cover"].get(anchor)
    if c is not None and covers_all(c):
        if cur_sha is not None and c["fsha"] != cur_sha:
            return ("card" if anchor in st["card"] else "listed"), "rule text changed since it was read"
        if key == "main":
            return "full", ""
        if tcount_now is not None and c["t"] == {tcount_now}:
            return "full", ""
        return ("card" if anchor in st["card"] else "listed"), "child compaction state not proven"
    if anchor in st["card"]:
        return "card", ""
    return "listed", ""


def report(path, root):
    rows = read_rows(path)
    keys = sorted({r.get("agent") for r in rows if r.get("agent")})
    lines = []
    for k in keys:
        st = replay(rows, k)
        for need, ids in (("full", st["want"]["must"]), ("card", st["want"]["should"])):
            for i in ids:
                have, _ = level(st, i, k, None, None if k != "main" else None)
                if LEVELS.index(have) < LEVELS.index(need):
                    lines.append("%s\t%s\t%s\t%s" % (k, i, need, have))
    return lines


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("report")
    r.add_argument("--session", required=True)
    r.add_argument("--state-dir", default=None)
    a = ap.parse_args(argv)
    try:
        if not valid_session(a.session):
            raise LedgerError("invalid session id")
        lines = report(ledger_path(state_dir(a.state_dir), a.session), None)
    except LedgerError as exc:
        sys.stderr.write("delivery_log: %s\n" % exc)
        return 2
    sys.stdout.write("".join(l + "\n" for l in lines))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
