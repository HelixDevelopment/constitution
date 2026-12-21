#!/usr/bin/env python3
"""gitleaks invocation matrix (design rev 3, 4.7, SM23-SM26, SM32, SM44, T14). Run by test_scan_engine_gitleaks.sh.
Usage: python3 -I gitleaks_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real legs.
Static argv per mode; a fake scanner records argv, cwd, environment names and stdin; real legs re-measure the fingerprint forms."""
import importlib.util
import json
import os
import re
import stat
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
    eng.run_gitleaks, eng.gitleaks_argv, eng.GitleaksResult
except Exception as e:
    print("FAIL L0 engine has the T14 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")
COMMON_TAIL = ["--no-banner", "--no-color", "-l", "warn", "-c", CONF, "-i", "IGN", "--ignore-gitleaks-allow", "--exit-code", "9",
               "--report-format", "json", "--report-path", "REP"]
FORBIDDEN = ("--redact", "--max-target-megabytes", "-v", "--verbose", "--no-git", "--config", "--baseline-path", "--enable-rule")

# --- static argv -----------------------------------------------------------------------------------------------
for mode, head, tail in (("history", ["GL", "git", "MIRROR"], ["--log-opts", eng.HISTORY_LOG_OPTS]), ("dir", ["GL", "dir", "."], []),
                         ("stdin", ["GL", "stdin"], [])):
    a = eng.gitleaks_argv("GL", mode, CONF, "IGN", "REP", "MIRROR" if mode == "history" else None)
    case("L1-%s argv = subcommand + exactly the common flags (+ log-opts for history)" % mode, a == head + COMMON_TAIL + tail, str(a)[:200])
    case("L2-%s no forbidden flag (--redact, size caps, config overrides)" % mode, not any(f in a for f in FORBIDDEN), str(a)[:120])
case("L3 the history log-opts are exactly the 4.7 string", eng.HISTORY_LOG_OPTS == "--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames")

# --- fake scanner ----------------------------------------------------------------------------------------------
REC = os.path.join(SCRATCH, "rec")
os.makedirs(REC)
FAKE = os.path.join(SCRATCH, "fake_gitleaks")
with open(FAKE, "w") as fh:
    fh.write('#!/bin/sh\nprintf "%s\\n" "$@" > ' + REC + '/argv\npwd > ' + REC + '/cwd\nenv | sed "s/=.*//" | sort > ' + REC + '/envnames\ncat > ' + REC +
             '/stdin\nexit 9\n')
os.chmod(FAKE, 0o755)
os.environ["GITLEAKS_CONFIG_TOML"] = "x"
os.environ["GITLEAKS_CONFIG"] = "y"
sc = os.path.join(SCRATCH, "scf")
os.makedirs(sc)
ctx = eng.new_ctx(sc, B)
work = os.path.join(sc, "work")
os.makedirs(work)
tree = os.path.join(SCRATCH, "tree")
os.makedirs(tree)


def rd(n):
    return open(os.path.join(REC, n)).read()


for mode in ("history", "dir", "stdin"):
    # stale report of an earlier run must not survive
    res = eng.run_gitleaks(ctx, FAKE, mode, CONF, work, target=os.path.join(SCRATCH, "mir") if mode == "history" else None,
                           tree=tree if mode == "dir" else None, stdin_text="line one\n" if mode == "stdin" else None)
    argv = rd("argv").split("\n")[:-1]
    case("L4-%s the process got the argv the builder produced" % mode, argv == res.argv[1:], str(argv)[:100])
    case("L5-%s cwd = staged root for dir, the empty cwd otherwise" % mode,
         rd("cwd").strip() == (os.path.realpath(tree) if mode == "dir" else os.path.realpath(ctx.empty)), rd("cwd").strip())
    names = set(rd("envnames").split())
    case("L6-%s no GITLEAKS_* and no inherited variable reaches the scanner" % mode,
         not any(n.startswith("GITLEAKS_") for n in names) and "GIT_CONFIG_GLOBAL" in names and "HOME" in names, sorted(names)[:12])
    ign = res.argv[res.argv.index("-i") + 1]
    case("L7-%s the default ignore file is empty, 0600, inside the raw dir" % mode,
         os.path.getsize(ign) == 0 and stat.S_IMODE(os.stat(ign).st_mode) == 0o600 and ign.startswith(os.path.join(work, "raw")))
    case("L8-%s rc 9 passed through, no raw report invented" % mode, res.rc == 9 and not os.path.exists(res.report_path))
case("L9 stdin mode delivers the calibration line", rd("stdin") == "line one\n")

# stale report removal
raw = os.path.join(work, "raw")
ctx.counter += 0
stale = os.path.join(raw, "report.%d.json" % (ctx.counter + 1))
open(stale, "w").write("[]")
res = eng.run_gitleaks(ctx, FAKE, "stdin", CONF, work, stdin_text="x\\n")
case("L10 a stale report file at the report path is removed before the run", not os.path.exists(stale) and res.report_path == stale, res.report_path)

# missing binary / bad mode
try:
    eng.gitleaks_argv("GL", "bogus", CONF, "I", "R")
    case("L11 unknown mode refused", False, "no error")
except eng.EngineError as e:
    case("L11 unknown mode refused (internal)", e.reason == "internal")

if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP L12.. real-binary legs: SCAN_ENGINE_GITLEAKS absent")
    print("RESULT %d/%d (real legs skipped)" % (sum(results), len(results)))
    sys.exit(0 if all(results) else 1)

# --- real binary: fingerprint forms and G2 stderr shape -----------------------------------------------------------
tok = fx.rand_ghp()
r = fx.Repo(os.path.join(SCRATCH, "src"))
r.write("sub/a.txt", 'token = "%s"\n' % tok)
r.commit("c")
sc2 = os.path.join(SCRATCH, "scr")
os.makedirs(sc2)
c2 = eng.new_ctx(sc2, B)
work2 = os.path.join(sc2, "work")
os.makedirs(work2)
d = eng.discover(c2, r.path)
refs = eng.list_refs(c2, d)
objs = eng.list_objects(c2, d)
l_src = eng.list_stored_ids(c2, d, eng.list_stores(c2, d))
m = eng.init_mirror(c2, d)
eng.transfer(c2, d, m, [x[0] for x in refs], objs, l_src=l_src)
res = eng.run_gitleaks(c2, BIN, "history", CONF, work2, target=m.path)
rep = json.load(open(res.report_path))
fps = [f["Fingerprint"] for f in rep]
err = open(res.stderr_path).read().strip()
case("L12 history: one finding, rc 9, stderr one WRN line of the G2 form, stdout empty",
     res.rc == 9 and len(rep) == 1 and res.stdout_bytes == 0 and re.fullmatch(r"\d{1,2}:\d{2}(AM|PM) WRN leaks found: 1", re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]", "", err)) is not None,
     "rc=%s n=%d err=%r" % (res.rc, len(rep), err[:60]))
case("L13 history fingerprint form = <40-hex commit>:<path>:<rule>:<line>", len(fps) == 1 and re.fullmatch(r"[0-9a-f]{40}:sub/a\.txt:github-pat:1", fps[0]) is not None, str(fps)[:100])
td = os.path.join(SCRATCH, "tree2")
os.makedirs(os.path.join(td, "sub"))
open(os.path.join(td, "sub", "a.txt"), "w").write('token = "%s"\n' % tok)
res = eng.run_gitleaks(c2, BIN, "dir", CONF, work2, tree=td)
fps = [f["Fingerprint"] for f in json.load(open(res.report_path))]
case("L14 dir fingerprint form = <relative path>:<rule>:<line> (no scratch path)", res.rc == 9 and fps == ["sub/a.txt:github-pat:1"], str(fps)[:100])
res = eng.run_gitleaks(c2, BIN, "stdin", CONF, work2, stdin_text='token = "%s"\n' % tok)
rep = json.load(open(res.report_path))
case("L15 stdin calibration: rc 9, one finding with the github-pat rule", res.rc == 9 and len(rep) == 1 and rep[0]["RuleID"] == "github-pat")
# inline allow is reported (SM32) and the env config is ignored (SM25)
open(os.path.join(td, "sub", "allow.txt"), "w").write('token = "%s" # gitleaks:allow\n' % fx.rand_ghp())
res = eng.run_gitleaks(c2, BIN, "dir", CONF, work2, tree=td)
rep = json.load(open(res.report_path))
case("L16 `gitleaks:allow` lines are reported (--ignore-gitleaks-allow in force)", any(f["File"].endswith("allow.txt") for f in rep), str([f["File"] for f in rep]))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
