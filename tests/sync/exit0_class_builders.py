#!/usr/bin/env python3
"""tests/sync/exit0_class_builders.py -- CON-537 rev 3.1 (T4b + T4c): real-git builders for the cells of exit0_class_cells.py.

`build(cell, root)` constructs the repository of one cell (OP builders, CHAIN, HIDE, SIB) at commit 1 with the work tree
prepared as the cell declares, and returns a `Built` with the target sha, the `before` hook (the OUT values that act between the
pre-write snapshot and git: old-left, old-back-before-write) and the `after` hook (the OUT values that act after git: prefix,
target-missing, foreign-edit, foreign-oldbytes). No engine code is used or imported: the declared state is read back with git
itself in tests/sync/test_exit0_class_builders.py. A clean git environment (fresh HOME) is used; nothing outside ``root`` is touched.

Layout: every repository holds k.txt, a/keep.txt and the paths of the OP under a/b/ (two levels, so CHAIN userdel-d2 removes a/).
Usage: imported by the T5a runner and the unit tests.     Classification: universal (section 11.4.17).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import shutil
import subprocess

import importlib.util

_HERE = os.path.dirname(os.path.abspath(__file__))
_s = importlib.util.spec_from_file_location("exit0_class_cells", os.path.join(_HERE, "exit0_class_cells.py"))
CELLS = importlib.util.module_from_spec(_s)
_s.loader.exec_module(CELLS)

ROLE_PATH = {"x": "a/b/x.txt", "x/c": "a/b/x.txt/c.txt", "y": "a/b/y.txt", "b/y": "a/c/y.txt", "g": "a/b/g", "s": "a/b/s.txt", "o": "a/b/o.txt"}
OLD_BYTES = b"old\n"
NEW_BYTES = b"new content\n"
FOREIGN = b"user!\n"
SHA_A = "1" * 40
SHA_B = "2" * 40
LINK_A = "../../k.txt"
LINK_B = "../keep.txt"


class Built:
    def __init__(self, d, c1, c2, cell):
        self.d, self.c1, self.c2, self.cell = d, c1, c2, cell
        self.before = None
        self.after = None
        self.tag_before = {}


def _env(home):
    return {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "GIT_CONFIG_NOSYSTEM": "1", "GIT_AUTHOR_NAME": "t",
            "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@e", "LC_ALL": "C"}


def git(d, *args, check=True):
    home = os.path.join(os.path.dirname(os.path.abspath(d)), "_home")
    os.makedirs(home, exist_ok=True)
    p = subprocess.run(["git", *args], cwd=d, env=_env(home), capture_output=True)
    if check and p.returncode:
        raise RuntimeError("git %s: %s" % (args, p.stderr.decode()))
    return p


def put(d, rel, spec):
    """spec: bytes | (bytes, mode) | ("LINK", target)."""
    p = os.path.join(d, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    if os.path.isdir(p) and not os.path.islink(p):
        os.rmdir(p)  # a gitlink's (empty) directory is the leaf of a gl-* cell; a non-empty directory is an instrument error (raises)
    elif os.path.lexists(p):
        os.remove(p)
    if isinstance(spec, tuple) and spec[0] == "LINK":
        os.symlink(spec[1], p)
        return
    data, mode = spec if isinstance(spec, tuple) else (spec, 0o644)
    with open(p, "wb") as fh:
        fh.write(data)
    os.chmod(p, mode)


def _op_specs(op):
    """-> ({path: spec at c1}, {path: spec at c2}, gitlinks1 {path: sha}, gitlinks2 {path: sha}); None removes."""
    x, c, y, by, g = ROLE_PATH["x"], ROLE_PATH["x/c"], ROLE_PATH["y"], ROLE_PATH["b/y"], ROLE_PATH["g"]
    f1, f2, g1, g2 = {}, {}, {}, {}
    if op == "add-f":
        f2[x] = NEW_BYTES
    elif op == "add-x":
        f2[x] = (NEW_BYTES, 0o755)
    elif op == "add-l":
        f2[x] = ("LINK", LINK_A)
    elif op == "mod":
        f1[x], f2[x] = OLD_BYTES, NEW_BYTES
    elif op == "mode-fx":
        f1[x], f2[x] = (b"echo\n", 0o644), (b"echo\n", 0o755)
    elif op == "mode-xf":
        f1[x], f2[x] = (b"echo\n", 0o755), (b"echo\n", 0o644)
    elif op == "f-to-l":
        f1[x], f2[x] = OLD_BYTES, ("LINK", LINK_A)
    elif op == "l-to-f":
        f1[x], f2[x] = ("LINK", LINK_A), NEW_BYTES
    elif op == "l-retarget":
        f1[x], f2[x] = ("LINK", LINK_A), ("LINK", LINK_B)
    elif op == "rm-f":
        f1[x] = OLD_BYTES
    elif op == "rm-x":
        f1[x] = (OLD_BYTES, 0o755)
    elif op == "rm-l":
        f1[x] = ("LINK", LINK_A)
    elif op == "f-to-dir":
        f1[x], f2[c] = OLD_BYTES, NEW_BYTES
    elif op == "dir-to-f":
        f1[c], f2[x] = OLD_BYTES, NEW_BYTES
    elif op == "gl-add":
        g2[g] = SHA_A
    elif op == "gl-update":
        g1[g], g2[g] = SHA_A, SHA_B
    elif op == "gl-rm":
        g1[g] = SHA_A
    elif op == "rename-same-dir":
        f1[x], f2[y] = OLD_BYTES, OLD_BYTES
    elif op == "rename-cross-dir":
        f1[x], f2[by] = OLD_BYTES, OLD_BYTES
    else:
        raise KeyError(op)
    return f1, f2, g1, g2


def _commit(d, msg, gitlinks=None):
    git(d, "add", "-A")
    for p, sha in (gitlinks or {}).items():  # after add -A, which would drop a gitlink path that has no directory
        git(d, "update-index", "--add", "--cacheinfo", "160000,%s,%s" % (sha, p))
    git(d, "commit", "-q", "--allow-empty", "-m", msg)
    return git(d, "rev-parse", "HEAD").stdout.decode().strip()


def _apply(d, before_files, after_files, gl_before, gl_after):
    for p in sorted(before_files):
        if p not in after_files:
            git(d, "rm", "-q", "-f", "--ignore-unmatch", p)
    for p, s in after_files.items():
        if os.path.isdir(os.path.join(d, p)):
            shutil.rmtree(os.path.join(d, p))
        put(d, p, s)
    for p in sorted(gl_before):
        if p not in gl_after:
            shutil.rmtree(os.path.join(d, p), ignore_errors=True)  # add -A then drops the entry


def primary_path(cell):
    return ROLE_PATH[CELLS.PATHS[cell["op"]][0][0]]


def _chain(d, cell):
    """CHAIN: the pre-write state of the parents of the primary path (and the leaf for leaf-only-deleted)."""
    x = os.path.join(d, primary_path(cell))
    parent = os.path.dirname(x)
    ch = cell["chain"]
    if ch == "leaf-only-deleted":
        if os.path.isdir(x) and not os.path.islink(x):
            shutil.rmtree(x, ignore_errors=True)  # a gitlink's (empty) directory is its leaf
        elif os.path.lexists(x):
            os.remove(x)
    elif ch == "userdel-d1":
        shutil.rmtree(parent, ignore_errors=True)
    elif ch == "userdel-d2":
        shutil.rmtree(os.path.dirname(parent), ignore_errors=True)
    elif ch == "pre-symlink":
        shutil.rmtree(parent, ignore_errors=True)
        os.makedirs(os.path.join(d, "elsewhere"), exist_ok=True)
        os.symlink(os.path.join(d, "elsewhere"), parent)
    elif ch == "pre-nondir":
        shutil.rmtree(parent, ignore_errors=True)
        with open(parent, "wb") as fh:
            fh.write(b"not a directory\n")
    elif ch == "pre-unreadable":
        os.chmod(parent, 0o000)


def _hide(d, cell):
    """HIDE. The sparse values leave the primary path excluded (never on disk); hand values tag the index entry."""
    h, p = cell["hide"], primary_path(cell)
    if h == "hand-skip-worktree":
        git(d, "update-index", "--skip-worktree", p)
    elif h == "hand-assume-unchanged":
        git(d, "update-index", "--assume-unchanged", p)
    elif h == "sparse-no-pattern-file":
        git(d, "update-index", "--skip-worktree", p)
        git(d, "config", "core.sparseCheckout", "true")
    elif h in ("sparse-noncone-excluded", "sparse-empty-pattern-file"):
        git(d, "config", "core.sparseCheckout", "true")
        git(d, "config", "core.sparseCheckoutCone", "false")
        os.makedirs(os.path.join(d, ".git", "info"), exist_ok=True)
        with open(os.path.join(d, ".git", "info", "sparse-checkout"), "w") as fh:
            fh.write("" if h == "sparse-empty-pattern-file" else "/*\n!/a/b/\n")
        git(d, "read-tree", "-mu", "HEAD")
    elif h == "sparse-cone-excluded":
        git(d, "sparse-checkout", "init", "--cone")
        git(d, "sparse-checkout", "set", "keepcone")
        git(d, "read-tree", "-mu", "HEAD")


def old_bytes_of(cell):
    """The pre-write bytes of the primary path (None when it is a link, a gitlink or absent)."""
    f1 = _op_specs(cell["op"])[0].get(primary_path(cell))
    if isinstance(f1, tuple):
        return None if f1[0] == "LINK" else f1[0]
    return f1


def _target_bytes(cell, role):
    """The bytes the target writes at ``role`` (None for a link or a gitlink)."""
    spec = _op_specs(cell["op"])[1].get(ROLE_PATH[role])
    if isinstance(spec, tuple):
        return None if spec[0] == "LINK" else spec[0]
    return spec


def _hooks(b, cell):
    x = os.path.join(b.d, primary_path(cell))
    hr = CELLS.hook_role(cell)
    hp = ROLE_PATH[hr]  # the after-write hooks act on the path the target WRITES (T5a triage), the pre-write ones on the primary
    tb = _target_bytes(cell, hr) or NEW_BYTES
    parent = os.path.dirname(x)
    out = cell["out"]
    ob = old_bytes_of(cell) or OLD_BYTES

    def ro():
        os.chmod(parent, 0o555)

    def old_back():
        os.makedirs(parent, exist_ok=True)
        if os.path.lexists(x):
            os.remove(x)
        with open(x, "wb") as fh:
            fh.write(ob)
        ro()

    if out == "old-left":
        b.before = lambda: os.chmod(parent, 0o555) if os.path.isdir(parent) else None
    elif out == "old-back-before-write":
        b.before = old_back
    elif out == "target-missing":
        b.after = lambda: os.remove(os.path.join(b.d, hp)) if os.path.lexists(os.path.join(b.d, hp)) else None
    elif out == "prefix":
        b.after = lambda: put(b.d, hp, tb[:3])  # a strict prefix of the bytes the TARGET writes there
    elif out == "foreign-edit":
        b.after = lambda: put(b.d, hp, FOREIGN)
    elif out == "foreign-oldbytes":
        b.after = lambda: put(b.d, hp, ob)


def build(cell, root):
    """Build the repository of ``cell`` under ``root`` (a fresh directory). Raises ValueError for an `n-a` cell."""
    r = CELLS.classify(cell)
    if r is not None:
        raise ValueError("n-a cell (%s): %s" % (r, CELLS.cell_id(cell)))
    d = os.path.join(root, "repo")
    os.makedirs(d)
    git(d, "init", "-q", "-b", "main")
    f1, f2, g1, g2 = _op_specs(cell["op"])
    base = {"k.txt": b"k\n", "a/keep.txt": b"keep\n", "keepcone/k.txt": b"c\n"}
    if cell["sib"] == "removes-others":
        base[ROLE_PATH["o"]] = b"other\n"
    f1 = dict(base, **f1)
    f2 = dict(base, **f2)
    if cell["sib"] == "removes-others":
        del f2[ROLE_PATH["o"]]
    elif cell["sib"] == "adds-sibling":
        f2[ROLE_PATH["s"]] = b"sib\n"
    _apply(d, {}, f1, {}, g1)
    c1 = _commit(d, "c1", g1)
    _apply(d, f1, f2, g1, g2)
    c2 = _commit(d, "c2", g2)
    git(d, "checkout", "-q", "--detach", c1)
    b = Built(d, c1, c2, cell)
    _hide(d, cell)
    if cell["hide"] not in CELLS.SPARSE:
        _chain(d, cell)
    _hooks(b, cell)
    return b
