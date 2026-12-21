#!/usr/bin/env python3
"""Slice 3 of the id allocator structural replacement (design note v3, section 5 S5-2 and section 7.5): the git directory
is read until two walks agree (`_stable_walk`), a file that vanishes between the listing and the read is not an error, and
the same wrapper is used by the root-file and reflog readers. The tool under test may be overridden with ID_ALLOCATOR.
Run: python3 scripts/workable-items/tests/test_id_allocator_stable_walk.py   (use a scratch HOME and TMPDIR)
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905
    _ge_os.environ.pop(_ge_v, None)
import errno
import importlib.util
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_id_allocator as T  # noqa: E402  (the fixture repository and the runner helpers)

TOOL = T.TOOL


def load():
    spec = importlib.util.spec_from_file_location("idalloc_stable_walk", TOOL)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


CHURN_RUNS, CHURN_BLIND_MAX = 20, 3


class _Fail(Exception):
    pass


class StableWalkUnit(unittest.TestCase):
    """_stable_walk itself, with a fake walk (no repository)."""

    def setUp(self):
        self.m = load()
        self.sleeps = []
        self.m._stable_sleep = self.sleeps.append

    def _walks(self, plan):
        """plan: one (names, rows, vanished) per walk; the last repeats."""
        calls = []

        def fn(rec):
            names, rows, gone = plan[min(len(calls), len(plan) - 1)]
            calls.append(1)
            for r in rows:
                rec.rows.append(r)
            for g in gone:
                rec.gone.append(g)
            return set(names)
        return fn, calls

    def test_two_equal_listings_settle_after_one_wait(self):
        fn, calls = self._walks([({"a"}, [("x", 1, 1, 1, 1, 1, 1)], [])])
        got = self.m._stable_walk(fn, "/g")
        self.assertEqual((got, len(calls), self.sleeps), ({"a"}, 2, [self.m.LOCK_DELAYS[0]]))

    def test_changed_listing_walks_again_and_unions_the_names(self):
        a, b = [("x", 1, 1, 1, 1, 1, 1)], [("x", 1, 2, 1, 1, 1, 1)]
        fn, calls = self._walks([({"a"}, a, []), ({"b"}, b, []), ({"c"}, b, [])])
        got = self.m._stable_walk(fn, "/g")
        self.assertEqual((got, len(calls)), ({"a", "b", "c"}, 3))
        self.assertEqual(self.sleeps, list(self.m.LOCK_DELAYS[:2]), "a growing back-off, never back-to-back")

    def test_vanished_walk_is_unsettled_then_settles(self):
        rows = [("x", 1, 1, 1, 1, 1, 1)]
        fn, calls = self._walks([({"a"}, rows, ["y"]), ({"a"}, rows, []), ({"a"}, rows, [])])
        self.assertEqual(self.m._stable_walk(fn, "/g"), {"a"})
        self.assertEqual(len(calls), 3, "a vanished entry makes the walk unsettled even when two listings are equal")

    def test_a_walk_that_lost_an_entry_never_settles_on_an_equal_listing(self):
        rows = [("x", 1, 1, 1, 1, 1, 1)]
        fn, calls = self._walks([({"a"}, rows, []), ({"a"}, rows, ["y"]), ({"a"}, rows, []), ({"a"}, rows, [])])
        self.assertEqual(self.m._stable_walk(fn, "/g"), {"a"})
        self.assertEqual(len(calls), 4, "walk 2 equals walk 1 but lost an entry: it cannot settle; walks 3 and 4 do")

    def test_the_names_of_a_walk_that_lost_an_entry_are_kept(self):
        """Review F9: the result is the union of ALL walks, also of the one that lost an entry (a name seen only there is a tip)."""
        rows = [("x", 1, 1, 1, 1, 1, 1)]
        fn, calls = self._walks([({"only-in-the-torn-walk"}, rows, ["y"]), ({"a"}, rows, []), ({"a"}, rows, [])])
        self.assertEqual(self.m._stable_walk(fn, "/g"), {"only-in-the-torn-walk", "a"})

    def test_vanishing_in_every_walk_is_blind_after_the_limit(self):
        fn, calls = self._walks([({"a"}, [], ["y"])])
        with self.assertRaises(self.m.Blind) as cm:
            self.m._stable_walk(fn, "/g")
        self.assertEqual(len(calls), self.m.STABLE_LIMIT)
        self.assertIn("keeps changing", str(cm.exception))
        self.assertIn("retry", str(cm.exception))

    def test_a_listing_that_never_repeats_is_blind(self):
        n = []

        def fn(rec):
            n.append(1)
            rec.rows.append(("x", 1, len(n), 1, 1, 1, 1))
            return set()
        with self.assertRaises(self.m.Blind):
            self.m._stable_walk(fn, "/g")
        self.assertEqual(len(n), self.m.STABLE_LIMIT)

    def test_other_errors_are_not_retried(self):
        n = []

        def fn(rec):
            n.append(1)
            raise self.m.Blind("denied")
        with self.assertRaises(self.m.Blind):
            self.m._stable_walk(fn, "/g")
        self.assertEqual(len(n), 1)


class Listing(unittest.TestCase):
    """What the listing holds: only the entries the walk reads."""

    def setUp(self):
        self.m = load()
        self.m._stable_sleep = lambda s: None
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        self.g = os.path.join(self._td.name, "gd")
        for d in ("objects/ab", "modules/x", "hooks", "info", self.m.CACHE_DIR, "refs"):
            os.makedirs(os.path.join(self.g, d))
        for f, t in (("objects/ab/obj", "o"), ("modules/x/f", "m"), ("hooks/pre-commit.sample", "s"), ("hooks/pre-commit", "h"),
                     ("info/exclude", "e"), (self.m.CACHE_DIR + "/c", "c"), ("description", "d"), ("a.pack", "p")):
            with open(os.path.join(self.g, f), "w") as fh:
                fh.write(t)

    def tearDown(self):
        self._td.cleanup()

    def _listing(self, fn):
        seen = []
        real = self.m._stable_walk

        def spy(f, base, *a, **kw):
            def g(rec):
                try:
                    return f(rec)
                finally:
                    seen.append([r[0] for r in rec.listing()])
            return real(g, base, *a, **kw)
        self.m._stable_walk = spy
        try:
            fn()
        finally:
            self.m._stable_walk = real
        return seen[-1]

    def test_pruned_subtrees_and_the_cache_are_never_listed_but_hook_samples_are(self):
        top = self._td.name
        got = self._listing(lambda: self.m._git_dir_names(top, self.g))
        self.assertIn("info/exclude", got)
        self.assertIn("hooks/pre-commit", got)
        self.assertIn("description", got)
        self.assertIn("hooks/pre-commit.sample", got)   # P14a is a read place (R3-2): a sample that changes between two walks is a re-walk
        for bad in ("objects", "objects/ab", "objects/ab/obj", "modules", "modules/x", "modules/x/f",
                    self.m.CACHE_DIR, self.m.CACHE_DIR + "/c", "a.pack", "refs"):
            self.assertNotIn(bad, got)

    def test_listing_rows_carry_the_seven_fields(self):
        rows = []
        real = self.m._stable_walk

        def spy(f, base, *a, **kw):
            def g(rec):
                r = f(rec)
                rows.extend(rec.listing())
                return r
            return real(g, base, *a, **kw)
        self.m._stable_walk = spy
        self.m._git_dir_names(self._td.name, self.g)
        self.assertTrue(rows and all(len(r) == 7 for r in rows))
        row = [r for r in rows if r[0] == "description"][0]
        self.assertEqual(row[2], 1)   # size

    def test_a_rewrite_that_keeps_size_and_mtime_still_changes_the_listing(self):
        f = os.path.join(self.g, "description")
        rows = lambda: dict((r[0], r) for r in self._rows())   # noqa: E731
        before = rows()["description"]
        st = os.stat(f)
        with open(f, "w") as fh:      # in place: same size, same mtime restored, ctime moves
            fh.write("D")
        os.utime(f, ns=(st.st_atime_ns, st.st_mtime_ns))
        in_place = rows()["description"]
        self.assertNotEqual(before, in_place)
        self.assertEqual(before[2:4], in_place[2:4])
        self.assertNotEqual(before[5], in_place[5], "ctime")
        tmp = f + ".new"
        with open(tmp, "w") as fh:    # rename over: a new inode
            fh.write("D")
        os.utime(tmp, ns=(st.st_atime_ns, st.st_mtime_ns))
        os.rename(tmp, f)
        self.assertNotEqual(in_place[4], rows()["description"][4], "inode")

    def _rows(self):
        out = []
        real = self.m._stable_walk

        def spy(f, base, *a, **kw):
            def g(rec):
                r = f(rec)
                out[:] = rec.listing()
                return r
            return real(g, base, *a, **kw)
        self.m._stable_walk = spy
        try:
            self.m._git_dir_names(self._td.name, self.g)
        finally:
            self.m._stable_walk = real
        return out

    def test_the_listing_itself_refuses_the_cache_directory(self):
        rec = self.m._Rec(self.g)
        for rel in (self.m.CACHE_DIR, self.m.CACHE_DIR + "/c"):
            rec.add(os.path.join(self.g, rel), os.lstat(os.path.join(self.g, rel)))
        self.assertEqual(rec.listing(), ())

    def test_a_root_file_is_listed_and_its_ref_flag_is_returned(self):
        with open(os.path.join(self.g, "MERGE_MSG"), "w") as fh:
            fh.write("ref: refs/heads/main\n")
        rec = self.m._Rec(self.g)
        self.assertEqual(self.m._root_file_once(self._td.name, self.g, "MERGE_MSG", rec), (set(), True))
        self.assertEqual([r[0] for r in rec.listing()], ["MERGE_MSG"])
        self.assertEqual(self.m._root_file(self._td.name, self.g, "MERGE_MSG"), (set(), True), "the wrapper keeps the flag")

    def test_own_reflog_is_not_listed(self):
        os.makedirs(os.path.join(self.g, "logs/refs/heads"))
        for n in ("mine", "other"):
            with open(os.path.join(self.g, "logs/refs/heads", n), "w") as fh:
                fh.write("")
        got = self._listing(lambda: self.m._reflog_file_names(self.g, ("refs/heads/mine", "0" * 40)))
        self.assertIn("logs/refs/heads/other", got)
        self.assertNotIn("logs/refs/heads/mine", got)


class VanishInjected(unittest.TestCase):
    """ENOENT on an entry the listing named: a re-walk, never an error; EACCES stays BLIND at once."""

    def setUp(self):
        self.m = load()
        self.sleeps = []
        self.m._stable_sleep = self.sleeps.append
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        self.top = self._td.name
        self.g = os.path.join(self.top, "gd")
        os.makedirs(os.path.join(self.g, "info"))
        self.f = os.path.join(self.g, "info", "x")
        with open(self.f, "w") as fh:
            fh.write("text\n")
        self.real_open = self.m._open_regular

    def tearDown(self):
        self._td.cleanup()

    def _opener(self, errs):
        """An _open_regular that raises the next of `errs` (None = work) for the path ending info/x."""
        calls = []

        def op(path):
            if path.endswith("info/x"):
                calls.append(1)
                e = errs[min(len(calls) - 1, len(errs) - 1)]
                if e is not None:
                    raise OSError(e, os.strerror(e), path)
            return self.real_open(path)
        self.m._open_regular = op
        return calls

    def test_enoent_once_is_a_rewalk_not_blind(self):
        calls = self._opener([errno.ENOENT, None])
        self.assertEqual(self.m._git_dir_names(self.top, self.g), set())
        self.assertGreaterEqual(len(calls), 3, "the vanished walk, then two walks that agree")

    def test_enotdir_is_the_same(self):
        calls = self._opener([errno.ENOTDIR, None])
        self.m._git_dir_names(self.top, self.g)
        self.assertGreaterEqual(len(calls), 3)

    def test_enoent_in_every_walk_is_blind_after_the_limit(self):
        calls = self._opener([errno.ENOENT])
        with self.assertRaises(self.m.Blind) as cm:
            self.m._git_dir_names(self.top, self.g)
        self.assertEqual(len(calls), self.m.STABLE_LIMIT)
        self.assertIn("keeps changing", str(cm.exception))

    def test_eacces_is_blind_at_once(self):
        calls = self._opener([errno.EACCES])
        with self.assertRaises(self.m.Blind) as cm:
            self.m._git_dir_names(self.top, self.g)
        self.assertEqual(len(calls), 1)
        self.assertNotIn("keeps changing", str(cm.exception))

    def test_vanished_directory_is_a_rewalk(self):
        sub = os.path.join(self.g, "info", "sub")
        os.mkdir(sub)
        real = os.scandir
        n = []

        def sc(p):
            if p == sub and not n:
                n.append(1)
                raise FileNotFoundError(errno.ENOENT, "gone", p)
            return real(p)
        self.m.os.scandir = sc
        try:
            self.m._git_dir_names(self.top, self.g)
        finally:
            self.m.os.scandir = real
        self.assertEqual(n, [1])

    def test_missing_git_directory_itself_is_blind(self):
        with self.assertRaises(self.m.Blind):
            self.m._git_dir_names(self.top, os.path.join(self.top, "nope"))

    def test_root_file_open_enoent_is_a_rewalk(self):
        p = os.path.join(self.g, "MERGE_MSG")
        with open(p, "w") as fh:
            fh.write("text\n")
        calls = []
        real = self.m._open_regular

        def op(path):
            if path == p:
                calls.append(1)
                if len(calls) == 1:
                    raise FileNotFoundError(errno.ENOENT, "gone", path)
            return real(path)
        self.m._open_regular = op
        self.assertEqual(self.m._root_file(self.top, self.g, "MERGE_MSG"), (set(), False))
        self.assertGreaterEqual(len(calls), 3, "the vanished walk, then two walks that agree")

    def test_root_file_absent_is_not_a_problem_and_costs_one_wait(self):
        self.assertEqual(self.m._root_file(self.top, self.g, "NOPE_X"), (set(), False))

    def test_root_file_eacces_is_blind_at_once(self):
        p = os.path.join(self.g, "MERGE_MSG")
        with open(p, "w") as fh:
            fh.write("x\n")
        calls = []

        def op(path):
            calls.append(1)
            raise OSError(errno.EACCES, "denied", path)
        self.m._open_regular = op
        with self.assertRaises(self.m.Blind):
            self.m._root_file(self.top, self.g, "MERGE_MSG")
        self.assertEqual(len(calls), 1)

    def test_reflog_directory_vanishing_is_a_rewalk(self):
        os.makedirs(os.path.join(self.g, "logs", "refs"))
        real = os.walk
        n = []

        def walk(root, onerror=None):
            if not n:
                n.append(1)
                onerror(FileNotFoundError(errno.ENOENT, "gone", os.path.join(root, "refs")))
            return real(root, onerror=onerror)
        self.m.os.walk = walk
        try:
            self.assertEqual(self.m._reflog_file_names(self.g), set())
        finally:
            self.m.os.walk = real
        self.assertEqual(n, [1])

    def test_reflog_enoent_is_a_rewalk(self):
        lg = os.path.join(self.g, "logs", "refs", "heads")
        os.makedirs(lg)
        p = os.path.join(lg, "b")
        with open(p, "w") as fh:
            fh.write("")
        calls = []
        real = self.m._open_regular

        def op(path):
            if path == p:
                calls.append(1)
                if len(calls) == 1:
                    raise FileNotFoundError(errno.ENOENT, "gone", path)
            return real(path)
        self.m._open_regular = op
        self.assertEqual(self.m._reflog_file_names(self.g), set())
        self.assertGreaterEqual(len(calls), 3)


class Churn(unittest.TestCase):
    """Real runs of the tool while the git directory changes under it (design note 7.5, R6)."""

    def setUp(self):
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        self.fx = T.Fixture(self._td.name)
        self.gd = os.path.join(self.fx.repo, ".git")

    def tearDown(self):
        self._td.cleanup()

    def _churn(self, stop, kind):
        i = 0
        while not stop.is_set():
            i += 1
            p = os.path.join(self.gd, "info", f"churn-{kind}-{i % 3}")
            try:
                with open(p, "w") as fh:
                    fh.write("x" * i)
                os.unlink(p)
            except OSError:
                pass
            stop.wait(0.4)   # a burst, then quiet: a writer, not a storm (a process that never stops writing is BLIND by design)

    def test_stable_walk_vanished_file_is_not_blind(self):
        os.makedirs(os.path.join(self.gd, "info"), exist_ok=True)
        stop = threading.Event()
        th = [threading.Thread(target=self._churn, args=(stop, k)) for k in "ab"]
        for t in th:
            t.start()
        try:
            codes = [self.fx.tool("next").returncode for _ in range(40)]
        finally:
            stop.set()
            for t in th:
                t.join()
        self.assertEqual(codes, [0] * 40)

    def _git_loop(self, stop, cmds, errs):
        while not stop.is_set():
            for c in cmds:
                if stop.is_set():
                    break
                p = subprocess.run(["git", *c], cwd=self.fx.repo, env=self.fx.env, capture_output=True, text=True)
                if p.returncode not in (0, 1):
                    errs.append((c, p.returncode, p.stderr[-200:]))
                stop.wait(0.5)   # real writers pause between operations

    def test_next_while_real_git_writers_run(self):
        up = os.path.join(self._td.name, "up")
        T.run(["git", "clone", "-q", "--no-local", self.fx.repo, up], self._td.name, self.fx.env)
        T.run(["git", "remote", "add", "up", up], self.fx.repo, self.fx.env)
        hook = os.path.join(self.gd, "hooks", "pre-commit")
        with open(hook, "w") as fh:
            fh.write("#!/bin/sh\nexit 0\n")
        os.chmod(hook, 0o755)
        errs: list = []
        stop = threading.Event()
        loops = [
            [["fetch", "-q", "up"]],
            [["gc", "--auto", "-q"], ["maintenance", "run", "--quiet"]],
            [["commit", "-q", "--allow-empty", "-m", "churn"]],
        ]
        th = [threading.Thread(target=self._git_loop, args=(stop, c, errs)) for c in loops]
        for t in th:
            t.start()
        try:
            runs = [self.fx.tool("next") for _ in range(CHURN_RUNS)]   # R9-3 / M-3: no retry: the BLIND rate is what is measured
        finally:
            stop.set()
            for t in th:
                t.join()
        blind = [r for r in runs if r.returncode and "keeps changing" in r.stderr]
        other = [r for r in runs if r.returncode and "keeps changing" not in r.stderr]
        self.assertEqual(other, [], (errs, [r.stderr[-300:] for r in other]))
        # BLIND "keeps changing" is the safe answer, but a scan that is BLIND for a third of the runs (round 9 build: 20 of 60) refuses
        # allocations during ordinary git activity. The round-8 build was 0 of 60; the bound leaves room for a loaded host.
        self.assertLessEqual(len(blind), CHURN_BLIND_MAX, f"{len(blind)} of {CHURN_RUNS} runs were BLIND: {[r.stderr[-120:] for r in blind[:2]]}")


if __name__ == "__main__":
    unittest.main(verbosity=1)
