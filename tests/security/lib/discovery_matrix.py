#!/usr/bin/env python3
"""Source discovery matrix (design rev 3, 4.1, 4.3, 7.2.2/7.2.7 source legs, T9). Run by test_scan_engine_discovery.sh.

Usage: python3 -I discovery_matrix.py <repo root> <scratch dir> [engine module path]
Real git, real fixtures built with plain git inside <scratch>. One `PASS name` / `FAIL name: why` line per case.
This process IS the engine of the test (it enables the child-subreaper flag on itself).
"""
import importlib.util
import os
import subprocess
import sys
import time

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
results = []
CLEAN_ENV = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
             "LC_ALL": "C", "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@e", "GIT_COMMITTER_NAME": "t",
             "GIT_COMMITTER_EMAIL": "t@e", "GIT_TERMINAL_PROMPT": "0"}


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def git(cwd, *args, inp=None):
    r = subprocess.run(["/usr/bin/git"] + list(args), cwd=cwd, env=CLEAN_ENV, input=inp, capture_output=True)
    if r.returncode != 0:
        raise RuntimeError("git %s failed: %s" % (args, r.stderr[:200]))
    return r.stdout.decode().strip()


def mk(name):
    p = os.path.join(SCRATCH, name)
    os.makedirs(p)
    return p


def repo(name, commits=2):
    p = mk(name)
    git(p, "init", "-q", "-b", "main")
    for i in range(commits):
        with open(os.path.join(p, "f%d.txt" % i), "w") as fh:
            fh.write("content %d\n" % i)
        git(p, "add", "-A")
        git(p, "commit", "-q", "-m", "c%d" % i)
    return p


try:
    spec = importlib.util.spec_from_file_location("scan_engine", ENGINE)
    eng = importlib.util.module_from_spec(spec)
    sys.modules["scan_engine"] = eng
    spec.loader.exec_module(eng)
    eng.runner.enable_subreaper()
except Exception as e:  # RED: engine without T9 surface
    print("FAIL D0 engine module loads with the T9 surface: %r" % (e,))
    sys.exit(1)

if not hasattr(eng, "discover"):
    print("FAIL D0 engine module loads with the T9 surface: no discover()")
    sys.exit(1)

B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
import dataclasses  # noqa: E402


CTR = [0]


def ctx_for(**over):
    CTR[0] += 1
    sc = mk("scratch%d" % CTR[0])
    b = dataclasses.replace(B, **over) if over else B
    return eng.new_ctx(sc, b)


def err_reason(fn):
    try:
        fn()
    except eng.EngineError as e:
        return e.reason
    except Exception as e:
        return "other:%r" % (e,)
    return None


# D1 discovery of an ordinary repository
r1 = repo("r1")
c = ctx_for()
d = eng.discover(c, r1)
case("D1 discover: sha1, not bare, not shallow, common dir resolved",
     d.fmt == "sha1" and not d.bare and not d.shallow and d.common == os.path.realpath(os.path.join(r1, ".git")), repr(d))

# D2 not a repository -> usage
nr = mk("notrepo")
case("D2 a non-repository is ERROR usage", err_reason(lambda: eng.discover(ctx_for(), nr)) == "usage")

# D3 refs: branch, annotated tag, root ref, worktree-private ref
git(r1, "tag", "-a", "-m", "tagmsg", "v1")
wt = os.path.join(SCRATCH, "wt1")
git(r1, "worktree", "add", "-q", "-b", "wtbranch", wt)
git(wt, "update-ref", "refs/bisect/bad", "HEAD")
refs = eng.list_refs(ctx_for(), eng.discover(ctx_for(), r1))
names = {x[2] for x in refs}
types = {x[2]: x[1] for x in refs}
case("D3 list_refs: branch, annotated tag (type tag), HEAD root ref, worktree branch and private ref",
     {"refs/heads/main", "refs/tags/v1", "HEAD", "refs/heads/wtbranch", "refs/bisect/bad"} <= names
     and types.get("refs/tags/v1") == "tag", repr(sorted(names)))

# D4 objects: an unreachable blob is in O_src; sizes present
blob = git(r1, "hash-object", "-w", "--stdin", inp=b"unreachable orphan blob\n")
objs = eng.list_objects(ctx_for(), eng.discover(ctx_for(), r1))
case("D4 list_objects includes an unreachable blob with its size", blob in objs and objs[blob] == ("blob", 24),
     repr(objs.get(blob)))

# D5 stores: in-source alternate (recursive) and external alternate
ext = repo("ext")
r5 = repo("r5")
os.makedirs(os.path.join(r5, ".git", "hidden"))
with open(os.path.join(r5, ".git", "objects", "info", "alternates"), "w") as fh:
    fh.write("../hidden\n%s\n" % os.path.join(ext, ".git", "objects"))
with open(os.path.join(r5, ".git", "hidden", "x"), "w") as fh:
    fh.write("")
d5 = eng.discover(ctx_for(), r5)
st = eng.list_stores(ctx_for(), d5)
flags = [(os.path.basename(s.path), s.in_source) for s in st]
case("D5 list_stores: own and in-source store flagged in-source, external store flagged external",
     flags[0] == ("objects", True) and ("hidden", True) in flags and ("objects", False) in flags, repr(flags))

# D6 stored ids: pack idx and loose; --reference clone has L_src = 0 while O_src > 0
git(r1, "gc", "-q")
git(r1, "hash-object", "-w", "--stdin", inp=b"loose after gc\n")
d1 = eng.discover(ctx_for(), r1)
L = eng.list_stored_ids(ctx_for(), d1, eng.list_stores(ctx_for(), d1))
O = eng.list_objects(ctx_for(), d1)
case("D6a L_src covers packed and loose ids and is a subset of O_src", L and L <= set(O) and blob in L, "|L|=%d" % len(L))
bare = os.path.join(SCRATCH, "bare.git")
git(SCRATCH, "clone", "-q", "--bare", r1, bare)
cl = os.path.join(SCRATCH, "refclone")
git(SCRATCH, "clone", "-q", "--reference", bare, "--no-local", r1, cl)
dc = eng.discover(ctx_for(), cl)
Lc = eng.list_stored_ids(ctx_for(), dc, eng.list_stores(ctx_for(), dc))
Oc = eng.list_objects(ctx_for(), dc)
case("D6b --reference clone: every object external, |L_src| = 0 while |O_src| > 0", len(Lc) == 0 and len(Oc) > 0,
     "L=%d O=%d" % (len(Lc), len(Oc)))

# D7 stderr policy: a config include with a bad key -> source-call-stderr
r7 = repo("r7")
with open(os.path.join(r7, ".git", "bad.inc"), "w") as fh:
    fh.write("novalue\n")
git(r7, "config", "include.path", "bad.inc")
case("D7 stderr from a source call is INCONCLUSIVE source-call-stderr",
     err_reason(lambda: eng.list_objects(ctx_for(), eng.discover.__wrapped__(ctx_for(), r7) if hasattr(
         eng.discover, "__wrapped__") else eng.Discovery(os.path.realpath(r7), os.path.join(r7, ".git"),
                                                         os.path.realpath(os.path.join(r7, ".git")), "sha1", False,
                                                         False))) in ("source-call-stderr", "source-call-error"))

# D8 FIFO include.path -> budget-source-call within the bound, no descendant left
r8 = repo("r8")
os.mkfifo(os.path.join(r8, ".git", "fifo.inc"))
git(r8, "config", "include.path", "fifo.inc")
t0 = time.monotonic()
c8 = ctx_for(source_call_s=3)
rs = err_reason(lambda: eng.list_objects(c8, eng.Discovery(os.path.realpath(r8), os.path.join(r8, ".git"),
                                                           os.path.realpath(os.path.join(r8, ".git")), "sha1",
                                                           False, False)))
case("D8 FIFO include.path ends in budget-source-call within budget + 10 s",
     rs == "budget-source-call" and time.monotonic() - t0 < 13, "%s %.1fs" % (rs, time.monotonic() - t0))

# D9 FIFO in place of logs/HEAD -> source-file-irregular:logs/HEAD, no hang
r9 = repo("r9")
os.unlink(os.path.join(r9, ".git", "logs", "HEAD"))
os.mkfifo(os.path.join(r9, ".git", "logs", "HEAD"))
t0 = time.monotonic()
d9 = eng.discover(ctx_for(), r9)
rs = err_reason(lambda: eng.parse_reflogs(ctx_for(), d9))
case("D9 FIFO logs/HEAD is source-file-irregular:logs/HEAD at once", rs == "source-file-irregular:logs/HEAD"
     and time.monotonic() - t0 < 10, "%s" % rs)

# D10 FIFO as objects/info/alternates
r10 = repo("r10")
os.mkfifo(os.path.join(r10, ".git", "objects", "info", "alternates"))
d10 = eng.discover(ctx_for(), r10)
rs = err_reason(lambda: eng.list_stores(ctx_for(), d10))
case("D10 FIFO alternates is source-file-irregular:objects/info/alternates",
     rs == "source-file-irregular:objects/info/alternates", str(rs))

# D11 FIFO named objects/pack/x.idx
r11 = repo("r11")
git(r11, "gc", "-q")
os.mkfifo(os.path.join(r11, ".git", "objects", "pack", "x.idx"))
d11 = eng.discover(ctx_for(), r11)
rs = err_reason(lambda: eng.list_stored_ids(ctx_for(), d11, eng.list_stores(ctx_for(), d11)))
case("D11 FIFO objects/pack/x.idx is source-file-irregular:objects/pack/x.idx",
     rs == "source-file-irregular:objects/pack/x.idx", str(rs))

# D12 reflog-only ids and FETCH_HEAD ids
r12 = repo("r12", commits=1)
first = git(r12, "rev-parse", "HEAD")
with open(os.path.join(r12, "g.txt"), "w") as fh:
    fh.write("g\n")
git(r12, "add", "-A")
git(r12, "commit", "-q", "-m", "second")
git(r12, "reset", "-q", "--hard", first)
second = git(r12, "rev-parse", "HEAD@{1}")
with open(os.path.join(r12, ".git", "FETCH_HEAD"), "w") as fh:
    fh.write("%s\t\tbranch 'x' of /nowhere\n" % ("ab" * 20))
d12 = eng.discover(ctx_for(), r12)
case("D12 parse_reflogs finds the reflog-only commit; parse_fetch_head finds the FETCH_HEAD id",
     second in eng.parse_reflogs(ctx_for(), d12) and ("ab" * 20) in eng.parse_fetch_head(ctx_for(), d12))

# D13 max_worktrees
r13 = repo("r13")
git(r13, "worktree", "add", "-q", "-b", "w1", os.path.join(SCRATCH, "w13a"))
git(r13, "worktree", "add", "-q", "-b", "w2", os.path.join(SCRATCH, "w13b"))
c13 = ctx_for(max_worktrees=1)
rs = err_reason(lambda: eng.list_refs(c13, eng.discover(c13, r13)))
case("D13 more worktree dirs than max_worktrees is INCONCLUSIVE budget-worktrees", rs == "budget-worktrees", str(rs))

# D14 size inventory
c14 = ctx_for(max_object_bytes=10)
rs = err_reason(lambda: eng.size_inventory(c14, {"a" * 40: ("blob", 11)}))
c15 = ctx_for(max_total_bytes=15)
rs2 = err_reason(lambda: eng.size_inventory(c15, {"a" * 40: ("blob", 8), "b" * 40: ("blob", 8)}))
okv = eng.size_inventory(ctx_for(), {"a" * 40: ("blob", 8)}) == 8
case("D14 size inventory: object cap, total cap, and the passing case", rs == "budget-object-size"
     and rs2 == "budget-total-bytes" and okv, "%s %s" % (rs, rs2))

# D15 the closed list: every recorded source call is trusted-git + OV and uses only the C1-C4 subcommands
allowed = {"rev-parse", "for-each-ref", "cat-file", "show-index"}
bad = []
for c_ in (c, c8):
    for argv in c_.calls:
        sub = [a for a in argv[1:] if a in allowed]
        if not argv[0].startswith("/") or argv[1:len(eng.runner.OV) + 1] != eng.runner.OV or not sub:
            bad.append(argv[:4])
case("D15 every source call is <abs git> <OV> <closed subcommand>", not bad and c.calls, repr(bad[:2]))

sys.exit(0 if all(results) else 1)
