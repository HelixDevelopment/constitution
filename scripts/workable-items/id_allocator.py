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

SOURCES (read-only)
  - database copies: the database path (default docs/workable_items.db) at the tip of every ref
    (git for-each-ref: branches, remote-tracking refs and tags, peeled), plus the working-tree
    copy of EVERY worktree of the repository (git worktree list), plus every --db given.
  - commit messages of every commit reachable from any ref (git log --all).
  - tracked text of every ref tip tree (git grep -I over the de-duplicated tip trees).
  - reservations: refs under refs/workable-items/reserved/.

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

EXIT  0 ok (next/reserve printed an id; check: the id is free; audit: no collision)
      1 refused (check: the id is used or reserved; reserve: --id is used; audit: collisions)
      2 cannot determine (not a git repository, a git command failed, a database copy that cannot
        be read; check --no-tree-scan of a number not found: tracked text was not read). 2 is
        never a pass.
      64 usage error.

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

EXIT_OK, EXIT_REFUSED, EXIT_BLIND, EXIT_USAGE = 0, 1, 2, 64
RESERVED_NS = "refs/workable-items/reserved/"
MAX_RACE_RETRIES = 50


class Blind(Exception):
    """A source could not be read; the answer cannot be determined (exit 2)."""


@dataclass
class Scan:
    prefix: str
    db_ids: dict = field(default_factory=dict)      # number -> list of (source, atm_id, title, created_at)
    reserved: set = field(default_factory=set)      # numbers
    mentioned: dict = field(default_factory=dict)   # number -> first source label
    sources: dict = field(default_factory=dict)     # counts per source kind

    def note_mention(self, n: int, where: str) -> None:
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


def read_db(path: str, label: str, prefix: str, scan: Scan) -> None:
    try:
        con = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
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
        n = int(m.group(0))
        scan.db_ids.setdefault(n, []).append((label, atm_id, title or "", created))
    scan.sources["database_copies"] = scan.sources.get("database_copies", 0) + 1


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

    # reservations
    for sha, typ, name in refs:
        if name.startswith(RESERVED_NS):
            tail = name[len(RESERVED_NS):]
            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)
            if m:
                scan.reserved.add(int(m.group(1)))

    # every tip peeled to the object it finally names (a tag may name a commit, a tree or a blob)
    tips = sorted({sha for sha, typ, name in refs if typ in ("commit", "tag")})
    tips += sorted({sha for sha, typ, name in refs if typ in ("tree", "blob")} - set(tips))
    peeled = peel(top, tips)
    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})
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
    for wt in sibling_worktrees(top):
        sib_db = os.path.join(wt, db_path)
        if os.path.isfile(sib_db):
            read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)
    for extra in extra_dbs:
        if not os.path.isfile(extra):
            raise Blind(f"--db {extra} does not exist")
        read_db(extra, f"file:{extra}", prefix, scan)

    for n, rows in scan.db_ids.items():
        scan.note_mention(n, "database:" + rows[0][0])

    # commit messages of every reachable commit
    msgs = git(top, "log", "--all", "--format=%H%x00%B%x01")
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


def sibling_worktrees(top: str) -> list[str]:
    """Every OTHER worktree path of the repository (`git worktree list --porcelain`); a bare entry
    is skipped, a worktree whose directory is gone (prunable) has no working copy to read."""
    me = os.path.realpath(top)
    paths = []
    for line in git(top, "worktree", "list", "--porcelain").decode().splitlines():
        if line.startswith("worktree "):
            p = line[len("worktree "):]
            if os.path.realpath(p) != me and os.path.isdir(p):
                paths.append(p)
    return sorted(paths)


def scan_blobs(top: str, blob_path: dict, rx: re.Pattern, scan: Scan) -> None:
    """Stream every blob once through `git cat-file --batch`; binary blobs (a NUL byte in the
    first 8000 bytes, the rule git grep -I uses) are skipped."""
    shas = sorted(blob_path)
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
        if b"\0" in data[:8000]:
            continue
        for m in rx.finditer(data):
            scan.note_mention(int(m.group(1)), "tree:" + blob_path[sha])
    t.join()
    if proc.wait() != 0:
        raise Blind(f"git cat-file --batch failed: {proc.stderr.read().decode(errors='replace')[:300]}")


def fmt(prefix: str, n: int) -> str:
    return f"{prefix}-{n:03d}"


def parse_id(prefix: str, text: str) -> int:
    m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", text.strip())
    if not m:
        raise ValueError(f"{text!r} is not a {prefix}-<number> id")
    return int(m.group(1))


def reserve(repo: str, scan: Scan, purpose: str, want: int | None) -> tuple[int | None, str]:
    top = git(repo, "rev-parse", "--show-toplevel").decode().strip()
    n = want if want is not None else scan.next_free()
    for _ in range(MAX_RACE_RETRIES):
        where = scan.used(n)
        if where is not None:
            if want is not None:
                return None, f"{fmt(scan.prefix, n)} is already used ({where})"
            n += 1
            continue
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
    return None, f"gave up after {MAX_RACE_RETRIES} reservation races"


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


def audit(scan: Scan) -> list[dict]:
    """Two rows of one id are the same item when their created_at is equal or their titles agree
    after title_key; otherwise the id names two items (a collision)."""
    out = []
    for n in sorted(scan.db_ids):
        rows = scan.db_ids[n]
        parent = list(range(len(rows)))  # union-find: identity is transitive, so order never matters

        def find(i: int) -> int:
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        for i, (_, _, title, created) in enumerate(rows):
            for j in range(i):
                _, _, t0, c0 = rows[j]
                if (created and c0 and created == c0) or title_key(title) == title_key(t0):
                    parent[find(i)] = find(j)
        by_root: dict[int, list] = {}
        for i, row in enumerate(rows):
            by_root.setdefault(find(i), []).append(row)
        groups = sorted(by_root.values(), key=lambda g: (g[0][0], g[0][2]))
        if len(groups) > 1:
            out.append({"id": fmt(scan.prefix, n), "items": [
                {"title": g[0][2][:120], "created_at": g[0][3],
                 "copies": sorted({r[0] for r in g})} for g in groups]})
    return out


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
    partial = " (PARTIAL: --no-tree-scan)" if a.no_tree_scan else ""
    summary = {"sources": scan.sources, "max_database_or_reserved": scan.max_authoritative(),
               "distinct_numbers_mentioned": len(scan.mentioned), "tree_scan": not a.no_tree_scan,
               "partial": a.no_tree_scan}

    if a.command == "next":
        n = scan.next_free()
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
        cols = audit(scan)
        if a.json:
            print(json.dumps({"collisions": cols, **summary}, sort_keys=True, indent=1))
        else:
            for c in cols:
                print(f"COLLISION {c['id']}: " + " | ".join(
                    f"{i['title'][:60]!r} in {len(i['copies'])} copies" for i in c["items"]))
            print(f"{len(cols)} id(s) name more than one item")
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
