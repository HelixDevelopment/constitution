#!/usr/bin/env python3
"""Result validation matrix G1-G7 (design rev 3, 4.7, SM27-SM29, SM40, SM41, SM45, T15). Run by test_scan_engine_validate.sh.
Usage: python3 -I validate_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real legs.
Fake legs build GitleaksResult objects from files (gate logic only, never evidence for scanner behaviour); real legs run the
pinned gitleaks 8.30.1 (scanner-tool matrix)."""
import importlib.util
import json
import os
import stat
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
results, CTR = [], [0]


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
    eng.validate, eng.Validated, eng.REPORT_KEYS
except Exception as e:
    print("FAIL V0 engine has the T15 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")
GOOD = {k: "" for k in eng.REPORT_KEYS}
WRN = "9:24AM WRN leaks found: %d"


def mk(rc=9, out="", err=None, report=None, killed="", timed_out=False, nfind=1):
    CTR[0] += 1
    base = os.path.join(SCRATCH, "fake%d" % CTR[0])
    for ext, text in ((".out", out), (".err", (WRN % nfind + "\n") if err is None else err)):
        with open(base + ext, "w") as fh:
            fh.write(text)
    rep = base + ".json"
    if report is not None:
        with open(rep, "w") as fh:
            fh.write(report if isinstance(report, str) else json.dumps(report))
    return eng.GitleaksResult("history", ["x"], "/", rc, killed, timed_out, base + ".out", base + ".err", rep,
                              len(out), len(err or ""), 0.1, 1.0)


def expect(name, res, reason):
    try:
        v = eng.validate(res)
        case(name, False, "accepted: n=%s" % v.n)
    except eng.EngineError as e:
        case(name, e.reason == reason, "got %s want %s" % (e.reason, reason))


one = [dict(GOOD)]
v = eng.validate(mk(report=one))
case("V1 a consistent rc 9 run with one finding is accepted", v.n == 1 and v.rc == 9)
case("V2 CSI sequences are stripped before the stderr grammar", eng.validate(mk(err="\x1b[33m" + WRN % 1 + "\x1b[0m\n", report=one)).n == 1)
expect("G1 timeout -> budget-gitleaks", mk(timed_out=True, report=one), "budget-gitleaks")
expect("G1 RSS kill -> budget-gitleaks", mk(killed="rss", report=one), "budget-gitleaks")
expect("G1 disk kill -> budget-disk", mk(killed="disk", report=one), "budget-disk")
expect("G2 stdout holds a line -> scanner-error", mk(out="hello\n", report=one), "scanner-error")
expect("G2 two stderr lines (SM41 lax grammar): valid WRN plus an ERR line -> scanner-error", mk(err=(WRN % 1) + "\n10:00AM ERR boom\n", report=one), "scanner-error")
expect("G2 WRN line without the timestamp (the rev 2 literal) -> scanner-error", mk(err="WRN leaks found: 1\n", report=one), "scanner-error")
expect("G2 WRN line with trailing text -> scanner-error", mk(err=(WRN % 1) + " extra\n", report=one), "scanner-error")
expect("G2 an ERR line only -> scanner-error", mk(rc=9, err="9:24AM ERR failed\n", report=one), "scanner-error")
expect("G3 rc 1 with a valid report and leaks (SM28) -> scanner-error", mk(rc=1, report=one), "scanner-error")
expect("G3 rc 2 -> scanner-error", mk(rc=2, err="", report=one), "scanner-error")
expect("G4 report missing on rc 0 (SM29) -> scanner-report-invalid", mk(rc=0, err="", report=None), "scanner-report-invalid")
expect("G4 report missing on rc 9 -> scanner-report-invalid", mk(report=None), "scanner-report-invalid")
expect("G4 report not JSON -> scanner-report-invalid", mk(report="{{"), "scanner-report-invalid")
expect("G4 report is an object -> scanner-report-invalid", mk(report="{}"), "scanner-report-invalid")
expect("G5 rc 0 with `[]` (needles are always planted) -> scanner-report-inconsistent", mk(rc=0, err="", report=[]), "scanner-report-inconsistent")
expect("G5 rc 0 with a non-empty report -> scanner-report-inconsistent", mk(rc=0, err="", report=one), "scanner-report-inconsistent")
expect("G6 rc 9 and no WRN line -> scanner-report-inconsistent", mk(err="", report=one), "scanner-report-inconsistent")
expect("G6 rc 9 and an empty report -> scanner-report-inconsistent", mk(report=[]), "scanner-report-inconsistent")
expect("G6 rc 9, WRN says 2, report has 1 -> scanner-report-inconsistent", mk(nfind=2, report=one), "scanner-report-inconsistent")
bad = dict(GOOD)
del bad["Fingerprint"]
expect("G7 a finding without one of the 18 keys -> scanner-report-invalid", mk(report=[bad]), "scanner-report-invalid")
expect("G7 a finding that is not an object -> scanner-report-invalid", mk(report=["x"]), "scanner-report-invalid")
case("V3 the key set is the 18 keys of the 8.30.1 shape", len(eng.REPORT_KEYS) == 18)

if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP V4.. real-binary legs: SCAN_ENGINE_GITLEAKS absent")
    print("RESULT %d/%d (real legs skipped)" % (sum(results), len(results)))
    sys.exit(0 if all(results) else 1)

# --- scanner-tool matrix (real binary) -------------------------------------------------------------------------
tok = fx.rand_ghp()
r = fx.Repo(os.path.join(SCRATCH, "src"))
r.write("sub/a.txt", 'token = "%s"\n' % tok)
r.commit("c")
sc = os.path.join(SCRATCH, "scr")
os.makedirs(sc)
c = eng.new_ctx(sc, B)
work = os.path.join(sc, "work")
os.makedirs(work)
d = eng.discover(c, r.path)
refs = eng.list_refs(c, d)
objs = eng.list_objects(c, d)
l_src = eng.list_stored_ids(c, d, eng.list_stores(c, d))
m = eng.init_mirror(c, d)
eng.transfer(c, d, m, [x[0] for x in refs], objs, l_src=l_src)
res = eng.run_gitleaks(c, BIN, "history", CONF, work, target=m.path)
try:
    v = eng.validate(res)
    case("V4 a real leaks run passes G2 (the regex needs the timestamp; SM40) and G6", v.n == 1)
except eng.EngineError as e:
    case("V4 a real leaks run validates", False, e.reason)
# a git wrapper that writes a benign warning on `log`: gitleaks discards the findings; G2 must say scanner-error
wd = os.path.join(SCRATCH, "wrapgit")
os.makedirs(wd)
with open(os.path.join(wd, "git"), "w") as fh:
    fh.write('#!/bin/sh\ncase " $* " in *" log "*) echo "warning: benign" >&2;; esac\nexec /usr/bin/git "$@"\n')
os.chmod(os.path.join(wd, "git"), 0o755)
c2 = eng.new_ctx(sc, B)
c2.git = os.path.join(wd, "git")
res = eng.run_gitleaks(c2, BIN, "history", CONF, work, target=m.path)
expect("V5 stderr warning on `git log` with needles present: ERROR scanner-error (SM27 falls to scanner-report-inconsistent)", res, "scanner-error")
# malformed config -> rc 1, no report
badconf = os.path.join(SCRATCH, "bad.toml")
open(badconf, "w").write("this is [not toml\n")
res = eng.run_gitleaks(c, BIN, "history", badconf, work, target=m.path)
expect("V6 a malformed config copy: rc 1 -> scanner-error", res, "scanner-error")
# clean mirror: rc 0, report `[]` -> G5
r2 = fx.Repo(os.path.join(SCRATCH, "clean"))
r2.write("a.txt", "nothing here\n")
r2.commit("c")
c3 = eng.new_ctx(sc, B)
d3 = eng.discover(c3, r2.path)
refs3 = eng.list_refs(c3, d3)
objs3 = eng.list_objects(c3, d3)
m3 = eng.init_mirror(c3, d3)
eng.transfer(c3, d3, m3, [x[0] for x in refs3], objs3, l_src=eng.list_stored_ids(c3, d3, eng.list_stores(c3, d3)))
res = eng.run_gitleaks(c3, BIN, "history", CONF, work, target=m3.path)
expect("V7 a real clean run (rc 0, `[]`) -> scanner-report-inconsistent (G5; needles are always planted)", res, "scanner-report-inconsistent")
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
