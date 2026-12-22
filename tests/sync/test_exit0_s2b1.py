#!/usr/bin/env python3
"""tests/sync/test_exit0_s2b1.py -- CON-537 exit-0 verification S2b step 1: the H source of R3b / R4f / D1.

Design-review fixes F1/F2/F9 (/mnt/DATA7TB/claude-tmp/reviews/con537_s2b_dn/report.md): a hidden tag counts as
skip-worktree only when it is the POST-write tag AND sparse checkout is in force in the path's own work tree (git's
config bool core.sparseCheckout true, and info/sparse-checkout, found by `rev-parse --git-path`, a readable regular file).
Real git, throwaway repositories, a fresh HOME, no mocks. Cases T-R3-1..3, T-R4-1..2, T-D1-4/6/7/8/12 (guard edges).
Usage: python3 -I tests/sync/test_exit0_s2b1.py     Classification: universal (section 11.4.17).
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
import types
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.environ.get("SYNC_ENGINE_PY") or os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
_spec = importlib.util.spec_from_file_location("sync_engine_s2b1", ENGINE)
assert _spec is not None and _spec.loader is not None
E = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(E)

SCRATCH = tempfile.mkdtemp(prefix="con537s2b1.")
_HOME = os.path.join(SCRATCH, "home")
os.makedirs(_HOME)
GIT_ENV = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": _HOME, "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@e", "LC_ALL": "C"}
_n = [0]
IS_ROOT = hasattr(os, "geteuid") and os.geteuid() == 0


def git(cwd, *args, env=None, check=True):
    p = subprocess.run(["git", *args], cwd=cwd, env=env or GIT_ENV, capture_output=True)
    if check and p.returncode:
        raise RuntimeError("git %s: %s" % (args, p.stderr.decode()))
    return p


def new_repo():
    _n[0] += 1
    d = os.path.join(SCRATCH, "r%d" % _n[0])
    os.makedirs(d)
    git(d, "init", "-q", "-b", "main")
    return d


def put(d, rel, text):
    p = os.path.join(d, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as fh:
        fh.write(text)


def commit(d, msg):
    git(d, "add", "-A")
    git(d, "commit", "-q", "-m", msg)
    return git(d, "rev-parse", "HEAD").stdout.decode().strip()


def runner():
    return E.Runner(shutil.which("git"), 30, E.time.monotonic() + 600)


def repo_of(d):
    return types.SimpleNamespace(abspath=d, rec={})


def sparse_on(d, patterns):
    git(d, "config", "core.sparseCheckout", "true")
    git(d, "config", "core.sparseCheckoutCone", "false")
    p = os.path.join(d, ".git", "info")
    os.makedirs(p, exist_ok=True)
    with open(os.path.join(p, "sparse-checkout"), "w") as fh:
        fh.write(patterns)


def obs_for(h, **kw):
    """A hand-built observation. EVERY engine dimension is present (M-4: a missing key is unsettled by design, so a not-done
    assertion must never be satisfiable by a missing key); G and K are explicit: G "fail" (no D1 guard unless a test sets it) and
    K "none" unless the test says the path stays hidden after the write (K = hidden, from the RAW post-write tag)."""
    o = {"P": "f", "T": "f", "W": "absent", "Q": "real", "I": "none", "H": h, "X": "none", "C": "no", "G": "fail", "K": "none"}
    o.update(kw)
    missing = [k for k in E.EXIT0_DIMS if k not in o]
    assert not missing, ("hand-built observation lacks engine dimensions", missing)
    return o


def k_after(d, rel, runner_=None):
    """K of a path as the builder reads it (SPECIFIED here, not imported): the RAW post-write tag; none / hidden / unknown."""
    tags = E.hidden_index_paths(runner_ or runner(), repo_of(d))
    if tags is None:
        return "unknown"
    t = tags.get(rel.encode())
    return "none" if t is None else "hidden"  # S, s and every lower-case tag are hidden


def h_after(d, rel, runner_=None):
    """The H dimension for rel read the way S2b reads it: POST-write tag, sparse guard of the path's own work tree."""
    r = runner_ or runner()
    rp = repo_of(d)
    return E.h_effective(E.hidden_index_paths(r, rp), rel.encode(), E.sparse_in_force(r, rp))


class HandBuiltObservations(unittest.TestCase):
    def test_obs_for_carries_every_dimension(self):  # M-4
        o = obs_for("normal")
        self.assertEqual(sorted(set(E.EXIT0_DIMS) - set(o)), [])
        self.assertIn("G", o)
        self.assertIn("K", o)

    def test_k_after_maps_raw_tags(self):
        d = new_repo()
        put(d, "a.txt", "1\n")
        put(d, "b.txt", "1\n")
        put(d, "c.txt", "1\n")
        commit(d, "c1")
        git(d, "update-index", "--skip-worktree", "a.txt")
        git(d, "update-index", "--assume-unchanged", "b.txt")
        self.assertEqual([k_after(d, x) for x in ("a.txt", "b.txt", "c.txt", "none.txt")], ["hidden", "hidden", "none", "none"])


class HEffective(unittest.TestCase):
    def test_pure_mapping(self):
        f = E.h_effective
        self.assertEqual(f({b"p": b"S"}, b"p", True), "skip-worktree")
        self.assertEqual(f({b"p": b"S"}, b"p", False), "unknown")  # F2: no patterns in force: S does not mean "not written"
        self.assertEqual(f({b"p": b"S"}, b"p", None), "unknown")
        self.assertEqual(f({b"p": b"h"}, b"p", True), "assume-unchanged")
        self.assertEqual(f({b"p": b"s"}, b"p", True), "assume-unchanged")  # F10: skip + assume reads as assume-unchanged (M6)
        self.assertEqual(f({}, b"p", True), "normal")
        self.assertEqual(f({b"q": b"S"}, b"p", True), "normal")
        self.assertEqual(f(None, b"p", True), "unknown")  # the hidden read did not answer


@unittest.skipIf(IS_ROOT, "permission cases need a non-root user")
class SparseGuard(unittest.TestCase):
    def setUp(self):
        self.d = new_repo()
        put(self.d, "a/in.txt", "1\n")
        put(self.d, "b/out.txt", "1\n")
        commit(self.d, "c1")

    def test_off_is_false(self):  # T-D1-6 guard half
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), False)

    def test_on_with_patterns(self):
        sparse_on(self.d, "/a/\n")
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), True)

    def test_empty_patterns_file_is_in_force(self):  # T-D1-4 / M4
        sparse_on(self.d, "")
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), True)

    def test_patterns_missing(self):  # T-D1-7
        git(self.d, "config", "core.sparseCheckout", "true")
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), False)

    def test_patterns_unreadable(self):  # T-D1-8
        sparse_on(self.d, "/a/\n")
        pp = os.path.join(self.d, ".git", "info", "sparse-checkout")
        os.chmod(pp, 0)
        try:
            self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), False)
        finally:
            os.chmod(pp, 0o644)

    def test_patterns_a_directory_or_link_is_not_in_force(self):
        sparse_on(self.d, "/a/\n")
        pp = os.path.join(self.d, ".git", "info", "sparse-checkout")
        os.remove(pp)
        os.makedirs(pp)
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), False)

    def test_invalid_value_is_none(self):
        with open(os.path.join(self.d, ".git", "config"), "ab") as fh:
            fh.write(b"[core]\n\tsparseCheckout = banana\n")
        self.assertIsNone(E.sparse_in_force(runner(), repo_of(self.d)))

    def test_linked_worktree_resolves_its_own(self):  # T-D1-12 / M3 / F9
        git(self.d, "config", "extensions.worktreeConfig", "true")
        wt = os.path.join(SCRATCH, "wt%d" % _n[0])
        git(self.d, "worktree", "add", "-q", "--detach", wt)
        git(wt, "config", "--worktree", "core.sparseCheckout", "true")
        wi = git(wt, "rev-parse", "--path-format=absolute", "--git-path", "info/sparse-checkout").stdout.decode().strip()
        os.makedirs(os.path.dirname(wi), exist_ok=True)
        with open(wi, "w") as fh:
            fh.write("/a/\n")
        self.assertIs(E.sparse_in_force(runner(), repo_of(wt)), True)  # sparse only in the linked one
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), False)  # the main checkout is not
        # only the main checkout sparse: the linked one is not
        git(wt, "config", "--worktree", "core.sparseCheckout", "false")
        git(self.d, "config", "--worktree", "core.sparseCheckout", "true")
        mp = git(self.d, "rev-parse", "--path-format=absolute", "--git-path", "info/sparse-checkout").stdout.decode().strip()
        os.makedirs(os.path.dirname(mp), exist_ok=True)
        with open(mp, "w") as fh:
            fh.write("/a/\n")
        self.assertIs(E.sparse_in_force(runner(), repo_of(self.d)), True)
        self.assertIs(E.sparse_in_force(runner(), repo_of(wt)), False)

    def test_allow_list_shapes(self):
        ok1 = ["config", "--type=bool", "--get", "core.sparseCheckout"]
        ok2 = ["rev-parse", "--path-format=absolute", "--git-path", "info/sparse-checkout"]
        self.assertEqual(E.check_git_args(ok1), tuple(ok1))
        self.assertEqual(E.check_git_args(ok2), tuple(ok2))
        for bad in (["config", "--type=bool", "--get", "core.hooksPath"], ["config", "--type=bool", "--add", "core.sparseCheckout", "true"],
                    ["rev-parse", "--path-format=absolute", "--git-path", "hooks/pre-commit"],
                    ["rev-parse", "--path-format=absolute", "--git-path", "info/sparse-checkout", "x"]):
            with self.assertRaises(E.GitRefused):
                E.check_git_args(bad)

    def test_sites_rows_present(self):
        src = open(os.path.join(HERE, "..", "..", "scripts", "gates", "cm_sync_upstreams_ff_only.sh")).read()
        self.assertEqual(src.count('("sparse_in_force", '), 2)


@unittest.skipIf(IS_ROOT, "permission cases need a non-root user")
class RealWriteH(unittest.TestCase):
    """A write that fails to create a file (exit 0, 'unable to create file'), then the verdict of the path with the
    H the engine now derives (post-write tag + sparse guard)."""

    def scenario(self, patterns, hand_s, sparse=True):
        d = new_repo()
        put(d, "a/in.txt", "1\n")
        put(d, "keep.txt", "k\n")
        c1 = commit(d, "c1")
        put(d, "a/in.txt", "2\n")
        c2 = commit(d, "c2")
        git(d, "checkout", "-q", "--detach", c1)
        if sparse:
            sparse_on(d, patterns)
        if hand_s:
            git(d, "update-index", "--skip-worktree", "a/in.txt")
        os.remove(os.path.join(d, "a", "in.txt"))
        os.chmod(os.path.join(d, "a"), 0o555)
        try:
            p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
        finally:
            os.chmod(os.path.join(d, "a"), 0o755)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn(b"unable to create file", p.stderr)
        return d

    def verdict(self, d):
        return E.exit0_path_verdict(obs_for(h_after(d, "a/in.txt"), K=k_after(d, "a/in.txt")))

    def test_T_R3_1_sparse_in_pattern_hand_S_file_gone(self):  # B1: git un-hid it and failed to write it
        d = self.scenario("/*\n", True)
        self.assertEqual(h_after(d, "a/in.txt"), "normal")
        self.assertEqual(self.verdict(d), "failed")
        # the defect this fixes: the PRE-write tag was S and, with sparse in force, R3b would have said done
        self.assertEqual(E.exit0_path_verdict(obs_for("skip-worktree")), "done")

    def test_T_R3_2_non_sparse_hand_S_file_gone(self):  # C1
        d = self.scenario("", True, sparse=False)
        self.assertEqual(h_after(d, "a/in.txt"), "unknown")
        self.assertEqual(self.verdict(d), "unsettled")

    def test_T_R3_3_non_cone_pattern_hand_S(self):  # E2
        d = self.scenario("/a/\n", True)
        self.assertEqual(self.verdict(d), "failed")

    def test_T_R3_out_of_pattern_stays_hidden_done(self):  # C30m shape with Q=real (a sibling made the parent exist)
        d = new_repo()
        put(d, "a/in.txt", "1\n")
        put(d, "b/out.txt", "1\n")
        c1 = commit(d, "c1")
        put(d, "b/out.txt", "2\n")
        c2 = commit(d, "c2")
        git(d, "checkout", "-q", "--detach", c1)
        sparse_on(d, "/a/\n")
        git(d, "read-tree", "-mu", "HEAD")
        self.assertFalse(os.path.exists(os.path.join(d, "b", "out.txt")))
        p = git(d, "checkout", "--quiet", "--detach", c2)
        self.assertEqual(p.returncode, 0)
        self.assertEqual(h_after(d, "b/out.txt"), "skip-worktree")
        self.assertEqual(E.exit0_path_verdict(obs_for("skip-worktree", P="f", T="f", W="absent", I="none", K=k_after(d, "b/out.txt"))), "done")

    def gitlink_scenario(self, sparse, hand_s):
        d = new_repo()
        put(d, "s", "file\n")
        put(d, "keep/x.txt", "k\n")
        c1 = commit(d, "c1")
        git(d, "rm", "-q", "--cached", "s")
        os.remove(os.path.join(d, "s"))
        git(d, "update-index", "--add", "--cacheinfo", "160000,%s,s" % c1)
        git(d, "commit", "-q", "-m", "c2")
        c2 = git(d, "rev-parse", "HEAD").stdout.decode().strip()
        git(d, "checkout", "-q", "--detach", c1)
        if sparse:
            sparse_on(d, "/keep/\n")
            git(d, "read-tree", "-mu", "HEAD")
        elif hand_s:
            git(d, "update-index", "--skip-worktree", "s")
            os.remove(os.path.join(d, "s"))
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
        self.assertEqual(p.returncode, 0, p.stderr)
        return d

    def test_T_R4_1_gitlink_out_of_cone(self):
        d = self.gitlink_scenario(True, False)
        self.assertEqual(h_after(d, "s"), "skip-worktree")
        self.assertEqual(E.exit0_path_verdict(obs_for("skip-worktree", P="f", T="g", W="absent", I="none", K=k_after(d, "s"))), "done")

    def test_T_R4_2_gitlink_non_sparse_hand_S(self):
        d = self.gitlink_scenario(False, True)
        h = h_after(d, "s")
        self.assertIn(h, ("unknown", "normal"))  # never skip-worktree without patterns in force
        self.assertNotEqual(E.exit0_path_verdict(obs_for(h, P="f", T="g", W="absent", I="none", K=k_after(d, "s"))), "done")


if __name__ == "__main__":
    unittest.main(verbosity=1)
