#!/usr/bin/env python3
"""test_states_runner_skip.py -- B8 regression for states_mutation_runner.py (rc 77 SKIP when the Go module
cache lacks a dependency under GOPROXY=off; a broken source is never skipped).
Method : the real runner imported by path; module_cache_lacks_dependency() judged on the real B5 failure text
         (positive), on a compiler-error text and a "[build failed]" text (negative controls: must be False),
         and the real runner driven end to end with a stand-in `go` first on PATH that prints those texts
         (gate-logic scope: it proves the runner's decision, not that go works).
Exit 0 when every check passes."""
import importlib.util, os, stat, subprocess, sys, tempfile, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
RUNNER = os.path.join(HERE, "states_mutation_runner.py")
spec = importlib.util.spec_from_file_location("smr", RUNNER)
smr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(smr)

SETUP = ("go: downloading github.com/mattn/go-sqlite3 v1.14.48\n# pkg\ncmd/workable-items/db.go:19:2: "
         "module lookup disabled by GOPROXY=off\nFAIL\tpkg/cmd/workable-items [setup failed]\nFAIL\n")
COMPILE = "# pkg\ncmd/workable-items/db.go:19:2: undefined: foo\nFAIL\tpkg/cmd/workable-items [build failed]\nFAIL\n"
MIXED = SETUP + "cmd/workable-items/x.go:5:3: syntax error\n"
BUILDVETO = SETUP.replace("[setup failed]", "[setup failed]\nFAIL\tpkg/other [build failed]")
NOFIND = SETUP.replace("module lookup disabled by GOPROXY=off", "cannot find module providing package example.invalid/x: module lookup disabled by GOPROXY=off")
ONLY_SETUP = "FAIL\tpkg/cmd/workable-items [setup failed]\nsome other reason\nFAIL\n"
ONLY_LOOKUP = "cmd/workable-items/db.go:19:2: module lookup disabled by GOPROXY=off\nFAIL\n"
fails = 0
def check(name, cond):
    global fails
    print(("ok " if cond else "NOT ok ") + name)
    if not cond:
        fails += 1

check("setup failure by GOPROXY=off is a missing-cache topology", smr.module_cache_lacks_dependency(SETUP) is True)
check("compile error is not a topology skip", smr.module_cache_lacks_dependency(COMPILE) is False)
check("setup failure mixed with a source diagnostic is not skipped", smr.module_cache_lacks_dependency(MIXED) is False)
check("a [build failed] line next to the setup failure vetoes the skip", smr.module_cache_lacks_dependency(BUILDVETO) is False)
check("a missing package of the source (cannot find module providing package) is not skipped", smr.module_cache_lacks_dependency(NOFIND) is False)
check("[setup failed] without the GOPROXY=off lookup text is not a skip", smr.module_cache_lacks_dependency(ONLY_SETUP) is False)
check("the GOPROXY=off lookup text without [setup failed] is not a skip", smr.module_cache_lacks_dependency(ONLY_LOOKUP) is False)
check("empty output is not a skip", smr.module_cache_lacks_dependency("") is False)

tmp = tempfile.mkdtemp(prefix="smr_skip_")
try:
    def drive(text, goexit=1):
        b = os.path.join(tmp, "bin"); os.makedirs(b, exist_ok=True)
        g = os.path.join(b, "go")
        with open(g, "w") as f:
            f.write("#!/bin/sh\ncat <<'EOT'\n" + text + "EOT\nexit %d\n" % goexit)
        os.chmod(g, os.stat(g).st_mode | stat.S_IXUSR)
        env = dict(os.environ, PATH=b + os.pathsep + os.environ["PATH"])
        p = subprocess.run([sys.executable, "-I", RUNNER, "--only", "none"], env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, text=True, timeout=300)  # host-limit: test-fixture bound on a stand-in go run of the SKIP check
        return p.returncode, p.stdout
    rc, out = drive(SETUP)
    check("runner exits 77 with the closed-set SKIP line on a missing cache", rc == 77 and out.rstrip().splitlines()[-1] == "SKIP reason=topology_unsupported")
    rc, out = drive(COMPILE)
    check("runner still FAILs (rc 2) on a broken source", rc == 2 and "CONTROL FAILED" in out)
    rc, out = drive(SETUP, goexit=0)
    check("a passing control (go exit 0) is never turned into a skip", rc != 77)
finally:
    shutil.rmtree(tmp, ignore_errors=True)
print("=== states_mutation_runner skip: fail=%d ===" % fails)
sys.exit(1 if fails else 0)
