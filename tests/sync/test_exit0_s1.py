#!/usr/bin/env python3
"""tests/sync/test_exit0_s1.py -- CON-537 exit-0 verification, slice S1 (verdict-neutral identity and class-map layer).

Real git in throwaway repositories under a fresh HOME, real filesystem, no mocks of git. S1 changes no verdict while its reads answer (a new read that gets no answer turns APPLIED into BLIND with no write; PreWriteReadNoAnswer):
the last test class drives the real write path and shows the verdicts are the ones S1 found.
Usage: python3 -I tests/sync/test_exit0_s1.py        Classification: universal (section 11.4.17).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import importlib.util
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import types
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.environ.get("SYNC_ENGINE_PY") or os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
_spec = importlib.util.spec_from_file_location("sync_engine_s1", ENGINE)
assert _spec is not None and _spec.loader is not None
E = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(E)

SCRATCH = tempfile.mkdtemp(prefix="con537s1.")
_HOME = os.path.join(SCRATCH, "home")
os.makedirs(_HOME)
GIT_ENV = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": _HOME, "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@e",
           "LC_ALL": "C"}
_n = [0]


def git(cwd, *args, inp=None):
    p = subprocess.run(["git", *args], cwd=cwd, env=GIT_ENV, input=inp, capture_output=True)
    if p.returncode:
        raise RuntimeError("git %s: %s" % (args, p.stderr.decode()))
    return p.stdout


def new_repo():
    _n[0] += 1
    d = os.path.join(SCRATCH, "r%d" % _n[0])
    os.makedirs(d)
    git(d, "init", "-q", "-b", "main")
    return d


def runner():
    return E.Runner(shutil.which("git"), 30, E.time.monotonic() + 600)


def repo_of(d):
    return types.SimpleNamespace(abspath=d, rec={})


class TreeEntries(unittest.TestCase):
    RAW = (b"100644 blob " + b"a" * 40 + b"\tf.txt\x00160000 commit " + b"b" * 40 + b"\tsub\x00120000 blob " + b"c" * 40
           + b"\tl\x00")

    def test_default_drops_gitlinks(self):
        self.assertEqual(sorted(E.tree_entries(self.RAW)), [b"f.txt", b"l"])

    def test_gitlinks_kept_on_request(self):
        got = E.tree_entries(self.RAW, gitlinks=True)
        self.assertEqual(sorted(got), [b"f.txt", b"l", b"sub"])
        self.assertEqual(got[b"sub"], ("160000", "b" * 40))


class ClassMap(unittest.TestCase):
    def test_entry_class_default(self):
        m = (True, True)
        self.assertEqual([E.entry_class(x, m) for x in ("100644", "100755", "120000", "160000", "040000")],
                         ["f", "x", "l", "g", None])

    def test_filemode_false_merges_f_and_x(self):
        self.assertEqual((E.entry_class("100755", (False, True)), E.entry_class("100644", (False, True))), ("f", "f"))

    def test_symlinks_false_reads_l_as_f(self):
        self.assertEqual(E.entry_class("120000", (True, False)), "f")
        self.assertEqual(E.entry_class("160000", (False, False)), "g")

    def test_all_pairs(self):
        for fm in (True, False):
            for sl in (True, False):
                self.assertEqual(E.entry_class("100755", (fm, sl)), "x" if fm else "f")
                self.assertEqual(E.entry_class("120000", (fm, sl)), "l" if sl else "f")

    def test_config_read_real_git(self):
        r = runner()
        for sets, want in (([], (True, True)),
                           ([("core.fileMode", "false")], (False, True)),
                           ([("core.symlinks", "no"), ("core.fileMode", "0")], (False, False)),
                           ([("core.symlinks", "off")], (True, False)),
                           ([("core.fileMode", "true"), ("core.symlinks", "yes")], (True, True))):
            d = new_repo()
            for k, v in sets:
                git(d, "config", k, v)
            self.assertEqual(E.config_class_map(r, repo_of(d)), want, sets)

    def test_config_unanswered_is_none(self):
        d = new_repo()
        with open(os.path.join(d, ".git", "config"), "ab") as fh:
            fh.write(b"[core]\n\tfilemode = banana\n")
        self.assertIsNone(E.config_class_map(runner(), repo_of(d)))

    def test_allow_list_shape_read_only(self):
        ok = ["config", "-z", "--type=bool", "--get-regexp", E.CLASS_MAP_KEYS_RE]
        self.assertEqual(E.check_git_args(ok), tuple(ok))
        for bad in (["config", "--type=bool", "core.filemode", "false"], ["config", "-z", "--type=bool", "--add", "a"],
                    ["config", "-z", "--type=bool", "--get-regexp"], ["config", "--type=bool", "-z", "--get-regexp", "x"]):
            with self.assertRaises(E.GitRefused):
                E.check_git_args(bad)

    def test_sites_row_present(self):
        src = open(os.path.join(HERE, "..", "..", "scripts", "gates", "cm_sync_upstreams_ff_only.sh")).read()
        self.assertEqual(src.count('("config_class_map", '), 1)


def H(c):
    return c * 40


class AffectedPaths(unittest.TestCase):
    M = (True, True)

    def ap(self, idx, tree, m=None):
        return E.affected_paths(idx, tree, m or self.M)

    def test_same_not_affected(self):
        self.assertEqual(self.ap({b"a": ("100644", H("1"))}, {b"a": ("100644", H("1"))}), [])

    def test_content_change(self):
        self.assertEqual(self.ap({b"a": ("100644", H("1"))}, {b"a": ("100644", H("2"))}), [b"a"])

    def test_mode_only_change_tracked(self):
        self.assertEqual(self.ap({b"a": ("100644", H("1"))}, {b"a": ("100755", H("1"))}), [b"a"])

    def test_mode_only_change_untracked_under_filemode_false(self):
        self.assertEqual(self.ap({b"a": ("100644", H("1"))}, {b"a": ("100755", H("1"))}, (False, True)), [])

    def test_content_change_with_filemode_false_still_affected(self):
        self.assertEqual(self.ap({b"a": ("100644", H("1"))}, {b"a": ("100755", H("2"))}, (False, True)), [b"a"])

    def test_link_to_file_same_oid_symlinks_false(self):
        self.assertEqual(self.ap({b"a": ("120000", H("1"))}, {b"a": ("100644", H("1"))}, (True, False)), [])
        self.assertEqual(self.ap({b"a": ("120000", H("1"))}, {b"a": ("100644", H("1"))}), [b"a"])

    def test_added_and_removed(self):
        self.assertEqual(self.ap({b"gone": ("100644", H("1"))}, {b"new": ("100644", H("2"))}), [b"gone", b"new"])

    def test_gitlinks_in_set(self):
        self.assertEqual(self.ap({b"s": ("160000", H("1"))}, {b"s": ("160000", H("2"))}), [b"s"])
        self.assertEqual(self.ap({b"s": ("160000", H("1"))}, {b"s": ("160000", H("1"))}), [])
        self.assertEqual(self.ap({b"s": ("100644", H("1"))}, {b"s": ("160000", H("1"))}), [b"s"])
        self.assertEqual(self.ap({b"s": ("160000", H("1"))}, {}), [b"s"])

    def test_file_becomes_directory(self):
        self.assertEqual(self.ap({b"d": ("100644", H("1"))}, {b"d/x": ("100644", H("2"))}), [b"d", b"d/x"])

    def test_unknown_mode_compared_raw(self):
        self.assertEqual(self.ap({b"a": ("100664", H("1"))}, {b"a": ("100664", H("1"))}), [])
        self.assertEqual(self.ap({b"a": ("100664", H("1"))}, {b"a": ("100644", H("1"))}), [b"a"])


class Snapshot(unittest.TestCase):
    def setUp(self):
        self.d = new_repo()
        self.db = os.fsencode(self.d)

    def w(self, rel, data=b"x"):
        p = os.path.join(self.d, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as fh:
            fh.write(data)
        return p

    def snap(self, rel):
        return E.fs_snapshot_path(self.db, rel)

    def test_file_identity_fields(self):
        p = self.w("a.txt", b"hello")
        s = self.snap(b"a.txt")
        st = os.lstat(p)
        self.assertEqual(s["q"], "real")
        self.assertEqual(s["leaf"], ("regular", st.st_ino, st.st_mtime_ns, 5, st.st_mode))
        self.assertEqual(s["ctime_ns"], st.st_ctime_ns)

    def test_absent_leaf_real_parent(self):
        os.mkdir(os.path.join(self.d, "dd"))
        s = self.snap(b"dd/none")
        self.assertEqual((s["q"], s["leaf"]), ("real", "absent"))

    def test_missing_parent(self):
        s = self.snap(b"no/such/f")
        self.assertEqual((s["q"], s["leaf"]), ("missing", "absent"))

    def test_symlink_parent_is_blocked_and_leaf_not_read(self):
        outside = os.path.join(SCRATCH, "outside%d" % _n[0])
        os.makedirs(outside)
        open(os.path.join(outside, "f"), "wb").write(b"zzz")
        os.symlink(outside, os.path.join(self.d, "lnk"))
        s = self.snap(b"lnk/f")
        self.assertEqual((s["q"], s["leaf"]), ("symlink", "blocked"))

    def test_file_parent_is_nondir(self):
        self.w("f", b"1")
        s = self.snap(b"f/child")
        self.assertEqual((s["q"], s["leaf"]), ("nondir", "blocked"))

    def test_leaf_symlink_not_followed(self):
        os.symlink("target-nowhere", os.path.join(self.d, "ln"))
        s = self.snap(b"ln")
        self.assertEqual(s["leaf"][0], "symlink")

    def test_unreadable_parent(self):
        if os.geteuid() == 0:
            self.skipTest("root ignores directory modes (recorded SKIP, section 11.4.3)")
        self.w("sec/f")
        os.chmod(os.path.join(self.d, "sec"), 0)
        try:
            s = self.snap(b"sec/f")
        finally:
            os.chmod(os.path.join(self.d, "sec"), 0o700)
        self.assertEqual((s["q"], s["leaf"]), ("real", "unreadable"))  # the leaf lstat fails: the leaf, not a parent
        self.w("sec2/in/f")
        os.chmod(os.path.join(self.d, "sec2"), 0)
        try:
            s = self.snap(b"sec2/in/f")
        finally:
            os.chmod(os.path.join(self.d, "sec2"), 0o700)
        self.assertEqual((s["q"], s["leaf"]), ("unreadable", "blocked"))

    def test_ctime_not_in_identity(self):
        p = self.w("c.txt", b"abc")
        a = self.snap(b"c.txt")
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        time.sleep(0.02)
        os.chmod(p, os.lstat(p).st_mode)  # same-mode chmod: ctime moves, nothing else
        os.link(p, p + ".hl")  # a hard link moves ctime too
        b = self.snap(b"c.txt")
        self.assertEqual(a["leaf"][:4], b["leaf"][:4])
        self.assertNotEqual(a["ctime_ns"], b["ctime_ns"])
        self.assertEqual(a["leaf"][4], b["leaf"][4])

    def test_mtime_and_size_in_identity(self):
        p = self.w("m.txt", b"abc")
        a = self.snap(b"m.txt")["leaf"]
        os.utime(p, ns=(a[2] + 10**9, a[2] + 10**9))
        self.assertNotEqual(self.snap(b"m.txt")["leaf"], a)
        os.utime(p, ns=(a[2], a[2]))
        self.assertEqual(self.snap(b"m.txt")["leaf"][:4], a[:4])
        self.w("m.txt", b"abcd")
        os.utime(p, ns=(a[2], a[2]))
        self.assertNotEqual(self.snap(b"m.txt")["leaf"], a)

    def test_mode_in_identity(self):
        p = self.w("x.sh")
        a = self.snap(b"x.sh")["leaf"]
        os.chmod(p, 0o755)
        self.assertNotEqual(self.snap(b"x.sh")["leaf"], a)

    def test_inode_in_identity(self):
        p = self.w("i.txt", b"same")
        a = self.snap(b"i.txt")["leaf"]
        st = os.lstat(p)
        os.unlink(p)
        self.w("i.txt", b"same")
        os.chmod(p, stat.S_IMODE(st.st_mode))
        os.utime(p, ns=(st.st_mtime_ns, st.st_mtime_ns))
        b = self.snap(b"i.txt")["leaf"]
        if b[1] == a[1]:
            self.skipTest("inode reused by the file system (recorded SKIP, section 11.4.3)")
        self.assertNotEqual(a, b)


class Age(unittest.TestCase):
    SEC = 10**9

    def test_age_uses_newer_of_mtime_and_ctime(self):
        now = 100 * self.SEC
        self.assertEqual(E.pre_age_ns(10 * self.SEC, 99 * self.SEC, now), 1 * self.SEC)
        self.assertEqual(E.pre_age_ns(99 * self.SEC, 10 * self.SEC, now), 1 * self.SEC)

    def test_negative_age_is_young(self):
        a = E.pre_age_ns(200 * self.SEC, 200 * self.SEC, 100 * self.SEC)
        self.assertLess(a, 0)
        self.assertTrue(E.is_racy(a))

    def test_racy_boundary_two_seconds(self):
        self.assertTrue(E.is_racy(2 * self.SEC - 1))
        self.assertFalse(E.is_racy(2 * self.SEC))
        self.assertFalse(E.is_racy(3600 * self.SEC))

    def test_timestamps_usable(self):
        self.assertTrue(E.timestamps_usable(5, 6))
        self.assertFalse(E.timestamps_usable(0, 6))
        self.assertFalse(E.timestamps_usable(5, 0))
        self.assertFalse(E.timestamps_usable(-1, 6))

    def test_now_ns_from_datetime_close_to_wall_clock(self):
        a = E.now_ns()
        self.assertLess(abs(a - time.time_ns()), 5 * self.SEC)
        self.assertIsInstance(a, int)

    def test_constants(self):
        self.assertEqual(E.SNAPSHOT_MAX, 200000)
        self.assertEqual(E.RACY_WINDOW_NS, 2 * self.SEC)


class SnapshotBeforeWrite(unittest.TestCase):
    def setup_repo(self, files):
        d = new_repo()
        for rel, data in files.items():
            p = os.path.join(d, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "wb").write(data)
        git(d, "add", "-A")
        git(d, "commit", "-qm", "one")
        return d

    def target(self, d, files, rm=()):
        for rel, data in files.items():
            p = os.path.join(d, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "wb").write(data)
        for rel in rm:
            os.unlink(os.path.join(d, rel))
        git(d, "add", "-A")
        git(d, "commit", "-qm", "two")
        sha = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "reset", "-q", "--hard", "HEAD~1")
        return sha

    def take(self, d, sha):
        r = runner()
        raw = git(d, "ls-files", "-s", "-z")
        return E.snapshot_before_write(r, repo_of(d), raw, sha), r

    def test_snapshots_only_affected_paths_present_in_index(self):
        d = self.setup_repo({"a": b"1", "b": b"1", "c": b"1"})
        sha = self.target(d, {"a": b"2", "new": b"n"}, rm=("c",))
        snap, _ = self.take(d, sha)
        self.assertEqual(sorted(snap["paths"]), [b"a", b"c"])  # b untouched, "new" not in the pre index
        self.assertEqual(snap["paths"][b"a"]["leaf"][0], "regular")
        self.assertEqual(snap["map"], (True, True))
        self.assertIn("now_ns", snap)
        self.assertIn(b"new", snap["affected"])

    def test_age_recorded_per_path(self):
        d = self.setup_repo({"a": b"1"})
        sha = self.target(d, {"a": b"2"})
        snap, _ = self.take(d, sha)
        p = snap["paths"][b"a"]
        self.assertEqual(p["age_ns"], E.pre_age_ns(p["leaf"][2], p["ctime_ns"], snap["now_ns"]))
        self.assertTrue(p["usable"])
        self.assertTrue(p["racy"])  # file written a moment ago

    def test_old_file_not_racy(self):
        d = self.setup_repo({"a": b"1"})
        old = time.time_ns() - 3600 * 10**9
        os.utime(os.path.join(d, "a"), ns=(old, old))
        os.chmod(os.path.join(d, "a"), 0o644)  # ctime now: still young, so racy by max(mtime, ctime)
        sha = self.target(d, {"a": b"2"})
        snap, _ = self.take(d, sha)
        self.assertTrue(snap["paths"][b"a"]["racy"])

    def test_over_bound_is_unavailable(self):
        d = self.setup_repo({"a": b"1", "b": b"1"})
        sha = self.target(d, {"a": b"2", "b": b"2"})
        old = E.SNAPSHOT_MAX
        E.SNAPSHOT_MAX = 1
        try:
            snap, _ = self.take(d, sha)
        finally:
            E.SNAPSHOT_MAX = old
        self.assertIsNone(snap)

    def test_bound_exactly_met_is_available(self):
        d = self.setup_repo({"a": b"1", "b": b"1"})
        sha = self.target(d, {"a": b"2", "b": b"2"})
        old = E.SNAPSHOT_MAX
        E.SNAPSHOT_MAX = 2
        try:
            snap, _ = self.take(d, sha)
        finally:
            E.SNAPSHOT_MAX = old
        self.assertEqual(sorted(snap["paths"]), [b"a", b"b"])

    def test_unreadable_class_map_is_unavailable(self):
        d = self.setup_repo({"a": b"1"})
        sha = self.target(d, {"a": b"2"})
        raw = git(d, "ls-files", "-s", "-z")
        with open(os.path.join(d, ".git", "config"), "ab") as fh:
            fh.write(b"[core]\n\tsymlinks = banana\n")
        self.assertIsNone(E.snapshot_before_write(runner(), repo_of(d), raw, sha))

    def test_unknown_target_is_unavailable(self):
        d = self.setup_repo({"a": b"1"})
        snap, _ = self.take(d, "f" * 40)
        self.assertIsNone(snap)

    def test_filemode_false_mode_only_not_snapshotted(self):
        d = self.setup_repo({"a": b"1"})
        git(d, "config", "core.fileMode", "false")
        git(d, "update-index", "--chmod=+x", "a")
        git(d, "commit", "-qm", "x")
        sha = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "reset", "-q", "--hard", "HEAD~1")
        snap, _ = self.take(d, sha)
        self.assertEqual(snap["paths"], {})

    def test_snapshot_does_not_modify_repo(self):
        d = self.setup_repo({"a": b"1"})
        sha = self.target(d, {"a": b"2"})
        before = (git(d, "status", "--porcelain=v1"), git(d, "ls-files", "-s"), os.lstat(os.path.join(d, "a")))
        self.take(d, sha)
        after = (git(d, "status", "--porcelain=v1"), git(d, "ls-files", "-s"), os.lstat(os.path.join(d, "a")))
        self.assertEqual(before, after)


class PreWriteReadNoAnswer(unittest.TestCase):
    """CON-537 S1 review F-A1 (I37-style): a pre-write read of the snapshot that gets no answer must stop the write."""

    def fixture(self):
        d = new_repo()
        open(os.path.join(d, "a"), "w").write("1")
        git(d, "add", "-A"); git(d, "commit", "-qm", "1")
        head = git(d, "rev-parse", "HEAD").decode().strip()
        open(os.path.join(d, "a"), "w").write("2")
        git(d, "add", "-A"); git(d, "commit", "-qm", "2")
        sha = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "reset", "-q", "--hard", "HEAD~1")
        gd = os.path.join(d, ".git")
        rec = {"_gitdir": gd, "_common_dir": gd, "branch": "main", "head_before": head}
        return d, head, sha, types.SimpleNamespace(abspath=d, rec=rec, parent=None)

    def run_write(self, d, repo, sha, fault_prefix):
        real = E.proc_run_git
        rn = runner()
        rn.register_site(repo.rec["_gitdir"], repo.rec["_common_dir"], repo.rec["branch"])

        def shim(git_bin, rp, args, env, limit, level=1):
            if fault_prefix and list(args[:len(fault_prefix)]) == fault_prefix and "--name-only" not in args:
                return ("exit", 77, "", "")  # a status no call site declares: no answer
            return real(git_bin, rp, args, env, limit, level)
        E.proc_run_git = shim
        try:
            return E.write_git(rn, repo, "fast-forward", sha)
        finally:
            E.proc_run_git = real

    def test_control_writes(self):
        d, head, sha, repo = self.fixture()
        self.assertEqual(self.run_write(d, repo, sha, None), "done")
        self.assertEqual(git(d, "rev-parse", "HEAD").decode().strip(), sha)

    def test_unanswered_target_tree_read_stops_the_write(self):
        d, head, sha, repo = self.fixture()
        self.gitdir_before = sorted(os.listdir(repo.rec["_gitdir"]))
        self.assertEqual(self.run_write(d, repo, sha, ["ls-tree", "-r", "-z"]), "no-answer")
        self.assertEqual(git(d, "rev-parse", "HEAD").decode().strip(), head)
        self.assertEqual(repo.rec["actions"][-1]["why"], "unresolved:pre-write-read")
        self.assertFalse(os.path.lexists(E.marker_path(repo.rec["_gitdir"])), "no write marker may be left (R2-1)")
        self.assertEqual(sorted(os.listdir(repo.rec["_gitdir"])), self.gitdir_before)

    def test_unanswered_class_map_read_stops_the_write(self):
        d, head, sha, repo = self.fixture()
        self.assertEqual(self.run_write(d, repo, sha, ["config", "-z", "--type=bool"]), "no-answer")
        self.assertEqual(git(d, "rev-parse", "HEAD").decode().strip(), head)
        self.assertFalse(os.path.lexists(E.marker_path(repo.rec["_gitdir"])))

    def test_answered_unavailable_snapshot_still_writes(self):
        d, head, sha, repo = self.fixture()
        old = E.SNAPSHOT_MAX
        E.SNAPSHOT_MAX = 0  # over the bound: unavailable for an answered reason, not a refusal
        try:
            self.assertEqual(self.run_write(d, repo, sha, None), "done")
        finally:
            E.SNAPSHOT_MAX = old


class ReviewGaps(unittest.TestCase):
    """CON-537 S1 review RV1..RV3."""

    def test_rv1_last_config_value_wins(self):
        d = new_repo()
        with open(os.path.join(d, ".git", "config"), "ab") as fh:
            fh.write(b"[core]\n\tfilemode = false\n\tfilemode = true\n\tsymlinks = true\n\tsymlinks = false\n")
        self.assertEqual(E.config_class_map(runner(), repo_of(d)), (True, False))

    def test_rv2_now_ns_is_not_ahead_of_the_clock(self):
        t0 = time.time_ns()
        n = E.now_ns()
        t1 = time.time_ns()
        self.assertLessEqual(t0 - 10**9, n)
        self.assertLessEqual(n, t1 + 10**6)  # far inside the 2 s racy window: a clock ahead of the wall clock is unsafe

    def test_rv3_bound_counts_present_paths_not_added_ones(self):
        d = new_repo()
        open(os.path.join(d, "a"), "w").write("1")
        git(d, "add", "-A"); git(d, "commit", "-qm", "1")
        for n in ("n1", "n2", "n3"):
            open(os.path.join(d, n), "w").write("x")
        open(os.path.join(d, "a"), "w").write("2")
        git(d, "add", "-A"); git(d, "commit", "-qm", "2")
        sha = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "reset", "-q", "--hard", "HEAD~1")
        raw = git(d, "ls-files", "-s", "-z")
        old = E.SNAPSHOT_MAX
        E.SNAPSHOT_MAX = 1
        try:
            snap = E.snapshot_before_write(runner(), repo_of(d), raw, sha)
        finally:
            E.SNAPSHOT_MAX = old
        self.assertIsNotNone(snap)  # 4 affected, 1 present in the pre-write index
        self.assertEqual(list(snap["paths"]), [b"a"])


class VerdictNeutral(unittest.TestCase):
    """The real write path with S1 wired in: same outcome, and the parameter is optional (None = old behaviour)."""

    def test_write_settled_accepts_optional_snapshot(self):
        import inspect
        sig = inspect.signature(E.write_settled)
        self.assertIn("pre_snap", sig.parameters)
        self.assertIsNone(sig.parameters["pre_snap"].default)

    def test_snapshot_taken_next_to_pre_hidden_not_for_stage_pin(self):
        src = open(ENGINE).read()
        self.assertEqual(src.count("pre_snap.append(snapshot_before_write(r, repo,"), 1)
        i = src.index("pre_snap.append(snapshot_before_write(r, repo,")
        self.assertLess(src.index("pre_enc = encode_pre_hidden(got)"), i)
        self.assertLess(i, src.index("tok, why = begin_write(r, gitdir, op, target, pre_hidden=pre_enc)"))

    def test_snapshot_call_inside_the_work_tree_branch(self):
        lines = open(ENGINE).read().split("\n")
        a = [i for i, x in enumerate(lines) if "pre_snap.append(snapshot_before_write(r, repo," in x][0]
        b = [i for i, x in enumerate(lines) if "pre_hidden.append(decode_pre_hidden(pre_enc))" in x][0]
        self.assertEqual(a, b + 1)
        ind = lambda x: len(x) - len(x.lstrip())
        self.assertEqual(ind(lines[a]), ind(lines[b]))
        self.assertTrue(any('if op != "stage-pin"' in x for x in lines[b - 8:b]))

    def test_fast_forward_end_to_end_unchanged(self):
        d = new_repo()
        open(os.path.join(d, "a"), "w").write("1")
        git(d, "add", "-A"); git(d, "commit", "-qm", "1")
        open(os.path.join(d, "a"), "w").write("2")
        git(d, "add", "-A"); git(d, "commit", "-qm", "2")
        sha = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "reset", "-q", "--hard", "HEAD~1")
        r = runner()
        repo = repo_of(d)
        # the settle decision on a good exit-0 write: the same answer with and without a snapshot
        pre_index = git(d, "ls-files", "-s", "-z").decode()
        snap = E.snapshot_before_write(r, repo, pre_index, sha)
        self.assertIsNotNone(snap)
        head0 = git(d, "rev-parse", "HEAD").decode().strip()
        git(d, "merge", "--ff-only", sha)
        res = E.GitResult(True, 0, "", "", None)
        a = E.write_settled(r, repo, "fast-forward", sha, res, pre_index, None)
        # S2b: the table decides, and a racy file is compared with the pre-write HEAD's rendering (pre_head)
        b = E.write_settled(r, repo, "fast-forward", sha, res, pre_index, None, snap, None, head0)
        self.assertTrue(a)
        self.assertEqual(a, b)


def _cleanup():
    sc = SCRATCH
    if sc and os.path.isabs(sc) and os.path.basename(sc).startswith("con537s1."):
        for root, dirs, files in os.walk(sc):
            for dn in dirs:
                try:
                    os.chmod(os.path.join(root, dn), 0o700)
                except OSError:
                    pass
        shutil.rmtree(sc, ignore_errors=True)


if __name__ == "__main__":
    try:
        res = unittest.main(exit=False, verbosity=1).result
    finally:
        _cleanup()
    sys.exit(0 if res.wasSuccessful() else 1)
