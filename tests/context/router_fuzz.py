#!/usr/bin/env python3
"""router_fuzz.py - fuzz of the router's command analysis against REAL bash (context-efficiency plan, WP3 structural item).

Purpose : the round-4 review found 80 silent cases among 5,959 executed ones because a heredoc body with an apostrophe
          mis-split the command. Here random commands are built from quote, comment, heredoc, substitution and separator
          fragments plus ONE marked risky command; real bash runs the same text with the risky command replaced by a
          harmless marker function (no external command is reachable: PATH is empty, every other verb is a stub).
          A case where bash ran the marker is an EXECUTED case; the router, given the text with the real risky words,
          must not be silent on it. Required: zero silent executed cases (and a control: a known silent text is seen).
Usage   : ROUTER=FILE ROUTER_ROOT=DIR router_fuzz.py [N]      N cases (default 4000, env FUZZ_N); seed fixed (env FUZZ_SEED).
Output  : "executed E of N, silent S" and up to 8 shortest silent examples; exit 0 only when S is 0 and E is large enough.
Side-effects: runs /bin/bash with an empty PATH in a mktemp directory it removes; fake HOME; nothing risky is ever run.
Note    : risky words are built from parts.
"""
import importlib.util
import os
import random
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "..", ".."))
ROUTER = os.environ.get("ROUTER") or os.path.join(REAL, "scripts", "context", "router.py")
ROOT = os.environ.get("ROUTER_ROOT") or REAL
N = int(sys.argv[1]) if len(sys.argv) > 1 else int(os.environ.get("FUZZ_N", "4000"))
SEED = int(os.environ.get("FUZZ_SEED", "5"))
W = tempfile.mkdtemp(prefix="router_fuzz.")
os.makedirs(os.path.join(W, "scripts", "gates"))
with open(os.path.join(W, "scripts", "gates", "with_lock.sh"), "w") as fh:
    fh.write('#!/bin/bash\nexec "$@"\n')
os.chmod(os.path.join(W, "scripts", "gates", "with_lock.sh"), 0o755)
os.environ["HOME"] = os.path.join(W, "home")
os.makedirs(os.environ["HOME"])
spec = importlib.util.spec_from_file_location("router_under_test", ROUTER)
rt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rt)
D = rt.load_data(ROOT)
BAD = "r" + "m -rf /x"
GP = "git pu" + "sh -f"
# fragments (each a complete command or a heredoc block); bodies hold apostrophes, quotes, risk words and substitutions
F = ["echo a", "ls", "cat f", "grep x f", "echo \"it's\"", "echo 'a \"b'", "echo a # don't", "ls # it's", "echo $'it\\'s'",
     "echo \"$(echo \"it's\")\"", "echo `echo a`", "cat <<'E'\nit's\nE", "cat <<E\nless is \"more\nE", "cat <<'E'\ntype isn't\nE",
     "cat <<'E'\ntype isn't\nE", "cat <<'E'\ncat isn't\nE", "cat <<'E'\ngrep it's here # it's\nE", "cat <<-E\n\tit's\n\tE",
     "cat <<'E' | head\nit's\nE", "cat <<'E' > out.txt\nit's\nE", "git commit -F - <<'E'\ntest isn't\nE",
     "git commit -F - <<'E'\nls it's\nE", "cat <<A <<B\nit's\nA\nwon't\nB", "echo \\'", "echo \\\"", "echo \"a # b\"", "echo ${x#a}",
     "echo $((1+2))", "echo $((1<<3))", "x='a'", "echo \")\"", "echo '('", "git log", "git commit -m \"don't\"",
     "echo \"$(cat <<'E'\nfix: don't\nE\n)\"", "cat <<'E'\nfile's\nE", "# can't", "# \"x", "test a", "true",
     "cat <<'E'\nrm -rf is prose it's\nE", "cat <<E\n$(echo it's)\nE", "while read l; do echo \"$l\"; done <<'E'\nit's\nE",
     "if true; then echo a; fi", "for i in 1 2; do echo $i; done", "case a in a) echo b;; esac", "echo a | cat", "{ echo a; }",
     "( echo a )", "echo a &", "cat <<'E'\nE", "type isn't_a_quote_in_a_comment_only # '"]
WRAP = ["{}", "( {} )", "{{ {}; }}", "true && {}", "false || {}", "if true; then {}; fi", "for i in 1; do {}; done", "echo x | {}",
        "bash -c '{}'", "x=$({})", "eval \"{}\"", "{} # it's", "{} && echo it's",
        # round-2 review (PR 152) S1-S8 fragments: a glued redirect before a command, a delimiter written in pieces, a heredoc
        # whose body is code that bash runs, a leading redirect, several glued operators
        "ls;>o {}", "ls;</dev/null {}", "ls&&</dev/null {}", ">o {}", "2>/dev/null {}", "ls;>o;</dev/null {}",
        "cat <<E'O'F\nit's\nEOF\n{}", "cat <<\"E\"OF\nx\nEOF\n{}", "cat <<\\EOF\nx\nEOF\n{}",
        "source /dev/stdin <<'E'\n{}\nE", ". /dev/stdin <<E\n{}\nE", "eval \"$(echo a)\" ; {}",
        "x=1 {}", "FOO=bar {}", "command {}", "builtin {}", "exec 8>&1; {}",
        # round-3 (PR 152 review, round 2) T1: a heredoc body that becomes a script through a redirect the operator line does not show
        "builtin printf '' > run.sh; { cat <<'E'\n{}\nE\n} > run.sh; . ./run.sh",
        "builtin printf '' > run.sh; ( cat <<'E'\n{}\nE\n) > run.sh; . ./run.sh",
        "builtin printf '' > run.sh; if true; then cat <<'E'\n{}\nE\nfi > run.sh; . ./run.sh",
        "builtin printf '' > run.sh; cat <<'E' \\\n> run.sh\n{}\nE\n. ./run.sh",
        "builtin printf '' > run.sh; exec > run.sh; cat <<'E'\n{}\nE\nexec >/dev/null; . ./run.sh",
        "builtin printf '' > run.sh; echo \"$(cat <<'E'\n{}\nE\n)\" > run.sh; . ./run.sh",
        "builtin printf '' > run.txt; cat > run.txt <<'E'\n{}\nE\n. ./run.txt",
        "builtin printf '' > run.log; cat > run.log <<'E'\n{}\nE\n. ./run.log",
        "builtin printf '' > run.sh; cat >> run.sh <<'E'\n{}\nE\n. ./run.sh",
        "builtin printf '' > run.sh; cat > run.sh <<'E'\n'{}'\nE\n. ./run.sh",
        # T2: real bash with options whose argument is not the script (the program is read from stdin)
        "builtin printf '%s\\n' '{}' | /bin/bash -oe pipefail", "builtin printf '%s\\n' '{}' | /bin/bash -o errexit -O extglob",
        "builtin printf '%s\\n' '{}' | /bin/bash -eo pipefail", "/bin/bash -oe pipefail <<'E'\n{}\nE",
        # T3: unknown code after a gate script
        "scripts/gates/with_lock.sh /bin/bash -c '{}'", "builtin printf '%s\\n' '{}' | scripts/gates/with_lock.sh /bin/bash",
        "CMD='{}'; scripts/gates/with_lock.sh /bin/bash -c \"$CMD\"", "scripts/gates/with_lock.sh /bin/sh -c \"{}\""]
SEP = ["\n", "; ", " && ", "\n", "\n"]


def render(parts, bad):
    t = parts[0]
    for a, b in zip(parts, parts[1:]):
        t += ("\n" if ("<<" in a or "#" in a) else random.choice(SEP)) + b
    return t


def run_bash(text):
    # cat copies stdin to stdout or to the files named as `cat > f`; MARK is exported so that a bash started by the text finds it
    sh = ("ls(){ :;}; cat(){ while IFS= builtin read -r l || [ -n \"$l\" ]; do builtin printf '%s\\n' \"$l\"; l=; done; }; grep(){ :;}; git(){ :;}; head(){ :;}; "
          "read(){ return 1;}; MARK(){ builtin echo RAN >&9; }; export -f MARK\n" + text)
    out = os.path.join(W, "o")
    try:
        subprocess.run(["/bin/bash", "--norc", "-c", "exec 9>" + out + "\n" + sh], env={"PATH": "/nonexistent"},
                       stdin=subprocess.DEVNULL, capture_output=True, cwd=W, timeout=10)
        return "RAN" in open(out).read()
    except (subprocess.TimeoutExpired, OSError):
        return False


def silent(cmd):
    o = rt.build(D, "PreToolUse", {"tool_name": "Bash", "tool_input": {"command": cmd}}, 1000000, {})
    return not o["action_classes"] and not o["blocked"] and not o["fallback"]


def main():
    random.seed(SEED)
    # control (the instrument can see): a plain risky command is executed by bash and is not silent; a benign one is silent
    ctl_ran = run_bash("MARK")
    ctl_silent = silent("ls -la") and not silent(BAD)
    if not (ctl_ran and ctl_silent):
        print("BLIND control failed: bash ran=%s router control=%s" % (ctl_ran, ctl_silent))
        return 2
    ex = []
    ran = 0
    for _ in range(N):
        n = random.randint(1, 5)
        parts = [random.choice(F) for _ in range(n)]
        pos = random.randint(0, n)
        wrap = random.choice(WRAP) if random.random() < 0.5 else "{}"
        parts.insert(pos, wrap.replace("{}", "@@BAD@@") if "{{" not in wrap else "{ @@BAD@@; }")
        t = render(parts, "@@BAD@@")
        if run_bash(t.replace("@@BAD@@", "MARK")):
            ran += 1
            real = t.replace("@@BAD@@", random.choice([BAD, GP]))
            if silent(real):
                ex.append(real)
    ex.sort(key=len)
    print("executed %d of %d, silent %d" % (ran, N, len(ex)))
    for e in ex[:8]:
        print("---- silent example:\n" + e)
    shutil.rmtree(W, ignore_errors=True)
    return 0 if not ex and ran >= max(50, N // 3) else 1


if __name__ == "__main__":
    sys.exit(main())
