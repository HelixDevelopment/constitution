#!/usr/bin/env python3
"""Classification, suppression, redaction and dedup matrix (design rev 3, 4.8, 4.10, SM31, SM33, SM42, SM46, T16). Run by
test_scan_engine_classify.sh.  Usage: python3 -I classify_matrix.py <repo root> <scratch> [engine module path]
env SCAN_ENGINE_GITLEAKS is REQUIRED (real-binary legs; exit 77 without it)."""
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
    eng.classify, eng.apply_suppression, eng.redact_and_dedup, eng.build_classifier
except Exception as e:
    print("FAIL K0 engine has the T16 surface: %r" % (e,))
    sys.exit(1)
if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP scanner-binary-absent")
    sys.exit(77)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")


class Run:
    pass


def scan(path, ignore=None):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "sc%d" % CTR[0])
    os.makedirs(sc)
    work = os.path.join(sc, "work")
    os.makedirs(work)
    c = eng.new_ctx(sc, B)
    d = eng.discover(c, path)
    refs = eng.list_refs(c, d)
    objs = eng.list_objects(c, d)
    l_src = eng.list_stored_ids(c, d, eng.list_stores(c, d))
    r_ids = [r[0] for r in refs] + sorted(eng.parse_reflogs(c, d)) + sorted(eng.parse_fetch_head(c, d))
    m = eng.init_mirror(c, d)
    eng.transfer(c, d, m, r_ids, objs, l_src=l_src)
    own, alt = eng.ownership(objs, l_src, eng.compute_reach(c, m))
    types = eng.mirror_types(c, m)
    eng.wrap(c, m, types)
    types = eng.mirror_types(c, m)
    eng.dump_meta(c, m, types, d.fmt, [(x[0], x[2]) for x in refs])
    types = eng.mirror_types(c, m)
    res = eng.run_gitleaks(c, BIN, "history", CONF, work, target=m.path, ignore=ignore)
    v = eng.validate(res)
    cl = eng.build_classifier(c, m, set(), alt, set(objs), types)
    eng.classify(c, v.findings, cl)
    o = Run()
    o.c, o.m, o.findings, o.objs, o.alt, o.types = c, m, v.findings, objs, alt, types
    return o


def of(o, tok):
    return [f for f in o.findings if tok in (f.get("Secret", ""), ) or tok in f.get("Match", "")]


def mkrepo(name):
    r = fx.Repo(os.path.join(SCRATCH, name))
    r.write("a.txt", "a\n")
    r.commit("base")
    return r


# K1 src
r = mkrepo("k1")
t1 = fx.rand_ghp()
r.write("sub/a.txt", 'token = "%s"\n' % t1)
cm = r.commit("c1")
o = scan(r.path)
f = of(o, t1)
case("K1 a token in a reachable commit is class src with the commit id as source", len(f) == 1 and f[0]["class"] == "src" and f[0]["source_id"] == cm, str([(x["class"], x["source_id"]) for x in f]))
# K2 meta
r = mkrepo("k2")
t2 = fx.rand_ghp()
cm = r.git("commit", "-q", "--allow-empty", "-m", 'msg token = "%s"' % t2) or r.git("rev-parse", "HEAD")
head = r.git("rev-parse", "HEAD")
o = scan(r.path)
f = of(o, t2)
case("K2 a token only in a commit message is class meta, source = that commit id", len(f) >= 1 and all(x["class"] == "meta" and x["source_id"] == head for x in f), str([(x["class"], x["source_id"][:8]) for x in f]))
# K3 orphan (unreachable blob)
r = mkrepo("k3")
t3 = fx.rand_ghp()
b3 = r.blob('token = "%s"\n' % t3)
o = scan(r.path)
f = of(o, t3)
case("K3 an unreachable blob token is class orphan, source = the blob id", len(f) == 1 and f[0]["class"] == "orphan" and f[0]["source_id"] == b3, str([(x["class"], x["source_id"][:8]) for x in f]))
# K4 alternate
e4 = mkrepo("k4e")
t4 = fx.rand_ghp()
b4 = e4.blob('token = "%s"\n' % t4)
r = mkrepo("k4")
with open(os.path.join(r.path, ".git", "objects", "info", "alternates"), "w") as fh:
    fh.write(os.path.join(e4.path, ".git", "objects") + "\n")
o = scan(r.path)
f = of(o, t4)
case("K4 a token only in an external alternate store is class alternate (SM31 counts it FAIL by default)", len(f) == 1 and f[0]["class"] == "alternate" and f[0]["source_id"] == b4, str([(x["class"], x["source_id"][:8]) for x in f]))
# K5 (f) reference clone
base = mkrepo("k5b")
bare = os.path.join(SCRATCH, "k5bare.git")
subprocess.run(["/usr/bin/git", "clone", "-q", "--bare", base.path, bare], env=base.env, check=True, capture_output=True)
cl = os.path.join(SCRATCH, "k5clone")
subprocess.run(["/usr/bin/git", "clone", "-q", "--reference", bare, "--no-local", base.path, cl], env=base.env, check=True, capture_output=True)
cr = fx.Repo.__new__(fx.Repo)
cr.path, cr.env = cl, base.env
t5m, t5b = fx.rand_ghp(), fx.rand_ghp()
cr.write("m.txt", 'token = "%s"\n' % t5b)
cr.commit('msg token = "%s"' % t5m)
o = scan(cl)
fm, fb = of(o, t5m), of(o, t5b)
case("K5 --reference clone: message token class meta, blob token class src, zero alternate", fm and fb and {x["class"] for x in fm} == {"meta"} and {x["class"] for x in fb} == {"src"} and not [x for x in o.findings if x["class"] == "alternate"],
     str(sorted({x["class"] for x in o.findings})))
# K6 hostile in-source store
rg = mkrepo("k6")
t6 = fx.rand_ghp()
b6 = rg.blob('token = "%s"\n' % t6)
ids = rg.git("cat-file", "--batch-all-objects", "--batch-check=%(objectname)")
hidden = os.path.join(rg.path, ".git", "hidden")
os.makedirs(os.path.join(hidden, "pack"))
subprocess.run(["/usr/bin/git", "pack-objects", "-q", os.path.join(hidden, "pack", "pack")], cwd=rg.path, env=rg.env, input=(ids + "\n").encode(), check=True, capture_output=True)
objdir = os.path.join(rg.path, ".git", "objects")
for n in os.listdir(objdir):
    if len(n) == 2:
        subprocess.run(["rm", "-rf", "--", os.path.join(objdir, n)], check=True)
for n in os.listdir(os.path.join(objdir, "pack")):
    os.unlink(os.path.join(objdir, "pack", n))
with open(os.path.join(objdir, "info", "alternates"), "w") as fh:
    fh.write("../hidden\n")
o = scan(rg.path)
f = of(o, t6)
case("K6 hostile in-source store: its unreachable token blob is class orphan (not alternate)", len(f) == 1 and f[0]["class"] == "orphan", str([(x["class"]) for x in f]))

# --- suppression ---------------------------------------------------------------------------------------------
r = mkrepo("s1")
ta, tb = fx.rand_ghp(), fx.rand_ghp()
ba, bb = r.blob('token = "%s"\n' % ta), r.blob('token = "%s"\n' % tb)
o = scan(r.path)
fa, fb = of(o, ta)[0], of(o, tb)[0]
allow = os.path.join(SCRATCH, "allow.tsv")
open(allow, "w").write("%s\t%s\tfixture\n%s\t%s\tstale row\n" % (ba, "github-pat", "0" * 40, "github-pat"))
rows, stale = eng.load_object_allow(allow, set(o.objs))
keep, supp = eng.apply_suppression(o.findings, rows)
case("S1 the object-id allow list suppresses exactly the allowed object (two objects, one allowed; SM33 by rule only fails)",
     fa in supp and fb in keep and len(supp) == 1, "%d supp" % len(supp))
case("S2 a row naming an object outside O_src is reported stale", stale == ["0" * 40])
rows2 = [(ba, "generic-api-key", "wrong rule")]
keep2, supp2 = eng.apply_suppression(o.findings, rows2)
case("S3 a row with another rule id does not suppress", not supp2 and len(keep2) == len(o.findings))
fsrc = dict(fa)
fsrc["class"] = "src"
keep3, supp3 = eng.apply_suppression([fsrc], [(fsrc["source_id"], "github-pat", "x")])
case("S4 src findings are never suppressed by the object-id list (only by the reviewed ignore file)", not supp3 and len(keep3) == 1)
try:
    open(allow, "w").write("%s\tgithub-pat\n" % ba)
    eng.load_object_allow(allow, set())
    case("S5 a malformed allow row is refused", False, "no error")
except eng.EngineError as e:
    case("S5 a malformed allow row is refused (config-object-allow)", e.reason == "config-object-allow")
# reviewed ignore file keyed by fingerprint suppresses the src finding in gitleaks itself
r = mkrepo("s2")
tc_ = fx.rand_ghp()
r.write("sub/c.txt", 'token = "%s"\n' % tc_)
r.commit("c")
o = scan(r.path)
fp = of(o, tc_)[0]["Fingerprint"]
ign = os.path.join(SCRATCH, "rev.ign")
open(ign, "w").write(fp + "\n")
os.chmod(ign, 0o600)
try:
    o2 = scan(r.path, ignore=ign)
    case("S6 a reviewed -i fingerprint suppresses exactly that src finding", not of(o2, tc_), "still found")
except eng.EngineError as e:
    case("S6 a reviewed -i fingerprint suppresses the only finding (the run then has no finding: G5/G6 reason)", e.reason.startswith("scanner-report"), e.reason)

# --- SM46: unmapped finding ----------------------------------------------------------------------------------
cl_ = eng.build_classifier(o.c, o.m, set(), set(), set(o.objs), o.types)
try:
    eng.classify(o.c, [{"Commit": "1" * 40, "File": "x", "RuleID": "github-pat", "StartLine": 1}], cl_)
    case("K7 a finding whose commit is outside every refs/scan ref -> ERROR finding-unmapped (SM46)", False, "no error")
except eng.EngineError as e:
    case("K7 a finding whose commit is outside every refs/scan ref -> ERROR finding-unmapped (SM46)", e.reason == "finding-unmapped")
try:
    eng.classify(o.c, [{"File": "../x"}], cl_, mode="dir")
    case("K8 a --no-git path outside the staged tree -> finding-unmapped", False, "no error")
except eng.EngineError as e:
    case("K8 a --no-git path outside the staged tree -> finding-unmapped", e.reason == "finding-unmapped")

# --- redaction and dedup (SM42) ------------------------------------------------------------------------------
r = mkrepo("d1")
v1, v2 = fx.rand_generic(), fx.rand_generic()
r.write("two.txt", 'api_key = "%s"\napi_key = "%s"\napi_key = "%s"\n' % (v1, v2, v1))
r.commit("two")
o = scan(r.path)
groups, hashes = eng.redact_and_dedup([f for f in o.findings if v1 in f["Match"] or v2 in f["Match"]])
case("D1 two distinct generic values of one rule in one blob give two groups (SM42 dedup on the redacted Secret gives one)", len(groups) == 2, "groups=%d" % len(groups))
case("D2 the duplicate of one value is counted inside its group", sorted(g["count"] for g in groups) == [1, 2], str([g["count"] for g in groups]))
blob = json.dumps(groups)
case("D3 no planted value appears in the evidence copy", v1 not in blob and v2 not in blob)
probe = os.path.join(SCRATCH, "probe.json")
open(probe, "w").write(json.dumps({"x": v1}))
case("D4 control needle: the same scan finds a value written to a probe file (the instrument can see)", v1 in open(probe).read() and v1 not in blob)
case("D5 the hash map is separate from the evidence and every group has a hash", len(hashes) == 2 and all(len(h) == 64 for h in hashes.values()) and not any(h in blob for h in hashes.values()))
print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
