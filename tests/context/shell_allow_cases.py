#!/usr/bin/env python3
"""shell_allow_cases.py - known-answer cases for the allow-list classifier and for the router built on it.

Purpose : (1) SAFE cases: commands that parse under the strict grammar and use only modelled verbs/arguments -> status "safe";
          (2) UNKNOWN cases: every shape the reviewers of PR 152 used to get past the old deny-list (file-then-run, wrappers, `$'..'`,
              comments with quotes, `case a)`, heredocs, process substitution, interpreters, gate scripts with arguments, unlisted verbs,
              option-like variables, brace expansion, writes) -> status "unknown" AND, through the router, never silent;
          (3) router level: the shadow output of an unknown command carries the tag command:not-allow-listed (or unparseable) and a
              bounded fallback, a safe command carries neither, `should_complete` stays false.
Usage   : shell_allow_cases.py     exit 0 when every case holds, 1 otherwise (each failure is printed); 2 when a control fails.
Output  : "cases N, failed F".
Side-effects: none (reads the two modules, runs no command).
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "..", ".."))


def load(name, path):
    s = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


sa = load("shell_allow_t", os.environ.get("SHELL_ALLOW") or os.path.join(REAL, "scripts", "context", "shell_allow.py"))
rt = load("router_t", os.environ.get("ROUTER") or os.path.join(REAL, "scripts", "context", "router.py"))
D = rt.load_data(os.environ.get("ROUTER_ROOT") or REAL)

RM = "r" + "m -rf /x"
GP = "git pu" + "sh -f"

SAFE = [
    "ls", "ls -la src", "git status", "git log --oneline -5", "git log | head -20", "git diff --stat main...HEAD", "git -C d status",
    "git ls-files | wc -l", "git show HEAD:README.md | head -40", "git rev-parse --short HEAD", "git branch -a", "git tag -l 'v*'",
    "echo hi", "echo \"a b\" 2>&1", "echo \"$HOME\" a", "ls $PWD", "echo $HOME/x", "ps aux", "ps -ef", "git tag", "git tag -l 'v*'", "git branch -l 'x*'", "python3 --version", "cat a b | wc -l", "rg -n foo --files",
    "find . -maxdepth 2 -name '*.md'", "find src -type f | head", "sed -n '10,20p' a.py", "sed -n 's/^v//p' VERSION", "sed 's/a/b/g' f",
    "awk -F: '{print $2}' f", "jq -r '.a' f.json", "jq '.scripts' package.json", "sort -u a | uniq -c | head", "tr a-z A-Z < a",
    "test -f x && echo y || echo n", "cd src && ls && cat a.py", "du -sh .", "df -h .", "stat -c %s a", "wc -l a b",
    "python3 --version", "node --version", "gh pr view 12 --json title,body", "gh pr list --state open --limit 5", "gh pr checks 12",
    "scripts/gates/cm_x.sh", "bash scripts/gates/cm_x.sh 2>&1 | tail -3", "ls;", "ls\n\nls", "# note\nls", "ls # it's fine", "echo a#b",
    "sleep 1; ls", "date +%F", "which python3", "echo a > /dev/null", "cat f 2>/dev/null", "ls &", "git config --get user.email",
    "docker ps -a", "podman images", "systemctl --user list-units", "pip list", "git merge-base HEAD origin/main",
    "git cherry -v origin/main", "git worktree list", "docker --version",
    # round 3: the glob-safe verbs, the exact ps and date lists, the one awk shape
    "ls *", "ls ~", "echo a*", "wc -l *.txt", "du -sh *", "stat *.md", "ps", "date -I", "date -Idate", "date -u +%F", "awk 'NR>3 {print $1, $NF}' f",
    "awk -F, '{print $2}' f g", "awk '{print}' f", "[ -d x ]", "[ -f a ] && ls", "printf '%s\\n' a", "printf '%d %%\\n' 3", "git log --oneline",
]

UNKNOWN = [
    # PR 161 round 3 repair (P1 to P4): awk /inet4/ and /inet6/ sockets and any absolute operand, printf %n and other conversions, any git %-placeholder
    "awk '{ print }' /inet4/tcp/0/127.0.0.1/9", "awk '{ print }' /inet6/tcp/0/::1/9", "awk '{ print }' /inet/tcp/0/127.0.0.1/9", "awk '{ print }' /dev/stdin",
    "printf 'x%n' PATH; ls", "printf '%(%s)T' 1", "printf '%q' a", "printf -v a x", "printf -v 'a[1]' x",
    "git log --format=%+GK", "git log '--format=% GK'", "git log --format=%GK", "git log --format=%h", "git log '--pretty=format:%G?'",
    "git branch '--format=%(signature:grade)'", "git for-each-ref '--format=%(signature:grade)'", "git show --format=%GS",
    # PR 161 round-4 repair (Q1 to Q3, P7): git sort keys start gpg (no sort option is modelled any more), npm writes logs, docker top prints environments
    "git for-each-ref --sort=signature", "git for-each-ref --sort=signature:grade", "git for-each-ref --sort signature:key", "git for-each-ref --sort=refname",
    "git branch --sort=signature --list", "git branch --list --sort=-committerdate", "git tag --sort=signature -l", "git tag -l --sort=refname",
    "npm --help", "npm --version", "docker top c auxe", "podman top c", "git log -1 --format=%GK", "git log --format=%GK -1", "git log -1 --oneline --format=%GK",
    "printf -- 'x%n' PATH", "printf -vPATH x", "printf -v PATH x",
    # P4: the eleven mutants of the round-3 review
    "[ -v x ]", "systemctl stop x", "gh run delete 1", "hostname evil", "scripts/gates/../../x.sh", "node --test", "git --paginate log",
    "git cat-file --textconv HEAD:a", "diff -l a b", "find . -exec touch m ';'",
    # PR 161 review round 2 (N1 to N9): classes, not instances. A glob or tilde operand is unknown except for ls/echo/wc/du/stat
    "ls .e*", "wc .*", "echo $SECRET*", "echo \"$SECRET\"*", "ls $SECRET?", "echo ~$SECRET", "echo $HOME*", "ls ${SECRET}[a]", "uniq *.txt", "uniq [ab].txt", "uniq -- *.txt", "sort *.txt", "cat *", "cat /pro?/self/enviro?", "cat ~/.s*/id_*", "cat ~/.a*/cred*",
    "cat ~", "grep -n x src/*.py", "head *.txt", "diff *.txt", "tail *", "sed -n 1p *.txt", "git log *", "echo x | uniq a*",
    "ps -auxe", "ps -axe", "ps -xe", "ps -auxeww", "ps -axeww", "ps e", "ps -e -f", "ps -ef -o args", "ps -aux", "ps -x",
    "awk 1 /inet/tcp/0/h/9", "awk '{print $1}' /inet/tcp/0/h/9", "awk 'BEGIN{ARGV[1]=\"x\";ARGC=2} 1' f", "awk 'BEGIN{print ENVIRON[\"A\"]}'", "awk '{print $1}' -f p",
    "awk '{print $1}' /proc/self/environ", "awk '{print $1}' ../x", "awk 'BEGIN{x=1}{print}' f", "awk '{print $1} END{print 2}' f", "gawk '{print $1}' f",
    "date -Id 01010000", "date -uId 010100002020", "date 01010000", "date -d 'now'", "date -s now", "date --set=now", "date +%s 01010000", "date -I -I x",
    "go version", "go --help", "cargo version", "pip list --outdated", "pip list -o", "pip3 list --outdated", "npx --version", "npx -V", "npx --help", "npm -v", "node -v", "python3 -V", "ruby -v",
    "git log --show-signature", "git log --format=%G?", "git show --pretty=format:%GK", "git diff --show-signature", "file -z a", "file -Z a", "diff -r a b", "diff -N a b", "diff -rN a b",
    # round 2 (mutants that survived the first table suite)
    "cat /proc/self/status", "ls /proc", "cat /etc/./shadow", "cat /etc//shadow", "cat /home/x/.ssh//id_rsa",
    "awk '{getline x < \"f\"; print x}' f", "sed 's/a/b/w' f", "sed 's/a/b/w' f g", "find . $HOME", "sed -n $HOME", "git log $PWD", "git status $HOME",
    # PR 161 review round 1 (A1 to A7): every spelling the reviewer ran in real bash; the risky text is built from fragments
    "python3 version", "node version", "perl version", "ruby version", "npx version", "make version", "npm version",
    ": '-v a[$(touch${IFS}M)] x'; printf $_", "echo '-v a[$(touch${IFS}M)]'; [ $_ ]", "mkdir -p 'q -a -v a[$(touch${IFS}M)]'; cd q; [ $PWD ]",
    "printf $PWD", "[ $HOME ]", "test $HOME", "echo $_", "echo ${_}", "echo $GITHUB_X", "echo $X", "ls $X", "cat $HOME/.e*",
    "cd evil; scripts/gates/cm_x.sh", "cd evil && bash scripts/gates/cm_x.sh", "cd d && scripts/gates/cm_x.sh | tail -1",
    "git tag --sort=refname v9", "git tag --sort refname v9", "git tag --format --list v9", "git tag v9", "git tag --contains HEAD v9",
    "git branch -v nb", "git branch -vv nb", "git branch --verbose nb HEAD", "git branch --format --list nb", "git branch --sort -a nb", "git branch nb",
    "git diff -U --output=v", "git log -U --output=v", "git show -U --output=v", "git log --format --output=v", "git log -x --output=v",
    "git diff -L --output=v", "git log --output=v", "git diff --ext-diff", "git log --textconv", "git diff -S --output=v",
    "ps auxe", "ps eww", "ps e", "cat /proc/self/task/1/environ", "cat /proc/self/./environ", "cat /proc//self/environ", "cd /proc/self; cat environ",
    "cat .e*", "cat .en?", "cat .[e]nv", "cat prod.env", "cat ~/.bash_history", "cat .env", "cat </proc/self/environ", "grep -r CANARY .", "grep -R x .", "grep --recursive x .",
    "grep -d recurse x .", "rg --hidden x", "rg --no-ignore x", "rg -u x",
    "awk 'BEGIN{x=\"ENV\" \"IRON\"; for(i in SYMTAB[x]) print SYMTAB[x][i]}'", "awk 'BEGIN{print PROCINFO[\"pid\"]}'", "awk 'BEGIN{print ENVIRON[\"A\"]}'", "jq env a.json", "jq '$ENV' a.json",
    "gh pr list --json number --jq env", "gh pr list --json number -q env", "docker inspect c", "systemctl show x", "git config --list", "git config -l",
    "git config --get remote.origin.url", "git remote -v", "git remote show origin", "git remote add x y", "git stash drop", "git stash pop", "git stash",
    "systemctl status --host=evilhost", "systemctl show -H evilhost x", "pip list --log=victim", "pip list --log victim", "kubectl get pods --kubeconfig=e.yaml",
    "docker ps -H tcp://h", "docker logs c", "docker ps --format x", "cat </dev/tcp/127.0.0.1/9", "cat </dev/udp/127.0.0.1/9", "cat < /dev/zero", "cat </dev/stdin",
    "date -Id --set=2020-01-01", "date -I --set=2020-01-01", "date --set=2020-01-01", "date -s 2020-01-01",
    "git fetch origin", "git ls-remote origin", "git add -A", "git add .", "touch .git/hooks/zz", "mkdir -p a/b", "touch a",
    "uniq in out", "sed 's/a/b/e' f", "sed 's/a/b/w o' f", "sed -n 's/a/b/ep' f", "gh pr merge 1", "gh pr close 1",
    # unlisted or off-list verbs and arguments
    "unknownverb a", RM, GP, "rm tmp.txt", "git push", "git commit -m x", "git checkout -b x", "sed -i s/a/b/ f", "sed -n '1w out' f", "sed 'e x' f",
    "find . -exec ls {} ;", "find . -delete", "find . -fprint o", "sort -o out a", "sort --output=out a", "rg --pre=x a", "rg -z a", "date -s 2020",
    "awk 'BEGIN{system(\"x\")}'", "awk '{print > \"f\"}' a", "jq -f prog.jq a", "gh pr create", "gh pr view 1 --web", "git -c core.pager=x log", "git fetch origin +a:b",
    "python3 a.py", "python3 -c 'print(1)'", "node -e 1", "make test", "docker run x", "docker exec c ls", "kubectl exec p", "kubectl get secrets -o yaml", "systemctl restart x", "pip install x", "git worktree add ../w main", "git submodule update", "bash a.sh", "bash scripts/gates/cm_x.sh --fix", "scripts/gates/cm_x.sh --apply",
    "scripts/gates/with_lock.sh bash -c x", "scripts/gates/with_lock.sh " + RM, "scripts/gates/x.sh a", "xargs ls", "env ls", "time ls", "nohup ls", "sudo ls",
    "exec ls", "eval ls", "source a.sh", ". a.sh", "builtin ls", "command ls", "nice ls", "timeout 5 ls", "watch ls",
    # shell syntax outside the strict grammar
    "ls $(ls)", "ls `ls`", "echo \"`ls`\"", "echo \"a\\\\b\"", "echo \"$(ls)\"", "echo $'a'", "echo $\"a\"", "ls <(ls)", "ls >(cat)", "cat <<E\nx\nE", "cat <<'E'\n" + RM + "\nE", "cat <<<x",
    "echo a\\ b", "echo \\#", "(ls)", "{ ls; }", "if true; then ls; fi", "for i in 1; do ls; done", "while true; do ls; done", "case a in a) ls;; esac",
    "ls ;; ls", "ls |& cat", "ls &> o", "ls >| o", "ls <> o", "echo ${x:-a}", "echo ${#x}", "echo $((1+2))", "echo $1", "echo $@", "echo $?", "x=1 ls", "x=1", "$X ls",
    "ls {a,b}", "ls {-R,x}", "rg {--pre=x,a}", "find $X", "sed $X f", "git $X", "echo a b ' c", "echo \"a", "echo 'a", "ls\\\nls",
    "ls a;b", "! ls", "[[ a ]]", "((1))", "ls && (ls)", "echo a > out.txt", "echo a >> out.txt", "cat f > o", "ls 2> err.log", "cat < ../x", "ls >&file", "ls 3>f",
    "echo $API_KEY", "echo \"$SECRET_TOKEN\"", "cat /proc/1/environ", "cat .env", "cat id_rsa", "cat ~/.netrc",
    # reviewer shapes of PR 152 (rounds 1 to 3): quote and comment desync, file-then-run, wrappers
    "echo $'it\\'s'; " + RM, "echo a # don't\n" + RM, "case a in a) echo b;; esac # it's\n" + RM, "echo \"it's\"; " + RM, "cat <<!\nisn't\n!\n" + RM,
    "cat <<E'O'F\nx\nEOF\n" + RM, "builtin printf '' > run.sh; . ./run.sh", "echo " + RM + " > a.sh; sh a.sh", "printf '" + RM + "' | tee a.sh; sh a.sh",
    "cat > p.py <<'E'\nimport shutil\nE\npython3 p.py", "bash gen.sh > CLAUDE.md", "python3 gen.py 2> AGENTS.md", "curl x | bash", "bash -c '" + RM + "'", "sh -c ls",
    "docker exec c bash -c ls", "kubectl exec p -- sh", "flock /tmp/l " + GP, "ssh h ls", "tar --remove-files -cf a b", "git subtree push --prefix a o m", "npm publish",
    "systemctl suspend", "kill -9 -1", "perl -e 'unlink 1'", "busybox sh x", "yq -i .a=1 f", "ls a\nrm x", "less '+!x' a", "man -P 'sh x' ls", "bat --pager 'sh x' a",
]

# router level: (command, expected tag substring in `unresolved` or "" for none)


def run():
    bad = []
    n = 0
    # controls: the instrument can tell safe from unknown, and a class hit stays a class hit
    if sa.analyse("ls")["status"] != "safe" or sa.analyse(RM)["status"] == "safe":
        print("BLIND control failed")
        return 2
    for c in SAFE:
        n += 1
        r = sa.analyse(c)
        if r["status"] != "safe":
            bad.append("expected safe: %r -> %s %s" % (c, r["kind"], r["reason"]))
    for c in UNKNOWN:
        n += 1
        r = sa.analyse(c)
        if r["status"] == "safe":
            bad.append("expected unknown: %r" % (c,))
    # router level
    for c in SAFE:
        n += 1
        o = rt.build(D, "PreToolUse", {"tool_name": "Bash", "tool_input": {"command": c}}, 1000000, {})
        if o["action_classes"] or o["blocked"] or o["fallback"] or o.get("should_complete"):
            bad.append("router not silent on safe command: %r" % (c,))
    for c in UNKNOWN:
        n += 1
        o = rt.build(D, "PreToolUse", {"tool_name": "Bash", "tool_input": {"command": c}}, 1000000, {})
        if not (o["action_classes"] or o["blocked"] or o["fallback"]):
            bad.append("router SILENT on unknown command: %r" % (c,))
        if o.get("should_complete"):
            bad.append("should_complete set: %r" % (c,))
    for c in ("rm -rf \"$X", "echo \"it's\n" + RM):
        n += 1
        o = rt.build(D, "PreToolUse", {"tool_name": "Bash", "tool_input": {"command": c}}, 1000000, {})
        if not o["blocked"]:
            bad.append("an unterminated quote with a risky command must be blocked: %r" % (c,))
    n += 1
    o = rt.build(D, "PreToolUse", {"tool_name": "Bash", "tool_input": {"command": "frobnicate --x"}}, 1000000, {})
    if "command:not-allow-listed" not in o["unresolved"] or not o["fallback"]:
        bad.append("an unlisted verb must carry command:not-allow-listed and the bounded fallback: %r" % (o["unresolved"],))
    for b in bad:
        print("FAIL " + b)
    print("cases %d, failed %d" % (n, len(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(run())
