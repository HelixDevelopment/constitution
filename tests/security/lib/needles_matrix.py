#!/usr/bin/env python3
"""Needle matrix (design rev 3, 4.11, SM14, SM30, T13). Run by test_scan_engine_needles.sh.
Usage: python3 -I needles_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real legs.
Gate-logic legs use a fake calibrate callable and synthetic findings; real legs plant needles in a real mirror / tree and run
the real gitleaks 8.30.1 with the generated trusted config (values are never printed)."""
import importlib.util
import json
import os
import subprocess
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
    eng.plant_needles, eng.check_needles, eng.calibrated_value
except Exception as e:
    print("FAIL N0 engine has the T13 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")
GENV = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"}


def fake_calibrate(calls):
    def f(text):
        calls.append(text)
        rule = "github-pat" if "ghp_" in text else "github-app-token" if "ghu_" in text else "generic-api-key"
        return 9, [{"RuleID": rule}]
    return f


# --- gate logic ------------------------------------------------------------------------------------------------
calls, calls_b = [], []
os.makedirs(os.path.join(SCRATCH, "t_a"))
os.makedirs(os.path.join(SCRATCH, "t_b"))
ns1 = eng.plant_needles(None, "dir", fake_calibrate(calls), tree=os.path.join(SCRATCH, "t_a"))
ns2 = eng.plant_needles(None, "dir", fake_calibrate(calls_b), tree=os.path.join(SCRATCH, "t_b"))
case("N1 every needle value is calibrated before planting (SM30 constant needle / skipped calibration)",
     ns1.calibrations == len(calls) and len(calls) == sum(len(n.values) for n in ns1.needles) and len(calls) >= len(eng.DIR_KINDS) - 2,
     "cal=%d calls=%d" % (ns1.calibrations, len(calls)))
case("N2 values differ per run and per needle", not (ns1.all_values() & ns2.all_values())
     and len(ns1.all_values()) == sum(len(n.values) for n in ns1.needles))
case("N3 the dir needles sit under .scan-needles-<random>/ and are absent from the tree outside it",
     ns1.dirname.startswith(".scan-needles-") and os.listdir(os.path.join(SCRATCH, "t_a")) == [ns1.dirname])
tries = []


def flaky(text):
    tries.append(1)
    return (0, []) if len(tries) < 3 else fake_calibrate([])(text)


v = eng.calibrated_value("ghp", flaky)
case("N4 a value that fails calibration is regenerated (3rd draw accepted)", len(tries) == 3 and v.startswith("ghp_") and len(v) == 40)
try:
    eng.calibrated_value("generic", lambda t: (0, []))
    case("N5 six failed draws -> ERROR needle-calibration", False, "no error")
except eng.EngineError as e:
    case("N5 five failed draws -> ERROR needle-calibration", e.reason == "needle-calibration")


def synth(ns, drop=None, rule_override=None, neg=False):
    out = []
    for n in ns.needles:
        if n.kind == drop:
            continue
        for val, rule in n.values.items():
            out.append({"RuleID": (rule_override or rule) if n.kind == rule_override_kind[0] else rule, "Secret": val, "Match": val})
    if neg:
        out.append({"RuleID": "generic-api-key", "Secret": "a" * 32, "Match": "api_key = " + "a" * 32})
    return out


rule_override_kind = [""]
extra = {"RuleID": "x", "Secret": "unrelated", "Match": "unrelated"}
rest = eng.check_needles(synth(ns1) + [extra], ns1)
case("N6 check_needles removes exactly the needle findings and keeps the others", rest == [extra], str(rest)[:80])
for kind in ("path-bb", "inline-allow", "big"):
    try:
        eng.check_needles(synth(ns1, drop=kind), ns1)
        case("N7 missing %s -> needle-missing" % kind, False, "no error")
    except eng.EngineError as e:
        case("N7 missing %s -> needle-missing:%s" % (kind, kind), e.reason == "needle-missing:" + kind, e.reason)
rule_override_kind[0] = "path-bb"
try:
    eng.check_needles(synth(ns1, rule_override="github-pat"), ns1)
    case("N8 wrong RuleID -> needle-misclassified", False, "no error")
except eng.EngineError as e:
    case("N8 wrong RuleID (generic needle reported as github-pat) -> needle-misclassified:path-bb", e.reason == "needle-misclassified:path-bb", e.reason)
try:
    eng.check_needles(synth(ns1, neg=True), ns1)
    case("N9 neg needle found -> needle-misclassified:neg", False, "no error")
except eng.EngineError as e:
    case("N9 neg needle found -> needle-misclassified:neg", e.reason == "needle-misclassified:neg", e.reason)
try:
    eng.check_needles(synth(ns1), ns1, class_of=lambda f: "src")
    case("N10 needle finding mapped to class src -> needle-misclassified", False, "no error")
except eng.EngineError as e:
    case("N10 needle finding in the wrong class -> needle-misclassified", e.reason.startswith("needle-misclassified:"), e.reason)

if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP N11.. real-binary legs: SCAN_ENGINE_GITLEAKS absent")
    print("RESULT %d/%d (real legs skipped)" % (sum(results), len(results)))
    sys.exit(0 if all(results) else 1)

# --- real binary -----------------------------------------------------------------------------------------------
COMMON = ["--no-banner", "--no-color", "-l", "warn", "-c", CONF, "--ignore-gitleaks-allow", "--exit-code", "9",
          "--report-format", "json"]


def gl(argv, cwd, stdin=None):
    CTR[0] += 1
    rep = os.path.join(SCRATCH, "rep%d.json" % CTR[0])
    ign = os.path.join(SCRATCH, "ign%d" % CTR[0])
    open(ign, "w").close()
    os.chmod(ign, 0o600)
    r = subprocess.run([BIN] + argv + COMMON + ["-i", ign, "--report-path", rep], cwd=cwd, input=stdin, capture_output=True,
                       env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH}, timeout=600)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    try:
        found = json.load(open(rep))
    except Exception:
        found = []
    return r.returncode, found


def calibrate(text):
    return gl(["stdin"], SCRATCH, text.encode())


# dir mode
tdir = os.path.join(SCRATCH, "tdir")
os.makedirs(tdir)
nsd = eng.plant_needles(None, "dir", calibrate, tree=tdir)
rc, found = gl(["dir", "."], tdir)
try:
    rem = eng.check_needles(found, nsd)
    case("N11 real gitleaks `dir .`: every dir needle found with its target rule, neg absent, nothing else", rc == 9 and rem == [],
         "rc=%s rest=%d" % (rc, len(rem)))
except eng.EngineError as e:
    case("N11 real gitleaks dir needles", False, e.reason)

# history mode through a real mirror
r = fx.Repo(os.path.join(SCRATCH, "src"))
r.write("a.txt", "plain\n")
r.commit("base")
sc = os.path.join(SCRATCH, "scn")
os.makedirs(sc)
c = eng.new_ctx(sc, B)
d = eng.discover(c, r.path)
refs = eng.list_refs(c, d)
objs = eng.list_objects(c, d)
l_src = eng.list_stored_ids(c, d, eng.list_stores(c, d))
m = eng.init_mirror(c, d)
eng.transfer(c, d, m, [x[0] for x in refs], objs, l_src=l_src)
nsh = eng.plant_needles(c, "history", calibrate, m=m)
types = eng.mirror_types(c, m)
eng.wrap(c, m, types)
types = eng.mirror_types(c, m)
eng.dump_meta(c, m, types, d.fmt, [(x[0], x[2]) for x in refs])
rc, found = gl(["git", m.path, "--log-opts", "--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"], c.empty)
try:
    rem = eng.check_needles(found, nsh)
    case("N12 real gitleaks `git` over the mirror: every history needle found with its target rule, neg absent, nothing else",
         rc == 9 and rem == [], "rc=%s rest=%d" % (rc, len(rem)))
except eng.EngineError as e:
    case("N12 real gitleaks history needles", False, e.reason)
# mutation of the needle kind: removing a planted ref makes the needle missing for the ref-only kinds
case("N13 history needles cover the implemented kinds", {n.kind for n in nsh.needles} == set(eng.HISTORY_KINDS))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
