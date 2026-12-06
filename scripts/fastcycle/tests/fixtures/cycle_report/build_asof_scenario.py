#!/usr/bin/env python3
"""build_asof_scenario.py - deterministic synthetic tracker DB + git repo for
the T048 restart round-1 R5 regression checks (cycle_report.py and
select_sample.py). Test fixture builder ONLY -- never touches the live
tracker DB or the real repository.

Usage: build_asof_scenario.py OUT_DIR {full|cut|matrix-full|matrix-cut}
  full : every history row and every commit, INCLUDING rows/commits dated
         after the scenario's as-of date (2026-08-23).
  cut  : the same scenario with every item_history row whose on_date is after
         the as-of date deleted and the one post-as-of commit omitted -- i.e.
         the DB/repo exactly as they looked ON the as-of date.
  matrix-full / matrix-cut : the GENERATED window-boundary matrix (T048
         restart round 3, V3-1/V3-2/V3-8 -- see "BOUNDARY MATRIX" below),
         full or cut at the matrix's own as-of. Also writes
         OUT_DIR/repo/review_records/ and OUT_DIR/manifest.json.
A frozen as-of report MUST be byte-identical (body_hash) between the two
(the R5 B1 "delete the future rows" experiment, made deterministic).

Writes OUT_DIR/db.sqlite and OUT_DIR/repo (a git repository).

BOUNDARY MATRIX (matrix-* modes). Round 2 and round 3 each found inclusive
bounds the hand-picked rows below did not sit on (V2-4, then V3-1: a closure
ON window.from, a Reopened row ON the as-of day; V3-2: a commit exactly at
the cutoff instant). The defect class is "an inclusive/exclusive bound
nobody placed a row on", so the matrix is GENERATED from declarative tables
-- every event class x every bound x {one unit outside, exactly on, one unit
inside} -- instead of listing rows by hand:
  WINDOW_CELLS   {closure, Reopened} x {window.from, window.to (= as-of)} x
                 {-1 day, 0, +1 day} x on_date {YYYY-MM-DD, "YYYY-MM-DD 12:00:00"}
  COMMIT_CELLS   {author, committer} instant at {cutoff-1s, cutoff, cutoff+1s}
                 x offset {Z, +05:00} (cutoff = 00:00:00Z of as-of + 1 day)
  REVIEW_CELLS   a round whose end, or (inverted) start, sits at {cutoff-1s,
                 cutoff, cutoff+1s}, plus one round straddling the cutoff
  RULE_CELLS     first-vs-latest closure for the retroactive and the bulk-
                 cluster rules; classifier-population variants (a candidate
                 present only through a Reopened row); the derived CT-009
                 needle (the matrix as-of predates the default needle row)
manifest.json records every cell's RAW facts (rows, commits, rounds) and its
declared dimensions -- NO expected outcome. The expected outcome of every
cell is computed by an independent reference oracle inside each test, which
also fails if a cell has no assertion (tests/test_select_sample_r5_
regression.sh S9, tests/test_cycle_report_red.sh R5-C15).

Scenario (as_of=2026-08-23; tests use --window-days 60 => from 2026-06-24,
--min-per-type 2, --bulk-threshold 3). Hand-derived expectations are stated in
the tests that use this builder, not computed here.
  Bug  ATM-300  Fixed 06-20 (before window), Reopened 06-24 (= window.from,
                boundary row, V2-4), Fixed 06-30
                                       FUTURE: Reopened 09-01, Fixed 09-28 (dir qa/z)
  Bug  ATM-953  Fixed 07-01
  Bug  ATM-1002 Fixed 07-10            (two NON-UTC commits, V2-3)
  Bug  ATM-800  Fixed 06-26, Reopened 07-15 (+1 EXACT duplicate row), Fixed 07-25
  Bug  ATM-277  Fixed 08-20            FUTURE: Reopened 09-05, Fixed 09-20
  Bug  ATM-310  Fixed 08-23 = ON the as-of day (boundary row, V2-4)
  Bug  ATM-1003 Fixed 06-25, its closure row WRITTEN LAST (highest row id) --
                created_at says least-recent, row id says most-recent (V2 SS_N4)
  Task ATM-501/502/503 Completed 07-05 (distinct dirs)
                                       FUTURE: Reopened 09-02, Completed 09-28 (shared dir qa/bulk)
  Task ATM-504  Completed 07-06 whose created_at is 60 s BEFORE its Opened row
                (negative gap: NOT a retroactive registration, V2 SS_N3)
  Task ATM-601/602/603 Completed 07-20 (shared dir qa/realbulk -> genuine bulk cluster)
  Feature ATM-700 Opened+Implemented 08-01, 20 s apart (retroactive registration)
                                       FUTURE: Reopened 09-02, Implemented 09-10
Commits:
  fix(ATM-800): ...   author 07-25T09:00Z committer 07-25T09:20Z
  fix(ATM-800): earlier-authored  author 07-24T08:00Z committer 07-25T11:00Z
                      (the latest COMMITTER instant is not on the latest-AUTHORED commit)
  fix ATM-277 part    author 08-20T09:00Z committer 08-20T09:30Z
  ATM-2770 unrelated  author 08-21T11:00Z committer 08-21T12:00Z (token-boundary trap for ATM-277)
  chore: misc (body names ATM-277)  author 08-22T09:00Z committer 08-22T09:05Z (body-only trap)
  fix ATM-1002 tz-a   author 07-10T09:00+05:00 (04:00Z) committer 09:10+05:00 (04:10Z)
  fix ATM-1002 tz-b   author 07-10T08:00+03:00 (05:00Z) committer 08:30+03:00 (05:30Z)
                      (lexically "08:00+03:00" < "09:00+05:00" although it is LATER)
  fix ATM-310 on as-of day  author 08-23T10:00Z committer 08-23T10:30Z
  fix ATM-310 late    author 08-24T02:00+05:00 (= 08-23T21:00Z) committer
                      08-24T02:30+05:00 (= 08-23T21:30Z) -- inside the as-of day in UTC
  FUTURE rebased ATM-277  author 08-22T09:00Z committer 08-25T09:00Z (rebased:
                      authored before, committed after the cutoff; full mode only)
  FUTURE followup ATM-277  author 09-20T09:00Z committer 09-20T10:00Z  (full mode only)
"""

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 (canonical git-env hermetic scrub line; git_env_class_census.py matches this exact .split() form)
    _ge_os.environ.pop(_ge_v, None)
import datetime
import json
import os
import sqlite3
import subprocess
import sys

AS_OF = "2026-08-23"

ITEMS = [
    ("ATM-300", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-953", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-1002", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-800", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-277", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-501", "Task", "Completed (→ Fixed.md)"),
    ("ATM-502", "Task", "Completed (→ Fixed.md)"),
    ("ATM-503", "Task", "Completed (→ Fixed.md)"),
    ("ATM-601", "Task", "Completed (→ Fixed.md)"),
    ("ATM-602", "Task", "Completed (→ Fixed.md)"),
    ("ATM-603", "Task", "Completed (→ Fixed.md)"),
    ("ATM-700", "Feature", "Implemented (→ Fixed.md)"),
    ("ATM-310", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-1003", "Bug", "Fixed (→ Fixed.md)"),
    ("ATM-504", "Task", "Completed (→ Fixed.md)"),
]

# (atm_id, event_type, by, on_date, reason, evidence_path, created_at)
HISTORY = [
    ("ATM-300", "Opened", "User", "2026-06-04", None, None, "2026-06-04 08:00:00"),
    (
        "ATM-300",
        "Fixed",
        "AI",
        "2026-06-20",
        None,
        "qa/d0/x.log",
        "2026-06-20 10:00:00",
    ),
    (
        "ATM-300",
        "Reopened",
        "User",
        "2026-06-24",
        "manual-testing-detected",
        None,
        "2026-06-24 10:00:00",
    ),
    ("ATM-300", "Fixed", "AI", "2026-06-30", None, "qa/d/x.log", "2026-06-30 10:00:00"),
    (
        "ATM-300",
        "Reopened",
        "User",
        "2026-09-01",
        "manual-testing-detected",
        None,
        "2026-09-01 10:00:00",
    ),
    ("ATM-300", "Fixed", "AI", "2026-09-28", None, "qa/z/y.log", "2026-09-28 10:00:00"),
    ("ATM-953", "Opened", "User", "2026-06-01", None, None, "2026-06-01 08:00:00"),
    ("ATM-953", "Fixed", "AI", "2026-07-01", None, "qa/a/x.log", "2026-07-01 10:00:00"),
    ("ATM-1002", "Opened", "User", "2026-06-02", None, None, "2026-06-02 08:00:00"),
    (
        "ATM-1002",
        "Fixed",
        "AI",
        "2026-07-10",
        None,
        "qa/b/x.log",
        "2026-07-10 10:00:00",
    ),
    ("ATM-800", "Opened", "User", "2026-06-01", None, None, "2026-06-01 08:00:00"),
    ("ATM-800", "Fixed", "AI", "2026-06-26", None, "qa/e/x.log", "2026-06-26 10:00:00"),
    (
        "ATM-800",
        "Reopened",
        "User",
        "2026-07-15",
        "manual-testing-detected",
        None,
        "2026-07-15 10:00:00",
    ),
    (
        "ATM-800",
        "Reopened",
        "User",
        "2026-07-15",
        "manual-testing-detected",
        None,
        "2026-07-15 10:00:00",
    ),
    ("ATM-800", "Fixed", "AI", "2026-07-25", None, "qa/f/x.log", "2026-07-25 10:00:00"),
    ("ATM-277", "Opened", "User", "2026-06-03", None, None, "2026-06-03 08:00:00"),
    ("ATM-277", "Fixed", "AI", "2026-08-20", None, "qa/c/x.log", "2026-08-20 10:00:00"),
    (
        "ATM-277",
        "Reopened",
        "User",
        "2026-09-05",
        "manual-testing-detected",
        None,
        "2026-09-05 10:00:00",
    ),
    ("ATM-277", "Fixed", "AI", "2026-09-20", None, "qa/g/x.log", "2026-09-20 09:00:00"),
]
for n, hh in (("501", "10"), ("502", "11"), ("503", "12")):
    aid = "ATM-" + n
    HISTORY += [
        (aid, "Opened", "User", "2026-06-10", None, None, "2026-06-10 08:00:00"),
        (
            aid,
            "Completed",
            "AI",
            "2026-07-05",
            None,
            f"qa/t{n}/x.log",
            f"2026-07-05 {hh}:00:00",
        ),
        (
            aid,
            "Reopened",
            "User",
            "2026-09-02",
            "manual-testing-detected",
            None,
            f"2026-09-02 {hh}:00:00",
        ),
        (
            aid,
            "Completed",
            "AI",
            "2026-09-28",
            None,
            f"qa/bulk/{n}.log",
            f"2026-09-28 {hh}:00:00",
        ),
    ]
for n, hh in (("601", "10"), ("602", "11"), ("603", "12")):
    aid = "ATM-" + n
    HISTORY += [
        (aid, "Opened", "User", "2026-06-11", None, None, "2026-06-11 08:00:00"),
        (
            aid,
            "Completed",
            "AI",
            "2026-07-20",
            None,
            f"qa/realbulk/{n}.log",
            f"2026-07-20 {hh}:00:00",
        ),
    ]
HISTORY += [
    ("ATM-700", "Opened", "User", "2026-08-01", None, None, "2026-08-01 10:00:00"),
    (
        "ATM-700",
        "Implemented",
        "AI",
        "2026-08-01",
        None,
        "qa/h/x.log",
        "2026-08-01 10:00:20",
    ),
    (
        "ATM-700",
        "Reopened",
        "User",
        "2026-09-02",
        "manual-testing-detected",
        None,
        "2026-09-02 10:00:00",
    ),
    (
        "ATM-700",
        "Implemented",
        "AI",
        "2026-09-10",
        None,
        "qa/i/x.log",
        "2026-09-10 10:00:00",
    ),
    ("ATM-310", "Opened", "User", "2026-06-05", None, None, "2026-06-05 08:00:00"),
    ("ATM-310", "Fixed", "AI", "2026-08-23", None, "qa/j/x.log", "2026-08-23 10:00:00"),
    ("ATM-504", "Opened", "User", "2026-07-06", None, None, "2026-07-06 10:00:00"),
    (
        "ATM-504",
        "Completed",
        "AI",
        "2026-07-06",
        None,
        "qa/t504/x.log",
        "2026-07-06 09:59:00",
    ),
    ("ATM-1003", "Opened", "User", "2026-06-06", None, None, "2026-06-06 08:00:00"),
]
# ATM-1003's closure row is appended LAST so it carries the highest row id
# while its created_at is the least recent of every Bug closure.
HISTORY.append(
    ("ATM-1003", "Fixed", "AI", "2026-06-25", None, "qa/k/x.log", "2026-06-25 10:00:00")
)

# (subject, body, author_date, committer_date, future)
COMMITS = [
    (
        "fix(ATM-800): restore state",
        "",
        "2026-07-25T09:00:00+00:00",
        "2026-07-25T09:20:00+00:00",
        False,
    ),
    (
        "fix(ATM-800): earlier-authored",
        "",
        "2026-07-24T08:00:00+00:00",
        "2026-07-25T11:00:00+00:00",
        False,
    ),
    (
        "fix ATM-277 part",
        "",
        "2026-08-20T09:00:00+00:00",
        "2026-08-20T09:30:00+00:00",
        False,
    ),
    (
        "ATM-2770 unrelated change",
        "",
        "2026-08-21T11:00:00+00:00",
        "2026-08-21T12:00:00+00:00",
        False,
    ),
    (
        "chore: misc",
        "refs ATM-277 in the body only",
        "2026-08-22T09:00:00+00:00",
        "2026-08-22T09:05:00+00:00",
        False,
    ),
    (
        "fix ATM-1002 tz-a",
        "",
        "2026-07-10T09:00:00+05:00",
        "2026-07-10T09:10:00+05:00",
        False,
    ),
    (
        "fix ATM-1002 tz-b",
        "",
        "2026-07-10T08:00:00+03:00",
        "2026-07-10T08:30:00+03:00",
        False,
    ),
    (
        "fix ATM-310 on as-of day",
        "",
        "2026-08-23T10:00:00+00:00",
        "2026-08-23T10:30:00+00:00",
        False,
    ),
    (
        "fix ATM-310 late",
        "",
        "2026-08-24T02:00:00+05:00",
        "2026-08-24T02:30:00+05:00",
        False,
    ),
    (
        "fix ATM-277 rebased",
        "",
        "2026-08-22T09:00:00+00:00",
        "2026-08-25T09:00:00+00:00",
        True,
    ),
    (
        "followup ATM-277",
        "",
        "2026-09-20T09:00:00+00:00",
        "2026-09-20T10:00:00+00:00",
        True,
    ),
]


SCHEMA_SQL = (
    "CREATE TABLE items (atm_id TEXT NOT NULL, type TEXT NOT NULL, status TEXT NOT NULL,"
    " title TEXT NOT NULL DEFAULT '', description TEXT NOT NULL DEFAULT '',"
    " created_at TEXT NOT NULL DEFAULT '2026-06-01 00:00:00',"
    " last_modified TEXT NOT NULL DEFAULT '2026-06-01 00:00:00',"
    " current_location TEXT NOT NULL DEFAULT 'Issues',"
    " representation TEXT NOT NULL DEFAULT 'section');"
    "CREATE TABLE item_history (id INTEGER PRIMARY KEY AUTOINCREMENT, atm_id TEXT NOT NULL,"
    " event_type TEXT NOT NULL, by TEXT, on_date TEXT NOT NULL, reason TEXT,"
    " evidence_path TEXT, created_at TEXT NOT NULL);"
)


def build_db(path, mode):
    conn = sqlite3.connect(path)
    conn.executescript(SCHEMA_SQL)
    conn.executemany("INSERT INTO items (atm_id, type, status) VALUES (?,?,?)", ITEMS)
    rows = [r for r in HISTORY if mode == "full" or r[3] <= AS_OF]
    conn.executemany(
        "INSERT INTO item_history (atm_id, event_type, by, on_date, reason, evidence_path, created_at)"
        " VALUES (?,?,?,?,?,?,?)",
        rows,
    )
    # The CT-009 needle defaults (ATM-953 Fixed 2026-07-28) do not exist here;
    # tests pass --needle-* overrides pointing at ATM-953 Fixed 2026-07-01.
    conn.commit()
    conn.close()


def git(repo, *args, env=None):
    subprocess.run(
        ["git", "-C", repo] + list(args),
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        env=env,
    )


def build_repo(repo, mode):
    os.makedirs(repo)
    git(repo, "init", "-q")
    git(repo, "config", "user.name", "fixture")
    git(repo, "config", "user.email", "fixture@example.invalid")
    git(repo, "config", "commit.gpgsign", "false")
    for subject, body, ad, cd, future in COMMITS:
        if future and mode != "full":
            continue
        env = dict(os.environ, GIT_AUTHOR_DATE=ad, GIT_COMMITTER_DATE=cd)
        msg = subject + ("\n\n" + body if body else "")
        git(repo, "commit", "-q", "--allow-empty", "-m", msg, env=env)


# ===========================================================================
# BOUNDARY MATRIX (matrix-full / matrix-cut). Declarative tables; every cell
# becomes one or more items with their own rows, commits and review rounds.
# Round 4 (V4-1..V4-3, V4-5): the dimension list is no longer hand-picked --
# every field a window / cutoff / exclusion rule READS has a DISAGREEMENT axis
# (the tests inventory the fields the tools read from their source (AST) and
# fail if a field has no axis that actually changes an outcome):
#   on_date      day offset {-1, 0, +1} at each bound x shape {date, datetime,
#                "T" separator, "T" + negative offset whose UTC day differs}
#   created_at   day = on_date day {-1, 0, +1} (created_shift) on every window
#                cell; recency / needle / retroactive-gap rule cells
#   insert order (item_history.id, manifest `seq`) disagrees with created_at
#                order (order_created_vs_seq, needle_seq_vs_created: rows
#                appended LATE)
#   event_type   closure event rotated over Fixed/Implemented/Completed; in-
#                window Updated/Obsolete rows that are NOT closures
#   evidence_path / on_date bulk key: shared dir + raw on_date vs same-day
#                different-shape on_date; an item both bulk AND retroactive
#   commit and review instants: offsets Z, +05:00, -04:00, +05:30 (review: Z,
#                +05:00, -04:00) at cutoff-1s / cutoff / cutoff+1s
# ===========================================================================
M_AS_OF = "2026-05-20"  # predates the default CT-009 needle row (07-28)
M_WINDOW_DAYS = 30  # => window [2026-04-20, 2026-05-20]
M_CUTOFF = "2026-05-21T00:00:00+00:00"  # first instant after the as-of day
M_BULK_THRESHOLD = 3

WINDOW_EVENTS = ("closure", "reopened")
WINDOW_BOUNDS = ("from", "to")
DAY_OFFSETS = (-1, 0, 1)
ON_DATE_FORMATS = ("date", "datetime", "iso_t", "iso_offset")
CREATED_SHIFTS = (-1, 0, 1)
CLOSURE_ROTATION = ("Fixed", "Implemented", "Completed")
COMMIT_WHO = ("author", "committer")
SECOND_OFFSETS = (-1, 0, 1)
COMMIT_TZ = ("Z", "+05:00", "-04:00", "+05:30")
REVIEW_KINDS = [
    ("end", -1),
    ("end", 0),
    ("end", 1),
    ("start", -1),
    ("start", 0),
    ("start", 1),
    ("straddle", None),
]
REVIEW_TZ = ("Z", "+05:00", "-04:00")
RULE_CELLS = (
    "retro_terminal_not_first",
    "retro_terminal_is_retro",
    "bulk_latest_shared",
    "bulk_first_shared",
    "pop_retro_reopen_only",
    "pop_bulk_reopen_only",
    "needle_derived",
    "precedence_bulk_and_retro",
    "bulk_key_raw_on_date",
    "order_created_vs_seq",
    "needle_seq_vs_created",
    "event_noise",
    "retro_gap_boundaries",
    "reopen_block_created_axis",
    "dedup_key_by_reason",
)
TYPE_ROTATION = ("Bug", "Task", "Feature")


def _iso_day(base, days):
    return (
        datetime.date.fromisoformat(base) + datetime.timedelta(days=days)
    ).isoformat()


def _on_date(day, fmt):
    """The on_date shapes of the matrix. iso_offset: the LOCAL day is `day`,
    the UTC day is day + 1 (the tools' day rule is the first 10 chars)."""
    return {
        "date": day,
        "datetime": day + " 12:00:00",
        "iso_t": day + "T12:00:00",
        "iso_offset": day + "T23:30:00-05:00",
    }[fmt]


def _instant(seconds_from_cutoff, tz):
    """M_CUTOFF + seconds, rendered in offset `tz` (the instant is the same)."""
    cut = datetime.datetime.fromisoformat(M_CUTOFF)
    t = cut + datetime.timedelta(seconds=seconds_from_cutoff)
    if tz == "Z":
        return t.astimezone(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%S+00:00")
    sign = 1 if tz[0] == "+" else -1
    off = datetime.timezone(
        sign * datetime.timedelta(hours=int(tz[1:3]), minutes=int(tz[4:6]))
    )
    return t.astimezone(off).isoformat()


def matrix_cells():
    """Generate every cell. Returns a list of dicts:
    {cell_id, kind, dims, items: [{atm_id, type, rows: [(event, by, on_date,
    reason, evidence_path, created_at)], late_rows: [...same shape, inserted
    AFTER every other row of the matrix], commits: [(subject, author,
    committer)], rounds: [(started_at, ended_at, tokens)]}]}"""
    from_day = _iso_day(M_AS_OF, -M_WINDOW_DAYS)
    bound_day = {"from": from_day, "to": M_AS_OF}
    cells, n = [], [80000]

    def new_id():
        n[0] += 1
        return f"ATM-{int(n[0])}"

    def opened(day="2026-03-01", t="08:00:00"):
        return ("Opened", "User", day, None, None, f"{day} {t}")

    def item(t, rows=None, late=None, commits=None, rounds=None, aid=None):
        return {
            "atm_id": aid or new_id(),
            "type": t,
            "rows": rows or [],
            "late_rows": late or [],
            "commits": commits or [],
            "rounds": rounds or [],
        }

    # WINDOW_CELLS ---------------------------------------------------------
    i = 0
    for ev in WINDOW_EVENTS:
        for bound in WINDOW_BOUNDS:
            for off in DAY_OFFSETS:
                for fmt in ON_DATE_FORMATS:
                    for shift in CREATED_SHIFTS:
                        aid = new_id()
                        day = _iso_day(bound_day[bound], off)
                        on_date = _on_date(day, fmt)
                        created = _iso_day(day, shift) + " 10:00:00"
                        closure_ev = CLOSURE_ROTATION[(i // 3) % 3]
                        if ev == "closure":
                            rows = [
                                opened(),
                                (
                                    closure_ev,
                                    "AI",
                                    on_date,
                                    None,
                                    f"qa/m/{aid}/x.log",
                                    created,
                                ),
                            ]
                        else:
                            rows = [
                                opened(),
                                (
                                    closure_ev,
                                    "AI",
                                    "2026-03-15",
                                    None,
                                    f"qa/m/{aid}/x.log",
                                    "2026-03-15 10:00:00",
                                ),
                                (
                                    "Reopened",
                                    "User",
                                    on_date,
                                    "manual-testing-detected",
                                    None,
                                    created,
                                ),
                            ]
                        cells.append(
                            {
                                "cell_id": f"window/{ev}/{bound}/{int(off):+d}/{fmt}/created{int(shift):+d}",
                                "kind": "window",
                                "dims": {
                                    "event": ev,
                                    "bound": bound,
                                    "offset_days": off,
                                    "on_date_format": fmt,
                                    "created_shift_days": shift,
                                    "closure_event": closure_ev,
                                },
                                "items": [item(TYPE_ROTATION[i % 3], rows, aid=aid)],
                            }
                        )
                        i += 1

    # COMMIT_CELLS: a closure in the window, one baseline commit long before
    # the cutoff, and the cell commit whose author OR committer instant is at
    # cutoff + offset (the other instant 2 h before the cutoff).
    for who in COMMIT_WHO:
        for off in SECOND_OFFSETS:
            for tz in COMMIT_TZ:
                aid = new_id()
                rows = [
                    opened(),
                    (
                        "Fixed",
                        "AI",
                        "2026-04-30",
                        None,
                        f"qa/m/{aid}/x.log",
                        "2026-04-30 10:00:00",
                    ),
                ]
                base = (f"fix {aid} base", _instant(-36000, "Z"), _instant(-32400, "Z"))
                varied, other = _instant(off, tz), _instant(-7200, "Z")
                cell_commit = (f"fix {aid} cell",) + (
                    (varied, other) if who == "author" else (other, varied)
                )
                cells.append(
                    {
                        "cell_id": f"commit/{who}/{int(off):+d}s/{tz}",
                        "kind": "commit",
                        "dims": {"who": who, "offset_seconds": off, "tz": tz},
                        "items": [
                            item("Bug", rows, commits=[base, cell_commit], aid=aid)
                        ],
                    }
                )

    # REVIEW_CELLS: a baseline round long before the cutoff (1 token) and the
    # cell round (10 tokens); the varied instant is rendered in offset `tz`.
    for who, off in REVIEW_KINDS:
        for tz in REVIEW_TZ:
            aid = new_id()
            rows = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-04-30",
                    None,
                    f"qa/m/{aid}/x.log",
                    "2026-04-30 10:00:00",
                ),
            ]
            base = (_instant(-36000, "Z"), _instant(-32400, "Z"), 1)
            if who == "end":
                cell_round = (_instant(-3600, "Z"), _instant(off, tz), 10)
            elif who == "start":  # inverted round: its start is the varied instant
                cell_round = (_instant(off, tz), _instant(-1800, "Z"), 10)
            else:  # straddles the cutoff
                cell_round = (_instant(-3600, tz), _instant(3600, tz), 10)
            cid = (
                f"review/{who}/{int(off):+d}s/{tz}"
                if off is not None
                else f"review/straddle/{tz}"
            )
            cells.append(
                {
                    "cell_id": cid,
                    "kind": "review",
                    "dims": {"who": who, "offset_seconds": off, "tz": tz},
                    "items": [item("Task", rows, rounds=[base, cell_round], aid=aid)],
                }
            )

    # RULE_CELLS -----------------------------------------------------------
    for cid in RULE_CELLS:
        items = []
        if cid == "retro_terminal_not_first":
            # first closure 20 s after Opened, the TERMINAL one days later
            it = item("Feature")
            it["rows"] = [
                opened("2026-04-25", "10:00:00"),
                (
                    "Implemented",
                    "AI",
                    "2026-04-25",
                    None,
                    "qa/m/{}/a.log".format(it["atm_id"]),
                    "2026-04-25 10:00:20",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-28",
                    "manual-testing-detected",
                    None,
                    "2026-04-28 10:00:00",
                ),
                (
                    "Implemented",
                    "AI",
                    "2026-05-02",
                    None,
                    "qa/m/{}/b.log".format(it["atm_id"]),
                    "2026-05-02 10:00:00",
                ),
            ]
            items.append(it)
        elif cid == "retro_terminal_is_retro":
            # first closure row written BEFORE Opened (negative gap), the
            # terminal one 30 s after Opened
            it = item("Bug")
            it["rows"] = [
                opened("2026-04-26", "10:00:00"),
                (
                    "Fixed",
                    "AI",
                    "2026-04-22",
                    None,
                    "qa/m/{}/a.log".format(it["atm_id"]),
                    "2026-04-22 10:00:00",
                ),
                (
                    "Fixed",
                    "AI",
                    "2026-04-26",
                    None,
                    "qa/m/{}/b.log".format(it["atm_id"]),
                    "2026-04-26 10:00:30",
                ),
            ]
            items.append(it)
        elif cid == "bulk_latest_shared":
            for k in range(3):
                it = item("Task")
                it["rows"] = [
                    opened(),
                    (
                        "Completed",
                        "AI",
                        "2026-04-22",
                        None,
                        "qa/m/{}/x.log".format(it["atm_id"]),
                        f"2026-04-22 1{int(k)}:00:00",
                    ),
                    (
                        "Completed",
                        "AI",
                        "2026-05-05",
                        None,
                        f"qa/m/bulklatest/{int(k)}.log",
                        f"2026-05-05 1{int(k)}:00:00",
                    ),
                ]
                items.append(it)
        elif cid == "bulk_first_shared":
            for k in range(3):
                it = item("Task")
                it["rows"] = [
                    opened(),
                    (
                        "Completed",
                        "AI",
                        "2026-04-23",
                        None,
                        f"qa/m/bulkfirst/{int(k)}.log",
                        f"2026-04-23 1{int(k)}:00:00",
                    ),
                    (
                        "Completed",
                        "AI",
                        "2026-05-06",
                        None,
                        "qa/m/{}/x.log".format(it["atm_id"]),
                        f"2026-05-06 1{int(k)}:00:00",
                    ),
                ]
                items.append(it)
        elif cid == "pop_retro_reopen_only":
            it = item("Bug")
            it["rows"] = [
                opened("2026-03-10", "10:00:00"),
                (
                    "Fixed",
                    "AI",
                    "2026-03-10",
                    None,
                    "qa/m/{}/x.log".format(it["atm_id"]),
                    "2026-03-10 10:00:20",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-05-01",
                    "manual-testing-detected",
                    None,
                    "2026-05-01 10:00:00",
                ),
            ]
            items.append(it)
        elif cid == "pop_bulk_reopen_only":
            for k in range(3):
                it = item("Bug")
                it["rows"] = [
                    opened(),
                    (
                        "Fixed",
                        "AI",
                        "2026-03-12",
                        None,
                        f"qa/m/popbulk/{int(k)}.log",
                        f"2026-03-12 1{int(k)}:00:00",
                    ),
                    (
                        "Reopened",
                        "User",
                        "2026-05-03",
                        "manual-testing-detected",
                        None,
                        f"2026-05-03 1{int(k)}:00:00",
                    ),
                ]
                items.append(it)
        elif cid == "precedence_bulk_and_retro":
            # V4-3: three items that are BOTH a bulk cluster (shared dir +
            # on_date, >= threshold) AND retroactive (closure 20 s after
            # Opened): the bulk rule takes precedence.
            for k in range(3):
                it = item("Task")
                it["rows"] = [
                    opened("2026-05-08", f"1{int(k)}:00:00"),
                    (
                        "Completed",
                        "AI",
                        "2026-05-08",
                        None,
                        f"qa/m/bothbulk/{int(k)}.log",
                        f"2026-05-08 1{int(k)}:00:20",
                    ),
                ]
                items.append(it)
        elif cid == "bulk_key_raw_on_date":
            # One dir, one calendar day, three on_date SHAPES: the bulk key is
            # the raw on_date (contract: "one on_date"), so these are three
            # groups of one -- a day-keyed rule would make one bulk cluster.
            for k, od in enumerate(
                ("2026-05-09", "2026-05-09 10:00:00", "2026-05-09T10:00:00")
            ):
                it = item("Task")
                it["rows"] = [
                    opened(),
                    (
                        "Completed",
                        "AI",
                        od,
                        None,
                        f"qa/m/bulkraw/{int(k)}.log",
                        f"2026-05-09 1{int(k)}:00:00",
                    ),
                ]
                items.append(it)
        elif cid == "order_created_vs_seq":
            # Recency = (closure created_at, row id, atm_id). Written AFTER the
            # as-of day (created 05-23, backdated on_date 05-10) so these are
            # the most recent Bug closures. Y and Z tie on created_at; Y's
            # closure row is appended LATE (higher row id) although Y's atm_id
            # sorts lower -- row id, not atm_id, breaks the tie.
            x, y, z = item("Bug"), item("Bug"), item("Bug")
            x["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-05-10",
                    None,
                    "qa/m/{}/x.log".format(x["atm_id"]),
                    "2026-05-23 12:00:00",
                ),
            ]
            y["rows"] = [opened()]
            y["late_rows"] = [
                (
                    "Fixed",
                    "AI",
                    "2026-05-10",
                    None,
                    "qa/m/{}/x.log".format(y["atm_id"]),
                    "2026-05-23 11:00:00",
                )
            ]
            z["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-05-10",
                    None,
                    "qa/m/{}/x.log".format(z["atm_id"]),
                    "2026-05-23 11:00:00",
                ),
            ]
            items += [x, y, z]
        elif cid == "needle_seq_vs_created":
            # The derived needle is the as-of-day closure with the highest row
            # id; this row is appended LAST although its created_at is older
            # than other as-of-day closures.
            it = item("Feature")
            it["rows"] = [opened()]
            it["late_rows"] = [
                (
                    "Implemented",
                    "AI",
                    M_AS_OF,
                    None,
                    "qa/m/{}/x.log".format(it["atm_id"]),
                    "2026-05-17 10:00:00",
                )
            ]
            items.append(it)
        elif cid == "event_noise":
            # In-window rows that are NOT closures (Updated, Obsolete): not a
            # candidate (its only closure predates the window).
            it = item("Task")
            it["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-03-20",
                    None,
                    "qa/m/{}/x.log".format(it["atm_id"]),
                    "2026-03-20 10:00:00",
                ),
                ("Updated", "AI", "2026-04-25", None, None, "2026-04-25 10:00:00"),
                (
                    "Obsolete",
                    "User",
                    "2026-05-01",
                    "duplicate",
                    None,
                    "2026-05-01 10:00:00",
                ),
            ]
            items.append(it)
        elif cid == "retro_gap_boundaries":
            # Opened -> closure db_write gap 0 s, 59 s (retroactive), 60 s,
            # -1 s (not).
            for k, closed_at in enumerate(
                ("10:00:00", "10:00:59", "10:01:00", "09:59:59")
            ):
                it = item("Feature")
                it["rows"] = [
                    opened("2026-05-11", "10:00:00"),
                    (
                        "Implemented",
                        "AI",
                        "2026-05-11",
                        None,
                        "qa/m/{}/x.log".format(it["atm_id"]),
                        "2026-05-11 " + closed_at,
                    ),
                ]
                items.append(it)
        elif cid == "reopen_block_created_axis":
            # Closed in the window AND reopened in it by on_date, with the
            # Reopened row's created_at day OUTSIDE the window (written a day
            # late / a day early) -- the reopen numerator's key field.
            a, b = item("Bug"), item("Bug")
            a["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-04-25",
                    None,
                    "qa/m/{}/x.log".format(a["atm_id"]),
                    "2026-04-25 10:00:00",
                ),
                (
                    "Reopened",
                    "User",
                    M_AS_OF,
                    "manual-testing-detected",
                    None,
                    "2026-05-21 10:00:00",
                ),
            ]
            b["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-04-20",
                    None,
                    "qa/m/{}/x.log".format(b["atm_id"]),
                    "2026-04-20 09:00:00",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-20",
                    "manual-testing-detected",
                    None,
                    "2026-04-19 10:00:00",
                ),
            ]
            items += [a, b]
        elif cid == "dedup_key_by_reason":
            # The exact-duplicate key is EVERY content column but id: two
            # Reopened rows that differ only in `by`, only in `reason`, or only
            # in `created_at`, are distinct events; the last row is an exact
            # duplicate of the first Reopened row (removed).
            it = item("Bug")
            it["rows"] = [
                opened(),
                (
                    "Fixed",
                    "AI",
                    "2026-04-24",
                    None,
                    "qa/m/{}/x.log".format(it["atm_id"]),
                    "2026-04-24 10:00:00",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-26",
                    "manual-testing-detected",
                    None,
                    "2026-04-26 10:00:00",
                ),
                (
                    "Reopened",
                    "AI",
                    "2026-04-26",
                    "manual-testing-detected",
                    None,
                    "2026-04-26 10:00:00",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-26",
                    "gate-detected",
                    None,
                    "2026-04-26 10:00:00",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-26",
                    "manual-testing-detected",
                    None,
                    "2026-04-26 10:05:00",
                ),
                (
                    "Reopened",
                    "User",
                    "2026-04-26",
                    "manual-testing-detected",
                    None,
                    "2026-04-26 10:00:00",
                ),
            ]
            items.append(it)
        # needle_derived: no items of its own -- the oracle derives the needle
        # from every row of the matrix (closures exist ON the as-of day).
        cells.append(
            {
                "cell_id": "rule/" + cid,
                "kind": "rule",
                "dims": {"rule": cid},
                "items": items,
            }
        )
    return cells


def insertion_order(cells):
    """THE insert order (item_history.id order) of every row in full mode: each
    item's rows in cell/item order, then every item's late_rows."""
    out = []
    for c in cells:
        for it in c["items"]:
            out += [(it["atm_id"], k, r) for k, r in enumerate(it["rows"])]
    for c in cells:
        for it in c["items"]:
            out += [
                (it["atm_id"], len(it["rows"]) + k, r)
                for k, r in enumerate(it["late_rows"])
            ]
    return out


def _row_visible(row, mode):
    return mode == "matrix-full" or row[2][:10] <= M_AS_OF


def _instant_visible(iso, mode):
    return mode == "matrix-full" or datetime.datetime.fromisoformat(
        iso
    ) < datetime.datetime.fromisoformat(M_CUTOFF)


def build_matrix(out, mode):
    cells = matrix_cells()
    conn = sqlite3.connect(os.path.join(out, "db.sqlite"))
    conn.executescript(SCHEMA_SQL)
    all_items = [it for c in cells for it in c["items"]]
    conn.executemany(
        "INSERT INTO items (atm_id, type, status) VALUES (?,?,?)",
        [(it["atm_id"], it["type"], "Fixed (→ Fixed.md)") for it in all_items],
    )
    conn.executemany(
        "INSERT INTO item_history (atm_id, event_type, by, on_date, reason, evidence_path, created_at)"
        " VALUES (?,?,?,?,?,?,?)",
        [(aid,) + r for aid, _k, r in insertion_order(cells) if _row_visible(r, mode)],
    )
    conn.commit()
    conn.close()

    repo = os.path.join(out, "repo")
    os.makedirs(repo)
    git(repo, "init", "-q")
    git(repo, "config", "user.name", "fixture")
    git(repo, "config", "user.email", "fixture@example.invalid")
    git(repo, "config", "commit.gpgsign", "false")
    root_env = dict(
        os.environ,
        GIT_AUTHOR_DATE="2026-01-01T00:00:00+00:00",
        GIT_COMMITTER_DATE="2026-01-01T00:00:00+00:00",
    )
    git(repo, "commit", "-q", "--allow-empty", "-m", "matrix root", env=root_env)
    git(repo, "branch", "-q", "matrix-root")
    # One branch per item, each forked from the root, so a commit omitted in
    # matrix-cut (a tip) never changes another commit's sha: the full and cut
    # reports must be byte-identical, evidence_path (git_log#<sha>) included.
    for it in all_items:
        if not it["commits"]:
            continue
        git(repo, "checkout", "-q", "-b", "item-" + it["atm_id"], "matrix-root")
        for subject, ad, cd in it["commits"]:
            if not (_instant_visible(ad, mode) and _instant_visible(cd, mode)):
                continue
            env = dict(os.environ, GIT_AUTHOR_DATE=ad, GIT_COMMITTER_DATE=cd)
            git(repo, "commit", "-q", "--allow-empty", "-m", subject, env=env)

    # Review records live INSIDE the repo root (untracked) so their
    # evidence_path is repo-relative and identical in the full and cut reports.
    rr = os.path.join(repo, "review_records")
    os.makedirs(rr)
    for it in all_items:
        for k, (s, e, tok) in enumerate(it["rounds"]):
            if not (_instant_visible(s, mode) and _instant_visible(e, mode)):
                continue
            d = os.path.join(rr, it["atm_id"])
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, f"r{int(k)}.json"), "w", encoding="utf-8") as fh:
                json.dump(
                    {
                        "schema": "review-record/v1",
                        "item_id": it["atm_id"],
                        "started_at": s,
                        "ended_at": e,
                        "tokens": tok,
                    },
                    fh,
                )

    # The manifest is the SAME in both modes: the full raw facts. Every row
    # carries `seq`, its position in the full-mode insert order (item_history.
    # id order: in matrix-cut the invisible rows are skipped, so ids shift but
    # the relative order is the same).
    cols = ("event_type", "by", "on_date", "reason", "evidence_path", "created_at")
    seq_of = {(aid, k): seq for seq, (aid, k, _r) in enumerate(insertion_order(cells))}
    manifest = {
        "as_of": M_AS_OF,
        "window_days": M_WINDOW_DAYS,
        "cutoff": M_CUTOFF,
        "bulk_threshold": M_BULK_THRESHOLD,
        "dimensions": {
            "window_events": WINDOW_EVENTS,
            "window_bounds": WINDOW_BOUNDS,
            "day_offsets": DAY_OFFSETS,
            "on_date_formats": ON_DATE_FORMATS,
            "created_shifts": CREATED_SHIFTS,
            "closure_rotation": CLOSURE_ROTATION,
            "commit_who": COMMIT_WHO,
            "second_offsets": SECOND_OFFSETS,
            "commit_tz": COMMIT_TZ,
            "review_kinds": REVIEW_KINDS,
            "review_tz": REVIEW_TZ,
            "rule_cells": RULE_CELLS,
        },
        "cells": [
            {
                "cell_id": c["cell_id"],
                "kind": c["kind"],
                "dims": c["dims"],
                "items": [
                    {
                        "atm_id": it["atm_id"],
                        "type": it["type"],
                        # strict=True on all three: the row/commit/round tuples are
                        # built to the shapes declared at the top of this file (6, 3
                        # and 3 fields) and each is already unpacked to that width
                        # above. A wrong-width tuple would otherwise produce a
                        # manifest with fields silently missing, and the report under
                        # test would be compared against a FICTIONAL fixture.
                        "rows": [
                            dict(
                                zip(cols, r, strict=True), seq=seq_of[(it["atm_id"], k)]
                            )
                            for k, r in enumerate(it["rows"] + it["late_rows"])
                        ],
                        "commits": [
                            dict(
                                zip(
                                    ("subject", "author_date", "committer_date"),
                                    cm,
                                    strict=True,
                                )
                            )
                            for cm in it["commits"]
                        ],
                        "rounds": [
                            dict(
                                zip(
                                    ("started_at", "ended_at", "tokens"),
                                    rd,
                                    strict=True,
                                )
                            )
                            for rd in it["rounds"]
                        ],
                    }
                    for it in c["items"]
                ],
            }
            for c in cells
        ],
    }
    with open(os.path.join(out, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=1, sort_keys=True)


def main(argv):
    modes = ("full", "cut", "matrix-full", "matrix-cut")
    if len(argv) != 2 or argv[1] not in modes:
        print(__doc__, file=sys.stderr)
        return 2
    out, mode = argv
    os.makedirs(out, exist_ok=True)
    if mode.startswith("matrix-"):
        build_matrix(out, mode)
        return 0
    build_db(os.path.join(out, "db.sqlite"), mode)
    build_repo(os.path.join(out, "repo"), mode)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
