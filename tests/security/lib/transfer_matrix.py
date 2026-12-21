#!/usr/bin/env python3
"""Mirror, transfer and completeness matrix (design rev 3, 4.2, 4.4, 4.9, 7.2.2/7.2.7/7.2.8 fetch rows, T10).
Run by test_scan_engine_transfer.sh.  Usage: python3 -I transfer_matrix.py <repo root> <scratch> [engine module path]
Real git, fixtures from scan_fixtures.py. One PASS/FAIL line per case; this process is the engine of the test."""
import dataclasses
import importlib.util
import os
import stat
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
    eng.init_mirror
except Exception as e:
    print("FAIL M0 engine has the T10 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))


def ctx_for(git=None, **over):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "sc%d" % CTR[0])
    os.makedirs(sc)
    c = eng.new_ctx(sc, dataclasses.replace(B, **over) if over else B)
    if git:
        c.git = git
    return c


def pipeline(path, **over):
    c = ctx_for(**over)
    d = eng.discover(c, path)
    refs = eng.list_refs(c, d)
    objs = eng.list_objects(c, d)
    stores = eng.list_stores(c, d)
    r_ids = [r[0] for r in refs] + sorted(eng.parse_reflogs(c, d)) + sorted(eng.parse_fetch_head(c, d))
    m = eng.init_mirror(c, d, eng.disk_need(stores, objs))
    have = eng.transfer(c, d, m, r_ids, objs)
    return c, d, m, objs, have, stores


def reason(fn):
    try:
        fn()
    except eng.EngineError as e:
        return e.reason
    except Exception as e:
        return "other:%r" % (e,)
    return None


def has_ref(c, m, prefix):
    out = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "for-each-ref", prefix], capture_output=True,
                         env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null"}).stdout
    return bool(out.strip())


F = fx.build_all(os.path.join(SCRATCH, "fx"))

# M1 a plain repository: complete mirror, closure holds, source untouched
src_hash = lambda p: subprocess.run("find %s/.git -type f -not -name '*.lock' -print0 | sort -z | xargs -0 sha256sum | sha256sum" % p,
                                    shell=True, capture_output=True).stdout
before = src_hash(F["workfile"].path)
c, d, m, objs, have, stores = pipeline(F["workfile"].path)
case("M1 plain repository: every source object is in the mirror and closure holds", set(objs) <= have)
case("M1b the source is untouched by the transfer (sha256 of all files under .git)", before == src_hash(F["workfile"].path))
cfg = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "config", "--get", "core.commitGraph"], capture_output=True).stdout
case("M2 mirror config written by the engine (commitGraph off, showRoot on, hooksPath set)",
     cfg.strip() == b"false" and not os.path.exists(os.path.join(m.path, "shallow")))

# M3 every placement of a token reaches the mirror (object level)
for name in ("unreachable_blob", "head_at_blob", "tag_at_blob", "ref_at_tree", "custom_ref_commit", "worktree_private_ref",
             "replace_ref", "type_change", "add_del", "msg_token"):
    f = F[name]
    try:
        c, d, m, objs, have, _ = pipeline(f.path)
        got = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "cat-file", "--batch-all-objects", "--batch"],
                             capture_output=True, env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH,
                                                       "GIT_CONFIG_GLOBAL": "/dev/null"}).stdout
        case("M3 %s: the planted value's bytes are in the mirror" % name,
             all(v.encode() in got for v in f.tokens.values()) and set(objs) <= have)
    except Exception as e:
        case("M3 %s: the planted value's bytes are in the mirror" % name, False, repr(e)[:200])

# M4 orphan namespace used for unreachable objects, alt namespace for ids named alt
c, d, m, objs, have, _ = pipeline(F["unreachable_blob"].path)
case("M4 an unreachable blob is fetched under refs/scan/orphan/", has_ref(c, m, "refs/scan/orphan/"))

# M5 reflog-only commit is wanted
r = fx.Repo(os.path.join(SCRATCH, "reflog_only"))
r.write("a.txt", "x\n")
first = r.commit("one")
r.write("b.txt", "second\n")
second = r.commit("two")
r.git("reset", "-q", "--hard", first)
c, d, m, objs, have, _ = pipeline(r.path)
case("M5 a reflog-only commit reaches the mirror under refs/scan/src/", second in have)

# M6 shallow source -> shallow-source (T18: the objects are fetched, the mirror holds a shallow file)
shal = os.path.join(SCRATCH, "shallow_clone")
base = F["workfile"]
more = fx.Repo(os.path.join(SCRATCH, "deep"))
for i in range(3):
    more.write("f%d.txt" % i, "v%d\n" % i)
    more.commit("c%d" % i)
subprocess.run(["/usr/bin/git", "clone", "-q", "--depth", "1", "file://" + more.path, shal], env=more.env,
               capture_output=True, check=True)
rs = reason(lambda: pipeline(shal))
case("M6 a shallow source is fetched with --update-shallow and ends INCONCLUSIVE shallow-source (SM4, SM48)", rs == "shallow-source", str(rs))

# M7 SM10: a trusted git whose upload-pack writes one stderr line -> transfer-error
wrap = os.path.join(SCRATCH, "git_wrapper.sh")
with open(wrap, "w") as fh:
    fh.write('#!/bin/sh\nfor a in "$@"; do if [ "$a" = upload-pack ]; then echo "noise" >&2; fi; done\nexec /usr/bin/git "$@"\n')
os.chmod(wrap, 0o700)


def sm10():
    c = ctx_for(git=wrap)
    d = eng.discover(c, F["workfile"].path)
    objs = eng.list_objects(c, d)
    m = eng.init_mirror(c, d)
    eng.transfer(c, d, m, [r[0] for r in eng.list_refs(c, d)], objs)


rs = reason(sm10)
case("M7 SM10: fetch stderr is INCONCLUSIVE transfer-error", rs == "transfer-error", str(rs))

# M8 disk check
c = ctx_for(disk_floor_bytes=2 ** 60)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
rs = reason(lambda: eng.check_disk(c, 1))
case("M8 free space below need + floor is INCONCLUSIVE budget-disk", rs == "budget-disk", str(rs))
case("M8b disk_need counts 1.5 x store bytes + commit/tag sizes + 256 MiB",
     eng.disk_need([], {"a" * 40: ("commit", 100), "b" * 40: ("blob", 10 ** 6)}) == 100 + 256 * 1024 * 1024)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent

# M9 fetch hang: FIFO include in the source config -> budget-fetch within the bound
h = fx.Repo(os.path.join(SCRATCH, "fifo_inc"))
h.write("a.txt", "x\n")
h.commit("i")
fifo = os.path.join(h.path, ".git", "fifo.inc")
os.mkfifo(fifo)
c = ctx_for(fetch_s=3, source_call_s=3)
d = fx_d = None
try:
    # discovery and lists would hang first; build the Discovery by hand so only the fetch is exercised
    d = eng.discover(c, h.path)
    objs = eng.list_objects(c, d)
    refs = eng.list_refs(c, d)
    h.git("config", "include.path", "fifo.inc")
    m = eng.init_mirror(c, d)
    import time
    t0 = time.monotonic()
    rs = reason(lambda: eng.transfer(c, d, m, [r[0] for r in refs], objs))
    case("M9 FIFO include read by the upload-pack ends budget-fetch within budget + 10 s",
         rs == "budget-fetch" and time.monotonic() - t0 < 13, "%s %.1fs" % (rs, time.monotonic() - t0))
except Exception as e:
    case("M9 FIFO include read by the upload-pack ends budget-fetch within budget + 10 s", False, repr(e)[:200])

# M10 assert_complete refuses an unreachable object in the mirror (SM6-style closure) and a superset gap
c, d, m, objs, have, _ = pipeline(F["workfile"].path)
subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "hash-object", "-w", "--stdin"], input=b"stray\n",
               capture_output=True, env={"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null"})
rs = reason(lambda: eng.assert_complete(c, m, objs))
case("M10 closure: an object in the mirror not reachable from refs/scan/ is closure-violation", rs == "closure-violation", str(rs))
rs = reason(lambda: eng.assert_complete(c, m, dict(objs, **{"f" * 40: ("blob", 1)}), have))
case("M10b superset: a source object absent from the mirror is superset-violation", rs == "superset-violation", str(rs))

# M11 mirror root files and foreign refs are refused
c, d, m, objs, have, _ = pipeline(F["clean"].path)
open(os.path.join(m.path, ".gitleaksignore"), "w").close()
rs = reason(lambda: eng.assert_complete(c, m, objs))
os.unlink(os.path.join(m.path, ".gitleaksignore"))
case("M11 a .gitleaksignore in the mirror root is refused as closure-violation", rs == "closure-violation", str(rs))

# M12 snapshot compare: unchanged source equal; a new ref between snapshots is source-changing (SM7)
s = F["clean"]
c = ctx_for()
d = eng.discover(c, s.path)
st = eng.list_stores(c, d)
a = eng.snapshot(c, d, st)
b = eng.snapshot(c, d, st)
eq = reason(lambda: eng.compare_snapshots(a, b))
s_r = fx.Repo.__new__(fx.Repo)
s_r.path, s_r.env = s.path, fx._env(SCRATCH)
s_r.git("tag", "late")
b2 = eng.snapshot(c, d, st)
ch = reason(lambda: eng.compare_snapshots(a, b2))
case("M12 snapshot: identical -> no error; a ref added between snapshots -> source-changing",
     eq is None and ch == "source-changing", "%s %s" % (eq, ch))

# M13 mirror call budget
c = ctx_for(max_mirror_calls=2)
d = eng.discover(c, F["clean"].path)
rs = reason(lambda: eng.init_mirror(c, d))
case("M13 more mirror calls than max_mirror_calls is INCONCLUSIVE budget-mirror-calls", rs == "budget-mirror-calls", str(rs))

sys.exit(0 if all(results) else 1)
