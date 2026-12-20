#!/usr/bin/env python3
"""Isolation proof for test_pi_live_matrix_mutations.py: the checkout it runs from stays untouched, even when it is killed.

A throw-away checkout (a shared clone of this repository plus its uncommitted files) is made in a private sandbox. The
mutation runner of THAT checkout is started in its own process group with TMPDIR inside the sandbox. As soon as a mutant copy
(.mut_*) appears anywhere in the sandbox the whole group is SIGKILLed, so no `finally` clean-up can run. Then the checkout must
show exactly the status it had before (ignored files included), and the mutant seen must lie outside the checkout.
This repository is only read.
Exit: 0 isolated | 1 the checkout was written | 2 BLIND (no mutant copy was ever seen, so nothing was measured).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os, pathlib, shutil, signal, subprocess, sys, tempfile, time

REPO = pathlib.Path(__file__).resolve().parents[3]
RUNNER = "tests/agents/pi/test_pi_live_matrix_mutations.py"
ROOT_PREFIX = "pi_mutiso_"
WAIT_S = 300
sys.path.insert(0, str(REPO / "scripts" / "lib"))
sys.dont_write_bytecode = True  # no .pyc inside a checkout under test
import scratch_root
BASE = scratch_root.make_or_exit("pi_isobase_", 1 << 30, copy=True, skip_undeclared=True)  # the checkout copy lives in the work-data location, never TMPDIR (12.9 rule 3); exit 2 = BLIND


def git(cwd, *a):
    return subprocess.run(["git", "-C", str(cwd), *a], capture_output=True, check=True,
                          env=dict(os.environ, GIT_OPTIONAL_LOCKS="0")).stdout


def names(cwd, *a):
    return [os.fsdecode(n) for n in git(cwd, *a).split(b"\0") if n]


def make_checkout(dst):
    git(REPO, "clone", "-q", "--shared", str(REPO), str(dst))
    for rel in names(REPO, "diff", "--name-only", "-z", "--no-renames", "HEAD") + names(REPO, "ls-files", "-z", "-o", "--exclude-standard"):
        s, d = REPO / rel, dst / rel
        if s.is_symlink() or s.is_file():
            d.parent.mkdir(parents=True, exist_ok=True)
            if d.is_symlink() or d.is_file():
                d.unlink()
            shutil.copy2(s, d, follow_symlinks=False)
        elif not s.exists() and (d.is_symlink() or d.is_file()):
            d.unlink()


def status(tree):
    return git(tree, "status", "--porcelain", "--ignored", "--untracked-files=all")


def find_mutant(box):
    for dp, _, fn in os.walk(box):
        for f in fn:
            if f.startswith(".mut_") and f.endswith(".py"):
                return pathlib.Path(dp, f)
    return None


def rm_box(box):
    # guarded recursive delete (§11.4.287): only our own mkdtemp dir directly under the temp root, never a symlink
    r = os.path.realpath(box)
    if (os.path.dirname(r) != BASE or not os.path.basename(r).startswith(ROOT_PREFIX)
            or os.path.islink(box) or not shutil.rmtree.avoids_symlink_attacks):
        raise RuntimeError("refusing to remove %r" % box)
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(r)


def main():
    box = pathlib.Path(os.path.realpath(tempfile.mkdtemp(prefix=ROOT_PREFIX, dir=BASE)))
    try:
        tree, tmp, work = box / "checkout", box / "tmp", box / "work"
        tmp.mkdir(); work.mkdir()
        make_checkout(tree)
        before = status(tree)
        log = (box / "runner.log").open("wb")
        p = subprocess.Popen([sys.executable, "-I", str(tree / RUNNER), "--workers", "1"], stdout=log, stderr=log,
                             env=dict(os.environ, TMPDIR=str(tmp), HELIX_WORK_DIR=str(work)), start_new_session=True)  # the runner's own checkout copy goes to <sandbox>/work/copies
        seen, end = None, time.monotonic() + WAIT_S
        try:
            while seen is None and p.poll() is None and time.monotonic() < end:
                time.sleep(0.05)
                seen = find_mutant(box)
        finally:
            # §11.4.263: signal only the group of the child this test started, and only a real pgid
            if p.poll() is None and isinstance(p.pid, int) and p.pid > 1:
                os.killpg(p.pid, signal.SIGKILL)
            p.wait()
            log.close()
        if seen is None:
            print("BLIND no mutant copy appeared (runner rc=%s): %s" % (p.returncode, (box / "runner.log").read_text()[-600:]))
            return 2
        after = status(tree)
        where = seen.relative_to(box)
        print("mutant copy seen at <sandbox>/%s; runner killed with SIGKILL (rc=%s)" % (where, p.returncode))
        bad = []
        if seen.is_relative_to(tree):
            bad.append("the mutant copy was written INTO the checkout")
        if after != before:
            bad.append("checkout status changed: %s" % sorted(set(after.splitlines()) - set(before.splitlines()))[:5])
        for b in bad:
            print("FAIL " + b)
        print("pass=%d fail=%d" % (0 if bad else 1, 1 if bad else 0))
        return 1 if bad else 0
    finally:
        rm_box(box)


if __name__ == "__main__":
    sys.exit(main())
