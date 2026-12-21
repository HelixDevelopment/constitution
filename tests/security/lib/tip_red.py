#!/usr/bin/env python3
"""Record the RED baseline of design 7.5 (T8): run the TIP scanners S (gitleaks_run_scan.sh) and H (history_secret_scan.sh)
with the real gitleaks binary over every fixture of scan_fixtures.py and write one TSV row per (fixture, scanner):
fixture, scanner, expect, exit code, verdict. Verdict is MISS when the fixture holds a planted value (expect=find) and the
scanner exited 0 (a silent PASS with a token present = RED), HIT when it exited non-zero, CLEAN-OK for a clean fixture with
exit 0, HANG when the run hit the timeout. Values are never printed or written. Contained: env -i, mktemp HOME, timeouts,
process-group kill with a pgid > 1 guard (11.4.263).
Usage: python3 -I tip_red.py <repo root> <scratch dir> <out.tsv> [scripts root (default: repo root)]  env SCAN_ENGINE_GITLEAKS
"""
import importlib.util
import os
import shutil
import signal
import subprocess
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
SCRIPTS = sys.argv[4] if len(sys.argv) > 4 else ROOT
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
TIMEOUT = 150  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
if not BIN or not os.access(BIN, os.X_OK):
    print("tip_red: SCAN_ENGINE_GITLEAKS missing; real-binary legs SKIP (scanner-binary-absent)")
    sys.exit(77)
spec = importlib.util.spec_from_file_location("scan_fixtures", os.path.join(ROOT, "tests", "security", "lib", "scan_fixtures.py"))
fx = importlib.util.module_from_spec(spec)
sys.modules["scan_fixtures"] = fx
spec.loader.exec_module(fx)


def run(argv, env, cwd):
    p = subprocess.Popen(argv, cwd=cwd, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, start_new_session=True)
    try:
        return p.wait(timeout=TIMEOUT), False
    except subprocess.TimeoutExpired:
        pg = os.getpgid(p.pid)
        if isinstance(pg, int) and pg > 1 and pg != os.getpgrp():
            os.killpg(pg, signal.SIGKILL)
        else:
            p.kill()
        p.wait()
        return None, True


def verdict(f, rc, hung):
    if hung:
        return "HANG"
    if f.expect == "find":
        return "MISS" if rc == 0 else "HIT"
    return "CLEAN-OK" if rc == 0 else "NONZERO"


built = fx.build_all(os.path.join(SCRATCH, "fx"))
rows = []
for name, f in sorted(built.items()):
    for scanner in ("S", "H"):
        home = os.path.join(SCRATCH, "home_%s_%s" % (name, scanner))
        work = os.path.join(SCRATCH, "work_%s_%s" % (name, scanner))
        os.makedirs(home)
        os.makedirs(work)
        env = {"PATH": "/usr/bin:/bin:" + os.path.dirname(BIN), "HOME": home, "LC_ALL": "C", "GITLEAKS": BIN,
               "SCRATCH": work, "OUT": os.path.join(work, "out.tsv"), "TMPDIR": work}
        if scanner == "S":
            argv = ["/bin/bash", os.path.join(SCRIPTS, "scripts", "gitleaks", "gitleaks_run_scan.sh"), f.path]
        else:
            argv = ["/bin/bash", os.path.join(SCRIPTS, "scripts", "security", "history_secret_scan.sh"), f.path]
        rc, hung = run(argv, env, work)
        rows.append((name, scanner, f.expect, "timeout" if hung else str(rc), verdict(f, rc, hung)))
        print("%s\t%s\t%s\t%s\t%s" % rows[-1])
with open(OUT, "w") as fh:
    fh.write("fixture\tscanner\texpect\texit\tverdict\n")
    for r in rows:
        fh.write("\t".join(r) + "\n")
miss = sum(1 for r in rows if r[4] == "MISS")
print("summary: %d rows, %d MISS (silent PASS with a token present), %d HANG" % (
    len(rows), miss, sum(1 for r in rows if r[4] == "HANG")))
