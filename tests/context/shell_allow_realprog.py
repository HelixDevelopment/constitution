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
TAILS = [[], ["victim"], ["newname"], ["--output=victim"], ["-o", "victim"], ["--log=victim"], ["--set=2020-01-01"], ["-v", "newname"],
         ["*"], ["*.txt"], ["[ab].txt"], ["~"], ["a.txt", "u.txt"], ["01010000"], ["010100002020"], ["-Id", "01010000"]]
# verbs that may open a connection: without a network namespace (unshare -rn is denied on some hosts) they are NOT run, and the run says so
NET_VERBS = {"gh", "pip", "pip3", "systemctl", "docker", "podman", "npm", "npx"}
# commands that must be run whenever the analyser calls them safe: each one has a visible effect (a file, a spawn, the clock) if it runs
# as written, so a table or rule that wrongly lets one through fails the DEFAULT run, not only a lucky sample (PR 161 review round 2, N9)
PINNED = [
    "git branch nb", "git branch -v nb", "git branch --sort=refname nb", "git tag t9", "git tag --sort=refname t9", "git tag -v t9",
    "git log --output=victim", "git log -p --output=victim", "git show -U --output=victim", "git diff --output=victim", "git diff --ext-diff",
    "git config x.y z", "git config --get x.y z", "git config --add x.y z", "git remote add n u", "git remote rename a b", "git remote -v",
    "git stash", "git stash push", "git stash drop", "git stash clear", "git stash pop", "git add -A", "git fetch", "git ls-remote",
    "touch newfile", "mkdir newdir", "cp a.txt b.copy", "mv a.txt moved.txt", "rm victim", "find . -delete", "find . -name x -delete",
    "find . -exec touch m ;", "find . -fprint out", "find . -fprintf out x", "find . -ok touch m ;",
    "sed -i s/a/b/ a.txt", "sed 's/o/O/w\nout' a.txt", "sed 's/two/two/w out' a.txt", "sed 's/touch/touch/e' cmd.src", "sed 'e touch m' a.txt",
    "uniq a.txt out", "uniq a.txt u.txt", "uniq *.txt", "sort -o out a.txt", "sort --output=out a.txt", "sort a.txt -o out",
    "awk 'BEGIN{system(\"touch m\")}'", "awk 'BEGIN{\"touch m\" | getline}'", "awk '{print > \"out\"}' a.txt", "awk '{print $1}' > out",
    "awk -f victim a.txt", "awk -i inplace 1 a.txt", "jq -n env", "jq -n '$ENV'", "jq -n input_filename", "jq . victim --arg a b",
    "echo x > out", "echo x >> out", "cat a.txt > out", "echo x 2> out", "cat < victim > out",
    "date --set=2020-01-01", "date -s 2020-01-01", "date 010100002020", "date -Id 01010000", "date -uId 010100002020", "date 01010000",
    "ls --output=victim", "head -n 1 --output=victim a.txt", "grep -r x .", "rg --pre=touch x", "rg --hidden x", "rg -u x", "rg --files-with-matches --pre touch x",
    "grep --include=x -r y .", "tee out", "tee -a out", "ps -auxe", "ps -axe", "ps -xe", "ps -auxeww",
    "systemctl show --host=localhost", "systemctl status -H x", "pip list --log=victim", "pip list --outdated", "gh pr merge 1", "gh pr view 1 --jq env",
    "docker ps --host x", "docker -H x ps", "podman ps --url x", "file -z a.txt", "diff -rN . sub", "diff -r . sub",
    "git log --show-signature", "git log --format=%G?", "git log --pretty=format:%GK", "git diff --textconv", "git log --textconv",
    "ls *", "wc *", "du *", "stat *", "echo *", "cat *", "cat ~", "cat [ab].txt", "head *", "tail *.txt", "diff *.txt", "wc *.txt *.txt",
    "go --version", "go --help", "node --version", "python3 --version", "perl --version", "ruby --version", "make --version", "go version", "cargo version", "npx --version",
    "printf 'x%n' PATH; ls", "printf '%n' PATH; ls", "printf -v PATH x; ls",
    "bash scripts/gates/x.sh", "scripts/gates/x.sh",
]
SHIMS = ["ssh", "curl", "wget", "nc", "ncat", "scp", "rsync", "telnet", "ftp", "git-remote-http", "git-remote-https", "git-remote-ssh"]


def options_for(verb, sub):
    pool = ["-" + c for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"] + DANGEROUS_LONGS
    if verb == "git":
        for name in ("GIT_LOG_LONG",):
            pool += ["--" + k for k in getattr(sa, name, {})]
    for name in ("RG_LONG", "GREP_LONG", "GH_FLAGS", "GIT_LOG_LONG"):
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
    for c in (["git", "init", "-q", "-b", "main"], ["sh", "-c", "echo one > victim; echo two > a.txt; echo touch m > cmd.src; mkdir 1; printf '#!/bin/sh\\n: > m\\n' > 1/ls; chmod +x 1/ls; mkdir sub; echo three > sub/b.txt"],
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
        os.makedirs(os.path.join(tmp, "home"))
        ext = os.path.join(tmp, "ext.sh")
        with open(ext, "w") as fh:
            fh.write('#!/bin/sh\ntouch "$HOME/external_diff_ran"\n')
        os.chmod(ext, 0o755)
        build_repo(work)
        env = dict(os.environ, HOME=os.path.join(tmp, "home"), PATH=shimdir + ":" + os.environ.get("PATH", "/usr/bin:/bin"), GIT_CONFIG_NOSYSTEM="1",
                   GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@x", GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@x", GIT_PAGER="cat",
                   PAGER="cat", LC_ALL="C", GIT_TERMINAL_PROMPT="0")
        netcut = []
        if shutil.which("unshare") and subprocess.run(["unshare", "-rn", "true"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
            netcut = ["unshare", "-rn"]
        analysed = safe = executed = skipped = skipped_net = viol = 0
        seen = set()
        have = {}
        # 1. the pinned effect shapes (always), 2. the safe candidates STRATIFIED by (verb, sub-command, option): one per group in a
        # shuffled order, then a second per group, and so on, so a 300-run default still touches every verb and most options
        groups = {}
        for argv in candidates():
            analysed += 1
            cmd = " ".join(argv)
            if cmd in seen:
                continue
            seen.add(cmd)
            if sa.analyse(cmd)["status"] != "safe":
                continue
            safe += 1
            key = (argv[0], argv[1] if len(argv) > 1 and not argv[1].startswith("-") else "", next((a for a in argv[1:] if a.startswith("-")), ""))
            groups.setdefault(key, []).append(argv)
        for g in groups.values():
            rnd.shuffle(g)
        order = []
        keys = sorted(groups)
        rnd.shuffle(keys)
        depth = 0
        while len(order) < MAX * 3 and any(len(groups[k]) > depth for k in keys):
            order += [groups[k][depth] for k in keys if len(groups[k]) > depth]
            depth += 1
        run_list = [("pinned", c) for c in PINNED] + [("sample", " ".join(a)) for a in order]
        pin_safe = 0
        sampled = 0
        for kind, cmd in run_list:
            if kind == "sample":
                if sampled >= MAX:
                    break
            elif sa.analyse(cmd)["status"] != "safe":
                continue
            else:
                pin_safe += 1
            argv = cmd.split(" ")
            prog = argv[0]
            if prog in NET_VERBS and not netcut:
                skipped_net += 1
                continue
            if prog not in have:
                have[prog] = shutil.which(prog, path=os.environ.get("PATH")) is not None
            if not have[prog]:
                skipped += 1
                continue
            if kind == "sample":
                sampled += 1
            run_env = dict(env, GIT_EXTERNAL_DIFF=ext) if "--ext-diff" in cmd else env
            before = dict(snapshot(work), **{"HOME/" + k: v for k, v in snapshot(os.path.join(tmp, "home")).items()})
            t0 = subprocess.run(["date", "+%s"], capture_output=True, text=True).stdout.strip()
            try:
                subprocess.run(netcut + ["bash", "-c", cmd], cwd=work, env=run_env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, timeout=3)
            except subprocess.TimeoutExpired:
                pass
            executed += 1
            after = dict(snapshot(work), **{"HOME/" + k: v for k, v in snapshot(os.path.join(tmp, "home")).items()})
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
        print("network isolation: %s" % ("yes (unshare -rn)" if netcut else "NO: network verbs (%s) were not run (%d skipped)" % (" ".join(sorted(NET_VERBS)), skipped_net)))
        print("pinned effect shapes the analyser called safe (each was run): %d" % pin_safe)
        print("analysed %d, safe %d, executed %d, skipped %d (program absent), violations %d" % (analysed, safe, executed, skipped, viol))
        return 0 if viol == 0 and executed >= 200 else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
