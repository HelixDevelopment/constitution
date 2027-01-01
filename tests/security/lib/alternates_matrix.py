#!/usr/bin/env python3
"""Reachability and ownership matrix at set level (design rev 3, 4.3, 7.2.5 (a)-(g), SM34, T11). Run by
test_scan_engine_alternates.sh.  Usage: python3 -I alternates_matrix.py <repo root> <scratch> [engine module path]
Each case builds real repositories with plain git, runs discover/list/transfer of the engine, and checks own / A_src
membership of the planted objects by object id (values are never printed)."""
import dataclasses
import importlib.util
import os
import subprocess
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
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
    eng.ownership
except Exception as e:
    print("FAIL A0 engine has the T11 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))


def run(path):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "sc%d" % CTR[0])
    os.makedirs(sc)
    c = eng.new_ctx(sc, B)
    d = eng.discover(c, path)
    refs = eng.list_refs(c, d)
    objs = eng.list_objects(c, d)
    stores = eng.list_stores(c, d)
    l_src = eng.list_stored_ids(c, d, stores)
    r_ids = [r[0] for r in refs] + sorted(eng.parse_reflogs(c, d)) + sorted(eng.parse_fetch_head(c, d))
    m = eng.init_mirror(c, d)
    eng.transfer(c, d, m, r_ids, objs, l_src=l_src)
    reach = eng.compute_reach(c, m)
    own, alt = eng.ownership(objs, l_src, reach)
    return c, m, objs, l_src, reach, own, alt


def refs_in(m, prefix):
    out = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "for-each-ref", "--format=%(objectname)", prefix],
                         capture_output=True, env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH,
                                                   "GIT_CONFIG_GLOBAL": "/dev/null"}).stdout.decode()
    return set(out.split())


def mkrepo(name, commits=1):
    r = fx.Repo(os.path.join(SCRATCH, name))
    for i in range(commits):
        r.write("f%d.txt" % i, "c%d\n" % i)
        r.commit("c%d" % i)
    return r


def with_alternates(name, *stores):
    r = mkrepo(name)
    with open(os.path.join(r.path, ".git", "objects", "info", "alternates"), "w") as fh:
        fh.write("\n".join(stores) + "\n")
    return r


# set-level unit checks of ownership()
own, alt = eng.ownership({"a", "b", "c", "d"}, {"b"}, {"c"})
case("A0 ownership: own = REACH u L_src, A_src = the rest; reachable-and-external stays own",
     own == {"b", "c"} and alt == {"a", "d"}, "%s %s" % (own, alt))

# (a) own-only token
ra = mkrepo("a")
tok = ra.blob("own only %s\n" % fx.rand_generic())
c, m, objs, L, reach, own, alt = run(ra.path)
case("A(a) a token blob in the own store only is own, A_src empty", tok in own and not alt)

# (b) token only in an external store, unreachable
eb = mkrepo("eb")
tb = eb.blob("external only %s\n" % fx.rand_generic())
rb = with_alternates("b", os.path.join(eb.path, ".git", "objects"))
c, m, objs, L, reach, own, alt = run(rb.path)
case("A(b) a token blob only in an external store and unreachable is A_src, fetched under refs/scan/alt/",
     tb in alt and tb not in own and tb in refs_in(m, "refs/scan/alt/"), "alt=%d" % len(alt))

# (c) token in both stores
ec = mkrepo("ec")
bodyc = "both stores %s\n" % fx.rand_generic()
tc = ec.blob(bodyc)
rc = mkrepo("c")
assert rc.blob(bodyc) == tc          # written BEFORE the alternate exists, so a loose copy is in the own store
with open(os.path.join(rc.path, ".git", "objects", "info", "alternates"), "w") as fh:
    fh.write(os.path.join(ec.path, ".git", "objects") + "\n")
c, m, objs, L, reach, own, alt = run(rc.path)
case("A(c) a token blob stored in both the own and an external store is own", tc in own and tc not in alt)

# (d) chained alternates: r -> e1 -> e2 (external chain is one external set)
e2 = mkrepo("e2")
td = e2.blob("chained %s\n" % fx.rand_generic())
e1 = with_alternates("e1", os.path.join(e2.path, ".git", "objects"))
rd = with_alternates("d", os.path.join(e1.path, ".git", "objects"))
c, m, objs, L, reach, own, alt = run(rd.path)
case("A(d) a token blob two alternate links away is A_src", td in alt and td not in own)

# (e) missing alternate store
re_ = with_alternates("e", os.path.join(SCRATCH, "does_not_exist", "objects"))
try:
    run(re_.path)
    out_e = "completed"
except eng.EngineError as e:
    out_e = e.reason
case("A(e) a missing alternate store ends in a documented outcome (completed, or INCONCLUSIVE with a source-call reason)",
     out_e in ("completed", "source-call-stderr", "source-call-error", "transfer-error"), out_e)
print("   note A(e) outcome: %s" % out_e)

# (f) clone --reference --no-local: message token + reachable blob
base = mkrepo("fbase", commits=2)
bare = os.path.join(SCRATCH, "fbare.git")
subprocess.run(["/usr/bin/git", "clone", "-q", "--bare", base.path, bare], env=base.env, check=True, capture_output=True)
cl = os.path.join(SCRATCH, "fclone")
subprocess.run(["/usr/bin/git", "clone", "-q", "--reference", bare, "--no-local", base.path, cl], env=base.env, check=True,
               capture_output=True)
cr = fx.Repo.__new__(fx.Repo)
cr.path, cr.env = cl, base.env
cr.write("m.txt", "new\n")
cr.commit("message token %s" % fx.rand_ghp())
c, m, objs, L, reach, own, alt = run(cl)
case("A(f) --reference clone: every object external or reachable, A_src empty, |L_src| small (SM34 rev-2 rule gave A_src > 0)",
     not alt and set(objs) <= own and len(L) < len(objs), "alt=%d L=%d O=%d" % (len(alt), len(L), len(objs)))

# (g) hostile in-source store: all objects moved to .git/hidden/pack, alternates -> hidden, one unreachable blob
rg = mkrepo("g")
tg = rg.blob("hidden unreachable %s\n" % fx.rand_generic())
ids = rg.git("cat-file", "--batch-all-objects", "--batch-check=%(objectname)")
hidden = os.path.join(rg.path, ".git", "hidden")
os.makedirs(os.path.join(hidden, "pack"))
subprocess.run(["/usr/bin/git", "pack-objects", "-q", os.path.join(hidden, "pack", "pack")], cwd=rg.path, env=rg.env,
               input=(ids + "\n").encode(), check=True, capture_output=True)
objdir = os.path.join(rg.path, ".git", "objects")
for n in os.listdir(objdir):
    if len(n) == 2:
        subprocess.run(["rm", "-rf", "--", os.path.join(objdir, n)], check=True)
for n in os.listdir(os.path.join(objdir, "pack")):
    os.unlink(os.path.join(objdir, "pack", n))
with open(os.path.join(objdir, "info", "alternates"), "w") as fh:
    fh.write("../hidden\n")
c, m, objs, L, reach, own, alt = run(rg.path)
case("A(g) hostile in-source store: its unreachable blob is own (class orphan), not A_src; fetched under refs/scan/orphan/",
     tg in own and tg not in alt and tg in refs_in(m, "refs/scan/orphan/"), "alt=%d" % len(alt))

sys.exit(0 if all(results) else 1)
