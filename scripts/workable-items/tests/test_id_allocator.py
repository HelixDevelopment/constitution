#!/usr/bin/env python3
"""Hermetic tests for scripts/workable-items/id_allocator.py (D-27).

Each test builds a throwaway git repository under a mkdtemp root (HOME is never changed; git
global and system config are switched off with GIT_CONFIG_GLOBAL/GIT_CONFIG_NOSYSTEM) that
reproduces the measured collision shape: a vehicle and main both mint `max + 1` from one base.

Run:  python3 scripts/workable-items/tests/test_id_allocator.py
Mutation proof: scripts/workable-items/tests/test_id_allocator_mutation.sh
The tool under test may be overridden with ID_ALLOCATOR (used by the mutation runner).
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import base64
import concurrent.futures
import gzip
import importlib.util
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("ID_ALLOCATOR") or os.path.join(os.path.dirname(HERE), "id_allocator.py")


def make_env(root: str) -> dict:
    env = dict(os.environ)
    cfg = os.path.join(root, "gitconfig")
    with open(cfg, "w") as fh:
        fh.write("[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n"
                 "[commit]\n\tgpgsign = false\n")
    env.update(GIT_CONFIG_GLOBAL=cfg, GIT_CONFIG_NOSYSTEM="1")
    return env


RUN_TIMEOUT = 180   # a mutant that hangs the tool (a read that opens a fifo) must FAIL the test, never hang the suite


def run(cmd, cwd, env, check=True, input=None):
    p = subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       text=True, input=input, timeout=RUN_TIMEOUT)
    if check and p.returncode != 0:
        raise AssertionError(f"{cmd} -> {p.returncode}\n{p.stdout}\n{p.stderr}")
    return p


def _rmtree(path: str) -> None:
    """Remove a directory this test created under its own mkdtemp root (prefix idalloc-test-);
    refuse anything else (section 11.4.287: no delete of an unchecked path)."""
    import shutil
    real = os.path.realpath(path)
    base = os.path.realpath(tempfile.gettempdir())
    parts = os.path.relpath(real, base).split(os.sep)
    if len(parts) < 2 or not parts[0].startswith("idalloc-test-") or parts[0] == real:
        raise AssertionError(f"refusing to delete {path!r}: not under an idalloc-test- root")
    shutil.rmtree(real)


def write_db(path: str, rows) -> None:
    if os.path.exists(path):
        os.unlink(path)
    con = sqlite3.connect(path)
    con.execute("CREATE TABLE items (atm_id TEXT NOT NULL, title TEXT NOT NULL, created_at TEXT, "
                "current_location TEXT)")
    con.executemany("INSERT INTO items VALUES (?,?,?,'Issues')", rows)
    con.commit()
    con.close()


class Fixture:
    """main: CON-001..003 -> vehicle/a adds CON-004 'vehicle thing' -> main adds CON-004 'main
    thing' and CON-005; a tracked fixture file holds CON-99999999999999999999 and CON-007; a
    commit message on branch other mentions CON-006."""

    def __init__(self, root: str):
        self.root = root
        self.env = make_env(root)
        self.repo = os.path.join(root, "repo")
        os.makedirs(os.path.join(self.repo, "docs"))
        def g(*a, **k):
            return run(["git", *a], self.repo, self.env, **k)
        g("init", "-q")
        self.db = os.path.join(self.repo, "docs", "workable_items.db")
        base = [("CON-001", "one", "t1"), ("CON-002", "two", "t2"), ("CON-003", "three", "t3")]
        write_db(self.db, base)
        g("add", "-A")
        g("commit", "-q", "-m", "base: CON-002 fixed")
        g("checkout", "-q", "-b", "vehicle/a")
        write_db(self.db, base + [("CON-004", "vehicle thing", "tv")])
        g("add", "-A")
        g("commit", "-q", "-m", "vehicle mints CON-004")
        g("checkout", "-q", "main")
        write_db(self.db, base + [("CON-004", "main thing", "tm"), ("CON-005", "five", "t5")])
        os.makedirs(os.path.join(self.repo, "tests"))
        with open(os.path.join(self.repo, "tests", "fixture.txt"), "w") as fh:
            fh.write("overflow CON-99999999999999999999 and example CON-007 and XCON-500 CON-5000x\n")
        g("add", "-A")
        g("commit", "-q", "-m", "main mints CON-004 and CON-005")
        g("checkout", "-q", "-b", "other")
        with open(os.path.join(self.repo, "note.txt"), "w") as fh:
            fh.write("note\n")
        g("add", "-A")
        g("commit", "-q", "-m", "talks about CON-006")
        g("checkout", "-q", "main")

    def tool(self, *args, cwd=None, check=False):
        return run([sys.executable, TOOL, *args], cwd or self.repo, self.env, check=check)


class IdAllocatorTest(unittest.TestCase):
    def setUp(self):
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        self.fx = Fixture(self._td.name)

    def tearDown(self):
        self._td.cleanup()

    def test_old_rule_collides_red_characterisation(self):
        # The engine's rule (max of the working-tree DB + 1) on the vehicle checkout gives
        # CON-005, which main already uses for another item: the defect this tool removes.
        run(["git", "checkout", "-q", "vehicle/a"], self.fx.repo, self.fx.env)
        con = sqlite3.connect(self.fx.db)
        mx = max(int(r[0][4:]) for r in con.execute("SELECT atm_id FROM items"))
        con.close()
        self.assertEqual(mx + 1, 5)
        p = self.fx.tool("check", "CON-005")
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)

    def test_next_skips_every_mention_and_db_on_other_refs(self):
        run(["git", "checkout", "-q", "vehicle/a"], self.fx.repo, self.fx.env)
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 0, p.stderr)
        # max over every DB copy is 5; CON-006 (commit message) and CON-007 (tracked text) are
        # mentioned, so the first free number is 8. The overflow fixture does not raise the max.
        self.assertEqual(p.stdout.strip(), "CON-008")

    def test_partial_scan_is_labelled(self):
        p = self.fx.tool("next", "--no-tree-scan", "--allow-partial")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip(), "CON-007 (PARTIAL: --no-tree-scan)")

    def test_check_used_and_free(self):
        for used in ("CON-001", "CON-004", "CON-006", "CON-007"):
            self.assertEqual(self.fx.tool("check", used).returncode, 1, used)
        self.assertEqual(self.fx.tool("check", "CON-008").returncode, 0)
        # prefix boundary: XCON-500 is not a CON id. CON-5000x IS read as CON-5000 (the engine
        # tolerates a letter suffix such as CON-014b), so 5000 is blocked: conservative.
        self.assertEqual(self.fx.tool("check", "CON-500").returncode, 0)
        self.assertEqual(self.fx.tool("check", "CON-5000").returncode, 1)

    def test_audit_reports_collision(self):
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn("COLLISION CON-004", p.stdout)
        self.assertNotIn("COLLISION CON-001", p.stdout)

    def test_audit_status_note_is_same_item(self):
        # A copy whose title only gained a trailing "(implemented, PROVISIONAL-DONE)" note and a
        # different created_at is the same item (measured shape: CON-015/016/043 on real refs).
        run(["git", "branch", "-D", "vehicle/a"], self.fx.repo, self.fx.env)
        # a deleted branch is still named by the reflogs (review s3); expire them so the copy is really gone
        run(["git", "reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all"], self.fx.repo, self.fx.env)
        def g(*a):
            return run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "noted")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title=title||' (implemented, PROVISIONAL-DONE)', created_at='z' "
                    "WHERE atm_id='CON-002'")
        con.commit()
        con.close()
        g("add", "-A")
        g("commit", "-q", "-m", "note")
        g("checkout", "-q", "main")
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_audit_clean_repo_passes(self):
        run(["git", "branch", "-D", "vehicle/a"], self.fx.repo, self.fx.env)
        # a deleted branch is still named by the reflogs (review s3); expire them so the copy is really gone
        run(["git", "reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all"], self.fx.repo, self.fx.env)
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_reserve_atomic_and_never_reused(self):
        p1 = self.fx.tool("reserve", "--purpose", "first")
        self.assertEqual((p1.returncode, p1.stdout.strip()), (0, "CON-008"), p1.stderr)
        refs = run(["git", "for-each-ref", "refs/workable-items/reserved/"], self.fx.repo, self.fx.env).stdout
        self.assertIn("refs/workable-items/reserved/CON-008", refs)
        p2 = self.fx.tool("reserve")
        self.assertEqual(p2.stdout.strip(), "CON-009")
        self.assertEqual(self.fx.tool("reserve", "--id", "CON-008").returncode, 1)
        self.assertEqual(self.fx.tool("reserve", "--id", "CON-003").returncode, 1)
        self.assertEqual(self.fx.tool("check", "CON-009").returncode, 1)

    def test_concurrent_reservations_are_distinct(self):
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
            res = list(ex.map(lambda _: self.fx.tool("reserve"), range(6)))
        ids = [r.stdout.strip() for r in res]
        self.assertTrue(all(r.returncode == 0 for r in res), [r.stderr for r in res])
        self.assertEqual(len(set(ids)), 6, ids)

    def test_create_only_refuses_existing_ref_from_race(self):
        # Simulate the race loser: the ref for the candidate appears after the scan.
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="x").stdout.strip()
        run(["git", "update-ref", "refs/workable-items/reserved/CON-008", sha], self.fx.repo, self.fx.env)
        p = self.fx.tool("reserve")
        self.assertEqual(p.stdout.strip(), "CON-009", p.stderr)
        after = run(["git", "rev-parse", "refs/workable-items/reserved/CON-008"], self.fx.repo, self.fx.env).stdout.strip()
        self.assertEqual(after, sha, "an existing reservation must never be overwritten")

    def test_race_loser_after_scan_never_overwrites(self):
        # The true race: the scan saw CON-008 free, then another allocator created its ref before
        # this one's update-ref. Drive reserve() with that stale scan.
        spec = importlib.util.spec_from_file_location("idalloc_under_test", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod  # dataclasses resolves annotations through sys.modules
        spec.loader.exec_module(mod)
        stale = mod.Scan(prefix="CON")
        stale.db_ids = {n: [("x", f"CON-{n:03d}", "t", None)] for n in range(1, 8)}
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="w").stdout.strip()
        run(["git", "update-ref", "refs/workable-items/reserved/CON-008", sha], self.fx.repo, self.fx.env)
        env_saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            n, info = mod.reserve(self.fx.repo, stale, "race", None)
        finally:
            os.environ.clear()
            os.environ.update(env_saved)
        self.assertEqual(n, 9, info)
        after = run(["git", "rev-parse", "refs/workable-items/reserved/CON-008"], self.fx.repo, self.fx.env).stdout.strip()
        self.assertEqual(after, sha, "the race winner's reservation was overwritten")

    def test_reservation_seen_from_second_worktree(self):
        wt = os.path.join(self.fx.root, "wt2")
        run(["git", "worktree", "add", "-q", wt, "other"], self.fx.repo, self.fx.env)
        a = self.fx.tool("reserve")
        b = self.fx.tool("reserve", cwd=wt)
        self.assertEqual((a.returncode, b.returncode), (0, 0), a.stderr + b.stderr)
        self.assertNotEqual(a.stdout.strip(), b.stdout.strip())

    def test_reserve_refuses_partial_scan(self):
        self.assertEqual(self.fx.tool("reserve", "--no-tree-scan").returncode, 64)

    def test_unreadable_db_copy_is_blind(self):
        def g(*a):
            return run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "broken")
        with open(self.fx.db, "wb") as fh:
            fh.write(b"not a database at all" * 100)
        g("add", "-A")
        g("commit", "-q", "-m", "broken db")
        g("checkout", "-q", "main")
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("BLIND", p.stderr)

    def test_not_a_repo_is_blind(self):
        empty = os.path.join(self.fx.root, "empty")
        os.makedirs(empty)
        p = self.fx.tool("next", "--repo", empty, cwd=empty)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)

    def test_usage_errors(self):
        self.assertEqual(self.fx.tool("check").returncode, 64)
        self.assertEqual(self.fx.tool("check", "ABC-1").returncode, 64)
        self.assertEqual(self.fx.tool("next", "--prefix", "con").returncode, 64)

    # ---- review round 1 (rv-idalloc-r1): tests that kill reviewer mutants RM1-RM6 and cover
    # F3 (partial check), E3 (tag on a blob), E5 (audit order) and E8 (sibling worktree copy).

    def test_reservation_raises_max(self):
        # RM1: a reservation is authoritative, so it raises the maximum, not only its own number.
        p = self.fx.tool("reserve", "--id", "CON-050")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-051")

    def test_working_tree_db_copy_counts(self):
        # RM3: an uncommitted item in the working-tree database raises the maximum.
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-030','uncommitted','u30','Issues')")
        con.commit()
        con.close()
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-031")

    def test_reserve_id_refuses_mentioned_only_id(self):
        # RM5: an id that is only mentioned (commit message CON-006, tracked text CON-007) is used.
        for used in ("CON-006", "CON-007"):
            p = self.fx.tool("reserve", "--id", used)
            self.assertEqual(p.returncode, 1, used + p.stdout + p.stderr)
        refs = run(["git", "for-each-ref", "refs/workable-items/reserved/"], self.fx.repo, self.fx.env).stdout
        self.assertEqual(refs.strip(), "")

    def test_annotated_tag_db_copy_counts(self):
        # RM6: a database copy reachable only from an annotated tag is read.
        def g(*a):
            return run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "tagged")
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-060','tag only','t60','Issues')")
        con.commit()
        con.close()
        g("add", "-A")
        g("commit", "-q", "-m", "tag-only item")
        g("tag", "-a", "only-a-tag", "-m", "tag")
        g("checkout", "-q", "main")
        g("branch", "-D", "tagged")
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-061")

    def test_remote_tracking_ref_db_copy_counts(self):
        # RM2: a database copy that only a remote-tracking ref holds (hermetic bare remote).
        bare = os.path.join(self.fx.root, "remote.git")
        run(["git", "init", "-q", "--bare", bare], self.fx.root, self.fx.env)
        def g(*a):
            return run(["git", *a], self.fx.repo, self.fx.env)
        g("remote", "add", "origin", bare)
        g("checkout", "-q", "-b", "remote-only")
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-070','remote only','t70','Issues')")
        con.commit()
        con.close()
        g("add", "-A")
        g("commit", "-q", "-m", "remote-only item")
        g("push", "-q", "origin", "remote-only")
        g("fetch", "-q", "origin")
        g("checkout", "-q", "main")
        g("branch", "-D", "remote-only")
        refs = g("for-each-ref", "--format=%(refname)").stdout
        self.assertIn("refs/remotes/origin/remote-only", refs)
        self.assertNotIn("refs/heads/remote-only", refs)
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-071")

    def test_audit_same_created_at_is_same_item(self):
        # RM4: rows with one created_at are one item even when the title was rewritten.
        run(["git", "branch", "-D", "vehicle/a"], self.fx.repo, self.fx.env)
        # a deleted branch is still named by the reflogs (review s3); expire them so the copy is really gone
        run(["git", "reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all"], self.fx.repo, self.fx.env)
        def g(*a):
            return run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "renamed")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title='completely new wording' WHERE atm_id='CON-002'")
        con.commit()
        con.close()
        g("add", "-A")
        g("commit", "-q", "-m", "rename")
        g("checkout", "-q", "main")
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_check_partial_free_is_not_a_pass(self):
        # F3: with --no-tree-scan a number not found is UNKNOWN (exit 2), never "free" (exit 0).
        p = self.fx.tool("check", "CON-007", "--no-tree-scan")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("PARTIAL", p.stdout)
        self.assertNotIn("free", p.stdout)
        pj = self.fx.tool("check", "CON-007", "--no-tree-scan", "--json")
        self.assertEqual(pj.returncode, 2)
        self.assertIs(json.loads(pj.stdout)["partial"], True)
        # a number found in a scanned source is still definitively used
        self.assertEqual(self.fx.tool("check", "CON-006", "--no-tree-scan").returncode, 1)
        nj = self.fx.tool("next", "--no-tree-scan", "--allow-partial", "--json")
        self.assertIs(json.loads(nj.stdout)["partial"], True)

    def test_sibling_worktree_uncommitted_db_counts(self):
        # E8: another worktree's uncommitted database copy is read (git worktree list).
        wt = os.path.join(self.fx.root, "wt2")
        run(["git", "worktree", "add", "-q", "-b", "vehicle/b", wt, "main"], self.fx.repo, self.fx.env)
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-030','wt2 uncommitted','w30','Issues')")
        con.commit()
        con.close()
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-031")
        p = self.fx.tool("reserve")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-031"), p.stderr)

    def test_tag_on_blob_is_read_not_blind(self):
        # E3: an annotated tag that points at a blob is not a scan failure; its text is read.
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env,
                  input="blob text mentions CON-090\n").stdout.strip()
        run(["git", "tag", "-a", "blobtag", sha, "-m", "a tag on a blob"], self.fx.repo, self.fx.env)
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)
        self.assertEqual(self.fx.tool("check", "CON-090").returncode, 1)

    def test_audit_is_order_independent(self):
        # E5: the same three copies in any order give one verdict (identity is transitive).
        X, Y, Z = (os.path.join(self.fx.root, n + ".db") for n in "XYZ")
        write_db(X, [("CON-001", "a", "1")])
        write_db(Y, [("CON-001", "b (note)", "2")])
        write_db(Z, [("CON-001", "b", "1")])
        rcs = set()
        for order in ((X, Y, Z), (Z, X, Y), (Y, Z, X)):
            args = ["audit", "--db-path", "nope.db"]
            for o in order:
                args += ["--db", o]
            rcs.add(self.fx.tool(*args).returncode)
        self.assertEqual(rcs, {0})

    def test_inherited_git_dir_is_ignored(self):
        # F1: under a git hook GIT_DIR names another repository; the tool must not write there.
        outer = os.path.join(self.fx.root, "outer")
        os.makedirs(outer)
        run(["git", "init", "-q"], outer, self.fx.env)
        env = dict(self.fx.env, GIT_DIR=os.path.join(outer, ".git"), GIT_WORK_TREE=outer)
        p = run([sys.executable, TOOL, "reserve"], self.fx.repo, env, check=False)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)
        clean = {k: v for k, v in self.fx.env.items() if k not in ("GIT_DIR", "GIT_WORK_TREE")}
        outer_refs = run(["git", "for-each-ref"], outer, clean).stdout
        self.assertEqual(outer_refs.strip(), "", "the tool wrote into the inherited GIT_DIR")
        inner = run(["git", "for-each-ref", "refs/workable-items/"], self.fx.repo, clean).stdout
        self.assertIn("reserved/CON-008", inner)

    # ---- review round 2 (rv-idalloc-r2): RV1-RV6 kills and the class-wide fixes of round 3.
    # Classes: (a) membership of the database-copy source set, (b) the int64 id-value domain,
    # (c) S3 sqlite URI quoting, S5 audit identity, S6 reserve budget, S7 more text sources.

    def g(self, *a, cwd=None, input=None):
        return run(["git", *a], cwd or self.fx.repo, self.fx.env, input=input).stdout.strip()

    def add_sibling(self, name, branch, rows=(("CON-030", "sibling uncommitted", "w30"),)):
        wt = os.path.join(self.fx.root, name)
        self.g("worktree", "add", "-q", "-b", branch, wt, "main")
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.executemany("INSERT INTO items VALUES (?,?,?,'Issues')", list(rows))
        con.commit()
        con.close()
        return wt

    def test_rv1_sibling_unreadable_db_is_blind(self):
        # RV1: an unreadable database copy in a MEMBER worktree is BLIND, never skipped.
        wt = os.path.join(self.fx.root, "wt2")
        self.g("worktree", "add", "-q", "-b", "v2", wt, "main")
        with open(os.path.join(wt, "docs", "workable_items.db"), "wb") as fh:
            fh.write(b"not a database" * 200)
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("wt2", p.stderr)

    def test_rv2_lightweight_tag_on_blob_is_read(self):
        # RV2: a ref that names a blob directly (lightweight tag) is read as text.
        b = self.g("hash-object", "-w", "--stdin", input="lightweight tag text CON-092\n")
        self.g("tag", "lt", b)
        self.assertEqual(self.fx.tool("check", "CON-092").returncode, 1)

    def test_rv3_main_worktree_db_counts_from_linked(self):
        # RV3: run from a linked worktree, the MAIN worktree's uncommitted copy is a member.
        wt = os.path.join(self.fx.root, "wt2")
        self.g("worktree", "add", "-q", "-b", "v3", wt, "main")
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-030','main uncommitted','m30','Issues')")
        con.commit()
        con.close()
        self.assertEqual(self.fx.tool("next", cwd=wt).stdout.strip(), "CON-031")

    def test_rv4_annotated_tag_on_tree_text_is_read(self):
        # RV4: an annotated tag that names a tree in no commit: the tree's text is read.
        blob = self.g("hash-object", "-w", "--stdin", input="only in a tagged tree: CON-095\n")
        tree = self.g("mktree", input=f"100644 blob {blob}\tnote.txt\n")
        self.g("tag", "-a", "treetag", tree, "-m", "a tag on a tree")
        self.assertEqual(self.fx.tool("check", "CON-095").returncode, 1)

    # (a) membership: a sibling is read only when git, run inside it, reports THIS repository's
    # common directory and that path as its top level. Negative controls below; the positive
    # controls are test_sibling_worktree_uncommitted_db_counts and test_rv3_*.

    def test_member_stale_prunable_path_is_not_read(self):
        # round-1 E8 / round-2 S2: a worktree removed without `git worktree prune` is never opened.
        # Path gone: CANNOT TELL since review round 5 R5-1 (BLIND until prune), after which next 0. An unrelated directory (other schema) recreated
        # at that path, no .git link: review round 4 N4, operator-pending conservative default
        # (revision 5) -- CANNOT TELL (a `git worktree repair` could revive it), BLIND, never read.
        wt = os.path.join(self.fx.root, "wt2")
        self.g("worktree", "add", "-q", "-b", "v2", wt, "main")
        _rmtree(wt)
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("git worktree prune", p.stderr)
        os.makedirs(os.path.join(wt, "docs"))
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.execute("create table items (id integer, name text)")
        con.commit()
        con.close()
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"))  # precondition
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("no .git link", p.stderr)
        self.assertNotIn("database copy", p.stderr)   # the foreign copy (no atm_id column) was never opened

    def test_member_requires_same_common_dir(self):
        # A registered, non-prunable path that now holds a DIFFERENT repository: not a member.
        wt = os.path.join(self.fx.root, "wt2")
        self.g("worktree", "add", "-q", "-b", "v2", wt, "main")
        os.unlink(os.path.join(wt, ".git"))
        run(["git", "init", "-q"], wt, self.fx.env)
        write_db(os.path.join(wt, "docs", "workable_items.db"), [("CON-500", "foreign", "f")])
        lst = self.g("worktree", "list", "--porcelain")
        self.assertNotIn("prunable", lst)  # the precondition: only the common-dir check rejects it
        p = self.fx.tool("next")
        # review s1 S1-1b: another repository at a registered path is DOUBT, not proof (fail closed)
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertNotIn("CON-500", p.stdout)

    def test_member_bare_entry_is_not_read(self):
        # The bare repository of a linked worktree shares the common dir but has no top level.
        bare = os.path.join(self.fx.root, "b.git")
        run(["git", "clone", "-q", "--bare", self.fx.repo, bare], self.fx.root, self.fx.env)
        lw = os.path.join(self.fx.root, "lw")
        run(["git", "-C", bare, "worktree", "add", "-q", lw, "main"], self.fx.root, self.fx.env)
        os.makedirs(os.path.join(bare, "docs"))
        write_db(os.path.join(bare, "docs", "workable_items.db"), [("CON-500", "foreign", "f")])
        p = self.fx.tool("next", cwd=lw)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_member_requires_toplevel_equal_to_path(self):
        # A registered, non-prunable entry of THIS repository whose per-worktree core.worktree
        # points elsewhere: same common dir, but its top level is not the listed path, so the
        # listed path is not read and the tool is BLIND (s1 S1-1c; killer of R3-member-no-toplevel).
        wt = self.add_sibling("wt2", "v2", rows=(("CON-500", "foreign", "f"),))
        elsewhere = os.path.join(self.fx.root, "elsewhere")
        os.makedirs(elsewhere)
        self.g("config", "extensions.worktreeConfig", "true")
        self.g("config", "--worktree", "core.worktree", elsewhere, cwd=wt)
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"))  # precondition
        top = self.g("rev-parse", "--show-toplevel", cwd=wt)
        self.assertEqual(os.path.realpath(top), os.path.realpath(elsewhere))  # precondition
        p = self.fx.tool("next")
        # review s1 S1-1c: core.worktree names ANOTHER directory as the registration's working copy: BLIND
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("core.worktree", p.stderr)

    # (b) the int64 id-value domain (the engine's nextID refuses ids above 2^63-1)

    def test_domain_db_row_over_int64_is_blind(self):
        x = os.path.join(self.fx.root, "big.db")
        write_db(x, [("CON-9223372036854775808", "huge", "h")])
        p = self.fx.tool("next", "--db", x)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("big.db", p.stderr)

    def test_domain_db_row_at_int64_leaves_no_room(self):
        x = os.path.join(self.fx.root, "max.db")
        write_db(x, [("CON-9223372036854775807", "max", "h")])
        for cmd in ("next", "reserve"):
            p = self.fx.tool(cmd, "--db", x)
            self.assertEqual(p.returncode, 2, cmd + p.stdout + p.stderr)
            self.assertNotIn("9223372036854775808", p.stdout)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")
        # positive control: one below the bound still yields the bound itself
        y = os.path.join(self.fx.root, "below.db")
        write_db(y, [("CON-9223372036854775806", "below", "h")])
        p = self.fx.tool("next", "--db", y)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-9223372036854775807"), p.stderr)

    def test_domain_reservation_ref_over_int64_is_blind(self):
        sha = self.g("hash-object", "-w", "--stdin", input="r")
        self.g("update-ref", "refs/workable-items/reserved/CON-99999999999999999999", sha)
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("refs/workable-items/reserved/CON-99999999999999999999", p.stderr)

    def test_domain_given_id_over_int64_is_usage(self):
        for args in (("check", "CON-9223372036854775808"), ("reserve", "--id", "CON-9223372036854775808")):
            self.assertEqual(self.fx.tool(*args).returncode, 64, args)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")
        # control: the bound itself is a valid id
        self.assertEqual(self.fx.tool("check", "CON-9223372036854775807").returncode, 0)

    def test_domain_mention_over_int64_is_counted_not_used(self):
        # the fixture holds CON-99999999999999999999 in tracked text: dropped and counted.
        p = self.fx.tool("next", "--json")
        self.assertEqual(p.returncode, 0, p.stderr)
        j = json.loads(p.stdout)
        self.assertEqual(j["next"], "CON-008")
        self.assertGreaterEqual(j["sources"].get("mentions_out_of_range", 0), 1)

    # (c) S3: database paths with URI metacharacters

    def test_uri_metacharacters_in_paths(self):
        for name, br in (("wt#2", "h"), ("wt?x", "q"), ("wt%41", "p")):
            with self.subTest(name=name):
                wt = self.add_sibling(name, "v-" + br)
                before = set(os.listdir(self.fx.root))
                p = self.fx.tool("next")
                self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-031"), p.stderr)
                self.assertEqual(set(os.listdir(self.fx.root)) - before, set())
                self.g("worktree", "remove", "--force", wt)
        td = os.path.join(self.fx.root, "t#m?p")
        os.makedirs(td)
        p = run([sys.executable, TOOL, "next"], self.fx.repo, dict(self.fx.env, TMPDIR=td))
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    # S5: audit identity

    def test_audit_batch_created_at_is_not_identity(self):
        # a created_at shared by several rows of ONE copy is a batch stamp, not an identity
        X, Y = (os.path.join(self.fx.root, n + ".db") for n in "XY")
        write_db(X, [("CON-001", "alpha", "T"), ("CON-002", "other", "T")])
        write_db(Y, [("CON-001", "beta", "T"), ("CON-002", "other", "T")])
        p = self.fx.tool("audit", "--db-path", "nope.db", "--db", X, "--db", Y)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn("COLLISION CON-001", p.stdout)
        self.assertNotIn("COLLISION CON-002", p.stdout)

    def test_audit_created_at_only_merge_is_advisory(self):
        # titles differ, one unique created_at: one item (RM4), but the merge is reported
        X, Y = (os.path.join(self.fx.root, n + ".db") for n in "XY")
        write_db(X, [("CON-001", "alpha", "T1")])
        write_db(Y, [("CON-001", "beta", "T1")])
        p = self.fx.tool("audit", "--db-path", "nope.db", "--db", X, "--db", Y)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("ADVISORY CON-001", p.stdout)
        j = json.loads(self.fx.tool("audit", "--db-path", "nope.db", "--db", X, "--db", Y, "--json").stdout)
        self.assertEqual([a["id"] for a in j["advisories"]], ["CON-001"])

    # S6: the reserve retry budget counts only lost races

    def _module(self):
        spec = importlib.util.spec_from_file_location("idalloc_under_test", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        return mod

    def _with_env(self, fn):
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            return fn()
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_reserve_skips_do_not_consume_race_budget(self):
        mod = self._module()
        self.g("commit", "-q", "--allow-empty", "-m", "mentions " + " ".join(f"CON-{n}" for n in range(9, 70)))
        scan = self._with_env(lambda: mod.scan_repo(self.fx.repo, "CON", "docs/workable_items.db", []))
        self.assertEqual(scan.next_free(), 8)
        sha = self.g("hash-object", "-w", "--stdin", input="w")
        self.g("update-ref", "refs/workable-items/reserved/CON-008", sha)  # lost race on 8
        n, info = self._with_env(lambda: mod.reserve(self.fx.repo, scan, "rb", None))
        self.assertEqual(n, 70, info)

    def test_reserve_lost_races_is_contention_not_refusal(self):
        mod = self._module()
        mod.MAX_RACE_RETRIES = 3
        scan = self._with_env(lambda: mod.scan_repo(self.fx.repo, "CON", "docs/workable_items.db", []))
        sha = self.g("hash-object", "-w", "--stdin", input="w")
        for n in (8, 9, 10):
            self.g("update-ref", f"refs/workable-items/reserved/CON-{n:03d}", sha)
        with self.assertRaises(mod.Blind) as cm:
            self._with_env(lambda: mod.reserve(self.fx.repo, scan, "c", None))
        self.assertIn("lost 3 reservation races", str(cm.exception))

    def test_reserve_never_reserves_above_int64(self):
        # output bound inside reserve: losing the race on 2^63-1 must not create 2^63
        mod = self._module()
        top = 2**63 - 1
        stale = mod.Scan(prefix="CON")
        stale.db_ids = {top - 1: [("x", f"CON-{top - 1}", "t", None)]}
        sha = self.g("hash-object", "-w", "--stdin", input="w")
        self.g("update-ref", f"refs/workable-items/reserved/CON-{top}", sha)
        with self.assertRaises(mod.Blind):
            self._with_env(lambda: mod.reserve(self.fx.repo, stale, "edge", None))
        refs = self.g("for-each-ref", "--format=%(refname)", "refs/workable-items/")
        self.assertEqual(refs, f"refs/workable-items/reserved/CON-{top}")

    # S7: tag messages, ref names, stash entries

    def test_annotated_tag_message_is_read(self):
        self.g("tag", "-a", "t1", "HEAD", "-m", "t1 message CON-093")
        self.g("tag", "-a", "t2", "t1", "-m", "tag of a tag")
        self.g("tag", "-d", "t1")  # the inner tag is now reachable only through t2
        self.assertEqual(self.fx.tool("check", "CON-093").returncode, 1)

    def test_ref_name_is_read(self):
        self.g("branch", "feat/CON-0611-name-only")
        self.assertEqual(self.fx.tool("check", "CON-611").returncode, 1)
        self.assertEqual(self.fx.tool("check", "CON-612").returncode, 0)  # control

    def test_older_stash_entries_are_read(self):
        p = os.path.join(self.fx.repo, "note.txt")
        with open(p, "w") as fh:
            fh.write("CON-0612 stash one\n")
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-080','stash only','s80','Issues')")
        con.commit()
        con.close()
        self.g("add", "note.txt")
        self.g("stash")
        with open(p, "w") as fh:
            fh.write("CON-0613 stash two\n")
        self.g("add", "note.txt")
        self.g("stash")
        self.assertEqual(self.fx.tool("check", "CON-0613").returncode, 1)  # control: stash@{0}
        self.assertEqual(self.fx.tool("check", "CON-0612").returncode, 1)  # stash@{1} text
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-081")   # stash@{1} database

    def test_extra_db_file_counts(self):
        extra = os.path.join(self.fx.root, "uncommitted.db")
        write_db(extra, [("CON-040", "uncommitted vehicle item", "tx")])
        p = self.fx.tool("next", "--db", extra)
        self.assertEqual(p.stdout.strip(), "CON-041")
        self.assertEqual(self.fx.tool("next", "--db", extra + ".missing").returncode, 2)


def run_b(cmd, cwd, env, input=None):
    """run() in bytes mode, for paths and output that are not UTF-8."""
    return subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          input=input, timeout=RUN_TIMEOUT)


class Round4Test(unittest.TestCase):
    """Review round 3 (rv-idalloc-r3) -> structural round 4. One test per enumerated class member
    (docs/findings/id_allocator_convergence_round4.md): F1 worktree membership is three-valued
    (member / not a member / cannot tell, and cannot tell is BLIND), F1b worktree HEADs are tips,
    F2 digit runs are bounded before int(), F3 git output is NUL- or length-framed, F4 the three
    reviewer survivors RX1-RX3, and the presence of a database file is decided strictly."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    add_sibling = IdAllocatorTest.add_sibling
    _module = IdAllocatorTest._module
    _with_env = IdAllocatorTest._with_env

    def wt_admin(self, name):
        return os.path.join(self.fx.repo, ".git", "worktrees", name)

    def unknown_setup(self):
        """A locked sibling whose path is absent (a removable drive not mounted): cannot tell."""
        wt = self.add_sibling("wt2", "v2")
        self.g("worktree", "lock", "--reason", "on a removable drive", wt)
        os.rename(wt, wt + ".unmounted")
        return wt

    # ---- F1: membership, three outcomes

    def test_r4_locked_absent_worktree_is_blind(self):
        self.unknown_setup()
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("wt2", p.stderr)
        self.assertEqual(p.stdout, "")

    def test_r4_cannot_tell_semantics_per_command(self):
        wt = self.unknown_setup()
        self.assertEqual(self.fx.tool("check", "CON-005").returncode, 1)   # found: a positive
        p = self.fx.tool("check", "CON-900", "--json")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)            # not found: UNKNOWN
        j = json.loads(p.stdout)
        self.assertTrue(j["partial"])
        self.assertEqual([os.path.realpath(u["path"]) for u in j["worktrees_unknown"]],
                         [os.path.realpath(wt)])
        self.assertEqual(self.fx.tool("audit").returncode, 1)             # a collision is found
        self.g("branch", "-D", "vehicle/a")
        self.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")   # reflogs name it too (review s3)
        self.assertEqual(self.fx.tool("audit").returncode, 2)             # none found: UNKNOWN
        p = self.fx.tool("reserve")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")

    def test_r4_git_refusing_inside_worktree_is_blind(self):
        wt = self.add_sibling("wt2", "v2")
        link = os.path.join(wt, ".git")
        os.chmod(link, 0)
        try:
            self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"))  # precondition
            p = self.fx.tool("next")
        finally:
            os.chmod(link, 0o644)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("wt2", p.stderr)

    def test_r4_dubious_ownership_worktree_is_blind(self):
        self.add_sibling("wt2", "v2")
        with open(self.fx.env["GIT_CONFIG_GLOBAL"], "a") as fh:
            fh.write(f"[safe]\n\tdirectory = {os.path.realpath(self.fx.repo)}\n")
        env = dict(self.fx.env, GIT_TEST_ASSUME_DIFFERENT_OWNER="1")
        self.assertEqual(run(["git", "rev-parse", "HEAD"], self.fx.repo, env).returncode, 0)  # control
        p = run([sys.executable, TOOL, "next"], self.fx.repo, env, check=False)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("wt2", p.stderr)

    def test_r4_newline_in_worktree_path_is_read(self):
        self.add_sibling("wt\nnl", "vn", rows=(("CON-501", "newline path", "n"),))
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-502"), p.stderr)

    def test_r4_non_utf8_worktree_path_is_read(self):
        wt = os.path.join(self.fx.root, os.fsdecode(b"wt\xff"))
        self.g("worktree", "add", "-q", "-b", "vu", wt, "main")
        con = sqlite3.connect(os.fsencode(os.path.join(wt, "docs", "workable_items.db")))
        con.execute("INSERT INTO items VALUES ('CON-505','non-utf8 path','u','Issues')")
        con.commit()
        con.close()
        p = run_b([sys.executable, TOOL, "next"], self.fx.repo, self.fx.env)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, b"CON-506"), p.stderr)
        # the label of that copy holds the non-UTF-8 path: printed escaped, never a crash. Python
        # escapes stdout by itself under C/POSIX/C.UTF-8 locales; a UTF-8 locale such as
        # en_US.UTF-8 makes stdout strict, which PYTHONIOENCODING reproduces here.
        strict = dict(self.fx.env, PYTHONIOENCODING="utf-8:strict")
        p = run_b([sys.executable, TOOL, "check", "CON-505"], self.fx.repo, strict)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(b"CON-505: USED (database:worktree:", p.stdout)

    def test_r4_prunable_unreadable_path_is_blind(self):
        # git marks a worktree whose directory it cannot enter as prunable; the directory exists
        wt = self.add_sibling("wt2", "v2")
        os.chmod(wt, 0)
        try:
            self.assertIn("prunable", self.g("worktree", "list", "--porcelain"))  # precondition
            p = self.fx.tool("next")
        finally:
            os.chmod(wt, 0o755)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("wt2", p.stderr)

    def test_r4_unsearchable_parent_is_blind(self):
        # the worktree's PARENT cannot be searched, so the path itself cannot be examined (EACCES):
        # git lists it as prunable, or (locked) as locked and not prunable; both are cannot tell
        for locked in (False, True):
            with self.subTest(locked=locked):
                par = os.path.join(self.fx.root, f"par{int(locked)}")
                os.makedirs(par)
                wt = os.path.join(par, "wt")
                self.g("worktree", "add", "-q", "-b", f"vp{int(locked)}", wt, "main")
                if locked:
                    self.g("worktree", "lock", wt)
                os.chmod(par, 0)
                try:
                    lst = self.g("worktree", "list", "--porcelain")
                    p = self.fx.tool("next")
                finally:
                    os.chmod(par, 0o755)
                rec = lst.split(wt, 1)[1].split("\n\n", 1)[0]
                if locked:   # preconditions: which branch of classify() is reached
                    self.assertIn("locked", rec)
                    self.assertNotIn("prunable", rec)
                else:
                    self.assertIn("prunable", rec)
                self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                self.assertIn(f"par{int(locked)}", p.stderr)
                self.assertIn("cannot be examined", p.stderr)
                if locked:
                    self.g("worktree", "unlock", wt)
                self.g("worktree", "remove", "--force", wt)

    def test_r4_unlisted_registration_is_blind(self):
        # `git worktree list` omits a registration whose gitdir file it cannot read
        for how in ("unreadable", "removed"):
            with self.subTest(how=how):
                name = "wt-" + how
                wt = self.add_sibling(name, "v-" + how)
                gitdir = os.path.join(self.wt_admin(name), "gitdir")
                if how == "unreadable":
                    os.chmod(gitdir, 0)
                else:
                    os.unlink(gitdir)
                try:
                    self.assertNotIn(name, self.g("worktree", "list", "--porcelain"))  # precondition
                    p = self.fx.tool("next")
                finally:
                    if how == "unreadable":
                        os.chmod(gitdir, 0o644)
                    else:
                        with open(gitdir, "w") as fh:
                            fh.write(os.path.join(wt, ".git") + "\n")
                self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                self.assertIn(name, p.stderr)

    def test_r4_relative_gitdir_registration_is_read(self):
        # positive control for matching registrations to listed entries
        wt = os.path.join(self.fx.root, "wrel")
        self.g("-c", "worktree.useRelativePaths=true", "worktree", "add", "-q", "-b", "vr", wt, "main")
        with open(os.path.join(self.wt_admin("wrel"), "gitdir")) as fh:
            self.assertFalse(os.path.isabs(fh.read().strip()))  # precondition: a relative gitdir
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-030','relative','r','Issues')")
        con.commit()
        con.close()
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-031"), p.stderr)

    # ---- F1b: worktree HEADs are tips (detached HEADs are on no ref)

    def test_r4_current_detached_head_db_counts(self):
        self.g("checkout", "-q", "--detach")
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-520','detached only','d','Issues')")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "detached head database")
        # index and working copy back to main's database (s1: the index is a source): only HEAD holds CON-520
        self.g("checkout", "main", "--", "docs/workable_items.db")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-521"), p.stderr)

    def test_r4_prunable_worktree_head_db_counts(self):
        wt = self.add_sibling("wt2", "v2", rows=())
        self.g("checkout", "-q", "--detach", cwd=wt)
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-522','prunable head','p','Issues')")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "sibling detached database", cwd=wt)
        # index and working copy back to main's database: only the member's HEAD commit holds the row
        # (s1: no registered path is a proven non-member any more; an absent one is BLIND)
        self.g("checkout", "main", "--", "docs/workable_items.db", cwd=wt)
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"))  # precondition
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-523"), p.stderr)

    # ---- strict presence of a working-copy database file

    def test_r4_unreadable_db_directory_is_blind(self):
        docs = os.path.dirname(self.fx.db)
        os.chmod(docs, 0)
        try:
            p = self.fx.tool("next")
        finally:
            os.chmod(docs, 0o755)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        # each reader refuses on its own: the listing cross-check of db_present must not be the only one
        mod = self._module()
        os.chmod(docs, 0)
        try:
            with self.assertRaisesRegex(mod.Blind, "cannot be examined"):
                mod._stat_present(self.fx.db, "db")
        finally:
            os.chmod(docs, 0o755)

    def test_r4_dangling_symlink_db_is_blind(self):
        wt = self.add_sibling("wt2", "v2")
        for path in (self.fx.db, os.path.join(wt, "docs", "workable_items.db")):
            with self.subTest(path=path):
                saved = path + ".saved"
                os.rename(path, saved)
                os.symlink(os.path.join(self.fx.root, "nowhere.db"), path)
                try:
                    p = self.fx.tool("next")
                finally:
                    os.unlink(path)
                    os.rename(saved, path)
                self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                self.assertIn("symbolic link to a file that does not exist", p.stderr)

    def test_r4_db_path_directory_is_blind(self):
        saved = self.fx.db + ".saved"
        os.rename(self.fx.db, saved)
        os.makedirs(self.fx.db)
        try:
            p = self.fx.tool("next")
        finally:
            os.rmdir(self.fx.db)
            os.rename(saved, self.fx.db)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("not a regular file", p.stderr)

    # ---- F2: digit runs are bounded before int()

    def test_r4_long_digit_runs_are_counted_not_usage(self):
        d = "1" * 5000
        self.g("commit", "-q", "--allow-empty", "-m", "huge CON-" + d)
        self.g("tag", "-a", "hugetag", "HEAD", "-m", "tag text CON-" + d)
        blob = self.g("hash-object", "-w", "--stdin", input="text CON-" + d + "\n")
        self.g("tag", "hugeblob", blob)
        p = self.fx.tool("next", "--json")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        j = json.loads(p.stdout)
        self.assertEqual(j["next"], "CON-008")
        self.assertGreaterEqual(j["sources"]["mentions_out_of_range"], 4)  # fixture + 3

    def test_r4_long_digit_db_row_is_blind_not_usage(self):
        x = os.path.join(self.fx.root, "long.db")
        write_db(x, [("CON-" + "1" * 5000, "long", "l")])
        p = self.fx.tool("next", "--db", x)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("long.db", p.stderr)

    def test_r4_zero_padded_run_is_one_number_everywhere(self):
        z9 = "CON-" + "0" * 4400 + "9"
        self.g("commit", "-q", "--allow-empty", "-m", "padded " + z9)
        p = self.fx.tool("check", "CON-009")
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)         # message: 9
        self.assertEqual(self.fx.tool("check", z9).returncode, 1)      # given id: 9
        self.assertEqual(self.fx.tool("reserve", "--id", z9).returncode, 1)
        p = self.fx.tool("check", "CON-" + "0" * 4400 + "8")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008: free"), p.stderr)
        x = os.path.join(self.fx.root, "padded.db")
        write_db(x, [("CON-" + "0" * 4400 + "12", "padded", "p")])
        p = self.fx.tool("next", "--db", x)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-013"), p.stderr)  # database: 12

    def test_r4_long_given_id_is_usage(self):
        for args in (("check", "CON-" + "1" * 5000), ("reserve", "--id", "CON-" + "1" * 5000)):
            self.assertEqual(self.fx.tool(*args).returncode, 64, args[0])
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")

    def test_r4_digit_parser_bounds(self):
        mod = self._module()
        self.assertEqual(mod.parse_digits("0" * 4400 + "9"), 9)
        self.assertEqual(mod.parse_digits(b"9223372036854775807"), 2**63 - 1)
        self.assertIsNone(mod.parse_digits("9223372036854775808"))
        self.assertIsNone(mod.parse_digits("1" * 5000))
        self.assertIsNone(mod.parse_digits("0" * 5000 + "9223372036854775808"))
        self.assertEqual(mod.parse_digits("0"), 0)

    # ---- F3: framing and decoding of git output

    def test_r4_non_utf8_ref_name_is_read(self):
        head = self.g("rev-parse", "HEAD")
        self.g("update-ref", os.fsdecode(b"refs/heads/CON-0623-\xff"), head)
        p = run_b([sys.executable, TOOL, "check", "CON-623"], self.fx.repo, self.fx.env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(b"CON-623: USED (ref:refs/heads/CON-0623-\\xff)", p.stdout)  # not a crash
        self.assertEqual(self.fx.tool("next").stdout.strip(), "CON-008")

    def test_r4_soh_in_commit_message_is_read(self):
        self.g("commit", "-q", "--allow-empty", "-m", "subject\n\nbody \x01 then CON-0624")
        self.assertEqual(self.fx.tool("check", "CON-624").returncode, 1)
        self.assertEqual(self.fx.tool("check", "CON-625").returncode, 0)   # control

    def test_r4_nul_in_commit_message_is_read(self):
        tree = self.g("rev-parse", "HEAD^{tree}")
        head = self.g("rev-parse", "HEAD")
        body = (f"tree {tree}\nparent {head}\nauthor t <t@example.invalid> 0 +0000\n"
                f"committer t <t@example.invalid> 0 +0000\n\nsubject\n\nbefore\0 after CON-0626\n")
        sha = self.g("hash-object", "-t", "commit", "--literally", "-w", "--stdin", input=body)
        self.g("update-ref", "refs/heads/nul", sha)
        self.assertEqual(self.fx.tool("check", "CON-626").returncode, 1)

    # ---- F4: the reviewer survivors of round 3

    def test_r4_stash_untracked_commit_is_read(self):
        # RX1: `git stash -u` keeps untracked files only in the stash entry's THIRD parent
        with open(os.path.join(self.fx.repo, "untracked.txt"), "w") as fh:
            fh.write("only untracked CON-0627\n")
        self.g("stash", "-u")
        self.assertFalse(os.path.exists(os.path.join(self.fx.repo, "untracked.txt")))
        self.assertEqual(self.fx.tool("check", "CON-627").returncode, 1)

    def test_r4_older_stash_message_is_read(self):
        # RX2: an older stash entry is reachable only through the stash reflog
        fx = os.path.join(self.fx.repo, "tests", "fixture.txt")
        for msg in ("CON-0628 older stash", "plain newer stash"):
            with open(fx, "a") as fh:
                fh.write("x\n")
            self.g("stash", "push", "-m", msg)
        self.assertEqual(self.fx.tool("check", "CON-628").returncode, 1)
        self.assertEqual(self.fx.tool("check", "CON-629").returncode, 0)   # control

    def test_r4_db_without_atm_id_column_is_blind(self):
        # RX3: a copy whose items table has no atm_id column must not count as an empty copy
        for ddl in ("CREATE TABLE items (id TEXT, title TEXT)", "CREATE TABLE other (x TEXT)"):
            with self.subTest(ddl=ddl):
                x = os.path.join(self.fx.root, "noid.db")
                if os.path.exists(x):
                    os.unlink(x)
                con = sqlite3.connect(x)
                con.execute(ddl)
                con.commit()
                con.close()
                p = self.fx.tool("next", "--db", x)
                self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                self.assertIn("noid.db", p.stderr)

    def test_r4_blob_atm_id_is_counted(self):
        x = os.path.join(self.fx.root, "blob.db")
        write_db(x, [])
        con = sqlite3.connect(x)
        con.execute("INSERT INTO items VALUES (?,?,?,'Issues')", (b"CON-0630", "blob id", "b"))
        con.commit()
        con.close()
        p = self.fx.tool("next", "--db", x)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-631"), p.stderr)

    # ---- sources: a database in a tree named only by a tag; malformed reservation names

    def test_r4_tag_on_tree_db_copy_counts(self):
        x = os.path.join(self.fx.root, "tree.db")
        write_db(x, [("CON-530", "only in a tagged tree", "t")])
        blob = self.g("hash-object", "-w", x)
        docs = self.g("mktree", input=f"100644 blob {blob}\tworkable_items.db\n")
        root = self.g("mktree", input=f"040000 tree {docs}\tdocs\n")
        self.g("tag", "-a", "dbtree", root, "-m", "a database in a tree")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-531"), p.stderr)

    def test_r4_db_symlink_in_tree_is_blind(self):
        self.g("checkout", "-q", "-b", "sym")
        os.unlink(self.fx.db)
        os.symlink("elsewhere.db", self.fx.db)
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "database path is a symlink")
        self.g("checkout", "-q", "main")
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("is a symbolic link", p.stderr)

    def test_r4_malformed_reservation_ref_is_text(self):
        sha = self.g("hash-object", "-w", "--stdin", input="r")
        self.g("update-ref", "refs/workable-items/reserved/CON-0540.bak", sha)
        self.assertEqual(self.fx.tool("check", "CON-540").returncode, 1)
        self.assertEqual(self.fx.tool("check", "CON-541").returncode, 0)   # control

    def test_r4_db_path_must_be_relative_inside(self):
        for bad in ("../x.db", os.path.join(self.fx.root, "abs.db"), "", "docs/../../x.db"):
            with self.subTest(db_path=bad):
                self.assertEqual(self.fx.tool("next", "--db-path", bad).returncode, 64)
        self.assertEqual(self.fx.tool("next", "--db-path", "docs/workable_items.db").returncode, 0)

    # ---- partial clones: no lazy fetch, BLIND

    def test_r4_partial_clone_is_blind_without_fetch(self):
        self.g("config", "uploadpack.allowFilter", "true")
        dbblob = self.g("rev-parse", "vehicle/a:docs/workable_items.db")
        cl = os.path.join(self.fx.root, "clone")
        run(["git", "clone", "-q", "--filter=blob:none", "file://" + self.fx.repo, cl],
            self.fx.root, self.fx.env)
        nolazy = dict(self.fx.env, GIT_NO_LAZY_FETCH="1")
        missing = run(["git", "cat-file", "-e", dbblob], cl, nolazy, check=False).returncode
        self.assertNotEqual(missing, 0)  # precondition: the blob is not in the clone
        p = run([sys.executable, TOOL, "next"], cl, self.fx.env, check=False)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        after = run(["git", "cat-file", "-e", dbblob], cl, nolazy, check=False).returncode
        self.assertNotEqual(after, 0, "the tool fetched a missing object")


class Round5Test(unittest.TestCase):
    """Review round 4 (rv-idalloc-r4) -> round 5 (the last of R_max 5). One test per finding and
    per enumerated member of the class 'content a source skips' (docs/findings/
    id_allocator_convergence_round5.md): N1 every blob is read whatever its bytes (binary,
    UTF-16/32, compressed containers, markup-split runs, PDF Flate streams), and a container that
    cannot be expanded is CANNOT READ (partial, never 'free'); N2 the reviewer survivors RY5,
    RY15 (ported), RY17, RY18, RY23, RY26 and the admitted-untested branches; N3 an empty --id;
    N4 a registered path with no .git link is CANNOT TELL; N7 an argument a command does not take
    is a usage error."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    add_sibling = IdAllocatorTest.add_sibling
    _module = IdAllocatorTest._module
    _with_env = IdAllocatorTest._with_env

    def track(self, rel, data: bytes, msg="tracked"):
        path = os.path.join(self.fx.repo, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as fh:
            fh.write(data)
        self.g("add", "-A")
        self.g("commit", "-q", "-m", msg)

    def assert_used(self, n, where=None):
        p = self.fx.tool("check", f"CON-{n}")
        self.assertEqual(p.returncode, 1, f"CON-{n}: " + p.stdout + p.stderr)
        if where:
            self.assertIn(where, p.stdout)

    def assert_free(self, n):
        p = self.fx.tool("check", f"CON-{n}")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, f"CON-{n}: free"), p.stderr)

    # ---- N1: content a source skipped

    def test_r5_tracked_sqlite_copy_at_other_path_is_read(self):
        # N1 live shape: a tracked SQLite file at a path other than --db-path (docs/custody.db)
        x = os.path.join(self.fx.repo, "docs", "backup.db")
        write_db(x, [("CON-900", "only in a backup copy", "b")])
        with open(x, "rb") as fh:
            self.assertIn(b"\0", fh.read(8000))  # precondition: binary by git's rule
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "a backup copy")
        self.assert_used(900, "tree:docs/backup.db")
        self.assert_free(908)   # negative control

    def test_r5_binary_window_mention_is_read(self):
        # RY15 witness: a mention, then a NUL at byte 112 (binary by git's 8000-byte rule)
        self.track("f.bin", b"see CON-444\n" + b"x" * 100 + b"\0" + b"y" * 10)
        self.assert_used(444)
        # a mention AFTER the NUL as well
        self.track("g.bin", b"\0" * 9000 + b" CON-445 ")
        self.assert_used(445)

    def test_r5_wide_encodings_are_read(self):
        for n, enc in ((901, "utf-16"), (902, "utf-16-be"), (903, "utf-16-le"), (909, "utf-32"),
                       (910, "utf-32-be")):
            with self.subTest(enc=enc):
                self.track(f"w{n}.txt", f"wide text CON-{n} here\n".encode(enc))
                self.assert_used(n)
        self.assert_free(904)   # negative control

    def test_r5_wide_mention_at_end_of_blob_is_read(self):
        # found by the round-5 class enumeration: big-endian text whose LAST character is the
        # last digit; read one byte on, the final code unit is incomplete and must be padded
        for n, enc in ((922, "utf-16-be"), (923, "utf-32-be"), (924, "utf-16-le"), (925, "utf-32-le")):
            with self.subTest(enc=enc):
                self.track(f"e{n}.txt", f"x CON-{n}".encode(enc))
                self.assert_used(n)

    def test_r5_compressed_containers_are_read(self):
        import bz2
        import gzip
        import io
        import lzma
        import zipfile
        pad = b"filler text " * 64   # so every compressor really compresses (xz stores short text raw)
        for rel, data, needle in (("c.gz", gzip.compress(pad + b"gz text CON-911\n"), b"CON-911"),
                                  ("c.bz2", bz2.compress(pad + b"bz2 text CON-912\n"), b"CON-912"),
                                  ("c.xz", lzma.compress(pad + b"xz text CON-913\n"), b"CON-913")):
            self.assertNotIn(needle, data)   # precondition: the raw bytes do not hold the id
            self.track(rel, data)
        z = io.BytesIO()
        with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED) as zf:
            # a .docx shape: XML in a zip, the id split across two text runs
            zf.writestr("word/document.xml",
                        "<w:p><w:r><w:t>see CON-9</w:t></w:r><w:r><w:t>14</w:t></w:r></w:p>")
        self.track("c.docx", z.getvalue())
        inner = io.BytesIO()
        with zipfile.ZipFile(inner, "w", zipfile.ZIP_DEFLATED) as zf:
            zf.writestr("n.txt", "nested CON-915\n")
        self.track("c.zip.gz", gzip.compress(inner.getvalue()))   # a zip inside a gzip
        for n in (911, 912, 913, 914, 915):
            with self.subTest(n=n):
                self.assert_used(n)
        self.assert_free(916)   # negative control
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_r5_zstd_container_is_read(self):
        try:
            from compression import zstd
        except ImportError:
            self.skipTest("this Python has no compression.zstd (a zstd blob is CANNOT READ there)")
        # the pad repeats both halves of the id, so the compressor writes the id as back-references
        # and the raw bytes do not hold it (checked below)
        data = zstd.compress(b"filler text CON-9x 17y " * 64 + b"zstd text CON-917\n")
        self.assertNotIn(b"CON-917", data)   # precondition: the raw bytes do not hold the id
        self.track("c.zst", data)
        self.assert_used(917)
        self.assert_free(918)   # negative control

    def test_r5_pdf_flate_stream_is_read(self):
        import zlib
        body = zlib.compress(b"BT /F1 12 Tf (CON-917) Tj ET")
        pdf = (b"%PDF-1.4\n1 0 obj\n<< /Length " + str(len(body)).encode() +
               b" /Filter /FlateDecode >>\nstream\n" + body + b"\nendstream\nendobj\n%%EOF\n")
        self.track("d.pdf", pdf)
        self.assert_used(917)

    def test_r5_markup_split_mention_is_read(self):
        self.track("p.html", b"<p>item CON-9<span>18</span> and <b>CON-919</b></p>\n")
        self.assert_used(918)
        self.assert_used(919)

    def test_r5_unreadable_container_is_partial(self):
        # a gzip header with a body that cannot be expanded: its content is CANNOT READ
        self.track("bad.gz", b"\x1f\x8b\x08\x00\x00\x00\x00\x00\x00\x03 CON-951 not a deflate stream")
        self.assert_used(951)                                   # the raw bytes are still read
        p = self.fx.tool("check", "CON-950")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)  # not found: UNKNOWN, never free
        self.assertIn("UNKNOWN", p.stdout)
        self.assertIn("bad.gz", p.stderr)
        p = self.fx.tool("next", "--json")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertEqual(self.fx.tool("reserve").returncode, 2)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")
        p = self.fx.tool("check", "CON-950", "--json")
        j = json.loads(p.stdout)
        self.assertTrue(j["partial"])
        self.assertEqual([u["path"] for u in j["contents_unreadable"]], ["tree:bad.gz"])
        self.assertEqual(self.fx.tool("audit").returncode, 1)   # a collision is still found
        self.g("branch", "-D", "vehicle/a")
        self.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")   # reflogs name it too (review s3)
        self.assertEqual(self.fx.tool("audit").returncode, 2)   # none found: UNKNOWN

    def test_r5_unsupported_archive_is_partial(self):
        self.track("a.7z", b"7z\xbc\xaf\x27\x1c\x00\x04 some 7z bytes")
        self.assertEqual(self.fx.tool("next").returncode, 2)

    def test_r5_expansion_budget(self):
        import gzip
        mod = self._module()
        mod.MAX_EXPANDED = 1000
        with self.assertRaises(mod.Unreadable):
            list(mod.texts(gzip.compress(b"a" * 5000)))
        mod.MAX_EXPANDED = 10000
        self.assertTrue(any(b"a" * 5000 in t for t in mod.texts(gzip.compress(b"a" * 5000))))

    def test_r5_expansion_depth(self):
        import gzip
        mod = self._module()
        data = b"deep CON-920"
        for _ in range(mod.MAX_DEPTH):
            data = gzip.compress(data)
        self.assertTrue(any(b"CON-920" in t for t in mod.texts(data)))
        with self.assertRaises(mod.Unreadable):           # one level more than the tool expands
            list(mod.texts(gzip.compress(data)))

    def test_r5_wide_commit_message_is_read(self):
        tree = self.g("rev-parse", "HEAD^{tree}")
        head = self.g("rev-parse", "HEAD")
        hdr = (f"tree {tree}\nparent {head}\nauthor t <t@example.invalid> 0 +0000\n"
               f"committer t <t@example.invalid> 0 +0000\n\n").encode()
        body = hdr + "wide CON-921 subject\n".encode("utf-16-le")
        p = subprocess.run(["git", "hash-object", "-t", "commit", "--literally", "-w", "--stdin"],
                           cwd=self.fx.repo, env=self.fx.env, input=body, stdout=subprocess.PIPE)
        self.g("update-ref", "refs/heads/wide", p.stdout.decode().strip())
        self.assert_used(921, "commit:")

    # ---- N2: reviewer survivors of round 4 (RY5, RY17, RY18, RY23, RY26) and their witnesses

    def test_r5_ry26_unreadable_registrations_is_blind(self):
        wt = self.add_sibling("wt2", "v2", rows=(("CON-612", "wt only", "x"),))
        adm = os.path.join(self.fx.repo, ".git", "worktrees")
        os.chmod(adm, 0)
        try:
            p = self.fx.tool("check", "CON-612")
            q = self.fx.tool("next")
        finally:
            os.chmod(adm, 0o755)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("cannot be listed", p.stderr)
        self.assertEqual((q.returncode, q.stdout), (2, ""), q.stderr)
        self.assertTrue(os.path.isdir(wt))

    def test_r5_ry2_twenty_digit_given_id_is_usage(self):
        # RY2 (length bound plus one): 10^19 has 20 digits, one more than 2^63-1
        mod = self._module()
        self.assertIsNone(mod.parse_digits("1" + "0" * 19))
        for args in (("check", "CON-1" + "0" * 19), ("reserve", "--id", "CON-1" + "0" * 19)):
            with self.subTest(args=args):
                p = self.fx.tool(*args)
                self.assertEqual((p.returncode, p.stdout), (64, ""), p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")

    def test_r5_ry23_id_zero_is_usage(self):
        for args in (("check", "CON-0"), ("check", "CON-000"), ("reserve", "--id", "CON-0")):
            with self.subTest(args=args):
                p = self.fx.tool(*args)
                self.assertEqual((p.returncode, p.stdout), (64, ""), p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")
        self.assertEqual(self.fx.tool("check", "CON-1").returncode, 1)   # the lower bound itself

    def test_r5_ry18_stash_index_commit_is_read(self):
        f = os.path.join(self.fx.repo, "s.txt")
        with open(f, "w") as fh:
            fh.write("plain\n")
        self.g("add", "s.txt")
        self.g("commit", "-q", "-m", "s")
        with open(f, "w") as fh:
            fh.write("staged CON-321\n")
        self.g("add", "s.txt")
        with open(f, "w") as fh:
            fh.write("working without it\n")
        self.g("stash", "-q")
        self.assert_used(321, "tree:s.txt")

    def test_r5_ry17_unborn_worktree_head_is_not_a_tip(self):
        orph = os.path.join(self.fx.root, "orph")
        self.g("worktree", "add", "-q", "--orphan", "-b", "orph", orph)
        self.assertIn("HEAD " + "0" * 40, self.g("worktree", "list", "--porcelain"))  # precondition
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_r5_ry5_reserve_takes_the_bound_itself(self):
        b = self.g("hash-object", "-w", "--stdin", input="r")
        self.g("update-ref", f"refs/workable-items/reserved/CON-{2**63 - 2}", b)
        p = self.fx.tool("reserve")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, f"CON-{2**63 - 1}"), p.stderr)
        p = self.fx.tool("reserve")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)   # nothing left

    # ---- N2: admitted-untested branches

    def test_r5_no_top_level_is_blind(self):
        wt = self.add_sibling("wt2", "v2", rows=(("CON-640", "bare-config worktree", "b"),))
        self.g("config", "extensions.worktreeConfig", "true")
        self.g("config", "--worktree", "core.bare", "true", cwd=wt)
        rc = run(["git", "-C", wt, "rev-parse", "--show-toplevel"], self.fx.root, self.fx.env,
                 check=False).returncode
        self.assertNotEqual(rc, 0)   # precondition: git reports no top level there
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"))
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("no top level", p.stderr)

    def test_r5_internal_error_is_blind(self):
        mod = self._module()
        def boom(*a, **k):
            raise RuntimeError("synthetic")
        mod.scan_repo = boom
        import contextlib
        import io
        err = io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()) as out:
            rc = mod.main(["next", "--repo", self.fx.repo])
        self.assertEqual((rc, out.getvalue()), (2, ""))
        self.assertIn("internal error", err.getvalue())

    def test_r5_half_written_registration(self):
        adm = os.path.join(self.fx.repo, ".git", "worktrees", "half")
        os.makedirs(adm)
        half = os.path.join(self.fx.root, "half")
        with open(os.path.join(adm, "gitdir"), "w") as fh:
            fh.write(os.path.join(half, ".git") + "\n")
        # only the gitdir file, its path absent: no HEAD, so git lists a record without HEAD: BLIND (s1 T3:
        # every branch gives 2; accepting 0 would hide a regression)
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        # the path and its .git link present, no HEAD yet: git fails there -> cannot tell
        os.makedirs(half)
        with open(os.path.join(half, ".git"), "w") as fh:
            fh.write("gitdir: " + adm + "\n")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("half", p.stderr)

    def test_r5_stray_file_in_registrations_is_ignored(self):
        self.add_sibling("wt2", "v2")
        with open(os.path.join(self.fx.repo, ".git", "worktrees", "stray"), "w") as fh:
            fh.write("x")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-031"), p.stderr)

    def test_r5_huge_digit_reservation_names_on_reftable(self):
        rt = os.path.join(self.fx.root, "rt")
        run(["git", "clone", "-q", "--ref-format=reftable", self.fx.repo, rt], self.fx.root,
            self.fx.env)
        g = lambda *a, i=None: run(["git", *a], rt, self.fx.env, input=i).stdout.strip()   # noqa: E731
        self.assertEqual(g("rev-parse", "--show-ref-format"), "reftable")  # precondition
        b = g("hash-object", "-w", "--stdin", i="r")
        g("update-ref", "refs/workable-items/reserved/CON-" + "0" * 400 + "7", b)
        p = run([sys.executable, TOOL, "check", "CON-7"], rt, self.fx.env, check=False)
        self.assertEqual((p.returncode, p.stdout.strip()), (1, "CON-007: USED (reserved)"), p.stderr)
        g("update-ref", "refs/workable-items/reserved/CON-" + "9" * 400, b)
        p = run([sys.executable, TOOL, "next"], rt, self.fx.env, check=False)
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("above 2^63-1", p.stderr)

    # ---- N3 and N7: arguments

    def test_r5_empty_id_is_usage(self):
        for args in (("reserve", "--id", ""), ("reserve", "--id="), ("check", ""), ("check", "--id", "")):
            with self.subTest(args=args):
                p = self.fx.tool(*args)
                self.assertEqual((p.returncode, p.stdout), (64, ""), p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")

    def test_r5_argument_a_command_does_not_take_is_usage(self):
        for args in (("next", "CON-999"), ("audit", "CON-5"), ("reserve", "CON-50"),
                     ("next", "--id", "CON-50"), ("audit", "--id", "CON-50"),
                     ("next", "--purpose", "x"), ("check", "CON-50", "--purpose", "x")):
            with self.subTest(args=args):
                p = self.fx.tool(*args)
                self.assertEqual((p.returncode, p.stdout), (64, ""), p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/"), "")
        # controls: the forms the commands do take
        self.assertEqual(self.fx.tool("check", "--id", "CON-50").returncode, 0)
        self.assertEqual(self.fx.tool("reserve", "--id", "CON-50", "--purpose", "x").returncode, 0)


def _zipb(members, method=None):
    import io
    import zipfile
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED if method is None else method) as zf:
        for n, d in members:
            zf.writestr(n, d)
    return b.getvalue()


def _tarb(members):
    import io
    import tarfile
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w") as t:
        for n, d in members:
            ti = tarfile.TarInfo(n)
            ti.size = len(d)
            t.addfile(ti, io.BytesIO(d))
    return b.getvalue()


def _encrypted_zip(text: bytes) -> bytes:
    """A stored zip member with the encryption flag set (zipfile cannot write ZipCrypto)."""
    z = bytearray(_zipb([("a.txt", text)], method=0))
    for sig, off in ((b"PK\x03\x04", 6), (b"PK\x01\x02", 8)):
        z[z.find(sig) + off] |= 1
    return bytes(z)


def _pdf(stream_dict: bytes, body: bytes) -> bytes:
    return (b"%PDF-1.4\n1 0 obj\n<< /Length " + str(len(body)).encode() + b" " + stream_dict +
            b" >>\nstream\n" + body + b"\nendstream\nendobj\n%%EOF\n")


class Round6Test(unittest.TestCase):
    """Structural round 6 (fresh budget after review round 5, rv-idalloc-r5): the text-extraction
    structure is replaced. O1 every wide encoding is decoded explicitly (a code-unit-exact ASCII
    projection, never a byte-shifted view); O2 a stream identified by its own declaration (PDF
    /Filter) that does not decode is CANNOT READ, with the decoded part kept; O3 containers are
    found by parsing (tar members, ar members, zip central directory, a magic at any offset);
    O5 views are produced lazily and charged to ONE per-blob byte budget derived from
    MemAvailable; O6 base64, quoted-printable, bare zlib, PDF TJ kerning and whitespace between
    markup runs are read; RZ2/4/5/6/8/9/13 (reviewer mutants of round 5) have a behaviour test
    each."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = IdAllocatorTest._module
    track = Round5Test.track
    assert_used = Round5Test.assert_used
    assert_free = Round5Test.assert_free

    def assert_unknown(self, n, where=None):
        p = self.fx.tool("check", f"CON-{n}")
        self.assertEqual(p.returncode, 2, f"CON-{n}: " + p.stdout + p.stderr)
        self.assertIn("UNKNOWN", p.stdout)
        if where:
            self.assertIn(where, p.stderr)

    # ---- O1: big-endian (and little-endian) wide text decoded explicitly

    def test_r6_wide_id_followed_by_a_character_above_u00ff(self):
        cases = ((961, "utf-16-be", "\u201cCON-961\u201d"), (962, "utf-32-be", "CON-962\u2014"),
                 (963, "utf-16-be", "\u53c2\u89c1CON-963\u3002"), (964, "utf-16-le", "x CON-964\u201d"),
                 (965, "utf-32-le", "CON-965\u201c"), (966, "utf-16-be", "x CON-966"))
        for n, enc, text in cases:
            self.track(f"w{n}.txt", text.encode(enc) + (b"Z" if n == 966 else b""))
        for n, enc, text in cases:
            with self.subTest(enc=enc, n=n):
                self.assert_used(n)
        self.assert_free(967)   # negative control

    def test_r6_utf32_le_at_alignment_2_is_read(self):
        # RZ2 witness: only the UTF-32LE view at byte offset 2 holds the id. The id is followed by
        # U+0131 (low byte 0x31, '1'): for ASCII-only text the UTF-32BE view at offset 3 reads the
        # same low bytes, but here it reads the 0x31 as a digit (CON-9421), so only the LE view at
        # offset 2 gives CON-942 (revision 6 mutant search: RZ2-PORTED survived without it).
        self.track("a2.bin", b"AB" + "x CON-942\u0131 y".encode("utf-32-le"))
        self.assert_used(942)
        self.assert_free(980)   # FREE control: a spurious CANNOT READ would give 2

    def test_r6_wide_text_after_8000_bytes_is_read(self):
        # RZ4 witness: the first NUL byte is after byte 8000
        self.track("late.bin", b"a" * 9000 + "x CON-944 y".encode("utf-16-le"))
        self.assert_used(944)
        self.assert_free(981)   # FREE control: a spurious CANNOT READ would give 2

    def test_r6_markup_split_in_wide_text_is_read(self):
        # RZ5 witness: an id split across markup runs, in UTF-16 text
        self.track("m.htm", "<p>CON-9<b>45</b></p>".encode("utf-16-le"))
        self.assert_used(945)
        self.assert_free(982)   # FREE control: a spurious CANNOT READ would give 2

    def test_r6_projection_is_code_unit_exact(self):
        mod = self._module()
        rx = mod.id_regex("CON")
        data = "\u201cCON-961\u201d \ud7ffCON-7".encode("utf-16-be")
        # the explicit UTF-16BE decoder at offset 0 reads exactly the written ids: one output byte
        # per code unit, the last digit kept whatever character follows it
        self.assertEqual([int(m.group(1)) for m in rx.finditer(mod.project(data, "utf-16-be", 0))], [961, 7])
        self.assertEqual(len(mod.project(data, "utf-16-be", 0)), len(data) // 2)
        self.assertEqual(mod.project(b"\x00C\xd8\x00\x00N\x01", "utf-16-be", 0), b"C\xffN")
        self.assertEqual(mod.project("C\U0001f600N".encode("utf-32-le"), "utf-32-le", 0), b"C\xffN")
        self.assertEqual(mod.project(b"\x00\x00\x00C\xff\xff\xff\xff", "utf-32-be", 0), b"C\xff")
        # a unit above U+007F is never read as its low byte (U+0131 is not the digit 1)
        self.assertEqual(mod.project("CON-96\u0131".encode("utf-16-le"), "utf-16-le", 0), b"CON-96\xff")
        found = {int(m.group(1)) for v in mod.texts(data) for m in rx.finditer(v)}
        self.assertTrue({961, 7} <= found)
        # every wide view is a total function of the bytes: no decode error on arbitrary bytes
        import random
        r = random.Random(6)
        junk = bytes(r.randrange(256) for _ in range(4099)) + b"\0"
        self.assertTrue(sum(1 for _ in mod.texts(junk)) >= 13)

    # ---- O2: a PDF stream is decoded by its declared filter; a decode error is CANNOT READ

    def test_r6_pdf_flate_with_wrong_adler_is_read_then_unknown(self):
        import zlib
        good = zlib.compress(b"BT /F1 12 Tf (CON-971) Tj ET")
        bad = good[:-4] + bytes(b ^ 0xFF for b in good[-4:])   # content decodes, Adler-32 wrong
        self.track("a.pdf", _pdf(b"/Filter /FlateDecode", bad))
        self.assert_used(971)                       # the decoded content is read
        self.assert_unknown(970, "a.pdf")           # and the stream is CANNOT READ

    def test_r6_pdf_flate_garbage_is_unknown(self):
        self.track("g.pdf", _pdf(b"/Filter /FlateDecode", b"\x00\x01 not deflate CON-972"))
        self.assert_used(972)          # raw bytes are read
        self.assert_unknown(973, "g.pdf")

    def test_r6_pdf_image_filter_is_not_unreadable(self):
        import random
        r = random.Random(7)
        img = bytes(r.randrange(256) for _ in range(500))
        self.track("i.pdf", _pdf(b"/Filter /DCTDecode", img) +
                   _pdf(b"/Filter [/ASCIIHexDecode /FlateDecode]", __import__("zlib").compress(b"(CON-974) Tj").hex().encode() + b">"))
        self.assert_used(974)
        self.assert_free(975)

    def test_r6_valid_multi_stream_pdf_is_not_unreadable(self):
        # Found by the decoder-branch census: the stream keyword also matched the tail of
        # "endstream", so every well-formed PDF read as "a stream has no endstream" (CANNOT READ).
        # A USED answer hides that (the id is found before the error); a FREE answer does not.
        import zlib
        # the first body ends with ">>" (a body that looks like the end of a dictionary)
        one = b"1 0 obj\n<< /Length 4 >>\nstream\nA >>\nendstream\nendobj\n"
        two = zlib.compress(b"(CON-978) Tj")
        pdf = (b"%PDF-1.4\n" + one + b"2 0 obj\n<< /Length " + str(len(two)).encode() +
               b" /Filter /FlateDecode >>\nstream\n" + two + b"\nendstream\nendobj\n%%EOF\n")
        self.track("v.pdf", pdf)
        self.assert_used(978)
        self.assert_free(979)

    def test_r6_pdf_tj_kerning_split_is_read(self):
        import zlib
        self.track("k.pdf", _pdf(b"/Filter /FlateDecode", zlib.compress(b"BT /F1 12 Tf [(CON-)-20(913)] TJ ET")))
        self.assert_used(913)
        self.assert_free(983)   # FREE control: a spurious CANNOT READ would give 2

    # ---- O3: containers found by parsing, not only by a magic at offset 0

    def test_r6_container_inside_a_wrapper_is_read(self):
        import gzip
        pad = b"filler " * 50
        self.track("t.tar", _tarb([("a.gz", gzip.compress(b"x CON-909 y"))]))
        self.track("app.pyz", b"#!/usr/bin/env python3\n" + _zipb([("__main__.py", b"# CON-910\n" + pad)]))
        self.track("d.tar.gz", gzip.compress(_tarb([("d.docx", _zipb([("word/document.xml",
                   b"<w:t>CON-</w:t><w:t>911</w:t>" + pad)]))])))
        ar = b"!<arch>\n" + b"x.zip/".ljust(16) + b"0".ljust(12) + b"0".ljust(6) + b"0".ljust(6) + b"644".ljust(8)
        member = _zipb([("m.txt", b"ar member CON-926")])   # a zip found only by parsing the ar member
        ar += str(len(member)).encode().ljust(10) + b"`\n" + member + (b"\n" if len(member) % 2 else b"")
        ar += b"y/".ljust(16) + b"0".ljust(12) + b"0".ljust(6) + b"0".ljust(6) + b"644".ljust(8) + b"2".ljust(10) + b"`\nok"
        self.track("lib.a", ar)
        self.track("installer.sh", b"#!/bin/sh\ntail -c +3 $0 | gunzip\nexit 0\n" + gzip.compress(pad + b"payload CON-927"))
        for n in (909, 910, 911, 926, 927):
            with self.subTest(n=n):
                self.assert_used(n)
        self.assert_free(928)

    def test_r6_damaged_container_at_an_offset_is_unknown(self):
        import lzma
        x = lzma.compress(b"filler text " * 64 + b"xz CON-929\n")
        bad = x[:40] + bytes(b ^ 0x55 for b in x[40:60]) + x[60:]
        self.track("wrap.bin", b"WRAPPER HEADER\n" + bad)
        self.assert_unknown(930, "wrap.bin")

    def test_r6_damaged_streams_are_unknown_decoded_part_kept(self):
        import gzip
        g = bytearray(gzip.compress(b"x CON-939 y"))
        g[-8] ^= 0xFF                                          # CRC-32 wrong, content intact
        self.track("c.gz", bytes(g))
        self.track("l.pdf", _pdf(b"/Filter /LZWDecode", b"\x80\x0b\x60\x50"))   # no LZW decoder
        self.assert_used(939)
        p = self.fx.tool("check", "CON-940", "--json")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        paths = sorted(u["path"] for u in json.loads(p.stdout)["contents_unreadable"])
        self.assertEqual(paths, ["tree:c.gz", "tree:l.pdf"])
        self.assertIn("LZWDecode", p.stderr)
        self.assertIn("CRC", p.stderr)

    # ---- O5: memory is bounded by one per-blob budget derived from MemAvailable

    def test_r6_budget_is_derived_from_memavailable(self):
        mod = self._module()
        td = tempfile.mkdtemp(prefix="idalloc-test-mem")
        try:
            mi = os.path.join(td, "meminfo")
            with open(mi, "w") as fh:
                fh.write("MemTotal: 8000 kB\nMemAvailable:    1600 kB\n")
            mod._MEMINFO = mi
            self.assertEqual(mod.memory_budget(), 1600 * 1024 // mod.MEMORY_DIVISOR)
            with open(mi, "w") as fh:
                fh.write("MemTotal: 8000 kB\n")
            with self.assertRaises(mod.Blind):
                mod.memory_budget()
        finally:
            import shutil
            shutil.rmtree(td)

    def test_r6_views_are_charged_to_the_budget(self):
        mod = self._module()
        data = "x CON-1 ".encode("utf-16-le") * 400         # 6400 bytes holding NULs
        mod.MAX_EXPANDED = 8000      # the wide views of this blob alone are about 4 x 6400 bytes
        with self.assertRaises(mod.Unreadable):
            list(mod.texts(data))
        mod.MAX_EXPANDED = 100000
        self.assertTrue(any(b"CON-1" in v for v in mod.texts(data)))

    def test_r6_views_are_lazy(self):
        mod = self._module()
        mod.MAX_EXPANDED = 1 << 30
        # bytes 0x80-0xFF only (plus one NUL): no transform fires (no '<', '=', '(' or base64
        # needle), so the peak is the wide views alone. Eager: all twelve views live at once,
        # 4 x 2 MiB + 8 x 1 MiB = 16 MiB (4 x the blob, before temporaries). Lazy: one view plus
        # its projection temporaries, measured 2.6 x the blob. The bound 3.5 x separates the two.
        data = os.urandom(4 << 20).translate(bytes(b | 0x80 for b in range(256))) + b"\0"
        import tracemalloc
        tracemalloc.start()
        try:
            n = 0
            for _ in mod.texts(data):
                n += 1
            peak = tracemalloc.get_traced_memory()[1]
        finally:
            tracemalloc.stop()
        self.assertGreaterEqual(n, 13)
        self.assertLess(peak, 3.5 * len(data), f"peak {peak}")

    def test_r6_budget_shared_across_nesting_levels(self):
        # RZ8 witness: four members each below the budget, together above it
        import gzip
        mod = self._module()
        mod.MAX_EXPANDED = 10000
        zb = _zipb([(f"m{i}.gz", gzip.compress(b"y" * 3000)) for i in range(4)])
        with self.assertRaises(mod.Unreadable):
            list(mod.texts(zb))

    def test_r6_blob_above_the_budget_is_unknown_raw_still_read(self):
        env = dict(self.fx.env, ID_ALLOCATOR_MEMORY_BUDGET="4096")
        self.track("big.txt", b"x" * 10000 + b" CON-931 " + b"y" * 10000)
        p = run([sys.executable, TOOL, "check", "CON-931"], self.fx.repo, env, check=False)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        p = run([sys.executable, TOOL, "check", "CON-932"], self.fx.repo, env, check=False)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("big.txt", p.stderr)
        for bad in ("0", "-1", "abc", ""):
            with self.subTest(bad=bad):
                q = run([sys.executable, TOOL, "check", "CON-932"], self.fx.repo,
                        dict(self.fx.env, ID_ALLOCATOR_MEMORY_BUDGET=bad), check=False)
                self.assertEqual(q.returncode, 64, q.stdout + q.stderr)

    # ---- O6: encodings that were listed as Limits are read

    def test_r6_transfer_encodings_are_read(self):
        import base64
        import zlib
        self.track("u.html", b'<img src="data:text/plain;base64,' + base64.b64encode(b"x CON-912 y") + b'">')
        mime = base64.encodebytes(b"attachment text " * 8 + b"CON-933 end of it")
        self.track("m.eml", b"Content-Transfer-Encoding: base64\n\n" + mime)
        self.track("u2.txt", b"id=" + base64.urlsafe_b64encode(b"\xfb\xff CON-934 \xfb\xff"))
        self.track("q.eml", b"Content-Transfer-Encoding: quoted-printable\n\nx CON-9=\n20 y C=4FN-935\n")
        self.track("z.bin", b"HDR" + zlib.compress(b"filler " * 40 + b"bare zlib CON-936"))
        self.track("gz64.txt", b"blob: " + base64.b64encode(__import__("gzip").compress(b"inner CON-937")))
        for n in (912, 933, 934, 920, 935, 936, 937):
            with self.subTest(n=n):
                self.assert_used(n)
        self.assert_free(938)

    def test_r6_pretty_printed_markup_is_read(self):
        self.track("d.docx", _zipb([("word/document.xml",
                   b"<w:r>\n  <w:t>CON-</w:t>\n</w:r>\n<w:r>\n  <w:t>914</w:t>\n</w:r>" + b"filler " * 50)]))
        self.assert_used(914)
        self.assert_free(984)   # FREE control: a spurious CANNOT READ would give 2

    # ---- RZ6 / RZ13: an encrypted zip member is CANNOT READ, never skipped, never an error

    def test_r6_encrypted_zip_member_is_unknown(self):
        self.track("e.zip", _encrypted_zip(b"hello CON-946x"))
        self.assert_unknown(947, "e.zip")

    def test_r6_encrypted_zip_with_a_found_id_is_used(self):
        self.track("e.zip", _encrypted_zip(b"hello CON-946x"))
        self.track("p.txt", b"CON-948\n")
        self.assert_used(948)

    # ---- RZ9: annotated tag messages get every view

    def test_r6_wide_tag_message_is_read(self):
        head = self.g("rev-parse", "HEAD")
        obj = (b"object " + head.encode() + b"\ntype commit\ntag t1\ntagger t <t@example.invalid> 0 +0000\n\n" +
               "tag CON-949 msg\n".encode("utf-16-le"))
        p = subprocess.run(["git", "hash-object", "-t", "tag", "--literally", "-w", "--stdin"],
                           cwd=self.fx.repo, env=self.fx.env, input=obj, stdout=subprocess.PIPE)
        self.g("update-ref", "refs/tags/t1", p.stdout.decode().strip())
        self.assert_used(949, "tag:")
        self.assert_free(985)   # FREE control: a spurious CANNOT READ would give 2

    # ---- census: every decoder branch is reached by a positive case, and by nothing on a control

    def test_r6_decoder_branch_census(self):
        import base64
        import bz2
        import gzip
        import lzma
        import zlib
        mod = self._module()
        pad = b"filler text " * 64
        corpus = {
            "wide": "x CON-1".encode("utf-16-le"),
            "markup": b"<p>CON-<b>1</b></p>",
            "tj": b"[(CON-)-20(1)] TJ",
            "qp": b"CON-=\n1",
            "base64": base64.b64encode(b"x CON-1 y"),
            "gzip": gzip.compress(pad + b" CON-1"),
            "bzip2": bz2.compress(pad + b" CON-1"),
            "xz": lzma.compress(pad + b" CON-1"),
            "zip": _zipb([("a", b"CON-1")]),
            "tar": _tarb([("a", b"CON-1")]),
            "ar": b"!<arch>\n" + b"a/".ljust(16) + b"0".ljust(12) + b"0".ljust(6) + b"0".ljust(6) +
                  b"644".ljust(8) + b"5".ljust(10) + b"`\nCON-1\n",
            "pdf": _pdf(b"/Filter /FlateDecode", zlib.compress(b"(CON-1) Tj")),
            "zlib": b"H" + zlib.compress(pad + b" CON-1"),
            "offset": b"WRAP" + gzip.compress(pad + b" CON-1"),
            "pdfhex": _pdf(b"/Filter /AHx", b"(CON-1) Tj".hex().encode() + b">"),
            "pdfa85": _pdf(b"/Filter /A85", base64.a85encode(b"(CON-1) Tj", adobe=True)[2:]),
            "pdfrl": _pdf(b"/Filter /RunLengthDecode", bytes([9]) + b"(CON-1) Tj" + bytes([128])),
            "pdfimage": _pdf(b"/Filter /DCTDecode", b"\xff\xd8junk") + b" CON-1",
        }
        try:
            from compression import zstd
            corpus["zstd"] = zstd.compress(pad + b" CON-1")
        except ImportError:
            pass
        rx = mod.id_regex("CON")
        hit_by = {}
        for name, data in corpus.items():
            mod.DECODER_HITS.clear()
            found = {int(m.group(1)) for v in mod.texts(data) for m in rx.finditer(v)}
            self.assertIn(1, found, name)
            hit_by[name] = set(mod.DECODER_HITS)
        reached = set().union(*hit_by.values())
        unreached = set(mod.DECODER_BRANCHES) - reached - {"zstd"} - {"oversized", "unreadable-format"}
        self.assertEqual(unreached, set(), "decoder branches no census case reaches")
        mod.DECODER_HITS.clear()
        list(mod.texts(b"plain text, no id, no container\n"))   # negative control
        self.assertEqual(set(mod.DECODER_HITS), {"raw"})
        # every branch recorder in the source is in the registry (static half of the census)
        import re as _re
        with open(TOOL) as fh:
            src = fh.read()
        self.assertEqual(set(_re.findall(r'_hit\("([a-z0-9-]+)"\)', src)), set(mod.DECODER_BRANCHES))



class Round7Test(unittest.TestCase):
    """Follow-ups of the independent review of revision 6 (review_id_allocator_r1.md, verdict
    GO-with-follow-ups): RB15/RB22/RB32 (reviewer mutants that survived the whole suite) get a
    behaviour test each; F3 a merge that rests only on removing DIFFERENT trailing notes is
    reported as an advisory; F4 an id in any other table of a database copy blocks its number."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = IdAllocatorTest._module
    assert_used = Round5Test.assert_used
    assert_free = Round5Test.assert_free

    def _branch_with_title(self, title, created="z"):
        # one more copy of CON-002 on branch "noted" whose title is `title`, with a different
        # created_at so the merge can rest only on the title rule
        self.g("branch", "-D", "vehicle/a")
        # a deleted branch is still named by the reflogs (review s3); expire them
        self.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
        self.g("checkout", "-q", "-b", "noted")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title=?, created_at=? WHERE atm_id='CON-002'", (title, created))
        con.commit()
        con.close()
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "retitle")
        self.g("checkout", "-q", "main")

    # ---- RB15: a database copy is opened read-only, never created or written

    def test_r7_read_db_never_creates_a_missing_file(self):
        mod = self._module()
        missing = os.path.join(self.fx.root, "absent.db")
        with self.assertRaises(mod.Blind):
            mod.read_db(missing, "file:absent", "CON", mod.Scan(prefix="CON"))
        self.assertFalse(os.path.exists(missing), "read_db created the database file")

    # ---- RB22: whitespace in a title is folded

    def test_r7_audit_title_whitespace_is_same_item(self):
        self._branch_with_title("  two\t")
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertNotIn("COLLISION", p.stdout)

    # ---- RB32: every trailing note is removed, not only the last one

    def test_r7_audit_two_trailing_notes_is_same_item(self):
        self._branch_with_title("two (implemented) (PROVISIONAL-DONE)")
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertNotIn("COLLISION", p.stdout)
        self.assertNotIn("ADVISORY", p.stdout)   # a note appended to the same title is not sibling

    # ---- F3: a merge that rests only on removing DIFFERENT trailing notes is an advisory

    def test_r7_sibling_notes_merge_is_advisory(self):
        X, Y = (os.path.join(self.fx.root, n + ".db") for n in "XY")
        write_db(X, [("CON-001", "Port the agent (Linux)", "T1")])
        write_db(Y, [("CON-001", "Port the agent (Windows)", "T2")])
        args = ("audit", "--db-path", "nope.db", "--db", X, "--db", Y)
        p = self.fx.tool(*args)
        # still one item (the measured CON-043 shape is a real status-note merge), but reported
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("ADVISORY CON-001", p.stdout)
        self.assertIn("different trailing notes", p.stdout)
        j = json.loads(self.fx.tool(*args, "--json").stdout)
        self.assertEqual([a["id"] for a in j["advisories"]], ["CON-001"])
        self.assertIn("merged_by_different_notes_only", j["advisories"][0])

    def test_r7_appended_note_is_not_an_advisory(self):
        # negative control: one title is the other plus a note (CON-015/016 shape)
        X, Y = (os.path.join(self.fx.root, n + ".db") for n in "XY")
        write_db(X, [("CON-001", "Port the agent", "T1")])
        write_db(Y, [("CON-001", "Port the agent (implemented, PROVISIONAL-DONE)", "T2")])
        p = self.fx.tool("audit", "--db-path", "nope.db", "--db", X, "--db", Y)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertNotIn("ADVISORY", p.stdout)

    # ---- F4: an id in another table of a working-tree copy blocks its number

    def test_r7_worktree_db_id_only_in_another_table_is_used(self):
        con = sqlite3.connect(self.fx.db)   # uncommitted change of the working-tree copy
        con.execute("CREATE TABLE item_history (atm_id TEXT, note TEXT)")
        con.execute("INSERT INTO item_history VALUES ('CON-008', 'row left only in history')")
        con.execute('CREATE TABLE "odd ""name""" (x BLOB)')
        con.execute('INSERT INTO "odd ""name""" VALUES (?)', (b"see CON-009",))
        con.commit()
        con.close()
        self.assert_used("008", "database-text:worktree:docs/workable_items.db:item_history")
        self.assert_used("009")
        self.assert_free("010")  # negative control
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-010"), p.stderr)


# ---- Revision 8, structural round: two case tables (review r2 of revision 7: G1-G3 are one class,
# "behaviour pinned one author mutant at a time"). Each contract is written down ONCE as a table;
# every row names the ONE test that proves it, and test_r8_case_tables_are_complete checks that the
# tables and the test methods agree in both directions (a row with no test, or a test of this
# round that no row names, fails). The reviewer mutants RC1-RC7 and RC10 each fail a row below.

DB_READ_CONTRACT_R8 = (
    # (row, contract, test); revision 8: the working-tree copy only (DB12: the committed copy).
    # Revision 9 makes the read rules a generated cross product (DB_READ_CONTRACT below).
    ("DB01", "a database copy that does not exist is not created",
     "test_r7_read_db_never_creates_a_missing_file"),
    ("DB02", "a row that exists only in the -wal file of a copy (WAL mode, writer gone) is read",
     "test_r8_db02_wal_only_row_is_read"),
    ("DB03", ("after a run the database file and its -wal file are byte-identical and the -wal "
             "file still exists (working-tree copy and --db copy)"),
     "test_r8_db03_database_and_wal_unchanged_by_a_run"),
    ("DB04", "the all-tables read covers items itself: an id in a column other than atm_id",
     "test_r8_db04_id_in_another_column_of_items_is_read"),
    ("DB05", "an id in an ordinary table other than items (TEXT; BLOB; a quoted name) is read",
     "test_r7_worktree_db_id_only_in_another_table_is_used"),
    ("DB06", ("an ORDINARY table whose name ends like a shadow table (_content, _data, _config, "
             "_docsize, _idx) is read"),
     "test_r8_db06_ordinary_table_with_shadow_suffix_is_read"),
    ("DB07", "every id in one value is read, not only the first (TEXT and BLOB)",
     "test_r8_db07_every_id_in_one_value_is_read"),
    ("DB08", ("an FTS5 table: its id is in the table and in its shadow table x_content; ordinary "
             "tables are read first, so the report names x_content (label :x_content; revision 12: "
             "the table itself is read too, revision 11)"),
     "test_r8_db08_fts5_read_through_shadow_table"),
    ("DB09", ("a virtual table whose module is not loaded: CANNOT READ (revision 10, fail closed: "
             "its text cannot be proven readable), no BLIND, other tables still read"),
     "test_r8_db09_virtual_table_with_unknown_module_cannot_be_read"),
    ("DB10", "a TEXT cell that is not UTF-8 in another table: no BLIND, an id in its bytes is read",
     "test_r8_db10_undecodable_cell_in_another_table"),
    ("DB11", "a TEXT cell that is not UTF-8 in items (title): no BLIND, the row's id is read",
     "test_r8_db11_undecodable_title_in_items"),
    ("DB12", ("a committed (tip-tree) copy gets the same all-tables read (--no-tree-scan, so the "
             "raw-blob scan cannot stand in for it)"),
     "test_r8_db12_committed_copy_other_table_read"),
)

# ---- Revision 9 (review r4 of revision 8, F1): the database-read contract as a GENERATED cross
# product. Every read rule (DB_READ_RULES) is proven on every copy source (DB_COPY_SOURCES): the
# working-tree copy of this worktree, the working-tree copy of a sibling (member) worktree, a copy
# given with --db, and a copy committed on a tip (read with --no-tree-scan, so the raw-blob scan
# cannot stand in). The tests are generated from the two tables (Round9DbReadTest), so a cell
# cannot be left without a test; test_r9_db_cells_are_generated checks that in both directions.
# Reviewer mutants RD1 (--db copies), RD2 (sibling copies), RD3 (VIRTUAL by substring) and RD9
# (first 256 bytes of a value only) each fail cells below.

DB_COPY_SOURCES = (
    # (key, what)
    ("own", "the working-tree copy of this worktree (uncommitted change)"),
    ("sibling", "the working-tree copy of a sibling member worktree (uncommitted change)"),
    ("dbopt", "a copy given with --db"),
    ("tree", "a copy committed on a branch tip, read with --no-tree-scan"),
)


def _sql(*stmts):
    """A setup step: statements (sql, params) run on one connection, then committed."""
    def setup(path):
        con = sqlite3.connect(path)
        for st in stmts:
            sql, params = (st, ()) if isinstance(st, str) else st
            con.execute(sql, params)
        con.commit()
        con.close()
    return setup


def _unknown_module(path):
    _sql("CREATE TABLE item_history (note TEXT)", "INSERT INTO item_history VALUES ('CON-714')")(path)
    con = sqlite3.connect(path)   # a schema row naming a module this sqlite does not have
    con.execute("PRAGMA writable_schema=ON")
    con.execute("INSERT INTO sqlite_master(type, name, tbl_name, rootpage, sql) VALUES "
                "('table', 'v', 'v', 0, 'CREATE VIRTUAL TABLE v USING no_such_module(a)')")
    con.commit()
    con.close()


_SHADOW_SUFFIXES = ("_content", "_data", "_config", "_docsize", "_idx")

DB_READ_RULES = (
    # (key, contract, setup(path), {id number: expected}, expected exit of `next --no-tree-scan`
    # or None). expected: "items" (a row of items: USED (database:<copy>)), "table:<name>" (USED
    # (database-text:<copy>:<name>)), "cannot-read:<name>" (exit 2, CANNOT READ
    # database:<copy>:<name>).
    ("items_column", "an id in a column of items other than atm_id",
     _sql("ALTER TABLE items ADD COLUMN description TEXT",
          "UPDATE items SET description = 'see CON-701' WHERE atm_id = 'CON-001'"),
     {701: "table:items"}, None),
    ("other_table", "an id in an ordinary table other than items: TEXT, BLOB, a quoted name",
     _sql("CREATE TABLE item_history (atm_id TEXT, note TEXT)",
          "INSERT INTO item_history VALUES ('CON-702', 'left only in history')",
          'CREATE TABLE "odd ""name""" (x BLOB)',
          ('INSERT INTO "odd ""name""" VALUES (?)', (b"see CON-703",))),
     {702: "table:item_history", 703: 'table:odd "name"'}, None),
    ("shadow_suffix", "an ORDINARY table whose name ends like a shadow table is read",
     _sql(*[s for k, sfx in enumerate(_SHADOW_SUFFIXES)
            for s in (f'CREATE TABLE "notes{sfx}" (v TEXT)', f"INSERT INTO \"notes{sfx}\" VALUES ('CON-{704 + k}')")]),
     {704 + k: "table:notes" + sfx for k, sfx in enumerate(_SHADOW_SUFFIXES)}, None),
    ("every_id", "every id in one value is read, not only the first (TEXT and BLOB)",
     _sql("CREATE TABLE item_history (note TEXT, raw BLOB)",
          ("INSERT INTO item_history VALUES ('CON-709 then CON-710', ?)", (b"CON-711\0CON-712",))),
     {n: "table:item_history" for n in (709, 710, 711, 712)}, None),
    ("fts5_shadow", ("an FTS5 table: its id is in x and in x_content; ordinary tables are read first, "
                    "so the report names the first table holding it, x_content"),
     _sql("CREATE VIRTUAL TABLE x USING fts5(body)", "INSERT INTO x VALUES ('see CON-713')"),
     {713: "table:x_content"}, None),
    ("unknown_module", ("a virtual table whose module is not loaded: CANNOT READ (revision 10), no "
                       "BLIND, other tables still read"),
     _unknown_module, {714: "table:item_history"}, {"unreadable": ("v",)}),
    ("undecodable_cell", "a TEXT cell that is not UTF-8 in another table: no BLIND, its id is read",
     _sql("CREATE TABLE item_history (note TEXT)",
          ("INSERT INTO item_history VALUES (CAST(? AS TEXT))", (b"\xff\xfe see CON-715 \xc3(",))),
     {715: "table:item_history"}, 0),
    ("virtual_word", "an ORDINARY table whose CREATE text contains the word VIRTUAL is read",
     _sql("CREATE TABLE notes (virtual_note TEXT)", "INSERT INTO notes VALUES ('CON-716')"),
     {716: "table:notes"}, None),
    ("after_4kb", "an id after more than 4 KB of text in a value is read (TEXT and BLOB)",
     _sql("CREATE TABLE item_history (note TEXT, raw BLOB)",
          ("INSERT INTO item_history VALUES (?, ?)",
           ("x" * 5000 + " CON-717", b"\x01" * 9000 + b" CON-718"))),
     {717: "table:item_history", 718: "table:item_history"}, None),
    ("contentless_fts5", ("a contentless FTS5 table (content=''): its text is not stored, so it is "
                         "CANNOT READ (exit 2), never 'free'"),
     _sql("CREATE VIRTUAL TABLE c USING fts5(body, content='')",
          "INSERT INTO c(rowid, body) VALUES (1, 'see CON-719')"),
     {719: "cannot-read:c"}, 2),
    ("fts5_external", ("an external-content FTS5 table (content='t'): read through the ordinary "
                      "table t, never CANNOT READ"),
     _sql("CREATE TABLE t (body TEXT)", "INSERT INTO t VALUES ('see CON-724')",
          "CREATE VIRTUAL TABLE e USING fts5(body, content='t')",
          "INSERT INTO e(rowid, body) SELECT rowid, body FROM t"),
     {724: "table:t"}, 0),
    ("items_atm_id_bytes", "items.atm_id that is not UTF-8: no BLIND, the row's id is read",
     _sql(("INSERT INTO items VALUES (CAST(? AS TEXT), 'atm id bytes', 't720', 'Issues')",
           (b"CON-720 \xff",))),
     {720: "items"}, 0),
    ("items_title_bytes", "items.title that is not UTF-8: no BLIND, the row's id is read",
     _sql(("INSERT INTO items VALUES ('CON-721', CAST(? AS TEXT), 't721', 'Issues')",
           (b"title \xff\xfe broken",))),
     {721: "items"}, 0),
    ("items_created_at_bytes", "items.created_at that is not UTF-8: no BLIND, the row's id is read",
     _sql(("INSERT INTO items VALUES ('CON-722', 'created bytes', CAST(? AS TEXT), 'Issues')",
           (b"2026-12-15 \xff",))),
     {722: "items"}, 0),
    ("items_location_bytes", ("items.current_location that is not UTF-8: no BLIND, the row's id is "
                             "read"),
     _sql(("INSERT INTO items VALUES ('CON-723', 'location bytes', 't723', CAST(? AS TEXT))",
           (b"Iss\xffues",))),
     {723: "items"}, 0),
)

_WAL_WRITER = (
    "import os, sqlite3, sys\n"
    "con = sqlite3.connect(sys.argv[1])\n"
    "con.execute('PRAGMA journal_mode=WAL').fetchall()\n"
    "con.execute('PRAGMA wal_autocheckpoint=0').fetchall()\n"
    "con.execute(\"INSERT INTO items VALUES (?, 'only in the WAL', 'tw', 'Issues')\", (sys.argv[2],))\n"
    "con.commit()\n"
    "os._exit(0)\n")   # no close, no checkpoint: the row stays only in <db>-wal


# ---- Revision 10, structural replacement (review r5 of revision 9, NO-GO; fresh fixer): every copy
# is read from a private SNAPSHOT (the file, its -wal and its -journal; never -shm; the original is
# never opened by sqlite), and a virtual table is CANNOT READ unless its text is PROVEN readable
# (fail closed, F1). The rules below extend DB_READ_RULES, so each is proven on all four copy
# sources (F3). The full-text rules are GENERATED from every spelling of a contentless table and
# every external-content state (F1, F2): no rule names one DDL spelling by hand.
# Each rule's fifth element: {"unreadable": tables that are CANNOT READ without an id of their own,
# "blind": copy sources on which every command is BLIND, "watch": extra file suffixes the no-write
# check also compares (-shm)}. Every cell checks (Round9DbReadTest._cell): each id, the negative
# control, `next` (exit 2 iff something is CANNOT READ, and the CANNOT READ set exactly), `audit`, and
# that no command wrote the copy (the file, -wal, -journal, the directory listing, git status).

_R10_IDS = iter(range(801, 1000))


def _writer(code, *args):
    """A setup step that runs `code` in a separate python process (it may os._exit mid-transaction)."""
    def setup(path):
        subprocess.run([sys.executable, "-c", code, path, *args], check=True)
    return setup


def _steps(*steps):
    def setup(path):
        for st in steps:
            st(path)
    return setup


def _hot_journal_check(atm_id):
    """Precondition of the hot-journal rule: the -journal exists, and the database file ALONE (no
    journal) no longer holds the committed id (so a reader that drops the journal loses it)."""
    def setup(path):
        import shutil
        if not os.path.exists(path + "-journal"):
            raise AssertionError("precondition: the writer left a hot -journal")
        d = tempfile.mkdtemp(prefix="idalloc-hj-")
        try:
            shutil.copyfile(path, os.path.join(d, "a.db"))
            con = sqlite3.connect(os.path.join(d, "a.db"))
            ids = {r[0] for r in con.execute("SELECT atm_id FROM items")}
            con.close()
        finally:
            shutil.rmtree(d)
        if atm_id in ids or "XXX-000" not in ids:
            raise AssertionError(f"precondition: without the journal the file holds {sorted(ids)[:5]}")
    return setup


_JOURNAL_WRITER = (
    "import os, sqlite3, sys\n"
    "con = sqlite3.connect(sys.argv[1], isolation_level=None)\n"
    "con.execute('PRAGMA journal_mode=DELETE').fetchall()\n"
    "con.execute('PRAGMA cache_size=10').fetchall()\n"
    "con.execute('CREATE TABLE pad (x TEXT)')\n"
    "con.execute('BEGIN')\n"
    "con.execute(\"UPDATE items SET atm_id = 'XXX-000' WHERE atm_id = ?\", (sys.argv[2],))\n"
    "for k in range(2000):   # about 1 MB: the cache spills the updated page into the file\n"
    "    con.execute('INSERT INTO pad VALUES (?)', ('x' * 500,))\n"
    "os._exit(0)\n")   # no commit, no rollback: the file holds the update, the -journal the old pages


def _wal_precondition(atm_id):
    def setup(path):
        with open(path, "rb") as fh:
            if atm_id.encode() in fh.read():
                raise AssertionError("precondition: the WAL row is in the database file")
        with open(path + "-wal", "rb") as fh:
            if atm_id.encode() not in fh.read():
                raise AssertionError("precondition: the row is not in the -wal file")
        if not os.path.exists(path + "-shm"):
            raise AssertionError("precondition: the writer left a -shm file")
    return setup


def _remove(path):
    for sfx in ("", "-wal", "-journal", "-shm"):
        if os.path.exists(path + sfx):
            os.unlink(path + sfx)


def _ddl_bytes(n):
    def setup(path):
        _sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('CON-{n}')")(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_master SET sql = CAST(? AS TEXT) WHERE name = 'notes'",
                    (b"CREATE TABLE notes (v TEXT) -- \xff\xfe not UTF-8",))
        con.commit()
        con.close()
    return setup


def _r10_store_rules():
    """The copy-store rules: WAL, -shm, hot journal, a missing copy, DDL text that is not UTF-8."""
    out = []
    n = next(_R10_IDS)
    out.append(("wal_only", ("DB02: a row that exists only in the -wal file (WAL mode, writer gone) "
                "is read"), _steps(_writer(_WAL_WRITER, f"CON-{n}"), _wal_precondition(f"CON-{n}")),
                {n: "items"}, {}))
    n = next(_R10_IDS)
    out.append(("wal_shm_untouched", ("DB03: a WAL copy: the file, -wal AND -shm are byte-identical "
                "after check, next and audit (the original is never opened by sqlite)"),
                _steps(_writer(_WAL_WRITER, f"CON-{n}"), _wal_precondition(f"CON-{n}")),
                {n: "items"}, {"watch": ("-shm",)}))
    n = next(_R10_IDS)
    out.append(("hot_journal", ("a copy with a hot rollback journal (writer died mid-transaction): "
                "the committed row is read (the -journal is part of the snapshot), the original "
                "and its -journal are not changed"),
                _steps(_sql(f"INSERT INTO items VALUES ('CON-{n}', 'committed', 't', 'Issues')"),
                       _writer(_JOURNAL_WRITER, f"CON-{n}"), _hot_journal_check(f"CON-{n}")),
                {n: "items"}, {}))
    out.append(("not_created", "DB01: a copy that does not exist is not created (--db: BLIND)",
                _remove, {}, {"blind": ("dbopt", "own", "sibling")}))   # own/sibling: git tracks it, the file is gone (dd5f1078: BLIND)
    n = next(_R10_IDS)
    out.append(("ddl_bytes", "F6: CREATE text that is not UTF-8: no BLIND, the table is read",
                _ddl_bytes(n), {n: "table:notes"}, {}))
    return out


_CONTENTLESS_SPELLINGS = {
    # module -> spellings of an empty content option; FTS4 refuses "content = ''" (measured)
    "fts4": ("content=''", 'content=""', "content=[]", "content=``", "CONTENT=''"),
    "fts5": ("content=''", 'content=""', "content=[]", "content=``", "CONTENT=''", "content = ''"),
}
_MODULE_SPELLINGS = ('"{m}"', "[{m}]", "`{m}`", "{M}", "{m} /* comment */ ")
_CONTENTLESS_OPTIONS = {
    "fts4": ("matchinfo=fts3",),
    "fts5": ("columnsize=0", "detail=none", "detail=column", "contentless_delete=1",
             "tokenize=\"unicode61 separators 'CON-0123456789'\""),
}


def _key(s):
    return re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")


def _r10_fts_rules():
    out = []
    # contentless: every spelling of the content option, every spelling of the module name, and the
    # options that change what is stored (no docsize, no positions): always CANNOT READ
    for m, spellings in _CONTENTLESS_SPELLINGS.items():
        variants = [(f"{m}_{_key(sp) or 'x'}_{k}", m, sp, "") for k, sp in enumerate(spellings)]
        variants += [(f"{m}_module_{k}", ms.format(m=m, M=m.upper()), "content=''", "")
                     for k, ms in enumerate(_MODULE_SPELLINGS)]
        variants += [(f"{m}_opt_{k}", m, "content=''", ", " + o)
                     for k, o in enumerate(_CONTENTLESS_OPTIONS[m])]
        for key, mod, sp, opt in variants:
            n = next(_R10_IDS)
            out.append((f"contentless_{key}", f"contentless {mod}(body, {sp}{opt}): CANNOT READ",
                        _sql(f"CREATE VIRTUAL TABLE c USING {mod}(body, {sp}{opt})",
                             f"INSERT INTO c(rowid, body) VALUES (3, 'see CON-{n}')"),
                        {n: "cannot-read:c"}, {}))
    # external content: the content is an ordinary table, a view, missing, empty, stale, or an
    # ordinary table named like the shadow table x_content (table_list calls it 'shadow')
    for m in ("fts4", "fts5"):
        idc = "docid" if m == "fts4" else "rowid"
        a = next(_R10_IDS)
        out.append((f"{m}_external_table", (f"external-content {m} on an ordinary table: read, "
                    "never CANNOT READ"),
                    _sql("CREATE TABLE t (body TEXT)", f"INSERT INTO t VALUES ('see CON-{a}')",
                         f"CREATE VIRTUAL TABLE e USING {m}(body, content='t')",
                         f"INSERT INTO e({idc}, body) SELECT rowid, body FROM t"),
                    {a: "table:t"}, {}))
        a = next(_R10_IDS)
        out.append((f"{m}_external_view", (f"external-content {m} on a view: the id exists only "
                    "as a row of the virtual table, which is read"),
                    _sql("CREATE TABLE nums (n INTEGER)", f"INSERT INTO nums VALUES ({a})",
                         "CREATE VIEW vw AS SELECT rowid AS rowid, 'see CON-' || n AS body FROM nums",
                         f"CREATE VIRTUAL TABLE e USING {m}(body, content='vw')",
                         f"INSERT INTO e({idc}, body) SELECT rowid, body FROM vw"),
                    {a: "cannot-read:e"}, {"reason": "a full-text table whose index does not match the text it reads back ("}))
        a = next(_R10_IDS)
        out.append((f"{m}_external_missing", (f"external-content {m} whose content table does not "
                    "exist: CANNOT READ"),
                    _sql(f"CREATE VIRTUAL TABLE e USING {m}(body, content='nosuch')",
                         f"INSERT INTO e({idc}, body) VALUES (3, 'see CON-{a}')"),
                    {a: "cannot-read:e"}, {}))
        a = next(_R10_IDS)
        out.append((f"{m}_external_empty", (f"external-content {m} whose content table holds no "
                    "row of the index: CANNOT READ"),
                    _sql("CREATE TABLE t (body TEXT)",
                         f"CREATE VIRTUAL TABLE e USING {m}(body, content='t')",
                         f"INSERT INTO e({idc}, body) VALUES (3, 'see CON-{a}')"),
                    {a: "cannot-read:e"}, {}))
        a, b = next(_R10_IDS), next(_R10_IDS)
        out.append((f"{m}_external_stale", (f"external-content {m} whose content table holds other "
                    "text than the index: the table's id is read, the index's is CANNOT READ"),
                    _sql("CREATE TABLE t (body TEXT)", f"INSERT INTO t(rowid, body) VALUES (3, 'see CON-{a}')",
                         f"CREATE VIRTUAL TABLE e USING {m}(body, content='t')",
                         f"INSERT INTO e({idc}, body) VALUES (3, 'see CON-{b}')"),
                    {a: "table:t", b: "cannot-read:e"}, {}))
        a = next(_R10_IDS)
        out.append((f"{m}_external_shadow_name", (f"external-content {m} on an ordinary table named "
                    "e_content (listed as a shadow table) that lacks the indexed row: CANNOT READ"),
                    _sql(f"CREATE VIRTUAL TABLE e USING {m}(body, content='e_content')",
                         "CREATE TABLE e_content (body TEXT)",
                         f"INSERT INTO e({idc}, body) VALUES (3, 'see CON-{a}')"),
                    {a: "cannot-read:e"}, {}))
    # stored content: read through the shadow table x_content, the virtual table never CANNOT READ
    for mod in ("fts3", "fts4", "fts4(body, matchinfo=fts3", "fts5", "fts5(body, columnsize=0",
                "fts5(body, detail=none"):
        a = next(_R10_IDS)
        create = (f"CREATE VIRTUAL TABLE x USING {mod})" if "(" in mod
                  else f"CREATE VIRTUAL TABLE x USING {mod}(body)")
        out.append((f"stored_{_key(mod)}", f"{create}: read through x_content",
                    _sql(create, f"INSERT INTO x(rowid, body) VALUES (3, 'see CON-{a}')"),
                    {a: "table:x_content"}, {}))
    # other modules: fail closed even when a shadow table holds the text
    a = next(_R10_IDS)
    out.append(("rtree_aux", ("an rtree with an auxiliary column: the shadow r_rowid is read, the "
                "virtual table is CANNOT READ (not a full-text table: fail closed)"),
                _sql("CREATE VIRTUAL TABLE r USING rtree(id, x0, x1, +note)",
                     f"INSERT INTO r VALUES (1, 0, 1, 'see CON-{a}')"),
                {a: "table:r_rowid"}, {"unreadable": ("r",)}))
    a = next(_R10_IDS)
    out.append(("fts5vocab", ("an fts5vocab table: CANNOT READ (fail closed); the FTS5 text is read "
                "through x_content"),
                _sql("CREATE VIRTUAL TABLE x USING fts5(body)",
                     f"INSERT INTO x(rowid, body) VALUES (3, 'see CON-{a}')",
                     "CREATE VIRTUAL TABLE vv USING fts5vocab(x, 'row')"),
                {a: "table:x_content"}, {"unreadable": ("vv",)}))
    return out


def _r10_late_rules():
    """Rules added after the first revision-10 run (appended so the ids above do not move):
    an id that exists only in the schema text (a column DEFAULT of an empty table) is read from
    sqlite_schema, an ordinary table like any other; a stored full-text table with a NULL cell is
    read through its shadow table, never CANNOT READ (the NULL test is only for a table whose
    text has no shadow table: never over-blocked)."""
    out = []
    a = next(_R10_IDS)
    out.append(("ddl_default", ("an id only in a column DEFAULT of an empty table: read from "
                "sqlite_schema (the schema is a table like any other)"),
                _sql(f"CREATE TABLE notes (v TEXT DEFAULT 'CON-{a}')"),
                {a: "table:sqlite_schema"}, {}))
    for m in ("fts4", "fts5"):
        a = next(_R10_IDS)
        out.append((f"stored_{m}_null_cell", (f"a stored {m} table with a NULL cell: read through "
                    "x_content, never CANNOT READ"),
                    _sql(f"CREATE VIRTUAL TABLE x USING {m}(a, b)",
                         f"INSERT INTO x(rowid, a, b) VALUES (3, 'see CON-{a}', NULL)"),
                    {a: "table:x_content"}, {}))
    return out


# ---- Revision 11 (review r6 of revision 10, NO-GO): the text of a virtual table is read THROUGH the
# virtual table, always; a table named <name>_content proves nothing (F1: pragma_table_list lists ANY
# table of that name as 'shadow', also an ordinary one). A symbolic link to a database file is read
# next to its TARGET, where sqlite writes the -wal and -journal (F2). A column name that is not UTF-8
# makes ONE table CANNOT READ (F5). Appended after the revision-10 rules so their ids do not move.

_CONTENT_FAKES = {
    # module -> the fake ordinary table c_content: shape -> (CREATE, INSERT); "plain" has no column
    # of the shadow layout, "shadow_null" has it with a NULL cell at the indexed row, "shadow_text"
    # has it with text there (FTS5: c<k>, FTS3/4: c<k><column>; key id / docid)
    "fts5": {"plain": ("CREATE TABLE c_content (note TEXT)", "INSERT INTO c_content VALUES ('x')"),
             "shadow_null": ("CREATE TABLE c_content (id INTEGER PRIMARY KEY, c0 TEXT)",
                             "INSERT INTO c_content VALUES (3, NULL)"),
             "shadow_text": ("CREATE TABLE c_content (id INTEGER PRIMARY KEY, c0 TEXT)",
                             "INSERT INTO c_content VALUES (3, 'decoy text')")},
    "fts4": {"plain": ("CREATE TABLE c_content (note TEXT)", "INSERT INTO c_content VALUES ('x')"),
             "shadow_null": ("CREATE TABLE c_content (docid INTEGER PRIMARY KEY, c0body TEXT)",
                             "INSERT INTO c_content VALUES (3, NULL)")},
}
_COMPRESS = (("hex", "unhex"), ("lower", "upper"))
_CONTENTLESS_UNINDEXED_SQLITE = (3, 48, 0)   # first sqlite with fts5 contentless_unindexed=1


def _linkify(path):
    """Move the copy to <dir>/linked-real/real.db and leave a relative symbolic link at `path`."""
    real_dir = os.path.join(os.path.dirname(path), "linked-real")
    os.mkdir(real_dir)
    target = os.path.join(real_dir, "real.db")
    os.rename(path, target)
    os.symlink(os.path.relpath(target, os.path.dirname(path)), path)


def _link_parts_at_target(atm_id, sfx):
    """Precondition of a symlink rule: the writer (which opened the LINK) left `sfx` next to the
    target and not next to the link, and the target file alone does not hold the id."""
    def setup(path):
        real = os.path.realpath(path)
        if real == path or os.path.lexists(path + sfx) or not os.path.exists(real + sfx):
            raise AssertionError(f"precondition: {sfx} is next to the target only")
        if sfx == "-journal":
            _hot_journal_check(atm_id)(real)
        else:
            _wal_precondition(atm_id)(real)
    return setup


def _ddl_column_bytes(a, b):
    """A table whose column name is not UTF-8 (notes2) beside an ordinary one (notes)."""
    def setup(path):
        _sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('CON-{a}')",
             "CREATE TABLE notes2 (vx TEXT)", f"INSERT INTO notes2 VALUES ('CON-{b}')")(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_master SET sql = CAST(? AS TEXT) WHERE name = 'notes2'",
                    (b'CREATE TABLE notes2 ("v\xff" TEXT)',))
        con.commit()
        con.close()
    return setup


def _r11_rules():
    out = []
    # F1(a): a contentless table beside an ORDINARY table named c_content, created before or after
    # it, plain or with the shadow layout (a NULL or a text cell at the indexed row): CANNOT READ
    for m, fakes in _CONTENT_FAKES.items():
        for order in ("before", "after"):
            for shape, (create, insert) in fakes.items():
                n = next(_R10_IDS)
                vt = f"CREATE VIRTUAL TABLE c USING {m}(body, content='')"
                row = f"INSERT INTO c(rowid, body) VALUES (3, 'see CON-{n}')"
                stmts = (create, insert, vt, row) if order == "before" else (vt, row, create, insert)
                out.append((f"contentless_{m}_fake_content_{shape}_{order}",
                            (f"contentless {m} and an ordinary table c_content ({shape}, created "
                             f"{order} it): listed as 'shadow' but holds no text of c: CANNOT READ"),
                            _sql(*stmts), {n: "cannot-read:c"}, {}))
    n = next(_R10_IDS)
    out.append(("contentless_fts5_delete_fake_content",
                "contentless_delete=1 fts5 and an ordinary c_content with the shadow layout: CANNOT READ",
                _sql("CREATE VIRTUAL TABLE c USING fts5(body, content='', contentless_delete=1)",
                     f"INSERT INTO c(rowid, body) VALUES (3, 'see CON-{n}')",
                     *_CONTENT_FAKES["fts5"]["shadow_null"]),
                {n: "cannot-read:c"}, {}))
    # F1(b): FTS4 compress= / uncompress=: the shadow table holds the text transformed, the id
    # exists only as the virtual table reads it back (second column: review RW9). FTS3 has no such
    # option (measured, sqlite 3.46.1): it makes columns named compress and uncompress, NULL in
    # every row; x_content holds the plain text (read there first) and those NULLs are proven
    # stored (columns 2 and 3: c2compress, c3uncompress), so x is read, never CANNOT READ.
    for m in ("fts3", "fts4"):
        for comp, unc in _COMPRESS:
            n = next(_R10_IDS)
            what = ("x_content holds transformed text, the id is read through x (column b)" if m == "fts4"
                    else "no compress option in fts3: two more columns, NULL and stored; x is read")
            out.append((f"{m}_compress_{comp}", f"{m}(a, b, compress={comp}, uncompress={unc}): {what}",
                        _sql(f"CREATE VIRTUAL TABLE x USING {m}(a, b, compress={comp}, uncompress={unc})",
                             f"INSERT INTO x(docid, a, b) VALUES (3, 'nothing here', 'see CON-{n}')"),
                        {n: "table:x" if m == "fts4" else "table:x_content"}, {}))
    # F1(c): contentless_unindexed=1 (sqlite >= 3.48): c_content holds only the UNINDEXED column;
    # its id is read there, the indexed column is not stored: CANNOT READ
    a, b = next(_R10_IDS), next(_R10_IDS)
    out.append(("contentless_unindexed_fts5", ("fts5(body, note UNINDEXED, content='', "
                "contentless_unindexed=1): the note is read from c_content, c is CANNOT READ"),
                _sql("CREATE VIRTUAL TABLE c USING fts5(body, note UNINDEXED, content='', "
                     "contentless_unindexed=1)",
                     f"INSERT INTO c(rowid, body, note) VALUES (3, 'see CON-{a}', 'see CON-{b}')"),
                {a: "cannot-read:c", b: "table:c_content"}, {"requires": _CONTENTLESS_UNINDEXED_SQLITE}))
    # every declared column is read (review RW9): external content on a view, the id in column b
    for m in ("fts4", "fts5"):
        idc = "docid" if m == "fts4" else "rowid"
        n = next(_R10_IDS)
        out.append((f"{m}_external_view_second_column", (f"external-content {m}(a, b) on a view, the "
                    "id only in column b: read through the virtual table"),
                    _sql("CREATE TABLE nums (n INTEGER)", f"INSERT INTO nums VALUES ({n})",
                         "CREATE VIEW vw AS SELECT rowid AS rowid, 'x' AS a, 'see CON-' || n AS b FROM nums",
                         f"CREATE VIRTUAL TABLE e USING {m}(a, b, content='vw')",
                         f"INSERT INTO e({idc}, a, b) SELECT rowid, a, b FROM vw"),
                    {n: "cannot-read:e"}, {"reason": "a full-text table whose index does not match the text it reads back"}))   # revision 13: views are off
    # a NULL that is stored is never over-blocked: FTS3, and a NULL in the FIRST column
    n = next(_R10_IDS)
    out.append(("stored_fts3_null_cell", "a stored fts3 table with a NULL cell: read, never CANNOT READ",
                _sql("CREATE VIRTUAL TABLE x USING fts3(a, b)",
                     f"INSERT INTO x(docid, a, b) VALUES (3, 'see CON-{n}', NULL)"),
                {n: "table:x_content"}, {}))
    for m in ("fts4", "fts5"):
        n = next(_R10_IDS)
        out.append((f"stored_{m}_null_first_cell", (f"a stored {m}(a, b) table with a NULL in column a: "
                    "read, never CANNOT READ"),
                    _sql(f"CREATE VIRTUAL TABLE x USING {m}(a, b)",
                         f"INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-{n}')"),
                    {n: "table:x_content"}, {}))
    # F5: a column name that is not UTF-8: that table CANNOT READ, every other table still read
    a, b = next(_R10_IDS), next(_R10_IDS)
    out.append(("column_name_bytes", ("an ordinary table whose column name is not UTF-8: CANNOT READ "
                "for that table only, no BLIND"),
                _ddl_column_bytes(a, b), {a: "table:notes", b: "cannot-read:notes2"}, {}))
    # F2: a symbolic link to the database file: its -wal and -journal are next to the TARGET (sqlite
    # resolves the link before it names them); a link committed in a tree is BLIND (unchanged)
    n = next(_R10_IDS)
    out.append(("symlink_wal_only", ("a symbolic link to the copy, a row only in the -wal next to its "
                "target (written through the link): read"),
                _steps(_linkify, _writer(_WAL_WRITER, f"CON-{n}"), _link_parts_at_target(f"CON-{n}", "-wal")),
                {n: "items"}, {"blind": ("tree",)}))
    n = next(_R10_IDS)
    out.append(("symlink_hot_journal", ("a symbolic link to the copy, a hot -journal next to its target "
                "(written through the link): rolled back, the committed row read"),
                _steps(_linkify, _sql(f"INSERT INTO items VALUES ('CON-{n}', 'committed', 't', 'Issues')"),
                       _writer(_JOURNAL_WRITER, f"CON-{n}"), _link_parts_at_target(f"CON-{n}", "-journal")),
                {n: "items"}, {"blind": ("tree",)}))
    # F1, no rowid: an FTS5 table NAMED rowid returns its hidden table-name column for 'rowid', the
    # same value for every row (measured, sqlite 3.46.1 and 3.53.1). A stored NULL is still proven
    # (read); an external content NULL beside a fake rowid_content is still CANNOT READ, also when
    # another row holds text in that column (rows matched by 'rowid' would collapse into one)
    n = next(_R10_IDS)
    out.append(("stored_fts5_table_named_rowid", ("a stored fts5 table named rowid, a NULL in column a "
                "of one row and text in another: read, never CANNOT READ"),
                _sql('CREATE VIRTUAL TABLE "rowid" USING fts5(a, b)',
                     f"INSERT INTO \"rowid\"(a, b) VALUES (NULL, 'see CON-{n}')",
                     "INSERT INTO \"rowid\"(a, b) VALUES ('x', 'y')"),
                {n: "table:rowid_content"}, {}))
    n = next(_R10_IDS)
    out.append(("external_fts5_table_named_rowid_null", ("external-content fts5 named rowid on an ordinary "
                "table, a NULL in column a of row 1 and text in row 2, an ordinary rowid_content(id, c0, c1): "
                "the NULL is not proven stored, CANNOT READ (rows matched by 'rowid' would collapse into one)"),
                _sql("CREATE TABLE nums (a TEXT, b TEXT)", "INSERT INTO nums VALUES (NULL, 'one')",
                     "INSERT INTO nums VALUES ('x', 'two')",
                     "CREATE TABLE rowid_content (id INTEGER PRIMARY KEY, c0, c1)",
                     "INSERT INTO rowid_content VALUES (1, NULL, NULL)",
                     'CREATE VIRTUAL TABLE "rowid" USING fts5(a, b, content=\'nums\')',
                     'INSERT INTO "rowid"(a, b) SELECT a, b FROM nums ORDER BY rowid'),
                {n: "cannot-read:rowid"},
                {"reason": "a full-text table that returns NULL text for an indexed row"}))
    return out


# ---- Revision 12 (review r7 of revision 11, NO-GO; the same class a second time). The class: ANY
# state the tool executes or trusts from inside the database under inspection can make an id read
# as free. Its members (findings doc docs/findings/id_allocator_convergence_round12.md, enumeration
# table) each get a rule here or a test in Round12Test. Appended after the revision-11 rules so the
# ids above do not move. The reasons below are the tool's texts (asserted as prefixes).

_R12_STORED_NULL_REASON = "a full-text table that returns NULL text for an indexed row"
_R12_TRIGGER_REASON = "a full-text table whose shadow table carries a trigger"
_R12_NOT_INERT_REASON = "a full-text table whose NULL text cannot be proven stored on this connection"
_R12_ROWS_CHANGED_REASON = "a full-text table whose rows changed while its NULL text was proven stored"
_R12_INTEGRITY_REASON = "a table that fails sqlite's integrity check ("

_R12_CONTENTLESS = {   # module -> (CREATE of contentless c, INSERT of its one row with the id)
    "fts5": ("CREATE VIRTUAL TABLE c USING fts5(body, content='')",
             "INSERT INTO c(rowid, body) VALUES (3, 'see CON-{n}')"),
    "fts4": ("CREATE VIRTUAL TABLE c USING fts4(body, content='')",
             "INSERT INTO c(docid, body) VALUES (3, 'see CON-{n}')"),
}
_R12_DECOYS = {
    # module -> attack -> statements after c exists. "table": an ordinary c_content (shadow layout, a
    # NULL cell) whose AFTER UPDATE trigger empties c (reviewer case C); "view": a view c_content
    # whose INSTEAD OF UPDATE trigger empties c (reviewer case D). FTS4 has no 'delete-all': its
    # triggers only change the decoy (FTS4 contentless never reaches the proof, measured: R1).
    "fts5": {"table": ("CREATE TABLE c_content (id INTEGER PRIMARY KEY, c0 TEXT)",
                       "INSERT INTO c_content VALUES (3, NULL)",
                       "CREATE TRIGGER t AFTER UPDATE ON c_content BEGIN "
                       "INSERT INTO c(c) VALUES ('delete-all'); END"),
             "view": ("CREATE TABLE seed (v TEXT)", "INSERT INTO seed VALUES (NULL)",
                      "CREATE VIEW c_content AS SELECT v AS c0 FROM seed",
                      "CREATE TRIGGER t INSTEAD OF UPDATE ON c_content BEGIN "
                      "INSERT INTO c(c) VALUES ('delete-all'); END")},
    "fts4": {"table": ("CREATE TABLE c_content (docid INTEGER PRIMARY KEY, c0body TEXT)",
                       "INSERT INTO c_content VALUES (3, NULL)",
                       "CREATE TRIGGER t AFTER UPDATE ON c_content BEGIN DELETE FROM c_content; END"),
             "view": ("CREATE TABLE seed (v TEXT)", "INSERT INTO seed VALUES (NULL)",
                      "CREATE VIEW c_content AS SELECT v AS c0body FROM seed",
                      "CREATE TRIGGER t INSTEAD OF UPDATE ON c_content BEGIN DELETE FROM seed; END")},
}
_R12_RAISE = "CREATE TRIGGER r BEFORE UPDATE ON x_content BEGIN SELECT RAISE(ABORT, 'no proof'); END"


def _hidden(path, needle, query, btree_damaged, table=None):
    """The precondition of every forge below: `query` no longer returns `needle`, the file's raw
    bytes still hold it (control needle: the row is in the file), the whole-file b-tree check
    reports page damage exactly when `btree_damaged` (its row starts with '*** in database '), and,
    when `table` is given, the per-table check of that table passes (it cannot see the forge)."""
    con = sqlite3.connect(path)
    try:
        hidden = needle not in repr(con.execute(query).fetchall())
        whole = con.execute("PRAGMA integrity_check").fetchall()
        per_table = con.execute(f'PRAGMA integrity_check("{table}")').fetchall() if table else [("ok",)]
    finally:
        con.close()
    with open(path, "rb") as fh:
        in_file = needle.encode() in fh.read()
    damaged = any(str(r[0]).startswith("*** in database ") for r in whole)
    if not (hidden and in_file and damaged == btree_damaged and per_table == [("ok",)]):
        raise AssertionError(f"precondition: {query} hides {needle} ({hidden}), the file holds it "
                             f"({in_file}), b-tree damage {damaged} (want {btree_damaged}), per-table "
                             f"{per_table}")


def _point_index(index, at_index, needle, query):
    """Point the root page of `index` at the b-tree of `at_index` (a forged schema row; the index's
    own pages are left unused, so the whole-file b-tree check sees it), then check _hidden."""
    def setup(path):
        con = sqlite3.connect(path)
        root = con.execute("SELECT rootpage FROM sqlite_schema WHERE name = ?", (at_index,)).fetchone()[0]
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_schema SET rootpage = ? WHERE name = ?", (root, index))
        con.commit()
        con.close()
        _hidden(path, needle, query, btree_damaged=True)
    return setup


def _unpartial_index(index, full_sql, needle, query):
    """A forged covering index WITHOUT page damage (revision 12): `index` was created PARTIAL, so it
    leaves out the row that holds `needle`; its schema row is rewritten to `full_sql`, and the
    planner then reads it as a full covering index. Only the per-table check can see it (measured,
    sqlite 3.46.1 and 3.53.1: 'wrong # of entries in index', no b-tree row); checked by _hidden."""
    def setup(path):
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_schema SET sql = ? WHERE name = ?", (full_sql, index))
        con.commit()
        con.close()
        _hidden(path, needle, query, btree_damaged=False)
    return setup


def _point_table(table, at_table, drop_at, needle):
    """Point the root page of `table` at the b-tree of `at_table` (a forged schema row). With
    `drop_at` the schema row of `at_table` is deleted too, so no root page is shared and only the
    unused page of `table` is left (measured: 'Page N: never used'). The per-table check of `table`
    passes in both cases; the whole-file b-tree check reports it; checked by _hidden."""
    def setup(path):
        con = sqlite3.connect(path)
        root = con.execute("SELECT rootpage FROM sqlite_schema WHERE name = ?", (at_table,)).fetchone()[0]
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_schema SET rootpage = ? WHERE name = ?", (root, table))
        if drop_at:
            con.execute("DELETE FROM sqlite_schema WHERE name = ?", (at_table,))
        con.commit()
        con.close()
        _hidden(path, needle, f"SELECT * FROM {table}", btree_damaged=True, table=table)
    return setup


def _utf16_copy(n):
    """Rewrite the copy as a UTF-16le database (same items rows) with notes holding CON-n."""
    def setup(path):
        con = sqlite3.connect(path)
        rows = con.execute("SELECT atm_id, title, created_at, current_location FROM items").fetchall()
        con.close()
        os.unlink(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA encoding = 'UTF-16le'")
        con.execute("CREATE TABLE items (atm_id TEXT NOT NULL, title TEXT NOT NULL, created_at TEXT, "
                    "current_location TEXT)")
        con.executemany("INSERT INTO items VALUES (?, ?, ?, ?)", rows)
        con.execute("CREATE TABLE notes (v TEXT)")
        con.execute("INSERT INTO notes VALUES (?)", (f"see CON-{n}",))
        con.commit()
        enc = con.execute("PRAGMA encoding").fetchone()[0]
        con.close()
        if enc != "UTF-16le":
            raise AssertionError(f"precondition: the copy is UTF-16le, not {enc}")
    return setup


def _forged_collation(n):
    """notes(v) whose schema row names a collation sqlite does not have (a forged schema row)."""
    def setup(path):
        _sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}')")(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_schema SET sql = 'CREATE TABLE notes (v TEXT COLLATE no_such_collation)' "
                    "WHERE name = 'notes'")
        con.commit()
        con.close()
    return setup


def _forged_schema_code(table_sql, index_sql, n):
    """notes(v) holding CON-n, then forged schema rows: the table's CREATE text set to `table_sql`
    and, when given, an index nx on notes(v) whose CREATE text is set to `index_sql` (code naming a
    function or a collation sqlite lacks). Precondition (measured, sqlite 3.46.1 and 3.53.1): the
    whole-file check RAISES, a plain SELECT still returns the id (the row is not hidden: the
    tool over-blocks) and the raw bytes hold it (control needle)."""
    def setup(path):
        _sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}')",
             *(["CREATE INDEX nx ON notes(v)"] if index_sql else []))(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        if table_sql:
            con.execute("UPDATE sqlite_schema SET sql = ? WHERE name = 'notes'", (table_sql,))
        if index_sql:
            con.execute("UPDATE sqlite_schema SET sql = ? WHERE name = 'nx'", (index_sql,))
        con.commit()
        con.close()
        con = sqlite3.connect(path)
        try:
            try:
                whole = con.execute("PRAGMA integrity_check").fetchall()
            except sqlite3.Error as e:
                whole = f"raised: {e}"
            read = con.execute("SELECT v FROM notes").fetchall()
        finally:
            con.close()
        with open(path, "rb") as fh:
            in_file = f"CON-{n}".encode() in fh.read()
        if not (isinstance(whole, str) and read == [(f"see CON-{n}",)] and in_file):
            raise AssertionError(f"precondition: whole-file check {whole!r}, SELECT {read!r}, file holds "
                                 f"the id {in_file}")
    return setup


def _runtime_error_column(n):
    """notes(v, w, g) holding CON-n in w, with a row whose VIRTUAL generated column g raises when it
    is read: the table is written with g AS (v), then g's stored expression is rewritten to abs(v)
    (writable_schema; a VIRTUAL column takes no storage, so the records are unchanged; the INSERT
    itself evaluates g, measured: 'integer overflow' on INSERT). Precondition (measured, sqlite
    3.46.1 and 3.53.1, probe runtimeerr): the whole-file and the per-table check say ok, SELECT *
    raises 'integer overflow', and the raw bytes hold the id (control needle)."""
    def setup(path):
        _sql("CREATE TABLE notes (v INTEGER, w TEXT, g GENERATED ALWAYS AS (v) VIRTUAL)",
             f"INSERT INTO notes (v, w) VALUES (-9223372036854775808, 'see CON-{n}')")(path)
        con = sqlite3.connect(path)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("UPDATE sqlite_schema SET sql = replace(sql, 'AS (v)', 'AS (abs(v))') WHERE name = 'notes'")
        con.commit()
        con.close()
        con = sqlite3.connect(path)
        try:
            whole = con.execute("PRAGMA integrity_check").fetchall()
            table = con.execute('PRAGMA integrity_check("notes")').fetchall()
            try:
                read = con.execute("SELECT * FROM notes").fetchall()
            except sqlite3.Error as e:
                read = f"raised: {e}"
        finally:
            con.close()
        with open(path, "rb") as fh:
            in_file = f"CON-{n}".encode() in fh.read()
        if not (whole == [("ok",)] and table == [("ok",)] and read == "raised: integer overflow" and in_file):
            raise AssertionError(f"precondition: whole-file check {whole!r}, per-table check {table!r}, "
                                 f"SELECT {read!r}, file holds the id {in_file}")
    return setup


_ALL_SOURCES = tuple(k for k, _ in DB_COPY_SOURCES)


def _r12_rules():
    out = []
    # N1: a contentless table and a decoy c_content (table or view) whose trigger empties the table
    # when the proof writes the decoy. Never 'free': CANNOT READ (FTS5: the trigger reason)
    for m, attacks in _R12_DECOYS.items():
        create, row = _R12_CONTENTLESS[m]
        for attack, stmts in attacks.items():
            n = next(_R10_IDS)
            opts = {"reason": _R12_TRIGGER_REASON} if m == "fts5" else {}
            out.append((f"contentless_{m}_trigger_decoy_{attack}",
                        (f"contentless {m} and a decoy c_content ({attack}) whose trigger empties c when "
                         "the proof writes the decoy: CANNOT READ, never 'free'"),
                        _sql(create, row.format(n=n), *stmts), {n: "cannot-read:c"}, opts))
    # N1: a BEFORE UPDATE RAISE on the REAL shadow table of a stored table with a NULL cell: the
    # table is CANNOT READ (a trigger on its shadow table), its text is still read from x_content
    for m, idc in (("fts5", "rowid"), ("fts4", "docid")):
        n = next(_R10_IDS)
        out.append((f"stored_{m}_null_raise_trigger", (f"a stored {m}(a, b) with a NULL cell and a BEFORE "
                    "UPDATE RAISE trigger on x_content: x CANNOT READ, its id read from x_content"),
                    _sql(f"CREATE VIRTUAL TABLE x USING {m}(a, b)",
                         f"INSERT INTO x({idc}, a, b) VALUES (3, NULL, 'see CON-{n}')", _R12_RAISE),
                    {n: "table:x_content"}, {"unreadable": ("x",)}))
    # N3: the proof write FAILS (a view c_content with no trigger; a CHECK that refuses the text): the
    # NULL is not proven stored, CANNOT READ (review r7 mutant RR46: a failed proof taken as a proof)
    create, row = _R12_CONTENTLESS["fts5"]
    for shape, stmts in (("view", ("CREATE TABLE seed (v TEXT)", "INSERT INTO seed VALUES (NULL)",
                                   "CREATE VIEW c_content AS SELECT v AS c0 FROM seed")),
                         ("check", ("CREATE TABLE c_content (id INTEGER PRIMARY KEY, c0 TEXT CHECK (c0 IS NULL))",
                                    "INSERT INTO c_content VALUES (3, NULL)"))):
        n = next(_R10_IDS)
        out.append((f"contentless_fts5_decoy_{shape}_proof_fails", (f"contentless fts5 and a decoy "
                    f"c_content ({shape}) that the proof cannot write: CANNOT READ"),
                    _sql(create, row.format(n=n), *stmts), {n: "cannot-read:c"},
                    {"reason": _R12_STORED_NULL_REASON}))
    # N4: a readable external-content table e and an ORDINARY table e_content (listed as 'shadow')
    # holding an id: e_content is read like any table (review r7 mutant RR13: 'shadow' not read)
    n = next(_R10_IDS)
    out.append(("external_fts5_decoy_content_table", ("external-content fts5 e (readable) and an "
                "ordinary e_content holding an id: the id is read from e_content"),
                _sql("CREATE TABLE t (body TEXT)", "INSERT INTO t VALUES ('plain words')",
                     "CREATE VIRTUAL TABLE e USING fts5(body, content='t')",
                     "INSERT INTO e(rowid, body) SELECT rowid, body FROM t",
                     "CREATE TABLE e_content (note TEXT)", f"INSERT INTO e_content VALUES ('see CON-{n}')"),
                {n: "table:e_content"}, 0))
    # planner statistics + a forged covering index (a PARTIAL index whose schema row is rewritten to a
    # full one, so no page is damaged): the planner reads the index, which lacks the row. Only
    # sqlite's per-table integrity check sees it (the whole-file b-tree check does not)
    n = next(_R10_IDS)
    out.append(("forged_covering_index_rowid", ("a rowid table whose covering index is forged to lack "
                "a row (planner statistics pick it): CANNOT READ, never 'free'"),
                _steps(_sql("CREATE TABLE notes (a TEXT, b TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}', 'x')",
                            "INSERT INTO notes VALUES ('y', 'x')",
                            "CREATE INDEX notes_ab ON notes(a, b) WHERE a NOT LIKE 'see CON-%'", "ANALYZE",
                            "UPDATE sqlite_stat1 SET stat = '2 1 1 sz=1' WHERE idx = 'notes_ab'",
                            "INSERT INTO sqlite_stat1(tbl, idx, stat) VALUES ('notes', NULL, '2 sz=250')"),
                       _unpartial_index("notes_ab", "CREATE INDEX notes_ab ON notes(a, b)", f"CON-{n}",
                                        "SELECT * FROM notes")),
                {n: "cannot-read:notes"}, {"reason": _R12_INTEGRITY_REASON}))
    n = next(_R10_IDS)
    out.append(("forged_covering_index_without_rowid", ("a WITHOUT ROWID table whose covering index is "
                "forged to lack a row (NOT INDEXED does not help here, measured): CANNOT READ"),
                _steps(_sql("CREATE TABLE notes (k TEXT PRIMARY KEY, a TEXT, b TEXT) WITHOUT ROWID",
                            f"INSERT INTO notes VALUES ('k1', 'see CON-{n}', 'x')",
                            "INSERT INTO notes VALUES ('k2', 'y', 'x')",
                            "CREATE INDEX notes_ab ON notes(a, b) WHERE a NOT LIKE 'see CON-%'", "ANALYZE",
                            "UPDATE sqlite_stat1 SET stat = '2 1 1 sz=1' WHERE idx = 'notes_ab'",
                            "UPDATE sqlite_stat1 SET stat = '2 1 sz=250' WHERE idx = 'notes'"),
                       _unpartial_index("notes_ab", "CREATE INDEX notes_ab ON notes(a, b)", f"CON-{n}",
                                        "SELECT * FROM notes")),
                {n: "cannot-read:notes"}, {"reason": _R12_INTEGRITY_REASON}))
    n = next(_R10_IDS)
    out.append(("forged_covering_index_items", ("items whose covering index is forged to lack a row: "
                "the copy is BLIND (its ids cannot be trusted), never 'free'"),
                _steps(_sql(f"INSERT INTO items VALUES ('CON-{n}', 'hidden by an index', 't', 'Issues')",
                            "CREATE INDEX items_all ON items(atm_id, title, created_at, current_location) "
                            f"WHERE atm_id <> 'CON-{n}'",
                            "ANALYZE", "UPDATE sqlite_stat1 SET stat = '9 1 1 1 1 sz=1' WHERE idx = 'items_all'",
                            "INSERT INTO sqlite_stat1(tbl, idx, stat) VALUES ('items', NULL, '9 sz=250')"),
                       _unpartial_index("items_all",
                                        "CREATE INDEX items_all ON items(atm_id, title, created_at, current_location)",
                                        f"CON-{n}", "SELECT atm_id, title, created_at FROM items")),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    # page damage that no per-table check sees (revision 12): an index or a table whose root page is
    # pointed at another b-tree, and a table pointed at an empty b-tree with its own page left unused.
    # The whole-file b-tree check sees all three: the copy is BLIND
    n = next(_R10_IDS)
    out.append(("forged_covering_index_shared_page", ("a covering index whose root page is pointed at "
                "another index's b-tree (its own pages unused): BLIND, never 'free'"),
                _steps(_sql("CREATE TABLE notes (a TEXT, b TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}', 'x')",
                            "INSERT INTO notes VALUES ('y', 'x')", "CREATE TABLE decoy (a TEXT, b TEXT)",
                            "INSERT INTO decoy VALUES ('y', 'x')", "CREATE INDEX notes_ab ON notes(a, b)",
                            "CREATE INDEX decoy_ab ON decoy(a, b)", "ANALYZE",
                            "UPDATE sqlite_stat1 SET stat = '2 1 1 sz=1' WHERE idx = 'notes_ab'",
                            "INSERT INTO sqlite_stat1(tbl, idx, stat) VALUES ('notes', NULL, '2 sz=250')"),
                       _point_index("notes_ab", "decoy_ab", f"CON-{n}", "SELECT * FROM notes")),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("forged_table_root_shared", ("a table whose root page is pointed at another table's "
                "b-tree (the per-table check passes, measured): BLIND, never 'free'"),
                _steps(_sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}')",
                            "CREATE TABLE other (v TEXT)", "INSERT INTO other VALUES ('x')"),
                       _point_table("notes", "other", False, f"CON-{n}")),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("forged_table_root_orphan", ("a table whose root page is pointed at an empty b-tree whose "
                "schema row is deleted (no root page shared; its own page unused): BLIND"),
                _steps(_sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('see CON-{n}')",
                            "CREATE TABLE empty (v TEXT)"),
                       _point_table("notes", "empty", True, f"CON-{n}")),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    # items must be ONE ordinary table: a view (its rows come from SQL in the database), a virtual
    # table, or an atm_id that is a generated column is BLIND
    n = next(_R10_IDS)
    out.append(("items_is_a_view", "items is a view over another table: BLIND, never read through it",
                _sql("ALTER TABLE items RENAME TO items_real", "CREATE VIEW items AS SELECT * FROM items_real",
                     f"INSERT INTO items_real VALUES ('CON-{n}', 'behind a view', 't', 'Issues')"),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    # the catalogue lists the name as written ('Items'); sqlite reads it for items (measured, both
    # builds: a name match without COLLATE NOCASE finds nothing, and the integrity check of a view
    # says ok)
    n = next(_R10_IDS)
    out.append(("items_is_a_view_other_case", "items is a view named Items (other letter case): BLIND",
                _sql("ALTER TABLE items RENAME TO items_real", "CREATE VIEW Items AS SELECT * FROM items_real",
                     f"INSERT INTO items_real VALUES ('CON-{n}', 'behind a view', 't', 'Issues')"),
                {n: "items"}, {"blind": _ALL_SOURCES, "blind_reason": "items is not one ordinary table"}))
    n = next(_R10_IDS)
    out.append(("items_is_fts5", "items is a full-text (virtual) table: BLIND",
                _sql("ALTER TABLE items RENAME TO old_items",
                     "CREATE VIRTUAL TABLE items USING fts5(atm_id, title, created_at, current_location)",
                     "INSERT INTO items SELECT * FROM old_items", "DROP TABLE old_items",
                     f"INSERT INTO items VALUES ('CON-{n}', 'in a full-text table', 't', 'Issues')"),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("items_generated_atm_id", "items.atm_id is a generated column: BLIND (unchanged)",
                _sql("ALTER TABLE items RENAME TO old_items",
                     "CREATE TABLE items (n INTEGER, atm_id TEXT GENERATED ALWAYS AS ('CON-' || n) VIRTUAL, "
                     "title TEXT, created_at TEXT, current_location TEXT)",
                     f"INSERT INTO items(n, title, created_at, current_location) VALUES ({n}, 'gen', 't', 'Issues')",
                     "DROP TABLE old_items"),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    # values a reader computes or decodes are read: a generated column of another table, a column
    # whose collation sqlite does not have (forged), a UTF-16 database (text read back as UTF-8)
    n = next(_R10_IDS)
    out.append(("generated_column_other_table", "a VIRTUAL generated column of another table is read",
                _sql("CREATE TABLE notes (n INTEGER, v TEXT GENERATED ALWAYS AS ('see CON-' || n) VIRTUAL)",
                     f"INSERT INTO notes(n) VALUES ({n})"),
                {n: "table:notes"}, 0))
    n = next(_R10_IDS)
    out.append(("forged_unknown_collation", "a table whose column names a collation sqlite lacks is read",
                _forged_collation(n), {n: "table:notes"}, 0))
    n = next(_R10_IDS)
    out.append(("utf16_database", "a UTF-16le database: its text is read (sqlite returns it as UTF-8)",
                _utf16_copy(n), {n: "table:notes"}, 0))
    # schema code that names a function or a collation sqlite lacks: the whole-file b-tree check
    # cannot run, so a forged root page beside it could not be seen. The copy is BLIND (it
    # over-blocks: the row itself is readable; guide, 'Limits')
    n = next(_R10_IDS)
    out.append(("user_function_in_check", ("a table whose CHECK names a function sqlite lacks: the "
                "whole-file b-tree check cannot run, the copy is BLIND, never 'free'"),
                _forged_schema_code("CREATE TABLE notes (v TEXT CHECK (no_such_fn(v) IS NOT NULL))", None, n),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("unknown_collation_in_index", ("an index whose column names a collation sqlite lacks: "
                "the whole-file b-tree check cannot run, the copy is BLIND, never 'free'"),
                _forged_schema_code(None, "CREATE INDEX nx ON notes(v COLLATE no_such_collation)", n),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    # the other shapes of schema code that can name a function (measured, both builds: fnshapes):
    # a VIRTUAL generated column, an index on an expression, a partial index's WHERE
    n = next(_R10_IDS)
    out.append(("user_function_in_generated_column", ("a table whose VIRTUAL generated column calls a "
                "function sqlite lacks: the whole-file b-tree check cannot run, the copy is BLIND, never 'free'"),
                _forged_schema_code("CREATE TABLE notes (v TEXT, g TEXT GENERATED ALWAYS AS (no_such_fn(v)) VIRTUAL)",
                                    None, n),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("user_function_in_index_expression", ("an index on an expression that calls a function "
                "sqlite lacks: the whole-file b-tree check cannot run, the copy is BLIND, never 'free'"),
                _forged_schema_code(None, "CREATE INDEX nx ON notes(no_such_fn(v))", n),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    n = next(_R10_IDS)
    out.append(("user_function_in_partial_index", ("a partial index whose WHERE calls a function sqlite "
                "lacks: the whole-file b-tree check cannot run, the copy is BLIND, never 'free'"),
                _forged_schema_code(None, "CREATE INDEX nx ON notes(v) WHERE no_such_fn(v) IS NOT NULL", n),
                {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    # schema code that raises only at RUN time (a built-in function, abs() of the smallest integer):
    # both integrity checks pass and the read itself raises (measured, both builds: runtimeerr). The
    # copy is BLIND through read_db's read handler, never 'free' (the named mutation run of revision
    # 12 found that handler untested: M4 survived, the 'not a database' fixture is BLIND earlier now)
    n = next(_R10_IDS)
    out.append(("runtime_error_in_generated_column", ("a table whose VIRTUAL generated column raises when "
                "read (abs() overflow; both integrity checks pass): the read fails, the copy is BLIND, never 'free'"),
                _runtime_error_column(n), {n: "table:notes"}, {"blind": _ALL_SOURCES}))
    return out


DB_READ_RULES = (DB_READ_RULES + tuple(_r10_store_rules()) + tuple(_r10_fts_rules())
                 + tuple(_r10_late_rules()) + tuple(_r11_rules()) + tuple(_r12_rules()))


# ---- Revision 13 (review r8 of revision 12, NO-GO). The class, one level up from revision 12: ANYTHING
# the tool asks of, or executes from inside, the database under inspection (a name it resolves, a view
# it reads through, a function a schema expression calls) can be forged, shadowed or made
# state-dependent so that an id reads as free. Revision 12 closed the code the tool WRITES through; this
# revision closes what it NAMES (F1: pragma_* table-valued functions are resolved to a real table or
# view of that name first) and what it READS THROUGH (F2: a view is SQL stored in the database, and
# changes() & co. make it return other text on the second read). Appended after the revision-12 rules
# so the ids above do not move (findings doc ..._round13.md, enumeration table).

_R13_IDS = iter(range(1100, 1400))
_R13_VIEW_REASON = "a full-text table whose index does not match the text it reads back ("
_R13_NULL_REASON = "a full-text table that returns NULL text for an indexed row"


def _chars(text):
    """SQL char(...) for `text`: the text is not in the schema, so only a read of the table finds it."""
    return "char(" + ",".join(str(ord(c)) for c in text) + ")"


def _r13_shadow_rules():
    out = []
    names = ("pragma_table_list", "PRAGMA_Table_List", "pragma_table_xinfo", "pragma_table_info",
             "pragma_integrity_check", "pragma_foreign_keys", "pragma_index_list")
    for name in names:
        for kind in ("table", "view"):
            n = next(_R13_IDS)
            if name.lower() == "pragma_table_list":
                cols = "schema TEXT, name TEXT, type TEXT, ncol INT, wr INT, strict INT"
                row = "'main', 'items', 'table', 4, 0, 0"
                body = "SELECT 'main' AS schema, 'items' AS name, 'table' AS type, 4 AS ncol, 0 AS wr, 0 AS strict"
            else:
                cols, row, body = "v TEXT", "'items'", "SELECT 'items' AS v"
            make = (f"CREATE TABLE {name} ({cols})", f"INSERT INTO {name} VALUES ({row})") if kind == "table" \
                else (f"CREATE VIEW {name} AS {body}",)
            out.append((f"r13_shadow_{name.lower() if name == name.lower() else 'upper_' + name.lower()}_{kind}",
                        (f"a {kind} named {name} (sqlite resolves a table or view of that name before its "
                         "own pragma function): the tool never asks the database for its table list through "
                         "that name; the id in notes is found"),
                        _sql("CREATE TABLE notes (v TEXT)", f"INSERT INTO notes VALUES ('CON-{n} assigned to the new item')",
                             *make),
                        {n: "table:notes"}, {}))
    return out


def _r13_view_rules():
    """F2: external content = a view. The index is built while the view returns the id; the view is then
    replaced by one that returns the id only while a connection-state function says 'fresh' (the reviewer's
    attack): sqlite's integrity check, run first on a fresh connection, sees the id, the read after the
    rolled-back check sees other text (measured, sqlite 3.46.1 and 3.53.1). A view is SQL stored in the
    database; the reader switches views off (SQLITE_DBCONFIG_ENABLE_VIEW) and the table is CANNOT READ."""
    out = []
    for m in ("fts5", "fts4"):
        for key, cond in (("changes_zero", "changes() = 0"), ("total_changes_zero", "total_changes() = 0"),
                          ("changes_not_one", "changes() <> 1")):
            n = next(_R13_IDS)
            text = _chars(f"see CON-{n}")
            out.append((f"r13_view_content_{m}_{key}",
                        (f"{m} with external content = a view that returns the id only while {cond}: sqlite is "
                         "not asked to read through a view; CANNOT READ, never 'free'"),
                        _steps(_sql("CREATE TABLE base (id INTEGER PRIMARY KEY, x)", "INSERT INTO base VALUES (1, 1)",
                                    f"CREATE VIEW v AS SELECT id AS rowid, {text} AS body FROM base",
                                    f"CREATE VIRTUAL TABLE c USING {m}(body, content='v')"),
                               _sql("INSERT INTO c(c) VALUES ('rebuild')"),
                               _sql("DROP VIEW v",
                                    f"CREATE VIEW v AS SELECT id AS rowid, CASE WHEN {cond} THEN {text} "
                                    "ELSE 'zzz' END AS body FROM base")),
                        {n: "cannot-read:c"}, {"reason": _R13_VIEW_REASON}))
    return out


def _r13_unindexed_rules():
    """F3: contentless_unindexed=1 (sqlite >= 3.48): the UNINDEXED columns are stored, the indexed ones are
    not. A stored NULL in an UNINDEXED column that comes BEFORE an indexed column must not end the check of
    the later columns (mutant X8: a break after the first proven NULL column)."""
    out = []
    layouts = (("unindexed_first", "note UNINDEXED, body", "(rowid, note, body)", "(3, NULL, 'see CON-{n}')"),
               ("two_unindexed_first", "n1 UNINDEXED, n2 UNINDEXED, body", "(rowid, n1, n2, body)",
                "(3, NULL, NULL, 'see CON-{n}')"),
               ("unindexed_between", "a, n1 UNINDEXED, b", "(rowid, a, n1, b)", "(3, 'x', NULL, 'see CON-{n}')"),
               ("unindexed_then_indexed_pair", "n1 UNINDEXED, a, n2 UNINDEXED, b", "(rowid, n1, a, n2, b)",
                "(3, NULL, 'x', NULL, 'see CON-{n}')"),
               ("unindexed_last", "body, note UNINDEXED", "(rowid, body, note)", "(3, 'see CON-{n}', NULL)"))
    for key, cols, names, values in layouts:
        n = next(_R13_IDS)
        out.append((f"r13_contentless_unindexed_{key}",
                    (f"fts5({cols}, content='', contentless_unindexed=1) with a stored NULL in an UNINDEXED "
                     "column and the id in an indexed column: every NULL column is judged, CANNOT READ"),
                    _sql(f"CREATE VIRTUAL TABLE c USING fts5({cols}, content='', contentless_unindexed=1)",
                         f"INSERT INTO c{names} VALUES {values.format(n=n)}"),
                    {n: "cannot-read:c"}, {"reason": _R13_NULL_REASON, "requires": _CONTENTLESS_UNINDEXED_SQLITE}))
    return out


def _index_page_forge(n):
    """A forged covering index with RIGHT counts (review r8 F7): the index page of notes_ab holds 'XXX-n'
    where the table holds 'CON-n'. A query that reads the covering index hides the id; quick_check only
    counts entries and says ok, integrity_check compares them and says 'row 1 missing from index'."""
    def setup(path):
        con = sqlite3.connect(path)
        con.execute("CREATE TABLE notes (a TEXT, b TEXT)")
        con.execute(f"INSERT INTO notes VALUES ('see CON-{n}', 'x')")
        con.execute("INSERT INTO notes VALUES ('y', 'x')")
        con.execute("CREATE INDEX notes_ab ON notes(a, b)")
        con.execute("ANALYZE")   # planner statistics that make the planner prefer the covering index
        con.execute("UPDATE sqlite_stat1 SET stat = '2 1 1 sz=1' WHERE idx = 'notes_ab'")
        con.execute("INSERT INTO sqlite_stat1(tbl, idx, stat) VALUES ('notes', NULL, '2 sz=250')")
        con.commit()
        ps = con.execute("PRAGMA page_size").fetchone()[0]
        root = con.execute("SELECT rootpage FROM sqlite_schema WHERE name = 'notes_ab'").fetchone()[0]
        con.close()
        with open(path, "rb") as fh:
            data = bytearray(fh.read())
        lo, hi = (root - 1) * ps, root * ps
        page = bytes(data[lo:hi])
        needle = f"CON-{n}".encode()
        if page.count(needle) != 1:
            raise AssertionError("precondition: the index page holds the id once")
        data[lo:hi] = page.replace(needle, f"XXX-{n}".encode())
        with open(path, "wb") as fh:
            fh.write(data)
        con = sqlite3.connect(path)
        try:
            quick = con.execute("PRAGMA quick_check").fetchall()
            full = con.execute("PRAGMA integrity_check").fetchall()
            hidden = needle.decode() not in repr(con.execute("SELECT * FROM notes").fetchall())
        finally:
            con.close()
        with open(path, "rb") as fh:
            in_file = needle in fh.read()
        if not (quick == [("ok",)] and any("missing from index" in str(r[0]) for r in full)
                and not any(str(r[0]).startswith("*** in database ") for r in full) and hidden and in_file):
            raise AssertionError(f"precondition: quick_check {quick!r}, integrity_check {full!r}, "
                                 f"hidden {hidden}, in file {in_file}")
    return setup


def _r13_rules():
    out = _r13_shadow_rules() + _r13_view_rules() + _r13_unindexed_rules()
    n = next(_R13_IDS)
    out.append(("r13_forged_index_right_counts", ("an index whose page holds other text than its table, with "
                "the right number of entries (quick_check says ok, integrity_check does not): notes is CANNOT "
                "READ, never read through the index"),
                _index_page_forge(n), {n: "cannot-read:notes"}, {"reason": _R12_INTEGRITY_REASON}))
    n = next(_R13_IDS)
    out.append(("r13_shadow_catalogue_items_kind", ("items is a view and a table named pragma_table_list says it "
                "is a table: BLIND all the same (the kind comes from PRAGMA main.table_list, never from a name "
                "the database can supply)"),
                _sql("ALTER TABLE items RENAME TO items_real", "CREATE VIEW items AS SELECT * FROM items_real",
                     f"INSERT INTO items_real VALUES ('CON-{n}', 'behind a view', 't', 'Issues')",
                     "CREATE TABLE pragma_table_list (schema TEXT, name TEXT, type TEXT)",
                     "INSERT INTO pragma_table_list VALUES ('main', 'items', 'table')"),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    n = next(_R13_IDS)
    out.append(("r13_shadow_catalogue_items_fts5", ("items is a full-text table and a table named "
                "pragma_table_list says it is an ordinary table: BLIND all the same (a second, independent "
                "layer: the view form is also stopped by views being off)"),
                _sql("ALTER TABLE items RENAME TO old_items",
                     "CREATE VIRTUAL TABLE items USING fts5(atm_id, title, created_at, current_location)",
                     "INSERT INTO items SELECT * FROM old_items", "DROP TABLE old_items",
                     f"INSERT INTO items VALUES ('CON-{n}', 'in a full-text table', 't', 'Issues')",
                     "CREATE TABLE pragma_table_list (schema TEXT, name TEXT, type TEXT)",
                     "INSERT INTO pragma_table_list VALUES ('main', 'items', 'table')"),
                {n: "items"}, {"blind": _ALL_SOURCES}))
    n = next(_R13_IDS)
    out.append(("r13_trigger_on_longer_table_name", ("a stored fts5 table x with a NULL cell and a trigger on "
                "another table named x_content2: not a trigger on its shadow table, x is read, never over-blocked"),
                _sql("CREATE VIRTUAL TABLE x USING fts5(a, b)",
                     f"INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-{n}')", "CREATE TABLE x_content2 (v TEXT)",
                     "CREATE TRIGGER o BEFORE UPDATE ON x_content2 BEGIN SELECT 1; END"),
                {n: "table:x_content"}, {}))
    return out


DB_READ_RULES = DB_READ_RULES + tuple(_r13_rules())


DB_READ_CELLS = tuple(
    (f"{src}x{rule}", f"{what}: {contract}", f"test_r9_db_{src}_{rule}")
    for src, what in DB_COPY_SOURCES for rule, contract, *_ in DB_READ_RULES)

DB_READ_CONTRACT = DB_READ_CONTRACT_R8 + DB_READ_CELLS

ADVISORY_DECISION = (
    # (row, titles and created_at of the two copies -> expected; every row runs in BOTH copy orders)
    ("ADV01", "sibling notes, different created_at -> notes advisory (one pair, notes shown)",
     "test_r8_adv01_sibling_notes_fire"),
    ("ADV02", "sibling notes, one created_at unique in each copy -> no advisory (the stamp joins)",
     "test_r8_adv02_sibling_notes_with_shared_unique_stamp"),
    ("ADV03", ("sibling notes, an equal created_at that is a batch stamp in one copy -> notes "
              "advisory (a batch stamp is no identity)"),
     "test_r8_adv03_sibling_notes_with_batch_stamp_fire"),
    ("ADV04", "one title is the other plus a note -> no advisory",
     "test_r8_adv04_appended_note_is_not_advisory"),
    ("ADV05", "one title is the other plus two notes -> no advisory",
     "test_r8_adv05_two_appended_notes_are_not_advisory"),
    ("ADV06", "titles differ only in whitespace, on one side or on both -> no advisory",
     "test_r8_adv06_whitespace_only_is_not_advisory"),
    ("ADV07", "identical titles, different created_at -> no advisory, no collision",
     "test_r8_adv07_identical_titles"),
    ("ADV08", "different titles, one unique created_at -> created_at advisory only",
     "test_r8_adv08_different_titles_shared_stamp"),
    ("ADV09", "different titles, different created_at -> collision, no advisory",
     "test_r8_adv09_different_titles_collide"),
    ("ADV10", ("output: each unordered pair is printed once (text and JSON), and two titles that "
              "share a long prefix never print as the same string (also when the differences of "
              "three titles lie further apart than the view width)"),
     "test_r8_adv10_output_pairs_once_and_distinct"),
    ("ADV11", ("titles that are not UTF-8 and differ only in a byte that is not UTF-8 (b'abc \\xff' "
              "against b'abc \\xfe') -> collision, the two titles shown different; a UTF-8 pair "
              "that differs only in a control character that is not whitespace (\\x01 against "
              "\\x02) -> collision too (revision 10, F7: the revision-9 text said 'a control "
              "character', which was false for \\x1c-\\x1f; see ADV12)"),
     "test_r9_adv11_undecodable_titles_are_told_apart"),
    ("ADV12", ("titles that differ only in a character Python counts as whitespace but ASCII does "
              "not (\\x1c-\\x1f, \\x85, \\xa0, U+1680, U+2000-U+200A, U+2028, U+2029, U+202F, "
              "U+205F, U+3000; generated from str.isspace) -> collision: only ASCII whitespace is "
              "folded (revision 10, F7); ASCII whitespace still folds (ADV06)"),
     "test_r10_adv12_only_ascii_whitespace_is_folded"),
    ("ADV13", ("decoder matrix (F4): for every decoded column of items (title, created_at) and "
              "every wrong decoder (strict, replace, backslashreplace, ignore) a pair of values "
              "that decoder makes equal (or BLIND) but the reader keeps apart -> collision"),
     "test_r10_adv13_decoder_matrix"),
)



def _sha(path: str) -> str:
    import hashlib
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


class Round8Test(unittest.TestCase):
    """Revision 8, the structural round (fresh fixer after review r2 of revision 7, NO-GO): the two case
    tables above. Also G4 (an undecodable cell is read as bytes, never BLIND) and G8 (advisory
    output: each unordered pair once, titles that share a prefix shown apart)."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = IdAllocatorTest._module
    assert_used = Round5Test.assert_used
    assert_free = Round5Test.assert_free

    def test_r8_case_tables_are_complete(self):
        names = {n for n in dir(self) if n.startswith("test_r8_db") or n.startswith("test_r8_adv")}
        rows = [r for r in DB_READ_CONTRACT + ADVISORY_DECISION]
        named = {t for _, _, t in rows}
        self.assertEqual(len(named), len(rows), "two rows name one test")
        self.assertEqual(names - named, set(), "a round-8 test no table row names")
        for row, _, t in rows:
            with self.subTest(row=row):
                self.assertTrue(any(hasattr(c, t) for c in (Round7Test, Round8Test, Round9Test,
                                                            Round9DbReadTest, Round10Test)),
                                f"{row}: no test {t}")

    # ---- helpers

    def _wt_sql(self, *stmts, params=()):
        con = sqlite3.connect(self.fx.db)   # an uncommitted change of the working-tree copy
        for i, s in enumerate(stmts):
            con.execute(s, params[i] if i < len(params) else ())
        con.commit()
        con.close()

    def _wal_row(self, path, atm_id):
        run([sys.executable, "-c", _WAL_WRITER, path, atm_id], self.fx.root, self.fx.env)
        wal = path + "-wal"
        self.assertTrue(os.path.exists(wal), "precondition: the writer left a -wal file")
        with open(path, "rb") as fh:
            self.assertNotIn(atm_id.encode(), fh.read(), "precondition: the row is not in the db file")
        with open(wal, "rb") as fh:
            self.assertIn(atm_id.encode(), fh.read(), "precondition: the row is in the -wal file")
        return wal

    def _check(self, n, *extra):
        return self.fx.tool("check", f"CON-{n}", *extra)

    # ---- DB: the database-read contract

    def test_r8_db02_wal_only_row_is_read(self):
        self._wal_row(self.fx.db, "CON-650")
        p = self._check(650)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn("USED (database:worktree:docs/workable_items.db)", p.stdout)
        X = os.path.join(self.fx.root, "X.db")
        write_db(X, [("CON-001", "one", "t1")])
        self._wal_row(X, "CON-651")
        p = self._check(651, "--db", X)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(f"USED (database:file:{X})", p.stdout)
        self.assert_free(652)   # negative control

    def test_r8_db03_database_and_wal_unchanged_by_a_run(self):
        X = os.path.join(self.fx.root, "X.db")
        write_db(X, [("CON-001", "one", "t1")])
        for path, n, extra in ((self.fx.db, 653, ()), (X, 654, ("--db", X))):
            with self.subTest(copy=path):
                wal = self._wal_row(path, f"CON-{n}")
                before = (_sha(path), _sha(wal))
                for cmd in (("check", f"CON-{n}"), ("next",), ("audit",)):
                    p = self.fx.tool(*cmd, *extra)
                    self.assertIn(p.returncode, (0, 1), p.stdout + p.stderr)
                    self.assertTrue(os.path.exists(wal), f"{cmd[0]}: the -wal file was removed")
                    self.assertEqual((_sha(path), _sha(wal)), before, f"{cmd[0]} changed the copy")

    def test_r8_db04_id_in_another_column_of_items_is_read(self):
        self._wt_sql("ALTER TABLE items ADD COLUMN description TEXT",
                     "UPDATE items SET description = 'see CON-660' WHERE atm_id = 'CON-001'")
        self.assert_used(660, "database-text:worktree:docs/workable_items.db:items")
        self.assert_free(659)   # negative control

    def test_r8_db06_ordinary_table_with_shadow_suffix_is_read(self):
        suffixes = ("_content", "_data", "_config", "_docsize", "_idx")
        for k, sfx in enumerate(suffixes):
            self._wt_sql(f'CREATE TABLE "notes{sfx}" (v TEXT)',
                         f"INSERT INTO \"notes{sfx}\" VALUES ('CON-{661 + k}')")
        for k, sfx in enumerate(suffixes):
            with self.subTest(table="notes" + sfx):
                self.assert_used(661 + k, f"database-text:worktree:docs/workable_items.db:notes{sfx}")
        self.assert_free(666)   # negative control

    def test_r8_db07_every_id_in_one_value_is_read(self):
        self._wt_sql("CREATE TABLE item_history (note TEXT, raw BLOB)",
                     "INSERT INTO item_history VALUES ('CON-671 then CON-672', ?)",
                     params=((), (b"CON-673\0CON-674",)))
        for n in (671, 672, 673, 674):
            with self.subTest(n=n):
                self.assert_used(n, "database-text:worktree:docs/workable_items.db:item_history")
        self.assert_free(675)   # negative control

    def test_r8_db08_fts5_read_through_shadow_table(self):
        self._wt_sql("CREATE VIRTUAL TABLE x USING fts5(body)",
                     "INSERT INTO x VALUES ('see CON-681')")
        self.assert_used(681, "database-text:worktree:docs/workable_items.db:x_content")
        p = self._check(681)
        # x is read too (revision 11); ordinary tables are read first, so x_content is reported
        self.assertNotIn("docs/workable_items.db:x)", p.stdout)
        self.assert_free(682)   # negative control

    def test_r8_db09_virtual_table_with_unknown_module_cannot_be_read(self):
        # a schema row naming a module this sqlite does not have; reading it raises "no such module"
        self._wt_sql("CREATE TABLE item_history (note TEXT)",
                     "INSERT INTO item_history VALUES ('CON-685')")
        con = sqlite3.connect(self.fx.db)
        con.execute("PRAGMA writable_schema=ON")
        con.execute("INSERT INTO sqlite_master(type, name, tbl_name, rootpage, sql) VALUES "
                    "('table', 'v', 'v', 0, 'CREATE VIRTUAL TABLE v USING no_such_module(a)')")
        con.commit()
        con.close()
        con = sqlite3.connect(self.fx.db)   # precondition: the table really cannot be read
        with self.assertRaises(sqlite3.OperationalError):
            con.execute("SELECT * FROM v").fetchall()
        con.close()
        self.assert_used(685, "database-text:worktree:docs/workable_items.db:item_history")
        p = self.fx.tool("next")   # revision 10: fail closed, the module's text cannot be read
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("CANNOT READ: database:worktree:docs/workable_items.db:v: ", p.stderr)
        p = self._check(686)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)   # negative control: UNKNOWN
        self.assertIn("UNKNOWN", p.stdout)

    def test_r8_db10_undecodable_cell_in_another_table(self):
        self._wt_sql("CREATE TABLE item_history (note TEXT)",
                     "INSERT INTO item_history VALUES (CAST(? AS TEXT))",
                     params=((), (b"\xff\xfe see CON-691 \xc3(",)))
        con = sqlite3.connect(self.fx.db)   # precondition: the cell is TEXT and not UTF-8
        self.assertEqual(con.execute("SELECT typeof(note) FROM item_history").fetchone()[0], "text")
        with self.assertRaises(sqlite3.OperationalError):
            con.execute("SELECT note FROM item_history").fetchall()
        con.close()
        self.assert_used(691, "database-text:worktree:docs/workable_items.db:item_history")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)
        self.assert_free(692)   # negative control

    def test_r8_db11_undecodable_title_in_items(self):
        self._wt_sql("INSERT INTO items VALUES ('CON-693', CAST(? AS TEXT), 't93', 'Issues')",
                     params=((b"title \xff\xfe broken",),))
        self.assert_used(693, "database:worktree:docs/workable_items.db")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-694"), p.stderr)
        p = self.fx.tool("audit")
        self.assertIn(p.returncode, (0, 1), p.stdout + p.stderr)   # read, not BLIND

    def test_r8_db12_committed_copy_other_table_read(self):
        self.g("checkout", "-q", "-b", "hist")
        self._wt_sql("CREATE TABLE item_history (note TEXT)",
                     "INSERT INTO item_history VALUES ('left CON-695 here')")
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "history row")
        self.g("checkout", "-q", "main")   # the working-tree copy no longer holds the row
        tip = self.g("rev-parse", "hist")[:8]
        p = self._check(695, "--no-tree-scan")
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(f"database-text:{tip}:docs/workable_items.db:item_history", p.stdout)
        p = self._check(696, "--no-tree-scan")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)   # negative control: UNKNOWN, not free

    # ---- ADV: the advisory decision table (every row in both copy orders)

    def _audit_json(self, copies):
        """copies: list of row lists, one per --db copy. Returns {order: parsed JSON} for the given
        order and the reversed one."""
        paths = []
        for k, rows in enumerate(copies):
            pth = os.path.join(self.fx.root, f"c{k}.db")
            write_db(pth, rows)
            paths.append(pth)
        out = {}
        for order in ("forward", "reverse"):
            ps = paths if order == "forward" else paths[::-1]
            args = ["audit", "--json", "--no-tree-scan", "--db-path", "nope.db"]
            for pth in ps:
                args += ["--db", pth]
            p = self.fx.tool(*args)
            self.assertIn(p.returncode, (0, 1), p.stdout + p.stderr)
            out[order] = json.loads(p.stdout)
        return out

    def _adv(self, j, kind):
        return [a for a in j["advisories"] if kind in a]

    def test_r8_adv01_sibling_notes_fire(self):
        for order, j in self._audit_json([[("CON-001", "Port the agent (Linux)", "T1")],
                                          [("CON-001", "Port the agent (Windows)", "T2")]]).items():
            with self.subTest(order=order):
                self.assertEqual(j["collisions"], [])
                a = self._adv(j, "merged_by_different_notes_only")
                self.assertEqual([x["id"] for x in a], ["CON-001"])
                pairs = a[0]["merged_by_different_notes_only"]
                self.assertEqual(len(pairs), 1)
                self.assertEqual(sorted(pairs[0]["notes"]), ["(Linux)", "(Windows)"])
                # review r4 F3: notes[i] is the note of titles[i] (RD4 swaps them)
                note_of = {"Port the agent (Linux)": "(Linux)", "Port the agent (Windows)": "(Windows)"}
                self.assertEqual(pairs[0]["notes"], [note_of[t] for t in pairs[0]["titles"]])
                self.assertEqual(self._adv(j, "merged_by_created_at_only"), [])

    def test_r8_adv02_sibling_notes_with_shared_unique_stamp(self):
        for order, j in self._audit_json([[("CON-001", "Port the agent (Linux)", "T1")],
                                          [("CON-001", "Port the agent (Windows)", "T1")]]).items():
            with self.subTest(order=order):
                self.assertEqual((j["collisions"], j["advisories"]), ([], []))

    def test_r8_adv03_sibling_notes_with_batch_stamp_fire(self):
        # T1 is carried by two rows of copy 0: a batch stamp there, so it joins nothing
        for order, j in self._audit_json([[("CON-001", "Port the agent (Linux)", "T1"),
                                           ("CON-002", "other", "T1")],
                                          [("CON-001", "Port the agent (Windows)", "T1")]]).items():
            with self.subTest(order=order):
                self.assertEqual(j["collisions"], [])
                self.assertEqual([x["id"] for x in self._adv(j, "merged_by_different_notes_only")],
                                 ["CON-001"])

    def test_r8_adv04_appended_note_is_not_advisory(self):
        for order, j in self._audit_json([[("CON-001", "Port the agent", "T1")],
                                          [("CON-001", "Port the agent (implemented, PROVISIONAL-DONE)",
                                            "T2")]]).items():
            with self.subTest(order=order):
                self.assertEqual((j["collisions"], j["advisories"]), ([], []))

    def test_r8_adv05_two_appended_notes_are_not_advisory(self):
        for order, j in self._audit_json([[("CON-001", "two", "T1")],
                                          [("CON-001", "two (implemented) (PROVISIONAL-DONE)", "T2")]]).items():
            with self.subTest(order=order):
                self.assertEqual((j["collisions"], j["advisories"]), ([], []))

    def test_r8_adv06_whitespace_only_is_not_advisory(self):
        cases = (("one side", "Port  (x)", "Port (x)"), ("both sides", "Port  (x)", "Port (x) "),
                 ("tab and lead", "Port\t(x)", " Port (x)"))
        for label, a, b in cases:
            for order, j in self._audit_json([[("CON-001", a, "T1")], [("CON-001", b, "T2")]]).items():
                with self.subTest(case=label, order=order):
                    self.assertEqual((j["collisions"], j["advisories"]), ([], []))

    def test_r8_adv07_identical_titles(self):
        for order, j in self._audit_json([[("CON-001", "same (x)", "T1")],
                                          [("CON-001", "same (x)", "T2")]]).items():
            with self.subTest(order=order):
                self.assertEqual((j["collisions"], j["advisories"]), ([], []))

    def test_r8_adv08_different_titles_shared_stamp(self):
        for order, j in self._audit_json([[("CON-001", "alpha", "T1")],
                                          [("CON-001", "beta", "T1")]]).items():
            with self.subTest(order=order):
                self.assertEqual(j["collisions"], [])
                a = self._adv(j, "merged_by_created_at_only")
                self.assertEqual([x["id"] for x in a], ["CON-001"])
                self.assertEqual(len(a[0]["merged_by_created_at_only"]), 1)
                self.assertEqual(self._adv(j, "merged_by_different_notes_only"), [])

    def test_r8_adv09_different_titles_collide(self):
        for order, j in self._audit_json([[("CON-001", "alpha", "T1")],
                                          [("CON-001", "beta", "T2")]]).items():
            with self.subTest(order=order):
                self.assertEqual([c["id"] for c in j["collisions"]], ["CON-001"])
                self.assertEqual(j["advisories"], [])

    def test_r8_adv10_output_pairs_once_and_distinct(self):
        stem = "frozen-evidence exclusion gate for the 6 copies of the release tree"   # 67 chars
        copies = [[("CON-001", stem + " (Linux)", "T1"), ("CON-002", stem + " one alpha", "S")],
                  [("CON-001", stem + " (Windows)", "T2"), ("CON-002", stem + " two omega", "S"),
                   ("CON-003", stem + " first red", "R1")],
                  [("CON-001", stem + " (Linux)", "T3"), ("CON-003", stem + " second blue", "R2"),
                   ("CON-002", stem + " one alpha", "S")]]   # a third copy: the stamp pair still once
        # three titles of 143 characters whose first differences are at position 0 and at position
        # 141: a 60-character window cannot show both, so the view must widen (or two views would
        # print the same), and a JSON title cut at 120 characters would make two of them equal
        long = stem + " / " + stem
        copies[0].append(("CON-004", "Alpha " + long + " x", "W1"))
        copies[1].append(("CON-004", "Beta " + long + " x", "W2"))
        copies[2].append(("CON-004", "Alpha " + long + " y", "W3"))
        js = self._audit_json(copies)
        for order, j in js.items():
            with self.subTest(order=order):
                notes = self._adv(j, "merged_by_different_notes_only")[0]["merged_by_different_notes_only"]
                self.assertEqual(len(notes), 1, "one unordered pair, printed once")
                stamp = self._adv(j, "merged_by_created_at_only")[0]["merged_by_created_at_only"]
                self.assertEqual(len(stamp), 1)
                self.assertEqual(sorted(stamp[0]["titles"]), [stem + " one alpha", stem + " two omega"])
                self.assertEqual(sorted(j["collisions"][0]["items"][k]["title"] for k in (0, 1)),
                                 [stem + " first red", stem + " second blue"])
                self.assertEqual(sorted(i["title"] for i in j["collisions"][1]["items"]),
                                 ["Alpha " + long + " x", "Alpha " + long + " y", "Beta " + long + " x"])
        args = ["audit", "--no-tree-scan", "--db-path", "nope.db"]
        for k in range(3):
            args += ["--db", os.path.join(self.fx.root, f"c{k}.db")]
        p = self.fx.tool(*args)
        lines = {ln.split(":", 1)[0]: ln for ln in p.stdout.splitlines() if ln.startswith(("ADVISORY", "COLLISION"))}
        notes_line = next(ln for ln in p.stdout.splitlines() if "different trailing notes" in ln)
        stamp_line = next(ln for ln in p.stdout.splitlines() if "equal created_at" in ln)
        self.assertEqual((notes_line.count("(Linux)"), notes_line.count("(Windows)")), (1, 1), notes_line)
        self.assertIn("one alpha", stamp_line)
        self.assertIn("two omega", stamp_line)
        self.assertEqual(stamp_line.count(" ~ "), 1, stamp_line)
        self.assertIn("first red", lines["COLLISION CON-003"])
        self.assertIn("second blue", lines["COLLISION CON-003"])
        views = [part.rsplit(" in ", 1)[0] for part in lines["COLLISION CON-004"].split(": ", 1)[1].split(" | ")]
        self.assertEqual(len(views), 3, lines["COLLISION CON-004"])
        self.assertEqual(len(set(views)), 3, "three different titles print as three different strings")


class Round9DbReadTest(unittest.TestCase):
    """Revision 9: one generated test per cell of DB_COPY_SOURCES x DB_READ_RULES (review r4 of
    revision 8, F1 and F2). The methods are attached below the class from the two tables."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g

    def _copy(self, src):
        """Prepare the copy of source `src`. Returns (path to write, finish); finish() returns
        (extra arguments, copy label as the tool prints it)."""
        db_rel = "docs/workable_items.db"
        if src == "own":
            return self.fx.db, lambda: ((), "worktree:" + db_rel)
        if src == "sibling":
            wt = os.path.join(self.fx.root, "wt2")
            self.g("worktree", "add", "-q", "-b", "vehicle/b", wt, "main")
            return os.path.join(wt, db_rel), lambda: ((), f"worktree:{wt}:{db_rel}")
        if src == "dbopt":
            x = os.path.join(self.fx.root, "X.db")
            write_db(x, [("CON-001", "one", "t1")])
            return x, lambda: (("--db", x), "file:" + x)
        if src == "tree":
            self.g("checkout", "-q", "-b", "hist")

            def finish():
                self.g("add", "-A")
                self.g("commit", "-q", "-m", "history rows")
                tip = self.g("rev-parse", "hist")[:8]
                self.g("checkout", "-q", "main")   # the working-tree copy no longer holds the rows
                return (), f"{tip}:{db_rel}"
            return self.fx.db, finish
        raise AssertionError(src)

    def _state(self, path, watch):
        """What a run must not change: the copy file and its -wal and -journal (and any extra
        suffix the rule watches, e.g. -shm), the listing of its directory, and git status."""
        d = os.path.dirname(path)
        files = {sfx: (_sha(path + sfx) if os.path.exists(path + sfx) else None)
                 for sfx in ("", "-wal", "-journal") + tuple(watch)}
        listing = sorted(os.listdir(d)) if os.path.isdir(d) else None
        return files, listing, self.g("status", "--porcelain", "--untracked-files=all")

    def _cell(self, src, rule):
        """One cell of DB_COPY_SOURCES x DB_READ_RULES (revision 10: every check runs in every cell)."""
        _, _, setup, expect, opts = rule
        opts = opts if isinstance(opts, dict) else {}
        need = opts.get("requires")
        if need and sqlite3.sqlite_version_info < need:   # revision 11: SKIP with the reason
            self.skipTest(f"sqlite {sqlite3.sqlite_version} is older than "
                          f"{'.'.join(map(str, need))}, which this rule's table needs")
        path, finish = self._copy(src)
        setup(path)
        extra, label = finish()
        blind = src in opts.get("blind", ())
        before = self._state(path, opts.get("watch", ()))
        for n, kind in sorted(expect.items()):
            with self.subTest(id=n, expect=kind):
                p = self.fx.tool("check", f"CON-{n}", "--no-tree-scan", *extra)
                if blind:   # revision 11: on a BLIND source every id is BLIND, never found or free
                    self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                    self.assertIn("BLIND", p.stdout + p.stderr)
                    self.assertIn(opts.get("blind_reason", ""), p.stdout + p.stderr)
                    continue
                if kind.startswith("cannot-read:"):
                    self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
                    self.assertIn(f"CON-{n}: not found in the scanned sources; UNKNOWN", p.stdout)
                    self.assertIn(f"CANNOT READ: database:{label}:{kind.split(':', 1)[1]}: "
                                  + opts.get("reason", ""), p.stderr)
                    continue
                self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
                where = (f"database:{label}" if kind == "items"
                         else f"database-text:{label}:{kind.split(':', 1)[1]}")
                self.assertEqual(p.stdout.strip(), f"CON-{n}: USED ({where}) (PARTIAL: --no-tree-scan)")
        p = self.fx.tool("check", "CON-799", "--no-tree-scan", *extra)   # negative control
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("BLIND" if blind else "UNKNOWN", p.stdout + p.stderr)
        unreadable = {k.split(":", 1)[1] for k in expect.values() if k.startswith("cannot-read:")}
        unreadable |= set(opts.get("unreadable", ()))
        p = self.fx.tool("next", "--no-tree-scan", "--allow-partial", *extra)
        self.assertEqual(p.returncode, 2 if (unreadable or blind) else 0, p.stdout + p.stderr)
        mark = f"CANNOT READ: database:{label}:"
        seen = {ln[len(mark):].split(": ", 1)[0] for ln in p.stderr.splitlines() if ln.startswith(mark)}
        self.assertEqual(seen, set() if blind else unreadable, p.stderr)   # never over-blocked
        self.assertNotIn("CANNOT READ", p.stderr if not unreadable else "")
        p = self.fx.tool("audit", "--no-tree-scan", *extra)
        self.assertIn(p.returncode, (0, 1, 2), p.stdout + p.stderr)
        self.assertNotIn("internal error", p.stderr)
        self.assertEqual(self._state(path, opts.get("watch", ())), before, "a run wrote the copy")


def _db_cell_test(src, rule):
    def test(self):
        self._cell(src, rule)
    test.__name__ = f"test_r9_db_{src}_{rule[0]}"
    test.__doc__ = f"{src} x {rule[0]}: {rule[1]}"
    return test


for _src, _ in DB_COPY_SOURCES:
    for _rule in DB_READ_RULES:
        _t = _db_cell_test(_src, _rule)
        setattr(Round9DbReadTest, _t.__name__, _t)
del _src, _rule, _t


class Round9Test(unittest.TestCase):
    """Revision 9, the answer to review r4 of revision 8 (last round of the budget): the generated
    cell table is complete (F1), ADV11 (S1: undecodable titles told apart), a reservation counts
    only for its own prefix (F4)."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g

    def test_r9_db_cells_are_generated(self):
        want = {f"test_r9_db_{s}_{r[0]}" for s, _ in DB_COPY_SOURCES for r in DB_READ_RULES}
        have = {n for n in dir(Round9DbReadTest) if n.startswith("test_r9_db_")}
        self.assertEqual(have, want, "a cell without a test, or a test without a cell")
        self.assertEqual(len(DB_READ_CELLS), len(DB_COPY_SOURCES) * len(DB_READ_RULES))
        self.assertEqual({t for _, _, t in DB_READ_CELLS}, want)
        self.assertEqual(len({r[0] for r in DB_READ_RULES}), len(DB_READ_RULES), "two rules, one key")
        ids = [n for r in DB_READ_RULES for n in r[3]]
        self.assertEqual(len(ids), len(set(ids)), "two rules share an id")
        self.assertNotIn(799, ids, "799 is the negative control")
        loader = unittest.TestLoader()
        self.assertEqual(set(loader.getTestCaseNames(Round9DbReadTest)), want, "the loader runs every cell")

    def test_r9_adv11_undecodable_titles_are_told_apart(self):
        def copies(ta, tb):
            paths = []
            for k, t in enumerate((ta, tb)):
                pth = os.path.join(self.fx.root, f"u{k}.db")
                write_db(pth, [])
                con = sqlite3.connect(pth)
                con.execute("INSERT INTO items VALUES ('CON-001', CAST(? AS TEXT), ?, 'Issues')", (t, f"T{k}"))
                con.commit()
                con.close()
                paths.append(pth)
            return paths
        cases = (("undecodable", b"abc \xff", b"abc \xfe"), ("control", b"abc \x01", b"abc \x02"))
        for label, ta, tb in cases:
            for order in ("forward", "reverse"):
                ps = copies(ta, tb)
                ps = ps if order == "forward" else ps[::-1]
                args = ["audit", "--no-tree-scan", "--db-path", "nope.db", "--db", ps[0], "--db", ps[1]]
                with self.subTest(case=label, order=order):
                    p = self.fx.tool(*args, "--json")
                    self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
                    j = json.loads(p.stdout)
                    self.assertEqual([c["id"] for c in j["collisions"]], ["CON-001"])
                    titles = [i["title"] for i in j["collisions"][0]["items"]]
                    self.assertEqual(len(titles), 2)
                    self.assertEqual(len(set(titles)), 2, titles)
                    p = self.fx.tool(*args)
                    self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
                    line = next(ln for ln in p.stdout.splitlines() if ln.startswith("COLLISION CON-001"))
                    views = [part.rsplit(" in ", 1)[0] for part in line.split(": ", 1)[1].split(" | ")]
                    self.assertEqual(len(set(views)), 2, line)

    def test_r9_reservation_counts_only_its_own_prefix(self):
        # review r4 F4: a reservation of another prefix (ABC-50) is a ref name, never a CON id
        blob = self.g("hash-object", "-w", "--stdin", input="other prefix\n").strip()
        self.g("update-ref", "refs/workable-items/reserved/ABC-50", blob)
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)
        p = self.fx.tool("check", "CON-050")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-050: free"), p.stderr)
        p = self.fx.tool("next", "--prefix", "ABC")   # positive control: it is ABC's reservation
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "ABC-051"), p.stderr)


# ---- Revision 10: F4 decoder matrix, F7 whitespace class, F5 lowercase reservation, F2 the
# generated full-text table covers every module x spelling.

_ASCII_WS = " \t\n\r\x0b\x0c"
_UNICODE_ONLY_WS = tuple(c for c in map(chr, range(0x110000)) if c.isspace() and c not in _ASCII_WS)

# the decoded columns of items and the wrong decoders; each decoder with a pair of byte values it
# makes equal (strict: it raises), which the reader (surrogateescape) keeps apart
DECODED_COLUMNS = ("title", "created_at")
WRONG_DECODERS = {
    "strict": (b"X \xff", b"X \xfe"),
    "replace": (b"X \xff", b"X \xfe"),
    "backslashreplace": (b"X \xff", b"X \\xff"),
    "ignore": (b"X \xff", b"X "),
}


class Round10Test(unittest.TestCase):
    """Revision 10, the structural replacement after review r5 of revision 9 (NO-GO)."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g

    def _two_copies(self, rows_a, rows_b):
        """Two --db copies; rows are (atm_id, title, created_at) with title/created_at as bytes or
        str, stored as TEXT. Returns the two paths."""
        paths = []
        for k, rows in enumerate((rows_a, rows_b)):
            pth = os.path.join(self.fx.root, f"m{k}.db")
            write_db(pth, [])
            con = sqlite3.connect(pth)
            for atm_id, title, created in rows:
                con.execute("INSERT INTO items VALUES (?, CAST(? AS TEXT), CAST(? AS TEXT), 'Issues')",
                            (atm_id, title, created))
            con.commit()
            con.close()
            paths.append(pth)
        return paths

    def _collisions(self, paths):
        """{order: set of colliding ids} for both copy orders (JSON audit)."""
        out = {}
        for order in ("forward", "reverse"):
            ps = paths if order == "forward" else paths[::-1]
            p = self.fx.tool("audit", "--json", "--no-tree-scan", "--db-path", "nope.db",
                             "--db", ps[0], "--db", ps[1])
            self.assertIn(p.returncode, (0, 1), p.stdout + p.stderr)
            out[order] = {c["id"] for c in json.loads(p.stdout)["collisions"]}
        return out

    def test_r10_adv13_decoder_matrix(self):
        a_rows, b_rows, want = [], [], set()
        n = 100
        for col in DECODED_COLUMNS:
            for dec, (va, vb) in WRONG_DECODERS.items():
                n += 1
                # A suffix unique to the row: without it two rows of ONE copy decoded alike by a
                # lossy decoder share a created_at, which audit treats as a batch stamp and never
                # as an identity, so a lossy created_at decoder went unseen (R10-decoder-created-*
                # and RE8 survived the first named run of revision 10).
                va, vb = va + b" #%d" % n, vb + b" #%d" % n
                with self.subTest(column=col, decoder=dec):   # preconditions of the pair
                    self.assertNotEqual(va.decode("utf-8", "surrogateescape"),
                                        vb.decode("utf-8", "surrogateescape"))
                    if dec == "strict":
                        with self.assertRaises(UnicodeDecodeError):
                            va.decode("utf-8", dec)
                    else:
                        self.assertEqual(va.decode("utf-8", dec), vb.decode("utf-8", dec))
                if col == "title":   # one created_at each side, unique: only the title can join
                    a_rows.append((f"CON-{n}", va, f"A{n}".encode()))
                    b_rows.append((f"CON-{n}", vb, f"B{n}".encode()))
                else:                # different titles: only created_at can join them
                    a_rows.append((f"CON-{n}", f"alpha {n}".encode(), va))
                    b_rows.append((f"CON-{n}", f"beta {n}".encode(), vb))
                want.add(f"CON-{n}")
        for order, got in self._collisions(self._two_copies(a_rows, b_rows)).items():
            with self.subTest(order=order):
                self.assertEqual(got, want)

    def test_r10_adv12_only_ascii_whitespace_is_folded(self):
        self.assertTrue({"\x1c", "\x1d", "\x1e", "\x1f", "\x85", "\xa0", "\u2028"} <= set(_UNICODE_ONLY_WS))
        a_rows, b_rows, want, n = [], [], set(), 200
        for c in _UNICODE_ONLY_WS:
            for ta, tb in ((f"abc{c}d", "abc d"), (f"base (note){c}", "base (note)"),
                           (f"base{c}(Linux)", "base (Linux)")):
                n += 1
                a_rows.append((f"CON-{n}", ta.encode(), f"A{n}".encode()))
                b_rows.append((f"CON-{n}", tb.encode(), f"B{n}".encode()))
                want.add(f"CON-{n}")
        n += 1   # control: ASCII whitespace still folds (no collision)
        a_rows.append((f"CON-{n}", b"abc\t d", b"A"))
        b_rows.append((f"CON-{n}", b"abc d", b"B"))
        for order, got in self._collisions(self._two_copies(a_rows, b_rows)).items():
            with self.subTest(order=order):
                self.assertEqual(got, want)

    def test_r10_lowercase_reservation_name_is_not_a_reservation(self):
        # review r5 F5 (RV5): a reservation ref whose name is the prefix in lowercase is no
        # reservation of this prefix (and not a mention: the id pattern is case-sensitive)
        blob = self.g("hash-object", "-w", "--stdin", input="lowercase\n").strip()
        self.g("update-ref", "refs/workable-items/reserved/con-50", blob)
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)
        p = self.fx.tool("check", "CON-050")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-050: free"), p.stderr)

    def test_r10_fts_rules_cover_every_module_and_spelling(self):
        keys = {r[0] for r in DB_READ_RULES}
        for m, sps in _CONTENTLESS_SPELLINGS.items():
            for k in range(len(sps)):
                self.assertEqual(sum(1 for x in keys if x.startswith(f"contentless_{m}_") and
                                     x.endswith(f"_{k}") and "module" not in x and "opt" not in x), 1, (m, k))
            for k in range(len(_MODULE_SPELLINGS)):
                self.assertIn(f"contentless_{m}_module_{k}", keys)
            for k in range(len(_CONTENTLESS_OPTIONS[m])):
                self.assertIn(f"contentless_{m}_opt_{k}", keys)
            for state in ("table", "view", "missing", "empty", "stale", "shadow_name"):
                self.assertIn(f"{m}_external_{state}", keys)
        for k in ("wal_only", "wal_shm_untouched", "hot_journal", "not_created", "ddl_bytes",
                  "rtree_aux", "fts5vocab", "unknown_module", "ddl_default",
                  "stored_fts4_null_cell", "stored_fts5_null_cell"):
            self.assertIn(k, keys)
        # every rule runs on every copy source (F3): the cells are the full cross product
        self.assertEqual(len(DB_READ_CELLS), len(DB_COPY_SOURCES) * len(DB_READ_RULES))

    def _module(self):
        spec = importlib.util.spec_from_file_location("idalloc_under_test", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        return mod

    def test_r10_snapshot_reads_until_two_reads_agree(self):
        """The snapshot of a copy is consistent: every part is read twice and the reads must agree.
        A copy that changes on every read is BLIND after the tries; one that settles is copied as
        it settled (the bytes of the agreeing reads, every part)."""
        mod = self._module()
        real = mod._read_part
        d = tempfile.mkdtemp(prefix="idalloc-snap-")
        self.addCleanup(lambda: __import__("shutil").rmtree(d))
        reads = {"n": 0}

        def moving(path, label):   # a writer that never stops: every read of the file differs
            if path.endswith(("-wal", "-journal")):
                return None
            reads["n"] += 1
            return b"main %d" % reads["n"]
        mod._read_part = moving
        out = os.path.join(d, "a")
        os.mkdir(out)
        with self.assertRaises(mod.Blind) as cm:
            mod.snapshot("/nonexistent/x.db", "file:x.db", out)
        self.assertIn("changed while it was read", str(cm.exception))
        self.assertEqual(os.listdir(out), [], "a BLIND snapshot writes nothing")
        self.assertEqual(reads["n"], 2 * mod.SNAPSHOT_TRIES)

        state = {"n": 0}

        def settling(path, label):   # the -wal changes once, then everything is stable
            if path.endswith("-journal"):
                return None
            if path.endswith("-wal"):
                state["n"] += 1
                return b"wal old" if state["n"] == 1 else b"wal new"
            return b"main"
        mod._read_part = settling
        out = os.path.join(d, "b")
        os.mkdir(out)
        mod.snapshot("/nonexistent/x.db", "file:x.db", out)
        self.assertEqual(sorted(os.listdir(out)), ["copy.db", "copy.db-wal"])
        with open(os.path.join(out, "copy.db-wal"), "rb") as fh:
            self.assertEqual(fh.read(), b"wal new")
        mod._read_part = real


_JOURNAL_MAGIC = bytes.fromhex("d9d505f920a163d7")   # aJournalMagic of sqlite's pager


def _append_super(journal, name: bytes, good: bool = True, signed: bool = True) -> None:
    """Append a super-journal record (what sqlite writes for a multi-database commit): page
    number, name, its length, its checksum (the name's bytes as C chars: signed on x86-64,
    unsigned on arm64), the magic."""
    import struct
    ck = sum((c - 256 if c >= 128 else c) if signed else c for c in name) & 0xFFFFFFFF
    with open(journal, "ab") as fh:
        fh.write(struct.pack(">I", 0) + name + struct.pack(">II", len(name), ck if good else ck ^ 1)
                 + _JOURNAL_MAGIC)


class Round11Test(unittest.TestCase):
    """Revision 11, the answer to review r6 of revision 10 (NO-GO): F1-F5 rules are cells of
    DB_READ_RULES; these are the copy-part checks that are not cells."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = Round10Test._module

    def test_r11_rules_cover_every_shape(self):
        keys = {r[0] for r in DB_READ_RULES}
        for m, fakes in _CONTENT_FAKES.items():
            for order in ("before", "after"):
                for shape in fakes:
                    self.assertIn(f"contentless_{m}_fake_content_{shape}_{order}", keys)
        for m in ("fts3", "fts4"):
            for comp, _ in _COMPRESS:
                self.assertIn(f"{m}_compress_{comp}", keys)
        for k in ("contentless_fts5_delete_fake_content", "contentless_unindexed_fts5",
                  "fts4_external_view_second_column", "fts5_external_view_second_column",
                  "stored_fts3_null_cell", "stored_fts4_null_first_cell", "stored_fts5_null_first_cell",
                  "column_name_bytes", "symlink_wal_only", "symlink_hot_journal",
                  "stored_fts5_table_named_rowid", "external_fts5_table_named_rowid_null"):
            self.assertIn(k, keys)

    def _hot(self, n, name="w.db"):
        """A --db copy at <root>/<n>/<name> with a hot -journal: CON-n committed, then an
        interrupted transaction (the file holds XXX-000, the -journal the committed page)."""
        d = os.path.join(self.fx.root, str(n))
        os.mkdir(d)
        p = os.path.join(d, name)
        write_db(p, [(f"CON-{n}", "committed", "t")])
        subprocess.run([sys.executable, "-c", _JOURNAL_WRITER, p, f"CON-{n}"], check=True)
        _hot_journal_check(f"CON-{n}")(p)
        return p

    def _wal(self, n):
        d = os.path.join(self.fx.root, str(n))
        os.mkdir(d)
        p = os.path.join(d, "w.db")
        write_db(p, [])
        subprocess.run([sys.executable, "-c", _WAL_WRITER, p, f"CON-{n}"], check=True)
        _wal_precondition(f"CON-{n}")(p)
        return p

    def _check(self, n, p):
        try:
            return subprocess.run([sys.executable, TOOL, "check", f"CON-{n}", "--no-tree-scan", "--db", p],
                                  cwd=self.fx.repo, env=self.fx.env, stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE, text=True, timeout=20)
        except subprocess.TimeoutExpired:
            self.fail(f"check CON-{n} --db {p} did not finish in 20 s (it waits on a part)")

    def test_r11_unreadable_part_is_blind(self):
        """Review r6 F3 (mutant RW1): a -wal or -journal that exists but cannot be read is BLIND,
        never 'absent' (the row in it would be lost)."""
        if os.geteuid() == 0:
            self.skipTest("running as root: mode 0 does not stop a read")
        for sfx, n, make in (("-wal", 901, self._wal), ("-journal", 902, self._hot)):
            with self.subTest(part=sfx):
                p = make(n)
                os.chmod(p + sfx, 0)
                q = self._check(n, p)
                os.chmod(p + sfx, 0o600)
                self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
                self.assertIn("BLIND", q.stdout + q.stderr)
                self.assertIn(f"w.db{sfx} cannot be read", q.stdout + q.stderr)
                self.assertEqual(self._check(n, p).returncode, 1, "control: readable again, found")

    def test_r11_special_file_part_is_blind_and_never_waits(self):
        """Review r6 F4: a part that is not a regular file (a FIFO, a link to a FIFO, a directory)
        is BLIND at once; the tool never waits on it."""
        cases = (("-wal", "fifo"), ("-journal", "fifo"), ("-wal", "link-to-fifo"), ("-wal", "directory"))
        for k, (sfx, kind) in enumerate(cases):
            with self.subTest(part=sfx, kind=kind):
                n = 910 + k
                d = os.path.join(self.fx.root, str(n))
                os.mkdir(d)
                p = os.path.join(d, "w.db")
                write_db(p, [(f"CON-{n}", "row", "t")])
                if kind == "fifo":
                    os.mkfifo(p + sfx)
                elif kind == "link-to-fifo":
                    os.mkfifo(os.path.join(d, "pipe"))
                    os.symlink("pipe", p + sfx)
                else:
                    os.mkdir(p + sfx)
                q = self._check(n, p)
                self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
                self.assertIn(f"w.db{sfx} is not a regular file", q.stdout + q.stderr)

    def test_r11_part_size_limit(self):
        """Review r6 F4: every part of a copy is read up to a limit (MemAvailable // MEMORY_DIVISOR,
        never lowered by ID_ALLOCATOR_MEMORY_BUDGET, which bounds git blobs); a larger part is BLIND.
        A size-capped fake: files of known size and a small limit (no device file is read)."""
        mod = self._module()
        d = os.path.join(self.fx.root, "cap")   # inside the fixture's temporary directory
        os.mkdir(d)
        src = os.path.join(d, "x.db")
        for sfx, size in (("", 100), ("-wal", 200)):
            with open(src + sfx, "wb") as fh:
                fh.write(b"a" * size)
        for limit, bad in ((200, None), (199, "x.db-wal"), (99, "x.db")):
            with self.subTest(limit=limit):
                out = tempfile.mkdtemp(dir=d)
                mod.COPY_LIMIT = limit
                if bad is None:
                    mod.snapshot(src, "file:x.db", out)
                    self.assertEqual(sorted(os.listdir(out)), ["copy.db", "copy.db-wal"])
                    continue
                with self.assertRaises(mod.Blind) as cm:
                    mod.snapshot(src, "file:x.db", out)
                self.assertIn(f"{bad} is larger than {limit} bytes", str(cm.exception))
                self.assertEqual(os.listdir(out), [], "a BLIND snapshot writes nothing")
        mod.COPY_LIMIT = None
        meminfo = os.path.join(d, "meminfo")
        with open(meminfo, "w") as fh:
            fh.write("MemTotal:       9999 kB\nMemAvailable:    1600 kB\n")
        mod._MEMINFO = meminfo
        mod._BUDGET_LIMIT = 10
        self.assertEqual(mod.copy_limit(), 1600 * 1024 // mod.MEMORY_DIVISOR)
        self.assertEqual(mod.memory_budget(), 10, "control: the blob budget is lowered")

    def test_r11_unresolvable_path_is_blind(self):
        """Review r6 F2: the path of a copy is resolved before its parts are read (sqlite keeps the
        -wal and -journal next to the TARGET of a link); a path that cannot be resolved (a link
        loop) is BLIND, never read and never 'absent'."""
        mod = self._module()
        d = os.path.join(self.fx.root, "loop")
        os.mkdir(d)
        a, b = os.path.join(d, "a.db"), os.path.join(d, "b.db")
        os.symlink(b, a)
        os.symlink(a, b)
        with self.assertRaises(mod.Blind) as cm:
            mod.read_db(a, "file:a.db", "CON", mod.Scan("CON"))
        self.assertIn("database copy file:a.db: the path cannot be resolved", str(cm.exception))

    def test_r11_super_journal_is_blind_and_deletes_nothing(self):
        """Review r6 note (measured on revision 10: the tool DELETED the file a journal named): a
        hot journal that names a super-journal (a multi-database commit) is BLIND. sqlite would
        decide by a file outside the copy whether to roll back, and after a roll back it deletes
        that file when no journal still names it."""
        for k, exists in enumerate((True, False)):
            with self.subTest(super_journal_exists=exists):
                n = 920 + k
                p = self._hot(n)
                decoy = os.path.join(self.fx.root, f"decoy-{n}")
                if exists:
                    with open(decoy, "wb") as fh:
                        fh.write(b"not a list of journals\0")
                _append_super(p + "-journal", decoy.encode())
                q = self._check(n, p)
                self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
                self.assertIn("BLIND", q.stdout + q.stderr)
                self.assertIn("names a super-journal", q.stdout + q.stderr)
                self.assertEqual(os.path.exists(decoy), exists, "the run changed the super-journal")

    def test_r11_super_journal_in_a_journal_that_is_not_hot_is_read(self):
        """Control: sqlite plays a journal back only when it is hot, and a journal whose first byte
        is 0 is not (journal_mode=PERSIST leaves one behind with its tail, and a super-journal
        record in it, intact). sqlite neither rolls back nor reads the record: the copy is read
        as the file holds it and nothing outside the copy is touched."""
        n = 950
        p = self._hot(n)
        decoy = os.path.join(self.fx.root, "decoy-cold")
        with open(decoy, "wb") as fh:
            fh.write(b"not a list of journals\0")
        _append_super(p + "-journal", decoy.encode())
        with open(p + "-journal", "r+b") as fh:
            fh.write(b"\0")
        q = self._check(n, p)
        self.assertNotIn("BLIND", q.stdout + q.stderr)
        # not rolled back: the file is read as it holds the interrupted change (XXX-000), so the
        # committed id is not there; exit 2 is only the PARTIAL of --no-tree-scan
        self.assertIn(f"CON-{n}: not found", q.stdout, q.stdout + q.stderr)
        self.assertTrue(os.path.exists(decoy))

    def test_r11_super_journal_checksum_either_char_sign(self):
        """sqlite sums the super-journal name as C 'char': signed on x86-64, unsigned on arm64. A
        name with a byte above 0x7f whose record matches only the UNSIGNED sum is still BLIND (the
        tool does not know which sqlite will play the journal back)."""
        n = 960
        p = self._hot(n)
        _append_super(p + "-journal", os.path.join(self.fx.root, "d\xe9coy").encode("utf-8"), signed=False)
        q = self._check(n, p)
        self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
        self.assertIn("names a super-journal", q.stdout + q.stderr)

    def test_r11_super_journal_bad_checksum_is_read(self):
        """Control: a super-journal record that sqlite ignores (a checksum that does not match, a
        length of 0, a length past the start of the journal: pager.c readSuperJournal) is not a
        super-journal: sqlite rolls back and touches nothing outside the copy, so the copy is read
        and the row found. The two length cases carry a checksum that WOULD match the name a
        missing length check slices (the empty name; every byte before the record)."""
        import struct
        decoy = os.path.join(self.fx.root, "decoy-bad")
        with open(decoy, "wb") as fh:
            fh.write(b"not a list of journals\0")
        for k, case in enumerate(("bad-checksum", "zero-length", "length-past-start")):
            with self.subTest(case=case):
                n = 930 + k
                p = self._hot(n)
                j = p + "-journal"
                if case == "bad-checksum":
                    _append_super(j, decoy.encode(), good=False)
                else:
                    with open(j, "rb") as fh:
                        body = fh.read()
                    length, ck = (0, 0) if case == "zero-length" else (
                        0xFFFFFFFF, sum(c - 256 if c >= 128 else c for c in body) & 0xFFFFFFFF)
                    with open(j, "ab") as fh:
                        fh.write(struct.pack(">II", length, ck) + _JOURNAL_MAGIC)
                q = self._check(n, p)
                self.assertEqual(q.returncode, 1, q.stdout + q.stderr)
                self.assertIn(f"CON-{n}: USED", q.stdout)
        self.assertTrue(os.path.exists(decoy))

    def test_r11_f6_token_equivalent_stale_content_is_a_documented_limit(self):
        """Characterisation of a documented limit (review r6 F6, guide 'Limits'): an external
        content table changed after indexing to text that tokenises the same ('see con 940'
        against 'see CON-940') passes the integrity check; the index keeps tokens, not text, so
        the id is not read. If this test fails the limit is gone: update the guide."""
        for k, (m, idc) in enumerate((("fts4", "docid"), ("fts5", "rowid"))):
            with self.subTest(module=m):
                n = 940 + k
                p = os.path.join(self.fx.root, f"f6-{m}.db")
                write_db(p, [])
                _sql("CREATE TABLE t (body TEXT)", f"INSERT INTO t(rowid, body) VALUES (3, 'see con {n}')",
                     f"CREATE VIRTUAL TABLE e USING {m}(body, content='t')",
                     f"INSERT INTO e({idc}, body) VALUES (3, 'see CON-{n}')")(p)
                q = self._check(n, p)
                self.assertEqual(q.returncode, 2, q.stdout + q.stderr)   # free but PARTIAL
                self.assertIn(f"CON-{n}: not found", q.stdout)
                self.assertNotIn("CANNOT READ", q.stderr)


class _ConProxy:
    """A real connection with one change: the catalogue statement (PRAGMA main.table_list, revision 13)
    gets `extra` rows ((name, type) pairs, listed as schema main), and the attributes in `hide` are
    missing (an older Python without getconfig/setconfig)."""

    def __init__(self, con, extra=(), hide=()):
        object.__setattr__(self, "_c", con)
        object.__setattr__(self, "_extra", list(extra))
        object.__setattr__(self, "_hide", set(hide))

    def __getattr__(self, a):
        if a in self._hide:
            raise AttributeError(a)
        return getattr(self._c, a)

    def __setattr__(self, a, v):
        setattr(self._c, a, v)

    def execute(self, sql, *args):
        cur = self._c.execute(sql, *args)
        if "table_list" not in sql:
            return cur
        rows = cur.fetchall() + [(b"main", n, t, 0, 0, 0) for n, t in self._extra]

        class _Rows:
            def fetchall(self_inner):
                return list(rows)

            def __iter__(self_inner):
                return iter(list(rows))
        return _Rows()


class Round12Test(unittest.TestCase):
    """Revision 12, the answer to review r7 of revision 11 (NO-GO; the class 'state the tool
    executes or trusts from inside the database' a second time). The members that are not cells of
    DB_READ_RULES: the end-to-end attack (N1), the three layers of the stored-NULL proof one by one
    (L1 inert connection, L2 no trigger on the shadow table, L3 the rows are unchanged), an unknown
    catalogue kind, the copy-part checks of review r7 (RR2, RR3, RR4, RR16), and the text of a
    read that raises after both integrity checks pass (the M4 survivor of the named mutation run)."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = Round10Test._module
    _hot = Round11Test._hot
    _check = Round11Test._check

    def test_r12_rules_cover_every_member(self):
        keys = {r[0] for r in DB_READ_RULES}
        for m in ("fts5", "fts4"):
            for attack in ("table", "view"):
                self.assertIn(f"contentless_{m}_trigger_decoy_{attack}", keys)
            self.assertIn(f"stored_{m}_null_raise_trigger", keys)
        for k in ("contentless_fts5_decoy_view_proof_fails", "contentless_fts5_decoy_check_proof_fails",
                  "external_fts5_decoy_content_table", "forged_covering_index_rowid",
                  "forged_covering_index_without_rowid", "forged_covering_index_items",
                  "forged_covering_index_shared_page", "forged_table_root_shared", "forged_table_root_orphan",
                  "items_is_a_view",
                  "items_is_a_view_other_case",
                  "items_is_fts5", "items_generated_atm_id", "generated_column_other_table",
                  "forged_unknown_collation", "utf16_database", "user_function_in_check",
                  "unknown_collation_in_index", "user_function_in_generated_column",
                  "user_function_in_index_expression", "user_function_in_partial_index",
                  "runtime_error_in_generated_column"):
            self.assertIn(k, keys)

    def _write(self, name, *stmts):
        p = os.path.join(self.fx.root, name)
        write_db(p, [])
        _sql(*stmts)(p)
        return p

    def _read(self, mod, p):
        scan = mod.Scan("CON")
        mod.read_db(p, "file:" + p, "CON", scan)
        return scan, {u["path"].rsplit(":", 1)[1]: u["reason"] for u in scan.unreadable}

    def test_r12_trigger_decoy_never_issues_a_used_id(self):
        """N1 end to end (review r7, measured on revision 11: `next` printed the id the database
        holds and `reserve` took it). A contentless c holds CON-8 (the id `next` would issue) and a
        decoy table c_content whose trigger empties c when the proof writes the decoy. The full scan
        must not issue CON-008, `check` must not call it free and `reserve` must take nothing."""
        create, row = _R12_CONTENTLESS["fts5"]
        _sql(create, row.format(n=8).replace("see CON-8", "old item CON-8 kept here"),
             *_R12_DECOYS["fts5"]["table"])(self.fx.db)
        label = "database:worktree:docs/workable_items.db:c: "
        p = self.fx.tool("next")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertNotIn("CON-008", p.stdout)
        self.assertIn("CANNOT READ: " + label + _R12_TRIGGER_REASON, p.stderr)
        p = self.fx.tool("check", "CON-8")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("UNKNOWN", p.stdout)
        p = self.fx.tool("reserve", "--purpose", "probe")
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/reserved/"), "")

    def test_r12_inert_connection(self):
        """L1: _make_inert turns triggers and foreign-key actions off; _is_inert reads both back
        at the point of use (measured, both builds: an ON UPDATE CASCADE runs with triggers off
        when foreign_keys is on, so foreign keys are turned off too)."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        self.assertFalse(mod._is_inert(con), "control: a fresh connection runs triggers")
        con.execute("PRAGMA foreign_keys = ON")
        mod._make_inert(con)
        self.assertTrue(mod._is_inert(con))
        self.assertFalse(con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER))
        self.assertEqual(con.execute("PRAGMA foreign_keys").fetchone()[0], 0)
        con.execute("PRAGMA foreign_keys = ON")
        self.assertFalse(mod._is_inert(con), "foreign keys back on: not inert")
        con.execute("PRAGMA foreign_keys = OFF")
        self.assertTrue(mod._is_inert(con))
        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER, True)
        self.assertFalse(mod._is_inert(con), "triggers back on: not inert")
        raw = sqlite3.connect(":memory:")
        self.addCleanup(raw.close)
        bare = _ConProxy(raw, hide=("getconfig", "setconfig"))
        mod._make_inert(bare)   # an older Python: nothing to turn off with, no exception
        self.assertFalse(mod._is_inert(bare), "no getconfig: inertness cannot be read, not inert")

    def _stored_null_db(self, n):
        return self._write(f"sn{n}.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                           f"INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-{n}')")

    def test_r12_proof_refused_when_connection_not_inert(self):
        """L1 knock-out: with triggers left on, or foreign keys turned back on, the NULL of a stored
        table is not proven (the proof would run code from the database): x CANNOT READ, the id is
        still read from x_content. Control: the unchanged reader proves it and reads x."""
        mod = self._module()
        p = self._stored_null_db(970)
        scan, bad = self._read(mod, p)
        self.assertEqual(bad, {}, "control: an inert connection proves the stored NULL")
        self.assertIn(970, scan.mentioned)
        make = mod._make_inert
        for case, patched in (("triggers left on", lambda con: None),
                              ("foreign keys on", lambda con: (make(con), con.execute("PRAGMA foreign_keys = ON")))):
            with self.subTest(case=case):
                mod._make_inert = patched
                scan, bad = self._read(mod, p)
                self.assertTrue(bad.get("x", "").startswith(_R12_NOT_INERT_REASON), bad)
                self.assertIn(970, scan.mentioned, "the id is still read from x_content")
        mod._make_inert = make

    def test_r12_l2_trigger_on_shadow_table(self):
        """L2 alone (L1 knocked out): a trigger on the shadow table (named in any letter case) is
        refused before the proof writes."""
        mod = self._module()
        mod._make_inert = lambda con: None
        mod._is_inert = lambda con: True
        mod._views_off = lambda con: True   # revision 13: L1 knocked out means views too
        for attack in ("table", "view"):
            with self.subTest(attack=attack):
                create, row = _R12_CONTENTLESS["fts5"]
                p = self._write(f"l2{attack}.db", create, row.format(n=971), *_R12_DECOYS["fts5"][attack])
                scan, bad = self._read(mod, p)
                self.assertTrue(bad.get("c", "").startswith(_R12_TRIGGER_REASON), bad)
        p = self._write("l2case.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                        "INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-972')",
                        _R12_RAISE.replace("ON x_content", "ON X_Content"))
        scan, bad = self._read(mod, p)
        self.assertTrue(bad.get("x", "").startswith(_R12_TRIGGER_REASON), "a trigger named in other case")
        # A schema row whose type is written 'TRIGGER' (measured, sqlite 3.46.1 and 3.53.1: sqlite
        # loads it and the trigger still runs; the whole-file integrity check says ok).
        p = self._write("l2type.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                        "INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-978')", _R12_RAISE,
                        "PRAGMA writable_schema = ON", "UPDATE sqlite_schema SET type = 'TRIGGER' WHERE name = 'r'")
        raw = sqlite3.connect(p)
        self.assertEqual(raw.execute("SELECT type FROM sqlite_schema WHERE name = 'r'").fetchall(), [("TRIGGER",)],
                         "precondition: the type is written in capitals")
        raw.close()
        scan, bad = self._read(mod, p)
        self.assertTrue(bad.get("x", "").startswith(_R12_TRIGGER_REASON), ("a type written 'TRIGGER'", bad))

    def test_r12_l2_table_names_of_any_type(self):
        """L2 compares a table name sqlite returns as str (a connection whose text_factory is not
        bytes) as its UTF-8 bytes, never skips it, and lists a trigger whose table name is neither
        str nor bytes (fail closed). Found in self-review of revision 12: the first draft skipped
        every name that was not bytes, so L2 depended on the connection's text_factory."""
        mod = self._module()
        p = self._write("l2types.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)", "CREATE TABLE other (v TEXT)",
                        _R12_RAISE, "CREATE TRIGGER o BEFORE UPDATE ON other BEGIN SELECT 1; END")
        con = sqlite3.connect(p)   # the default text_factory: names come back as str
        try:
            self.assertEqual(mod._shadow_triggers(con, b"x"), ["r"], "a str table name is compared, not skipped")
            self.assertEqual(mod._shadow_triggers(con, b"y"), [], "control: a trigger on another table is not listed")
            con.text_factory = bytes
            self.assertEqual(mod._shadow_triggers(con, b"x"), [b"r"], "bytes names, as the reader uses them")
        finally:
            con.close()

        class _Con:   # a stub (unit level): a schema row whose table name is neither str nor bytes
            def execute(self, sql):
                return [("t", 5)]
        self.assertEqual(mod._shadow_triggers(_Con(), b"x"), ["t"], "a name of another type is listed")

    def test_r12_trigger_on_another_table_name_is_blind(self):
        """A trigger whose schema row names another table than its SQL does (measured, sqlite
        3.46.1 and 3.53.1: 'malformed database schema') cannot hide from the shadow-table check:
        sqlite refuses the whole copy, which is BLIND, never read. A pin of sqlite's own check."""
        n = 979
        p = self._write("l2name.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                        f"INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'see CON-{n}')", _R12_RAISE,
                        "PRAGMA writable_schema = ON",
                        "UPDATE sqlite_schema SET tbl_name = 'elsewhere' WHERE name = 'r'")
        q = self.fx.tool("check", f"CON-{n}", "--no-tree-scan", "--db", p)
        self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
        self.assertIn("BLIND", q.stdout + q.stderr)
        self.assertIn("malformed database schema", q.stdout + q.stderr)

    def test_r12_runtime_error_after_checks_is_blind_with_its_text(self):
        """A read that raises AFTER the whole-file and the per-table check pass (a VIRTUAL generated
        column whose built-in expression overflows; measured, both builds) is BLIND through
        read_db's read handler, with sqlite's own error text, never 'free'. Found by the named
        mutation run of revision 12: M4 (that handler silenced) survived, because the 'not a
        database' fixture of test_unreadable_db_copy_is_blind is now BLIND earlier, in the
        whole-file check, and no test reached the handler."""
        n = 990
        p = self._write("rterr.db")
        _runtime_error_column(n)(p)
        for cmd in (("check", f"CON-{n}"), ("next",)):
            with self.subTest(cmd=cmd[0]):
                q = self.fx.tool(*cmd, "--no-tree-scan", "--db", p,
                                 *(["--allow-partial"] if cmd[0] == "next" else []))
                out = q.stdout + q.stderr
                self.assertEqual(q.returncode, 2, out)
                self.assertIn("BLIND", out)
                self.assertIn("cannot be read: integer overflow", out)
                self.assertNotIn("b-tree check", out, "the read handler, not the whole-file check")

    def test_r12_raise_trigger_reason(self):
        """N1 (L2), with every layer on: a stored table whose shadow table carries a trigger (a
        BEFORE UPDATE RAISE) is CANNOT READ with the trigger reason, never proven; its id is still
        read from x_content. (Review r7's one-line fix, triggers off only, proves and reads x.)"""
        for k, (m, idc) in enumerate((("fts5", "rowid"), ("fts4", "docid"))):
            with self.subTest(module=m):
                n = 986 + k
                p = self._write(f"raise{m}.db", f"CREATE VIRTUAL TABLE x USING {m}(a, b)",
                                f"INSERT INTO x({idc}, a, b) VALUES (3, NULL, 'see CON-{n}')", _R12_RAISE)
                q = self.fx.tool("next", "--no-tree-scan", "--allow-partial", "--db", p)
                self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
                self.assertIn(f"CANNOT READ: database:file:{p}:x: " + _R12_TRIGGER_REASON, q.stderr)
                q = self.fx.tool("check", f"CON-{n}", "--no-tree-scan", "--db", p)
                self.assertEqual(q.stdout.strip(),
                                 f"CON-{n}: USED (database-text:file:{p}:x_content) (PARTIAL: --no-tree-scan)")

    def test_r12_l3_rows_changed_by_the_proof(self):
        """L3 alone (L1 and L2 knocked out): the decoy's trigger runs and empties c while the proof
        writes; the rows read back differ from the rows read before (with the NULL cells now '00'):
        CANNOT READ, never 'free'. This is the independent count cross-check."""
        mod = self._module()
        mod._make_inert = lambda con: None
        mod._is_inert = lambda con: True
        mod._views_off = lambda con: True   # revision 13: L1 knocked out means views too
        mod._shadow_triggers = lambda con, name: []
        for attack in ("table", "view"):
            with self.subTest(attack=attack):
                create, row = _R12_CONTENTLESS["fts5"]
                p = self._write(f"l3{attack}.db", create, row.format(n=973), *_R12_DECOYS["fts5"][attack])
                scan, bad = self._read(mod, p)
                self.assertTrue(bad.get("c", "").startswith(_R12_ROWS_CHANGED_REASON), bad)
                self.assertNotIn(973, scan.mentioned)
        # A stored table whose trigger changes a cell the proof did not write (another column; the
        # proven column of a row that is not NULL): the rows differ, never 'proven'.
        for case, rows, trig in (
                ("other column", ("(3, NULL, 'see CON-976')",),
                 "UPDATE x_content SET c1 = 'other' WHERE id = new.id"),
                ("kept value", ("(3, NULL, 'p')", "(4, 'q', 'p')"),
                 "UPDATE x_content SET c0 = 'zz' WHERE c0 = 'q'")):
            with self.subTest(case=case):
                p = self._write(f"l3{case.replace(' ', '')}.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                                *(f"INSERT INTO x(rowid, a, b) VALUES {r}" for r in rows),
                                f"CREATE TRIGGER t AFTER UPDATE ON x_content BEGIN {trig}; END")
                scan, bad = self._read(mod, p)
                self.assertTrue(bad.get("x", "").startswith(_R12_ROWS_CHANGED_REASON), (case, bad))

    def test_r12_integrity_error_is_cannot_read(self):
        """An integrity check that fails with an error (not a report) is CANNOT READ for that table,
        never a pass; the error text is shown."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE TABLE notes (v TEXT)")
        con.execute("INSERT INTO notes VALUES ('CON-977')")

        class _Failing(_ConProxy):
            def execute(self, sql, *args):
                if "integrity_check" in sql:
                    raise sqlite3.OperationalError("disk I/O error")
                return _ConProxy.execute(self, sql, *args)
        found, bad = mod.read_tables(_Failing(con), "CON")
        self.assertIn(("notes", _R12_INTEGRITY_REASON + "disk I/O error): its rows are not trusted"), bad)
        self.assertEqual(found, [], "the table is not read")
        found, bad = mod.read_tables(_ConProxy(con), "CON")
        self.assertEqual(bad, [], "control")
        self.assertTrue(found, "control: the id is read")

    def test_r12_btree_check(self):
        """The whole-file b-tree check (_structure): a row that starts with '*** in database ' is
        page damage (returned as 'fails (...)'), any other row is a per-table or full-text message
        (left to the reader, None), an error is 'cannot run (...)' (never a pass); rows may be bytes
        or text. End to end: a table whose root page is pointed at another table's b-tree makes the
        copy BLIND with the check's own text, and so does schema code naming a function sqlite lacks
        (the check cannot run; the rule user_function_in_check reads every copy source)."""
        mod = self._module()

        class _Fixed:
            def __init__(self, rows=None, error=None):
                self.rows, self.error = rows, error

            def execute(self, sql, *args):
                if self.error:
                    raise self.error
                rows = self.rows

                class _R:
                    def fetchall(self_inner):
                        return list(rows)
                return _R()
        for rows, want in (([(b"ok",)], None), ([("ok",)], None),
                           ([(b"unable to validate the inverted index for FTS4 table main.c: SQL logic error",)],
                            None),
                           ([("wrong # of entries in index notes_ab",), ("row 1 missing from index notes_ab",)],
                            None),
                           ([(b"*** in database main ***\nPage 2: never used",)],
                            "fails (*** in database main *** Page 2: never used)"),
                           ([("x",), ("*** in database main ***\n2nd reference to page 3",)],
                            "fails (*** in database main *** 2nd reference to page 3)")):
            with self.subTest(rows=rows):
                self.assertEqual(mod._structure(_Fixed(rows)), want)
        self.assertEqual(mod._structure(_Fixed(error=sqlite3.OperationalError("disk I/O error"))),
                         "cannot run (disk I/O error)")
        p = os.path.join(self.fx.root, "btree.db")
        write_db(p, [])
        _sql("CREATE TABLE notes (v TEXT)", "INSERT INTO notes VALUES ('see CON-973')",
             "CREATE TABLE other (v TEXT)", "INSERT INTO other VALUES ('x')")(p)
        _point_table("notes", "other", False, "CON-973")(p)
        r = self.fx.tool("check", "CON-973", "--no-tree-scan", "--db", p)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("BLIND", r.stdout + r.stderr)
        self.assertIn("b-tree check of the whole file fails (*** in database main *** 2nd reference "
                      "to page", r.stdout + r.stderr)
        q = os.path.join(self.fx.root, "nofn.db")
        write_db(q, [])
        _forged_schema_code("CREATE TABLE notes (v TEXT CHECK (no_such_fn(v) IS NOT NULL))", None, 972)(q)
        r = self.fx.tool("check", "CON-972", "--no-tree-scan", "--db", q)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("BLIND", r.stdout + r.stderr)
        self.assertIn("b-tree check of the whole file cannot run (unknown function: no_such_fn())",
                      r.stdout + r.stderr)

    def test_r12_l3_keeps_a_proven_null(self):
        """L3 control: a stored table with NULL cells in two rows and equal other cells is proven
        (the check compares the rows as a multiset, no rowid); an FTS4 uncompress function that
        changes '00' (upper keeps it, unhex does not) is still proven: one value for every proven
        cell."""
        mod = self._module()
        p = self._write("l3ok.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                        "INSERT INTO x(rowid, a, b) VALUES (3, NULL, 'same')",
                        "INSERT INTO x(rowid, a, b) VALUES (4, NULL, 'same')",
                        "INSERT INTO x(rowid, a, b) VALUES (5, 'see CON-974', 'same')")
        scan, bad = self._read(mod, p)
        self.assertEqual(bad, {})
        self.assertIn(974, scan.mentioned)
        for comp, unc in _COMPRESS:
            with self.subTest(compress=comp):
                p = self._write(f"l3{comp}.db", f"CREATE VIRTUAL TABLE x USING fts4(a, b, compress={comp}, "
                                f"uncompress={unc})", "INSERT INTO x(docid, a, b) VALUES (3, NULL, 'see CON-975')")
                scan, bad = self._read(mod, p)
                self.assertEqual(bad, {})
                self.assertEqual(scan.mentioned.get(975), "database-text:file:" + p + ":x")

    def test_r12_unknown_catalogue_kind_is_cannot_read(self):
        """A catalogue kind this tool does not know (sqlite lists table, shadow, virtual and view
        today) is CANNOT READ, never skipped as if it held no rows."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE TABLE notes (v TEXT)")
        found, bad = mod.read_tables(_ConProxy(con, extra=[(b"strange", b"materialized")]), "CON")
        self.assertIn(("strange", "a table of a kind this tool does not know (materialized): it is not read"),
                      bad)
        found, bad = mod.read_tables(_ConProxy(con), "CON")
        self.assertEqual(bad, [], "control")

    def test_r12_vanished_copy_is_blind_with_its_text(self):
        """Review r7 N6 (mutant RR16): a copy whose file disappears while it is read is BLIND with
        the text that says so."""
        mod = self._module()
        d = tempfile.mkdtemp(dir=self.fx.root)
        src = os.path.join(self.fx.root, "gone.db")
        write_db(src, [])
        mod._read_part = lambda path, label: None
        with self.assertRaises(mod.Blind) as cm:
            mod.snapshot(src, "file:gone.db", d)
        self.assertEqual(str(cm.exception), "database copy file:gone.db disappeared while it was read")
        self.assertEqual(os.listdir(d), [])

    def test_r12_super_journal_signed_byte_0x80(self):
        """Review r7 N2 (mutant RR3): a name with the byte 0x80 (Cyrillic 'р' is d1 80) whose record
        carries the SIGNED sum (x86-64) is BLIND: 0x80 is -128 as a signed char."""
        n = 980
        p = self._hot(n)
        name = os.path.join(self.fx.root, "рezerva").encode("utf-8")
        self.assertIn(0x80, name, "precondition: the name holds the byte 0x80")
        _append_super(p + "-journal", name, signed=True)
        q = self._check(n, p)
        self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
        self.assertIn("BLIND", q.stdout + q.stderr)
        self.assertIn("names a super-journal", q.stdout + q.stderr)

    def test_r12_super_journal_negative_signed_sum(self):
        """Review r7 N2 (mutant RR4): a name whose SIGNED sum is negative (many bytes above 0x7f, no
        0x80) matches only after masking to 32 bits: BLIND."""
        n = 981
        p = self._hot(n)
        part = "сопственикподаци"
        name = os.path.join(self.fx.root, part).encode("utf-8")
        while sum(c - 256 if c >= 128 else c for c in name) >= 0:
            part += "сопственикподаци"
            name = os.path.join(self.fx.root, part).encode("utf-8")
        self.assertNotIn(0x80, name, "precondition: no 0x80 (that is the RR3 case)")
        self.assertLess(sum(c - 256 if c >= 128 else c for c in name), 0, "precondition: negative sum")
        _append_super(p + "-journal", name, signed=True)
        q = self._check(n, p)
        self.assertEqual(q.returncode, 2, q.stdout + q.stderr)
        self.assertIn("names a super-journal", q.stdout + q.stderr)

    def test_r12_super_journal_length_boundary(self):
        """Review r7 N5 (mutant RR2): sqlite accepts a super-journal name that fills the journal up to
        its 16-byte trailer (pager.c readSuperJournal rejects only len > szJ-16): BLIND. Control:
        one byte longer than that is no record, the copy is read and its row found."""
        import struct
        decoy = os.path.join(self.fx.root, "decoy-rr2").encode()
        ck = sum(c - 256 if c >= 128 else c for c in decoy) & 0xFFFFFFFF
        for k, (length, want) in enumerate(((len(decoy), 2), (len(decoy) + 1, 1))):
            with self.subTest(length=length):
                n = 982 + k
                d = os.path.join(self.fx.root, str(n))
                os.mkdir(d)
                p = os.path.join(d, "w.db")
                write_db(p, [(f"CON-{n}", "row", "t")])
                with open(p + "-journal", "wb") as fh:
                    fh.write(decoy + struct.pack(">II", length, ck) + _JOURNAL_MAGIC)
                q = self._check(n, p)
                self.assertEqual(q.returncode, want, q.stdout + q.stderr)
                if want == 2:
                    self.assertIn("names a super-journal", q.stdout + q.stderr)
                else:
                    self.assertIn(f"CON-{n}: USED", q.stdout)


def _sql_targets(sql):
    """The names a SQL string takes after FROM, JOIN, INTO and UPDATE (an f-string placeholder is `{}`),
    and every pragma_* / json_* / generate_series / dbstat / sqlite_dbpage / fts5vocab word in it: the
    places where sqlite resolves a NAME and an object of the database under inspection could take it
    (revision 13, review r8 F1). Returns (targets, risky words)."""
    flat = re.sub(r"\s+", " ", sql)
    targets = re.findall(r"\b(?:FROM|JOIN|INTO|UPDATE) ([^\s(,;]+)", flat, flags=re.I)
    risky = re.findall(r"\b(?:pragma_\w*|json_\w+|generate_series|dbstat|sqlite_dbpage|fts5vocab|"
                       r"fts4aux|sqlite_stmt)\b", flat, flags=re.I)
    return targets, risky


def _executed_sql(tree):
    """Every SQL text in the module: each string constant and f-string (placeholders `{}`) that starts
    with a SQL verb, wherever it is used (passed to .execute() directly or kept in a variable first, as
    the integrity-check INSERT is). A control-needled census (the test checks the needles)."""
    import ast
    verb = re.compile(r"^\s*(SELECT|INSERT|UPDATE|DELETE|PRAGMA|REPLACE|CREATE|DROP|ALTER|ATTACH)\b")
    out = []
    parts = {id(v) for node in ast.walk(tree) if isinstance(node, ast.JoinedStr) for v in node.values}
    for node in ast.walk(tree):
        text = None
        if id(node) in parts:   # a piece of an f-string: the whole f-string is taken below
            continue
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            text = node.value
        elif isinstance(node, ast.JoinedStr):
            text = "".join(v.value if isinstance(v, ast.Constant) else "{}" for v in node.values)
        if text is not None and verb.match(text):
            out.append(text)
    return out


_SAFE_TARGET = re.compile(r"^main\.(sqlite_schema|items|\{\})$")


class Round13Test(unittest.TestCase):
    """Revision 13, the answer to review r8 of revision 12 (NO-GO; the class 'anything the allocator asks
    of, or executes from inside, the database under inspection can be forged, shadowed or made
    state-dependent'). The members that are not cells of DB_READ_RULES: the census of the names the
    tool resolves (F1), the views-off connection and its fail-closed fallback (F2), the state-dependent
    schema constructs sqlite refuses or the reader never evaluates (F2), the direct tests of
    _rows_changed (F4), a malformed reservation ref (F5) and a trigger on a longer table name (F6)."""

    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = Round10Test._module
    _write = Round12Test._write
    _read = Round12Test._read

    def test_r13_rules_cover_every_member(self):
        keys = {r[0] for r in DB_READ_RULES}
        for name in ("pragma_table_list", "pragma_table_xinfo", "pragma_table_info", "pragma_integrity_check",
                     "pragma_foreign_keys", "pragma_index_list"):
            for kind in ("table", "view"):
                self.assertIn(f"r13_shadow_{name}_{kind}", keys)
        for m in ("fts5", "fts4"):
            for k in ("changes_zero", "total_changes_zero", "changes_not_one"):
                self.assertIn(f"r13_view_content_{m}_{k}", keys)
        for k in ("unindexed_first", "two_unindexed_first", "unindexed_between", "unindexed_then_indexed_pair",
                  "unindexed_last"):
            self.assertIn(f"r13_contentless_unindexed_{k}", keys)
        for k in ("r13_forged_index_right_counts", "r13_trigger_on_longer_table_name"):
            self.assertIn(k, keys)

    def test_r13_shadowing_is_real_and_the_catalogue_ignores_it(self):
        """Control: in this sqlite a view or table named pragma_table_list DOES answer the query
        'SELECT ... FROM pragma_table_list' (the revision-12 form). The catalogue the tool uses is the
        statement PRAGMA main.table_list and does not."""
        mod = self._module()
        for kind, ddl in (("view", "CREATE VIEW pragma_table_list AS SELECT 'main' AS schema, 'items' AS name, "
                                   "'table' AS type"),
                          ("table", "CREATE TABLE pragma_table_list (schema TEXT, name TEXT, type TEXT)")):
            with self.subTest(kind=kind):
                con = sqlite3.connect(":memory:")
                self.addCleanup(con.close)
                con.execute("CREATE TABLE items (atm_id TEXT)")
                con.execute("CREATE TABLE notes (v TEXT)")
                con.execute(ddl)
                if kind == "table":
                    con.execute("INSERT INTO pragma_table_list VALUES ('main', 'items', 'table')")
                old = con.execute("SELECT name FROM pragma_table_list WHERE schema = 'main'").fetchall()
                self.assertEqual(old, [("items",)], "control: the old query is answered by the database itself")
                con.text_factory = bytes
                names = [n for n, t in mod._catalogue(con)]
                self.assertIn(b"notes", names)
                self.assertIn(b"pragma_table_list", names, "the lying object is just another table or view")
                self.assertEqual(names, sorted(names))

    def test_r13_catalogue_ignores_other_schemas(self):
        """_catalogue keeps the rows of schema main only (a row of another schema is not a table of this
        file); a str schema (a connection whose text_factory is not bytes) is accepted too."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE TABLE a (v TEXT)")
        con.text_factory = bytes
        self.assertEqual([n for n, t in mod._table_list(con)], [b"a", b"sqlite_schema"])
        proxy = _ConProxy(con, extra=[(b"zz_main", b"table")])
        self.assertIn(b"zz_main", [n for n, t in mod._table_list(proxy)], "control: main rows are kept")

        class _Other(_ConProxy):
            def execute(self, sql, *args):
                if "table_list" in sql:
                    return [(b"temp", b"in_temp", b"table", 1, 0, 0), ("main", "as_str", "table", 1, 0, 0)]
                return _ConProxy.execute(self, sql, *args)
        names = [n for n, t in mod._table_list(_Other(con))]
        self.assertEqual(names, ["as_str"], "another schema is ignored, a str 'main' is kept")

    def test_r13_every_executed_statement_names_nothing_the_database_can_take(self):
        """F1 as a CLASS, not an instance: every SQL text the tool passes to .execute() is harvested from its
        syntax tree and the names it takes after FROM, JOIN, INTO and UPDATE must be `main.sqlite_schema`,
        `main.items` or a placeholder (a quoted catalogue name, always `main.`-qualified); no pragma_* or
        other eponymous table-valued function appears (sqlite resolves a real table or view of that name
        first). Control needles: the harvest finds the catalogue statement and the integrity check
        (positive), no fabricated one (negative), and the checker flags the revision-12 query and a bare
        {q} (it must not be a pass-everything)."""
        import ast
        with open(TOOL, encoding="utf-8") as fh:
            tool_src = fh.read()
        sqls = _executed_sql(ast.parse(tool_src))
        self.assertIn("PRAGMA main.table_list", sqls, "positive needle: the harvest sees the catalogue statement")
        self.assertTrue(any("integrity_check" in x for x in sqls), "positive needle: and the integrity check")
        self.assertTrue(any(x.lstrip().startswith("INSERT INTO") and "integrity-check" in x for x in sqls),
                        "positive needle: and the INSERT that is kept in a variable before it is executed")
        self.assertFalse(any("FABRICATED" in x for x in sqls), "negative needle")
        self.assertGreater(len(sqls), 10)
        old_target, old_risky = _sql_targets("SELECT name, type FROM pragma_table_list WHERE schema = 'main'")
        self.assertTrue(old_risky and not _SAFE_TARGET.match(old_target[0]), "the checker flags the old query")
        self.assertFalse(_SAFE_TARGET.match(_sql_targets("INSERT INTO {} VALUES (1)")[0][0].replace("{}", "x")))
        self.assertFalse(_SAFE_TARGET.match("changes"), "a name that is not main.-qualified is flagged")
        seen = 0
        for sql in sqls:
            targets, risky = _sql_targets(sql)
            self.assertEqual(risky, [], sql)
            for t in targets:
                seen += 1
                self.assertRegex(t, _SAFE_TARGET, f"{sql!r} names {t!r}")
        self.assertGreater(seen, 5, "the census found the statements that name a table")

    def test_r13_inert_connection_switches_views_and_schema_functions_off(self):
        """L1 grows (revision 13): _make_inert also switches views off (SQLITE_DBCONFIG_ENABLE_VIEW; sqlite
        then refuses every read through a view) and untrusted schema functions off
        (SQLITE_DBCONFIG_TRUSTED_SCHEMA). _views_off reads the first back; a fresh connection is not."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE TABLE base (x)")
        con.execute("INSERT INTO base VALUES (1)")
        con.execute("CREATE VIEW v AS SELECT x FROM base")
        self.assertFalse(mod._views_off(con), "control: a fresh connection reads through views")
        self.assertEqual(con.execute("SELECT x FROM v").fetchall(), [(1,)])
        self.assertTrue(con.getconfig(sqlite3.SQLITE_DBCONFIG_TRUSTED_SCHEMA), "control: schema functions trusted")
        mod._make_inert(con)
        self.assertTrue(mod._views_off(con))
        self.assertFalse(con.getconfig(sqlite3.SQLITE_DBCONFIG_TRUSTED_SCHEMA))
        with self.assertRaisesRegex(sqlite3.Error, "prohibited"):
            con.execute("SELECT x FROM v").fetchall()
        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_VIEW, True)
        self.assertFalse(mod._views_off(con), "views back on: not off")
        raw = sqlite3.connect(":memory:")
        self.addCleanup(raw.close)
        bare = _ConProxy(raw, hide=("getconfig", "setconfig"))
        mod._make_inert(bare)
        self.assertFalse(mod._views_off(bare), "no getconfig: views cannot be read back, not off")

        class _Odd(_ConProxy):
            def getconfig(self, opt):
                return None
        self.assertFalse(mod._views_off(_Odd(raw)), "anything but a read-back False is not off")

    def test_r13_views_that_cannot_be_switched_off_fail_closed(self):
        """F2 fallback: on a connection that cannot switch views off (an older Python), a database that
        holds a view makes every full-text table CANNOT READ (its content may be a view); ordinary tables
        are still read. A database with NO view is not over-blocked."""
        mod = self._module()
        for with_view in (True, False):
            with self.subTest(view=with_view):
                con = sqlite3.connect(":memory:")
                self.addCleanup(con.close)
                con.execute("CREATE TABLE notes (v TEXT)")
                con.execute("INSERT INTO notes VALUES ('CON-1201 here')")
                con.execute("CREATE VIRTUAL TABLE x USING fts5(a, b)")
                con.execute("INSERT INTO x(rowid, a, b) VALUES (3, 'one', 'see CON-1202')")
                if with_view:
                    con.execute("CREATE VIEW v AS SELECT v FROM notes")
                con.commit()   # the proof rolls back: what is not committed is gone
                found, bad = mod.read_tables(_ConProxy(con, hide=("getconfig", "setconfig")), "CON")
                digits = {d for d, _ in found}
                self.assertIn(b"1201", digits, "an ordinary table is read either way")
                if with_view:
                    self.assertEqual([t for t, _ in bad], ["x"], bad)
                    self.assertIn("cannot switch views off", bad[0][1])
                    # (the id is still found: the shadow table x_content is an ordinary table)
                else:
                    self.assertEqual(bad, [], "no view in the file: nothing to be unsafe about")
                    self.assertIn(b"1202", digits)
                mod._make_inert(con)   # control: with views off the same file reads its full-text table
                found, bad = mod.read_tables(con, "CON")
                self.assertEqual(bad, [], bad)
                self.assertIn(b"1202", {d for d, _ in found})

    def test_r13_state_dependent_schema_constructs(self):
        """F2 enumeration: every construct in a schema that can run SQL, and what happens to a state
        function (changes(), total_changes(), last_insert_rowid()) in it, each measured on THIS sqlite.
        generated column, expression index, partial index: refused at CREATE (non-deterministic function);
        CHECK, DEFAULT, trigger body, view: accepted at CREATE. The reader never evaluates a CHECK or a
        DEFAULT (only a write does: its only writes are the rolled-back proof, whose rows are compared),
        has triggers off, and refuses a view. Control needle: a deterministic function is accepted in the
        refused positions, so the refusal is about the function."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE TABLE t (a, b)")
        for fn in ("changes()", "total_changes()", "last_insert_rowid()"):
            with self.subTest(fn=fn):
                for what, ddl in (("generated column", f"CREATE TABLE g (a, b AS ({fn}) VIRTUAL)"),
                                  ("stored generated column", f"CREATE TABLE g2 (a, b AS ({fn}) STORED)"),
                                  ("expression index", f"CREATE INDEX ix ON t(({fn}))"),
                                  ("partial index", f"CREATE INDEX ip ON t(a) WHERE {fn} = 0")):
                    with self.assertRaises(sqlite3.Error, msg=what):
                        con.execute(ddl)
                for what, ddl in (("CHECK", f"CREATE TABLE c1 (a CHECK ({fn} >= 0))"),
                                  ("DEFAULT", f"CREATE TABLE d1 (a DEFAULT ({fn}))"),
                                  ("view", f"CREATE VIEW w1 AS SELECT {fn} AS a"),
                                  ("trigger", f"CREATE TRIGGER tr1 AFTER INSERT ON t BEGIN SELECT {fn}; END")):
                    con.execute(ddl)   # accepted: these run only when a write or a read through a view happens
                for name in ("c1", "d1"):
                    con.execute(f"INSERT INTO {name} VALUES (7)")
                con.execute("DROP VIEW w1")
                con.execute("DROP TRIGGER tr1")
                con.execute("DROP TABLE c1")
                con.execute("DROP TABLE d1")
        con.execute("CREATE TABLE ok_gen (a, b AS (abs(a)) VIRTUAL)")   # control needle: deterministic is fine
        con.execute("CREATE INDEX ok_ix ON t((abs(a)))")
        # the reader: a CHECK or DEFAULT with a state function does not change what a read returns
        con.execute("CREATE TABLE cd (a TEXT DEFAULT (CASE WHEN changes() = 0 THEN 'fresh' ELSE 'later' END), "
                    "CHECK (changes() >= 0))")
        con.execute("INSERT INTO cd VALUES ('stored')")
        con.commit()
        before = con.execute("SELECT * FROM cd").fetchall()
        con.execute("INSERT INTO t VALUES (1, 2)")
        con.rollback()
        self.assertEqual(con.execute("SELECT * FROM cd").fetchall(), before, "a read of CHECK/DEFAULT is stable")

    def test_r13_rows_changed_direct(self):
        """_rows_changed (review r8 F4; the named mutation X3 replaced its Counter by a set and survived):
        a row that appears twice, a row lost, a value changed and two different fills are all changes;
        the NULLs of column k replaced by ONE value are not (also when the same row is repeated)."""
        mod = self._module()
        same = mod._rows_changed
        self.assertFalse(same([(None, "a")], 0, [("00", "a")]))
        self.assertFalse(same([(None, "a"), (None, "a")], 0, [("00", "a"), ("00", "a")]), "control: a repeated row")
        self.assertFalse(same([("t", "a"), (None, "b")], 0, [("t", "a"), ("00", "b")]), "a non-NULL cell is kept")
        self.assertTrue(same([(None, "a")], 0, [("00", "a"), ("00", "a")]), "a row appeared twice")
        self.assertTrue(same([(None, "a"), (None, "a")], 0, [("00", "a")]), "a repeated row lost one copy")
        self.assertTrue(same([(None, "a"), (None, "b")], 0, [("00", "a")]), "a row lost")
        self.assertTrue(same([(None, "a")], 0, [("00", "a"), ("00", "b")]), "a row added")
        self.assertTrue(same([("t", "a")], 0, [("u", "a")]), "a non-NULL value changed")
        self.assertTrue(same([(None, "a"), (None, "b")], 0, [("00", "a"), ("01", "b")]), "two different fills")
        self.assertTrue(same([(None, "a")], 0, [("00", "z")]), "another column changed")

    def test_r13_malformed_reservation_ref_is_text_not_a_reservation(self):
        """F5 (review r8, mutant X6: re.match for re.fullmatch survived): only refs/workable-items/reserved/
        CON-<digits> is a reservation. CON-0540.bak, CON-540x, CON-540-2 and CON-540_old are ref NAMES that
        mention an id: USED through the ref text, never '(reserved)'. Control: CON-0540 is a reservation."""
        sha = self.g("rev-parse", "main")
        ns = "refs/workable-items/reserved/"
        for bad in ("CON-0540.bak", "CON-540x", "CON-540-2", "CON-540_old"):
            with self.subTest(ref=bad):
                self.g("update-ref", ns + bad, sha)
                p = self.fx.tool("check", "CON-540", "--no-tree-scan")
                self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
                self.assertIn(f"(ref:{ns}{bad})", p.stdout)
                self.assertNotIn("(reserved)", p.stdout)
                self.g("update-ref", "-d", ns + bad)
        self.g("update-ref", ns + "CON-0540", sha)
        p = self.fx.tool("check", "CON-540", "--no-tree-scan")
        self.assertIn("USED (reserved)", p.stdout, "control: a well-formed reservation")

    def test_r13_trigger_on_a_longer_table_name_is_not_on_the_shadow_table(self):
        """F6 (mutant X2: startswith for ==): a trigger on x_content2 is not a trigger on x_content. Listed
        wrongly it would over-block (safe), so the test pins the exact match; the other direction (a
        trigger on x_content IS listed) is test_r12_l2_trigger_on_shadow_table."""
        mod = self._module()
        p = self._write("l2longer.db", "CREATE VIRTUAL TABLE x USING fts5(a, b)",
                        "CREATE TABLE x_content2 (v TEXT)", "CREATE TABLE x_conten (v TEXT)",
                        "CREATE TRIGGER o1 BEFORE UPDATE ON x_content2 BEGIN SELECT 1; END",
                        "CREATE TRIGGER o2 BEFORE UPDATE ON x_conten BEGIN SELECT 1; END",
                        "CREATE TABLE xx_content (v TEXT)")
        con = sqlite3.connect(p)
        self.addCleanup(con.close)
        con.execute("CREATE TRIGGER o5 BEFORE UPDATE ON xx_content BEGIN SELECT 1; END")
        self.assertEqual(mod._shadow_triggers(con, b"x"), [])
        con.text_factory = bytes
        self.assertEqual(mod._shadow_triggers(con, b"x"), [])


# ---- CON-2001 structural v2: every reader has a positive control (§11.4.201(6), §11.4.273) --------
# The class of every earlier round: an instrument answers with nothing (or less than the truth) and the
# tool reads it as "nothing there". Each test replaces ONE reader with one that returns nothing (or less)
# and requires a refusal (exit 2, or a found result), after a control run that shows the unpatched tool
# answers 0.
class VisibilityTest(unittest.TestCase):
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    _module = Round10Test._module
    _with_env = IdAllocatorTest._with_env

    def main(self, mod, *args):
        import contextlib
        import io
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = self._with_env(lambda: mod.main([*args, "--repo", self.fx.repo]))
        return rc, out.getvalue(), err.getvalue()

    def assertRefuses(self, mod, needle="", cmd=("next",)):
        rc, out, err = self.main(mod, *cmd)
        self.assertEqual(rc, 2, f"{cmd}: rc={rc} out={out!r} err={err!r}")
        self.assertIn(needle, err)

    def control(self):
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual((rc, out.strip()), (0, "CON-008"), err)

    def patch_git(self, mod, match, answer=lambda real: b""):
        """Replace the git reader for the calls `match(args)` selects; `answer` maps the real output."""
        real = mod.git

        def fake(repo, *args, **kw):
            if match(args):
                hits.append(args)
                return answer(real(repo, *args, **kw))
            return real(repo, *args, **kw)
        hits = []
        mod.git = fake
        return hits

    def git_case(self, match, needle="", answer=lambda real: b"", cmd=("next",)):
        self.control()
        mod = self._module()
        hits = self.patch_git(mod, match, answer)
        self.assertRefuses(mod, needle, cmd)
        self.assertTrue(hits, "the replaced reader was called")

    # -- database readers -----------------------------------------------------------------------
    def reader_case(self, name, fake, needle="", setup=None):
        if setup:
            setup()
        rc0, _, err0 = self.main(self._module(), "next")
        self.assertEqual(rc0, 0, err0)
        mod = self._module()
        real = getattr(mod, name)
        calls = []

        def patched(*a, **k):
            calls.append(a)
            return fake(real, *a, **k)
        setattr(mod, name, patched)
        self.assertRefuses(mod, needle)
        self.assertTrue(calls, f"{name} was called")

    def with_notes_table(self):
        con = sqlite3.connect(self.fx.db)
        con.execute("CREATE TABLE notes (v TEXT)")
        con.execute("INSERT INTO notes VALUES ('CON-040')")
        con.commit()
        con.close()

    def test_vis_control_notes_table_is_read(self):
        self.with_notes_table()
        rc, out, err = self.main(self._module(), "check", "CON-040")
        self.assertEqual(rc, 1, out + err)

    def test_vis_catalogue_table_list_empty(self):
        self.reader_case("_table_list", lambda real, *a: [])

    def test_vis_catalogue_table_list_partial(self):
        self.reader_case("_table_list", lambda real, con: [r for r in real(con) if r[0] != b"notes"],
                         setup=self.with_notes_table)

    def test_vis_catalogue_schema_rows_empty(self):
        self.reader_case("_schema_rows", lambda real, *a: [])

    def test_vis_f1_sqlite_without_table_list(self):
        """Review r10 F1: an sqlite that ignores `PRAGMA main.table_list` (before 3.37) answers with no
        row and no error. Driven through the real module with a connection whose table_list is empty."""
        self.with_notes_table()
        mod = self._module()
        real_connect = mod.sqlite3.connect

        class _Old(_ConProxy):
            def execute(self, sql, *args):
                if "table_list" in sql:
                    return self._c.execute("SELECT 1 WHERE 0")
                return self._c.execute(sql, *args)

            def close(self):
                self._c.close()

        class _Sqlite:
            def __getattr__(_, a):
                return getattr(sqlite3, a)

            def connect(_, *a, **k):
                return _Old(real_connect(*a, **k))
        mod.sqlite3 = _Sqlite()
        self.assertRefuses(mod, "table_list")
        self.assertRefuses(mod, "table_list", ("check", "CON-040"))

    def test_vis_items_rows_empty(self):
        self.reader_case("_items_rows", lambda real, *a: [], "items")

    def test_vis_table_rows_empty(self):
        self.reader_case("_table_rows", lambda real, con, q: [] if q == '"notes"' else real(con, q),
                         "notes", setup=self.with_notes_table)

    def test_vis_count_reader_nothing(self):
        self.reader_case("_count_rows", lambda real, *a: [])

    def test_vis_item_columns_partial(self):
        self.reader_case("_item_columns",
                         lambda real, con: {k: v for k, v in real(con).items() if k != b"created_at"}, "column")

    def test_vis_table_integrity_no_answer(self):
        self.reader_case("_check_rows", lambda real, con, sql: [] if "(" in sql else real(con, sql))

    def test_vis_whole_file_integrity_no_answer(self):
        self.reader_case("_check_rows", lambda real, con, sql: [] if "(" not in sql else real(con, sql),
                         "cannot run")

    def test_vis_virtual_rows_empty(self):
        def setup():
            con = sqlite3.connect(self.fx.db)
            con.execute("CREATE VIRTUAL TABLE f USING fts5(body)")
            con.execute("INSERT INTO f VALUES ('CON-041')")
            con.commit()
            con.close()
        self.reader_case("_virtual_scan", lambda real, *a: [], setup=setup)

    def test_vis_database_part_reader_nothing(self):
        """_read_bytes returns nothing for a part that the directory lists."""
        con = sqlite3.connect(self.fx.db)
        self.addCleanup(con.close)
        con.execute("PRAGMA journal_mode = WAL")
        con.execute("UPDATE items SET title = title")
        con.commit()
        self.assertTrue(os.path.exists(self.fx.db + "-wal"), "precondition")
        self.reader_case("_read_bytes",
                         lambda real, p, label: None if p.endswith("-wal") else real(p, label), "-wal")

    def test_vis_database_part_reader_short(self):
        self.reader_case("_read_bytes",
                         lambda real, p, label: None if p.endswith(("-wal", "-journal")) else real(p, label)[:100])

    def test_vis_dangling_wal_link(self):
        os.symlink(os.path.join(self.fx.root, "nowhere"), self.fx.db + "-wal")
        self.assertRefuses(self._module(), "-wal")

    def test_vis_no_database_copy_at_all(self):
        """A --db-path that matches nothing: nothing was read, so nothing is known to be free."""
        self.control()
        self.assertRefuses(self._module(), "no database copy", ("next", "--db-path", "docs/nope.db"))
        self.assertRefuses(self._module(), "no database copy", ("check", "CON-001", "--db-path", "docs/nope.db",
                                                               "--no-tree-scan"))

    def test_vis_working_copy_reported_absent(self):
        self.reader_case("_stat_present", lambda real, *a: False, "listed")

    def test_vis_shadow_table_not_in_schema(self):
        """The control of the trigger query: the shadow table itself must be a row of the schema as read."""
        mod = self._module()
        con = sqlite3.connect(":memory:")
        self.addCleanup(con.close)
        con.execute("CREATE VIRTUAL TABLE f USING fts5(body, content='')")
        con.execute("CREATE TABLE f_content (id INTEGER PRIMARY KEY, c0)")
        con.execute("INSERT INTO f(rowid, body) VALUES (1, 'x')")
        con.commit()
        mod._make_inert(con)
        con.text_factory = bytes
        rows = con.execute("SELECT body FROM f").fetchall()
        mod._is_inert = lambda c: True
        mod._schema_rows = lambda c: []
        why = mod._stored_nulls(con, b"f", 0, b"body", True, [b"body"], rows)
        self.assertIn("not in sqlite_schema", why or "")

    def test_vis_virtual_columns_partial(self):
        def setup():
            con = sqlite3.connect(self.fx.db)
            con.execute("CREATE VIRTUAL TABLE f USING fts5(a, b)")
            con.execute("INSERT INTO f VALUES ('x', 'CON-042')")
            con.commit()
            con.close()
        self.reader_case("_table_columns",
                         lambda real, con, q: [r for r in real(con, q) if r[1] != b"b"], setup=setup)

    # -- refs ----------------------------------------------------------------------------------
    def test_vis_for_each_ref_empty(self):
        self.git_case(lambda a: a[0] == "for-each-ref", "ref")

    def test_vis_for_each_ref_partial(self):
        self.git_case(lambda a: a[0] == "for-each-ref", "vehicle/a",
                      lambda out: b"".join(r + b"\0\n" for r in out.split(b"\0\n")
                                           if r and not r.endswith(b"refs/heads/vehicle/a")))

    def test_vis_ref_store_reader_nothing(self):
        self.reader_case("_ref_files", lambda real, *a: ({}, {}), "ref")

    def test_vis_both_ref_readers_nothing(self):
        """Third reader: the branch that `git worktree list` says is checked out must be a listed ref."""
        self.control()
        mod = self._module()
        mod._ref_files = lambda *a: ({}, {})
        self.patch_git(mod, lambda a: a[0] == "for-each-ref")
        self.assertRefuses(mod, "refs/heads/main")

    def test_vis_reftable_show_ref_sees_nothing(self):
        repo = os.path.join(self.fx.root, "rft")
        run(["git", "init", "-q", "--ref-format=reftable", "-b", "main", repo], self.fx.root, self.fx.env)
        os.makedirs(os.path.join(repo, "docs"))
        write_db(os.path.join(repo, "docs", "workable_items.db"), [("CON-001", "a", "t")])
        self.g("add", "-A", cwd=repo)
        self.g("commit", "-q", "-m", "c", cwd=repo)
        self.fx.repo = repo
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual((rc, out.strip()), (0, "CON-002"), err)
        mod = self._module()
        mod._show_ref = lambda top: []
        self.assertRefuses(mod, "show-ref")
        self.g("symbolic-ref", "refs/workable-items/reserved/CON-002", "refs/workable-items/held", cwd=repo)
        # S3-4 (review s3): the dangling symbolic reservation ref is BLIND in next, check and reserve (it was USED in check
        # and skipped in next: the three disagreed)
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual((rc, out.strip()), (2, ""), err)
        self.assertIn("symbolic-ref -d", err)
        rc, out, err = self.main(self._module(), "check", "CON-002")
        self.assertEqual(rc, 2, out + err)

    def test_vis_ref_format_unknown_or_echoed(self):
        for answer in (b"--show-ref-format\n", b"newformat\n", b""):
            with self.subTest(answer=answer):
                self.git_case(lambda a: "--show-ref-format" in a, "ref format", lambda out, x=answer: x)

    def test_vis_f2_dangling_symbolic_reservation_ref(self):
        """Review r10 F2: for-each-ref does not list a dangling symbolic ref, so CON-006 read as free."""
        self.g("symbolic-ref", "refs/workable-items/reserved/CON-008", "refs/workable-items/held-elsewhere")
        listed = self.g("for-each-ref", "--format=%(refname)")
        self.assertNotIn("CON-008", listed, "precondition: git does not list it")
        for cmd in (("next",), ("check", "CON-008"), ("reserve",), ("audit",)):
            with self.subTest(cmd=cmd):
                self.assertRefuses(self._module(), "refs/workable-items/reserved/CON-008", cmd)
        self.assertNotIn("held-elsewhere", self.g("for-each-ref", "--format=%(refname)"),
                         "nothing was written through the symbolic ref")

    def test_vis_f2_reserve_never_writes_through_a_symbolic_ref(self):
        """The create itself (--no-deref): the ref appears after the scan."""
        mod = self._module()
        scan = self._with_env(lambda: mod.scan_repo(self.fx.repo, "CON", "docs/workable_items.db", []))
        self.g("symbolic-ref", "refs/workable-items/reserved/CON-008", "refs/workable-items/held-elsewhere")
        # S3-4 (review s3): reserve now refuses a dangling reservation symref before it writes anything (BLIND), where it
        # used to skip the number; either way nothing is written through the symbolic ref
        with self.assertRaises(mod.Blind):
            self._with_env(lambda: mod.reserve(self.fx.repo, scan, "p", None))
        self.assertNotIn("held-elsewhere", self.g("for-each-ref", "--format=%(refname)"))

    def test_vis_broken_loose_ref(self):
        for content in ("garbage\n", "0" * 40 + "\n", ""):
            with self.subTest(content=content):
                p = os.path.join(self.fx.repo, ".git", "refs", "heads", "broken")
                with open(p, "w") as fh:
                    fh.write(content)
                self.assertRefuses(self._module(), "refs/heads/broken")
                os.unlink(p)

    def test_vis_dangling_ordinary_symbolic_ref_is_not_blind(self):
        """Golden-false: refs/remotes/origin/HEAD left dangling by a pruned branch names no object."""
        self.g("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/gone")
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual((rc, out.strip()), (0, "CON-008"), err)

    def test_vis_packed_refs_are_not_blind(self):
        self.g("pack-refs", "--all")
        self.control()

    def test_vis_reservation_read_back(self):
        """reserve: git update-ref exits 0 but no ref is there."""
        mod = self._module()
        real = mod.subprocess.run

        class _Sub:
            def __getattr__(_, a):
                return getattr(subprocess, a)

            def run(_, cmd, *a, **k):
                if "update-ref" in cmd:
                    return subprocess.CompletedProcess(cmd, 0, b"", b"")
                return real(cmd, *a, **k)
        mod.subprocess = _Sub()
        self.assertRefuses(mod, "not there", ("reserve",))

    def test_vis_other_worktree_private_ref_is_read(self):
        """A per-worktree ref of ANOTHER worktree is listed by no for-each-ref run here."""
        wt = os.path.join(self.fx.root, "wt-priv")
        self.g("worktree", "add", "-q", "--detach", wt, "main")
        write_db(os.path.join(wt, "docs", "workable_items.db"), [("CON-050", "private", "p")])
        self.g("add", "-A", cwd=wt)
        self.g("commit", "-q", "-m", "private", cwd=wt)
        self.g("update-ref", "refs/worktree/keep", "HEAD", cwd=wt)
        self.g("reset", "-q", "--hard", "main", cwd=wt)
        rc, out, err = self.main(self._module(), "next", "--no-tree-scan", "--allow-partial")
        self.assertEqual(rc, 0, err)
        self.assertEqual(out.split()[0], "CON-051", err)

    # -- history, objects, trees -----------------------------------------------------------------
    def test_vis_rev_list_empty(self):
        self.git_case(lambda a: a[:2] == ("rev-list", "--all"), "rev-list")

    def test_vis_rev_list_partial(self):
        self.git_case(lambda a: a[:2] == ("rev-list", "--all"), "rev-list",
                      lambda out: b"".join(out.splitlines(True)[:-1]))

    def test_vis_shallow_clone(self):
        url = "file://" + self.fx.repo
        shallow = os.path.join(self.fx.root, "shallow")
        run(["git", "clone", "-q", "--depth", "1", url, shallow], self.fx.root, self.fx.env)
        p = self.fx.tool("next", cwd=shallow)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("history", p.stderr)

    def test_vis_replace_ref_hides_no_message(self):
        other = self.g("rev-parse", "other")
        parent = self.g("rev-parse", "other~1")
        tree = self.g("rev-parse", "other^{tree}")
        clean = self.g("commit-tree", tree, "-p", parent, "-m", "nothing here")
        self.g("replace", other, clean)
        rc, out, err = self.main(self._module(), "check", "CON-006")
        self.assertEqual(rc, 1, out + err)

    def test_vis_tree_of_commit_tips_empty(self):
        self.git_case(lambda a: a[0] == "rev-parse" and a[-1].endswith("^{tree}"), "rev-parse")

    def test_vis_batch_check_empty(self):
        self.git_case(lambda a: a[:2] == ("cat-file", "--batch-check"), "batch-check")

    def test_vis_ls_tree_database_path_empty(self):
        self.git_case(lambda a: a[0] == "ls-tree" and "--full-tree" in a, "ls-tree")

    def test_vis_ls_tree_recursive_empty(self):
        self.git_case(lambda a: a[:3] == ("ls-tree", "-r", "-z"), "ls-tree")

    def test_vis_ls_tree_recursive_partial(self):
        self.git_case(lambda a: a[:3] == ("ls-tree", "-r", "-z"), "ls-tree",
                      lambda out: b"\0".join(out.split(b"\0")[1:]))

    def test_vis_cat_file_batch_yields_nothing(self):
        """Every consumer of the object reader: tag messages, commits, blobs, committed database."""
        self.g("tag", "-a", "-m", "tagged", "t1", "main")
        self.control()
        mod = self._module()
        mod.cat_file_batch = lambda *a, **k: iter(())
        self.assertRefuses(mod, "object")

    def test_vis_cat_file_batch_wrong_bytes(self):
        self.control()
        mod = self._module()
        real = mod.cat_file_batch

        def short(top, shas, big=None):
            for sha, typ, data in real(top, shas, big):
                yield sha, typ, data[:len(data) // 2]
        mod.cat_file_batch = short
        self.assertRefuses(mod, "hash")

    def test_vis_cat_file_batch_another_object(self):
        """A batch reader that answers with another object, another type or one object too many: each
        object's bytes hash to their own name, so only the order, type and count checks see it."""
        mod = self._module()
        one = self.g("rev-parse", "HEAD")
        tree = self.g("rev-parse", "HEAD^{tree}")
        real = mod.cat_file_batch
        read = lambda: list(mod.read_objects(self.fx.repo, [one], "commit"))   # noqa: E731
        self.assertEqual([sha for sha, _, _ in read()], [one], "control")
        for label, fake in (("another object", lambda top, shas, big=None: real(top, [tree], big)),
                            ("one too many", lambda top, shas, big=None: real(top, shas + shas, big))):
            with self.subTest(label):
                mod.cat_file_batch = fake
                with self.assertRaises(mod.Blind):
                    read()

    def test_vis_database_wal_reader_short(self):
        """A -wal read short keeps its header only: sqlite opens the copy without an error and the rows
        of the log are gone, so only the size check can see it."""
        con = sqlite3.connect(self.fx.db)
        self.addCleanup(con.close)
        self.assertEqual(con.execute("PRAGMA journal_mode=WAL").fetchone()[0], "wal")
        con.execute("PRAGMA wal_autocheckpoint=0")
        con.execute("CREATE TABLE notes (v TEXT)")
        con.execute("INSERT INTO notes VALUES ('CON-040')")
        con.commit()
        self.assertGreater(os.path.getsize(self.fx.db + "-wal"), 32)
        rc, out, err = self.main(self._module(), "check", "CON-040")
        self.assertEqual(rc, 1, out + err)
        mod = self._module()
        real = mod._read_bytes

        def short(p, label):
            data = real(p, label)
            return data[:32] if data is not None and p.endswith("-wal") else data
        mod._read_bytes = short
        self.assertRefuses(mod, "-wal", ("check", "CON-040"))

    def test_vis_database_directory_is_a_symbolic_link_at_a_tip(self):
        self.g("checkout", "-q", "-b", "linked")
        repo = self.fx.repo
        os.rename(os.path.join(repo, "docs"), os.path.join(repo, "store"))
        os.symlink("store", os.path.join(repo, "docs"))
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "docs is a link")
        self.g("checkout", "-q", "main")
        self.assertRefuses(self._module(), "symbolic link")

    def test_vis_stash_log_empty(self):
        with open(os.path.join(self.fx.repo, "note2.txt"), "w") as fh:
            fh.write("x\n")
        self.g("stash", "push", "-q", "-u")
        self.control()
        mod = self._module()
        hits = self.patch_git(mod, lambda a: a[:2] == ("log", "-g"))
        self.assertRefuses(mod, "stash")
        self.assertTrue(hits)

    def test_vis_stash_parents_empty(self):
        with open(os.path.join(self.fx.repo, "note2.txt"), "w") as fh:
            fh.write("x\n")
        self.g("stash", "push", "-q", "-u")
        self.control()
        mod = self._module()
        hits = self.patch_git(mod, lambda a: a[0] == "rev-list" and "--parents" in a)
        self.assertRefuses(mod, "stash")
        self.assertTrue(hits)

    # -- worktrees -------------------------------------------------------------------------------
    def test_vis_worktree_list_without_this_worktree(self):
        wt = os.path.join(self.fx.root, "wt-a")
        self.g("worktree", "add", "-q", "--detach", wt, "main")
        self.control()
        mod = self._module()
        real = mod.worktree_records
        mod.worktree_records = lambda top: real(top)[1:]
        self.assertRefuses(mod, "this worktree")

    def test_vis_worktree_list_omits_a_linked_worktree(self):
        wt = os.path.join(self.fx.root, "wt-a")
        self.g("worktree", "add", "-q", "--detach", wt, "main")
        self.control()
        mod = self._module()
        mod.worktree_records = lambda top, real=mod.worktree_records: real(top)[:1]
        self.assertRefuses(mod, "not listed")

    def test_vis_registrations_reader_nothing(self):
        wt = os.path.join(self.fx.root, "wt-a")
        self.g("worktree", "add", "-q", "--detach", wt, "main")
        self.control()
        mod = self._module()
        mod._registration_dirs = lambda adm: []
        self.assertRefuses(mod, "registration")

    def test_vis_rev_parse_echoes_an_unknown_option(self):
        mod = self._module()
        real = mod.subprocess.run

        class _Sub:
            def __getattr__(_, a):
                return getattr(subprocess, a)

            def run(_, cmd, *a, **k):
                if "--git-common-dir" in cmd:
                    return subprocess.CompletedProcess(cmd, 0, b"--path-format=absolute\n.git\n", b"")
                return real(cmd, *a, **k)
        mod.subprocess = _Sub()
        self.assertRefuses(mod, "common directory")

    # -- containers ------------------------------------------------------------------------------
    def track(self, name, data):
        with open(os.path.join(self.fx.repo, name), "wb") as fh:
            fh.write(data)
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "c")

    def test_vis_tar_reader_nothing(self):
        import gzip
        self.track("a.tar.gz", gzip.compress(_tarb([("a", b"CON-060\n")]), mtime=0))
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual(rc, 0, err)
        mod = self._module()
        mod._tar_iter = lambda tf: iter(())
        # --no-cache: the run above cached this blob, and a cached result reads no reader
        self.assertRefuses(mod, "tar", ("next", "--no-cache"))

    def test_vis_zip_reader_nothing(self):
        self.track("a.zip", _zipb([("a", b"CON-061\n")]))
        rc, out, err = self.main(self._module(), "next")
        self.assertEqual(rc, 0, err)
        mod = self._module()
        mod._zip_entries = lambda zf: []
        # --no-cache: the run above cached this blob, and a cached result reads no reader
        self.assertRefuses(mod, "zip", ("next", "--no-cache"))

    # -- platform floors --------------------------------------------------------------------------
    def test_vis_platform_floors(self):
        self.control()
        for what, patch in (("sqlite", lambda m: setattr(m, "_sqlite_version", lambda: (3, 36, 0))),
                            ("Python", lambda m: setattr(m, "_python_version", lambda: (3, 10, 14)))):
            with self.subTest(what=what):
                mod = self._module()
                patch(mod)
                self.assertRefuses(mod, what)
        self.assertEqual(self._module().GIT_FLOOR, (2, 45), "S3-11: the declared floor is the measured one")
        for answer in (b"git version 2.44.9\n", b"git version 2.43.9\n", b"", b"git version unknown\n"):
            with self.subTest(git=answer):
                mod = self._module()
                self.patch_git(mod, lambda a: a == ("version",), lambda out, x=answer: x)
                self.assertRefuses(mod, "git")

    # -- the census of read sites ------------------------------------------------------------------
    def test_vis_census_every_read_site_is_declared(self):
        """Every function of the tool that calls a reading primitive is listed in READ_SITES with the
        control that closes it (test names) or the reason it is out of scope."""
        import ast
        with open(TOOL, encoding="utf-8") as fh:
            tree = ast.parse(fh.read())
        readers = {"git", "subprocess.run", "subprocess.Popen", "open", "os.open", "os.stat", "os.lstat",
                   "os.scandir", "os.listdir", "os.walk", "con.execute", "tarfile.open", "zipfile.ZipFile",
                   "os.path.realpath", "os.path.exists", "os.path.lexists", "os.path.isdir", "cat_file_batch",
                   "read_objects", "os.path.getsize"}
        found = set()
        for fn in ast.walk(tree):
            if not isinstance(fn, (ast.FunctionDef, ast.ClassDef)):
                continue
            if isinstance(fn, ast.ClassDef):
                continue
            for node in ast.walk(fn):
                if isinstance(node, ast.Call) and ast.unparse(node.func) in readers:
                    found.add(fn.name)
        self.assertIn("_table_list", found, "control needle: the scan sees a reader")
        self.assertNotIn("parse_digits", found, "control needle: the scan does not list a pure function")
        self.assertEqual(found, set(READ_SITES), "undeclared or stale read site")
        tests = {t for c in (VisibilityTest, Round13Test, Round12Test, Round11Test, Round10Test, IdAllocatorTest, V2R1Test,
                                                 V2S1Test, V2S2Test, V2S2Reftable, V2S2MatrixFiles, V2S3MatrixFiles, V2S4MatrixFiles)
                 for t in dir(c)}
        for site, (kind, what) in READ_SITES.items():
            if kind == "tested":
                for t in what:
                    self.assertIn(t, tests, f"{site}: {t}")
            else:
                self.assertEqual(kind, "out", site)
                self.assertGreater(len(what), 20, site)

# -- review of structural v2, round 1 (F1-F6) --------------------------------------------------------
_REAL_GIT = shutil.which("git")

# A `git` placed first in PATH: it runs one hook when the tool makes the call the test waits for,
# then hands the call to the real git. The tool itself is not modified.
_SHIM = """#!{python}
import os, subprocess, sys
args = sys.argv[1:]
call = " ".join(args)
mode = os.environ.get("SHIM_MODE", "")
if mode == "hook" and os.environ["SHIM_ON"] in call and not os.path.exists(os.environ["SHIM_DONE"]):
    open(os.environ["SHIM_DONE"], "w").close()
    subprocess.run([sys.executable, os.environ["SHIM_HOOK"]], check=True,
                   env=dict(os.environ, PATH=os.environ["SHIM_PATH"], SHIM_MODE=""))
    if os.environ.get("SHIM_LIE"):
        sys.exit(0)   # a writer that reports success without writing (the call itself is not run)
if mode == "fail" and os.environ["SHIM_ON"] in call:
    sys.stderr.write("fatal: the writer does not work\\n")
    sys.exit(128)
if mode == "corrupt" and "cat-file --batch" in call and "--batch-check" not in call:
    p = subprocess.run([{git!r}, *args], input=sys.stdin.buffer.read(), stdout=subprocess.PIPE)
    sys.stdout.buffer.write(p.stdout.replace(os.environ["SHIM_ON"].encode(), b"x" * len(os.environ["SHIM_ON"])))
    sys.exit(p.returncode)
os.execv({git!r}, [{git!r}, *args])
"""

# What another writer can do while a reservation is being made. Each puts CON-008, the id the
# fixture would give next, into use without looking at reservations. {repo} and {root} are filled in.
_WRITERS = {
    "uncommitted-row": "con = sqlite3.connect({db!r}); con.execute(\"INSERT INTO items VALUES ('CON-008','w','w','Issues')\"); con.commit()",
    "committed-row": "con = sqlite3.connect({db!r}); con.execute(\"INSERT INTO items VALUES ('CON-008','w','w','Issues')\"); con.commit(); con.close(); g('commit', '-qam', 'engine add')",
    "sibling-worktree-row": "con = sqlite3.connect({sib!r}); con.execute(\"INSERT INTO items VALUES ('CON-008','w','w','Issues')\"); con.commit()",
    "commit-message": "g('commit', '-q', '--allow-empty', '-m', 'take CON-008')",
    "tracked-text-on-a-new-branch": "g('checkout', '-q', '-b', 'newb'); open({repo!r} + '/n.txt', 'w').write('CON-008'); g('add', 'n.txt'); g('commit', '-qm', 'n')",
    "ref-name": "g('branch', 'x/CON-008-work')",
    "tag-message": "g('tag', '-a', 'tg', '-m', 'CON-008')",
    "stash": "open({repo!r} + '/note2.txt', 'w').write('CON-008'); g('add', 'note2.txt'); g('stash', 'push', '-q')",
    "other-spelling-reservation": "g('update-ref', 'refs/workable-items/reserved/CON-8', 'HEAD')",
}


class V2R1Test(unittest.TestCase):
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g

    def shim(self, mode: str, on: str, hook: str | None = None) -> dict:
        """The fixture environment with the shim first in PATH."""
        d = os.path.join(self.fx.root, "shim")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "git"), "w") as fh:
            fh.write(_SHIM.format(python=sys.executable, git=_REAL_GIT))
        os.chmod(os.path.join(d, "git"), 0o755)
        env = dict(self.fx.env, SHIM_MODE=mode, SHIM_ON=on, SHIM_PATH=self.fx.env["PATH"],
                   SHIM_DONE=os.path.join(d, "done"), PATH=d + os.pathsep + self.fx.env["PATH"])
        if hook is not None:
            sib = os.path.join(self.fx.root, "sib", "docs", "workable_items.db")
            body = hook.format(repo=self.fx.repo, db=self.fx.db, sib=sib)
            with open(os.path.join(d, "hook.py"), "w") as fh:
                fh.write("import sqlite3, subprocess\n"
                         f"def g(*a): subprocess.run(['git', '-C', {self.fx.repo!r}, *a], check=True, "
                         "stdout=subprocess.DEVNULL)\n" + body + "\n")
            env["SHIM_HOOK"] = os.path.join(d, "hook.py")
        return env

    def run_tool(self, *args, env=None, cwd=None, tool=None):
        return run([sys.executable, tool or TOOL, *args], cwd or self.fx.repo, env or self.fx.env,
                   check=False)

    def track(self, name: str, data: bytes, message: str = "add") -> None:
        with open(os.path.join(self.fx.repo, name), "wb") as fh:
            fh.write(data)
        self.g("add", "--", name)
        self.g("commit", "-q", "-m", message)

    def refs(self) -> list:
        return self.g("for-each-ref", "--format=%(refname)", "refs/workable-items/").split()

    # -- F2: an id put into use during the call ---------------------------------------------------
    def _taken_meanwhile(self, writer: str, on: str):
        self.g("worktree", "add", "-q", os.path.join(self.fx.root, "sib"), "other")
        env = self.shim("hook", on, _WRITERS[writer])
        p = self.run_tool("reserve", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the writer ran")
        return p

    def _during(self, writer: str):
        """Written during the first (long) read of the trees: another id is reserved."""
        p = self._taken_meanwhile(writer, "ls-tree -r")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), p.stderr)
        self.assertEqual([r for r in self.refs() if r.endswith("CON-008")], [], p.stderr)

    def _at_create(self, writer: str):
        """Written between the last read and the creation of the ref: refused, no id printed."""
        p = self._taken_meanwhile(writer, "update-ref --no-deref --stdin")
        self.assertEqual((p.returncode, p.stdout), (1, ""), p.stderr)
        self.assertIn("CON-008 came into use during this call", p.stderr)
        self.assertIn("refs/workable-items/reserved/CON-008", self.refs())

    def test_f2_reservation_that_cannot_be_rechecked_is_blind(self):
        env = self.shim("hook", "update-ref --no-deref --stdin",
                        "open({db!r}, 'wb').write(b'not a database' * 100)")
        p = self.run_tool("reserve", env=env)
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("could not be re-checked", p.stderr)

    def test_f2_an_id_seen_by_the_first_read_stays_used(self):
        """Gone by the second read (an uncommitted row is removed): still not issued."""
        con = sqlite3.connect(self.fx.db)
        con.execute("INSERT INTO items VALUES ('CON-008','w','w','Issues')")
        con.commit()
        con.close()
        env = self.shim("hook", "ls-tree -r", "g('checkout', '-q', '--', 'docs/workable_items.db')")
        p = self.run_tool("reserve", env=env)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), p.stderr)

    # -- F1: the per-blob cache -------------------------------------------------------------------
    def cache_file(self) -> str:
        d = os.path.join(self.fx.repo, ".git", "workable-items-scan-cache")
        names = sorted(os.listdir(d))
        self.assertEqual(len(names), 1, names)
        return os.path.join(d, names[0])

    def answer(self, *extra, env=None, tool=None) -> dict:
        p = self.run_tool("next", "--json", *extra, env=env, tool=tool)
        self.assertEqual(p.returncode, 0, p.stderr)
        return dict(json.loads(p.stdout), stderr=p.stderr)

    def _corpus(self):
        """Mentions that only the decoders see, a plain one, and one out of range."""
        self.track("plain.txt", b"CON-020 and CON-99999999999999999999999")
        self.track("wide.bin", "CON-021".encode("utf-16-le"))
        self.track("p.gz", gzip.compress(b"CON-022", mtime=0))
        self.track("z.zip", _zipb([("m.txt", b"CON-023")]))
        self.track("b.txt", base64.b64encode(b"see CON-024 here"))

    def test_f1_second_run_reads_no_blob_and_loses_no_mention(self):
        self._corpus()
        cold, warm, none = self.answer(), self.answer(), self.answer("--no-cache")
        self.assertGreater(cold["sources"]["blobs_read"], 5)
        self.assertEqual((warm["sources"]["blobs_read"], warm["sources"]["blobs_cached"]),
                         (0, cold["sources"]["blobs_read"]))
        self.assertGreater(cold["sources"].get("mentions_out_of_range", 0), 0)
        for other in (warm, none):
            for key in ("next", "distinct_numbers_mentioned", "max_database_or_reserved"):
                self.assertEqual(other[key], cold[key], key)
            self.assertEqual(other["sources"].get("mentions_out_of_range"),
                             cold["sources"].get("mentions_out_of_range"))
        for n in (20, 21, 22, 23, 24):
            p = self.run_tool("check", f"CON-{n:03d}")
            self.assertEqual(p.returncode, 1, p.stdout + p.stderr)

    def test_f1_new_blob_is_read(self):
        self.answer()
        self.track("later.txt", b"CON-008")
        a = self.answer()
        self.assertEqual((a["next"], a["sources"]["blobs_read"]), ("CON-009", 1))

    def test_f1_damaged_stale_or_unreadable_cache_is_read_again(self):
        self.track("plain.txt", b"CON-008")
        self.assertEqual(self.answer()["next"], "CON-009")
        path = self.cache_file()
        with open(path, "rb") as fh:
            good = fh.read()
        forged = re.sub(rb" [0-9,]+ ([0-9a-f]{32})\n", rb" - \1\n", good)   # mentions removed
        self.assertNotEqual(forged, good)
        foreign = b"".join(ln.rsplit(b" ", 1)[0] + b" " + b"0" * 32 + b"\n" for ln in good.splitlines())
        for label, data in (("mentions removed", forged), ("another scanner's checksum", foreign),
                            ("cut short", good[:len(good) // 2]), ("garbage", b"\x00\xff garbage\n" * 9),
                            ("empty", b"")):
            with open(path, "wb") as fh:
                fh.write(data)
            a = self.answer()
            self.assertEqual(a["next"], "CON-009", label)
            self.assertGreater(a["sources"]["blobs_read"], 0, label)
            self.assertEqual(self.answer()["sources"]["blobs_read"], 0, label + ": repaired")
        os.unlink(path)
        os.mkfifo(path)
        a = self.answer()
        self.assertEqual(a["next"], "CON-009", a["stderr"])
        os.unlink(path)
        os.mkdir(path)
        a = self.answer()
        self.assertEqual(a["next"], "CON-009", a["stderr"])
        self.assertIn("scan cache", a["stderr"])

    def test_f1_changed_scanner_reads_every_blob_again(self):
        first = self.answer()["sources"]["blobs_read"]
        changed = os.path.join(self.fx.root, "tool2.py")
        with open(TOOL, "rb") as src, open(changed, "wb") as fh:
            fh.write(src.read() + b"\n# another scanner\n")
        self.assertEqual(self.answer(tool=changed)["sources"]["blobs_read"], first)
        self.assertEqual(self.answer("--prefix", "CON")["sources"]["blobs_read"], 0)

    def test_f1_unreadable_content_is_never_cached(self):
        self.track("bad.gz", gzip.compress(b"x" * 100, mtime=0)[:-6])
        for _ in range(2):
            p = self.run_tool("next")
            self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
            self.assertIn("CANNOT READ: tree:bad.gz", p.stderr)

    def test_f1_no_cache_writes_nothing(self):
        self.answer("--no-cache")
        self.assertFalse(os.path.exists(os.path.join(self.fx.repo, ".git", "workable-items-scan-cache")))

    def test_f1_time_budget_is_blind_not_a_smaller_answer(self):
        for cmd in (("next",), ("reserve",), ("check", "CON-040"), ("audit",)):
            p = self.run_tool(*cmd, "--time-budget", "0", "--no-cache")
            self.assertEqual((p.returncode, p.stdout), (2, ""), f"{cmd}: {p.stderr}")
            self.assertIn("time budget", p.stderr)
        self.assertEqual(self.refs(), [])
        want = self.answer()["next"]                      # fills the cache
        self.assertEqual(self.answer("--time-budget", "0")["next"], want)
        self.assertEqual(self.run_tool("next", "--time-budget", "-1").returncode, 64)

    def test_f1_interrupted_scan_keeps_what_it_read(self):
        """The budget runs out after two blobs: they are cached and the next run goes on."""
        self._corpus()
        mod = Round10Test._module(self)
        clock = [0.0]
        real = mod.note_texts

        def slow(data, rx, scan, where):
            real(data, rx, scan, where)
            if where.startswith("tree:"):
                clock[0] += 1
        mod.note_texts = slow
        mod.time = type("T", (), {"monotonic": staticmethod(lambda: clock[0]), "sleep": time.sleep})
        cache = mod.BlobCache("CON", persist=True)
        with self.assertRaises(mod.Blind) as cm:
            IdAllocatorTest._with_env(self, lambda: mod.scan_repo(
                self.fx.repo, "CON", "docs/workable_items.db", [], cache=cache, deadline=2.0))
        self.assertIn("time budget", str(cm.exception))
        with open(self.cache_file(), "rb") as fh:
            self.assertEqual(len(fh.read().splitlines()), 2)

    # -- F3 ---------------------------------------------------------------------------------------
    def test_f3_partial_next_needs_the_flag(self):
        p = self.run_tool("next", "--no-tree-scan")
        self.assertEqual((p.returncode, p.stdout), (64, ""), p.stderr)
        self.assertIn("--allow-partial", p.stderr)
        q = self.run_tool("next", "--no-tree-scan", "--allow-partial")
        self.assertEqual((q.returncode, q.stdout.strip()), (0, "CON-007 (PARTIAL: --no-tree-scan)"))
        for cmd in (("next",), ("audit",), ("check", "CON-001"), ("reserve",)):
            r = self.run_tool(*cmd, "--allow-partial")
            self.assertEqual((r.returncode, r.stdout), (64, ""), f"{cmd}: {r.stderr}")

    # -- F4 ---------------------------------------------------------------------------------------
    def test_f4_separate_git_dir_repository_is_read(self):
        repo = os.path.join(self.fx.root, "sep")
        os.makedirs(os.path.join(repo, "docs"))

        def g(*a):
            return run(["git", *a], repo, self.fx.env).stdout
        g("init", "-q", "--separate-git-dir", os.path.join(self.fx.root, "sep-gitdir"))
        db = os.path.join(repo, "docs", "workable_items.db")
        write_db(db, [("CON-001", "one", "t1")])
        g("add", "-A")
        g("commit", "-q", "-m", "base")
        write_db(db, [("CON-001", "one", "t1"), ("CON-002", "uncommitted", "t2")])
        for command in ("next", "reserve"):
            p = self.run_tool(command, cwd=repo)
            self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), p.stderr)
        # from a linked worktree git names the git directory, not the main working copy: that
        # copy cannot be found, so it stays 'cannot tell'
        g("worktree", "add", "-q", os.path.join(self.fx.root, "sep-wt"), "-b", "w")
        p = self.run_tool("next", cwd=os.path.join(self.fx.root, "sep-wt"))
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)

    # -- F5 ---------------------------------------------------------------------------------------
    def lock(self, name: str) -> str:
        d = os.path.join(self.fx.repo, ".git", "refs", "workable-items", "reserved")
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, name + ".lock")
        open(path, "w").close()
        return path

    def test_f5_stale_ref_lock_is_blind_and_named(self):
        path = self.lock("CON-008")
        for extra in (("--id", "CON-008"), ()):
            p = self.run_tool("reserve", *extra)
            self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
            self.assertIn(os.path.realpath(path), p.stderr)
            self.assertNotIn("already exists and", p.stderr)
        self.assertEqual(self.refs(), [])

    def test_f5_lock_released_during_the_wait_is_not_blind(self):
        path = self.lock("CON-008")
        release = f"import os, time; time.sleep(0.2); os.unlink({path!r})"
        env = self.shim("hook", "update-ref --no-deref --stdin",
                        f"import sys\nsubprocess.Popen([sys.executable, '-c', {release!r}], "
                        "stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)")
        p = self.run_tool("reserve", env=env)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_f5_writer_that_does_not_work_is_blind(self):
        env = self.shim("fail", "update-ref --no-deref --stdin")
        for extra in (("--id", "CON-008"), ()):
            p = self.run_tool("reserve", *extra, env=env)
            self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
            self.assertIn("does not exist: fatal: the writer does not work", p.stderr)

    # -- F6 ---------------------------------------------------------------------------------------
    def test_f6_large_object_with_wrong_bytes_is_blind(self):
        self.track("big.txt", b"y" * 9000 + b"MARKERQ" + b"y" * 9000)
        self.track("small.txt", b"s")
        env = self.shim("corrupt", "MARKERQ")
        env["ID_ALLOCATOR_MEMORY_BUDGET"] = "4000"
        p = self.run_tool("next", env=env)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("do not hash to its name", p.stderr)


for _w in _WRITERS:
    for _kind in ("during", "at_create"):
        setattr(V2R1Test, f"test_f2_{_kind}_{_w.replace('-', '_')}",
                lambda self, w=_w, k=_kind: getattr(self, "_" + k)(w))


class V2R2Test(unittest.TestCase):
    """Review round 2 of v2: what the per-blob cache is keyed on (R2-1) and the BLIND answer of the
    third read (R2-2). Adopted from the reviewer's probes (section 11.4.276(D))."""
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    shim = V2R1Test.shim
    run_tool = V2R1Test.run_tool
    refs = V2R1Test.refs
    track = V2R1Test.track
    answer = V2R1Test.answer

    def _module(self, path: str):
        spec = importlib.util.spec_from_file_location("idalloc_key_" + str(abs(hash(path))), path)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod  # dataclasses resolves annotations through sys.modules
        spec.loader.exec_module(mod)
        return mod

    # -- R2-1: every component of scanner_key must change the key ---------------------------------
    def test_r2_prefix_change_reads_blobs_again(self):
        """Prefix A fills the cache, prefix B must not be answered from it: the tracked note names
        ABC-051, which the CON run did not record as a mention."""
        self.track("notes.txt", b"the next ABC item is ABC-051, used in the vendor tracker\n")
        blob = self.g("hash-object", "-w", "--stdin", input="other prefix\n").strip()
        self.g("update-ref", "refs/workable-items/reserved/ABC-50", blob)
        con = self.answer("--prefix", "CON")
        self.assertGreater(con["sources"]["blobs_read"], 0)
        abc = self.answer("--prefix", "ABC")
        self.assertGreater(abc["sources"]["blobs_read"], 0, "another prefix reads the blobs again")
        self.assertEqual(abc["next"], "ABC-052", abc)
        cold = self.answer("--prefix", "ABC", "--no-cache")
        self.assertEqual(abc["next"], cold["next"])

    def test_r2_scanner_key_changes_with_every_component(self):
        mod = self._module(TOOL)
        base = mod.scanner_key("CON")
        self.assertNotEqual(base, mod.scanner_key("ABC"), "prefix")
        other = os.path.join(self.fx.root, "tool_other.py")
        with open(TOOL, "rb") as src, open(other, "wb") as fh:
            fh.write(src.read() + b"\n# other bytes\n")
        self.assertNotEqual(base, self._module(other).scanner_key("CON"), "file bytes")
        old = mod.sys.version
        try:
            mod.sys.version = old + " other"
            self.assertNotEqual(base, mod.scanner_key("CON"), "sys.version")
        finally:
            mod.sys.version = old
        old = mod.zlib.ZLIB_RUNTIME_VERSION
        try:
            mod.zlib.ZLIB_RUNTIME_VERSION = old + ".other"
            self.assertNotEqual(base, mod.scanner_key("CON"), "zlib version")
        finally:
            mod.zlib.ZLIB_RUNTIME_VERSION = old
        old = mod._zstd
        try:
            mod._zstd = None if old is not None else object()
            self.assertNotEqual(base, mod.scanner_key("CON"), "zstd present")
        finally:
            mod._zstd = old
        self.assertEqual(base, mod.scanner_key("CON"), "deterministic")

    # -- R2-2: the third read ----------------------------------------------------------------------
    _HOOK = (
        "import os\n"
        "d = os.path.dirname(os.path.dirname(os.path.dirname({sib!r})))\n"
        "w = os.path.join(d, 'wt2')\n"
        "g('worktree', 'add', '-q', '--detach', w)\n"
        "con = sqlite3.connect(os.path.join(w, 'docs', 'workable_items.db'))\n"
        "con.execute(\"INSERT INTO items VALUES ('CON-008','w','w','Issues')\"); con.commit(); con.close()\n"
        "g('worktree', 'lock', w)\n"
        "os.rename(w, w + '-moved')\n"
    )

    def test_rv_worktree_unexaminable_at_third_read(self):
        """At the update-ref moment a worktree holding CON-008 is added, locked and moved away.
        The third read cannot examine it: the answer is BLIND, never CON-008."""
        env = self.shim("hook", "update-ref --no-deref --stdin", self._HOOK)
        p = self.run_tool("reserve", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the hook ran")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)


def _tool_note(fx, *cmd, purpose: str = "") -> tuple:
    """(blob id, bytes) of the reservation note THIS tool writes for `cmd` in the fixture state:
    the tool is run in a copy of the repository and the ref it made is read. The format of the note
    is the tool's, never the test's."""
    import shutil
    probe = os.path.join(fx.root, "probe-" + str(len(os.listdir(fx.root))))
    shutil.copytree(fx.repo, probe, symlinks=True)
    args = [*cmd, *(("--purpose", purpose) if purpose else ())]
    p = run([sys.executable, TOOL, *args], probe, fx.env, check=False)
    ident = p.stdout.strip()
    if p.returncode != 0 or not re.fullmatch(r"CON-[0-9]+", ident):
        raise AssertionError(f"the probe copy gave no reservation: {p.returncode} {p.stdout!r} {p.stderr!r}")
    ref = "refs/workable-items/reserved/" + ident
    sha = run(["git", "rev-parse", "--verify", ref], probe, fx.env).stdout.strip()
    data = subprocess.run(["git", "-C", probe, "cat-file", "blob", sha], env=fx.env,
                          stdout=subprocess.PIPE, check=True).stdout
    return sha, data


class V2R3Test(unittest.TestCase):
    """Review round 3 of v2: three duplicate-id paths the reviewer's mutants reached while every
    earlier test passed (section 11.4.276(D): reviewer-surviving mutations are adopted)."""
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    shim = V2R1Test.shim
    run_tool = V2R1Test.run_tool
    refs = V2R1Test.refs

    @staticmethod
    def _note(ident: str, purpose: str = "") -> bytes:
        return json.dumps({"id": ident, "purpose": purpose, "tool": "scripts/workable-items/id_allocator.py"},
                          sort_keys=True).encode()

    def _rev(self, ref):
        return run(["git", "rev-parse", "-q", "--verify", ref], self.fx.repo, self.fx.env, check=False).stdout.strip()

    # -- F3: the identical-note lost race, without any timing --------------------------------------
    def test_r3_identical_note_at_create_is_a_lost_race(self):
        """Another allocator with the same purpose creates CON-008 between our last read and our
        update-ref; its note is byte-identical to ours. A ref equal to our own blob is NOT ours.
        The note is the one THIS tool writes (taken from a probe copy), not one the test builds."""
        sha, content = _tool_note(self.fx, "reserve")
        path = os.path.join(self.fx.root, "note008.json")
        with open(path, "wb") as fh:
            fh.write(content)
        hook = ("b = subprocess.run(['git', '-C', {repo!r}, 'hash-object', '-w', " + repr(path) + "], "
                "stdout=subprocess.PIPE, check=True).stdout.decode().strip()\n"
                "g('update-ref', 'refs/workable-items/reserved/CON-008', b)")
        env = self.shim("hook", "update-ref --no-deref --stdin", hook)
        p = self.run_tool("reserve", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the other allocator ran")
        self.assertEqual(self._rev("refs/workable-items/reserved/CON-008"), sha,
                         "precondition: the ref holds the blob this tool writes")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"),
                         "DUPLICATE: the other allocator holds CON-008\n" + p.stderr)

    def test_r3_identical_note_stale_scan_api(self):
        spec = importlib.util.spec_from_file_location("idalloc_r3_api", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        stale = mod.Scan(prefix="CON")
        stale.db_ids = {n: [("x", f"CON-{n:03d}", "t", None)] for n in range(1, 8)}
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env,
                  input=self._note("CON-008", "race").decode()).stdout.strip()
        run(["git", "update-ref", "refs/workable-items/reserved/CON-008", sha], self.fx.repo, self.fx.env)
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            n, info = mod.reserve(self.fx.repo, stale, "race", None)
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertEqual(n, 9, f"DUPLICATE: claimed {n} ({info})")

    # -- F2: what the first read saw stays used ----------------------------------------------------
    def test_r3_reservation_seen_by_first_read_stays_used(self):
        """CON-008..010 are reserved; CON-010's ref is removed while the first read runs."""
        b = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="held").stdout.strip()
        for i in (8, 9, 10):
            run(["git", "update-ref", f"refs/workable-items/reserved/CON-{i:03d}", b], self.fx.repo, self.fx.env)
        env = self.shim("hook", "ls-tree -r", "g('update-ref', '-d', 'refs/workable-items/reserved/CON-010')")
        p = self.run_tool("reserve", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the removal ran")
        self.assertNotEqual(p.stdout.strip(), "CON-010", "DUPLICATE: CON-010 was given out before\n" + p.stderr)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-011"), p.stderr)

    def test_r3_absorb_keeps_reservations_of_the_earlier_read(self):
        spec = importlib.util.spec_from_file_location("idalloc_r3_absorb", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        earlier, later = mod.Scan(prefix="CON"), mod.Scan(prefix="CON")
        earlier.reserved = {10}
        later.reserved = {8}
        out = mod.absorb(earlier, later)
        self.assertEqual(out.reserved, {8, 10})

    # -- F1: a member worktree reached through a symbolic link -------------------------------------
    def _linked_member(self, ident: str) -> None:
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        con = sqlite3.connect(os.path.join(sib, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES (?,'w','w','Issues')", (ident,))
        con.commit()
        con.close()
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.rename(sib, os.path.join(vol, "sib"))
        os.symlink(os.path.join(vol, "sib"), sib)
        listing = self.g("worktree", "list", "--porcelain")
        self.assertIn("worktree " + sib + "\n", listing + "\n", "precondition: the link path is the registered path")
        self.assertNotIn("prunable", listing)
        self.assertNotEqual(os.path.realpath(sib), sib)

    def test_r3_member_worktree_through_symlink_is_read(self):
        self._linked_member("CON-050")
        p = self.fx.tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-051"), "the member's CON-050 was not read\n" + p.stderr)

    def test_r3_member_worktree_through_symlink_holding_next_number(self):
        """The member's database holds CON-008, the number the main copy alone would give out."""
        self._linked_member("CON-008")
        p = self.fx.tool("next")
        self.assertNotEqual(p.stdout.strip(), "CON-008", "DUPLICATE: the member holds CON-008\n" + p.stderr)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), p.stderr)

    # -- F8: the lock refusal does not depend on how long git's error line is ----------------------
    def test_r3_lock_refusal_with_a_long_path(self):
        """The repository sits under a path longer than 200 characters, so git's 'File exists' text
        starts after position 200 of its error line."""
        deep = os.path.join(self.fx.root, *("d" * 60,) * 3)
        os.makedirs(deep)
        fx = Fixture(deep)
        d = os.path.join(fx.repo, ".git", "refs", "workable-items", "reserved")
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "CON-008.lock"), "w").close()
        probe = run(["git", "update-ref", "--no-deref", "--stdin"], fx.repo, fx.env, check=False,
                    input="create refs/workable-items/reserved/CON-008 " + "0" * 39 + "1\n")
        self.assertGreater(len(probe.stderr.split("File exists")[0]), 200,
                           "precondition: the text before 'File exists' is longer than 200\n" + probe.stderr)
        p = fx.tool("reserve", "--id", "CON-008")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertNotIn("already exists", p.stderr)
        self.assertIn("lock file", p.stderr)

    def test_r3_lock_refusal_with_a_short_path(self):
        d = os.path.join(self.fx.repo, ".git", "refs", "workable-items", "reserved")
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "CON-008.lock"), "w").close()
        p = self.run_tool("reserve", "--id", "CON-008")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertNotIn("already exists", p.stderr)
        self.assertIn("lock file", p.stderr)


class V2R4Test(unittest.TestCase):
    """Review round 4 of v2 and the class-wide enumeration behind it
    (docs/findings/id_allocator_decision_points.md): every decision point that can hand out an id
    something else holds has a deterministic test of the shape of a reviewer probe."""
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    shim = V2R1Test.shim
    run_tool = V2R1Test.run_tool
    refs = V2R1Test.refs
    RES = "refs/workable-items/reserved/"

    def _module(self):
        spec = importlib.util.spec_from_file_location("idalloc_r4_api", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        return mod

    def _rev(self, ref):
        return run(["git", "rev-parse", "-q", "--verify", ref], self.fx.repo, self.fx.env, check=False).stdout.strip()

    def _note_file(self, name: str, content: bytes) -> str:
        path = os.path.join(self.fx.root, name)
        with open(path, "wb") as fh:
            fh.write(content)
        return path

    def _hook_create(self, ref: str, note_path: str) -> str:
        return ("b = subprocess.run(['git', '-C', {repo!r}, 'hash-object', '-w', " + repr(note_path) + "], "
                "stdout=subprocess.PIPE, check=True).stdout.decode().strip()\n"
                "g('update-ref', " + repr(ref) + ", b)")

    # -- R4-1: reserve --id, a ref byte-identical to our own note is not ours -------------------------
    def test_r4_reserve_id_identical_note_is_a_lost_race(self):
        sha, content = _tool_note(self.fx, "reserve", "--id", "CON-008", purpose="same")
        path = self._note_file("other008.json", content)
        env = self.shim("hook", "update-ref --no-deref --stdin", self._hook_create(self.RES + "CON-008", path))
        p = self.run_tool("reserve", "--id", "CON-008", "--purpose", "same", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the other allocator ran")
        self.assertEqual(self._rev(self.RES + "CON-008"), sha, "precondition: the ref holds the blob this tool writes")
        self.assertEqual((p.returncode, p.stdout), (1, ""), "DUPLICATE: the other allocator holds CON-008\n" + p.stderr)
        self.assertIn("already exists", p.stderr)

    def test_r4_reserve_id_other_note_is_a_lost_race(self):
        path = self._note_file("other008.json", V2R3Test._note("CON-008", "elsewhere"))
        env = self.shim("hook", "update-ref --no-deref --stdin", self._hook_create(self.RES + "CON-008", path))
        p = self.run_tool("reserve", "--id", "CON-008", "--purpose", "mine", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the other allocator ran")
        self.assertEqual((p.returncode, p.stdout), (1, ""), p.stderr)
        self.assertIn("already exists", p.stderr)

    def test_r4_reserve_id_lost_race_does_not_give_another_id(self):
        """--id means this id or none: a lost race must not move on to the next number."""
        path = self._note_file("other008.json", V2R3Test._note("CON-008", "elsewhere"))
        env = self.shim("hook", "update-ref --no-deref --stdin", self._hook_create(self.RES + "CON-008", path))
        self.run_tool("reserve", "--id", "CON-008", env=env)
        self.assertEqual([r for r in self.refs() if r.endswith("CON-009")], [])

    # -- R4-2: the read-back after exit 0 must find OUR note, not any ref --------------------------
    def _lying_writer(self, ref: str, other: bytes):
        path = self._note_file("lie.json", other)
        env = self.shim("hook", "update-ref --no-deref --stdin", self._hook_create(ref, path))
        env["SHIM_LIE"] = "1"
        return self.run_tool("reserve", env=env), env

    def test_r4_read_back_finds_another_note_is_blind(self):
        """update-ref exits 0 without writing; another allocator's note is at CON-008."""
        p, env = self._lying_writer(self.RES + "CON-008", V2R3Test._note("CON-008", "elsewhere"))
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the other allocator ran")
        self.assertEqual((p.returncode, p.stdout), (2, ""), "DUPLICATE: " + p.stdout + p.stderr)
        self.assertIn("not there", p.stderr)

    def test_r4_read_back_finds_no_ref_is_blind(self):
        env = self.shim("fail", "update-ref --no-deref --stdin")
        env["SHIM_MODE"] = "hook"
        env["SHIM_HOOK"] = os.path.join(self.fx.root, "shim", "hook.py")
        with open(env["SHIM_HOOK"], "w") as fh:
            fh.write("pass\n")
        env["SHIM_LIE"] = "1"
        p = self.run_tool("reserve", env=env)
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stdout + p.stderr)
        self.assertIn("not there", p.stderr)

    # -- R4-3: a member whose path is a link to a volume that is not mounted ------------------------
    def test_r4_member_link_to_unmounted_volume_is_blind(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        con = sqlite3.connect(os.path.join(sib, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-008','w','w','Issues')")
        con.commit()
        con.close()
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.rename(sib, os.path.join(vol, "sib"))
        os.symlink(os.path.join(vol, "sib"), sib)
        os.rename(vol, vol + "-unmounted")   # the volume goes away: the link dangles
        listing = self.g("worktree", "list", "--porcelain")
        self.assertIn("worktree " + sib + "\n", listing + "\n", "precondition: the link path is registered")
        self.assertIn("prunable", listing, "precondition: git lists the member prunable")
        self.assertTrue(os.path.islink(sib) and not os.path.exists(sib), "precondition: a dangling link")
        for cmd in ("next", "reserve"):
            p = self.run_tool(cmd)
            self.assertEqual((p.returncode, p.stdout), (2, ""), f"DUPLICATE or unproven ({cmd}): " + p.stdout + p.stderr)
            self.assertIn("sib", p.stderr)

    # -- R4-4: this worktree is told by its real path, not by the last component of it -------------
    def test_r4_member_with_the_same_leaf_name_is_read(self):
        other = os.path.join(self.fx.root, "x", "repo")
        self.assertEqual(os.path.basename(other), os.path.basename(self.fx.repo), "precondition: same leaf name")
        self.g("worktree", "add", "-q", other, "other")
        con = sqlite3.connect(os.path.join(other, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-008','w','w','Issues')")
        con.commit()
        con.close()
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "DUPLICATE: the member holds CON-008\n" + p.stderr)

    # -- R4-5: what the first read saw as a MENTION stays used ---------------------------------------
    def test_r4_mention_seen_by_first_read_stays_used(self):
        self.g("branch", "x/CON-008-work")
        env = self.shim("hook", "ls-tree -r", "g('branch', '-D', 'x/CON-008-work')")
        p = self.run_tool("reserve", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the deletion ran")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "DUPLICATE: CON-008 was mentioned\n" + p.stderr)

    def test_r4_absorb_keeps_everything_the_earlier_read_saw(self):
        mod = self._module()
        earlier, later = mod.Scan(prefix="CON"), mod.Scan(prefix="CON")
        earlier.db_ids = {10: [("e", "CON-010", "t", None)]}
        later.db_ids = {8: [("l", "CON-008", "t", None)]}
        earlier.reserved, later.reserved = {11}, {9}
        earlier.mentioned, later.mentioned = {12: "e-where"}, {13: "l-where"}
        earlier.unknown = [{"path": "/e", "reason": "x"}]
        later.unknown = [{"path": "/l", "reason": "y"}]
        earlier.unreadable = [{"path": "/eu", "reason": "x"}]
        later.unreadable = [{"path": "/lu", "reason": "y"}]
        out = mod.absorb(earlier, later)
        self.assertEqual(set(out.db_ids), {8, 10})
        self.assertEqual(out.reserved, {9, 11})
        self.assertEqual(out.mentioned, {12: "e-where", 13: "l-where"})
        self.assertEqual([u["path"] for u in out.unknown], ["/l", "/e"])
        self.assertEqual([u["path"] for u in out.unreadable], ["/lu", "/eu"])
        self.assertTrue(out.incomplete())
        for n in (8, 9, 10, 11, 12, 13):
            self.assertIsNotNone(out.used(n, probe=False), n)
        earlier.db_ids, later.db_ids = {20: [("e", "CON-020", "t", None)]}, {20: [("l", "CON-020", "t", None)]}
        self.assertEqual(mod.absorb(earlier, later).db_ids[20][0][0], "l", "the later read's own row wins")
        earlier.mentioned, later.mentioned = {12: "e-where"}, {12: "l-where"}
        self.assertEqual(mod.absorb(earlier, later).mentioned[12], "l-where", "the later read's own place wins")

    # -- R4-6: our own ref is left out of the re-check by NAME, not by the object it names ---------
    def test_r4_other_spelling_with_our_note_still_counts(self):
        sha, content = _tool_note(self.fx, "reserve", purpose="same")
        path = self._note_file("forged.json", content)
        env = self.shim("hook", "update-ref --no-deref --stdin", self._hook_create(self.RES + "CON-8", path))
        p = self.run_tool("reserve", "--purpose", "same", env=env)
        self.assertTrue(os.path.exists(env["SHIM_DONE"]), "the other writer ran")
        self.assertEqual(self._rev(self.RES + "CON-8"), sha, "precondition: it names the blob this tool writes")
        self.assertEqual((p.returncode, p.stdout), (1, ""), "DUPLICATE: CON-8 is number 8\n" + p.stderr)
        self.assertIn("came into use", p.stderr)

    # -- the enumerated decision points that no reviewer probe reached ------------------------------
    def test_r4_scan_used_precedence_and_sources(self):
        mod = self._module()
        sc = mod.Scan(prefix="CON")
        self.assertIsNone(sc.used(5))
        sc.reserved.add(5)
        sc.db_ids[6] = [("d", "CON-006", "t", None)]
        sc.mentioned[7] = "m"
        self.assertEqual(sc.used(5), "reserved")
        self.assertEqual(sc.used(6), "database:d")
        self.assertEqual(sc.used(7), "m")
        self.assertIsNone(sc.used(8))
        sc.probe = lambda n: n == 8
        self.assertEqual(sc.used(8), "reservation ref in no listing")
        self.assertIsNone(sc.used(8, probe=False), "reserve meets a late ref at update-ref, not here")
        self.assertEqual(sc.next_free(probe=True), 9)
        self.assertEqual(sc.next_free(probe=False), 8)
        self.assertEqual(sc.max_authoritative(), 6)

    def test_r4_reserve_id_used_is_refused_for_each_source(self):
        mod = self._module()
        sc = mod.Scan(prefix="CON")
        sc.reserved.add(5)
        sc.db_ids[6] = [("d", "CON-006", "t", None)]
        sc.mentioned[7] = "m"
        for n in (5, 6, 7):
            got, info = mod.reserve(self.fx.repo, sc, "p", n)
            self.assertIsNone(got, n)
            self.assertIn("already used", info)
        self.assertEqual([r for r in self.refs()], [])

    def test_r4_auto_reserve_skips_a_mention_after_a_lost_race(self):
        """CON-008 is taken by a ref the scan did not see (lost race); CON-009 is only MENTIONED. The
        next candidate after the loss must be checked again: CON-010."""
        mod = self._module()
        sc = mod.Scan(prefix="CON")
        sc.db_ids = {n: [("x", f"CON-{n:03d}", "t", None)] for n in range(1, 8)}
        sc.mentioned[9] = "m"
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="late").stdout.strip()
        run(["git", "update-ref", self.RES + "CON-008", sha], self.fx.repo, self.fx.env)
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            n, ref = mod.reserve(self.fx.repo, sc, "p", None)
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertEqual(n, 10, f"DUPLICATE: CON-009 is mentioned ({ref})")

    def test_r4_auto_reserve_starts_after_every_reservation_ref(self):
        """55 reservation refs exist (more than the race budget): `reserve` starts after them, it does
        not lose a race to each one."""
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="held").stdout.strip()
        batch = "".join(f"create {self.RES}CON-{i:03d} {sha}\n" for i in range(8, 63))
        run(["git", "update-ref", "--stdin"], self.fx.repo, self.fx.env, input=batch)
        p = self.run_tool("reserve")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-063"), p.stderr)

    def test_r4_race_loss_is_remembered_and_budgeted(self):
        mod = self._module()
        sc = mod.Scan(prefix="CON")
        sc.db_ids = {n: [("x", f"CON-{n:03d}", "t", None)] for n in range(1, 8)}
        for i in range(8, 8 + mod.MAX_RACE_RETRIES + 1):
            sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input=f"x{i}").stdout.strip()
            run(["git", "update-ref", self.RES + f"CON-{i:03d}", sha], self.fx.repo, self.fx.env)
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            with self.assertRaises(mod.Blind) as cm:
                mod.reserve(self.fx.repo, sc, "p", None)
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertIn("contention", str(cm.exception))
        self.assertEqual(sc.reserved, set(range(8, 8 + mod.MAX_RACE_RETRIES)))

    def test_r4_create_ref_symbolic_ref_at_the_name_is_taken(self):
        mod = self._module()
        run(["git", "symbolic-ref", self.RES + "CON-008", "refs/heads/nonexistent"], self.fx.repo, self.fx.env)
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="n").stdout.strip()
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            taken, _err = mod.create_ref(self.fx.repo, self.RES + "CON-008", sha)
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertTrue(taken)

    def test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out(self):
        mod = self._module()
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="n").stdout.strip()
        ref = self.RES + "CON-008"
        run(["git", "update-ref", ref, sha], self.fx.repo, self.fx.env)
        sc = mod.Scan(prefix="CON")
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            rescan = lambda own_ref=None: mod.scan_repo(self.fx.repo, "CON", "docs/workable_items.db", [],  # noqa: E731
                                                        own_ref=own_ref)
            self.assertIsNone(mod.confirm(sc, 8, ref, rescan), "our own ref alone is not a use")
            run(["git", "update-ref", self.RES + "CON-8", sha], self.fx.repo, self.fx.env)
            self.assertEqual(mod.confirm(sc, 8, ref, rescan), "reserved", "another spelling is a use")
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_r4_confirm_incomplete_recheck_is_blind(self):
        mod = self._module()
        late = mod.Scan(prefix="CON")
        late.unknown = [{"path": "/w", "reason": "gone"}]
        with self.assertRaises(mod.Blind) as cm:
            mod.confirm(mod.Scan(prefix="CON"), 8, self.RES + "CON-008", lambda own_ref=None: late)
        self.assertIn("could not be read", str(cm.exception))
        late.unknown = []
        late.unreadable = [{"path": "/w", "reason": "gone"}]
        with self.assertRaises(mod.Blind):
            mod.confirm(mod.Scan(prefix="CON"), 8, self.RES + "CON-008", lambda own_ref=None: late)

    def test_r4_ref_held_looks_up_both_spellings(self):
        mod = self._module()
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="n").stdout.strip()
        run(["git", "update-ref", self.RES + "CON-8", sha], self.fx.repo, self.fx.env)
        run(["git", "update-ref", self.RES + "CON-009", sha], self.fx.repo, self.fx.env)
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            self.assertTrue(mod.ref_held(self.fx.repo, "CON", 8), "the unpadded spelling")
            self.assertTrue(mod.ref_held(self.fx.repo, "CON", 9), "the padded spelling")
            self.assertFalse(mod.ref_held(self.fx.repo, "CON", 10))
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_r4_reservation_ref_counts_as_used_by_next(self):
        sha = run(["git", "hash-object", "-w", "--stdin"], self.fx.repo, self.fx.env, input="n").stdout.strip()
        run(["git", "update-ref", self.RES + "CON-008", sha], self.fx.repo, self.fx.env)
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "DUPLICATE: CON-008 is reserved\n" + p.stderr)

    # -- membership: every way a listed worktree is classified ---------------------------------------
    def _classify(self, rec: dict, path: str, mine: str | None = None):
        mod = self._module()
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            mine = mine or mod.rev_parse_path(self.fx.repo, "--git-common-dir")[0]
            return mod.classify(path, {"worktree": path.encode(), "HEAD": b"1" * 40, **rec}, mine)
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_r4_classify_bare_is_not_a_member(self):
        self.assertEqual(self._classify({"bare": b""}, self.fx.repo)[0], "not")

    def test_r4_classify_prunable_gone_is_not_a_member(self):
        # R5-1: renamed in meaning, name kept for the registry: a prunable absent path is "unknown"
        v, why = self._classify({"prunable": b"x"}, os.path.join(self.fx.root, "gone"))
        self.assertEqual(v, "unknown", why)
        self.assertIn("git worktree prune", why)

    def test_r4_classify_prunable_under_a_file_is_not_a_member(self):
        f = os.path.join(self.fx.root, "afile")
        open(f, "w").close()
        self.assertEqual(self._classify({"prunable": b"x"}, os.path.join(f, "wt"))[0], "unknown")

    def test_r4_classify_prunable_present_without_git_link_is_unknown(self):
        d = os.path.join(self.fx.root, "empty-wt")
        os.makedirs(d)
        self.assertEqual(self._classify({"prunable": b"x"}, d)[0], "unknown")

    def test_r4_classify_prunable_dangling_link_is_unknown(self):
        link = os.path.join(self.fx.root, "dangling")
        os.symlink(os.path.join(self.fx.root, "nowhere"), link)
        self.assertEqual(self._classify({"prunable": b"x"}, link)[0], "unknown")

    def test_r4_classify_not_prunable_absent_path_is_unknown(self):
        gone = os.path.join(self.fx.root, "gone")
        self.assertEqual(self._classify({}, gone)[0], "unknown")
        self.assertEqual(self._classify({"locked": b""}, gone)[0], "unknown")

    def test_r4_classify_other_repository_is_not_a_member(self):
        # s1 S1-1b: renamed in meaning, name kept for the registry: another repository at the path is "unknown"
        other = os.path.join(self.fx.root, "other-repo")
        os.makedirs(other)
        run(["git", "init", "-q"], other, self.fx.env)
        v, why = self._classify({}, other)
        self.assertEqual(v, "unknown", why)
        self.assertIn("another repository", why)

    def test_r4_classify_not_a_repository_is_unknown(self):
        d = os.path.join(self.fx.root, "plain")
        os.makedirs(d)
        # a `.git` entry that names nothing: the no-.git-entry check passes and git itself cannot run there
        with open(os.path.join(d, ".git"), "w") as fh:
            fh.write("gitdir: " + os.path.join(self.fx.root, "no-such-git-dir") + "\n")
        env = dict(self.fx.env, GIT_CEILING_DIRECTORIES=self.fx.root)
        saved = dict(os.environ)
        os.environ.update(env)
        try:
            verdict, why = self._classify({}, d)
            self.assertEqual(verdict, "unknown", why)
            self.assertIn("git cannot run there", why)
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_r4_classify_core_worktree_elsewhere_is_not_a_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        elsewhere = os.path.join(self.fx.root, "elsewhere")
        os.makedirs(elsewhere)
        # a linked worktree whose registration is repointed: git there reports a top level elsewhere
        cfg = os.path.join(self.fx.repo, ".git", "worktrees", "sib", "config.worktree")
        self.g("config", "extensions.worktreeConfig", "true")
        with open(cfg, "w") as fh:
            fh.write(f"[core]\n\tworktree = {elsewhere}\n")
        verdict, why = self._classify({}, sib)
        # s1 S1-1c: the registration's working copy is elsewhere: doubt, never "not a member"
        self.assertEqual(verdict, "unknown", why)
        self.assertIn("core.worktree", why)

    def test_r4_classify_ordinary_linked_worktree_is_a_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        self.assertEqual(self._classify({}, sib), ("member", ""))

    def test_r4_prunable_gone_member_is_not_read_and_not_blind(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        _rmtree_inside(self.fx.root, sib)
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"))
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stdout + p.stderr)
        self.assertIn("git worktree prune", p.stderr)
        self.g("worktree", "prune")        # control: after prune the tool answers normally
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def _held_by_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        con = sqlite3.connect(os.path.join(sib, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-008','w','w','Issues')")
        con.commit()
        con.close()
        return sib

    def _assert_blind_both(self, why):
        for cmd in ("next", "reserve"):
            p = self.run_tool(cmd)
            self.assertEqual((p.returncode, p.stdout), (2, ""), f"DUPLICATE or unproven ({cmd}, {why}): " + p.stdout + p.stderr)
            self.assertIn("git worktree", p.stderr)
        self.assertEqual(self.g("for-each-ref", "refs/workable-items/reserved/").strip(), "", "no reservation made")

    def test_r5_moved_member_is_blind_not_a_duplicate(self):
        """P5d: a member holds CON-008 uncommitted and is moved by hand (mv): the registration is
        prunable with an absent path, the live copy still holds the id."""
        sib = self._held_by_member()
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "control: " + p.stderr)
        moved = sib + "-moved"
        os.rename(sib, moved)
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self.assertFalse(os.path.lexists(sib), "precondition: the path is absent")
        self._assert_blind_both("moved")
        self.g("worktree", "repair", moved)   # control: after repair the member is read again
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), p.stderr)

    def test_r5_member_parent_moved_to_unmounted_volume_is_blind(self):
        """P5a: the member's PARENT directory moved to a volume, a link left, the volume unmounted."""
        holder = os.path.join(self.fx.root, "holder")
        os.makedirs(holder)
        sib = os.path.join(holder, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        con = sqlite3.connect(os.path.join(sib, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES ('CON-008','w','w','Issues')")
        con.commit()
        con.close()
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.rename(holder, os.path.join(vol, "holder"))
        os.symlink(os.path.join(vol, "holder"), holder)
        os.rename(vol, vol + "-unmounted")
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self.assertFalse(os.path.exists(sib), "precondition: the member path is absent")
        self._assert_blind_both("parent on an unmounted volume")
        self.g("worktree", "prune")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_r5_locked_absent_member_is_blind(self):
        sib = self._held_by_member()
        self.g("worktree", "lock", sib)
        os.rename(sib, sib + "-moved")
        self._assert_blind_both("locked, absent")

    def test_r4_member_detached_head_row_is_read(self):
        """A member's HEAD is a tip: the database it committed is read even when its working copy no
        longer holds the row (s1: no non-member exists any more, so the member is present and read)."""
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        write_db(os.path.join(sib, "docs", "workable_items.db"),
                 [("CON-001", "one", "t1"), ("CON-040", "forty", "t40")])
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "detached", cwd=sib)
        write_db(os.path.join(sib, "docs", "workable_items.db"), [("CON-001", "one", "t1")])  # only HEAD holds CON-040
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-041"), p.stderr)

    def test_r5_second_read_incomplete_reserves_nothing(self):
        """R5-3 / P5c: the first and third reads are complete, only the SECOND cannot tell a worktree:
        the tool says nothing reserved (exit 2, no output, no ref) instead of reserving."""
        import contextlib
        import io
        mod = self._module()
        real = mod.scan_repo
        calls = []

        def wrapped(*a, **k):
            sc = real(*a, **k)
            calls.append(len(calls) + 1)
            if len(calls) == 2:
                sc.unknown.append({"path": "/probe/unexaminable", "reason": "test: second read only"})
            return sc
        mod.scan_repo = wrapped
        old = dict(os.environ)
        os.environ.update(self.fx.env)
        out, err = io.StringIO(), io.StringIO()
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                rc = mod.main(["reserve", "--repo", self.fx.repo, "--no-cache"])
        finally:
            os.environ.clear()
            os.environ.update(old)
        self.assertGreaterEqual(len(calls), 2, "precondition: the second read ran")
        refs = self.g("for-each-ref", "refs/workable-items/reserved/").strip()
        self.assertEqual((rc, out.getvalue(), refs), (2, "", ""), err.getvalue())
        self.assertIn("nothing reserved", err.getvalue())

    def test_r4_unlisted_registration_is_blind(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        os.unlink(os.path.join(self.fx.repo, ".git", "worktrees", "sib", "gitdir"))
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stdout + p.stderr)


class V2S1Test(unittest.TestCase):
    """Review s1 (fresh budget, round 1) of v2 and the class behind it (section 276(C)).
    Operator decision 2026-12-18: FAIL CLOSED ON ANY DOUBT. The class, by property: every place where a
    path, a registration entry, a ref source or a git answer is absent, is a link, is "something else", or
    is out of the places the tool reads, and that is read as "nothing there holds an id". The rows are
    section H of docs/findings/id_allocator_decision_points.md; each test is of the shape of the
    reviewer's probe: the safe outcome is exit 2 with nothing printed and no reservation (or, for the
    sources the tool now reads, the correct next id)."""
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    run_tool = V2R1Test.run_tool
    RES = "refs/workable-items/reserved/"
    FMT = "files"

    def _module(self):
        spec = importlib.util.spec_from_file_location("idalloc_s1_api", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod
        spec.loader.exec_module(mod)
        return mod

    def _row(self, wt, rid):
        con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
        con.execute("INSERT INTO items VALUES (?,'w','w','Issues')", (rid,))
        con.commit()
        con.close()

    def _answers(self, tag, cmds=("next", "reserve")):
        res = {}
        for cmd in cmds:
            p = self.run_tool(cmd)
            res[cmd] = (p.returncode, p.stdout.strip())
            print(f"\nPROBE {tag} {cmd}: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-300:]!r}")
        refs = self.g("for-each-ref", "--format=%(refname)", self.RES).split()
        return res, refs

    def _assert_safe(self, tag, res, refs):
        self.assertEqual(res, {"next": (2, ""), "reserve": (2, "")}, f"{tag}: DUPLICATE or unproven")
        self.assertEqual(refs, [], f"{tag}: a reservation was made")

    def _assert_next(self, tag, want):
        res, refs = self._answers(tag)
        self.assertEqual(res, {"next": (0, want), "reserve": (0, want)}, f"{tag}: wrong id (CON-008 is a DUPLICATE)")

    def _held_member(self, path, lock=False):
        self.g("worktree", "add", "-q", path, "other")
        self._row(path, "CON-008")
        if lock:
            self.g("worktree", "lock", "--reason", "portable drive", path)
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "control (present): " + p.stderr)

    def _unmount_at_root(self, sib):
        os.rename(sib, sib + ".volume")
        os.mkdir(sib)

    def _dangling_commit(self, rid="CON-008"):
        """An unreferenced commit whose database holds `rid` (no ref, no reflog names it)."""
        tmp = os.path.join(self.fx.root, "maker")
        self.g("worktree", "add", "-q", "--detach", tmp, "main")
        self._row(tmp, rid)
        self.g("add", "-A", cwd=tmp)
        self.g("commit", "-q", "-m", "unreferenced", cwd=tmp)
        sha = self.g("rev-parse", "HEAD", cwd=tmp)
        self.g("worktree", "remove", "--force", tmp)
        self.assertEqual(self.g("for-each-ref", "--contains", sha).strip(), "", "precondition: no ref names it")
        return sha

    # ---- S1-1: membership is a property of the REGISTRATION, not of what git finds at the path -----
    def test_s1a_locked_mountpoint_root_inside_this_repository(self):
        mnt = os.path.join(self.fx.repo, "mnt")
        os.makedirs(mnt)
        sib = os.path.join(mnt, "sib")
        self._held_member(sib, lock=True)
        self._unmount_at_root(sib)
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self._assert_safe("s1a", *self._answers("s1a"))

    def test_s1b_locked_mountpoint_root_inside_another_repository(self):
        other = os.path.join(self.fx.root, "home-in-git")
        os.makedirs(other)
        run(["git", "init", "-q"], other, self.fx.env)
        sib = os.path.join(other, "usb")
        self._held_member(sib, lock=True)
        self._unmount_at_root(sib)
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self._assert_safe("s1b", *self._answers("s1b"))

    def test_s1c_locked_mountpoint_root_outside_any_repository(self):
        sib = os.path.join(self.fx.root, "usb")
        self._held_member(sib, lock=True)
        self._unmount_at_root(sib)
        self._assert_safe("s1c", *self._answers("s1c"))

    def test_s1d_unlocked_mountpoint_root_inside_this_repository(self):
        mnt = os.path.join(self.fx.repo, "mnt")
        os.makedirs(mnt)
        sib = os.path.join(mnt, "sib")
        self._held_member(sib)
        self._unmount_at_root(sib)
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self._assert_safe("s1d", *self._answers("s1d"))

    def test_s1i_locked_member_dot_git_removed_inside_this_repository(self):
        mnt = os.path.join(self.fx.repo, "wts")
        os.makedirs(mnt)
        sib = os.path.join(mnt, "sib")
        self._held_member(sib, lock=True)
        os.unlink(os.path.join(sib, ".git"))
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self._assert_safe("s1i", *self._answers("s1i"))

    def test_s1n_moved_member_new_repository_at_old_path(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        os.rename(sib, sib + "-moved")
        os.makedirs(sib)
        run(["git", "init", "-q"], sib, self.fx.env)
        self.assertNotIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        self._assert_safe("s1n", *self._answers("s1n"))

    def test_s1p_core_worktree_member_copy_elsewhere(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        elsewhere = os.path.join(self.fx.root, "elsewhere")
        os.makedirs(os.path.join(elsewhere, "docs"))
        shutil.copy(os.path.join(sib, "docs", "workable_items.db"), os.path.join(elsewhere, "docs", "workable_items.db"))
        con = sqlite3.connect(os.path.join(sib, "docs", "workable_items.db"))
        con.execute("DELETE FROM items WHERE atm_id='CON-008'")
        con.commit()
        con.close()
        self.g("config", "extensions.worktreeConfig", "true")
        with open(os.path.join(self.fx.repo, ".git", "worktrees", "sib", "config.worktree"), "w") as fh:
            fh.write(f"[core]\n\tworktree = {elsewhere}\n")
        top = self.g("rev-parse", "--show-toplevel", cwd=sib).strip()
        self.assertEqual(os.path.realpath(top), os.path.realpath(elsewhere), "precondition: git honours core.worktree")
        self._assert_safe("s1p", *self._answers("s1p"))

    def test_s1_gitfile_names_another_registration(self):
        """A path whose .git file names ANOTHER registration of this repository: git there reports this
        repository (same common directory) and the path as its top level, yet it is not THIS registration."""
        a = os.path.join(self.fx.root, "wa")
        b = os.path.join(self.fx.root, "wb")
        self._held_member(a)
        self.g("worktree", "add", "-q", "--detach", b, "main")
        reg_b = os.path.join(self.fx.repo, ".git", "worktrees", "wb")
        with open(os.path.join(a, ".git"), "w") as fh:
            fh.write("gitdir: " + reg_b + "\n")
        self._assert_safe("s1-gitfile-other-reg", *self._answers("s1-gitfile-other-reg"))

    def test_s1_classify_never_answers_not_except_bare(self):
        """Unit, by property: for a non-bare record the verdict 'not' does not exist any more."""
        mod = self._module()
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            mine = mod.rev_parse_path(self.fx.repo, "--git-common-dir")[0]
            other = os.path.join(self.fx.root, "other-repo")
            os.makedirs(other)
            run(["git", "init", "-q"], other, self.fx.env)
            for rec in ({}, {"locked": b""}, {"prunable": b"x"}):
                v, why = mod.classify(other, {"worktree": other.encode(), "HEAD": b"1" * 40, **rec}, mine)
                self.assertEqual(v, "unknown", (rec, why))
            self.assertEqual(mod.classify(other, {"worktree": other.encode(), "bare": b""}, mine)[0], "not")
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_s1_registration_is_by_property(self):
        """Unit: `_registration_is(gd, mine, p)` is True only when gd is THIS repository's registration of
        p (its gitdir file names p/.git, p/.git names it back, it sits in <common>/worktrees) or the
        common directory for its own main working tree."""
        mod = self._module()
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            mine = mod.rev_parse_path(self.fx.repo, "--git-common-dir")[0]
            wa = os.path.join(self.fx.root, "wa")
            wb = os.path.join(self.fx.root, "wb")
            self.g("worktree", "add", "-q", "--detach", wa, "main")
            self.g("worktree", "add", "-q", "--detach", wb, "main")
            reg_a = os.path.realpath(os.path.join(mine, "worktrees", "wa"))
            reg_b = os.path.realpath(os.path.join(mine, "worktrees", "wb"))
            nothing = os.path.join(self.fx.root, "nothing")
            os.makedirs(nothing)
            self.assertTrue(mod._registration_is(mine, mine, self.fx.repo))
            self.assertFalse(mod._registration_is(mine, mine, nothing))        # no .git entry: not the main tree
            self.assertTrue(mod._registration_is(reg_a, mine, wa))
            self.assertTrue(mod._registration_is(reg_b, mine, wb))
            self.assertFalse(mod._registration_is(reg_a, mine, wb))            # the other registration
            # wa's .git file names reg_b: the back link of reg_a is gone
            with open(os.path.join(wa, ".git"), "w") as fh:
                fh.write("gitdir: " + reg_b + "\n")
            self.assertFalse(mod._registration_is(reg_a, mine, wa))
            # wb's .git file names reg_a: the back link holds, the registration's own gitdir file does not
            with open(os.path.join(wb, ".git"), "w") as fh:
                fh.write("gitdir: " + reg_a + "\n")
            self.assertFalse(mod._registration_is(reg_a, mine, wb))
            # a lookalike registration outside <common>/worktrees
            fake = os.path.join(self.fx.root, "fake-reg")
            os.makedirs(fake)
            with open(os.path.join(fake, "gitdir"), "w") as fh:
                fh.write(os.path.join(nothing, ".git") + "\n")
            with open(os.path.join(nothing, ".git"), "w") as fh:
                fh.write("gitdir: " + fake + "\n")
            self.assertFalse(mod._registration_is(fake, mine, nothing))
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_s1_classify_advice_names_the_repair(self):
        mod = self._module()
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            mine = mod.rev_parse_path(self.fx.repo, "--git-common-dir")[0]
            plain = os.path.join(self.fx.root, "plain-wt")
            os.makedirs(plain)
            v, why = mod.classify(plain, {"worktree": plain.encode(), "HEAD": b"1" * 40}, mine)
            self.assertEqual(v, "unknown")
            self.assertIn("git worktree", why)
        finally:
            os.environ.clear()
            os.environ.update(saved)

    # ---- S1-2: a dangling component is BLIND, only a real component that does not exist is absent ------
    def test_s1e_member_docs_dir_on_unmounted_volume(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.rename(os.path.join(sib, "docs"), os.path.join(vol, "docs"))
        os.symlink(os.path.join(vol, "docs"), os.path.join(sib, "docs"))
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "control (mounted): " + p.stderr)
        os.rename(vol, vol + "-unmounted")
        self.assertTrue(os.path.islink(os.path.join(sib, "docs")) and not os.path.exists(os.path.join(sib, "docs")))
        self._assert_safe("s1e", *self._answers("s1e"))

    def test_s1f_this_worktree_docs_dir_on_unmounted_volume(self):
        self._row(self.fx.repo, "CON-008")
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.rename(os.path.join(self.fx.repo, "docs"), os.path.join(vol, "docs"))
        os.symlink(os.path.join(vol, "docs"), os.path.join(self.fx.repo, "docs"))
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "control (mounted): " + p.stderr)
        os.rename(vol, vol + "-unmounted")
        self._assert_safe("s1f", *self._answers("s1f"))

    def test_s1_extra_db_behind_a_dangling_parent_is_blind(self):
        vol = os.path.join(self.fx.root, "vol")
        os.makedirs(vol)
        os.symlink(vol, os.path.join(self.fx.root, "dbdir"))
        os.rename(vol, vol + "-unmounted")
        p = self.run_tool("next", "--db", os.path.join(self.fx.root, "dbdir", "x.db"))
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)

    def test_s1_stat_present_by_property(self):
        """Unit: absent ONLY for a real component that does not exist (or a file used as a directory)."""
        mod = self._module()
        r = self.fx.root
        os.makedirs(os.path.join(r, "real"))
        open(os.path.join(r, "afile"), "w").close()
        self.assertFalse(mod._stat_present(os.path.join(r, "real", "none.db"), "t"), "a missing leaf in a real directory")
        self.assertFalse(mod._stat_present(os.path.join(r, "nodir", "none.db"), "t"), "a missing real parent")
        self.assertFalse(mod._stat_present(os.path.join(r, "afile", "none.db"), "t"), "a file used as a directory")
        os.symlink(os.path.join(r, "gone"), os.path.join(r, "dangle"))
        with self.assertRaises(mod.Blind):
            mod._stat_present(os.path.join(r, "dangle", "x.db"), "t")           # dangling parent
        with self.assertRaises(mod.Blind):
            mod._stat_present(os.path.join(r, "dangle"), "t")                   # dangling leaf
        os.makedirs(os.path.join(r, "real", "deep"))
        os.symlink(os.path.join(r, "gone2"), os.path.join(r, "real", "deep", "l"))
        with self.assertRaises(mod.Blind):
            mod._stat_present(os.path.join(r, "real", "deep", "l", "a", "b.db"), "t")   # dangling in the middle
        os.symlink(os.path.join(r, "real"), os.path.join(r, "ok"))
        self.assertFalse(mod._stat_present(os.path.join(r, "ok", "none.db"), "t"), "a live link to a real directory")

    def test_s1_unexaminable_parent_is_blind(self):
        mod = self._module()
        r = self.fx.root
        d = os.path.join(r, "locked")
        os.makedirs(d)
        os.chmod(d, 0)
        try:
            if os.access(d, os.X_OK):
                self.skipTest("running with the rights to search any directory")
            with self.assertRaises(mod.Blind):
                mod._stat_present(os.path.join(d, "x.db"), "t")
            # the component walk itself: an entry under a directory that cannot be searched cannot be told
            with self.assertRaises(mod.Blind):
                mod._absent_proof(os.path.join(d, "x.db"), "t")
        finally:
            os.chmod(d, 0o700)

    # ---- S1-4: registration entries ----------------------------------------------------------------
    def test_s1j_registration_dir_is_dangling_link(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        adm = os.path.join(self.fx.repo, ".git", "worktrees", "sib")
        vol = os.path.join(self.fx.root, "admvol")
        os.makedirs(vol)
        os.rename(adm, os.path.join(vol, "sib"))
        os.symlink(os.path.join(vol, "sib"), adm)
        os.rename(vol, vol + "-unmounted")
        self._assert_safe("s1j", *self._answers("s1j"))

    def test_s1_registration_dir_is_a_live_link(self):
        """A registration that is a symbolic link is doubt even when it resolves."""
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        adm = os.path.join(self.fx.repo, ".git", "worktrees", "sib")
        vol = os.path.join(self.fx.root, "admvol")
        os.makedirs(vol)
        os.rename(adm, os.path.join(vol, "sib"))
        os.symlink(os.path.join(vol, "sib"), adm)
        self._assert_safe("s1-reg-live-link", *self._answers("s1-reg-live-link"))

    def test_s1s_registrations_directory_is_dangling_link(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        adm = os.path.join(self.fx.repo, ".git", "worktrees")
        vol = os.path.join(self.fx.root, "admvol2")
        os.makedirs(vol)
        os.rename(adm, os.path.join(vol, "worktrees"))
        os.symlink(os.path.join(vol, "worktrees"), adm)
        os.rename(vol, vol + "-unmounted")
        self.assertTrue(os.path.islink(adm) and not os.path.exists(adm), "precondition: dangling")
        self._assert_safe("s1s", *self._answers("s1s"))

    def test_s1_registration_dirs_by_property(self):
        """Unit: no registrations is [] only when the directory is really absent."""
        mod = self._module()
        r = self.fx.root
        self.assertEqual(mod._registration_dirs(os.path.join(r, "nowhere", "worktrees")), [])
        os.symlink(os.path.join(r, "gone"), os.path.join(r, "dangle"))
        with self.assertRaises(OSError):
            mod._registration_dirs(os.path.join(r, "dangle"))

    # ---- S1-5: git state outside refs/ is a source -------------------------------------------------
    def test_s1t_staged_only_row_in_this_worktree(self):
        self._row(self.fx.repo, "CON-008")
        self.g("add", "docs/workable_items.db")
        self.g("restore", "--source=HEAD", "--worktree", "docs/workable_items.db")
        self.assertIn("workable_items.db", self.g("diff", "--cached", "--stat"), "precondition: staged only")
        self._assert_next("s1t", "CON-009")

    def test_s1_staged_only_row_in_a_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        self._row(sib, "CON-008")
        self.g("add", "docs/workable_items.db", cwd=sib)
        self.g("restore", "--source=HEAD", "--worktree", "docs/workable_items.db", cwd=sib)
        self.assertIn("workable_items.db", self.g("diff", "--cached", "--stat", cwd=sib), "precondition")
        self._assert_next("s1-staged-member", "CON-009")

    def _conflict_pull(self):
        other = os.path.join(self.fx.root, "other")
        run(["git", "clone", "-q", self.fx.repo, other], self.fx.root, self.fx.env)
        self._row(other, "CON-008")
        run(["git", "-C", other, "commit", "-q", "-am", "incoming rows"], self.fx.root, self.fx.env)
        con = sqlite3.connect(os.path.join(self.fx.repo, "docs", "workable_items.db"))
        con.execute("UPDATE items SET title='renamed' WHERE atm_id=(SELECT min(atm_id) FROM items)")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "local title edit")
        pull = run(["git", "-C", self.fx.repo, "pull", "--no-rebase", "--no-edit", other, "main"],
                   self.fx.root, self.fx.env, check=False)
        self.assertNotEqual(pull.returncode, 0, "precondition: the pull conflicts")
        self.assertTrue(os.path.exists(os.path.join(self.fx.repo, ".git", "MERGE_HEAD")), "precondition")
        return other

    def test_s1u_conflicted_pull_from_url_incoming_row(self):
        self._conflict_pull()
        self._assert_next("s1u", "CON-009")

    def test_s1_index_entry_that_is_a_link_is_blind(self):
        """A symbolic link (mode 120000) at the database path in the index of a member: what it names
        cannot be read as a database; BLIND, not skipped (a skipped entry would hide the row inside)."""
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        self._row(sib, "CON-008")
        blob = self.g("hash-object", "-w", "docs/workable_items.db", cwd=sib).strip()
        self.g("checkout", "main", "--", "docs/workable_items.db", cwd=sib)
        self.g("update-index", "--cacheinfo", f"120000,{blob},docs/workable_items.db", cwd=sib)
        self._assert_safe("s1-index-link", *self._answers("s1-index-link"))

    def test_s1_conflicted_index_alone_stage_three(self):
        """Only the index names the incoming blob: the pseudo-refs are removed after the conflict."""
        self._conflict_pull()
        for n in ("MERGE_HEAD", "FETCH_HEAD", "ORIG_HEAD"):
            p = os.path.join(self.fx.repo, ".git", n)
            if os.path.exists(p):
                os.unlink(p)
        self.assertIn("workable_items.db", self.g("ls-files", "-u"), "precondition: unmerged entries")
        self._assert_next("s1-index-stage3", "CON-009")

    def test_s1_pseudo_refs_each_name_a_tip(self):
        sha = self._dangling_commit()
        for name in ("FETCH_HEAD", "MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD",
                     "AUTO_MERGE", "BISECT_HEAD"):
            with self.subTest(pseudo_ref=name):
                path = os.path.join(self.fx.repo, ".git", name)
                with open(path, "w") as fh:
                    fh.write(sha + ("\t\tbranch 'x' of https://example.invalid/r\n" if name == "FETCH_HEAD" else "\n"))
                try:
                    p = self.run_tool("next")
                    self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"),
                                     f"DUPLICATE: {name} names the commit holding CON-008\n" + p.stderr)
                finally:
                    os.unlink(path)

    def test_s1_pseudo_ref_of_a_member_names_a_tip(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        sha = self._dangling_commit()
        reg = os.path.join(self.fx.repo, ".git", "worktrees", "sib")
        with open(os.path.join(reg, "MERGE_HEAD"), "w") as fh:
            fh.write(sha + "\n")
        self._assert_next("s1-member-merge-head", "CON-009")

    def test_s1_fetch_head_not_for_merge_line_is_read(self):
        sha = self._dangling_commit()
        with open(os.path.join(self.fx.repo, ".git", "FETCH_HEAD"), "w") as fh:
            fh.write(sha + "\tnot-for-merge\tbranch 'a' of https://example.invalid/r\n")
        self._assert_next("s1-fetch-head-nfm", "CON-009")

    def test_s1_pseudo_ref_malformed_is_blind(self):
        for name in ("MERGE_HEAD", "FETCH_HEAD"):
            for body in (b"garbage\n", b"zz" * 20 + b"\n", b"\x00" * 10, b"", b"\n"):
                if name == "FETCH_HEAD" and not body.strip():
                    continue          # an empty FETCH_HEAD is legitimate (test_s1_empty_fetch_head_is_nothing)
                with self.subTest(name=name, body=body):
                    path = os.path.join(self.fx.repo, ".git", name)
                    with open(path, "wb") as fh:
                        fh.write(body)
                    try:
                        p = self.run_tool("next")
                        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
                        self.assertIn(name, p.stderr)
                    finally:
                        os.unlink(path)

    def test_s1_pseudo_ref_that_is_a_link_or_a_directory_is_blind(self):
        good = os.path.join(self.fx.root, "good-sha")
        with open(good, "w") as fh:
            fh.write(self.g("rev-parse", "main") + "\n")
        path = os.path.join(self.fx.repo, ".git", "ORIG_HEAD")
        try:
            os.symlink(good, path)
            p = self.run_tool("next")
            self.assertEqual((p.returncode, p.stdout), (2, ""), "link: " + p.stderr)
            os.unlink(path)
            os.mkdir(path)
            p = self.run_tool("next")
            self.assertEqual((p.returncode, p.stdout), (2, ""), "directory: " + p.stderr)
        finally:
            if os.path.islink(path):
                os.unlink(path)
            elif os.path.isdir(path):
                os.rmdir(path)

    def test_s1_pseudo_ref_naming_a_missing_object_is_blind(self):
        path = os.path.join(self.fx.repo, ".git", "FETCH_HEAD")
        with open(path, "w") as fh:
            fh.write("1234567890123456789012345678901234567890\t\tbranch 'a' of https://example.invalid/r\n")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("FETCH_HEAD", p.stderr)

    def test_s1_empty_fetch_head_is_nothing(self):
        open(os.path.join(self.fx.repo, ".git", "FETCH_HEAD"), "w").close()
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    def test_s1_rebase_in_progress_is_blind(self):
        self.g("checkout", "-q", "-b", "topic", "main")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title='topic title' WHERE atm_id='CON-001'")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "topic edit")
        self.g("checkout", "-q", "main")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title='main title' WHERE atm_id='CON-001'")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "main edit")
        self.g("checkout", "-q", "topic")
        r = run(["git", "rebase", "main"], self.fx.repo, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the rebase stops on the database")
        self.assertTrue(os.path.isdir(os.path.join(self.fx.repo, ".git", "rebase-merge")), "precondition")
        self._assert_safe("s1-rebase", *self._answers("s1-rebase"))
        self.assertIn("rebase", self.run_tool("next").stderr)

    def test_s1_sequencer_and_rebase_apply_dirs_are_blind(self):
        for d in ("sequencer", "rebase-apply", "rebase-merge"):
            with self.subTest(state_dir=d):
                path = os.path.join(self.fx.repo, ".git", d)
                os.makedirs(path)
                try:
                    p = self.run_tool("next")
                    self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
                finally:
                    shutil.rmtree(path)

    def test_s1_rebase_in_a_member_is_blind(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        os.makedirs(os.path.join(self.fx.repo, ".git", "worktrees", "sib", "rebase-merge"))
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)

    # ---- cannot-tell is reported for every command ------------------------------------------------
    def test_s1_check_and_audit_never_say_free_when_blind(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        os.rename(sib, sib + "-moved")
        os.makedirs(sib)
        run(["git", "init", "-q"], sib, self.fx.env)
        p = self.run_tool("check", "CON-008")
        self.assertEqual(p.returncode, 2, "check of the held id must not say free: " + p.stdout)
        p = self.run_tool("audit")
        # audit never says clean: a finding (1) or blind (2), and it names the cannot-tell worktree
        self.assertIn(p.returncode, (1, 2), p.stdout + p.stderr)
        self.assertIn("CANNOT TELL", p.stdout + p.stderr)

    # ---- T1: a locked member's HEAD commit is a tip --------------------------------------------------
    def test_s1q_locked_member_detached_head_commit_is_read(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        self._row(sib, "CON-008")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "detached commit", cwd=sib)
        # the index and the working copy go back to main's database: only the HEAD commit holds CON-008
        self.g("checkout", "main", "--", "docs/workable_items.db", cwd=sib)
        self.g("worktree", "lock", "--reason", "portable drive", sib)
        self._assert_next("s1q", "CON-009")

    def test_s1_unlocked_member_detached_head_commit_is_read(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        self._row(sib, "CON-008")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "detached commit", cwd=sib)
        self.g("checkout", "main", "--", "docs/workable_items.db", cwd=sib)
        self._assert_next("s1-unlocked-head", "CON-009")

    # ---- T3: the half-written registration is BLIND, never 0 ---------------------------------------
    def test_s1_listed_prunable_registration_is_blind_not_free(self):
        sib = os.path.join(self.fx.root, "sib")
        self._held_member(sib)
        _rmtree_inside(self.fx.root, sib)
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"))
        self._assert_safe("s1-prunable", *self._answers("s1-prunable"))


class V2S1Reftable(unittest.TestCase):
    """The same shapes in a repository with the reftable ref store (git >= 2.45), and (V2S1Files) the
    files format as the control of the same steps."""
    FMT = "reftable"
    run_tool = V2R1Test.run_tool
    RES = V2S1Test.RES
    _row = V2S1Test._row
    _answers = V2S1Test._answers
    _assert_safe = V2S1Test._assert_safe

    def setUp(self):
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        root = self._td.name
        self.fx = type("F", (), {})()
        self.fx.root = root
        self.fx.env = make_env(root)
        self.fx.repo = os.path.join(root, "repo")
        os.makedirs(os.path.join(self.fx.repo, "docs"))
        r = run(["git", "init", "-q", "--ref-format=" + self.FMT], self.fx.repo, self.fx.env, check=False)
        if r.returncode != 0:
            self.skipTest("this git cannot make a " + self.FMT + " repository: " + r.stderr)
        write_db(os.path.join(self.fx.repo, "docs", "workable_items.db"),
                 [("CON-001", "one", "t1"), ("CON-002", "two", "t2")])
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "base")
        self.g("branch", "other")

    def tearDown(self):
        self._td.cleanup()

    def g(self, *a, cwd=None):
        return run(["git", *a], cwd or self.fx.repo, self.fx.env).stdout

    def test_s1k_format_precondition(self):
        self.assertEqual(self.g("rev-parse", "--show-ref-format").strip(), self.FMT)

    def test_s1l_moved_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        self._row(sib, "CON-003")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-004"), p.stderr)
        os.rename(sib, sib + "-moved")
        res, refs = self._answers("s1l")
        self.assertEqual(res, {"next": (2, ""), "reserve": (2, "")})
        self.assertEqual(refs, [])

    def _private_ref_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        self._row(sib, "CON-003")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "keep", cwd=sib)
        self.g("update-ref", "refs/worktree/keep", "HEAD", cwd=sib)
        self.g("reset", "-q", "--hard", "HEAD~1", cwd=sib)
        return sib

    def test_s1m_private_ref_of_a_registration_is_read(self):
        """Both formats answer the same: CON-004, because the per-worktree ref of a registration names a
        commit whose database holds CON-003 (the member is present and read as a member)."""
        self._private_ref_member()
        res, refs = self._answers("s1m-present")
        self.assertEqual(res["next"], (0, "CON-004"), "DUPLICATE: the private ref of a registration is not read")
        self.assertEqual(res["reserve"], (0, "CON-004"))

    def test_s1m_private_ref_of_a_registration_whose_path_is_another_repository(self):
        sib = self._private_ref_member()
        _rmtree_inside(self.fx.root, sib)
        os.makedirs(sib)
        run(["git", "init", "-q"], sib, self.fx.env)
        res, refs = self._answers("s1m")
        self.assertEqual(res, {"next": (2, ""), "reserve": (2, "")}, "doubt must be BLIND in both formats")
        self.assertEqual(refs, [])

    def test_s1m_private_ref_read_for_every_registration_by_property(self):
        """The registration's refs are read independently of its working tree: the reader is asked for
        the git directory of every registration (a locked one with an absent path included)."""
        mod = V2S1Test._module(self)
        sib = self._private_ref_member()
        self.g("worktree", "lock", "--reason", "x", sib)
        os.rename(sib, sib + "-moved")
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        try:
            sc = mod.Scan(prefix="CON")
            refs, others = mod.read_refs(self.fx.repo, mod._git_path(self.fx.repo, "--git-common-dir", "c"),
                                         mod._git_path(self.fx.repo, "--git-dir", "g"), mod.id_regex("CON"), sc)
            keep = self.g("rev-parse", "refs/worktree/keep", "--", cwd=sib + "-moved").split()[0]
            self.assertIn(keep, others, "the registration's private ref is in `others` though its path is absent")
        finally:
            os.environ.clear()
            os.environ.update(saved)


class V2S1Files(V2S1Reftable):
    FMT = "files"


def _rmtree_inside(root: str, path: str) -> None:
    """Remove `path` when it is strictly inside `root` (a test's own mkdtemp directory)."""
    real, base = os.path.realpath(path), os.path.realpath(root)
    if not real.startswith(base + os.sep) or real == base:
        raise AssertionError(f"refusing to delete {path!r}: not inside {root!r}")
    shutil.rmtree(real)


# ---- review s2 (fresh budget, round 2): the class "a place git can hold an id-bearing commit or blob that this
# tool did not enumerate", derived BY PROPERTY for BOTH ref formats (docs/findings/id_allocator_decision_points.md
# section I). V2S2Test, V2S2Reftable and V2S2Files are the reviewer's probes probe_s2.py / probe_s2b.py adopted
# VERBATIM (s2_00 .. s2_27; the only change: `T.` -> module names). V2S2MatrixReftable / V2S2MatrixFiles run every
# source scenario under each ref format (git 2.53.0 here; floors: git 2.44, SQLite 3.37, Python 3.11).
def _s2_row(wt, rid):
    con = sqlite3.connect(os.path.join(wt, "docs", "workable_items.db"))
    con.execute("INSERT INTO items VALUES (?,'w','w','Issues')", (rid,))
    con.commit()
    con.close()


def _s2_has(wt, rid):
    path = os.path.join(wt, "docs", "workable_items.db")
    if not os.path.exists(path):
        return False
    con = sqlite3.connect("file:" + path + "?mode=ro", uri=True)
    try:
        return bool(con.execute("SELECT 1 FROM items WHERE atm_id=?", (rid,)).fetchall())
    finally:
        con.close()


def _s2_write(path, text):
    with open(path, "w") as fh:
        fh.write(text)


class _S2Common:
    RES = "refs/workable-items/reserved/"

    def _probe(self, tag, held, want, env=None, cwd=None, allow_blind=True):
        """next must be `want` (exit 0) or, when allowed, exit 2 with nothing; check of `held`
        must never be exit 0 (free)."""
        p = self.run_tool("next", env=env, cwd=cwd)
        nxt = (p.returncode, p.stdout.strip())
        print(f"\nPROBE {tag} next: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-400:]!r}")
        c = self.run_tool("check", held, env=env, cwd=cwd)
        print(f"PROBE {tag} check {held}: rc={c.returncode} out={c.stdout.strip()[:200]!r} err={c.stderr.strip()[-200:]!r}")
        ok = {(0, want)} | ({(2, "")} if allow_blind else set())
        self.assertIn(nxt, ok, f"{tag}: next answered {nxt}: {held} is a DUPLICATE (or a wrong answer)")
        self.assertNotEqual(c.returncode, 0, f"{tag}: check {held} says FREE")
        return nxt


class V2S2Test(_S2Common, unittest.TestCase):
    """Files ref format. Fixture: next = CON-008 (see Fixture). The reviewer's probes, verbatim."""
    setUp = IdAllocatorTest.setUp
    tearDown = IdAllocatorTest.tearDown
    g = IdAllocatorTest.g
    run_tool = V2R1Test.run_tool

    def _commit_file(self, name, text, cwd=None):
        _s2_write(os.path.join(cwd or self.fx.repo, name), text)
        self.g("add", "--", name, cwd=cwd)
        self.g("commit", "-q", "-m", "edit " + name, cwd=cwd)

    _row = staticmethod(_s2_row)
    _dangling_commit = V2S1Test._dangling_commit

    def test_s2_00_control(self):
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-008"), p.stderr)

    # ---- git state outside refs/ that holds a database copy: MERGE_AUTOSTASH ------------------------
    def test_s2_01_merge_autostash_conflict_this_worktree(self):
        """`git merge --autostash` (or `git pull --autostash`, merge.autoStash) with a conflict: the
        uncommitted row is moved into a stash commit named ONLY by $GIT_DIR/MERGE_AUTOSTASH until the
        merge ends (then git applies it back). It is not in refs/stash, not in the working copy, not
        in the index. The tool reads refs/stash and MERGE_HEAD, not MERGE_AUTOSTASH."""
        self.g("checkout", "-q", "-b", "c", "main")
        self._commit_file("z.txt", "theirs\n")
        self.g("checkout", "-q", "main")
        self._commit_file("z.txt", "ours\n")
        _s2_row(self.fx.repo, "CON-008")
        r = run(["git", "merge", "--autostash", "--no-edit", "c"], self.fx.repo, self.fx.env, check=False)
        print("\nmerge:", r.returncode, r.stdout[-300:], r.stderr[-300:])
        self.assertNotEqual(r.returncode, 0, "precondition: the merge conflicts")
        self.assertTrue(os.path.exists(os.path.join(self.fx.repo, ".git", "MERGE_AUTOSTASH")), "precondition")
        self.assertFalse(_s2_has(self.fx.repo, "CON-008"), "precondition: the row left the working copy")
        self.assertEqual(self.g("stash", "list").strip(), "", "precondition: not in refs/stash")
        self._probe("s2-01", "CON-008", "CON-009")

    def test_s2_02_merge_autostash_conflict_in_a_member(self):
        self.g("checkout", "-q", "-b", "c2", "main")
        self._commit_file("z2.txt", "theirs\n")
        self.g("checkout", "-q", "main")
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "-b", "mb", sib, "main")
        self._commit_file("z2.txt", "ours\n", cwd=sib)
        _s2_row(sib, "CON-008")
        r = run(["git", "merge", "--autostash", "--no-edit", "c2"], sib, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the merge conflicts")
        self.assertTrue(os.path.exists(os.path.join(self.fx.repo, ".git", "worktrees", "sib", "MERGE_AUTOSTASH")))
        self.assertFalse(_s2_has(sib, "CON-008"), "precondition")
        self._probe("s2-02", "CON-008", "CON-009")

    # ---- inherited git configuration through the environment (not scrubbed) -------------------------
    def test_s2_05_core_worktree_from_environment(self):
        """GIT_WORK_TREE is scrubbed; the same setting arrives through GIT_CONFIG_COUNT/KEY/VALUE or
        GIT_CONFIG_PARAMETERS (set by `git -c` for an alias, a hook, a filter) and is not scrubbed."""
        _s2_row(self.fx.repo, "CON-008")
        empty = os.path.join(self.fx.root, "elsewhere")
        os.makedirs(os.path.join(empty, "docs"))
        decoy = os.path.join(self.fx.root, "decoy")
        os.makedirs(os.path.join(decoy, "docs"))
        with open(os.path.join(decoy, "docs", "workable_items.db"), "wb") as fh:
            fh.write(subprocess.run(["git", "-C", self.fx.repo, "show", "HEAD:docs/workable_items.db"],
                                    stdout=subprocess.PIPE, env=self.fx.env, check=True).stdout)
        for name, where in (("count-empty", empty), ("count-decoy", decoy), ("params-empty", empty),
                            ("params-decoy", decoy)):
            with self.subTest(env=name):
                if name.startswith("count"):
                    env = dict(self.fx.env, GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="core.worktree",
                               GIT_CONFIG_VALUE_0=where)
                else:
                    env = dict(self.fx.env, GIT_CONFIG_PARAMETERS=f"'core.worktree'='{where}'")
                top = run(["git", "rev-parse", "--show-toplevel"], self.fx.repo, env, check=False)
                print(f"\n{name}: git rev-parse --show-toplevel -> {top.stdout.strip()!r} {top.stderr.strip()[:120]!r}")
                self._probe("s2-05-" + name, "CON-008", "CON-009", env=env)

    # ---- the S1-2 class with a REAL mount point instead of a link -----------------------------------
    def test_s2_06_docs_dir_is_an_unmounted_mount_point_this_worktree(self):
        """docs/ is a mount point (a real, empty directory once the volume is unmounted): every path
        component is real, the tracked database is missing from the working copy (git status:
        'deleted', unstaged). The uncommitted row CON-008 is on the unmounted volume."""
        _s2_row(self.fx.repo, "CON-008")
        os.rename(os.path.join(self.fx.repo, "docs"), os.path.join(self.fx.root, "docs.volume"))
        os.mkdir(os.path.join(self.fx.repo, "docs"))
        st = self.g("status", "--porcelain")
        print("\nstatus:", st)
        # g() strips stdout, so the porcelain status loses its leading blank (first run: probe defect)
        self.assertIn("D docs/workable_items.db", st, "precondition: deleted in the working copy")
        self.assertEqual(self.g("ls-files", "docs/workable_items.db"), "docs/workable_items.db",
                         "precondition: still in the index (unstaged deletion)")
        self._probe("s2-06", "CON-008", "CON-009")

    def test_s2_07_docs_dir_is_an_unmounted_mount_point_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        _s2_row(sib, "CON-008")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-009"), "control: " + p.stderr)
        os.rename(os.path.join(sib, "docs"), os.path.join(self.fx.root, "sibdocs.volume"))
        os.mkdir(os.path.join(sib, "docs"))
        self._probe("s2-07", "CON-008", "CON-009")

    # ---- a repository that is a submodule (git directory under the superproject) ---------------------
    def test_s2_10_submodule_with_a_linked_worktree_member(self):
        sup = os.path.join(self.fx.root, "super")
        os.makedirs(sup)
        run(["git", "init", "-q"], sup, self.fx.env)
        run(["git", "-c", "protocol.file.allow=always", "submodule", "add", "-q", self.fx.repo, "sub"],
            sup, self.fx.env)
        sub = os.path.join(sup, "sub")
        self.assertTrue(os.path.isfile(os.path.join(sub, ".git")), "precondition: a gitfile submodule")
        ctl = self.run_tool("next", cwd=sub)
        print(f"\nPROBE s2-10 control next: rc={ctl.returncode} out={ctl.stdout.strip()!r} err={ctl.stderr.strip()[-300:]!r}")
        wt = os.path.join(self.fx.root, "subwt")
        run(["git", "worktree", "add", "-q", "-b", "w", wt], sub, self.fx.env)
        _s2_row(wt, "CON-008")
        self._probe("s2-10", "CON-008", "CON-009", cwd=sub)

    # ---- notes are tips (guide line 43) --------------------------------------------------------------
    def test_s2_11_note_text_names_the_id(self):
        self.g("notes", "add", "-m", "CON-008 is promised to the release item", "main")
        self._probe("s2-11", "CON-008", "CON-009")

    # ---- concurrent allocators -----------------------------------------------------------------------
    def test_s2_15_concurrent_reserves_never_share_an_id(self):
        procs = [subprocess.Popen([sys.executable, TOOL, "reserve"], cwd=self.fx.repo, env=self.fx.env,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) for _ in range(6)]
        outs = [(p.wait(), p.stdout.read().strip(), p.stderr.read().strip()[-200:]) for p in procs]
        for o in outs:
            print("\nPROBE s2-15 reserve:", o)
        got = [o[1] for o in outs if o[0] == 0]
        self.assertTrue(all(o[0] in (0, 2) for o in outs), outs)
        self.assertEqual(len(got), len(set(got)), f"DUPLICATE reservations: {got}")
        refs = self.g("for-each-ref", "--format=%(refname)", self.RES).split()
        self.assertEqual(sorted(self.RES + x for x in got), sorted(refs), "each answer has exactly its ref")
        self.assertTrue(got, "liveness: no reserve succeeded")

    # ---- a member's stash and a member's bisect ref --------------------------------------------------
    def test_s2_16_stash_made_in_a_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        _s2_row(sib, "CON-008")
        self.g("stash", "-q", cwd=sib)
        self.assertFalse(_s2_has(sib, "CON-008"), "precondition")
        self._probe("s2-16", "CON-008", "CON-009")

    def test_s2_17_bisect_ref_of_a_member(self):
        """refs/bisect/* is per worktree (PER_WORKTREE_NS). A member bisects with bad = its commit
        holding CON-008, then checks out main: the commit is named only by the member's refs/bisect/bad."""
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        _s2_row(sib, "CON-008")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "bad", cwd=sib)
        bad = self.g("rev-parse", "HEAD", cwd=sib).strip()
        run(["git", "bisect", "start", bad, "main"], sib, self.fx.env, check=False)
        self.g("checkout", "-q", "--detach", "main", cwd=sib)
        self.assertEqual(self.g("rev-parse", "refs/bisect/bad", cwd=sib).strip(), bad, "precondition")
        self.assertEqual(self.g("for-each-ref", "--contains", bad).strip(), "", "precondition: no shared ref")
        self.assertFalse(_s2_has(sib, "CON-008"), "precondition")
        self._probe("s2-17", "CON-008", "CON-009")

    # ---- witness for the retired mutant R3-member-no-common-dir ---------------------------------------
    def _commondir_elsewhere(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "-b", "wtb", sib, "main")
        other = os.path.join(self.fx.root, "otherclone")
        run(["git", "clone", "-q", self.fx.repo, other], self.fx.root, self.fx.env)
        with open(os.path.join(self.fx.repo, ".git", "worktrees", "sib", "commondir"), "w") as fh:
            fh.write(os.path.join(other, ".git") + "\n")
        cd = run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], sib, self.fx.env).stdout.strip()
        self.assertEqual(os.path.realpath(cd), os.path.realpath(os.path.join(other, ".git")), "precondition")
        return sib, other

    def test_s2_19_registration_whose_commondir_names_another_repository(self):
        """The registration of THIS repository (path, .git file, gitdir back-link all intact) whose
        commondir file was edited to name another repository: the check `theirs != mine` is the only
        thing that makes this 'cannot tell' (the author retired its mutant as EQUIVALENT)."""
        self._commondir_elsewhere()
        p = self.run_tool("next")
        print(f"\nPROBE s2-19 next: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-300:]!r}")
        self.assertEqual((p.returncode, p.stdout), (2, ""), "the registration is doubt: " + p.stderr)

    def test_s2_19b_commit_made_through_it_lands_in_the_other_repository(self):
        sib, other = self._commondir_elsewhere()
        self.g("checkout", "-q", "-b", "x", cwd=sib)
        _s2_row(sib, "CON-008")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "made in the registration", cwd=sib)
        self.g("checkout", "-q", "--detach", self.g("rev-parse", "main").strip(), cwd=sib)
        self.assertFalse(_s2_has(sib, "CON-008"), "precondition")
        self.assertIn("refs/heads/x", run(["git", "for-each-ref"], other, self.fx.env).stdout)
        self._probe("s2-19b", "CON-008", "CON-009")

    # ---- witness for the retired mutant R4-prunable-head-not-recorded ---------------------------------
    def test_s2_20_prunable_registration_head_is_still_read_for_check(self):
        """A prunable registration (its directory removed) whose HEAD commit holds CON-008: `next`
        is BLIND; `check CON-008` reads the HEAD and answers USED (1), not UNKNOWN (2)."""
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, "main")
        _s2_row(sib, "CON-008")
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "held by a HEAD", cwd=sib)
        _rmtree(sib)
        self.assertIn("prunable", self.g("worktree", "list", "--porcelain"), "precondition")
        p = self.run_tool("next")
        c = self.run_tool("check", "CON-008")
        print(f"\nPROBE s2-20 next: rc={p.returncode} out={p.stdout.strip()!r}; check: rc={c.returncode} "
              f"out={c.stdout.strip()[:200]!r} err={c.stderr.strip()[-200:]!r}")
        self.assertEqual((p.returncode, p.stdout), (2, ""))
        self.assertEqual(c.returncode, 1, "check must find CON-008 in the prunable HEAD: " + c.stdout + c.stderr)

    # ---- probe_s2b ------------------------------------------------------------------------------------
    def test_s2_26_fetch_head_second_line(self):
        """A FETCH_HEAD of several lines (one `git fetch` of several refs writes one line per ref): the
        commit holding CON-008 is named only on the SECOND line. Kills NM03-fetch-head-first-line-only."""
        sha = self._dangling_commit()
        main = self.g("rev-parse", "main").strip()
        path = os.path.join(self.fx.repo, ".git", "FETCH_HEAD")
        with open(path, "w") as fh:
            fh.write(f"{main}\t\tbranch 'main' of https://example.invalid/r\n"
                     f"{sha}\tnot-for-merge\tbranch 'topic' of https://example.invalid/r\n")
        self._probe("s2_26", "CON-008", "CON-009", allow_blind=True)

    def test_s2_27_octopus_merge_head_second_line_of_a_member(self):
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", sib, "other")
        sha = self._dangling_commit()
        main = self.g("rev-parse", "main").strip()
        reg = os.path.join(self.fx.repo, ".git", "worktrees", "sib")
        with open(os.path.join(reg, "MERGE_HEAD"), "w") as fh:
            fh.write(f"{main}\n{sha}\n")
        self._probe("s2_27", "CON-008", "CON-009", allow_blind=True)


class V2S2Reftable(_S2Common, unittest.TestCase):
    """reftable store (git >= 2.45): root refs other than FETCH_HEAD and MERGE_HEAD live INSIDE the ref
    store (no file under $GIT_DIR). V2S2Files: the same steps as the control."""
    FMT = "reftable"
    setUp = V2S1Reftable.setUp
    tearDown = V2S1Reftable.tearDown
    g = V2S1Reftable.g
    run_tool = V2R1Test.run_tool

    def test_s2_23_format(self):
        self.assertEqual(self.g("rev-parse", "--show-ref-format").strip(), self.FMT)

    def test_s2_24_reset_leaves_the_commit_in_orig_head(self):
        """The tool's own rule (H10): ORIG_HEAD is a tip. After `git reset --hard HEAD~1` the commit
        holding CON-003 is named only by ORIG_HEAD (and the reflog)."""
        _s2_row(self.fx.repo, "CON-003")
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "c3")
        c3 = self.g("rev-parse", "HEAD").strip()
        self.g("reset", "-q", "--hard", "HEAD~1")
        self.assertEqual(self.g("rev-parse", "ORIG_HEAD").strip(), c3, "precondition")
        print(f"\n{self.FMT}: ORIG_HEAD file present: {os.path.exists(os.path.join(self.fx.repo, '.git', 'ORIG_HEAD'))}")
        self._probe("s2-24-" + self.FMT, "CON-003", "CON-004")

    def test_s2_25_stash_is_read_not_refused(self):
        """A stash entry holding CON-003: the answer is CON-004 (the stash is read). A refusal (2)
        here is a false refusal (a FAIL-bluff of the cross-check), not a duplicate."""
        _s2_row(self.fx.repo, "CON-003")
        self.g("stash", "-q")
        p = self.run_tool("next")
        print(f"\nPROBE s2-25-{self.FMT} next: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-300:]!r}")
        self.assertNotEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), "DUPLICATE")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-004"), "false refusal: " + p.stderr)


class V2S2Files(V2S2Reftable):
    FMT = "files"


# ---- the source matrix: every source that can hold an id-bearing commit or blob, under BOTH ref formats ----
class _S2Matrix(_S2Common):
    """Fixture: CON-001, CON-002 committed on main; branch `other`; next = CON-003. Each scenario hides a
    row CON-003 in ONE source and requires `next` = CON-004 and `check CON-003` = USED (exit 1), or, where the
    source is a half-done operation the tool refuses to read, BLIND (exit 2, nothing printed)."""
    setUp = V2S1Reftable.setUp
    tearDown = V2S1Reftable.tearDown
    g = V2S1Reftable.g
    run_tool = V2R1Test.run_tool
    FMT = "files"
    RID = "CON-003"
    WANT = "CON-004"

    def _git_d(self, cwd=None):
        return os.path.join(cwd or self.fx.repo, ".git")

    def _expect(self, tag, cwd=None, want=None, held=None):
        want = want or self.WANT
        held = held or self.RID
        p = self.run_tool("next", cwd=cwd)
        c = self.run_tool("check", held, cwd=cwd)
        print(f"\nPROBE {tag}[{self.FMT}] next: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-300:]!r}"
              f"\nPROBE {tag}[{self.FMT}] check {held}: rc={c.returncode} out={c.stdout.strip()[:160]!r}")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, want), f"{tag}: DUPLICATE or false refusal: {p.stderr}")
        self.assertEqual(c.returncode, 1, f"{tag}: check {held} must say USED (1), not {c.returncode}: {c.stdout}")

    def _blind(self, tag, cwd=None, held=None):
        held = held or self.RID
        p = self.run_tool("next", cwd=cwd)
        c = self.run_tool("check", held, cwd=cwd)
        print(f"\nPROBE {tag}[{self.FMT}] next: rc={p.returncode} out={p.stdout.strip()!r} err={p.stderr.strip()[-300:]!r}")
        self.assertEqual((p.returncode, p.stdout), (2, ""), f"{tag}: DUPLICATE or unproven: {p.stderr}")
        self.assertNotEqual(c.returncode, 0, f"{tag}: check says FREE")
        self.assertEqual(self.g("for-each-ref", "--format=%(refname)", self.RES).split(), [], f"{tag}: a reservation was made")

    def _hidden(self, rid=None, base="main"):
        """An unreferenced commit (on `base`) whose database holds `rid`; nothing names it."""
        rid = rid or self.RID
        tmp = os.path.join(self.fx.root, "maker-" + rid)
        self.g("worktree", "add", "-q", "--detach", tmp, base)
        _s2_row(tmp, rid)
        self.g("add", "-A", cwd=tmp)
        self.g("commit", "-q", "-m", "hidden " + rid, cwd=tmp)
        sha = self.g("rev-parse", "HEAD", cwd=tmp).strip()
        self.g("worktree", "remove", "--force", tmp)
        self.assertEqual(self.g("for-each-ref", "--contains", sha).strip(), "", "precondition: no ref names it")
        return sha

    def _member(self, name="sib", branch="other"):
        sib = os.path.join(self.fx.root, name)
        self.g("worktree", "add", "-q", sib, branch)
        return sib

    def _commit_file(self, name, text, cwd=None):
        _s2_write(os.path.join(cwd or self.fx.repo, name), text)
        self.g("add", "--", name, cwd=cwd)
        self.g("commit", "-q", "-m", "edit " + name, cwd=cwd)

    def _conflict_branch(self, cwd=None, branch="c"):
        """A branch `c` whose z.txt conflicts with the checked-out branch's z.txt."""
        base = self.g("rev-parse", "HEAD", cwd=cwd).strip()
        self.g("checkout", "-q", "-b", branch, base, cwd=cwd)
        self._commit_file("z.txt", "theirs\n", cwd=cwd)
        self.g("checkout", "-q", "-", cwd=cwd)
        self._commit_file("z.txt", "ours\n", cwd=cwd)

    def test_m00_format_precondition_and_control(self):
        self.assertEqual(self.g("rev-parse", "--show-ref-format").strip(), self.FMT)
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), p.stderr)

    # ---- refs: every namespace, by property (heads, tags, remotes, notes, replace, original, custom, bisect,
    # worktree, rewritten, workable-items); loose and packed -------------------------------------------------
    NAMESPACES = ("refs/heads/x", "refs/tags/x", "refs/remotes/origin/x", "refs/notes/x", "refs/original/refs/heads/x",
                  "refs/custom/x", "refs/workable-items/other/x", "refs/bisect/bad", "refs/worktree/keep",
                  "refs/rewritten/x", "refs/prefetch/x")

    def test_m01_every_ref_namespace_names_a_tip(self):
        sha = self._hidden()
        for pack in (False, True):
            for ref in self.NAMESPACES:
                with self.subTest(ref=ref, packed=pack):
                    self.g("update-ref", ref, sha)
                    if pack:
                        self.g("pack-refs", "--all")
                    try:
                        self._expect(f"m01 {ref} packed={pack}")
                    finally:
                        self.g("update-ref", "-d", ref)

    def test_m01b_replace_ref_and_annotated_tag_name_a_tip(self):
        sha = self._hidden()
        main = self.g("rev-parse", "main").strip()
        with self.subTest(kind="replace"):
            self.g("update-ref", "refs/replace/" + main, sha)
            try:
                self._expect("m01b replace")
            finally:
                self.g("update-ref", "-d", "refs/replace/" + main)
        with self.subTest(kind="annotated tag"):
            self.g("tag", "-a", "-m", "t", "ann", sha)
            try:
                self._expect("m01b annotated tag")
            finally:
                self.g("tag", "-d", "ann")

    def test_m01c_the_private_refs_of_a_member_name_a_tip(self):
        sha = self._hidden()
        sib = self._member()
        for ref in ("refs/bisect/bad", "refs/worktree/keep", "refs/rewritten/x"):
            with self.subTest(ref=ref):
                self.g("update-ref", ref, sha, cwd=sib)
                try:
                    self._expect(f"m01c member {ref}")
                finally:
                    self.g("update-ref", "-d", ref, cwd=sib)

    def test_m01d_a_ref_that_is_a_replacement_hides_nothing(self):
        """refs/replace of the commit that holds the row, pointing at one that does not: the raw object is read."""
        sha = self._hidden()
        self.g("branch", "keep", sha)
        main = self.g("rev-parse", "main").strip()
        self.g("replace", "-f", sha, main)
        self._expect("m01d replaced tip")

    # ---- root refs / pseudo-refs of this worktree and of a member ---------------------------------------------
    def test_m02_orig_head_after_reset(self):
        _s2_row(self.fx.repo, self.RID)
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "c3")
        self.g("reset", "-q", "--hard", "HEAD~1")
        self._expect("m02 ORIG_HEAD")

    def test_m02b_orig_head_in_a_member(self):
        sib = self._member()
        _s2_row(sib, self.RID)
        self.g("add", "-A", cwd=sib)
        self.g("commit", "-q", "-m", "c3", cwd=sib)
        self.g("reset", "-q", "--hard", "HEAD~1", cwd=sib)
        self._expect("m02b member ORIG_HEAD")

    def _autostash(self, cwd, index_only=False):
        """A conflicted `git merge --autostash` with the row uncommitted (or staged only) first."""
        self._conflict_branch(cwd=cwd, branch="cs" + str(abs(hash(cwd)) % 9973))
        branch = self.g("for-each-ref", "--format=%(refname:short)", "refs/heads/cs*", cwd=cwd).split()[0]
        if index_only:
            _s2_row(cwd, self.RID)
            self.g("add", "--", "docs/workable_items.db", cwd=cwd)
            with open(os.path.join(cwd, "docs", "workable_items.db"), "wb") as fh:
                fh.write(subprocess.run(["git", "-C", cwd, "show", "HEAD:docs/workable_items.db"],
                                        stdout=subprocess.PIPE, env=self.fx.env, check=True).stdout)
        else:
            _s2_row(cwd, self.RID)
        r = run(["git", "merge", "--autostash", "--no-edit", branch], cwd, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the merge conflicts: " + r.stdout + r.stderr)
        self.assertEqual(self.g("rev-parse", "-q", "--verify", "MERGE_AUTOSTASH", cwd=cwd).strip() != "", True,
                         "precondition: MERGE_AUTOSTASH names a commit")
        self.assertFalse(_s2_has(cwd, self.RID), "precondition: the row left the working copy")
        self.assertEqual(self.g("stash", "list", cwd=cwd).strip(), "", "precondition: not in refs/stash")

    def test_m03_merge_autostash_this_worktree(self):
        self._autostash(self.fx.repo)
        self._expect("m03 MERGE_AUTOSTASH")

    def test_m03b_merge_autostash_member(self):
        sib = self._member(branch="other")
        self.g("checkout", "-q", "-b", "mb", cwd=sib)
        self._autostash(sib)
        self._expect("m03b member MERGE_AUTOSTASH")

    def test_m03c_merge_autostash_row_only_in_the_index_commit(self):
        """The row is STAGED only (the working copy is the committed one): the autostash commit's tree has no
        row, its SECOND parent (the index commit) has: a tip is read together with its non-first parents."""
        self._autostash(self.fx.repo, index_only=True)
        self._expect("m03c MERGE_AUTOSTASH index commit")

    def test_m04_merge_head_only(self):
        sha = self._hidden()
        r = run(["git", "merge", "--no-ff", "--no-commit", sha], self.fx.repo, self.fx.env, check=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.g("restore", "--source=HEAD", "--staged", "--worktree", "--", "docs/workable_items.db")
        self.assertEqual(self.g("rev-parse", "MERGE_HEAD").strip(), sha, "precondition")
        self._expect("m04 MERGE_HEAD")

    def _conflicting_pick(self, verb):
        """`git cherry-pick` / `git revert` of a hidden commit that conflicts on the database, with the
        database then restored to HEAD (the conflict resolved): only CHERRY_PICK_HEAD / REVERT_HEAD name it."""
        sha = self._hidden()
        con = sqlite3.connect(os.path.join(self.fx.repo, "docs", "workable_items.db"))
        con.execute("UPDATE items SET title='moved' WHERE atm_id='CON-001'")
        con.commit()
        con.close()
        self.g("commit", "-q", "-am", "main changes the database too")
        r = run(["git", verb, sha], self.fx.repo, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, f"precondition: {verb} conflicts: " + r.stdout + r.stderr)
        return sha

    def test_m05_cherry_pick_head_only(self):
        sha = self._conflicting_pick("cherry-pick")
        self.g("checkout", "HEAD", "--", "docs/workable_items.db")
        head = "CHERRY_PICK_HEAD"
        self.assertEqual(self.g("rev-parse", head).strip(), sha, "precondition")
        self._expect("m05 CHERRY_PICK_HEAD")

    def test_m05b_conflicted_index_stage_three_only(self):
        sha = self._conflicting_pick("cherry-pick")
        self.g("update-ref", "-d", "CHERRY_PICK_HEAD")
        self.assertIn(" 3\t", self.g("ls-files", "-u", "--", "docs/workable_items.db"), "precondition: stage 3")
        self.assertNotEqual(run(["git", "rev-parse", "-q", "--verify", "CHERRY_PICK_HEAD"], self.fx.repo, self.fx.env,
                                check=False).returncode, 0, "precondition")
        self._expect("m05b stage 3")

    def test_m06_revert_head_only(self):
        sha = self._conflicting_pick("revert")
        self.g("checkout", "HEAD", "--", "docs/workable_items.db")
        self.assertEqual(self.g("rev-parse", "REVERT_HEAD").strip(), sha, "precondition")
        self._expect("m06 REVERT_HEAD")

    def test_m07_rebase_in_progress_is_blind(self):
        self._conflict_branch(branch="rb")
        r = run(["git", "rebase", "rb"], self.fx.repo, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the rebase stops: " + r.stdout + r.stderr)
        self.assertTrue(os.path.isdir(os.path.join(self._git_d(), "rebase-merge")), "precondition")
        self._blind("m07 rebase")

    def test_m08_bisect_this_worktree_and_member(self):
        sha = self._hidden()
        sib = self._member()
        for where, cwd in (("this", self.fx.repo), ("member", sib)):
            with self.subTest(where=where):
                run(["git", "bisect", "start", sha, "main"], cwd, self.fx.env, check=False)
                self.g("checkout", "-q", "--detach", "main", cwd=cwd)
                try:
                    self.assertEqual(self.g("rev-parse", "refs/bisect/bad", cwd=cwd).strip(), sha, "precondition")
                    self._expect(f"m08 bisect {where}")
                finally:
                    run(["git", "bisect", "reset"], cwd, self.fx.env, check=False)

    def test_m09_root_ref_unknown_name_by_content(self):
        sha = self._hidden()
        _s2_write(os.path.join(self._git_d(), "SOME_NEW_REF"), sha + "\n")
        self._expect("m09 unknown root ref holding an object name")

    def test_m09b_root_ref_unknown_name_garbage_is_blind(self):
        """S3-2: an unknown capital-name file is classified by what it holds. Garbage with no object name names
        nothing (git's own EDIT_DESCRIPTION, a third party's draft file): not BLIND. A STRICT root ref name
        (MERGE_HEAD) holding garbage is a damaged ref: BLIND."""
        _s2_write(os.path.join(self._git_d(), "SOME_NEW_REF"), "this is not an object name\n")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), p.stderr)
        _s2_write(os.path.join(self._git_d(), "MERGE_HEAD"), "this is not an object name\n")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("MERGE_HEAD", p.stderr)

    def test_m09c_known_text_files_and_symbolic_root_refs_are_not_refs(self):
        _s2_write(os.path.join(self._git_d(), "MERGE_MSG"), "Merge branch x\n")
        _s2_write(os.path.join(self._git_d(), "NOTES_MERGE_REF"), "ref: refs/notes/commits\n")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), p.stderr)

    def test_m09d_notes_merge_in_progress_is_blind(self):
        os.mkdir(os.path.join(self._git_d(), "NOTES_MERGE_WORKTREE"))
        self._blind("m09d notes merge")
        p = self.run_tool("next")
        self.assertIn("in progress", p.stderr, "refused for the right reason (not as a root-ref file that is no regular file)")

    def test_m10_fetch_head_and_merge_head_of_several_lines(self):
        sha = self._hidden()
        main = self.g("rev-parse", "main").strip()
        _s2_write(os.path.join(self._git_d(), "FETCH_HEAD"), f"{main}\t\tbranch 'main' of u\n{sha}\tnot-for-merge\tbranch 't' of u\n")
        self._expect("m10 FETCH_HEAD second line")
        os.unlink(os.path.join(self._git_d(), "FETCH_HEAD"))
        sib = self._member()
        _s2_write(os.path.join(self._git_d(), "worktrees", "sib", "MERGE_HEAD"), f"{main}\n{sha}\n")
        self._expect("m10 member MERGE_HEAD second line")

    def test_m10b_real_fetch_of_two_refs_names_a_tip(self):
        """A real `git fetch` of two refs from another repository: FETCH_HEAD has two lines, the commit holding
        the row is named only on the second (the branch that made it known is then deleted)."""
        sha = self._hidden()
        self.g("branch", "held", sha)
        other = os.path.join(self.fx.root, "up")
        run(["git", "clone", "-q", "--no-local", self.fx.repo, other], self.fx.root, self.fx.env)
        self.g("branch", "-D", "held")
        run(["git", "fetch", "-q", other, "main", "refs/remotes/origin/held"], self.fx.repo, self.fx.env)
        with open(os.path.join(self._git_d(), "FETCH_HEAD")) as fh:
            lines = fh.read().splitlines()
        self.assertEqual(len(lines), 2, "precondition")
        self.assertEqual(self.g("for-each-ref", "--contains", sha).strip(), "", "precondition: no ref names it")
        self._expect("m10b real FETCH_HEAD")

    # ---- stash (all entries, any worktree), index (all stages), working copies --------------------------------
    def test_m11_stash_entries_this_worktree_and_member(self):
        _s2_row(self.fx.repo, "CON-003")
        self.g("stash", "-q")
        _s2_row(self.fx.repo, "CON-004")
        self.g("stash", "-q")
        sib = self._member()
        _s2_row(sib, "CON-005")
        self.g("stash", "-q", cwd=sib)
        self.assertEqual(len(self.g("stash", "list").splitlines()), 3, "precondition")
        self._expect("m11 three stash entries", want="CON-006", held="CON-005")
        c = self.run_tool("check", "CON-003")
        self.assertEqual(c.returncode, 1, c.stdout)

    def test_m12_staged_only_row_in_the_index(self):
        sib = self._member()
        for where, cwd in (("this", self.fx.repo), ("member", sib)):
            with self.subTest(where=where):
                _s2_row(cwd, self.RID)
                self.g("add", "--", "docs/workable_items.db", cwd=cwd)
                with open(os.path.join(cwd, "docs", "workable_items.db"), "wb") as fh:
                    fh.write(subprocess.run(["git", "-C", cwd, "show", "HEAD:docs/workable_items.db"],
                                            stdout=subprocess.PIPE, env=self.fx.env, check=True).stdout)
                self.assertFalse(_s2_has(cwd, self.RID), "precondition")
                try:
                    self._expect(f"m12 index {where}")
                finally:
                    self.g("reset", "-q", "--", "docs/workable_items.db", cwd=cwd)

    def test_m13_uncommitted_row_in_this_worktree_and_member(self):
        sib = self._member()
        _s2_row(sib, self.RID)
        self._expect("m13 member working copy")
        _s2_row(self.fx.repo, "CON-004")
        self._expect("m13 this working copy", want="CON-005", held="CON-004")

    def test_m14_database_tracked_but_missing_is_blind(self):
        _s2_row(self.fx.repo, self.RID)
        os.rename(os.path.join(self.fx.repo, "docs"), os.path.join(self.fx.root, "docs.volume"))
        os.mkdir(os.path.join(self.fx.repo, "docs"))
        self._blind("m14 this worktree")

    def test_m14b_database_tracked_but_missing_in_a_member_is_blind(self):
        sib = self._member()
        _s2_row(sib, self.RID)
        os.rename(os.path.join(sib, "docs"), os.path.join(self.fx.root, "sibdocs.volume"))
        os.mkdir(os.path.join(sib, "docs"))
        self._blind("m14b member")

    def test_m14c_database_file_deleted_and_directory_gone_is_blind(self):
        _s2_row(self.fx.repo, self.RID)
        shutil.move(os.path.join(self.fx.repo, "docs"), os.path.join(self.fx.root, "docs.moved"))
        self._blind("m14c docs moved away")

    def test_m14d_staged_deletion_and_skip_worktree_are_not_blind(self):
        """The working copy absent is no doubt when git itself says so: a staged deletion (the index no
        longer tracks it: the committed copy is still read) or a skip-worktree entry (sparse checkout)."""
        os.unlink(os.path.join(self.fx.repo, "docs", "workable_items.db"))
        self.g("rm", "-q", "--cached", "--", "docs/workable_items.db")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), "staged deletion: " + p.stderr)
        self.g("reset", "-q", "--", "docs/workable_items.db")
        self.g("update-index", "--skip-worktree", "--", "docs/workable_items.db")
        self.assertFalse(os.path.exists(os.path.join(self.fx.repo, "docs", "workable_items.db")), "precondition")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), "skip-worktree: " + p.stderr)

    # ---- linked worktrees: present, moved, locked, prunable ----------------------------------------------------
    def test_m15_member_detached_head_commit_is_a_tip(self):
        sha = self._hidden()
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, sha)
        self.g("checkout", "-q", "--detach", "main", cwd=sib)
        self.g("worktree", "add", "-q", "--detach", os.path.join(self.fx.root, "sib2"), sha)
        self._expect("m15 member HEAD")

    def test_m16_prunable_locked_moved_members_are_blind(self):
        sib = self._member("sibp")
        _s2_row(sib, self.RID)
        _rmtree_inside(self.fx.root, sib)
        self._blind("m16 prunable")
        self.g("worktree", "prune")
        sib2 = self._member("sibl")
        _s2_row(sib2, self.RID)
        self.g("worktree", "lock", "--reason", "drive", sib2)
        os.rename(sib2, sib2 + ".volume")
        os.mkdir(sib2)
        self._blind("m16 locked at a mount point")

    # ---- object store: alternates, shallow ----------------------------------------------------------------------
    def test_m17_objects_through_alternates(self):
        sha = self._hidden()
        self.g("branch", "held", sha)
        shared = os.path.join(self.fx.root, "shared")
        r = run(["git", "clone", "-q", "--shared", "--ref-format=" + self.FMT, self.fx.repo, shared], self.fx.root, self.fx.env,
                check=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.exists(os.path.join(shared, ".git", "objects", "info", "alternates")), "precondition")
        p = self.run_tool("next", cwd=shared)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-004"), p.stderr)
        self.assertEqual(self.run_tool("check", self.RID, cwd=shared).returncode, 1)

    def test_m18_shallow_clone_is_blind(self):
        for i in range(2):
            self._commit_file(f"f{i}.txt", "x\n")
        shallow = os.path.join(self.fx.root, "shallow")
        r = run(["git", "clone", "-q", "--depth=1", "--no-local", "--ref-format=" + self.FMT, self.fx.repo, shallow],
                self.fx.root, self.fx.env, check=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        p = self.run_tool("next", cwd=shallow)
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)

    # ---- text sources: notes, reservations --------------------------------------------------------------------
    def test_m19_note_text_and_commit_message_name_the_id(self):
        self.g("notes", "add", "-m", self.RID + " is promised to the release item", "main")
        self._expect("m19 note")

    def test_m20_real_git_ops_do_not_refuse_a_clean_repository(self):
        """False-refusal guards (§11.4.201(1)): after commit, reset, stash pop, merge, bisect reset, gc, a clean
        repository is answered, in both ref formats."""
        _s2_row(self.fx.repo, "CON-003")
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "c3")
        self.g("reset", "-q", "--hard", "HEAD~1")
        _s2_row(self.fx.repo, "CON-004")
        self.g("stash", "-q")
        self.g("stash", "pop", "-q")
        self.g("gc", "-q")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-005"), p.stderr)

    # ---- unit level: the readers' own fail-closed rules ------------------------------------------------------
    def _mod(self):
        return V2S1Test._module(self)

    def _env_scope(self):
        saved = dict(os.environ)
        os.environ.update(self.fx.env)
        return saved

    def _paths(self, mod):
        return (self.fx.repo, mod._git_path(self.fx.repo, "--git-common-dir", "c"),
                mod._git_path(self.fx.repo, "--git-dir", "g"))

    def test_m21_git_lists_a_root_ref_with_no_file_is_blind_in_the_files_format(self):
        if self.FMT != "files":
            self.skipTest("a root ref without a file is the normal reftable state")
        mod = self._mod()
        saved = self._env_scope()
        try:
            real = mod._root_ref_listing
            top, common, gitdir = self._paths(mod)
            have = self.g("rev-parse", "HEAD").strip()   # an object this repository HAS: only the missing file refuses
            mod._root_ref_listing = lambda t, g: real(t, g) + [(have, "GHOST_REF")]
            with self.assertRaises(mod.Blind) as cm:
                mod.git_state_tips(top, common, gitdir)
            self.assertIn("GHOST_REF", str(cm.exception))
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_m22_a_git_without_root_ref_listing_is_blind_in_reftable_and_files_only_in_files(self):
        mod = self._mod()
        saved = self._env_scope()
        try:
            top, common, gitdir = self._paths(mod)
            mod.root_refs_supported = lambda t: False
            if self.FMT == "reftable":
                with self.assertRaises(mod.Blind) as cm:
                    mod.git_state_tips(top, common, gitdir)
                self.assertIn("2.45", str(cm.exception))
            else:
                self.assertIsInstance(mod.git_state_tips(top, common, gitdir), set)
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_m23_stash_second_reader_must_agree(self):
        _s2_row(self.fx.repo, "CON-003")
        self.g("stash", "-q")
        mod = self._mod()
        saved = self._env_scope()
        try:
            top, common, _ = self._paths(mod)
            stash = self.g("rev-parse", "refs/stash").strip()
            self.assertTrue(mod.stash_commits(top, common, stash), "control: the real stash is read")
            real_git = mod.git

            def lying(repo, *a, **k):
                if a[:1] == ("rev-parse",) and any("refs/stash@{" in x for x in a) and "--verify" not in a:
                    return b"f" * 40 + b"\n"
                return real_git(repo, *a, **k)

            def beyond(repo, *a, **k):
                if a[:1] == ("rev-parse",) and "--verify" in a and any("refs/stash@{" in x for x in a):
                    return (stash + "\n").encode()
                return real_git(repo, *a, **k)
            for name, fn in (("by-index answers another commit", lying), ("an entry beyond the list exists", beyond)):
                with self.subTest(name):
                    mod.git = fn
                    try:
                        with self.assertRaises(mod.Blind):
                            mod.stash_commits(top, common, stash)
                    finally:
                        mod.git = real_git
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_m25_stash_entries_must_equal_the_reflog_file_in_the_files_format(self):
        """Files format only (the reftable store has no reflog file): git answers (both readers) one entry more
        than the reflog file holds -> BLIND. Kills V2S2-stash-file-compare-never."""
        if self.FMT != "files":
            self.skipTest("the reflog file exists only in the files format")
        _s2_row(self.fx.repo, "CON-003")
        self.g("stash", "-q")
        mod = self._mod()
        saved = self._env_scope()
        try:
            top, common, _ = self._paths(mod)
            stash = self.g("rev-parse", "refs/stash").strip()
            extra = self.g("rev-parse", "main").strip()
            real_git = mod.git

            def liar(repo, *a, **k):
                if a[:2] == ("log", "-g"):
                    return real_git(repo, *a, **k) + extra.encode() + b"\n"
                if a[:1] == ("rev-parse",) and "--verify" not in a and any("refs/stash@{" in x for x in a):
                    refs = [x for x in a if x.startswith("refs/stash@{")]
                    head = real_git(repo, "rev-parse", *refs[:-1]) if len(refs) > 1 else b""
                    return head + extra.encode() + b"\n"
                return real_git(repo, *a, **k)
            mod.git = liar
            try:
                with self.assertRaises(mod.Blind) as cm:
                    mod.stash_commits(top, common, stash)
                print("\nm25 Blind:", cm.exception)
                self.assertIn("reflog holds", str(cm.exception))
            finally:
                mod.git = real_git
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_m26_an_unlistable_git_directory_is_blind(self):
        """The root-ref files are found by listing the git directory: a directory that cannot be listed is
        BLIND, not 'no root refs'. Kills V2S2-unlistable-git-dir-accepted."""
        mod = self._mod()
        saved = self._env_scope()
        try:
            top, common, gitdir = self._paths(mod)
            real = mod.os.listdir

            def broken(path=".", *a, **k):
                if os.path.realpath(path) == os.path.realpath(gitdir):
                    raise PermissionError(13, "Permission denied")
                return real(path, *a, **k)
            mod.os.listdir = broken
            try:
                with self.assertRaises(mod.Blind) as cm:
                    mod._root_ref_files(gitdir)
                self.assertIn("cannot be listed", str(cm.exception))
                with self.assertRaises(mod.Blind):
                    mod.git_state_tips(top, common, gitdir)
            finally:
                mod.os.listdir = real
        finally:
            os.environ.clear()
            os.environ.update(saved)

    def test_m24_submodule_member_and_environment_redirects(self):
        """A superproject's submodule with a linked worktree holding the row (the tool runs in the submodule)."""
        sup = os.path.join(self.fx.root, "super")
        os.makedirs(sup)
        run(["git", "init", "-q", "--ref-format=" + self.FMT], sup, self.fx.env)
        run(["git", "-c", "protocol.file.allow=always", "submodule", "add", "-q", self.fx.repo, "sub"], sup, self.fx.env)
        sub = os.path.join(sup, "sub")
        wt = os.path.join(self.fx.root, "subwt")
        run(["git", "worktree", "add", "-q", "-b", "w", wt], sub, self.fx.env)
        _s2_row(wt, self.RID)
        self._expect("m24 submodule worktree", cwd=sub)
        env = dict(self.fx.env, GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="core.worktree", GIT_CONFIG_VALUE_0=wt)
        p = self.run_tool("next", cwd=sub, env=env)
        self.assertIn((p.returncode, p.stdout.strip()), {(0, "CON-004"), (2, "")}, p.stderr)


class V2S2MatrixReftable(_S2Matrix, unittest.TestCase):
    FMT = "reftable"


class V2S2MatrixFiles(_S2Matrix, unittest.TestCase):
    FMT = "files"


# -- review s3 (round 3), the decision of 2026-12-19: reflogs are read; root refs are classified by property -------
class _S3Matrix(_S2Common):
    """Review s3 of the id allocator (dd5f1078), ported: probes p1, p2b, p3 (reviewer, `probe_s3b`), r1, r2, r3, f1 to f6
    and s1 (reviewer, `probe_s3`) as permanent tests, both ref formats. Fixture of _S2Matrix: CON-001, CON-002 on main;
    branch `other`; next = CON-003. The helpers are _S2Matrix's (borrowed, so its tests are not run again)."""
    setUp = _S2Matrix.setUp
    tearDown = _S2Matrix.tearDown
    g = _S2Matrix.g
    run_tool = _S2Matrix.run_tool
    FMT = "files"
    RID = "CON-003"
    WANT = "CON-004"
    _git_d = _S2Matrix._git_d
    _expect = _S2Matrix._expect
    _blind = _S2Matrix._blind
    _hidden = _S2Matrix._hidden
    _member = _S2Matrix._member
    _commit_file = _S2Matrix._commit_file

    def _gd(self, cwd):
        return self.g("rev-parse", "--absolute-git-dir", cwd=cwd).strip()

    def _commit_row(self, rid=None, cwd=None, msg="mint"):
        _s2_row(cwd or self.fx.repo, rid or self.RID)
        self.g("add", "-A", cwd=cwd)
        self.g("commit", "-q", "-m", msg, cwd=cwd)
        return self.g("rev-parse", "HEAD", cwd=cwd).strip()

    def _detached_commit_with_row(self, cwd=None, rid=None, parents=None, msg="mint"):
        """A commit whose database holds `rid`, made with commit-tree: no reflog, no ref names it; the worktree is put
        back clean."""
        cwd = cwd or self.fx.repo
        _s2_row(cwd, rid or self.RID)
        self.g("add", "-A", cwd=cwd)
        tree = self.g("write-tree", cwd=cwd).strip()
        ps = []
        for p in (parents or ["HEAD"]):
            ps += ["-p", p]
        sha = self.g("commit-tree", tree, *ps, "-m", msg, cwd=cwd).strip()
        self.g("reset", "-q", "--hard", cwd=cwd)
        return sha

    def _only_in_reflog(self, sha):
        self.assertEqual(self.g("for-each-ref", "--contains", sha).strip(), "", "precondition: no ref names it")
        for n in ("ORIG_HEAD", "FETCH_HEAD", "MERGE_HEAD", "AUTO_MERGE"):
            r = run(["git", "rev-parse", "-q", "--verify", n], self.fx.repo, self.fx.env, check=False)
            self.assertNotEqual(r.stdout.strip(), sha, f"precondition: {n} names it")
        self.assertIn(sha, self.g("rev-list", "--reflog").split(), "precondition: a reflog names it")

    # ---- S3-1: a commit named only by a reflog holds its ids ---------------------------------------
    def test_s3_r1_reset_twice_leaves_the_minted_row_only_in_the_reflog(self):
        c3 = self._commit_row()
        self.g("reset", "-q", "--hard", "HEAD~1")
        self.g("reset", "-q", "--hard", "HEAD")          # a later op that overwrites ORIG_HEAD
        self._only_in_reflog(c3)
        self._expect("r1 reflog-only commit")
        r = self.run_tool("reserve", "--purpose", "second")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, self.WANT), r.stderr)

    def test_s3_r2_deleted_branch_leaves_the_minted_row_only_in_the_head_reflog(self):
        self.g("checkout", "-q", "-b", "feat")
        c3 = self._commit_row()
        self.g("checkout", "-q", "main")
        self.g("branch", "-q", "-D", "feat")
        self._only_in_reflog(c3)
        self._expect("r2 deleted branch")

    def test_s3_r3_a_reserved_id_survives_the_reset(self):
        r = self.run_tool("reserve", "--purpose", "first")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, self.RID), r.stderr)
        c3 = self._commit_row()
        self.g("reset", "-q", "--hard", "HEAD~1")
        self.g("reset", "-q", "--hard", "HEAD")
        self._only_in_reflog(c3)
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.WANT), p.stderr)

    def test_s3_reflog_of_another_worktree_head_holds_its_ids(self):
        wt2 = self._member("wt2", "other")
        c3 = self._commit_row(cwd=wt2)
        self.g("reset", "-q", "--hard", "HEAD~1", cwd=wt2)
        self.g("reset", "-q", "--hard", "HEAD", cwd=wt2)
        self.assertEqual(self.g("for-each-ref", "--contains", c3).strip(), "", "precondition")
        self._expect("member HEAD reflog, run from main")
        self._expect("member HEAD reflog, run from the member", cwd=wt2)

    def test_s3_reflog_of_a_per_worktree_ref_of_a_member_holds_its_ids(self):
        """The reflog of a per-worktree ref (refs/worktree/*) of a member holds its ids. (Measured, git 2.53: git's own
        `rev-list --reflog` already walks the reflogs of every worktree, so the per-registration loop of reflog_tips is
        defence in depth and its mutant is recorded as equivalent, _EQUIVALENT_S3.)"""
        wt2 = self._member("wt2", "other")
        base = self.g("rev-parse", "HEAD", cwd=wt2).strip()
        c3 = self._detached_commit_with_row(cwd=wt2, parents=[base])
        self.g("update-ref", "--create-reflog", "refs/worktree/k", c3, cwd=wt2)
        self.g("update-ref", "refs/worktree/k", base, cwd=wt2)
        self.assertEqual(self.g("for-each-ref", "--contains", c3, cwd=wt2).strip(), "", "precondition: no ref names it")
        self._expect("per-worktree ref reflog of a member, run from main")

    def test_s3_pruned_reflog_object_is_counted_not_blind(self):
        self._commit_row(rid="CON-050")
        self.g("reset", "-q", "--hard", "HEAD~1")
        self.g("update-ref", "-d", "ORIG_HEAD")   # (a stale ORIG_HEAD is the f5 case: BLIND with advice)
        self.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
        self.g("gc", "-q", "--prune=now")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), p.stderr)   # a lost-and-collected commit cannot be seen

    def test_s3_reflog_file_pruned_object_is_ignored_and_counted(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        zero = "0" * 40
        ghost = "1" * 40
        _s2_write(os.path.join(self._git_d(), "logs", "refs", "heads", "ghost"),
                  f"{zero} {ghost} T <t@e> 1 +0000\tbranch: gone\n")
        p = self.run_tool("next", "--json")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn('"reflog_pruned": 1', p.stdout.replace('":1', '": 1'))

    def test_s3_reflog_file_with_an_invalid_ref_name_still_holds_its_ids(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        sha = self._hidden()
        _s2_write(os.path.join(self._git_d(), "logs", "refs", "heads", "a..b"),
                  f"{'0' * 40} {sha} T <t@e> 1 +0000\tbranch: odd name\n")
        self.assertEqual(self.g("rev-list", "--reflog").split().count(sha), 0, "precondition: git ignores that file")
        self._expect("reflog file with a name git ignores")

    def test_s3_damaged_reflog_line_is_blind(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        _s2_write(os.path.join(self._git_d(), "logs", "refs", "heads", "other"), "this is not a reflog line\n")
        self._blind("damaged reflog")
        _s2_write(os.path.join(self._git_d(), "logs", "refs", "heads", "other"), f"{'1' * 40}\n")   # an object name and nothing else
        self._blind("damaged reflog, one word")
        self.assertIn("does not start with two object names", self.run_tool("next").stderr,
                      "a one-word line is refused by the line check, not by an IndexError")

    def test_s3_reflog_file_entry_that_deleted_a_ref_holds_its_old_name(self):
        """A reflog line `<old> 0000 ...` (the ref was deleted) holds `old`; both names of a line count."""
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        sha = self._hidden()
        _s2_write(os.path.join(self._git_d(), "logs", "refs", "heads", "a..b"),
                  f"{sha} {'0' * 40} T <t@e> 1 +0000\tbranch: deleted\n")
        self.assertEqual(self.g("rev-list", "--reflog").split().count(sha), 0, "precondition: git ignores that file")
        self._expect("reflog file whose entry deleted the ref")

    def test_s3_empty_strict_root_ref_is_blind(self):
        for name in ("MERGE_HEAD", "CHERRY_PICK_HEAD"):
            with self.subTest(name=name):
                path = os.path.join(self._git_d(), name)
                _s2_write(path, "")
                try:
                    p = self.run_tool("next")
                    self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
                    self.assertIn(name, p.stderr)
                finally:
                    os.unlink(path)

    def test_s3_member_detached_head_without_a_reflog_is_a_tip(self):
        """A member detached at a commit that no ref and no reflog names (its HEAD reflog expired): its HEAD holds the ids."""
        c3 = self._detached_commit_with_row()
        sib = os.path.join(self.fx.root, "sib")
        base = self.g("rev-parse", "HEAD").strip()
        self.g("worktree", "add", "-q", "--detach", sib, c3)
        # HEAD stays at c3, but the member's index and working copy hold the old database: only HEAD names the row
        self.g("restore", f"--source={base}", "--staged", "--worktree", "--", "docs/workable_items.db", cwd=sib)
        self.g("update-ref", "-d", "ORIG_HEAD", cwd=sib)   # `worktree add --detach` leaves ORIG_HEAD = the same commit
        self.g("reflog", "expire", "--expire=now", "--all", cwd=sib)
        self.g("reflog", "expire", "--expire=now", "--all")
        self.assertEqual(self.g("for-each-ref", "--contains", c3).strip(), "", "precondition: no ref names it")
        seen = run(["git", "rev-list", "--no-walk", "--reflog", "--stdin"], self.fx.repo, self.fx.env, input="").stdout
        self.assertNotIn(c3, seen.split(), "precondition: no reflog names it")
        self._expect("member detached HEAD, no reflog")

    def test_s3_member_detached_head_commit_message_names_the_id(self):
        """The message walk reads the member's detached HEAD too: a commit whose MESSAGE (not its database) names the id."""
        base = self.g("rev-parse", "HEAD").strip()
        tree = self.g("rev-parse", "HEAD^{tree}").strip()
        c3 = self.g("commit-tree", tree, "-p", base, "-m", f"mint {self.RID} for the importer").strip()
        sib = os.path.join(self.fx.root, "sib")
        self.g("worktree", "add", "-q", "--detach", sib, c3)
        self.g("update-ref", "-d", "ORIG_HEAD", cwd=sib)
        self.g("reflog", "expire", "--expire=now", "--all", cwd=sib)
        self.g("reflog", "expire", "--expire=now", "--all")
        self.assertEqual(self.g("for-each-ref", "--contains", c3).strip(), "", "precondition: no ref names it")
        self._expect("member detached HEAD, id in the message only")

    def test_s3_reflog_directory_symlink_is_blind(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        elsewhere = os.path.join(self.fx.root, "elsewhere")
        os.makedirs(elsewhere)
        os.symlink(elsewhere, os.path.join(self._git_d(), "logs", "refs", "heads", "linked"))
        self._blind("a symbolic link inside logs/")

    def test_s3_reflog_file_that_is_not_regular_is_blind(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        os.mkfifo(os.path.join(self._git_d(), "logs", "refs", "heads", "fifo"))
        self._blind("a fifo inside logs/")

    def test_s3_logs_directory_replaced_by_a_symlink_is_blind(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        logs = os.path.join(self._git_d(), "logs")
        moved = os.path.join(self.fx.root, "logs-moved")
        os.rename(logs, moved)
        os.symlink(moved, logs)
        self._blind("logs/ is a symbolic link")

    # ---- S3-13: reviewer probes p1, p2b, p3 -------------------------------------------------------
    def test_s3_p1_orig_head_of_the_common_git_dir_seen_from_a_member(self):
        c3 = self._detached_commit_with_row()
        self.g("update-ref", "ORIG_HEAD", c3)
        wt2 = self._member("wt2", "other")
        self._expect("p1 ORIG_HEAD of the main git dir, run from a member", cwd=wt2)

    def test_s3_p2b_worktree_ref_of_main_seen_from_a_member(self):
        c3 = self._detached_commit_with_row()
        self.g("update-ref", "refs/worktree/keep", c3)
        wt2 = self._member("wt2", "other")
        self.assertNotIn(c3, self.g("for-each-ref", "--format=%(objectname)", cwd=wt2), "precondition")
        self._expect("p2b refs/worktree/keep of main, run from a member", cwd=wt2)

    def test_s3_p3_orig_head_octopus_third_parent(self):
        base = self.g("rev-parse", "HEAD").strip()
        tree = self.g("rev-parse", "HEAD^{tree}").strip()
        s1 = self.g("commit-tree", tree, "-p", base, "-m", "side one").strip()
        c3 = self._detached_commit_with_row()
        octo = self.g("commit-tree", tree, "-p", base, "-p", s1, "-p", c3, "-m", "octopus").strip()
        self.g("update-ref", "ORIG_HEAD", octo)
        self._expect("p3 ORIG_HEAD = octopus, row only in the third parent")

    def test_s3_p3b_orig_head_octopus_third_parent_seen_from_a_member(self):
        base = self.g("rev-parse", "HEAD").strip()
        tree = self.g("rev-parse", "HEAD^{tree}").strip()
        s1 = self.g("commit-tree", tree, "-p", base, "-m", "side one").strip()
        c3 = self._detached_commit_with_row()
        octo = self.g("commit-tree", tree, "-p", base, "-p", s1, "-p", c3, "-m", "octopus").strip()
        self.g("update-ref", "ORIG_HEAD", octo)
        wt2 = self._member("wt2", "other")
        self._expect("p3b octopus ORIG_HEAD of main, from a member", cwd=wt2)

    def test_s3_p5_rebase_stopped_in_a_member_is_blind_from_main(self):
        wt2 = self._member("wt2", "other")
        self._commit_file("q.txt", "member\n", cwd=wt2)
        self._commit_file("q.txt", "main\n")
        r = run(["git", "rebase", "main"], wt2, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the rebase stops on the conflict")
        try:
            self._blind("p5 rebase stopped in a member, run from main")
            self._blind("p5 rebase stopped in a member, run from the member", cwd=wt2)
        finally:
            run(["git", "rebase", "--abort"], wt2, self.fx.env, check=False)

    # ---- S3-2: git's own capital-name files are not a refusal ---------------------------------------
    def test_s3_f1_edit_description_file_is_not_blind(self):
        _s2_write(os.path.join(self._git_d(), "EDIT_DESCRIPTION"), "a branch description\n")
        self._next_is_free("f1")

    def test_s3_f3_bisect_first_parent_file_is_not_blind(self):
        _s2_write(os.path.join(self._git_d(), "BISECT_FIRST_PARENT"), "")
        self._next_is_free("f3")

    def test_s3_f4_bisect_run_file_is_not_blind(self):
        _s2_write(os.path.join(self._git_d(), "BISECT_RUN"), "sh -c 'grep -q v0 b.txt'\n")
        self._next_is_free("f4")

    def test_s3_f6_third_party_message_file_is_not_blind(self):
        _s2_write(os.path.join(self._git_d(), "GIT_COLA_MSG"), "a commit message draft\n")
        self._next_is_free("f6")

    def test_s3_real_bisect_and_notes_edit_do_not_refuse(self):
        for i in range(3):
            self._commit_file("b.txt", f"v{i}\n")
        run(["git", "bisect", "start", "--first-parent", "HEAD", "HEAD~3"], self.fx.repo, self.fx.env)
        try:
            self._next_is_free("f3 real bisect")
        finally:
            run(["git", "bisect", "reset", "-q"], self.fx.repo, self.fx.env, check=False)

    def _next_is_free(self, tag):
        p = self.run_tool("next")
        c = self.run_tool("check", self.RID)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), f"{tag}: FALSE REFUSAL: {p.stderr}")
        self.assertEqual(c.returncode, 0, f"{tag}: check {self.RID} must say FREE: {c.stdout}")

    def test_s3_unknown_capital_file_with_an_object_name_is_a_tip(self):
        sha = self._hidden()
        _s2_write(os.path.join(self._git_d(), "SOME_DRAFT_FILE"), f"draft for {sha} (the commit)\n")
        self._expect("an unknown file naming a commit")

    def test_s3_unknown_capital_file_naming_a_missing_object_is_not_blind(self):
        _s2_write(os.path.join(self._git_d(), "SOME_DRAFT_FILE"), f"draft for {'2' * 40}\n")
        self._next_is_free("unknown file, missing object")

    def test_s3_strict_root_ref_garbage_stays_blind(self):
        for name in ("MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "MERGE_AUTOSTASH"):
            with self.subTest(name=name):
                path = os.path.join(self._git_d(), name)
                _s2_write(path, "not an object name\n")
                try:
                    p = self.run_tool("next")
                    self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
                    self.assertIn(name, p.stderr)
                finally:
                    os.unlink(path)

    # ---- S3-3: a pruned ORIG_HEAD is BLIND with advice, not a raw git error ----------------------
    def test_s3_f5_orig_head_whose_commit_was_pruned_is_blind_with_advice(self):
        self._commit_file("b.txt", "no id here\n")
        c = self.g("rev-parse", "HEAD").strip()
        self.g("reset", "-q", "--hard", "HEAD~1")
        self.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
        self.g("gc", "-q", "--prune=now")
        if run(["git", "cat-file", "-e", c], self.fx.repo, self.fx.env, check=False).returncode == 0:
            self.skipTest("gc kept the commit: shape not reached")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        self.assertIn("ORIG_HEAD", p.stderr)
        self.assertNotIn("fatal: missing object", p.stderr, "a raw git error")
        self.assertIn("update-ref -d" if self.FMT == "reftable" else "remove the file", p.stderr)

    # ---- S3-4: a dangling reservation symref is BLIND everywhere ------------------------------------
    def test_s3_s1_dangling_reservation_symref_both_spellings(self):
        for name in (self.RES + self.RID, self.RES + "CON-3"):
            with self.subTest(name=name):
                self.g("symbolic-ref", name, "refs/heads/nowhere")
                try:
                    n = self.run_tool("next")
                    c = self.run_tool("check", self.RID)
                    r = self.run_tool("reserve", "--purpose", "p")
                    for what, p in (("next", n), ("check", c), ("reserve", r)):
                        self.assertEqual(p.returncode, 2, f"{what}: {p.stdout} {p.stderr}")
                        self.assertEqual(p.stdout, "", what)
                        self.assertIn("symbolic-ref -d", p.stderr, what)
                    self.assertEqual(self.g("for-each-ref", "--format=%(refname)", self.RES).split(), [],
                                     "no reservation was made")
                finally:
                    self.g("symbolic-ref", "-d", name)

    # ---- S3-12: the reftable lock advice ------------------------------------------------------
    def test_s3_reserve_lock_advice_names_the_lock_that_exists(self):
        d = self.g("rev-parse", "--git-common-dir").strip()
        d = d if os.path.isabs(d) else os.path.join(self.fx.repo, d)
        lock = os.path.join(d, "reftable", "tables.list.lock") if self.FMT == "reftable" \
            else os.path.join(d, self.RES + self.RID + ".lock")
        os.makedirs(os.path.dirname(lock), exist_ok=True)
        _s2_write(lock, "")
        try:
            p = self.run_tool("reserve", "--purpose", "p")
            self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
            self.assertIn(os.path.basename(lock), p.stderr)
            self.assertIn("is in the way", p.stderr)   # the lock advice, not git's own error text that also names the file
        finally:
            os.unlink(lock)


class V2S3MatrixReftable(_S3Matrix, unittest.TestCase):
    FMT = "reftable"


class V2S3MatrixFiles(_S3Matrix, unittest.TestCase):
    FMT = "files"


# ---- review s4 (answer, fixer round s5): the three classes of docs/findings/id_allocator_review_s4_fixes.md ------------
# Class A  "a place that can hold an object name was enumerated by instance": every file of a git directory is read for
#          EVERY object-name token (PLACES below, both hash lengths, every location).
# Class B  "reflog and parent-walk order, member coverage": reflog location x runner x entry kind (KINDS below).
# Class C  "hash-length parity": the same cells in a SHA-256 repository (`git init --object-format=sha256`).
# One fresh repository per cell (a cell must not be satisfied by the entry an earlier cell left in a reflog), so each cell
# is its own test method, generated below. Fixture of _S2Matrix: CON-001, CON-002 on main; branch `other`; next = CON-003.
class _S4Matrix(_S2Common):
    FMT = "files"
    OBJ = "sha1"
    RID = "CON-003"
    WANT = "CON-004"
    run_tool = V2R1Test.run_tool
    g = V2S1Reftable.g
    tearDown = V2S1Reftable.tearDown
    _git_d = _S2Matrix._git_d
    _expect = _S2Matrix._expect
    _blind = _S2Matrix._blind
    _hidden = _S2Matrix._hidden
    _member = _S2Matrix._member
    _commit_file = _S2Matrix._commit_file
    _conflict_branch = _S2Matrix._conflict_branch
    _gd = _S3Matrix._gd
    _commit_row = _S3Matrix._commit_row
    _detached_commit_with_row = _S3Matrix._detached_commit_with_row

    def setUp(self):
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        root = self._td.name
        self.fx = type("F", (), {})()
        self.fx.root = root
        self.fx.env = make_env(root)
        self.fx.repo = os.path.join(root, "repo")
        os.makedirs(os.path.join(self.fx.repo, "docs"))
        r = run(["git", "init", "-q", "--ref-format=" + self.FMT, "--object-format=" + self.OBJ],
                self.fx.repo, self.fx.env, check=False)
        if r.returncode != 0:
            self.skipTest("this git cannot make a " + self.FMT + "/" + self.OBJ + " repository: " + r.stderr)
        write_db(os.path.join(self.fx.repo, "docs", "workable_items.db"),
                 [("CON-001", "one", "t1"), ("CON-002", "two", "t2")])
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "base")
        self.g("branch", "other")

    # -- where things are ---------------------------------------------------------------------------
    def _common(self):
        return os.path.join(self.fx.repo, ".git")

    def _dirs(self):
        """name -> (worktree, git dir) of main and of one member."""
        sib = self._member("sib", "other")
        return {"main": (self.fx.repo, self._common()),
                "common": (self.fx.repo, self._common()),
                "member": (sib, os.path.join(self._common(), "worktrees", "sib"))}

    def _zero(self):
        return "0" * (64 if self.OBJ == "sha256" else 40)

    def _g_env(self, env, *a, cwd=None):
        return run(["git", *a], cwd or self.fx.repo, env).stdout

    # -- reflog-only entries made inside ONE worktree: only its own HEAD reflog (a detached HEAD) names them ------
    def _detach(self, w):
        br = self.g("rev-parse", "--abbrev-ref", "HEAD", cwd=w).strip()
        self.g("checkout", "-q", "--detach", cwd=w)
        return br

    def _mk_ordinary(self, w):
        br = self._detach(w)
        sha = self._commit_row(cwd=w)
        self.g("checkout", "-q", br, cwd=w)
        return sha

    def _mk_epoch0(self, w):
        """A reproducible-build setting: every date is the epoch. git's own reflog reader skips such a line."""
        env0 = dict(self.fx.env, GIT_COMMITTER_DATE="@0 +0000", GIT_AUTHOR_DATE="@0 +0000")
        br = self._detach(w)
        _s2_row(w, self.RID)
        self._g_env(env0, "add", "-A", cwd=w)
        self._g_env(env0, "commit", "-q", "-m", "row at the epoch", cwd=w)
        sha = self.g("rev-parse", "HEAD", cwd=w).strip()
        self._g_env(env0, "checkout", "-q", br, cwd=w)
        return sha

    def _mk_merge(self, w):
        """The id is only in the SECOND parent of a merge that only a reflog names."""
        br = self._detach(w)
        side = self._detached_commit_with_row(cwd=w)
        self.g("merge", "-q", "--no-ff", "-s", "ours", "-m", "m", side, cwd=w)
        self.g("reset", "-q", "--hard", "HEAD~1", cwd=w)
        run(["git", "update-ref", "-d", "ORIG_HEAD"], w, self.fx.env, check=False)
        self.g("checkout", "-q", br, cwd=w)
        return side

    KINDS = ("ordinary", "epoch0", "merge")

    def _check_unreferenced(self, sha, w):
        self.assertEqual(self.g("for-each-ref", "--contains", sha, cwd=w).strip(), "", "precondition: no ref names it")

    def _kind_cell(self, kind, wname, runner):
        dirs = self._dirs()
        w = dirs[wname][0]
        sha = getattr(self, "_mk_" + kind)(w)
        self._check_unreferenced(sha, dirs["main"][0])
        self._expect(f"s4 {kind} made in {wname}, run from {runner}", cwd=dirs[runner][0])
        return sha

    # -- a reflog FILE git does not read (an invalid ref name), in any git directory ------------------------------
    def _invalid_name_cell(self, name, where, runner):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        dirs = self._dirs()
        sha = self._hidden()
        gd = dirs[where][1]
        os.makedirs(os.path.join(gd, "logs", "refs", "heads"), exist_ok=True)
        _s2_write(os.path.join(gd, "logs", "refs", "heads", name),
                  f"{self._zero()} {sha} T <t@e> 1700000000 +0000\tbranch: x\n")
        self._expect(f"s4 reflog file {name} in {where}, run from {runner}", cwd=dirs[runner][0])

    # -- a file of ANY shape in a git directory that names the orphan commit, anywhere on a line ------------------
    def _place_cell(self, place, where, runner):
        dirs = self._dirs()
        sha = self._hidden()
        gd = dirs[where][1]
        head = self.g("rev-parse", "HEAD").strip()
        zero = self._zero()
        shapes = {
            "root_text": ("GIT_COLA_MSG", f"note {sha}\n"),
            "root_pairs_second_column": ("GIT_PAIRS", f"{head} {sha}\n"),
            "root_upper_case": ("GIT_UPPER", f"x {sha.upper()}\n"),
            "root_longer_hex_run": ("GIT_RUN", f"{sha}ab\n"),
            "root_longer_hex_run_front": ("GIT_RUN2", f"ab{sha}\n"),
            "root_binary_noise": ("GIT_BIN", b"\x00\xff" + f" {sha} ".encode() + b"\x01"),
            "strict_ref_third_column": ("FETCH_HEAD", f"{head}\t\t'main' of {sha}\n"),
            "reflog_message_token": (os.path.join("logs", "refs", "heads", "msgonly"),
                                     f"{zero} {head} T <t@e> 1 +0000\treset: moving to {sha}\n"),
            "info_file": (os.path.join("info", "extra-names"), f"{sha}\n"),
            "nested_file": (os.path.join("rr-cache", "ab", "notes"), f"see {sha}\n"),
            "lowercase_root_file": ("other.txt", f"x {sha} y\n"),
        }
        rel, text = shapes[place]
        if place == "reflog_message_token" and self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        path = os.path.join(gd, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as fh:
            fh.write(text if isinstance(text, bytes) else text.encode())
        self._expect(f"s4 {place} in {where}, run from {runner}", cwd=dirs[runner][0])

    PLACES = ("root_text", "root_pairs_second_column", "root_upper_case", "root_longer_hex_run", "root_longer_hex_run_front", "root_binary_noise",
              "strict_ref_third_column", "reflog_message_token", "info_file", "nested_file", "lowercase_root_file")
    # (git directory the file is put into, worktree the tool is run from)
    LOCATIONS = (("common", "main"), ("common", "member"), ("member", "main"))

    # -- controls and the odd files ---------------------------------------------------------------------------
    def test_s4_m00_format_precondition_and_control(self):
        self.assertEqual(self.g("rev-parse", "--show-ref-format").strip(), self.FMT)
        self.assertEqual(self.g("rev-parse", "--show-object-format").strip(), self.OBJ)
        sha = self._hidden()
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), "control: an unreferenced commit named nowhere is not seen: " + p.stderr)
        self.assertEqual(len(sha), 64 if self.OBJ == "sha256" else 40)

    def test_s4_names_that_are_no_object_hold_nothing_and_are_not_blind(self):
        """Negative control of the token rule: a file full of object-shaped names that name no object of this repository
        (and MERGE_RR-like conflict ids) burns nothing and refuses nothing."""
        n = 64 if self.OBJ == "sha256" else 40
        for rel, text in (("GIT_NOTHING", f"{'a' * n} {'b' * n}\t{'c' * (n + 3)}\n"), ("MERGE_RR", f"{'d' * n}\tdocs/x\0"),
                          (os.path.join("info", "nothing"), "e" * n + "\n")):
            path = os.path.join(self._common(), rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            _s2_write(path, text)
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), p.stderr)

    def test_s4_fifo_in_the_git_dir_is_blind_and_does_not_hang(self):
        dirs = self._dirs()
        for where, rel in (("common", os.path.join("info", "pipe")), ("common", os.path.join("logs", "refs", "heads", "pipe")),
                           ("common", "GIT_PIPE"), ("member", os.path.join("info", "pipe"))):
            if rel.startswith("logs") and self.FMT != "files":
                continue  # no reflog file reader in the reftable format
            gd = dirs[where][1]
            path = os.path.join(gd, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            os.mkfifo(path)
            try:
                with self.subTest(where=where, rel=rel):
                    t0 = time.time()
                    p = self.run_tool("next")
                    self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
                    self.assertLess(time.time() - t0, 60, "a FIFO must be refused, not waited for")
            finally:
                os.unlink(path)

    def test_s4_unreadable_file_in_the_git_dir_is_blind(self):
        path = os.path.join(self._common(), "info", "secret")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        _s2_write(path, "x\n")
        os.chmod(path, 0)
        try:
            if os.access(path, os.R_OK):
                self.skipTest("this user can read a mode-000 file")
            p = self.run_tool("next")
            self.assertEqual((p.returncode, p.stdout), (2, ""), p.stderr)
        finally:
            os.chmod(path, 0o600)

    def test_s4_socket_holds_nothing_and_a_symlink_holds_its_text(self):
        import socket
        sock = os.path.join(self._common(), "daemon.sock")
        s = socket.socket(socket.AF_UNIX)
        try:
            s.bind(sock)
            p = self.run_tool("next")
            self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), "a socket (fsmonitor) is no refusal: " + p.stderr)
        finally:
            s.close()
            if os.path.lexists(sock):
                os.unlink(sock)
        sha = self._hidden()
        os.makedirs(os.path.join(self._common(), "info"), exist_ok=True)
        os.symlink("/nonexistent/" + sha, os.path.join(self._common(), "info", "ln"))
        self._expect("s4 symlink text")

    def test_s4_token_straddling_a_chunk_boundary_is_found(self):
        """A name that begins in one 1 MiB piece and ends in the next (the tail of each piece is carried)."""
        sha = self._hidden()
        n = len(sha)
        for k in (1, n // 2, n - 1):
            path = os.path.join(self._common(), "info", "big")
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as fh:
                fh.write(b"x" * ((1 << 20) - k) + sha.encode() + b"\n")
            with self.subTest(split=k):
                self._expect(f"s4 name split {k} bytes before a chunk end")
            os.unlink(path)

    # -- S4-2: the tool's own reservation must not count as a use ----------------------------------------------
    def test_s4_reserve_with_log_all_ref_updates_always(self):
        self.g("config", "core.logAllRefUpdates", "always")
        got = []
        for i in range(3):
            p = self.run_tool("reserve", "--purpose", f"p{i}")
            got.append((p.returncode, p.stdout.strip()))
            self.assertEqual(p.returncode, 0, f"reserve {i} refused: {p.stderr}")
        self.assertEqual(got, [(0, "CON-003"), (0, "CON-004"), (0, "CON-005")])
        c = self.run_tool("check", "CON-003")
        self.assertEqual(c.returncode, 1, "the reserved id stays used")
        self.assertEqual(self.run_tool("next").stdout.strip(), "CON-006")

    def test_s4_own_reservation_exclusion_is_narrow(self):
        """Only the own note blob in the own ref's log is dropped: a REAL commit named in that very reflog file still holds
        its ids (files format)."""
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        self.g("config", "core.logAllRefUpdates", "always")
        sha4 = self._hidden("CON-004")
        p = self.run_tool("reserve", "--purpose", "x")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "CON-003"), p.stderr)
        log = os.path.join(self._common(), "logs", "refs", "workable-items", "reserved", "CON-003")
        self.assertTrue(os.path.isfile(log), "precondition: git wrote the reflog of the reservation")
        with open(log, "a") as fh:
            fh.write(f"{self._zero()} {sha4} T <t@e> 1700000000 +0000\treset: x\n")
        self._expect("s4 real commit in the reservation's reflog", want="CON-005", held="CON-004")

    def test_s4_own_exclusion_unit_one_object_in_one_file_only(self):
        """_reflog_file_names(gitdir, own): ONLY `own` object in ONLY the file named by `own` is dropped (S4-2). Called
        directly on hand-made reflog files (git's own reader cannot see an epoch-0 or invalid-name entry, so only this reader
        decides). Not a git run: the unit boundary of the exclusion."""
        import importlib.util
        spec = importlib.util.spec_from_file_location("id_allocator_unit_s4", TOOL)
        mod = importlib.util.module_from_spec(spec)
        sys.modules["id_allocator_unit_s4"] = mod
        spec.loader.exec_module(mod)
        n = 64 if self.OBJ == "sha256" else 40
        b1, b2, b3, b4 = ("1" * n, "2" * n, "3" * n, "4" * n)
        zero = "0" * n
        with tempfile.TemporaryDirectory(prefix="idalloc-test-") as td:
            gd = os.path.join(td, "gd")
            os.makedirs(os.path.join(gd, "logs", "refs", "a"))
            os.makedirs(os.path.join(gd, "logs", "refs", "z"))
            _s2_write(os.path.join(gd, "logs", "refs", "a", "own"), f"{zero} {b1} T <t@e> 0 +0000\tx\n{zero} {b4} T <t@e> 0 +0000\ty\n")
            _s2_write(os.path.join(gd, "logs", "refs", "z", "other"), f"{zero} {b1} T <t@e> 0 +0000\tx\n{zero} {b3} T <t@e> 0 +0000\ty\n")
            got = mod._reflog_file_names(gd, ("refs/a/own", b1))
            self.assertEqual(got, {b1, b3, b4}, "b1 stays held through the OTHER file; b4 stays held in the own file")
            self.assertEqual(mod._reflog_file_names(gd), {b1, b3, b4}, "without `own` nothing is excluded")
            _s2_write(os.path.join(gd, "logs", "refs", "z", "other"), f"{zero} {b3} T <t@e> 0 +0000\ty\n")
            self.assertEqual(mod._reflog_file_names(gd, ("refs/a/own", b1)), {b3, b4}, "b1 only in the own file: dropped")

    # -- S4-3: rerere's MERGE_RR in the middle of a conflicted merge ---------------------------------------------
    def test_s4_rerere_merge_rr_during_a_conflict_is_not_blind(self):
        self.g("config", "rerere.enabled", "true")
        self._conflict_branch()
        r = run(["git", "merge", "-q", "c"], self.fx.repo, self.fx.env, check=False)
        self.assertNotEqual(r.returncode, 0, "precondition: the merge conflicts")
        self.assertTrue(os.path.exists(os.path.join(self._common(), "MERGE_RR")), "precondition: rerere wrote MERGE_RR")
        p = self.run_tool("next")
        self.assertEqual((p.returncode, p.stdout.strip()), (0, self.RID), p.stderr)

    # -- S4-4: what reflog_pruned counts ----------------------------------------------------------------------------
    def test_s4_reflog_pruned_counts_the_files_reader_only(self):
        c = self._commit_row(rid="CON-050")
        self.g("reset", "-q", "--hard", "HEAD~1")
        run(["git", "update-ref", "-d", "ORIG_HEAD"], self.fx.repo, self.fx.env, check=False)
        loose = os.path.join(self._common(), "objects", c[:2], c[2:])
        self.assertTrue(os.path.isfile(loose), "precondition: a loose commit")
        os.unlink(loose)
        p = self.run_tool("next", "--json")
        self.assertEqual(p.returncode, 0, p.stderr)
        got = json.loads(p.stdout)["sources"]["reflog_pruned"]
        if self.FMT == "files":
            self.assertGreaterEqual(got, 1, "the files reader names the entry and counts it")
        else:
            self.assertEqual(got, 0, "git's own walk drops the entry; there is no file reader in this format")

    def test_s4_reflog_message_token_to_a_missing_object_is_ignored(self):
        if self.FMT != "files":
            self.skipTest("reflog files exist in the files format only")
        n = 64 if self.OBJ == "sha256" else 40
        _s2_write(os.path.join(self._common(), "logs", "refs", "heads", "m"),
                  f"{self._zero()} {self.g('rev-parse', 'HEAD').strip()} T <t@e> 1 +0000\tx {'7' * n}\n")
        p = self.run_tool("next", "--json")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(json.loads(p.stdout)["next"], self.RID)


def _s4_add_cells(cls):
    for kind in cls.KINDS:
        for wname in ("main", "member"):
            for runner in ("main", "member"):
                def t(self, kind=kind, wname=wname, runner=runner):
                    self._kind_cell(kind, wname, runner)
                setattr(cls, f"test_s4_kind_{kind}_made_in_{wname}_run_from_{runner}", t)
    for name in ("a..b", "x.lock"):
        for where, runner in cls.LOCATIONS:
            def t(self, name=name, where=where, runner=runner):
                self._invalid_name_cell(name, where, runner)
            setattr(cls, f"test_s4_reflog_file_{name.replace('.', '_')}_in_{where}_run_from_{runner}", t)
    for place in cls.PLACES:
        for where, runner in cls.LOCATIONS:
            def t(self, place=place, where=where, runner=runner):
                self._place_cell(place, where, runner)
            setattr(cls, f"test_s4_place_{place}_in_{where}_run_from_{runner}", t)


class V2S4MatrixFiles(_S4Matrix, unittest.TestCase):
    FMT = "files"


class V2S4MatrixReftable(_S4Matrix, unittest.TestCase):
    FMT = "reftable"


class V2S4Sha256Files(_S4Matrix, unittest.TestCase):
    FMT = "files"
    OBJ = "sha256"


class V2S4Sha256Reftable(_S4Matrix, unittest.TestCase):
    FMT = "reftable"
    OBJ = "sha256"


for _c in (V2S4MatrixFiles, V2S4MatrixReftable, V2S4Sha256Files, V2S4Sha256Reftable):
    _s4_add_cells(_c)


READ_SITES: dict = {
    "_absent_proof": ("tested", ["test_s1_stat_present_by_property", "test_s1_unexaminable_parent_is_blind"]),
    "_dotgit_target": ("tested", ["test_s1_gitfile_names_another_registration",
                                  "test_s1_classify_never_answers_not_except_bare"]),
    "_registration_is": ("tested", ["test_s1_gitfile_names_another_registration",
                                    "test_s1_classify_advice_names_the_repair"]),
    "_root_file_once": ("tested", ["test_m09_root_ref_unknown_name_by_content", "test_m09b_root_ref_unknown_name_garbage_is_blind",
                              "test_s3_f1_edit_description_file_is_not_blind", "test_s3_strict_root_ref_garbage_stays_blind"]),
    "_have_objects": ("tested", ["test_s3_unknown_capital_file_naming_a_missing_object_is_not_blind",
                                 "test_s1_pseudo_ref_naming_a_missing_object_is_blind"]),
    "_root_ref_listing": ("tested", ["test_m21_git_lists_a_root_ref_with_no_file_is_blind_in_the_files_format",
                                     "test_s3_f5_orig_head_whose_commit_was_pruned_is_blind_with_advice"]),
    "_open_regular": ("tested", ["test_s4_fifo_in_the_git_dir_is_blind_and_does_not_hang",
                                 "test_s3_reflog_file_that_is_not_regular_is_blind"]),
    "_git_dir_walk": ("tested", ["test_s4_place_info_file_in_common_run_from_main", "test_s4_unreadable_file_in_the_git_dir_is_blind",
                                  "test_s4_socket_holds_nothing_and_a_symlink_holds_its_text"]),
    "_reflog_walk": ("tested", ["test_s3_damaged_reflog_line_is_blind",
                                      "test_s3_reflog_file_with_an_invalid_ref_name_still_holds_its_ids"]),
    "reflog_tips": ("tested", ["test_s3_r1_reset_twice_leaves_the_minted_row_only_in_the_reflog",
                               "test_s3_reflog_of_another_worktree_head_holds_its_ids"]),
    "refuse_dangling_reservation": ("tested", ["test_s3_s1_dangling_reservation_symref_both_spellings"]),
    "git_state_tips": ("tested", ["test_s1_pseudo_refs_each_name_a_tip", "test_s1_rebase_in_progress_is_blind",
                                  "test_s1_sequencer_and_rebase_apply_dirs_are_blind"]),
    "_root_ref_files": ("tested", ["test_m09_root_ref_unknown_name_by_content", "test_m09b_root_ref_unknown_name_garbage_is_blind"]),
    "_git_reflog_names": ("tested", ["test_s3_r1_reset_twice_leaves_the_minted_row_only_in_the_reflog",
                                     "test_s3_reflog_of_another_worktree_head_holds_its_ids"]),
    "_ref_format_supported": ("tested", ["test_m22_a_git_without_root_ref_listing_is_blind_in_reftable_and_files_only_in_files"]),
    # slice 4a (design note v3 section 8): the table-driven scan runs in SHADOW only; nothing in production calls these. Their tests are
    # test_id_allocator_shadow.py (the differential against git_state_tips on fixtures and on the census battery) and its mutation runner.
    "git_state_tips_table": ("out", "slice 4a shadow scan: not called in production; test_id_allocator_shadow.py and its mutants cover it"),
    "_notes_partial": ("out", "slice 4a shadow scan: git's second notes-merge condition; test_id_allocator_shadow.py and its mutants cover it"),
    "plan_of": ("out", "slice 4a shadow scan (nested in git_state_tips_table): one settled table walk; same coverage"),
    "_digest_regular": ("out", "sha256 of one regular file for the pass listing (R10); opened with its own O_NOFOLLOW|O_NONBLOCK opener, checked on the descriptor; never feeds an id or a tip; covered with _pass_listing by the production-scan tests of test_id_allocator_shadow.py"),
    "_pass_listing": ("out", "pass-level check of git_state_tips (R8-3, content rows in R10): a listing before and after one pass. NOTE (R9 review M-2): its tests are NOT in this file; they are the production-scan tests of test_id_allocator_shadow.py (a move, liveness, pause), proven by the runner mutants production-*, pass-listing-* and shadow-* of id_allocator_shadow_mutation.py, so a run of this file alone does not exercise it"),
    "_table_walk": ("out", "slice 4a shadow scan: not called in production; test_id_allocator_shadow.py and its mutants cover it"),
    "_read_text_files": ("out", "slice 4a shadow scan: not called in production; test_id_allocator_shadow.py and its mutants cover it"),
    "is_git_dir": ("out", "slice 4a shadow scan (nested in _table_walk): git's own git-directory test for modules/<name>; same coverage"),
    "root_refs_supported": ("tested", ["test_m22_a_git_without_root_ref_listing_is_blind_in_reftable_and_files_only_in_files"]),
    "_non_first_parents": ("tested", ["test_m03c_merge_autostash_row_only_in_the_index_commit"]),
    "tracked_but_missing": ("tested", ["test_m14_database_tracked_but_missing_is_blind", "test_m14d_staged_deletion_and_skip_worktree_are_not_blind"]),
    "index_blobs": ("tested", ["test_s1_staged_only_row_in_a_member", "test_s1_conflicted_index_alone_stage_three"]),
    "git": ("tested", ["test_vis_for_each_ref_empty", "test_vis_rev_list_empty"]),
    "check_platform": ("tested", ["test_vis_platform_floors"]),
    "_listed": ("tested", ["test_vis_dangling_wal_link", "test_vis_working_copy_reported_absent"]),
    "_read_part": ("tested", ["test_vis_database_part_reader_short"]),
    "_read_bytes": ("tested", ["test_vis_database_part_reader_nothing", "test_vis_database_part_reader_short",
                                "test_vis_database_wal_reader_short"]),
    "snapshot": ("out", "open() for writing only: the parts read are written into the private snapshot"),
    "_make_inert": ("out", "writes settings; each is read back at its use (_is_inert, _views_off), else fail closed"),
    "_table_list": ("tested", ["test_vis_catalogue_table_list_empty", "test_vis_catalogue_table_list_partial",
                               "test_vis_f1_sqlite_without_table_list"]),
    "_schema_rows": ("tested", ["test_vis_catalogue_schema_rows_empty", "test_vis_shadow_table_not_in_schema"]),
    "_is_inert": ("out", "no answer raises and returns False: the stored-NULL proof is then not run (CANNOT READ)"),
    "_shadow_triggers": ("tested", ["test_vis_shadow_table_not_in_schema"]),
    "_stored_nulls": ("tested", ["test_vis_shadow_table_not_in_schema"]),
    "_check_rows": ("tested", ["test_vis_table_integrity_no_answer", "test_vis_whole_file_integrity_no_answer"]),
    "_table_rows": ("tested", ["test_vis_table_rows_empty"]),
    "_virtual_scan": ("tested", ["test_vis_virtual_rows_empty"]),
    "_items_rows": ("tested", ["test_vis_items_rows_empty"]),
    "_count_rows": ("tested", ["test_vis_count_reader_nothing"]),
    "_item_columns": ("tested", ["test_vis_item_columns_partial"]),
    "_has_created_at": ("tested", ["test_vis_item_columns_partial"]),
    "_table_columns": ("tested", ["test_vis_virtual_columns_partial"]),
    "_visible_width": ("tested", ["test_vis_virtual_columns_partial"]),
    "virtual_table_rows": ("out", "its only direct statement is the integrity-check INSERT: an error is CANNOT READ"),
    "read_db": ("out", "os.path.realpath(strict=True) raises for a path it cannot resolve: BLIND"),
    "_stat_present": ("tested", ["test_vis_working_copy_reported_absent"]),
    "for_each_ref": ("tested", ["test_vis_for_each_ref_empty", "test_vis_for_each_ref_partial",
                                "test_vis_both_ref_readers_nothing"]),
    "_ref_value": ("tested", ["test_vis_broken_loose_ref"]),
    "_ref_files": ("tested", ["test_vis_ref_store_reader_nothing"]),
    "_other_worktree_dirs": ("tested", ["test_vis_other_worktree_private_ref_is_read"]),
    "_show_ref": ("tested", ["test_vis_reftable_show_ref_sees_nothing"]),
    "ref_held": ("tested", ["test_vis_reftable_show_ref_sees_nothing"]),
    "read_refs": ("tested", ["test_vis_ref_format_unknown_or_echoed", "test_vis_for_each_ref_empty"]),
    "scan_repo": ("tested", ["test_vis_rev_list_partial", "test_vis_shallow_clone", "test_vis_tree_of_commit_tips_empty",
                             "test_vis_ls_tree_recursive_empty", "test_vis_no_database_copy_at_all"]),
    "tree_blobs": ("tested", ["test_vis_ls_tree_recursive_partial", "test_vis_cat_file_batch_yields_nothing"]),
    "db_blobs_at": ("tested", ["test_vis_ls_tree_database_path_empty", "test_vis_batch_check_empty",
                               "test_vis_database_directory_is_a_symbolic_link_at_a_tip"]),
    "entries": ("tested", ["test_vis_ls_tree_database_path_empty"]),
    "peel": ("tested", ["test_vis_batch_check_empty"]),
    "rev_parse_path": ("tested", ["test_vis_rev_parse_echoes_an_unknown_option"]),
    "worktree_records": ("tested", ["test_vis_worktree_list_without_this_worktree",
                                    "test_vis_worktree_list_omits_a_linked_worktree"]),
    "classify": ("out", "'not a member' needs positive proof; every read that fails or sees nothing is 'cannot tell'"),
    "_registration_dirs": ("tested", ["test_vis_registrations_reader_nothing"]),
    "_registered_paths": ("tested", ["test_vis_registrations_reader_nothing"]),
    "unlisted_registrations": ("tested", ["test_vis_worktree_list_omits_a_linked_worktree"]),
    "member_worktrees": ("tested", ["test_vis_worktree_list_without_this_worktree"]),
    "read_objects": ("tested", ["test_vis_cat_file_batch_yields_nothing", "test_vis_cat_file_batch_wrong_bytes"]),
    "cat_file_batch": ("tested", ["test_vis_cat_file_batch_yields_nothing"]),
    "tag_messages": ("tested", ["test_vis_cat_file_batch_yields_nothing"]),
    "stash_commits": ("tested", ["test_vis_stash_log_empty", "test_vis_stash_parents_empty", "test_m23_stash_second_reader_must_agree"]),
    "scan_blobs": ("tested", ["test_vis_cat_file_batch_yields_nothing"]),
    "reserve": ("tested", ["test_vis_reservation_read_back", "test_vis_f2_reserve_never_writes_through_a_symbolic_ref"]),
    "create_ref": ("tested", ["test_vis_reservation_read_back", "test_f5_stale_ref_lock_is_blind_and_named"]),
    "scanner_key": ("tested", ["test_f1_changed_scanner_reads_every_blob_again"]),
    "load": ("tested", ["test_f1_damaged_stale_or_unreadable_cache_is_read_again"]),
    "flush": ("out", "its one read asks whether its own temporary file is still there, to remove it"),
    "_mem_available_share": ("out", "an unreadable file or a missing MemAvailable line is already BLIND (r6 tests)"),
    "_tar_members": ("tested", ["test_vis_tar_reader_nothing"]),
    "_zip_members": ("tested", ["test_vis_zip_reader_nothing"]),
}


if __name__ == "__main__":
    unittest.main(verbosity=2)
