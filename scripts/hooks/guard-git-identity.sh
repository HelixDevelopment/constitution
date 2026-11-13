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
#                           exit 0 allow, exit 2 block (reason on stderr).
#                           Stated-identity model (round 4): a commit-class git
#                           command is allowed only when the command itself states
#                           the author and committer it will use (`-c user.*`,
#                           `-c author.*` / `-c committer.*`, GIT_AUTHOR_* /
#                           GIT_COMMITTER_* assignments, `--author`), every stated
#                           value passes the rules, and the directory it runs in is
#                           a literal existing path (or the unchanged cwd). The
#                           guard never infers an identity from the user's config:
#                           it only reads the config files to make sure no file
#                           author.* / committer.* overrides a stated -c user.*.
#                           Whatever it cannot resolve (an expanded command word,
#                           CDPATH, a directory that does not exist yet, a config
#                           write earlier in the text, an alias, a sourced file, a
#                           wrapper that changes the identity, GIT_* repository
#                           variables...) is refused with the reason. Statements
#                           come from the splitter of guard-destructive-paths.py;
#                           when it cannot be loaded, a commit-class text is
#                           refused. Identity text in a quoted message, echo or
#                           comment is a carrier and never triggers.
#   --git-hook              git pre-commit / pre-merge-commit / commit-msg hook:
#                           checks the identity git would use now (git var).
#   --reference-transaction STATE
#                           git reference-transaction hook (git >= 2.28): in the
#                           "prepared" state, checks the author and committer of
#                           every commit that an update of HEAD, refs/heads/*,
#                           refs/stash or refs/notes/* makes reachable and that no
#                           branch, remote-tracking ref, old value of an updated
#                           ref or the current HEAD reached before. A commit that
#                           first entered the repository under a tag is therefore
#                           checked when it reaches a branch; refs/remotes/* is
#                           exempt (fetched history, documented limit). If the
#                           commit list cannot be computed the update is refused
#                           (exit 3). Updates that add no new commit are decided
#                           in shell without starting python3.
#   --check NAME EMAIL      check one identity.
#   --check-range REVRANGE  scan history (author and committer of each commit).
#   --install-global-hint   print how to set a proper identity and wire the hooks.
#
# Exit codes of the non-PreToolUse modes: 0 accepted, 1 a forbidden identity,
# 3 git failed, a record could not be read or python3 is missing, 4 the rules
# file is unreadable or invalid (fail closed), 64 usage.
# Rules live in forbidden_git_identities.list (override: GIT_IDENTITY_RULES).
# Escape hatch: none.
# Hook-time safety (PreToolUse): the guard runs no command the text names. Its
# only git calls are `git --list-cmds=builtins`, `git --exec-path` and one
# `git config -z --includes --get-regexp` per directory (alias.*, author.*,
# committer.*, tag.gpgSign), all with the git on the hook's own PATH, an environment built
# from scratch, and -c core.fsmonitor=false -c log.showSignature=false
# -c protocol.allow=never -c safe.directory=* -c core.hooksPath=/dev/null after
# every other option. The config read uses the hook's own HOME, XDG_CONFIG_HOME
# and GIT_CONFIG_*; a command that changes any of them is refused before the
# read. An unreadable or invalid config is refused, never read as empty.
# Honest limits: a text scan, a tripwire and not a security boundary. It cannot
# see a commit made by a script run later, a library or another tool. If
# python3 is missing, the PreToolUse mode decides in shell: a payload that names
# git and a commit-class word (or hides ASCII behind a JSON \u escape) exits 2,
# anything else 0 (exit 127 would not block). A payload that is not JSON is
# allowed with a warning.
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
  RT_OLDS=""
  while read -r rt_old rt_new rt_ref; do
    case "${rt_ref:-}" in HEAD|refs/heads/*|refs/stash|refs/notes/*) ;; *) continue ;; esac
    case "${rt_old:-}" in ""|ref:*) ;; *[!0]*) RT_OLDS="$RT_OLDS $rt_old" ;; esac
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
  # A commit is new when no local branch, no remote-tracking ref, HEAD or the
  # old value of an updated ref reaches it (tags, stash and notes do not count,
  # so a commit parked there is checked when it reaches a branch). A failing
  # rev-list falls through to python3, which refuses (exit 3): fail closed.
  RT_HEAD=""
  if git rev-parse -q --verify HEAD >/dev/null 2>&1; then RT_HEAD="HEAD"; fi
  # shellcheck disable=SC2086  # RT_CANDS, RT_OLDS and RT_HEAD are lists of object names
  if RT_NEW="$(GIT_NO_LAZY_FETCH=1 git -c log.showSignature=false rev-list -n 1 $RT_CANDS --not --branches --remotes $RT_OLDS $RT_HEAD 2>/dev/null)" \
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
# appended after every other option of every guard-time git call, so nothing can override them
SAFE_TAIL = ["-c", "core.fsmonitor=false", "-c", "log.showSignature=false", "-c", "protocol.allow=never",
             "-c", "safe.directory=*", "-c", "core.hooksPath=/dev/null"]
NOHOME = "/nonexistent"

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

def git_safe(args, cwd=None, env=None, timeout=10):
    """(rc, stdout, stderr); rc None when git could not be run."""
    if not GITBIN:
        return None, "", "no git executable on the hook PATH"
    cmd = [GITBIN]
    if cwd:
        cmd += ["-C", cwd]
    cmd += SAFE_TAIL + list(args)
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

# ---------------------------------------------------------------- PreToolUse: the stated-identity model
# A commit-class command is accepted only when the identity it commits with is
# STATED in the command itself and the directory it runs in is a plain literal
# path that exists. Nothing the command could change at run time is inferred.
LOST = object()
UNKNOWN = None         # a value the command sets from an expansion the guard cannot resolve
CLEARED = "\0cleared\0"   # a variable removed by env -i / unset / export -n

class Unresolvable(Exception):
    pass

ROLES = ("author", "committer")
PARTS = ("name", "email")
# variables that decide which repository git uses: always refused when set
REPO_VARS = ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_NAMESPACE")
# variables that decide which config files git reads: refused when a file config read is needed
CFGLOC_VARS = ("HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",
               "GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM")
EXEC_VARS = ("PATH", "GIT_EXEC_PATH")
CFG_RX = (r"^(alias\..*|author\.(name|email)|committer\.(name|email)|tag\.gpgsign|merge\.autostash|"
          r"rebase\.autostash|core\.(editor|pager|sshcommand|askpass|fsmonitor|hookspath|gitproxy|"
          r"alternaterefscommand)|sequence\.editor|pager\..*|diff\.external|diff\..*\.(command|textconv)|"
          r"merge\..*\.driver|filter\..*\.(clean|smudge|process)|credential(\..*)?\.helper|"
          r"gpg(\..*)?\.program|gpg\.ssh\.defaultkeycommand|interactive\.difffilter|hook\..*\.command|"
          r"(mergetool|difftool|guitool|browser|man)\..*\.(cmd|path)|(help|instaweb|web)\.browser|"
          r"gc\.recentobjectshook|remote\..*\.(uploadpack|receivepack)|sendemail\.(cccmd|headercmd|tocmd)|"
          r"trailer\..*\.(cmd|command)|uploadpack\.packobjectshook|submodule\..*\.update)$")

def cfgenv_var(k):
    return k in ("GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS") or k.startswith(("GIT_CONFIG_KEY_",
                                                                                "GIT_CONFIG_VALUE_"))

def read_file_config(d):
    """{key: last value} of the keys CFG_RX names (aliases, identities, autostash,
    the programs git may run) in every config file git reads in directory d, with the hook's own HOME/XDG/GIT_CONFIG_*
    (the command is refused before this call when it changes any of them).
    Raises Unresolvable when the config cannot be read: an unreadable or invalid
    config is never read as empty."""
    env = safe_env(home=os.environ.get("HOME") or NOHOME, system="")
    env.pop("GIT_CONFIG_GLOBAL", None)
    for k in ("XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM"):
        if k in os.environ:
            env[k] = os.environ[k]
    rc, out, err = git_safe(["config", "-z", "--show-scope", "--includes", "--get-regexp", CFG_RX], cwd=d, env=env)
    if rc == 1 and not out:
        return {}
    if rc != 0:
        raise Unresolvable("the git config of %s could not be read (%s)" % (d, (err or "git not run").strip()))
    res = {}
    f = out.split("\0")
    if f and f[-1] == "":
        f.pop()
    if len(f) % 2:
        raise Unresolvable("the git config of %s could not be read (an unexpected listing)" % d)
    for scope, rec in zip(f[0::2], f[1::2]):
        if scope == "command":
            continue  # the guard's own -c safety values (SAFE_TAIL), not the repository's config
        k, _, v = rec.partition("\n")
        res[k.lower()] = v
    return res

_BUILTINS = []
EMBEDDED_BUILTINS = set((
    "add am annotate apply archive backfill bisect blame branch bugreport bundle cat-file check-attr "
    "check-ignore check-mailmap check-ref-format checkout checkout--worker checkout-index cherry cherry-pick "
    "clean clone column commit commit-graph commit-tree config count-objects credential credential-cache "
    "credential-cache--daemon credential-store describe diagnose diff diff-files diff-index diff-pairs "
    "diff-tree difftool fast-export fast-import fetch fetch-pack fmt-merge-msg for-each-ref for-each-repo "
    "format-patch fsck fsck-objects fsmonitor--daemon gc get-tar-commit-id grep hash-object help hook "
    "index-pack init init-db interpret-trailers last-modified log ls-files ls-remote ls-tree mailinfo "
    "mailsplit maintenance merge merge-base merge-file merge-index merge-ours merge-recursive "
    "merge-recursive-ours merge-recursive-theirs merge-subtree merge-tree mktag mktree multi-pack-index mv "
    "name-rev notes pack-objects pack-redundant pack-refs patch-id pickaxe prune prune-packed pull push "
    "range-diff read-tree rebase receive-pack reflog refs remote remote-ext remote-fd repack replace replay "
    "repo rerere reset restore rev-list rev-parse revert rm send-pack shortlog show show-branch show-index "
    "show-ref sparse-checkout stage stash status stripspace submodule--helper switch symbolic-ref tag "
    "unpack-file unpack-objects update-index update-ref update-server-info upload-archive "
    "upload-archive--writer upload-pack var verify-commit verify-pack verify-tag version whatchanged "
    "worktree write-tree").split())

def builtins():
    """Builtin subcommands of the hook's git (an alias can never shadow one)."""
    if not _BUILTINS:
        rc, out, err = git_safe(["--list-cmds=builtins"])
        names = set(out.split()) if rc == 0 else set()
        _BUILTINS.append(names if "commit" in names else EMBEDDED_BUILTINS)
    return _BUILTINS[0]

_EXECPATH = []
def external_exists(sub):
    """True when git would run an external git-<sub> (hook PATH or git's exec-path)."""
    if not _EXECPATH:
        rc, out, err = git_safe(["--exec-path"])
        _EXECPATH.append(out.strip() if rc == 0 else "")
    dirs = [d for d in os.environ.get("PATH", "").split(os.pathsep) if os.path.isabs(d)]
    if _EXECPATH[0]:
        dirs.insert(0, _EXECPATH[0])
    for d in dirs:
        p = os.path.join(d, "git-" + sub)
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return True
    return False

AUTHOR_FORM = re.compile(r"^(.*?)\s*<([^<>]*)>\s*$", re.S)

def pfix(who):
    if who == ("committer",):
        a = ('git -c committer.name="<your real name>" -c committer.email="<your real address>" <command>, or '
             'GIT_COMMITTER_NAME="<your real name>" GIT_COMMITTER_EMAIL="<your real address>" git <command>')
    else:
        a = ('git -c user.name="<your real name>" -c user.email="<your real address>" <command>, or '
             'GIT_AUTHOR_NAME="<your real name>" GIT_AUTHOR_EMAIL="<your real address>" '
             'GIT_COMMITTER_NAME="<your real name>" GIT_COMMITTER_EMAIL="<your real address>" git <command>')
    return ("Fix: state the identity in the command itself, with literal values, and run it in a literal "
            "existing directory (cd /abs/path, or git -C /abs/path): %s. Use the real name and address of the "
            "person the commit belongs to: read them with `git config user.name` and `git config user.email` "
            "(or ask the operator); never invent an identity and never commit as a placeholder. For git tag "
            "the tagger is the committer identity." % a)

def check_invocation(inv, who, rl):
    """Refusal messages for one commit-class git invocation (empty: accepted)."""
    if inv["refuse"]:
        return ["git identity guard: %s; refused (fail closed)." % r for r in inv["refuse"]]
    msgs = []
    cmdcfg = {}
    for k, v in inv["cfg"]:
        cmdcfg[k] = v
    filecfg = []
    noun = "tag" if inv.get("tag") else "commit"
    for role in who:
        label = "tagger (committer)" if inv.get("tag") and role == "committer" else role
        for part in PARTS:
            var = "GIT_%s_%s" % (role.upper(), part.upper())
            val = src = None
            if role == "author" and inv["author"] is not None:
                val = inv["author"][0 if part == "name" else 1]
                src = "--author"
            else:
                kind, v = env_source(inv, var)
                if kind == "unknown":
                    msgs.append("git identity guard: %s %s: %s is set from an expansion the guard cannot resolve; "
                                "refused." % (label, part, var))
                    continue
                if kind == "hook":
                    msgs.append("git identity guard: %s %s: %s is set in the hook environment, not stated in the "
                                "command, and overrides every -c value; refused. State %s=... in the command."
                                % (label, part, var, var))
                    continue
                if kind == "stated":
                    val, src = v, var
                elif "%s.%s" % (role, part) in cmdcfg:
                    val, src = cmdcfg["%s.%s" % (role, part)], "-c %s.%s" % (role, part)
                elif "user.%s" % part in cmdcfg:
                    try:
                        if not filecfg:
                            filecfg.append(file_config(inv))
                    except Unresolvable as exc:
                        msgs.append("git identity guard: %s %s: -c user.%s gives way to a %s.%s value in the "
                                    "config files, which cannot be checked: %s; refused. State -c %s.%s=... or "
                                    "%s=... instead." % (role, part, part, role, part, exc, role, part, var))
                        continue
                    if "%s.%s" % (role, part) in filecfg[0]:
                        msgs.append("git identity guard: %s %s: a config file sets %s.%s, which overrides -c "
                                    "user.%s; refused. State -c %s.%s=... or %s=... in the command."
                                    % (role, part, role, part, part, role, part, var))
                        continue
                    val, src = cmdcfg["user.%s" % part], "-c user.%s" % part
                else:
                    msgs.append("git identity guard: the %s %s of this %s is not stated in the command; "
                                "refused." % (label, part, noun))
                    continue
            if val is None:
                msgs.append("git identity guard: %s %s from %s cannot be resolved; refused." % (label, part, src))
                continue
            p = name_problems(val, rl) if part == "name" else email_problems(val, rl)
            if p:
                msgs.append("git identity guard: %s %s '%s' (from %s) refused: %s" % (label, part, val, src,
                                                                                       "; ".join(p)))
    if msgs:
        if inv.get("why"):
            msgs.append("git identity guard: the guard reads this git %s as one that commits because %s; "
                        "put --end-of-options before such a word" % (inv.get("sub", "command"), inv["why"]))
        if inv.get("capwhy"):
            msgs.append("git identity guard: this git %s is checked for %s because %s"
                        % (inv.get("sub", "command"), " and ".join(who), inv["capwhy"]))
        msgs.append(pfix(who))
    return msgs

def env_source(inv, var):
    env = inv["env"]
    if var in env:
        v = env[var]
        if v is UNKNOWN:
            return "unknown", None
        if v == CLEARED:
            return "unset", None
        return "stated", v
    if inv["cleared"]:
        return "unset", None
    if var in os.environ:
        return "hook", os.environ[var]
    return "unset", None

def file_config(inv):
    if inv["cfgblock"]:
        raise Unresolvable(inv["cfgblock"][0])
    return read_file_config(inv["dir"])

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

SPLITMARK = "\x06"

def mark_split(s):
    """s with SPLITMARK before every unquoted $, command-substitution placeholder,
    glob or brace character (a word that may become several words or an option)."""
    out, i, n, sq, dq = [], 0, len(s), False, False
    while i < n:
        c = s[i]
        if c == "\\" and not sq and i + 1 < n:
            out.append(s[i:i + 2])
            i += 2
            continue
        if sq:
            if c == "'":
                sq = False
        elif dq:
            if c == '"':
                dq = False
        elif c == "'":
            sq = True
        elif c == '"':
            dq = True
        elif c in "$*?[{`" or c == "\0":
            out.append(SPLITMARK)
        out.append(c)
        i += 1
    return "".join(out)

def split_flags(body, words):
    """For each word of tokens(body): True when bash may split it, glob it or turn
    it into an option (an unquoted expansion, or an unquoted glob or brace at its
    start). All True when the marked text does not split the same way."""
    try:
        mw = tokens(mark_split(body))
    except ValueError:
        return [True] * len(words)
    if len(mw) != len(words):
        return [True] * len(words)
    return [x.startswith(SPLITMARK) or (SPLITMARK + "$") in x or (SPLITMARK + "\0") in x
            or (SPLITMARK + "`") in x for x in mw]

PH = re.compile("\0E([0-9]+)\0")
VARPART = re.compile(r"\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))")
ASSIGN = re.compile(r"^([A-Za-z_]\w*)\+?=(.*)$", re.S)
DECLARERS = {"export", "declare", "typeset", "local", "readonly"}
COMMIT_SUBS = {"commit", "merge", "cherry-pick", "revert", "am", "rebase", "pull", "commit-tree", "tag",
               "stash", "notes", "replay", "fast-import"}
# words that name a git command which may write a commit or a tag object (shape checks only)
COMMIT_WORDS = COMMIT_SUBS | {"hash-object", "mktag", "replace"}
# builtins that change neither the config git reads nor HEAD's branch (anything else taints, see below)
SAFE_GIT = {"add", "status", "log", "diff", "show", "rev-parse", "ls-files", "grep", "blame", "describe",
            "shortlog", "cat-file", "ls-tree", "rev-list", "show-ref", "for-each-ref", "merge-base", "version",
            "help", "var", "reflog", "diff-tree", "diff-index", "diff-files", "name-rev", "check-ignore",
            "check-attr", "check-mailmap", "count-objects", "push", "fetch", "rm", "mv", "restore", "reset",
            "ls-remote", "range-diff", "whatchanged", "format-patch", "apply", "update-index", "hash-object",
            "write-tree", "mktree", "stripspace", "interpret-trailers", "verify-commit", "verify-tag", "fsck",
            "gc", "prune", "repack", "pack-refs", "update-ref", "symbolic-ref", "branch", "bundle", "archive",
            "show-branch", "cherry", "patch-id", "column", "fast-export", "clean", "sparse-checkout",
            "commit-graph", "multi-pack-index", "maintenance", "rerere", "credential", "bugreport",
            "diagnose", "last-modified", "pickaxe", "annotate", "stage", "mailinfo", "mailsplit",
            "fmt-merge-msg", "merge-file", "merge-tree", "get-tar-commit-id", "show-index", "unpack-file",
            "verify-pack", "notes"} | COMMIT_SUBS
# BEGIN GIT OPTION TABLE
# generated by scripts/hooks/git_option_table.py --write from: git version 2.53.0
# n = no value, r = a required value (the next word when not written --x=v / -xv),
# o = an optional value written in the same word only, l = the next word when there is one
GIT_OPT_VERSION = 'git version 2.53.0'
GIT_OPTS = {
    'commit': {
        "long": {'ahead-behind': 'n', 'all': 'n', 'allow-empty': 'n', 'allow-empty-message': 'n', 'amend': 'n', 'author': 'r', 'branch': 'n', 'cleanup': 'r', 'date': 'r', 'dry-run': 'n', 'edit': 'n', 'file': 'r', 'fixup': 'r', 'gpg-sign': 'o', 'include': 'n', 'inter-hunk-context': 'r', 'interactive': 'n', 'long': 'n', 'message': 'r', 'no-ahead-behind': 'n', 'no-all': 'n', 'no-allow-empty': 'n', 'no-allow-empty-message': 'n', 'no-amend': 'n', 'no-author': 'n', 'no-branch': 'n', 'no-cleanup': 'n', 'no-date': 'n', 'no-dry-run': 'n', 'no-edit': 'n', 'no-file': 'n', 'no-fixup': 'n', 'no-gpg-sign': 'n', 'no-include': 'n', 'no-interactive': 'n', 'no-long': 'n', 'no-message': 'n', 'no-null': 'n', 'no-only': 'n', 'no-patch': 'n', 'no-pathspec-file-nul': 'n', 'no-pathspec-from-file': 'n', 'no-porcelain': 'n', 'no-post-rewrite': 'n', 'no-quiet': 'n', 'no-reedit-message': 'n', 'no-reset-author': 'n', 'no-reuse-message': 'n', 'no-short': 'n', 'no-signoff': 'n', 'no-squash': 'n', 'no-status': 'n', 'no-template': 'n', 'no-untracked-files': 'n', 'no-verbose': 'n', 'no-verify': 'n', 'null': 'n', 'only': 'n', 'patch': 'n', 'pathspec-file-nul': 'n', 'pathspec-from-file': 'r', 'porcelain': 'n', 'post-rewrite': 'n', 'quiet': 'n', 'reedit-message': 'r', 'reset-author': 'n', 'reuse-message': 'r', 'short': 'n', 'signoff': 'n', 'squash': 'r', 'status': 'n', 'template': 'r', 'trailer': 'r', 'unified': 'r', 'untracked-files': 'o', 'verbose': 'n', 'verify': 'n'},
        "short": {'C': ('r', 'reuse-message'), 'F': ('r', 'file'), 'S': ('o', 'gpg-sign'), 'U': ('r', 'unified'), 'a': ('n', 'all'), 'c': ('r', 'reedit-message'), 'e': ('n', 'edit'), 'i': ('n', 'include'), 'm': ('r', 'message'), 'n': ('n', 'no-verify'), 'o': ('n', 'only'), 'p': ('n', 'patch'), 'q': ('n', 'quiet'), 's': ('n', 'signoff'), 't': ('r', 'template'), 'u': ('o', 'untracked-files'), 'v': ('n', 'verbose'), 'z': ('n', 'null')}},
    'merge': {
        "long": {'abort': 'n', 'allow-unrelated-histories': 'n', 'autostash': 'n', 'cleanup': 'r', 'commit': 'n', 'compact-summary': 'n', 'continue': 'n', 'edit': 'n', 'ff': 'n', 'ff-only': 'n', 'file': 'r', 'gpg-sign': 'o', 'into-name': 'r', 'log': 'o', 'message': 'r', 'no-abort': 'n', 'no-allow-unrelated-histories': 'n', 'no-autostash': 'n', 'no-cleanup': 'n', 'no-commit': 'n', 'no-compact-summary': 'n', 'no-continue': 'n', 'no-edit': 'n', 'no-ff': 'n', 'no-gpg-sign': 'n', 'no-into-name': 'n', 'no-log': 'n', 'no-message': 'n', 'no-overwrite-ignore': 'n', 'no-progress': 'n', 'no-quiet': 'n', 'no-quit': 'n', 'no-rerere-autoupdate': 'n', 'no-signoff': 'n', 'no-squash': 'n', 'no-stat': 'n', 'no-strategy': 'n', 'no-strategy-option': 'n', 'no-summary': 'n', 'no-verbose': 'n', 'no-verify': 'n', 'no-verify-signatures': 'n', 'overwrite-ignore': 'n', 'progress': 'n', 'quiet': 'n', 'quit': 'n', 'rerere-autoupdate': 'n', 'signoff': 'n', 'squash': 'n', 'stat': 'n', 'strategy': 'r', 'strategy-option': 'r', 'summary': 'n', 'verbose': 'n', 'verify': 'n', 'verify-signatures': 'n'},
        "short": {'F': ('r', 'file'), 'S': ('o', 'gpg-sign'), 'X': ('r', 'strategy-option'), 'e': ('n', 'edit'), 'm': ('r', 'message'), 'n': ('n', '-n'), 'q': ('n', 'quiet'), 's': ('r', 'strategy'), 'v': ('n', 'verbose')}},
    'cherry-pick': {
        "long": {'abort': 'n', 'allow-empty': 'n', 'allow-empty-message': 'n', 'cleanup': 'r', 'commit': 'n', 'continue': 'n', 'edit': 'n', 'empty': 'r', 'ff': 'n', 'gpg-sign': 'o', 'keep-redundant-commits': 'n', 'mainline': 'r', 'no-allow-empty': 'n', 'no-allow-empty-message': 'n', 'no-cleanup': 'n', 'no-commit': 'n', 'no-edit': 'n', 'no-ff': 'n', 'no-gpg-sign': 'n', 'no-keep-redundant-commits': 'n', 'no-mainline': 'n', 'no-rerere-autoupdate': 'n', 'no-signoff': 'n', 'no-strategy': 'n', 'no-strategy-option': 'n', 'quit': 'n', 'rerere-autoupdate': 'n', 'signoff': 'n', 'skip': 'n', 'strategy': 'r', 'strategy-option': 'r'},
        "short": {'S': ('o', 'gpg-sign'), 'X': ('r', 'strategy-option'), 'e': ('n', 'edit'), 'm': ('r', 'mainline'), 'n': ('n', 'no-commit'), 's': ('n', 'signoff'), 'x': ('n', '-x')}},
    'revert': {
        "long": {'abort': 'n', 'cleanup': 'r', 'commit': 'n', 'continue': 'n', 'edit': 'n', 'gpg-sign': 'o', 'mainline': 'r', 'no-cleanup': 'n', 'no-commit': 'n', 'no-edit': 'n', 'no-gpg-sign': 'n', 'no-mainline': 'n', 'no-reference': 'n', 'no-rerere-autoupdate': 'n', 'no-signoff': 'n', 'no-strategy': 'n', 'no-strategy-option': 'n', 'quit': 'n', 'reference': 'n', 'rerere-autoupdate': 'n', 'signoff': 'n', 'skip': 'n', 'strategy': 'r', 'strategy-option': 'r'},
        "short": {'S': ('o', 'gpg-sign'), 'X': ('r', 'strategy-option'), 'e': ('n', 'edit'), 'm': ('r', 'mainline'), 'n': ('n', 'no-commit'), 's': ('n', 'signoff')}},
    'rebase': {
        "long": {'abort': 'n', 'allow-empty-message': 'n', 'apply': 'n', 'autosquash': 'n', 'autostash': 'n', 'committer-date-is-author-date': 'n', 'continue': 'n', 'edit-todo': 'n', 'empty': 'r', 'exec': 'r', 'ff': 'n', 'force-rebase': 'n', 'fork-point': 'n', 'gpg-sign': 'o', 'ignore-date': 'n', 'ignore-whitespace': 'n', 'interactive': 'n', 'keep-base': 'n', 'keep-empty': 'n', 'merge': 'n', 'no-allow-empty-message': 'n', 'no-autosquash': 'n', 'no-autostash': 'n', 'no-committer-date-is-author-date': 'n', 'no-exec': 'n', 'no-ff': 'n', 'no-force-rebase': 'n', 'no-fork-point': 'n', 'no-gpg-sign': 'n', 'no-ignore-date': 'n', 'no-ignore-whitespace': 'n', 'no-keep-base': 'n', 'no-keep-empty': 'n', 'no-onto': 'n', 'no-preserve-merges': 'n', 'no-quiet': 'n', 'no-reapply-cherry-picks': 'n', 'no-rebase-merges': 'n', 'no-rerere-autoupdate': 'n', 'no-reschedule-failed-exec': 'n', 'no-reset-author-date': 'n', 'no-root': 'n', 'no-signoff': 'n', 'no-stat': 'n', 'no-strategy': 'n', 'no-strategy-option': 'n', 'no-update-refs': 'n', 'no-verbose': 'n', 'no-verify': 'n', 'no-whitespace': 'n', 'onto': 'r', 'preserve-merges': 'n', 'quiet': 'n', 'quit': 'n', 'reapply-cherry-picks': 'n', 'rebase-merges': 'o', 'rerere-autoupdate': 'n', 'reschedule-failed-exec': 'n', 'reset-author-date': 'n', 'root': 'n', 'show-current-patch': 'n', 'signoff': 'n', 'skip': 'n', 'stat': 'n', 'strategy': 'r', 'strategy-option': 'r', 'update-refs': 'n', 'verbose': 'n', 'verify': 'n', 'whitespace': 'r'},
        "short": {'C': ('r', '-C'), 'S': ('o', 'gpg-sign'), 'X': ('r', 'strategy-option'), 'f': ('n', 'force-rebase'), 'i': ('n', 'interactive'), 'm': ('n', 'merge'), 'n': ('n', 'no-stat'), 'q': ('n', 'quiet'), 'r': ('o', 'rebase-merges'), 's': ('r', 'strategy'), 'v': ('n', 'verbose'), 'x': ('r', 'exec')}},
    'am': {
        "long": {'3way': 'n', 'abort': 'n', 'allow-empty': 'n', 'binary': 'n', 'committer-date-is-author-date': 'n', 'continue': 'n', 'directory': 'r', 'empty': 'r', 'exclude': 'r', 'gpg-sign': 'o', 'ignore-date': 'n', 'ignore-space-change': 'n', 'ignore-whitespace': 'n', 'include': 'r', 'interactive': 'n', 'keep': 'n', 'keep-cr': 'n', 'keep-non-patch': 'n', 'message-id': 'n', 'no-3way': 'n', 'no-binary': 'n', 'no-committer-date-is-author-date': 'n', 'no-directory': 'n', 'no-exclude': 'n', 'no-gpg-sign': 'n', 'no-ignore-date': 'n', 'no-ignore-space-change': 'n', 'no-ignore-whitespace': 'n', 'no-include': 'n', 'no-interactive': 'n', 'no-keep': 'n', 'no-keep-cr': 'n', 'no-keep-non-patch': 'n', 'no-message-id': 'n', 'no-patch-format': 'n', 'no-quiet': 'n', 'no-rebasing': 'n', 'no-reject': 'n', 'no-rerere-autoupdate': 'n', 'no-resolvemsg': 'n', 'no-scissors': 'n', 'no-signoff': 'n', 'no-utf8': 'n', 'no-verify': 'n', 'no-whitespace': 'n', 'patch-format': 'r', 'quiet': 'n', 'quit': 'n', 'quoted-cr': 'r', 'rebasing': 'n', 'reject': 'n', 'rerere-autoupdate': 'n', 'resolved': 'n', 'resolvemsg': 'r', 'retry': 'n', 'scissors': 'n', 'show-current-patch': 'o', 'signoff': 'n', 'skip': 'n', 'utf8': 'n', 'verify': 'n', 'whitespace': 'r'},
        "short": {'3': ('n', '3way'), 'C': ('r', '-C'), 'S': ('o', 'gpg-sign'), 'c': ('n', 'scissors'), 'i': ('n', 'interactive'), 'k': ('n', 'keep'), 'm': ('n', 'message-id'), 'n': ('n', 'no-verify'), 'p': ('r', '-p'), 'q': ('n', 'quiet'), 'r': ('n', 'resolved'), 's': ('n', 'signoff'), 'u': ('n', 'utf8')}},
    'pull': {
        "long": {'all': 'n', 'allow-unrelated-histories': 'n', 'append': 'n', 'autostash': 'n', 'cleanup': 'r', 'commit': 'n', 'compact-summary': 'n', 'deepen': 'r', 'depth': 'r', 'dry-run': 'n', 'edit': 'n', 'ff': 'n', 'ff-only': 'n', 'force': 'n', 'gpg-sign': 'o', 'ipv4': 'n', 'ipv6': 'n', 'jobs': 'o', 'keep': 'n', 'log': 'o', 'negotiation-tip': 'r', 'no-all': 'n', 'no-allow-unrelated-histories': 'n', 'no-append': 'n', 'no-autostash': 'n', 'no-cleanup': 'n', 'no-commit': 'n', 'no-compact-summary': 'n', 'no-deepen': 'n', 'no-depth': 'n', 'no-dry-run': 'n', 'no-edit': 'n', 'no-ff': 'n', 'no-force': 'n', 'no-gpg-sign': 'n', 'no-ipv4': 'n', 'no-ipv6': 'n', 'no-jobs': 'n', 'no-keep': 'n', 'no-log': 'n', 'no-negotiation-tip': 'n', 'no-progress': 'n', 'no-prune': 'n', 'no-quiet': 'n', 'no-rebase': 'n', 'no-recurse-submodules': 'n', 'no-server-option': 'n', 'no-set-upstream': 'n', 'no-shallow-exclude': 'n', 'no-shallow-since': 'n', 'no-show-forced-updates': 'n', 'no-signoff': 'n', 'no-squash': 'n', 'no-stat': 'n', 'no-strategy': 'n', 'no-strategy-option': 'n', 'no-summary': 'n', 'no-tags': 'n', 'no-update-shallow': 'n', 'no-upload-pack': 'n', 'no-verbose': 'n', 'no-verify': 'n', 'no-verify-signatures': 'n', 'progress': 'n', 'prune': 'n', 'quiet': 'n', 'rebase': 'o', 'recurse-submodules': 'o', 'refmap': 'r', 'server-option': 'r', 'set-upstream': 'n', 'shallow-exclude': 'r', 'shallow-since': 'r', 'show-forced-updates': 'n', 'signoff': 'o', 'squash': 'n', 'stat': 'n', 'strategy': 'r', 'strategy-option': 'r', 'summary': 'n', 'tags': 'n', 'unshallow': 'n', 'update-shallow': 'n', 'upload-pack': 'r', 'verbose': 'n', 'verify': 'n', 'verify-signatures': 'n'},
        "short": {'4': ('n', 'ipv4'), '6': ('n', 'ipv6'), 'S': ('o', 'gpg-sign'), 'X': ('r', 'strategy-option'), 'a': ('n', 'append'), 'f': ('n', 'force'), 'j': ('o', 'jobs'), 'k': ('n', 'keep'), 'n': ('n', '-n'), 'o': ('r', 'server-option'), 'p': ('n', 'prune'), 'q': ('n', 'quiet'), 'r': ('o', 'rebase'), 's': ('r', 'strategy'), 't': ('n', 'tags'), 'v': ('n', 'verbose')}},
    'tag': {
        "long": {'annotate': 'n', 'cleanup': 'r', 'color': 'o', 'column': 'o', 'contains': 'l', 'create-reflog': 'n', 'delete': 'n', 'edit': 'n', 'file': 'r', 'force': 'n', 'format': 'r', 'ignore-case': 'n', 'list': 'n', 'local-user': 'r', 'merged': 'l', 'message': 'r', 'no-annotate': 'n', 'no-cleanup': 'n', 'no-color': 'n', 'no-column': 'n', 'no-contains': 'l', 'no-create-reflog': 'n', 'no-edit': 'n', 'no-file': 'n', 'no-force': 'n', 'no-format': 'n', 'no-ignore-case': 'n', 'no-local-user': 'n', 'no-merged': 'l', 'no-omit-empty': 'n', 'no-points-at': 'n', 'no-sign': 'n', 'no-sort': 'n', 'omit-empty': 'n', 'points-at': 'r', 'sign': 'n', 'sort': 'r', 'trailer': 'r', 'verify': 'n', 'with': 'n', 'without': 'n'},
        "short": {'F': ('r', 'file'), 'a': ('n', 'annotate'), 'd': ('n', 'delete'), 'e': ('n', 'edit'), 'f': ('n', 'force'), 'i': ('n', 'ignore-case'), 'l': ('n', 'list'), 'm': ('r', 'message'), 'n': ('o', '-n'), 's': ('n', 'sign'), 'u': ('r', 'local-user'), 'v': ('n', 'verify')}},
}
# END GIT OPTION TABLE
# BEGIN GIT CAPABILITY TABLE
# generated by scripts/hooks/git_capability_table.py --write from docs/qa/git_identity_guard/round6/ground_truth.jsonl (git version 2.53.0)
# () = writes no commit or tag object; (roles) = the identity roles its new objects take from the
# environment; 'refuse' = a new object carries an identity the guard cannot check
GIT_CAP_VERSION = 'git version 2.53.0'
GIT_CAPS = {
    'add': {'*': ()},
    'am': {'abort': (), 'apply': ('committer',), 'continue': ('committer',), 'help': (), 'quit': (), 'show-current-patch': (), 'skip': ('committer',)},
    'annotate': {'*': ()},
    'apply': {'*': ()},
    'archive': {'*': ()},
    'bisect': {'other': (), 'run': ()},
    'blame': {'*': ()},
    'branch': {'*': ()},
    'bugreport': {'*': ()},
    'bundle': {'*': ()},
    'cat-file': {'*': ()},
    'check-attr': {'*': ()},
    'check-ignore': {'*': ()},
    'check-mailmap': {'*': ()},
    'check-ref-format': {'*': ()},
    'checkout': {'*': ()},
    'checkout-index': {'*': ()},
    'cherry': {'*': ()},
    'cherry-pick': {'abort': (), 'continue': ('committer',), 'help': (), 'no-commit': (), 'pick': ('committer',), 'quit': (), 'skip': ('committer',)},
    'clean': {'*': ()},
    'clone': {'*': ()},
    'column': {'*': ()},
    'commit': {'carry': ('committer',), 'create': ('author', 'committer'), 'dry-run': (), 'help': ()},
    'commit-graph': {'*': ()},
    'commit-tree': {'*': ('author', 'committer')},
    'count-objects': {'*': ()},
    'describe': {'*': ()},
    'diagnose': {'*': ()},
    'diff': {'*': ()},
    'diff-files': {'*': ()},
    'diff-index': {'*': ()},
    'diff-tree': {'*': ()},
    'fast-export': {'*': ()},
    'fast-import': {'*': 'refuse'},
    'fetch': {'*': ()},
    'fmt-merge-msg': {'*': ()},
    'for-each-ref': {'*': ()},
    'format-patch': {'*': ()},
    'fsck': {'*': ()},
    'fsck-objects': {'*': ()},
    'gc': {'*': ()},
    'grep': {'*': ()},
    'hash-object': {'help': (), 'read': (), 'write': (), 'write-commit': 'refuse', 'write-tag': 'refuse'},
    'help': {'*': ()},
    'init': {'*': ()},
    'init-db': {'*': ()},
    'interpret-trailers': {'*': ()},
    'log': {'*': ()},
    'ls-files': {'*': ()},
    'ls-remote': {'*': ()},
    'ls-tree': {'*': ()},
    'mailinfo': {'*': ()},
    'mailsplit': {'*': ()},
    'maintenance': {'*': ()},
    'merge': {'abort': (), 'continue': ('author', 'committer'), 'ff-only': (), 'ff-only+autostash': ('author', 'committer'), 'help': (), 'merge': ('author', 'committer'), 'merge+autostash': ('author', 'committer'), 'no-commit': (), 'quit': ()},
    'merge-base': {'*': ()},
    'merge-file': {'*': ()},
    'merge-tree': {'*': ()},
    'mktag': {'*': 'refuse'},
    'mktree': {'*': ()},
    'multi-pack-index': {'*': ()},
    'mv': {'*': ()},
    'name-rev': {'*': ()},
    'notes': {'add': ('author', 'committer'), 'append': ('author', 'committer'), 'copy': ('author', 'committer'), 'edit': ('author', 'committer'), 'get-ref': (), 'help': (), 'list': (), 'merge': ('author', 'committer'), 'prune': ('author', 'committer'), 'prune-dry': (), 'remove': ('author', 'committer'), 'show': ()},
    'pack-refs': {'*': ()},
    'patch-id': {'*': ()},
    'prune': {'*': ()},
    'prune-packed': {'*': ()},
    'pull': {'ff-only': (), 'ff-only+autostash': ('author', 'committer'), 'help': (), 'merge': ('author', 'committer'), 'merge+autostash': ('author', 'committer'), 'no-commit': (), 'rebase': ('committer',), 'rebase+autostash': ('author', 'committer')},
    'push': {'*': ()},
    'range-diff': {'*': ()},
    'read-tree': {'*': ()},
    'rebase': {'abort': (), 'continue': ('committer',), 'edit-todo': (), 'help': (), 'quit': (), 'rebase': ('committer',), 'rebase+autostash': ('author', 'committer'), 'root': ('author', 'committer'), 'root+autostash': ('author', 'committer'), 'show-current-patch': (), 'skip': ('committer',)},
    'reflog': {'*': ()},
    'remote': {'*': ()},
    'repack': {'*': ()},
    'replace': {'convert': (), 'delete': (), 'edit': 'refuse', 'graft': (), 'help': (), 'list': (), 'object': ()},
    'replay': {'*': ('committer',)},
    'rerere': {'*': ()},
    'reset': {'*': ()},
    'restore': {'*': ()},
    'rev-list': {'*': ()},
    'rev-parse': {'*': ()},
    'revert': {'abort': (), 'continue': ('author', 'committer'), 'help': (), 'no-commit': (), 'pick': ('author', 'committer'), 'quit': (), 'skip': ('author', 'committer')},
    'rm': {'*': ()},
    'shortlog': {'*': ()},
    'show': {'*': ()},
    'show-branch': {'*': ()},
    'show-index': {'*': ()},
    'show-ref': {'*': ()},
    'sparse-checkout': {'*': ()},
    'stage': {'*': ()},
    'stash': {'apply': (), 'branch': (), 'clear': (), 'create': ('author', 'committer'), 'drop': (), 'export': (), 'help': (), 'import': (), 'list': (), 'pop': (), 'push': ('author', 'committer'), 'show': (), 'store': ()},
    'status': {'*': ()},
    'stripspace': {'*': ()},
    'submodule': {'absorbgitdirs': (), 'add': (), 'deinit': (), 'foreach': (), 'init': (), 'set-branch': (), 'set-url': (), 'status': (), 'summary': (), 'sync': (), 'update-checkout': ()},
    'switch': {'*': ()},
    'symbolic-ref': {'*': ()},
    'tag': {'annotated': ('committer',), 'delete': (), 'help': (), 'lightweight': (), 'list': (), 'verify': ()},
    'unpack-file': {'*': ()},
    'update-index': {'*': ()},
    'update-ref': {'*': ()},
    'update-server-info': {'*': ()},
    'var': {'*': ()},
    'verify-commit': {'*': ()},
    'verify-pack': {'*': ()},
    'verify-tag': {'*': ()},
    'version': {'*': ()},
    'whatchanged': {'*': ()},
    'worktree': {'*': ()},
    'write-tree': {'*': ()},
}
# END GIT CAPABILITY TABLE

class ExtTransport(Exception):
    """A word names git's ext:: transport, which runs the command it names."""

class Undecidable(Exception):
    """The guard cannot tell what git will do with the options (refused)."""

NOVAL = "\0noval\0"    # an option written without a value (an optional value left out)
UNKV = "\0unknown\0"   # a value that comes from an expansion the guard cannot resolve
SPLITCH = re.compile(r"[\s*?\[\]{}]")

def show(x):
    return PH.sub("$(...)", x) if x is not None else "?"

def literal_prefix(x):
    """The text of a word before its first expansion."""
    k = len(x)
    for ch in ("$", "`", "\0"):
        if ch in x:
            k = min(k, x.index(ch))
    return x[:k]

def git_parse(sub, rest, splits, st):
    """Read the options of `git <sub> <rest...>` the way git's parse-options does:
    the order is kept (the last of two conflicting options wins), a required value
    is the rest of the word or the next word even when it starts with "-", bundled
    short options are split, -h / --help anywhere is help, `--` and
    `--end-of-options` end the options. Returns (events, positionals, taint):
    events is a list of (option name, value); taint names a word that may be
    something else than the guard reads (an expansion in an option position, or an
    unquoted expansion or glob that may become several words). Raises Undecidable
    for an option git does not list exactly (abbreviated or unknown), a value
    missing or given where git takes none."""
    L, S = GIT_OPTS[sub]["long"], GIT_OPTS[sub]["short"]
    events, pos, taint = [], [], None
    n = len(rest)

    def word(i):
        x = rest[i]
        v = resolve_value(x, st)
        sp = splits[i] if i < len(splits) else True
        return v, bool(sp and (v is None or SPLITCH.search(v)))

    def value(i):
        v, sp = word(i)
        return (UNKV if v is None else v), sp

    i, endopts = 0, False
    while i < n:
        x = rest[i]
        v, sp = word(i)
        if endopts:
            pos.append(v)
            i += 1
            continue
        if sp and taint is None:
            taint = "the word '%s' is an unquoted expansion or glob that may become several words" % show(x)
        if v is None:
            pre = literal_prefix(x)
            if pre.startswith("--") and "=" in pre:
                name = pre[2:pre.index("=")]
                if L.get(name) not in ("r", "o", "l"):
                    raise Undecidable("--%s is not an option git %s lists with a value" % (name, sub))
                events.append((name, UNKV))
            elif pre.startswith("-") and pre != "-":
                if taint is None:
                    taint = "the option word '%s' comes from an expansion" % show(x)
            else:
                if pre == "" and taint is None:
                    taint = "the word '%s' comes from an expansion and may be an option" % show(x)
                pos.append(None)
            i += 1
            continue
        if v in ("--", "--end-of-options"):
            endopts = True
            i += 1
            continue
        if v in ("-h", "--help"):
            events.append(("help", NOVAL))
            i += 1
            continue
        if v.startswith("--"):
            name, eq, val = v[2:].partition("=")
            typ = L.get(name)
            if typ is None:
                raise Undecidable("--%s is not an option git %s lists (abbreviated or unknown)" % (name, sub))
            if typ == "n":
                if eq:
                    raise Undecidable("--%s takes no value" % name)
                events.append((name, NOVAL))
            elif typ == "o":
                events.append((name, val if eq else NOVAL))
            elif eq:
                events.append((name, val))
            elif i + 1 < n:
                i += 1
                vv, sp2 = value(i)
                if sp2 and taint is None:
                    taint = "the value '%s' is an unquoted expansion that may become several words" % show(rest[i])
                events.append((name, vv))
            elif typ == "l":
                events.append((name, NOVAL))
            else:
                raise Undecidable("--%s needs a value" % name)
            i += 1
            continue
        if v.startswith("-") and len(v) > 1:
            k = 1
            while k < len(v):
                c = v[k]
                if c not in S:
                    if c == "h":
                        events.append(("help", NOVAL))
                        break
                    raise Undecidable("-%s is not an option git %s lists" % (c, sub))
                typ, name = S[c]
                tail = v[k + 1:]
                if typ == "n":
                    events.append((name, NOVAL))
                    k += 1
                    continue
                if typ == "o":
                    events.append((name, tail if tail else NOVAL))
                elif tail:
                    events.append((name, tail))
                elif i + 1 < n:
                    i += 1
                    vv, sp2 = value(i)
                    if sp2 and taint is None:
                        taint = "the value '%s' is an unquoted expansion that may become several words" % show(rest[i])
                    events.append((name, vv))
                elif typ == "l":
                    events.append((name, NOVAL))
                else:
                    raise Undecidable("-%s needs a value" % c)
                break
            i += 1
            continue
        pos.append(v)
        i += 1
    return events, pos, taint

def last_flag(events, on, off, default=False):
    """The value of a boolean option pair after the last of its events."""
    r = default
    for name, _ in events:
        if name in on:
            r = True
        elif name in off:
            r = False
    return r

def last_value(events, names, clear=()):
    """The value of the last of the named options (NOVAL when written without
    one), None when absent or cleared by a later option in clear."""
    r = None
    for name, val in events:
        if name in names:
            r = val
        elif name in clear:
            r = None
    return r

FALSY = {"false", "no", "off", "0"}
TRUTHY = {"true", "yes", "on", "1"}
REBASE_ON = TRUTHY | {"merges", "m", "interactive", "i"}

# ---------------------------------------------------------------- the commit-capability model (round 6)
# Every git command is read as a (subcommand, mode) pair. The generated table
# GIT_CAPS (ground truth: real git in sandbox repositories, see
# scripts/hooks/git_capability_table.py) says which identity roles the new commit
# and tag objects of that mode take from the environment: () = none are written,
# "refuse" = a new object carries an identity from the input or an editor. A
# subcommand or a mode the table does not list is commit-class (both roles).
def cfg_last(cfg, key):
    r = None
    for k, v in cfg:
        if k == key:
            r = v
    return r

def cfg_true(v):
    """A git boolean: None when absent; anything that is not clearly false is true."""
    if v is None:
        return None
    return v.strip().lower() not in FALSY

def autostash(ev, cfg, getfile, keys):
    """True when the command may stash local changes first (a stash commit)."""
    r = None
    for name, _ in ev:
        if name == "autostash":
            r = True
        elif name == "no-autostash":
            r = False
    if r is not None:
        return r
    for key in keys:
        v = cfg_true(cfg_last(cfg, key))
        if v is None:
            try:
                v = cfg_true(getfile().get(key))
            except Unresolvable:
                return True
        if v:
            return True
    return False

def ff_of(ev):
    ff = None
    for name, _ in ev:
        ff = {"ff": "yes", "no-ff": "no", "ff-only": "only"}.get(name, ff)
    return ff

def actions(ev, names):
    """The command-mode options among the events (each read with its --no- form)."""
    return [x for x in names if last_flag(ev, {x}, {"no-" + x})]

def opt_mode(sub, ev, pos, cfg, getfile):
    """The mode of a subcommand read with the option table."""
    if any(n == "help" for n, _ in ev):
        return "help"
    if sub == "commit":
        if last_flag(ev, {"dry-run"}, {"no-dry-run"}):
            return "dry-run"
        amend = last_flag(ev, {"amend"}, {"no-amend"})
        reuse = last_value(ev, {"reuse-message", "reedit-message"},
                           {"no-reuse-message", "no-reedit-message"}) is not None
        reset = last_flag(ev, {"reset-author"}, {"no-reset-author"})
        return "carry" if (amend or reuse) and not reset else "create"
    if sub == "merge":
        a = actions(ev, ("abort", "quit", "continue"))
        if len(a) > 1:
            return "?"
        if a:
            return a[0]
        if last_flag(ev, {"squash"}, {"no-squash"}) or not last_flag(ev, {"commit"}, {"no-commit"}, True):
            m = "no-commit"
        else:
            m = "ff-only" if ff_of(ev) == "only" else "merge"
        return m + ("+autostash" if autostash(ev, cfg, getfile, ("merge.autostash",)) else "")
    if sub in ("cherry-pick", "revert"):
        a = actions(ev, ("abort", "quit", "continue", "skip"))
        if len(a) > 1:
            return "?"
        if a:
            return a[0]
        return "no-commit" if last_flag(ev, {"no-commit"}, {"commit"}) else "pick"
    if sub == "rebase":
        a = actions(ev, ("abort", "quit", "continue", "skip", "show-current-patch", "edit-todo"))
        if len(a) > 1:
            return "?"
        if a:
            return a[0]
        root = last_flag(ev, {"root"}, {"no-root"})
        m = "root" if root and last_value(ev, {"onto"}, {"no-onto"}) is None else "rebase"
        return m + ("+autostash" if autostash(ev, cfg, getfile, ("rebase.autostash",)) else "")
    if sub == "am":
        a = sorted({"continue" if x == "resolved" else x for x in actions(
            ev, ("abort", "quit", "continue", "resolved", "skip", "show-current-patch", "retry", "allow-empty"))})
        if len(a) > 1:
            return "?"
        return a[0] if a else "apply"
    if sub == "pull":
        rb = None
        for name, val in ev:
            if name == "rebase":
                if val == NOVAL or val.lower() in REBASE_ON:
                    rb = True
                elif val.lower() in FALSY:
                    rb = False
                else:
                    rb = None
            elif name == "no-rebase":
                rb = False
        if ff_of(ev) == "only":
            m = "ff-only"
        elif rb:
            m = "rebase"
        elif rb is False and (last_flag(ev, {"squash"}, {"no-squash"})
                              or not last_flag(ev, {"commit"}, {"no-commit"}, True)):
            m = "no-commit"
        else:
            m = "merge"
        keys = ("rebase.autostash",) if m == "rebase" else ("merge.autostash", "rebase.autostash")
        return m + ("+autostash" if autostash(ev, cfg, getfile, keys) else "")
    if sub == "tag":
        for name, _ in ev:
            if name in ("list", "delete", "verify"):
                return name
        if not pos:
            return "list"  # no tag name: git lists the tags
        ann = last_flag(ev, {"annotate"}, {"no-annotate"}) or any(
            n in ("message", "file", "trailer", "edit", "local-user") for n, _ in ev)
        sign = None
        for name, _ in ev:
            if name in ("sign", "local-user"):
                sign = True
            elif name == "no-sign":
                sign = False
        if sign:
            ann = True
        if not ann and sign is None:
            gs = cfg_last(cfg, "tag.gpgsign")
            if gs is None:
                try:
                    gs = getfile().get("tag.gpgsign")
                except Unresolvable as exc:
                    raise Undecidable("git tag may sign (tag.gpgSign), and %s" % exc)
            if gs is not None and gs.strip().lower() not in FALSY:
                ann = True
        return "annotated" if ann else "lightweight"
    return "?"

STASH_VERBS = {"push", "save", "list", "show", "drop", "pop", "apply", "clear", "branch", "store", "create",
               "export", "import"}
NOTES_VERBS = {"list", "show", "get-ref", "add", "copy", "append", "edit", "merge", "remove"}
SUBMODULE_VERBS = {"add", "status", "init", "deinit", "update", "set-branch", "set-url", "summary", "foreach",
                   "sync", "absorbgitdirs"}
HELPW = ("-h", "--help")

def word_mode(sub, w):
    """The mode of a subcommand read word by word; w holds the resolved words
    (None: an expansion, or a word that may become several)."""
    n = len(w)
    if sub == "stash":
        if not w:
            return "push"
        if w[0] is None:
            return "?"
        if w[0] in HELPW:
            return "help"
        if w[0].startswith("-"):
            return "push"
        if w[0] not in STASH_VERBS:
            return "?"
        if n > 1 and w[1] in HELPW:
            return "help"
        return "push" if w[0] == "save" else w[0]
    if sub == "notes":
        i = 0
        while i < n:
            if w[i] is None:
                return "?"
            if w[i] == "--ref":
                i += 2
                continue
            if w[i].startswith("--ref="):
                i += 1
                continue
            break
        if i >= n:
            return "list"
        v = w[i]
        if v in HELPW:
            return "help"
        if v != "prune":
            return v if v in NOTES_VERBS else "?"
        dry = False
        for x in w[i + 1:]:
            if x is None:
                return "?"
            if x == "--dry-run":
                dry = True
            elif x == "--no-dry-run":
                dry = False
            elif x in ("--verbose", "--no-verbose"):
                pass
            elif x.startswith("-") and not x.startswith("--") and len(x) > 1:
                for c in x[1:]:
                    if c == "n":
                        dry = True
                    elif c != "v":
                        return "?"
            else:
                return "?"
        return "prune-dry" if dry else "prune"
    if sub == "hash-object":
        write, typ, i = False, "blob", 0
        while i < n:
            x = w[i]
            if x is None:
                return "?"
            if x == "--":
                break
            if i == 0 and x in HELPW:
                return "help"
            if x.startswith("--"):
                name, eq, _ = x[2:].partition("=")
                if name == "path":
                    if not eq:
                        i += 1
                elif name not in ("stdin", "no-stdin", "stdin-paths", "no-stdin-paths", "filters", "no-filters",
                                  "literally", "no-literally", "no-path") or eq:
                    return "?"
            elif x.startswith("-") and len(x) > 1:
                k = 1
                while k < len(x):
                    if x[k] == "w":
                        write = True
                        k += 1
                    elif x[k] == "t":
                        tail = x[k + 1:]
                        if not tail:
                            i += 1
                            if i >= n or w[i] is None:
                                return "?"
                            tail = w[i]
                        typ = tail
                        break
                    else:
                        return "?"
            i += 1
        if not write:
            return "read"
        return "write" if typ in ("blob", "tree") else "write-" + typ
    if sub == "replace":
        act, npos, endopts = None, 0, False
        long_ = {"list": "list", "delete": "delete", "edit": "edit", "graft": "graft",
                 "convert-graft-file": "convert"}
        short = {"l": "list", "d": "delete", "e": "edit", "g": "graft", "f": None}
        for k, x in enumerate(w):
            if x is None:
                return "?"
            if endopts or not x.startswith("-") or x == "-":
                npos += 1
                continue
            if x == "--":
                endopts = True
                continue
            if k == 0 and x in HELPW:
                return "help"
            if x.startswith("--"):
                name, eq, _ = x[2:].partition("=")
                if name in long_ and not eq:
                    new = [long_[name]]
                elif (name in ("force", "no-force", "raw", "no-raw", "no-format") and not eq) or \
                     (name == "format" and eq):
                    new = []
                else:
                    return "?"
            else:
                new = []
                for c in x[1:]:
                    if c not in short:
                        return "?"
                    if short[c]:
                        new.append(short[c])
            for a in new:
                if act and act != a:
                    return "?"
                act = a
        if act:
            return act
        return {0: "list", 2: "object"}.get(npos, "?")
    if sub == "submodule":
        i = 0
        while i < n and w[i] in ("-q", "--quiet", "--cached"):
            i += 1
        if i >= n:
            return "status"
        v = w[i]
        if v is None:
            return "?"
        if v in HELPW:
            return "help"
        if v not in SUBMODULE_VERBS:
            return "?"
        if v != "update":
            return v
        m = "update"
        for x in w[i + 1:]:
            if x is None:
                return "?"
            if x == "--":
                break
            if x in ("--checkout", "--merge", "--rebase"):
                m = "update-" + x[2:]
        return m
    if sub == "bisect":
        if not w:
            return "other"
        if w[0] is None:
            return "?"
        return "run" if w[0] == "run" else "other"
    return "?"

WORD_SUBS = {"stash", "notes", "hash-object", "replace", "submodule", "bisect"}

# options that name a program git runs (enumerated from --git-completion-helper-all of every git
# 2.53.0 subcommand, see docs/qa/git_identity_guard/round6/README.md): long names, short letter,
# and whether the value is optional (attached only); rebase --exec is read by the option table
PROGRAM_OPTS = {
    "fetch": ({"upload-pack"}, None, False),
    "pull": ({"upload-pack"}, None, False),
    "clone": ({"upload-pack"}, "u", False),
    "ls-remote": ({"upload-pack", "exec"}, None, False),
    "push": ({"receive-pack", "exec"}, None, False),
    "send-pack": ({"receive-pack", "exec"}, None, False),
    "archive": ({"exec"}, None, False),
    "grep": ({"open-files-in-pager"}, "O", True),
    "difftool": ({"extcmd"}, "x", False),
}

def option_programs(sub, rest, splits, st):
    """The programs the options of `git <sub>` name (None: from an expansion). A long
    option is matched by any prefix of its name, as git accepts a unique prefix; a
    short letter is matched anywhere in a bundle (conservative)."""
    if sub not in PROGRAM_OPTS:
        return []
    longs, short, optional = PROGRAM_OPTS[sub]
    out, i, n = [], 0, len(rest)
    while i < n:
        x = rest[i]
        v = resolve_value(x, st)
        if v is None:
            pre = literal_prefix(x)
            if pre.startswith("--"):
                name = pre[2:].partition("=")[0]
                if name and any(o.startswith(name) for o in longs):
                    out.append(None)
            elif short and pre.startswith("-") and not pre.startswith("--") and short in pre[1:]:
                out.append(None)
            i += 1
            continue
        if v in ("--", "--end-of-options"):
            break
        if v.startswith("--"):
            name, eq, val = v[2:].partition("=")
            if name and any(o.startswith(name) for o in longs):
                if eq:
                    out.append(val)
                elif not optional and i + 1 < n:
                    i += 1
                    out.append(resolve_value(rest[i], st))
        elif short and v.startswith("-") and len(v) > 1 and short in v[1:]:
            tail = v[1:][v[1:].index(short) + 1:]
            if tail:
                out.append(tail)
            elif not optional and i + 1 < n:
                i += 1
                out.append(resolve_value(rest[i], st))
        i += 1
    return out

def exec_texts(sub, w):
    """The commands git bisect run / git submodule foreach run (None: unreadable)."""
    if sub == "bisect" and w and w[0] == "run":
        args = w[1:]
        return [None if any(x is None for x in args) else " ".join(shlex.quote(x) for x in args)]
    if sub == "submodule":
        i = 0
        while i < len(w) and w[i] in ("-q", "--quiet", "--cached"):
            i += 1
        if i < len(w) and w[i] == "foreach":
            args = w[i + 1:]
            while args and args[0] in ("--recursive", "-q", "--quiet"):
                args = args[1:]
            return [None if any(x is None for x in args) else " ".join(args)]
    return []

def classify(sub, rest, splits, st, cfg, getfile):
    """(mode, option events, commands the mode runs, taint) of `git <sub> <rest>`.
    Raises Undecidable when the options cannot be read as git reads them."""
    for x in rest:
        v = resolve_value(x, st)
        if v is not None and "ext::" in v.lower():
            raise ExtTransport("the word '%s' names git's ext:: transport" % show(v))
    progs = option_programs(sub, rest, splits, st)
    if sub in GIT_OPTS:
        ev, pos, taint = git_parse(sub, rest, splits, st)
        if taint is not None:
            if sub in ("commit", "rebase"):
                # an unread option could be --author, --reset-author, --dry-run or --exec
                raise Undecidable(taint)
            return "?", ev, progs, taint
        ex = list(progs)
        if sub == "rebase":
            for name, val in ev:
                if name == "exec":
                    ex.append(None if val in (UNKV, NOVAL) else val)
        return opt_mode(sub, ev, pos, cfg, getfile), ev, ex, None
    if sub in WORD_SUBS:
        w = []
        for i, x in enumerate(rest):
            v = resolve_value(x, st)
            sp = splits[i] if i < len(splits) else True
            w.append(None if v is None or (sp and SPLITCH.search(v)) else v)
        return word_mode(sub, w), [], exec_texts(sub, w) + progs, None
    return "*", [], progs, None

_GITVER = []
def tables_match_git():
    """True when the hook's git is the version the option and capability tables
    were generated from; otherwise warns once."""
    if not _GITVER:
        rc, out, err = git_safe(["version"])
        v = out.strip() if rc == 0 else ""
        ok = bool(v) and v == GIT_CAP_VERSION and v == GIT_OPT_VERSION
        if not ok:
            warn("the hook's git is '%s', but the option and capability tables were generated from %s; every "
                 "mode of a git command that can write a commit is checked for both roles until the tables are "
                 "regenerated (scripts/hooks/git_option_table.py and git_capability_table.py --write)"
                 % (v or "unknown", GIT_CAP_VERSION))
        _GITVER.append(ok)
    return _GITVER[0]

def cap_roles(sub, mode):
    """(roles or "refuse", reason) for one (subcommand, mode) pair."""
    rows = GIT_CAPS.get(sub)
    if rows is None:
        return ROLES, "git %s is not in the capability table (no ground truth that it writes no commit)" % sub
    row = rows.get(mode)
    if row is None:
        if "refuse" in rows.values():
            return "refuse", None
        return ROLES, ("this mode (%s) of git %s is not in the capability table (no ground truth that it writes "
                       "no commit)" % (mode, sub))
    if row != "refuse" and any(r != () for r in rows.values()) and not tables_match_git():
        return ROLES, "the hook's git version differs from the one the capability table was generated from"
    return row, None

PROGRAM_VARS = ("GIT_EDITOR", "GIT_SEQUENCE_EDITOR", "EDITOR", "VISUAL", "GIT_PAGER", "PAGER", "GIT_EXTERNAL_DIFF",
                "GIT_SSH", "GIT_SSH_COMMAND", "GIT_ASKPASS", "SSH_ASKPASS", "GIT_PROXY_COMMAND")
PROGRAM_KEY = re.compile(r"^(core\.(editor|pager|sshcommand|askpass|fsmonitor|hookspath|gitproxy|"
                         r"alternaterefscommand)|sequence\.editor|pager\..*|diff\.external|"
                         r"diff\..*\.(command|textconv)|merge\..*\.driver|filter\..*\.(clean|smudge|process)|"
                         r"credential(\..*)?\.helper|gpg(\..*)?\.program|gpg\.ssh\.defaultkeycommand|"
                         r"interactive\.difffilter|hook\..*\.command|(mergetool|difftool|guitool|browser|man)\..*\."
                         r"(cmd|path)|(help|instaweb|web)\.browser|gc\.recentobjectshook|"
                         r"remote\..*\.(uploadpack|receivepack)|sendemail\.(cccmd|headercmd|tocmd)|"
                         r"trailer\..*\.(cmd|command)|uploadpack\.packobjectshook|submodule\..*\.update)$")
SUBMODULE_UPDATE = re.compile(r"^submodule\..*\.update$")

def program_of(k, v):
    """The program a config value names (None: the value is not a program)."""
    if SUBMODULE_UPDATE.match(k):
        v = v.strip()
        return v[1:] if v.startswith("!") else None
    return v
# programs that never run a git command themselves (an editor, a pager, gpg, ssh)
INERT = {"true", ":", "false", "cat", "less", "more", "most", "vi", "vim", "nvim", "view", "nano", "pico", "emacs",
         "emacsclient", "code", "codium", "gedit", "kate", "subl", "mate", "ed", "joe", "micro", "hx", "kak",
         "mcedit", "gpg", "gpg2", "gpgsm", "ssh-keygen", "ssh"}

def inert(v):
    if any(c in v for c in "$`;|&<>()\n"):
        return False
    try:
        w = shlex.split(v)
    except ValueError:
        return False
    return not w or os.path.basename(w[0]) in INERT

SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "ash", "mksh", "rbash", "su", "sg", "script", "fish"}
STDIN_SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "ash", "mksh"}
DASHED = re.compile(r"^git-([a-z][a-z-]*)$")
# wrappers that run the command as another user, in another root or another namespace
IDWRAP = {"sudo", "doas", "run0", "pkexec", "runuser", "gosu", "su-exec", "setpriv", "chroot", "systemd-run",
          "unshare", "nsenter", "su", "sg", "flatpak-spawn", "machinectl"}
# commands that cannot change the git config or the environment (anything else taints the config)
SAFE_CMDS = {"echo", "printf", "cat", "ls", "pwd", "true", "false", "test", "[", "[[", "grep", "egrep",
             "fgrep", "rg", "head", "tail", "wc", "sort", "uniq", "diff", "cmp", "cut", "tr", "date", "sleep",
             "which", "type", "basename", "dirname", "realpath", "readlink", "stat", "file", "jq", "column",
             "less", "more", "nl", "od", "xxd", "hexdump", "sha256sum", "sha1sum", "md5sum", "du", "df",
             "printenv", "id", "whoami", "hostname", "uname", "exit", "return", "break", "continue", ":",
             "wait", "shellcheck", "comm", "fold", "fmt", "rev", "seq", "yes", "tac", "expand", "paste",
             "awk", "gawk", "mawk", "tee", "touch", "mkdir", "cp", "mv", "rm", "ln", "chmod", "find"}
# file writers among SAFE_CMDS: safe only when no argument names a config-like or unresolved path
WRITERS = {"tee", "touch", "mkdir", "cp", "mv", "rm", "ln", "chmod", "awk", "gawk", "mawk"}
FIND_ACTIONS = {"-exec", "-execdir", "-ok", "-okdir", "-delete", "-fprint", "-fprintf", "-fprint0", "-fls"}
# every commit-class word, so a text that names one without a `git` word ("$G" mktag) is inspected
PREFILTER = re.compile(r"git|\b(?:%s)\b" % "|".join(sorted(map(re.escape, COMMIT_WORDS), key=len, reverse=True)),
                       re.I)
COMMITISH = re.compile(r"\bgit\b.*\b(?:commit|merge|cherry-pick|revert|am|rebase|pull|commit-tree|tag|stash|notes"
                       r"|replay|fast-import|hash-object|mktag|replace)\b", re.S)
GITFUNC = re.compile(r"(?:^|[\s;&|(){}])(?:function\s+git(?:-[\w-]+)?\b|git(?:-[\w-]+)?\s*\(\s*\))")
COMPOUND = re.compile(r"(?:^|[\s;&|])(?:if|then|elif|else|fi|for|while|until|do|done|case|esac|select|function|"
                      r"coproc)(?=$|[\s;&|)])|[(){}]")
LOOPS = re.compile(r"(?:^|[\s;&|])(?:for|while|until|select)(?=\s)")
REDIR = re.compile(r"(?:^|[^<>&\d])\d*(?:&>>?|>>?\|?)\s*([^\s;&|<>]+)")
CONFIGLIKE = re.compile(r"(?:^|/)\.git(?:/|$)|config|\.gitconfig|\.gitmodules|\.git$|^~|\$|`|\0", re.I)

def literal(v):
    """A word with no expansion at all (a leading ~ or ~/ is allowed), or None."""
    if v is None or "$" in v or "`" in v or PH.search(v):
        return None
    if v.startswith("~") and v != "~" and not v.startswith("~/"):
        return None
    return v

def strip_noise(m, text):
    """Text with quoted strings and $(...) / ${...} removed, for shape tests."""
    try:
        s = m.strip_quoted(text)
    except Exception:
        s = text
    prev = None
    while prev != s:
        prev = s
        s = re.sub(r"\$\((?:[^()]|\([^()]*\))*\)|\$\{[^{}]*\}|`[^`]*`", " ", s)
    return s

class State:
    def __init__(self, cwd):
        self.cwd = cwd
        self.vars = {}       # shell variables set earlier in the command (None = unresolved)
        self.env = {}        # exported variables set or removed earlier in the command
        self.cleared = False # env cleared for the rest of the shell (exec env -i is not modelled: refused)
        self.allexport = False
        self.aliases = {}    # shell aliases defined earlier in the command
        self.sourced = False # a file was sourced: the environment is unknown
        self.lostwhy = None if cwd is not LOST else "the hook payload names no existing working directory"
    def copy(self):
        s = State(self.cwd)
        s.lostwhy = self.lostwhy
        s.vars = dict(self.vars); s.env = dict(self.env); s.cleared = self.cleared
        s.allexport = self.allexport; s.aliases = dict(self.aliases); s.sourced = self.sourced
        return s

def var_value(name, st):
    if name in st.vars:
        return st.vars[name]
    if name in st.env:
        v = st.env[name]
        return None if v == CLEARED else v
    if name in os.environ:
        return os.environ[name]
    return None

def resolve_value(v, st):
    """Value of a word: literal text, or $VAR of a literal assignment; None for
    anything else ($(...), `...`, an unknown variable)."""
    if v is None or PH.search(v) or "`" in v:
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

def home_of(st):
    h = st.env.get("HOME") if "HOME" in st.env else (None if st.cleared else os.environ.get("HOME"))
    return None if h in (None, CLEARED) else h

def literal_dir(base, d, st):
    """An existing directory named by a plain literal path (absolute, ~, or
    relative to a known base), else LOST."""
    d = literal(d)
    if d is None or d == "":
        return LOST
    if d == "~" or d.startswith("~/"):
        h = home_of(st)
        if not h:
            return LOST
        d = h + d[1:]
    if not os.path.isabs(d):
        if base is LOST or base is None:
            return LOST
        d = os.path.join(base, d)
    d = os.path.normpath(d)
    return d if os.path.isdir(d) else LOST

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
    def __init__(self, rl_getter, taint=None, loop_env=()):
        self.msgs = []
        self.rl_getter = rl_getter
        self.rules_failed = False
        self.taint = taint          # None, or why the config git reads may have been changed earlier
        self.exported = set()       # variables the command exports (for the loop pass)
        self.loop_env = set(loop_env)
        self.flat = [True]

    def rl(self):
        r = self.rl_getter()
        if r is None:
            self.rules_failed = True
        return r

    def refuse(self, why):
        self.msgs.append("git identity guard: %s; refused (fail closed)." % why)

    def set_taint(self, why):
        if self.taint is None:
            self.taint = why

    def conservative(self, text, why):
        if COMMITISH.search(text):
            self.refuse("%s, and it looks like a commit-class git command" % why)

    def analyse(self, text, st, depth=0, fresh=False):
        """fresh: the text runs in a new process (bash -c, $(...), a heredoc fed to a
        shell), so compound commands of the outer text do not affect its cd."""
        if fresh:
            saved, self.flat = self.flat, [True]
            try:
                return self.analyse(text, st, depth)
            finally:
                self.flat = saved
        if depth > 6:
            self.conservative(text, "the command nests too deep for the guard to read")
            return
        m = splitter()
        if m is None:
            self.conservative(text, "the statement splitter could not be loaded")
            return
        try:
            segs, heredocs, comments, problems_ = m.segment(text.replace("\\\n", ""))
        except Exception:
            self.conservative(text, "the command cannot be parsed")
            return
        if problems_:
            self.conservative(text, "the command cannot be parsed (%s)" % "; ".join(map(str, problems_)))
            return
        if GITFUNC.search(strip_noise(m, text)):
            if COMMITISH.search(text):
                self.refuse("the command defines a shell function named git or git-<command>")
        self.flat.append(True)
        try:
            prev_words = None
            for i, (seg_text, sep) in enumerate(segs):
                # a compound command (if, a loop, case, braces, a subshell, a function) up to and
                # including this statement makes a cd here unreliable; one after it does not
                if self.flat[-1] and COMPOUND.search(strip_noise(m, seg_text)):
                    self.flat[-1] = False
                nxt = segs[i + 1][1].strip() if i + 1 < len(segs) else ""
                here = []
                try:
                    body = m.subst_placeholders(m.clean_segment(seg_text))
                    words = tokens(body, here)
                    wsp = split_flags(body, words)
                except Exception:
                    self.conservative(seg_text, "a statement cannot be parsed")
                    prev_words = None
                    continue
                for tgt in REDIR.findall(body):
                    if tgt.startswith("&") or tgt in ("/dev/null", "/dev/stdout", "/dev/stderr", "/dev/tty"):
                        continue
                    if CONFIGLIKE.search(tgt):
                        self.set_taint("a redirection writes %s" % tgt)
                for k in PH.findall(body):
                    try:
                        self.analyse(m._SUBST[int(k)], st.copy(), depth + 1, fresh=True)
                    except IndexError:
                        pass
                try:
                    core = m.strip_wrappers(words, [])
                except Exception:
                    core = words
                core = self.unalias(core, st)
                if sep.strip() in ("|", "|&") and prev_words and stdin_shell(core):
                    if os.path.basename(prev_words[0]) in ("echo", "printf"):
                        self.analyse(" ".join(prev_words[1:]).replace("\\n", "\n"), st.copy(), depth + 1, fresh=True)
                    else:
                        self.conservative(" ".join(prev_words) + " | " + " ".join(core),
                                          "a pipe feeds unknown text into a shell")
                        self.conservative("git commit", "a pipe feeds unknown text into a shell")
                if here and stdin_shell(core):
                    for h in here:
                        self.analyse(h, st.copy(), depth + 1, fresh=True)
                piped = sep.strip() in ("|", "|&") or nxt in ("|", "|&", "&")
                self.statement(words, st, depth, piped, wsp)
                prev_words = core
            for otext, hbody, quoted, stages in heredocs:
                for h in [otext] + list(stages):
                    try:
                        hw = m.strip_wrappers(tokens(m.subst_placeholders(m.clean_segment(h))), [])
                    except Exception:
                        continue
                    if stdin_shell(self.unalias(hw, st)):
                        self.analyse(hbody, st.copy(), depth + 1, fresh=True)
                        break
        finally:
            self.flat.pop()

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

    def export(self, st, k, v):
        st.env[k] = v
        self.exported.add(k)

    def statement(self, words, st, depth, piped, wsp=None):
        m = splitter()
        if not words:
            return
        collect, cwd_eff = [], []
        try:
            core = m.strip_wrappers(words, collect, cwd_eff)
        except Exception:
            core = words
        suffix = core == words[len(words) - len(core):]
        prefix = list(words[:len(words) - len(core)]) if suffix else list(words)
        if wsp is not None and suffix and len(wsp) == len(words):
            csp = list(wsp[len(words) - len(core):])
        else:
            csp = [True] * len(core)
        core0 = core
        core = self.unalias(core, st)
        if core is not core0:
            aw = core[:len(core) - len(core0) + 1]
            csp = [("$" in x or "`" in x) for x in aw] + csp[1:]
        flags = []
        for k, x in enumerate(prefix):
            b = os.path.basename(x)
            if b in IDWRAP:
                flags.append("the command runs under %s (another user, root or namespace)" % b)
            if b == "env":
                for y in prefix[k + 1:]:
                    if ASSIGN.match(y) or not y.startswith("-"):
                        break
                    if y not in ("-i", "--ignore-environment", "-", "-C", "--chdir") and \
                       not y.startswith(("--chdir=",)):
                        flags.append("env %s changes the environment in a way the guard does not model" % y)
        local, cleared = {}, False
        for a in collect:
            if a == "-i":
                cleared = True
                continue
            mm = ASSIGN.match(a)
            if mm:
                local[mm.group(1)] = resolve_value(mm.group(2), st)
        cwd = st.cwd
        self.cwdwhy = st.lostwhy
        for ce in cwd_eff:
            cwd = literal_dir(cwd, ce[1], st) if ce[0] == "set" else LOST
            if cwd is LOST:
                self.cwdwhy = "a wrapper sets a directory that is not a plain literal existing path"
        if not core:
            # bare assignments: shell variables, exported when already exported
            for k, v in local.items():
                st.vars[k] = v
                if st.allexport or k in st.env or k in os.environ:
                    self.export(st, k, v)
            return
        head = core[0]
        rv = resolve_value(head, st)
        if rv is None:
            if any(os.path.basename(x) == "git" or DASHED.match(os.path.basename(x)) or x in COMMIT_WORDS
                   for x in core) or "git" in head.lower():
                self.refuse("the command word '%s' cannot be resolved" % PH.sub("$(...)", head))
            self.set_taint("an unresolved command runs")
            return
        base = os.path.basename(rv)
        if base in ("for", "select", "case", "in"):
            return
        if base == "alias":
            for x in core[1:]:
                mm = re.match(r"^([A-Za-z_][\w.:+-]*)=(.*)$", x, re.S)
                if mm:
                    st.aliases[mm.group(1)] = mm.group(2)
            return
        if base == "unalias":
            for x in core[1:]:
                st.aliases.pop(x, None)
            return
        if base in DECLARERS:
            opts = "".join(x[1:] for x in core[1:] if x.startswith("-") and not ASSIGN.match(x))
            exported = base == "export" or "x" in opts
            for x in core[1:]:
                mm = ASSIGN.match(x)
                if mm:
                    v = resolve_value(mm.group(2), st)
                    st.vars[mm.group(1)] = v
                    if exported or st.allexport or mm.group(1) in st.env or mm.group(1) in os.environ:
                        self.export(st, mm.group(1), CLEARED if "n" in opts and base == "export" else v)
                elif not x.startswith("-") and base == "export":
                    if "n" in opts:
                        self.export(st, x, CLEARED)
                    elif x in st.vars:
                        self.export(st, x, st.vars[x])
            return
        if base == "unset":
            for x in core[1:]:
                if not x.startswith("-"):
                    st.vars.pop(x, None)
                    self.export(st, x, CLEARED)
            return
        if base == "set":
            for k, x in enumerate(core[1:]):
                if x.startswith("-") and "a" in x[1:] or x == "-o" and core[k + 2:k + 3] == ["allexport"]:
                    st.allexport = True
                if x.startswith("+") and "a" in x[1:] or x == "+o" and core[k + 2:k + 3] == ["allexport"]:
                    st.allexport = False
            return
        if base in ("source", "."):
            st.sourced = True
            self.set_taint("a file is sourced")
            return
        if base == "cd":
            self.cd(core, st, piped)
            return
        if base in ("pushd", "popd"):
            st.cwd = LOST
            st.lostwhy = "%s is not modelled" % base
            return
        if base == "eval":
            self.analyse(" ".join(core[1:]), st, depth + 1)
            return
        if base == "trap":
            if len(core) > 2:
                self.analyse(core[1], st.copy(), depth + 1, fresh=True)
            return
        if base in SHELLS:
            ww = m.shnorm(core) if hasattr(m, "shnorm") else core
            for k, x in enumerate(ww):
                if x == "-c" and k + 1 < len(ww):
                    self.analyse(ww[k + 1], st.copy(), depth + 1, fresh=True)
                    return
            if not stdin_shell(core):
                self.set_taint("a shell script runs")
            return
        if base in ("xargs", "find", "parallel", "watch", "nohup", "flock", "time"):
            for k in range(1, len(core)):
                b = os.path.basename(core[k])
                if (b == "git" or DASHED.match(b)) and any(x in COMMIT_WORDS for x in core[k:]):
                    self.refuse("%s runs a commit-class git command the guard cannot check" % base)
                    return
            if base == "find" and not FIND_ACTIONS.intersection(core):
                return
            self.set_taint("%s runs other commands" % base)
            return
        if base == "git":
            self.git(core, st, local, cleared, cwd, flags, 0, csp)
            return
        mm = DASHED.match(base)
        if mm:
            if mm.group(1) in builtins():
                self.git(["git", mm.group(1)] + core[1:], st, local, cleared, cwd, flags, 0, [False] + csp)
            else:
                self.set_taint("git-%s runs" % mm.group(1))
            return
        if base in SAFE_CMDS:
            if base in WRITERS and any(CONFIGLIKE.search(x) or resolve_value(x, st) is None
                                       for x in core[1:] if not x.startswith("-")):
                self.set_taint("%s writes a path that may be git config" % base)
            if base == "find" and FIND_ACTIONS.intersection(core):
                self.set_taint("find runs actions")
            return
        self.set_taint("'%s' runs" % base)

    def cd(self, core, st, piped):
        args = [x for x in core[1:] if x not in ("-L", "--")]

        def lost(why):
            st.cwd = LOST
            st.lostwhy = why
        if piped:
            return lost("a cd runs in a pipeline or a background job, so it does not change the directory "
                        "of the git command")
        if not all(self.flat):
            return lost("a cd runs inside or after a compound command (if, a loop, case, braces, a subshell "
                        "or a function) earlier in the text")
        if not args:
            h = home_of(st)
            st.cwd = literal_dir(None, h, st) if h else LOST
            st.lostwhy = None if st.cwd is not LOST else "cd with no argument, and HOME is unknown"
            return
        if len(args) > 1 or args[0].startswith("-"):
            return lost("cd %s (an option, cd - or several arguments) is not modelled" % " ".join(map(show, args)))
        d = args[0]
        if not d.startswith(("/", "./", "../", "~")) and d not in (".", "..") and \
           ("CDPATH" in os.environ or "CDPATH" in st.vars or "CDPATH" in st.env):
            return lost("CDPATH is set, so cd %s may go elsewhere" % show(d))
        st.cwd = literal_dir(st.cwd, d, st)
        st.lostwhy = None if st.cwd is not LOST else \
            "cd %s is not a plain literal path of an existing directory (no variables or $(...))" % show(d)

    def git(self, w, st, local, cleared, cwd, flags, depth, wsp=None):
        if wsp is None or len(wsp) != len(w):
            wsp = [True] * len(w)
        refuse = list(flags)
        cfgblock = []
        gdir, cfg, opts, j = cwd, [], [], 1
        exec_changed = False
        while j < len(w) and w[j].startswith("-"):
            o = w[j]
            if o in ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env", "--super-prefix",
                     "--attr-source", "--exec-path") and "=" not in o and j + 1 < len(w) and o != "--exec-path":
                a = w[j + 1]
                opts += [o, a]
                if o == "-C":
                    if gdir is not LOST:
                        gdir = literal_dir(gdir, a, st)
                        if gdir is LOST:
                            self.cwdwhy = "git -C %s is not a plain literal path of an existing directory" % show(a)
                elif o == "-c":
                    cfg.append(self.kv(resolve_value(a, st)))
                elif o == "--config-env":
                    cfg.append(self.config_env(a, st, local))
                elif o in ("--git-dir", "--work-tree"):
                    refuse.append("%s changes the repository" % o)
                j += 2
                continue
            opts.append(o)
            if o.startswith(("--git-dir=", "--work-tree=")) or o == "--bare":
                refuse.append("%s changes the repository" % o.split("=", 1)[0])
            elif o.startswith("--config-env="):
                cfg.append(self.config_env(o.split("=", 1)[1], st, local))
            elif o.startswith("--exec-path="):
                exec_changed = True
            elif o in ("--version", "--help", "-h", "--exec-path", "--html-path", "--man-path",
                       "--info-path") or o.startswith("--list-cmds"):
                return
            j += 1
        env = dict(st.env)
        env.update(local)
        clr = cleared or st.cleared
        if gdir is LOST:
            refuse.append("the directory of this git command is unknown: %s. Run cd /abs/path && git ... as "
                          "its own flat command, or use git -C /abs/path"
                          % (getattr(self, "cwdwhy", None) or "it is not a plain literal path that exists"))
        for k in REPO_VARS:
            if (k in env and env[k] != CLEARED) or (k not in env and not clr and k in os.environ):
                refuse.append("%s is set, which changes the repository" % k)
        for k in set(env) | (set() if clr else set(os.environ)):
            if cfgenv_var(k) and env.get(k, os.environ.get(k)) != CLEARED:
                refuse.append("%s is set, which injects config the guard does not read" % k)
        bad = [kv for kv in cfg if kv is None]
        if bad:
            refuse.append("a -c or --config-env value cannot be resolved")
        cfg = [kv for kv in cfg if kv is not None]
        for k, v in cfg:
            if k.startswith(("include.", "includeif.")):
                refuse.append("-c %s includes a config file" % k)
        if st.sourced:
            refuse.append("a file sourced earlier may set the identity")
        for k in CFGLOC_VARS:
            if k in env:
                cfgblock.append("the command sets %s, which changes the config files git reads" % k)
        if clr:
            cfgblock.append("env -i changes the config files git reads")
        if self.taint:
            cfgblock.append("the git config may have been changed earlier in the command (%s)" % self.taint)
        inv = {"refuse": sorted(set(refuse), key=refuse.index), "cfgblock": cfgblock, "cfg": cfg, "env": env,
               "cleared": clr, "dir": gdir, "author": None}
        if j >= len(w):
            return
        sub = resolve_value(w[j], st)
        rest = w[j + 1:]
        if sub is None:
            self.refuse("the git subcommand '%s' comes from an expansion" % PH.sub("$(...)", w[j]))
            return
        if sub == "config":
            self.config(rest, st)
            return
        if sub in builtins():
            self.builtin(sub, rest, st, inv, depth, wsp[j + 1:])
            return
        # not a builtin: a -c alias, then an external git-<sub>, then a config alias
        body = None
        for k, v in cfg:
            if k == "alias." + sub.lower():
                body = v
        if body is None and not any(k == "alias." + sub.lower() for k, v in cfg):
            if external_exists(sub):
                if exec_changed or any(k in env for k in EXEC_VARS):
                    self.refuse("git-%s may come from a PATH or exec-path the command changed" % sub)
                    return
                self.set_taint("git-%s runs" % sub)
                self.builtin(sub, rest, st, inv, depth, wsp[j + 1:])
                return
            if inv["refuse"]:
                self.msgs += check_invocation(inv, ROLES, [])
                return
            try:
                body = file_config(inv).get("alias." + sub.lower())
            except Unresolvable as exc:
                self.refuse("git %s may be an alias, and %s" % (sub, exc))
                return
            if body is None:
                return
        body = (body or "").strip()
        if body.startswith("!"):
            self.refuse("git %s is a shell alias ('%s'), which the guard does not read" % (sub, body))
            return
        if depth > 4:
            self.refuse("git %s expands through too many aliases" % sub)
            return
        try:
            aw = shlex.split(body)
        except ValueError:
            self.refuse("the alias git %s cannot be parsed" % sub)
            return
        if aw:
            self.git(["git"] + opts + aw + rest, st, local, cleared, cwd, flags, depth + 1,
                     [False] * (1 + len(opts)) + [("$" in x or "`" in x) for x in aw] + wsp[j + 1:])

    def builtin(self, sub, rest, st, inv, depth, splits=None):
        if splits is None:
            splits = [True] * len(rest)
        if sub not in SAFE_GIT or (sub == "branch" and set(rest) & {"-m", "-M", "--move", "-c", "-C", "--copy"}):
            self.set_taint("git %s runs" % sub)
        inv["sub"] = sub
        try:
            mode, ev, ex, taint = classify(sub, rest, splits, st, inv["cfg"], lambda: file_config(inv))
        except ExtTransport as exc:
            self.refuse("git %s: %s, which runs a command the guard does not analyse" % (sub, exc))
            return
        except Undecidable as exc:
            self.refuse("git %s: %s; the guard cannot tell what git will do; spell every option in full, "
                        "as `git %s -h` lists it, quote every expansion and put --end-of-options before "
                        "the words that come from one" % (sub, exc, sub))
            return
        row, capwhy = cap_roles(sub, mode)
        if row == "refuse":
            if sub == "fast-import":
                self.refuse("git fast-import takes its identities from its input, which the guard does not read")
            else:
                self.refuse("git %s (%s) writes a commit or tag object whose identity comes from its input or "
                            "from what an editor writes, which the guard does not read" % (sub, mode))
            return
        who = tuple(row)
        if taint is not None:
            inv["why"] = taint
        if capwhy:
            inv["capwhy"] = capwhy
        progs = []
        for text in ex:
            if text is None:
                self.refuse("git %s runs a command that comes from an expansion" % sub)
                return
            if COMMITISH.search(text):
                self.refuse("git %s runs '%s', which runs a commit-class git command the guard cannot check"
                            % (sub, show(text)))
                return
            self.analyse(text, State(inv["dir"]), depth + 1, fresh=True)
            if not inert(text):
                progs.append(("the command", text))
        upgraded = self.programs(inv, who, depth, progs)
        if upgraded is None:
            return
        if upgraded != who:
            who = upgraded
        if not who:
            return
        if sub == "commit":
            author = last_value(ev, {"author"}, {"no-author"})
            if author is not None:
                av = None if author in (UNKV, NOVAL) else author
                mm = AUTHOR_FORM.match(av) if av is not None else None
                if mm is None:
                    self.refuse("--author '%s' is not a literal 'Name <email>' (the search form is not accepted)"
                                % show(av if av is not None else "$..."))
                    return
                inv["author"] = (mm.group(1), mm.group(2))
                who = ROLES
        if sub == "tag" and mode == "annotated":
            inv["tag"] = True
        r = self.rl()
        if r is None:
            return
        self.msgs += check_invocation(inv, who, r)

    def programs(self, inv, who, depth, progs):
        """The programs git may run for this command (editors, pagers, filters,
        helpers...). A program whose text runs a commit-class git command is
        refused (None is returned). When the command commits, a program that is
        not a plain editor or pager may commit with the identity it inherits, so
        both roles are checked (the roles to check are returned)."""
        vals = []
        env = inv["env"]
        for var in PROGRAM_VARS:
            if var in env:
                v = env[var]
                if v is UNKNOWN:
                    self.refuse("%s is set from an expansion, so the program git runs cannot be read" % var)
                    return None
                if v != CLEARED:
                    vals.append((var, v))
        for k, v in inv["cfg"]:
            if "ext::" in v.lower():
                self.refuse("-c %s names git's ext:: transport, which runs a command the guard does not analyse" % k)
                return None
            if k in ("protocol.allow", "protocol.ext.allow") and v.strip().lower() in ("always", "user"):
                self.refuse("-c %s=%s enables git's ext:: transport, which runs a command the guard does not "
                            "analyse" % (k, v))
                return None
            if PROGRAM_KEY.match(k) and program_of(k, v) is not None:
                vals.append(("-c " + k, program_of(k, v)))
        if "GIT_ALLOW_PROTOCOL" in env:
            v = env["GIT_ALLOW_PROTOCOL"]
            if v is UNKNOWN or (v != CLEARED and "ext" in [x.strip().lower() for x in v.split(":")]):
                self.refuse("GIT_ALLOW_PROTOCOL may enable git's ext:: transport, which runs a command the guard "
                            "does not analyse")
                return None
        hidden = None
        if who:
            for var in PROGRAM_VARS:
                if var not in env and not inv["cleared"] and os.environ.get(var):
                    vals.append((var, os.environ[var]))
            try:
                fc = file_config(inv)
                for k in sorted(fc):
                    if PROGRAM_KEY.match(k) and program_of(k, fc[k]) is not None:
                        vals.append(("the config value " + k, program_of(k, fc[k])))
            except Unresolvable as exc:
                hidden = ("the programs the git config may name (core.editor, a filter, a helper...) cannot be "
                          "read: %s" % exc)
        for label, v in vals:
            if COMMITISH.search(v):
                self.refuse("%s ('%s') runs a commit-class git command, which the guard cannot check"
                            % (label, show(v)))
                return None
        for label, v in vals:
            if not inert(v):
                self.analyse(v, State(inv["dir"]), depth + 1, fresh=True)
                progs.append((label, v))
        if who and (progs or hidden) and who != ROLES:
            inv["capwhy"] = hidden or ("git runs %s ('%s'), which may commit with the identity it inherits"
                                       % (progs[0][0], show(progs[0][1])))
            return ROLES
        return who

    def kv(self, a):
        return kv_of(a)

    def config_env(self, spec, st, local):
        k, _, var = spec.partition("=")
        val = local[var] if var in local else st.vars.get(var)
        if val is None or val == CLEARED:
            return None
        return (k.strip().lower(), val)

    def config(self, rest, st):
        """git config: any write taints the config the rest of the command sees."""
        reads = {"--get", "--get-all", "--get-regexp", "-l", "--list", "--get-urlmatch", "--get-color",
                 "--get-colorbool", "--show-origin", "--show-scope", "--name-only"}
        if rest and rest[0] in ("get", "list"):
            return
        if set(rest) & reads:
            return
        pos = [x for x in rest if not x.startswith("-")]
        if rest and rest[0] in ("set", "unset", "rename-section", "remove-section", "edit") or len(pos) >= 2 \
           or set(rest) & {"--unset", "--unset-all", "--add", "--replace-all", "--remove-section",
                           "--rename-section", "-e", "--edit"}:
            self.set_taint("git config writes")

def kv_of(a):
    if a is None:
        return None
    k, eq, v = a.partition("=")
    return (k.strip().lower(), v if eq else "")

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
    start = os.path.normpath(cwd) if cwd and os.path.isdir(cwd) else LOST
    an = Analyzer(rules)
    an.analyse(cmd, State(start))
    m = splitter()
    # a loop runs its body again: a later config write or export reaches an earlier commit
    if m is not None and LOOPS.search(strip_noise(m, cmd)) and (an.taint or an.exported):
        an = Analyzer(rules, taint=an.taint, loop_env=an.exported)
        st = State(start)
        for k in an.loop_env:
            st.env[k] = UNKNOWN
        an.analyse(cmd, st)
    if an.rules_failed:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid; a git commit-class command is "
                         "refused (fail closed)\n" % os.environ["GIT_IDENTITY_RULES"])
        return 2
    if an.msgs:
        out = []
        for x in an.msgs:
            if x not in out:
                out.append(x)
        sys.stderr.write("\n".join(out) + "\n")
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

def checked_ref(ref):
    return ref in ("HEAD", "refs/stash") or ref.startswith(("refs/heads/", "refs/notes/"))

def reftx_candidates(text):
    """(new values to check, the exclusion arguments for rev-list)."""
    news, olds = [], []
    for line in text.splitlines():
        parts = line.split()
        if len(parts) != 3:
            continue
        old, new, ref = parts
        if not checked_ref(ref):
            continue
        if not old.startswith("ref:") and not ZERO.match(old) and old not in olds:
            olds.append(old)
        if new.startswith("ref:") or ZERO.match(new) or new == old:
            continue
        if new not in news:
            news.append(new)
    excl = ["--not", "--branches", "--remotes"] + olds
    rc, out, err = run_hook_git(["rev-parse", "-q", "--verify", "HEAD"], scrub_config=True)
    if rc == 0 and out.strip():
        excl.append("HEAD")
    return news, excl

def reftx(state):
    """Rules are read only when the update adds a commit no ref reaches yet."""
    text = os.environ.get("GIG_RT_STDIN")
    if text is None:
        text = sys.stdin.read()
    if state != "prepared":
        return 0
    news, excl = reftx_candidates(text)
    if not news:
        return 0
    rc, out, err = run_hook_git(["rev-list", "-n", "1"] + news + excl, scrub_config=True)
    if rc != 0:
        sys.stderr.write("git identity guard: could not list the new commits (%s); ref update refused "
                         "(fail closed)\n" % ((err or "").strip() or "git could not be run"))
        return 3
    if not out.strip():
        return 0
    rl = rules()
    if rl is None:
        sys.stderr.write("git identity guard: rules file %s unreadable or invalid; a ref update that adds new "
                         "commits is refused (fail closed)\n" % os.environ["GIT_IDENTITY_RULES"])
        return 4
    bad, malformed, err = scan_commits(news + excl, rl)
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

HINT = """The Claude Code PreToolUse guard accepts a commit-class git command only when you
state the identity in the command itself, with literal values, in a literal directory:
  git -C /abs/path -c user.name="<your real name>" -c user.email="<your real address>" commit ...
Use the real name and address of the person the commit belongs to; read them with
`git config user.name` and `git config user.email` (or ask the operator). Never invent
an identity: the guard refuses these templates as they stand. For git tag the tagger is
the committer identity, and tag.gpgSign=true turns every tag into a signed annotated one.
The git hooks below check the identity git takes from the config, so every clone or
worktree an agent creates also needs it set there before the first commit:
  git config user.name  "<your real name>"
  git config user.email "<your real address>"
Wire the guard as git hooks (git >= 2.28 for reference-transaction):
  G=<constitution>/scripts/hooks/guard-git-identity.sh
  printf '#!/bin/sh\\ng=%s\\nif [ -x "$g" ]; then exec "$g" --reference-transaction "$@"; fi\\n[ "$1" = prepared ] && echo "git identity guard: $g not found; this ref update was NOT checked" >&2\\ncat >/dev/null; exit 0\\n' "$G" > .git/hooks/reference-transaction
  printf '#!/bin/sh\\nexec %s --git-hook\\n' "$G" > .git/hooks/pre-commit
  chmod +x .git/hooks/reference-transaction .git/hooks/pre-commit
Wire as Claude Code PreToolUse (Bash) hook in the user settings.json, with the operator's consent.
Scan history:  guard-git-identity.sh --check-range origin/main..HEAD"""

USAGE = ("usage: guard-git-identity.sh [--git-hook | --reference-transaction STATE | --check NAME EMAIL | "
         "--check-range REV | --install-global-hint | --explain-git]\n")

def explain():
    """--explain-git: one JSON object per input line, {"argv": [...], "filecfg": {...}}
    (the words after `git`, leading -c pairs allowed); prints {"argv", "sub", "mode"}
    or {"argv", "error"} per line. Reads no repository and runs no git."""
    for line in sys.stdin:
        if not line.strip():
            continue
        out = {}
        try:
            rec = json.loads(line)
            argv = list(rec["argv"])
            fc = {str(k).lower(): str(v) for k, v in (rec.get("filecfg") or {}).items()}
            out["argv"] = argv
            i, cfg = 0, []
            while i + 1 < len(argv) and argv[i] == "-c":
                cfg.append(kv_of(argv[i + 1]))
                i += 2
            if i >= len(argv) or argv[i].startswith("-"):
                raise Undecidable("no git subcommand after the -c options")
            sub, rest = argv[i], argv[i + 1:]
            info = classify(sub, rest, [False] * len(rest), State(LOST), cfg, lambda: fc)
            out["sub"], out["mode"] = sub, info[0]
        except (Undecidable, ExtTransport, KeyError, TypeError, ValueError) as exc:
            out["error"] = str(exc) or exc.__class__.__name__
        sys.stdout.write(json.dumps(out, sort_keys=True) + "\n")
    return 0

def main():
    a = ARGS
    if a[:1] == ["--install-global-hint"] and len(a) == 1:
        print(HINT); return 0
    if not a:
        return pretool()
    if a == ["--explain-git"]:
        return explain()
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
if [ "$#" -eq 0 ] && ! command -v python3 >/dev/null 2>&1; then
  # PreToolUse without python3: Claude Code does not treat exit 127 as a block,
  # so decide here, conservatively, on the command text (the "command" value of
  # the payload, its JSON escapes decoded; the whole payload when it cannot be
  # found). Refused: a \u escape of an ASCII character (it may hide a word); git
  # and a commit-class word, an ext:: URL or ALLOW_PROTOCOL; and any git command
  # that is not one of a short list of plain read-only forms (none of which takes an
  # option that names a program). Everything else passes.
  GIG_IN=""
  IFS= read -r -d '' GIG_IN || true
  if [[ $GIG_IN =~ \\u00[0-7][0-9A-Fa-f] ]]; then
    echo "git identity guard: python3 not found; a command that may be a commit-class git command is refused (fail closed)" >&2
    exit 2
  fi
  GIG_RX='"command"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  GIG_C="" GIG_R="$GIG_IN" GIG_N=0
  while [[ $GIG_R =~ $GIG_RX ]]; do
    GIG_C+="${BASH_REMATCH[1]}"$'\n'
    GIG_R="${GIG_R#*"${BASH_REMATCH[0]}"}"
    GIG_N=$((GIG_N + 1))
  done
  [ "$GIG_N" -eq 1 ] || GIG_C="$GIG_IN"
  # decode the JSON escapes: \\ first (kept apart), then the one-letter ones, \uXXXX as a space
  GIG_C="${GIG_C//\\\\/$'\001'}"
  GIG_C="${GIG_C//\\t/$'\t'}"
  GIG_C="${GIG_C//\\n/$'\n'}"
  GIG_C="${GIG_C//\\r/ }"
  GIG_C="${GIG_C//\\b/ }"
  GIG_C="${GIG_C//\\f/ }"
  GIG_C="${GIG_C//\\\//\/}"
  GIG_C="${GIG_C//\\\"/\"}"
  GIG_C="${GIG_C//\\u[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]/ }"
  GIG_C="${GIG_C//$'\001'/\\}"
  GIG_W='(^|[^A-Za-z0-9_-])(commit|merge|cherry-pick|revert|am|rebase|pull|commit-tree|tag|stash|notes|replay|fast-import|hash-object|mktag|replace)([^A-Za-z0-9_-]|$)'
  GIG_SAFE='(^|[^A-Za-z0-9_.-])[Gg][Ii][Tt][[:space:]]+(status|log|diff|show|rev-parse|ls-files|blame|describe|shortlog|cat-file|ls-tree|rev-list|show-ref|for-each-ref|merge-base|version|branch|remote|add|restore|switch|checkout|reset|worktree|reflog|init)([^A-Za-z0-9_-]|$)'
  GIG_GIT='(^|[^A-Za-z0-9_.-])[Gg][Ii][Tt]([^A-Za-z0-9_]|$)'
  GIG_T="$GIG_C"
  while [[ $GIG_T =~ $GIG_SAFE ]]; do
    GIG_T="${GIG_T/"${BASH_REMATCH[0]}"/ }"
  done
  GIG_X='[Ee][Xx][Tt]::|ALLOW_PROTOCOL'
  # an expansion in command position followed by a commit-class word ("$G" mktag, ${G} commit)
  GIG_E='\$[{(]?[A-Za-z_][A-Za-z0-9_]*[})]?["'"'"']?[[:space:]]+(commit|merge|cherry-pick|revert|am|rebase|pull|commit-tree|tag|stash|notes|replay|fast-import|hash-object|mktag|replace)([^A-Za-z0-9_-]|$)'
  if { [[ $GIG_C =~ [Gg][Ii][Tt] ]] && { [[ $GIG_C =~ $GIG_W ]] || [[ $GIG_C =~ $GIG_X ]]; }; } || [[ $GIG_T =~ $GIG_GIT ]] || [[ $GIG_C =~ $GIG_E ]]; then
    echo "git identity guard: python3 not found; a command that may be a commit-class git command is refused (fail closed)" >&2
    exit 2
  fi
  exit 0
fi
exec python3 -I -c "$PYCODE" "$HERE" "$@"
