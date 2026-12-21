#!/usr/bin/env python3
"""id_allocator.py -- collision-free workable-item id allocation across vehicles and refs.

Documentation (section 11.4.18): docs/guides/id_allocator_guide.md.

WHY   The engine's own allocator (`workable-items add --prefix`, nextID in crud.go) reads ONE
      database: the copy in the working tree. Two vehicles that branch from one base both mint
      `max + 1` from that base, so their ids collide when the second one lands. Measured on
      2026-12-09: CON-679..682 name different items on main and on vehicles; vehicles also minted
      CON-695..715 in commit messages. This tool picks the next id from EVERY place an id can
      already live, and reserves it atomically so two vehicles of one repository cannot take it.

RULE  candidate = 1 + max(ids of every item in every database copy, reserved ids), then the
      candidate is raised past every number that is already MENTIONED anywhere (commit objects,
      tracked text of every tip, tag messages, ref names, every database copy, every
      reservation), so a number already used for something is never issued again. A mention in
      free text does not raise the maximum (free text holds test fixtures such as
      CON-99999999999999999999 and examples such as CON-2100), it only blocks that exact number.
      See the guide, "Departures".

TIPS  every ref (git for-each-ref: branches, remote-tracking refs, tags, notes; each peeled to
      the object it finally names), every stash entry (the refs/stash reflog, with its index and
      untracked commits) and the HEAD of every registered worktree (this one, members, and also
      prunable and locked ones: a detached HEAD is on no ref).

SOURCES (no row is written; see READ SIDE EFFECTS)
  - database copies: the database path (default docs/workable_items.db) in the tree of every tip
    that names a commit or a tree (a tag may name a tree); plus the working-tree copy of this
    worktree and of every MEMBER worktree; plus every --db given (explicit, by design). Each copy
    is read from a private SNAPSHOT of its file, -wal and -journal (a committed copy: the three
    blobs at the tip), never from the original (see READ SIDE EFFECTS). The tables come from
    sqlite's catalogue (the statement PRAGMA main.table_list; never the function pragma_table_list,
    which a table or view of the database can shadow), never from CREATE text: every ordinary and shadow
    table, sqlite_schema included, is read (TEXT and BLOB values as bytes) once sqlite's
    integrity check of THAT table passes (revision 12: a forged covering index can hide a row
    from a query; a table that fails it is CANNOT READ); a virtual table is read through the
    table itself, and only when its text is PROVEN readable (a full-text table whose integrity
    check passes and whose every NULL is proven stored in its shadow table; a table's name
    proves nothing), otherwise it is CANNOT READ: contentless or broken full-text tables, rtree,
    fts5vocab, a module this sqlite lacks, an external-content table with a real NULL cell, and
    a table whose stored NULL cannot be proven without running code defined in the database
    (fail closed; see READ SIDE EFFECTS). A catalogue kind this tool does not know is CANNOT
    READ. Before any table is read, sqlite's b-tree check of the WHOLE file must find no page
    error and must run (revision 12: a table whose root page is pointed at another b-tree, or at
    an empty one, reads other rows or none and passes its own check; else the copy is BLIND).
    items must be ONE ordinary table (a view or a virtual table named items is BLIND) and
    pass its integrity check (else BLIND). items.atm_id is matched on its bytes; title and
    created_at are decoded with surrogateescape (lossless). A table whose NAME, or one of whose
    column names, is not UTF-8 is CANNOT READ; CREATE text that is not UTF-8 is read like any
    other bytes.
  - commit objects (message AND headers, read raw through git cat-file --batch, so no byte of a
    message ends a record early) of every commit reachable from a tip.
  - EVERY blob of every tip tree and every tip that names a blob, whatever its bytes (each
    distinct blob read once). A mention only ever BLOCKS a number, so reading more never makes an
    answer wrong; nothing is skipped as binary. Views read per blob (texts(), revision 6): the
    raw bytes; with a NUL byte anywhere, a code-unit-exact ASCII projection of UTF-16 LE/BE at
    alignments 0-1 and UTF-32 LE/BE at alignments 0-3 (project(): an ASCII code unit is kept,
    any other becomes 0xFF, so no decode can fail and no id is joined to a non-ASCII character);
    markup removed (also with surrounding whitespace), PDF TJ kerning joined, quoted-printable and
    base64 decoded; and, for every container found by PARSING (at offset 0, and by validated magic
    at any other offset: gzip with CRC check, bzip2, xz, zstd (Python 3.14), zip via local header
    or end-of-central-directory record, tar via header checksum, ar, PDF streams by their /Filter
    chain with Adler-32 check, bare zlib), all of this for each member, up to MAX_DEPTH levels.
    Every view and expansion is charged to ONE byte budget per blob, shared by every nesting
    level, sized from MemAvailable // MEMORY_DIVISOR (memory_budget(); no fixed number;
    ID_ALLOCATOR_MEMORY_BUDGET can only lower it). A container that cannot be expanded (damaged
    stream, no reader for the format, encrypted, unknown PDF filter, too deep, over budget) is
    CANNOT READ (see below) after the part that did decode is read. A blob larger than the budget
    is streamed raw in chunks, then CANNOT READ. Commit and tag texts get the same views.
  - annotated tag messages (every tag object reachable from a ref, tag chains followed).
  - ref names (every ref, including names under refs/workable-items/reserved/ that are not
    exactly <PREFIX>-<N>, such as CON-0540.bak).
  - reservations: refs named exactly refs/workable-items/reserved/<PREFIX>-<N>.

PLATFORM AND VISIBILITY  Floors: sqlite >= 3.37.0 (PRAGMA table_list; an older one ignores it and
  answers with no row and no error), git >= 2.45 (`rev-parse --show-ref-format`; GIT_NO_LAZY_FETCH is 2.44), Python >= 3.11; below a floor
  every command is BLIND. A version is not proof, so every reader is checked before an empty or a
  partial answer is trusted, and what cannot be checked is BLIND (exit 2): the table list against
  main.sqlite_schema in both directions; the rows of a table against its count(*); the columns of
  items and of a virtual table against a second reader; a database part against its directory
  listing and its size; git for-each-ref against the ref files (ref format reftable: against git
  show-ref) and against the branch every worktree has checked out; the reservation ref of the
  candidate id looked up by name (a symbolic ref that names no object is in no listing; in the files
  format any such ref under refs/workable-items/reserved/ is BLIND); commit, tag and blob objects
  hashed to their names, the history closed under parents, tree walks against git ls-tree; the
  stash reflog against git log -g; this worktree and every registration present in git worktree
  list; a reservation written with --no-deref and read back. No database copy read at all is BLIND.

MEMBERSHIP (three outcomes for every OTHER registered worktree; see member_worktrees)
  member       git, run inside the listed path, reports this repository's common directory and
               that path as its top level: its working-tree database copy is read.
  not a member PROVEN: a bare entry; a path where git
               reports another common directory or another top level.
  cannot tell  everything else: a registered path that is absent, prunable or not (a worktree moved
               by hand, a locked worktree
               on a drive that is not mounted), a path that cannot be examined (permissions),
               a prunable path that is present but holds no .git link (`git worktree repair`
               could revive it: a conservative default of revision 5, reversible, awaiting
               operator confirmation), git failing inside the path (dubious ownership,
               unreadable .git link, no top level), and a registration that `git worktree list`
               does not list (unreadable or removed gitdir file). `next` and `reserve` are BLIND
               (exit 2); `check` and `audit` give a found result (exit 1) and otherwise UNKNOWN
               (exit 2). Never "free". CANNOT READ (a container whose content cannot be
               expanded, or a table of a database copy whose text cannot be read or proven
               readable, see SOURCES) has the same three answers.

ID DOMAIN  Ids are numbers 1 .. 2^63-1 (the engine's nextID uses int64). Every digit run is bounded
  by parse_digits BEFORE int() (leading zeros dropped, more than 19 significant digits is above
  the bound), so a run of any length is decided without Python's 4300-digit int() limit and
  CON-<4400 zeros>9 is 9 everywhere. A database row or a reservation ref above the bound is BLIND
  naming its source; a given id above it is a usage error; a free-text mention above it can never
  collide with an issuable id, so it is dropped and counted (sources.mentions_out_of_range); no
  id above the bound is ever printed or reserved.

READ SIDE EFFECTS  No database copy is ever opened by sqlite where it lies (revision 10). Its
  path is resolved (a symbolic link is followed to its target, where sqlite keeps -wal and
  -journal); its file, -wal and -journal are read as plain files (opened for reading, without
  waiting, regular files only, at most MemAvailable // 16 bytes each), each twice until both
  reads agree (BLIND after 5 tries while a writer keeps changing it), and copied into a private
  temporary directory; sqlite opens that snapshot, so a row that is only in the -wal is read, a
  hot journal is rolled back in the snapshot, and nothing next to the original changes: not the
  file, not -wal, not -journal, not -shm (an open of the original, even read-only, rewrote its
  -shm: measured 2026-12-15, sqlite 3.46.1), no file is created. -shm is never copied (it is
  rebuilt from -wal). A -journal that names a super-journal is BLIND: playing it back would
  depend on, and could delete, a file outside the snapshot (revision 11; measured on revision 10:
  it was deleted). The snapshot is opened with triggers (also INSTEAD OF triggers of views) and
  foreign-key actions turned off (revision 12; an ON UPDATE CASCADE runs with triggers off,
  measured on sqlite 3.46.1 and 3.53.1), and both are read back where the only write that can
  run them happens (the stored-NULL proof, an UPDATE, rolled back): not inert, or a trigger on
  the shadow table it writes, or any row of the table read back changed by that write, and
  the table is CANNOT READ. No user function, collation or extension is registered, and none is
  loaded. Every git call runs with GIT_NO_LAZY_FETCH=1: in a partial clone a missing object is
  BLIND, never fetched. Titles are compared with ASCII whitespace folded only.

SCAN CACHE AND TIME BUDGET
  A cold scan reads every tracked blob (tens of CPU minutes in a large repository). The result of
  a blob that was read completely (numbers mentioned, out-of-range and unverified-candidate
  counts) is kept in <git common dir>/workable-items-scan-cache/<key>.blobs, keyed by the blob
  name; a blob never changes. <key> covers the bytes of this file, the interpreter, zlib, zstd
  and the prefix, so another scanner reads everything again. Every line carries a checksum bound
  to the key; a missing, damaged, foreign or unreadable file or line means the blob is read
  again, never that it holds nothing. A blob with anything CANNOT READ is never cached. A cache
  that cannot be written is a note. The checksum detects damage, not forgery: who can write the
  git directory can forge it, as that writer can also delete reservation refs. Old files are not
  removed; deleting the directory is always safe. --no-cache neither reads nor writes it.
  --time-budget SECONDS (default 1800): no unread blob is started after it, the answer is BLIND
  and what was read stays cached. It bounds the blob reads only, and may be passed by one blob.

RESERVATION
  `reserve` writes a small JSON note as a git blob and creates
  refs/workable-items/reserved/<PREFIX>-<N> with `git update-ref --stdin` "create", which git
  refuses when the ref already exists. Refs live in the repository's common directory, so every
  worktree of one repository sees them: two allocators racing for one number cannot both win.
  A reservation is never released (ids are never reused, section 11.4.54).
  The first scan can take long, so every source is read a second time right before the ref is
  created (an id seen by either read is used) and a third time right after it. An id that came
  into use meanwhile is refused (exit 1, nothing on stdout, the ref stays); a re-check that
  cannot be completed is BLIND. A writer that does not look at reservations and takes the id
  after that last read is NOT prevented: the engine's allocator still has to be wired to the
  reservations.
  A failed update-ref with no ref there (another process's lock, a stale <ref>.lock) is retried
  for about 3 s, then BLIND naming the lock file; it is never read as a reservation.

USAGE
  id_allocator.py next    [--repo DIR] [--prefix CON] [--db-path REL] [--db FILE ...] [--json]
                          [--time-budget SECONDS] [--no-cache] [--no-tree-scan --allow-partial]
  id_allocator.py reserve [same] [--purpose TEXT] [--id ID]
  id_allocator.py check   ID [same]       (or check --id ID)
  id_allocator.py audit   [same]          ids that name two different items across database copies
  An argument a command does not take (a positional ID on next/audit/reserve, --id on next/audit,
  --purpose on anything but reserve) is a usage error, never ignored. An empty ID is a usage error.

`next --no-tree-scan` does not read tracked text, so its answer is partial: it needs
--allow-partial (a usage error without it, and --allow-partial is a usage error anywhere else).
`next` does NOT reserve: its answer is advisory and another allocator may take the number
first. Only `reserve` makes a number yours.

EXIT  0 ok (next/reserve printed an id; check: the id is free; audit: no collision)
      1 refused or found (check: the id is used or reserved; reserve --id: the id is used or its
        ref exists, or the id came into use while it was being reserved; audit: collisions)
      2 cannot determine (not a git repository, a git command failed, a missing object in a
        partial clone, a database copy that cannot be read or has no items.atm_id column, a
        database copy whose whole-file b-tree check fails or cannot run, items that is not one
        ordinary table or fails its integrity check, a
        database path that is a dangling symbolic link or cannot be examined or resolved (a link
        to a file is read at its target, as sqlite reads it), a part of a copy (file, -wal,
        -journal) that is not a regular file or is larger than MemAvailable // 16, a -journal
        that names a super-journal, a symbolic link stored in a git tree, an id above 2^63-1 in a
        database or reservation, no free id left in the domain, reserve lost MAX_RACE_RETRIES
        reservation races in total, a ref lock that stays, the time budget used up, a reservation
        that cannot be re-checked, a worktree that cannot be told member or not, a container
        that cannot be expanded, an internal error; check with nothing found while a source was
        not read: --no-tree-scan, a worktree that cannot be told or a container that cannot be
        read; audit with no collision while a worktree cannot be told or a container cannot be
        read. `audit --no-tree-scan` is NOT partial: audit reads only database copies, which
        --no-tree-scan does not skip, so it gives 0 or 1). 2 is never a pass.
      64 usage error (bad prefix, bad, empty or out-of-domain given id (1 .. 2^63-1), an argument
        the command does not take, next --no-tree-scan without --allow-partial, a negative
        --time-budget, a --db-path that is empty, absolute or has an empty, '.' or
        '..' part).

No network: only local git objects are read. `git fetch` is the caller's choice.
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import argparse
import base64
import binascii
import bz2
import errno
import functools
import importlib.util
import hashlib
import io
import json
import lzma
import os
import re
import sqlite3
import stat
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import zipfile
import zlib
from collections import Counter
from dataclasses import dataclass, field

EXIT_OK, EXIT_REFUSED, EXIT_BLIND, EXIT_USAGE = 0, 1, 2, 64
RESERVED_NS = "refs/workable-items/reserved/"
MAX_RACE_RETRIES = 50      # lost reservation races only; skipping a used number costs nothing
ID_MAX = 2**63 - 1         # the engine's nextID (crud.go) works in int64
_ID_MAX_DIGITS = str(ID_MAX)
_SHA = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")
MAX_EXPANDED = None                # None: the per-blob byte budget is memory_budget(); a number replaces it (tests)
MEMORY_DIVISOR = 16                # budget = MemAvailable // 16 (guide, "Memory"): peak is about blob + 4 x budget
COPY_LIMIT = None                  # None: the largest database-copy part read is copy_limit(); a number replaces it (tests)
MAX_DEPTH = 3                      # containers inside containers (a .docx in a .zip in a .gz)
_MEMINFO = "/proc/meminfo"
# Platform floors: below one of these a reader can answer with nothing and no error (BLIND, exit 2).
SQLITE_FLOOR = (3, 37, 0)          # PRAGMA table_list; an older sqlite ignores an unknown pragma silently
PYTHON_FLOOR = (3, 11)
GIT_FLOOR = (2, 45)                # `rev-parse --show-ref-format` and the reftable backend (git 2.45.0; the local RelNotes
                                   # 2.45.0.adoc name the backend and `for-each-ref --include-root-refs`; the option itself is in no
                                   # local RelNote, UNCONFIRMED below 2.45 on this host: no older git to run); GIT_NO_LAZY_FETCH 2.44
# ref namespaces that belong to one worktree: for-each-ref lists only those of the worktree it runs in
PER_WORKTREE_NS = ("refs/bisect/", "refs/worktree/", "refs/rewritten/")
REF_TRIES = 3
BUDGET_ENV = "ID_ALLOCATOR_MEMORY_BUDGET"   # bytes; can only LOWER the per-blob budget
TIME_BUDGET = 1800                 # s: default --time-budget; no unread blob is started after it (BLIND)
CACHE_DIR = "workable-items-scan-cache"      # under the git common directory: per-blob mention results
CACHE_LIMIT = 256 << 20            # bytes: a larger cache file is ignored (every blob is read again)
CACHE_FLUSH_SECONDS = 15           # results are saved this often, so an interrupted scan keeps them
LOCK_DELAYS = (0.05, 0.1, 0.2, 0.4, 0.8, 1.6)   # s: waits for another writer's ref lock before BLIND
_BUDGET_LIMIT: int | None = None
try:  # Python 3.14+
    from compression import zstd as _zstd  # type: ignore[import-not-found]
except ImportError:  # pragma: no cover - older Python: a zstd blob is CANNOT READ
    _zstd = None


class Blind(Exception):
    """A source could not be read; the answer cannot be determined (exit 2)."""


class Unreadable(Exception):
    """A blob is a container (compressed stream or archive) whose content cannot be expanded;
    its raw bytes were read, its inner content was not (CANNOT READ: partial, never 'free')."""


class UsageError(Exception):
    """The command line is wrong (exit 64). Only this exception maps to 64."""


@dataclass
class Scan:
    prefix: str
    db_ids: dict = field(default_factory=dict)      # number -> list of (source, atm_id, title, created_at)
    reserved: set = field(default_factory=set)      # numbers
    mentioned: dict = field(default_factory=dict)   # number -> first source label
    sources: dict = field(default_factory=dict)     # counts per source kind
    notes: list = field(default_factory=list)       # human-readable notes (stderr)
    heads: set = field(default_factory=set)         # HEAD of every registered worktree (tips)
    branches: set = field(default_factory=set)      # the ref each worktree has checked out
    worktrees: list = field(default_factory=list)   # every accessible listed worktree
    probe: object = None                            # n -> True when its reservation ref exists
    unknown: list = field(default_factory=list)     # worktrees that cannot be told member or not
    unreadable: list = field(default_factory=list)  # containers whose content cannot be expanded

    def incomplete(self) -> bool:
        return bool(self.unknown or self.unreadable)

    def count(self, key: str, k: int = 1) -> None:
        self.sources[key] = self.sources.get(key, 0) + k

    def note_mention(self, digits, where: str) -> None:
        n = digits if isinstance(digits, int) else parse_digits(digits)
        if n is None:  # above 2^63-1: cannot collide with an issuable id; never raises the maximum
            self.count("mentions_out_of_range")
            return
        self.mentioned.setdefault(n, where)

    def max_authoritative(self) -> int:
        nums = list(self.db_ids) + list(self.reserved)
        return max(nums) if nums else 0

    def used(self, n: int, probe: bool = True) -> str | None:
        """Where n is used, or None. probe=False (reserve): a ref that appeared after the scan is
        met by update-ref, which refuses it, and counts as a lost race."""
        if n in self.reserved:
            return "reserved"
        if n in self.db_ids:
            return "database:" + self.db_ids[n][0][0]
        if n in self.mentioned:
            return self.mentioned[n]
        if probe and self.probe is not None and self.probe(n):
            return "reservation ref in no listing"
        return None

    def next_free(self, probe: bool = True) -> int:
        n = self.max_authoritative() + 1
        while self.used(n, probe) is not None:
            n += 1
        if n > ID_MAX:
            raise Blind(f"no free id left: the next candidate {self.prefix}-{n} is above 2^63-1")
        return n


def git_env() -> dict:
    """The environment of every git call: a read never fetches a missing object of a partial clone
    (GIT_NO_LAZY_FETCH, git >= 2.44; the tool as a whole needs 2.45), and a path argument is never a pathspec pattern."""
    env = dict(os.environ)
    env.update(GIT_NO_LAZY_FETCH="1", GIT_LITERAL_PATHSPECS="1",
               GIT_NO_REPLACE_OBJECTS="1")   # a replacement ref never hides the object it replaces
    return env


def git(repo: str, *args: str, input_bytes: bytes | None = None, check: bool = True) -> bytes:
    proc = subprocess.run(["git", "-C", repo, *args], input=input_bytes,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
    if check and proc.returncode != 0:
        raise Blind(f"git {' '.join(args[:3])} failed ({proc.returncode}): "
                    f"{proc.stderr.decode(errors='replace').strip()[:300]}")
    return proc.stdout


def _sqlite_version() -> tuple:
    return sqlite3.sqlite_version_info


def _python_version() -> tuple:
    return tuple(sys.version_info[:3])


def check_platform(repo: str) -> None:
    """Refuse a platform below a declared floor. A floor is not the proof that a reader can see (a
    library can report a newer version than what it does): every reader has its own control."""
    for what, have, floor in (("sqlite", _sqlite_version(), SQLITE_FLOOR),
                              ("Python", _python_version(), PYTHON_FLOOR)):
        if tuple(have) < floor:
            raise Blind(f"{what} {'.'.join(map(str, have))} is older than the floor "
                        f"{'.'.join(map(str, floor))}: its answers cannot be trusted")
    out = git(repo, "version")
    m = re.match(rb"git version ([0-9]{1,4})\.([0-9]{1,4})", out)
    if not m or (int(m.group(1)), int(m.group(2))) < GIT_FLOOR:
        raise Blind(f"git {out.strip()[:60]!r} is not at least {GIT_FLOOR[0]}.{GIT_FLOOR[1]}: "
                    "its answers cannot be trusted")


def show(text: str) -> str:
    """A path or ref name for a message: bytes that are not UTF-8 are shown as \\xNN."""
    return os.fsencode(text).decode("utf-8", "backslashreplace")


def one_path(out: bytes, what: str) -> str:
    """git prints one path and one newline. The path itself may hold a newline or end in a space,
    so exactly the final newline is removed (never .strip() or .splitlines())."""
    if len(out) < 2 or not out.endswith(b"\n"):
        raise Blind(f"{what}: unexpected output {out[:80]!r}")
    return os.fsdecode(out[:-1])


def id_regex(prefix: str) -> re.Pattern:
    return re.compile(rb"(?<![A-Za-z0-9_])" + re.escape(prefix.encode()) + rb"-([0-9]+)(?![0-9])")


def parse_digits(digits) -> int | None:
    """A run of ASCII digits as a number, or None when it is above 2^63-1. Leading zeros are
    dropped and the length is compared BEFORE int(), so a run of any length is decided without
    reaching Python's 4300-digit int() limit, and CON-<4400 zeros>9 is 9."""
    s = digits.decode("ascii") if isinstance(digits, bytes) else digits
    if not s or not s.isascii() or not s.isdigit():
        raise ValueError(f"not a digit run: {s[:40]!r}")
    t = s.lstrip("0") or "0"
    if len(t) > len(_ID_MAX_DIGITS) or (len(t) == len(_ID_MAX_DIGITS) and t > _ID_MAX_DIGITS):
        return None
    return int(t)


def check_domain(digits, source: str) -> int:
    """One bound for every authoritative input: an id above 2^63-1 is BLIND naming its source."""
    n = parse_digits(digits)
    if n is None:
        shown = digits.decode("ascii") if isinstance(digits, bytes) else digits
        raise Blind(f"{source} holds an id above 2^63-1 ({shown[:24]}..., {len(shown)} digits); "
                    "the engine cannot store it")
    return n


def check_prefix(prefix: str) -> None:
    if not re.fullmatch(r"[A-Z][A-Z0-9]{1,15}", prefix):
        raise UsageError(f"prefix {prefix!r} is not an id prefix (A-Z then A-Z0-9, 2-16 chars)")


def check_db_path(db_path: str) -> None:
    """The database path is a path inside the repository: relative, not empty, and no part of it
    is empty, '.' or '..'."""
    if not db_path or db_path.startswith("/") or any(p in ("", ".", "..") for p in db_path.split("/")):
        raise UsageError(f"--db-path {db_path!r} must be a relative path inside the repository "
                         "(no empty, '.' or '..' part)")


def _text(v) -> str | None:
    """A cell of items as text. Bytes that are not UTF-8 are kept as lone surrogates
    (surrogateescape, revision 9, review r4 S1): the decode is lossless, so two titles that differ
    only in such a byte stay different (with "replace" b"abc \\xff" and b"abc \\xfe" both became
    "abc \\ufffd" and audit merged them; revision 10, F4: every wrong decoder is pinned by a test)."""
    if v is None or isinstance(v, str):
        return v
    if isinstance(v, bytes):
        return v.decode("utf-8", "surrogateescape")
    return str(v)


# the parts of a database copy that hold rows: the file, its write-ahead log and its rollback
# journal. -shm is only an index of the -wal file and is rebuilt from it; it is never copied.
COPY_PARTS = ("", "-wal", "-journal")
SNAPSHOT_TRIES = 5


def _listed(path: str, what: str) -> bool:
    """True when the directory of `path` lists its last part. The second, independent reader of a
    presence: an open or a stat that sees nothing is not proof that nothing is there."""
    try:
        names = os.listdir(os.path.dirname(path) or ".")
    except (FileNotFoundError, NotADirectoryError):
        return False
    except OSError as e:
        raise Blind(f"{what}: its directory cannot be listed ({e.strerror})") from e
    return os.path.basename(path) in names


def _read_part(path: str, label: str) -> bytes | None:
    """One part of a copy, checked: None only when the directory does not list it, and the bytes
    only when they are as many as the file holds. A writer between the two readers: try again."""
    name = os.path.basename(path)
    for _ in range(SNAPSHOT_TRIES):
        data = _read_bytes(path, label)
        if data is None:
            if not _listed(path, f"database copy {label}"):
                return None
            why = "is listed by its directory but cannot be opened (a symbolic link to a missing file?)"
        else:
            try:
                size = os.stat(path).st_size
            except OSError as e:
                why = f"cannot be examined after it was read ({e.strerror})"
                continue
            if size == len(data):
                return data
            why = f"was read short or changed while it was read ({len(data)} of {size} bytes)"
    raise Blind(f"database copy {label}: {name} {why}")


def _read_bytes(path: str, label: str) -> bytes | None:
    """The bytes of one part of a copy, or None when it does not exist. Opened for reading only,
    without waiting (O_NONBLOCK: a FIFO never blocks the open), and read only when the opened file
    is a regular file and at most copy_limit() bytes (revision 11, review r6 F4): a FIFO, a device,
    a directory or a larger part is BLIND, never read and never 'absent'. A symbolic link is
    followed, as sqlite follows it."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except (FileNotFoundError, NotADirectoryError):
        return None
    except OSError as e:
        raise Blind(f"database copy {label}: {os.path.basename(path)} cannot be read ({e.strerror})") from e
    try:   # the type is checked on the opened file, before any read (a directory is not opened as a file)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise Blind(f"database copy {label}: {os.path.basename(path)} is not a regular file")
        limit = copy_limit()
        with open(fd, "rb", closefd=False) as fh:
            data = fh.read(limit + 1)
    except OSError as e:
        raise Blind(f"database copy {label}: {os.path.basename(path)} cannot be read ({e.strerror})") from e
    finally:
        os.close(fd)
    if len(data) > limit:
        raise Blind(f"database copy {label}: {os.path.basename(path)} is larger than {limit} bytes "
                    "(MemAvailable // MEMORY_DIVISOR): it is not read")
    return data


# the last 8 bytes of a rollback journal that names a super-journal (sqlite's aJournalMagic)
_JOURNAL_MAGIC = bytes.fromhex("d9d505f920a163d7")


def _super_journal_check(journal: bytes | None, label: str) -> None:
    """BLIND when the rollback journal of a copy names a super-journal (revision 11, review r6
    note). sqlite writes one for a commit that spans several databases: the journal ends with
    the super-journal's name, its length (4 bytes), a checksum (4 bytes) and _JOURNAL_MAGIC.
    When it plays such a journal back it first asks whether that file EXISTS (no: the commit
    finished, no roll back), and after a roll back it DELETES the file when no journal named in
    it still names it (measured on revision 10: the tool deleted it). Both depend on, or change,
    a file outside the snapshot, so the copy is not read. The record is read the way sqlite reads
    it (from the end of the journal; a length of 0 or larger than the journal, or a checksum that
    matches neither a signed nor an unsigned sum of the name's bytes, means no record: sqlite
    sums C 'char', signed on x86-64, unsigned on arm64). A journal whose first byte is 0 is not
    hot: sqlite never plays it back and never reads the record (journal_mode=PERSIST leaves one).
    Any other record is BLIND, also one sqlite would ignore (a name longer than its VFS allows):
    fail closed."""
    if journal is None or len(journal) < 16 or journal[0] == 0 or journal[-8:] != _JOURNAL_MAGIC:
        return
    n = int.from_bytes(journal[-16:-12], "big")
    ck = int.from_bytes(journal[-12:-8], "big")
    if n == 0 or n > len(journal) - 16:
        return
    name = journal[-16 - n:-16]
    unsigned = sum(name)
    signed = unsigned - 256 * sum(1 for c in name if c >= 128)
    if (ck - signed) & 0xFFFFFFFF and (ck - unsigned) & 0xFFFFFFFF:
        return
    raise Blind(f"database copy {label}: its -journal names a super-journal (an interrupted commit "
                "that spans several databases): whether it committed depends on a file outside the "
                "copy, and rolling it back could delete that file; finish the transaction with "
                "sqlite3, then run again")


def snapshot(path: str, label: str, dest: str) -> None:
    """Copy the database file, its -wal and its -journal into `dest` (a new private directory) as
    copy.db, copy.db-wal, copy.db-journal (revision 10, review r5 F3). sqlite never opens the
    original: opening it, even read-only, rewrites its -shm (measured, sqlite 3.46.1) and a
    read-only open cannot roll back a hot journal. The snapshot is consistent: every part is read
    twice and the two reads must agree (a writer between them: try again, BLIND after
    SNAPSHOT_TRIES). `path` is the resolved path of the file (read_db): the parts are read next to
    it, where sqlite keeps them. A journal that names a super-journal is BLIND before anything is
    written (_super_journal_check)."""
    for _ in range(SNAPSHOT_TRIES):
        first = {sfx: _read_part(path + sfx, label) for sfx in COPY_PARTS}
        if first[""] is None:
            raise Blind(f"database copy {label} disappeared while it was read")
        if all(_read_part(path + sfx, label) == data for sfx, data in first.items()):
            _super_journal_check(first["-journal"], label)
            for sfx, data in first.items():
                if data is not None:
                    with open(os.path.join(dest, "copy.db" + sfx), "wb") as fh:
                        fh.write(data)
            return
    raise Blind(f"database copy {label} changed while it was read ({SNAPSHOT_TRIES} tries)")


def _qname(name: bytes) -> str:
    """A quoted table or column name for SQL. A name that is not UTF-8 raises UnicodeDecodeError,
    which read_tables turns into CANNOT READ (Python's sqlite3 takes SQL text as UTF-8 only)."""
    return '"' + name.decode("utf-8").replace('"', '""') + '"'


def _ids_in_rows(rows, rx, table: str) -> list[tuple[bytes, str]]:
    found = []
    for row in rows:
        for v in row:   # TEXT and BLOB both arrive as bytes; numbers and NULL carry no id
            if isinstance(v, bytes):
                found.extend((m.group(1), table) for m in rx.finditer(v))
    return found


def _make_inert(con: sqlite3.Connection) -> None:
    """Turn off what runs code defined in the database when the snapshot is written (revision 12;
    the stored-NULL proof of _stored_nulls is the one write that can): triggers
    (SQLITE_DBCONFIG_ENABLE_TRIGGER, which also covers the INSTEAD OF triggers of a view) and
    foreign-key actions (measured, sqlite 3.46.1 and 3.53.1: an ON UPDATE CASCADE still runs with
    triggers off when foreign_keys is on). A Python without setconfig, or a build that refuses,
    cannot: nothing is raised here, _is_inert then reads False and no proof runs (fail closed).
    Revision 13 (review r8 F1, F2): also views (SQLITE_DBCONFIG_ENABLE_VIEW: sqlite then refuses every
    read through a view, so no SQL stored in the database can answer a read with text that depends on
    the connection's state) and untrusted schema functions (SQLITE_DBCONFIG_TRUSTED_SCHEMA). Whether
    views are off is read back by _views_off; a database that holds a view read where they cannot be
    switched off has its full-text tables CANNOT READ (read_tables)."""
    try:
        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER, False)
    except (AttributeError, sqlite3.Error):
        pass
    try:
        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_VIEW, False)   # revision 13 (F2): no read through a view
    except (AttributeError, sqlite3.Error):
        pass
    try:
        con.setconfig(sqlite3.SQLITE_DBCONFIG_TRUSTED_SCHEMA, False)   # revision 13: no unsafe function in a schema
    except (AttributeError, sqlite3.Error):
        pass
    try:
        con.execute("PRAGMA foreign_keys = OFF")
    except sqlite3.Error:
        pass


def _views_off(con: sqlite3.Connection) -> bool:
    """True only when SQLITE_DBCONFIG_ENABLE_VIEW is READ BACK off on this connection (revision 13,
    review r8 F2). A view is SQL stored in the database: with views off, sqlite refuses every read
    through one ('access to view "v" prohibited'), so a full-text table whose content is a view cannot
    return text that depends on connection state (changes(), total_changes()). A Python without
    getconfig (before 3.12), or a build that does not know the option, reads False (fail closed)."""
    try:
        return con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_VIEW) is False
    except (AttributeError, TypeError, sqlite3.Error):
        return False


def _b(v) -> bytes:
    """A name from a catalogue as bytes, whatever the connection's text_factory is."""
    if isinstance(v, bytes):
        return v
    return str(v).encode("utf-8", "surrogateescape")


def _table_list(con: sqlite3.Connection) -> list:
    """(name, type) of the objects of schema main from the statement `PRAGMA main.table_list`."""
    return [(r[1], r[2]) for r in con.execute("PRAGMA main.table_list") if r[0] in (b"main", "main")]


def _schema_rows(con: sqlite3.Connection) -> list:
    """(type, name, tbl_name) of every row of main.sqlite_schema: the second reader of the catalogue."""
    return con.execute("SELECT type, name, tbl_name FROM main.sqlite_schema").fetchall()


def _catalogue(con: sqlite3.Connection) -> list:
    """(name, type) of every object of schema main, sorted, from the statement `PRAGMA main.table_list`
    (revision 13, review r8 F1). Never `SELECT ... FROM pragma_table_list`: sqlite resolves a real table
    or VIEW of that name before its own eponymous function, so the database could answer its own table
    list. A PRAGMA statement is parsed, never resolved as a name in the schema. Nothing the tool asks sqlite
    is a name an object of the database under inspection can take: no table-valued function (pragma_*,
    json_each, generate_series, dbstat, ...) is used, and every statement that names a table names one the
    catalogue listed, quoted and qualified 'main.' (a census of the executed SQL in the tests asserts it).

    The answer is trusted only when it is proven to see (review r10 F1: an sqlite without the pragma
    answers with no row and no error): it lists sqlite_schema itself, and every table and view that
    main.sqlite_schema holds, each with a compatible kind."""
    listed = sorted(_table_list(con))
    kinds = {_b(n): _b(t) for n, t in listed}
    if b"sqlite_schema" not in kinds:
        raise Blind("PRAGMA main.table_list does not list sqlite_schema: this sqlite does not answer it, "
                    "so no table of a database can be found")
    rows = _schema_rows(con)
    held = {_b(name) for typ, name, _ in rows if _b(typ).lower() in (b"table", b"view")}
    for name, kind in kinds.items():
        if name != b"sqlite_schema" and kind in (b"table", b"view", b"virtual", b"shadow") and name not in held:
            raise Blind(f"sqlite_schema as read does not hold {show(os.fsdecode(name))}, which the table list "
                        "names: the schema is not read")
    for typ, name, _ in rows:
        typ = _b(typ).lower()
        if typ not in (b"table", b"view"):
            continue
        kind = kinds.get(_b(name))
        if kind is None or (typ == b"view") != (kind == b"view"):
            raise Blind(f"PRAGMA main.table_list and sqlite_schema disagree on {show(os.fsdecode(_b(name)))}: "
                        "the table list is not trusted")
    return listed


def _is_inert(con: sqlite3.Connection) -> bool:
    """True only when both are READ BACK off on this connection at the point of use: triggers
    (getconfig) and foreign keys (PRAGMA foreign_keys). Anything that cannot be read is False."""
    try:
        return (con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER) is False
                and con.execute("PRAGMA foreign_keys").fetchone()[0] == 0)
    except (AttributeError, TypeError, sqlite3.Error):
        return False


def _shadow_triggers(con: sqlite3.Connection, name: bytes) -> list:
    """The triggers sqlite_schema lists on <name>_content (letter case ignored as sqlite ignores
    it, ASCII only; also in the type: a row written 'TRIGGER' is loaded and runs, measured). A row
    whose table name disagrees with its SQL makes sqlite refuse the whole schema (measured, both
    builds: 'malformed database schema', the copy is BLIND). This layer is one of three (_is_inert
    before it, _rows_changed after the write), never the only one. A table name sqlite returns as
    str (a connection whose text_factory is not bytes) is compared as its UTF-8 bytes, never
    skipped; a name that is neither is listed (fail closed)."""
    shadow = (name + b"_content").lower()
    found = []
    for n, t in con.execute("SELECT name, tbl_name FROM main.sqlite_schema WHERE type = 'trigger' COLLATE NOCASE"):
        if isinstance(t, str):
            t = t.encode("utf-8", "surrogateescape")
        if not isinstance(t, bytes) or t.lower() == shadow:
            found.append(n)
    return found


def _rows_changed(before: list, k: int, after: list) -> bool:
    """False only when `after` is `before` with every NULL of column k replaced by ONE value (the
    proof's '00' read back through the table: an FTS4 uncompress function may change it, e.g.
    unhex) and nothing else changed. Compared as multisets (no rowid matches the rows: an FTS5
    table NAMED rowid returns one value for 'rowid', measured): the rows without column k must be
    the same rows (so also as many), and the values of column k after, less its non-NULL values
    before, must be exactly one value (a value lost, changed or added gives a second count). A
    NULL after is decided by the caller first (the proof's own check)."""
    def rest(rows):
        return Counter(tuple(r[:k]) + tuple(r[k + 1:]) for r in rows)
    if rest(after) != rest(before):
        return True
    added = Counter(r[k] for r in after)
    added.subtract(r[k] for r in before if r[k] is not None)
    return len([v for v, c in added.items() if c]) != 1


def _stored_nulls(con: sqlite3.Connection, name: bytes, k: int, col: bytes, fts5: bool,
                  cols: list, rows: list) -> str | None:
    """None when every NULL that column k (`col`) of the full-text table `name` returns is PROVEN
    to be a NULL stored in its shadow table <name>_content, else the CANNOT READ reason (revision
    11, review r6 F1). Proven, never assumed from a table's name or type (sqlite lists ANY table
    called <name>_content as 'shadow', also an ordinary one): in the private snapshot every NULL
    shadow cell of that column (c<k> for FTS5, c<k><column name> for FTS3/4) is set to the text
    '00' and the column is read again through the table; it must then return no NULL at all.
    Only a table that reads its text from that cell does. A contentless table (its text only in
    the index), an external content table and a table beside an ordinary table that only carries
    the shadow name keep returning NULL: CANNOT READ. No rowid is used to match the rows (an FTS5
    table NAMED rowid returns its hidden table-name column for 'rowid', measured: the same value
    for every row). Rolled back.
    Revision 12 (review r7 N1: a decoy <name>_content whose trigger emptied the table during the
    write made its NULLs read as proven, and an id the table holds read as free): the write runs
    only on an INERT connection (L1, _is_inert: triggers and foreign-key actions read back off),
    never when sqlite_schema lists a trigger on the shadow table (L2), and every row of the table
    read again after it must be the rows read before with only the NULLs of column k replaced
    (L3, _rows_changed: the independent count cross-check). A write that fails proves nothing."""
    reason = ("a full-text table that returns NULL text for an indexed row and does not read it from "
              "a shadow table (contentless, or external content): its text is not stored")
    shadow = _qname(name + b"_content")
    target = b"c%d" % k + (b"" if fts5 else col)
    try:
        if target not in {r[1] for r in con.execute(f"PRAGMA main.table_xinfo({shadow})")}:
            return reason
        if not _is_inert(con):
            return ("a full-text table whose NULL text cannot be proven stored on this connection: "
                    "triggers and foreign-key actions cannot be turned off, so the proof would run "
                    "code defined in the database")
        wanted = (name + b"_content").lower()
        if not any(_b(t).lower() in (b"table", b"view") and _b(n).lower() == wanted for t, n, _ in _schema_rows(con)):
            return ("a full-text table whose shadow table is not in sqlite_schema as read: whether it "
                    "carries a trigger cannot be told")
        if _shadow_triggers(con, name):
            return ("a full-text table whose shadow table carries a trigger (code defined in the "
                    "database): its NULL text is not proven stored")
        t = _qname(target)
        con.execute(f"UPDATE main.{shadow} SET {t} = '00' WHERE {t} IS NULL")
        again = _virtual_scan(con, _qname(name), cols)   # one read: judged, then compared whole (below)
        still = any(r[k] is None for r in again)
    except sqlite3.Error:   # names are UTF-8 here: the scan of the same columns decoded them
        return reason
    finally:
        con.rollback()
    if not still and _rows_changed(rows, k, again):
        return ("a full-text table whose rows changed while its NULL text was proven stored: the "
                "proof is not trusted")
    return reason if still else None


def _check_rows(con: sqlite3.Connection, sql: str) -> list:
    return con.execute(sql).fetchall()


def _table_rows(con: sqlite3.Connection, q: str) -> list:
    return con.execute(f"SELECT * FROM main.{q}").fetchall()


def _table_columns(con: sqlite3.Connection, q: str) -> list:
    return con.execute(f"PRAGMA main.table_xinfo({q})").fetchall()


def _visible_width(con: sqlite3.Connection, q: str) -> int:
    """The second reader of a virtual table's column list: the width of SELECT *."""
    return len(con.execute(f"SELECT * FROM main.{q} LIMIT 0").description or ())


def _virtual_scan(con: sqlite3.Connection, q: str, cols: list) -> list:
    return con.execute(f"SELECT {', '.join(_qname(c) for c in cols)} FROM main.{q}").fetchall()


def _items_rows(con: sqlite3.Connection, sel: str) -> list:
    return con.execute(f"SELECT {sel} FROM main.items").fetchall()


def _count_rows(con: sqlite3.Connection, q: str) -> list:
    return con.execute(f"SELECT count(*) FROM main.{q}").fetchall()


def _count(con: sqlite3.Connection, q: str) -> int:
    """The row count of one table. count(*) always answers exactly one integer: anything else is a
    reader that sees nothing (BLIND). Every read of a table's rows is compared with it."""
    res = _count_rows(con, q)
    if len(res) != 1 or len(res[0]) != 1 or not isinstance(res[0][0], int):
        raise Blind(f"count(*) of table {q} did not answer one number: its rows cannot be proven read")
    return res[0][0]


def _item_columns(con: sqlite3.Connection) -> dict:
    """name -> hidden flag (0 ordinary, 2 and 3 generated) of the columns of items."""
    return {r[1]: r[6] for r in con.execute("PRAGMA main.table_xinfo(items)") if r[6] != 1}


def _has_created_at(con: sqlite3.Connection) -> bool:
    """The second reader of the column list, for the one optional column."""
    try:
        con.execute("SELECT created_at FROM main.items LIMIT 0")
    except sqlite3.OperationalError:
        return False
    return True


def _integrity(con: sqlite3.Connection, q: str) -> str | None:
    """None when sqlite's integrity check of ONE table (`q`, a quoted name) passes, else its first
    message (revision 12). It compares the table with each of its indexes, so a forged covering
    index that hides a row from a query is seen (measured, both builds). The name is always
    quoted: PRAGMA integrity_check(7) checks the WHOLE file with at most 7 errors, ("7") the table
    named 7 (measured). It does not see a table's root page pointed at another b-tree; the
    whole-file check (_structure) does, and read_db runs it first (the copy is then BLIND)."""
    try:
        res = _check_rows(con, f"PRAGMA main.integrity_check({q})")
    except sqlite3.Error as e:
        return show(str(e))
    if res == [(b"ok",)] or res == [("ok",)]:
        return None
    first = res[0][0] if res and res[0] else "no result"
    return show(first.decode("utf-8", "surrogateescape") if isinstance(first, bytes) else str(first))


_BTREE_ROW = b"*** in database "


def _structure(con: sqlite3.Connection) -> str | None:
    """None when sqlite's WHOLE-FILE check finds no b-tree (page) error, else 'fails (<its b-tree
    row>)' or, when the check cannot run, 'cannot run (<error>)' (revision 12). The per-table check
    (_integrity) cannot see a table whose root page was pointed at another table's b-tree, or at an
    empty page with its own page left unused: the table then reads other rows or none while the
    file still holds its own (measured, sqlite 3.46.1 and 3.53.1: per-table 'ok', whole-file
    '*** in database main ***' then '2nd reference to page N' or 'Page N: never used'). Only the
    b-tree row (the one that starts with '*** in database ') is taken here: the other rows of the
    whole-file check are the per-table and full-text checks, which the reader judges table by
    table (measured: a contentless FTS4 table adds 'unable to validate the inverted index ...'
    without that prefix and must stay CANNOT READ, not make the copy BLIND). A check that cannot
    run is not a pass (measured, both builds: schema code that names a function or a collation
    sqlite lacks, in a CHECK, a VIRTUAL generated column or an index, makes it raise, and PRAGMA
    quick_check raises for three of those five shapes too): the forge it looks for could sit beside
    such code, so the copy is BLIND (over-blocks: guide, 'Limits')."""
    try:
        res = _check_rows(con, "PRAGMA main.integrity_check")
    except sqlite3.Error as e:
        return f"cannot run ({show(str(e))})"
    if not res:   # a passing check says 'ok': no row at all is a check that did not run
        return "cannot run (no result)"
    for row in res:
        v = row[0] if row else b""
        text = v if isinstance(v, bytes) else str(v).encode("utf-8", "surrogateescape")
        if text.startswith(_BTREE_ROW):
            return f"fails ({show(text.decode('utf-8', 'surrogateescape').replace(chr(10), ' '))})"
    return None


def virtual_table_rows(con: sqlite3.Connection, name: bytes):
    """Prove that the text of a virtual table can be read and read it (revision 10, review r5 F1;
    revision 11, review r6 F1: always through the table itself). Returns (rows, None) with the
    rows to read for ids, or (None, reason) for CANNOT READ. Nothing is read from the CREATE text,
    and nothing is trusted from a table's NAME (an ordinary table may carry a shadow name):
      - its columns (PRAGMA table_xinfo) must be those of a full-text table: a hidden column
        'rank' (FTS5) or 'docid' (FTS3/4). Any other module (rtree, fts5vocab, a module this sqlite
        does not have) is CANNOT READ;
      - its integrity check must pass ('integrity-check', with rank 1 for FTS5): it compares the
        full-text index with the text the table reads back, so an external content table that is
        missing, empty or holds only some rows fails it (a stale one fails it unless the old and
        the new text give the same tokens: guide, 'Limits');
      - every declared column is read through the table (so a compressed FTS4 text arrives
        uncompressed); no rowid is read (measured, sqlite 3.46.1 and 3.53.1: an FTS5 table named
        rowid returns its hidden table-name column for 'rowid', the same value for every row);
      - a NULL it returns is read only when _stored_nulls proves it a stored NULL; otherwise
        (contentless, contentless_unindexed for its indexed columns, external content with a
        real NULL cell) the table is CANNOT READ: fail closed, never 'free'.
    Runs on the private snapshot only: the integrity check is an INSERT statement (sqlite allows
    no trigger on a virtual table) and the proof of a stored NULL an UPDATE (on an inert
    connection, see _stored_nulls), both rolled back."""
    q = _qname(name)
    try:
        info = _table_columns(con, q)
    except sqlite3.Error as e:
        return None, f"a virtual table whose columns cannot be read ({e}): its text cannot be proven readable"
    hidden = {r[1] for r in info if r[6]}
    cols = [r[1] for r in info if not r[6]]
    fts5 = b"rank" in hidden
    if fts5:
        check = f"INSERT INTO main.{q}({q}, rank) VALUES ('integrity-check', 1)"
    elif b"docid" in hidden:
        check = f"INSERT INTO main.{q}({q}) VALUES ('integrity-check')"
    else:
        return None, "a virtual table that is not a full-text (FTS3/4/5) table: its text cannot be proven readable"
    try:
        con.execute(check)
    except sqlite3.Error as e:
        return None, f"a full-text table whose index does not match the text it reads back ({e})"
    finally:
        con.rollback()
    try:
        if _visible_width(con, q) != len(cols):
            return None, "a virtual table whose column list is incomplete: its text is not proven read"
        rows = _virtual_scan(con, q, cols)
        total = _count(con, q)
    except sqlite3.Error as e:
        return None, f"a full-text table that keeps no text of its own and cannot be scanned ({e})"
    except UnicodeDecodeError:
        return None, "a full-text table with a column name that is not UTF-8 cannot be queried"
    if len(rows) != total:
        return None, f"a full-text table that returns {len(rows)} rows and counts {total}: its rows are not proven read"
    for k, col in enumerate(cols):
        if any(row[k] is None for row in rows):
            why = _stored_nulls(con, name, k, col, fts5, cols, rows)
            if why:
                return None, why
    return rows, None


def read_tables(con: sqlite3.Connection, prefix: str) -> tuple[list[tuple[bytes, str]], list[tuple[str, str]]]:
    """Every id of `prefix` in any value of any table of the copy, and the tables that cannot be
    read. Tables come from the catalogue (PRAGMA table_list, revision 10), never from CREATE text:
    'table' and 'shadow' (sqlite_schema included: an id in a CREATE text or a default is read) are
    read whole; a 'virtual' table only once virtual_table_rows proves its text readable; a view
    holds no rows of its own. Values are read as BYTES (review r2 G4): a TEXT cell that is not
    UTF-8 is matched on its bytes, never a decode error. Ordinary tables first, by name, then
    virtual tables, by name (the first table that holds an id is the one reported). Revision 12:
    an ordinary or shadow table is read only when sqlite's integrity check of that table passes
    (_integrity), and a catalogue kind this tool does not know is CANNOT READ, never skipped."""
    rx = id_regex(prefix)
    con.text_factory = bytes
    catalogue = _catalogue(con)
    views_unsafe = any(t == b"view" for _, t in catalogue) and not _views_off(con)
    ordinary = [n for n, t in catalogue if t in (b"table", b"shadow")]
    virtual = [n for n, t in catalogue if t == b"virtual"]   # a view holds no rows of its own
    found, unreadable = [], []
    for name, kind in catalogue:
        if kind not in (b"table", b"shadow", b"virtual", b"view"):
            shown_kind = kind.decode("utf-8", "surrogateescape") if isinstance(kind, bytes) else str(kind)
            unreadable.append((show(name.decode("utf-8", "surrogateescape")),
                               f"a table of a kind this tool does not know ({show(shown_kind)}): it is not read"))
    for name in ordinary + virtual:
        shown = show(name.decode("utf-8", "surrogateescape"))
        try:
            q = _qname(name)
        except UnicodeDecodeError:
            unreadable.append((shown, "a table whose name is not UTF-8 cannot be queried"))
            continue
        if name in ordinary:
            bad = _integrity(con, q)
            if bad is not None:
                unreadable.append((shown, f"a table that fails sqlite's integrity check ({bad}): its rows "
                                          "are not trusted"))
                continue
            try:   # Python decodes the column names of a result as UTF-8 (revision 11, review r6 F5)
                rows = _table_rows(con, q)
            except UnicodeDecodeError:
                unreadable.append((shown, "a table with a column name that is not UTF-8 cannot be queried"))
                continue
            total = _count(con, q)
            if len(rows) != total:
                unreadable.append((shown, f"a table that returns {len(rows)} rows and counts {total}: its "
                                          "rows are not proven read"))
                continue
        else:
            if views_unsafe:   # revision 13 (F2): a view could be the content of any full-text table
                unreadable.append((shown, "a full-text table in a database that holds a view, read on a "
                                          "connection that cannot switch views off: its text may be read "
                                          "through SQL stored in the database"))
                continue
            rows, why = virtual_table_rows(con, name)
            if why:
                unreadable.append((shown, why))
                continue
        found.extend(_ids_in_rows(rows, rx, shown))
    return found, unreadable


def read_db(path: str, label: str, prefix: str, scan: Scan) -> None:
    """Read one database copy through a private snapshot (revision 10): the original is never
    opened by sqlite, so it is never written (no -shm change, no checkpoint, no file created), a
    row that is only in its -wal is read, and a hot journal is rolled back in the snapshot.
    The path is resolved first (revision 11, review r6 F2): sqlite resolves a symbolic link to the
    database and keeps the -wal and -journal next to the TARGET, so the snapshot reads them there;
    a path that cannot be resolved is BLIND."""
    try:
        real = os.path.realpath(path, strict=True)
    except (OSError, RuntimeError) as e:   # RuntimeError: a link loop on an older Python
        raise Blind(f"database copy {label}: the path cannot be resolved "
                    f"({getattr(e, 'strerror', None) or e})") from e
    with tempfile.TemporaryDirectory(prefix="idalloc-copy-") as tmp:
        snapshot(real, label, tmp)
        try:
            con = sqlite3.connect(os.path.join(tmp, "copy.db"))
            try:
                _make_inert(con)
                con.text_factory = bytes
                broken = _structure(con)
                if broken is not None:
                    raise Blind(f"database copy {label}: sqlite's b-tree check of the whole file {broken}: "
                                "a table may read the rows of another b-tree or hide its own")
                kinds = [t for n, t in _catalogue(con) if n.lower() == b"items"]   # NOCASE: ASCII
                if kinds and kinds != [b"table"]:   # revision 12: a view, a virtual table
                    raise Blind(f"database copy {label}: items is not one ordinary table "
                                f"({show(', '.join(_text(t) or '' for t in kinds))}): its rows are not trusted")
                cols = _item_columns(con)
                if cols.get(b"atm_id") != 0:   # a generated atm_id is not an id column
                    raise Blind(f"database copy {label} has no items.atm_id column")
                if _has_created_at(con) != (b"created_at" in cols):
                    raise Blind(f"database copy {label}: the column list of items is incomplete (created_at)")
                bad = _integrity(con, '"items"')
                if bad is not None:
                    raise Blind(f"database copy {label}: items fails sqlite's integrity check ({bad}): "
                                "its rows are not trusted")
                sel = "atm_id, title, " + ("created_at" if b"created_at" in cols else "NULL")
                rows = _items_rows(con, sel)
                total = _count(con, '"items"')
                if len(rows) != total:
                    raise Blind(f"database copy {label}: items returns {len(rows)} rows and counts {total}: "
                                "its rows are not proven read")
                other, blank = read_tables(con, prefix)
            finally:
                con.close()
        except sqlite3.Error as e:
            raise Blind(f"database copy {label} cannot be read: {e}") from e
    for digits, table in other:
        scan.note_mention(digits, f"database-text:{label}:{table}")
    for table, why in blank:
        scan.unreadable.append({"path": f"database:{label}:{table}", "reason": why})
    want = prefix.encode() + b"-"
    not_ids = 0
    for atm_id, title, created in rows:   # text_factory bytes: a TEXT or BLOB id is bytes
        if not isinstance(atm_id, bytes) or not atm_id.startswith(want):
            not_ids += 1        # NULL, a number or another prefix: not an id of this prefix
            continue
        m = re.match(rb"[0-9]+", atm_id[len(want):])   # matched on the bytes: no decoder (F4)
        if not m:
            not_ids += 1
            continue
        atm_text = _text(atm_id)
        n = check_domain(m.group(0), f"database copy {label} ({show(atm_text[:40])})")
        scan.db_ids.setdefault(n, []).append((label, atm_text, _text(title) or "", _text(created)))
    scan.count("database_copies")
    if not_ids:
        scan.count("database_rows_without_id", not_ids)


def db_present(path: str, label: str) -> bool:
    """_stat_present, cross-checked with the directory listing."""
    if _stat_present(path, label):
        return True
    if _listed(path, label):
        raise Blind(f"{label}: the directory listed it but it was reported absent")
    return False


def _stat_present(path: str, label: str) -> bool:
    """Strict presence of a working-copy database file. Absent ONLY when the path (or a parent of
    it) does not exist as a REAL component. A dangling symbolic link anywhere on the path (the leaf
    or a parent: a directory moved to a volume that is not mounted), a path that cannot be examined
    (permissions) or something that is not a regular file is BLIND, never 'absent' (review s1 S1-2,
    operator decision 2026-12-18: fail closed on any doubt)."""
    try:
        st = os.stat(path)
    except (FileNotFoundError, NotADirectoryError):
        return _absent_proof(path, label)
    except OSError as e:
        raise Blind(f"{label}: the database file cannot be examined ({e.strerror})") from e
    if not stat.S_ISREG(st.st_mode):
        raise Blind(f"{label}: not a regular file")
    return True


def _absent_proof(path: str, label: str) -> bool:
    """`stat` found nothing: look at every component with lstat. False (absent) only when a real
    component is missing, or a real file stands where a directory is needed; a component that is a
    symbolic link whose target does not exist, or that cannot be examined, is BLIND."""
    cur = os.sep if os.path.isabs(path) else ""
    parts = [x for x in path.split(os.sep) if x]
    for i, part in enumerate(parts):
        cur = os.path.join(cur, part)
        try:
            st = os.lstat(cur)
        except (FileNotFoundError, NotADirectoryError):
            return False
        except OSError as e:
            raise Blind(f"{label}: the path {show(cur)} cannot be examined ({e.strerror})") from e
        if stat.S_ISLNK(st.st_mode):
            try:
                os.stat(cur)
            except (FileNotFoundError, NotADirectoryError) as e:
                what = "a file" if i == len(parts) - 1 else "a directory"
                raise Blind(f"{label}: {show(cur)} is a symbolic link to {what} that does not exist "
                            "(a volume that is not mounted?)") from e
            except OSError as e:
                raise Blind(f"{label}: the path {show(cur)} cannot be examined ({e.strerror})") from e
    raise Blind(f"{label}: stat reported the path absent but every component exists: it cannot be told")


def for_each_ref(top: str, gitdir: str | None = None, root: bool = False) -> list[tuple[str, str, str]]:
    """(object, type, name) of every ref. NUL-terminated records, names decoded with
    os.fsdecode (a ref name need not be UTF-8). `gitdir`: the refs as that git directory (a
    registration, or the common directory) sees them. `root`: also the root refs of that git
    directory (HEAD, ORIG_HEAD, MERGE_AUTOSTASH, ...: names without a slash; git >= 2.45)."""
    where = [f"--git-dir={gitdir}"] if gitdir else []
    flag = ["--include-root-refs"] if root else []
    out = git(top, *where, "for-each-ref", *flag, "--format=%(objectname) %(objecttype) %(refname)%00")
    refs = []
    for rec in out.split(b"\0\n"):
        if not rec:
            continue
        parts = rec.split(b" ", 2)
        if len(parts) != 3 or not _SHA.fullmatch(parts[0].decode("ascii", "replace")):
            raise Blind(f"git for-each-ref: unexpected record {rec[:80]!r}")
        refs.append((parts[0].decode("ascii"), parts[1].decode("ascii"), os.fsdecode(parts[2])))
    return refs


def _ref_value(path: str, name: str) -> tuple[str, str]:
    """('sha', object) or ('sym', target) of one loose ref file; anything else is BLIND (git ignores a
    broken ref with a warning and exit 0)."""
    try:
        if os.path.islink(path) and os.readlink(path).startswith("refs/"):
            return "sym", os.readlink(path)
        with open(path, "rb") as fh:
            raw = fh.read(4097)
    except OSError as e:
        raise Blind(f"ref {show(name)} cannot be read ({e.strerror})") from e
    if raw.startswith(b"ref:"):
        target = os.fsdecode(raw[4:].strip())
        if target.startswith("refs/"):
            return "sym", target
    else:
        word = raw.rstrip().decode("ascii", "replace")
        if len(raw) <= 4096 and _SHA.fullmatch(word) and word.strip("0"):
            return "sha", word
    raise Blind(f"ref {show(name)} is broken ({raw[:60]!r}): what it holds cannot be told")


def _ref_files(gitdir: str) -> tuple[dict, dict]:
    """(loose, packed) refs of one git directory, read from the files themselves."""
    def fail(e):
        raise Blind(f"the ref directory {show(e.filename or gitdir)} cannot be listed ({e.strerror})")
    loose: dict = {}
    root = os.path.join(gitdir, "refs")
    if os.path.isdir(root) or os.path.islink(root):
        for base, dirs, files in os.walk(root, onerror=fail):
            for d in dirs:
                if os.path.islink(os.path.join(base, d)):
                    raise Blind(f"the ref directory {show(os.path.join(base, d))} is a symbolic link")
            dirs[:] = [d for d in dirs if not d.startswith(".")]
            for f in files:
                if f.startswith(".") or f.endswith(".lock"):
                    continue
                full = os.path.join(base, f)
                name = os.path.relpath(full, gitdir)
                loose[name] = _ref_value(full, name)
    packed: dict = {}
    try:
        with open(os.path.join(gitdir, "packed-refs"), "rb") as fh:
            lines = fh.read().split(b"\n")
    except FileNotFoundError:
        lines = []
    except OSError as e:
        raise Blind(f"packed-refs cannot be read ({e.strerror})") from e
    for line in lines:
        if not line or line[:1] in (b"#", b"^"):
            continue
        sha, _, name = line.partition(b" ")
        word = sha.decode("ascii", "replace")
        if not name or not _SHA.fullmatch(word):
            raise Blind(f"packed-refs: unexpected line {line[:80]!r}")
        packed[os.fsdecode(name)] = ("sha", word)
    return loose, packed


def _other_worktree_dirs(common: str, gitdir: str) -> list[str]:
    """The git directories of every other worktree: the common one and each registration."""
    out = [common]
    try:
        out += [ent.path for ent in _registration_dirs(os.path.join(common, "worktrees")) if ent.is_dir()]
    except OSError:
        pass   # member_worktrees already holds it as 'cannot tell' (BLIND): unlisted_registrations
    return [d for d in out if os.path.realpath(d) != gitdir]


def _show_ref(top: str) -> list:
    return git(top, "show-ref", check=False).split(b"\n")


def _reftable_refs(top: str, common: str, gitdir: str, scan: Scan, rx: re.Pattern) -> tuple[list, set]:
    """The reftable store keeps no files a second reader can walk: for-each-ref is compared with
    show-ref, and the per-worktree refs of EVERY registration and of the common directory are asked
    for as that git directory (review s1 S1-3: independent of whether its working tree is present, a
    member, or anything else, so the answer equals the files reader's). A dangling symbolic ref is
    listed by neither: each candidate id is looked up by name (ref_held)."""
    why = ""
    for _ in range(REF_TRIES):
        refs = for_each_ref(top)
        got = {name: sha for sha, _, name in refs}
        second = {os.fsdecode(name): sha.decode("ascii", "replace")
                  for sha, _, name in (line.partition(b" ") for line in _show_ref(top) if line)}
        if got == second:
            break
        why = f"git for-each-ref lists {len(got)} refs and git show-ref {len(second)}"
    else:
        raise Blind(why + "; the ref list is not trusted")
    others: set = set()
    for gd in _other_worktree_dirs(common, gitdir):
        for sha, _, name in for_each_ref(top, gd):
            if name.startswith(PER_WORKTREE_NS):
                others.add(sha)
                for m in rx.finditer(os.fsencode(name)):
                    scan.note_mention(m.group(1), "ref:" + show(name))
    return refs, others


# Git state outside refs/ that names commits (review s1 S1-5 and review s2 S2-1, S2-2; operator decision
# 2026-12-18: FAIL CLOSED). The class, by PROPERTY and not by a list of names: every ROOT REF of every git
# directory (a name of capitals and underscores directly in the git directory: HEAD, FETCH_HEAD, MERGE_HEAD,
# ORIG_HEAD, MERGE_AUTOSTASH, AUTO_MERGE, CHERRY_PICK_HEAD, REVERT_HEAD, REBASE_HEAD, BISECT_HEAD,
# BISECT_EXPECTED_REV, NOTES_MERGE_PARTIAL, ... and any name a later git adds). Two readers:
#   (a) the files of the git directory, whatever the ref format (FETCH_HEAD and MERGE_HEAD are files in BOTH
#       formats; every root ref is a file in the files format), read by CONTENT: a file whose first word is an
#       object name names commits;
#   (b) `git for-each-ref --include-root-refs` as that git directory (git >= 2.45): in the reftable format
#       every root ref except FETCH_HEAD and MERGE_HEAD lives INSIDE the ref store and has no file (measured,
#       git 2.53.0: AUTO_MERGE, ORIG_HEAD, MERGE_AUTOSTASH), so this is the ONLY reader that sees them; in the
#       files format it is the cross-check: a root ref git lists without a file is BLIND.
# A git too old for (b) is BLIND in a reftable repository and read by (a) alone in a files repository.
# A capital-letter name that is none of those (not an object name, not a symbolic ref, not a known text file
# such as COMMIT_EDITMSG) is BLIND, naming it: a root ref this tool does not recognise is never skipped.
ROOT_REF_NAME = re.compile(r"[A-Z][A-Z0-9_]*")
# Root-ref files that are STRICT: git writes an object name first on every line, so a line that does not is a damaged
# ref and BLIND (review s1/s2). EVERY OTHER capital-name file is text (review s4, class A: never ref semantics, never
# BLIND): every object name written anywhere in it that this repository has is a tip (an id is burned rather than
# duplicated; git's EDIT_DESCRIPTION, BISECT_LOG, COMMIT_EDITMSG, SQUASH_MSG, MERGE_RR, a third-party GIT_COLA_MSG or a
# file of pairs ...); a name it does not have is ignored (nothing to read); a file without one names nothing.
STRICT_ROOT_REFS = frozenset({"FETCH_HEAD", "MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD",
                              "AUTO_MERGE", "BISECT_HEAD", "MERGE_AUTOSTASH", "BISECT_EXPECTED_REV", "NOTES_MERGE_PARTIAL",
                              "NOTES_MERGE_REF"})
# While one of these exists a rebase, `git am`, a cherry-pick/revert sequence or a notes merge is half done:
# its todo list, its saved heads, its patches and its conflicting notes name commits this tool does not read:
# BLIND, finish or abort it.
IN_PROGRESS = ("rebase-merge", "rebase-apply", "sequencer", "NOTES_MERGE_WORKTREE")
PSEUDO_REF_LIMIT = 1 << 24


def _have_objects(top: str, shas) -> set:
    """The subset of `shas` that this repository has (one cat-file --batch-check)."""
    want = sorted(shas)
    if not want:
        return set()
    answer = git(top, "cat-file", "--batch-check", input_bytes="".join(f"{x}\n" for x in want).encode())
    rows = answer.decode("ascii", "replace").split("\n")
    if rows and rows[-1] == "":
        rows.pop()
    if len(rows) != len(want):
        raise Blind("git cat-file --batch-check answered a different number of lines than it was asked")
    return {x for x, row in zip(want, rows, strict=True) if not row.endswith(" missing")}


class _NotRegular(Exception):
    """The path is a link, a FIFO, a device or a directory: what it holds cannot be told."""


def _open_regular(path: str):
    """The file opened for reading WITHOUT blocking and WITHOUT following a link, and checked on the DESCRIPTOR (review s4
    S4-8: lstat then open lets a FIFO swapped in between block the open). A link or a non-regular file is _NotRegular."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    except OSError as e:
        if e.errno == errno.ELOOP:
            raise _NotRegular() from e
        raise
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise _NotRegular()
    except BaseException:
        os.close(fd)
        raise
    return os.fdopen(fd, "rb")


_HEX_RUN = re.compile(rb"[0-9A-Fa-f]{40,}")
TOKEN_OVERLAP = 127   # bytes carried between two chunks: more than the longest object name (64) twice


def _object_tokens(raw: bytes) -> set:
    """EVERY object-name-shaped token of `raw`, as lowercase text: a run of 40 or 64 hex digits (any case, any place on any
    line, any word), and, inside a longer run, its first and last 40 and 64 digits. A candidate only: whether it names an
    object is decided by the repository (_have_objects). The CLASS rule of review s4 (A): a file shape this tool does not
    know can then not hide a use (S4-3, S4-9)."""
    out: set = set()
    for m in _HEX_RUN.finditer(raw):
        run = m.group(0).decode("ascii").lower()
        n = len(run)
        for tok in ((run,) if n in (40, 64) else
                    tuple(run[:k] for k in (40, 64) if n > k) + tuple(run[-k:] for k in (40, 64) if n > k)):
            if tok.strip("0"):   # the all-zero name is no object
                out.add(tok)
    return out


def _stream_tokens(fh) -> set:
    """_object_tokens of a whole file read in 1 MiB pieces (a file of any size is read; the tail of each piece is carried)."""
    found: set = set()
    tail = b""
    while True:
        piece = fh.read(1 << 20)
        if not piece:
            break
        data = tail + piece
        found |= _object_tokens(data)
        tail = data[-TOKEN_OVERLAP:]
    return found


PASS_HASH_LIMIT = 4 << 20   # bytes: a file up to this size is compared by what it holds in the pass listing, a larger one by its identity
PASS_LIMIT = 10   # passes of git_state_tips (and of the shadow scan) before it is BLIND; a growing pause (LOCK_DELAYS) separates them (R9-3)
STABLE_LIMIT = 6   # walks of one git directory before it is BLIND ("keeps changing")
_stable_sleep = time.sleep   # a name of its own so a test can watch the waits


class _Rec:
    """What one walk of a git directory READ (design note v3 S5-2, step 1): the listing is the sorted rows
    (path relative to the directory, kind, size, mtime_ns, inode, ctime_ns, device) of every entry read, `gone` the
    entries that vanished between being named and being read (this reader walks again) and `lost` the planned files that were gone
    when a reader came to them (another pass of the caller, not of this reader). The tool's own cache directory and the
    reservation's own reflog are not listed: they are not read, or are the tool's own write. The sample hooks (P14a) ARE listed:
    they are a read place, so a sample that changes between two walks is a re-walk (review R3-2)."""

    def __init__(self, base: str, own_rel: "str | None" = None):
        self.base, self.own_rel, self.rows, self.gone, self.lost = base, own_rel, [], [], []

    def add(self, path: str, st) -> None:
        rel = os.path.relpath(path, self.base).replace(os.sep, "/")
        if (rel == CACHE_DIR or rel.startswith(CACHE_DIR + "/") or rel == self.own_rel):
            return
        self.rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, st.st_mtime_ns, st.st_ino, st.st_ctime_ns, st.st_dev))

    def vanished(self, path: str) -> None:
        self.gone.append(os.path.relpath(path, self.base))

    def listing(self) -> tuple:
        return tuple(sorted(self.rows))


_VANISHED = (FileNotFoundError, NotADirectoryError)


def _stable_walk(fn, base: str, own_rel: "str | None" = None, limit: int = STABLE_LIMIT, last: "list | None" = None) -> set:
    """Run `fn(rec)` (one walk; returns the names it found) until two consecutive walks read the same listing and
    neither lost an entry; the result is the union of the names of every walk. A pause (LOCK_DELAYS, growing) separates the
    walks. `limit` unsettled walks are BLIND. Any other error of `fn` (Blind, EACCES ...) ends it at once. Honest limit:
    equal listings do not prove that nothing changed in between (mtime granularity, a rename over a file; the inode and
    ctime narrow it). `last`, when given, receives the listing the settled walk read (the pass-level check of
    git_state_tips_table compares it with the listing of the end of the pass, R8-3)."""
    prev = None
    union: set = set()
    for i in range(limit):
        if i:
            _stable_sleep(LOCK_DELAYS[min(i - 1, len(LOCK_DELAYS) - 1)])
        rec = _Rec(base, own_rel)
        union |= fn(rec)
        cur = rec.listing()
        if not rec.gone and prev is not None and cur == prev:
            if last is not None:
                last[:] = [cur]
            return union
        prev = None if rec.gone else cur
    raise Blind(f"the git directory {show(base)} keeps changing (files appear and vanish while it is read): "
                "retry in a moment, or stop the programs that write to it")


def _root_file(top: str, gitdir: str, name: str, lost: "list | None" = None) -> tuple[set, bool]:
    """_root_file_once, read until two walks agree (a file that vanishes between lstat and open is a re-read). `lost`, when given,
    receives the name of a file that was gone when it was looked at (the shadow scan re-plans on it; production does not ask)."""
    is_ref: list = [False]

    def one(rec):
        got, is_ref[0] = _root_file_once(top, gitdir, name, rec)
        if lost is not None:
            lost.extend(rec.lost)   # ROOT-PROPAGATE
        return got
    got = _stable_walk(one, gitdir)
    return got, is_ref[0]


def _root_file_once(top: str, gitdir: str, name: str, rec: _Rec) -> tuple[set, bool]:
    """(the object names one capital-name file of a git directory holds, whether it is a ref). An absent
    file holds none. A link, a file that is not regular, one that cannot be read or is too large is BLIND
    (what it holds cannot be told). A symbolic ref (`ref: refs/...`) holds none of its own. A file named in
    STRICT_ROOT_REFS is a ref: every line starts with an object name, an all-zero name or an object this repository
    does not have is BLIND naming the file and the command that removes it (stale, or the object was pruned), and a
    line that does not is BLIND (a damaged ref). EVERY other file is text and is never given ref semantics (review s4
    S4-3, S4-9): every object name anywhere in it (any word, any line, either length) that this repository has is a tip,
    so a file shaped like a ref but written by another program (a second column, MERGE_RR's conflict ids) can only
    burn an id, never lose one."""
    path = os.path.join(gitdir, name)
    try:
        rec.add(path, os.lstat(path))
    except _VANISHED:
        rec.lost.append(name)   # ROOT-LSTAT: gone when looked at: holds nothing now, but what was moved over another file is not seen by the plan names alone (R3-1)
        return set(), False
    except OSError as e:
        raise Blind(f"{show(path)} cannot be examined ({e.strerror})") from e
    try:
        with _open_regular(path) as fh:
            raw = fh.read(PSEUDO_REF_LIMIT + 1)
    except _NotRegular:
        raise Blind(f"{show(path)} is not a regular file: what it names cannot be told") from None
    except _VANISHED:
        rec.vanished(path)
        return set(), False
    except OSError as e:
        raise Blind(f"{show(path)} cannot be read ({e.strerror})") from e
    if len(raw) > PSEUDO_REF_LIMIT:
        raise Blind(f"{show(path)} is larger than {PSEUDO_REF_LIMIT} bytes")
    if raw.startswith(b"ref:") and raw.count(b"\n") <= 1 and os.fsdecode(raw[4:].strip()).startswith("refs/"):
        return set(), True   # a symbolic root ref: the ref it names is read with the refs
    extra = _object_tokens(raw)
    if name not in STRICT_ROOT_REFS:
        return extra & _have_objects(top, extra), False
    lines = [ln for ln in raw.split(b"\n") if ln.strip()]
    shas: set = set()
    shaped = bool(lines)
    for line in lines:
        word = line.split(None, 1)[0].decode("ascii", "replace")
        if _SHA.fullmatch(word) and word.strip("0"):
            shas.add(word)
        else:
            shaped = False
    if shaped:
        if not shas <= _have_objects(top, shas):
            raise Blind(f"{show(path)} names an object this repository does not have: it may be stale (remove the "
                        "file) or the object was pruned")
        more = extra - shas
        return shas | (more & _have_objects(top, more)), True
    if not lines:
        if name == "FETCH_HEAD":
            return set(), True   # an empty FETCH_HEAD is legitimate (a fetch that fetched nothing)
        raise Blind(f"{show(path)} is empty: finish or abort the operation it belongs to, or remove the file")
    raise Blind(f"{show(path)} holds a line that does not start with an object name ({lines[0][:60]!r}): "
                "it is damaged; finish or abort the operation it belongs to, or remove the file")


# Names under a git directory that the all-files walk (_git_dir_names) does not read, each with its reason: `objects` and
# the pack-side files are the object store (binary; its names are what the other readers ask git for); `index` is binary
# with raw names; `modules` holds OTHER repositories; `worktrees` registrations are walked as git directories of their
# own; `reftable` is read by git; `lfs` holds large binary content; `refs`, `packed-refs` and `logs` have their own
# strict readers (_ref_files, _reflog_file_names); the capital-name files of the top level are _root_file's.
_WALK_SKIP_TOP = frozenset({"objects", "modules", "worktrees", "reftable", "lfs", "refs", "packed-refs", "logs", "index",
                            "HEAD", CACHE_DIR})
_WALK_SKIP_SUFFIX = (".pack", ".idx", ".rev", ".bitmap", ".mtimes")


def _git_dir_names(top: str, gitdir: str) -> set:
    """Review s4, class A: every object name that ANY other file of one git directory holds (lowercase-name files, hooks,
    info/, rr-cache/, any nested directory, whatever it is called and however it is laid out) that this repository has.
    A link contributes its own text (not followed); a socket holds nothing; a FIFO or device, a file or directory that
    cannot be read or listed is BLIND. The walk is repeated until two walks agree (_stable_walk): an entry that vanishes
    between being listed and being read is a re-walk, not an error."""
    return _stable_walk(lambda rec: _git_dir_walk(top, gitdir, rec), gitdir)


def _git_dir_walk(top: str, gitdir: str, rec: _Rec) -> set:
    found: set = set()
    stack = [(gitdir, True)]
    while stack:
        base, top_level = stack.pop()
        try:
            with os.scandir(base) as it:
                entries = sorted(it, key=lambda e: e.name)
        except _VANISHED as e:
            if top_level:
                raise Blind(f"the git directory {show(base)} cannot be listed ({e.strerror})") from e
            rec.vanished(base)
            continue
        except OSError as e:
            raise Blind(f"the git directory {show(base)} cannot be listed ({e.strerror})") from e
        for ent in entries:
            name = ent.name
            if top_level and (name in _WALK_SKIP_TOP or (ROOT_REF_NAME.fullmatch(name) and not ent.is_dir(follow_symlinks=False))):
                continue
            if name.endswith(_WALK_SKIP_SUFFIX):
                continue
            full = os.path.join(base, name)
            try:
                st = os.lstat(full)
                if stat.S_ISSOCK(st.st_mode):
                    continue
                rec.add(full, st)
                if stat.S_ISLNK(st.st_mode):
                    found |= _object_tokens(os.fsencode(os.readlink(full)))
                elif stat.S_ISDIR(st.st_mode):
                    stack.append((full, False))
                else:
                    with _open_regular(full) as fh:
                        found |= _stream_tokens(fh)
            except _NotRegular:
                raise Blind(f"{show(full)} is not a regular file: what it holds cannot be told") from None
            except _VANISHED:
                rec.vanished(full)
            except OSError as e:
                raise Blind(f"{show(full)} cannot be read ({e.strerror})") from e
    return found & _have_objects(top, found)


def _root_ref_files(gitdir: str) -> list[str]:
    """Every capital-letter entry directly in the git directory that is not HEAD (read through the
    worktree list) and not an in-progress directory (checked first)."""
    try:
        names = os.listdir(gitdir)
    except OSError as e:
        raise Blind(f"the git directory {show(gitdir)} cannot be listed ({e.strerror})") from e
    return sorted(n for n in names if ROOT_REF_NAME.fullmatch(n) and n != "HEAD" and n not in IN_PROGRESS)


def root_refs_supported(top: str) -> bool:
    """True when this git lists root refs (`for-each-ref --include-root-refs`, git >= 2.45)."""
    proc = subprocess.run(["git", "-C", top, "for-each-ref", "--include-root-refs", "--count=1", "--format=%(refname)"],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
    return proc.returncode == 0


def _root_ref_listing(top: str, gitdir: str) -> list[tuple[str, str]]:
    """(object, name) of every root ref git lists for that git directory. The format names no object type, so a
    ref whose object was pruned is LISTED (and refused below with advice) instead of failing git with a raw
    `fatal: missing object` (review s3 S3-3)."""
    out = git(top, f"--git-dir={gitdir}", "for-each-ref", "--include-root-refs", "--format=%(objectname) %(refname)%00")
    rows = []
    for rec in out.split(b"\0\n"):
        if not rec:
            continue
        parts = rec.split(b" ", 1)
        if len(parts) != 2 or not _SHA.fullmatch(parts[0].decode("ascii", "replace")):
            raise Blind(f"git for-each-ref: unexpected record {rec[:80]!r}")
        name = os.fsdecode(parts[1])
        if "/" not in name and name != "HEAD":
            rows.append((parts[0].decode("ascii"), name))
    return rows


def _non_first_parents(top: str, shas: set) -> set:
    """The parents after the first of every commit among `shas`: the index and untracked-files commits
    of an autostash commit, the other sides of a merge. They are tips as well (their trees are read)."""
    if not shas:
        return set()
    kinds = git(top, "cat-file", "--batch-check=%(objectname) %(objecttype)",
                input_bytes="".join(f"{x}\n" for x in sorted(shas)).encode())
    commits = sorted(ln.split()[0] for ln in kinds.decode("ascii", "replace").split("\n")
                     if ln.endswith(" commit"))
    if not commits:
        return set()
    rows = git(top, "rev-list", "--no-walk=unsorted", "--parents", *commits).decode("ascii").split("\n")
    out: set = set()
    for row in rows:
        out.update(row.split()[2:])
    return out


def _reflog_file_names(gitdir: str, own: "tuple[str, str] | None" = None) -> set:
    """Every object name that the reflog FILES of one git directory hold (files format): the whole tree under
    `logs/`, whatever the file is called (git itself skips a reflog whose name is not a valid ref name, measured:
    `logs/refs/heads/a..b`, `logs/foo`, `logs/refs/heads/x.lock`; an id such a file holds is still held). The first two
    words of a line must be object names (a line that is not `<old> <new> ...` is BLIND: a reflog that cannot be read);
    every object name ANYWHERE on a line (the message too: `reset: moving to <name>`) is held as well (review s4, class A).
    `own` = (ref name, object): the reservation this call just made, whose own reflog (core.logAllRefUpdates=always)
    names the note blob it wrote; that one name, in that one file, is not a use of the id (review s4 S4-2)."""
    own_rel = ("logs/" + own[0]) if own is not None else None
    return _stable_walk(lambda rec: _reflog_walk(gitdir, own, rec), gitdir, own_rel)


def _reflog_walk(gitdir: str, own: "tuple[str, str] | None", rec: _Rec) -> set:
    root = os.path.join(gitdir, "logs")
    found: set = set()

    def fail(e):
        if isinstance(e, _VANISHED):
            rec.vanished(e.filename or root)
            return
        raise Blind(f"the reflog directory {show(e.filename or root)} cannot be listed ({e.strerror})")
    if not os.path.lexists(root):
        return found
    if os.path.islink(root) or not os.path.isdir(root):
        raise Blind(f"{show(root)} is not a directory: the reflogs under it cannot be read")
    for base, dirs, files in os.walk(root, onerror=fail):
        for d in dirs:
            if os.path.islink(os.path.join(base, d)):
                raise Blind(f"the reflog directory {show(os.path.join(base, d))} is a symbolic link")
        for f in files:
            full = os.path.join(base, f)
            try:
                rec.add(full, os.lstat(full))
                with _open_regular(full) as fh:
                    raw = fh.read()
            except _NotRegular:
                raise Blind(f"{show(full)} is not a regular file: the reflog cannot be read") from None
            except _VANISHED:
                rec.vanished(full)
                continue
            except OSError as e:
                raise Blind(f"the reflog {show(full)} cannot be read ({e.strerror})") from e
            mine: set = set()
            for line in raw.split(b"\n"):
                if not line:
                    continue
                head = line.split(b"\t", 1)[0].split(b" ")
                if len(head) < 2 or not (_SHA.fullmatch(head[0].decode("ascii", "replace"))
                                         and _SHA.fullmatch(head[1].decode("ascii", "replace"))):
                    raise Blind(f"the reflog {show(full)} holds a line that does not start with two object names "
                                f"({line[:60]!r}): it cannot be read; repair or remove it")
                mine |= _object_tokens(line)   # the two names, and every name of the message
            if own is not None and os.path.relpath(full, root).replace(os.sep, "/") == own[0]:
                mine.discard(own[1])
            found |= mine
    return found


def _git_reflog_names(top: str, d: str) -> list:
    """The object names `git rev-list --no-walk --reflog` gives for one git directory (`--stdin` with no input keeps git from refusing an empty answer)."""
    out = git(top, f"--git-dir={d}", "rev-list", "--no-walk=unsorted", "--reflog", "--stdin", input_bytes=b"")
    names = out.decode("ascii", "replace").split()
    if any(not _SHA.fullmatch(x) for x in names):
        raise Blind("git rev-list --reflog answered something that is not an object name")
    return names


def reflog_tips(top: str, common: str, gitdir: str, scan: "Scan | None" = None, own: "tuple[str, str] | None" = None) -> set:
    """Every commit that a reflog names, `old` and `new` of each entry, of EVERY git directory (this worktree's, each
    registration's and the common one: the reflogs of HEAD, of every branch, of the stash, of per-worktree refs).
    Operator decision 2026-12-19 (review s3 S3-1, FAIL CLOSED: an id burns rather than repeats): a commit that only a
    reflog names (after `git reset --hard`, `git branch -D`, a rebase or an amend) holds its ids. Two readers, union:
    `git rev-list --no-walk --reflog` as each git directory (both ref formats; `--stdin` with no input keeps git from
    refusing an empty answer) and, in the files format, the reflog FILES themselves. An object that no longer exists
    (git expired the entry and `git gc` pruned the commit; the default is 30 days for an entry that no ref reaches,
    90 for one that is reachable, and only when gc or `git reflog expire` runs; `gc.reflogExpire*` may say `never`) is
    not readable and is counted in scan.sources["reflog_pruned"]: a commit that was lost and collected cannot be
    seen by this or any tool."""
    files = git(top, "rev-parse", "--show-ref-format") == b"files\n"
    cand: set = set()
    for d in [gitdir] + _other_worktree_dirs(common, gitdir):
        cand.update(_git_reflog_names(top, d))
        if files:
            cand |= _reflog_file_names(d, own)
    have = _have_objects(top, cand)
    if scan is not None:
        scan.count("reflog_pruned", len(cand - have))
    return have


def _ref_format_supported(top: str) -> tuple:
    """(the ref format as git prints it, whether git lists root refs); BLIND for a reftable repository whose git cannot list them."""
    fmt = git(top, "rev-parse", "--show-ref-format")
    supported = root_refs_supported(top)
    if fmt == b"reftable\n" and not supported:
        raise Blind("this git cannot list root refs (`for-each-ref --include-root-refs` needs git 2.45): in a "
                    "reftable repository ORIG_HEAD, MERGE_AUTOSTASH, AUTO_MERGE and the other root refs live in "
                    "the ref store and cannot be read; upgrade git")
    return fmt, supported


def _root_listing_tips(top: str, d: str, fmt: bytes, names: list) -> set:
    """The objects git lists for the root refs of one git directory; BLIND for one it lists without a file (files format) or without the object."""
    listing = _root_ref_listing(top, d)
    for sha, name in listing:
        if fmt == b"files\n" and name not in names:
            raise Blind(f"git lists the root ref {show(name)} of {show(d)} but there is no file of that name: "
                        "what it names cannot be told")
    listed = {sha for sha, _ in listing}
    have = _have_objects(top, listed)
    for sha, name in listing:
        if sha not in have:
            raise Blind(f"the root ref {show(name)} of {show(d)} names an object this repository does not have: "
                        f"it may be stale or the object was pruned; remove it with `git --git-dir={d} "
                        f"update-ref -d {name}` and retry")
    return listed


def _digest_regular(path: str) -> str:
    """sha256 of a regular file, opened as _open_regular opens one (no block, no link followed, checked on the descriptor); a link or a
    special file is _NotRegular. (Its own opener: a test that watches the OTHER readers' opens does not see the pass listing.)"""
    try:
        flags = os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW
        fd = os.open(path, flags)
    except OSError as e:
        if e.errno == errno.ELOOP:
            raise _NotRegular() from e
        raise
    try:
        mode = os.fstat(fd).st_mode
        if not stat.S_ISREG(mode):
            raise _NotRegular()
        h = hashlib.sha256()
        with os.fdopen(fd, "rb") as fh:
            fd = -1
            for chunk in iter(lambda: fh.read(1 << 16), b""):
                h.update(chunk)
        return h.hexdigest()
    finally:
        if fd >= 0:
            os.close(fd)


def _pass_listing(d: str):
    """Every entry of one git directory with what it HOLDS, the places no reader of the pass reads left out (objects/, modules/,
    worktrees/, lfs/, pack-class files, the tool's own cache directory, and the index, refs/ and packed-refs, which the readers of a pass
    do not read and which every git command rewrites, R9-3): the rows the pass-level check compares (R8-3). reftable/ IS listed
    (git reads it for the root refs and the reflogs, R9M3). A row is (path, kind, size, sha256 of the content) for a regular file of at most
    PASS_HASH_LIMIT bytes, (path, kind, link text) for a link, (path, kind) for a directory (its entries are rows of their own) and the
    identity (size, mtime, inode, ctime) for a larger file or a special one: a file REWRITTEN with the same bytes (git fetch's FETCH_HEAD,
    a commit's COMMIT_EDITMSG) is not a change (R9-3), a file that holds other bytes is (a content moved from the file a reader read earlier
    into the file another reader reads later, R8-3). None when an entry vanished while it was listed (the listing is not a state of the
    directory)."""
    rows: list = []
    stack = [d]
    while stack:
        base = stack.pop()
        try:
            with os.scandir(base) as it:
                entries = sorted(it, key=lambda e: e.name)
        except _VANISHED:
            return None
        except OSError as e:
            raise Blind(f"the git directory {show(base)} cannot be listed ({e.strerror})") from e
        for ent in entries:
            if base == d and ent.name in _PASS_SKIP_TOP:
                continue
            if ent.name.endswith(_WALK_SKIP_SUFFIX):
                continue
            full = os.path.join(base, ent.name)
            rel = os.path.relpath(full, d).replace(os.sep, "/")
            try:
                st = os.lstat(full)
                if stat.S_ISDIR(st.st_mode):
                    rows.append((rel, stat.S_IFMT(st.st_mode)))
                    stack.append(full)
                elif stat.S_ISLNK(st.st_mode):
                    rows.append((rel, stat.S_IFMT(st.st_mode), os.readlink(full)))
                elif stat.S_ISREG(st.st_mode) and st.st_size <= PASS_HASH_LIMIT:
                    try:
                        rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, _digest_regular(full)))
                    except _NotRegular:   # swapped for a link or a special file after the lstat: its identity is its row
                        rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, st.st_mtime_ns, st.st_ino, st.st_ctime_ns, st.st_dev))
                else:
                    rows.append((rel, stat.S_IFMT(st.st_mode), st.st_size, st.st_mtime_ns, st.st_ino, st.st_ctime_ns, st.st_dev))
            except _VANISHED:
                return None
            except OSError as e:
                raise Blind(f"{show(full)} cannot be read ({e.strerror})") from e
    return tuple(sorted(rows))


_PASS_SKIP_TOP = frozenset({"objects", "modules", "worktrees", "lfs", "index", "refs", "packed-refs", CACHE_DIR})


def _pass_listings(dirs: list) -> list:
    """The pass listing of EVERY git directory of the list (one per directory; a None is a directory that could not be listed)."""
    return [_pass_listing(d) for d in dirs]


def git_state_tips(top: str, common: str, gitdir: str, scan: "Scan | None" = None, own: "tuple[str, str] | None" = None) -> set:
    """The commits named by the root refs of this worktree, of every registration and of the common
    directory (both readers above), and by every reflog (reflog_tips); BLIND while a rebase, `git am`, a
    cherry-pick/revert sequence or a notes merge is in progress in any of them.
    The readers run as one PASS; a listing of every git directory taken before and after the pass must agree (R8-3: a content moved
    from a file one reader reads later into a file another reader read earlier changes no name and no reader notices it). A
    pass that saw a change is run again, the names of every pass are kept, and PASS_LIMIT such passes in a row are BLIND."""
    tips: set = set()
    why = ""
    for _attempt in range(PASS_LIMIT):
        if _attempt:
            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3: a writer that is mid-operation gets a moment to finish
        fmt, supported = _ref_format_supported(top)
        dirs = [gitdir] + _other_worktree_dirs(common, gitdir)
        before = _pass_listings(dirs)
        pass_scan = Scan(prefix=scan.prefix) if scan is not None else None
        pass_tips: set = set()
        for d in dirs:
            for name in IN_PROGRESS:
                if os.path.lexists(os.path.join(d, name)):
                    raise Blind(f"a rebase, `git am`, cherry-pick/revert sequence or notes merge is in progress ({show(os.path.join(d, name))}): "
                                "the commits it holds are not read; finish or abort it (`git rebase --continue` or --abort, "
                                "`git cherry-pick --abort`, `git notes merge --abort`), then retry")
            names = _root_ref_files(d)
            for name in names:
                got, _ = _root_file(top, d, name)
                pass_tips |= got
            pass_tips |= _git_dir_names(top, d)
            if supported:
                pass_tips |= _root_listing_tips(top, d, fmt, names)
        pass_tips |= reflog_tips(top, common, gitdir, pass_scan, own)
        tips |= pass_tips
        after = _pass_listings(_dirs_now(common, gitdir))
        if None not in before and before == after:
            if scan is not None:
                for k, v in pass_scan.sources.items():
                    scan.count(k, v)
            return tips | _non_first_parents(top, tips)
        why = "a git directory was listed differently before and after the pass"
    raise Blind("the git directory keeps changing while it is read (a file read earlier changed or a registration came or went in "
                f"{PASS_LIMIT} passes in a row; {why}): retry when no git command is running")


def _dirs_now(common: str, gitdir: str) -> list:
    return [gitdir] + _other_worktree_dirs(common, gitdir)


_PLACES = None
_shadow_trace = None   # a test sets a list: every handler the dispatch runs is appended to it


def _places():
    """The places table module (id_allocator_places.py next to this file; ID_ALLOCATOR_PLACES overrides the path, for tests), loaded once."""
    global _PLACES
    if _PLACES is None:
        path = os.environ.get("ID_ALLOCATOR_PLACES") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "id_allocator_places.py")
        spec = importlib.util.spec_from_file_location("id_allocator_places_loaded", path)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        _PLACES = mod
    return _PLACES


_PRUNE_PLACES = frozenset({"P12", "P8", "P14c"})            # out of scope for every kind: not descended into (counted)
_READ_ELSEWHERE = frozenset({"P3f", "P3r", "P5", "P6"})     # refs/, logs/, reftable/: read_refs, _reflog_file_names and git itself
_TEXT_READERS = frozenset({"R_TEXT", "R_PACKED"})            # a file whose place names one of these is read for object names


def _table_walk(d: str, fmt: str, is_reg: bool, P, plan: dict, rec: _Rec, top: str = "") -> set:
    """One walk of one git directory, driven by the places table (design note v3 section 3 steps 1 to 4): every entry is classified
    against the anchored place patterns; the walk prunes only the subtrees whose every cell is O (objects/, git directories under
    modules/, the tool's own cache) or that other readers own (refs/, logs/, reftable/, the registrations under worktrees/);
    `plan` collects what each handler is to read: root capital-name files, text files, unclassified files."""
    plan.update(root=[], text=[], generic=[], names=[], oos=0)
    pre = "worktrees/_/" if is_reg else ""

    def is_git_dir(r):
        return os.path.isfile(os.path.join(d, r, "HEAD")) and os.path.isdir(os.path.join(d, r, "objects")) and os.path.isdir(os.path.join(d, r, "refs"))
    stack = [(d, "")]
    while stack:
        base, relb = stack.pop()
        try:
            with os.scandir(base) as it:
                entries = sorted(it, key=lambda e: e.name)
        except _VANISHED as e:
            if not relb:
                raise Blind(f"the git directory {show(base)} cannot be listed ({e.strerror})") from e
            rec.vanished(base)
            continue
        except OSError as e:
            raise Blind(f"the git directory {show(base)} cannot be listed ({e.strerror})") from e
        for ent in entries:
            rel = relb + ent.name
            full = os.path.join(base, ent.name)
            if not is_reg and rel == "worktrees":
                continue   # each registration is a git directory of its own
            try:
                st = os.lstat(full)
                isdir = stat.S_ISDIR(st.st_mode)
                if not relb and ROOT_REF_NAME.fullmatch(ent.name) and ent.name != "HEAD" and ent.name not in IN_PROGRESS:
                    plan["names"].append(ent.name)
                probe = pre + (rel + "/x" if isdir else rel)
                # a directory is classified by a dummy child; the dummy itself is never a git directory (a submodule named `x` is not its parent)
                place = P.classify(probe, fmt, lambda r: r != probe[len(pre):] and is_git_dir(r))
                if place == "P9":
                    if rel == "NOTES_MERGE_WORKTREE" and isdir and not os.listdir(full) and not _notes_partial(top, d, fmt):
                        rec.add(full, st)   # git's own test: an empty notes-merge directory with no NOTES_MERGE_PARTIAL is no merge in progress
                        continue
                    raise Blind(f"a rebase, `git am`, cherry-pick/revert sequence or notes merge is in progress ({show(full)}): "
                                f"{P.BLIND_ADVICE[('P9', 'in-progress')]}")
                if isdir and (place in _PRUNE_PLACES or place in _READ_ELSEWHERE):
                    plan["oos"] += place in _PRUNE_PLACES
                    continue
                rec.add(full, st)
                if isdir:
                    stack.append((full, rel + "/"))
                    continue
                cells = [P.TABLE.cells[(place, k)] for k in P.KINDS] if place else []
                readers = {c.reader for c in cells if c.status == "S"}
                if place is None:
                    plan["generic"].append(rel)
                elif place == "P13" and (relb or ent.name != "index"):
                    plan["text"].append(rel)   # index.lock, index.stash.N, sharedindex.N: read as text beside G:R_INDEX (design 4a differential, F1)
                elif place in _READ_ELSEWHERE or place == "P13" or not readers:
                    plan["oos"] += 1
                elif not relb and ROOT_REF_NAME.fullmatch(ent.name) and ent.name != "HEAD":
                    plan["root"].append(ent.name)
                elif readers & _TEXT_READERS:
                    plan["text"].append(rel)
            except _VANISHED:
                rec.vanished(full)
            except OSError as e:
                raise Blind(f"{show(full)} cannot be read ({e.strerror})") from e
    return set()


def _notes_partial(top: str, d: str, fmt: str) -> bool:
    """git's second condition of a notes merge in progress: NOTES_MERGE_PARTIAL exists (files) or is listed by git (reftable)."""
    if fmt == "files":
        return os.path.lexists(os.path.join(d, "NOTES_MERGE_PARTIAL"))
    return any(name == "NOTES_MERGE_PARTIAL" for _, name in _root_ref_listing(top, d)) if top else True


def _read_text_files(d: str, rels: list, rec: _Rec) -> set:
    """Every object-name token of the given files (a link: its own text; a socket: nothing; a file that is not regular is BLIND)."""
    found: set = set()
    for rel in rels:
        full = os.path.join(d, rel)
        try:
            st = os.lstat(full)
            rec.add(full, st)
            if stat.S_ISSOCK(st.st_mode):
                continue
            if stat.S_ISLNK(st.st_mode):
                found |= _object_tokens(os.fsencode(os.readlink(full)))
            else:
                with _open_regular(full) as fh:
                    found |= _stream_tokens(fh)
        except _NotRegular:
            raise Blind(f"{show(full)} is not a regular file: what it holds cannot be told") from None
        except _VANISHED:
            rec.lost.append(rel)   # a planned file that is gone holds nothing now; it is not a re-walk of this reader, but another pass (git_state_tips_table)
        except OSError as e:
            raise Blind(f"{show(full)} cannot be read ({e.strerror})") from e
    return found


def _h_strict(c) -> None:   # K1 root refs (strict by name inside _root_file) and the capital-name text files
    for name in c["plan"]["root"]:
        c["acc"] |= _root_file(c["top"], c["d"], name, c["lost"])[0]


def _h_text(c) -> None:
    for key in ("text", "generic"):   # R_TEXT and R_GENERIC differ only in how the walk got there
        if c["h"] == ("R_TEXT" if key == "text" else "R_GENERIC") and c["plan"][key]:
            def one(rec, key=key):
                got = _read_text_files(c["d"], c["plan"][key], rec)
                c["lost"].extend(getattr(rec, "lost", ()))
                return got
            c["acc"] |= _stable_walk(one, c["d"])


def _h_reflog_files(c) -> None:
    if c["fmt"] == b"files\n":
        c["cand"] |= _reflog_file_names(c["d"], c["own"])


def _h_git_reflog(c) -> None:
    c["cand"].update(_git_reflog_names(c["top"], c["d"]))


def _h_listing(c) -> None:   # G:R_GIT_REFS and S:R_GIT_LISTING are one reading: git's own list of the root refs, once per git directory
    if c["supported"] and not c["plan"].get("listed"):
        c["plan"]["listed"] = True
        c["acc"] |= _root_listing_tips(c["top"], c["d"], c["fmt"], c["plan"]["names"])


_HANDLERS = {"R_STRICT_REF": _h_strict, "R_TEXT": _h_text, "R_GENERIC": _h_text, "R_REFLOG": _h_reflog_files, "R_GIT_REFLOG": _h_git_reflog,
             "R_GIT_REFS": _h_listing, "R_GIT_LISTING": _h_listing}   # the rest (R_PACKED, R_GITDIR_RECURSE, R_INDEX) are read by read_refs, the walk and index_blobs


def _listing_diff(a: tuple, b: tuple) -> str:
    """"" if two listings of one git directory are equal, else the first path whose row differs (added, gone or replaced)."""
    if a == b:
        return ""
    ra, rb = {r[0]: r for r in a}, {r[0]: r for r in b}
    for k in sorted(set(ra) | set(rb)):
        if ra.get(k) != rb.get(k):
            return ("+" if k not in ra else "-" if k not in rb else "~") + k
    return "rows repeated differently"


def _shape_diff(a: dict, b: dict) -> str:
    """"" if two plans of one git directory are the same plan, else the first key whose names differ, e.g. `text: +index.lock`."""
    for k in ("root", "text", "generic", "names"):
        x, y = set(a[k]), set(b[k])
        if sorted(a[k]) != sorted(b[k]):
            add, gone = sorted(y - x), sorted(x - y)
            return f"{k}: " + " ".join([f"+{n}" for n in add[:3]] + [f"-{n}" for n in gone[:3]]) if add or gone else f"{k}: names repeated differently"
    return "oos: count changed" if a["oos"] != b["oos"] else ""


def git_state_tips_table(top: str, common: str, gitdir: str, scan: "Scan | None" = None, own: "tuple[str, str] | None" = None) -> set:
    """Slice 4a (shadow, nothing calls it in production): git_state_tips driven by the places table. The walk classifies every entry of every
    git directory; the handlers then run in the table's SOURCE_ORDER, each over what the walk handed it; R_ORDER (the non-first parents) is
    last. Differences from git_state_tips, all in the superset direction or documented: an EMPTY NOTES_MERGE_WORKTREE with no
    NOTES_MERGE_PARTIAL is not in progress (git's own test); the registration files `gitdir` and `commondir` (paths, P7a) are not read;
    modules/ text files, HEAD, `.pack`-suffixed names and lfs/ are
    read (unclassified files go to the generic reader and are counted in scan.sources["gitdir_unclassified"]); index.lock, index.stash.N
    and sharedindex.N are read as text beside the (slice 4b) G:R_INDEX reader. A planned file deleted after the walk is absent."""
    P = _places()
    fmt, supported = _ref_format_supported(top)
    reg_root = os.path.realpath(os.path.join(common, "worktrees"))
    dirs = [gitdir] + _other_worktree_dirs(common, gitdir)

    def plan_of(d):
        """(plan, listing) of one git directory: the listing is every entry the settled walk read, with its identity (R8-3)."""
        plan: dict = {}
        is_reg = os.path.realpath(os.path.dirname(d)) == reg_root
        last: list = []
        _stable_walk(lambda rec: _table_walk(d, fmt.decode().strip(), is_reg, P, plan, rec, top), d, last=last)
        return plan, last[0]

    tips: set = set()   # the UNION of every pass: what an earlier pass read stays read (review R2-1)
    why = ""
    for _attempt in range(PASS_LIMIT):
        if _attempt:
            _stable_sleep(LOCK_DELAYS[min(_attempt - 1, len(LOCK_DELAYS) - 1)])   # R9-3
        ctx = []
        for d in dirs:
            plan, listing = plan_of(d)
            ctx.append({"top": top, "d": d, "fmt": fmt, "supported": supported, "plan": plan, "listing": listing, "own": own, "acc": set(), "cand": set(), "lost": []})
        cand: set = set()
        # R9-2: the walk's listing leaves out places the readers of this pass do read through git (reftable/); the pass listing of production
        # covers them, taken once here (before any reader) and once at the end
        pass_before = [_pass_listing(d) for d in dirs]
        for h in P.SOURCE_ORDER:
            for c in ctx if h != "R_ORDER" else ():
                if _shadow_trace is not None:
                    _shadow_trace.append(h)
                c["h"] = h
                if h in _HANDLERS:
                    _HANDLERS[h](c)
                tips |= c["acc"] & _have_objects(top, c["acc"]) if c["acc"] else set()
                c["acc"] = set()
                cand |= c["cand"]
                c["cand"] = set()
            if h == "R_ORDER":
                if _shadow_trace is not None:
                    _shadow_trace.append(h)
                have = _have_objects(top, cand)
                tips |= have
                tips |= _non_first_parents(top, tips)
        # the readers ran on a plan: it must still be the plan (a file deleted or created in between is a re-run, never a BLIND by itself);
        # a planned file that vanished while it was read is a re-run as well (R2-2: a lock renamed over its target and re-created has the same names)
        why = ""
        for c in ctx:
            if c["lost"]:
                why = f"{show(c['d'])}: a planned file vanished while it was read ({', '.join(sorted(set(c['lost']))[:3])})"
                break
            plan_now, listing_now = plan_of(c["d"])
            diff = _shape_diff(c["plan"], plan_now)
            if diff:
                why = f"{show(c['d'])}: {diff}"
                break
            # R8-3: the same plan is not the same content. Every reader of this pass read files of this listing; a file that was replaced or
            # changed after the pass began (a move between two readers: each reader's own re-walk is quiet, the names are equal) is another pass.
            moved = _listing_diff(c["listing"], listing_now)
            if not moved:
                pl_now = _pass_listing(c["d"])
                pl_then = pass_before[dirs.index(c["d"])]
                moved = "a directory could not be listed" if pl_now is None or pl_then is None else _listing_diff(pl_then, pl_now)
            if moved:
                why = f"{show(c['d'])}: a file changed while the pass read the directory ({moved})"
                break
        if not why:
            if scan is not None:
                for c in ctx:
                    scan.count("gitdir_unclassified", len(c["plan"]["generic"]))
                    scan.count("gitdir_out_of_scope", c["plan"]["oos"])
                scan.count("reflog_pruned", len(cand - have))
            return tips
    raise Blind(f"the git directory keeps changing while it is read (the files to read changed in {PASS_LIMIT} passes in a row; the last change, "
                f"{why}): retry when no git command is running")


def index_blobs(wt: str, db_path: str) -> dict:
    """stage -> (database blob, -wal blob, -journal blob) of the database path in the index of the
    worktree `wt` (stage 0 staged; 1 to 3 a conflict: base, ours, theirs). A symbolic link or a submodule
    at the path is BLIND, as at a tip."""
    paths = [db_path + sfx for sfx in COPY_PARTS]
    out = git(wt, "ls-files", "-s", "-z", "--", *paths)
    stages: dict = {}
    for ent in out.split(b"\0"):
        if not ent:
            continue
        meta, tab, path = ent.partition(b"\t")
        word = meta.split(b" ")
        if not tab or len(word) != 3 or path not in {os.fsencode(x) for x in paths}:
            raise Blind(f"git ls-files -s: unexpected record {ent[:80]!r} in {show(wt)}")
        mode, sha, stage = word
        if mode not in (b"100644", b"100755"):
            raise Blind(f"{show(path.decode(errors='replace'))} in the index of {show(wt)} has mode {mode.decode('ascii', 'replace')}: "
                        "the database cannot be read")
        parts = stages.setdefault(int(stage), [None] * len(paths))
        parts[[os.fsencode(x) for x in paths].index(path)] = sha.decode("ascii")
    return {k: tuple(v) for k, v in stages.items()}


def tracked_but_missing(wt: str, db_path: str, label: str) -> None:
    """A database that the index of worktree `wt` tracks but whose working copy is absent is BLIND (review
    s2 S2-3: an unmounted volume under a real mount point, a directory moved away, a file deleted and not yet
    staged: every path component is real, so the absence cannot be told from "it was never there", and the rows
    only it holds are not read). Not BLIND: a staged deletion (the index no longer tracks it) and a
    skip-worktree entry (sparse checkout: git itself does not expect the file; the index blob is read)."""
    out = git(wt, "ls-files", "-t", "-z", "--", db_path)
    for ent in out.split(b"\0"):
        if not ent:
            continue
        tag, _, path = ent.partition(b" ")
        if path != os.fsencode(db_path) or len(tag) != 1:
            raise Blind(f"git ls-files -t: unexpected record {ent[:80]!r} in {show(wt)}")
        if tag != b"S":
            raise Blind(f"{label}: git tracks the database but its working copy is absent (a volume that is not "
                        "mounted? a directory moved away?): restore it, or stage its deletion (`git rm`), then retry")


def reservation_names(prefix: str, n: int) -> list[str]:
    """Both spellings of the reservation ref of one id (the canonical one and the unpadded one)."""
    return sorted({RESERVED_NS + fmt(prefix, n), f"{RESERVED_NS}{prefix}-{n}"})


def refuse_dangling_reservation(top: str, prefix: str, n: int) -> None:
    """A symbolic reservation ref that names no object, in either spelling, is BLIND (review s3 S3-4): the files
    format already refuses it in the ref scan; in the reftable format no listing shows it, so next, check and
    reserve ask for each candidate by name and all three refuse it, with the command that removes it."""
    for name in reservation_names(prefix, n):
        target = git(top, "symbolic-ref", "-q", name, check=False)
        if target and not git(top, "rev-parse", "-q", "--verify", name, check=False):
            raise Blind(f"{show(name)} is a symbolic ref that names no object (to "
                        f"{show(target.decode(errors='replace').strip())}): no listing shows it, and whether the id is "
                        f"taken cannot be told; remove it with `git symbolic-ref -d {name}` or point it at an object")


def ref_held(top: str, prefix: str, n: int) -> bool:
    """A direct lookup of the reservation ref of one id, by both of its spellings: a symbolic ref
    that names no object is in no listing (and is BLIND, refuse_dangling_reservation)."""
    refuse_dangling_reservation(top, prefix, n)
    for name in reservation_names(prefix, n):
        if (git(top, "symbolic-ref", "-q", name, check=False)
                or git(top, "rev-parse", "-q", "--verify", name, check=False)):
            return True
    return False


def read_refs(top: str, common: str, gitdir: str, rx: re.Pattern, scan: Scan) -> tuple[list, set]:
    """Every ref, from two independent readers that must agree: `git for-each-ref` and the ref files.
    Returns (refs as for_each_ref gives them, the objects that refs of OTHER worktrees name)."""
    fmt_out = git(top, "rev-parse", "--show-ref-format")
    if fmt_out == b"reftable\n":
        return _reftable_refs(top, common, gitdir, scan, rx)
    if fmt_out != b"files\n":
        raise Blind(f"ref format {fmt_out.strip()[:60]!r}: it is not one this tool can cross-check")
    why = ""
    for _ in range(REF_TRIES):
        refs = for_each_ref(top)
        loose, packed = _ref_files(common)
        expect = {n: v for n, v in {**packed, **loose}.items() if not n.startswith(PER_WORKTREE_NS)}
        mine_loose, mine_packed = (loose, packed) if gitdir == common else _ref_files(gitdir)
        expect.update({n: v for n, v in {**mine_packed, **mine_loose}.items() if n.startswith(PER_WORKTREE_NS)})
        want, dangling = {}, []
        for name, value in expect.items():
            v, hops = value, 0
            while v is not None and v[0] == "sym" and hops < 5:
                v, hops = expect.get(v[1]), hops + 1
            if v is None or v[0] != "sha":
                dangling.append((name, value[1]))
            else:
                want[name] = v[1]
        got = {name: sha for sha, _, name in refs}
        if got == want:
            break
        differ = sorted(n for n in set(got) | set(want) if got.get(n) != want.get(n))
        why = (f"git for-each-ref and the ref files disagree on {len(differ)} ref(s): "
               + ", ".join(show(n) for n in differ[:5]))
    else:
        raise Blind(why + "; the ref list is not trusted")
    for name, target in dangling:
        if name.startswith(RESERVED_NS):
            raise Blind(f"{show(name)} is a symbolic ref that names no object (to {show(target)}): "
                        "for-each-ref does not list it, and whether the id is taken cannot be told; remove it "
                        f"with `git symbolic-ref -d {name}` or point it at an object")
        for text in (name, target):
            for m in rx.finditer(os.fsencode(text)):
                scan.note_mention(m.group(1), "ref:" + show(name))
    others: set = set()
    for d in _other_worktree_dirs(common, gitdir):
        o_loose, o_packed = (loose, packed) if d == common else _ref_files(d)
        for name, value in {**o_packed, **o_loose}.items():
            if not name.startswith(PER_WORKTREE_NS):
                continue
            for m in rx.finditer(os.fsencode(name)):
                scan.note_mention(m.group(1), "ref:" + show(name))
            if value[0] == "sha":
                others.add(value[1])
    return refs, others


# -- per-blob mention cache --------------------------------------------------------------------------
def scanner_key(prefix: str) -> str | None:
    """What a cached blob result depends on: the bytes of this file (every decoder), the
    interpreter and its compression libraries, and the prefix. None (no file cache) when this
    file cannot be read."""
    try:
        with open(__file__, "rb") as fh:
            src = fh.read()
    except OSError:
        return None
    env = repr((sys.version, zlib.ZLIB_RUNTIME_VERSION, _zstd is not None, prefix))
    return hashlib.sha256(src + b"\0" + env.encode()).hexdigest()


class BlobCache:
    """blob sha -> (unverified zlib candidates, out-of-range mentions, numbers mentioned) of one
    blob that was read COMPLETELY (a blob with anything CANNOT READ is never cached). A blob is
    immutable, so only the scanner can change the answer: the file is named by scanner_key, and
    every line carries a checksum bound to that key. FAIL CLOSED: a file or line that is missing,
    damaged, of another scanner or unreadable gives no entry, so the blob is read again; there is
    no entry that means 'probably nothing'. It also holds, in memory only, the tree listings
    already verified, so a second scan in one call reads only what is new."""

    def __init__(self, prefix: str, persist: bool = False):
        self.key = scanner_key(prefix) if persist else None
        self.path: str | None = None
        self.entries: dict = {}
        self.trees: dict = {}
        self.pairs: dict = {}     # one object per (blob, path), however many trees hold it
        self.dirty = False
        self.saved_at = time.monotonic()
        self.notes: list = []

    def _sum(self, body: bytes) -> bytes:
        return hashlib.sha256(self.key.encode() + b" " + body).hexdigest()[:32].encode()

    def attach(self, common: str) -> None:
        """Bind to the repository's cache file and read it (once)."""
        if self.key is None or self.path is not None:
            return
        self.path = os.path.join(common, CACHE_DIR, self.key + ".blobs")
        for sha, entry in self.load().items():
            self.entries.setdefault(sha, entry)

    def load(self) -> dict:
        out: dict = {}
        try:
            fd = os.open(self.path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW | os.O_CLOEXEC)
            with os.fdopen(fd, "rb") as fh:
                st = os.fstat(fh.fileno())
                if not stat.S_ISREG(st.st_mode) or st.st_size > CACHE_LIMIT:
                    self._note("the scan cache is not a regular file of a plausible size: ignored")
                    return out
                data = fh.read(CACHE_LIMIT + 1)
        except FileNotFoundError:
            return out
        except OSError as e:
            self._note(f"the scan cache cannot be read ({e.strerror}): every blob is read again")
            return out
        bad = 0
        for line in data.split(b"\n"):
            if not line:
                continue
            body, _, check = line.rpartition(b" ")
            if check != self._sum(body):
                bad += 1
                continue
            sha, unverified, oor, nums = body.split(b" ")
            out[sha.decode("ascii")] = (int(unverified), int(oor),
                                        tuple(int(n) for n in nums.split(b",") if n != b"-"))
        if bad:
            self._note(f"{bad} damaged line(s) of the scan cache ignored: those blobs are read again")
        return out

    def _note(self, text: str) -> None:
        if text not in self.notes:
            self.notes.append(text)

    def put(self, sha: str, unverified: int, oor: int, numbers) -> None:
        self.entries[sha] = (unverified, oor, tuple(numbers))
        self.dirty = True
        if time.monotonic() - self.saved_at >= CACHE_FLUSH_SECONDS:
            self.flush()

    def flush(self) -> None:
        """Write the whole file beside itself and rename it into place. A failure only costs
        time on the next run, so it is a note, never an answer."""
        if self.path is None or not self.dirty:
            return
        self.saved_at = time.monotonic()
        merged = self.load()          # what another process saved meanwhile
        merged.update(self.entries)
        lines = []
        for sha, (unverified, oor, numbers) in merged.items():
            body = f"{sha} {unverified} {oor} {','.join(map(str, numbers)) or '-'}".encode()
            lines.append(body + b" " + self._sum(body) + b"\n")
        tmp = None
        try:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
            fd, tmp = tempfile.mkstemp(dir=os.path.dirname(self.path), prefix=".tmp-")
            with os.fdopen(fd, "wb") as fh:
                fh.writelines(lines)
            os.replace(tmp, self.path)
            self.dirty = False
        except OSError as e:
            self._note(f"the scan cache cannot be written ({e.strerror})")
            if tmp is not None and os.path.lexists(tmp):
                os.unlink(tmp)


def scan_repo(repo: str, prefix: str, db_path: str, extra_dbs: list[str],
              tree_scan: bool = True, cache: BlobCache | None = None,
              deadline: float | None = None, own_ref: str | None = None) -> Scan:
    """One complete read of every source. own_ref: the reservation this call just created, which
    is left out (with its note blob) so that the re-check sees only what others did."""
    cache = cache if cache is not None else BlobCache(prefix)
    check_prefix(prefix)
    check_db_path(db_path)
    check_platform(repo)
    top = one_path(git(repo, "rev-parse", "--show-toplevel"), "git rev-parse --show-toplevel")
    scan = Scan(prefix=prefix)
    rx = id_regex(prefix)
    members = member_worktrees(top, scan)   # also scan.heads and scan.unknown

    common, gitdir = (_git_path(top, "--git-common-dir", "common directory"),
                      _git_path(top, "--git-dir", "git directory"))
    refs, other_refs = read_refs(top, common, gitdir, rx, scan)
    own = next(((own_ref, sha) for sha, _, name in refs if name == own_ref), None) if own_ref else None
    state_tips = git_state_tips(top, common, gitdir, scan, own)
    scan.sources["git_state_tips"] = len(state_tips)
    other_refs = set(other_refs) | state_tips
    refs = [r for r in refs if r[2] != own_ref]
    scan.sources["refs"] = len(refs)
    scan.probe = lambda n: ref_held(top, prefix, n)
    listed = {name for _, _, name in refs}   # third reader: what a worktree has checked out is a ref
    for name in scan.branches:
        if name not in listed:
            raise Blind(f"{show(name)} is checked out in a worktree but is not in the list of refs")

    # reservations; every other ref name (and a malformed reservation name) is text
    for sha, typ, name in refs:
        if name.startswith(RESERVED_NS):
            tail = name[len(RESERVED_NS):]
            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)
            if m:
                scan.reserved.add(check_domain(m.group(1), f"reservation ref {show(name)}"))
                continue
        for m in rx.finditer(os.fsencode(name)):
            scan.note_mention(m.group(1), "ref:" + show(name))

    # every tip peeled to the object it finally names (a tag may name a commit, a tree or a blob)
    tips = sorted({sha for sha, typ, name in refs if typ in ("commit", "tag")})
    tips += sorted({sha for sha, typ, name in refs if typ in ("tree", "blob")} - set(tips))
    tips = sorted(set(tips) | other_refs)
    peeled = peel(top, tips)
    for msg_sha, tag_text in tag_messages(top, [sha for sha, typ, name in refs if typ == "tag"]):
        note_texts(tag_text, rx, scan, "tag:" + msg_sha[:8])
    stash = stash_commits(top, common, next((sha for sha, _, name in refs if name == "refs/stash"), None))
    scan.sources["stash_commits"] = len(stash)
    heads = sorted(scan.heads)
    scan.sources["worktree_heads"] = len(heads)
    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})
    commit_tips = sorted(set(commit_tips) | set(stash) | set(heads))   # stash entries and worktree HEADs are tips too
    tree_tips = sorted({obj for obj, typ in peeled.values() if typ == "tree"})
    # database copies in the tree of every tip that names a commit or a tree (dedup by blob)
    # (the file, its -wal and its -journal at that tip; dedup by the three blobs)
    blobs: dict[tuple, str] = {}
    for tip in commit_tips + tree_tips:
        parts = db_blobs_at(top, tip, db_path)
        if parts[0] is not None:
            blobs.setdefault(parts, tip)
    for wt in [top] + members:       # the index: staged rows and the three sides of a conflicted database
        for stage, parts in index_blobs(wt, db_path).items():
            if parts[0] is not None:
                blobs.setdefault(parts, f"stage{stage}")
    with tempfile.TemporaryDirectory(prefix="idalloc-") as tmp:
        for i, (parts, tip) in enumerate(sorted(blobs.items(), key=lambda kv: [b or "" for b in kv[0]])):
            stage = os.path.join(tmp, str(i))
            os.mkdir(stage)
            for sfx, blob in zip(COPY_PARTS, parts, strict=True):
                if blob is not None:
                    with open(os.path.join(stage, "copy.db" + sfx), "wb") as fh:
                        for _, _, data in read_objects(top, [blob], "blob"):
                            fh.write(data)
            read_db(os.path.join(stage, "copy.db"), f"{tip[:8]}:{db_path}", prefix, scan)
    work_db = os.path.join(top, db_path)
    if db_present(work_db, f"worktree:{db_path}"):
        read_db(work_db, f"worktree:{db_path}", prefix, scan)
    else:
        tracked_but_missing(top, db_path, f"worktree:{db_path}")
    for wt in members:
        sib_db = os.path.join(wt, db_path)
        if db_present(sib_db, f"worktree:{show(wt)}:{db_path}"):
            read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)
        else:
            tracked_but_missing(wt, db_path, f"worktree:{show(wt)}:{db_path}")
    for extra in extra_dbs:
        if not db_present(extra, f"--db {extra}"):
            raise Blind(f"--db {extra} does not exist")
        read_db(extra, f"file:{extra}", prefix, scan)

    if not scan.sources.get("database_copies"):
        raise Blind(f"no database copy was read ({db_path} at no tip, in no worktree, and no --db): "
                    "which ids the database holds is unknown")

    for n, rows in scan.db_ids.items():
        scan.note_mention(n, "database:" + rows[0][0])

    # commit objects of every commit reachable from a ref, a stash entry or a worktree HEAD, read
    # RAW through cat-file --batch (length-framed: no byte of a message, not NUL, not \x01, can
    # end a record early; headers such as mergetag are read too)
    walk = sorted(set(stash) | set(heads) | {peeled[s][0] for s in other_refs if peeled[s][1] == "commit"})
    revs = git(top, "rev-list", "--all", "--stdin", input_bytes="".join(f"{s}\n" for s in walk).encode())
    commit_shas = revs.decode("ascii").split()
    # the list is complete when every tip and every parent of a listed commit is in it
    have = set(commit_shas)
    tip_commits = sorted({peeled[s][0] if s in peeled else s for s in commit_tips})
    for sha in tip_commits:
        if sha not in have:
            raise Blind(f"git rev-list does not list the tip commit {sha[:12]}: its answer is not complete")
    commits, tree_of = 0, {}
    for h, _, body in read_objects(top, commit_shas, "commit", big=memory_budget()):
        commits += 1
        head = (body.head if isinstance(body, _Big) else body).split(b"\n\n", 1)[0].split(b"\n")
        if not head[0].startswith(b"tree "):
            raise Blind(f"commit {h[:12]} has no tree line: its headers cannot be read")
        tree_of[h] = head[0][5:].decode("ascii", "replace")
        for line in head[1:]:
            if line.startswith(b"parent ") and line[7:].decode("ascii", "replace") not in have:
                raise Blind(f"the history is incomplete: a parent of commit {h[:12]} is not listed by git "
                            "rev-list (a shallow clone, grafts or a truncated answer)")
        note_texts(body, rx, scan, "commit:" + h[:8])
    scan.sources["commit_messages"] = commits

    # tracked text of every tip tree, read once per distinct blob
    if tree_scan:
        tree_set = {obj for obj, typ in peeled.values() if typ == "tree"}
        if tip_commits:
            got = git(top, "rev-parse", *[f"{s}^{{tree}}" for s in tip_commits]).decode("ascii").split()
            if got != [tree_of[s] for s in tip_commits]:
                raise Blind("git rev-parse ^{tree} of the tip commits disagrees with their tree lines")
            tree_set |= set(got)
        trees = sorted(tree_set)
        scan.sources["tip_trees"] = len(trees)
        blob_path: dict[str, str] = {obj: "tag:" + obj[:8] for obj, typ in peeled.values() if typ == "blob"}
        todo = [t for t in trees if t not in cache.trees]
        walked = tree_blobs(top, todo)
        for tree in todo:
            listing, ordered = set(), []
            for ent in git(top, "ls-tree", "-r", "-z", tree).split(b"\0"):
                if not ent:
                    continue
                meta, path = ent.split(b"\t", 1)
                mode, typ, sha = meta.split(b" ")
                if typ == b"blob":
                    listing.add((path, sha.decode("ascii")))
                    pair = (sha.decode("ascii"), path.decode(errors="backslashreplace"))
                    ordered.append(cache.pairs.setdefault(pair, pair))
            if listing != set(walked[tree]):
                raise Blind(f"git ls-tree -r of tree {tree[:12]} disagrees with its tree objects "
                            f"({len(listing)} listed, {len(walked[tree])} in the objects)")
            cache.trees[tree] = ordered   # a tree is immutable: verified once per call
        for tree in trees:
            for sha, path in cache.trees[tree]:
                blob_path.setdefault(sha, path)
        scan.sources["distinct_blobs"] = len(blob_path)
        before = _UNVERIFIED[0]
        cache.attach(common)
        scan_blobs(top, blob_path, rx, scan, cache, deadline)
        scan.notes.extend(cache.notes)
        scan.sources["container_candidates_unverified"] = _UNVERIFIED[0] - before
    else:
        scan.sources["tip_trees"] = 0
    return scan


def tree_blobs(top: str, roots: list[str]) -> dict:
    """tree sha -> [(path, blob sha)] for each root, from the tree objects themselves (hash-verified):
    the second reader of `git ls-tree -r`."""
    entries: dict = {}
    todo = sorted(set(roots))
    while todo:
        found = set()
        for sha, _, data in read_objects(top, todo, "tree"):
            width = len(sha) // 2
            rows, i = [], 0
            while i < len(data):
                nul = data.find(b"\0", i)
                mode, space, name = data[i:nul].partition(b" ")
                raw = data[nul + 1:nul + 1 + width]
                if nul < 0 or not space or len(raw) != width:
                    raise Blind(f"tree {sha[:12]} cannot be parsed")
                rows.append((mode, name, raw.hex()))
                if mode == b"40000":
                    found.add(raw.hex())
                i = nul + 1 + width
            entries[sha] = rows
        todo = sorted(found - set(entries))
    flat: dict = {}

    def walk(sha):
        if sha not in flat:
            out = []
            for mode, name, child in entries[sha]:
                if mode == b"40000":
                    out.extend((name + b"/" + p, b) for p, b in walk(child))
                elif mode != b"160000":
                    out.append((name, child))
            flat[sha] = out
        return flat[sha]
    return {sha: walk(sha) for sha in roots}


def db_blobs_at(top: str, tip: str, db_path: str) -> tuple:
    """The blobs of the database path and of its -wal and -journal (COPY_PARTS, revision 10: a
    committed copy is read with the same parts as a working-tree copy) in the tree of `tip`; None
    for a part that tree has no file for. git ls-tree, not rev-parse: rev-parse answers 1 both for
    'no such path' and for 'the tree cannot be read' (a partial clone); ls-tree exits 0 with no
    entry only for 'no such path' and fails otherwise (BLIND). Its answer is compared with
    `git cat-file --batch-check` of each path. A symbolic link at a path, or a symbolic link or a
    submodule at a parent of it, is BLIND; a directory or a submodule at a path is not a file (None)."""
    paths = [db_path + sfx for sfx in COPY_PARTS]
    parts = db_path.split("/")
    parents = ["/".join(parts[:i]) for i in range(1, len(parts))]
    asked = [f"{tip}:{p}" for p in paths + parents]
    out = git(top, "cat-file", "--batch-check", "-z", input_bytes=b"".join(os.fsencode(a) + b"\0" for a in asked))
    second = []
    for a in asked:
        gone = os.fsencode(a) + b" missing\n"
        if out.startswith(gone):
            second.append(None)
            out = out[len(gone):]
            continue
        line, nl, out = out.partition(b"\n")
        word = line.split()
        if not nl or len(word) != 3 or word[1] not in (b"blob", b"tree", b"commit"):
            raise Blind(f"git cat-file --batch-check: no usable answer for {show(a)}: {line[:80]!r}")
        second.append((word[0].decode("ascii"), word[1]))

    def entries(wanted: list) -> dict:
        res = {}
        listing = git(top, "ls-tree", "-z", "--full-tree", tip, "--", *wanted)
        for ent in listing.split(b"\0"):
            meta, tab, path = ent.partition(b"\t")
            if tab:
                res[path] = meta.split(b" ")
        return res

    def refuse_link(mode: bytes, path: str) -> None:
        if mode in (b"120000", b"160000"):
            kind = "symbolic link" if mode == b"120000" else "submodule"
            raise Blind(f"{show(path)} at {tip[:8]} is a {kind}; the database cannot be read")

    at = entries(paths)
    got: list = []
    for path, other in zip(paths, second, strict=False):
        ent = at.get(os.fsencode(path))
        mine = None
        if ent is not None and ent[1] == b"blob":
            refuse_link(ent[0], path)
            mine = ent[2].decode("ascii")
        if mine != (other[0] if other and other[1] == b"blob" else None):
            raise Blind(f"git ls-tree and git cat-file --batch-check disagree on {show(path)} at {tip[:8]}")
        got.append(mine)
    if got[0] is None:
        for parent, other in zip(parents, second[len(paths):], strict=True):
            ent = entries([parent]).get(os.fsencode(parent))
            if ent is None:
                if other is not None:
                    raise Blind(f"git ls-tree does not list {show(parent)} at {tip[:8]}, which exists")
                break
            refuse_link(ent[0], parent)
    return tuple(got)


def peel(top: str, tips: list[str]) -> dict[str, tuple[str, str]]:
    """tip sha -> (object it finally names, type), via one `git cat-file --batch-check`."""
    if not tips:
        return {}
    out = git(top, "cat-file", "--batch-check", input_bytes="".join(f"{t}^{{}}\n" for t in tips).encode())
    lines = out.decode("ascii", "replace").splitlines()
    if len(lines) != len(tips):
        raise Blind(f"git cat-file --batch-check: {len(lines)} answers for {len(tips)} tips")
    res = {}
    for tip, line in zip(tips, lines, strict=True):
        parts = line.split()
        if len(parts) != 3 or parts[1] not in ("commit", "tree", "blob", "tag"):
            raise Blind(f"git cat-file --batch-check: cannot peel {tip}: {line!r}")
        res[tip] = (parts[0], parts[1])
    return res


def rev_parse_path(path: str, flag: str) -> tuple[str | None, str]:
    """(realpath of the one path git, run inside `path`, reports for `flag`, '') or (None, git's
    error) when git fails there: not a repository, permission denied, dubious ownership, a .git
    link that cannot be read. One flag per call: the path may hold a newline."""
    proc = subprocess.run(["git", "-C", path, "rev-parse", "--path-format=absolute", flag],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
    err = proc.stderr.decode(errors="replace").strip().splitlines()
    if proc.returncode != 0 or len(proc.stdout) < 2 or not proc.stdout.endswith(b"\n"):
        return None, (err[0] if err else f"exit {proc.returncode}")[:200]
    answer = os.fsdecode(proc.stdout[:-1])
    if not os.path.isabs(answer) or not os.path.exists(answer):   # an unknown option is echoed back
        return None, f"unexpected output {proc.stdout[:80]!r}"
    return os.path.realpath(answer), ""


def _git_path(top: str, flag: str, what: str) -> str:
    path, err = rev_parse_path(top, flag)
    if path is None:
        raise Blind(f"cannot resolve the {what} of {show(top)}: {err}")
    return path


def worktree_records(top: str) -> list[dict]:
    """`git worktree list --porcelain -z`: NUL-terminated attributes, an empty attribute ends a
    record; values are bytes (a path may hold a newline or bytes that are not UTF-8)."""
    out = git(top, "worktree", "list", "--porcelain", "-z")
    if not out.endswith(b"\0\0"):
        raise Blind(f"git worktree list: unterminated output {out[-80:]!r}")
    records, cur = [], {}
    for attr in out.split(b"\0"):
        if not attr:
            if cur:
                records.append(cur)
            cur = {}
            continue
        key, _, val = attr.partition(b" ")
        if not cur and key != b"worktree":
            raise Blind(f"git worktree list: a record starts with {attr[:60]!r}")
        cur[key.decode("ascii", "replace")] = val
    if not records:
        raise Blind("git worktree list: no worktree listed")
    return records


_REPAIR = ("run `git worktree repair <path>` if the working copy moved, `git worktree prune` if it is gone "
           "(a locked entry needs `git worktree unlock` first), or `git worktree remove` to drop it; then retry")


def _dotgit_target(p: str) -> str | None:
    """The git directory the `.git` entry at `p` names: the realpath of a `.git` directory, or the
    target of a `gitdir:` file; None when it is neither."""
    link = os.path.join(p, ".git")
    try:
        if os.path.isdir(link):
            return os.path.realpath(link)
        with open(link, "rb") as fh:
            raw = fh.read(4097)
    except OSError:
        return None
    if not raw.startswith(b"gitdir:") or len(raw) > 4096:
        return None
    target = os.fsdecode(raw[7:].strip())
    return os.path.realpath(target if os.path.isabs(target) else os.path.join(p, target))


def _registration_is(gd: str, mine: str, p: str) -> bool:
    """True when `gd` (the git directory git reports at `p`) is a registration of THIS repository whose
    own `gitdir` file names `p/.git`, or the common directory itself when `p` is its main working tree."""
    if gd == mine:
        return _dotgit_target(p) == mine
    if os.path.realpath(os.path.dirname(gd)) != os.path.realpath(os.path.join(mine, "worktrees")):
        return False
    if _dotgit_target(p) != gd:
        return False
    try:
        with open(os.path.join(gd, "gitdir"), "rb") as fh:
            raw = fh.read()
    except OSError:
        return False
    target = os.fsdecode(raw[:-1] if raw.endswith(b"\n") else raw)
    if not os.path.isabs(target):
        target = os.path.join(gd, target)
    target = os.path.normpath(target)
    return os.path.basename(target) == ".git" and os.path.realpath(os.path.dirname(target)) == os.path.realpath(p)


def classify(p: str, rec: dict, mine: str) -> tuple[str, str]:
    """MEMBERSHIP of one listed worktree other than this one: ('member' | 'not' | 'unknown', why).
    Review s1 (operator decision 2026-12-18: FAIL CLOSED ON ANY DOUBT): 'member' needs positive proof
    that the registered path holds THIS registration's working copy; 'not' exists only for a bare
    entry (it has no working tree at all). Everything else, including 'git there reports another
    repository' and 'its top level is elsewhere', is 'unknown': the registered working copy may have
    been moved, and what git finds at the path says nothing about it."""
    if "bare" in rec:
        return "not", "a bare repository entry has no working tree"
    if "prunable" in rec:
        # git also prints 'prunable' when it cannot ENTER the directory (EACCES, measured
        # 2026-12-09, git 2.53.0): prunable is proof only together with an absent path or link.
        try:
            os.lstat(p)
        except (FileNotFoundError, NotADirectoryError):
            # review round 5 R5-1 (operator decision 2026-12-18, option a): an absent path under a
            # prunable registration is NOT proof of non-membership: a worktree moved by hand (mv),
            # or one whose parent directory sits on an unmounted volume, leaves exactly this, and
            # the live copy may hold uncommitted rows. Cannot tell until prune or repair.
            return "unknown", (f"prunable registration whose path {show(p)} is absent: the working copy may have been "
                               "moved or its volume unmounted; run `git worktree prune` (it is gone) or "
                               "`git worktree repair <new path>` (it moved), then retry")
        except OSError as e:
            return "unknown", f"prunable, and the path cannot be examined ({e.strerror})"
        try:
            os.lstat(os.path.join(p, ".git"))
        except (FileNotFoundError, NotADirectoryError):
            # review round 4 N4: conservative default awaiting operator confirmation (reversible):
            # `git worktree repair` can revive such a working copy, so it is not proof
            return "unknown", "prunable: the path is present but holds no .git link (git worktree repair could revive it)"
        except OSError as e:
            return "unknown", f"prunable, and its .git link cannot be examined ({e.strerror})"
    else:
        try:
            os.lstat(p)
        except (FileNotFoundError, NotADirectoryError):
            kind = "locked" if "locked" in rec else "registered, not prunable,"
            return "unknown", (f"{kind} worktree whose path {show(p)} is absent (moved, or a drive that is not mounted?); "
                               + _REPAIR)
        except OSError as e:
            return "unknown", f"the path cannot be examined ({e.strerror})"
        try:
            os.lstat(os.path.join(p, ".git"))
        except (FileNotFoundError, NotADirectoryError):
            # review s1 S1-1a: with no .git entry git walks UP to an enclosing repository (or fails):
            # its answer is about that repository, never about this registration
            kind = "locked" if "locked" in rec else "registered"
            return "unknown", (f"{kind} worktree whose path {show(p)} is present but holds no .git entry (an unmounted "
                               "mount point, or a deleted .git file; its working copy may be elsewhere); " + _REPAIR)
        except OSError as e:
            return "unknown", f"the .git entry of {show(p)} cannot be examined ({e.strerror})"
    theirs, err = rev_parse_path(p, "--git-common-dir")
    if theirs is None:
        return "unknown", f"git cannot run there: {err}"
    if theirs != mine:
        # review s1 S1-1b: another repository at the registered path says nothing about the moved copy
        return "unknown", (f"git at the registered path {show(p)} reports another repository (the registered working "
                           "copy may have been moved and something new made there); " + _REPAIR)
    gd, err = rev_parse_path(p, "--git-dir")
    if gd is None:
        return "unknown", f"git reports no git directory there: {err}"
    if not _registration_is(gd, mine, p):
        return "unknown", (f"git at {show(p)} names a git directory ({show(gd)}) that is not the registration of that "
                           "path (a copied or edited .git file?); " + _REPAIR)
    their_top, err = rev_parse_path(p, "--show-toplevel")
    if their_top is None:
        return "unknown", f"git reports no top level there: {err}"
    if their_top != os.path.realpath(p):
        # review s1 S1-1c: core.worktree makes ANOTHER directory the registration's working copy
        return "unknown", (f"the working copy of the registration at {show(p)} is {show(their_top)} (core.worktree): "
                           "unset core.worktree or run `git worktree repair`, then retry")
    return "member", ""


def _registration_dirs(adm: str) -> list:
    """The entries of <common>/worktrees. [] ONLY when the directory is really absent: a dangling
    symbolic link there (a volume that is not mounted) is an error, not 'no registrations'
    (review s1 S1-4)."""
    try:
        with os.scandir(adm) as it:
            return sorted(it, key=lambda e: e.name)
    except FileNotFoundError:
        try:
            os.lstat(adm)
        except (FileNotFoundError, NotADirectoryError):
            return []
        raise


def _registered_paths(common: str) -> set:
    """The working-tree path each readable registration names."""
    out: set = set()
    try:
        entries = _registration_dirs(os.path.join(common, "worktrees"))
    except OSError:
        return out   # unlisted_registrations reports it; every linked record then lacks a registration
    for ent in entries:
        try:
            with open(os.path.join(ent.path, "gitdir"), "rb") as fh:
                raw = fh.read()
        except OSError:
            continue
        target = os.fsdecode(raw[:-1] if raw.endswith(b"\n") else raw)
        wt = os.path.dirname(os.path.normpath(os.path.join(ent.path, target)))
        out.update((wt, os.path.realpath(wt)))
    return out


def unlisted_registrations(common: str, listed: set) -> list[dict]:
    """`git worktree list` silently OMITS a registration whose gitdir file it cannot read
    (measured 2026-12-09, git 2.53.0: an unreadable or a removed <common>/worktrees/<id>/gitdir).
    Its working copy may still exist and hold ids, so every registration directory is checked
    against the listed paths, and one that git did not list is 'cannot tell'."""
    adm = os.path.join(common, "worktrees")
    try:
        entries = _registration_dirs(adm)
    except OSError as e:
        return [{"path": adm, "reason": f"the worktree registrations cannot be listed ({e.strerror})"}]
    out = []
    for ent in entries:
        try:
            if ent.is_symlink():
                # review s1 S1-4: git never makes a registration a link; whatever it points at (a copy
                # on another volume, or nothing) is a registration this tool cannot vouch for
                out.append({"path": ent.path, "reason": f"registration {show(ent.name)} is a symbolic link "
                            "(its working copy may hold ids); replace it with the real directory or run "
                            "`git worktree remove`/`git worktree prune`"})
                continue
            if not ent.is_dir(follow_symlinks=False):
                continue
        except OSError as e:
            out.append({"path": ent.path, "reason": f"registration cannot be examined ({e.strerror})"})
            continue
        try:
            with open(os.path.join(ent.path, "gitdir"), "rb") as fh:
                raw = fh.read()
        except OSError as e:
            out.append({"path": ent.path, "reason": f"registration {show(ent.name)}: its gitdir file "
                        f"cannot be read ({e.strerror}); git worktree list does not list it"})
            continue
        target = os.fsdecode(raw[:-1] if raw.endswith(b"\n") else raw)
        if not os.path.isabs(target):  # worktree.useRelativePaths: relative to the registration
            target = os.path.join(ent.path, target)
        target = os.path.normpath(target)
        wt = os.path.dirname(target)
        if os.path.basename(target) != ".git" or (wt not in listed and os.path.realpath(wt) not in listed):
            out.append({"path": wt, "reason": f"registration {show(ent.name)} is not listed by git worktree list"})
    return out


def member_worktrees(top: str, scan: Scan) -> list[str]:
    """MEMBERSHIP (three outcomes, see the module docstring and classify): returns the member
    worktrees; records the HEAD of EVERY listed worktree in scan.heads (a detached HEAD is on no
    ref, and a prunable or locked worktree's HEAD may hold the only copy of a database) and every
    'cannot tell' worktree in scan.unknown. Non-members are counted and noted, never opened."""
    mine, err = rev_parse_path(top, "--git-common-dir")
    if mine is None:
        raise Blind(f"cannot resolve the common directory of {show(top)}: {err}")
    me = os.path.realpath(top)
    listed: set = set()
    members = []
    records = worktree_records(top)
    # positive controls of the list: it holds this worktree (in a submodule or a separate-git-dir
    # repository git names the common directory in its place), and every linked worktree it names
    # has a registration that we can see
    paths = [os.path.realpath(os.fsdecode(r["worktree"])) for r in records]
    if me not in paths and not (paths[0] == mine and _git_path(top, "--git-dir", "git directory") == mine):
        raise Blind(f"git worktree list does not list this worktree ({show(me)}): the list is not complete")
    registered = _registered_paths(mine)
    stands_in = me not in paths     # record 0 is then this worktree, named by its git directory
    for i, rec in enumerate(records):
        p = os.fsdecode(rec["worktree"])
        if "bare" not in rec and "HEAD" not in rec:
            raise Blind(f"git worktree list: no HEAD for {show(p)}")
        if (i and "bare" not in rec and "prunable" not in rec
                and os.path.normpath(p) not in registered and paths[i] not in registered):
            raise Blind(f"no worktree registration names {show(p)}: the registrations cannot be read")
        if "bare" not in rec and "prunable" not in rec and os.path.isdir(p):
            scan.worktrees.append(p)
        if "branch" in rec and rec.get("HEAD", b"").strip(b"0"):
            scan.branches.add(os.fsdecode(rec["branch"]))
        listed.update((os.path.normpath(p), os.path.realpath(p)))
        if "HEAD" in rec:
            head = rec["HEAD"].decode("ascii", "replace")
            if not _SHA.fullmatch(head):
                raise Blind(f"git worktree list: HEAD {head[:80]!r} of {show(p)} is not an object name")
            if head.strip("0"):   # an unborn branch has the all-zero HEAD
                scan.heads.add(head)
        if os.path.realpath(p) == me or (stands_in and not i):
            continue              # this worktree: its copy is read as worktree:<db_path>
        verdict, why = classify(p, rec, mine)
        if verdict == "member":
            members.append(p)
        elif verdict == "not":
            scan.count("worktrees_not_members")
            scan.notes.append(f"worktree {show(p)} is not a member of this repository ({why}); not read")
        else:
            scan.unknown.append({"path": p, "reason": why})
    scan.unknown.extend(unlisted_registrations(mine, listed))
    scan.sources["worktree_members"] = len(members)
    scan.sources["worktrees_unknown"] = len(scan.unknown)
    return sorted(members)


def read_objects(top: str, shas: list[str], want: str, big: int | None = None):
    """cat_file_batch, proven: one object for every name asked, in order, of the wanted type, whose
    bytes hash to the name. An object above `big` arrives as a _Big that has hashed nothing yet; its
    first chunk is kept as .head and the hash is checked when it is drained."""
    seen = 0
    for sha, typ, data in cat_file_batch(top, shas, big):
        if seen >= len(shas) or sha != shas[seen] or typ != want:
            raise Blind(f"git cat-file --batch: object {sha[:12]} ({typ}) is not the {want} asked for")
        seen += 1
        digest = hashlib.sha1(usedforsecurity=False) if len(sha) == 40 else hashlib.sha256()
        if isinstance(data, _Big):
            digest.update(f"{typ} {data.size}\0".encode())
            data.expect(digest, sha)
        else:
            digest.update(f"{typ} {len(data)}\0".encode())
            digest.update(data)
            if digest.hexdigest() != sha:
                raise Blind(f"git cat-file --batch: the bytes of object {sha[:12]} do not hash to its name")
        yield sha, typ, data
    if seen != len(shas):
        raise Blind(f"git cat-file --batch: {seen} object(s) answered of {len(shas)} asked")


def tag_messages(top: str, tag_shas: list[str]) -> list[tuple[str, bytes]]:
    """Every tag object reachable from the given ones (tag chains followed), with its text."""
    seen: set[str] = set()
    out = []
    todo = sorted(set(tag_shas))
    while todo:
        batch = [t for t in todo if t not in seen]
        seen.update(batch)
        todo = []
        for sha, _, data in read_objects(top, batch, "tag"):
            out.append((sha, data))
            head = data.split(b"\n\n", 1)[0]
            obj = re.search(rb"^object ([0-9a-f]+)$", head, re.M)
            typ = re.search(rb"^type (\w+)$", head, re.M)
            if obj and typ and typ.group(1) == b"tag":
                todo.append(obj.group(1).decode())
    return out


def stash_commits(top: str, common: str, stash: str | None) -> list[str]:
    """Every stash entry (the refs/stash reflog) with its index and untracked commits. The entries
    git lists are compared with the reflog file, their parents with the commit objects."""
    if stash is None:
        return []
    listed = git(top, "log", "-g", "--format=%H", "refs/stash").decode("ascii").split()   # newest first
    entries = set(listed)
    # second reader, one that works in BOTH ref formats (the reftable store keeps no reflog FILE): the
    # reflog entries by index, `refs/stash@{N}`, which must equal the list in order, and N = len must not exist
    # (review s2 S2-4: comparing with the file logs/refs/stash refused every call in a reftable repository)
    if listed:
        by_index = git(top, "rev-parse", *[f"refs/stash@{{{i}}}" for i in range(len(listed))]).decode("ascii").split()
        if by_index != listed:
            raise Blind(f"git log -g lists {len(listed)} stash entries and refs/stash@{{N}} answers differently")
    if git(top, "rev-parse", "--verify", "-q", f"refs/stash@{{{len(listed)}}}", check=False).strip():
        raise Blind(f"git log -g lists {len(listed)} stash entries but refs/stash@{{{len(listed)}}} exists")
    if git(top, "rev-parse", "--show-ref-format") == b"files\n":
        try:
            with open(os.path.join(common, "logs", "refs", "stash"), "rb") as fh:
                logged = {line.split(b" ")[1].decode("ascii") for line in fh.read().split(b"\n") if line}
        except FileNotFoundError:
            logged = set()
        except (OSError, IndexError, UnicodeDecodeError) as e:
            raise Blind(f"the stash reflog cannot be read ({e})") from e
        if entries != logged:
            raise Blind(f"git log -g lists {len(entries)} stash entries, the stash reflog holds {len(logged)}")
    entries = sorted(entries | {stash})
    parents = {}
    for sha, _, body in read_objects(top, entries, "commit"):
        head = body.split(b"\n\n", 1)[0].split(b"\n")
        parents[sha] = [x[7:].decode("ascii", "replace") for x in head if x.startswith(b"parent ")]
    listed = git(top, "rev-list", "--no-walk=unsorted", "--parents", *entries).decode("ascii").split("\n")
    if {row[0]: row[1:] for row in (ln.split() for ln in listed) if row} != parents:
        raise Blind("git rev-list --parents and the stash commit objects disagree on the stash parents")
    out = set(entries)
    for entry in entries:
        out.update(parents[entry][1:3])   # the index commit and the untracked-files commit
    return sorted(out)


def cat_file_batch(top: str, shas: list[str], big: int | None = None):
    """Yield (sha, type, content) for each object through one `git cat-file --batch` (length-framed).
    An object larger than `big` bytes is yielded as a _Big (read in chunks by the consumer), so
    it is never held in memory whole."""
    if not shas:
        return
    proc = subprocess.Popen(["git", "-C", top, "cat-file", "--batch"], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
    def feed():
        try:
            for sha in shas:
                proc.stdin.write(sha.encode() + b"\n")
        except BrokenPipeError:
            pass
        finally:
            try:
                proc.stdin.close()
            except BrokenPipeError:
                pass
    t = threading.Thread(target=feed, daemon=True)
    t.start()
    out = proc.stdout
    try:
        for sha in shas:
            header = out.readline().split()
            if len(header) != 3 or header[0] != sha.encode() or not header[2].isdigit():
                proc.kill()
                raise Blind(f"git cat-file --batch: unexpected header {header!r} for {sha} "
                            "(a missing object: a partial clone or a damaged repository)")
            size = int(header[2])
            if big is not None and size > big:
                b = _Big(out, size)
                yield sha, header[1].decode("ascii", "replace"), b
                b.drain()
                out.read(1)
                continue
            data = out.read(size)
            out.read(1)
            if len(data) != size:
                proc.kill()
                raise Blind(f"git cat-file --batch: short read for {sha}")
            yield sha, header[1].decode("ascii", "replace"), data
        t.join()
        if proc.wait() != 0:
            raise Blind(f"git cat-file --batch failed: {proc.stderr.read().decode(errors='replace')[:300]}")
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stdout.close()
        proc.stderr.close()


# ---- content extraction (structural revision 6) -------------------------------------------------
# One blob is read as a set of VIEWS: the raw bytes; twelve wide-text projections; text transforms
# (markup removed, PDF kerning joined, quoted-printable and base64 decoded) of every view; and,
# recursively, the content of every container found by PARSING the bytes. Views are produced one
# at a time (a generator) and every byte a view or an expansion creates is charged to ONE byte
# budget per blob, shared by every nesting level. The budget is derived from MemAvailable.
# Every decoder branch records a hit (DECODER_HITS) so the census test can show each one is reached.

DECODER_BRANCHES = ("raw", "wide", "markup", "kerning", "qp", "base64", "gzip", "bzip2", "xz",
                    "zstd", "zip", "tar", "ar", "pdf-flate", "pdf-hex", "pdf-a85", "pdf-rl",
                    "pdf-image", "zlib", "offset", "unreadable-format", "oversized")
DECODER_HITS: dict = {}


def _hit(name: str) -> None:
    DECODER_HITS[name] = DECODER_HITS.get(name, 0) + 1


def _mem_available_share(what: str) -> int:
    """MemAvailable // MEMORY_DIVISOR in bytes, read fresh from /proc/meminfo (no fixed number).
    MemAvailable that cannot be read is BLIND (`what` cannot be bounded)."""
    try:
        with open(_MEMINFO, "rb") as fh:
            text = fh.read()
    except OSError as e:
        raise Blind(f"cannot read {_MEMINFO} to size {what}: {e}") from e
    m = re.search(rb"^MemAvailable:\s+([0-9]{1,15}) kB\s*$", text, re.M)
    if not m:
        raise Blind(f"no MemAvailable line in {_MEMINFO}: {what} cannot be sized")
    return int(m.group(1)) * 1024 // MEMORY_DIVISOR


def memory_budget() -> int:
    """The per-blob byte budget: MemAvailable // MEMORY_DIVISOR. MAX_EXPANDED (tests) replaces it;
    ID_ALLOCATOR_MEMORY_BUDGET can only lower it."""
    if MAX_EXPANDED is not None:
        return MAX_EXPANDED
    cap = _mem_available_share("the per-blob memory budget")
    return min(cap, _BUDGET_LIMIT) if _BUDGET_LIMIT is not None else cap


def copy_limit() -> int:
    """The largest part of a database copy that is read (revision 11, review r6 F4):
    MemAvailable // MEMORY_DIVISOR. COPY_LIMIT (tests) replaces it. ID_ALLOCATOR_MEMORY_BUDGET does
    NOT lower it: that bounds what one git blob may expand to, and a database copy is never
    expanded (a lower budget must not turn a readable copy BLIND). A snapshot holds at most four
    parts at a time (three, plus the second read of one), so about 4 x this limit, besides what
    sqlite uses for the copy."""
    if COPY_LIMIT is not None:
        return COPY_LIMIT
    return _mem_available_share("the database-copy read limit")


class Budget:
    """Bytes one blob may still create (views plus expansions, every nesting level together)."""

    def __init__(self, cap: int):
        self.cap = cap
        self.left = cap

    def charge(self, n: int, what: str) -> None:
        self.left -= n
        if self.left < 0:
            raise Unreadable(f"{what}: the views and expansions of this blob need more than its "
                             f"memory budget ({self.cap} bytes)")


class _Partial(Exception):
    """A stream that was identified (by a header that validates, or by its declaration) and
    failed to decode: `out` is what decoded before the error. The caller reads `out`, then the
    blob is CANNOT READ."""

    def __init__(self, out: bytes, why: str):
        super().__init__(why)
        self.out = out


# -- wide text: an explicit decoder per encoding ---------------------------------------------------
_WIDE = (("utf-16-le", 0), ("utf-16-le", 1), ("utf-16-be", 0), ("utf-16-be", 1),
         ("utf-32-le", 0), ("utf-32-le", 1), ("utf-32-le", 2), ("utf-32-le", 3),
         ("utf-32-be", 0), ("utf-32-be", 1), ("utf-32-be", 2), ("utf-32-be", 3))
_NONZERO = bytes([0] + [0xFF] * 255)              # translate: 0 -> 0, anything else -> 0xFF
_NONASCII = bytes(range(128)) + b"\xff" * 128      # translate: 0x80..0xFF -> 0xFF


def project(data: bytes, enc: str, off: int) -> bytes:
    """`data` from byte `off`, decoded as `enc` one WHOLE code unit at a time, with one output
    byte per code unit: the character itself when it is ASCII (U+0000..U+007F), else 0xFF (never
    a letter, a digit or '-'). An id prefix is ASCII (check_prefix), so this is exact for the id
    pattern, and it is a total function: there is no decode error, every unit is decoded where it
    is (a surrogate or a value above U+10FFFF is a unit that is not ASCII). A trailing partial unit
    is not a character."""
    unit = 4 if enc.startswith("utf-32") else 2
    n = (len(data) - off) // unit
    if n <= 0:
        return b""
    end = off + n * unit
    low = 0 if enc.endswith("-le") else unit - 1
    high = 0
    for i in range(unit):
        if i != low:
            high |= int.from_bytes(data[off + i:end:unit], "little")
    mask = high.to_bytes(n, "little").translate(_NONZERO)
    del high
    v = int.from_bytes(data[off + low:end:unit].translate(_NONASCII), "little")
    v |= int.from_bytes(mask, "little")
    del mask
    return v.to_bytes(n, "little")


# -- text transforms of one view --------------------------------------------------------------------
_TAG = re.compile(rb"<[^<>]{0,4096}>")
_TAG_WS = re.compile(rb"\s*<[^<>]{0,4096}>\s*")              # a pretty-printed run boundary
_KERN = re.compile(rb"\)\s*[-+]?[0-9]*\.?[0-9]*\s*\(")        # PDF [(CON-)-20(913)] TJ
_QP = re.compile(rb"=(?:\r?\n|[0-9A-Fa-f]{2})")
_B64_RUN = re.compile(rb"[A-Za-z0-9+/_\-\r\n]{4,}={0,2}")
_MAGIC_B64 = (b"H4sI", b"UEsDB", b"QlpoO", b"/Td6WFo", b"KLUv/", b"JVBERi0", b"eJ", b"eF", b"eA", b"eN")


def _b64_needles(prefix: str) -> tuple:
    """Base64 characters that every encoding of '<PREFIX>-' holds, at each of the three byte
    alignments and in both alphabets: a run without one cannot encode an id (prefilter)."""
    key = prefix.encode() + b"-"
    out = set()
    for k in (0, 1, 2):
        enc = binascii.b2a_base64(b"\0" * k + key + b"\0\0", newline=False)
        lo = -(-8 * k // 6)
        hi = (8 * (k + len(key))) // 6
        if hi > lo:
            s = enc[lo:hi]
            out.add(s)
            out.add(s.translate(bytes.maketrans(b"+/", b"-_")))
    return tuple(sorted(out))


def _transforms(view: bytes, budget: Budget, depth: int, prefix: str, qp: bool = True):
    """Text views derived from one view, lazily: markup removed (and markup with the whitespace
    around it removed: pretty-printed runs), PDF kerning joined, quoted-printable decoded, base64
    runs decoded (each decoded run is a new blob: all its views and containers are read)."""
    if b"<" in view and b">" in view:
        _hit("markup")
        for rx in (_TAG, _TAG_WS):
            t = rx.sub(b"", view)
            budget.charge(len(t), "markup view")
            yield t
            del t
    if b"(" in view and _KERN.search(view):
        _hit("kerning")
        t = _KERN.sub(b"", view)
        budget.charge(len(t), "kerning view")
        yield t
        del t
    if qp and b"=" in view and _QP.search(view):
        _hit("qp")
        t = binascii.a2b_qp(view)
        budget.charge(len(t), "quoted-printable view")
        yield t
        yield from _transforms(t, budget, depth, prefix, qp=False)
        del t
    needles = _b64_needles(prefix)
    if any(nd in view for nd in needles + _MAGIC_B64):
        for m in _B64_RUN.finditer(view):
            run = m.group(0).replace(b"\r", b"").replace(b"\n", b"").rstrip(b"=")
            if not any(nd in run for nd in needles) and not run.startswith(_MAGIC_B64):
                continue
            alt = b"-" in run or b"_" in run
            if alt:
                run = run.translate(bytes.maketrans(b"-_", b"+/"))
            for k in range(4):
                s = run[k:]
                s = s[:len(s) // 4 * 4]
                if not s:
                    continue
                try:
                    dec = binascii.a2b_base64(s)
                except binascii.Error:
                    continue     # a speculative run, not a declared stream: nothing to read
                _hit("base64")
                budget.charge(len(dec), "base64 view")
                yield from texts(dec, budget, depth, prefix)
                del dec


# -- containers ---------------------------------------------------------------------------------------
_CHUNK = 1 << 20


def _decomp(d, data: bytes, budget: Budget, what: str, errors) -> tuple:
    """Stream `data` through decompressor `d` (bz2 / lzma / zstd object API) under the budget.
    Returns (output, unused bytes after the end of the stream); _Partial on a decode error or a
    stream that ends early."""
    out = []
    buf = data
    while True:
        try:
            chunk = d.decompress(buf, _CHUNK)
        except errors as e:
            raise _Partial(b"".join(out), f"{what}: {type(e).__name__}: {str(e)[:100]}") from e
        budget.charge(len(chunk), what)
        out.append(chunk)
        buf = b""
        if d.eof:
            return b"".join(out), d.unused_data
        if d.needs_input:
            raise _Partial(b"".join(out), f"{what}: the stream ends before its end marker")


def _inflate(data: bytes, budget: Budget, what: str) -> tuple:
    """Raw deflate under the budget: (output, bytes after the deflate stream). _Partial on an
    error or a truncated stream; the output decoded before the error is kept."""
    d = zlib.decompressobj(-15)
    out = []
    buf = data
    try:
        while True:
            chunk = d.decompress(buf, _CHUNK)
            budget.charge(len(chunk), what)
            out.append(chunk)
            buf = d.unconsumed_tail
            if d.eof:
                return b"".join(out), d.unused_data
            if not buf:
                chunk = d.flush()
                budget.charge(len(chunk), what)
                out.append(chunk)
                if d.eof:
                    return b"".join(out), d.unused_data
                raise _Partial(b"".join(out), f"{what}: the deflate stream is truncated")
    except zlib.error as e:
        raise _Partial(b"".join(out), f"{what}: zlib.error: {str(e)[:100]}") from e


def _gzip_header_ok(data: bytes, p: int) -> bool:
    """A gzip member header that validates: magic, method 8, reserved flag bits 0, XFL 0/2/4 and a
    known OS byte (RFC 1952)."""
    h = data[p:p + 10]
    return (len(h) == 10 and h[:3] == b"\x1f\x8b\x08" and h[3] & 0xE0 == 0 and h[8] in (0, 2, 4)
            and (h[9] <= 13 or h[9] == 255))


def _gunzip(data: bytes, budget: Budget) -> bytes:
    """Every member of a gzip stream that starts at byte 0, CRC-32 and length checked."""
    out = []
    pos = 0
    while True:
        flg = data[pos + 3]
        q = pos + 10
        try:
            if flg & 4:
                q += 2 + int.from_bytes(data[q:q + 2], "little")
            if flg & 8:
                q = data.index(b"\0", q) + 1
            if flg & 16:
                q = data.index(b"\0", q) + 1
        except ValueError:
            raise _Partial(b"".join(out), "gzip: the member header is truncated") from None
        if flg & 2:
            q += 2
        try:
            body, rest = _inflate(data[q:], budget, "gzip")
        except _Partial as e:
            raise _Partial(b"".join(out) + e.out, str(e)) from None
        out.append(body)
        if len(rest) < 8:
            raise _Partial(b"".join(out), "gzip: the member trailer is truncated")
        if (int.from_bytes(rest[:4], "little") != zlib.crc32(body)
                or int.from_bytes(rest[4:8], "little") != len(body) & 0xFFFFFFFF):
            raise _Partial(b"".join(out), "gzip: CRC-32 or length mismatch")
        pos = len(data) - len(rest) + 8
        if not _gzip_header_ok(data, pos):
            return b"".join(out)   # trailing bytes are read in the raw view


def _zlib_stream(data: bytes, budget: Budget, what: str) -> tuple:
    """A zlib stream (RFC 1950) at byte 0: (output, rest). Adler-32 checked; _Partial on any
    error (decoded output kept)."""
    if len(data) < 2 or data[0] & 0x0F != 8 or (data[0] << 8 | data[1]) % 31 != 0:
        raise _Partial(b"", f"{what}: not a zlib header")
    if data[1] & 0x20:
        raise _Partial(b"", f"{what}: a preset dictionary is needed")
    body, rest = _inflate(data[2:], budget, what)
    if len(rest) < 4:
        raise _Partial(body, f"{what}: the Adler-32 trailer is missing")
    if int.from_bytes(rest[:4], "big") != zlib.adler32(body):
        raise _Partial(body, f"{what}: Adler-32 mismatch")
    return body, rest[4:]


def _xz_header_ok(data: bytes, p: int) -> bool:
    h = data[p:p + 12]
    return len(h) == 12 and h[:6] == b"\xfd7zXZ\x00" and zlib.crc32(h[6:8]) == int.from_bytes(h[8:12], "little")


def _tar_header_ok(data: bytes, p: int) -> bool:
    """A tar header block at `p` whose checksum validates (POSIX: unsigned or signed sum)."""
    h = data[p:p + 512]
    if len(h) < 512 or h == b"\0" * 512:
        return False
    try:
        want = int(h[148:156].replace(b"\0", b" ").strip() or b"-1", 8)
    except ValueError:
        return False
    blank = h[:148] + b" " * 8 + h[156:]
    return want in (sum(blank), sum(b - 256 if b > 127 else b for b in blank))


def _find_eocd(data: bytes) -> int:
    """The offset of a zip end-of-central-directory record whose comment length reaches exactly
    the end of the blob, or -1."""
    lo = max(0, len(data) - 22 - 65535)
    p = data.rfind(b"PK\x05\x06", lo)
    while p >= lo:
        if p + 22 <= len(data) and p + 22 + int.from_bytes(data[p + 20:p + 22], "little") == len(data):
            return p
        p = data.rfind(b"PK\x05\x06", lo, p)
    return -1


_UNREADABLE_FORMATS = ((b"7z\xbc\xaf\x27\x1c", "7z"), (b"Rar!\x1a\x07", "rar"), (b"MSCF\0\0\0\0", "cab"),
                       (b"\x04\x22\x4d\x18", "lz4"), (b"LZIP", "lzip"), (b"\x1f\x9d", "unix compress"),
                       (b"\x89LZO\x00\r\n\x1a\n", "lzop"))
_PDF_STREAM = re.compile(rb"(?<![A-Za-z])stream\r?\n")   # the keyword, never the tail of "endstream"
_PDF_IMAGE = {b"DCTDecode", b"DCT", b"JPXDecode", b"JBIG2Decode", b"CCITTFaxDecode", b"CCF"}
_CANDIDATE = re.compile(rb"\x1f\x8b\x08|BZh[1-9]1AY&SY|\xfd7zXZ\x00|\x28\xb5\x2f\xfd|ustar|%PDF-|x[\x01\x5e\x9c\xda]")


def _pdf_streams(data: bytes, budget: Budget):
    """The decoded content of every stream of a PDF, decoded by the filters the stream's own
    dictionary declares. A filter chain that does not decode, or a filter this tool has no
    decoder for (other than an image filter, whose data cannot hold text), is CANNOT READ."""
    for m in _PDF_STREAM.finditer(data):
        start = m.end()
        before = data[max(0, m.start() - 4096):m.start()]
        k = before.rfind(b"obj")
        dct = before[k + 3:] if k >= 0 else before
        if b"<<" not in dct or not dct.rstrip().endswith(b">>"):
            continue   # the keyword inside some other text: not right after a stream dictionary
        ln = re.search(rb"/Length\s+([0-9]{1,12})(?!\s+[0-9]+\s+R)", dct)
        end = -1
        if ln:
            e = start + int(ln.group(1))
            if re.match(rb"\s*endstream", data[e:e + 16]):
                end = e
        if end < 0:
            e = data.find(b"endstream", start)
            if e < 0:
                raise _Partial(b"", "PDF: a stream has no endstream")
            end = e
        body = data[start:end]
        f = re.search(rb"/Filter\s*(\[[^\]]*\]|/[A-Za-z0-9]+)", dct)
        names = re.findall(rb"/([A-Za-z0-9]+)", f.group(1)) if f else []
        for name in names:
            if name in _PDF_IMAGE:
                _hit("pdf-image")
                body = None
                break
            if name in (b"FlateDecode", b"Fl"):
                _hit("pdf-flate")
                try:
                    body = _zlib_stream(body, budget, "PDF FlateDecode")[0]
                except _Partial as e:
                    raise _Partial(e.out, str(e)) from None
            elif name in (b"ASCIIHexDecode", b"AHx"):
                _hit("pdf-hex")
                h = re.sub(rb"\s", b"", body.split(b">", 1)[0])
                try:
                    body = binascii.unhexlify(h + b"0" * (len(h) % 2))
                except binascii.Error as e:
                    raise _Partial(b"", f"PDF ASCIIHexDecode: {e}") from None
            elif name in (b"ASCII85Decode", b"A85"):
                _hit("pdf-a85")
                try:
                    body = base64.a85decode(body.split(b"~>", 1)[0] + b"~>", adobe=True, ignorechars=b" \t\n\r\x0b\x0c")
                except ValueError as e:
                    raise _Partial(b"", f"PDF ASCII85Decode: {e}") from None
            elif name in (b"RunLengthDecode", b"RL"):
                _hit("pdf-rl")
                body = _run_length(body)
            else:
                raise _Partial(b"", f"PDF: no decoder for the stream filter /{name.decode('ascii', 'replace')}")
            budget.charge(len(body), "PDF stream")
        if names and body is not None:
            yield body


def _run_length(body: bytes) -> bytes:
    out = bytearray()
    i = 0
    while i < len(body):
        n = body[i]
        if n == 128:
            break
        if n < 128:
            out += body[i + 1:i + 2 + n]
            i += 2 + n
        else:
            out += body[i + 1:i + 2] * (257 - n)
            i += 2
    return bytes(out)


def _ar_members(data: bytes):
    p = 8
    while p < len(data):
        h = data[p:p + 60]
        if len(h) < 60 or h[58:60] != b"`\n" or not h[48:58].strip().isdigit():
            raise _Partial(b"", f"ar: a member header at byte {p} does not validate")
        size = int(h[48:58].strip())
        body = data[p + 60:p + 60 + size]
        if len(body) != size:
            raise _Partial(body, f"ar: member at byte {p} is truncated")
        yield body
        p += 60 + size + (size & 1)


def _tar_iter(tf):
    yield from tf


def _tar_members(data: bytes, budget: Budget):
    end = 0   # past the last member the reader listed
    try:
        with tarfile.open(fileobj=io.BytesIO(data), mode="r:") as tf:
            for info in _tar_iter(tf):
                end = max(end, info.offset_data + (-(-info.size // 512) * 512 if info.isreg() else 0))
                if not info.isreg():
                    continue
                fh = tf.extractfile(info)
                budget.charge(info.size, "tar member")
                body = fh.read()
                if len(body) != info.size:
                    raise _Partial(body, f"tar: member {info.name[:80]} is truncated")
                yield body
    except tarfile.TarError as e:
        raise _Partial(b"", f"tar: {type(e).__name__}: {str(e)[:100]}") from None
    for p in range(end, len(data) - 511, 512):   # tarfile stops silently at a block it cannot use
        if _tar_header_ok(data, p):
            raise _Partial(b"", f"tar: a member header at byte {p} is past what the reader listed")


def _zip_entries(zf) -> list:
    return zf.infolist()


def _zip_members(data: bytes, budget: Budget):
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            entries = _zip_entries(zf)
            p = _find_eocd(data)
            p = p if p >= 0 else data.rfind(b"PK\x05\x06")
            total = int.from_bytes(data[p + 10:p + 12], "little") if 0 <= p <= len(data) - 22 else 0xFFFF
            if total != 0xFFFF and total != len(entries) & 0xFFFF:   # 0xFFFF: the count is in a zip64 record
                raise _Partial(b"", f"zip: the end record counts {total} entries, the reader lists {len(entries)}")
            for info in entries:
                if info.is_dir():
                    continue
                out = []
                try:
                    with zf.open(info) as fh:
                        while True:
                            chunk = fh.read(_CHUNK)
                            if not chunk:
                                break
                            budget.charge(len(chunk), "zip member")
                            out.append(chunk)
                except (zipfile.BadZipFile, zlib.error, EOFError, OSError, lzma.LZMAError, ValueError,
                        RuntimeError, NotImplementedError) as e:   # RuntimeError: an encrypted member
                    raise _Partial(b"".join(out), f"zip member {info.filename[:80]}: "
                                   f"{type(e).__name__}: {str(e)[:100]}") from None
                yield b"".join(out)
    except (zipfile.BadZipFile, OSError, ValueError, EOFError) as e:
        raise _Partial(b"", f"zip: {type(e).__name__}: {str(e)[:100]}") from None


def _at_zero(data: bytes, budget: Budget):
    """The container that starts at byte 0 (or, for zip, whose central directory ends the
    blob), as an iterator of inner payloads; None when there is none."""
    if _gzip_header_ok(data, 0):
        _hit("gzip")
        return iter((_gunzip(data, budget),))
    if data[:3] == b"BZh" and data[4:10] == b"1AY&SY":
        _hit("bzip2")
        return _multi(data, budget, "bzip2", bz2.BZ2Decompressor, (OSError, ValueError, EOFError), b"BZh")
    if _xz_header_ok(data, 0):
        _hit("xz")
        return iter((_decomp(lzma.LZMADecompressor(lzma.FORMAT_XZ), data, budget, "xz", lzma.LZMAError)[0],))
    if data[:4] == b"\x28\xb5\x2f\xfd":
        if _zstd is None:
            _hit("unreadable-format")
            raise _Partial(b"", "zstd: this Python has no zstd reader")
        _hit("zstd")
        return _multi(data, budget, "zstd", _zstd.ZstdDecompressor, (_zstd.ZstdError, ValueError), b"\x28\xb5\x2f\xfd")
    if data[:4] in (b"PK\x03\x04", b"PK\x05\x06") or _find_eocd(data) >= 0:
        _hit("zip")
        return _zip_members(data, budget)
    if _tar_header_ok(data, 0):
        _hit("tar")
        return _tar_members(data, budget)
    if data[:8] == b"!<arch>\n":
        _hit("ar")
        return _ar_members(data)
    if b"%PDF-" in data[:1024]:
        return _pdf_streams(data, budget)
    for magic, name in _UNREADABLE_FORMATS:
        if data.startswith(magic):
            _hit("unreadable-format")
            raise _Partial(b"", f"{name}: no reader for this format")
    return None


def _multi(data: bytes, budget: Budget, what: str, factory, errors, magic: bytes):
    """Concatenated streams of one format, each checked by its own decoder."""
    out = []
    rest = data
    while rest.startswith(magic):
        try:
            body, rest = _decomp(factory(), rest, budget, what, errors)
        except _Partial as e:
            raise _Partial(b"".join(out) + e.out, str(e)) from None
        out.append(body)
    yield b"".join(out)


def _candidates(data: bytes, budget: Budget):
    """Containers that start at a byte other than 0 (inside an unrecognised wrapper: a script
    with a payload, an unknown binary). Found by magic and VALIDATED before use. A candidate whose
    header validates (gzip RFC 1952 fields, bzip2 10-byte magic, xz header CRC, zstd frame,
    tar checksum, a PDF in a binary blob) is identified: a decode error is CANNOT READ. A bare
    zlib stream has a 2-byte header only: it is read when it decodes and checks, else it is a
    coincidence (counted in sources.container_candidates_unverified)."""
    pos = 1
    while True:
        m = _CANDIDATE.search(data, pos)
        if not m:
            return
        p = m.start()
        g = m.group(0)
        pos = p + 1
        if g == b"ustar":
            h = p - 257
            if h > 0 and _tar_header_ok(data, h):
                _hit("offset")
                budget.charge(len(data) - h, "tar at an offset")
                yield ("tar", lambda h=h: _tar_members(data[h:], budget))
            continue
        if g == b"%PDF-":
            if b"\0" in data:
                _hit("offset")
                budget.charge(len(data) - p, "PDF at an offset")
                yield ("pdf", lambda p=p: _pdf_streams(data[p:], budget))
            continue
        if g[:1] == b"x":
            yield ("zlib", p)
            continue
        if g[:3] == b"\x1f\x8b\x08" and not _gzip_header_ok(data, p):
            continue
        if g[:1] == b"\xfd" and not _xz_header_ok(data, p):
            continue
        if g[:1] == b"\x28" and (p + 4 >= len(data) or data[p + 4] & 0x08):
            continue   # zstd frame header descriptor: the reserved bit must be 0
        _hit("offset")
        budget.charge(len(data) - p, "container at an offset")
        yield ("stream", p)


def _containers(data: bytes, budget: Budget, depth: int):
    """Inner payloads of every container in `data`, lazily. An identified container that does
    not decode yields what decoded, then raises Unreadable (CANNOT READ, never 'free')."""
    def level(what):
        if depth >= MAX_DEPTH:
            raise Unreadable(f"{what}: containers nested deeper than {MAX_DEPTH} levels")
    try:
        inner = _at_zero(data, budget)
        if inner is not None:
            level("container")
            yield from inner
            return
        for kind, arg in _candidates(data, budget):
            if kind == "zlib":
                try:
                    body = _zlib_stream(data[arg:], budget, "zlib")[0]
                except _Partial:
                    _UNVERIFIED[0] += 1
                    continue
                _hit("zlib")
                level(f"zlib at byte {arg}")
                yield body
            elif kind in ("tar", "pdf"):
                level(f"{kind} at an offset")
                yield from arg()
            else:
                level(f"container at byte {arg}")
                sub = _at_zero(data[arg:], budget)
                if sub is not None:
                    yield from sub
    except _Partial as e:
        if e.out:
            yield e.out
        raise Unreadable(str(e)) from None


_UNVERIFIED = [0]   # bare zlib candidates at an offset that did not decode (coincidences)


def texts(data: bytes, budget: Budget | None = None, depth: int = 0, prefix: str = "CON"):
    """Every view of one blob that a mention can hide in, lazily, raw bytes FIRST (a mention only
    ever BLOCKS a number, so reading more never makes an answer wrong): the raw bytes and their
    text transforms; with a NUL byte, the twelve wide-text projections (UTF-16LE/BE at offsets 0
    and 1, UTF-32LE/BE at offsets 0 to 3) and their transforms; and, for every container found
    by parsing, all of this again for its content. Each view is charged to one byte budget per
    blob; over budget, a container that does not decode, or nesting deeper than MAX_DEPTH is
    Unreadable (CANNOT READ)."""
    if budget is None:
        budget = Budget(memory_budget())
    _hit("raw")
    yield data
    yield from _transforms(data, budget, depth, prefix)
    if b"\0" in data:
        for enc, off in _WIDE:
            n = (len(data) - off) // (4 if enc.startswith("utf-32") else 2)
            budget.charge(max(n, 0), f"{enc} view at byte {off}")
            _hit("wide")
            v = project(data, enc, off)
            yield v
            yield from _transforms(v, budget, depth, prefix)
            del v
    for inner in _containers(data, budget, depth):
        yield from texts(inner, budget, depth + 1, prefix)
        del inner


class _Big:
    """A blob larger than its memory budget, read in chunks (raw bytes only)."""

    def __init__(self, stream, size: int):
        self.stream = stream
        self.size = size
        self.left = size
        self.head = b""          # the first chunk (a commit's headers)
        self._digest = None
        self._first = None

    def expect(self, digest, sha: str) -> None:
        """Check, while the content is read, that it hashes to `sha`; keeps the first chunk."""
        self._digest, self._sha = digest, sha
        self._first = next(self._read(), b"")
        self.head = self._first

    def _read(self):
        while self.left > 0:
            c = self.stream.read(min(_CHUNK, self.left))
            if not c:
                raise Blind("git cat-file --batch: short read of a large object")
            self.left -= len(c)
            if self._digest is not None:
                self._digest.update(c)
                if not self.left and self._digest.hexdigest() != self._sha:
                    raise Blind(f"git cat-file --batch: the bytes of object {self._sha[:12]} do not hash to its name")
            yield c

    def chunks(self):
        if self._first:
            first, self._first = self._first, None
            yield first
        yield from self._read()

    def drain(self) -> None:
        for _ in self.chunks():
            pass


def note_texts(data, rx: re.Pattern, scan: Scan, where: str) -> None:
    """Record every mention in every view of `data`; a container that cannot be expanded, or a
    blob larger than its memory budget (read raw, in chunks), is recorded in scan.unreadable
    (CANNOT READ) after its readable views were read."""
    if isinstance(data, _Big):
        _hit("oversized")
        tail = b""
        for chunk in data.chunks():
            buf = tail + chunk
            for m in rx.finditer(buf):
                scan.note_mention(m.group(1), where)
            tail = buf[-4096:]
        scan.unreadable.append({"path": where, "reason": f"{data.size} bytes, more than the per-blob "
                                "memory budget: the raw bytes were read, the wide views and "
                                "containers were not"})
        return
    try:
        for t in texts(data, prefix=scan.prefix):
            for m in rx.finditer(t):
                scan.note_mention(m.group(1), where)
    except Unreadable as e:
        scan.unreadable.append({"path": where, "reason": str(e)})


def scan_blobs(top: str, blob_path: dict, rx: re.Pattern, scan: Scan, cache: BlobCache,
               deadline: float | None = None) -> None:
    """The mentions of every blob, whatever its bytes: binary content is read too (texts()). A
    blob with a cached complete result is not read again; the others are read once through
    `git cat-file --batch`. No unread blob is started after the deadline: BLIND, never a
    smaller answer."""
    shas = sorted(blob_path)
    missing = [s for s in shas if s not in cache.entries]
    scan.sources["blobs_read"] = len(missing)
    scan.sources["blobs_cached"] = len(shas) - len(missing)
    reader = read_objects(top, missing, "blob", big=memory_budget())
    done = 0
    try:
        for sha in shas:
            where = "tree:" + blob_path[sha]
            hit = cache.entries.get(sha)
            if hit is None:
                if deadline is not None and time.monotonic() >= deadline:
                    raise Blind(f"the time budget is used up with {len(missing) - done} of {len(missing)} "
                                "unread blob(s) left (--time-budget SECONDS; finished blobs are cached "
                                "unless --no-cache, so a new run goes on from here)")
                got, _, data = next(reader)
                assert got == sha
                one = Scan(prefix=scan.prefix)
                before = _UNVERIFIED[0]
                note_texts(data, rx, one, where)
                done += 1
                unverified = _UNVERIFIED[0] - before
                oor = one.sources.get("mentions_out_of_range", 0)
                numbers = list(one.mentioned)
                scan.unreadable.extend(one.unreadable)
                if not one.unreadable:
                    cache.put(sha, unverified, oor, numbers)
            else:
                unverified, oor, numbers = hit
                _UNVERIFIED[0] += unverified
            for n in numbers:
                scan.note_mention(n, where)
            if oor:
                scan.count("mentions_out_of_range", oor)
        next(reader, None)   # run the reader's closing checks (object count, exit status)
    finally:
        reader.close()
        cache.flush()


def fmt(prefix: str, n: int) -> str:
    return f"{prefix}-{n:03d}"


def parse_id(prefix: str, text: str) -> int:
    m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", text.strip())
    if not m:
        raise UsageError(f"{text[:60]!r} is not a {prefix}-<number> id")
    n = parse_digits(m.group(1))
    if n is None or n < 1:
        raise UsageError(f"{text[:60]!r} is outside the id domain 1 .. 2^63-1")
    return n


def create_ref(top: str, ref: str, blob: str) -> tuple[bool, str]:
    """(False, '') when `ref` was created and reads back; (True, git's error) when `ref` is there,
    so another allocator has the id. What git PRINTS never decides that: only the ref read back
    does. A failure with no ref is a writer that does not work (a lock another process still
    holds, a stale lock file): waited for briefly, then BLIND."""
    err = ""
    for delay in (0, *LOCK_DELAYS):
        time.sleep(delay)
        proc = subprocess.run(["git", "-C", top, "update-ref", "--no-deref", "--stdin"],
                              input=f"create {ref} {blob}\n".encode(),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
        if proc.returncode == 0:
            if git(top, "rev-parse", "-q", "--verify", ref, check=False).decode("ascii", "replace").strip() != blob:
                raise Blind(f"git update-ref succeeded but {ref} is not there: nothing is proven reserved")
            return False, ""
        err = proc.stderr.decode(errors="replace").strip()
        if (git(top, "rev-parse", "-q", "--verify", ref, check=False)
                or git(top, "symbolic-ref", "-q", ref, check=False)):
            return True, err
    common = _git_path(top, "--git-common-dir", "common directory")
    locks = [os.path.join(common, ref + ".lock"), os.path.join(common, "reftable", "tables.list.lock")]   # files; reftable
    for lock in locks:
        if os.path.lexists(lock):
            raise Blind(f"git update-ref cannot create {ref}: the lock file {show(lock)} is in the way and "
                        f"{ref} does not exist (a writer that was killed leaves such a file; remove it only "
                        "when no git process runs)")
    raise Blind(f"git update-ref failed and {ref} does not exist: {err[:200]}")


def absorb(earlier: Scan, later: Scan) -> Scan:
    """`later` with everything `earlier` saw added: an id seen at any time of the call stays used."""
    for n, rows in earlier.db_ids.items():
        later.db_ids.setdefault(n, rows)
    later.reserved |= earlier.reserved
    for n, where in earlier.mentioned.items():
        later.mentioned.setdefault(n, where)
    later.unknown += [u for u in earlier.unknown if u not in later.unknown]
    later.unreadable += [u for u in earlier.unreadable if u not in later.unreadable]
    return later


def confirm(scan: Scan, n: int, ref: str, rescan) -> str | None:
    """Every source read again AFTER the reservation exists: where the id came into use meanwhile
    (by a writer that does not look at reservations), or None. A re-check that cannot be made
    complete is BLIND; the ref stays either way (an id is never released)."""
    lost = (f"{ref} was created but could not be re-checked, so the id is not proven free: do not "
            "use it (the ref stays; ids are never released)")
    try:
        after = rescan(own_ref=ref)
    except Blind as e:
        raise Blind(f"{lost}: {e}") from e
    if after.incomplete():
        raise Blind(f"{lost}: a worktree or a content could not be read")
    return after.used(n, probe=False)


def reserve(repo: str, scan: Scan, purpose: str, want: int | None) -> tuple[int | None, str]:
    top = one_path(git(repo, "rev-parse", "--show-toplevel"), "git rev-parse --show-toplevel")
    n = want if want is not None else scan.next_free(probe=False)
    lost = 0
    while True:
        where = scan.used(n, probe=False)
        if where is not None:
            if want is not None:
                return None, f"{fmt(scan.prefix, n)} is already used ({where})"
            n += 1  # a used number is skipped; only a LOST RACE spends the retry budget
            continue
        if n > ID_MAX:
            raise Blind(f"no free id left: the next candidate {scan.prefix}-{n} is above 2^63-1")
        note = json.dumps({"id": fmt(scan.prefix, n), "purpose": purpose,
                           "tool": "scripts/workable-items/id_allocator.py"}, sort_keys=True).encode()
        blob = git(top, "hash-object", "-w", "--stdin", input_bytes=note).decode("ascii").strip()
        if not _SHA.fullmatch(blob):
            raise Blind(f"git hash-object answered {blob[:60]!r}, not an object name")
        ref = RESERVED_NS + fmt(scan.prefix, n)
        refuse_dangling_reservation(top, scan.prefix, n)   # in no listing in the reftable format (S3-4)
        taken, err = create_ref(top, ref, blob)
        if not taken:
            return n, ref
        # lost a race (or the ref appeared): never overwrite, move on
        scan.reserved.add(n)
        if want is not None:
            return None, f"{ref} already exists: {err[:200]}"
        lost += 1
        if lost >= MAX_RACE_RETRIES:
            raise Blind(f"contention: lost {lost} reservation races; nothing reserved")


# Only ASCII whitespace is folded (revision 10, review r5 F7): str.split() also splits on
# \x1c-\x1f, \x85, \xa0, U+2028 and other characters Python counts as whitespace, so two titles
# that differ only in one of them were merged into one item. re.ASCII keeps \s to the same set.
ASCII_WHITESPACE = " \t\n\r\x0b\x0c"
_WS_RUN = re.compile(r"[ \t\n\r\x0b\x0c]+")
_TRAILING_PAREN = re.compile(r"\s*\([^()]*\)\s*$", re.ASCII)


def fold(title: str) -> str:
    """A title with every run of ASCII whitespace made one space and none at either end."""
    return _WS_RUN.sub(" ", title).strip(ASCII_WHITESPACE)


def title_key(title: str) -> str:
    """A title without trailing parenthesised status notes ("(implemented, PROVISIONAL-DONE)"),
    whitespace folded: the engine and its users append such notes to an item's title."""
    t = fold(title)
    while True:
        u = _TRAILING_PAREN.sub("", t)
        if u == t or not u:
            return t
        t = u


def note_chain(title: str) -> set:
    """Every form of a title reached by removing trailing notes one at a time. The caller passes
    a title it has already folded (different_notes, the only caller), so no fold here: a second
    fold would be a step no input can observe (revision 10, mutant R10-note-chain-not-folded was
    equivalent)."""
    t = title
    out = {t}
    while True:
        u = _TRAILING_PAREN.sub("", t)
        if u == t or not u:
            return out
        out.add(u)
        t = u


def different_notes(a: str, b: str) -> bool:
    """True when two titles agree only after removing DIFFERENT trailing notes ("Port (Linux)" ~
    "Port (Windows)"): neither is the other with notes appended. Such a merge is reported as an
    advisory (review F3): it may be one item whose status note changed (measured: CON-043) or two
    items told apart only by the note (UNCONFIRMED which, per pair)."""
    fa, fb = fold(a), fold(b)
    return fa != fb and fa not in note_chain(fb) and fb not in note_chain(fa)


def batch_stamps(scan: Scan) -> set:
    """(copy, created_at) pairs that more than one row of ONE copy carries: a batch stamp
    (measured: one created_at shared by 5 different items in one copy), never an identity."""
    seen: dict = {}
    for rows in scan.db_ids.values():
        for label, _, _, created in rows:
            if created:
                seen[(label, created)] = seen.get((label, created), 0) + 1
    return {k for k, v in seen.items() if v > 1}


def audit(scan: Scan) -> tuple[list[dict], list[dict]]:
    """Two rows of one id are the same item when their titles agree after title_key, or when
    they carry one created_at that is unique within each row's copy. Identity is closed
    transitively (union-find, order-independent). More than one group is a collision.
    A merge that rests ONLY on created_at between different titles is returned as an advisory:
    it may be a rename (RM4) or two items created in the same second (over-merge, UNCONFIRMED)."""
    batch = batch_stamps(scan)
    out, advisories = [], []
    for n in sorted(scan.db_ids):
        rows = scan.db_ids[n]
        parent = list(range(len(rows)))  # union-find: identity is transitive, so order never matters

        def find(i: int) -> int:
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        stamp_only, notes_only = [], []
        for i, (lab, _, title, created_raw) in enumerate(rows):
            created = None if (lab, created_raw) in batch else created_raw
            for j in range(i):
                lab0, _, t0, c0_raw = rows[j]
                c0 = None if (lab0, c0_raw) in batch else c0_raw
                if (created and c0 and created == c0) or title_key(title) == title_key(t0):
                    parent[find(i)] = find(j)
                    if title_key(title) != title_key(t0):
                        stamp_only.append((t0, title, created))
                    elif not (created and c0 and created == c0) and different_notes(title, t0):
                        notes_only.append((t0, title))
        by_root: dict[int, list] = {}
        for i, row in enumerate(rows):
            by_root.setdefault(find(i), []).append(row)
        groups = sorted(by_root.values(), key=lambda g: (g[0][0], g[0][2]))
        if len(groups) > 1:
            out.append({"id": fmt(scan.prefix, n), "items": [
                {"title": g[0][2], "created_at": g[0][3],
                 "copies": sorted({r[0] for r in g})} for g in groups]})
        if stamp_only or notes_only:
            adv: dict = {"id": fmt(scan.prefix, n)}
            # each UNORDERED pair once (review r2 G8: rows of three copies gave (a, b) and (b, a));
            # full titles: a cut can make two different titles the same string
            if stamp_only:
                adv["merged_by_created_at_only"] = [
                    {"titles": [a, b], "created_at": c}
                    for a, b, c in sorted({(*sorted((a, b)), c) for a, b, c in stamp_only})]
            if notes_only:
                adv["merged_by_different_notes_only"] = [
                    {"titles": [a, b], "notes": [trailing_notes(a), trailing_notes(b)]}
                    for a, b in sorted({tuple(sorted(p)) for p in notes_only})]
            advisories.append(adv)
    return out, advisories


def trailing_notes(title: str) -> str:
    """What title_key removed: the trailing parenthesised notes of a folded title."""
    t = fold(title)
    return t[len(title_key(t)):].strip(ASCII_WHITESPACE)


def distinct_views(titles: list[str], width: int = 60) -> list[str]:
    """Titles cut for one line of text so that two DIFFERENT titles never print the same string
    (review r2 G8: two 40-character cuts of 'frozen-evidence exclusion gate for the 6 ...'
    printed identically). The window starts a little before the first position where any two
    titles differ and is widened until it covers the last such position."""
    if all(len(t) <= width for t in titles):
        return list(titles)
    firsts = []
    for i, a in enumerate(titles):
        for b in titles[:i]:
            if a != b:
                c = 0
                while c < min(len(a), len(b)) and a[c] == b[c]:
                    c += 1
                firsts.append(c)
    start = max(0, min(firsts) - 12) if firsts else 0
    span = max(width, (max(firsts) - start + 1) if firsts else 0)
    return [("..." if start else "") + t[start:start + span] + ("..." if len(t) > start + span else "")
            for t in titles]


def main(argv: list[str]) -> int:
    try:  # a path or ref name that is not UTF-8 is printed as \xNN, never a crash
        sys.stdout.reconfigure(errors="backslashreplace")
    except (AttributeError, ValueError):
        pass
    ap = argparse.ArgumentParser(prog="id_allocator.py", add_help=True)
    ap.add_argument("command", choices=["next", "reserve", "check", "audit"])
    ap.add_argument("id", nargs="?")
    ap.add_argument("--id", dest="id_opt", default=None, help="reserve: this exact id, or refuse")
    ap.add_argument("--repo", default=".")
    ap.add_argument("--prefix", default="CON")
    ap.add_argument("--db-path", default="docs/workable_items.db")
    ap.add_argument("--db", action="append", default=[])
    ap.add_argument("--purpose", default=None)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--no-tree-scan", action="store_true",
                    help="skip tracked text (faster; then the answer is NOT collision-proof)")
    ap.add_argument("--allow-partial", action="store_true",
                    help="next --no-tree-scan: accept an answer that did not read tracked text")
    ap.add_argument("--time-budget", type=int, default=TIME_BUDGET,
                    help="seconds after which no unread blob is started (BLIND); default %(default)s")
    ap.add_argument("--no-cache", action="store_true",
                    help="neither read nor write the per-blob scan cache")
    try:
        a = ap.parse_args(argv)
    except SystemExit as e:
        return EXIT_USAGE if e.code else EXIT_OK
    # an argument a command does not take is a usage error, never silently ignored (review
    # round 4 N7); an EMPTY id is given, so parse_id refuses it (64), never 'not given' (N3)
    if a.id is not None and a.command != "check":
        print(f"usage: {a.command} takes no positional ID (reserve takes --id ID)", file=sys.stderr)
        return EXIT_USAGE
    if a.id_opt is not None:
        if a.command not in ("check", "reserve"):
            print(f"usage: {a.command} takes no --id", file=sys.stderr)
            return EXIT_USAGE
        if a.id is not None and a.id != a.id_opt:
            print("usage: give the id once", file=sys.stderr)
            return EXIT_USAGE
        a.id = a.id_opt
    if a.purpose is not None and a.command != "reserve":
        print(f"usage: {a.command} takes no --purpose", file=sys.stderr)
        return EXIT_USAGE
    if a.command == "check" and a.id is None:
        print("check needs an ID", file=sys.stderr)
        return EXIT_USAGE
    partial_next = a.command == "next" and a.no_tree_scan
    if a.allow_partial != partial_next:
        print("usage: next --no-tree-scan did not read tracked text, so it needs --allow-partial"
              if partial_next else "usage: --allow-partial goes with next --no-tree-scan only", file=sys.stderr)
        return EXIT_USAGE
    if a.time_budget < 0:
        print("usage: --time-budget is a number of seconds, 0 or more", file=sys.stderr)
        return EXIT_USAGE
    global _BUDGET_LIMIT
    lim = os.environ.get(BUDGET_ENV)
    if lim is not None:
        if not re.fullmatch(r"[1-9][0-9]{0,18}", lim):
            print(f"usage: {BUDGET_ENV}={lim[:40]!r} is not a positive number of bytes", file=sys.stderr)
            return EXIT_USAGE
        _BUDGET_LIMIT = int(lim)
    try:
        check_prefix(a.prefix)
        check_db_path(a.db_path)
        want = None
        if a.id is not None:
            want = parse_id(a.prefix, a.id)
        rescan = functools.partial(scan_repo, a.repo, a.prefix, a.db_path, a.db,
                                   tree_scan=not a.no_tree_scan,
                                   cache=BlobCache(a.prefix, persist=not a.no_cache),
                                   deadline=time.monotonic() + a.time_budget)
        scan = rescan()
    except UsageError as e:
        print(f"usage: {e}", file=sys.stderr)
        return EXIT_USAGE
    except Blind as e:
        print(f"BLIND: {e}", file=sys.stderr)
        return EXIT_BLIND
    except Exception as e:  # noqa: BLE001 - an unexpected failure while reading is never an answer
        print(f"BLIND: internal error while scanning: {type(e).__name__}: {str(e)[:300]}", file=sys.stderr)
        return EXIT_BLIND
    for note in scan.notes:
        print(f"note: {note}", file=sys.stderr)
    for u in scan.unknown:
        print(f"CANNOT TELL: worktree {show(u['path'])}: {u['reason']}", file=sys.stderr)
    for u in scan.unreadable:
        print(f"CANNOT READ: {u['path']}: {u['reason']}", file=sys.stderr)
    partial = " (PARTIAL: --no-tree-scan)" if a.no_tree_scan else ""
    summary = {"sources": scan.sources, "max_database_or_reserved": scan.max_authoritative(),
               "distinct_numbers_mentioned": len(scan.mentioned), "tree_scan": not a.no_tree_scan,
               "partial": a.no_tree_scan or scan.incomplete(),
               "worktrees_unknown": [{"path": show(u["path"]), "reason": u["reason"]} for u in scan.unknown],
               "contents_unreadable": [{"path": u["path"], "reason": u["reason"]} for u in scan.unreadable]}
    blind_unknown = (f"BLIND: {len(scan.unknown)} registered worktree(s) cannot be told member or not "
                     f"and {len(scan.unreadable)} content(s) cannot be read (see CANNOT TELL / "
                     "CANNOT READ above); they may hold ids")

    if a.command == "next":
        if scan.incomplete():
            print(blind_unknown, file=sys.stderr)
            return EXIT_BLIND
        try:
            n = scan.next_free()
        except Blind as e:
            print(f"BLIND: {e}", file=sys.stderr)
            return EXIT_BLIND
        if a.json:
            print(json.dumps({"next": fmt(a.prefix, n), **summary}, sort_keys=True))
        else:
            print(fmt(a.prefix, n) + partial)
        return EXIT_OK
    if a.command == "check":
        try:
            where = scan.used(want)
        except Blind as e:   # the reservation probe cannot tell (a dangling symbolic reservation ref, S3-4)
            print(f"BLIND: {e}", file=sys.stderr)
            return EXIT_BLIND
        # a number not found while a source was not read is UNKNOWN, never "free" (exit 2)
        unknown_part = a.no_tree_scan or scan.incomplete()
        verdict = f"USED ({where})" if where else ("not found in the scanned sources; UNKNOWN"
                                                   if unknown_part else "free")
        if a.json:
            print(json.dumps({"id": fmt(a.prefix, want), "used": where, "verdict": verdict, **summary},
                             sort_keys=True))
        else:
            print(f"{fmt(a.prefix, want)}: {verdict}{partial}")
        if where:
            return EXIT_REFUSED
        return EXIT_BLIND if unknown_part else EXIT_OK
    if a.command == "audit":
        cols, adv = audit(scan)
        if a.json:
            print(json.dumps({"collisions": cols, "advisories": adv, **summary}, sort_keys=True, indent=1))
        else:
            for c in cols:
                views = distinct_views([i["title"] for i in c["items"]])
                print(f"COLLISION {c['id']}: " + " | ".join(
                    f"{v!r} in {len(i['copies'])} copies" for v, i in zip(views, c["items"])))
            for d in adv:
                if "merged_by_created_at_only" in d:
                    print(f"ADVISORY {d['id']}: one item only by an equal created_at: " + " | ".join(
                        "{!r} ~ {!r}".format(*distinct_views(m["titles"]))
                        for m in d["merged_by_created_at_only"]))
                if "merged_by_different_notes_only" in d:
                    print(f"ADVISORY {d['id']}: one item only after removing different trailing notes: "
                          + " | ".join("{!r}: {!r} ~ {!r}".format(
                              distinct_views([title_key(m["titles"][0])])[0], *m["notes"])
                              for m in d["merged_by_different_notes_only"]))
            print(f"{len(cols)} id(s) name more than one item; {len(adv)} advisory")
        if cols:
            return EXIT_REFUSED
        return EXIT_BLIND if scan.incomplete() else EXIT_OK
    if a.no_tree_scan:
        print("reserve refuses --no-tree-scan: a reservation must be collision-proof", file=sys.stderr)
        return EXIT_USAGE
    if scan.incomplete():
        print(blind_unknown, file=sys.stderr)
        return EXIT_BLIND
    try:
        # the first scan can take long: every source is read again right before the ref is made
        fresh = absorb(scan, rescan())
        if fresh.incomplete():
            raise Blind("a worktree or a content could not be read on the second read; nothing reserved")
        n, info = reserve(a.repo, fresh, a.purpose or "", want)
        where = None if n is None else confirm(fresh, n, info, rescan)
    except Blind as e:
        print(f"BLIND: {e}", file=sys.stderr)
        return EXIT_BLIND
    except Exception as e:  # noqa: BLE001 - an unexpected failure while reading is never an answer
        print(f"BLIND: internal error while reserving: {type(e).__name__}: {str(e)[:300]}; do not use any "
              "id from this call", file=sys.stderr)
        return EXIT_BLIND
    if n is None:
        print(f"refused: {info}", file=sys.stderr)
        return EXIT_REFUSED
    if where is not None:
        print(f"refused: {fmt(a.prefix, n)} came into use during this call ({where}) by a writer that "
              f"does not look at reservations; do not use it. {info} stays (ids are never released); "
              "run reserve again for another id", file=sys.stderr)
        return EXIT_REFUSED
    if a.json:
        print(json.dumps({"reserved": fmt(a.prefix, n), "ref": info, **summary}, sort_keys=True))
    else:
        print(fmt(a.prefix, n))
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
