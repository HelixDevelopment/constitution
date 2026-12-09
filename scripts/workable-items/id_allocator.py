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
    worktree and of every MEMBER worktree; plus every --db given (explicit, by design).
  - commit objects (message AND headers, read raw through git cat-file --batch, so no byte of a
    message ends a record early) of every commit reachable from a tip.
  - EVERY blob of every tip tree and every tip that names a blob, whatever its bytes (each
    distinct blob read once). A mention only ever BLOCKS a number, so reading more never makes an
    answer wrong; nothing is skipped as binary. Views read per blob (texts()): the raw bytes
    (binary files and SQLite copies at any path included); with a NUL byte, the UTF-16 and UTF-32
    text at every alignment; with markup, the text with tags removed (an id split across XML or
    HTML runs); and, for a container, all of this for its expanded content: gzip, bzip2, xz,
    zstd (Python 3.14), zip (.docx/.xlsx/.odt/.jar), PDF Flate streams, up to MAX_DEPTH nested
    levels and MAX_EXPANDED bytes per blob. A container that cannot be expanded (damaged, 7z,
    encrypted, too large or too deep) is CANNOT READ (see below). Commit and tag texts get the
    same views.
  - annotated tag messages (every tag object reachable from a ref, tag chains followed).
  - ref names (every ref, including names under refs/workable-items/reserved/ that are not
    exactly <PREFIX>-<N>, such as CON-0540.bak).
  - reservations: refs named exactly refs/workable-items/reserved/<PREFIX>-<N>.

MEMBERSHIP (three outcomes for every OTHER registered worktree; see member_worktrees)
  member       git, run inside the listed path, reports this repository's common directory and
               that path as its top level: its working-tree database copy is read.
  not a member PROVEN: a bare entry; a prunable entry whose path is absent; a path where git
               reports another common directory or another top level.
  cannot tell  everything else: a registered, not prunable path that is absent (a locked worktree
               on a drive that is not mounted), a path that cannot be examined (permissions),
               a prunable path that is present but holds no .git link (`git worktree repair`
               could revive it: a conservative default of revision 5, reversible, awaiting
               operator confirmation), git failing inside the path (dubious ownership,
               unreadable .git link, no top level), and a registration that `git worktree list`
               does not list (unreadable or removed gitdir file). `next` and `reserve` are BLIND
               (exit 2); `check` and `audit` give a found result (exit 1) and otherwise UNKNOWN
               (exit 2). Never "free". CANNOT READ (a container whose content cannot be
               expanded) has the same three answers.

ID DOMAIN  Ids are numbers 1 .. 2^63-1 (the engine's nextID uses int64). Every digit run is bounded
  by parse_digits BEFORE int() (leading zeros dropped, more than 19 significant digits is above
  the bound), so a run of any length is decided without Python's 4300-digit int() limit and
  CON-<4400 zeros>9 is 9 everywhere. A database row or a reservation ref above the bound is BLIND
  naming its source; a given id above it is a usage error; a free-text mention above it can never
  collide with an issuable id, so it is dropped and counted (sources.mentions_out_of_range); no
  id above the bound is ever printed or reserved.

READ SIDE EFFECTS  sqlite opens every database read-only (URI built with pathlib, so '#', '?' and
  '%' in paths are quoted), but opening a copy that is in WAL mode can create '-wal' and '-shm'
  files next to it (measured 2026-12-09, sqlite 3.46.1). A read of another worktree's copy is
  therefore not file-leaving-free. immutable=1 is deliberately NOT used: it would hide rows that
  are still only in the WAL file of a live writer. Every git call runs with GIT_NO_LAZY_FETCH=1:
  in a partial clone a missing object is BLIND, never fetched.

RESERVATION
  `reserve` writes a small JSON note as a git blob and creates
  refs/workable-items/reserved/<PREFIX>-<N> with `git update-ref --stdin` "create", which git
  refuses when the ref already exists. Refs live in the repository's common directory, so every
  worktree of one repository sees them: two allocators racing for one number cannot both win.
  A reservation is never released (ids are never reused, section 11.4.54).

USAGE
  id_allocator.py next    [--repo DIR] [--prefix CON] [--db-path REL] [--db FILE ...] [--json]
  id_allocator.py reserve [same] [--purpose TEXT] [--id ID]
  id_allocator.py check   ID [same]       (or check --id ID)
  id_allocator.py audit   [same]          ids that name two different items across database copies
  An argument a command does not take (a positional ID on next/audit/reserve, --id on next/audit,
  --purpose on anything but reserve) is a usage error, never ignored. An empty ID is a usage error.

`next` does NOT reserve: its answer is advisory and another allocator may take the number
first. Only `reserve` makes a number yours.

EXIT  0 ok (next/reserve printed an id; check: the id is free; audit: no collision)
      1 refused or found (check: the id is used or reserved; reserve --id: the id is used or its
        ref exists; audit: collisions)
      2 cannot determine (not a git repository, a git command failed, a missing object in a
        partial clone, a database copy that cannot be read or has no items.atm_id column, a
        database path that is a symbolic link or cannot be examined, an id above 2^63-1 in a
        database or reservation, no free id left in the domain, reserve lost MAX_RACE_RETRIES
        reservation races in total, a worktree that cannot be told member or not, a container
        that cannot be expanded, an internal error; check with nothing found while a source was
        not read: --no-tree-scan, a worktree that cannot be told or a container that cannot be
        read; audit with no collision while a worktree cannot be told or a container cannot be
        read. `audit --no-tree-scan` is NOT partial: audit reads only database copies, which
        --no-tree-scan does not skip, so it gives 0 or 1). 2 is never a pass.
      64 usage error (bad prefix, bad, empty or out-of-domain given id (1 .. 2^63-1), an argument
        the command does not take, a --db-path that is empty, absolute or has an empty, '.' or
        '..' part).

No network: only local git objects are read. `git fetch` is the caller's choice.
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import argparse
import bz2
import gzip
import io
import json
import lzma
import os
import re
import sqlite3
import stat
import subprocess
import sys
import tempfile
import threading
import zipfile
import zlib
from dataclasses import dataclass, field
from pathlib import Path

EXIT_OK, EXIT_REFUSED, EXIT_BLIND, EXIT_USAGE = 0, 1, 2, 64
RESERVED_NS = "refs/workable-items/reserved/"
MAX_RACE_RETRIES = 50      # lost reservation races only; skipping a used number costs nothing
ID_MAX = 2**63 - 1         # the engine's nextID (crud.go) works in int64
_ID_MAX_DIGITS = str(ID_MAX)
_SHA = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")
MAX_EXPANDED = 512 * 1024 * 1024   # bytes expanded from ONE blob, every container level together
MAX_DEPTH = 3                      # containers inside containers (a .docx in a .zip in a .gz)
_WIDE = (("utf-16-le", 0), ("utf-16-le", 1), ("utf-32-le", 0), ("utf-32-le", 1), ("utf-32-le", 2),
         ("utf-32-le", 3))         # every alignment: UTF-16BE is UTF-16LE one byte on, and so on
_TAG = re.compile(rb"<[^<>]{0,4096}>")
_PDF_STREAM = re.compile(rb"stream\r?\n(.*?)\r?\nendstream", re.S)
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

    def used(self, n: int) -> str | None:
        if n in self.reserved:
            return "reserved"
        if n in self.db_ids:
            return "database:" + self.db_ids[n][0][0]
        if n in self.mentioned:
            return self.mentioned[n]
        return None

    def next_free(self) -> int:
        n = self.max_authoritative() + 1
        while self.used(n) is not None:
            n += 1
        if n > ID_MAX:
            raise Blind(f"no free id left: the next candidate {self.prefix}-{n} is above 2^63-1")
        return n


def git_env() -> dict:
    """The environment of every git call: a read never fetches a missing object of a partial clone
    (GIT_NO_LAZY_FETCH, git >= 2.44), and a path argument is never a pathspec pattern."""
    env = dict(os.environ)
    env.update(GIT_NO_LAZY_FETCH="1", GIT_LITERAL_PATHSPECS="1")
    return env


def git(repo: str, *args: str, input_bytes: bytes | None = None, check: bool = True) -> bytes:
    proc = subprocess.run(["git", "-C", repo, *args], input=input_bytes,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
    if check and proc.returncode != 0:
        raise Blind(f"git {' '.join(args[:3])} failed ({proc.returncode}): "
                    f"{proc.stderr.decode(errors='replace').strip()[:300]}")
    return proc.stdout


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


def ro_uri(path: str) -> str:
    """sqlite read-only URI; pathlib percent-encodes '#', '?', '%' and spaces."""
    return Path(path).resolve().as_uri() + "?mode=ro"


def _text(v) -> str | None:
    if v is None or isinstance(v, str):
        return v
    if isinstance(v, bytes):
        return v.decode("utf-8", "replace")
    return str(v)


def read_db(path: str, label: str, prefix: str, scan: Scan) -> None:
    try:
        con = sqlite3.connect(ro_uri(path), uri=True)
        try:
            cols = {r[1] for r in con.execute("PRAGMA table_info(items)")}
            if "atm_id" not in cols:
                raise Blind(f"database copy {label} has no items.atm_id column")
            sel = "atm_id, title, " + ("created_at" if "created_at" in cols else "NULL")
            rows = con.execute(f"SELECT {sel} FROM items").fetchall()
        finally:
            con.close()
    except sqlite3.Error as e:
        raise Blind(f"database copy {label} cannot be read: {e}") from e
    want = prefix + "-"
    not_ids = 0
    for atm_id, title, created in rows:
        atm_id = _text(atm_id)  # a BLOB id is still an id: sqlite stores what it is given
        if not isinstance(atm_id, str) or not atm_id.startswith(want):
            not_ids += 1        # NULL or another prefix: not an id of this prefix
            continue
        m = re.match(r"[0-9]+", atm_id[len(want):])
        if not m:
            not_ids += 1
            continue
        n = check_domain(m.group(0), f"database copy {label} ({atm_id[:40]})")
        scan.db_ids.setdefault(n, []).append((label, atm_id, _text(title) or "", _text(created)))
    scan.count("database_copies")
    if not_ids:
        scan.count("database_rows_without_id", not_ids)


def db_present(path: str, label: str) -> bool:
    """Strict presence of a working-copy database file. Absent ONLY when the path (or a parent of
    it) does not exist. A dangling symbolic link, a path that cannot be examined (permissions) or
    something that is not a regular file is BLIND, never 'absent'."""
    try:
        st = os.stat(path)
    except (FileNotFoundError, NotADirectoryError):
        try:
            os.lstat(path)
        except (FileNotFoundError, NotADirectoryError):
            return False
        except OSError as e:
            raise Blind(f"{label}: the path cannot be examined ({e.strerror})") from e
        raise Blind(f"{label}: a symbolic link to a file that does not exist")
    except OSError as e:
        raise Blind(f"{label}: the database file cannot be examined ({e.strerror})") from e
    if not stat.S_ISREG(st.st_mode):
        raise Blind(f"{label}: not a regular file")
    return True


def for_each_ref(top: str) -> list[tuple[str, str, str]]:
    """(object, type, name) of every ref. NUL-terminated records, names decoded with
    os.fsdecode (a ref name need not be UTF-8)."""
    out = git(top, "for-each-ref", "--format=%(objectname) %(objecttype) %(refname)%00")
    refs = []
    for rec in out.split(b"\0\n"):
        if not rec:
            continue
        parts = rec.split(b" ", 2)
        if len(parts) != 3 or not _SHA.fullmatch(parts[0].decode("ascii", "replace")):
            raise Blind(f"git for-each-ref: unexpected record {rec[:80]!r}")
        refs.append((parts[0].decode("ascii"), parts[1].decode("ascii"), os.fsdecode(parts[2])))
    return refs


def scan_repo(repo: str, prefix: str, db_path: str, extra_dbs: list[str],
              tree_scan: bool = True) -> Scan:
    check_prefix(prefix)
    check_db_path(db_path)
    top = one_path(git(repo, "rev-parse", "--show-toplevel"), "git rev-parse --show-toplevel")
    scan = Scan(prefix=prefix)
    rx = id_regex(prefix)
    members = member_worktrees(top, scan)   # also scan.heads and scan.unknown

    refs = for_each_ref(top)
    scan.sources["refs"] = len(refs)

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
    peeled = peel(top, tips)
    for msg_sha, tag_text in tag_messages(top, [sha for sha, typ, name in refs if typ == "tag"]):
        note_texts(tag_text, rx, scan, "tag:" + msg_sha[:8])
    stash = stash_commits(top, any(name == "refs/stash" for _, _, name in refs))
    scan.sources["stash_commits"] = len(stash)
    heads = sorted(scan.heads)
    scan.sources["worktree_heads"] = len(heads)
    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})
    commit_tips = sorted(set(commit_tips) | set(stash) | set(heads))   # stash entries and worktree HEADs are tips too
    tree_tips = sorted({obj for obj, typ in peeled.values() if typ == "tree"})
    # database copies in the tree of every tip that names a commit or a tree (dedup by blob)
    blobs: dict[str, str] = {}
    for tip in commit_tips + tree_tips:
        blob = db_blob_at(top, tip, db_path)
        if blob is not None:
            blobs.setdefault(blob, tip)
    with tempfile.TemporaryDirectory(prefix="idalloc-") as tmp:
        for i, (blob, tip) in enumerate(sorted(blobs.items())):
            dest = os.path.join(tmp, f"{i}.db")
            with open(dest, "wb") as fh:
                fh.write(git(top, "cat-file", "blob", blob))
            read_db(dest, f"{tip[:8]}:{db_path}", prefix, scan)
    work_db = os.path.join(top, db_path)
    if db_present(work_db, f"worktree:{db_path}"):
        read_db(work_db, f"worktree:{db_path}", prefix, scan)
    for wt in members:
        sib_db = os.path.join(wt, db_path)
        if db_present(sib_db, f"worktree:{show(wt)}:{db_path}"):
            read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)
    for extra in extra_dbs:
        if not db_present(extra, f"--db {extra}"):
            raise Blind(f"--db {extra} does not exist")
        read_db(extra, f"file:{extra}", prefix, scan)

    for n, rows in scan.db_ids.items():
        scan.note_mention(n, "database:" + rows[0][0])

    # commit objects of every commit reachable from a ref, a stash entry or a worktree HEAD, read
    # RAW through cat-file --batch (length-framed: no byte of a message, not NUL, not \x01, can
    # end a record early; headers such as mergetag are read too)
    walk = sorted(set(stash) | set(heads))
    revs = git(top, "rev-list", "--all", "--stdin", input_bytes="".join(f"{s}\n" for s in walk).encode())
    commit_shas = revs.decode("ascii").split()
    commits = 0
    for h, body in cat_file_batch(top, commit_shas):
        commits += 1
        note_texts(body, rx, scan, "commit:" + h[:8])
    scan.sources["commit_messages"] = commits

    # tracked text of every tip tree, read once per distinct blob
    if tree_scan:
        tree_set = {obj for obj, typ in peeled.values() if typ == "tree"}
        if commit_tips:
            tree_set |= set(git(top, "rev-parse", *[f"{s}^{{tree}}" for s in commit_tips]).decode("ascii").split())
        trees = sorted(tree_set)
        scan.sources["tip_trees"] = len(trees)
        blob_path: dict[str, str] = {obj: "tag:" + obj[:8] for obj, typ in peeled.values() if typ == "blob"}
        for tree in trees:
            for ent in git(top, "ls-tree", "-r", "-z", tree).split(b"\0"):
                if not ent:
                    continue
                meta, path = ent.split(b"\t", 1)
                mode, typ, sha = meta.split(b" ")
                if typ == b"blob":
                    blob_path.setdefault(sha.decode("ascii"), path.decode(errors="backslashreplace"))
        scan.sources["distinct_blobs"] = len(blob_path)
        scan_blobs(top, blob_path, rx, scan)
    else:
        scan.sources["tip_trees"] = 0
    return scan


def db_blob_at(top: str, tip: str, db_path: str) -> str | None:
    """The blob of the database path in the tree of `tip`, or None when that tree has no file
    there. git ls-tree, not rev-parse: rev-parse answers 1 both for 'no such path' and for 'the
    tree cannot be read' (a partial clone); ls-tree exits 0 with no entry only for 'no such
    path' and fails otherwise (BLIND). A symbolic link at the path is BLIND; a directory or a
    submodule at the path is not a database file (None)."""
    out = git(top, "ls-tree", "-z", "--full-tree", tip, "--", db_path)
    want = os.fsencode(db_path)
    for ent in out.split(b"\0"):
        meta, tab, path = ent.partition(b"\t")
        if not tab or path != want:
            continue
        mode, typ, sha = meta.split(b" ")
        if typ != b"blob":
            return None
        if mode == b"120000":
            raise Blind(f"{db_path} at {tip[:8]} is a symbolic link; the database cannot be read")
        return sha.decode("ascii")
    return None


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
    return os.path.realpath(os.fsdecode(proc.stdout[:-1])), ""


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


def classify(p: str, rec: dict, mine: str) -> tuple[str, str]:
    """MEMBERSHIP of one listed worktree other than this one: ('member' | 'not' | 'unknown', why).
    'not' needs proof; everything that is not proof either way is 'unknown' (cannot tell)."""
    if "bare" in rec:
        return "not", "a bare repository entry has no working tree"
    if "prunable" in rec:
        # git also prints 'prunable' when it cannot ENTER the directory (EACCES, measured
        # 2026-12-09, git 2.53.0): prunable is proof only together with an absent path or link.
        try:
            os.lstat(p)
        except (FileNotFoundError, NotADirectoryError):
            return "not", "stale registration: the path is gone"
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
            return "unknown", f"{kind} worktree whose path is absent (a drive that is not mounted?)"
        except OSError as e:
            return "unknown", f"the path cannot be examined ({e.strerror})"
    theirs, err = rev_parse_path(p, "--git-common-dir")
    if theirs is None:
        return "unknown", f"git cannot run there: {err}"
    if theirs != mine:
        return "not", "git there reports another repository"
    their_top, err = rev_parse_path(p, "--show-toplevel")
    if their_top is None:
        return "unknown", f"git reports no top level there: {err}"
    if their_top != os.path.realpath(p):
        return "not", "its top level is elsewhere (core.worktree)"
    return "member", ""


def unlisted_registrations(common: str, listed: set) -> list[dict]:
    """`git worktree list` silently OMITS a registration whose gitdir file it cannot read
    (measured 2026-12-09, git 2.53.0: an unreadable or a removed <common>/worktrees/<id>/gitdir).
    Its working copy may still exist and hold ids, so every registration directory is checked
    against the listed paths, and one that git did not list is 'cannot tell'."""
    adm = os.path.join(common, "worktrees")
    try:
        with os.scandir(adm) as it:
            entries = sorted(it, key=lambda e: e.name)
    except FileNotFoundError:
        return []
    except OSError as e:
        return [{"path": adm, "reason": f"the worktree registrations cannot be listed ({e.strerror})"}]
    out = []
    for ent in entries:
        try:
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
    for rec in worktree_records(top):
        p = os.fsdecode(rec["worktree"])
        listed.update((os.path.normpath(p), os.path.realpath(p)))
        if "HEAD" in rec:
            head = rec["HEAD"].decode("ascii", "replace")
            if not _SHA.fullmatch(head):
                raise Blind(f"git worktree list: HEAD {head[:80]!r} of {show(p)} is not an object name")
            if head.strip("0"):   # an unborn branch has the all-zero HEAD
                scan.heads.add(head)
        if os.path.realpath(p) == me:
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


def tag_messages(top: str, tag_shas: list[str]) -> list[tuple[str, bytes]]:
    """Every tag object reachable from the given ones (tag chains followed), with its text."""
    seen: set[str] = set()
    out = []
    todo = sorted(set(tag_shas))
    while todo:
        batch = [t for t in todo if t not in seen]
        seen.update(batch)
        todo = []
        for sha, data in cat_file_batch(top, batch):
            out.append((sha, data))
            head = data.split(b"\n\n", 1)[0]
            obj = re.search(rb"^object ([0-9a-f]+)$", head, re.M)
            typ = re.search(rb"^type (\w+)$", head, re.M)
            if obj and typ and typ.group(1) == b"tag":
                todo.append(obj.group(1).decode())
    return out


def stash_commits(top: str, has_stash: bool) -> list[str]:
    """Every stash entry (the refs/stash reflog) with its index and untracked commits."""
    if not has_stash:
        return []
    entries = git(top, "log", "-g", "--format=%H", "refs/stash").decode("ascii").split()
    out = set(entries)
    for e in entries:
        for k in (2, 3):
            p = subprocess.run(["git", "-C", top, "rev-parse", "-q", "--verify", f"{e}^{k}"],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=git_env())
            if p.returncode == 0:
                out.add(p.stdout.decode("ascii").strip())
    return sorted(out)


def cat_file_batch(top: str, shas: list[str]):
    """Yield (sha, content) for each object through one `git cat-file --batch` (length-framed)."""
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
            data = out.read(size)
            out.read(1)
            if len(data) != size:
                proc.kill()
                raise Blind(f"git cat-file --batch: short read for {sha}")
            yield sha, data
        t.join()
        if proc.wait() != 0:
            raise Blind(f"git cat-file --batch failed: {proc.stderr.read().decode(errors='replace')[:300]}")
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stdout.close()
        proc.stderr.close()


def _bounded(read, budget: list, what: str) -> bytes:
    """Read a decompressing stream in chunks, charging the shared byte budget of one blob."""
    out = []
    while True:
        chunk = read(1 << 20)
        if not chunk:
            return b"".join(out)
        budget[0] -= len(chunk)
        if budget[0] < 0:
            raise Unreadable(f"{what}: expands to more than {MAX_EXPANDED} bytes")
        out.append(chunk)


def expand(data: bytes, budget: list) -> list[bytes] | None:
    """The inner content of a container, or None when `data` is not one. A container that cannot
    be expanded raises Unreadable. Recognised by magic bytes: gzip, bzip2, xz, zstd (Python 3.14),
    zip (also .docx, .xlsx, .odt, .jar), PDF (Flate streams), 7z (no reader: Unreadable)."""
    try:
        if data[:2] == b"\x1f\x8b":
            return [_bounded(gzip.GzipFile(fileobj=io.BytesIO(data)).read, budget, "gzip")]
        if data[:3] == b"BZh" and data[4:10] == b"1AY&SY":
            return [_bounded(bz2.BZ2File(io.BytesIO(data)).read, budget, "bzip2")]
        if data[:6] == b"\xfd7zXZ\x00":
            return [_bounded(lzma.LZMAFile(io.BytesIO(data)).read, budget, "xz")]
        if data[:4] == b"\x28\xb5\x2f\xfd":
            if _zstd is None:
                raise Unreadable("zstd: this Python has no zstd reader")
            return [_bounded(_zstd.ZstdFile(io.BytesIO(data)).read, budget, "zstd")]
        if data[:4] in (b"PK\x03\x04", b"PK\x05\x06"):
            out = []
            with zipfile.ZipFile(io.BytesIO(data)) as zf:
                for info in zf.infolist():
                    if info.is_dir():
                        continue
                    with zf.open(info) as fh:
                        out.append(_bounded(fh.read, budget, f"zip member {info.filename[:80]}"))
            return out
        if data[:6] == b"7z\xbc\xaf\x27\x1c":
            raise Unreadable("7z: no reader for this archive format")
        if data[:5] == b"%PDF-":
            out = []
            for m in _PDF_STREAM.finditer(data):
                d = zlib.decompressobj()
                try:
                    inner = d.decompress(m.group(1), max(budget[0], 0) + 1)
                except zlib.error:
                    continue   # not a Flate stream (an image filter): the raw bytes were read
                budget[0] -= len(inner)
                if budget[0] < 0 or d.unconsumed_tail:
                    raise Unreadable(f"PDF stream expands to more than {MAX_EXPANDED} bytes")
                out.append(inner)
            return out
    except Unreadable:
        raise
    except (OSError, EOFError, ValueError, zlib.error, lzma.LZMAError, zipfile.BadZipFile,
            RuntimeError, NotImplementedError) as e:   # RuntimeError: an encrypted zip member
        raise Unreadable(f"the container cannot be expanded ({type(e).__name__}: {str(e)[:120]})") from e
    return None


def _wide(data: bytes, enc: str, off: int) -> bytes:
    """`data` from byte `off` on, read as `enc`, as UTF-8. The tail is padded with NUL bytes to a
    whole code unit, so big-endian text read one byte on keeps its LAST character (an id that
    ends the blob)."""
    unit = 4 if "32" in enc else 2
    part = data[off:]
    part += b"\0" * (-len(part) % unit)
    return part.decode(enc, "replace").encode("utf-8", "replace")


def texts(data: bytes, budget: list | None = None, depth: int = 0):
    """Every view of one blob that a mention can hide in, raw bytes FIRST (a mention only ever
    BLOCKS a number, so reading more never makes an answer wrong): the raw bytes; with a NUL byte,
    the UTF-16 and UTF-32 text at every alignment; with markup, the text with tags removed (an id
    split across XML runs); and, for a container, all of this again for its expanded content."""
    if budget is None:
        budget = [MAX_EXPANDED]
    base = [data]
    if b"\0" in data:
        base += [_wide(data, enc, off) for enc, off in _WIDE]
    for b in base:
        yield b
        if b"<" in b and b">" in b:
            yield _TAG.sub(b"", b)
    inner = expand(data, budget) if data[:1] in b"\x1f\x28BP7%\xfd" else None
    if inner is not None:
        if depth >= MAX_DEPTH:
            raise Unreadable(f"containers nested deeper than {MAX_DEPTH} levels")
        for x in inner:
            yield from texts(x, budget, depth + 1)


def note_texts(data: bytes, rx: re.Pattern, scan: Scan, where: str) -> None:
    """Record every mention in every view of `data`; a container that cannot be expanded is
    recorded in scan.unreadable (CANNOT READ) after its readable views were read."""
    try:
        for t in texts(data):
            for m in rx.finditer(t):
                scan.note_mention(m.group(1), where)
    except Unreadable as e:
        scan.unreadable.append({"path": where, "reason": str(e)})


def scan_blobs(top: str, blob_path: dict, rx: re.Pattern, scan: Scan) -> None:
    """Read every blob once through `git cat-file --batch`, whatever its bytes: binary content
    is read too (texts())."""
    for sha, data in cat_file_batch(top, sorted(blob_path)):
        note_texts(data, rx, scan, "tree:" + blob_path[sha])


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


def reserve(repo: str, scan: Scan, purpose: str, want: int | None) -> tuple[int | None, str]:
    top = one_path(git(repo, "rev-parse", "--show-toplevel"), "git rev-parse --show-toplevel")
    n = want if want is not None else scan.next_free()
    lost = 0
    while True:
        where = scan.used(n)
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
        ref = RESERVED_NS + fmt(scan.prefix, n)
        proc = subprocess.run(["git", "-C", top, "update-ref", "--stdin"],
                              input=f"create {ref} {blob}\n".encode(),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=git_env())
        if proc.returncode == 0:
            return n, ref
        # lost a race (or the ref appeared): never overwrite, move on
        scan.reserved.add(n)
        if want is not None:
            return None, f"{ref} already exists: {proc.stderr.decode(errors='replace').strip()[:200]}"
        lost += 1
        if lost >= MAX_RACE_RETRIES:
            raise Blind(f"contention: lost {lost} reservation races; nothing reserved")


_TRAILING_PAREN = re.compile(r"\s*\([^()]*\)\s*$")


def title_key(title: str) -> str:
    """A title without trailing parenthesised status notes ("(implemented, PROVISIONAL-DONE)"),
    whitespace folded: the engine and its users append such notes to an item's title."""
    t = " ".join(title.split())
    while True:
        u = _TRAILING_PAREN.sub("", t)
        if u == t or not u:
            return t
        t = u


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
        stamp_only = []
        for i, (lab, _, title, created_raw) in enumerate(rows):
            created = None if (lab, created_raw) in batch else created_raw
            for j in range(i):
                lab0, _, t0, c0_raw = rows[j]
                c0 = None if (lab0, c0_raw) in batch else c0_raw
                if (created and c0 and created == c0) or title_key(title) == title_key(t0):
                    parent[find(i)] = find(j)
                    if title_key(title) != title_key(t0):
                        stamp_only.append((t0, title, created))
        by_root: dict[int, list] = {}
        for i, row in enumerate(rows):
            by_root.setdefault(find(i), []).append(row)
        groups = sorted(by_root.values(), key=lambda g: (g[0][0], g[0][2]))
        if len(groups) > 1:
            out.append({"id": fmt(scan.prefix, n), "items": [
                {"title": g[0][2][:120], "created_at": g[0][3],
                 "copies": sorted({r[0] for r in g})} for g in groups]})
        if stamp_only:
            advisories.append({"id": fmt(scan.prefix, n), "merged_by_created_at_only": [
                {"titles": [a[:120], b[:120]], "created_at": c} for a, b, c in sorted(set(stamp_only))]})
    return out, advisories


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
    try:
        check_prefix(a.prefix)
        check_db_path(a.db_path)
        want = None
        if a.id is not None:
            want = parse_id(a.prefix, a.id)
        scan = scan_repo(a.repo, a.prefix, a.db_path, a.db, tree_scan=not a.no_tree_scan)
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
        where = scan.used(want)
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
                print(f"COLLISION {c['id']}: " + " | ".join(
                    f"{i['title'][:60]!r} in {len(i['copies'])} copies" for i in c["items"]))
            for d in adv:
                print(f"ADVISORY {d['id']}: one item only by an equal created_at: " + " | ".join(
                    f"{m['titles'][0][:40]!r} ~ {m['titles'][1][:40]!r}" for m in d["merged_by_created_at_only"]))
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
        n, info = reserve(a.repo, scan, a.purpose or "", want)
    except Blind as e:
        print(f"BLIND: {e}", file=sys.stderr)
        return EXIT_BLIND
    if n is None:
        print(f"refused: {info}", file=sys.stderr)
        return EXIT_REFUSED
    if a.json:
        print(json.dumps({"reserved": fmt(a.prefix, n), "ref": info, **summary}, sort_keys=True))
    else:
        print(fmt(a.prefix, n))
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
