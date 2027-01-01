#!/usr/bin/env python3
"""tests/sync/test_exit0_class_builders.py -- CON-537 rev 3.1 (T4b + T4c): every builder produces its declared state, read back with
git and the file system only (no engine). One cell per OP, per CHAIN, per HIDE value, per OUT hook and per SIB.
Usage: python3 -I tests/sync/test_exit0_class_builders.py     Classification: universal (section 11.4.17)."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import importlib.util
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("exit0_class_builders", os.path.join(HERE, "exit0_class_builders.py"))
B = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(B)
C = B.CELLS
IS_ROOT = hasattr(os, "geteuid") and os.geteuid() == 0
SCRATCH = tempfile.mkdtemp(prefix="con537bld.")
_n = [0]


def cell(**kw):
    base = dict(op="mod", chain="present", hide="none", sib="none", wop="checkout", age="aged", out="ok")
    base.update(kw)
    return base


def make(**kw):
    _n[0] += 1
    root = os.path.join(SCRATCH, "c%d" % _n[0])
    os.makedirs(root)
    return B.build(cell(**kw), root)


def classes_at(d, rev):
    """{path: class} of a commit: f x l g, from git ls-tree (modes 100644 100755 120000 160000)."""
    out = B.git(d, "ls-tree", "-r", "-z", rev).stdout.decode()
    m = {"100644": "f", "100755": "x", "120000": "l", "160000": "g"}
    res = {}
    for rec in out.split("\0"):
        if rec:
            meta, path = rec.split("\t", 1)
            res[path] = m[meta.split()[0]]
    return res


def tag_of(d, path):
    out = B.git(d, "ls-files", "-v", "--", path).stdout.decode()
    return out[:1] if out else None


class OpBuilders(unittest.TestCase):
    def test_every_op_builds_its_declared_classes(self):
        for op in C.OPS:
            for hide in ("none",):
                c = cell(op=op)
                if C.classify(c) is not None:
                    continue
                with self.subTest(op=op):
                    b = make(op=op)
                    c1, c2 = classes_at(b.d, b.c1), classes_at(b.d, b.c2)
                    for role, old, new in C.PATHS[op]:
                        p = B.ROLE_PATH[role]
                        self.assertEqual(c1.get(p), old, (op, role, "P"))
                        self.assertEqual(c2.get(p), new, (op, role, "T"))

    def test_the_work_tree_is_commit_1_with_head_detached(self):
        b = make(op="mod")
        self.assertEqual(B.git(b.d, "rev-parse", "HEAD").stdout.decode().strip(), b.c1)
        self.assertEqual(B.git(b.d, "status", "--porcelain").stdout, b"")
        self.assertEqual(open(os.path.join(b.d, "a/b/x.txt"), "rb").read(), B.OLD_BYTES)


@unittest.skipIf(IS_ROOT, "needs a non-root user")
class ChainBuilders(unittest.TestCase):
    def test_chain_states(self):
        x = "a/b/x.txt"
        b = make(chain="present")
        self.assertTrue(os.path.isfile(os.path.join(b.d, x)))
        b = make(chain="leaf-only-deleted")
        self.assertTrue(os.path.isdir(os.path.join(b.d, "a/b")) and not os.path.lexists(os.path.join(b.d, x)))
        b = make(chain="userdel-d1")
        self.assertFalse(os.path.lexists(os.path.join(b.d, "a/b")))
        self.assertTrue(os.path.isdir(os.path.join(b.d, "a")))
        b = make(chain="userdel-d2")
        self.assertFalse(os.path.lexists(os.path.join(b.d, "a")))
        b = make(chain="pre-symlink")
        self.assertTrue(os.path.islink(os.path.join(b.d, "a/b")))
        b = make(chain="pre-nondir")
        self.assertTrue(os.path.isfile(os.path.join(b.d, "a/b")))
        b = make(chain="pre-unreadable")
        try:
            self.assertEqual(os.stat(os.path.join(b.d, "a/b")).st_mode & 0o777, 0)
        finally:
            os.chmod(os.path.join(b.d, "a/b"), 0o755)


class HideBuilders(unittest.TestCase):
    x = "a/b/x.txt"

    def test_hand_tags(self):
        self.assertEqual(tag_of(make(hide="hand-skip-worktree").d, self.x), "S")
        self.assertEqual(tag_of(make(hide="hand-assume-unchanged").d, self.x), "h")
        self.assertEqual(tag_of(make(hide="none").d, self.x), "H")

    def test_sparse_no_pattern_file_has_the_bit_and_the_switch_but_no_file(self):
        b = make(hide="sparse-no-pattern-file", chain="leaf-only-deleted")
        self.assertEqual(tag_of(b.d, self.x), "S")
        self.assertEqual(tag_of(make(hide="sparse-no-pattern-file").d, self.x), "H")  # leaf on disk: git cleared the bit already (2.3a)
        self.assertEqual(B.git(b.d, "config", "core.sparseCheckout").stdout.decode().strip(), "true")
        self.assertFalse(os.path.exists(os.path.join(b.d, ".git", "info", "sparse-checkout")))

    def test_sparse_excluded_values_leave_the_path_off_the_disk(self):
        for h in C.SPARSE:
            b = make(hide=h)
            self.assertFalse(os.path.lexists(os.path.join(b.d, self.x)), h)
            self.assertEqual(tag_of(b.d, self.x), "S", h)
        self.assertEqual(open(os.path.join(make(hide="sparse-empty-pattern-file").d, ".git", "info", "sparse-checkout")).read(), "")


@unittest.skipIf(IS_ROOT, "needs a non-root user")
class OutHooks(unittest.TestCase):
    x = "a/b/x.txt"

    def test_hooks(self):
        b = make(out="ok")
        self.assertIsNone(b.before)
        self.assertIsNone(b.after)
        b = make(out="old-left")
        b.before()
        self.assertEqual(os.stat(os.path.join(b.d, "a/b")).st_mode & 0o777, 0o555)
        os.chmod(os.path.join(b.d, "a/b"), 0o755)
        b = make(out="old-back-before-write", chain="userdel-d1")
        b.before()
        self.assertEqual(open(os.path.join(b.d, self.x), "rb").read(), B.OLD_BYTES)
        self.assertEqual(os.stat(os.path.join(b.d, "a/b")).st_mode & 0o777, 0o555)
        os.chmod(os.path.join(b.d, "a/b"), 0o755)
        for out, want in (("prefix", B.NEW_BYTES[:3]), ("foreign-edit", B.FOREIGN), ("foreign-oldbytes", B.OLD_BYTES)):
            b = make(out=out)
            b.after()
            self.assertEqual(open(os.path.join(b.d, self.x), "rb").read(), want, out)
        b = make(out="target-missing")
        b.after()
        self.assertFalse(os.path.lexists(os.path.join(b.d, self.x)))


class SibBuilders(unittest.TestCase):
    def test_siblings(self):
        b = make(sib="adds-sibling")
        self.assertNotIn("a/b/s.txt", classes_at(b.d, b.c1))
        self.assertEqual(classes_at(b.d, b.c2).get("a/b/s.txt"), "f")
        b = make(sib="removes-others")
        self.assertEqual(classes_at(b.d, b.c1).get("a/b/o.txt"), "f")
        self.assertNotIn("a/b/o.txt", classes_at(b.d, b.c2))

    def test_na_cell_is_refused(self):
        with self.assertRaises(ValueError):
            make(op="add-f", chain="leaf-only-deleted")


def _cleanup():
    for root, dirs, _f in os.walk(SCRATCH):
        for dn in dirs:
            try:
                os.chmod(os.path.join(root, dn), 0o755)
            except OSError:
                pass
    if os.path.basename(SCRATCH).startswith("con537bld."):
        shutil.rmtree(SCRATCH, ignore_errors=True)


if __name__ == "__main__":
    try:
        unittest.main(verbosity=1)
    finally:
        _cleanup()
