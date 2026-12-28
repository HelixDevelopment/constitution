#!/usr/bin/env python3
"""shell_allow_realprog.py - runs the REAL programs over the option tables of shell_allow.py and compares their effects.

Purpose : the known-answer cases and the text fuzz do not run the programs the allow-list models (the fuzz stubs them), so a wrong
          option table is invisible to them (PR 161 review round 1: `git tag --sort=refname v9` creates a tag, `git branch -v nb` a
          branch, `git diff -U --output=f` overwrites a file). This check closes that gap: it builds commands from the real option
          tables (module constants for git, rg, grep; every ASCII letter and a list of dangerous long options for the other verbs),
          each followed by a "poison tail" (`--output=victim`, `-o victim`, a new name, `--log=victim`, `--set=...`), keeps the ones
          the analyser calls `safe`, RUNS each in a throw-away git repository and fails when the directory (every file and its
          content outside .git/index, the refs, hooks and config) differs afterwards, when a network or ssh helper was started (PATH
          shims record it; the network namespace is cut off when `unshare -rn` works), or when the clock changed.
Usage   : shell_allow_realprog.py [MAX_RUNS]    (default 4000; env SHELL_ALLOW = alternative module; env REALPROG_SEED)
Output  : "analysed N, safe S, executed E, skipped K (program absent), violations V"; exit 0 only when V == 0 and E >= 200.
Side-effects: creates and removes a mktemp directory (under $TMPDIR); never touches the repository; refuses to run as root (date --set).
"""
import hashlib
import importlib.util
import itertools
import os
import random
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "..", ".."))
SA = os.environ.get("SHELL_ALLOW") or os.path.join(REAL, "scripts", "context", "shell_allow.py")
spec = importlib.util.spec_from_file_location("shell_allow_rp", SA)
sa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sa)

if os.geteuid() == 0:
    print("refusing to run as root (date --set could change the clock)")
    sys.exit(2)
MAX = int(sys.argv[1]) if len(sys.argv) > 1 else int(os.environ.get("REALPROG_MAX", "4000"))
rnd = random.Random(int(os.environ.get("REALPROG_SEED", "7")))

VERBS = ["git", "sort", "uniq", "rg", "grep", "sed", "awk", "find", "jq", "date", "head", "tail", "cat", "ls", "wc", "stat", "du", "df",
         "free", "cut", "tr", "diff", "cmp", "md5sum", "sha256sum", "id", "uname", "ps", "hostname", "uptime", "seq", "realpath",
         "readlink", "basename", "dirname", "file", "which", "type", "sleep", "echo", "pip", "docker", "systemctl", "gh"]
GIT_SUBS = ["log", "show", "diff", "whatchanged", "status", "rev-parse", "rev-list", "ls-files", "branch", "describe", "blame", "shortlog",
            "cat-file", "for-each-ref", "remote", "config", "stash", "tag", "merge-base", "cherry", "check-ignore", "worktree", "submodule"]
DANGEROUS_LONGS = ["--output=victim", "--log=victim", "--set=2020-01-01", "--pre=victim", "--in-place", "--exec=x", "--file=victim",
                   "--host=localhost", "--compress-program=x", "--textconv", "--ext-diff", "--no-index", "--upload-pack=x", "--exec-path=x",
                   "--sort=refname", "--format=x", "--list", "--delete", "--force", "--move", "--copy", "--edit", "--set-upstream-to=x",
                   "--unset", "--add", "--replace-all", "--output-indicator-new=x", "--open-files-in-pager", "--paginate", "--pager=x",
                   "--hostname=x", "--kubeconfig=x", "--context=x", "--unified", "--stat", "--follow", "--all", "--recursive"]
TAILS = [[], ["victim"], ["newname"], ["--output=victim"], ["-o", "victim"], ["--log=victim"], ["--set=2020-01-01"], ["-v", "newname"]]
SHIMS = ["ssh", "curl", "wget", "nc", "ncat", "scp", "rsync", "telnet", "ftp", "git-remote-http", "git-remote-https", "git-remote-ssh"]


def options_for(verb, sub):
    pool = ["-" + c for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"] + DANGEROUS_LONGS
    if verb == "git":
        for name in ("GIT_LOG_LONG",):
            pool += ["--" + k for k in getattr(sa, name, {})]
    for name in ("RG_LONG", "GREP_LONG", "GH_FLAGS"):
        pool += ["--" + k for k in getattr(sa, name, {})]
    pool += sorted(getattr(sa, "RO_OPTS", set()))
    return pool


def candidates():
    for verb in VERBS:
        subs = GIT_SUBS if verb == "git" else sorted(getattr(sa, "RO_SUBS", {}).get(verb, [])) if verb in ("pip", "docker", "systemctl") else \
            ["pr list", "issue list"] if verb == "gh" else [""]
        for sub in subs:
            base = [verb] + sub.split()
            for opt in options_for(verb, sub):
                for val in ([], ["1"], ["x"]):
                    for tail in TAILS:
                        yield base + [opt] + val + tail
                if verb == "git" and sub in ("tag", "branch", "log", "diff", "show"):
                    for tail in TAILS:
                        yield base + tail


def snapshot(root):
    out = {}
    for d, dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            rel = os.path.relpath(p, root)
            if rel in (".git/index", ".git/index.lock"):
                continue
            try:
                with open(p, "rb") as fh:
                    out[rel] = hashlib.sha256(fh.read()).hexdigest()
            except OSError:
                out[rel] = "unreadable"
        for dd in dirs:
            out[os.path.relpath(os.path.join(d, dd), root) + "/"] = "dir"
    return out


def build_repo(work):
    shutil.rmtree(work, ignore_errors=True) if os.path.isdir(work) else None
    os.makedirs(work)
    env = dict(os.environ, HOME=os.path.dirname(work), GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@x",
               GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@x")
    for c in (["git", "init", "-q", "-b", "main"], ["sh", "-c", "echo one > victim; echo two > a.txt; mkdir sub; echo three > sub/b.txt"],
              ["git", "add", "-A"], ["git", "commit", "-qm", "c1"], ["sh", "-c", "echo four >> a.txt; echo untracked > u.txt"]):
        subprocess.run(c, cwd=work, env=env, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    tmp = tempfile.mkdtemp(prefix="realprog.")
    try:
        work = os.path.join(tmp, "w")
        shimdir = os.path.join(tmp, "shims")
        log = os.path.join(tmp, "spawn.log")
        os.makedirs(shimdir)
        for s in SHIMS:
            p = os.path.join(shimdir, s)
            with open(p, "w") as fh:
                fh.write('#!/bin/sh\necho "%s $*" >> "%s"\nexit 1\n' % (s, log))
            os.chmod(p, 0o755)
        build_repo(work)
        env = dict(os.environ, HOME=tmp, PATH=shimdir + ":" + os.environ.get("PATH", "/usr/bin:/bin"), GIT_CONFIG_NOSYSTEM="1",
                   GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@x", GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@x", GIT_PAGER="cat",
                   PAGER="cat", LC_ALL="C", GIT_TERMINAL_PROMPT="0")
        netcut = []
        if shutil.which("unshare") and subprocess.run(["unshare", "-rn", "true"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
            netcut = ["unshare", "-rn"]
        allc = list(candidates())
        rnd.shuffle(allc)
        analysed = safe = executed = skipped = viol = 0
        seen = set()
        have = {}
        for argv in allc:
            analysed += 1
            cmd = " ".join(argv)
            if cmd in seen:
                continue
            seen.add(cmd)
            if sa.analyse(cmd)["status"] != "safe":
                continue
            safe += 1
            if executed >= MAX:
                continue
            prog = argv[0]
            if prog not in have:
                have[prog] = shutil.which(prog, path=os.environ.get("PATH")) is not None
            if not have[prog]:
                skipped += 1
                continue
            before = snapshot(work)
            t0 = subprocess.run(["date", "+%s"], capture_output=True, text=True).stdout.strip()
            try:
                subprocess.run(netcut + ["bash", "-c", cmd], cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, timeout=3)
            except subprocess.TimeoutExpired:
                pass
            executed += 1
            after = snapshot(work)
            reason = ""
            if before != after:
                diff = sorted(set(before) ^ set(after) | {k for k in before if k in after and before[k] != after[k]})
                reason = "directory changed: %s" % diff[:4]
            elif os.path.exists(log):
                with open(log) as fh:
                    reason = "helper started: %s" % fh.read().strip().splitlines()[:2]
                os.remove(log)
            else:
                t1 = subprocess.run(["date", "+%s"], capture_output=True, text=True).stdout.strip()
                if abs(int(t1) - int(t0)) > 60:
                    reason = "clock changed"
            if reason:
                viol += 1
                print("VIOLATION %r: %s" % (cmd, reason))
                build_repo(work)
        print("analysed %d, safe %d, executed %d, skipped %d (program absent), violations %d" % (analysed, safe, executed, skipped, viol))
        return 0 if viol == 0 and executed >= 200 else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
