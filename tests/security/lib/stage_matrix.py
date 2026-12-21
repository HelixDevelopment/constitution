#!/usr/bin/env python3
"""--no-git staging matrix (design rev 3, 4.8, T19). Run by test_scan_engine_stage.sh.
Usage: python3 -I stage_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real legs."""
import dataclasses
import importlib.util
import os
import sys
import time

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
results = []
CTR = [0]


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


fx = load("scan_fixtures", os.path.join(ROOT, "tests", "security", "lib", "scan_fixtures.py"))
try:
    eng = load("scan_engine", ENGINE)
    eng.runner.enable_subreaper()
    eng.stage_worktree, eng.Staged
except Exception as e:
    print("FAIL G0 engine has the T19 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")


def ctx_for(**over):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "sc%d" % CTR[0])
    os.makedirs(os.path.join(sc, "work"))
    return eng.new_ctx(sc, dataclasses.replace(B, **over) if over else B), os.path.join(sc, "work")


def reason(fn):
    try:
        fn()
    except eng.EngineError as e:
        return e.reason
    return None


def mk(rel, text, base):
    p = os.path.join(base, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as fh:
        fh.write(text)


src = os.path.join(SCRATCH, "src")
mk("sub/a.txt", "alpha\n", src)
mk("b.txt", "bravo\n", src)
mk(".git/config", "[core]\n", src)
mk("sub/.git/x", "inner\n", src)
mk(".gitleaksignore", "x:y:1\n", src)
mk(".gitleaks.toml", "title='x'\n", src)
mk("gitleaks.toml", "title='y'\n", src)
mk("sub/.gitleaksignore", "nested\n", src)
os.symlink("/etc/passwd", os.path.join(src, "link_out"))
os.symlink("sub", os.path.join(src, "link_dir"))
os.mkfifo(os.path.join(src, "pipe"))
c, work = ctx_for()
t0 = time.monotonic()
st = eng.stage_worktree(c, src, work)
case("G1 staging finishes with a FIFO in the source (never opened)", time.monotonic() - t0 < 10, "%.1fs" % (time.monotonic() - t0))
names = sorted(os.path.relpath(os.path.join(d, f), st.tree) for d, _ds, fs in os.walk(st.tree) for f in fs)
case("G2 every path component named .git is left out (root and nested)", not any(".git" in n.split("/") for n in names) and st.git_excluded == 2, "%s %d" % (names, st.git_excluded))
case("G3 the three root scanner config files are renamed to <name>.scanned-as-content",
     all(n + ".scanned-as-content" in names and n not in names for n in (".gitleaksignore", ".gitleaks.toml", "gitleaks.toml")), str(names))
case("G3b a nested .gitleaksignore is kept under its name (only the root files steer the scanner)", "sub/.gitleaksignore" in names, str(names))
case("G4 symlinks are listed and not followed; the FIFO is listed irregular",
     sorted(st.symlinks) == ["link_dir", "link_out"] and st.irregular == ["pipe"] and "link_out" not in names, "%s %s" % (st.symlinks, st.irregular))
case("G5 file contents are copied byte for byte and the tree is 0700",
     open(os.path.join(st.tree, "sub/a.txt")).read() == "alpha\n" and (os.stat(st.tree).st_mode & 0o777) == 0o700, "")
c, work = ctx_for(max_object_bytes=3)
case("G6 a file above max_object_bytes is INCONCLUSIVE budget-object-size", reason(lambda: eng.stage_worktree(c, src, work)) == "budget-object-size")
c, work = ctx_for(max_total_bytes=5)
case("G6b a total above max_total_bytes is INCONCLUSIVE budget-total-bytes", reason(lambda: eng.stage_worktree(c, src, work)) == "budget-total-bytes")
c, work = ctx_for()
case("G7 a path that is not a directory is usage", reason(lambda: eng.stage_worktree(c, os.path.join(src, "b.txt"), work)) == "usage")

# --- real scanner: staged-root-relative fingerprints, reviewed -i, root ignore file neutralised --------------------------------
if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP scanner-binary-absent (real legs)")
    print("RESULT %d/%d" % (sum(results), len(results)))
    sys.exit(0 if all(results) else 1)
fsrc = os.path.join(SCRATCH, "fsrc")
for i in range(6):
    mk("sub/f%d.txt" % i, 'token = "%s"\n' % fx.rand_ghp(), fsrc)


def scan(ignore_lines=None, root_ignore=None):
    base = os.path.join(SCRATCH, "fs%d" % (CTR[0] + 1))
    os.makedirs(base)
    if root_ignore is not None:
        with open(os.path.join(fsrc, ".gitleaksignore"), "w") as fh:
            fh.write(root_ignore)
    elif os.path.exists(os.path.join(fsrc, ".gitleaksignore")):
        os.unlink(os.path.join(fsrc, ".gitleaksignore"))
    c, work = ctx_for()
    s = eng.stage_worktree(c, fsrc, work)
    ign = None
    if ignore_lines is not None:
        ign = os.path.join(work, "reviewed.ignore")
        with open(ign, "w") as fh:
            fh.write("\n".join(ignore_lines) + "\n")
    res = eng.run_gitleaks(c, BIN, "dir", CONF, work, tree=s.tree, ignore=ign)
    return eng.validate(res).findings


fl = scan()
fps = sorted(f["Fingerprint"] for f in fl)
case("G8 six findings with staged-root-relative fingerprints <path>:<rule>:<line>",
     len(fl) == 6 and all(x.startswith("sub/f") and x.endswith(":github-pat:1") for x in fps), str(fps[:2]))
fl2 = scan(ignore_lines=[fps[0]])
case("G9 a reviewed -i with one staged-root fingerprint suppresses exactly that finding (5 of 6)", len(fl2) == 5, str(len(fl2)))
fl3 = scan(root_ignore="\n".join(fps) + "\n")
case("G10 a root .gitleaksignore holding every fingerprint suppresses nothing (renamed; 6 of 6)", len(fl3) == 6, str(len(fl3)))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
