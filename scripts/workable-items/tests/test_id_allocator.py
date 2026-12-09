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

import concurrent.futures
import importlib.util
import os
import sqlite3
import subprocess
import sys
import tempfile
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


def run(cmd, cwd, env, check=True, input=None):
    p = subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       text=True, input=input)
    if check and p.returncode != 0:
        raise AssertionError(f"{cmd} -> {p.returncode}\n{p.stdout}\n{p.stderr}")
    return p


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
        g = lambda *a, **k: run(["git", *a], self.repo, self.env, **k)
        g("init", "-q")
        self.db = os.path.join(self.repo, "docs", "workable_items.db")
        base = [("CON-001", "one", "t1"), ("CON-002", "two", "t2"), ("CON-003", "three", "t3")]
        write_db(self.db, base)
        g("add", "-A"); g("commit", "-q", "-m", "base: CON-002 fixed")
        g("checkout", "-q", "-b", "vehicle/a")
        write_db(self.db, base + [("CON-004", "vehicle thing", "tv")])
        g("add", "-A"); g("commit", "-q", "-m", "vehicle mints CON-004")
        g("checkout", "-q", "main")
        write_db(self.db, base + [("CON-004", "main thing", "tm"), ("CON-005", "five", "t5")])
        os.makedirs(os.path.join(self.repo, "tests"))
        with open(os.path.join(self.repo, "tests", "fixture.txt"), "w") as fh:
            fh.write("overflow CON-99999999999999999999 and example CON-007 and XCON-500 CON-5000x\n")
        g("add", "-A"); g("commit", "-q", "-m", "main mints CON-004 and CON-005")
        g("checkout", "-q", "-b", "other")
        with open(os.path.join(self.repo, "note.txt"), "w") as fh:
            fh.write("note\n")
        g("add", "-A"); g("commit", "-q", "-m", "talks about CON-006")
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
        p = self.fx.tool("next", "--no-tree-scan")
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
        g = lambda *a: run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "noted")
        con = sqlite3.connect(self.fx.db)
        con.execute("UPDATE items SET title=title||' (implemented, PROVISIONAL-DONE)', created_at='z' "
                    "WHERE atm_id='CON-002'")
        con.commit(); con.close()
        g("add", "-A"); g("commit", "-q", "-m", "note")
        g("checkout", "-q", "main")
        p = self.fx.tool("audit")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_audit_clean_repo_passes(self):
        run(["git", "branch", "-D", "vehicle/a"], self.fx.repo, self.fx.env)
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
            os.environ.clear(); os.environ.update(env_saved)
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
        g = lambda *a: run(["git", *a], self.fx.repo, self.fx.env)
        g("checkout", "-q", "-b", "broken")
        with open(self.fx.db, "wb") as fh:
            fh.write(b"not a database at all" * 100)
        g("add", "-A"); g("commit", "-q", "-m", "broken db")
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

    def test_extra_db_file_counts(self):
        extra = os.path.join(self.fx.root, "uncommitted.db")
        write_db(extra, [("CON-040", "uncommitted vehicle item", "tx")])
        p = self.fx.tool("next", "--db", extra)
        self.assertEqual(p.stdout.strip(), "CON-041")
        self.assertEqual(self.fx.tool("next", "--db", extra + ".missing").returncode, 2)


if __name__ == "__main__":
    unittest.main(verbosity=2)
