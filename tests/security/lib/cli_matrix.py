#!/usr/bin/env python3
"""Engine command line matrix (design rev 3, 4.12, T20). Run by test_scan_engine_cli.sh.
Usage: python3 -I cli_matrix.py <repo root> <scratch> [engine path]   env SCAN_ENGINE_GITLEAKS = the real scanner."""
import importlib.util
import os
import shutil
import subprocess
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
if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP scanner-binary-absent")
    sys.exit(0)


def run(args, env_extra=None, cwd=None):
    home = os.path.join(SCRATCH, "home")
    os.makedirs(home, exist_ok=True)
    env = {"PATH": "/usr/bin:/bin", "HOME": home, "LC_ALL": "C", "TMPDIR": SCRATCH,
           "SCAN_ENGINE_GITLEAKS": BIN}
    env.update(env_extra or {})
    r = subprocess.run(["python3", "-I", ENGINE] + args, env=env, cwd=cwd or SCRATCH, capture_output=True, timeout=900)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    return r.returncode, r.stdout.decode("utf-8", "replace"), r.stderr.decode("utf-8", "replace")


def has(out, line):
    return any(l.startswith(line) for l in out.splitlines())


clean = fx.build_clean(SCRATCH)
leak = fx.build_workfile(SCRATCH)
tok = leak.tokens["ghp"]

rc, out, err = run(["history", "--front", "S", clean.path])
case("C1 history, clean repository -> exit 0 and VERDICT: PASS", rc == 0 and has(out, "VERDICT: PASS"), "%d %s %s" % (rc, out[:200], err[:200]))
rc, out, err = run(["history", "--front", "S", leak.path])
case("C2 history, planted token -> exit 1 and VERDICT: FAIL", rc == 1 and has(out, "VERDICT: FAIL"), "%d %s %s" % (rc, out[:200], err[:200]))
case("C2b the token value is never printed", tok not in out and tok not in err)
ev = os.path.join(SCRATCH, "ev")
rc, out, err = run(["history", "--front", "S", "--evidence", ev, leak.path])
fj = os.path.join(ev, "findings.json")
case("C3 --evidence writes findings.json (redacted: no token value)",
     os.path.isfile(fj) and tok not in open(fj).read() and len(open(fj).read()) > 2, "%d %s" % (rc, err[:200]))
rc, out, err = run(["dir", "--front", "S", clean.path])
case("C4 dir mode, clean tree -> exit 0", rc == 0 and has(out, "VERDICT: PASS"), "%d %s %s" % (rc, out[:200], err[:200]))
rc, out, err = run(["dir", "--front", "S", leak.path])
case("C5 dir mode, planted token -> exit 1", rc == 1 and has(out, "VERDICT: FAIL"), "%d %s %s" % (rc, out[:200], err[:200]))
other = os.path.join(SCRATCH, "other.toml")
shutil.copy(os.path.join(ROOT, "config", "security", "gitleaks_history.toml"), other)
rc, out, err = run(["history", "--front", "S", "--config", other, clean.path])
case("C6 a caller --config other than the vendored file is refused (exit 2, usage)", rc == 2, "%d %s" % (rc, out[:200]))
rc, out, err = run(["history", "--front", "S", "--config", other, clean.path], {"SCAN_ENGINE_TEST_CONFIG": "1"})
case("C7 SCAN_ENGINE_TEST_CONFIG allows it and says TEST-CONFIG", rc == 0 and "TEST-CONFIG" in out, "%d %s" % (rc, out[:300]))
fake = os.path.join(SCRATCH, "fakegl")
with open(fake, "w") as fh:
    fh.write("#!/bin/sh\nexit 0\n")
os.chmod(fake, 0o755)
rc, out, err = run(["history", "--front", "S", clean.path], {"SCAN_ENGINE_GITLEAKS": fake})
case("C8 a scanner whose sha256 is not the pinned one is refused (S exit 2 / scanner-missing)", rc == 2 and "scanner-missing" in out, "%d %s" % (rc, out[:300]))
rc, out, err = run(["history", "--front", "S", clean.path], {"SCAN_ENGINE_GITLEAKS": fake, "SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER": "1"})
case("C8c the test-only unpinned-scanner switch waives the pin (no scanner-missing; the fake then fails as a scanner error)", "scanner-missing" not in out and rc == 2, "%d %s" % (rc, out[:300]))
rc, out, err = run(["history", "--front", "H", clean.path], {"SCAN_ENGINE_GITLEAKS": fake, "SCRATCH": SCRATCH})
case("C8b the same under the H front end maps to exit 4", rc == 4, "%d" % rc)
rc, out, err = run(["history", "--front", "S", os.path.join(SCRATCH, "nope")])
case("C9 a missing path is exit 2", rc == 2, "%d %s" % (rc, out[:200]))
rc, out, err = run(["bogus"])
case("C10 an unknown mode is exit 2", rc == 2)
ign = os.path.join(SCRATCH, "ign")
open(ign, "w").write("")
rc, out, err = run(["history", "--front", "S", "--gitleaks-ignore", ign, leak.path])
case("C11 an explicit empty -i file still FAILs the planted token", rc == 1, "%d" % rc)
# C12: an orphan tree (no commit or ref reaches it) holding a file whose NAME alone trips a path-only scanner rule (.p12).
# Only wrapping the loose tree itself gives the scanner that path; the blob alone is wrapped under its object id.
orp = fx.Repo(os.path.join(SCRATCH, "orphan_p12"))
orp.write("a.txt", "a\n")
orp.commit("base")
ob = orp.blob("not a secret by content\n")
orp.git("mktree", inp=("100644 blob %s\tkey.p12\n" % ob).encode())
rc, out, err = run(["history", "--front", "S", orp.path])
case("C12 an orphan tree holding a path-only-rule file (key.p12) FAILs as an orphan finding", rc == 1 and "orphan=1" in out, "%d %s" % (rc, out[:200]))
# C13: a path that turns from a symlink into a regular file in a later commit: that diff is a type change (status T) whose
# added lines carry the secret. A --diff-filter that excludes `t` would drop it (design 7.4 SM1).
tcr = fx.Repo(os.path.join(SCRATCH, "tc_l2f"))
tcr.write("a.txt", "a\n")
os.symlink("a.txt", os.path.join(tcr.path, "lnk"))
tcr.git("add", "-A")
tcr.commit("symlink")
os.unlink(os.path.join(tcr.path, "lnk"))
tcr.write("lnk", 'token = "%s"\n' % fx.rand_ghp())
tcr.commit("symlink becomes a regular file")
rc, out, err = run(["history", "--front", "S", tcr.path])
case("C13 a secret added by a symlink-to-file type change FAILs the scan", rc == 1, "%d %s" % (rc, out[:200]))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
