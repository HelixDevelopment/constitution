#!/usr/bin/env bash
# scripts/hooks/guard-git-identity.sh
#
# Git identity guard: refuses a commit whose author or committer name or email
# is a placeholder (x <x@x>, a@b, u@host.(none), *@example.com, an empty or
# one-character name...).
# Forensic anchor: agent scratch clones committed as "x <x@x>"; the hosting
# platform linked x@x to an unrelated account, mis-attributing 24 commits.
#
# Modes (first argument):
#   (none)                  Claude Code PreToolUse Bash guard: JSON on stdin,
#                           exit 0 allow, exit 2 block (reason on stderr). The
#                           command is split into statements by the splitter of
#                           guard-destructive-paths.py (newlines, keywords,
#                           wrappers, bash -c, eval, $(...), heredocs to a
#                           shell); only a commit-class git command at command
#                           position is checked. Identity text inside a quoted
#                           message, echo or comment is a carrier and never
#                           triggers.
#   --git-hook              git pre-commit / pre-merge-commit / commit-msg hook:
#                           checks the identity git would use now (git var).
#   --reference-transaction STATE
#                           git reference-transaction hook (git >= 2.28): in the
#                           "prepared" state, checks the author and committer of
#                           every commit that a HEAD or refs/heads/* update makes
#                           reachable and no existing ref reached before; covers
#                           commit, merge, cherry-pick, revert, am, rebase,
#                           commit-tree + update-ref.
#   --check NAME EMAIL      check one identity.
#   --check-range REVRANGE  scan history (author and committer of each commit).
#   --install-global-hint   print how to set a proper identity and wire the hooks.
#
# Exit codes of the non-PreToolUse modes: 0 accepted, 1 a forbidden identity,
# 3 git failed or a record could not be read, 4 the rules file is unreadable or
# invalid (fail closed), 64 usage.
# Rules live in forbidden_git_identities.list (override: GIT_IDENTITY_RULES).
# Escape hatch: none.
# Safety: the guard never runs a program the command names. Every git call uses
# the git found on the hook's own PATH (absolute entries only), an environment
# copied from the hook process with only identity and config-location variables
# taken from the command, and only identity keys from -c / --config-env.
# Honest limits: a text scan; it cannot see an identity set by a script run
# later, a sourced file, a command built at run time, or a commit made through
# a library or another tool. It is a tripwire, not a security boundary. A
# payload that is not JSON is allowed with a warning.
# Classification: universal
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export GIT_IDENTITY_RULES="${GIT_IDENTITY_RULES:-$HERE/forbidden_git_identities.list}"

read -r -d '' PYCODE <<'PY'
import fnmatch, importlib.util, json, os, re, shlex, subprocess, sys

HERE = sys.argv[1]
ARGS = sys.argv[2:]
RULE_KINDS = ("deny-email", "deny-name", "allow-email")
WARN = []

def warn(msg):
    if msg not in WARN:
        WARN.append(msg)
        sys.stderr.write("git identity guard: WARNING: %s\n" % msg)

# ---------------------------------------------------------------- rules
def load_rules(path):
    """List of (kind, glob), or None when the file is unreadable or holds an
    invalid line (unknown kind, missing glob): an invalid list fails closed."""
    rules = []
    try:
        with open(path, encoding="utf-8") as fh:
            for no, line in enumerate(fh, 1):
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                kind, _, glob = line.partition(" ")
                glob = glob.strip().lower()
                if kind not in RULE_KINDS or not glob:
                    sys.stderr.write("git identity guard: %s line %d is invalid: %r\n" % (path, no, line))
                    return None
                rules.append((kind, glob))
    except (OSError, UnicodeDecodeError):
        return None
    return rules

_RULES = []
def rules():
    if not _RULES:
        _RULES.append(load_rules(os.environ["GIT_IDENTITY_RULES"]))
    return _RULES[0]

LABEL = re.compile(r"(?:[^\W_]|-)+")
TLD = re.compile(r"[^\W\d_]{2,}|xn--[a-z0-9-]+")

def name_problems(name, rl):
    out = []
    n = name.strip()
    if not n:
        return ["empty name"]
    if len(n) < 2:
        out.append("name '%s' is shorter than 2 characters" % n)
    if "<" in n or ">" in n:
        out.append("name '%s' contains < or >" % n)
    for k, g in rl:
        if k == "deny-name" and fnmatch.fnmatchcase(n.lower(), g):
            out.append("name '%s' matches forbidden pattern '%s'" % (n, g))
    return out

def email_problems(email, rl):
    e = email.strip().lower()
    if any(k == "allow-email" and fnmatch.fnmatchcase(e, g) for k, g in rl):
        return []
    out = []
    if e.count("@") < 1 or re.search(r"[\s<>]", e):
        out.append("email '%s' is not a valid address" % email)
    else:
        local, dom = e.rsplit("@", 1)
        labels = dom.split(".")
        if not local or not dom:
            out.append("email '%s' has an empty local part or domain" % email)
        elif len(labels) < 2:
            out.append("email '%s' has a domain without a dot" % email)
        elif any(not l for l in labels):
            out.append("email '%s' has an empty domain label" % email)
        elif any(not LABEL.fullmatch(l) or l[0] == "-" or l[-1] == "-" for l in labels):
            out.append("email '%s' has a domain label that is not a host name" % email)
        elif not TLD.fullmatch(labels[-1]):
            out.append("email '%s' has a top-level domain '%s' that is not a real one" % (email, labels[-1]))
    for k, g in rl:
        if k == "deny-email" and fnmatch.fnmatchcase(e, g):
            out.append("email '%s' matches forbidden pattern '%s'" % (email, g))
    return out

def problems(name, email, rl):
    return name_problems(name, rl) + email_problems(email, rl)

IDENT = re.compile(r"^(.*?) <([^>]*)> ")

def parse_ident(s):
    m = IDENT.match(s.strip() + " ")
    return (m.group(1), m.group(2)) if m else None

FIX = ('Fix: git config user.name "<your real name>" && git config user.email "<your real address>" '
       '(or export GIT_AUTHOR_NAME/EMAIL and GIT_COMMITTER_NAME/EMAIL); never commit as a placeholder.')

def report(who, name, email, why):
    return "git identity guard: %s identity '%s <%s>' refused: %s" % (who, name, email, "; ".join(why))

# ---------------------------------------------------------------- the git the guard runs
def find_git():
    """git on the hook's own PATH; relative PATH entries are ignored so a git
    in the current directory is never picked up."""
    for d in os.environ.get("PATH", "").split(os.pathsep):
        if not os.path.isabs(d):
            continue
        p = os.path.join(d, "git")
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None

GITBIN = find_git()
ID_VARS = ("GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL", "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL", "EMAIL")
# variables that only name configuration files or the repository; their values are paths
LOC_VARS = ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",
            "GIT_DIR", "GIT_COMMON_DIR")
FORWARD = ID_VARS + LOC_VARS
ID_KEYS = ("user.name", "user.email", "author.name", "author.email", "committer.name", "committer.email")
SAFE_CFG = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]

def is_include(k):
    return k == "include.path" or (k.startswith("includeif.") and k.endswith(".path"))

def id_cfg(kvs, include=True):
    """Only identity keys survive: a -c the command carries is never passed on
    unless it sets user/author/committer name or email, or (include=True) names
    a config file to include (include.path, includeIf.<cond>.path)."""
    out = []
    for kv in kvs:
        k = kv.split("=", 1)[0].strip().lower()
        if k in ID_KEYS or (include and is_include(k)):
            out.append(kv)
    return out

def git_env(overlay):
    env = dict(os.environ)
    for k in FORWARD:
        if k in overlay:
            if overlay[k] is None or overlay[k] == CLEARED:
                env.pop(k, None)
            else:
                env[k] = overlay[k]
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_PAGER"] = "cat"
    return env

def run_git(args, cwd=None, gitdir=None, overlay=None, cfg=(), timeout=10):
    """(rc, stdout, stderr); rc None when git could not be run."""
    if not GITBIN:
        return None, "", "no git executable on the hook PATH"
    cmd = [GITBIN]
    if cwd:
        cmd += ["-C", cwd]
    if gitdir:
        cmd += ["--git-dir", gitdir]
    cmd += SAFE_CFG
    for kv in id_cfg(cfg):
        cmd += ["-c", kv]
    cmd += list(args)
    try:
        r = subprocess.run(cmd, env=git_env(overlay or {}), capture_output=True, text=True,
                           timeout=timeout, stdin=subprocess.DEVNULL)
    except Exception as exc:
        return None, "", str(exc)
    return r.returncode, r.stdout, r.stderr

# ---------------------------------------------------------------- identity check of one command
LOST = object()

def stated_parts(overlay, cfg, author):
    """Identity values written in the command itself, checked even when git
    cannot resolve the full identity."""
    parts = []
    for k in ID_VARS:
        v = overlay.get(k)
        if v is not None and v != CLEARED:
            parts.append(("email" if k.endswith("EMAIL") else "name", k, v))
    for kv in id_cfg(cfg, include=False):
        k, _, v = kv.partition("=")
        parts.append(("email" if k.lower().endswith("email") else "name", "-c " + k, v))
    if author:
        a = parse_ident(author + " 0 +0000")
        if a:
            parts.append(("name", "--author", a[0]))
            parts.append(("email", "--author", a[1]))
    return parts

def check_command(ctx, rl, author, amend, who_list):
    """Messages for one commit-class command. ctx: dict cwd/gitdir/overlay/cfg."""
    msgs = []
    cwd = ctx["cwd"]
    if cwd is LOST:
        warn("the working directory of a git command could not be resolved; only the identity written in the command was checked")
        for kind, src, v in stated_parts(ctx["overlay"], ctx["cfg"], author):
            p = email_problems(v, rl) if kind == "email" else name_problems(v, rl)
            if p:
                msgs.append("git identity guard: %s from %s refused: %s" % (kind, src, "; ".join(p)))
        return msgs
    resolved = {}
    failed = []
    for who in who_list:
        ident = None
        if who == "author" and author:
            ident = parse_ident(author + " 0 +0000")
            if ident is None:
                # git's search form: the first matching existing author
                rc, out, err = run_git(["log", "--all", "-1", "-i", "--author=" + author, "--format=%an <%ae>"],
                                       cwd=cwd, gitdir=ctx["gitdir"], overlay=ctx["overlay"], cfg=ctx["cfg"])
                ident = parse_ident(out.strip() + " 0 +0000") if rc == 0 and out.strip() else None
                if ident is None:
                    warn("--author=%s matches no existing author; git will refuse the commit" % author)
                    continue
        elif who == "author" and amend:
            rc, out, err = run_git(["log", "-1", "--format=%an <%ae>", "HEAD"],
                                   cwd=cwd, gitdir=ctx["gitdir"], overlay=ctx["overlay"], cfg=ctx["cfg"])
            ident = parse_ident(out.strip() + " 0 +0000") if rc == 0 else None
        else:
            var = "GIT_AUTHOR_IDENT" if who == "author" else "GIT_COMMITTER_IDENT"
            rc, out, err = run_git(["var", var], cwd=cwd, gitdir=ctx["gitdir"], overlay=ctx["overlay"],
                                   cfg=ctx["cfg"])
            ident = parse_ident(out) if rc == 0 else None
            if ident is None:
                last = (err or "").strip().splitlines()
                failed.append("%s (%s)" % (who, last[-1] if last else "no output"))
        if ident:
            resolved[who] = ident
    for who, ident in resolved.items():
        p = problems(ident[0], ident[1], rl)
        if p:
            msgs.append(report(who, ident[0], ident[1], p))
    if failed:
        warn("git could not resolve the %s identity; only the identity written in the command was checked"
             % ", ".join(failed))
        for kind, src, v in stated_parts(ctx["overlay"], ctx["cfg"], author):
            p = email_problems(v, rl) if kind == "email" else name_problems(v, rl)
            if p:
                msgs.append("git identity guard: %s from %s refused: %s" % (kind, src, "; ".join(p)))
    return msgs

# ---------------------------------------------------------------- the splitter (shared with §11.4.287)
_SPLIT = []
def splitter():
    if not _SPLIT:
        try:
            sp = importlib.util.spec_from_file_location("_gdp_split", os.path.join(HERE, "guard-destructive-paths.py"))
            m = importlib.util.module_from_spec(sp)
            sp.loader.exec_module(m)
            _SPLIT.append(m)
        except Exception as exc:
            warn("the statement splitter guard-destructive-paths.py could not be loaded (%s)" % exc)
            _SPLIT.append(None)
    return _SPLIT[0]

def tokens(s):
    """Words of one cleaned statement; redirection operators and their targets dropped."""
    lex = shlex.shlex(s, posix=True, punctuation_chars="<>")
    lex.whitespace_split = True
    raw = list(lex)
    out, skip = [], False
    for t in raw:
        if skip:
            skip = False
            continue
        if t and all(ch in "<>" for ch in t):
            if t != "<<<" and out and (out[-1].isdigit() or out[-1] == "&"):
                out.pop()
            if t in ("<<", "<<-"):
                skip = True  # heredoc delimiter
            else:
                skip = True
            continue
        out.append(t)
    return out

PH = re.compile("\0E([0-9]+)\0")
VARREF = re.compile(r"^\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))$")
ASSIGN = re.compile(r"^([A-Za-z_]\w*)\+?=(.*)$", re.S)
DECLARERS = {"export", "declare", "typeset", "local", "readonly"}
GIT_OPT_ARG = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env", "--super-prefix",
               "--attr-source", "--list-cmds"}
COMMIT_SUBS = {"commit", "merge", "cherry-pick", "revert", "am", "rebase", "pull", "commit-tree", "tag",
               "stash", "notes"}
KNOWN_SUBS = COMMIT_SUBS | {
    "add", "status", "log", "diff", "push", "fetch", "show", "branch", "checkout", "switch", "restore", "reset",
    "config", "init", "clone", "remote", "rev-parse", "ls-files", "grep", "blame", "submodule", "worktree",
    "bundle", "var", "describe", "shortlog", "cat-file", "ls-remote", "gc", "fsck", "reflog", "mv", "rm", "clean",
    "apply", "format-patch", "help", "version", "bisect", "archive", "sparse-checkout", "maintenance",
    "update-ref", "symbolic-ref", "for-each-ref", "rev-list", "hash-object", "mktree", "read-tree", "write-tree",
    "update-index", "diff-tree", "diff-index", "diff-files", "name-rev", "range-diff", "whatchanged", "credential",
    "send-email", "request-pull", "show-ref", "ls-tree", "merge-base", "count-objects", "verify-commit",
    "verify-tag", "check-ignore", "check-attr", "mailinfo", "mailsplit", "repack", "prune", "pack-refs",
    "replace", "filter-branch", "instaweb", "difftool", "mergetool", "rerere", "cherry", "show-branch",
    "interpret-trailers", "column", "fast-export", "fast-import", "lfs"}
NO_COMMIT_FLAGS = {
    "commit": {"--dry-run", "-h", "--help"},
    "merge": {"--abort", "--quit", "--ff-only", "--squash", "--no-commit", "-h", "--help"},
    "cherry-pick": {"--abort", "--quit", "-n", "--no-commit", "-h", "--help"},
    "revert": {"--abort", "--quit", "-n", "--no-commit", "-h", "--help"},
    "rebase": {"--abort", "--quit", "--edit-todo", "--show-current-patch", "-h", "--help"},
    "am": {"--abort", "--quit", "--show-current-patch", "-h", "--help"},
    "pull": {"--ff-only", "-h", "--help"},
}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "ash", "mksh", "rbash", "su", "sg", "script", "fish"}
STDIN_SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "ash", "mksh"}
DASHED = re.compile(r"^git-([a-z][a-z-]*)$")
# a command is skipped only when it names neither git (any case, $GIT included) nor a commit-class word
PREFILTER = re.compile(r"git|\b(?:commit|merge|cherry-pick|revert|am|rebase|pull|commit-tree|tag|stash|notes)\b", re.I)
COMMITISH = re.compile(r"\bgit\b.*\b(?:commit|merge|cherry-pick|revert|am|rebase|pull|commit-tree|tag|stash|notes)\b", re.S)

class State:
    def __init__(self, cwd):
        self.cwd = cwd
        self.vars = {}       # every simple assignment seen, for $VAR resolution
        self.overlay = {}    # FORWARD variables set by the command (None = unset / unknown)
        self.cfg = []        # identity config written by git config earlier in the command
        self.unknown = set() # FORWARD variables whose value could not be resolved
    def copy(self):
        s = State(self.cwd)
        s.vars = dict(self.vars); s.overlay = dict(self.overlay); s.cfg = list(self.cfg)
        s.unknown = set(self.unknown)
        return s

def resolve_value(v, st):
    """Value of a word, or None when it holds an expansion the guard cannot resolve."""
    if PH.search(v):
        return None
    m = VARREF.match(v)
    if m:
        name = m.group(1) or m.group(2)
        if name in st.vars:
            return st.vars[name]
        if name in os.environ:
            return os.environ[name]
        return None
    if "$" in v or "`" in v:
        return None
    return v

def assign(st, word, target):
    m = ASSIGN.match(word)
    if not m:
        return
    k, v = m.group(1), resolve_value(m.group(2), st)
    target[k] = v
    if v is not None:
        st.vars[k] = v

def config_env_kvs(env):
    """Identity keys injected through GIT_CONFIG_COUNT/KEY/VALUE or GIT_CONFIG_PARAMETERS."""
    out = []
    try:
        n = int(env.get("GIT_CONFIG_COUNT") or 0)
    except ValueError:
        n = 0
    for i in range(min(n, 1000)):
        k = env.get("GIT_CONFIG_KEY_%d" % i)
        if k is not None:
            out.append("%s=%s" % (k, env.get("GIT_CONFIG_VALUE_%d" % i) or ""))
    p = env.get("GIT_CONFIG_PARAMETERS")
    if p:
        for m in re.finditer(r"'((?:[^'\\]|\\.)*)'(?:='((?:[^'\\]|\\.)*)')?", p):
            k, v = m.group(1), m.group(2)
            out.append(k if v is None and "=" in k else "%s=%s" % (k, v or ""))
    return out

CLEARED = "\0cleared\0"   # a variable removed by env -i / unset (not an unresolved value)

def merged(st, local):
    """(overlay, cfg) in effect for one git command: persistent state plus the
    statement's own assignments."""
    env = dict(st.vars); env.update({k: v for k, v in local.items() if v is not None and v != CLEARED})
    ov = dict(st.overlay)
    for k, v in local.items():
        if k in FORWARD:
            ov[k] = v
            if v is None:
                warn("%s is set from an expansion the guard cannot resolve; its value was not checked" % k)
    cfg = list(st.cfg) + id_cfg(config_env_kvs(env))
    return ov, cfg

def join_cwd(base, d, st):
    if d is None:
        return LOST
    if d.startswith("~"):
        home = st.overlay.get("HOME") or os.environ.get("HOME")
        if not home or (d != "~" and not d.startswith("~/")):
            return LOST
        d = home + d[1:]
    if os.path.isabs(d):
        return os.path.normpath(d)
    if base is None or base is LOST:
        return LOST
    return os.path.normpath(os.path.join(base, d))

class Analyzer:
    def __init__(self, rl_getter):
        self.msgs = []
        self.commit_seen = False
        self.rl_getter = rl_getter
        self.rules_failed = False

    def rl(self):
        r = self.rl_getter()
        if r is None:
            self.rules_failed = True
        return r

    def run_check(self, ctx, author, amend, who):
        self.commit_seen = True
        r = self.rl()
        if r is None:
            return
        self.msgs += check_command(ctx, r, author, amend, who)

    def conservative(self, text, st):
        """Text the splitter cannot read: if it looks like a commit, check the
        identity of the current directory, so a bad identity is still refused."""
        if COMMITISH.search(text):
            warn("command not fully parseable; checked the identity of the working directory")
            ov, cfg = merged(st, {})
            self.run_check({"cwd": st.cwd, "gitdir": None, "overlay": ov, "cfg": cfg}, None, False,
                           ("author", "committer"))

    def analyse(self, text, st, depth=0):
        if depth > 6:
            self.conservative(text, st)
            return
        m = splitter()
        if m is None:
            self.conservative(text, st)
            return
        try:
            segs, heredocs, comments, problems_ = m.segment(text.replace("\\\n", ""))
        except Exception:
            self.conservative(text, st)
            return
        if problems_:
            self.conservative(text, st)
            return
        prev_words = None
        for seg_text, sep in segs:
            try:
                body = m.subst_placeholders(m.clean_segment(seg_text))
                words = tokens(body)
            except Exception:
                self.conservative(seg_text, st)
                prev_words = None
                continue
            for k in PH.findall(body):
                try:
                    self.analyse(m._SUBST[int(k)], st.copy(), depth + 1)
                except IndexError:
                    pass
            # `printf 'git commit' | bash`: literal text piped into a shell
            if sep.strip() in ("|", "|&") and prev_words and words:
                w0 = os.path.basename(words[0])
                if w0 in STDIN_SHELLS and len(words) == 1 and os.path.basename(prev_words[0]) in ("echo", "printf"):
                    self.analyse(" ".join(prev_words[1:]).replace("\\n", "\n"), st, depth + 1)
            self.statement(words, st, depth)
            prev_words = words
        for otext, hbody, quoted, stages in heredocs:
            heads = [otext] + list(stages)
            for h in heads:
                try:
                    hw = m.strip_wrappers(tokens(m.subst_placeholders(m.clean_segment(h))), [])
                except Exception:
                    continue
                if hw and os.path.basename(hw[0]) in STDIN_SHELLS and not any(
                        x == "-c" or not x.startswith("-") for x in hw[1:]):
                    self.analyse(hbody, st.copy(), depth + 1)
                    break

    def statement(self, words, st, depth):
        m = splitter()
        if not words:
            return
        collect, cwd_eff = [], []
        try:
            w = m.strip_wrappers(words, collect, cwd_eff)
        except Exception:
            w = words
        local = {}
        for a in collect:
            if a == "-i":
                local = {k: CLEARED for k in FORWARD}
            else:
                assign(st, a, local)
        cwd = st.cwd
        for ce in cwd_eff:
            if ce[0] == "set":
                cwd = join_cwd(cwd, resolve_value(ce[1], st), st)
            elif ce[0] == "lost":
                cwd = LOST
        if not w:
            # a statement of bare assignments persists in the shell
            for k, v in local.items():
                if k in FORWARD:
                    st.overlay[k] = v
                if v is not None:
                    st.vars[k] = v
            return
        head = w[0]
        rv = resolve_value(head, st)
        base = os.path.basename(rv) if rv is not None else None
        if base in DECLARERS:
            for x in w[1:]:
                if ASSIGN.match(x):
                    k = ASSIGN.match(x).group(1)
                    tgt = {}
                    assign(st, x, tgt)
                    if k in FORWARD:
                        st.overlay[k] = tgt[k]
                        if tgt[k] is None:
                            warn("%s is set from an expansion the guard cannot resolve; its value was not checked" % k)
            return
        if base == "unset":
            for x in w[1:]:
                if x in FORWARD:
                    st.overlay[x] = CLEARED
                st.vars.pop(x, None)
            return
        if base in ("cd", "pushd"):
            args = [x for x in w[1:] if x not in ("-L", "-P", "-e", "-@", "--")]
            if not args:
                st.cwd = join_cwd(st.cwd, "~", st)
            elif args[0] == "-":
                st.cwd = LOST
            else:
                st.cwd = join_cwd(st.cwd, resolve_value(args[0], st), st)
            return
        if base == "popd":
            st.cwd = LOST
            return
        if base == "eval":
            self.analyse(" ".join(w[1:]), st, depth + 1)
            return
        if base in SHELLS:
            ww = m.shnorm(w) if hasattr(m, "shnorm") else w
            for k, x in enumerate(ww):
                if x == "-c" and k + 1 < len(ww):
                    self.analyse(ww[k + 1], st.copy(), depth + 1)
                    break
            return
        if base in ("xargs", "find", "parallel", "watch"):
            for k in range(1, len(w)):
                b = os.path.basename(w[k])
                if b == "git" or DASHED.match(b):
                    sub_cwd = LOST if (base == "find" and "-execdir" in w[:k]) else cwd
                    self.git(w[k:], st, local, sub_cwd, from_list=(base == "xargs"))
                    break
            return
        if base == "git":
            self.git(w, st, local, cwd)
            return
        if base and DASHED.match(base):
            self.git(["git", DASHED.match(base).group(1)] + w[1:], st, local, cwd)
            return
        if rv is None and any(x in COMMIT_SUBS for x in w[1:]):
            # command word the guard cannot resolve ($GIT commit): check as a possible git commit
            k = next(i for i, x in enumerate(w) if x in COMMIT_SUBS)
            self.git(["git"] + w[k:], st, local, cwd)

    def git(self, w, st, local, cwd, from_list=False):
        j, gcwd, gcfg, gitdir = 1, cwd, [], None
        while j < len(w) and w[j].startswith("-"):
            o = w[j]
            if o in GIT_OPT_ARG and j + 1 < len(w):
                a = w[j + 1]
                if o == "-C":
                    gcwd = join_cwd(gcwd, resolve_value(a, st), st)
                elif o == "-c":
                    gcfg.append(a)
                elif o == "--git-dir":
                    gitdir = resolve_value(a, st)
                    if gitdir is None:
                        gcwd = LOST
                elif o == "--config-env":
                    gcfg += self.config_env(a, st, local)
                j += 2
                continue
            if o.startswith("--git-dir="):
                gitdir = resolve_value(o.split("=", 1)[1], st)
                if gitdir is None:
                    gcwd = LOST
            elif o.startswith("--config-env="):
                gcfg += self.config_env(o.split("=", 1)[1], st, local)
            elif o in ("--version", "--help", "-h", "--exec-path", "--html-path", "--man-path", "--info-path"):
                return
            j += 1
        ov, cfg = merged(st, local)
        if gitdir and gcwd is not LOST and not os.path.isabs(gitdir):
            gitdir = gitdir if gcwd is None else os.path.join(gcwd, gitdir)
        ctx = {"cwd": gcwd, "gitdir": gitdir, "overlay": ov, "cfg": cfg + gcfg}
        if j >= len(w):
            if from_list:
                self.run_check(ctx, None, False, ("author", "committer"))
            return
        sub, rest = resolve_value(w[j], st), w[j + 1:]
        if sub is None:
            # subcommand from an expansion ($cmd, "$@"): it may be a commit
            self.run_check(ctx, None, False, ("author", "committer"))
            return
        if sub == "config":
            self.config(rest, st)
            return
        if sub not in KNOWN_SUBS:
            alias = self.alias(sub, ctx)
            if alias is None:
                return
            if alias.startswith("!"):
                self.run_check(ctx, None, False, ("author", "committer"))
                return
            try:
                aw = shlex.split(alias)
            except ValueError:
                aw = alias.split()
            if not aw:
                return
            sub, rest = aw[0], aw[1:] + rest
        if sub not in COMMIT_SUBS:
            return
        flags = set(rest)
        if flags & NO_COMMIT_FLAGS.get(sub, set()):
            return
        who = ("author", "committer")
        if sub == "tag":
            if any(x in ("-d", "--delete", "-l", "--list", "-v", "--verify") for x in rest):
                return
            ann = any(x in ("-a", "--annotate", "-s", "--sign", "-u", "--local-user", "-m", "--message",
                            "-F", "--file") or x.startswith(("--message=", "--file=", "--local-user="))
                      or (re.match(r"^-[a-zA-Z]+$", x) and set(x[1:]) & set("asumF")) for x in rest)
            if not ann:
                return
            who = ("committer",)
        if sub == "stash" and rest and rest[0] in ("list", "show", "drop", "pop", "apply", "clear", "branch"):
            return
        if sub == "notes" and (not rest or rest[0] in ("list", "show", "get-ref")):
            return
        author, amend = None, False
        if sub == "commit":
            for k, x in enumerate(rest):
                if x.startswith("--author="):
                    author = x[len("--author="):]
                elif x == "--author" and k + 1 < len(rest):
                    author = rest[k + 1]
                elif x == "--amend":
                    amend = True
            if "--reset-author" in rest:
                amend = False
        self.run_check(ctx, author, amend, who)

    def config_env(self, spec, st, local):
        k, _, var = spec.partition("=")
        val = local.get(var) if var in local else st.vars.get(var, os.environ.get(var))
        if val is None:
            if k.lower() in ID_KEYS:
                warn("--config-env %s names a variable the guard cannot resolve" % spec)
            return []
        return ["%s=%s" % (k, val)]

    def config(self, rest, st):
        pos, skip_next, has_file, write = [], False, False, True
        args = list(rest)
        if args and args[0] in ("set",):
            args = args[1:]
        elif args and args[0] in ("get", "list", "edit", "unset", "rename-section", "remove-section"):
            if args[0] == "unset":
                for x in args[1:]:
                    if x.lower() in ID_KEYS:
                        st.cfg = [kv for kv in st.cfg if kv.split("=", 1)[0].lower() != x.lower()]
            return
        for x in args:
            if skip_next:
                skip_next = False
                continue
            if x in ("-f", "--file", "--blob"):
                has_file = True; skip_next = True; continue
            if x.startswith(("--file=", "--blob=")):
                has_file = True; continue
            if x in ("--type", "--default", "--comment"):
                skip_next = True; continue
            if x in ("--get", "--get-all", "--get-regexp", "-l", "--list", "-e", "--edit", "--unset",
                     "--unset-all", "--get-urlmatch", "--show-origin", "--show-scope", "--name-only"):
                write = False
                if x in ("--unset", "--unset-all"):
                    write = "unset"
                continue
            if x.startswith("-"):
                continue
            pos.append(x)
        if has_file or not pos:
            return
        key = pos[0].lower()
        if key not in ID_KEYS:
            return
        if write == "unset":
            st.cfg = [kv for kv in st.cfg if kv.split("=", 1)[0].lower() != key]
        elif write and len(pos) >= 2:
            v = resolve_value(pos[1], st)
            if v is None:
                warn("git config %s is set from an expansion the guard cannot resolve" % key)
                return
            st.cfg.append("%s=%s" % (pos[0], v))

    def alias(self, sub, ctx):
        if ctx["cwd"] is LOST:
            return None
        alias_cfg = [kv for kv in ctx["cfg"] if kv.split("=", 1)[0].lower() == "alias." + sub.lower()]
        for kv in reversed(alias_cfg):
            return kv.split("=", 1)[1]
        rc, out, err = run_git(["config", "--get", "alias." + sub], cwd=ctx["cwd"], gitdir=ctx["gitdir"],
                               overlay=ctx["overlay"])
        return out.strip() if rc == 0 and out.strip() else None

def pretool():
    try:
        payload = json.loads(sys.stdin.read())
    except Exception:
        sys.stderr.write("git identity guard: payload is not JSON, allowed with a warning\n")
        return 0
    if not isinstance(payload, dict) or payload.get("tool_name") != "Bash":
        return 0
    cmd = (payload.get("tool_input") or {}).get("command")
    if not isinstance(cmd, str) or not PREFILTER.search(cmd):
        return 0
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and os.path.isabs(payload.get("cwd")) else None
    an = Analyzer(rules)
    an.analyse(cmd, State(cwd))
    if an.rules_failed:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid; a git commit-class command is "
                         "refused (fail closed)\n" % os.environ["GIT_IDENTITY_RULES"])
        return 2
    if an.msgs:
        sys.stderr.write("\n".join(an.msgs) + "\n" + FIX + "\n")
        return 2
    return 0

def githook(rl):
    msgs = []
    for who, var in (("author", "GIT_AUTHOR_IDENT"), ("committer", "GIT_COMMITTER_IDENT")):
        rc, out, err = run_git(["var", var])
        ident = parse_ident(out) if rc == 0 else None
        if ident is None:
            sys.stderr.write("git identity guard: git var %s failed: %s\n" % (var, (err or "").strip()))
            return 3
        p = problems(ident[0], ident[1], rl)
        if p:
            msgs.append(report(who, ident[0], ident[1], p))
    if msgs:
        sys.stderr.write("\n".join(msgs) + "\n" + FIX + "\n")
        return 1
    return 0

ZERO = re.compile(r"^0+$")

def scan_commits(revs_args, rl):
    """(violations, malformed, rc_ok) over git log records of the given revisions."""
    if not GITBIN:
        return None, 0, "no git executable on the PATH"
    cmd = [GITBIN, "log", "-z", "--format=%h%x1f%an%x1f%ae%x1f%cn%x1f%ce"] + revs_args
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
    except Exception as exc:
        return None, 0, str(exc)
    if r.returncode != 0:
        return None, 0, r.stderr.strip()
    bad, malformed = [], 0
    for rec in r.stdout.split("\0"):
        rec = rec.strip("\n")
        if not rec:
            continue
        f = rec.split("\x1f")
        if len(f) != 5:
            malformed += 1
            continue
        for who, n, e in (("author", f[1], f[2]), ("committer", f[3], f[4])):
            p = problems(n, e, rl)
            if p:
                bad.append("%s %s" % (f[0], report(who, n, e, p)))
    return bad, malformed, None

def reftx(state, rl):
    if state != "prepared":
        sys.stdin.read()
        return 0
    news = []
    for line in sys.stdin.read().splitlines():
        parts = line.split()
        if len(parts) != 3:
            continue
        old, new, ref = parts
        if ref != "HEAD" and not ref.startswith("refs/heads/"):
            continue
        if new.startswith("ref:") or ZERO.match(new) or new == old:
            continue
        if new not in news:
            news.append(new)
    if not news:
        return 0
    if not GITBIN:
        sys.stderr.write("git identity guard: no git executable on the PATH; ref update refused (fail closed)\n")
        return 3
    bad, malformed, err = scan_commits(news + ["--not", "--all"], rl)
    if err is not None:
        sys.stderr.write("git identity guard: could not list the new commits (%s); ref update refused (fail closed)\n" % err)
        return 3
    if bad:
        sys.stderr.write("\n".join(bad) + "\n" + FIX + "\n")
        return 1
    if malformed:
        sys.stderr.write("git identity guard: %d commit record(s) could not be read; ref update refused\n" % malformed)
        return 3
    return 0

def check_range(rev, rl):
    bad, malformed, err = scan_commits([rev], rl)
    if err is not None:
        sys.stderr.write("git identity guard: git log failed: %s\n" % err)
        return 3
    for b in bad:
        print(b)
    print("checked range %s: %d violation(s), %d unreadable record(s)" % (rev, len(bad), malformed))
    if bad:
        return 1
    return 3 if malformed else 0

HINT = """Set a real identity once, globally, and keep scratch clones honest:
  git config --global user.name  "<your real name>"
  git config --global user.email "<your real address>"
(replace both; the guard refuses these templates as they stand.)
In every scratch clone or worktree an agent creates, set both explicitly
(git config user.name ...; git config user.email ...) before the first commit.
Wire the guard as git hooks (git >= 2.28 for reference-transaction):
  printf '#!/bin/sh\\nexec <constitution>/scripts/hooks/guard-git-identity.sh --reference-transaction "$@"\\n' > .git/hooks/reference-transaction
  printf '#!/bin/sh\\nexec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook\\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/reference-transaction .git/hooks/pre-commit
Wire as Claude Code PreToolUse (Bash) hook in the user settings.json, with the operator's consent.
Scan history:  guard-git-identity.sh --check-range origin/main..HEAD"""

USAGE = ("usage: guard-git-identity.sh [--git-hook | --reference-transaction STATE | --check NAME EMAIL | "
         "--check-range REV | --install-global-hint]\n")

def main():
    a = ARGS
    if a[:1] == ["--install-global-hint"] and len(a) == 1:
        print(HINT); return 0
    if not a:
        return pretool()
    valid = ((a[0] == "--git-hook" and len(a) == 1) or (a[0] == "--reference-transaction" and len(a) == 2)
             or (a[0] == "--check" and len(a) == 3) or (a[0] == "--check-range" and len(a) == 2))
    if not valid:
        sys.stderr.write(USAGE); return 64
    rl = rules()
    if rl is None:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid, refusing (fail closed)\n"
                         % os.environ["GIT_IDENTITY_RULES"])
        if a[0] == "--reference-transaction" and a[1] != "prepared":
            return 0
        return 4
    if a[0] == "--git-hook":
        return githook(rl)
    if a[0] == "--reference-transaction":
        return reftx(a[1], rl)
    if a[0] == "--check":
        p = problems(a[1], a[2], rl)
        if p:
            sys.stderr.write(report("given", a[1], a[2], p) + "\n"); return 1
        return 0
    return check_range(a[1], rl)

sys.exit(main())
PY
exec python3 -I -c "$PYCODE" "$HERE" "$@"
