#!/usr/bin/env python3
"""Slice 4a of the id allocator structural replacement (design note v3, sections 3, 7.4 and 8): the table-driven scan of a git
directory's state (`git_state_tips_table`) runs in SHADOW beside today's (`git_state_tips`); nothing in production calls it yet.
The differential: tips(new) is a superset of tips(old), BLIND(new) is a subset of BLIND(old), plus the documented cases.
The tool under test may be overridden with ID_ALLOCATOR, the table with ID_ALLOCATOR_PLACES (mutation runner).
Run: python3 scripts/workable-items/tests/test_id_allocator_shadow.py   (use a scratch HOME and TMPDIR)
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905
    _ge_os.environ.pop(_ge_v, None)
import concurrent.futures
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_id_allocator as T  # noqa: E402

TOOL = T.TOOL
BATTERY = os.path.join(HERE, "census_battery.py")
CONFIGS = ("sha1_files", "sha1_reftable", "sha256_files", "sha256_reftable")


def load():
    spec = importlib.util.spec_from_file_location("idalloc_shadow", TOOL)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    mod._stable_sleep = lambda s: None
    return mod


class Repo:
    """A throwaway repository (files or reftable, sha1) with an orphan-commit factory and both scans."""

    def __init__(self, root: str, fmt: str, of: str = "sha1"):
        self.env = T.make_env(root)
        self.repo = os.path.join(root, "repo")
        os.makedirs(self.repo)
        self.g("init", "-q", "-b", "main", f"--object-format={of}", f"--ref-format={fmt}")
        os.makedirs(os.path.join(self.repo, "docs"))
        T.write_db(os.path.join(self.repo, "docs", "workable_items.db"), [("CON-001", "one", "t1")])
        self.g("add", "-A")
        self.g("commit", "-q", "-m", "base")
        self.gd = os.path.join(self.repo, ".git")
        self.m = load()
        self.top = self.m.one_path(self.m.git(self.repo, "rev-parse", "--show-toplevel"), "top")
        self.n = 0

    def g(self, *a, check=True):
        return T.run(["git", *a], self.repo, self.env, check=check).stdout.strip()

    def orphan(self) -> str:
        """A commit no ref, reflog or index names: only the file a test writes it into holds it."""
        self.n += 1
        tree = T.run(["git", "mktree"], self.repo, self.env, input="").stdout.strip()   # input="": never inherit a terminal or open pipe as stdin (R3-3)
        return self.g("commit-tree", tree, "-m", f"orphan {self.n}")

    def put(self, rel: str, text: str, base: "str | None" = None) -> str:
        p = os.path.join(base or self.gd, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as fh:
            fh.write(text)
        return p

    def scans(self, gitdir: "str | None" = None):
        """((tips | None, blind | None) of today's scan, the same of the table-driven one)."""
        gitdir = gitdir or self.gd
        common = self.m._git_path(self.top, "--git-common-dir", "common directory")
        out = []
        for fn in (self.m.git_state_tips, self.m.git_state_tips_table):
            try:
                out.append((fn(self.top, common, gitdir, self.m.Scan(prefix="CON")), None))
            except self.m.Blind as e:
                out.append((None, str(e)))
        return out


class _Common:
    FMT = "files"

    def setUp(self):
        self._td = tempfile.TemporaryDirectory(prefix="idalloc-test-")
        self.r = Repo(self._td.name, self.FMT)
        # R8-3: the pass-level listing check of git_state_tips_table is off by default, so every test of a reader's OWN mechanism (its re-walk,
        # its `lost`, its rows) is judged without the redundant net under it (a mutant of one mechanism must not be killed, or hidden, by another).
        # The tests of the pass-level check turn it on with self.pass_check_on().
        self._real_listing_diff = self.r.m._listing_diff
        self.r.m._listing_diff = lambda a, b: ""

    def pass_check_on(self):
        self.r.m._listing_diff = self._real_listing_diff

    def tearDown(self):
        self._td.cleanup()

    def both(self, sha=None, used_new=True, used_old=True):
        old, new = self.r.scans()
        if sha is not None:
            if used_new:
                self.assertIn(sha, new[0] or (), f"new scan: {new[1]}")
            else:
                self.assertNotIn(sha, new[0] or ())
            if used_old:
                self.assertIn(sha, old[0] or (), f"old scan: {old[1]}")
        return old, new

    def assertDifferential(self, old, new):
        if new[1] is not None:
            self.assertIsNotNone(old[1], f"new is BLIND where old is not: {new[1]}")
        elif old[1] is None:
            self.assertTrue(set(old[0]) <= set(new[0]), f"tips lost: {set(old[0]) - set(new[0])}")

    # -- the differential on constructed states ---------------------------------------------------------
    def test_quiet_repository_agrees(self):
        old, new = self.r.scans()
        self.assertIsNone(old[1]), self.assertIsNone(new[1])
        self.assertDifferential(old, new)

    def test_text_places_hold_a_name_in_both(self):
        for rel in ("MERGE_MSG", "info/exclude", "rr-cache/ab/preimage", "lost-found/commit/x", "subtree-cache/c/x", "ZZ_NEW_ROOT",
                    "BISECT_START", "description", "config.worktree", "info/last.rev", "unknown/thing", "mytool/state.idx", "x.pack", "packed-refs.new", "ORIG_HEAD.lock"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"see {sha}\n")
            self.both(sha, used_old=not rel.endswith((".pack", ".idx", ".rev")))
            os.unlink(p)

    def test_strict_root_ref_with_two_lines_and_text_root_file_with_garbage(self):
        a, b = self.r.orphan(), self.r.orphan()
        self.r.put("FETCH_HEAD", f"{a}\t\tbranch 'x' of u\n{b}\tnot-for-merge\tbranch 'y' of u\n")
        old, new = self.both(a)
        self.assertIn(b, new[0])
        self.r.put("ZZ_NEW_ROOT", "not a ref at all \x00 garbage\n")
        old, new = self.r.scans()
        self.assertIsNone(new[1])
        self.assertDifferential(old, new)

    def test_damaged_strict_root_ref_is_blind_in_both(self):
        self.r.put("ORIG_HEAD", "this is not an object name\n")
        old, new = self.r.scans()
        self.assertIsNotNone(old[1])
        self.assertIsNotNone(new[1])
        self.assertIn("ORIG_HEAD", new[1])

    def test_n1_bisect_in_progress_gives_exit_0_and_a_name_in_bisect_start_is_used(self):
        self.r.g("commit", "-q", "--allow-empty", "-m", "two")
        self.r.g("commit", "-q", "--allow-empty", "-m", "three")
        self.r.g("bisect", "start")
        self.r.g("bisect", "bad", "HEAD")
        self.r.g("bisect", "good", "HEAD~2")
        for n in ("BISECT_START", "BISECT_TERMS", "BISECT_NAMES", "BISECT_LOG"):
            self.assertTrue(os.path.exists(os.path.join(self.r.gd, n)), n)
        p = T.run([sys.executable, TOOL, "next"], self.r.repo, self.r.env, check=False)
        self.assertEqual(p.returncode, 0, p.stderr)
        old, new = self.r.scans()
        self.assertIsNone(old[1])
        self.assertIsNone(new[1])
        self.assertDifferential(old, new)
        sha = self.r.orphan()
        self.r.put("BISECT_START", f"{sha}\n")
        self.both(sha)

    def test_n4_user_text_in_config_and_registration_files_is_used(self):
        sha = self.r.orphan()
        self.r.g("config", "user.note", sha)
        self.both(sha)
        sha2 = self.r.orphan()
        self.r.put("description", f"{sha2}\n")
        self.both(sha2)
        wt = os.path.join(self._td.name, "wt")
        self.r.g("worktree", "add", "-q", "--detach", wt)
        sha3 = self.r.orphan()
        self.r.g("worktree", "lock", "--reason", sha3, wt)
        reg = os.path.join(self.r.gd, "worktrees", "wt")
        self.assertTrue(os.path.exists(os.path.join(reg, "locked")))
        self.both(sha3)
        sha4 = self.r.orphan()
        self.r.put("config.worktree", f"[x]\n\tn = {sha4}\n", base=reg)
        self.both(sha4)
        # the pinned limit: a name in `gitdir` or `commondir` of a registration is not read by the table (they hold paths: P7a)
        sha5 = self.r.orphan()
        self.r.put("gitdir", f"/tmp/{sha5}\n", base=reg)
        old, new = self.r.scans()
        self.assertIn(sha5, old[0], "today's walk reads it")
        self.assertNotIn(sha5, new[0], "documented case: P7a names no object")

    def test_a_worktree_registration_is_scanned_as_a_git_directory_of_its_own(self):
        wt = os.path.join(self._td.name, "wt")
        self.r.g("worktree", "add", "-q", "--detach", wt)
        reg = os.path.join(self.r.gd, "worktrees", "wt")
        sha = self.r.orphan()
        self.r.put("MERGE_HEAD", f"{sha}\n", base=reg)
        self.both(sha)

    def test_modules_text_file_is_read_and_another_repository_is_not(self):
        sha, other = self.r.orphan(), self.r.orphan()
        self.r.put("modules/notes.txt", f"{sha}\n")
        for f in ("HEAD", "config"):
            self.r.put(f"modules/sub/{f}", f"{other}\n")
        os.makedirs(os.path.join(self.r.gd, "modules/sub/objects"))
        os.makedirs(os.path.join(self.r.gd, "modules/sub/refs"))
        old, new = self.r.scans()
        self.assertIn(sha, new[0], "a text file under modules/ is read (N2)")
        self.assertNotIn(other, new[0], "a git directory under modules/ is another repository")
        self.assertNotIn(sha, old[0], "today's walk skips modules/ altogether: documented superset")

    def test_in_progress_states(self):
        for name in ("rebase-merge", "rebase-apply", "sequencer"):
            os.makedirs(os.path.join(self.r.gd, name))
            old, new = self.r.scans()
            self.assertIsNotNone(old[1], name)
            self.assertIsNotNone(new[1], name)
            self.assertIn("in progress", new[1])
            os.rmdir(os.path.join(self.r.gd, name))

    def test_empty_notes_merge_worktree_is_not_in_progress_but_a_full_one_is(self):
        d = os.path.join(self.r.gd, "NOTES_MERGE_WORKTREE")
        os.makedirs(d)
        old, new = self.r.scans()
        self.assertIsNotNone(old[1], "today's rule: the name alone")
        self.assertIsNone(new[1], "documented case: git's own criterion (F5)")
        self.r.put("x", "y\n", base=d)
        old, new = self.r.scans()
        self.assertIsNotNone(old[1])
        self.assertIsNotNone(new[1])

    def test_reflog_only_commit_is_a_tip_in_both(self):
        self.r.g("commit", "-q", "--allow-empty", "-m", "gone")
        sha = self.r.g("rev-parse", "HEAD")
        self.r.g("reset", "-q", "--hard", "HEAD~1")
        old, new = self.r.scans()
        self.assertIn(sha, old[0])
        self.assertIn(sha, new[0])

    def test_a_merge_parent_after_the_first_is_a_tip_last(self):
        self.r.g("checkout", "-q", "-b", "side")
        self.r.g("commit", "-q", "--allow-empty", "-m", "side")
        side = self.r.g("rev-parse", "HEAD")
        self.r.g("checkout", "-q", "main")
        self.r.g("commit", "-q", "--allow-empty", "-m", "main2")
        merge = self.r.g("commit-tree", self.r.g("rev-parse", "HEAD^{tree}"), "-p", "HEAD", "-p", side, "-m", "m")
        self.r.put("ORIG_HEAD", f"{merge}\n")
        old, new = self.both(merge)
        self.assertIn(side, new[0])

    # -- what is NOT read, and what only one reader can see ----------------------------------------------
    def test_pruned_and_read_elsewhere_places_are_not_read_as_text(self):
        for rel in ("objects/zz/note", "workable-items-scan-cache/x", "refs/zz/note"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"see {sha}\n")
            old, new = self.r.scans()
            self.assertNotIn(sha, new[0] if new[0] is not None else (), rel)
            self.assertNotIn(sha, old[0] if old[0] is not None else (), rel)
            os.unlink(p)
        if self.FMT == "reftable":
            sha = self.r.orphan()
            self.r.put("reftable/zz", f"see {sha}\n")
            old, new = self.r.scans()
            self.assertNotIn(sha, new[0])

    def test_a_fake_name_is_no_tip(self):
        fake = "0123456789abcdef0123456789abcdef01234567"
        self.r.put("BISECT_START", f"{fake}\n")
        self.r.put("mytool/x", f"{fake}\n")
        old, new = self.r.scans()
        self.assertNotIn(fake, new[0])

    def test_a_root_ref_only_git_lists_is_a_tip(self):
        sha = self.r.orphan()
        self.r.g("update-ref", "ORIG_HEAD", sha)
        old, new = self.both(sha)
        self.assertIsNone(new[1])

    def test_a_reflog_file_git_ignores_is_read_and_a_pruned_name_is_counted(self):
        if self.FMT != "files":
            self.skipTest("logs/ is a files-format place")
        sha = self.r.orphan()
        fake = "89abcdef0123456789abcdef0123456789abcdef"
        self.r.put("logs/foo", f"{fake} {sha} t <t@t> 1 +0000\tx\n")
        scan = self.r.m.Scan(prefix="CON")
        common = self.r.m._git_path(self.r.top, "--git-common-dir", "common directory")
        got = self.r.m.git_state_tips_table(self.r.top, common, self.r.gd, scan)
        self.assertIn(sha, got)
        self.assertGreaterEqual(scan.sources.get("reflog_pruned", 0), 1)

    def test_a_link_is_read_as_its_own_text_a_fifo_is_blind_a_socket_is_nothing(self):
        import socket
        sha = self.r.orphan()
        os.symlink(f"target-{sha}", os.path.join(self.r.gd, "mylink"))
        self.both(sha)
        os.unlink(os.path.join(self.r.gd, "mylink"))
        sock = socket.socket(socket.AF_UNIX)
        sock.bind(os.path.join(self.r.gd, "mysock"))
        try:
            old, new = self.r.scans()
            self.assertIsNone(old[1]), self.assertIsNone(new[1])
        finally:
            sock.close()
            os.unlink(os.path.join(self.r.gd, "mysock"))
        os.mkfifo(os.path.join(self.r.gd, "myfifo"))
        old, new = self.r.scans()
        self.assertIsNotNone(old[1])
        self.assertIsNotNone(new[1])
        self.assertIn("not a regular file", new[1])

    def test_the_table_walk_is_repeated_until_two_walks_agree(self):
        m = self.r.m
        calls = []
        real = m._table_walk

        def spy(d, fmt, is_reg, P, plan, rec, *extra):
            out = real(d, fmt, is_reg, P, plan, rec, *extra)
            calls.append(d)
            if len(calls) == 1:
                self.r.put("mytool/late", "x\n")   # appears after the first listing was taken
            return out
        m._table_walk = spy
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        m.git_state_tips_table(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        self.assertGreaterEqual(len(calls), 3)

    def _oos(self):
        scan = self.r.m.Scan(prefix="CON")
        common = self.r.m._git_path(self.r.top, "--git-common-dir", "common directory")
        self.r.m.git_state_tips_table(self.r.top, common, self.r.gd, scan)
        return scan.sources.get("gitdir_out_of_scope", 0)

    def test_a_pruned_subtree_counts_once_not_per_file(self):
        before = self._oos()
        for f in ("a", "b", "c"):
            self.r.put(f"workable-items-scan-cache/{f}", "x\n")
        self.assertEqual(self._oos() - before, 1, "the tool's own cache directory")
        for f in ("HEAD", "x", "y"):
            self.r.put(f"modules/sub/{f}", "x\n")
        os.makedirs(os.path.join(self.r.gd, "modules/sub/objects"))
        os.makedirs(os.path.join(self.r.gd, "modules/sub/refs"))
        self.assertEqual(self._oos() - before, 2, "a git directory under modules/")
        self.r.put("objects/zz/a", "x\n")
        self.r.put("objects/zz/b", "x\n")
        self.assertEqual(self._oos() - before, 2, "objects/ was already one pruned subtree")

    def test_dispatch_iterates_the_table_source_order(self):
        P = self.r.m._places()
        trace = []
        self.r.m._shadow_trace = trace
        self.r.scans()
        ran = [x for x in trace]
        self.assertEqual(ran, [x for x in P.SOURCE_ORDER if x in set(ran)], "the handlers ran in table order")
        self.assertEqual(ran[-1], "R_ORDER")
        self.assertGreater(len(ran), 4)
        # the order is the table's: swapping two entries swaps the calls
        order = list(P.SOURCE_ORDER)
        i, j = order.index("R_STRICT_REF"), order.index("R_TEXT")
        order[i], order[j] = order[j], order[i]
        P.SOURCE_ORDER = tuple(order)
        try:
            del trace[:]
            self.r.scans()
        finally:
            P.SOURCE_ORDER = tuple(order[:i] + ["R_STRICT_REF"] + order[i + 1:j] + ["R_TEXT"] + order[j + 1:]) if False else P.SOURCE_ORDER
        self.assertLess(trace.index("R_TEXT"), trace.index("R_STRICT_REF"))

    def test_scan_counts_what_it_did_not_read_and_what_the_generic_reader_read(self):
        self.r.put("mytool/seen", "x\n")
        scan = self.r.m.Scan(prefix="CON")
        common = self.r.m._git_path(self.r.top, "--git-common-dir", "common directory")
        self.r.m.git_state_tips_table(self.r.top, common, self.r.gd, scan)
        self.assertGreaterEqual(scan.sources.get("gitdir_unclassified", 0), 1)
        self.assertGreaterEqual(scan.sources.get("gitdir_out_of_scope", 0), 1)

    # -- review round 1 (F1-F4): the differential must be able to FAIL ----------------------------------------
    def test_index_places_are_read_in_both(self):
        for rel in ("index.lock", "index.stash.12345", "index.stash.12345.lock", "sharedindex.0123", "sharedindex.d/inner"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"DIRC {sha}\n")
            old, new = self.both(sha)
            self.assertDifferential(old, new)
            os.unlink(p)

    def test_registration_index_places_are_read_in_both(self):
        wt = os.path.join(self._td.name, "wtx")
        self.r.g("worktree", "add", "-q", "--detach", wt)
        reg = os.path.join(self.r.gd, "worktrees", "wtx")
        for rel in ("index.lock", "index.stash.77", "sharedindex.abc"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"DIRC {sha}\n", base=reg)
            old, new = self.both(sha)
            self.assertDifferential(old, new)
            os.unlink(p)

    def test_the_index_itself_is_read_by_neither_scan_as_text(self):
        sha = self.r.orphan()
        p = os.path.join(self.r.gd, "index")
        saved = open(p, "rb").read()
        try:
            with open(p, "ab") as fh:
                fh.write(f" {sha} ".encode())
            old, new = self.r.scans()
            self.assertNotIn(sha, old[0] or ())
            self.assertNotIn(sha, new[0] or ())
        finally:
            with open(p, "wb") as fh:
                fh.write(saved)

    def test_hook_samples_are_read_in_both(self):
        """Operator decision 2026-12-20: hooks/*.sample (P14a) are read, as today's walk reads them."""
        for rel in ("hooks/pre-commit.sample", "hooks/post-update.sample", "hooks/new.sample"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"{sha}\n")
            old, new = self.both(sha)
            self.assertDifferential(old, new)
            os.unlink(p)
        for rel in ("info/x.sample", "hooks/a/b.sample"):
            sha = self.r.orphan()
            p = self.r.put(rel, f"{sha}\n")
            self.both(sha)   # unclassified or other places: still read by both
            os.unlink(p)

    def test_a_planned_file_deleted_after_the_walk_is_no_blind(self):
        """Review F2: the plan was settled, then the file goes (git removes locks at the end of every update): the reader finds it absent."""
        m = self.r.m
        self.r.put("packed-refs.lock", "x\n")
        self.r.put("mytool/other", "y\n")
        real = m._read_text_files
        calls = []

        def spy(d, rels, rec):
            calls.append(list(rels))
            if len(calls) == 1:
                for rel in ("packed-refs.lock", "mytool/other"):
                    if rel in rels:
                        os.unlink(os.path.join(d, rel))
            return real(d, rels, rec)
        m._read_text_files = spy
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        m.git_state_tips_table(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))   # must not raise Blind
        self.assertTrue(any("packed-refs.lock" in c or "mytool/other" in c for c in calls[:1]), calls)

    def test_a_file_created_after_the_readers_ran_is_read_in_a_second_pass(self):
        m = self.r.m
        self.r.put("mytool/first", "y\n")
        sha = self.r.orphan()
        real = m._read_text_files
        calls = []

        def spy(d, rels, rec):
            out = real(d, rels, rec)
            calls.append(1)
            if len(calls) == 1:
                self.r.put("mytool/late", sha + "\n")   # appears after the plan was settled and read
            return out
        m._read_text_files = spy
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        got = m.git_state_tips_table(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        self.assertIn(sha, got)

    def test_a_rewritten_file_makes_the_table_walk_repeat_without_a_plan_change(self):
        m = self.r.m
        self.r.put("mytool/state", "one\n")
        real = m._table_walk
        calls = []

        def spy(*a, **k):
            out = real(*a, **k)
            calls.append(1)
            if len(calls) == 1:
                self.r.put("mytool/state", "two!\n")   # same name, new content: the plan does not change, the listing does
            return out
        m._table_walk = spy
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        m.git_state_tips_table(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        self.assertGreaterEqual(len(calls), 5, 'walk, changed walk, settling walk, then the two walks of the re-check')

    def test_a_submodule_git_directory_named_x_prunes_itself_not_its_parent(self):
        for sub in ("modules/x", "modules/lib/x"):
            for part in ("objects", "refs"):
                os.makedirs(os.path.join(self.r.gd, sub, part))
            self.r.put(sub + "/HEAD", "ref: refs/heads/main\n")
        sha, sha2, sha3 = self.r.orphan(), self.r.orphan(), self.r.orphan()
        self.r.put("modules/notes.txt", sha + "\n")
        self.r.put("modules/lib/notes.txt", sha2 + "\n")
        self.r.put("modules/x/inside", sha3 + "\n")
        old, new = self.r.scans()
        self.assertIn(sha, new[0])
        self.assertIn(sha2, new[0])
        self.assertNotIn(sha3, new[0], "inside a real git directory: not read")

    # -- round 3 (review R2-1, R2-2, R2-6) ------------------------------------------------------------
    def _table(self):
        m = self.r.m
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        return m, lambda: m.git_state_tips_table(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))

    def test_the_names_of_an_earlier_pass_are_kept_when_a_later_pass_runs(self):
        """R2-1 (case C): pass 1 read X from a file; the plan then changed, pass 2 runs and the file is gone: X is still a tip (union of every pass)."""
        m, run = self._table()
        sha = self.r.orphan()
        self.r.put("mytool/a", sha + "\n")
        real = m._read_text_files
        seen = []

        def spy(d, rels, rec):
            if "mytool/a" not in rels:
                return real(d, rels, rec)
            seen.append(1)
            if len(seen) == 1:
                out = real(d, rels, rec)
                self.r.put("mytool/z", "unrelated\n")   # the plan changes: pass 2 runs
                return out
            if os.path.exists(os.path.join(d, "mytool/a")):
                os.unlink(os.path.join(d, "mytool/a"))   # and the value is gone before the next reading
            return real(d, rels, rec)
        m._read_text_files = spy
        self.assertIn(sha, run())

    def test_a_lock_renamed_over_its_target_and_recreated_is_a_second_pass(self):
        """R2-2 (case B): FOO_BAR.lock vanishes at read time (renamed over FOO_BAR, which the root reader already read) and is re-created under the same name:
        the plan names are equal, but the vanish forces another pass, and the value now in FOO_BAR is read."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("FOO_BAR", y + "\n")
        self.r.put("FOO_BAR.lock", x + "\n")
        real = m._read_text_files
        calls = []

        def spy(d, rels, rec):
            calls.append(1)
            if len(calls) == 1 and "FOO_BAR.lock" in rels:
                os.replace(os.path.join(d, "FOO_BAR.lock"), os.path.join(d, "FOO_BAR"))   # after the root reader read FOO_BAR
                out = real(d, rels, rec)
                self.r.put("FOO_BAR.lock", "next update\n")   # same name again
                return out
            return real(d, rels, rec)
        m._read_text_files = spy
        self.assertIn(x, run())

    def test_a_text_class_file_created_after_the_readers_ran_is_read(self):
        """R2-6 S1: the re-check covers the text class (ORIG_HEAD.lock is a text file, not a generic one)."""
        m, run = self._table()
        self.r.put("MERGE_MSG", "first\n")
        sha = self.r.orphan()
        real = m._read_text_files
        calls = []

        def spy(d, rels, rec):
            out = real(d, rels, rec)
            calls.append(1)
            if len(calls) == 1:
                self.r.put("ORIG_HEAD.lock", sha + "\n")
            return out
        m._read_text_files = spy
        self.assertIn(sha, run())

    def test_a_same_count_name_swap_is_a_plan_change(self):
        """R2-6 S2: after every reader ran, mytool/a goes and mytool/b appears: the number of names is equal, the names are not
        (injected at the last step, so no reader sees a vanish)."""
        m, run = self._table()
        self.r.put("mytool/a", "one\n")
        sha = self.r.orphan()
        real = m._non_first_parents
        calls = []

        def spy(top, tips):
            calls.append(1)
            if len(calls) == 1:
                os.unlink(os.path.join(self.r.gd, "mytool/a"))
                self.r.put("mytool/b", sha + "\n")
            return real(top, tips)
        m._non_first_parents = spy
        self.assertIn(sha, run())

    def test_a_text_file_created_in_a_linked_worktree_registration_is_a_plan_change(self):
        """R2-6 S3: the re-check covers every git directory, not only the first."""
        wt = os.path.join(self._td.name, "linked")
        self.r.g("worktree", "add", "-q", "-b", "side", wt)
        reg = os.path.join(self.r.gd, "worktrees", "linked")
        self.assertTrue(os.path.isdir(reg))
        m, run = self._table()
        sha = self.r.orphan()
        real = m._read_text_files
        calls = []

        def spy(d, rels, rec):
            out = real(d, rels, rec)
            calls.append(1)
            if len(calls) == 1:
                self.r.put("index.lock", sha + "\n", base=reg)
            return out
        m._read_text_files = spy
        self.assertIn(sha, run())

    def test_a_plan_that_never_settles_names_the_directory_and_what_changed(self):
        m, run = self._table()
        real = m._read_text_files
        n = [0]

        def spy(d, rels, rec):
            out = real(d, rels, rec)
            n[0] += 1
            self.r.put(f"mytool/n{n[0]}", "x\n")   # a new name after the readers of every pass
            return out
        m._read_text_files = spy
        with self.assertRaises(m.Blind) as cm:
            run()
        msg = str(cm.exception)
        self.assertIn(self.r.gd, msg)
        self.assertIn("generic: +", msg)

    # -- round 4 (review R3-1: the root-class vanish, enumerated as a class) ----------------------------
    def _renamed_over_a_read_root_file(self):
        """R3-1 timeline: AAA_X holds Y, ZZZ_X holds X; after the root reader read the first of them, the other is renamed over it,
        so the file that was read now holds the other value and the renamed one is gone."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("ZZZ_X", x + "\n")
        real, seen = m._root_file, []

        def spy(top, gd, name, *a, **kw):
            out = real(top, gd, name, *a, **kw)
            if name in ("AAA_X", "ZZZ_X") and not seen:
                seen.append(name)
                os.replace(os.path.join(gd, "ZZZ_X" if name == "AAA_X" else "AAA_X"), os.path.join(gd, name))
            return out
        m._root_file = spy
        got = run()
        return got, (x if seen[0] == "AAA_X" else y)

    def test_a_root_file_renamed_over_an_already_read_one_is_found(self):
        """R3-1 (probe of the review): the value now in the file that was read first is a tip."""
        got, held = self._renamed_over_a_read_root_file()
        self.assertIn(held, got)

    def test_a_root_file_that_vanishes_at_lstat_is_recorded_as_lost(self):
        """R3-1 class member (root reader lstat): FOO_BAR vanishes before the root reader looks at it and is re-created under the same
        name after it: the plan names are equal, the vanish alone forces another pass."""
        m, run = self._table()
        sha = self.r.orphan()
        self.r.put("FOO_BAR", sha + "\n")
        real, seen = m._root_file, []

        def spy(top, gd, name, *a, **kw):
            if name != "FOO_BAR" or seen:
                return real(top, gd, name, *a, **kw)
            seen.append(1)
            os.unlink(os.path.join(gd, "FOO_BAR"))
            out = real(top, gd, name, *a, **kw)
            self.r.put("FOO_BAR", sha + "\n")
            return out
        m._root_file = spy
        self.assertIn(sha, run())

    def test_a_name_removed_after_every_reader_ran_is_a_plan_change(self):
        """R3-1 (removed-only direction of the re-plan check; reviewer mutant R3M1): after every reader ran, mytool/b goes and nothing
        is added: the plan changed, so the files are read again (the second reading is of mytool/a alone)."""
        m, run = self._table()
        self.r.put("mytool/a", "one\n")
        self.r.put("mytool/b", "two\n")
        real_r, real_n, reads = m._read_text_files, m._non_first_parents, []

        def spy_r(d, rels, rec):
            reads.append(sorted(rels))
            return real_r(d, rels, rec)
        calls = []

        def spy_n(top, tips):
            calls.append(1)
            if len(calls) == 1:
                os.unlink(os.path.join(self.r.gd, "mytool/b"))
            return real_n(top, tips)
        m._read_text_files, m._non_first_parents = spy_r, spy_n
        run()
        self.assertIn(["mytool/a"], reads)

    def test_a_read_root_file_that_vanishes_at_open_is_a_reread(self):
        """R3-1 class member (root reader open): vanishes between lstat and open: recorded, the root file is walked again."""
        m, run = self._table()
        sha = self.r.orphan()
        self.r.put("FOO_BAR", sha + "\n")
        real, n, opens = m._open_regular, [], []

        def spy(path, *a, **kw):
            if path.endswith("FOO_BAR"):
                opens.append(1)
                if not n:
                    n.append(1)
                    raise FileNotFoundError(2, "gone", path)
            return real(path, *a, **kw)
        m._open_regular = spy
        self.assertIn(sha, run())
        self.assertGreaterEqual(len(opens), 3, "the vanish must force another walk (R4-3; pins mutant R4M2: open vanish not recorded)")

    # -- round 5 (review R4-1: the AGGREGATION of `lost`: per walk, per git directory) -------------------
    def _vanish_then_recreate(self, later):
        """R4-1 timeline: AAA_X holds Y, BBB_X holds X. Just before BBB_X is looked at it is renamed over AAA_X (already read), and
        it is re-created after its lstat under the same name (plan names unchanged). `later`: a root file (CCC_X) is read after it.
        Returns (the tips of the table scan, X)."""
        m, run = self._table()
        gd = self.r.gd
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("BBB_X", x + "\n")
        if later:
            self.r.put("CCC_X", "nothing\n")
        real, seen = m._root_file, []

        def spy(top, d, name, *a, **kw):
            if name == "BBB_X" and d == gd and not seen:
                seen.append(1)
                os.replace(os.path.join(d, "BBB_X"), os.path.join(d, "AAA_X"))
                out = real(top, d, name, *a, **kw)
                with open(os.path.join(d, "BBB_X"), "w") as fh:
                    fh.write("nothing\n")
                return out
            return real(top, d, name, *a, **kw)
        m._root_file = spy
        got = run()
        self.assertTrue(seen, "the spy never fired")
        return got, x

    def test_a_vanish_is_kept_when_a_later_root_file_is_read(self):
        """R4-1 P1 (mutant R4M3: `lost` overwritten by the next file's walk): the vanish of BBB_X is not wiped by reading CCC_X."""
        got, x = self._vanish_then_recreate(True)
        self.assertIn(x, got)

    def test_a_vanish_in_the_main_git_dir_counts_when_a_linked_worktree_exists(self):
        """R4-1 P2 (mutant R4M9: `lost` looked at for the last git directory only): the vanish is in the first of two git directories."""
        self.r.g("worktree", "add", "-q", "-b", "side", os.path.join(self._td.name, "linked"))
        got, x = self._vanish_then_recreate(False)
        self.assertIn(x, got)

    # -- round 6 (review R5-1: the remaining dimensions of the aggregation of `lost`: per walk, per linked git dir, per reader kind, per pass)
    def test_a_vanish_in_an_earlier_walk_of_one_root_file_call_is_kept(self):
        """R5-1 PA (mutant RA: only the LAST walk's `lost` of one _root_file call is kept): BBB_X vanishes at lstat in walk 1 and is
        re-created before walk 2 of the same call, so the later walk sees nothing lost."""
        m, run = self._table()
        gd = self.r.gd
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("BBB_X", x + "\n")
        real, order, fired = m._root_file_once, [], []

        def spy(top, d, name, rec):
            order.append(name)
            if name == "BBB_X" and d == gd and not fired:
                fired.append(order.count("AAA_X"))
                os.replace(os.path.join(d, "BBB_X"), os.path.join(d, "AAA_X"))
                out = real(top, d, name, rec)            # lstat: gone -> rec.lost
                self.r.put("BBB_X", "nothing\n")          # re-created before the next walk of the same call
                return out
            return real(top, d, name, rec)
        m._root_file_once = spy
        got = run()
        self.assertTrue(fired and fired[0] >= 1, "precondition: AAA_X was read before the vanish")
        self.assertGreaterEqual(order.count("BBB_X"), 2, "precondition: a second walk of BBB_X ran")
        self.assertIn(x, got)

    def test_a_vanish_in_a_linked_worktrees_git_dir_counts(self):
        """R5-1 PB (mutant RB: `lost` looked at for the first git directory only): the vanish is in the LINKED worktree's git dir."""
        self.r.g("worktree", "add", "-q", "-b", "side", os.path.join(self._td.name, "linked"))
        reg = os.path.join(self.r.gd, "worktrees", "linked")
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n", base=reg)
        self.r.put("BBB_X", x + "\n", base=reg)
        real, order, fired = m._root_file, [], []

        def spy(top, d, name, *a, **kw):
            order.append((d, name))
            if name == "BBB_X" and d == reg and not fired:
                fired.append((reg, "AAA_X") in order)
                os.replace(os.path.join(d, "BBB_X"), os.path.join(d, "AAA_X"))
                out = real(top, d, name, *a, **kw)
                with open(os.path.join(d, "BBB_X"), "w") as fh:
                    fh.write("nothing\n")
                return out
            return real(top, d, name, *a, **kw)
        m._root_file = spy
        got = run()
        self.assertTrue(fired and fired[0], "precondition: the spy fired after AAA_X was read in the linked git dir")
        self.assertIn(x, got)

    def test_a_vanish_of_a_generic_planned_file_counts(self):
        """R5-1 PC (mutant RC: the generic reader's `lost` not propagated): mytool/b (generic class) holds X, is renamed over the
        already-read root file AAA_X and re-created; plan names are equal, only the vanish forces another pass."""
        m, run = self._table()
        gd = self.r.gd
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("mytool/b", x + "\n")
        real_t, real_r, fired, rootread = m._read_text_files, m._root_file, [], []

        def spy_r(top, d, name, *a, **kw):
            rootread.append(name)
            return real_r(top, d, name, *a, **kw)

        def spy_t(d, rels, rec):
            if "mytool/b" in rels and d == gd and not fired:
                fired.append("AAA_X" in rootread)
                os.replace(os.path.join(d, "mytool/b"), os.path.join(d, "AAA_X"))
                out = real_t(d, rels, rec)
                self.r.put("mytool/b", "nothing\n")
                return out
            return real_t(d, rels, rec)
        m._read_text_files, m._root_file = spy_t, spy_r
        got = run()
        self.assertTrue(fired and fired[0], "precondition: AAA_X was read before the generic reader ran")
        self.assertIn(x, got)

    def test_a_generic_vanish_counts_when_another_generic_file_of_the_same_walk_read_names(self):
        """R7-1 (reviewer mutant Q: the text/generic reader's `lost` is propagated only when that walk read no names): as PC, plus a second
        generic file mytool/a (holds Z) in the SAME walk, so the walk that loses mytool/b also reads names. Only `lost` forces the pass
        that reads AAA_X (now holding X)."""
        m, run = self._table()
        gd = self.r.gd
        x, y, z = self.r.orphan(), self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("mytool/a", z + "\n")
        self.r.put("mytool/b", x + "\n")
        real_t, real_r = m._read_text_files, m._root_file
        st = {"fired": None, "rootread": [], "rootcount": 0}

        def spy_r(top, d, name, *a, **kw):
            st["rootread"].append(name)
            return real_r(top, d, name, *a, **kw)

        def spy_t(d, rels, rec):
            if "mytool/b" in rels and d == gd and st["fired"] is None:
                st["fired"] = ("AAA_X" in st["rootread"], list(rels))
                os.replace(os.path.join(d, "mytool/b"), os.path.join(d, "AAA_X"))
                out = real_t(d, rels, rec)
                self.r.put("mytool/b", "nothing\n")
                return out
            return real_t(d, rels, rec)
        m._read_text_files, m._root_file = spy_t, spy_r
        got = run()
        self.assertTrue(st["fired"] and st["fired"][0], "precondition: AAA_X was read before the generic reader ran")
        self.assertIn("mytool/a", st["fired"][1], "precondition: the same walk also read another generic file")
        self.assertIn(x, got)

    def test_the_text_and_generic_readers_re_walk_until_two_walks_agree(self):
        """R7-2 (reviewer mutant N: one(_Rec(d)) instead of _stable_walk(one, d)): mytool/a (holds Y) and mytool/b (holds X). Right after
        mytool/a is read, X is moved into mytool/a (new inode) and mytool/b emptied. Nothing vanishes (no `lost`), plan names stay equal;
        only the reader's own re-walk (the listing changed) reads mytool/a again."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        a = self.r.put("mytool/a", y + "\n")
        b = self.r.put("mytool/b", x + "\n")
        real_o, st = m._open_regular, {"fired": False, "areads": 0}

        def swap(p, text):
            t = p + ".tmpswap"
            with open(t, "w") as fh:
                fh.write(text)
            os.replace(t, p)

        def spy_o(path):
            if path.endswith("mytool/a"):
                st["areads"] += 1
            if path.endswith("mytool/b") and not st["fired"] and st["areads"] >= 1:
                st["fired"] = True
                swap(a, x + "\n")
                swap(b, "nothing\n")
            return real_o(path)
        m._open_regular = spy_o
        got = run()
        self.assertTrue(st["fired"], "precondition: the move happened between the two reads")
        self.assertIn(x, got)
        self.assertGreaterEqual(st["areads"], 2, "mytool/a was read again by the reader's own re-walk")

    def test_a_link_among_generic_files_adds_its_text_to_the_names_of_the_others(self):
        """R8 sibling of R7-1 (mutant: the link branch of _read_text_files assigns instead of adding): mytool/a is a regular file holding X,
        mytool/z a link whose own text holds Y; both are tips of one walk."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("mytool/a", x + "\n")
        os.makedirs(os.path.join(self.r.gd, "mytool"), exist_ok=True)
        os.symlink(f"target-{y}", os.path.join(self.r.gd, "mytool/z"))
        got = run()
        self.assertIn(x, got)
        self.assertIn(y, got)

    # -- round 9 (review R8-1, R8-2, R8-3) ----------------------------------------------------------------
    def _swap_outside(self, p, text):
        """Replace p by a new file (new inode, same name) through a temp file OUTSIDE the git directory: no reader can list the temp."""
        t = os.path.join(os.path.dirname(self.r.gd), "swap.tmp")
        with open(t, "w") as fh:
            fh.write(text)
        os.replace(t, p)

    @staticmethod
    def _content(p):
        with open(p) as fh:
            return fh.read().strip()

    def test_a_content_moved_between_two_readers_in_one_pass_is_found(self):
        """R8-3 (design gap, pre-existing): the strict reader reads AAA_X (holds Y); then, before the generic reader opens mytool/b (holds X),
        X is moved into AAA_X and mytool/b is emptied (both new inodes, names unchanged, nothing vanishes). Each reader's own re-walk is
        quiet and the plan names are equal; only a pass-level check over ALL readers sees that a file read earlier has changed. AAA_X
        holds X at the end, so X is in use and the scan must return it (or be BLIND, never free)."""
        self.pass_check_on()
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        aaa = self.r.put("AAA_X", y + "\n")
        self.r.put("mytool/b", x + "\n")
        real_t, real_r, st = m._read_text_files, m._root_file, {"calls": 0, "moved": False, "aaa_read": False}

        def spy_r(top, d, name, *a, **kw):
            out = real_r(top, d, name, *a, **kw)
            if name == "AAA_X" and d == self.r.gd and not st["moved"]:
                st["aaa_read"] = True
            return out

        def spy_t(d, rels, rec):
            if d == self.r.gd and "mytool/b" in rels:
                st["calls"] += 1
                if st["aaa_read"] and not st["moved"]:
                    st["moved"] = True
                    self._swap_outside(aaa, x + "\n")
                    self._swap_outside(os.path.join(d, "mytool/b"), "nothing\n")
            return real_t(d, rels, rec)
        m._root_file, m._read_text_files = spy_r, spy_t
        try:
            got = run()
        except m.Blind:
            got = None   # fail-safe direction: not a false-free result
        self.assertTrue(st["moved"], "precondition: the move happened inside the pass, after the strict reader read AAA_X")
        self.assertEqual(self._content(aaa), x, "precondition: X is in use at the end")
        if got is not None:
            self.assertIn(x, got)

    def test_a_content_moved_into_a_modules_file_in_one_pass_is_found(self):
        """R9: the shadow reads modules/ text files, which the production pass listing leaves out, so only the table walk's own listing sees this move. R8-3 (design gap, pre-existing): the strict reader reads AAA_X (holds Y); then, before the generic reader opens modules/m/b (holds X),
        X is moved into AAA_X and modules/m/b is emptied (both new inodes, names unchanged, nothing vanishes). Each reader's own re-walk is
        quiet and the plan names are equal; only a pass-level check over ALL readers sees that a file read earlier has changed. AAA_X
        holds X at the end, so X is in use and the scan must return it (or be BLIND, never free)."""
        self.pass_check_on()
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        aaa = self.r.put("AAA_X", y + "\n")
        self.r.put("modules/m/b", x + "\n")
        real_t, real_r, st = m._read_text_files, m._root_file, {"calls": 0, "moved": False, "aaa_read": False}

        def spy_r(top, d, name, *a, **kw):
            out = real_r(top, d, name, *a, **kw)
            if name == "AAA_X" and d == self.r.gd and not st["moved"]:
                st["aaa_read"] = True
            return out

        def spy_t(d, rels, rec):
            if d == self.r.gd and "modules/m/b" in rels:
                st["calls"] += 1
                if st["aaa_read"] and not st["moved"]:
                    st["moved"] = True
                    self._swap_outside(aaa, x + "\n")
                    self._swap_outside(os.path.join(d, "modules/m/b"), "nothing\n")
            return real_t(d, rels, rec)
        m._root_file, m._read_text_files = spy_r, spy_t
        try:
            got = run()
        except m.Blind:
            got = None   # fail-safe direction: not a false-free result
        self.assertTrue(st["moved"], "precondition: the move happened inside the pass, after the strict reader read AAA_X")
        self.assertEqual(self._content(aaa), x, "precondition: X is in use at the end")
        if got is not None:
            self.assertIn(x, got)

    def test_production_scan_finds_a_content_moved_between_two_readers_in_one_pass(self):
        """R8-3 for the scan in production (git_state_tips, one pass of the root-file reader, _git_dir_names, the listing and the reflogs):
        AAA_X (Y) is read by the root reader; before _git_dir_names reads mytool/b (X), X moves into AAA_X. AAA_X holds X at the end."""
        m = self.r.m
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        x, y = self.r.orphan(), self.r.orphan()
        aaa = self.r.put("AAA_X", y + "\n")
        self.r.put("mytool/b", x + "\n")
        real_n, real_r, st = m._git_dir_names, m._root_file, {"moved": False, "aaa_read": False}

        def spy_r(top, d, name, *a, **kw):
            out = real_r(top, d, name, *a, **kw)
            if name == "AAA_X" and d == self.r.gd and not st["moved"]:
                st["aaa_read"] = True
            return out

        def spy_n(top, gd):
            if gd == self.r.gd and st["aaa_read"] and not st["moved"]:
                st["moved"] = True
                self._swap_outside(aaa, x + "\n")
                self._swap_outside(os.path.join(gd, "mytool/b"), "nothing\n")
            return real_n(top, gd)
        m._root_file, m._git_dir_names = spy_r, spy_n
        try:
            got = m.git_state_tips(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        except m.Blind:
            got = None
        self.assertTrue(st["moved"], "precondition: the move happened inside the pass, after the root reader read AAA_X")
        self.assertEqual(self._content(aaa), x, "precondition: X is in use at the end")
        if got is not None:
            self.assertIn(x, got)

    def test_production_scan_keeps_the_names_of_an_earlier_pass(self):
        """R2-1 for the scan in production: pass 1 reads X from mytool/a and then a file appears (the listing changed: pass 2 runs); the file
        holding X is gone before pass 2 reads it: X stays a tip (the union of every pass)."""
        m = self.r.m
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        sha = self.r.orphan()
        self.r.put("mytool/a", sha + "\n")
        real, seen = m._git_dir_names, []

        def spy(top, gd):
            if gd != self.r.gd:
                return real(top, gd)
            seen.append(1)
            if len(seen) == 1:
                out = real(top, gd)
                self.r.put("mytool/z", "unrelated\n")
                return out
            if os.path.exists(os.path.join(gd, "mytool/a")):
                os.unlink(os.path.join(gd, "mytool/a"))
            return real(top, gd)
        m._git_dir_names = spy
        got = m.git_state_tips(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        self.assertGreaterEqual(len(seen), 2, "precondition: a second pass ran")
        self.assertIn(sha, got)

    def test_production_scan_runs_again_when_a_listing_could_not_be_taken(self):
        """A listing that lost an entry while it was taken (None) is no state of the directory: two such listings are not 'equal', another pass
        runs (pins: None == None accepted as agreement)."""
        m = self.r.m
        common = m._git_path(self.r.top, "--git-common-dir", "common directory")
        real_l, real_n, st = m._pass_listing, m._git_dir_names, {"l": 0, "n": 0}

        def spy_l(d):
            st["l"] += 1
            return None if (st["l"] <= 2 and d == self.r.gd) else real_l(d)

        def spy_n(top, gd):
            if gd == self.r.gd:
                st["n"] += 1
            return real_n(top, gd)
        m._pass_listing, m._git_dir_names = spy_l, spy_n
        m.git_state_tips(self.r.top, common, self.r.gd, m.Scan(prefix="CON"))
        self.assertGreaterEqual(st["n"], 2, "the pass whose listings were both None was run again")

    def test_the_reader_goes_on_after_a_planned_file_vanished(self):
        """R8-1 (reviewer mutant BRK: `break` after a lost file in _read_text_files): mytool/a is deleted right before the generic reader's
        first walk (lost), mytool/b holds X. The same walk still reads mytool/b: what an earlier pass read stays read (the union, R2-1),
        so the files after a lost one must not be skipped. (With the pass-level check of R8-3 the result alone cannot tell the two apart
        any more, so the read itself is pinned.)"""
        m, run = self._table()
        x, z = self.r.orphan(), self.r.orphan()
        self.r.put("mytool/a", z + "\n")
        self.r.put("mytool/b", x + "\n")
        real_t, real_o, st = m._read_text_files, m._open_regular, {"calls": 0, "opens": []}

        def spy_t(d, rels, rec):
            if d == self.r.gd and "mytool/b" in rels:
                st["calls"] += 1
                if st["calls"] == 1:
                    os.remove(os.path.join(d, "mytool/a"))
            return real_t(d, rels, rec)

        def spy_o(path):
            if path.endswith("mytool/b"):
                st["opens"].append(st["calls"])
            return real_o(path)
        m._read_text_files, m._open_regular = spy_t, spy_o
        got = run()
        self.assertIn(x, got)
        self.assertIn(1, st["opens"], "mytool/b was read in the same call that lost mytool/a (pins BRK)")

    def test_a_move_after_a_vanish_in_an_earlier_pass_is_found(self):
        """R8-1 scenario (reviewer probe, mode vanish): pass 1 loses mytool/a and reads mytool/b = X; in pass 2 X is moved from mytool/b into the
        already-read AAA_X. Result check (the union and the pass-level check both lead to X)."""
        self.pass_check_on()
        m, run = self._table()
        x, y, z = self.r.orphan(), self.r.orphan(), self.r.orphan()
        aaa = self.r.put("AAA_X", y + "\n")
        self.r.put("mytool/a", z + "\n")
        self.r.put("mytool/b", x + "\n")
        real_t, real_r, st = m._read_text_files, m._root_file, {"calls": 0, "aaa_reads": 0, "moved": False, "deleted": False}

        def spy_r(top, d, name, *a, **kw):
            if name == "AAA_X" and d == self.r.gd:
                st["aaa_reads"] += 1
            return real_r(top, d, name, *a, **kw)

        def spy_t(d, rels, rec):
            if d == self.r.gd and "mytool/b" in rels:
                st["calls"] += 1
                if st["calls"] == 1 and os.path.exists(os.path.join(d, "mytool/a")):
                    os.remove(os.path.join(d, "mytool/a"))
                    st["deleted"] = True
                elif not st["moved"] and st["aaa_reads"] >= 2:
                    st["moved"] = True
                    self._swap_outside(aaa, x + "\n")
                    self._swap_outside(os.path.join(d, "mytool/b"), "nothing\n")
            return real_t(d, rels, rec)
        m._root_file, m._read_text_files = spy_r, spy_t
        try:
            got = run()
        except m.Blind:
            got = None
        self.assertTrue(st["deleted"] and st["moved"], "precondition: the vanish (pass 1) and the move (after AAA_X's pass-2 read) happened")
        self.assertEqual(self._content(aaa), x, "precondition: X is in use at the end")
        if got is not None:
            self.assertIn(x, got)

    def test_the_text_reader_lists_its_files_so_its_own_walk_sees_a_ping_pong(self):
        """R8-2 (reviewer mutant TEXT-REC-ADD-DROPPED: `rec.add` dropped in _read_text_files): mytool/a (Y), mytool/b (X). X moves b->a at the
        open of b in walk 1, a->b in the pause, b->a at the open of b in walk 2 (new inodes each time). With the rows recorded, walk 2's
        listing differs from walk 1's and the reader walks a third time (reads mytool/a = X); with no rows two empty listings agree and it
        settles after two walks. X is in mytool/a at the end."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        a = self.r.put("mytool/a", y + "\n")
        b = self.r.put("mytool/b", x + "\n")
        real_o, real_s, st = m._open_regular, m._stable_sleep, {"a": 0, "b": 0, "steps": []}

        def spy_o(path):
            if path.endswith("mytool/a"):
                st["a"] += 1
            if path.endswith("mytool/b"):
                st["b"] += 1
                if st["b"] in (1, 2) and st["a"] == st["b"]:
                    self._swap_outside(a, x + "\n")
                    self._swap_outside(b, "nothing\n")
                    st["steps"].append(f"b->a at b#{st['b']}")
            return real_o(path)

        def sleep(s):
            if st["a"] == 1 and st["b"] == 1 and "a->b" not in st["steps"]:
                self._swap_outside(a, "nothing\n")
                self._swap_outside(b, x + "\n")
                st["steps"].append("a->b")
        m._open_regular, m._stable_sleep = spy_o, sleep
        got = run()
        self.assertEqual(st["steps"][:3], ["b->a at b#1", "a->b", "b->a at b#2"], "precondition: the ping-pong happened as described")
        self.assertEqual(self._content(a), x, "precondition: X is in use at the end")
        self.assertIn(x, got)
        self.assertGreaterEqual(st["a"], 3, "the reader walked a third time because walk 2's listing differed from walk 1's (pins TEXT-REC-ADD-DROPPED)")

    def test_a_planned_file_that_vanishes_on_every_pass_is_blind(self):
        """R5-1 PE (mutant RE: `lost` ignored on the last pass): FOO_BAR, the only holder of X, vanishes at lstat on EVERY pass and is
        re-created after the reader; the scan must not return a (false-free) result, it must be BLIND."""
        m, run = self._table()
        x = self.r.orphan()
        self.r.put("FOO_BAR", x + "\n")
        real, n = m._root_file, [0]

        def spy(top, d, name, *a, **kw):
            if name != "FOO_BAR" or d != self.r.gd:
                return real(top, d, name, *a, **kw)
            n[0] += 1
            os.unlink(os.path.join(d, "FOO_BAR"))
            out = real(top, d, name, *a, **kw)
            self.r.put("FOO_BAR", x + "\n")
            return out
        m._root_file = spy
        with self.assertRaises(m.Blind):
            run()
        self.assertGreaterEqual(n[0], 2, "precondition: the vanish repeated across passes")

    def test_a_vanish_counts_although_the_file_is_absent_at_the_lost_check_and_back_by_the_replan(self):
        """R6-1 (reviewer mutant N19: `lost` counts only names whose file is present again at the check): BBB_X, the only holder of X, is
        renamed over the already-read AAA_X just before it is looked at (lstat -> lost) and is NOT re-created before the lost check; it
        is re-created at the first table walk of the post-pass re-plan, so the plan names are equal again. Only `lost` can force the
        second pass that reads AAA_X (now holding X)."""
        m, run = self._table()
        x, y = self.r.orphan(), self.r.orphan()
        self.r.put("AAA_X", y + "\n")
        self.r.put("BBB_X", x + "\n")
        gd = self.r.gd
        real_r, real_w = m._root_file, m._table_walk
        st = {"order": [], "fired": None, "recreated": False, "absent_at_recreate": None}

        def spy_r(top, d, name, *a, **kw):
            st["order"].append(name)
            if name == "BBB_X" and d == gd and st["fired"] is None:
                st["fired"] = "AAA_X" in st["order"]   # AAA_X was read BEFORE the rename over it
                os.replace(os.path.join(d, "BBB_X"), os.path.join(d, "AAA_X"))
            return real_r(top, d, name, *a, **kw)

        def spy_w(d, *a, **kw):
            if st["fired"] is not None and not st["recreated"] and d == gd:
                st["recreated"] = True
                st["absent_at_recreate"] = not os.path.lexists(os.path.join(d, "BBB_X"))   # still absent when the re-plan starts
                self.r.put("BBB_X", "nothing\n")
            return real_w(d, *a, **kw)
        m._root_file, m._table_walk = spy_r, spy_w
        got = run()
        self.assertIs(st["fired"], True, "precondition: AAA_X was read before BBB_X was renamed over it")
        self.assertTrue(st["recreated"], "precondition: BBB_X came back inside the re-plan")
        self.assertTrue(st["absent_at_recreate"], "precondition: BBB_X was absent until the re-plan (so at the lost check)")
        self.assertIn(x, got)
        self.assertGreaterEqual(st["order"].count("AAA_X"), 2, "the vanish forced a second pass that read AAA_X again (the mechanism under test, not a precondition)")

    def test_lost_collection_sites_are_the_enumerated_ones(self):
        """R4-1 class census: every place `lost` is created, filled, passed on or checked in id_allocator.py (line text, comments cut),
        with a control needle (a present site must be found, a fabricated one must not).
        R5-2: this is a TEXT check. The mutation runner sets IDALLOC_MUTATION_RUN=1 and it is skipped there, so a mutant is killed
        only by a behavioural test, never by the census noticing that a line's text changed."""
        import re
        if os.environ.get("IDALLOC_MUTATION_RUN") == "1":
            if os.environ.get("IDALLOC_MUTATION_RUNNER") != str(os.getppid()):   # R6 N-1 / R7-N2: only the runner (the parent process, which exports its own pid) may skip the census unseen; both variables exported in a shell warn too
                print("WARNING: IDALLOC_MUTATION_RUN=1 is set outside the mutation runner: the text census is SKIPPED (unset it)", file=sys.stderr, flush=True)
            self.skipTest("text census: not part of the mutant kill path (R5-2)")
        src = open(self.r.m.__file__).read().splitlines()
        hits = [re.sub(r"\s+", " ", ln.split("#")[0]).strip() for ln in src if re.search(r"\blost\b", ln) and "lost" in ln.split("#")[0]]
        self.assertIn("rec.lost.append(name)", hits, "control needle: the instrument cannot see a known site")
        self.assertNotIn("rec.lost.append(fabricated_xyz)", hits)
        code = [h for h in hits if re.search(r"\.lost\b|[\"']lost[\"']|\blost\.|\blost: |, lost\b|\blost is\b|, lost,|lost=", h)]
        expected = [
            "self.base, self.own_rel, self.rows, self.gone, self.lost = base, own_rel, [], [], []",
            "def _root_file(top: str, gitdir: str, name: str, lost: \"list | None\" = None) -> tuple[set, bool]:",
            "if lost is not None:",
            "lost.extend(rec.lost)",
            "rec.lost.append(name)",
            "rec.lost.append(rel)",
            "c[\"acc\"] |= _root_file(c[\"top\"], c[\"d\"], name, c[\"lost\"])[0]",
            "c[\"lost\"].extend(getattr(rec, \"lost\", ()))",
            "ctx.append({\"top\": top, \"d\": d, \"fmt\": fmt, \"supported\": supported, \"plan\": plan, \"listing\": listing, \"own\": own, \"acc\": set(), \"cand\": set(), \"lost\": []})",
            "if c[\"lost\"]:",
            "why = f\"{show(c['d'])}: a planned file vanished while it was read ({', '.join(sorted(set(c['lost']))[:3])})\"",
        ]
        missing = [e for e in expected if e not in code]
        extra = [h for h in code if h not in expected]
        self.assertEqual(missing, [], "an enumerated site moved or vanished: update the census AND its mutants")
        self.assertEqual(extra, [], "a new `lost` site: enumerate it, add a test and a mutant")
        self.assertEqual(sorted(code), sorted(expected), "a duplicated enumerated line (R5-3, partial: bare forms are not selected)")

    def test_an_empty_notes_merge_worktree_with_a_partial_ref_is_in_progress(self):
        os.makedirs(os.path.join(self.r.gd, "NOTES_MERGE_WORKTREE"))
        self.r.g("update-ref", "NOTES_MERGE_PARTIAL", self.r.g("rev-parse", "HEAD"))
        old, new = self.r.scans()
        self.assertIsNotNone(old[1])
        self.assertIsNotNone(new[1])
        self.assertIn("in progress", new[1])

    # -- round 10 (review R9-1, R9-2, R9-3) -------------------------------------------------------------------
    def _wt(self):
        wt = os.path.join(os.path.dirname(self.r.repo), "wt")
        self.r.g("worktree", "add", "-q", "--detach", wt)
        return os.path.join(self.r.gd, "worktrees", "wt")

    def test_production_scan_finds_a_move_two_levels_down(self):
        """R9M2 (the pass listing does not recurse): X only in a reflog file (read last), a deep misc file info/sub/b (read earlier by
        _git_dir_names) is empty; after _git_dir_names returned, X moves from the reflog into info/sub/b (two levels down, by rename: no
        top-level entry changes). X is in use at the end (info/sub/b holds it)."""
        if self.FMT != "files":
            self.skipTest("reflog files: files format")
        m, r = self.r.m, self.r
        common = m._git_path(r.top, "--git-common-dir", "common directory")
        x, y = r.orphan(), r.orphan()
        z40 = "0" * len(x)
        lg = r.put("logs/refs/heads/zz", f"{z40} {x} A <a@b> 1 +0000\tone\n")
        deep = r.put("info/sub/b", "nothing\n")
        real_n, st = m._git_dir_names, {"moved": False}

        def spy_n(top, gd):
            out = real_n(top, gd)
            if gd == r.gd and not st["moved"]:
                st["moved"] = True
                self._swap_outside(deep, x + "\n")
                self._swap_outside(lg, f"{z40} {y} A <a@b> 1 +0000\tone\n")
            return out
        m._git_dir_names = spy_n
        try:
            got = m.git_state_tips(r.top, common, r.gd, m.Scan(prefix="CON"))
        except m.Blind:
            got = None
        self.assertTrue(st["moved"])
        self.assertEqual(self._content(deep), x, "precondition: X in use at the end")
        self.assertNotIn(x, open(lg).read(), "precondition: X left the reflog")
        if got is not None:
            self.assertIn(x, got)

    def test_production_scan_finds_a_reftable_reflog_entry_moved_to_a_root_ref(self):
        """R9M3 (reftable left out of the pass listing): X is only in the reflog of refs/heads/zz; after the root-ref listing was read, ORIG_HEAD is
        set to X and the reflog is expired: X is held by ORIG_HEAD at the end. Only a change of the reftable directory shows it."""
        if self.FMT != "reftable":
            self.skipTest("reftable only")
        m, r = self.r.m, self.r
        common = m._git_path(r.top, "--git-common-dir", "common directory")
        x, y = r.orphan(), r.orphan()
        r.g("update-ref", "-m", "a", "refs/heads/zz", x)
        r.g("update-ref", "-m", "b", "refs/heads/zz", y)
        self.assertIn(x, m._git_reflog_names(r.top, r.gd), "precondition: X in a reflog")
        real_l, st = m._root_listing_tips, {"moved": False}

        def spy_l(top, d, fmt, names):
            out = real_l(top, d, fmt, names)
            if d == r.gd and not st["moved"]:
                st["moved"] = True
                r.g("update-ref", "ORIG_HEAD", x)
                r.g("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
            return out
        m._root_listing_tips = spy_l
        try:
            got = m.git_state_tips(r.top, common, r.gd, m.Scan(prefix="CON"))
        except m.Blind:
            got = None
        self.assertTrue(st["moved"])
        self.assertNotIn(x, m._git_reflog_names(r.top, r.gd), "precondition: X no longer in any reflog")
        self.assertEqual(r.g("rev-parse", "ORIG_HEAD"), x, "precondition: ORIG_HEAD holds X at the end")
        if got is not None:
            self.assertIn(x, got)

    def _move_in_a_registration(self, scan):
        m, r = self.r.m, self.r
        common = m._git_path(r.top, "--git-common-dir", "common directory")
        rd = self._wt()
        x, y = r.orphan(), r.orphan()
        aaa = r.put("AAA_X", y + "\n", base=rd)
        r.put("mytool/b", x + "\n", base=rd)
        real_n, real_t, real_r, st = m._git_dir_names, m._read_text_files, m._root_file, {"moved": False, "aaa_read": False}
        same = lambda a, b: os.path.realpath(a) == os.path.realpath(b)

        def spy_r(top, d, name, *a, **kw):
            out = real_r(top, d, name, *a, **kw)
            if name == "AAA_X" and same(d, rd) and not st["moved"]:
                st["aaa_read"] = True
            return out

        def move(base):
            st["moved"] = True
            self._swap_outside(aaa, x + "\n")
            self._swap_outside(os.path.join(base, "mytool/b"), "nothing\n")

        def spy_n(top, gd):
            if same(gd, rd) and st["aaa_read"] and not st["moved"]:
                move(gd)
            return real_n(top, gd)

        def spy_t(d, rels, rec):
            if same(d, rd) and "mytool/b" in rels and st["aaa_read"] and not st["moved"]:
                move(d)
            return real_t(d, rels, rec)
        m._root_file, m._git_dir_names, m._read_text_files = spy_r, spy_n, spy_t
        try:
            got = getattr(m, scan)(r.top, common, r.gd, m.Scan(prefix="CON"))
        except m.Blind:
            got = None
        self.assertTrue(st["moved"], "precondition: the move happened inside the pass")
        self.assertEqual(self._content(aaa), x, "precondition: X is in use at the end")
        if got is not None:
            self.assertIn(x, got)

    def test_production_scan_finds_a_move_in_a_registration(self):
        """R9M4 (the production listings cover only the first git directory): the R8-3 move, in a worktree registration."""
        self._move_in_a_registration("git_state_tips")

    def test_shadow_scan_finds_a_move_in_a_registration(self):
        """R9M5 (the shadow moved-check covers only the first git directory): the R8-3 move, in a worktree registration."""
        self.pass_check_on()
        self._move_in_a_registration("git_state_tips_table")

    def test_shadow_scan_finds_a_move_between_two_readers_outside_the_table_listing(self):
        """R9-2: ORIG_HEAD holds X (reftable: no reflog); after the GIT_REFLOG reader ran, ORIG_HEAD is set to Z with logAllRefUpdates=always (git
        writes the reflog line X Z): X is held only by a reflog at the end. The reftable directory is not in the table walk's listing, so the
        pass check must list it. Production and shadow both."""
        if self.FMT != "reftable":
            self.skipTest("reftable only")
        for fn_name in ("git_state_tips", "git_state_tips_table"):
            with self.subTest(scan=fn_name):
                self.setUp()
                try:
                    self.pass_check_on()
                    m, r = self.r.m, self.r
                    common = m._git_path(r.top, "--git-common-dir", "common directory")
                    x, z = r.orphan(), r.orphan()
                    r.g("update-ref", "ORIG_HEAD", x)
                    self.assertNotIn(x, m._git_reflog_names(r.top, r.gd), "precondition: X in no reflog")
                    real, st = m._git_reflog_names, {"moved": False}

                    def spy(top, d):
                        out = real(top, d)
                        if d == r.gd and not st["moved"]:
                            st["moved"] = True
                            r.g("-c", "core.logAllRefUpdates=always", "update-ref", "ORIG_HEAD", z)
                        return out
                    m._git_reflog_names = spy
                    try:
                        got = getattr(m, fn_name)(r.top, common, r.gd, m.Scan(prefix="CON"))
                    except m.Blind:
                        got = None
                    self.assertTrue(st["moved"])
                    self.assertIn(x, real(r.top, r.gd), "precondition: X is held by a reflog at the end")
                    if got is not None:
                        self.assertIn(x, got)
                finally:
                    self.tearDown()

    def test_files_the_pass_does_not_read_do_not_make_it_run_again(self):
        """R9-3 (liveness, production): the index, packed-refs and refs/ are not read by any reader of the pass, and a file rewritten with the
        same bytes (FETCH_HEAD after a fetch with nothing new) holds what it held: a git command that does this while the pass runs (git status,
        gc, a commit, a fetch) must not make it run again; PASS_LIMIT passes in a row would be BLIND. The pass runs once."""
        m, r = self.r.m, self.r
        common = m._git_path(r.top, "--git-common-dir", "common directory")
        self.pass_check_on()
        r.g("read-tree", "HEAD")
        head = r.g("rev-parse", "HEAD")
        orphan = r.orphan()
        n = {"i": 0}
        os.makedirs(os.path.join(r.gd, "refs", "heads"), exist_ok=True) if self.FMT == "files" else None
        os.makedirs(os.path.join(r.gd, m.CACHE_DIR), exist_ok=True)

        def put_new(rel, data):
            """Replace the file by a new one (new inode, other bytes)."""
            p = os.path.join(r.gd, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            t = os.path.join(os.path.dirname(r.gd), "swap.tmp")
            with open(t, "wb") as fh:
                fh.write(data)
            os.replace(t, p)

        def rewrite():
            """What git commands do while a pass runs: the index, packed-refs and a loose ref are rewritten with OTHER content, the tool's own
            cache changes, and FETCH_HEAD is rewritten with the SAME bytes (git fetch with nothing new)."""
            n["i"] += 1
            r.g("read-tree", "HEAD" if n["i"] % 2 else "--empty")
            put_new("packed-refs", f"# pack-refs with: peeled fully-peeled sorted \n{head} refs/tags/t{n['i']}\n".encode())
            if self.FMT == "files":
                put_new("refs/heads/churn", ((head if n["i"] % 2 else orphan) + "\n").encode())
            put_new(os.path.join(m.CACHE_DIR, "x"), str(n["i"]).encode())
            p = os.path.join(r.gd, "FETCH_HEAD")
            put_new("FETCH_HEAD", open(p, "rb").read() if os.path.exists(p) else b"")
        rewrite()
        real, seen = m._git_dir_names, []

        def spy(*a, **kw):
            seen.append(1)
            rewrite()
            return real(*a, **kw)
        m._git_dir_names = spy
        got = m.git_state_tips(r.top, common, r.gd, m.Scan(prefix="CON"))   # BLIND here is the failure
        self.assertIsNotNone(got)
        self.assertEqual(len(seen), 1, "the pass ran again: a file no reader reads, or a file rewritten with the same bytes, counted as a change")

    def _sleeps_of(self, scan, hook, change):
        """The pauses (the _stable_sleep calls) of one scan whose first call of `hook` (the readers of the first pass) first runs `change`."""
        m, r = self.r.m, self.r
        common = m._git_path(r.top, "--git-common-dir", "common directory")
        real, real_s, st = getattr(m, hook), m._stable_sleep, {"n": 0, "sleeps": []}

        def spy(*a, **kw):
            st["n"] += 1
            if st["n"] == 1 and change:
                change()
            return real(*a, **kw)
        setattr(m, hook, spy)
        m._stable_sleep = lambda secs: st["sleeps"].append(secs)
        try:
            getattr(m, scan)(r.top, common, r.gd, m.Scan(prefix="CON"))
        finally:
            setattr(m, hook, real)
            m._stable_sleep = real_s
        return st["sleeps"]

    def _pause_before_the_next_pass(self, scan, hook):
        p = self.r.put("mytool/a", "one\n")
        quiet = self._sleeps_of(scan, hook, None)     # the pauses of the walks inside one pass
        busy = self._sleeps_of(scan, hook, lambda: self._swap_outside(p, "two\n"))   # a file read earlier now holds other bytes: a second pass
        self.assertEqual(len(busy), 2 * len(quiet) + 1, (quiet, busy))
        self.assertIn(self.r.m.LOCK_DELAYS[0], busy)

    def test_production_scan_pauses_before_it_runs_again(self):
        """R9-3: a pass that runs again waits (LOCK_DELAYS, growing) so a writer that is mid-operation can finish: one pause more than twice the
        pauses of a quiet pass (each pass has its own re-walk pauses)."""
        self._pause_before_the_next_pass("git_state_tips", "_git_dir_names")

    def test_shadow_scan_pauses_before_it_runs_again(self):
        """R9-3 for the shadow scan: the same pause before a pass that runs again."""
        self.pass_check_on()
        self._pause_before_the_next_pass("git_state_tips_table", "_read_text_files")

class ShadowFiles(_Common, unittest.TestCase):
    FMT = "files"


class ShadowReftable(_Common, unittest.TestCase):
    FMT = "reftable"


class ShadowBattery(unittest.TestCase):
    """The census repositories: the differential after every step of the battery, in all four configurations."""

    @classmethod
    def setUpClass(cls):
        d = os.environ.get("ID_ALLOCATOR_SHADOW_DIR")
        cls.tmp = None
        if not d:
            cls.tmp = tempfile.TemporaryDirectory(prefix="idalloc-shadow.")
            d = cls.tmp.name
            env = {"PATH": "/usr/bin:/bin", "HOME": os.path.join(d, "home"), "TMPDIR": os.path.join(d, "tmp"), "LANG": "C.UTF-8",
                   "CENSUS_SHADOW_TOOL": TOOL}
            os.makedirs(env["HOME"])
            os.makedirs(env["TMPDIR"])
            if os.environ.get("ID_ALLOCATOR_PLACES"):
                env["ID_ALLOCATOR_PLACES"] = os.environ["ID_ALLOCATOR_PLACES"]

            def one(cfg):
                of, rf = cfg.split("_")
                e = dict(env, CENSUS_SHADOW_OUT=os.path.join(d, cfg + ".shadow.jsonl"))
                p = subprocess.run([sys.executable, BATTERY, os.path.join(d, "w", cfg), of, rf, os.path.join(d, cfg + ".jsonl")],
                                   env=e, capture_output=True, text=True)
                if p.returncode != 0:
                    raise RuntimeError(f"battery {cfg}: {p.stderr[-400:]}")
            with concurrent.futures.ThreadPoolExecutor(4) as ex:
                list(ex.map(one, CONFIGS))
        cls.recs = {}
        for c in CONFIGS:
            with open(os.path.join(d, c + ".shadow.jsonl"), encoding="utf-8") as fh:
                cls.recs[c] = [json.loads(x) for x in fh]

    @classmethod
    def tearDownClass(cls):
        if cls.tmp:
            cls.tmp.cleanup()

    def test_every_step_of_every_configuration_was_probed(self):
        import census_battery as B
        names = [n for n, _ in B.STEPS]
        for c, recs in self.recs.items():
            self.assertEqual([r["step"] for r in recs], names, c)

    def test_new_tips_are_a_superset_and_new_blind_is_a_subset(self):
        bad = []
        for c, recs in self.recs.items():
            for r in recs:
                old, new = r["old"], r["new"]
                if "blind" in new and "blind" not in old:
                    bad.append((c, r["step"], "new BLIND only", new["blind"][:120]))
                if "tips" in old and "tips" in new and not set(old["tips"]) <= set(new["tips"]):
                    bad.append((c, r["step"], "tips lost", sorted(set(old["tips"]) - set(new["tips"]))))
        self.assertEqual(bad, [])

    def test_positive_control_the_scans_found_something_in_every_configuration(self):
        for c, recs in self.recs.items():
            self.assertTrue(any("tips" in r["old"] and r["old"]["tips"] for r in recs), c)
            self.assertTrue(any("tips" in r["new"] and r["new"]["tips"] for r in recs), c)

    def test_in_progress_steps_are_blind_in_both_and_quiet_steps_are_not(self):
        by = {c: {r["step"]: r for r in recs} for c, recs in self.recs.items()}
        for c in CONFIGS:
            for step in ("cherry_pick_seq", "rebase_i_edit", "rebase_conflict", "rebase_apply_conflict", "am_conflict", "notes"):
                self.assertIn("blind", by[c][step]["old"], (c, step))
                self.assertIn("blind", by[c][step]["new"], (c, step))
            self.assertIn("tips", by[c]["commit"]["new"], c)

    def test_documented_case_empty_notes_merge_worktree_left_by_an_abort(self):
        by = {c: {r["step"]: r for r in recs} for c, recs in self.recs.items()}
        for c in CONFIGS:
            self.assertIn("blind", by[c]["notes_abort"]["old"], c)   # today's rule: the directory name alone
            self.assertIn("tips", by[c]["notes_abort"]["new"], c)    # git's own: an empty directory is no merge in progress


if __name__ == "__main__":
    unittest.main(verbosity=1)
