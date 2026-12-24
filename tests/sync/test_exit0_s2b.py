#!/usr/bin/env python3
"""tests/sync/test_exit0_s2b.py -- CON-537 exit-0 verification S2b step 3: the decision table wired into write_settled.

Real git in throwaway repositories (clean git env, fresh HOME, no mocks). Every scenario takes the pre-write facts the way
write_git does (index, hidden tags, HEAD, snapshot), runs a real git write, may then play a failure (a file left at its old
content, a file cut short, a parent replaced), and asks the engine: write_settled (the verdict the sync acts on) and
exit_zero_table_verdict (which path decided). Design review cases T-D1-*, T-R3-*, T-R4-*, T-D3-* of
/mnt/DATA7TB/claude-tmp/reviews/con537_s2b_dn/report.md. Rule for every case: a failure direction is never "done".
Usage: python3 -I tests/sync/test_exit0_s2b.py     Classification: universal (section 11.4.17).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import importlib.util
import os
import shutil
import signal
import subprocess
import tempfile
import time
import types
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.environ.get("SYNC_ENGINE_PY") or os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
_spec = importlib.util.spec_from_file_location("sync_engine_s2b", ENGINE)
assert _spec is not None and _spec.loader is not None
E = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(E)
WIRED = hasattr(E, "exit_zero_table_verdict") or bool(os.environ.get("S2B_RED"))  # S2B_RED=1: run against an engine without the table (RED evidence)

SCRATCH = tempfile.mkdtemp(prefix="con537s2b.")
_HOME = os.path.join(SCRATCH, "home")
os.makedirs(_HOME)
GIT_ENV = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": _HOME, "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@e", "LC_ALL": "C"}
_n = [0]
IS_ROOT = hasattr(os, "geteuid") and os.geteuid() == 0


def git(cwd, *args, check=True, pre=None):
    p = subprocess.run(["git", *args], cwd=cwd, env=GIT_ENV, capture_output=True, preexec_fn=pre)
    if check and p.returncode:
        raise RuntimeError("git %s: %s" % (args, p.stderr.decode()))
    return p


def new_repo():
    _n[0] += 1
    d = os.path.join(SCRATCH, "r%d" % _n[0])
    os.makedirs(d)
    git(d, "init", "-q", "-b", "main")
    return d


def put(d, rel, data, mode=None):
    p = os.path.join(d, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as fh:
        fh.write(data if isinstance(data, bytes) else data.encode())
    if mode is not None:
        os.chmod(p, mode)


def commit(d, msg):
    git(d, "add", "-A")
    git(d, "commit", "-q", "-m", msg)
    return git(d, "rev-parse", "HEAD").stdout.decode().strip()


def runner():
    return E.Runner(shutil.which("git"), 30, E.time.monotonic() + 600)


def sha_of(d, ref="HEAD"):
    return git(d, "rev-parse", ref).stdout.decode().strip()


def two_commits(files1, files2, config=()):
    """A repository at commit 1 (work tree = commit 1) and the sha of commit 2; files are {path: bytes|(bytes, mode)|None}."""
    d = new_repo()
    for k, v in config:
        git(d, "config", k, v)
    for rel, v in files1.items():
        put(d, rel, *(v if isinstance(v, tuple) else (v,)))
    c1 = commit(d, "c1")
    for rel, v in files2.items():
        if v is None:
            git(d, "rm", "-q", "-f", rel)
        else:
            put(d, rel, *(v if isinstance(v, tuple) else (v,)))
    c2 = commit(d, "c2")
    git(d, "checkout", "-q", "--detach", c1)
    return d, c1, c2


# host-limit: test-fixture mtime offset of one hour into the future that makes the fixture file look newer than the checked time, not a host limit
FUTURE_S = 3600  # a pre-write stamp this far ahead of now: its age is negative, so it is racy whatever the load (F2)


def _work_files(d):
    for root, dirs, files in os.walk(d):
        dirs[:] = [x for x in dirs if x != ".git"]
        for f in files:
            yield os.path.join(root, f)


def make_racy(d):
    """Force every work-tree file (and link) to a pre-write stamp in the future: is_racy(age) is True for ever, not only
    while the fixture is fast (F2). Done before the snapshot."""
    t = time.time() + FUTURE_S
    for f in _work_files(d):
        os.utime(f, (t, t), follow_symlinks=False)


def age_out(d, margin=0.4):
    """Make every work-tree file older than the racy window by BOTH stamps: mtime set back, then wait until the newer of
    mtime and ctime (ctime cannot be set) is older than the window plus a margin (F1)."""
    past = time.time() - 60
    newest = 0.0
    for f in _work_files(d):
        os.utime(f, (past, past), follow_symlinks=False)
        st = os.lstat(f)
        newest = max(newest, st.st_ctime, st.st_mtime)
    wait = newest + E.RACY_WINDOW_NS / 1e9 + margin - time.time()
    if wait > 0:
        time.sleep(wait)


def pre_facts(d, c2, age="racy"):
    """The pre-write facts as write_git takes them. ``age`` "racy" forces every pre-write file racy, "aged" makes every one
    older than the racy window; each is ASSERTED from the snapshot's own flag, so a test cannot change class with the load."""
    if age == "racy":
        make_racy(d)
    elif age == "aged":
        age_out(d)
    r, repo = runner(), types.SimpleNamespace(abspath=d, rec={})
    pre_index = git(d, "ls-files", "-s", "-z").stdout.decode()
    head0 = sha_of(d)
    tags = []
    try:
        assert E.hidden_present_before(r, repo, tags) is not None
    except TypeError:  # the engine before step 3 does not return the tags
        tags.append({})
    snap = E.snapshot_before_write(r, repo, pre_index, c2)
    assert snap is not None
    if age in ("racy", "aged"):
        seen = [bool(sp["racy"]) for sp in snap["paths"].values() if isinstance(sp.get("leaf"), tuple)]
        assert all(x == (age == "racy") for x in seen), ("fixture is not %s" % age, seen)
    return r, repo, pre_index, head0, tags[0], snap


def drive(d, c2, write=None, after=None, age="racy"):
    """-> (write_settled bool, table verdict dict). ``write`` replaces the default 'git checkout --detach c2' (it returns
    nothing); ``after`` plays what went wrong afterwards. ``age``: see pre_facts (the pre-write class is forced and asserted)."""
    r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, age)
    if write:
        write()
    else:
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
        assert p.returncode == 0, p.stderr
    if after:
        after()
    res = E.GitResult(True, 0, "", "", None)
    back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
    recs, _clean = E.changed_tracked_records(back.out)
    if hasattr(E, "exit_zero_table_verdict"):
        table = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)
        settled = E.write_settled(r, repo, "checkout", c2, res, pre_index, None, snap, tags, head0)
    else:  # the engine before step 3: write_settled(..., pre_snap) only
        table = {"verdict": "n/a", "path": None}
        settled = E.write_settled(r, repo, "checkout", c2, res, pre_index, None, snap)
    return settled, table


def sparse_on(d, patterns):
    git(d, "config", "core.sparseCheckout", "true")
    git(d, "config", "core.sparseCheckoutCone", "false")
    os.makedirs(os.path.join(d, ".git", "info"), exist_ok=True)
    with open(os.path.join(d, ".git", "info", "sparse-checkout"), "w") as fh:
        fh.write(patterns)


@unittest.skipIf(IS_ROOT, "needs a non-root user (permission tricks)")
@unittest.skipUnless(WIRED, "table not wired")
class D3Racy(unittest.TestCase):
    """R6: a racy leaf identity. done only when the file IS the target's rendering; failed when it is the old one or a prefix."""

    def test_D3_1_plain_correct(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D3_2_plain_left_old(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        ok, t = drive(d, c2, after=lambda: put(d, "a.txt", b"one\n"))
        self.assertFalse(ok, t)

    def test_D3_3_utf16_correct_and_left_old(self):
        attrs = b"*.txt text working-tree-encoding=UTF-16LE\n"
        u = lambda t: t.encode("utf-16-le")  # the work-tree form git adds from
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": u("one\n")}, {"a.txt": u("two\n")})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)
        self.assertEqual(open(os.path.join(d, "a.txt"), "rb").read(), u("two\n"))
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": u("one\n")}, {"a.txt": u("two\n")})
        ok, t = drive(d, c2, after=lambda: put(d, "a.txt", u("one\n")))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "failed", t)  # the OLD rendering is recognised (X4)
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": u("one\n")}, {"a.txt": u("two\n")})
        ok, t = drive(d, c2, after=lambda: put(d, "a.txt", b"two\n"))  # the raw UTF-8 text: not the target's rendering
        self.assertFalse(ok, t)

    def test_D3_4_ident_correct_and_left_old(self):
        attrs = b"*.txt ident\n"
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": b"$Id$\nx\n"}, {"a.txt": b"$Id$\ny\n"})
        old = open(os.path.join(d, "a.txt"), "rb").read()
        ok, t = drive(d, c2, after=lambda: put(d, "a.txt", old))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "failed", t)
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": b"$Id$\nx\n"}, {"a.txt": b"$Id$\ny\n"})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D3_5_mode_only_change(self):
        d, c1, c2 = two_commits({"s.sh": (b"echo\n", 0o644)}, {"s.sh": (b"echo\n", 0o755)})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)
        d, c1, c2 = two_commits({"s.sh": (b"echo\n", 0o644)}, {"s.sh": (b"echo\n", 0o755)})
        ok, t = drive(d, c2, after=lambda: os.chmod(os.path.join(d, "s.sh"), 0o644))
        self.assertFalse(ok, t)  # the mode change did not happen

    def test_D3_6_cut_short_by_file_size_limit(self):
        # host-limit: test-fixture 20000 generated fixture entries, enough to exceed the tested batch or truncation threshold
        big = b"".join(b"line %06d\n" % i for i in range(20000))
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": big})

        def lim():
            import resource
            signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
            resource.setrlimit(resource.RLIMIT_FSIZE, (50000, 50000))

        def w():
            git(d, "checkout", "--quiet", "--detach", c2, check=False, pre=lim)

        ok, t = drive(d, c2, write=w)
        self.assertFalse(ok, t)
        self.assertNotEqual(t["verdict"], "done")

    def test_D3_7_eol_crlf_correct(self):
        attrs = b"*.txt text eol=crlf\n"
        d, c1, c2 = two_commits({".gitattributes": attrs, "a.txt": b"one\n"}, {"a.txt": b"two\nthree\n"})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)
        self.assertEqual(open(os.path.join(d, "a.txt"), "rb").read(), b"two\r\nthree\r\n")

    def test_D3_8_target_adds_attributes_correct(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {".gitattributes": b"*.txt text eol=crlf\n", "a.txt": b"two\n"})
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D3_9_target_adds_attributes_that_failed(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {".gitattributes": b"*.txt text eol=crlf\n", "a.txt": b"two\n"})
        ok, t = drive(d, c2, after=lambda: os.remove(os.path.join(d, ".gitattributes")))
        self.assertFalse(ok, t)

    def test_D3_10_filter_program_configured_not_run(self):
        d, c1, c2 = two_commits({".gitattributes": b"*.txt filter=x\n", "a.txt": b"one\n"}, {"a.txt": b"two\n"})
        marker = os.path.join(SCRATCH, "marker_%d" % _n[0])
        # the real write runs without the driver (it is not configured yet); then the driver appears, as a user may add it
        ok, t = drive(d, c2, after=lambda: git(d, "config", "filter.x.smudge", "touch %s; cat" % marker))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled")
        self.assertFalse(os.path.exists(marker), "the verification ran a configured filter program")

    def _symlink_repo(self):
        d = new_repo()
        put(d, "k", b"k\n")
        c1 = commit(d, "c1")
        os.symlink("kkkk", os.path.join(d, "l"))
        c2 = commit(d, "c2")
        git(d, "checkout", "-q", "--detach", c1)
        return d, c2

    def test_D3_11_symlink_target(self):
        d, c2 = self._symlink_repo()
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)
        d, c2 = self._symlink_repo()
        ok, t = drive(d, c2, after=lambda: (os.remove(os.path.join(d, "l")), put(d, "l", b"k")))
        self.assertFalse(ok, t)  # a regular file where a symlink belongs

    def test_D3_11b_symlinks_false_target_is_a_file(self):
        d, c2 = self._symlink_repo()
        git(d, "config", "core.symlinks", "false")
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D3_11c_symlinks_false_cut_short_file_is_failed(self):
        d, c2 = self._symlink_repo()
        git(d, "config", "core.symlinks", "false")
        ok, t = drive(d, c2, after=lambda: put(d, "l", b"kk"))  # a strict prefix of the link text git writes as a file
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "failed", t)

    def test_D3_11d_symlinks_false_racy_file_becomes_a_link_entry(self):
        # c1: a regular file, c2: a symlink entry at the same path; with core.symlinks false git writes the link text as a file
        d = new_repo()
        git(d, "config", "core.symlinks", "false")
        put(d, "l", b"old\n")
        c1 = commit(d, "c1")
        git(d, "rm", "-q", "-f", "l")
        blob = subprocess.run(["git", "hash-object", "-w", "--stdin"], cwd=d, env=GIT_ENV, input=b"kkkk", capture_output=True).stdout.decode().strip()
        git(d, "update-index", "--add", "--cacheinfo", "120000,%s,l" % blob)
        git(d, "commit", "-q", "-m", "c2")
        c2 = sha_of(d)
        git(d, "checkout", "-q", "--detach", c1)
        ok, t = drive(d, c2)
        self.assertEqual(open(os.path.join(d, "l"), "rb").read(), b"kkkk")
        self.assertTrue(ok, t)

    def test_D3_19_uncommitted_edit_of_a_tracked_attribute_file_does_not_change_the_rendering(self):
        # git checkout reads the INDEX attributes, so a work-tree edit of .gitattributes must not change what is expected (M8)
        d, c1, c2 = two_commits({".gitattributes": b"# none\n", "a.txt": b"one\n"}, {"a.txt": b"two\n"})
        put(d, ".gitattributes", b"*.txt text eol=crlf\n")
        ok, t = drive(d, c2)
        self.assertEqual(open(os.path.join(d, "a.txt"), "rb").read(), b"two\n")
        self.assertTrue(ok, t)

    def test_D3_20_unreadable_file_is_unsettled_not_failed(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        ok, t = drive(d, c2, after=lambda: os.chmod(os.path.join(d, "a.txt"), 0))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)  # M11: the read status is honoured

    def test_D3_21_table_without_a_snapshot_is_unsettled(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2)
        git(d, "checkout", "-q", "--detach", c2)
        self.assertEqual(E.exit_zero_table_verdict(r, repo, c2, [], pre_index, None, tags, head0)["verdict"], "unsettled")
        self.assertEqual(E.exit_zero_table_verdict(r, repo, c2, [], None, snap, tags, head0)["verdict"], "unsettled")

    def test_D3_22_missing_parent_without_any_hidden_tag_is_unsettled(self):
        # a created directory that git could not make: Q is missing and nothing hides the path (X6)
        d, c1, c2 = two_commits({"k.txt": b"k\n"}, {"n/f.txt": b"new\n"})
        ok, t = drive(d, c2, write=lambda: (os.chmod(d, 0o555), git(d, "checkout", "--quiet", "--detach", c2, check=False),
                                           os.chmod(d, 0o755)) and None)
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)

    def test_D3_23_racy_change_of_a_tracked_attribute_file_is_unsettled_stated_limit_F4(self):
        # F3/F4 (round-2 review): attr_chain('.gitattributes') includes the file itself, whose own verdict is still pending
        # when attr_done is built, so a correct racy update of a tracked .gitattributes is refused (unsettled): a false
        # refusal in the SAFE direction, tracked as CON-PENDING-CON537-S2B-F4. This pins today's behaviour (and kills X1).
        d, c1, c2 = two_commits({".gitattributes": b"# one\n", "a.txt": b"one\n"}, {".gitattributes": b"# two\n", "a.txt": b"two\n"})
        ok, t = drive(d, c2)
        self.assertEqual(open(os.path.join(d, ".gitattributes"), "rb").read(), b"# two\n")  # git did write it
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)

    def test_D3_12_unreliable_shapes_never_compare(self):
        o = {"P": "f", "T": "f", "W": "f", "Q": "real", "I": "unreliable", "H": "normal", "X": "none", "C": "no", "G": "fail", "K": "none",
             "sub": "racy", "conv": False, "cmap": (True, True), "in_a": True}
        self.assertEqual(sorted(set(E.EXIT0_DIMS) - set(o)), [])  # M-4: a missing engine dimension would make every assertion below vacuous
        self.assertEqual(E.exit0_path_verdict(o), "compare-pre")
        for k, v in (("sub", "nots"), ("sub", "over"), ("conv", True), ("conv", None), ("T", "g"), ("W", "absent"),
                     ("W", "d"), ("T", "absent")):
            p = dict(o)
            p[k] = v
            self.assertNotEqual(E.exit0_path_verdict(p), "compare-pre", (k, v))

    def test_D3_13_parent_replaced_by_symlink(self):
        d, c1, c2 = two_commits({"a/b.txt": b"one\n"}, {"a/b.txt": b"two\n"})
        moved = os.path.join(SCRATCH, "moved_%d" % _n[0])

        def swap():
            shutil.move(os.path.join(d, "a"), moved)
            os.symlink(moved, os.path.join(d, "a"))

        ok, t = drive(d, c2, after=swap)
        self.assertFalse(ok, t)
        self.assertNotEqual(E.fs_read_walked(os.fsencode(d), b"a/b.txt", 1 << 20)[0], "ok")

    def test_D3_14_budget_exhausted_is_unsettled(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2)
        git(d, "checkout", "-q", "--detach", c2)
        ctx = E.Exit0Ctx(r, repo)
        pm = E.index_blob_map(E.raw_text(pre_index)[0])
        tm = E.tree_entries(E.read_target_tree(r, repo, c2), gitlinks=True)
        o = {"W": "f", "T": "f", "P": "f"}
        args = (ctx, os.fsencode(d), b"a.txt", o, pm[b"a.txt"], tm[b"a.txt"], head0, c2)
        self.assertEqual(E.compare_pre_verdict(*args, [E.BLOB_COMPARE_MAX], {}), "done")
        self.assertEqual(E.compare_pre_verdict(*args, [1], {}), "unsettled")

    def test_D3_15_mode_x_with_content_then_chmod(self):
        d, c1, c2 = two_commits({"s.sh": (b"a\n", 0o644)}, {"s.sh": (b"b\n", 0o755)})
        ok, t = drive(d, c2, after=lambda: os.chmod(os.path.join(d, "s.sh"), 0o644))
        self.assertFalse(ok, t)

    def test_D3_16_concurrent_writer_pinned(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        ok, t = drive(d, c2, after=lambda: put(d, "a.txt", b"two\nmore by someone\n"))
        self.assertFalse(ok, t)

    def test_D3_17_an_untracked_attribute_file_in_the_chain_is_unsettled(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n"}, {"a.txt": b"two\n"})
        ok, t = drive(d, c2, after=lambda: put(d, ".gitattributes", b"*.txt text eol=crlf\n"))
        self.assertFalse(ok, t)

    def test_D3_18_another_file_done_does_not_hide_a_left_old_file(self):
        d, c1, c2 = two_commits({"a.txt": b"one\n", "b.txt": b"x\n"}, {"a.txt": b"two\n", "b.txt": b"y\n"})
        ok, t = drive(d, c2, after=lambda: put(d, "b.txt", b"x\n"))
        self.assertFalse(ok, t)


class _NoTree(E.Runner if hasattr(E, "Runner") else object):
    """A runner that answers every read except 'git ls-tree' (F6/R7: the final tree read gets no answer)."""

    def run(self, cwd, args, **kw):
        if args and args[0] == "ls-tree":
            return E.GitResult(False, 128, "", "", "stub: no answer")
        return super().run(cwd, args, **kw)


@unittest.skipIf(IS_ROOT, "needs a non-root user (permission tricks)")
@unittest.skipUnless(WIRED, "table not wired")
class D3Aged(unittest.TestCase):
    """F1: the usual production case, every pre-write file OLDER than the racy window (asserted from the snapshot, drive age
    "aged"). A real exit-0 'git checkout' that could not replace the file ('unable to unlink old', read-only parent) leaves
    the OLD file in place: never done, whatever the load. Each case also runs once with the pre-write files forced racy."""

    CASES = {
        "modify": ({"a/x.txt": b"one\n", "k": b"k\n"}, {"a/x.txt": b"two\n"}),
        "mode": ({"a/s.sh": (b"e\n", 0o644), "k": b"k\n"}, {"a/s.sh": (b"e\n", 0o755)}),
        "delete": ({"a/x.txt": b"one\n", "k": b"k\n"}, {"a/x.txt": None}),
        "type": ({"a/x.txt": b"one\n", "k": b"k\n"}, "symlink"),
    }

    def build(self, name):
        f1, f2 = self.CASES[name]
        if f2 != "symlink":
            return two_commits(f1, f2)
        d = new_repo()
        put(d, "a/x.txt", b"one\n")
        put(d, "k", b"k\n")
        c1 = commit(d, "c1")
        os.remove(os.path.join(d, "a", "x.txt"))
        os.symlink("elsewhere", os.path.join(d, "a", "x.txt"))
        c2 = commit(d, "c2")
        git(d, "checkout", "-q", "--detach", c1)
        return d, c1, c2

    def ro_write(self, d, c2):
        a = os.path.join(d, "a")

        def w():
            os.chmod(a, 0o555)
            try:
                p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
            finally:
                os.chmod(a, 0o755)
            self.assertEqual(p.returncode, 0, p.stderr)  # the premise: git says exit 0 while the old file stays
            self.assertIn(b"unable to unlink", p.stderr)

        return w

    def test_F1_old_file_left_in_place_after_exit_0_is_never_done(self):
        for age in ("aged", "racy"):
            for name in self.CASES:
                with self.subTest(age=age, case=name):
                    d, c1, c2 = self.build(name)
                    ok, t = drive(d, c2, write=self.ro_write(d, c2), age=age)
                    self.assertFalse(ok, t)
                    self.assertNotEqual(t["verdict"], "done", t)
                    if age == "aged":
                        self.assertEqual(t["verdict"], "failed", t)  # the identity is the same: the old file is still there

    def test_F1_control_the_same_updates_written_correctly_are_done(self):
        for age in ("aged", "racy"):
            for name in self.CASES:
                with self.subTest(age=age, case=name):
                    d, c1, c2 = self.build(name)
                    ok, t = drive(d, c2, age=age)
                    if (age, name) == ("racy", "type"):
                        self.assertEqual(t["verdict"], "unsettled", t)  # stated limit: a racy file-to-link change cannot be compared (safe refusal)
                    else:
                        self.assertTrue(ok, t)

    def test_F5_raw_blob_left_in_place_is_failed_not_done(self):
        # R15: eol=crlf; the pre-write file holds the RAW blob (LF, not the CRLF rendering; git sees it as unmodified),
        # racy, and the write cannot replace it (read-only parent, exit 0). Not the target's rendering and not the
        # pre-write rendering: only the raw blob compare (compare_pre_verdict) tells the old file from a user edit.
        attrs = b"*.txt text eol=crlf\n"
        d, c1, c2 = two_commits({".gitattributes": attrs, "a/x.txt": b"one\n", "k": b"k\n"},
                                {"a/x.txt": b"two\n"})
        put(d, "a/x.txt", b"one\n")
        git(d, "add", "a/x.txt")  # the index now records the raw file's stat: git treats it as unchanged (premise below)
        self.assertEqual(git(d, "status", "--porcelain").stdout, b"")
        ok, t = drive(d, c2, write=self.ro_write(d, c2), age="racy")
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "failed", t)
        self.assertEqual(open(os.path.join(d, "a", "x.txt"), "rb").read(), b"one\n")

    def test_F6_unanswered_target_tree_read_is_not_done(self):
        # R7: the table cannot decide without the target tree; no answer must never read as done
        for age in ("aged", "racy"):
            d, c1, c2 = self.build("modify")
            r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, age)
            git(d, "checkout", "-q", "--detach", c2)
            back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
            recs, _ = E.changed_tracked_records(back.out)
            stub = _NoTree(shutil.which("git"), 30, time.monotonic() + 600)
            t = E.exit_zero_table_verdict(stub, repo, c2, recs, pre_index, snap, tags, head0)
            self.assertEqual(t["verdict"], "unsettled", (age, t))
            self.assertTrue(E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)["verdict"] == "done")


@unittest.skipIf(IS_ROOT, "needs a non-root user")
@unittest.skipUnless(WIRED, "table not wired")
class D1Sparse(unittest.TestCase):
    def sparse_repo(self, files1, files2, patterns):
        d, c1, c2 = two_commits(files1, files2)
        sparse_on(d, patterns)
        git(d, "read-tree", "-mu", "HEAD")
        return d, c2

    def test_D1_1_out_of_cone_modify_missing_parent_is_done(self):
        d, c2 = self.sparse_repo({"a/in.txt": b"1\n", "b/out.txt": b"1\n"}, {"b/out.txt": b"2\n"}, "/a/\n")
        self.assertFalse(os.path.exists(os.path.join(d, "b")))
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D1_2_out_of_cone_add_is_done(self):
        d, c2 = self.sparse_repo({"a/in.txt": b"1\n"}, {"b/new/f.txt": b"2\n"}, "/a/\n")
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D1_3_non_sparse_hand_skip_worktree_with_missing_parent_is_done(self):
        # CON-537 rev 3: Q=missing follows EQ-1; the hand bit survives (K=hidden) and the path is absent: R5h compare-strict
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "k.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        shutil.rmtree(os.path.join(d, "a"))
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_D1_4_pre_tag_not_S_and_in_index_stays_unsettled(self):
        d, c2 = self.sparse_repo({"a/in.txt": b"1\n", "b/out.txt": b"1\n"}, {"b/out.txt": b"2\n"}, "/a/\n")
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2)
        git(d, "checkout", "-q", "--detach", c2)
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _ = E.changed_tracked_records(back.out)
        for tag in (b"H", b"s", b"?"):
            t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, {b"b/out.txt": tag}, head0)
            self.assertEqual(t["verdict"], "unsettled", tag)
        t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, {b"b/out.txt": b"S"}, head0)
        self.assertEqual(t["verdict"], "done")

    def test_D1_5_parent_exists_after_the_write_is_unsettled(self):
        d, c2 = self.sparse_repo({"a/in.txt": b"1\n", "b/out.txt": b"1\n"}, {"b/out.txt": b"2\n"}, "/a/\n")
        ok, t = drive(d, c2, after=lambda: os.makedirs(os.path.join(d, "b")))
        self.assertFalse(ok, t)

    def test_D1_6_in_cone_file_left_old_is_not_done(self):
        d, c2 = self.sparse_repo({"a/in.txt": b"1\n", "k.txt": b"k\n"}, {"a/in.txt": b"2\n"}, "/a/\n")
        ok, t = drive(d, c2, after=lambda: put(d, "a/in.txt", b"1\n"))
        self.assertFalse(ok, t)

    def test_D1_7_no_pattern_file_is_not_sparse(self):
        # core.sparseCheckout true, no info/sparse-checkout: git keeps the hand-set bit and WRITES the path
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "k.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        git(d, "config", "core.sparseCheckout", "true")
        shutil.rmtree(os.path.join(d, "a"))
        ok, t = drive(d, c2)
        # git rewrote the path and recreated its parent; the bit was cleared (K=none), so R5b judges it (rev 3: done)
        self.assertEqual(t["verdict"], "done", t)
        self.assertEqual(open(os.path.join(d, "a", "in.txt"), "rb").read(), b"2\n")
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "k.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        git(d, "config", "core.sparseCheckout", "true")
        shutil.rmtree(os.path.join(d, "a"))
        ok, t = drive(d, c2, after=lambda: shutil.rmtree(os.path.join(d, "a")))  # written, then gone: never 'hidden'
        self.assertFalse(ok, t)

    def test_D1_8_empty_pattern_file_is_in_force_everything_hidden_is_done(self):
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "k.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        sparse_on(d, "")
        shutil.rmtree(os.path.join(d, "a"))
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)  # git loaded an empty list: it keeps the path out of the work tree, as it did here


def drive_op(d, c2, op, age="racy"):
    """Like drive, but the write is a checkout or a fast-forward merge (the two operations the sync runs on a work tree)."""
    r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, age)
    if op == "merge":
        git(d, "checkout", "-q", "-B", "ffb", head0)
        p = git(d, "merge", "--quiet", "--ff-only", c2, check=False)
    else:
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
    assert p.returncode == 0, p.stderr
    res = E.GitResult(True, 0, "", "", None)
    back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
    recs, _clean = E.changed_tracked_records(back.out)
    table = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)
    return E.write_settled(r, repo, op, c2, res, pre_index, None, snap, tags, head0), table


@unittest.skipIf(IS_ROOT, "needs a non-root user")
@unittest.skipUnless(WIRED, "table not wired")
class WH1SparseClass(unittest.TestCase):
    """CON-537 whole-range review WH-1 (class: a CORRECT write reported failed). Non-cone patterns '/*' and '!/sp/': sp/ is
    outside the cone, never on disk. Every kind of change the target makes below sp/ is a correct write (done), for both
    operations, racy and aged leaves. The removal (T=absent, Q=missing) was reported failed before D1 covered T=absent."""

    SCEN = {
        "remove": ({"sp/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/a.txt": None}),
        "remove_all_below": ({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None}),
        "remove_nested": ({"sp/d/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/d/a.txt": None}),
        "modify": ({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": b"A\n"}),
        "add": ({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/n.txt": b"n\n"}),
        "mode": ({"sp/a.sh": (b"x\n", 0o644), "k.txt": b"k\n"}, {"sp/a.sh": (b"x\n", 0o755)}),
        "add_exec": ({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/n.sh": (b"x\n", 0o755)}),
        "remove_exec": ({"sp/a.sh": (b"x\n", 0o755), "k.txt": b"k\n"}, {"sp/a.sh": None}),
    }

    def build(self, name):
        f1, f2 = self.SCEN[name]
        d, c1, c2 = two_commits(f1, f2)
        sparse_on(d, "/*\n!/sp/\n")
        git(d, "read-tree", "-mu", "HEAD")
        self.assertFalse(os.path.exists(os.path.join(d, "sp")), "sp/ must be outside the cone")
        return d, c2

    def test_WH1_every_out_of_cone_change_is_done_for_both_operations(self):
        for name in sorted(self.SCEN):
            for op in ("checkout", "merge"):
                for age in ("racy", "aged"):
                    with self.subTest(scenario=name, op=op, age=age):
                        d, c2 = self.build(name)
                        ok, t = drive_op(d, c2, op, age)
                        self.assertTrue(ok, (name, op, age, t))
                        self.assertFalse(os.path.exists(os.path.join(d, "sp", "a.txt")) and name.startswith("remove"), name)

    def test_WH1_removal_under_a_user_deleted_directory_is_done(self):
        # same class, no sparse checkout: the user deleted the directory before the write, the target removes its file.
        # Nothing to unlink; main and the v2 base report done. Any pre-write tag (the leaf is simply absent).
        for sib in (False, True):
            for op in ("checkout", "merge"):
                for age in ("racy", "aged"):
                    with self.subTest(sibling=sib, op=op, age=age):
                        f1 = {"a/x.txt": b"1\n", "k.txt": b"k\n"}
                        if sib:
                            f1["a/y.txt"] = b"2\n"
                        d, c1, c2 = two_commits(f1, {"a/x.txt": None})
                        shutil.rmtree(os.path.join(d, "a"))
                        ok, t = drive_op(d, c2, op, age)
                        self.assertTrue(ok, t)

    def test_WH1_removal_left_old_is_still_failed(self):
        # golden-FALSE of the fix: the file the write had to remove is still there (W=f): never done
        d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None})
        ok, t = drive(d, c2, after=lambda: put(d, "a/x.txt", b"1\n"))
        self.assertFalse(ok, t)

    def test_WH1_sparse_removal_under_a_dir_the_target_turns_into_a_file_is_done(self):
        # sp/ out of cone (never on disk); the target removes sp/a.txt and adds a FILE sp (in the cone: written).
        # sp/a.txt is blocked by the new file, which the target put there (C=yes): done for both operations, racy and aged.
        for op in ("checkout", "merge"):
            for age in ("racy", "aged"):
                with self.subTest(op=op, age=age):
                    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp": b"now a file\n"})
                    sparse_on(d, "/*\n!/sp/\n")
                    git(d, "read-tree", "-mu", "HEAD")
                    ok, t = drive_op(d, c2, op, age)
                    self.assertTrue(ok, t)

    def test_WH1_blocked_by_a_file_the_target_did_not_put_there_is_not_done(self):
        # golden-FALSE: sp/ out of cone, the target only removes sp/a.txt; a FILE sp appears from outside (C=no): unsettled
        d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None})
        sparse_on(d, "/*\n!/sp/\n")
        git(d, "read-tree", "-mu", "HEAD")
        ok, t = drive(d, c2, after=lambda: put(d, "sp", b"someone's file\n"))
        self.assertFalse(ok, t)

    def test_WH1R_removal_whose_parent_the_write_itself_creates_is_done(self):
        # CON-537 whole-range review round 2, WH-1R (class: a CORRECT write reported failed). The write creates the parent
        # (the target adds a file in the same directory) while it removes a path that was never on disk; HEAD is at the
        # target and git status is empty, so the write is correct: done, both operations, racy and aged. This replaces the
        # round-1 test that asserted "not done" for a parent that exists after the write: that expectation was wrong.
        for op in ("checkout", "merge"):
            for age in ("racy", "aged"):
                with self.subTest(shape="sparse", op=op, age=age):
                    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"keep\n"})
                    sparse_on(d, "/*\n!/sp/\n/sp/keep.txt\n")
                    git(d, "read-tree", "-mu", "HEAD")
                    self.assertFalse(os.path.exists(os.path.join(d, "sp")), "sp/ must be missing before the write")
                    ok, t = drive_op(d, c2, op, age)
                    self.assertTrue(ok, t)
                    self.assertTrue(os.path.exists(os.path.join(d, "sp", "keep.txt")))
                with self.subTest(shape="nonsparse", op=op, age=age):
                    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"2\n"})
                    shutil.rmtree(os.path.join(d, "a"))
                    ok, t = drive_op(d, c2, op, age)
                    self.assertTrue(ok, t)
                    self.assertTrue(os.path.exists(os.path.join(d, "a", "y.txt")))

    def test_WH1R_golden_false_old_file_left_in_the_parent_the_write_created_is_not_done(self):
        # golden-FALSE: the parent exists after the write and the file the write had to remove is back in it (W=f)
        d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"2\n"})
        shutil.rmtree(os.path.join(d, "a"))
        ok, t = drive(d, c2, after=lambda: put(d, "a/x.txt", b"1\n"))
        self.assertFalse(ok, t)

    def test_WH1R_golden_false_removal_mapping_needs_the_pre_write_chain_missing(self):
        # reviewer mutant A2 (the removal mapping for any pre-write Q): the pre-write chain was UNREADABLE (a/ mode 000), so
        # nothing is known about a/b/x.txt before the write; afterwards the directory is gone. The table must NOT say done.
        d, c1, c2 = two_commits({"a/b/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/b/x.txt": None})
        os.chmod(os.path.join(d, "a"), 0)
        try:
            r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "racy")
        finally:
            os.chmod(os.path.join(d, "a"), 0o755)
        self.assertEqual(snap["paths"][b"a/b/x.txt"]["q"], "unreadable")
        git(d, "checkout", "-q", "--detach", c2, check=False)
        shutil.rmtree(os.path.join(d, "a"), ignore_errors=True)
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _ = E.changed_tracked_records(back.out)
        t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)
        self.assertNotEqual(t["verdict"], "done", t)

    def test_WH1R_golden_false_blocked_mapping_needs_the_pre_write_chain_missing(self):
        # reviewer mutant A5 (the blocked mapping for any pre-write Q when C=yes): the user replaced the directory d/ by a FILE
        # d before the write (pre-write chain: a non-directory), the target removes d/x.txt and adds a file d, and a forced
        # write puts the target's file there. Ground truth (round 3, finding T-1): a plain checkout refuses (rc 1, 'untracked
        # file would be overwritten'); after 'checkout -f' (rc 0) the blocker IS the target's file and the write is correct.
        # This test therefore pins a FAIL-CLOSED DESIGN CHOICE, not a truth: the blocked mapping needs the pre-write chain
        # to be missing, because a pre-write non-directory chain is something nobody told the engine the write replaced; the
        # table keeps it unsettled (R0b).
        d, c1, c2 = two_commits({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None, "d": b"now a file\n"})
        shutil.rmtree(os.path.join(d, "d"))
        put(d, "d", b"the user's own file\n")
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "racy")
        self.assertEqual(snap["paths"][b"d/x.txt"]["q"], "nondir")
        git(d, "checkout", "-q", "-f", "--detach", c2)
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _ = E.changed_tracked_records(back.out)
        t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)
        self.assertNotEqual(t["verdict"], "done", t)

    def test_WH1R2_a_file_the_write_turns_into_a_directory_with_a_missing_pre_write_chain_is_done(self):
        # CON-537 whole-range review round 3, WH-1R2 (class: a CORRECT write reported failed). Non-cone sparse checkout: the
        # out-of-cone FILE sp/x.txt was never on disk (the pre-write chain is missing); the target turns it into a DIRECTORY
        # that holds the in-cone file sp/x.txt/in.txt. git exits 0, HEAD is at the target, git status is empty: the write is
        # correct (main reports done). The leaf is a directory the write created, which cannot be old file content: done, both
        # operations, racy and aged.
        for op in ("checkout", "merge"):
            for age in ("racy", "aged"):
                with self.subTest(shape="sparse", op=op, age=age):
                    d, c1, c2 = two_commits({"sp/x.txt": b"x\n", "k.txt": b"k\n"}, {"sp/x.txt": None, "sp/x.txt/in.txt": b"i\n"})
                    sparse_on(d, "/*\n!/sp/\n/sp/x.txt/in.txt\n")
                    git(d, "read-tree", "-mu", "HEAD")
                    self.assertFalse(os.path.exists(os.path.join(d, "sp")), "sp/ must be missing before the write")
                    ok, t = drive_op(d, c2, op, age)
                    self.assertTrue(ok, t)
                    self.assertTrue(os.path.isfile(os.path.join(d, "sp", "x.txt", "in.txt")))
                with self.subTest(shape="userdeleted", op=op, age=age):
                    d, c1, c2 = two_commits({"a/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/x.txt/in.txt": b"i\n"})
                    shutil.rmtree(os.path.join(d, "a"))
                    ok, t = drive_op(d, c2, op, age)
                    self.assertTrue(ok, t)
                    self.assertTrue(os.path.isfile(os.path.join(d, "a", "x.txt", "in.txt")))

    def test_WH1R2_pin_a_pre_write_symlink_or_nondir_chain_with_the_path_absent_after_is_done_by_row_R2a(self):
        # Pin for reviewer mutant V5 (the removal mapping also for a pre-write Q of symlink or nondir): ARGUED EQUIVALENT. For
        # W=absent and T=absent the table row R2a ignores Q (only R0a, Q=unreadable, reads it), and Q=symlink / nondir are
        # inside the domain, so mapping them to real changes no verdict. This test pins the answer itself: the user put a
        # symlink (or a file) where the parent directory d/ was, the target removes d/x.txt, a forced write leaves the path
        # absent -> done by R2a, whatever the mapping does. If R2a ever starts reading Q, this test and the mutant list are the
        # place that must be revisited.
        for kind in ("symlink", "nondir"):
            with self.subTest(kind=kind):
                d, c1, c2 = two_commits({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None})
                shutil.rmtree(os.path.join(d, "d"))
                if kind == "symlink":
                    outside = os.path.join(d, ".git", "outside_dir")
                    os.makedirs(outside)
                    os.symlink(outside, os.path.join(d, "d"))
                else:
                    put(d, "d", b"the user's own file\n")
                r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "racy")
                self.assertIn(snap["paths"][b"d/x.txt"]["q"], ("symlink", "nondir"))
                git(d, "checkout", "-q", "-f", "--detach", c2, check=False)
                if os.path.lexists(os.path.join(d, "d")):
                    os.remove(os.path.join(d, "d"))
                back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
                recs, _ = E.changed_tracked_records(back.out)
                t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0)
                self.assertEqual(t["verdict"], "done", t)

    def test_WH1R2_pin_a_foreign_directory_put_at_the_removed_path_after_the_write_is_done(self):
        # The stated side effect of the W=d mapping, decided in round 3 and pinned here so that it is never silent: after a write
        # that removed sp/a.txt, someone creates a DIRECTORY sp/a.txt (with a file in it). The old file is not at that path (a
        # directory cannot be it), the write did what the target asked, so the removal is done; the same is already true for a
        # real pre-write chain through row R2b. A FILE or a LINK at that path is NOT done (the golden-FALSE test below).
        d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"keep\n"})
        sparse_on(d, "/*\n!/sp/\n/sp/keep.txt\n")
        git(d, "read-tree", "-mu", "HEAD")
        ok, t = drive(d, c2, after=lambda: put(d, "sp/a.txt/foreign.txt", b"f\n"))
        self.assertTrue(ok, t)

    def test_WH1R2_golden_false_a_symlink_or_file_at_the_removed_path_is_not_done(self):
        # golden-FALSE (mutant V1 class): the removal path sp/a.txt must be absent; a file or a symlink put there after the
        # write (W=f / W=l) is never done, whatever the mapping for a directory leaf.
        for kind in ("file", "symlink"):
            with self.subTest(kind=kind):
                d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"keep\n"})
                sparse_on(d, "/*\n!/sp/\n/sp/keep.txt\n")
                git(d, "read-tree", "-mu", "HEAD")

                def after(kind=kind, d=d):
                    if kind == "file":
                        put(d, "sp/a.txt", b"a\n")
                    else:
                        os.symlink("keep.txt", os.path.join(d, "sp", "a.txt"))

                ok, t = drive(d, c2, after=after)
                self.assertFalse(ok, t)


@unittest.skipIf(IS_ROOT, "needs a non-root user")
@unittest.skipUnless(WIRED, "table not wired")
class WholeRangeReviewPins(unittest.TestCase):
    """CON-537 whole-range review WH-5 / WH-6: the golden-FALSE tests the reviewer's survivors W7, W8, W21 and W22 showed
    were missing. W7: C counts only a symlink ancestor; W8: the blocking ancestor is the grandparent; W21: layer 2 compares
    although a conversion is configured; W22: an unknown status record reads as 'none'."""

    SHAPES = {  # name: (files before, files after, what the target puts where the directory was)
        "dir_to_file": ({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None, "d": b"now a file\n"}, "file"),
        "nested_dir_to_file": ({"d/e/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/e/x.txt": None, "d": b"now a file\n"}, "file"),
        "dir_to_symlink": ({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None, "d": (b"k.txt",)}, "link"),
        "nested_dir_to_symlink": ({"d/e/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/e/x.txt": None, "d": (b"k.txt",)}, "link"),
    }

    def build(self, name):
        f1, f2, kind = self.SHAPES[name]
        f2 = dict(f2)
        d = new_repo()
        for rel, v in f1.items():
            put(d, rel, v)
        c1 = commit(d, "c1")
        for rel, v in f2.items():
            if v is None:
                git(d, "rm", "-q", "-f", rel)
            elif isinstance(v, tuple):
                shutil.rmtree(os.path.join(d, rel), ignore_errors=True)
                os.symlink(v[0].decode(), os.path.join(d, rel))
            else:
                shutil.rmtree(os.path.join(d, rel), ignore_errors=True)
                put(d, rel, v)
        c2 = commit(d, "c2")
        git(d, "checkout", "-q", "--detach", c1)
        return d, c2, kind

    def test_W7_W8_target_turns_a_directory_into_a_file_or_a_symlink_is_done(self):
        for name in sorted(self.SHAPES):
            for op in ("checkout", "merge"):
                for age in ("racy", "aged"):
                    with self.subTest(shape=name, op=op, age=age):
                        d, c2, kind = self.build(name)
                        ok, t = drive_op(d, c2, op, age)
                        self.assertTrue(ok, t)
                        got = os.path.islink(os.path.join(d, "d")) if kind == "link" else os.path.isfile(os.path.join(d, "d"))
                        self.assertTrue(got, name)

    def test_W7_W8_blocker_not_put_there_by_the_target_is_not_done(self):
        # golden-FALSE: the target only removes d/x.txt; a file (or a link) at d comes from someone else: C=no, never done
        for kind in ("file", "link"):
            with self.subTest(kind=kind):
                d, c1, c2 = two_commits({"d/x.txt": b"x\n", "d/y.txt": b"y\n", "k.txt": b"k\n"}, {"d/x.txt": None})

                def swap():
                    shutil.rmtree(os.path.join(d, "d"))
                    if kind == "file":
                        put(d, "d", b"someone's file\n")
                    else:
                        os.symlink("k.txt", os.path.join(d, "d"))

                ok, t = drive(d, c2, after=swap)
                self.assertFalse(ok, t)

    def test_W21_a_configured_conversion_makes_layer_2_undecidable(self):
        # aged leaf, status ' M', the file is neither the target's blob nor a prefix of it: with a conversion configured
        # (core.autocrlf) the compare cannot judge the bytes, so never done
        d, c1, c2 = two_commits({"a.txt": b"one\n", "k.txt": b"k\n"}, {"a.txt": b"two\n"}, config=(("core.autocrlf", "true"),))
        ok, t = drive(d, c2, age="aged", after=lambda: put(d, "a.txt", b"someone else's text\n"))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)

    def test_W22_a_status_record_outside_the_known_set_is_not_done(self):
        # a correct write, then the user stages a different content: the record is "M " / "MM", not one a write leaves
        for stage in ("staged", "staged_then_edited"):
            with self.subTest(stage=stage):
                d, c1, c2 = two_commits({"a.txt": b"one\n", "k.txt": b"k\n"}, {"a.txt": b"two\n"})

                def after():
                    put(d, "a.txt", b"staged text\n")
                    git(d, "add", "a.txt")
                    if stage == "staged_then_edited":
                        put(d, "a.txt", b"edited again\n")

                ok, t = drive(d, c2, age="aged", after=after)
                self.assertFalse(ok, t)
                self.assertEqual(t["verdict"], "unsettled", t)


@unittest.skipIf(IS_ROOT, "needs a non-root user")
@unittest.skipUnless(WIRED, "table not wired")
class R3R4(unittest.TestCase):
    def failing_write(self, d, c2, parent):
        def w():
            os.chmod(os.path.join(d, parent), 0o555)
            try:
                p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
            finally:
                os.chmod(os.path.join(d, parent), 0o755)
            self.assertIn(b"unable to create file", p.stderr)

        return w

    def test_R3_hand_S_in_pattern_file_gone_failed_create(self):
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "keep.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        sparse_on(d, "/*\n")
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        os.remove(os.path.join(d, "a", "in.txt"))
        ok, t = drive(d, c2, write=self.failing_write(d, c2, "a"))
        self.assertFalse(ok, t)

    def test_R3_non_sparse_hand_S_file_gone_failed_create(self):
        d, c1, c2 = two_commits({"a/in.txt": b"1\n", "keep.txt": b"k\n"}, {"a/in.txt": b"2\n"})
        git(d, "update-index", "--skip-worktree", "a/in.txt")
        os.remove(os.path.join(d, "a", "in.txt"))
        ok, t = drive(d, c2, write=self.failing_write(d, c2, "a"))
        self.assertFalse(ok, t)

    def _gitlink_repo(self):
        d = new_repo()
        put(d, "s", b"file\n")
        put(d, "keep/x.txt", b"k\n")
        c1 = commit(d, "c1")
        git(d, "rm", "-q", "--cached", "s")
        os.remove(os.path.join(d, "s"))
        git(d, "update-index", "--add", "--cacheinfo", "160000,%s,s" % c1)
        git(d, "commit", "-q", "-m", "c2")
        c2 = sha_of(d)
        git(d, "checkout", "-q", "--detach", c1)
        return d, c2

    def test_R4_gitlink_out_of_cone_done(self):
        d, c2 = self._gitlink_repo()
        sparse_on(d, "/keep/\n")
        git(d, "read-tree", "-mu", "HEAD")
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)

    def test_R4_gitlink_non_sparse_hand_S(self):
        d, c2 = self._gitlink_repo()
        git(d, "update-index", "--skip-worktree", "s")
        os.remove(os.path.join(d, "s"))
        ok, t = drive(d, c2)
        self.assertTrue(ok, t)  # git made the empty directory a gitlink is checked out as
        d, c2 = self._gitlink_repo()
        git(d, "update-index", "--skip-worktree", "s")
        os.remove(os.path.join(d, "s"))
        ok, t = drive(d, c2, after=lambda: os.rmdir(os.path.join(d, "s")))
        self.assertFalse(ok, t)  # no sparse checkout: a missing path is not 'hidden'


def drive_x(d, c2, op="checkout", age="aged", before=None, after=None, tags_reader=None):
    """-> (rc, settled, table). A real git write (checkout --detach, or a fast-forward merge) between the pre-write facts and the
    read-back; ``before`` runs after the pre-write snapshot and before git (an injection the snapshot could not see), ``after``
    after git. ``tags_reader`` replaces hidden_index_paths for the read-back only (a list of answers, one per call: MK7)."""
    r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, age)
    if before:
        before()
    if op == "merge":
        git(d, "checkout", "-q", "-B", "ffb", head0)
        p = git(d, "merge", "--quiet", "--ff-only", c2, check=False)
    else:
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
    if after:
        after()
    res = E.GitResult(True, p.returncode, "", p.stderr.decode(), None)
    if p.returncode:
        return p.returncode, E.write_settled(r, repo, op, c2, res, pre_index, None, snap, tags, head0), None
    saved = E.hidden_index_paths
    if tags_reader is not None:
        answers = list(tags_reader)
        E.hidden_index_paths = lambda *a, **k: answers.pop(0)
    try:
        trace = []
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _clean = E.changed_tracked_records(back.out)
        table = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0, trace=trace)
        table["trace"] = trace
        if tags_reader is not None:
            E.hidden_index_paths = lambda *a, **k: answers.pop(0) if answers else {}
        settled = E.write_settled(r, repo, op, c2, res, pre_index, None, snap, tags, head0)
    finally:
        E.hidden_index_paths = saved
    return p.returncode, settled, table


_X = "a/x.txt"


def _x_repo(extra1=None):
    f1 = {_X: b"old\n", "k.txt": b"k\n"}
    return two_commits(f1, {_X: b"new content\n"})


def _old_back(d, ro=True):
    put(d, _X, b"old\n", 0o644)
    if ro:
        os.chmod(os.path.join(d, "a"), 0o555)


@unittest.skipIf(IS_ROOT, "needs a non-root user (permission tricks)")
@unittest.skipUnless(WIRED, "table not wired")
class StructuralT3(unittest.TestCase):
    """CON-537 rev 3 / 3.1 (T3): the real-git cases of the structural replacement. DR-4a / DR-4b / DR-2 / R3-1 / MK2 / MK7."""

    def test_K_unions_both_tag_reads(self):
        """K is hidden if EITHER of the two post-write tag reads carries the path (kills WH1j, which read only the second)."""
        self.assertEqual(E.k_of_tags([{"p": b"S"}, {}], "p"), "hidden")
        self.assertEqual(E.k_of_tags([{}, {"p": b"S"}], "p"), "hidden")
        self.assertEqual(E.k_of_tags([{}, {}], "p"), "none")
        self.assertEqual(E.k_of_tags([{"p": b"S"}, None], "p"), "unknown")

    # ---- CON-537 review r1 F-1: the fail-closed branches that swap safe -> done (reviewer mutants RM4, RM6, RM10 = design MG3, RM11)
    @unittest.skipIf(IS_ROOT, "needs a non-root user (mode 000 is readable for root)")
    def test_removal_outcome_unreadable_leaf_is_undecidable(self):  # kills RM4 (unreadable leaf answers `other`, which the R2p resolver maps to done)
        d = new_repo()
        put(d, "f.txt", b"old\n")
        pre = E.fs_blob_sha(os.path.join(os.fsencode(d), b"f.txt"), 40)
        self.assertEqual(pre[0], "ok")
        self.assertEqual(E.removal_outcome(os.fsencode(d), b"f.txt", pre[1]), "pre")
        put(d, "f.txt", b"changed\n")
        self.assertEqual(E.removal_outcome(os.fsencode(d), b"f.txt", pre[1]), "other")
        os.chmod(os.path.join(d, "f.txt"), 0)
        try:
            self.assertEqual(E.removal_outcome(os.fsencode(d), b"f.txt", pre[1]), "undecidable")
        finally:
            os.chmod(os.path.join(d, "f.txt"), 0o644)

    def test_removal_outcome_without_a_pre_blob_is_undecidable(self):  # kills RM6 (an empty pre blob answers `other`)
        d = new_repo()
        put(d, "f.txt", b"old\n")
        for blob in (b"", None):
            self.assertEqual(E.removal_outcome(os.fsencode(d), b"f.txt", blob), "undecidable")
        self.assertEqual(E.exit0_resolve("compare-rm", "undecidable"), "unsettled")  # and the resolver never turns it into done

    def _removed_chain(self, hand_skip):
        d, c1, c2 = two_commits({_X: b"old\n", "k.txt": b"k\n"}, {_X: None})  # the target removes a/x.txt and its directory
        if hand_skip:
            git(d, "update-index", "--skip-worktree", _X)
            os.remove(os.path.join(d, _X))
            os.rmdir(os.path.join(d, "a"))  # the chain is missing before the write; the skip-worktree bit keeps the path out of git status
        return d, c2

    def test_MG3_G_needs_a_pre_write_tag_read_that_answered(self):  # kills RM10 (G = pass when pre_tags is None)
        for hand_skip, expect_none in ((True, "fail"), (False, "fail")):
            d, c2 = self._removed_chain(hand_skip)
            r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "aged")
            git(d, "checkout", "--quiet", "--detach", c2)
            back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
            recs, _clean = E.changed_tracked_records(back.out)
            tr = []
            E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, None, head0, trace=tr)  # no pre-write tag read
            gs = [o["G"] for (_p, o, _k, _out, _v, _rule) in tr if o["P"] != "absent"]
            self.assertTrue(gs, tr)
            self.assertEqual(set(gs), {expect_none}, (hand_skip, gs))
        d, c2 = self._removed_chain(True)  # control: with the real tag read the same cell reads G = pass (the instrument can see)
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "aged")
        git(d, "checkout", "--quiet", "--detach", c2)
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _clean = E.changed_tracked_records(back.out)
        tr = []
        E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0, trace=tr)
        self.assertIn("pass", [o["G"] for (_p, o, _k, _out, _v, _rule) in tr if o["P"] != "absent"], tr)

    def test_write_settled_passes_the_tag_read_taken_before_git_status(self):  # kills RM11 (write_settled drops tags_before)
        d, c1, c2 = _x_repo()
        git(d, "update-index", "--skip-worktree", _X)
        os.remove(os.path.join(d, _X))
        r, repo, pre_index, head0, tags, snap = pre_facts(d, c2, "aged")
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
        res = E.GitResult(True, p.returncode, "", p.stderr.decode(), None)
        status_ran = [False]
        seen = []
        real_hidden, real_table, real_run = E.hidden_index_paths, E.exit_zero_table_verdict, r.run

        def run(cwd, args, *a, **k):  # flips when the read-back `git status` runs (CHANGED_ARGS)
            if args == E.CHANGED_ARGS:
                status_ran[0] = True
            return real_run(cwd, args, *a, **k)

        def hidden(*a, **k):  # keyed on whether git status has run, not on call order: only the read BEFORE it sees the bit
            return {} if status_ran[0] else {_X.encode(): b"S"}

        def table(*a, **k):
            tr = []
            k["trace"] = tr
            out = real_table(*a, **k)
            seen.extend(o["K"] for (_p, o, _k, _out, _v, _rule) in tr)
            return out

        r.run = run
        E.hidden_index_paths, E.exit_zero_table_verdict = hidden, table
        try:
            E.write_settled(r, repo, "checkout", c2, res, pre_index, None, snap, tags, head0)
        finally:
            E.hidden_index_paths, E.exit_zero_table_verdict = real_hidden, real_table
            r.run = real_run
        self.assertIn("hidden", seen, seen)  # kills RM11 (tags_before not passed) and V11d (tags_before = {})

    def test_DR4a_hand_skip_worktree_leaf_only_ok_is_done(self):
        d, c1, c2 = _x_repo()
        git(d, "update-index", "--skip-worktree", _X)
        os.remove(os.path.join(d, _X))  # the leaf is gone, its parent stays: the bit survives the write (K = hidden)
        rc, ok, t = drive_x(d, c2)
        self.assertEqual(rc, 0)
        self.assertTrue(ok, t)

    def test_DR4a_hand_skip_worktree_leaf_only_prefix_is_failed(self):
        d, c1, c2 = _x_repo()
        git(d, "update-index", "--skip-worktree", _X)
        os.remove(os.path.join(d, _X))
        rc, ok, t = drive_x(d, c2, after=lambda: put(d, _X, b"new"))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "failed", t)  # tip: done (git status cannot see a hidden path)

    def test_DR4a_hand_skip_worktree_leaf_only_foreign_edit_is_unsettled(self):
        d, c1, c2 = _x_repo()
        git(d, "update-index", "--skip-worktree", _X)
        os.remove(os.path.join(d, _X))
        rc, ok, t = drive_x(d, c2, after=lambda: put(d, _X, b"user!\n"))
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)  # tip: done

    def test_DR4b_real_chain_aged_old_bytes_back_ro_parent_is_unsettled(self):
        d, c1, c2 = _x_repo()
        rc, ok, t = drive_x(d, c2, age="aged", before=lambda: _old_back(d))
        self.assertEqual(rc, 0)
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)  # tip: done (P2)

    def test_DR4b_racy_twin_is_not_done(self):
        d, c1, c2 = _x_repo()
        rc, ok, t = drive_x(d, c2, age="racy", before=lambda: _old_back(d))
        self.assertFalse(ok, t)  # label-agnostic: failed through R6 on tip and after (ER-7b)

    def test_DR4b_merge_variant_exits_1(self):
        d, c1, c2 = _x_repo()
        rc, ok, t = drive_x(d, c2, op="merge", age="aged", before=lambda: _old_back(d))
        self.assertEqual(rc, 1)
        self.assertFalse(ok)

    def test_DR2_missing_chain_old_bytes_back_aged_and_racy_is_unsettled(self):
        for age in ("aged", "racy"):
            with self.subTest(age=age):
                d, c1, c2 = _x_repo()
                shutil.rmtree(os.path.join(d, "a"))
                def before():
                    os.makedirs(os.path.join(d, "a"))
                    _old_back(d)
                rc, ok, t = drive_x(d, c2, age=age, before=before)
                self.assertEqual(rc, 0)
                self.assertFalse(ok, t)
                self.assertNotEqual(t["verdict"], "done", t)

    def test_DR2_missing_chain_merge_variant_exits_1(self):
        d, c1, c2 = _x_repo()
        shutil.rmtree(os.path.join(d, "a"))
        def before():
            os.makedirs(os.path.join(d, "a"))
            _old_back(d)
        rc, ok, t = drive_x(d, c2, op="merge", age="aged", before=before)
        self.assertEqual(rc, 1)
        self.assertFalse(ok)

    def test_R31_removal_old_bytes_back_is_unsettled(self):  # R3-1: git exits 0 ("unable to unlink"), the old file stays
        for chain_ in ("present", "leaf-only", "userdel-d1"):
            for age in ("aged", "racy"):
                with self.subTest(chain=chain_, age=age):
                    d, c1, c2 = two_commits({_X: b"old\n", "k.txt": b"k\n"}, {_X: None})
                    if chain_ == "leaf-only":
                        os.remove(os.path.join(d, _X))
                    elif chain_ == "userdel-d1":
                        shutil.rmtree(os.path.join(d, "a"))
                    def before():
                        os.makedirs(os.path.join(d, "a"), exist_ok=True)
                        _old_back(d)
                    rc, ok, t = drive_x(d, c2, age=age, before=before)
                    self.assertEqual(rc, 0)
                    self.assertFalse(ok, t)
                    self.assertNotEqual(t["verdict"], "done", t)  # tip: done for present/leaf-only aged

    def test_R31_removal_foreign_file_aged_real_chain_stays_done(self):  # O-3 A: other bytes at a removed path are a user's file
        d, c1, c2 = two_commits({_X: b"old\n", "k.txt": b"k\n"}, {_X: None})
        rc, ok, t = drive_x(d, c2, age="aged", after=lambda: put(d, _X, b"foreign\n"))
        self.assertTrue(ok, t)

    def test_MK2_write_then_assume_unchanged_then_foreign_edit_is_unsettled(self):  # T3-K2 (aged, M-3)
        d, c1, c2 = _x_repo()
        def after():
            git(d, "update-index", "--assume-unchanged", _X)
            put(d, _X, b"user!\n")
        rc, ok, t = drive_x(d, c2, age="aged", after=after)
        self.assertFalse(ok, t)
        self.assertEqual(t["verdict"], "unsettled", t)

    def test_MK7_tag_reads_are_unioned_none_then_S_and_S_then_none_prefix_is_failed(self):
        for answers in ([{}, {_X.encode(): b"S"}], [{_X.encode(): b"S"}, {}]):
            with self.subTest(answers=answers):
                d, c1, c2 = _x_repo()
                rc, ok, t = drive_x(d, c2, after=lambda: put(d, _X, b"new"), tags_reader=answers)
                self.assertFalse(ok, t)
                self.assertEqual(t["verdict"], "failed", t)

    def test_strict_autocrlf_false_refusal_is_unsettled(self):
        # CON-PENDING-CON537-STRICT-AUTOCRLF-FALSE-REFUSAL (F-5): a correct write under core.autocrlf=true to a hidden path is
        # refused by the strict compare (a conversion is configured). A known false refusal in the SAFE direction; pinned here.
        d, c1, c2 = two_commits({_X: b"old\n", "k.txt": b"k\n"}, {_X: b"new content\n"}, config=(("core.autocrlf", "true"),))
        git(d, "update-index", "--skip-worktree", _X)
        os.remove(os.path.join(d, _X))
        rc, ok, t = drive_x(d, c2, after=lambda: put(d, _X, b"new content\r\n"))  # the CRLF form git writes under autocrlf
        self.assertEqual(rc, 0)
        self.assertFalse(ok, t)


@unittest.skipUnless(WIRED, "table not wired")
class Wiring(unittest.TestCase):
    def test_write_settled_uses_the_table_and_keeps_the_old_predicate_only_for_a_missing_snapshot(self):
        src = open(ENGINE).read()
        i = src.index("def write_settled(")
        body = src[i:src.index("\ndef ", i + 10)]
        self.assertIn("exit_zero_table_verdict(", body)
        self.assertEqual(body.count("exit_zero_write_unfinished("), 1)  # only the snapshot-None fallback

    def test_snapshot_none_falls_back_to_the_old_predicate(self):
        d, c1, c2 = two_commits({"a.txt": b"1\n"}, {"a.txt": b"2\n"})
        r, repo = runner(), types.SimpleNamespace(abspath=d, rec={})
        pre_index = git(d, "ls-files", "-s", "-z").stdout.decode()
        git(d, "checkout", "-q", "--detach", c2)
        self.assertTrue(E.write_settled(r, repo, "checkout", c2, E.GitResult(True, 0, "", "", None), pre_index, None, None))


def _cleanup():
    sc = SCRATCH
    if sc and os.path.isabs(sc) and os.path.basename(sc).startswith("con537s2b."):
        for root, dirs, _files in os.walk(sc):
            for dn in dirs:
                try:
                    os.chmod(os.path.join(root, dn), 0o755)
                except OSError:
                    pass
        shutil.rmtree(sc, ignore_errors=True)


if __name__ == "__main__":
    try:
        unittest.main(verbosity=1)
    finally:
        _cleanup()
