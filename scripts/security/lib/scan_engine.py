#!/usr/bin/env python3
"""scan_engine -- the secret-scan engine (design rev 3, docs/design; tasks T7 onward).

Purpose: one engine for the history scanner (H) and the working-tree scanner (S). This module grows task by task;
T7 supplies the budgets loader. Stdlib only; run as `python3 -I`.
Revision: 1 | Last modified: 2026-12-21T07:45:34Z
"""
import os
import sys
from dataclasses import dataclass

BUDGET_KEYS = ("source_call_s", "source_call_rss_mb", "max_worktrees", "max_source_file_bytes", "fetch_s",
               "fetch_rss_mb", "mirror_call_s", "mirror_call_rss_mb", "max_mirror_calls", "gitleaks_s",
               "gitleaks_rss_mb", "max_object_bytes", "max_total_bytes", "run_total_s", "disk_floor_bytes",
               "dump_shard_bytes")
_MAX_BUDGET_FILE = 64 * 1024


class EngineError(Exception):
    """An ERROR verdict (exit 2): `reason` is the closed-set token printed on the REASON line."""

    def __init__(self, reason, detail=""):
        super().__init__("%s%s" % (reason, (": " + detail) if detail else ""))
        self.reason = reason
        self.detail = detail


@dataclass(frozen=True)
class Budgets:
    source_call_s: int
    source_call_rss_mb: int
    max_worktrees: int
    max_source_file_bytes: int
    fetch_s: int
    fetch_rss_mb: int
    mirror_call_s: int
    mirror_call_rss_mb: int
    max_mirror_calls: int
    gitleaks_s: int
    gitleaks_rss_mb: int
    max_object_bytes: int
    max_total_bytes: int
    run_total_s: int
    disk_floor_bytes: int
    dump_shard_bytes: int


def load_budgets(path):
    """Parse `key<TAB>value<TAB>unit<TAB>reason` rows; any defect is EngineError('config-budget')."""
    def bad(why):
        return EngineError("config-budget", why)
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as e:
        raise bad("cannot open %s: %s" % (path, e.strerror))
    try:
        st = os.fstat(fd)
        if (st.st_mode & 0o170000) != 0o100000:
            raise bad("not a regular file")
        if st.st_size > _MAX_BUDGET_FILE:
            raise bad("file larger than %d bytes" % _MAX_BUDGET_FILE)
        raw = os.read(fd, _MAX_BUDGET_FILE + 1)
    finally:
        os.close(fd)
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        raise bad("not valid UTF-8")
    vals = {}
    for n, line in enumerate(text.split("\n"), 1):
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 4 or not all(p.strip() for p in (parts[0], parts[1], parts[2], parts[3])):
            raise bad("line %d: need four non-empty tab-separated fields" % n)
        key, val = parts[0], parts[1]
        if key not in BUDGET_KEYS:
            raise bad("line %d: unknown key %s" % (n, key))
        if key in vals:
            raise bad("line %d: duplicate key %s" % (n, key))
        if not val.isascii() or not val.isdigit() or int(val) <= 0:
            raise bad("line %d: %s must be a positive decimal integer" % (n, key))
        vals[key] = int(val)
    missing = [k for k in BUDGET_KEYS if k not in vals]
    if missing:
        raise bad("missing keys: %s" % ",".join(missing))
    return Budgets(**vals)


if __name__ == "__main__":
    sys.stderr.write("scan_engine is a library until T18; no CLI yet\n")
    sys.exit(2)
