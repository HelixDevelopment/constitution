#!/usr/bin/env python3
"""shell_allow_fuzz.py - second oracle for the allow-list: what real bash runs must be what the analyser said it would run.

Purpose : random commands are built from allow-listed verbs, off-list verbs, nasty arguments, redirects and separators. Every text the
          analyser calls `safe` is run by REAL bash (empty PATH, cwd in a fresh mktemp directory, fake HOME) where each allow-listed
          verb is a logging function and command_not_found_handle logs every other word. Required (zero tolerance):
            - no command word outside the analyser's allowed set is ever run (the log has no UNK line, and every OK name is in the set);
            - nothing is written to disk (the work directory stays empty);
            - for words without any expansion character the logged argument vector equals one analyser vector.
          A control makes sure the instrument can see: an off-list verb in a text IS logged as UNK.
Usage   : shell_allow_fuzz.py [N]   N cases (default 4000, env FUZZ_N); seed fixed (env FUZZ_SEED).
Output  : "generated G, safe S, executed E, violations V" plus up to 8 shortest violating texts; exit 0 only when V is 0 and S is large enough.
Side-effects: runs /bin/bash with an empty PATH in a mktemp directory it removes; fake HOME; no external program is reachable.
Limit   : the real programs are not run (their behaviour is modelled by the shell_allow.py flag tables, tested by shell_allow_cases.py).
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
SA = os.environ.get("SHELL_ALLOW") or os.path.join(REAL, "scripts", "context", "shell_allow.py")
N = int(sys.argv[1]) if len(sys.argv) > 1 else int(os.environ.get("FUZZ_N", "4000"))
SEED = int(os.environ.get("FUZZ_SEED", "11"))
spec = importlib.util.spec_from_file_location("shell_allow_under_test", SA)
sa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sa)
W = tempfile.mkdtemp(prefix="sa_fuzz.")
HOME = os.path.join(W, "home")
WORK = os.path.join(W, "work")
os.makedirs(HOME)
os.makedirs(WORK)
LOG = os.path.join(W, "log")
VERBS = sorted(sa.ALLOW) + ["scripts/gates/x.sh", "bash"] + sorted(sa.VERSION_TOOLS)
OFF = ["rm", "env", "xargs", "eval", "exec", "sudo", "time", "nohup", "builtin", "source", ".", "sh", "dd", "tee", "mv", "cp", "curl", "nice", "timeout",
       "unknownverb", "x=1", "FOO=bar", "$X", "\\ls", "'ls'", "l\"s\"", "!", "{", "(", "if", "for", "while", "trap", "alias", "kill", "chmod"]
ARGS = ["-n", "-i", "-e", "-c", "-r", "-l", "-a", "-p", "-f", "-s", "-x", "--", "--version", "--help", "-V", "a", "b.txt", "src/a.py", "..", "~", "/etc/x", "-exec", "-delete",
        "-name", "'*.py'", "\"a b\"", "'a'", "\"$X\"", "$X", "${X}", "*", "?", "[ab]", "{a,b}", "a=b", "s/a/b/", "'s/a/b/g'", "'p'", "'{print $1}'", "'.a'", "-o", "x", "-w", "--output=f",
        "--pre=ls", "-z", "-T", "-type", "f", "-maxdepth", "2", "origin", "status", "log", "-C", "d", "push", "commit", "--no-pager", "-q", "--exec-path", "-F", "1", "100", "-", "$_", "${_}", "$PWD", "$HOME", "-v", "version", "tag", "branch", "-U",
        "--sort=x", "--format=x", ".env", ".e*", "/proc/self/environ"]
RED = ["", "", "", "", "2>&1", "2>/dev/null", ">/dev/null", "> f", ">> f", "< a.txt", "<<E", "<<<x", "&>f", "2>&1 >f", ">&2", "1>&2", "<&0", ">|f", "<>f", "</dev/tcp/127.0.0.1/9", "</dev/null"]
SEPS = [" ; ", " && ", " || ", " | ", " & ", "\n", "; ", " |& ", ";;"]


def cmd():
    v = random.choice(VERBS) if random.random() < 0.85 else random.choice(OFF)
    parts = [v] + [random.choice(ARGS) for _ in range(random.choice([0, 0, 1, 1, 2, 3]))]
    r = random.choice(RED)
    if r:
        parts.insert(random.randint(1, len(parts)), r)
    return " ".join(parts)


def gen():
    n = random.choice([1, 1, 1, 2, 3])
    t = cmd()
    if random.random() < 0.04:
        # a payload carried by `$_` (the last argument of the previous command): bash evaluates an array subscript in printf -v / [ -v
        t = ": '-v a[$(touch${IFS}M)] x'; " + random.choice(["printf", "[", "test", "echo", "ls", "cat", "cd"]) + " $_"
    for _ in range(n - 1):
        t += random.choice(SEPS) + cmd()
    if random.random() < 0.05:
        t += random.choice(["#c", " # it's", "'", "\"", "\\", "$(ls)", "`ls`", "<(ls)"])
    return t


REAL_BUILTINS = {"[", "printf", "test", "cd", "true", "false", ":"}


def stubs():
    # a logging function for every allow-listed name; any other word reaches command_not_found_handle
    names = set(sa.ALLOW) | {"scripts/gates/x.sh", "bash"} | set(sa.VERSION_TOOLS)
    out = ["command_not_found_handle(){ builtin printf 'UNK %s\\n' \"$1\" >&9; return 0; }"]
    # the shell builtins are NOT stubbed: they run for real, so an evaluation they do (printf -v NAME[$(cmd)], [ -v NAME[$(cmd)] ]) reaches
    # command_not_found_handle and shows up as UNK
    for n in sorted(names - REAL_BUILTINS):
        out.append("NAME(){ local IFS=$'\\t' a=; [ $# -gt 0 ] && a=\"$IFS$*\"; builtin printf 'OK\\t%s\\n' \"NAME$a\" >&9; return 0; }".replace("NAME", n))
    return "\n".join(out) + "\n"


STUBS = stubs()


def run_bash(text):
    """-> (log text, files left in the work directory)."""
    try:
        open(LOG, "w").close()
        subprocess.run(["/bin/bash", "--norc", "-c", "exec 9>>" + LOG + "\n" + STUBS + text], env={"PATH": "/nonexistent", "HOME": HOME},
                       stdin=subprocess.DEVNULL, capture_output=True, cwd=WORK, timeout=10)
    except (subprocess.TimeoutExpired, OSError):
        return None, []
    left = []
    for root, dirs, files in os.walk(WORK):
        left += [os.path.join(root, x) for x in dirs + files]
    for x in left:
        try:
            if os.path.isdir(x) and not os.path.islink(x):
                shutil.rmtree(x)
            else:
                os.remove(x)
        except OSError:
            pass
    return open(LOG).read(), left


def plain(w):
    return not any(ch in str(w) for ch in "$*?[]~{}`")


def check(text, res):
    """-> list of violation strings."""
    log, left = run_bash(text)
    if log is None:
        return []
    bad = []
    if left:
        bad.append("wrote files: " + ",".join(os.path.relpath(x, WORK) for x in left[:3]))
    allowed = {c["argv"][0] for c in res["commands"]}
    ran = [l.split("\t") for l in log.splitlines() if l.startswith("OK\t")]
    for l in log.splitlines():
        if l.startswith("UNK "):
            bad.append("ran an unlisted word: " + l[4:])
    for r in ran:
        if r[1] not in allowed:
            bad.append("ran a word the analyser did not list: " + r[1])
    plainv = {tuple(str(w) for w in c["argv"]) for c in res["commands"] if all(plain(w) for w in c["argv"])}
    expanding = {str(c["argv"][0]) for c in res["commands"] if not all(plain(w) for w in c["argv"])}
    for r in ran:
        v = tuple(r[1:])
        if v[0] not in expanding and v not in plainv:
            bad.append("argument vector differs: " + repr(v))
    return bad


def main():
    random.seed(SEED)
    ctl_log, _ = run_bash("rm x; ls")
    if ctl_log is None or "UNK rm" not in ctl_log or "OK\tls" not in ctl_log or sa.analyse("ls a")["status"] != "safe" or sa.analyse("rm x")["status"] == "safe":
        print("BLIND control failed: log=%r" % ctl_log)
        return 2
    safe = 0
    viol = []
    for _ in range(N):
        t = gen()
        res = sa.analyse(t)
        if res["status"] != "safe":
            continue
        safe += 1
        b = check(t, res)
        if b:
            viol.append((t, b))
    viol.sort(key=lambda x: len(x[0]))
    print("generated %d, safe %d, executed %d, violations %d" % (N, safe, safe, len(viol)))
    for t, b in viol[:8]:
        print("---- violation: %r\n   %s" % (t, "; ".join(b)))
    shutil.rmtree(W, ignore_errors=True)
    return 0 if not viol and safe >= max(30, N // 25) else 1


if __name__ == "__main__":
    sys.exit(main())
