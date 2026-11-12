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
#                           wrappers, bash -c, eval, $(...), heredocs, here-strings
#                           and pipes into a shell, shell aliases); only a
#                           commit-class git command at command position is
#                           checked. Identity text inside a quoted message, echo
#                           or comment is a carrier and never triggers. When the
#                           working directory, the repository or an identity value
#                           of a commit-class command cannot be resolved, the
#                           command is refused (fail closed).
#   --git-hook              git pre-commit / pre-merge-commit / commit-msg hook:
#                           checks the identity git would use now (git var).
#   --reference-transaction STATE
#                           git reference-transaction hook (git >= 2.28): in the
#                           "prepared" state, checks the author and committer of
#                           every commit that a HEAD or refs/heads/* update makes
#                           reachable and no existing ref reached before; covers
#                           commit, merge, cherry-pick, revert, am, rebase,
#                           commit-tree + update-ref. Every other state, and every
#                           update that adds no new commit (branch delete, tag,
#                           refs/remotes, fetch, branch at an existing commit), is
#                           decided in shell without reading the rules or starting
#                           python3.
#   --check NAME EMAIL      check one identity.
#   --check-range REVRANGE  scan history (author and committer of each commit).
#   --install-global-hint   print how to set a proper identity and wire the hooks.
#
# Exit codes of the non-PreToolUse modes: 0 accepted, 1 a forbidden identity,
# 3 git failed, a record could not be read or python3 is missing, 4 the rules
# file is unreadable or invalid (fail closed), 64 usage.
# Rules live in forbidden_git_identities.list (override: GIT_IDENTITY_RULES).
# Escape hatch: none.
# Hook-time safety (PreToolUse): the guard does not run `git var`, `git log` or
# any command the text names. It resolves the identity itself, in Python, the
# way git does (environment, -c, the config files of each scope), and uses git
# only for these calls: `git rev-parse` (find the repository), `git config -z
# --file <one file> --includes --get-regexp` (read one config file),
# `git cat-file commit` (the author --amend keeps), `git rev-list` and
# `git check-mailmap` (--author search form) and `git var` with no config at all
# (git's own fallback identity). Every one runs the git found on the hook's own
# PATH, with an environment built from scratch (no variable of the command or of
# the hook process except a fixed allow-list), GIT_CONFIG_GLOBAL and
# GIT_CONFIG_SYSTEM set to /dev/null, GIT_NO_LAZY_FETCH=1, and the options
# -c core.fsmonitor=false -c log.showSignature=false -c protocol.allow=never
# -c safe.directory=* -c core.hooksPath=/dev/null placed after every other
# option. No -c, --config-env or GIT_CONFIG_* value of the command is ever passed
# to git; GIT_DIR from the command is never put in git's environment (the guard
# passes the repository it resolved as --git-dir). The one value of the command
# that reaches a git call as such is HOME, given to the config-file reads only,
# because `~` in an include path is expanded from it.
# Honest limits: a text scan; it cannot see an identity set by a script run
# later, a sourced file, a command built at run time, or a commit made through
# a library or another tool. It is a tripwire, not a security boundary. A
# payload that is not JSON is allowed with a warning.
# Classification: universal
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export GIT_IDENTITY_RULES="${GIT_IDENTITY_RULES:-$HERE/forbidden_git_identities.list}"

# ---- reference-transaction fast path: one python start at most, none unless new commits exist
if [ "${1:-}" = "--reference-transaction" ] && [ "$#" -eq 2 ]; then
  if [ "$2" != "prepared" ]; then
    cat >/dev/null 2>&1
    exit 0
  fi
  RT_INPUT="$(cat)"
  RT_CANDS=""
  while read -r rt_old rt_new rt_ref; do
    case "${rt_ref:-}" in HEAD|refs/heads/*) ;; *) continue ;; esac
    case "${rt_new:-}" in ""|ref:*) continue ;; esac
    case "$rt_new" in *[!0]*) ;; *) continue ;; esac
    [ "$rt_new" = "${rt_old:-}" ] && continue
    case " $RT_CANDS " in *" $rt_new "*) ;; *) RT_CANDS="$RT_CANDS $rt_new" ;; esac
  done <<EOF
$RT_INPUT
EOF
  if [ -z "$RT_CANDS" ]; then
    exit 0
  fi
  # shellcheck disable=SC2086  # RT_CANDS is a list of object names
  if RT_NEW="$(GIT_NO_LAZY_FETCH=1 git -c log.showSignature=false rev-list -n 1 $RT_CANDS --not --all 2>/dev/null)" \
     && [ -z "$RT_NEW" ]; then
    exit 0
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    echo "git identity guard: python3 not found; a ref update that adds new commits is refused (fail closed)" >&2
    exit 3
  fi
  RT_STDIN="$RT_INPUT"
fi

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
# variables that decide which config files and which repository git reads
LOC_VARS = ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",
            "GIT_DIR", "GIT_COMMON_DIR")
CFG_VARS = ("GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS")
FORWARD = ID_VARS + LOC_VARS
ID_KEYS = ("user.name", "user.email", "author.name", "author.email", "committer.name", "committer.email")
# appended after every other option of every guard-time git call, so nothing can override them
SAFE_TAIL = ["-c", "core.fsmonitor=false", "-c", "log.showSignature=false", "-c", "protocol.allow=never",
             "-c", "safe.directory=*", "-c", "core.hooksPath=/dev/null"]
NOHOME = "/nonexistent"
READ_RX = r"^(user\.(name|email|useconfigonly)|author\.(name|email)|committer\.(name|email)|alias\..*|extensions\.worktreeconfig)$"

def safe_env(home=None, system=None):
    """The whole environment of a guard-time git call: nothing is inherited.
    home: a HOME for `~` in include paths (config-file reads only).
    system: read the system config (the path, or "" for git's default)."""
    env = {"PATH": "/usr/bin:/bin", "LC_ALL": "C", "LANG": "C", "HOME": home or NOHOME,
           "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
           "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0", "GIT_PAGER": "cat", "PAGER": "cat",
           "GIT_OPTIONAL_LOCKS": "0", "GIT_ATTR_NOSYSTEM": "1"}
    if GITBIN:
        env["PATH"] = os.path.dirname(GITBIN) + ":/usr/bin:/bin"
    if system is not None:
        del env["GIT_CONFIG_NOSYSTEM"]
        if system:
            env["GIT_CONFIG_SYSTEM"] = system
        else:
            del env["GIT_CONFIG_SYSTEM"]
    return env

def trace(cmd, env):
    """Test seam: GIG_TRACE_GIT in the hook's own environment (never the
    command's) names a file that records every guard-time git call."""
    p = os.environ.get("GIG_TRACE_GIT")
    if p:
        try:
            with open(p, "a", encoding="utf-8") as fh:
                fh.write(json.dumps({"argv": cmd, "env": env}) + "\n")
        except OSError:
            pass

def git_safe(args, cwd=None, gitdir=None, env=None, pre=(), timeout=10):
    """(rc, stdout, stderr); rc None when git could not be run."""
    if not GITBIN:
        return None, "", "no git executable on the hook PATH"
    cmd = [GITBIN]
    if cwd:
        cmd += ["-C", cwd]
    if gitdir:
        cmd += ["--git-dir=" + gitdir]
    cmd += list(pre) + SAFE_TAIL + list(args)
    env = env if env is not None else safe_env()
    trace(cmd, env)
    try:
        r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
    except Exception as exc:
        return None, "", str(exc)
    return r.returncode, r.stdout, r.stderr

def hook_env(scrub_config=False):
    """Environment for the git-hook modes: git's own (these modes run inside a
    real git command, not before an unapproved one), never lazy-fetching."""
    env = dict(os.environ)
    env["GIT_NO_LAZY_FETCH"] = "1"
    env["GIT_TERMINAL_PROMPT"] = "0"
    if scrub_config:
        for k in list(env):
            if k == "GIT_CONFIG_PARAMETERS" or k.startswith(("GIT_CONFIG_COUNT", "GIT_CONFIG_KEY_",
                                                             "GIT_CONFIG_VALUE_")):
                del env[k]
    return env

def run_hook_git(args, scrub_config=False, timeout=120):
    if not GITBIN:
        return None, "", "no git executable on the PATH"
    cmd = [GITBIN] + SAFE_TAIL + list(args)
    env = hook_env(scrub_config)
    trace(cmd, {})
    try:
        r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
    except Exception as exc:
        return None, "", str(exc)
    return r.returncode, r.stdout, r.stderr

# ---------------------------------------------------------------- identity resolution, in Python
LOST = object()
UNKNOWN = object()   # a value the command sets from an expansion the guard cannot resolve
CLEARED = "\0cleared\0"   # a variable removed by env -i / unset

class Unresolvable(Exception):
    pass

def eff(overlay, k):
    """Effective value of an environment variable for the git command: the
    command's setting, else the hook's own environment. None = unset."""
    if k in overlay:
        v = overlay[k]
        if v is None:
            return UNKNOWN
        if v == CLEARED:
            return None
        return v
    return os.environ.get(k)

def parse_kv(kv):
    k, sep, v = kv.partition("=")
    return k.strip().lower(), (v if sep else None)

def read_cfg_file(path, rundir, home, rgd=None):
    """Entries (key, value) of one config file with its includes, in order."""
    rc, out, err = git_safe(["config", "-z", "--file", path, "--includes", "--get-regexp", READ_RX],
                            cwd=rundir, gitdir=rgd, env=safe_env(home=home))
    if rc == 1 and not out:
        return []
    if rc != 0:
        raise Unresolvable("config file %s could not be read (%s)" % (path, (err or "").strip()[:200]))
    out_entries = []
    for rec in out.split("\0"):
        if not rec:
            continue
        k, nl, v = rec.partition("\n")
        out_entries.append((k.lower(), v if nl else None))
    return out_entries

def read_system(rundir, home, sys_path, rgd=None):
    rc, out, err = git_safe(["config", "-z", "--system", "--includes", "--get-regexp", READ_RX],
                            cwd=rundir, gitdir=rgd, env=safe_env(home=home, system=sys_path or ""))
    if rc == 1 and not out:
        return []
    if rc != 0:
        raise Unresolvable("the system config could not be read (%s)" % (err or "").strip()[:200])
    res = []
    for rec in out.split("\0"):
        if rec:
            k, nl, v = rec.partition("\n")
            res.append((k.lower(), v if nl else None))
    return res

def gitbool(v):
    if v is None:
        return True
    return v.strip().lower() in ("true", "yes", "on", "1")

_REPO = {}
def repo_of(cwd, gitdir):
    """(gitdir, commondir) of the repository a git command run there uses, or
    None when there is none (git itself would fail before committing)."""
    key = (cwd, gitdir)
    if key not in _REPO:
        if cwd is not None and not os.path.isdir(cwd):
            _REPO[key] = None
        else:
            rc, out, err = git_safe(["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"],
                                    cwd=cwd, gitdir=gitdir)
            parts = out.split("\n") if rc == 0 else []
            _REPO[key] = (parts[0], parts[1]) if len(parts) >= 2 and parts[0] and parts[1] else None
    return _REPO[key]

def apply_ops(entries, ops, scope):
    out = list(entries)
    for op in ops:
        if op[1] != scope:
            continue
        if op[0] == "unset":
            out = [e for e in out if e[0] != op[2]]
        elif op[0] == "add":
            out.append((op[2], op[3]))
        else:
            out = [e for e in out if e[0] != op[2]] + [(op[2], op[3])]
    return out

def config_layers(ctx):
    """Every identity-relevant config entry the git command would see, in
    git's order (system, global, local, worktree, command line)."""
    ov = ctx["overlay"]
    cwd, gitdir = ctx["cwd"], ctx["gitdir"]
    home = eff(ov, "HOME")
    for k in ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM", "GIT_DIR",
              "GIT_COMMON_DIR") + CFG_VARS:
        if eff(ov, k) is UNKNOWN:
            raise Unresolvable("%s is set from an expansion the guard cannot resolve" % k)
    if eff(ov, "GIT_COMMON_DIR") is not None:
        raise Unresolvable("GIT_COMMON_DIR is not modelled")
    repo = repo_of(cwd, gitdir)
    # config files are read from inside the repository (so includeIf gitdir: and onbranch: see it),
    # with that repository named by --git-dir; with no usable repository, from / (a broken or
    # half-removed worktree makes every git call run inside it fail)
    rundir, rgd = (cwd if isinstance(cwd, str) and os.path.isdir(cwd) else "/", repo[0]) if repo else ("/", None)
    ops = ctx.get("ops", [])
    entries = []
    # system
    nosys = eff(ov, "GIT_CONFIG_NOSYSTEM")
    if nosys is None or not gitbool(nosys):
        entries += read_system(rundir, home, eff(ov, "GIT_CONFIG_SYSTEM"), rgd)
    entries = apply_ops(entries, ops, "system")
    # global
    gg = eff(ov, "GIT_CONFIG_GLOBAL")
    if gg is not None:
        files = [gg] if gg not in ("", "/dev/null") else []
    else:
        xdg = eff(ov, "XDG_CONFIG_HOME")
        files = []
        if xdg:
            files.append(os.path.join(xdg, "git", "config"))
        elif home:
            files.append(os.path.join(home, ".config", "git", "config"))
        if home:
            files.append(os.path.join(home, ".gitconfig"))
    for f in files:
        if os.path.isfile(f):
            entries += read_cfg_file(f, rundir, home, rgd)
    entries = apply_ops(entries, ops, "global")
    # local and worktree
    if repo is not None:
        local = os.path.join(repo[1], "config")
        le = read_cfg_file(local, rundir, home, rgd) if os.path.isfile(local) else []
        le = apply_ops(le, ops, "local")
        entries += le
        if any(k == "extensions.worktreeconfig" and gitbool(v) for k, v in le):
            wt = os.path.join(repo[0], "config.worktree")
            we = read_cfg_file(wt, rundir, home, rgd) if os.path.isfile(wt) else []
            entries += apply_ops(we, ops, "worktree")
    else:
        entries = apply_ops(entries, ops, "local")
    # command line: GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, then -c / --config-env
    for kv in ctx["cfg"]:
        k, v = parse_kv(kv)
        if k == "include.path" or (k.startswith("includeif.") and k.endswith(".path")):
            if v is None or v == "":
                continue
            if v.startswith("~/") and home:
                p = home + v[1:]
            elif v.startswith("~"):
                raise Unresolvable("include path %s from the command line cannot be resolved" % v)
            else:
                p = v
            if not os.path.isabs(p):
                continue   # git refuses a relative include from the command line
            if os.path.isfile(p):
                entries += read_cfg_file(p, rundir, home, rgd)
            continue
        entries.append((k, v))
    return entries, repo

def last(entries, key):
    v, given = None, False
    for k, val in entries:
        if k == key:
            v, given = val, True
    return v, given

_GUESS = {}
def guessed(part):
    """git's own fallback name or email (no config, no EMAIL), or None when git
    cannot guess one and would refuse to commit."""
    if part not in _GUESS:
        pre = ["-c", "user.name=Guard Probe"] if part == "email" else ["-c", "user.email=probe@guard.example"]
        rc, out, err = git_safe(["var", "GIT_COMMITTER_IDENT"], cwd="/", pre=pre)
        ident = parse_ident(out) if rc == 0 else None
        _GUESS[part] = None if ident is None else (ident[1] if part == "email" else ident[0])
    return _GUESS[part]

def resolve_ident(who, ctx, entries):
    """(name, email) git would use, or None when git would refuse to commit."""
    ov = ctx["overlay"]
    W = who.upper()
    for k in ("GIT_%s_NAME" % W, "GIT_%s_EMAIL" % W, "EMAIL"):
        if eff(ov, k) is UNKNOWN:
            raise Unresolvable("%s is set from an expansion the guard cannot resolve" % k)
    useonly_v, useonly_g = last(entries, "user.useconfigonly")
    useonly = useonly_g and gitbool(useonly_v)
    mail_given = any(last(entries, k)[1] for k in ("user.email", "author.email", "committer.email"))
    name_given = any(last(entries, k)[1] for k in ("user.name", "author.name", "committer.name"))
    email = eff(ov, "GIT_%s_EMAIL" % W)
    if email is None:
        v = last(entries, "%s.email" % who)[0]
        if v:
            email = v
    if email is None:
        if mail_given:
            email = last(entries, "user.email")[0] or ""
        elif useonly:
            return None
        else:
            e = eff(ov, "EMAIL")
            email = e if e else guessed("email")
            if email is None:
                return None
    name = eff(ov, "GIT_%s_NAME" % W)
    if name is None:
        v = last(entries, "%s.name" % who)[0]
        if v:
            name = v
    if name is None:
        if not name_given and useonly:
            return None
        name = last(entries, "user.name")[0] or guessed("name")
        if name is None:
            return None
    return name, email

def read_commit_author(cwd, gitdir, rev):
    rc, out, err = git_safe(["cat-file", "commit", rev], cwd=cwd, gitdir=gitdir)
    if rc != 0:
        return None
    for line in out.split("\n"):
        if not line:
            break
        if line.startswith("author "):
            return parse_ident(line[len("author "):])
    return None

def search_author(cwd, gitdir, pattern):
    """git's --author=<search>: the first matching existing author, after .mailmap."""
    rc, out, err = git_safe(["rev-list", "--all", "-1", "-i", "--author=" + pattern], cwd=cwd, gitdir=gitdir)
    sha = out.strip() if rc == 0 else ""
    if not sha:
        return None
    a = read_commit_author(cwd, gitdir, sha)
    if a is None:
        return None
    rc, out, err = git_safe(["check-mailmap", "%s <%s>" % a], cwd=cwd, gitdir=gitdir)
    m = parse_ident(out.strip() + " 0") if rc == 0 else None
    return m or a

def stated_parts(overlay, cfg, author):
    """Identity values written in the command itself."""
    parts = []
    for k in ID_VARS:
        v = overlay.get(k)
        if v is not None and v != CLEARED:
            parts.append(("email" if k.endswith("EMAIL") else "name", k, v))
    for kv in cfg:
        k, v = parse_kv(kv)
        if k in ID_KEYS and v is not None:
            parts.append(("email" if k.endswith("email") else "name", "-c " + k, v))
    if author:
        a = parse_ident(author + " 0 +0000")
        if a:
            parts.append(("name", "--author", a[0]))
            parts.append(("email", "--author", a[1]))
    return parts

def refuse_unresolved(why, ctx, rl, author):
    msgs = ["git identity guard: %s; the identity this commit would use cannot be checked, so it is refused "
            "(fail closed). Use a literal path (cd /abs/path, git -C /abs/path) and literal identity values, or "
            "split the command." % why]
    for kind, src, v in stated_parts(ctx["overlay"], ctx["cfg"], author):
        p = email_problems(v, rl) if kind == "email" else name_problems(v, rl)
        if p:
            msgs.append("git identity guard: %s from %s refused: %s" % (kind, src, "; ".join(p)))
    return msgs

def all_env_stated(ctx, who_list):
    ov = ctx["overlay"]
    for who in who_list:
        for part in ("NAME", "EMAIL"):
            v = eff(ov, "GIT_%s_%s" % (who.upper(), part))
            if v is None or v is UNKNOWN:
                return False
    return True

def check_command(ctx, rl, author, amend, who_list):
    """Messages for one commit-class command. ctx: dict cwd/gitdir/overlay/cfg/ops."""
    if ctx["cwd"] is LOST or ctx["gitdir"] is LOST:
        if all_env_stated(ctx, who_list) and not amend and not (author and parse_ident(author + " 0 +0000") is None):
            msgs = []
            for who in who_list:
                ov = ctx["overlay"]
                n, e = eff(ov, "GIT_%s_NAME" % who.upper()), eff(ov, "GIT_%s_EMAIL" % who.upper())
                if who == "author" and author:
                    n, e = parse_ident(author + " 0 +0000")
                p = problems(n, e, rl)
                if p:
                    msgs.append(report(who, n, e, p))
            return msgs
        return refuse_unresolved("the working directory or repository of a git command could not be resolved",
                                 ctx, rl, author)
    try:
        entries, repo = config_layers(ctx)
        msgs = []
        for who in who_list:
            ident = None
            if who == "author" and author:
                ident = parse_ident(author + " 0 +0000")
                if ident is None:
                    if repo is None:
                        continue
                    ident = search_author(ctx["cwd"], ctx["gitdir"], author)
                    if ident is None:
                        warn("--author=%s matches no existing author; git will refuse the commit" % author)
                        continue
            elif who == "author" and amend:
                if repo is None:
                    continue
                ident = read_commit_author(ctx["cwd"], ctx["gitdir"], "HEAD")
                if ident is None:
                    raise Unresolvable("the author of HEAD, which --amend keeps, could not be read")
            else:
                ident = resolve_ident(who, ctx, entries)
                if ident is None:
                    continue
            p = problems(ident[0], ident[1], rl)
            if p:
                msgs.append(report(who, ident[0], ident[1], p))
        return msgs
    except Unresolvable as exc:
        return refuse_unresolved(str(exc), ctx, rl, author)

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

def tokens(s, herestrings=None):
    """Words of one cleaned statement; redirection operators and their targets
    dropped. The word of a here-string (<<<) is appended to herestrings."""
    lex = shlex.shlex(s, posix=True, punctuation_chars="<>")
    lex.whitespace_split = True
    raw = list(lex)
    out, skip = [], None
    for t in raw:
        if skip is not None:
            if skip == "<<<" and herestrings is not None:
                herestrings.append(t)
            skip = None
            continue
        if t and all(ch in "<>" for ch in t):
            if t != "<<<" and out and (out[-1].isdigit() or out[-1] == "&"):
                out.pop()
            skip = t  # the next word is a target, a heredoc delimiter or a here-string
            continue
        out.append(t)
    return out

PH = re.compile("\0E([0-9]+)\0")
VARREF = re.compile(r"^\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))$")
VARPART = re.compile(r"\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))")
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
TOPLEVEL = re.compile(r"^\s*git\s+rev-parse\s+--show-toplevel\s*$")
PWDCMD = re.compile(r"^\s*(?:builtin\s+)?pwd(?:\s+-[LP])?\s*$")

class State:
    def __init__(self, cwd):
        self.cwd = cwd
        self.oldpwd = None   # $OLDPWD of the command's shell: unknown at the start
        self.stack = []      # pushd stack
        self.vars = {}       # every simple assignment seen, for $VAR resolution
        self.overlay = {}    # FORWARD variables set by the command (None = unresolved)
        self.ops = []        # config writes earlier in the command: (op, scope, key, value)
        self.aliases = {}    # shell aliases defined earlier in the command
    def copy(self):
        s = State(self.cwd)
        s.oldpwd = self.oldpwd; s.stack = list(self.stack)
        s.vars = dict(self.vars); s.overlay = dict(self.overlay); s.ops = list(self.ops)
        s.aliases = dict(self.aliases)
        return s

def toplevel_of(cwd):
    if cwd is None or cwd is LOST or not os.path.isdir(cwd):
        return None
    rc, out, err = git_safe(["rev-parse", "--show-toplevel"], cwd=cwd)
    out = out.strip()
    return out if rc == 0 and out else None

def var_value(name, st):
    if name in st.vars:
        return st.vars[name]
    if name == "PWD":
        return st.cwd if isinstance(st.cwd, str) else None
    if name == "OLDPWD":
        return st.oldpwd if isinstance(st.oldpwd, str) else None
    if name in os.environ:
        return os.environ[name]
    return None

def resolve_value(v, st):
    """Value of a word, or None when it holds an expansion the guard cannot resolve."""
    m = PH.fullmatch(v)
    if m:
        sp = splitter()
        try:
            body = sp._SUBST[int(m.group(1))]
        except (AttributeError, IndexError, ValueError):
            return None
        if TOPLEVEL.match(body):
            return toplevel_of(st.cwd)
        if PWDCMD.match(body):
            return st.cwd if isinstance(st.cwd, str) else None
        return None
    if PH.search(v) or "`" in v:
        return None
    if "$" not in v:
        return v
    out, pos = [], 0
    for mm in VARPART.finditer(v):
        lit = v[pos:mm.start()]
        if "$" in lit:
            return None
        val = var_value(mm.group(1) or mm.group(2), st)
        if val is None:
            return None
        out.append(lit)
        out.append(val)
        pos = mm.end()
    tail = v[pos:]
    if "$" in tail:
        return None
    return "".join(out) + tail

def assign(st, word, target):
    m = ASSIGN.match(word)
    if not m:
        return
    k, v = m.group(1), resolve_value(m.group(2), st)
    target[k] = v
    if v is not None:
        st.vars[k] = v
    else:
        st.vars.pop(k, None)

def config_env_kvs(get):
    """Config injected through GIT_CONFIG_COUNT/KEY/VALUE or GIT_CONFIG_PARAMETERS, in git's order."""
    out = []
    try:
        n = int(get("GIT_CONFIG_COUNT") or 0)
    except ValueError:
        n = 0
    for i in range(min(n, 1000)):
        k = get("GIT_CONFIG_KEY_%d" % i)
        if k is not None:
            out.append("%s=%s" % (k, get("GIT_CONFIG_VALUE_%d" % i) or ""))
    p = get("GIT_CONFIG_PARAMETERS")
    if p:
        for m in re.finditer(r"'((?:[^'\\]|\\.)*)'(?:='((?:[^'\\]|\\.)*)')?", p):
            k, v = m.group(1), m.group(2)
            out.append(k if v is None and "=" in k else "%s=%s" % (k, v or ""))
    return out

def merged(st, local):
    """(overlay, cfg) in effect for one git command: persistent state plus the
    statement's own assignments."""
    ov = dict(st.overlay)
    for k, v in local.items():
        if k in FORWARD or k in CFG_VARS or k.startswith(("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_")):
            ov[k] = v
    unresolved = [k for k in CFG_VARS if k in local and local[k] is None]
    def get(k):
        if k in local:
            v = local[k]
            return None if v == CLEARED else v
        if k in st.vars:
            return st.vars[k]
        if st.overlay.get(k) == CLEARED:
            return None
        return os.environ.get(k)
    for k in unresolved:
        ov[k] = None
    cfg = config_env_kvs(get)
    return ov, cfg

def join_cwd(base, d, st):
    if d is None:
        return LOST
    if d.startswith("~"):
        home = st.overlay.get("HOME") if st.overlay.get("HOME") not in (None, CLEARED) else os.environ.get("HOME")
        if not home or (d != "~" and not d.startswith("~/")):
            return LOST
        d = home + d[1:]
    if os.path.isabs(d):
        return os.path.normpath(d)
    if base is None or base is LOST:
        return LOST
    return os.path.normpath(os.path.join(base, d))

def stdin_shell(words):
    """True when words run a shell that reads its commands from stdin (no -c, no script file)."""
    if not words or os.path.basename(words[0]) not in STDIN_SHELLS:
        return False
    for x in words[1:]:
        if x == "--":
            return True
        if x == "-c" or not x.startswith("-") or x in ("-o", "+o", "-O", "+O", "--rcfile", "--init-file"):
            return False
    return True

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
            self.run_check({"cwd": st.cwd, "gitdir": None, "overlay": ov, "cfg": cfg, "ops": list(st.ops)},
                           None, False, ("author", "committer"))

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
            here = []
            try:
                body = m.subst_placeholders(m.clean_segment(seg_text))
                words = tokens(body, here)
            except Exception:
                self.conservative(seg_text, st)
                prev_words = None
                continue
            for k in PH.findall(body):
                try:
                    self.analyse(m._SUBST[int(k)], st.copy(), depth + 1)
                except IndexError:
                    pass
            try:
                core = m.strip_wrappers(words, [])
            except Exception:
                core = words
            core = self.unalias(core, st)
            # `printf 'git commit' | sh -s`: literal text piped into a shell that reads stdin
            if sep.strip() in ("|", "|&") and prev_words and stdin_shell(core):
                if os.path.basename(prev_words[0]) in ("echo", "printf"):
                    self.analyse(" ".join(prev_words[1:]).replace("\\n", "\n"), st, depth + 1)
                else:
                    self.conservative(" ".join(prev_words), st)
            # `sh <<< 'git commit'`: a here-string fed to a shell
            if here and stdin_shell(core):
                for h in here:
                    self.analyse(h, st.copy(), depth + 1)
            self.statement(words, st, depth)
            prev_words = core
        for otext, hbody, quoted, stages in heredocs:
            heads = [otext] + list(stages)
            for h in heads:
                try:
                    hw = m.strip_wrappers(tokens(m.subst_placeholders(m.clean_segment(h))), [])
                except Exception:
                    continue
                if stdin_shell(self.unalias(hw, st)):
                    self.analyse(hbody, st.copy(), depth + 1)
                    break

    def unalias(self, w, st):
        """A shell alias at command position, expanded (bash expands one level per word)."""
        seen = set()
        while w and w[0] in st.aliases and w[0] not in seen:
            seen.add(w[0])
            try:
                aw = shlex.split(st.aliases[w[0]])
            except ValueError:
                aw = st.aliases[w[0]].split()
            w = aw + list(w[1:])
        return w

    def set_cwd(self, st, new):
        if new is not st.cwd:
            st.oldpwd = st.cwd
        st.cwd = new

    def statement(self, words, st, depth):
        m = splitter()
        if not words:
            return
        collect, cwd_eff = [], []
        try:
            w = m.strip_wrappers(words, collect, cwd_eff)
        except Exception:
            w = words
        w = self.unalias(w, st)
        local = {}
        for a in collect:
            if a == "-i":
                local = {k: CLEARED for k in FORWARD + CFG_VARS}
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
                if k in FORWARD or k in CFG_VARS:
                    st.overlay[k] = v
                if v is not None and v != CLEARED:
                    st.vars[k] = v
            return
        head = w[0]
        rv = resolve_value(head, st)
        base = os.path.basename(rv) if rv is not None else None
        if base == "alias":
            for x in w[1:]:
                mm = re.match(r"^([A-Za-z_][\w.:+-]*)=(.*)$", x, re.S)
                if mm:
                    st.aliases[mm.group(1)] = mm.group(2)
            return
        if base == "unalias":
            for x in w[1:]:
                st.aliases.pop(x, None)
            return
        if base in DECLARERS:
            for x in w[1:]:
                if ASSIGN.match(x):
                    k = ASSIGN.match(x).group(1)
                    tgt = {}
                    assign(st, x, tgt)
                    if k in FORWARD or k in CFG_VARS:
                        st.overlay[k] = tgt[k]
            return
        if base == "unset":
            for x in w[1:]:
                if x in FORWARD or x in CFG_VARS:
                    st.overlay[x] = CLEARED
                st.vars.pop(x, None)
            return
        if base in ("cd", "pushd"):
            args = [x for x in w[1:] if x not in ("-L", "-P", "-e", "-@", "--")]
            if base == "pushd":
                if not args:
                    if st.stack:
                        top = st.stack.pop()
                        st.stack.append(st.cwd)
                        self.set_cwd(st, top)
                    return
                st.stack.append(st.cwd)
            if not args:
                self.set_cwd(st, join_cwd(st.cwd, "~", st))
            elif args[0] == "-" and base == "cd":
                self.set_cwd(st, st.oldpwd if st.oldpwd is not None else LOST)
            elif args[0].startswith(("+", "-")) and base == "pushd":
                self.set_cwd(st, LOST)
            else:
                self.set_cwd(st, join_cwd(st.cwd, resolve_value(args[0], st), st))
            return
        if base == "popd":
            args = [x for x in w[1:] if x != "-n"]
            if args or not st.stack:
                self.set_cwd(st, LOST)
            elif "-n" in w[1:]:
                st.stack.pop()
            else:
                self.set_cwd(st, st.stack.pop())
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
                        gitdir = LOST
                elif o == "--config-env":
                    gcfg += self.config_env(a, st, local)
                j += 2
                continue
            if o.startswith("--git-dir="):
                gitdir = resolve_value(o.split("=", 1)[1], st)
                if gitdir is None:
                    gitdir = LOST
            elif o.startswith("--config-env="):
                gcfg += self.config_env(o.split("=", 1)[1], st, local)
            elif o in ("--version", "--help", "-h", "--exec-path", "--html-path", "--man-path", "--info-path"):
                return
            j += 1
        ov, cfg = merged(st, local)
        if gitdir is None:
            gd = eff(ov, "GIT_DIR")
            if gd is UNKNOWN:
                gitdir = LOST
            elif gd:
                gitdir = gd
        if isinstance(gitdir, str) and not os.path.isabs(gitdir):
            gitdir = LOST if not isinstance(gcwd, str) else os.path.normpath(os.path.join(gcwd, gitdir))
        bad_cfg = [kv for kv in gcfg if kv is None]
        gcfg = [kv for kv in gcfg if kv is not None]
        ctx = {"cwd": gcwd, "gitdir": gitdir, "overlay": ov, "cfg": cfg + gcfg, "ops": list(st.ops)}
        if bad_cfg:
            ctx["cwd"] = LOST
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
            if alias is LOST or alias.startswith("!"):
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
        if var in local:
            val = local[var]
        elif var in st.vars:
            val = st.vars[var]
        else:
            val = os.environ.get(var)
        if val is None:
            # an unresolvable value of an identity key or an include makes the command unresolvable
            kk = k.strip().lower()
            if kk in ID_KEYS or kk == "include.path" or kk.startswith("includeif."):
                return [None]
            return []
        if val == CLEARED:
            return []
        return ["%s=%s" % (k, val)]

    def config(self, rest, st):
        pos, skip_next, has_file, write, scope = [], False, False, "set", "local"
        args = list(rest)
        if args and args[0] in ("set",):
            args = args[1:]
        elif args and args[0] == "unset":
            args = args[1:]
            write = "unset"
        elif args and args[0] in ("get", "list", "edit", "rename-section", "remove-section"):
            return
        for x in args:
            if skip_next:
                skip_next = False
                continue
            if x in ("-f", "--file", "--blob"):
                has_file = True; skip_next = True; continue
            if x.startswith(("--file=", "--blob=")):
                has_file = True; continue
            if x in ("--global", "--system", "--local", "--worktree"):
                scope = x[2:]; continue
            if x in ("--type", "--default", "--comment", "--value"):
                skip_next = True; continue
            if x in ("--add", "--append"):
                write = "add"; continue
            if x in ("--get", "--get-all", "--get-regexp", "-l", "--list", "-e", "--edit", "--get-urlmatch",
                     "--show-origin", "--show-scope", "--name-only", "--all"):
                write = None
                continue
            if x in ("--unset", "--unset-all"):
                write = "unset"
                continue
            if x.startswith("-"):
                continue
            pos.append(x)
        if has_file or not pos or write is None:
            return
        key = pos[0].lower()
        if key not in ID_KEYS and key != "user.useconfigonly" and not key.startswith("alias."):
            return
        if write == "unset":
            st.ops.append(("unset", scope, key, None))
        elif len(pos) >= 2:
            v = resolve_value(pos[1], st)
            if v is None:
                warn("git config %s is set from an expansion the guard cannot resolve" % key)
                st.ops.append(("set", scope, key, "\0unresolved\0"))
                return
            st.ops.append((write, scope, key, v))

    def alias(self, sub, ctx):
        """Value of alias.<sub> the git command would see, LOST when it cannot be
        resolved, None when there is no such alias."""
        if ctx["cwd"] is LOST or ctx["gitdir"] is LOST:
            return LOST
        try:
            entries, repo = config_layers(ctx)
        except Unresolvable:
            return LOST
        v, given = last(entries, "alias." + sub.lower())
        return v.strip() if given and v and v.strip() else None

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
    an.analyse(cmd, State(cwd if cwd is not None else LOST))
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
        rc, out, err = run_hook_git(["var", var])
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
    """(violations, malformed, error) over the commits of the given revisions."""
    if not GITBIN:
        return None, 0, "no git executable on the PATH"
    rc, out, err = run_hook_git(["log", "-z", "--format=%h%x1f%an%x1f%ae%x1f%cn%x1f%ce"] + revs_args,
                                scrub_config=True)
    if rc != 0:
        return None, 0, (err or "").strip() or "git could not be run"
    bad, malformed = [], 0
    for rec in out.split("\0"):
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

def reftx_candidates(text):
    news = []
    for line in text.splitlines():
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
    return news

def reftx(state):
    """Rules are read only when the update adds a commit no ref reaches yet."""
    text = os.environ.get("GIG_RT_STDIN")
    if text is None:
        text = sys.stdin.read()
    if state != "prepared":
        return 0
    news = reftx_candidates(text)
    if not news:
        return 0
    rc, out, err = run_hook_git(["rev-list", "-n", "1"] + news + ["--not", "--all"], scrub_config=True)
    if rc == 0 and not out.strip():
        return 0
    rl = rules()
    if rl is None:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid; a ref update that adds new "
                         "commits is refused (fail closed)\n" % os.environ["GIT_IDENTITY_RULES"])
        return 4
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
  G=<constitution>/scripts/hooks/guard-git-identity.sh
  printf '#!/bin/sh\\ng=%s\\nif [ -x "$g" ]; then exec "$g" --reference-transaction "$@"; fi\\n[ "$1" = prepared ] && echo "git identity guard: $g not found; this ref update was NOT checked" >&2\\ncat >/dev/null; exit 0\\n' "$G" > .git/hooks/reference-transaction
  printf '#!/bin/sh\\nexec %s --git-hook\\n' "$G" > .git/hooks/pre-commit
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
    if a[0] == "--reference-transaction":
        return reftx(a[1])
    rl = rules()
    if rl is None:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid, refusing (fail closed)\n"
                         % os.environ["GIT_IDENTITY_RULES"])
        return 4
    if a[0] == "--git-hook":
        return githook(rl)
    if a[0] == "--check":
        p = problems(a[1], a[2], rl)
        if p:
            sys.stderr.write(report("given", a[1], a[2], p) + "\n"); return 1
        return 0
    return check_range(a[1], rl)

sys.exit(main())
PY
if [ -n "${RT_STDIN+x}" ]; then
  GIG_RT_STDIN="$RT_STDIN" exec python3 -I -c "$PYCODE" "$HERE" "$@" </dev/null
fi
exec python3 -I -c "$PYCODE" "$HERE" "$@"
