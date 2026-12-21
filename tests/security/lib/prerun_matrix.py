#!/usr/bin/env python3
"""Log pre-run matrix (design rev 3, 4.7 last paragraph, T17). Run by test_scan_engine_prerun.sh.
Usage: python3 -I prerun_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real leg."""
import importlib.util
import os
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
results = []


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
    eng.prerun_log
except Exception as e:
    print("FAIL P0 engine has the T17 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")


def mirror(ctx, path):
    d = eng.discover(ctx, path)
    refs = eng.list_refs(ctx, d)
    objs = eng.list_objects(ctx, d)
    m = eng.init_mirror(ctx, d)
    eng.transfer(ctx, d, m, [x[0] for x in refs], objs, l_src=eng.list_stored_ids(ctx, d, eng.list_stores(ctx, d)))
    return m


r = fx.Repo(os.path.join(SCRATCH, "src"))
r.write("sub/a.txt", 'token = "%s"\n' % fx.rand_ghp())
r.commit("c")
sc = os.path.join(SCRATCH, "scr")
os.makedirs(sc)
c = eng.new_ctx(sc, B)
m = mirror(c, r.path)
case("P1 a quiet `git log -p` of the mirror passes the pre-run", eng.prerun_log(c, m) is True)
wd = os.path.join(SCRATCH, "wrapgit")
os.makedirs(wd)
with open(os.path.join(wd, "git"), "w") as fh:
    fh.write('#!/bin/sh\ncase " $* " in *" log "*) echo "warning: benign" >&2;; esac\nexec /usr/bin/git "$@"\n')
os.chmod(os.path.join(wd, "git"), 0o755)
c2 = eng.new_ctx(sc, B)
c2.git = os.path.join(wd, "git")
try:
    eng.prerun_log(c2, m)
    case("P2 a stderr warning on `git log` is caught by the pre-run alone -> scanner-error", False, "no error")
except eng.EngineError as e:
    case("P2 a stderr warning on `git log` is caught by the pre-run alone -> scanner-error", e.reason == "scanner-error", e.reason)
with open(os.path.join(wd, "git"), "w") as fh:
    fh.write('#!/bin/sh\ncase " $* " in *" log "*) exit 3;; esac\nexec /usr/bin/git "$@"\n')
try:
    eng.prerun_log(c2, m)
    case("P3 a failing `git log` (rc 3) -> scanner-error", False, "no error")
except eng.EngineError as e:
    case("P3 a failing `git log` (rc 3) -> scanner-error", e.reason == "scanner-error", e.reason)
if BIN and os.access(BIN, os.X_OK):
    # with G2 patched out the real scanner still discards the findings; the pre-run alone catches it
    with open(os.path.join(wd, "git"), "w") as fh:
        fh.write('#!/bin/sh\ncase " $* " in *" log "*) echo "warning: benign" >&2;; esac\nexec /usr/bin/git "$@"\n')
    work = os.path.join(sc, "work")
    os.makedirs(work)
    res = eng.run_gitleaks(c2, BIN, "history", CONF, work, target=m.path)
    case("P4 real scanner under the warning git: findings discarded (rc 0, `[]`, token present), which only the pre-run / G2 can see", res.rc == 0 and res.stderr_bytes > 0, "rc=%s stderr=%d" % (res.rc, res.stderr_bytes))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
