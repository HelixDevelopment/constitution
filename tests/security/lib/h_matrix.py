#!/usr/bin/env python3
"""H front end matrix (design rev 3, 4.12, T21). Run by test_scan_engine_h.sh.
Usage: python3 -I h_matrix.py <repo root> <scratch>   env SCAN_ENGINE_GITLEAKS = the real scanner."""
import importlib.util
import os
import subprocess
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
HSS = os.path.join(ROOT, "scripts", "security", "history_secret_scan.sh")
if len(sys.argv) > 3:    # an engine copy (the mutation suite passes <copy>/scripts/security/lib/scan_engine.py): run ITS front end, not the live tree's
    HSS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[3]))), "history_secret_scan.sh")
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
results = []


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


spec = importlib.util.spec_from_file_location("scan_fixtures", os.path.join(ROOT, "tests", "security", "lib", "scan_fixtures.py"))
fx = importlib.util.module_from_spec(spec)
sys.modules["scan_fixtures"] = fx
spec.loader.exec_module(fx)
if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP scanner-binary-absent")
    sys.exit(0)
CTR = [0]


def run(args, env_extra=None, scratch=True, out=None):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "r%d" % CTR[0])
    os.makedirs(sc)
    env = {"PATH": "/usr/bin:/bin", "HOME": sc, "LC_ALL": "C", "SCAN_ENGINE_GITLEAKS": BIN}
    if scratch:
        env["SCRATCH"] = sc
        env["OUT"] = out or os.path.join(sc, "out.tsv")
    env.update(env_extra or {})
    r = subprocess.run(["bash", HSS] + args, env=env, cwd=sc, capture_output=True, timeout=900)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    return r.returncode, r.stdout.decode("utf-8", "replace"), r.stderr.decode("utf-8", "replace"), env.get("OUT", "")


clean = fx.build_clean(SCRATCH)
leak = fx.build_workfile(SCRATCH)
tok = leak.tokens["ghp"]
rc, out, err, tsv = run([clean.path])
case("H1 clean repository -> 0", rc == 0 and "VERDICT: PASS" in out, "%d %s %s" % (rc, out[:200], err[:200]))
rc, out, err, tsv = run([leak.path])
body = open(tsv).read() if os.path.exists(tsv) else ""
case("H2 planted token -> 1, TSV written and value-free", rc == 1 and body.strip() != "" and tok not in body and tok not in out + err, "%d %s" % (rc, out[:200]))
rc, out, err, tsv = run([clean.path, leak.path])
case("H3 second remote's history is scanned too -> 1", rc == 1, "%d %s" % (rc, out[:200]))
rc, out, err, _ = run(["https://user:pw@example.invalid/x.git"])
case("H4 a URL with credentials is refused (2), not printed", rc == 2 and "example.invalid" not in out + err, "%d" % rc)
rc, out, err, _ = run([clean.path], scratch=False)
case("H5 no SCRATCH -> 2", rc == 2, "%d" % rc)
rep = fx.build_replace_ref(SCRATCH)
rc, out, err, _ = run([rep.path])
case("H6 a replace ref is a finding -> 1 with REASON replace-refs", rc == 1 and "REASON: replace-refs" in out, "%d %s" % (rc, out[:300]))
rt = fx.build_ref_at_tree(SCRATCH)
rc, out, err, _ = run([rt.path])
case("H7 a ref at a tree is a finding -> 1 with REASON noncommit-refs", rc == 1 and "REASON: noncommit-refs" in out, "%d %s" % (rc, out[:300]))
kf = os.path.join(SCRATCH, "keys.env")
fd = os.open(kf, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as fh:
    fh.write("MY_KEY=%s\nSHORT=abc\nPLACE=YOUR_KEY_HERE_XXXX\n" % tok)
rc, out, err, tsv = run(["--keys-file", kf, "--exact-only", leak.path])
kt = open(tsv + ".keys.tsv").read() if os.path.exists(tsv + ".keys.tsv") else ""
case("H8 --keys-file --exact-only finds the value (1), names+counts only, no scanner needed",
     rc == 1 and "MY_KEY\t1" in kt and tok not in kt + out + err and "SHORT" in out + err, "%d %r %s" % (rc, kt, err[:200]))
rc, out, err, _ = run(["--keys-file", kf, "--exact-only", clean.path], {"SCAN_ENGINE_GITLEAKS": "/nonexistent"})
case("H8b exact-only on a clean repository -> 0 even with no scanner", rc == 0, "%d %s" % (rc, out[:200]))
os.chmod(kf, 0o644)
rc, out, err, _ = run(["--keys-file", kf, "--exact-only", clean.path])
case("H8c a keys file readable by others is refused (2)", rc == 2, "%d" % rc)
rc, out, err, _ = run(["--exact-only", clean.path])
case("H8d --exact-only without --keys-file -> 2", rc == 2, "%d" % rc)
sh = os.path.join(SCRATCH, "shallow")
subprocess.run(["git", "clone", "-q", "--depth", "1", "file://" + clean.path, sh], capture_output=True,
               env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null"})
two = fx.build_add_del(SCRATCH)
sh2 = os.path.join(SCRATCH, "shallow2")
subprocess.run(["git", "clone", "-q", "--depth", "1", "file://" + two.path, sh2], capture_output=True,
               env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null"})
rc, out, err, _ = run([sh2])
case("H9 a shallow source is INCONCLUSIVE (3) with REASON shallow-source", rc == 3 and "shallow-source" in out, "%d %s" % (rc, out[:300]))
rc, out, err, _ = run([clean.path], {"SCAN_ENGINE_GITLEAKS": "/nonexistent"})
case("H10 scanner missing -> 4", rc == 4, "%d %s" % (rc, out[:200]))
hb = fx.build_head_at_blob(SCRATCH)
rc, out, err, _ = run([hb.path])
case("H11 R1-2 an INCONCLUSIVE path (HEAD at a blob, source cannot be acquired) is exit 3 with VERDICT: INCONCLUSIVE, never 0 (RM15)",
     rc == 3 and "VERDICT: INCONCLUSIVE" in out, "%d %s" % (rc, out[:300]))
mt = fx.build_msg_token(SCRATCH)
rc, out, err, _ = run([mt.path])
case("H12 R1-1 a secret only in a commit message is exit 1 with VERDICT: FAIL (class meta), never 0 (RM1)",
     rc == 1 and "VERDICT: FAIL" in out and "meta=" in out and "meta=0" not in out, "%d %s" % (rc, out[:300]))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
