#!/usr/bin/env python3
"""Wrapping and sharded-dump matrix (design rev 3, 4.6, 7.2.5, SM11-SM13, T12). Run by test_scan_engine_wrap.sh.
Usage: python3 -I wrap_matrix.py <repo root> <scratch> [engine module path]
For every needle kind a real repository hides a random token where the commit walk prints no `+` line; after
transfer + wrap + dump_meta the token must appear on a `+` line of `git log -p -U0 --all -m ...` of the mirror."""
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
GENV = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"}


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
    eng.wrap, eng.dump_meta, eng.mirror_types
except Exception as e:
    print("FAIL W0 engine has the T12 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))


def pipeline(path):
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
    types = eng.mirror_types(c, m)
    w = eng.wrap(c, m, types)
    types = eng.mirror_types(c, m)
    made = eng.dump_meta(c, m, types, d.fmt, [(r[0], r[2]) for r in refs])
    return c, m, d, types, w, made


def plus_lines(m):
    r = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "log", "-p", "-U0", "--all", "--full-history", "-m",
                        "--text", "--no-textconv", "--no-ext-diff", "--no-renames", "--no-color"],
                       capture_output=True, env=GENV)
    return [ln for ln in r.stdout.decode("utf-8", "replace").split("\n") if ln.startswith("+")]


def visible(m, token):
    return any(token in ln for ln in plus_lines(m))


def mk(name):
    r = fx.Repo(os.path.join(SCRATCH, name))
    r.write("a.txt", "a\n")
    r.commit("base")
    return r


def hidden_kind(name, build):
    r = mk(name)
    tok = fx.rand_generic()
    build(r, tok)
    c, m, d, types, w, made = pipeline(r.path)
    return tok, c, m, types, w, made


# --- kinds the walk cannot show at all before wrapping/dumping ---------------------------------------------------
def k_msg(r, t):
    r.git("commit", "-q", "--allow-empty", "-m", "msg " + t)


def k_hdr(r, t):
    tree = r.git("rev-parse", "HEAD^{tree}")
    body = ("tree %s\nauthor n%s <a@x> 1 +0000\ncommitter a <a@x> 1 +0000\n\nx\n" % (tree, t)).encode()
    r.git("update-ref", "refs/heads/hd", r.git("hash-object", "-t", "commit", "-w", "--stdin", inp=body))


def k_mergetag(r, t):
    tree = r.git("rev-parse", "HEAD^{tree}")
    head = r.git("rev-parse", "HEAD")
    body = ("tree %s\nparent %s\nauthor a <a@x> 1 +0000\ncommitter a <a@x> 1 +0000\nmergetag object %s\n type commit\n"
            " tag %s\n\nm\n" % (tree, head, head, t)).encode()
    cid = r.git("hash-object", "-t", "commit", "-w", "--stdin", inp=body)
    r.git("update-ref", "refs/heads/mt", cid)


def k_tag(r, t):
    r.git("tag", "-a", "-m", "tagmsg " + t, "v1")


def k_tagger(r, t):
    head = r.git("rev-parse", "HEAD")
    body = ("object %s\ntype commit\ntag v2\ntagger tg%s <a@x> 1 +0000\n\nm\n" % (head, t)).encode()
    r.git("update-ref", "refs/tags/v2", r.git("hash-object", "-t", "tag", "-w", "--stdin", inp=body))


def k_tagchain(r, t):
    r.git("tag", "-a", "-m", "inner", "t1")
    r.git("tag", "-a", "-m", "outer " + t, "t2", "t1")


def k_refblob(r, t):
    b = r.blob("refblob %s\n" % t)
    r.git("update-ref", "refs/custom/blob", b)


def k_reftree(r, t):
    b = r.blob("reftree %s\n" % t)
    tr = r.git("mktree", inp=("100644 blob %s\tf.txt\n" % b).encode())
    r.git("update-ref", "refs/custom/tree", tr)


def k_orphan(r, t):
    r.blob("orphan %s\n" % t)


def k_orphantree_name(r, t):
    # an orphan tree (no commit, no ref reaches it) whose ENTRY NAME is the needle; only wrapping the tree itself shows the name
    b = r.blob("harmless orphan tree content\n")
    r.git("mktree", inp=("100644 blob %s\t%s.txt\n" % (b, t)).encode())


def k_pathname(r, t):
    r.write("dir/%s.txt" % t, "x\n")
    r.commit("p")


def k_refname(r, t):
    r.git("branch", "br-" + t)


def k_enc(r, t):
    tree = r.git("rev-parse", "HEAD^{tree}")
    body = ("tree %s\nauthor a <a@x> 1 +0000\ncommitter a <a@x> 1 +0000\nencoding ISO-8859-1\n\nenc %s\n" % (tree, t)).encode()
    cid = r.git("hash-object", "-t", "commit", "-w", "--stdin", inp=body)
    r.git("update-ref", "refs/custom/enc", cid)


def k_gitlink_blob(r, t):
    b = r.blob("gitlinked %s\n" % t)
    raw = b"160000 sub\0" + bytes.fromhex(b)
    tr = r.git("hash-object", "-t", "tree", "--literally", "-w", "--stdin", inp=raw)
    c = r.git("commit-tree", tr, "-m", "g")
    r.git("update-ref", "refs/heads/gl", c)


def k_custom_commit(r, t):
    r.write("c.txt", "custom %s\n" % t)
    r.git("add", "-A")
    tree = r.git("write-tree")
    c = r.git("commit-tree", tree, "-m", "cc")
    r.git("update-ref", "refs/custom/c", c)
    r.git("reset", "-q", "--hard", "main")


KINDS = [("msg", k_msg), ("hdr", k_hdr), ("mergetag", k_mergetag), ("tag", k_tag), ("tagger", k_tagger),
         ("tagchain", k_tagchain), ("refblob", k_refblob), ("reftree", k_reftree), ("orphan", k_orphan), ("orphantree-name", k_orphantree_name),
         ("pathname", k_pathname), ("refname", k_refname), ("enc", k_enc), ("gitlink-blob", k_gitlink_blob),
         ("custom-commit", k_custom_commit)]
for name, fn in KINDS:
    try:
        tok, c, m, types, w, made = hidden_kind("k_" + name, fn)
        case("W-%s the needle is a `+` line of the mirror log after wrap+dump" % name, visible(m, tok))
    except Exception as e:
        case("W-%s" % name, False, repr(e)[:200])

# --- wrapper properties --------------------------------------------------------------------------------------------
r = mk("many")
for i in range(2500):  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    r.blob("loose %d %s\n" % (i, fx.rand_generic()))
c, m, d, types, w, made = pipeline(r.path)
case("W-batch 2500 unreachable blobs wrap into 3 trees of at most 1000 entries", w["wrapped_blobs"] == 2500 and w["wrap_refs"] == 3, str(w))
names = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "for-each-ref", "--format=%(refname)", "refs/scan/"],
                       capture_output=True, env=GENV).stdout.decode().split()
case("W-ns only engine namespaces under refs/scan/", all(n.split("/")[2] in ("src", "orphan", "alt", "needle", "wrap", "dump") for n in names), str(names[:5]))

# shard: tiny shard size splits the dump into several files, each path matching no default-path pattern
r = mk("shard")
for i in range(60):  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    r.git("commit", "-q", "--allow-empty", "-m", "message number %d %s" % (i, "z" * 80))
CTR[0] += 1
sc = os.path.join(SCRATCH, "scs")
os.makedirs(sc)
import dataclasses
small = dataclasses.replace(B, dump_shard_bytes=2000)
c = eng.new_ctx(sc, small)
d = eng.discover(c, r.path)
refs = eng.list_refs(c, d)
objs = eng.list_objects(c, d)
l_src = eng.list_stored_ids(c, d, eng.list_stores(c, d))
m = eng.init_mirror(c, d)
eng.transfer(c, d, m, [x[0] for x in refs], objs, l_src=l_src)
types = eng.mirror_types(c, m)
eng.wrap(c, m, types)
types = eng.mirror_types(c, m)
eng.dump_meta(c, m, types, d.fmt, [(x[0], x[2]) for x in refs])
ls = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "ls-tree", "-r", "--name-only", "refs/scan/dump/commits"],
                    capture_output=True, env=GENV).stdout.decode().split()
case("W-shard the commits dump is split into several meta/commits-NNNN.txt files", len(ls) > 3 and all(x.startswith("meta/commits-") for x in ls), str(ls[:4]))
sizes = [len(subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "cat-file", "blob", "refs/scan/dump/commits:" + x],
                            capture_output=True, env=GENV).stdout) for x in ls]
case("W-shard no shard exceeds the shard budget by more than one record", max(sizes) < 2000 + 400, str(max(sizes)))

# every dump record starts with a source object id
first = subprocess.run(["/usr/bin/git", "--git-dir=" + m.path, "cat-file", "blob", "refs/scan/dump/commits:" + ls[0]],
                       capture_output=True, env=GENV).stdout.decode().split("\n")[0]
case("W-prefix a dump record line starts with the 40-hex source object id", len(first.split(" ")[0]) == 40 and all(ch in "0123456789abcdef" for ch in first.split(" ")[0]), first[:60])

# closure after wrapping
try:
    eng.assert_complete(c, m, objs, eng.mirror_objects(c, m))
    ok = True
except Exception as e:
    ok = False
case("W-closure the mirror passes assert_complete after wrapping and dumping", ok)

# clean repository wraps nothing
r = mk("clean")
c, m, d, types, w, made = pipeline(r.path)
case("W-clean a plain repository needs no blob wrapping", w["wrapped_blobs"] == 0 and w["wrapped_trees"] == 0, str(w))

print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
