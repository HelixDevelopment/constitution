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
      candidate is raised past every number that is already MENTIONED anywhere (commit messages
      of every ref, tracked text of every ref tip, every database copy, every reservation), so a
      number already used for something is never issued again. A mention in free text does not
      raise the maximum (free text holds test fixtures such as CON-99999999999999999999 and
      examples such as CON-2100), it only blocks that exact number. See the guide, "Departures".

SOURCES (no row is written; see READ SIDE EFFECTS)
  - database copies: the database path (default docs/workable_items.db) at every TIP: the object
    of every ref (git for-each-ref: branches, remote-tracking refs, tags, notes, peeled) and every
    stash entry (the stash reflog, with its index and untracked commits); plus the working-tree
    copy of every MEMBER worktree (see MEMBERSHIP); plus every --db given (explicit, by design).
  - commit messages of every commit reachable from any ref or stash entry.
  - tracked text of every tip tree (each distinct blob read once through git cat-file --batch).
  - annotated tag messages (every tag object reachable from a ref, tag chains followed).
  - ref names (every ref outside refs/workable-items/reserved/).
  - reservations: refs under refs/workable-items/reserved/.

MEMBERSHIP (one predicate for every working-tree database copy)
  A worktree listed by `git worktree list --porcelain` is a member when it is not marked
  prunable and git, run inside it, reports the SAME common directory as this repository AND that
  path as its top level. A bare entry (no top level), a stale registration and a path that now
  holds another repository are not members and no file in them is opened.

ID DOMAIN  Ids are numbers 1 .. 2^63-1 (the engine's nextID uses int64). A database row or a
  reservation ref above the bound is BLIND naming its source; a given id above it is a usage
  error; a free-text mention above it can never collide with an issuable id, so it is dropped and
  counted (sources.mentions_out_of_range); no id above the bound is ever printed or reserved.

READ SIDE EFFECTS  sqlite opens every database read-only (URI built with pathlib, so '#', '?' and
  '%' in paths are quoted), but opening a copy that is in WAL mode can create '-wal' and '-shm'
  files next to it (measured 2026-12-09, sqlite 3.46.1). A read of another worktree's copy is
  therefore not file-leaving-free. immutable=1 is deliberately NOT used: it would hide rows that
  are still only in the WAL file of a live writer.

RESERVATION
  `reserve` writes a small JSON note as a git blob and creates
  refs/workable-items/reserved/<PREFIX>-<N> with `git update-ref --stdin` "create", which git
  refuses when the ref already exists. Refs live in the repository's common directory, so every
  worktree of one repository sees them: two allocators racing for one number cannot both win.
  A reservation is never released (ids are never reused, section 11.4.54).

USAGE
  id_allocator.py next    [--repo DIR] [--prefix CON] [--db-path REL] [--db FILE ...] [--json]
  id_allocator.py reserve [same] [--purpose TEXT] [--id ID]
  id_allocator.py check   ID [same]
  id_allocator.py audit   [same]          ids that name two different items across database copies

`next` does NOT reserve: its answer is advisory and another allocator may take the number
first. Only `reserve` makes a number yours.

EXIT  0 ok (next/reserve printed an id; check: the id is free; audit: no collision)
      1 refused (check: the id is used or reserved; reserve: --id is used; audit: collisions)
      2 cannot determine (not a git repository, a git command failed, a database copy that cannot
        be read, an id above 2^63-1 in a database or reservation, no free id left in the domain,
        reserve lost MAX_RACE_RETRIES races in a row; check --no-tree-scan of a number not found:
        tracked text was not read). 2 is never a pass.
      64 usage error (including a given id above 2^63-1).

No network: only local git objects are read. `git fetch` is the caller's choice.
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import argparse
import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile
import threading
from dataclasses import dataclass, field
from pathlib import Path

EXIT_OK, EXIT_REFUSED, EXIT_BLIND, EXIT_USAGE = 0, 1, 2, 64
RESERVED_NS = "refs/workable-items/reserved/"
MAX_RACE_RETRIES = 50      # lost reservation races only; skipping a used number costs nothing
ID_MAX = 2**63 - 1         # the engine's nextID (crud.go) works in int64


class Blind(Exception):
    """A source could not be read; the answer cannot be determined (exit 2)."""


@dataclass
class Scan:
    prefix: str
    db_ids: dict = field(default_factory=dict)      # number -> list of (source, atm_id, title, created_at)
    reserved: set = field(default_factory=set)      # numbers
    mentioned: dict = field(default_factory=dict)   # number -> first source label
    sources: dict = field(default_factory=dict)     # counts per source kind
    notes: list = field(default_factory=list)       # human-readable notes (stderr)

    def count(self, key: str, k: int = 1) -> None:
        self.sources[key] = self.sources.get(key, 0) + k

    def note_mention(self, n: int, where: str) -> None:
        if n > ID_MAX:  # cannot collide with an issuable id; never raises the maximum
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


def git(repo: str, *args: str, input_bytes: bytes | None = None, check: bool = True) -> bytes:
    proc = subprocess.run(["git", "-C", repo, *args], input=input_bytes,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and proc.returncode != 0:
        raise Blind(f"git {' '.join(args[:3])} failed ({proc.returncode}): "
                    f"{proc.stderr.decode(errors='replace').strip()[:300]}")
    return proc.stdout


def id_regex(prefix: str) -> re.Pattern:
    return re.compile(rb"(?<![A-Za-z0-9_])" + re.escape(prefix.encode()) + rb"-([0-9]+)(?![0-9])")


def check_domain(n: int, source: str) -> int:
    """One bound for every authoritative input: an id above 2^63-1 is BLIND naming its source."""
    if n > ID_MAX:
        raise Blind(f"{source} holds an id above 2^63-1 ({n}); the engine cannot store it")
    return n


def ro_uri(path: str) -> str:
    """sqlite read-only URI; pathlib percent-encodes '#', '?', '%' and spaces."""
    return Path(path).resolve().as_uri() + "?mode=ro"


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
    for atm_id, title, created in rows:
        if not isinstance(atm_id, str) or not atm_id.startswith(want):
            continue
        m = re.match(r"[0-9]+", atm_id[len(want):])
        if not m:
            continue
        n = check_domain(int(m.group(0)), f"database copy {label} ({atm_id[:40]})")
        scan.db_ids.setdefault(n, []).append((label, atm_id, title or "", created))
    scan.count("database_copies")


def scan_repo(repo: str, prefix: str, db_path: str, extra_dbs: list[str],
              tree_scan: bool = True) -> Scan:
    if not re.fullmatch(r"[A-Z][A-Z0-9]{1,15}", prefix):
        raise ValueError(f"prefix {prefix!r} is not an id prefix (A-Z then A-Z0-9, 2-16 chars)")
    top = git(repo, "rev-parse", "--show-toplevel").decode().strip()
    scan = Scan(prefix=prefix)
    rx = id_regex(prefix)

    refs = []
    for line in git(top, "for-each-ref", "--format=%(objectname) %(objecttype) %(refname)").decode().splitlines():
        sha, typ, name = line.split(" ", 2)
        refs.append((sha, typ, name))
    scan.sources["refs"] = len(refs)

    # reservations; every other ref name is text that may mention an id
    for sha, typ, name in refs:
        if name.startswith(RESERVED_NS):
            tail = name[len(RESERVED_NS):]
            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)
            if m:
                scan.reserved.add(check_domain(int(m.group(1)), f"reservation ref {name}"))
            continue
        for m in rx.finditer(name.encode()):
            scan.note_mention(int(m.group(1)), "ref:" + name)

    # every tip peeled to the object it finally names (a tag may name a commit, a tree or a blob)
    tips = sorted({sha for sha, typ, name in refs if typ in ("commit", "tag")})
    tips += sorted({sha for sha, typ, name in refs if typ in ("tree", "blob")} - set(tips))
    peeled = peel(top, tips)
    for msg_sha, tag_text in tag_messages(top, [sha for sha, typ, name in refs if typ == "tag"]):
        for m in rx.finditer(tag_text):
            scan.note_mention(int(m.group(1)), "tag:" + msg_sha[:8])
    stash = stash_commits(top, any(name == "refs/stash" for _, _, name in refs))
    scan.sources["stash_commits"] = len(stash)
    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})
    commit_tips = sorted(set(commit_tips) | set(stash))   # a stash entry is a tip too
    # database copies at every commit tip (dedup by blob)
    blobs: dict[str, str] = {}
    for sha in commit_tips:
        out = subprocess.run(["git", "-C", top, "rev-parse", "-q", "--verify", f"{sha}^{{commit}}:{db_path}"],
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if out.returncode == 0:
            blobs.setdefault(out.stdout.decode().strip(), sha)
    with tempfile.TemporaryDirectory(prefix="idalloc-") as tmp:
        for i, (blob, tip) in enumerate(sorted(blobs.items())):
            dest = os.path.join(tmp, f"{i}.db")
            with open(dest, "wb") as fh:
                fh.write(git(top, "cat-file", "blob", blob))
            read_db(dest, f"{tip[:8]}:{db_path}", prefix, scan)
    work_db = os.path.join(top, db_path)
    if os.path.exists(work_db):
        read_db(work_db, f"worktree:{db_path}", prefix, scan)
    for wt in member_worktrees(top, scan):
        sib_db = os.path.join(wt, db_path)
        if os.path.isfile(sib_db):
            read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)
    for extra in extra_dbs:
        if not os.path.isfile(extra):
            raise Blind(f"--db {extra} does not exist")
        read_db(extra, f"file:{extra}", prefix, scan)

    for n, rows in scan.db_ids.items():
        scan.note_mention(n, "database:" + rows[0][0])

    # commit messages of every commit reachable from a ref or a stash entry
    msgs = git(top, "log", "--all", *stash, "--format=%H%x00%B%x01")
    commits = 0
    for chunk in msgs.split(b"\x01"):
        if b"\x00" not in chunk:
            continue
        commits += 1
        h, body = chunk.split(b"\x00", 1)
        for m in rx.finditer(body):
            scan.note_mention(int(m.group(1)), "commit:" + h.decode().strip()[:8])
    scan.sources["commit_messages"] = commits

    # tracked text of every tip tree, read once per distinct blob
    if tree_scan and tips:
        tree_set = {obj for obj, typ in peeled.values() if typ == "tree"}
        if commit_tips:
            tree_set |= set(git(top, "rev-parse", *[f"{s}^{{tree}}" for s in commit_tips]).decode().split())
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
                    blob_path.setdefault(sha.decode(), path.decode(errors="replace"))
        scan.sources["distinct_blobs"] = len(blob_path)
        scan_blobs(top, blob_path, rx, scan)
    else:
        scan.sources["tip_trees"] = 0
    return scan


def peel(top: str, tips: list[str]) -> dict[str, tuple[str, str]]:
    """tip sha -> (object it finally names, type), via one `git cat-file --batch-check`."""
    if not tips:
        return {}
    out = git(top, "cat-file", "--batch-check", input_bytes="".join(f"{t}^{{}}\n" for t in tips).encode())
    lines = out.decode().splitlines()
    if len(lines) != len(tips):
        raise Blind(f"git cat-file --batch-check: {len(lines)} answers for {len(tips)} tips")
    res = {}
    for tip, line in zip(tips, lines, strict=True):
        parts = line.split()
        if len(parts) != 3 or parts[1] not in ("commit", "tree", "blob", "tag"):
            raise Blind(f"git cat-file --batch-check: cannot peel {tip}: {line!r}")
        res[tip] = (parts[0], parts[1])
    return res


def common_dir(path: str) -> tuple[str, str] | None:
    """(resolved common dir, resolved top level) as git reports them inside `path`, or None."""
    proc = subprocess.run(["git", "-C", path, "rev-parse", "--path-format=absolute",
                           "--git-common-dir", "--show-toplevel"],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    lines = proc.stdout.decode(errors="replace").splitlines()
    if proc.returncode != 0 or len(lines) != 2:
        return None
    return os.path.realpath(lines[0]), os.path.realpath(lines[1])


def member_worktrees(top: str, scan: Scan) -> list[str]:
    """MEMBERSHIP: every OTHER worktree whose working copy belongs to this repository. A porcelain
    block marked prunable is skipped without running anything in it; every other entry is a member
    only when git, run inside it, reports this repository's common directory and that very path
    as its top level (a bare entry has no top level; a path now holding another repository has
    another common directory; an entry whose per-worktree core.worktree points elsewhere has
    another top level). Non-members are counted, never opened."""
    mine = common_dir(top)
    if mine is None:
        raise Blind(f"cannot resolve the common directory of {top}")
    me = os.path.realpath(top)
    blocks, cur = [], {}
    for line in git(top, "worktree", "list", "--porcelain").decode().splitlines() + [""]:
        if not line:
            if cur:
                blocks.append(cur)
            cur = {}
            continue
        key, _, val = line.partition(" ")
        cur[key] = val
    members = []
    for b in blocks:
        p = b.get("worktree", "")
        if "prunable" in b:  # stale registration: nothing is run or opened at that path
            scan.count("worktrees_not_members")
            continue
        if os.path.realpath(p) != me and os.path.isdir(p):
            theirs = common_dir(p)
            if theirs is None or theirs[0] != mine[0] or theirs[1] != os.path.realpath(p):
                scan.count("worktrees_not_members")
                scan.notes.append(f"worktree {p} is not a member of this repository; not read")
                continue
            members.append(p)
    scan.sources["worktree_members"] = len(members)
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
    entries = git(top, "log", "-g", "--format=%H", "refs/stash").decode().split()
    out = set(entries)
    for e in entries:
        for k in (2, 3):
            p = subprocess.run(["git", "-C", top, "rev-parse", "-q", "--verify", f"{e}^{k}"],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            if p.returncode == 0:
                out.add(p.stdout.decode().strip())
    return sorted(out)


def cat_file_batch(top: str, shas: list[str]):
    """Yield (sha, content) for each object through one `git cat-file --batch`."""
    if not shas:
        return
    proc = subprocess.Popen(["git", "-C", top, "cat-file", "--batch"], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    def feed():
        try:
            for sha in shas:
                proc.stdin.write(sha.encode() + b"\n")
        finally:
            proc.stdin.close()
    t = threading.Thread(target=feed, daemon=True)
    t.start()
    out = proc.stdout
    try:
        for sha in shas:
            header = out.readline().split()
            if len(header) != 3:
                proc.kill()
                raise Blind(f"git cat-file --batch: unexpected header {header!r} for {sha}")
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


def scan_blobs(top: str, blob_path: dict, rx: re.Pattern, scan: Scan) -> None:
    """Read every blob once through `git cat-file --batch`; binary blobs (a NUL byte in the
    first 8000 bytes, the rule git grep -I uses) are skipped."""
    for sha, data in cat_file_batch(top, sorted(blob_path)):
        if b"\0" in data[:8000]:
            continue
        for m in rx.finditer(data):
            scan.note_mention(int(m.group(1)), "tree:" + blob_path[sha])


def fmt(prefix: str, n: int) -> str:
    return f"{prefix}-{n:03d}"


def parse_id(prefix: str, text: str) -> int:
    m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", text.strip())
    if not m:
        raise ValueError(f"{text!r} is not a {prefix}-<number> id")
    n = int(m.group(1))
    if not 1 <= n <= ID_MAX:
        raise ValueError(f"{text!r} is outside the id domain 1 .. 2^63-1")
    return n


def reserve(repo: str, scan: Scan, purpose: str, want: int | None) -> tuple[int | None, str]:
    top = git(repo, "rev-parse", "--show-toplevel").decode().strip()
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
        blob = git(top, "hash-object", "-w", "--stdin", input_bytes=note).decode().strip()
        ref = RESERVED_NS + fmt(scan.prefix, n)
        proc = subprocess.run(["git", "-C", top, "update-ref", "--stdin"],
                              input=f"create {ref} {blob}\n".encode(),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if proc.returncode == 0:
            return n, ref
        # lost a race (or the ref appeared): never overwrite, move on
        scan.reserved.add(n)
        if want is not None:
            return None, f"{ref} already exists: {proc.stderr.decode(errors='replace').strip()[:200]}"
        lost += 1
        if lost >= MAX_RACE_RETRIES:
            raise Blind(f"contention: lost {lost} reservation races in a row; nothing reserved")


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
    ap = argparse.ArgumentParser(prog="id_allocator.py", add_help=True)
    ap.add_argument("command", choices=["next", "reserve", "check", "audit"])
    ap.add_argument("id", nargs="?")
    ap.add_argument("--id", dest="id_opt", default=None, help="reserve: this exact id, or refuse")
    ap.add_argument("--repo", default=".")
    ap.add_argument("--prefix", default="CON")
    ap.add_argument("--db-path", default="docs/workable_items.db")
    ap.add_argument("--db", action="append", default=[])
    ap.add_argument("--purpose", default="")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--no-tree-scan", action="store_true",
                    help="skip tracked text (faster; then the answer is NOT collision-proof)")
    try:
        a = ap.parse_args(argv)
    except SystemExit as e:
        return EXIT_USAGE if e.code else EXIT_OK
    if a.id_opt:
        if a.id and a.id != a.id_opt:
            print("give the id once", file=sys.stderr)
            return EXIT_USAGE
        a.id = a.id_opt
    if a.command == "check" and not a.id:
        print("check needs an ID", file=sys.stderr)
        return EXIT_USAGE
    try:
        want = None
        if a.id:
            want = parse_id(a.prefix, a.id)
        scan = scan_repo(a.repo, a.prefix, a.db_path, a.db, tree_scan=not a.no_tree_scan)
    except ValueError as e:
        print(f"usage: {e}", file=sys.stderr)
        return EXIT_USAGE
    except Blind as e:
        print(f"BLIND: {e}", file=sys.stderr)
        return EXIT_BLIND
    for note in scan.notes:
        print(f"note: {note}", file=sys.stderr)
    partial = " (PARTIAL: --no-tree-scan)" if a.no_tree_scan else ""
    summary = {"sources": scan.sources, "max_database_or_reserved": scan.max_authoritative(),
               "distinct_numbers_mentioned": len(scan.mentioned), "tree_scan": not a.no_tree_scan,
               "partial": a.no_tree_scan}

    if a.command == "next":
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
        # a number not found while tracked text was skipped is UNKNOWN, never "free" (exit 2)
        verdict = f"USED ({where})" if where else ("not found in the scanned sources; UNKNOWN"
                                                   if a.no_tree_scan else "free")
        if a.json:
            print(json.dumps({"id": fmt(a.prefix, want), "used": where, "verdict": verdict, **summary},
                             sort_keys=True))
        else:
            print(f"{fmt(a.prefix, want)}: {verdict}{partial}")
        if where:
            return EXIT_REFUSED
        return EXIT_BLIND if a.no_tree_scan else EXIT_OK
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
        return EXIT_REFUSED if cols else EXIT_OK
    if a.no_tree_scan:
        print("reserve refuses --no-tree-scan: a reservation must be collision-proof", file=sys.stderr)
        return EXIT_USAGE
    try:
        n, info = reserve(a.repo, scan, a.purpose, want)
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
