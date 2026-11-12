#!/usr/bin/env bash
# scripts/hooks/guard-git-identity.sh
#
# Git identity guard: refuses a commit whose resolved author or committer name
# or email is a placeholder (x <x@x>, a@b, *@local, no-dot domain, empty name...).
# Forensic anchor: agent scratch clones committed as "x <x@x>"; the hosting
# platform linked x@x to an unrelated account, mis-attributing 24 commits.
#
# Modes (first argument):
#   (none)                 Claude Code PreToolUse Bash guard: JSON on stdin,
#                          exit 0 allow, exit 2 block (reason on stderr). Only a
#                          git commit-class command at command position is
#                          inspected; identity text inside a quoted message,
#                          echo or comment is a carrier and never triggers.
#   --git-hook             use as git pre-commit or commit-msg hook: resolves
#                          GIT_AUTHOR_IDENT and GIT_COMMITTER_IDENT, exit 1 on a
#                          forbidden identity.
#   --check NAME EMAIL     check one identity, exit 1 if forbidden.
#   --check-range REVRANGE scan history (author and committer of each commit),
#                          exit 1 when any violation is found, listing them.
#   --install-global-hint  print how to set a proper identity and wire the hooks.
#
# Rules live in forbidden_git_identities.list (override: GIT_IDENTITY_RULES).
# Escape hatch: none for the git hook; PreToolUse honours no marker either.
# Honest limits: a text scan of the command; it cannot see identity set by a
# script run later, a heredoc body, or a command built at run time. It is a
# tripwire, not a security boundary. A payload that is not JSON is allowed.
# Classification: universal
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export GIT_IDENTITY_RULES="${GIT_IDENTITY_RULES:-$HERE/forbidden_git_identities.list}"

read -r -d '' PYCODE <<'PY'
import fnmatch, json, os, re, shlex, subprocess, sys

def load_rules(path):
    rules = []
    try:
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                kind, _, glob = line.partition(" ")
                rules.append((kind, glob.strip().lower()))
    except OSError:
        return None
    return rules

def problems(name, email, rules):
    """Return list of reasons; empty means acceptable."""
    out = []
    e = email.strip().lower()
    n = name.strip()
    allowed = any(k == "allow-email" and fnmatch.fnmatchcase(e, g) for k, g in rules)
    if not n:
        out.append("empty name")
    for k, g in rules:
        if k == "deny-name" and fnmatch.fnmatchcase(n.lower(), g):
            out.append("name '%s' matches forbidden pattern '%s'" % (n, g))
    if not allowed:
        if "@" not in e or re.search(r"\s", e):
            out.append("email '%s' is not a valid address" % email)
        elif "." not in e.rsplit("@", 1)[1]:
            out.append("email '%s' has a domain without a dot" % email)
        for k, g in rules:
            if k == "deny-email" and fnmatch.fnmatchcase(e, g):
                out.append("email '%s' matches forbidden pattern '%s'" % (email, g))
    return out

IDENT = re.compile(r"^(.*?) <([^>]*)> ")

def parse_ident(s):
    m = IDENT.match(s.strip() + " ")
    return (m.group(1), m.group(2)) if m else None

FIX = ("Fix: git config user.name 'Your Name' && git config user.email 'you@your-domain.tld' "
       "(or export GIT_AUTHOR_NAME/EMAIL and GIT_COMMITTER_NAME/EMAIL); never commit as a placeholder.")

def report(who, name, email, why):
    return "git identity guard: %s identity '%s <%s>' refused: %s" % (who, name, email, "; ".join(why))

def git_var(cwd, env, cfg, which):
    cmd = ["git"]
    if cwd:
        cmd += ["-C", cwd]
    for kv in cfg:
        cmd += ["-c", kv]
    cmd += ["var", which]
    try:
        r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=10)
    except Exception:
        return None
    return parse_ident(r.stdout) if r.returncode == 0 else None

def check_both(cwd, env, cfg, author_override, rules):
    msgs = []
    a = parse_ident(author_override + " 0 +0000") if author_override else git_var(cwd, env, cfg, "GIT_AUTHOR_IDENT")
    c = git_var(cwd, env, cfg, "GIT_COMMITTER_IDENT")
    for who, ident in (("author", a), ("committer", c)):
        if ident:
            p = problems(ident[0], ident[1], rules)
            if p:
                msgs.append(report(who, ident[0], ident[1], p))
    return msgs

COMMIT_SUBS = {"commit", "merge", "cherry-pick", "revert", "am", "rebase"}
ASSIGN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")

def segments(cmd):
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    segs, cur = [], []
    for t in lex:
        if t and all(ch in ";&|()\n" for ch in t) or t == "\n":
            if cur:
                segs.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        segs.append(cur)
    return segs

def pretool(rules):
    try:
        payload = json.loads(sys.stdin.read())
    except Exception:
        sys.stderr.write("git identity guard: payload is not JSON, allowed with a warning\n")
        return 0
    if not isinstance(payload, dict) or payload.get("tool_name") != "Bash":
        return 0
    cmd = (payload.get("tool_input") or {}).get("command")
    if not isinstance(cmd, str) or "git" not in cmd:
        return 0
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) else None
    try:
        segs = segments(cmd)
    except ValueError:
        sys.stderr.write("git identity guard: command not parseable, identity not checked\n")
        return 0
    env = dict(os.environ)
    cfg = []
    msgs = []
    for seg in segs:
        i = 0
        local = {}
        while i < len(seg) and ASSIGN.match(seg[i]):
            k, _, v = seg[i].partition("=")
            local[k] = v
            i += 1
        words = seg[i:]
        if words and words[0] in ("export", "declare", "typeset"):
            for w in words[1:]:
                if ASSIGN.match(w):
                    k, _, v = w.partition("=")
                    env[k] = v
            continue
        if not words:
            env.update(local)  # bare assignment segment persists
            continue
        if words[0] != "git":
            continue
        j, gcwd, gcfg = 1, cwd, []
        while j < len(words) and words[j].startswith("-"):
            if words[j] == "-C" and j + 1 < len(words):
                d = words[j + 1]
                gcwd = d if os.path.isabs(d) or not gcwd else os.path.join(gcwd, d)
                j += 2
            elif words[j] == "-c" and j + 1 < len(words):
                gcfg.append(words[j + 1]); j += 2
            else:
                j += 1
        if j >= len(words):
            continue
        sub, rest = words[j], words[j + 1:]
        if sub == "config" and len(rest) >= 2 and rest[-2] in ("user.name", "user.email"):
            cfg.append("%s=%s" % (rest[-2], rest[-1]))
            continue
        if sub not in COMMIT_SUBS:
            continue
        author = None
        for k, w in enumerate(rest):
            if w.startswith("--author="):
                author = w[len("--author="):]
            elif w == "--author" and k + 1 < len(rest):
                author = rest[k + 1]
        e2 = dict(env); e2.update(local)
        msgs += check_both(gcwd, e2, cfg + gcfg, author, rules)
    if msgs:
        sys.stderr.write("\n".join(msgs) + "\n" + FIX + "\n")
        return 2
    return 0

def githook(rules):
    msgs = check_both(None, dict(os.environ), [], None, rules)
    if msgs:
        sys.stderr.write("\n".join(msgs) + "\n" + FIX + "\n")
        return 1
    return 0

def check_range(rev, rules):
    r = subprocess.run(["git", "log", "--format=%h%x09%an%x09%ae%x09%cn%x09%ce", rev],
                       capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write("git identity guard: git log failed: %s\n" % r.stderr.strip())
        return 3
    bad = 0
    for line in r.stdout.splitlines():
        f = line.split("\t")
        if len(f) != 5:
            continue
        for who, n, e in (("author", f[1], f[2]), ("committer", f[3], f[4])):
            p = problems(n, e, rules)
            if p:
                bad += 1
                print("%s %s" % (f[0], report(who, n, e, p)))
    print("checked range %s: %d violation(s)" % (rev, bad))
    return 1 if bad else 0

HINT = """Set a real identity once, globally, and keep scratch clones honest:
  git config --global user.name  'Your Name'
  git config --global user.email 'you@your-domain.tld'
In every scratch clone or worktree an agent creates, set both explicitly
(git config user.name ...; git config user.email ...) before the first commit.
Wire the guard as a git hook:  ln -s <constitution>/scripts/hooks/guard-git-identity.sh .git/hooks/pre-commit
 (the file then runs in --git-hook mode when invoked with that argument; use a
 one-line wrapper:  exec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook)
Wire as Claude Code PreToolUse (Bash) hook in the user settings.json, with the operator's consent.
Scan history:  guard-git-identity.sh --check-range origin/main..HEAD"""

def main():
    a = sys.argv[1:]
    if a[:1] == ["--install-global-hint"]:
        print(HINT); return 0
    rules = load_rules(os.environ["GIT_IDENTITY_RULES"])
    if rules is None:
        sys.stderr.write("git identity guard: rules file unreadable, refusing (fail closed)\n")
        return 2 if not a else 1
    if not a:
        return pretool(rules)
    if a[0] == "--git-hook":
        return githook(rules)
    if a[0] == "--check" and len(a) == 3:
        p = problems(a[1], a[2], rules)
        if p:
            sys.stderr.write(report("given", a[1], a[2], p) + "\n"); return 1
        return 0
    if a[0] == "--check-range" and len(a) == 2:
        return check_range(a[1], rules)
    sys.stderr.write("usage: guard-git-identity.sh [--git-hook | --check NAME EMAIL | --check-range REV | --install-global-hint]\n")
    return 64

sys.exit(main())
PY
exec python3 -I -c "$PYCODE" "$@"
