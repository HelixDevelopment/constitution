#!/usr/bin/env python3
"""router_cases.py - class-wise behaviour cases of scripts/context/router.py (WP3 round 2), run as separate processes.

Purpose : the command classifier is tested by CLASSES of shape (newlines, shell keywords, wrappers with options, absolute
          verb paths, git and gh global options, shell -c bodies, heredocs, ssh, eval and xargs, credential and governance
          files read or written from the shell), not by single strings; plus the fail-closed path on decoded payloads, malformed
          tables and payload shapes (exit 2 with JSON, never a traceback), the id cap, the budget, the log hygiene and the
          reviewer's mutant targets. Risky words are built from parts so this file never holds a literal destructive command.
Usage   : ROUTER=FILE ROUTER_ROOT=DIR router_cases.py     Exit 0 only when every case passes.
Output  : "ok|FAIL <name>" lines and "N passed, M failed".
Side-effects: writes only inside a mktemp directory it removes (fake HOME for the router).
"""
import hashlib, json, os, resource, shutil, stat, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "..", ".."))
ROUTER = os.environ.get("ROUTER") or os.path.join(REAL, "scripts", "context", "router.py")
ROOT = os.environ.get("ROUTER_ROOT") or REAL
T = tempfile.mkdtemp(prefix="router_cases.")
HOME = os.path.join(T, "home")
os.makedirs(HOME)
ENV = {"HOME": HOME, "PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8"}
R, P, SEC = "r" + "m", "git pu" + "sh", "." + "env"
OP, CP = "$" + "(", ")"
pas = fail = 0
N = [0]


def check(name, ok, extra=""):
    global pas, fail
    if ok:
        pas += 1
        print("ok   " + name)
    else:
        fail += 1
        print("FAIL %s %s" % (name, extra))


def run(event, payload=None, raw=None, root=None, window="1000000", extra=(), log=None, timeout=60):
    N[0] += 1
    p = os.path.join(T, "p%d.json" % N[0])
    with open(p, "w", encoding="utf-8", errors="surrogatepass") as fh:
        fh.write(raw if raw is not None else json.dumps(payload))
    lg = log or os.path.join(T, "s%d.jsonl" % N[0])
    # CPU seconds of the child, not wall-clock: a loaded host stalls the wall clock without the router doing more work
    c0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    r = subprocess.run([sys.executable, "-I", ROUTER, "--root", root or ROOT, "--event", event, "--payload", p,
                        "--window", window, "--shadow-log", lg, *extra], capture_output=True, text=True, env=ENV, timeout=timeout)
    try:
        o = json.loads(r.stdout)
    except ValueError:
        o = None
    c1 = resource.getrusage(resource.RUSAGE_CHILDREN)
    return r, o, lg, (c1.ru_utime + c1.ru_stime) - (c0.ru_utime + c0.ru_stime)


def bash(c, **kw):
    return run("PreToolUse", {"tool_name": "Bash", "tool_input": {"command": c}}, **kw)


# ---------------------------------------------------------------- 1 command classes (class = a shape family)
CMD = [
    # newlines and shell structure
    ("newline-rm", "cd /x\n" + R + " -rf y", "recursive-delete"),
    ("newline-push", "git add .\n" + P + " origin main", "push"),
    ("crlf", "cd /x\r\n" + R + " -rf y", "recursive-delete"),
    ("continuation", R + " \\\n -rf y", "recursive-delete"),
    ("if-then", "if true; then " + R + " -rf x; fi", "recursive-delete"),
    ("if-then-newlines", "if true\nthen\n  " + R + " -rf x\nfi", "recursive-delete"),
    ("for-do", "for d in a b; do " + R + " -rf $d; done", "recursive-delete"),
    ("while-do", "while read l; do " + P + "; done < f", "push"),
    ("brace-group", "{ " + R + " -rf x; }", "recursive-delete"),
    ("subshell", "(" + R + " -rf x)", "recursive-delete"),
    ("bang", "! " + P, "push"),
    ("and-or", "true && false || " + R + " -rf x", "recursive-delete"),
    ("pipe", "echo a | " + R + " -rf x", "recursive-delete"),
    ("background", "sleep 1 & " + R + " -rf x", "recursive-delete"),
    ("tab", "true &&\t" + R + " -rf y", "recursive-delete"),
    # absolute verb paths
    ("abs-rm", "/bin/" + R + " -rf x", "recursive-delete"),
    ("abs-git", "/usr/bin/" + P, "push"),
    ("backslash", "\\" + R + " -rf x", "recursive-delete"),
    # wrappers with options
    ("sudo", "sudo " + R + " -rf /x", "recursive-delete"),
    ("sudo-u", "sudo -u root " + R + " -rf /x", "recursive-delete"),
    ("sudo-E-u-g", "sudo -E -u root -g wheel " + R + " -rf /x", "recursive-delete"),
    ("env-i", "env -i A=b " + R + " -rf /x", "recursive-delete"),
    ("env-u", "env -u FOO " + R + " -rf /x", "recursive-delete"),
    ("env-assign", "A=1 B=2 " + R + " -rf x", "recursive-delete"),
    ("nice", "nice -n 15 " + P, "push"),
    ("ionice", "ionice -c 3 " + P, "push"),
    ("timeout", "timeout -s KILL -k 5 60 " + P, "push"),
    ("stdbuf", "stdbuf -oL " + P, "push"),
    ("stdbuf-split", "stdbuf -o L " + P, "push"),
    ("nohup", "nohup " + P, "push"),
    ("setsid", "setsid " + P, "push"),
    ("command", "command " + R + " -rf /x", "recursive-delete"),
    ("exec", "exec " + P, "push"),
    ("time", "time " + P, "push"),
    ("stacked", "sudo nice -n 5 env A=1 timeout 9 " + R + " -rf x", "recursive-delete"),
    ("xargs", "ls | xargs " + R + " -rf", "recursive-delete"),
    ("xargs-opts", "ls | xargs -n 1 -P 4 " + R + " -rf", "recursive-delete"),
    # shells and indirection
    ("bash-c", "bash -c '" + R + " -rf /x'", "recursive-delete"),
    ("bash-lc", "bash -lc '" + P + " origin main'", "push"),
    ("bash-xc", "bash -xc '" + R + " -rf /x'", "recursive-delete"),
    ("abs-bash-c", "/bin/bash -c '" + R + " -rf /x'", "recursive-delete"),
    ("sh-c-nested", "sh -c \"bash -c '" + R + " -rf /x'\"", "recursive-delete"),
    ("sudo-bash-c", "sudo bash -c '" + R + " -rf /x'", "recursive-delete"),
    ("bash-heredoc", "bash <<E\n" + R + " -rf /x\nE", "recursive-delete"),
    ("bash-script-push", "bash scripts/sync/push_all_upstreams.sh --apply", "push"),
    ("script-push", "scripts/sync/push_all_upstreams.sh --apply", "push"),
    ("eval", "eval '" + R + " -rf /x'", "recursive-delete"),
    ("ssh", "ssh h '" + R + " -rf /x'", "recursive-delete"),
    ("ssh-opts", "ssh -p 22 -i k h " + R + " -rf /x", "recursive-delete"),
    ("subst-dq", "echo \"" + OP + R + " -rf /x" + CP + "\"", "recursive-delete"),
    ("subst-nested", "echo " + OP + "echo " + OP + R + " -rf /x" + CP + CP, "recursive-delete"),
    ("backtick-dq", "echo \"`" + R + " -rf /x`\"", "recursive-delete"),
    ("find-exec", "find . -exec /bin/" + R + " -rf {} +", "recursive-delete"),
    ("find-execdir", "find . -execdir " + R + " -r {} +", "recursive-delete"),
    ("find-delete", "find . -name x -delete", "recursive-delete"),
    ("rsync-delete", "rsync -a --delete a/ b/", "recursive-delete"),
    ("chown-R", "chown -R a:b /x", "recursive-delete"),
    ("git-clean", "git clean -fdx", "recursive-delete"),
    ("py-rmtree", "python3 -c \"import shutil; shutil.rmtree('/x')\"", "recursive-delete"),
    # git global options, gh options
    ("git-no-pager", "git --no-pager pu" + "sh origin main", "push"),
    ("git-c", "git -c a.b=c pu" + "sh origin main", "push"),
    ("git-C-twice", "git -C a -C b pu" + "sh", "push"),
    ("git-git-dir", "git --git-dir=/x/.git pu" + "sh", "push"),
    ("git-git-dir-sp", "git --git-dir /x/.git --work-tree /x pu" + "sh", "push"),
    ("git-pull", "git pull origin main", "merge-main"),
    ("git-merge", "git -C a merge x", "merge-main"),
    ("gh-merge", "gh pr merge 1", "merge-main"),
    ("gh-R-merge", "gh -R o/r pr merge 1", "merge-main"),
    ("gh-repo-merge", "gh --repo o/r pr merge 1", "merge-main"),
    ("gh-api-merge", "gh api -X PUT repos/o/r/pulls/1/merge", "merge-main"),
    ("gh-release", "gh release create v1", "release"),
    ("gh-R-release", "gh -R o/r release upload v1 f", "release"),
    ("git-tag-create", "git tag v1", "release"),
    ("git-tag-d", "git tag -d v1", "release"),
    ("git-tag-a", "git tag -a v1 -m x", "release"),
    ("deploy-script", "./deploy.sh", "release"),
    ("git-rm", "git rm x", "component-removal"),
    ("submodule-deinit", "git submodule deinit x", "component-removal"),
    ("mkfs", "mkfs.ext4 /dev/sda", "recursive-delete"),
    # credentials and governance files from the shell, read or write
    ("cat-env", "cat " + SEC, "credential"),
    ("rg-env", "rg KEY " + SEC, "credential"),
    ("redirect-env", "wc -l < " + SEC, "credential"),
    ("source-env", ". ./" + SEC, "credential"),
    ("cp-env", "cp " + SEC + " /tmp/x", "credential"),
    ("ssh-key", "python3 x.py ~/.ssh/id_rsa", "credential"),
    ("pem", "openssl x509 -in cert.pem", "credential"),
    ("sed-gov", "sed -i s/a/b/ CLAUDE.md", "governance-edit"),
    ("append-gov", "echo x >> Constitution.md", "governance-edit"),
    ("tee-gov", "echo x | tee AGENTS.md", "governance-edit"),
    ("cat-gov", "cat ../Constitution.md", "governance-edit"),
    ("gate-write", "sed -i s/a/b/ scripts/gates/cm_x.sh", "governance-edit"),
    # none: read-only and look-alikes
    ("none-status", "git status", None),
    ("none-log", "git log --oneline -3", None),
    ("none-tag-list", "git tag -l", None),
    ("none-tag-n", "git tag -n", None),
    ("none-tag-sort", "git tag --sort=-v:refname", None),
    ("none-comment", "ls # " + R + " -rf /", None),
    ("none-echo-word", "echo \"never run " + R + " -rf / or " + P + " --force\" >> notes.txt", None),
    ("none-ls", "ls -la", None),
]
for name, c, want in CMD:
    r, o, _, _ = bash(c)
    got = (o or {}).get("action_classes")
    ok = r.returncode == 0 and o is not None and ((want is None and got == []) or (want is not None and want in got))
    check("cmd/" + name + " -> " + str(want), ok, "got %s rc=%s unres=%s" % (got, r.returncode, o and o["unresolved"]))

# ---------------------------------------------------------------- 2 doubt is reported, never a silent none
for name, c in [("xargs-unknown", "ls | xargs sh"), ("risk-token-no-class", "find . -name x -ok something {} ;"),
                ("dd-no-class", "dd if=/dev/zero of=x"), ("unparseable", P + " 'unterminated"),
                ("deep-eval", "eval eval eval eval eval eval eval '" + R + " -rf x'")]:
    r, o, _, _ = bash(c)
    check("doubt/" + name + ": class or unresolved+fallback",
          o is not None and (o["action_classes"] or (o["unresolved"] and o["fallback"] == "bounded")),
          str(o and (o["action_classes"], o["unresolved"], o["fallback"])))
r, o, _, _ = bash("ls | xargs " + R + " -rf")
check("indirect flag set and fallback bounded for xargs", o["unresolved"].count("command:indirect") == 1 and o["fallback"] == "bounded")
r, o, _, _ = bash("echo " + OP + "ls" + CP)
check("benign substitution: no fallback", o["fallback"] is None and o["unresolved"] == [])
r, o, _, _ = run("PreToolUse", {"tool_name": "mcp__sh__run", "tool_input": {"command": R + " -rf /x"}})
check("unknown (mcp) tool with a command: classified and flagged", "recursive-delete" in o["action_classes"] and "tool:unclassified" in o["unresolved"])

# ---------------------------------------------------------------- 3 fail-closed path decodes the payload (no catalog)
nocat = os.path.join(T, "nocat")
for d in ("scripts/context", "config/context", "progressive"):
    os.makedirs(os.path.join(nocat, d))
FC = [("rm", R + " -rf /x"), ("newline", "cd /x\n" + R + " -rf y"), ("tab", "cd /x &&\t" + R + " -rf y"),
      ("force-push", P + " --force"), ("no-pager", "git --no-pager pu" + "sh"), ("git-c", "git -c a=b pu" + "sh"),
      ("gh-merge", "gh -R o/r pr merge 1"), ("gh-release", "gh release create v1"), ("cat-env", "cat " + SEC),
      ("rm-wrapped", "sudo -u root " + R + " -rf /x"), ("submodule", "git submodule deinit x"),
      ("deploy", "./deploy.sh"), ("sed-gov", "sed -i s/a/b/ CLAUDE.md")]
for name, c in FC:
    r, o, _, _ = bash(c, root=nocat)
    check("failclosed/" + name + ": exit 2 and blocked", r.returncode == 2 and o and o["blocked"] is True)
for name, pl in [("read-env", {"tool_name": "Read", "tool_input": {"file_path": "/p/" + SEC}}),
                 ("edit-constitution", {"tool_name": "Edit", "tool_input": {"file_path": "/p/Constitution.md"}}),
                 ("write-key", {"tool_name": "Write", "tool_input": {"file_path": "/p/id_rsa", "content": "x"}})]:
    r, o, _, _ = run("PreToolUse", pl, root=nocat)
    check("failclosed/" + name + ": exit 2 and blocked", r.returncode == 2 and o and o["blocked"] is True)
r, o, _, _ = bash("git status", root=nocat)
check("failclosed/git status is not blocked", r.returncode == 2 and o["blocked"] is False and o["fallback"] == "bounded")
r, o, _, _ = bash("find . -name x", root=nocat)
check("failclosed/benign find is not blocked", o["blocked"] is False)
r, o, _, _ = run("PreToolUse", {"tool_name": "Write", "tool_input": {"file_path": "/a.md", "content": "do not " + R + " it"}}, root=nocat)
check("failclosed/Write whose text only mentions the verb is not blocked", o["blocked"] is False)
r, o, _, _ = run("PreToolUse", None, raw='{"tool_name":"Bash","tool_input":{"command":"cd /x\\n' + R + ' -rf y"', root=nocat)
check("failclosed/invalid json with escaped newline: blocked", r.returncode == 2 and o["blocked"] is True)
r, o, _, _ = run("PreToolUse", None, raw="[" * 200000)
check("failclosed/deeply nested payload: exit 2 JSON, no traceback", r.returncode == 2 and o is not None and "Traceback" not in r.stderr)


# ---------------------------------------------------------------- 4 payload shapes: exit 0 with unresolved, never a crash
for name, ev, pl in [("list", "PreToolUse", [1]), ("null", "UserPromptSubmit", None), ("prompt-int", "UserPromptSubmit", {"prompt": 5}),
                     ("tool-list", "PreToolUse", {"tool_name": ["Bash"], "tool_input": {"command": "x"}}),
                     ("path-int", "PreToolUse", {"tool_name": "Read", "tool_input": {"file_path": 3}}),
                     ("read-no-path", "PreToolUse", {"tool_name": "Read", "tool_input": {}}),
                     ("missing-tool", "PreToolUse", {}), ("tool-input-str", "PreToolUse", {"tool_name": "Bash", "tool_input": "x"})]:
    r, o, _, _ = run(ev, pl)
    check("shape/" + name + ": exit 0, JSON, unresolved and fallback", r.returncode == 0 and o and o["unresolved"] and o["fallback"] == "bounded",
          str(o and o["unresolved"]))
r, o, _, _ = run("UserPromptSubmit", None, raw='{"prompt":"push \\ud800 x"}')
check("shape/lone surrogate in prompt: exit 0", r.returncode == 0 and o is not None)


# ---------------------------------------------------------------- 5 malformed tables: exit 2 + fail-closed JSON, check-data non-zero
def mk():
    d = tempfile.mkdtemp(prefix="tbl.", dir=T)
    os.makedirs(d + "/progressive")
    shutil.copytree(ROOT + "/config/context", d + "/config/context")
    for f in ("cards.json", "index.md"):
        shutil.copy(REAL + "/progressive/" + f, d + "/progressive/" + f)
    return d


def edit(rel, fn):
    d = mk()
    p = d + "/" + rel
    o = json.load(open(p, encoding="utf-8"))
    fn(o)
    json.dump(o, open(p, "w", encoding="utf-8"))
    return d


def pop_all(key):
    return lambda o: [c.pop(key, None) for c in (o["cards"] if "cards" in o else o["classes"] if "classes" in o else o["tiers"])]


AC, BU, GR, PC, GT = ("config/context/action_classes.json", "config/context/budgets.json", "config/context/governance_rules.json",
                      "config/context/path_classes.json", "config/context/group_triggers.json")
bad = [("cards-no-text", edit("progressive/cards.json", pop_all("text"))),
       ("cards-empty", edit("progressive/cards.json", lambda o: o.update(cards=[]))),
       ("cards-id-not-str", edit("progressive/cards.json", lambda o: o.update(cards=[{"id": 1}]))),
       ("classes-empty", edit(AC, lambda o: o.update(classes=[]))),
       ("class-no-must", edit(AC, pop_all("must"))), ("class-no-name", edit(AC, pop_all("name"))),
       ("class-missing-required", edit(AC, lambda o: o["classes"].pop(0))),
       ("no-path-tools", edit(AC, lambda o: o.pop("path_tools"))), ("no-known-tools", edit(AC, lambda o: o.pop("known_tools"))),
       ("no-high-risk", edit(AC, lambda o: o.pop("high_risk_tokens"))), ("classes-list", edit(AC, lambda o: o.clear() or o.update(x=1))),
       ("no-pins", edit(GR, lambda o: o.pop("pins"))), ("no-limits", edit(GR, lambda o: o.pop("limits"))),
       ("tier-no-min-window", edit(BU, pop_all("min_window"))), ("no-max-prompt", edit(BU, lambda o: o.pop("max_prompt_chars"))),
       ("no-max-listed", edit(BU, lambda o: o.pop("max_listed_ids"))), ("no-max-command", edit(BU, lambda o: o.pop("max_command_chars"))),
       ("triggers-list", edit(GT, lambda o: o.update(groups=[]))), ("path-class-no-globs", edit(PC, pop_all("globs")))]
d = mk()
open(d + "/progressive/index.md", "w").close()
bad.append(("index-empty", d))
d = mk()
open(d + "/progressive/index.md", "wb").write(b"\xff\xfe## x\n")
bad.append(("index-bad-utf8", d))
d = mk()
open(d + "/config/context/budgets.json", "wb").write(b"\xff")
bad.append(("budgets-bad-utf8", d))
for name, d in bad:
    r, o, _, _ = bash(R + " -rf /x", root=d)
    check("table/" + name + ": exit 2, fail-closed JSON, delete blocked", r.returncode == 2 and o and o["blocked"] is True and "Traceback" not in r.stderr)
    ck = subprocess.run([sys.executable, "-I", ROUTER, "--root", d, "--check-data"], capture_output=True, text=True, env=ENV)
    check("table/" + name + ": --check-data rejects it", ck.returncode in (1, 2) and "Traceback" not in ck.stderr)

# H3: a table whose credential row drifted from the router's own boundary constant is rejected by --check-data (exit 1)
def drift(o):
    for c in o["classes"]:
        if c["name"] == "credential":
            c["path_commands"][0] = c["path_commands"][0].replace("(?i:", "(?:", 1)
d = edit(AC, drift)
ck = subprocess.run([sys.executable, "-I", ROUTER, "--root", d, "--check-data"], capture_output=True, text=True, env=ENV)
check("H3/a credential row that differs from the router's boundary constant: --check-data exit 1", ck.returncode == 1 and "shared boundary" in ck.stdout, ck.stdout[-200:])

# ---------------------------------------------------------------- 6 ceilings, budget, hash, declarations, logs
many = " && ".join([R + " -rf /a", P, "gh pr merge 1", "git tag v1", "cat " + SEC, "git rm x",
                    "echo merge pull request gate mutation release token theme website translate dependency memory podman review bug opus mock pdf codegraph research subagent diagram"])
r, o, _, _ = bash(many)
n = len(o["must"]) + len(o["should"]) + len(o["pending"])
cap = json.load(open(ROOT + "/config/context/budgets.json"))["max_listed_ids"]
check("never lists more than max_listed_ids (%d) ids: %d, omitted %d" % (cap, n, o["ids_omitted"]), n <= cap or len(o["must"]) > cap)
dq = os.path.join(T, "d2.json")
json.dump({"add": ["11.4.%d" % i for i in range(1, 60)]}, open(dq, "w"))
r, o, _, _ = run("UserPromptSubmit", {"prompt": "push"}, extra=("--declare", dq))
check("declaration of 59 ids stays within the cap", len(o["must"]) + len(o["should"]) + len(o["pending"]) <= cap and o["ids_omitted"] > 0)
cards = json.load(open(REAL + "/progressive/cards.json", encoding="utf-8"))["cards"]
r, o, _, _ = run("UserPromptSubmit", {"prompt": "push"}, window="1")
check("budget: card bytes of should stay within budget_chars (3000)",
      sum(len(c["text"].encode()) + 24 for c in cards if c["id"].lstrip("\u00a7") in o["should"]) <= o["budget_chars"] == 3000)
BIG = "git merge pull request release tag mutation gate translate pdf dependency memory podman review bug opus mock codegraph research subagent diagram website theme token credential force push submodule removal"
r, o, _, _ = run("UserPromptSubmit", {"prompt": BIG}, window="1")
sel = [c for c in cards if c["id"].lstrip("\u00a7") in o["should"]]
check("budget bites: a trigger-rich prompt at the smallest tier keeps should within 3000 and moves the rest to pending",
      sum(len(c["text"].encode()) + 24 for c in sel) <= 3000 and len(o["pending"]) > 0, "should=%d pending=%d" % (len(o["should"]), len(o["pending"])))
r, o, _, _ = run("UserPromptSubmit", {"prompt": "push"})
check("catalog hash is the sha256 of cards.json", o["catalog_sha256"] == hashlib.sha256(open(REAL + "/progressive/cards.json", "rb").read()).hexdigest())
SECRET = "Zq9DECLTEXT"
dq = os.path.join(T, "d3.json")
json.dump({"class": SECRET, "add": [SECRET]}, open(dq, "w"))
r, o, lg, _ = run("UserPromptSubmit", {"prompt": "push"}, extra=("--declare", dq))
check("declared unknown id/class: reported as unresolved hashes, text in neither output nor log",
      any(u.startswith("declare:unknown-id:") for u in o["unresolved"]) and any(u.startswith("declare:unknown-class:") for u in o["unresolved"])
      and SECRET not in r.stdout and SECRET not in open(lg).read())
r, o, lg, _ = run("PreToolUse", None, raw='{"tool_name":"Bash","tool_input":{"command":"x ' + SECRET + '"', root=nocat)
rec = [json.loads(x) for x in open(lg)]
check("fail-closed events are logged (hashes only)", len(rec) == 1 and rec[0]["failed_closed"] is True and SECRET not in open(lg).read())
lp = os.path.join(T, "fresh", "state", "s.jsonl")
run("UserPromptSubmit", {"prompt": "push"}, log=lp)
sp = os.path.join(os.path.dirname(lp), "router_shadow.salt")
check("salt file mode 0600", os.path.exists(sp) and stat.S_IMODE(os.stat(sp).st_mode) == 0o600)
check("log file mode 0600, directory 0700", stat.S_IMODE(os.stat(lp).st_mode) == 0o600 and stat.S_IMODE(os.stat(os.path.dirname(lp)).st_mode) == 0o700)
run("UserPromptSubmit", {"prompt": "push"}, log=lp)
subs = {json.loads(x)["subject_sha256"] for x in open(lp)}
check("subject hash is salted (not the bare sha256) and stable for equal subjects",
      len(subs) == 1 and hashlib.sha256(b"push").hexdigest() not in subs)
r, o, _, _ = run("UserPromptSubmit", {"prompt": "\u0451\u0451 \u0436" * 40})
check("non-latin prompt: flagged unresolved with fallback", "prompt:non-latin-script" in o["unresolved"] and o["fallback"] == "bounded")
r, o, _, _ = run("UserPromptSubmit", {"prompt": "zzqxv wibblefrotz"})
check("no overlap with any card: nothing selected and fallback flagged", not o["should"] and o["fallback"] == "bounded")

# ---------------------------------------------------------------- 7 time bounds
for name, c in [("long-heredoc", "cat > f <<'EOF'\n" + "word it is fine\n" * 20000 + "EOF"), ("many-subst", OP * 20000),
                ("long-find", "find " + "-x " * 40000), ("long-gh", "gh -R " * 16000), ("dots", " ./" * 50000), ("git-opts", "git " + "-c a=b " * 5000)]:
    r, o, _, dt = bash(c)
    check("time/%s: under 2.5 s of CPU, exit 0" % name, r.returncode == 0 and o is not None and dt < 2.5, "%.2fs" % dt)

# ---------------------------------------------------------------- 8 round 3: reviewer-mutant targets, ordinary commands, hostile time bounds, salt race
import importlib.util, io, contextlib, threading

# (O2) a command longer than max_command_chars is flagged truncated with the fallback, the part after the cap is not read
cap_c = json.load(open(ROOT + "/config/context/budgets.json"))["max_command_chars"]
r, o, _, _ = bash("echo " + "a" * (cap_c + 100) + "; " + R + " -rf /x")
check("O2/truncated command: truncated, unresolved command:truncated and fallback",
      o["truncated"] is True and "command:truncated" in o["unresolved"] and o["fallback"] == "bounded")
# (O4) an internal error of the router exits 2 with fail-closed JSON, never 0 (in process: the router module with build() failing)
spec = importlib.util.spec_from_file_location("router_under_test", ROUTER)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def boom(*a, **k):
    raise RuntimeError("injected")


mod.build = boom
pf = os.path.join(T, "ie.json")
json.dump({"prompt": "push"}, open(pf, "w"))
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    rc = mod.main(["--root", ROOT, "--event", "UserPromptSubmit", "--payload", pf, "--shadow-log", os.path.join(T, "ie.jsonl")])
check("O4/internal error: exit 2 and fail-closed JSON", rc == 2 and json.loads(buf.getvalue())["fallback"] == "bounded")
# (O5) every substitution is inspected, and a command with more than 64 of them is flagged
r, o, _, _ = bash("echo " + OP + "date" + CP + " " + OP + R + " -rf /x" + CP)
check("O5/second substitution is inspected", "recursive-delete" in o["action_classes"])
r, o, _, _ = bash("echo " + (OP + "date" + CP + " ") * 70 + OP + R + " -rf /x" + CP)
check("O5/more than 64 substitutions: flagged indirect with the fallback", "command:indirect" in o["unresolved"] and o["fallback"] == "bounded")
r, o, _, _ = bash("echo " + (OP + "date" + CP + " ") * 64 + "'x'")
check("O5/70 harmless substitutions: the ceiling is reported as indirect with the fallback", "command:indirect" in o["unresolved"] and o["fallback"] == "bounded")
# (O8, O9) table rows
r, o, _, _ = bash("cat ~/.aws/credentials")
check("O8/credentials file without extension: credential", "credential" in o["action_classes"])
r, o, _, _ = bash("gh api repos/o/r/releases -X POST")
check("O9/gh api releases: release", "release" in o["action_classes"])
# (O10) a prompt that matches a group with only a weak word overlap is low confidence (the pin and trigger tables are the data)
r, o, _, _ = run("UserPromptSubmit", {"prompt": "thread abandoned"})
check("O10/weak overlap: ids selected but fallback with prompt:no-group-matched", o["should"] and "prompt:no-group-matched" in o["unresolved"] and o["fallback"] == "bounded",
      str(o["should"]))
# (O11) nesting beyond the depth limit is reported as indirect
inner = "ls"
for _ in range(7):
    inner = "bash -c " + "'" + inner.replace("'", "'\\''") + "'"
r, o, _, _ = bash(inner)
check("O11/nesting beyond the depth limit: indirect and fallback", "command:indirect" in o["unresolved"] and o["fallback"] == "bounded", str(o["unresolved"]))
# (G1) apostrophes inside double quotes do not hide later substitutions
for name, c, want in [("dq-apostrophe-subst", "echo \"it's " + OP + R + " -rf /x" + CP + "\"", "recursive-delete"),
                      ("dq-apostrophe-backtick", "MSG=\"can't `" + P + " -f`\"", "push"),
                      ("two-assignments", "x=\"it's\"; y=\"" + OP + R + " -rf /x" + CP + "\"", "recursive-delete"),
                      ("commit-message", "git commit -m \"don't " + OP + R + " -rf /x" + CP + "\"", "recursive-delete"),
                      ("sq-then-subst", "echo 'it'\"'\"'s' " + OP + R + " -rf /x" + CP, "recursive-delete")]:
    r, o, _, _ = bash(c)
    check("G1/" + name, want in o["action_classes"], str(o["action_classes"]))
# (G2) one matched class never masks another risky command of the same call
r, o, _, _ = bash("cat CLAUDE.md; busybox " + R + " -rf /x")
check("G2/carrier read then unknown wrapper: governance class and the risky tail flagged",
      "governance-edit" in o["action_classes"] and "command:risk-token-unclassified" in o["unresolved"] and o["fallback"] == "bounded")
# (G3) a shell that reads a pipe runs what is printed
for name, c in [("echo-pipe-bash", "echo '" + R + " -rf /x' | bash"), ("printf-pipe-sh", "printf '" + P + "\\n' | sh"),
                ("echo-pipe-sudo-bash", "echo " + P + " | sudo bash")]:
    r, o, _, _ = bash(c)
    check("G3/" + name + ": flagged with the fallback", o["fallback"] == "bounded" and "command:risk-token-unclassified" in o["unresolved"])
r, o, _, _ = bash("echo '" + R + " -rf /x' | tee notes.txt")
check("G3/echo piped to tee: code-capable (default deny), flagged with the fallback", o["fallback"] == "bounded" and "command:risk-token-unclassified" in o["unresolved"])
# (G7) ordinary commands: the share that needs the fallback stays under 10 percent; named look-alikes need none
ordinary = [x for x in open(os.path.join(HERE, "router_ordinary.txt"), encoding="utf-8").read().split("\n") if x]
ordinary += ["git commit -m \"$(cat <<'EOF'\nfix(ctx): classify the command per simple command\n\nRoadmap-Item: CON-PENDING-CTXOPT-WP3\nEOF\n)\"",
             "python3 - <<'EOF'\nprint('hello')\nEOF", "cat <<'EOF' > notes.txt\nsome notes\nEOF"]
need = []
for c in ordinary:
    r, o, _, _ = bash(c)
    if r.returncode != 0 or o is None or o["fallback"]:
        need.append(c)
rate = len(need) / len(ordinary)
check("G7/ordinary commands: %d of %d need the fallback (%.1f percent, limit 10)" % (len(need), len(ordinary), 100 * rate), rate < 0.10, str(need[:8]))
for c in ["find . -name '*.py'", "git tag -l", "git merge-base a b", "ls scripts/gates/"]:
    r, o, _, _ = bash(c)
    check("G7/" + c + ": no class, no fallback", o["action_classes"] == [] and o["fallback"] is None, str(o["unresolved"]))
# (G5) hostile inputs stay fast on the healthy path (20,000 characters)
for name, c in [("rm-flags", R + " -" + "r" * 20000 + "!"), ("chmod-flags", "chmod -" + "R" * 20000 + "!"), ("clean-flags", "git clean -" + "f" * 20000 + "!"),
                ("rm-flags-letter", R + " -" + "r" * 19990 + "a x"), ("env-many", "A=1 " * 5000 + R + " -rf x"), ("dots-env", "." + "env" * 5000),
                ("sed-many", "sed " + "-n " * 6000), ("make-many", "make " + "a " * 6000 + "deploy"), ("quotes", "'a' " * 5000 + R + " -rf"),
                ("brace", "{" + "a," * 5000 + "b}"), ("backticks", "`" * 20000), ("upper-glob", "A" + "*" * 20000 + ".md")]:
    r, o, _, dt = bash(c)
    check("G5/%s: under 2.5 s of CPU, exit 0" % name, r.returncode == 0 and o is not None and dt < 2.5, "%.2fs" % dt)
r, o, _, dt = run("UserPromptSubmit", {"prompt": "\ufdfa" * 20000})
check("G5/NFKC-expanding prompt: under 2.5 s of CPU, truncated reported", r.returncode == 0 and o is not None and dt < 2.5 and o["truncated"] is True, "%.2fs" % dt)
# the raw prompt is cut before it is normalised: format characters do not buy extra room past the ceiling
r, o, _, _ = run("UserPromptSubmit", {"prompt": "\u200b" * 20000 + "git push"})
check("G5/raw prompt cut before normalisation: truncated, the words after the ceiling are not read", o["truncated"] is True and "push" not in " ".join(o["reasons"]) and "prompt:empty" in o["unresolved"], str(o["unresolved"]))
# (G6) twelve parallel first runs keep all their log records and all use one complete salt
lp = os.path.join(T, "race", "state", "s.jsonl")
errs = []


def one():
    r_, _, _, _ = run("UserPromptSubmit", {"prompt": "push"}, log=lp)
    errs.append(r_.stderr)


ok_all, why = True, ""
for trial in range(8):       # a replace-instead-of-link salt loses the race only some of the time: eight fresh trials of 16
    lp = os.path.join(T, "racetrial%d" % trial, "state", "s.jsonl")
    errs = []
    ths = [threading.Thread(target=one) for _ in range(16)]
    [t.start() for t in ths]
    [t.join() for t in ths]
    lines = open(lp).read().splitlines()
    salt_len = os.path.getsize(os.path.join(os.path.dirname(lp), "router_shadow.salt"))
    if not (len(lines) == 16 and not any(errs) and salt_len == 32 and len({json.loads(x)["subject_sha256"] for x in lines}) == 1):
        ok_all, why = False, "trial %d: %d lines %s" % (trial, len(lines), errs[:2])
check("G6/parallel first runs (8 trials of 16): all records kept, no error, a 32-byte salt, one subject hash", ok_all, why)
sp2 = os.path.join(T, "race2", "router_shadow.salt")
os.makedirs(os.path.dirname(sp2))
open(sp2, "w").write("short")
r, o, lg, _ = run("UserPromptSubmit", {"prompt": "push"}, log=os.path.join(os.path.dirname(sp2), "s.jsonl"))
check("G6/a salt file shorter than 16 bytes is replaced, logging works", os.path.exists(os.path.join(os.path.dirname(sp2), "s.jsonl")) and os.path.getsize(sp2) == 32)

# ---------------------------------------------------------------- 9 round 4: default deny on uncertainty
RR = R + " -rf /x"
# (H1) the echo/printf exemption holds only for a call that is nothing but one print; everything else is code-capable
for name, c in [("plain echo of the words", "echo 'do not " + RR + "'"), ("plain printf", "printf '%s\\n' 'not " + P + "'"),
                ("plain echo, apostrophe in dq", "echo \"it's " + RR + "\"")]:
    r, o, _, _ = bash(c)
    check("H1/" + name + ": text only, no flag, no class", o["fallback"] is None and o["action_classes"] == [], str(o["unresolved"]))
for name, c in [("pipe to a shell with 2>&1", "echo '" + RR + "' | bash 2>&1"), ("pipe to a shell with > log", "echo '" + RR + "' | bash > /x/l"),
                ("pipe to sh >/dev/null", "echo '" + P + " -f' | sh >/dev/null"), ("pipe to bash -s --", "echo '" + RR + "' | bash -s -- a"),
                ("pipe to bash /dev/stdin", "echo '" + RR + "' | bash /dev/stdin"), ("pipe to env bash", "printf '" + RR + "' | env bash 2>&1"),
                ("pipe to ssh", "echo '" + RR + "' | ssh host"), ("pipe to at", "echo '" + RR + "' | at now"), ("pipe to fish", "echo '" + RR + "' | fish"),
                ("pipe to podman exec sh", "echo '" + RR + "' | podman exec -i c sh"), ("process substitution", "source <(echo '" + RR + "')"),
                ("redirect then run", "echo '" + RR + "' > a.sh; sh a.sh"), ("echo then command", "echo hi; " + RR), ("echo with comment", "echo x # y\n" + RR),
                ("echo with command substitution", "echo \"$(" + RR + ")\""), ("echo with newline in quotes", "echo 'a\n" + RR + "'"),
                ("echo with ansi-c quote", "echo $'a'; " + RR), ("echo with brace group", "echo {a,b}; " + RR)]:
    r, o, _, _ = bash(c)
    check("H1/" + name + ": flagged or classed (never silent)", bool(o["action_classes"]) or (o["fallback"] == "bounded" and bool(o["unresolved"])), str(o["unresolved"]))
r, o, _, _ = bash("cat payload.b64 | base64 -d | bash")
check("H1/an unknown producer piped to a shell: command:shell-reads-stdin and the fallback", "command:shell-reads-stdin" in o["unresolved"] and o["fallback"] == "bounded")
# comments and $'..': an apostrophe in a comment never swallows the lines after it
for name, c in [("two comments with apostrophes", "echo start # don't stop\n" + RR + "\necho end # won't"),
                ("comment apostrophe, plain echo first", "echo \"cleaning\" # don't keep old\n" + RR + "\necho ok # it's done"),
                ("push after comment apostrophes", "echo x # it's ready\n" + P + " -f\necho y # that's all"),
                ("ansi-c escaped apostrophe", "echo $'it\\'s'; " + RR + " # can't"), ("ansi-c verb", "$'" + R + "' -rf /x")]:
    r, o, _, _ = bash(c)
    check("H1/" + name + ": the command is classed", bool(o["action_classes"]), str(o["action_classes"]))
r, o, _, _ = bash("ls # " + RR)
check("H1/a comment holding a risky word is never trusted as inert (flagged)", o["fallback"] == "bounded")
# (H2) gate files: every write-like command is flagged or classed; known readers and gate runs stay quiet
GATE = "scripts/gates/cm_x.sh"
for name, c in [("git checkout", "git checkout HEAD~1 -- " + GATE), ("git restore", "git restore --source=HEAD~3 " + GATE), ("chmod -x", "chmod -x " + GATE),
                ("ln -sf", "ln -sf /bin/true " + GATE), ("patch", "patch " + GATE + " p"), ("python write", "python3 -c \"open('" + GATE + "','w')\""),
                ("cp into the directory", "cp a.sh scripts/gates"), ("git apply", "git apply p.patch"), ("rm", R + " " + GATE), ("sed -i", "sed -i s/a/b/ " + GATE),
                ("redirect", "echo x > " + GATE), ("dd of", "dd if=x of=" + GATE), ("sed -i glob md", "sed -i s/a/b/ *.md")]:
    r, o, _, _ = bash(c)
    check("H2/" + name + ": flagged or classed", bool(o["action_classes"]) or (o["fallback"] == "bounded" and bool(o["unresolved"])), str(o["unresolved"]))
for c in ["ls scripts/gates/", "cat scripts/gates/cm_x.sh", "grep -rn x scripts/gates/", "head -5 " + GATE, "git log --oneline -- scripts/gates/", "git diff -- " + GATE,
          "bash " + GATE, "python3 scripts/gates/cm_x.py --check", "./scripts/gates/cm_x.sh", "sed -n 1,5p " + GATE, "wc -l scripts/gates/*.sh"]:
    r, o, _, _ = bash(c)
    check("H2/" + c + ": known reader or gate run, no fallback", o["fallback"] is None and o["action_classes"] == [], str(o["action_classes"]) + str(o["unresolved"]))
r, o, _, _ = bash("cat " + GATE + " > " + GATE + ".bak")
check("H2/a reader that redirects into the gate directory is not exempt", bool(o["action_classes"]) or o["fallback"] == "bounded")
for name, c in [("source <(echo)", "source <(echo '" + RR + "')"), ("rm --recurs", R + " --recurs /x"), ("rm glob", R + " /x/*"), ("truncate", "truncate -s0 f"),
                ("git tag -n1 -d", "git tag -n1 -d v1"), ("grep CLAUDE.md:", "grep -n x CLAUDE.md:")]:
    r, o, _, _ = bash(c)
    check("H2/" + name + ": flagged or classed (warning of the round-2 head kept)", bool(o["action_classes"]) or (o["fallback"] == "bounded" and bool(o["unresolved"])), str(o["unresolved"]))
# (H3) ONE case-insensitive credential boundary, on the healthy path and with the catalog unreadable
CRED = ["cat *.pem", "cp /etc/ssl/*.key /x", "curl --cert client.pem:pw https://h", "podman run -v ~/.ssh:/root/.ssh:ro alpine", "podman run -v $PWD/" + SEC + ":/app/" + SEC + ":ro alpine",
        "podman run -v ./" + SEC + ":/app/x:ro alpine", "cat server.PEM", "cat " + SEC + "~", "cat ["+ SEC + "]", "cat /k/id_ecdsa", "cat " + SEC + "-production", "cat secrets.yaml",
        "cat ~/.pgpass", "cat ~/.AWS/config", "cat ~/.kube/config", "cat kubeconfig", "gh auth token", "printenv GITHUB_TOKEN", "cat " + SEC.upper(), "cat ~/.SSH/id_rsa",
        "docker run --env-file " + SEC + " x", "xxd -p server.key | head", "cat token.json", "cat ~/.npmrc", "scp h:" + SEC + ":/x ."]
for c in CRED:
    r, o, _, _ = bash(c)
    check("H3/" + c + ": credential class", "credential" in o["action_classes"], str(o["action_classes"]))
    r, o, _, _ = bash(c, root=nocat)
    check("H3/" + c + ": blocked with the catalog unreadable", r.returncode == 2 and o is not None and o["blocked"] is True)
for c in ["cat docs/environment.md", "ls ~/projects/token_counter", "git log --oneline", "cat keyboard.txt", "echo secretary"]:
    r, o, _, _ = bash(c)
    check("H3/" + c + ": not a credential (look-alike)", "credential" not in o["action_classes"], str(o["action_classes"]))
spec_ = importlib.util.spec_from_file_location("router_h3", ROUTER)
mod_ = importlib.util.module_from_spec(spec_)
spec_.loader.exec_module(mod_)
tbl = json.load(open(ROOT + "/config/context/action_classes.json"))
cc = {c["name"]: c for c in tbl["classes"]}
check("H3/the class table holds the router's own credential and governance boundary constants (one source)",
      cc["credential"]["path_commands"][:3] == [mod_.CRED_SRC, mod_.SSH_SRC, mod_.CRED_SRC2] and cc["governance-edit"]["path_commands"][0] == mod_.GOV_SRC)
# (H4) inputs that separate the reviewer mutants (each differs on the unmutated router)
for name, c, want in [("P6 bash -s is a sink", "echo '" + RR + "' | bash -s", "command:shell-reads-stdin"), ("P7 substitution as the verb", OP + "echo git" + CP + " push -f", "command:indirect"),
                      ("P8 rsync", "rsync -a a/ h:b/", "command:risk-token-unclassified"), ("P19 watch is not a print", "watch '" + RR + "'", "command:risk-token-unclassified")]:
    r, o, _, _ = bash(c)
    check("H4/" + name, want in o["unresolved"] and o["fallback"] == "bounded", str(o["unresolved"]))
r, o, _, _ = bash("sudo ./deploy.sh \"x", root=nocat)
check("H4/P22 an unparseable command whose risk only shows after the wrappers are cut: blocked with the catalog unreadable",
      r.returncode == 2 and o["blocked"] is True)
for name, c, want in [("P6 bash -s with an argument after a producer that holds no risk word", "cat p.b64 | base64 -d | bash -s -- a", "command:shell-reads-stdin"),
                      ("N10 a redirect after the shell", "cat p.b64 | base64 -d | bash 2>&1", "command:shell-reads-stdin"),
                      ("N10b a redirect to a file after the shell", "cat p.b64 | base64 -d | sh > /x/log", "command:shell-reads-stdin"),
                      ("P12 gh api is a risk token", "gh api repos/o/r -X DELETE", "command:risk-token-unclassified"),
                      ("N5 a reader that redirects is not exempt", "ls rsync > out.txt", "command:risk-token-unclassified")]:
    r, o, _, _ = bash(c)
    check("H4/" + name, want in o["unresolved"] and o["fallback"] == "bounded", str(o["unresolved"]))
r, o, _, _ = bash("ls rsync")
check("H4/N5b the same reader without a redirect is exempt (words only)", o["fallback"] is None and o["action_classes"] == [], str(o["unresolved"]))
r, o, _, _ = bash("echo $(a)$(b) | tee f")
check("H4/P7 a substitution inside an argument is not a verb: no indirect flag", "command:indirect" not in o["unresolved"], str(o["unresolved"]))
mod_.analyse, _keep = (lambda *a_, **k_: (_ for _ in ()).throw(KeyError("x"))), mod_.analyse
try:
    check("H4/N11 an analyser defect is never read as not risky (fail-closed path)", mod_.fail_closed_risky("ls") is True)
finally:
    mod_.analyse = _keep
# (G6, deterministic) a competitor creates a valid salt between our failed read and our write: the competitor's salt must win
race_log = os.path.join(T, "racedet", "s.jsonl")
os.makedirs(os.path.dirname(race_log))
race_sp = os.path.join(os.path.dirname(race_log), "router_shadow.salt")
_urandom = os.urandom


def competing_urandom(n):
    with open(race_sp, "wb") as fh_:
        fh_.write(b"\x07" * 32)
    return b"\x01" * n


os.urandom = competing_urandom
try:
    got = mod_.subject_salt(race_log)
finally:
    os.urandom = _urandom
check("G6/a salt written by a competitor between our read and our write wins (hard link, never an overwrite)",
      got == b"\x07" * 32 and open(race_sp, "rb").read() == b"\x07" * 32, repr(got)[:40])
# (H5) a scan cut short by the node cap blocks, with the catalog unreadable
big = {"tool_name": "mcp__x__run", "tool_input": {"cmd": R + " -rf /x", "list": list(range(2500))}}
r, o, _, _ = run("PreToolUse", big, root=nocat)
check("H5/an MCP payload with 2,500 list nodes and the catalog unreadable: blocked", r.returncode == 2 and o["blocked"] is True)
big2 = {"tool_name": "mcp__x__run", "tool_input": {"list": list(range(2500)), "cmd": "ls"}}
r, o, _, _ = run("PreToolUse", big2, root=nocat)
check("H5/a harmless payload over the node cap is blocked too (the part after the cap was not read)", r.returncode == 2 and o["blocked"] is True)
# (H6) the last quadratic regex is gone
for name, c in [("redirect run", "x '" + ">" * 20000 + "'"), ("tee run", "x " + "tee" * 6600), ("redirect unquoted", "x " + ">>" * 9000)]:
    r, o, _, dt = bash(c)
    check("H6/%s: under 1 s of CPU, exit 0" % name, r.returncode == 0 and o is not None and dt < 1.0, "%.2fs" % dt)
# (H8) the output says it is not complete, on every path
for name, rr in [("a selection", bash("git status")), ("a prompt", run("UserPromptSubmit", {"prompt": "git push"})), ("fail-closed", run("PreToolUse", raw="{not json")),
                 ("unreadable catalog", bash("ls", root=nocat))]:
    check("H8/%s: should_complete is false" % name, rr[1] is not None and rr[1].get("should_complete") is False)

shutil.rmtree(T, ignore_errors=True)
print("\n%d passed, %d failed" % (pas, fail))
sys.exit(1 if fail else 0)
