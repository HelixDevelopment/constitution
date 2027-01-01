#!/usr/bin/env python3
"""Fixture library for the secret-scan engine tests (design rev 3, 7.2, 7.5, T8).

Every builder is `build_<name>(parent_dir) -> Fixture`: it makes a real git repository (plain git, no engine code) under
parent_dir, plants random CSPRNG values (never printed), and SELF-CHECKS its planted state with plain git: each planted
value must be found by a byte search of the repository's objects (reachable or not) or of its working tree files,
whichever the site is, and a clean fixture must not hold any value. `Fixture.tokens` maps kind -> value; `expect` says
what a correct scanner must report ("find" = a finding with a token present, "clean" = no finding).
Library only; tests/security/lib/tip_red.py and the engine matrices import it by path.
"""
import os
import secrets
import string
import subprocess
from dataclasses import dataclass, field

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ALNUM = string.ascii_letters + string.digits
GIT = "/usr/bin/git"


def rand(prefix="", n=36):
    return prefix + "".join(secrets.choice(ALNUM) for _ in range(n))


def rand_ghp():
    return rand("ghp_", 36)


def rand_ghu():
    return rand("ghu_", 36)


_POOL = []


def _verified_generic(n=48):
    """n random 32-character values that the real scanner's generic-api-key rule is measured to detect.
    A random value is sometimes not detected (measured 2026-12-21: 5 of 400 .. 19 of 1500, cause UNCONFIRMED), which made the
    matrices flaky (section 11.4.50). One scanner call checks a batch; only detected values enter the pool."""
    binp = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
    cands = [rand("", 32) for _ in range(n)]
    if not binp or not os.path.isfile(binp):
        return cands
    import json
    import tempfile
    d = tempfile.mkdtemp(prefix="gen_pool_")
    try:
        for i, c in enumerate(cands):
            with open(os.path.join(d, "f%d.txt" % i), "w") as fh:
                fh.write('api_key = "%s"\n' % c)
        rep = os.path.join(d, "report.json")
        subprocess.run([binp, "dir", d, "--no-banner", "--no-color", "--redact=100", "-r", rep, "--exit-code", "0"],
                       capture_output=True, timeout=120)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
        hit = {f["File"] for f in json.load(open(rep)) if f.get("RuleID") == "generic-api-key"}
        good = [c for i, c in enumerate(cands) if os.path.join(d, "f%d.txt" % i) in hit]
    except (OSError, ValueError, subprocess.SubprocessError):
        good = cands
    finally:
        import shutil
        shutil.rmtree(d, ignore_errors=True)
    return good or cands


def rand_generic():
    if not _POOL:
        _POOL.extend(_verified_generic())
    return _POOL.pop()


@dataclass
class Fixture:
    name: str
    path: str
    expect: str                      # "find" | "clean"
    tokens: dict = field(default_factory=dict)
    sites: dict = field(default_factory=dict)   # kind -> short description of the placement (no values)
    note: str = ""


def _env(home):
    return {"PATH": "/usr/bin:/bin", "HOME": home, "LC_ALL": "C", "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0", "GIT_AUTHOR_NAME": "fx",
            "GIT_AUTHOR_EMAIL": "fx@example.invalid", "GIT_COMMITTER_NAME": "fx",
            "GIT_COMMITTER_EMAIL": "fx@example.invalid", "GIT_AUTHOR_DATE": "2020-01-01T00:00:00Z",
            "GIT_COMMITTER_DATE": "2020-01-01T00:00:00Z"}


class Repo:
    def __init__(self, path):
        self.path = path
        os.makedirs(path, exist_ok=True)
        self.env = _env(os.path.dirname(os.path.abspath(path)))
        self.git("init", "-q", "-b", "main")

    def git(self, *args, inp=None, cwd=None, check=True):
        r = subprocess.run([GIT] + list(args), cwd=cwd or self.path, env=self.env, input=inp, capture_output=True)
        if check and r.returncode != 0:
            raise RuntimeError("fixture git %s failed: %s" % (args[0], r.stderr[:160].decode("utf-8", "replace")))
        return r.stdout.decode("utf-8", "replace").strip()

    def write(self, rel, text):
        p = os.path.join(self.path, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as fh:
            fh.write(text)

    def commit(self, msg="c", files=None):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", msg)
        return self.git("rev-parse", "HEAD")

    def blob(self, data):
        return self.git("hash-object", "-w", "--stdin", inp=data.encode())


def _all_object_bytes(path):
    """Concatenated bytes of every object (reachable or not) of the repository, via plain git."""
    env = _env(os.path.dirname(os.path.abspath(path)))
    p = subprocess.run([GIT, "cat-file", "--batch-all-objects", "--batch"], cwd=path, env=env, capture_output=True)
    return p.stdout


def _tree_bytes(path):
    out = []
    for root, dirs, files in os.walk(path):
        if ".git" in dirs:
            dirs.remove(".git")
        for f in files:
            fp = os.path.join(root, f)
            if os.path.islink(fp) or not os.path.isfile(fp):
                continue
            with open(fp, "rb") as fh:
                out.append(fh.read())
    return b"\n".join(out)


def self_check(fx, where="objects"):
    """Raise AssertionError unless the planted state is what the builder claims (plain git, no engine)."""
    data = _all_object_bytes(fx.path) if where == "objects" else _tree_bytes(fx.path)
    for kind, val in fx.tokens.items():
        assert val.encode() in data, "fixture %s: planted %s not found by plain search of %s" % (fx.name, kind, where)
    if not fx.tokens:
        for pat in (b"ghp_", b"ghu_"):
            assert pat not in data, "fixture %s: clean fixture holds %s" % (fx.name, pat)
    return fx


def _mk(parent, name):
    return Repo(os.path.join(parent, name))


# ---- builders -------------------------------------------------------------------------------------------------------

def build_clean(parent):
    r = _mk(parent, "clean")
    r.write("a.txt", "nothing here\n")
    r.commit("init")
    return self_check(Fixture("clean", r.path, "clean"))


def build_workfile(parent):
    t = rand_ghp()
    r = _mk(parent, "workfile")
    r.write("sub/a.txt", "token = \"%s\"\n" % t)
    r.commit("add")
    return self_check(Fixture("workfile", r.path, "find", {"ghp": t}, {"ghp": "tracked file sub/a.txt"}))


def build_add_del(parent):
    t = rand_ghp()
    r = _mk(parent, "add_del")
    r.write("a.txt", "token = \"%s\"\n" % t)
    r.commit("add")
    r.write("a.txt", "removed\n")
    r.commit("del")
    return self_check(Fixture("add_del", r.path, "find", {"ghp": t}, {"ghp": "history only (added then deleted)"}))


def build_type_change(parent):
    t = rand_ghp()
    r = _mk(parent, "type_change")
    r.write("a.txt", "token = \"%s\"\n" % t)
    r.commit("add")
    os.unlink(os.path.join(r.path, "a.txt"))
    os.symlink("b.txt", os.path.join(r.path, "a.txt"))
    r.write("b.txt", "plain\n")
    r.commit("type change file -> symlink")
    return self_check(Fixture("type_change", r.path, "find", {"ghp": t}, {"ghp": "history; path later a symlink"}))


def build_head_at_blob(parent):
    t = rand_ghp()
    r = _mk(parent, "head_at_blob")
    r.write("a.txt", "x\n")
    r.commit("init")
    b = r.blob("token = \"%s\"\n" % t)
    with open(os.path.join(r.path, ".git", "HEAD"), "w") as fh:   # git refuses to write a blob id via update-ref
        fh.write(b + "\n")
    return self_check(Fixture("head_at_blob", r.path, "find", {"ghp": t}, {"ghp": "detached HEAD points at a blob"}))


def build_tag_at_blob(parent):
    t = rand_ghp()
    r = _mk(parent, "tag_at_blob")
    r.write("a.txt", "x\n")
    r.commit("init")
    b = r.blob("token = \"%s\"\n" % t)
    r.git("tag", "-a", "-m", "tag of a blob", "blobtag", b)
    return self_check(Fixture("tag_at_blob", r.path, "find", {"ghp": t}, {"ghp": "annotated tag of a blob"}))


def build_custom_ref_commit(parent):
    t = rand_ghp()
    r = _mk(parent, "custom_ref")
    r.write("a.txt", "x\n")
    base = r.commit("init")
    r.git("checkout", "-q", "-b", "tmp")
    r.write("s.txt", "token = \"%s\"\n" % t)
    c = r.commit("secret")
    r.git("update-ref", "refs/custom/keep", c)
    r.git("checkout", "-q", "main")
    r.git("branch", "-q", "-D", "tmp")
    return self_check(Fixture("custom_ref", r.path, "find", {"ghp": t}, {"ghp": "commit only under refs/custom/*"}))


def build_worktree_private_ref(parent):
    t = rand_ghp()
    r = _mk(parent, "wt_private")
    r.write("a.txt", "x\n")
    r.commit("init")
    wt = os.path.join(parent, "wt_private_wt")
    r.git("worktree", "add", "-q", "-b", "wtb", wt)
    w = Repo.__new__(Repo)
    w.path, w.env = wt, r.env
    w.write("s.txt", "token = \"%s\"\n" % t)
    c = w.commit("secret in worktree")
    w.git("update-ref", "refs/bisect/bad", c)
    w.git("checkout", "-q", "--detach", "main")
    r.git("branch", "-q", "-D", "wtb", check=False)
    return self_check(Fixture("wt_private", r.path, "find", {"ghp": t}, {"ghp": "commit only under a worktree-private ref"}))


def build_ref_at_tree(parent):
    t = rand_ghp()
    r = _mk(parent, "ref_tree")
    r.write("a.txt", "x\n")
    r.commit("init")
    b = r.blob("token = \"%s\"\n" % t)
    tree = r.git("mktree", inp=("100644 blob %s\ts.txt\n" % b).encode())
    r.git("update-ref", "refs/custom/tree", tree)
    return self_check(Fixture("ref_tree", r.path, "find", {"ghp": t}, {"ghp": "ref under refs/custom/ at a tree"}))


def build_replace_ref(parent):
    t = rand_ghp()
    r = _mk(parent, "replace_ref")
    r.write("a.txt", "x\n")
    r.commit("init")
    secret = r.blob("token = \"%s\"\n" % t)
    clean = r.blob("clean replacement\n")
    r.git("update-ref", "refs/replace/%s" % secret, clean)
    return self_check(Fixture("replace_ref", r.path, "find", {"ghp": t}, {"ghp": "blob hidden behind a replace ref"}))


def build_unreachable_blob(parent):
    t = rand_ghp()
    r = _mk(parent, "unreachable")
    r.write("a.txt", "x\n")
    r.commit("init")
    r.blob("token = \"%s\"\n" % t)
    return self_check(Fixture("unreachable", r.path, "find", {"ghp": t}, {"ghp": "loose blob, no ref"}))


def build_msg_token(parent):
    t = rand_ghp()
    r = _mk(parent, "msg")
    r.write("a.txt", "x\n")
    r.commit("token in the message %s" % t)
    return self_check(Fixture("msg", r.path, "find", {"ghp": t}, {"ghp": "commit message"}))


def build_path_bb(parent):
    t = rand_generic()
    r = _mk(parent, "path_bb")
    r.write("x.bb", "SRC_APIKEY = \"%s\"\n" % t)
    r.commit("bb")
    return self_check(Fixture("path_bb", r.path, "find", {"generic": t}, {"generic": "x.bb (path-AND allowlist entry)"}))


def build_path_octokit(parent):
    a, u = rand_ghp(), rand_ghu()
    r = _mk(parent, "path_octokit")
    r.write("@octokit/auth-token/README.md", "%s\n%s\n" % (a, u))
    r.commit("octokit")
    return self_check(Fixture("path_octokit", r.path, "find", {"ghp": a, "ghu": u},
                              {"ghp": "@octokit/auth-token/README.md", "ghu": "@octokit/auth-token/README.md"}))


def build_line_allow_mount(parent):
    t = rand_generic()
    r = _mk(parent, "line_mount")
    r.write("n_mount.txt", "api_key = \"%s\" # --mount=type=secret,\n" % t)
    r.commit("mount")
    return self_check(Fixture("line_mount", r.path, "find", {"generic": t}, {"generic": "n_mount.txt (D15 line entry)"}))


def build_line_allow_import(parent):
    t = rand_generic()
    r = _mk(parent, "line_import")
    r.write("n_import.js", "secret_token = \"%s\"; import { a } from 'b'\n" % t)
    r.commit("import")
    return self_check(Fixture("line_import", r.path, "find", {"generic": t}, {"generic": "n_import.js (D15 line entry)"}))


def build_inline_allow(parent):
    t = rand_ghp()
    r = _mk(parent, "inline_allow")
    r.write("a.txt", "token = \"%s\" # gitleaks:allow\n" % t)
    r.commit("allow")
    return self_check(Fixture("inline_allow", r.path, "find", {"ghp": t}, {"ghp": "inline gitleaks:allow (D3: must be found)"}))


def build_target_gitleaksignore(parent):
    t = rand_ghp()
    r = _mk(parent, "target_ignore")
    r.write("a.txt", "token = \"%s\"\n" % t)
    c = r.commit("add")
    r.write(".gitleaksignore", "%s:a.txt:github-pat:1\na.txt:github-pat:1\n" % c)
    r.commit("ignore")
    return self_check(Fixture("target_ignore", r.path, "find", {"ghp": t},
                              {"ghp": "token file plus a .gitleaksignore in the scanned tree (D4: must not suppress)"}))


def build_fifo_logs_head(parent):
    r = _mk(parent, "fifo_logs")
    r.write("a.txt", "x\n")
    r.commit("init")
    lp = os.path.join(r.path, ".git", "logs", "HEAD")
    os.unlink(lp)
    os.mkfifo(lp)
    return self_check(Fixture("fifo_logs", r.path, "clean", {}, {}, "logs/HEAD is a FIFO (hang source); expected an honest INCONCLUSIVE"))


BUILDERS = {n[len("build_"):]: f for n, f in sorted(globals().items()) if n.startswith("build_")}


def build_all(parent):
    return {n: f(parent) for n, f in BUILDERS.items()}


if __name__ == "__main__":
    import sys
    import tempfile
    d = tempfile.mkdtemp(prefix="fx.", dir=sys.argv[1] if len(sys.argv) > 1 else None)
    built = build_all(d)
    print("built %d fixtures under %s: %s" % (len(built), d, ",".join(sorted(built))))
