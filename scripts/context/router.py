#!/usr/bin/env python3
"""router.py - deterministic task-aware context router, SHADOW mode only (context-efficiency plan, WP3).

Purpose : given a hook event (SessionStart, UserPromptSubmit, PreToolUse) and its payload, decide which L3 full
          anchors (`must`: the anchors of the action class, needed at level full before a high-risk action) and
          which L2 cards (`should`: anchors selected for the task) apply, and print the plan as canonical JSON:
          {action_class, action_classes, must, should, pending, reasons, unresolved, budget_chars, catalog_sha256,
           fallback, layers, blocked, blocked_reason, truncated, mode, event, agent, window, should_complete}.
          `should_complete` is the constant false: `should` is a ranked suggestion, never the full set; `none` with a
          null fallback is not safe to act on, only `should` plus an explicit class.
          It makes no model call and no network call, imports only the standard library and is a pure function of
          its inputs and of the tables under config/context and the generated layers under progressive/.
          SHADOW: it records what it would select (hashes only, never prompt or command text) to a log and changes
          nothing that is loaded.  No hook calls it yet (WP4/WP10).
Usage   : router.py --event NAME --payload FILE|- [--agent KEY] [--window N|unknown] [--root DIR]
                    [--shadow-log FILE] [--declare FILE] [--mode shadow]
          router.py --check-data [--root DIR]
Exit    : 0 selected; 2 unreadable input (payload, event, data table, declaration): a bounded fail-closed JSON is
          still printed.  --check-data: 0 ok, 1 a table breaks a limit or names a missing anchor, 2 unreadable.
Fail-closed: when the prompt cannot be resolved the output says so (`unresolved`, `fallback: "bounded"`, layer L1);
          the action class table still applies because it does not read the prompt; an unparseable command that
          contains a high-risk token is `blocked`; an unreadable catalog blocks a high-risk command.  The router
          never lists more than `max_listed_ids` ids (the corpus has 332 cards).
Ceiling : prompt text is cut at `max_prompt_chars` (20,000) and `truncated` is reported; `should` holds at most
          `max_should` ids and the card bytes of `should` stay within `budget_chars`, the rest is `pending`.
Side-effects: appends one JSON line to the shadow log (default $HOME/.local/state/helix-context/router_shadow.jsonl,
          or $HELIX_CONTEXT_SHADOW_LOG); a log that cannot be written never changes the result.
See also: docs/scripts/router.md, tests/context/test_router.sh, scripts/gates/cm_context_router.sh
"""
import argparse
import datetime
import fnmatch
import hashlib
import json
import os
import posixpath
import re
import shlex
import sys
import unicodedata

EVENTS = ("SessionStart", "UserPromptSubmit", "PreToolUse")
SEPARATORS = set(";&|()")
# shell keywords that may start a simple command's segment (if/then/for/do/{ ...)
KEYWORDS = frozenset("if then elif else fi while until do done for select case esac function { } ! time".split())
# command wrappers: name -> options that take a separate argument; the wrapper and its options are cut
PREFIX_ARGS = {
    "sudo": {"-u", "-g", "-C", "-h", "-p", "-r", "-t", "-U", "-D", "-R", "-T", "--user", "--group", "--host",
             "--prompt", "--role", "--type", "--chdir", "--other-user", "--close-from"},
    "doas": {"-u", "-C"}, "env": {"-u", "--unset", "-C", "--chdir"}, "nice": {"-n"}, "ionice": {"-c", "-n", "-p", "-t"},
    "timeout": {"-s", "--signal", "-k", "--kill-after"}, "stdbuf": {"-i", "-o", "-e"}, "nohup": set(), "command": set(),
    "exec": {"-a"}, "setsid": set(), "builtin": set(), "chrt": set(), "xargs": {"-n", "-I", "-P", "-d", "-L", "-s", "-E", "-a", "-l"},
}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "su", "fish", "csh", "tcsh", "ash", "mksh", "pdksh", "oksh", "yash", "rbash", "posh"}
# verbs that start another program from their own arguments: a shell named there is a shell invocation (`podman exec -i c sh`)
RUNNERS = frozenset("busybox podman docker kubectl nsenter chroot lxc systemd-run flock watch script unshare runuser sg newgrp".split())
STDIN_REPL = frozenset("ipython ipython3 jshell pwsh powershell osascript ts-node tsx irb pry clojure bb scala sbt ghci sqlite3".split())
SINKVERBS = frozenset(("at", "batch"))        # read commands from stdin
GIT_ARG = {"-c", "-C", "--git-dir", "--work-tree", "--namespace", "--super-prefix", "--config-env", "--exec-path", "--attr-source"}
# long options (matched by unique prefix, as git and GNU tools accept `--outp` for `--output`) that make a tool run a program
GIT_SUB_CODE = ("upload-pack", "receive-pack", "exec", "ext-diff", "textconv", "open-files-in-pager", "output", "extcmd", "pager")
# environment variables that name a program or a start file: a value other than a plain viewer is code
CODE_ENV = re.compile(r"GIT_(?:SSH|SSH_COMMAND|EXTERNAL_DIFF|PAGER|ASKPASS|PROXY_COMMAND|EDITOR|SEQUENCE_EDITOR|EXEC_PATH|CONFIG\w*)"
                      r"|SSH_ASKPASS|PAGER|MANPAGER|EDITOR|VISUAL|BASH_ENV|ENV|PROMPT_COMMAND|LD_\w+|DYLD_\w+|PYTHONSTARTUP"
                      r"|NODE_OPTIONS|PERL5OPT|RUBYOPT|LESSOPEN|LESSCLOSE|BROWSER|SHELLOPTS|BASHOPTS|PS4|IFS|RSYNC_RSH|TAR_OPTIONS|PATH")
SAFE_ENV_VAL = re.compile(r"(?:|true|false|:|cat|less|more|cat -[A-Za-z]+|less -[A-Za-z]+|(?:\$PATH|\$\{PATH\}|:|/usr/(?:local/)?s?bin|/s?bin|\$HOME/\.local/bin|~/\.local/bin|\$HOME/bin|~/bin)+)")
SSH_ARG = {"-p", "-i", "-l", "-o", "-F", "-J", "-L", "-R", "-D", "-b", "-c", "-e", "-m", "-O", "-Q", "-S", "-W", "-w", "-B", "-E"}
MAX_DEPTH = 4
# Risk tokens.  RISK_NARROW is used per simple command on the healthy path (a command that matched no class but holds
# one is `unresolved`, never a silent none); RISK_BROAD is RISK_NARROW plus plain verbs and is used when the tables
# cannot be read or the command cannot be parsed.  Matched on the decoded command, so a newline or tab is real whitespace.
# Every repetition is bounded and no two unbounded quantifiers can overlap (no quadratic backtracking).
_BEF = r"(?:^|[\s/='\"<>@:,{\[*~\\])"           # characters that may stand before a secret or carrier file name
_AFT = r"(?=$|[\s'\"<>;|&)*{},/:\]~\\])"        # ... and after it (a glob star, a brace, a slash, a colon, a backup tilde)
_GIT = r"(?<![\w-])git(?:\s+(?:-[cC]\s+[^\s-]\S{0,200}|--[\w-]{1,60}(?:=\S{1,200})?|-[A-Za-z])){0,30}\s+"
_TAG_LIST = r"(?:-l|--list|-n\d*|--sort|--contains|--no-contains|--merged|--no-merged|--points-at|--format|-v|--verify)"
# ONE credential boundary, shared by the class table (action_classes.json, checked equal by --check-data), the healthy
# risk check and the fail-closed path: case-insensitive, a glob star or bracket before, a colon, tilde or bracket after.
CRED_SRC = ("(?i:" + _BEF + r"(?:\.env(?:rc|[.-][\w.-]{1,100})?|\.netrc|\.pgpass|\.npmrc|\.pypirc|\.git-credentials|\.my\.cnf"
            r"|api_keys[\w.-]{0,100}|id_(?:rsa|dsa|ecdsa|ed25519)[\w.-]{0,100}|kubeconfig|[\w.-]{0,100}\.(?:pem|p12|pfx|key|jks|keystore)"
            r"|(?:[\w.-]{0,60}[_.-])?(?:secrets?|tokens?)(?:[_.-][\w.-]{0,60})?\.(?:ya?ml|json|toml|ini|txt|env|cfg|conf|xml|csv|properties)"
            r"|\.secrets?)" + _AFT + ")")
SSH_SRC = "(?i:" + _BEF + r"\.(?:ssh|aws|kube|gnupg|azure)(?=$|[\s/'\"<>;|&)*:\]~\\]))"
CRED_SRC2 = ("(?i:/credentials(?![\\w-])|credentials\\.(?:json|ya?ml|ini|toml|txt|xml|csv)\\b|" + _BEF
             + r"(?:\.docker/config\.json|gh/hosts\.yml|\.htpasswd|\.vault-token|[\w.-]{0,100}\.(?:kdbx|tfstate)|etc/(?:shadow|gshadow|sudoers))" + _AFT + ")")
CRED_CMD = (r"(?i:(?<![\w-])(?:gh\s+auth\s+token|printenv\s+\S{0,100}(?:token|secret|key|pass)|kubectl\s+get\s+secrets?"
            r"|security\s+find-\w{1,20}-password|pass\s+show|vault\s+(?:read|kv\s+get)|aws\s+configure\s+get)(?![\w-]))")
GOV_SRC = "(?i:" + _BEF + r"(?:Constitution|CLAUDE|AGENTS|GEMINI|QWEN)\.md" + _AFT + ")"
GATES_SRC = r"scripts/gates(?:/|(?![\w-]))"
_NARROW = [
    r"(?<![\w.-])(?:rm|shred|unlink|chmod|chown|chgrp)(?![\w-])(?:\s+\S{1,200}){0,12}?\s+-(?:[A-Za-z]*[rRfF](?![\w-])|-(?:rec|for|no-pres)[\w-]{0,20})",
    r"(?<![\w.-])rm(?![\w-])(?:\s+\S{1,200}){0,12}?\s+\S{0,200}[*?\[]",          # a glob can name more than the reader sees
    r"(?<![\w.-])(?:truncate|dd\s+\S{1,200}=|wipefs|mkfs\S{0,20})(?![\w-])",
    r"(?<![\w.-])mv(?![\w-])(?:\s+\S{1,200}){1,12}?\s+/dev/null(?![\w-])",
    r"(?<![\w.-])find\b(?:\s+\S{1,200}){0,60}?\s+-(?:delete|exec|execdir|ok|okdir)\b",
    r"(?<![\w.-])rsync\b",
    r"(?<![\w.-])(?:sed|perl)(?:\s+\S{1,100}){0,6}?\s+-[A-Za-z]*i(?![\w-])",          # in-place edit of files whose names the text may not show
    _GIT + r"(?:push|merge|pull|reset|rebase|clean|rm|apply|am|send-pack|filter-branch|update-ref|prune"
           r"|tag\s+(?!" + _TAG_LIST + r"(?:\s|=|$))\S|tag(?:\s+\S{1,100}){0,6}?\s+(?:-[A-Za-z]*[dfas]\b|--delete|--force|--annotate|--sign)"
           r"|submodule\s+(?:deinit|rm)|stash\s+(?:drop|clear)|branch\s+(?:-[A-Za-z]*[dDmM]\b|--delete|--move)"
           r"|worktree\s+(?:remove|prune)|reflog\s+(?:expire|delete)|remote\s+(?:remove|rm|set-url)"
           r"|(?:checkout|restore|switch)(?:\s+\S{1,200}){0,8}?\s+(?:--(?=\s|$)|-f\b|--force|--source|--theirs|--ours|\.(?=\s|$)))(?![\w-])",
    _GIT + r"[$`]",
    r"(?<![\w-])git\s+-c\s+alias\.",
    r"(?:^|[;&|(\n])[ \t]{0,20}\{[^\s{}]{1,200},[^\s{}]{1,200}\}",          # brace expansion as the command word
    r"(?<![\w-])gh(?:\s+(?:-R|--repo)\s+\S{1,200}){0,5}\s+(?:pr\s+merge|release|api|repo\s+(?:delete|archive|rename|edit)|secret|ssh-key|gpg-key|workflow\s+(?:run|enable|disable))\b",
    r"(?<![\w-])(?:podman|docker|buildah|skopeo|crane)(?:\s+\S{1,100}){0,5}?\s+push(?![\w-])",
    r"(?<![\w-])make(?:\s+\S{1,100}){0,6}?\s+(?:deploy|release|flash|publish|push)(?![\w-])",
    r"(?:^|[;&|(\n])[ \t]{0,20}(?:\./)?(?:\S{0,200}/)?(?:deploy|flash|release|push_all_upstreams|commit-push-all)\S*",
    r"(?<![\w-])(?:shutil\.rmtree|rmtree|os\.(?:remove|unlink|rmdir|removedirs|system|popen)|subprocess|Popen|child_process"
    r"|execSync|spawnSync|rmSync|rimraf|FileUtils\.(?:rm|remove)\w{0,10}|File\.(?:delete|unlink)|Dir\.(?:rmdir|delete|unlink)|fs\.rm)(?![\w-])",
    r"(?<![\w.-])(?:unlink|rmdir)(?:\s*\(|\s+[\"'$@])",                                    # perl, php and ruby delete calls
    r"\$\{?IFS\b",
    GATES_SRC,
    r"(?:^|[\s/='\"])[A-Z][\w-]{0,40}\*[\w.*-]{0,40}\.md\b|\{(?:[A-Z]\w{0,20},){1,6}[A-Z]\w{0,20}\}\.md",
    CRED_SRC, SSH_SRC, CRED_SRC2, CRED_CMD, GOV_SRC,
]
_BROAD_EXTRA = [
    r"(?<![\w.-])(?:rm|shred|unlink|chmod|chown|chgrp|truncate|dd|wipefs|mkfs\S{0,20})(?![\w-])",
    _GIT + r"(?:push|merge|pull|tag|rm|clean|reset|rebase|submodule\s+(?:deinit|rm))(?![\w-])",
    r"(?:Constitution|CLAUDE|AGENTS|GEMINI|QWEN)\.md\b|scripts/gates",
    r"(?<![\w.-])(?:sed|perl)(?:\s+\S{1,100}){0,6}?\s+-[A-Za-z]*i\b",      # in-place edit of files whose names the text may not show
]
RISK_NARROW = re.compile("|".join(_NARROW))
BUILTIN_HIGH_RISK = re.compile("|".join(_NARROW + _BROAD_EXTRA))
SINK = "<shell-reads-stdin>"      # marker segment: a shell (or at, ssh without a command) that runs what is piped to it
OPTCODE = "<option-may-run-code>"  # marker segment: an option value that the tool itself runs (git -c core.pager, ssh -o ProxyCommand)
SENTINELS = (SINK, OPTCODE)
# interpreters that read their program from stdin when given no script, no -c/-e and no module
INTERPS = frozenset("python python3 node nodejs ruby perl php lua Rscript deno bun tclsh".split())


def norm_prog(v):
    """A versioned program name without its version (`python3.11` -> `python`, `bash5` -> `bash`)."""
    return re.sub(r"[-_.]?\d[\d.]*$", "", v) if v else v

# options of "read-only" tools that write a file or run a program: a reader that holds one is not exempt
READER_CODE_LONG = ("output", "compress-program", "pre", "pre-glob", "ext-diff", "textconv", "exec", "exec-path", "external-diff",
                    "open-files-in-pager", "upload-pack", "pager", "hostname-bin", "extcmd", "to-command")


def long_opt_is(tok, names):
    """True when tok is a long option whose name is a prefix of one of `names` (git and GNU tools accept `--outp`)."""
    if not tok.startswith("--"):
        return False
    nm = tok[2:].split("=", 1)[0]
    return bool(nm) and any(c.startswith(nm) for c in names)

# commands that only read the heredoc or here-string they receive (its text is data, never code)
DATA_RECEIVERS = frozenset("cat tee grep egrep fgrep rg wc sort uniq head tail cut tr nl od hexdump column fold fmt jq yq diff cmp mail sendmail".split())
GIT_C_SAFE = re.compile(r"(?i)(?:user\.(?:name|email)|color\.[\w.-]+|core\.(?:quotepath|autocrlf|abbrev|whitespace)|advice\.[\w.-]+|http\.sslverify|safe\.directory)=")
GIT_CFG_CODE = re.compile(r"(?i)(?:core\.(?:pager|editor|sshcommand|hookspath|fsmonitor|askpass|gitproxy)|alias\.|diff\.[\w.-]{0,60}(?:external|textconv|command)|merge\.[\w.-]{0,60}driver|credential\.helper|filter\.[\w.-]{0,60}(?:clean|smudge|process)|sequence\.editor|pager\.|difftool\.[\w.-]{0,60}cmd|mergetool\.[\w.-]{0,60}cmd)")
SSH_O_CODE = re.compile(r"(?i)(?:command|proxyjump|proxyusefdpass|include|match|exec|permitlocal|knownhosts|\$|`)")
# read-only verbs: a command that starts with one of them (and writes nowhere) is not a risk by its words alone;
# a credential or governance file named there is still classified by the class table first
READERS = re.compile(r"(?:cat|bat|head|tail|less|more|ls|ll|tree|wc|stat|file|du|nl|od|hexdump|strings|column|sort|uniq|cut|jq|yq"
                     r"|grep|egrep|fgrep|rg|ag|diff|cmp|realpath|dirname|basename|readlink|which|type|test|shellcheck"
                     r"|sed\s+-n|bash\s+-n|git\s+(?:log|diff|show|status|blame|ls-files|grep|cat-file|rev-parse|rev-list|describe|shortlog|commit)"
                     r")(?=\s|$)")
GATE_RUN = re.compile(r"(?:\./|\S{0,200}/)?scripts/gates/\S{1,200}(?:\s|$)|(?:python[0-9.]*|node|ruby|perl|bash|sh)\s+(?:\./|\S{0,200}/)?scripts/gates/\S{1,200}(?:\s|$)")  # the script path only; analyse_command reads what follows it
REDIRECT = re.compile(r"(?:^|\s)\d{0,2}(?:>|&>)")
CONFIDENT_SCORE = 3     # card-word overlap below which, with no pin hit, a prompt selection is low confidence (fallback)
RISK_SCAN_CHARS = 100000   # the risk scan never reads more than this many characters (bounded time)
KNOWN_TOOLS_DEFAULT = ()
STOP = frozenset("that this with from have will your what when where which should would could about into than "
                 "then them they their there these those been being were does done make made just also only "
                 "more most some such very like need want please using used use able".split())


class DataError(Exception):
    pass


def jload(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError, RecursionError) as exc:
        raise DataError("%s: %s" % (os.path.basename(path), type(exc).__name__))


def id_key(i):
    return tuple((0, int(p)) if p.isdigit() else (1, p) for p in re.findall(r"\d+|[A-Za-z_]+", i))


REQUIRED_CLASSES = ("recursive-delete", "push", "merge-main", "release", "credential", "governance-edit",
                    "component-removal")


def _need(ok, msg):
    if not ok:
        raise DataError("table shape: " + msg)


def _strs(v):
    return isinstance(v, list) and all(isinstance(x, str) for x in v)


def _int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def validate_shape(d):
    """Every key the router reads must exist with the right type; a malformed table is a DataError, never a crash."""
    cl = d["classes"]
    _need(isinstance(cl, dict), "action_classes is not an object")
    _need(isinstance(cl.get("limits"), dict) and all(_int(cl["limits"].get(k)) for k in
          ("max_must", "max_bytes", "warn_bytes")), "action_classes.limits")
    for k in ("high_risk_tokens", "path_tools", "known_tools"):
        _need(_strs(cl.get(k)), "action_classes." + k)
    _need(isinstance(cl.get("classes"), list) and cl["classes"], "action_classes.classes is empty or not a list")
    names = []
    for c in cl["classes"]:
        _need(isinstance(c, dict) and isinstance(c.get("name"), str) and _strs(c.get("must"))
              and _strs(c.get("commands", [])) and _strs(c.get("paths", [])), "a class lacks name, must, commands or paths")
        pc = c.get("path_commands", [])
        _need(_strs(pc if isinstance(pc, list) else [pc]), "class path_commands")
        names.append(c["name"])
    _need(len(set(names)) == len(names), "duplicate class name")
    miss = [n for n in REQUIRED_CLASSES if n not in names]
    _need(not miss, "required classes missing: %s" % ",".join(miss))
    b = d["budgets"]
    _need(isinstance(b, dict) and all(_int(b.get(k)) and b[k] > 0 for k in
          ("max_prompt_chars", "max_listed_ids", "max_command_chars")), "budgets limits")
    _need(isinstance(b.get("tiers"), list) and b["tiers"] and all(
        isinstance(t, dict) and _int(t.get("min_window")) and _int(t.get("budget_chars")) for t in b["tiers"]), "budget tiers")
    r = d["rules"]
    _need(isinstance(r, dict) and isinstance(r.get("limits"), dict) and all(_int(r["limits"].get(k)) for k in
          ("max_should", "per_group", "total_ranked")), "governance_rules.limits")
    _need(isinstance(r.get("pins"), list) and all(
        isinstance(p, dict) and isinstance(p.get("id"), str) and _strs(p.get("any")) and _strs(p.get("should"))
        for p in r["pins"]), "governance_rules.pins")
    _need(isinstance(d["triggers"], dict) and all(_strs(v) for v in d["triggers"].values()), "group triggers")
    _need(isinstance(d["paths"], list) and all(
        isinstance(p, dict) and isinstance(p.get("name"), str) and _strs(p.get("globs")) and _strs(p.get("should", []))
        for p in d["paths"]), "path classes")
    _need(isinstance(d["groups"], dict) and d["groups"], "index groups empty")
    _need(d["cards"], "card catalog empty")
    for i, c in d["cards"].items():
        _need(isinstance(i, str) and isinstance(c, dict) and isinstance(c.get("text"), str)
              and isinstance(c.get("rule", ""), str), "a card lacks id, text or rule")


def load_data(root):
    cfg = os.path.join(root, "config", "context")
    prog = os.path.join(root, "progressive")
    d = {}
    try:
        with open(os.path.join(prog, "cards.json"), "rb") as fh:
            raw = fh.read()
    except OSError as exc:
        raise DataError("cards.json: %s" % exc)
    d["catalog_sha256"] = hashlib.sha256(raw).hexdigest()
    try:
        cards = json.loads(raw.decode("utf-8"))["cards"]
        d["cards"] = {c["id"].lstrip("\u00a7"): c for c in cards}
    except (ValueError, KeyError, TypeError, AttributeError, RecursionError) as exc:
        raise DataError("cards.json: %s" % type(exc).__name__)
    groups, cur = {}, None
    try:
        with open(os.path.join(prog, "index.md"), encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("## "):
                    cur = line[3:].strip()
                    groups[cur] = []
                elif line.startswith("ids: ") and cur:
                    groups[cur] = [x for x in line[5:].strip().split(",") if x]
    except (OSError, ValueError) as exc:
        raise DataError("index.md: %s" % type(exc).__name__)
    d["groups"] = groups
    try:
        d["triggers"] = jload(os.path.join(cfg, "group_triggers.json"))["groups"]
        d["classes"] = jload(os.path.join(cfg, "action_classes.json"))
        d["budgets"] = jload(os.path.join(cfg, "budgets.json"))
        d["paths"] = jload(os.path.join(cfg, "path_classes.json"))["classes"]
        d["rules"] = jload(os.path.join(cfg, "governance_rules.json"))
    except (KeyError, TypeError, AttributeError) as exc:
        raise DataError("table shape: %s" % type(exc).__name__)
    try:
        validate_shape(d)
        for c in d["classes"]["classes"]:
            c["_cmd"] = [re.compile(x) for x in c.get("commands", [])]
            pc = c.get("path_commands", [])
            c["_pcmd"] = [re.compile(x) for x in (pc if isinstance(pc, list) else [pc])]
    except re.error as exc:
        raise DataError("table shape: bad regex")
    except DataError:
        raise
    except Exception as exc:
        raise DataError("table shape: %s" % type(exc).__name__)
    return d


_TERM = {}


def term_re(term):
    r = _TERM.get(term)
    if r is None:
        body = re.escape(term).replace("\\ ", r"\s+").replace("\\-", r"[-\s]")
        suffix = r"(?:s|es|d|ed|ing)?" if re.fullmatch(r"[a-z]+", term) else ""
        r = re.compile(r"(?<!\w)" + body + suffix + r"(?!\w)")
        _TERM[term] = r
    return r


def normalize(text):
    t = unicodedata.normalize("NFKC", text)
    t = "".join(ch for ch in t if unicodedata.category(ch) != "Cf")
    return re.sub(r"\s+", " ", t.casefold()).strip()


def non_latin(text):
    letters = [ch for ch in text if unicodedata.category(ch).startswith("L")]
    if len(letters) < 3:
        return False
    latin = sum(1 for ch in letters if unicodedata.name(ch, "").startswith("LATIN"))
    return latin / len(letters) < 0.5


# ---------------------------------------------------------------- command analysis
_ANSI = {"a": "\a", "b": "\b", "e": "\x1b", "E": "\x1b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v"}


def ansi_decode(body):
    """The text of a $'...' word with its backslash escapes decoded (an unknown escape keeps its character)."""
    def rep(m):
        e = m.group(1)
        try:
            if e[0] in _ANSI:
                return _ANSI[e[0]]
            if e[0] == "x" and len(e) > 1:
                return chr(int(e[1:], 16))
            if e[0] in "uU" and len(e) > 1:
                return chr(int(e[1:], 16))
            if e[0] in "01234567":
                return chr(int(e, 8) & 0xFF)
        except (ValueError, OverflowError):
            return ""
        return e[0]
    return re.sub(r"\\(x[0-9A-Fa-f]{1,2}|[0-7]{1,3}|u[0-9A-Fa-f]{1,4}|U[0-9A-Fa-f]{1,8}|.)", rep, body, flags=re.S)


HD_OPEN = re.compile(r"<<-?[ \t]*(?:'([^'\n]*)'|\"([^\"\n]*)\"|\\?([A-Za-z0-9_]+))")


def skip_paren(cmd, j):
    """Index just after the `)` that closes a `$(` whose body starts at cmd[j]: quotes, nested `$(`, backticks and
    backslashes inside it are read with their own state, so `"$(echo "it's")"` does not open a single quote."""
    n, depth, pend = len(cmd), 1, []
    while j < n:
        ch = cmd[j]
        if ch == "\\":
            j += 2
        elif ch == "<" and cmd.startswith("<<", j) and not cmd.startswith("<<<", j) and not cmd.startswith("<<(", j):
            m = HD_OPEN.match(cmd, j)       # a heredoc inside the group: its body is text, its quotes are not quotes
            if m:
                pend.append((m.group(1) or m.group(2) or m.group(3), "-" in m.group(0)[:3]))
                j = m.end()
            else:
                j += 2
        elif ch == "\n" and pend:
            j += 1
            while pend and j < n:
                dl, dash = pend.pop(0)
                while j < n:
                    e = cmd.find("\n", j)
                    e = n if e < 0 else e
                    line = cmd[j:e]
                    j = min(e + 1, n)
                    if (line.lstrip("\t") if dash else line) == dl:
                        break
        elif ch == "'":
            k = cmd.find("'", j + 1)
            j = n if k < 0 else k + 1
        elif ch == '"':
            j += 1
            while j < n and cmd[j] != '"':
                if cmd[j] == "\\":
                    j += 2
                elif cmd.startswith("$(", j):
                    j = skip_paren(cmd, j + 2)
                else:
                    j += 1
            j += 1
        elif ch == "`":
            k = j + 1
            while k < n and cmd[k] != "`":
                k += 2 if cmd[k] == "\\" else 1
            j = k + 1
        elif cmd.startswith("$(", j):
            j = skip_paren(cmd, j + 2)
        elif ch == "(":
            depth += 1
            j += 1
        elif ch == ")":
            depth -= 1
            j += 1
            if depth == 0:
                return j
        else:
            j += 1
    return n


def nested_end(cmd, i):
    """End index of a `$(...)`, `${...}` or backtick group that opens at cmd[i] inside double quotes (its quotes belong
    to the group, not to the outer string), or None when cmd[i] opens none."""
    n = len(cmd)
    if cmd.startswith("$((", i):
        return None
    if cmd.startswith("$(", i):
        return skip_paren(cmd, i + 2)
    if cmd.startswith("${", i):
        j = i + 2
        while j < n and cmd[j] != "}":
            if cmd[j] == "\\":
                j += 2
            elif cmd[j] == "'":
                k = cmd.find("'", j + 1)
                j = n if k < 0 else k + 1
            elif cmd[j] == '"':
                j += 1
                while j < n and cmd[j] != '"':
                    j += 2 if cmd[j] == "\\" else 1
                j += 1
            elif cmd.startswith("$(", j):
                j = skip_paren(cmd, j + 2)
            else:
                j += 1
        return min(j + 1, n)
    if cmd[i] == "`":
        k = i + 1
        while k < n and cmd[k] != "`":
            k += 2 if cmd[k] == "\\" else 1
        return min(k + 1, n)
    return None


def preprocess(cmd):
    """(code, comments): cmd with every unquoted `# comment` cut out (an apostrophe in a comment must not open a quote
    that swallows the lines after it) and every $'...' word decoded into a plain single-quoted word. The comment texts
    are returned too: they are scanned for risk words, never trusted as inert (a quote state read wrongly must not
    hide a command)."""
    out, comments, i, n, q = [], [], 0, len(cmd), None
    while i < n:
        ch = cmd[i]
        if q == "'":
            out.append(ch)
            q = None if ch == "'" else q
            i += 1
        elif q == '"':
            if ch == "\\" and i + 1 < n:
                out.append(cmd[i:i + 2])
                i += 2
                continue
            j = nested_end(cmd, i)
            if j is not None:
                out.append(cmd[i:j])
                i = j
                continue
            out.append(ch)
            q = None if ch == '"' else q
            i += 1
        elif ch == "\\" and i + 1 < n:
            out.append(cmd[i:i + 2])
            i += 2
        elif ch in "'\"":
            q = ch
            out.append(ch)
            i += 1
        elif ch == "$" and cmd.startswith("$'", i):
            j = i + 2
            while j < n and cmd[j] != "'":
                j += 2 if cmd[j] == "\\" else 1
            body = cmd[i + 2:j]
            out.append("'" + ansi_decode(body).replace("'", "'\\''") + "'")
            i = j + 1
        elif ch == "#" and (i == 0 or cmd[i - 1] in " \t\n;&|("):
            j = cmd.find("\n", i)
            j = n if j < 0 else j
            comments.append(cmd[i + 1:j])
            i = j
        else:
            out.append(ch)
            i += 1
    return "".join(out), comments


def plain_print(cmd):
    """True only when the WHOLE call is one echo or printf with nothing that can run or write: no pipe, redirect,
    process substitution, command substitution, backtick, comment, newline, `$'`, brace group, semicolon or
    backslash outside single quotes. Anything else is code-capable and gets no echo exemption."""
    s = cmd.strip()
    if not re.match(r"(?:echo|printf)(?=\s|$)", s) or "\n" in s or "\r" in s:
        return False
    q = None
    for i, ch in enumerate(s):
        if q == "'":
            q = None if ch == "'" else q
        elif q == '"':
            if ch in "`\\" or s.startswith("$(", i) or s.startswith("${", i):
                return False
            q = None if ch == '"' else q
        elif ch in "'\"":
            q = ch
        elif ch in "|&;<>()`#\\{}$":
            return False
    return q is None


def strip_redirs(toks, removed=None):
    """Tokens without redirection operators and their targets (`2>&1`, `> log`); a here-string or heredoc operator
    and its word are kept, because that word is a script. The removed tokens are appended to `removed` (a list):
    the caller scans them, because a redirect target can be a governance file, a credential or a gate script."""
    out, i, n = [], 0, len(toks)
    rm = removed if removed is not None else []
    while i < n:
        t = toks[i]
        if re.fullmatch(r"<<-?|<<<", t):
            out.append(t)
            i += 1
        elif re.fullmatch(r"[<>&]+", t):
            rm += toks[i:i + 2]
            i += 2
        elif t.isdigit() and i + 1 < n and re.fullmatch(r"[<>&]+", toks[i + 1]) and not re.fullmatch(r"<<-?|<<<", toks[i + 1]):
            rm += toks[i:i + 3]
            i += 3
        else:
            out.append(t)
            i += 1
    return out


def heredoc_delim(cmd, i):
    """(delimiter, dash, quoted, end) of the heredoc operator at cmd[i:], or None. The delimiter word may be several
    pieces joined (`E"O"F`, `E'O'F`, `\\EOF`, `$'E'`): bash joins them and removes the quotes, and any quoting makes
    the body literal. Taking only the first piece let a later line equal to it end the body early."""
    m = re.compile(r"<<(-?)[ \t]*").match(cmd, i)
    j, n, parts, quoted = m.end(), len(cmd), [], False
    while j < n and cmd[j] not in " \t\n;&|()<>":
        ch = cmd[j]
        if ch == "'":
            k = cmd.find("'", j + 1)
            if k < 0:
                return None
            parts.append(cmd[j + 1:k])
            quoted, j = True, k + 1
        elif ch == '"':
            k, buf = j + 1, []
            while k < n and cmd[k] != '"':
                if cmd[k] == "\\" and k + 1 < n and cmd[k + 1] in '"\\$`':
                    k += 1
                buf.append(cmd[k])
                k += 1
            if k >= n:
                return None
            parts.append("".join(buf))
            quoted, j = True, k + 1
        elif ch == "\\":
            if j + 1 >= n:
                return None
            parts.append(cmd[j + 1])
            quoted, j = True, j + 2
        elif ch == "$" and cmd.startswith("$'", j):
            k = j + 2
            while k < n and cmd[k] != "'":
                k += 2 if cmd[k] == "\\" else 1
            if k >= n:
                return None
            parts.append(ansi_decode(cmd[j + 2:k]))
            quoted, j = True, k + 1
        else:
            parts.append(ch)
            j += 1
    d = "".join(parts)
    if not d or len(d) > 200 or "\n" in d:
        return None
    return d, m.group(1) == "-", quoted, j


def extract_heredocs(cmd):
    """(code, docs): cmd with every heredoc body and its terminator line removed, and docs = [(receiver words, delimiter
    quoted?, body, rest of the operator line, the code before the operator)]. A quote opened in a heredoc body (an apostrophe in prose) must never swallow the commands after it,
    so the bodies are cut with a scanner that knows quotes, comments and arithmetic, before anything else reads cmd.
    Raises ValueError when a heredoc has no terminator line."""
    out, docs, pend = [], [], []
    i, n, q, line_start = 0, len(cmd), None, 0
    while i < n:
        ch = cmd[i]
        if q == "'":
            if ch == "'":
                q = None
        elif q == '"':
            if ch == "\\" and i + 1 < n:
                out.append(cmd[i:i + 2])
                i += 2
                continue
            j = nested_end(cmd, i)
            if j is not None:
                out.append(cmd[i:j])
                i = j
                continue
            if ch == '"':
                q = None
        elif ch == "\\" and i + 1 < n:
            out.append(cmd[i:i + 2])
            i += 2
            continue
        elif ch == "$" and cmd.startswith("$'", i):          # $'...' has backslash escapes: \' does not close it
            j = i + 2
            while j < n and cmd[j] != "'":
                j += 2 if cmd[j] == "\\" else 1
            out.append(cmd[i:j + 1])
            i = j + 1
            continue
        elif ch in "'\"":
            q = ch
        elif ch == "#" and (i == 0 or cmd[i - 1] in " \t\n;&|("):
            j = cmd.find("\n", i)
            j = n if j < 0 else j
            out.append(cmd[i:j])
            i = j
            continue
        elif cmd.startswith("$((", i):
            j = cmd.find("))", i + 3)
            j = n if j < 0 else j + 2
            out.append(cmd[i:j])
            i = j
            continue
        elif ch == "<" and cmd.startswith("<<", i) and not cmd.startswith("<<<", i) and not cmd.startswith("<<<", i - 1 if i else 0):
            dl = heredoc_delim(cmd, i)
            if dl is None:
                raise ValueError("heredoc delimiter cannot be read")
            delim, dash, quoted, end = dl
            if quoted or not delim[0].isdigit():      # `(( x = 1<<3 ))` is a shift, not a heredoc
                recv = re.split(r"[;&|(]", cmd[line_start:i])[-1].split()
                eol = cmd.find("\n", end)
                pend.append((delim, dash, quoted, recv, cmd[end:n if eol < 0 else eol], len(out)))
                out.append(cmd[i:end])
                i = end
                continue
        elif ch == "\n":
            out.append(ch)
            i += 1
            line_start = i
            for delim, dash, quoted, recv, rest, at in pend:
                body = []
                while True:
                    if i >= n:
                        raise ValueError("heredoc without terminator")
                    j = cmd.find("\n", i)
                    ln = cmd[i:n if j < 0 else j]
                    i = n if j < 0 else j + 1
                    if (ln.lstrip("\t") if dash else ln) == delim:
                        break
                    body.append(ln)
                    if j < 0:
                        raise ValueError("heredoc without terminator")
                docs.append((recv, quoted, "\n".join(body), rest, at))
            pend = []
            line_start = i
            continue
        out.append(ch)
        i += 1
    if pend:
        raise ValueError("heredoc without body")
    code = "".join(out)
    # `at` was the length of `out` when the operator was read; the text before it is what can open a group around the body
    pre = []
    for recv, quoted, body, rest, at in docs:
        pre.append((recv, quoted, body, rest, "".join(out[:at])))
    return code, pre


# files that are plainly prose: another tool runs a json, yaml or out file (CI workflow, package.json, settings), so they are not listed
PROSE_TARGET = re.compile(r"(?i)(?:/dev/(?:null|stdout|stderr)|.{0,200}\.(?:md|txt|log|rst|csv|patch|diff))")
# a shell, an interpreter or a loader that may run a file written in the same command (`cat > run.txt <<E ...; bash run.txt`)
RUNS_FILE = re.compile(r"(?:^|[\s;&|(])(?:bash|sh|zsh|dash|ksh|mksh|ash|source|\.|python[\d.]*|perl|ruby|node|php|exec|eval|xargs)(?=\s)")
# a group, a compound command or an `exec` redirect: a redirect after the body or an earlier `exec >` can send a heredoc body to a file the operator line does not show
UNSEEN_CTX = re.compile(r"(?m)(?:^|[;&|]|\b(?:then|do|else))[ \t]*[{(]|(?<![\w$-])(?:if|while|until|for|case|select)(?![\w-])|\bexec[ \t]+\d*(?:>>?|&>)|\\\n")
PROSE_OUTER = re.compile(r"(?:git(?:\s+-\S+)*\s+(?:commit|tag|notes|stash|merge)|gh\s+(?:pr|issue|release|gist)|glab|echo|printf)(?=\s|$)")


def heredoc_sink(recv, rest, code="", unseen=False):
    """True when the output of the command that receives a heredoc can become code or leave the command: it is piped
    on, written to a file that is not plainly prose (`cat > run.sh`, `tee .git/hooks/x`), has no readable target, sits in
    a group or compound command or under an `exec` redirect (`unseen`: the redirect that decides may come after the body),
    or is written to a prose-named file that the same command also runs (`cat > run.txt <<E ...; bash run.txt`)."""
    if re.search(r"\|", rest) or rest.rstrip().endswith("\\"):
        return True
    toks = list(recv) + rest.split()
    targets, i = [], 0
    while i < len(toks):
        m = re.fullmatch(r"\d*(>>?|&>>?|>\|)(.*)", toks[i])
        if m and not re.fullmatch(r"\d*>&(?:\d+|-)", toks[i]):
            if m.group(2):
                targets.append(m.group(2))
                i += 1
            else:
                targets.append(toks[i + 1] if i + 1 < len(toks) else "")
                i += 2
            continue
        i += 1
    w, _, _ = strip_prefix(list(recv))
    if w and os.path.basename(w[0]) == "tee":
        targets += [x for x in w[1:] if not x.startswith("-")]
    clean = [re.sub(r"^['\"]|['\";&|)]+$", "", t) for t in targets]
    if any(not PROSE_TARGET.fullmatch(t) for t in clean):
        return True
    w0 = os.path.basename(w[0]) if w else ""
    if unseen and (w0 in DATA_RECEIVERS or not w):
        return True
    return any(t and not t.startswith("/dev/") and code.count(t) >= 2 and RUNS_FILE.search(code) for t in clean)


def doc_strings(recv, quoted, body, depth, rest="", in_subst=False, code="", unseen=False):
    """Strings and flags for one heredoc body. A shell receiver runs the body; another interpreter or an unknown
    receiver may run it, so a body that holds a risk token is reported; a known data receiver (cat, git commit, tee ...)
    only reads it, unless its output can become code (written to a file that is not prose, piped on, or used as an
    argument inside a substitution such as `python3 -c "$(cat <<E ...)"`), or the delimiter is unquoted, when `$(...)`
    and backticks in the body still run. A body handed to a non-shell program is also kept as a plain string, so the
    shell reader exemption never applies to code written in another language."""
    toks, _, _ = strip_prefix(recv)
    v = os.path.basename(toks[0]) if toks and toks[0].startswith("/") else (toks[0] if toks else "")
    vn = norm_prog(v)
    data = v in DATA_RECEIVERS or (v == "git" and any(t in ("commit", "tag", "notes", "stash") for t in toks[1:4])) \
        or (v == "gh" and "--body-file" in toks or v == "gh" and "-F" in toks)
    out, ind = [], False
    if not quoted:
        spans, cut = substitution_spans(body)
        ind = ind or cut
        for _, _, inner in spans:
            if inner.strip():
                try:
                    o, i2 = analyse(inner, depth + 1)
                except ValueError:
                    o, i2 = [inner.strip()], True
                out += o
                ind = ind or i2
    sink = in_subst or heredoc_sink(recv, rest, code, unseen)
    if data and not sink and vn not in SHELLS:
        return out, ind
    risky = bool(RISK_NARROW.search(body[:RISK_SCAN_CHARS]))
    if vn in SHELLS or vn in INTERPS or v in RUNNERS or not toks or (data and sink):
        try:
            o, i2 = analyse(body[:RISK_SCAN_CHARS] if sink else body, depth + 1)
        except ValueError:
            o, i2 = [body.strip()], True
        out, ind = out + o, ind or i2
    if vn not in SHELLS and risky:
        out.append(body[:RISK_SCAN_CHARS])
        ind = True
    return out, ind


def split_lines(cmd):
    """An unquoted newline ends a command like `;`; a backslash-newline is a continuation."""
    out, q, i, n = [], None, 0, len(cmd)
    while i < n:
        ch = cmd[i]
        if q is None:
            if ch == "\\" and i + 1 < n:
                if cmd[i + 1] != "\n":
                    out.append(cmd[i:i + 2])
                i += 2
                continue
            if ch in "'\"":
                q = ch
            elif ch == "\n":
                out.append(" ; ")
                i += 1
                continue
        elif q == "'":
            if ch == "'":
                q = None
        else:
            if ch == "\\" and i + 1 < n:
                out.append(cmd[i:i + 2])
                i += 2
                continue
            if ch == '"':
                q = None
        out.append(ch)
        i += 1
    return "".join(out)


_REDIR_OPS = ("<<<", "<<-", "&>>", "<<", ">>", ">&", "<&", "<>", ">|", "&>", ">", "<")


def punct_pieces(t):
    """The pieces of a run of operator characters (`;>`, `&&</`, `|&`): ("sep", None) for a command separator and
    ("tok", op) for a redirection operator, so that a redirect glued to a separator never swallows the next command."""
    out, i, n = [], 0, len(t)
    while i < n:
        if t.startswith(("&&", "||", "|&"), i):
            out.append(("sep", None))
            i += 2
        elif t[i] in SEPARATORS and not t.startswith("&>", i):
            out.append(("sep", None))
            i += 1
        else:
            op = next((o for o in _REDIR_OPS if t.startswith(o, i)), t[i])
            out.append(("tok", ">" if op == ">|" else op))
            i += len(op)
    return out


def split_segments(cmd):
    """Token lists of the simple commands of cmd. Raises ValueError when cmd cannot be parsed."""
    lex = shlex.shlex(split_lines(cmd), posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    lex.commenters = ""
    segs, cur = [], []
    for t in list(lex):
        if t and set(t) <= set(";&|()<>") and set(t) & set(";&|()"):
            for kind, op in punct_pieces(t):
                if kind == "sep":
                    if cur:
                        segs.append(cur)
                    cur = []
                else:
                    cur.append(op)
        else:
            cur.append(t)
    if cur:
        segs.append(cur)
    return segs


def substitution_spans(cmd):
    """Top-level (start, end, body) of $(...), <(...), >(...) and backtick substitutions, found outside single quotes
    and also inside double quotes (an apostrophe inside double quotes is a plain character). The second result is
    True when the 64-span ceiling cut the scan (the rest of the command was not inspected)."""
    res, i, n, sq, dq = [], 0, len(cmd), False, False
    while i < n:
        if len(res) >= 64:
            return res, True
        ch = cmd[i]
        if sq:
            sq = ch != "'"
        elif ch == "\\":
            i += 2
            continue
        elif ch == "'" and not dq:
            sq = True
        elif ch == '"':
            dq = not dq
        elif cmd.startswith("$(", i) or (not dq and (cmd.startswith("<(", i) or cmd.startswith(">(", i))):
            depth, j = 1, i + 2
            while j < n and depth:
                depth += (cmd[j] == "(") - (cmd[j] == ")")
                j += 1
            res.append((i, j, cmd[i + 2:j - 1] if depth == 0 else cmd[i + 2:]))
            i = j
            continue
        elif ch == "`":
            j = i + 1
            while j < n and cmd[j] != "`":
                j += 2 if cmd[j] == "\\" else 1
            res.append((i, j + 1, cmd[i + 1:j]))
            i = j + 1
            continue
        i += 1
    return res, False


SUBST = "__SUBST__"


def mask_substitutions(cmd, spans):
    """cmd with every substitution replaced by a placeholder word, so that `$(echo x) -rf y` shows a verb that is
    only known at run time instead of splitting at its parentheses."""
    out, pos = [], 0
    for st, en, _ in spans:
        out.append(cmd[pos:st])
        out.append(SUBST)
        pos = en
    out.append(cmd[pos:])
    return "".join(out)


def strip_prefix(tokens, dropped=None):
    """Cut env assignments, shell keywords, wrappers (sudo, env, nice, timeout, xargs, ...) and their options.
    Returns (tokens, indirect, values of the cut assignments); the cut options and their values are appended to
    `dropped` (a list) so that the caller can scan what was removed."""
    i, n, ind, vals = 0, len(tokens), False, []
    dr = dropped if dropped is not None else []
    while i < n:
        t = tokens[i]
        b = os.path.basename(t) if t.startswith("/") else t
        if re.match(r"^[A-Za-z_]\w*=", t):
            vals.append(t.split("=", 1)[1])
            dr.append(t)
            i += 1
        elif b in KEYWORDS:
            i += 1
        elif b in PREFIX_ARGS:
            takes = PREFIX_ARGS[b]
            ind = ind or b == "xargs"
            i += 1
            while i < n and tokens[i].startswith("-") and len(tokens[i]) > 1:
                o = tokens[i]
                dr.append(o)
                i += 1
                if o == "--":
                    break
                if o in takes:
                    dr += tokens[i:i + 1]
                    i += 1
                elif b == "env" and re.match(r"-[A-Za-z]*S|--split-string", o):
                    dr.append(OPTCODE)          # env -S 'cmd': the option value is a command line
            if b == "timeout" and i < n and re.match(r"^\d", tokens[i]):
                dr.append(tokens[i])
                i += 1
        else:
            break
    return tokens[i:], ind, vals


def emit_dropped(out, dr):
    """The text a wrapper, option or redirect removed from a command is scanned too: an exemption or a cut may drop a
    risk hit only when it accounts for all the text it removes (so `bash gen.sh > CLAUDE.md` and
    `docker run --env-file .env img sh` keep their target and option values)."""
    if OPTCODE in dr or any(x.startswith(("--rcfile", "--init-file")) for x in dr):
        out.append(OPTCODE)             # a shell start file is a program
    txt = " ".join(x for x in dr if x != OPTCODE).strip()
    if txt:
        out.append(txt)


def lead_redirs(toks):
    """(tokens without the redirections at the start, the removed tokens): `>o rm -rf x` and `</dev/null git push`
    are commands that start with a redirection; the verb behind it is what runs."""
    i, n, rm = 0, len(toks), []
    while i < n:
        t = toks[i]
        if re.fullmatch(r"[<>&]+", t) and not re.fullmatch(r"<<-?|<<<", t):
            rm += toks[i:i + 2]
            i += 2
        elif t.isdigit() and i + 1 < n and re.fullmatch(r"[<>&]+", toks[i + 1]) and not re.fullmatch(r"<<-?|<<<", toks[i + 1]):
            rm += toks[i:i + 3]
            i += 3
        else:
            break
    return toks[i:], rm


def shell_opts(rest):
    """(options, index of the first non-option word) of a shell's arguments: the argument of `-o`, `-O`, `+o`, a short
    cluster that holds o or O (`-euo pipefail`, `-oe pipefail`), `--rcfile` and `--init-file` is part of the option, not the script."""
    k, n = 0, len(rest)
    while k < n and len(rest[k]) > 1 and rest[k][0] in "-+":
        o = rest[k]
        k += 1
        if o == "--":
            break
        if o in ("--rcfile", "--init-file") or re.fullmatch(r"[-+][A-Za-z]*[oO][A-Za-z]*", o):
            k += 1
    return rest[:k], min(k, n)


SED_CODE = re.compile(r"(?:^|[;{}\n])[ \t]*(?:[0-9$,~!+]|/[^/]{0,60}/)*[ \t]*[ewW](?:[ \t]|;|$)|s(.)(?:\\.|(?!\1).){0,60}\1(?:\\.|(?!\1).){0,60}\1[A-Za-z0-9]{0,6}[ewW]")


def sed_runs_code(args):
    """True when the sed script can run a program (`e`, the `e` flag of `s`) or write a file (`w`), or is read from a file."""
    scripts, i = [], 0
    pos_taken = False
    while i < len(args):
        x = args[i]
        if x in ("-e", "--expression") and i + 1 < len(args):
            scripts.append(args[i + 1])
            i += 2
            continue
        if x.startswith("--expression="):
            scripts.append(x.split("=", 1)[1])
        elif x in ("-f", "--file") or x.startswith(("--file=", "-f")) or re.fullmatch(r"-[A-Za-z]*f[A-Za-z]*", x):
            return True
        elif x.startswith("-e") and len(x) > 2:
            scripts.append(x[2:])
        elif not x.startswith("-") and not pos_taken and not scripts:
            scripts.append(x)
            pos_taken = True
        i += 1
    return any(SED_CODE.search(sc[:2000]) for sc in scripts)


def cluster_opts(toks, k, argset, codeletters, out):
    """Read the option word toks[k] of ssh, scp or sftp (a cluster such as `-4F`, `-vo`, `-rS`: the first letter that takes a
    value ends it, the value is the rest of the word or the next word); appends OPTCODE when a letter in `codeletters`
    (a config file or a program) or an `-o` value that runs a program is met. Returns the index of the next word."""
    o = toks[k]
    if o == "--":
        return k + 1
    for j, c in enumerate(o[1:], 1):
        if "-" + c in argset or c == "o":
            glued = o[j + 1:]
            val = glued if glued else (toks[k + 1] if k + 1 < len(toks) else "")
            if c in codeletters or (c == "o" and SSH_O_CODE.search(val)):
                out.append(OPTCODE)
            return k + (1 if glued else 2)
    return k + 1


# Per-interpreter option table: `code` letters/long names carry a program, `arg` ones take a value (glued or the next
# word), `tail` letters take the rest of the cluster as their value, `flags` are plain switches, `longflags` plain long
# switches. An option the table does not know is unknown code: the caller flags it instead of guessing which word is the script.
_IT = {
    "python": dict(code="cm", arg="WX", tail="", flags="bBdEhiIOPqRsSuvVx?", lcode=("command",), larg=("check-hash-based-pycs",),
                   lflags=("version", "help", "help-env", "help-xoptions", "help-all")),
    "node": dict(code="ep", arg="rC", tail="", flags="civh", lcode=("eval", "print"),
                 larg=("require", "import", "loader", "experimental-loader", "conditions", "input-type", "title", "env-file"), lflags=None),
    "ruby": dict(code="e", arg="rICEFT", tail="ix0WKTx", flags="acdlnpsSvwyh", lcode=("eval",), larg=("require", "encoding"),
                 lflags=("version", "help", "verbose", "copyright", "disable-gems", "disable-all", "yydebug", "jit", "yjit")),
    "perl": dict(code="eE", arg="I", tail="iFCxdDMmVl0", flags="npacsSTtuUwWXvhf", lcode=(), larg=(), lflags=("version", "help")),
    "php": dict(code="rBRE", arg="fdczSt", tail="", flags="nqHhvimlwsaeFZ", lcode=(), larg=(), lflags=None),
    "lua": dict(code="e", arg="l", tail="", flags="ivEW", lcode=(), larg=(), lflags=("version",)),
    "Rscript": dict(code="e", arg="", tail="", flags="", lcode=(), larg=(), lflags=None),
    "deno": dict(code="ep", arg="", tail="", flags=None, lcode=("eval", "print"), larg=(), lflags=None),
    "bun": dict(code="ep", arg="", tail="", flags=None, lcode=("eval", "print"), larg=(), lflags=None),
    "tclsh": dict(code="", arg="", tail="", flags="", lcode=(), larg=(), lflags=()),
}
_IT["nodejs"] = _IT["node"]
_IT["python3"] = _IT["python"]


def interp_scan(vn, rest):
    """Parse the arguments of an interpreter with its option table. Returns a dict: code (the programs given as option
    values), dyn (an option value or a program only known at run time), script (the first non-option word or None),
    stdin (no script, no code: the interpreter reads the program from stdin), info (a version or help request),
    unknown (an option that is not in the table: which word is the script is then not known)."""
    t = _IT.get(vn) or _IT.get(norm_prog(vn)) or _IT["tclsh"]
    r = dict(code=[], dyn=False, script=None, stdin=False, info=False, unknown=False)
    dyn = re.compile(r"\$[A-Za-z_{(@*0-9]|`|" + SUBST)
    k, n = 0, len(rest)
    if vn in ("deno", "bun") and k < n and not rest[k].startswith("-"):
        sub = rest[k]
        k += 1
        if sub == "eval" and k < n:
            r["code"].append(rest[k])
            r["dyn"] = bool(dyn.search(rest[k]))
            return r
        if sub == "repl" or (vn == "deno" and sub not in ("run", "eval", "repl") and sub in ("-",)):
            r["stdin"] = True
            return r
        if sub not in ("run", "x", "bun"):                  # other sub-commands (test, fmt, install ...) name no program on stdin
            r["script"] = sub
            return r
    while k < n:
        o = rest[k]
        if o == "--":
            k += 1
            break
        if o == "-" or not o.startswith("-") or len(o) == 1:
            break
        k += 1
        if o.startswith("--"):
            nm, eq, val = o[2:].partition("=")
            if nm in t["lcode"]:
                v = val if eq else (rest[k] if k < n else "")
                k += 0 if eq else 1
                r["code"].append(v)
                r["dyn"] = r["dyn"] or bool(dyn.search(v))
            elif nm in t["larg"]:
                v = val if eq else (rest[k] if k < n else "")
                k += 0 if eq else 1
                r["dyn"] = r["dyn"] or bool(dyn.search(v))
            elif nm in ("version", "help", "info"):
                r["info"] = True
            elif t["lflags"] is None or nm in t["lflags"]:
                continue
            else:
                r["unknown"] = True
                return r
            continue
        j = 1
        while j < len(o):
            c, tailv = o[j], o[j + 1:]
            if c in t["code"]:
                v = tailv if tailv else (rest[k] if k < n else "")
                k += 0 if tailv else 1
                r["code"].append(v)
                r["dyn"] = r["dyn"] or bool(dyn.search(v))
                break
            if c in t["arg"]:
                v = tailv if tailv else (rest[k] if k < n else "")
                k += 0 if tailv else 1
                r["dyn"] = r["dyn"] or bool(dyn.search(v))
                break
            if c in t["tail"]:
                if c in "l0":
                    while j + 1 < len(o) and o[j + 1].isdigit():
                        j += 1
                    j += 1
                    continue
                break
            if c in "vVh" and (c != "v" or vn not in ("python", "python3")) or o in ("--version", "--help"):
                r["info"] = True
                j += 1
                continue
            if t["flags"] is None or c in t["flags"]:
                j += 1
                continue
            r["unknown"] = True
            return r
    if k < n:
        r["script"] = rest[k]
        if dyn.search(rest[k]) and (rest[k].startswith(SUBST) or re.match(r"[$`]", rest[k])):
            r["dyn"] = True                                 # `python3 $X`: the script is only known at run time
    r["stdin"] = (r["script"] in (None, "-")) and not r["code"] and not r["info"]
    return r


def seg_strings(toks, depth):
    """Simple-command strings of one token list, after wrappers, absolute verb paths, git/gh global options,
    shell -c bodies, eval and ssh remote commands. Returns (strings, indirect)."""
    out, ind = [], False
    for _ in range(8):
        raw0 = toks
        dr = []
        toks, i2, vals = strip_prefix(toks, dr)
        for _ in range(4):
            toks, lr = lead_redirs(toks)
            if not lr:
                break
            dr += lr
            toks, i3, v3 = strip_prefix(toks, dr)
            i2, vals = i2 or i3, vals + v3
        ind = ind or i2
        for x in dr:
            m = re.match(r"([A-Za-z_]\w*)=(.*)", x, re.S)
            if m and CODE_ENV.fullmatch(m.group(1)) and not SAFE_ENV_VAL.fullmatch(m.group(2).strip("'\"")):
                dr.append(OPTCODE)          # PAGER=, GIT_SSH_COMMAND=, BASH_ENV= ...: the value is a program or a start file
                break
        if not toks and raw0 and os.path.basename(raw0[0]) == "sudo" and any(re.fullmatch(r"-[A-Za-z]*[si][A-Za-z]*|--shell|--login", x) for x in raw0[1:]):
            return out + [SINK], ind          # `sudo -s`: a root shell that runs what is piped to it
        emit_dropped(out, dr)
        out += [x for x in vals if RISK_NARROW.search(x[:RISK_SCAN_CHARS])]     # `CMD='rm -rf x'; bash -c "$CMD"`
        if not toks:
            return out, ind
        v = os.path.basename(toks[0]) if toks[0].startswith("/") else toks[0]
        if v.startswith(SUBST) or v[:1] in "$`":
            ind = True                  # the command word is only known at run time
        toks = [v] + toks[1:]
        vn = v if v in SHELLS or v in INTERPS else norm_prog(v)
        if v in ("export", "declare", "typeset", "local", "readonly") and any(
                re.match(r"([A-Za-z_]\w*)=", x) and CODE_ENV.fullmatch(x.split("=", 1)[0]) and not SAFE_ENV_VAL.fullmatch(x.split("=", 1)[1].strip("'\""))
                for x in toks[1:]):
            out.append(OPTCODE)
        mid = []
        if v in ("git", "gh") and any(re.fullmatch(r"\d*[<>&]+", x) for x in toks[1:]):
            # `git >o push -f`: a redirect between the verb and its words does not hide the verb
            toks = [v] + strip_redirs(toks[1:], mid)
            mid = [" ".join(mid)] if mid else []
        if v == "sed" and sed_runs_code(toks[1:]):
            out.append(OPTCODE)             # `sed 's/a/b/e'`, `sed 'e CMD'`, `sed -f FILE`, `w FILE`: the script runs a program or writes a file
        if v == "man" and any(x in ("-P", "--pager", "-H", "--html") or x.startswith(("--pager=", "-P")) for x in toks[1:]):
            out.append(OPTCODE)             # `man -P CMD`: the pager is a program
        if v == "git":
            k = 1
            while k < len(toks) and toks[k].startswith("-"):
                k += 2 if toks[k] in GIT_ARG else 1
            if any(x.startswith("alias.") for x in toks[1:k]):
                out.append(" ".join(toks))      # `git -c alias.p=push p`: the alias hides the verb, keep the full text
            opts = toks[1:k]
            emit_dropped(out, opts)             # global options are scanned too (-c core.pager=..., --git-dir=.env)
            for j, x in enumerate(opts):
                if x == "-c" and j + 1 < len(opts) and not GIT_C_SAFE.match(opts[j + 1]):
                    out.append(OPTCODE)         # a config value can run a program (core.pager, core.sshCommand ...)
                elif x.startswith("-c") and len(x) > 2 and not GIT_C_SAFE.match(x[2:]):
                    out.append(OPTCODE)
                elif x.startswith(("--config-env", "--exec-path")):
                    out.append(OPTCODE)
            toks = ["git"] + toks[k:]
            sub = toks[1] if len(toks) > 1 else ""
            if any(long_opt_is(x, GIT_SUB_CODE) for x in toks[2:]) or (sub == "rebase" and "-x" in toks[2:]) \
                    or (sub == "bisect" and toks[2:3] == ["run"]) or (sub == "submodule" and toks[2:3] == ["foreach"]):
                out.append(OPTCODE)             # `git clone --upload-pack=CMD`, `rebase --exec`, `bisect run`: a program is named
            if sub in ("difftool", "mergetool") and any(re.fullmatch(r"-[A-Za-z]*x|--extcmd(?:=.*)?|--tool-help", x) for x in toks[2:]):
                out.append(OPTCODE)             # `git difftool -x CMD`: a program is named
            if sub == "config" and any(GIT_CFG_CODE.match(x) for x in toks[2:]):
                out.append(OPTCODE)             # `git config core.pager CMD`, `core.hooksPath`, `alias.x`: the value is a program or a hook directory
            if sub == "clone":
                for j, x in enumerate(toks[2:]):
                    nxt = toks[3 + j] if 3 + j < len(toks) else ""
                    if (x == "-c" and not GIT_C_SAFE.match(nxt)) or (x.startswith("-c") and len(x) > 2 and not GIT_C_SAFE.match(x[2:])):
                        out.append(OPTCODE)
        elif v == "gh":
            rest, k = [], 1
            while k < len(toks):
                if toks[k] in ("-R", "--repo"):
                    out += toks[k:k + 2]
                    k += 2
                    continue
                if toks[k].startswith(("--repo=", "-R=")):
                    out.append(toks[k])
                    k += 1
                    continue
                rest.append(toks[k])
                k += 1
            toks = ["gh"] + rest
        elif vn in SHELLS:
            removed = []
            toks = [toks[0]] + strip_redirs(toks[1:], removed)
            emit_dropped(out, removed)          # `bash gen.sh > CLAUDE.md`: the redirect target is scanned
            rest_all = toks[1:]
            opts, k = shell_opts(rest_all)
            if any(re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) for x in opts) and k < len(rest_all):
                emit_dropped(out, opts)         # shell options (--rcfile .env, -O ...) are scanned
                o, ii = analyse(rest_all[k], depth + 1)
                rest = rest_all[k + 1:]
                if rest:            # `bash -c '"$@"' _ rm -rf x`: the arguments after $0 are the real command
                    ii = True
                    o = o + (analyse(" ".join(rest[1:]), depth + 1)[0] if len(rest) > 1 else [])
                return out + o, ind or ii
            sflag = any(re.fullmatch(r"-[A-Za-z]*s[A-Za-z]*", x) for x in opts)
            emit_dropped(out, opts)                     # shell options (--rcfile .env) are scanned
            toks = rest_all[k:]       # `bash script.sh`: the script is the command
            if toks and toks[0] == "<<<":               # `bash <<< "$CMD"`: the word is the program
                w = toks[1] if len(toks) > 1 else ""
                o, ii = analyse(w, depth + 1) if w else ([], False)
                if re.search(r"[$`]|" + SUBST, w):
                    o, ii = o + [SINK], True
                return out + o, ind or ii
            if toks and toks[0] == "<<":                # a heredoc: its body is read by doc_strings
                return out, ind
            if not toks or sflag or toks[0] == "-" or toks[0].startswith(("/dev/", "/proc/", SUBST)):
                return out + [SINK], ind    # no script (`-s`, `-`, /dev/stdin, <(...) too): the shell runs what is piped to it
            continue
        elif v in SINKVERBS:
            return out + [SINK], ind          # `at now`, `batch`: the commands come from stdin
        elif v in RUNNERS and any(x in SHELLS or x in INTERPS or norm_prog(x) in INTERPS for x in toks[1:]):
            j = next(j for j in range(1, len(toks)) if toks[j] in SHELLS or toks[j] in INTERPS or norm_prog(toks[j]) in INTERPS)
            emit_dropped(out, toks[:j])                 # `docker run --env-file .env img sh`: the text before the shell
            toks = toks[j:]                             # `podman exec -i c sh`
            continue
        elif vn in INTERPS:
            removed = []
            rest = strip_redirs(toks[1:], removed)
            emit_dropped(out, removed)
            if "<<<" in rest:                           # `python3 <<< "code"`: the word is the program
                w = rest[rest.index("<<<") + 1:][:1]
                out += w
                if w and re.search(r"[$`]|" + SUBST, w[0]):
                    out.append(SINK)                    # a program only known at run time
                    ind = True
            elif not any(x == "<<" for x in rest):
                sc = interp_scan(vn, rest)
                if sc["unknown"]:
                    out.append(OPTCODE)                 # an option the table does not know: which word is the program is not known
                    ind = True
                elif sc["dyn"]:
                    out.append(OPTCODE)                 # `python3 -c "$X"`, `ruby -r "$LIB"`: the program is only known at run time
                    ind = True
                elif sc["stdin"]:
                    return out + [SINK], ind            # no script, no code: the interpreter runs what is piped to it
                elif sc["script"] and not sc["code"] and sc["script"].startswith(("/dev/", "/proc/", SUBST)):
                    return out + [SINK], ind            # `python3 <(curl ...)`: the program is only known at run time
            toks = [toks[0]] + rest
        elif v == "eval":
            o, ii = analyse(" ".join(toks[1:]), depth + 1)
            return out + o, True
        elif v == "ssh":
            k = 1
            while k < len(toks) and toks[k].startswith("-"):
                k = cluster_opts(toks, k, SSH_ARG, "F", out)
            emit_dropped(out, toks[1:k])
            k += 1                    # the host
            if k < len(toks):
                o, ii = analyse(" ".join(toks[k:]), depth + 1)
                return out + o, ind or ii
            return out + [SINK], ind          # no remote command: ssh passes its stdin to a remote shell
        elif v in ("scp", "sftp"):
            k = 1
            while k < len(toks) and toks[k].startswith("-"):
                k = cluster_opts(toks, k, SSH_ARG | {"-P", "-S", "-D"}, "FSD", out)
        elif v == "tar":
            if any(long_opt_is(x, ("checkpoint-action", "to-command", "use-compress-program", "rsh-command", "info-script",
                                   "new-volume-script")) or re.fullmatch(r"-[A-Za-z]*[IF][A-Za-z]*", x) for x in toks[1:]):
                out.append(OPTCODE)         # tar runs a program named by these options
        elif v in (".", "source"):
            if len(toks) < 2 or toks[1] == "-" or toks[1].startswith(("/dev/", "/proc/", SUBST)):
                return out + [SINK], ind    # `source <(curl ...)`: the shell reads a program that is only known at run time
            if re.match(r"[$`]", toks[1]):
                out.append(OPTCODE)         # `source "$X"`: the file is only known at run time
                ind = True
        elif v in ("awk", "gawk", "mawk", "nawk"):
            a_ = [x for x in toks[1:] if not x.startswith("-")]
            if a_ and re.match(r"[$`]", a_[0]):
                out.append(OPTCODE)         # `awk "$X" f`: the program is only known at run time (awk can run commands)
                ind = True
        elif v in STDIN_REPL:
            return out + [SINK], ind        # these read a program from stdin (`curl x | ipython`)
        elif v in ("docker", "podman", "kubectl") and any(x in ("-i", "-it", "-ti", "--interactive", "--stdin") for x in toks[1:]):
            return out + [SINK], ind        # `docker run -i img`: the container's shell reads what is piped in
        elif v == "chroot" and len([x for x in toks[1:] if not x.startswith("-")]) <= 1:
            return out + [SINK], ind        # `chroot /m` with no command starts a shell that reads stdin
        out.append(" ".join(toks + mid))
        return out, ind
    return out, True


def subst_is_prose(cmd, st, en=None):
    """True when the substitution that starts at cmd[st] is an argument of a command that only prints or stores text
    (`git commit -m "$(cat <<E ...)"`, `echo`, `gh pr create --body`): a heredoc inside it is prose, unless the output
    of that command goes to a file that is not plainly prose (`echo "$(cat <<E ...)" > run.sh`) or an `exec` redirect
    is in force."""
    pre = re.split(r"[;&|(\n]", cmd[:st])[-1].split()
    w, _, _ = strip_prefix(pre)
    if not (w and PROSE_OUTER.match(" ".join(w) + " ")):
        return False
    if re.search(r"\bexec[ \t]+\d*(?:>>?|&>)", cmd):
        return False
    tail = re.split(r"\n|[;&|]", cmd[en if en is not None else st:], 1)[0]
    for m in re.finditer(r"\d*(?:>>?|&>>?|>\|)\s*(\S+)", tail):
        t = re.sub(r"^['\"]|['\";&|)]+$", "", m.group(1))
        if not t.startswith("&") and not PROSE_TARGET.fullmatch(t):
            return False
    return True


def analyse(cmd, depth=0, in_subst=False):
    """Every simple command of cmd as a string; indirect is True when a command was only partly visible.
    `in_subst` is True for the text inside a substitution whose value may run or be written as code.
    Raises ValueError when cmd cannot be parsed."""
    if depth > MAX_DEPTH:
        return [cmd], True
    cmd, docs = extract_heredocs(cmd)
    cmd, comments = preprocess(cmd)
    out = ["# " + c for c in comments if c.strip()]       # a comment is never trusted as inert
    spans, ind = substitution_spans(cmd)
    for recv, quoted, body, rest, before in docs:
        unseen = bool(UNSEEN_CTX.search(re.sub(r"'[^'\n]{0,300}'|\"[^\"\n]{0,300}\"", '""', before)))
        o, i2 = doc_strings(recv, quoted, body, depth, rest, in_subst, cmd, unseen)
        out += o
        ind = ind or i2
    for toks in split_segments(mask_substitutions(cmd, spans)):
        o, i2 = seg_strings(toks, depth)
        out += o
        ind = ind or i2
    for st, en, inner in spans:
        if inner.strip():
            try:
                o, i2 = analyse(inner, depth + 1, not subst_is_prose(cmd, st, en))
            except ValueError:
                o, i2 = [inner.strip()], True
            out += o
            ind = ind or i2
    return out, ind


def lenient_segments(cmd):
    """Split an unparseable command on separators and whitespace only (no quote handling)."""
    out, ind = [], False
    for part in re.split(r"[;&|()\n]+", cmd):
        try:
            o, i2 = seg_strings(part.split(), MAX_DEPTH)
        except ValueError:
            o, i2 = [part.strip()], True
        out += o
        ind = ind or i2
    return out, ind


def classes_for_segments(classes, segs):
    hit = []
    for c in classes:
        for s in segs:
            if any(r.search(s) for r in c["_cmd"]) or any(r.search(s) for r in c["_pcmd"]):
                hit.append(c["name"])
                break
    return hit


PATHISH = re.compile(r"[\w.~$@:+=%*?\[\]{},<>&-]*(?:/[\w.~$@:+=%*?\[\]{},<>&-]*)+")


def norm_word(w):
    """A word with `//` and `/./` resolved when it looks like a path or an option holding one; a sed script such as
    `s/^v//p` is not a path and keeps its slashes."""
    if "/" in w and PATHISH.fullmatch(w):
        return re.sub(r"(?<=/)\./|/{2,}", lambda m: "" if m.group(0) == "./" else "/", w)
    return w


def norm_path(p):
    """A path with `//`, `/./` and `..` resolved as text (no file system lookup), so a spelling variant of a protected
    path is the same path."""
    q = re.sub(r"(?<=/)\./|/{2,}", lambda m: "" if m.group(0) == "./" else "/", p)
    return posixpath.normpath(q) if q and "\x00" not in q else q


# credential file names a wildcard in a search glob can reach (a glob is classified when it can name one of them)
CRED_NAMES = (".env", ".env.local", ".netrc", ".pgpass", ".npmrc", ".pypirc", ".git-credentials", ".my.cnf", "id_rsa", "id_ed25519",
              "id_ecdsa", "id_dsa", "server.pem", "server.key", "keystore.jks", "secrets.yaml", "tokens.json", "credentials.json",
              "kubeconfig", ".htpasswd", ".vault-token", "terraform.tfstate", "vault.kdbx")


def brace_expand(g, cap=64):
    """The strings a glob's `{a,b}` groups expand to (at most `cap`; the unexpanded text when it cannot be expanded).
    Linear scan (the first `}` and the nearest `{` before it): no pattern can backtrack on a long run of `{,,,`."""
    outs = [g[:4000]]
    for _ in range(6):
        nxt, grew = [], False
        for x in outs:
            m = None
            j = x.find("}")
            while j >= 0:
                i = x.rfind("{", 0, j)
                if i >= 0 and "," in x[i + 1:j]:
                    m = (i, j)
                    break
                j = x.find("}", j + 1)
            if not m:
                nxt.append(x)
                continue
            grew = True
            nxt += [x[:m[0]] + a + x[m[1] + 1:] for a in x[m[0] + 1:m[1]].split(",")]
        outs = nxt[:cap]
        if not grew:
            break
    return outs


# file names that live under a named directory or are governance files: a wildcard whose literal start is at least 3
# characters long can name one of them (`**/.docker/*`, `**/gh/hosts*`, `/etc/sha*`, `**/CLAUDE*`)
PATH_NAMES = (".docker/config.json", "gh/hosts.yml", "etc/shadow", "etc/gshadow", "etc/sudoers", "CLAUDE.md", "AGENTS.md",
              "GEMINI.md", "QWEN.md", "Constitution.md", ".aws/credentials", ".kube/config", ".ssh/id_rsa", ".ssh/id_ed25519",
              ".gnupg/secring.gpg")


def glob_classes(classes, g):
    """Class names for a search glob: the shared boundary on every brace expansion, and a wildcard in the file-name
    part that can name a credential file (`**/.e*`, `*.pem`, `id_*`)."""
    hits = []
    for x in brace_expand(g):
        for v in {x, norm_path(x)}:
            hits += classes_for_segments(classes, [v])
        base = x.rsplit("/", 1)[-1]
        if re.search(r"[*?\[]", base) and len(re.sub(r"[*?\[\]]", "", base)) >= 2:
            if any(fnmatch.fnmatchcase(n.lower(), base.lower()) for n in CRED_NAMES):
                hits += classes_for_segments(classes, [CRED_NAMES[0]])
        wild = re.search(r"[*?\[]", x)
        p = x.lstrip("*/").lower()
        if wild and len(re.split(r"[*?\[]", p, 1)[0]) >= 3:
            for n in PATH_NAMES:
                if fnmatch.fnmatchcase(n.lower(), p) or fnmatch.fnmatchcase(n.lower(), p.rstrip("/") + "/*"):
                    hits += classes_for_segments(classes, [n])
    return hits


def classes_for_path(classes, path):
    return [c["name"] for c in classes if any(fnmatch.fnmatchcase(path, g) for g in c.get("paths", []))]


# ---------------------------------------------------------------- selection
def window_tier(budgets, window):
    for t in budgets["tiers"]:
        if isinstance(window, int) and window >= t["min_window"]:
            return t
    return budgets["tiers"][-1]


def card_tokens(d, i):
    cache = d.setdefault("_ctoks", {})
    t = cache.get(i)
    if t is None:
        t = cache[i] = {w for w in re.findall(r"\w+", normalize(d["cards"][i]["text"])) if len(w) >= 4}
    return t


def select_text(d, text, reasons, with_rank):
    """Pins first (table order), then ranked cards of the matched groups; with no group matched, every card is
    ranked (weaker evidence, reported by the caller as low confidence). Returns (ordered ids, confident)."""
    ordered, seen = [], set()

    def add(i, why):
        if i in d["cards"] and i not in seen:
            seen.add(i)
            ordered.append(i)
            reasons.append(why + "->" + i)

    confident = False
    for pin in d["rules"]["pins"]:
        hit = [p for p in pin["any"] if term_re(p).search(text)]
        if hit:
            confident = True
            for i in pin["should"]:
                add(i, "pin:%s:%s" % (pin["id"], hit[0]))
    matched = {}
    for g in sorted(d["triggers"]):
        hit = [t for t in d["triggers"][g] if term_re(t).search(text)]
        if hit:
            matched[g] = hit
            reasons.append("trigger:%s:%s" % (g, ",".join(sorted(hit))))
    if with_rank:
        ptoks = {w for w in re.findall(r"\w+", text) if len(w) >= 4 and w not in STOP}
        lim = d["rules"]["limits"]
        scored = []
        if matched:
            for g, hits in matched.items():
                hw = {w for h in hits for w in re.findall(r"\w+", h)}
                per = []
                for i in d["groups"].get(g, []):
                    if i not in d["cards"]:
                        continue
                    ctoks = card_tokens(d, i)
                    sc = len(ptoks & ctoks) + 2 * len(hw & ctoks)
                    if sc > 0:
                        per.append((-sc, id_key(i), i, g))
                per.sort()
                scored += per[: lim["per_group"]]
        else:
            # no group matched: rank the whole corpus, but only on at least two shared words
            per = []
            for i in d["cards"]:
                sc = len(ptoks & card_tokens(d, i))
                if sc >= 2:
                    per.append((-sc, id_key(i), i, "all"))
            per.sort()
            scored += per[: lim["per_group"]]
        scored.sort()
        # low confidence: no pin and no card shares enough words with the prompt (the caller reports the fallback)
        if scored and -scored[0][0] >= CONFIDENT_SCORE:
            confident = True
        for _, _, i, g in scored[: lim["total_ranked"]]:
            add(i, "rank:%s" % g)
    return ordered, confident


def tag(prefix, text):
    """A declaration or payload value is never copied into the output: only a short hash of it."""
    return "%s:%s" % (prefix, hashlib.sha256(text.encode("utf-8", "replace")).hexdigest()[:8])


def build(d, event, payload, window, declare):
    out = {"action_class": "none", "action_classes": [], "must": [], "should": [], "pending": [], "reasons": [],
           "unresolved": [], "fallback": None, "layers": [], "blocked": False, "blocked_reason": "",
           "truncated": False, "ids_omitted": 0, "should_complete": False}
    tier = window_tier(d["budgets"], window)
    out["budget_chars"] = tier["budget_chars"]
    if window == "invalid":
        out["unresolved"].append("window:invalid")
    cls_names, should, reasons = [], [], out["reasons"]
    classes = d["classes"]["classes"]
    cls_by_name = {c["name"]: c for c in classes}
    fallback = False
    if not isinstance(payload, dict):
        out["unresolved"].append("payload:not-object")
        fallback = True
        payload = {}
    if event == "UserPromptSubmit":
        prompt = payload.get("prompt")
        if not isinstance(prompt, str):
            prompt = ""
            out["unresolved"].append("prompt:missing")
        if len(prompt) > d["budgets"]["max_prompt_chars"]:
            prompt = prompt[: d["budgets"]["max_prompt_chars"]]
            out["truncated"] = True
        text = normalize(prompt)
        if len(text) > d["budgets"]["max_prompt_chars"]:         # NFKC can expand a character into many
            text = text[: d["budgets"]["max_prompt_chars"]]
            out["truncated"] = True
        if not text:
            out["unresolved"].append("prompt:empty")
            fallback = True
        elif non_latin(text):
            out["unresolved"].append("prompt:non-latin-script")
            fallback = True
        ordered, confident = select_text(d, text, reasons, True)
        should += ordered
        if not confident and not fallback:
            out["unresolved"].append("prompt:no-group-matched")
            fallback = True
    elif event == "PreToolUse":
        tool = payload.get("tool_name")
        tin = payload.get("tool_input")
        if not isinstance(tin, dict):
            tin = {}
        if not isinstance(tool, str) or not tool:
            out["unresolved"].append("tool:missing")
            fallback = True
            tool = ""
        elif tool != "Bash" and tool not in d["classes"]["path_tools"] and tool not in d["classes"]["known_tools"]:
            out["unresolved"].append("tool:unclassified")
            fallback = True
        cmd = tin.get("command")
        if tool == "Bash" or (tool not in d["classes"]["path_tools"] and isinstance(cmd, str)):
            if not isinstance(cmd, str) or not cmd.strip():
                out["unresolved"].append("command:missing")
                fallback = True
            else:
                fallback = analyse_command(d, cmd, out, cls_names, should, reasons) or fallback
        path = tin.get("file_path") or tin.get("notebook_path") or tin.get("path")
        if tool in ("Grep", "Glob"):
            # search roots and search globs obey the same credential boundary (a Grep `pattern` is a regex, a Glob `pattern` is a path glob)
            for g in (path, tin.get("glob"), tin.get("pattern") if tool == "Glob" else None):
                if isinstance(g, str) and g:
                    cls_names += glob_classes(classes, g)
        if tool in d["classes"]["path_tools"]:
            if not isinstance(path, str) or not path:
                out["unresolved"].append("path:missing-or-not-string")
                fallback = True
            else:
                for pv in dict.fromkeys([path, norm_path(path)]):
                    cls_names += classes_for_path(classes, pv)
                    cls_names += classes_for_segments(classes, [pv])      # the shared credential and governance boundary
                    for pc in d["paths"]:
                        if any(fnmatch.fnmatchcase(pv, g) for g in pc["globs"]):
                            for i in pc.get("should", []):
                                if i in d["cards"] and i not in should:
                                    should.append(i)
                                    reasons.append("path:%s->%s" % (pc["name"], i))
    # a declaration only adds, it never removes
    for n in declare.get("class_names", []):
        if n in cls_by_name:
            cls_names.append(n)
            reasons.append("declare:class:%s" % n)
        else:
            out["unresolved"].append(tag("declare:unknown-class", n))
    for i in declare.get("add", []):
        if i in d["cards"]:
            if i not in should:
                should.append(i)
                reasons.append("declare:add->%s" % i)
        else:
            out["unresolved"].append(tag("declare:unknown-id", i))
    order = [c["name"] for c in classes]
    cls_names = [n for n in order if n in set(cls_names)]
    out["action_classes"] = cls_names
    out["action_class"] = cls_names[0] if cls_names else "none"
    must = []
    for n in cls_names:
        for i in cls_by_name[n]["must"]:
            if i not in must:
                must.append(i)
        reasons.append("class:%s" % n)
    out["must"] = must
    should = [i for i in should if i not in must]
    mx = d["rules"]["limits"]["max_should"]
    pending, should = should[mx:], should[:mx]
    used, keep = 0, []
    for k, i in enumerate(should):
        size = len(d["cards"][i]["text"].encode("utf-8")) + 24
        if used + size > tier["budget_chars"]:
            pending = should[k:] + pending
            break
        used += size
        keep.append(i)
    # never list more than max_listed_ids ids: must is kept whole, should then pending are cut to fit
    room = max(0, d["budgets"]["max_listed_ids"] - len(must))
    omitted = max(0, len(keep) + len(pending) - room)
    if omitted:
        keep = keep[:room]
        pending = pending[: max(0, room - len(keep))]
    out["ids_omitted"] = omitted
    out["should"], out["pending"] = keep, pending
    if fallback:
        out["fallback"] = "bounded"
        out["layers"] = ["L1"]
        out["fallback_classes"] = [c["name"] for c in classes]
    out["unresolved"] = sorted(set(out["unresolved"]))
    out["reasons"] = list(dict.fromkeys(reasons))
    return out


def analyse_command(d, cmd, out, cls_names, should, reasons):
    """Classify a shell command into cls_names; returns True when the bounded fallback is needed (a doubt)."""
    classes = d["classes"]["classes"]
    doubt = False
    cap = d["budgets"]["max_command_chars"]
    head = cmd
    if len(cmd) > cap:
        head = cmd[:cap]
        out["truncated"] = True
        out["unresolved"].append("command:truncated")
        doubt = True
    try:
        segs, indirect = analyse(head)
        if indirect:
            out["unresolved"].append("command:indirect")
            doubt = True
        should += select_text(d, normalize(" ".join(x for x in segs if x not in SENTINELS)), reasons, False)[0]
    except (ValueError, RecursionError):
        segs, indirect = lenient_segments(head)
        out["unresolved"].append("command:unparseable")
        doubt = True
        risky = has_risk(cmd, d)
        cls_names += classes_for_segments(classes, [x for x in segs if x not in SENTINELS])
        if cls_names or risky:
            out["blocked"] = True
            out["blocked_reason"] = "unparseable command holds a high-risk token"
        return doubt
    # the check is made per simple command: a class matched by one command never silences a risky word in another
    if SINK in segs:
        out["unresolved"].append("command:shell-reads-stdin")      # a shell that runs what is piped to it: unknown code
        doubt = True
    if OPTCODE in segs:
        out["unresolved"].append("command:option-runs-code")      # an option value that the tool itself runs
        doubt = True
    segs = [" ".join(norm_word(w) for w in x.split(" ")) for x in segs if x not in SENTINELS]
    plain = plain_print(head)
    for seg in segs:
        found = classes_for_segments(classes, [seg])
        cls_names += found
        if found:
            continue
        # DENY-LIST WITH EXEMPTIONS (not a default deny): only a call that is nothing but one echo/printf, or a known reader with no option known to write or run code, or a
        # run of a gate script, is trusted for its words; every other command that holds a risk token is flagged
        if READERS.match(seg) and not reader_pure(seg):
            # a "reader" that writes a file or runs a program: its option values are not data, whatever words they hold
            out["unresolved"].append("command:reader-runs-code")
            doubt = True
            continue
        gm = GATE_RUN.match(seg)
        if gm and not plain:
            # the exemption covers the script path only: what follows it is read as a command of its own
            # (`scripts/gates/with_lock.sh rm -rf x` runs its arguments)
            tail = seg[gm.end():]
            if tail.strip():
                found = classes_for_segments(classes, [tail])
                # the tail is a command of its own: unknown code after the gate script (`with_lock.sh bash -c "$CMD"`, `... $CMD`,
                # `curl x | with_lock.sh bash`) is as unknown as it would be without the wrapper
                try:
                    to, ti = analyse(tail.strip(), 1)
                except (ValueError, RecursionError):
                    to, ti = [tail], True
                found = found + classes_for_segments(classes, [x for x in to if x not in SENTINELS])
                cls_names += found
                for mark, why in ((SINK, "command:shell-reads-stdin"), (OPTCODE, "command:option-runs-code")):
                    if mark in to:
                        out["unresolved"].append(why)
                        doubt = True
                if ti:
                    out["unresolved"].append("command:indirect")
                    doubt = True
                if found or ti or SINK in to or OPTCODE in to:
                    continue
                if RISK_NARROW.search(tail[:RISK_SCAN_CHARS]):
                    out["unresolved"].append("command:risk-token-unclassified")
                    doubt = True
                    continue
        if plain or ((reader_pure(seg) or gm) and not REDIRECT.search(seg)):
            continue
        if RISK_NARROW.search(seg[:RISK_SCAN_CHARS]):
            # a high-risk token is present but no class matched: never a silent "none"
            out["unresolved"].append("command:risk-token-unclassified")
            doubt = True
    return doubt


SED_SCRIPT = re.compile(r"[0-9$,;!pPqQ=dl+~]+|(?:\d+|\$|/[\w. ^$-]{0,60}/)(?:,(?:\d+|\$|/[\w. ^$-]{0,60}/))?!?[pPdq=]?"
                        r"|s/[\w. ^$-]{0,60}/[\w. -]{0,60}/[gpiI0-9]{0,4}")


def reader_pure(seg):
    """True for a read-only verb that writes nowhere and runs nothing: its words are data, so a risk word in a
    pattern is not a risk. An option that writes a file or runs a program (sort -o, --compress-program, rg --pre,
    git diff --output, --ext-diff, and any unique prefix of those long options such as `--outp`) makes it a plain
    command again; so does a second file name of uniq (its output file) and an option the tool is not known by."""
    if not READERS.match(seg):
        return False
    w = seg.split()
    if w[0] in ("sort", "tree", "less") and any(re.fullmatch(r"-[A-Za-z]*[oO]\S*", x) for x in w[1:]):
        return False                    # sort -o FILE, tree -o FILE, less -o FILE write FILE
    if w[0] in ("less", "more") and any(x.startswith("+") for x in w[1:]):
        return False                    # less +!CMD runs CMD
    if w[0] == "yq" and any(re.fullmatch(r"-[A-Za-z]*i\S*|--inplace", x) for x in w[1:]):
        return False                    # yq -i edits the file
    if w[0] == "uniq" and len([x for x in w[1:] if not x.startswith("-")]) >= 2:
        return False                    # uniq INPUT OUTPUT writes OUTPUT
    if w[0] == "sed":
        # sed -n 'SCRIPT' FILE: the script can run a command (`e`) or write a file (`w`), so only a plain print, delete
        # or quit script (line numbers, addresses, `$`, commas, p/d/q/= and a plain s///p) is data; -e, -f, -i, -s and --* options are not
        opts = [x for x in w[1:] if x.startswith("-")]
        pos = [x for x in w[1:] if not x.startswith("-")]
        if any(x != "-n" for x in opts) or not pos or not SED_SCRIPT.fullmatch(pos[0]):
            return False
    if w[0] == "git" and any(x.startswith("-O") for x in w[1:]):
        return False                    # git grep -O<cmd> opens the matches in a pager program
    return not any(long_opt_is(x, READER_CODE_LONG) for x in w[1:])


def has_risk(text, d=None):
    """True when text holds a high-risk token (built-in patterns or the table's high_risk_tokens)."""
    t = text[:RISK_SCAN_CHARS]
    if BUILTIN_HIGH_RISK.search(t):
        return True
    toks = (d or {}).get("classes", {}).get("high_risk_tokens", [])
    return any(re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(x), t) for x in toks)


def strings_of(obj, skip=("content",), cap=2000):
    """(strings, cut): every string of a decoded JSON value (at most `cap` nodes), except the values of the keys in
    `skip`; cut is True when the node cap stopped the scan, so some strings were not read."""
    texts, stack, seen = [], [obj], 0
    while stack and seen < cap:
        x = stack.pop()
        seen += 1
        if isinstance(x, str):
            texts.append(x)
        elif isinstance(x, dict):
            stack.extend(v for k, v in x.items() if k not in skip)
        elif isinstance(x, list):
            stack.extend(x)
    return texts, bool(stack)


def risk_texts(payload_text):
    """The strings of a hook payload that a risky action can hide in, decoded from JSON so that a newline or tab
    is real whitespace: every string of tool_input except `content` (a command, a path, an MCP argument, in any
    key); falls back to the raw text with the JSON escapes for a newline, tab and carriage return read as whitespace."""
    try:
        obj = json.loads(payload_text)
    except (ValueError, RecursionError):
        obj = None
    texts, cut = [], False
    if isinstance(obj, dict) and isinstance(obj.get("tool_input"), dict):
        texts, cut = strings_of(obj["tool_input"])
    elif obj is not None:
        texts, cut = strings_of(obj, skip=())
    if obj is None or not texts:
        texts.append(re.sub(r"\\(?:[ntr]|u000[9aAdD])", " ", payload_text[:RISK_SCAN_CHARS + 1]))
    return texts, cut


def fail_closed_risky(t):
    """Tables unreadable: True when t may hold a high-risk action. Needs no table: the raw text and the simple
    commands the shell analyser finds (so quoted verbs, git options and continuations are read). A text longer than the
    scan ceiling is risky (the part after the ceiling was not read)."""
    if len(t) > RISK_SCAN_CHARS:
        return True
    if BUILTIN_HIGH_RISK.search(t):
        return True
    try:
        segs, _ = analyse(t)
    except (ValueError, RecursionError):
        segs = lenient_segments(t)[0]
    except Exception:
        return True              # a defect of the analyser is never read as "not risky"
    return any(x in SENTINELS or BUILTIN_HIGH_RISK.search(x) or (READERS.match(x) and not reader_pure(x)) for x in segs)


def fail_closed(event, payload_text, why):
    out = {"mode": "shadow", "event": event, "error": why, "fallback": "bounded", "layers": ["L1"], "must": [],
           "should": [], "pending": [], "action_class": "none", "action_classes": [], "blocked": False,
           "blocked_reason": "", "unresolved": ["input:unreadable"], "reasons": [], "truncated": False,
           "budget_chars": 3000, "catalog_sha256": "", "ids_omitted": 0, "should_complete": False}
    if event == "PreToolUse" and payload_text:
        texts, cut = risk_texts(payload_text)
        if cut:
            out["blocked"] = True
            out["blocked_reason"] = "input unreadable and too large to scan: the part after the node cap was not read"
        elif any(fail_closed_risky(t) for t in texts):
            out["blocked"] = True
            out["blocked_reason"] = "input unreadable and holds a high-risk token"
    return out


def dumps(o):
    return json.dumps(o, sort_keys=True, ensure_ascii=True, separators=(",", ":")) + "\n"


def subject_salt(path):
    """A random per-log salt (0600, next to the log) so a short subject cannot be guessed from its hash. Created
    atomically (a private temp file, then a hard link that fails when the salt exists), so parallel first runs all
    end up with the same complete salt and none loses its record."""
    sp = os.path.join(os.path.dirname(path) or ".", "router_shadow.salt")

    def read():
        try:
            with open(sp, "rb") as fh:
                salt = fh.read()
            return salt if len(salt) >= 16 else None
        except OSError:
            return None

    salt = read()
    if salt:
        return salt
    salt = os.urandom(32)
    tmp = "%s.%d.%s.tmp" % (sp, os.getpid(), salt[:4].hex())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as fh:
        fh.write(salt)
    try:
        try:
            os.link(tmp, sp)
        except FileExistsError:
            other = read()
            if other:
                return other
            os.replace(tmp, sp)         # an existing salt shorter than 16 bytes is replaced atomically
        except OSError:
            os.replace(tmp, sp)         # no hard links on this file system
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass
    return read() or salt


def shadow_log(path, rec, subject):
    """Append one record: hashes and counts only, never prompt, command, path or declaration text."""
    try:
        os.makedirs(os.path.dirname(path) or ".", mode=0o700, exist_ok=True)
        rec["subject_sha256"] = hashlib.sha256(subject_salt(path) + subject.encode("utf-8", "replace")).hexdigest()
        rec["subject_chars"] = len(subject)
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as fh:
            fh.write(json.dumps(rec, sort_keys=True, separators=(",", ":")) + "\n")
    except OSError as exc:
        sys.stderr.write("router: shadow log not written: %s\n" % exc)


def log_record(path, event, agent, window, out, text, subject, catalog):
    shadow_log(path, {"v": 1, "ts": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                      "event": event, "agent": agent, "window": window, "action_class": out["action_class"],
                      "must": out["must"], "should": out["should"], "pending": out["pending"],
                      "fallback": out["fallback"], "blocked": out["blocked"], "unresolved": out["unresolved"],
                      "failed_closed": "error" in out, "output_sha256": hashlib.sha256(text.encode()).hexdigest(),
                      "catalog_sha256": catalog}, subject)


# ---------------------------------------------------------------- data check
def check_data(root):
    try:
        d = load_data(root)
    except DataError as exc:
        print("BLIND: %s" % exc)
        return 2
    errs = []
    cards = d["cards"]
    lim = d["classes"]["limits"]
    for c in d["classes"]["classes"]:
        if len(c["must"]) > lim["max_must"]:
            errs.append("class %s has %d must ids (max %d)" % (c["name"], len(c["must"]), lim["max_must"]))
        size = 0
        for i in c["must"]:
            if i not in cards:
                errs.append("class %s: must id %s is not an anchor" % (c["name"], i))
                continue
            try:
                size += os.path.getsize(os.path.join(root, cards[i]["rule"]))
            except OSError:
                errs.append("class %s: rule file of %s unreadable" % (c["name"], i))
        if size > lim["max_bytes"]:
            errs.append("class %s: %d B of rule text over %d" % (c["name"], size, lim["max_bytes"]))
        elif size > lim["warn_bytes"]:
            print("warn: class %s is %d B (warn at %d)" % (c["name"], size, lim["warn_bytes"]))
        if not c["must"]:
            errs.append("class %s has no must ids" % c["name"])
    # ONE credential and governance boundary: the table rows must be the router's own constants
    for c in d["classes"]["classes"]:
        want = {"credential": [CRED_SRC, SSH_SRC, CRED_SRC2], "governance-edit": [GOV_SRC]}.get(c["name"])
        if want and c.get("path_commands", [])[:len(want)] != want:
            errs.append("class %s: path_commands differ from the router's shared boundary constants" % c["name"])
    for p in d["rules"]["pins"]:
        for i in p["should"]:
            if i not in cards:
                errs.append("pin %s: %s is not an anchor" % (p["id"], i))
        for ph in p["any"]:
            if len(ph) < 2 or ph != ph.casefold():
                errs.append("pin %s: phrase %r is too short or not lowercase" % (p["id"], ph))
    for pc in d["paths"]:
        for i in pc.get("should", []):
            if i not in cards:
                errs.append("path class %s: %s is not an anchor" % (pc["name"], i))
    for g in d["triggers"]:
        if g not in d["groups"]:
            errs.append("trigger group %s is not in the L1 index" % g)
    for g, ids in d["groups"].items():
        for i in ids:
            if i not in cards:
                errs.append("L1 index lists %s which has no card" % i)
    tiers = d["budgets"]["tiers"]
    mins = [t["min_window"] for t in tiers]
    if not tiers or mins[-1] != 0 or mins != sorted(mins, reverse=True):
        errs.append("budget tiers must descend and end at min_window 0")
    for t in tiers:
        if not 0 < t["budget_chars"] <= 9000:
            errs.append("budget_chars %s outside 1..9000 (platform limit 10000)" % t["budget_chars"])
    for e in errs:
        print("FAIL: " + e)
    print("check-data: %d error(s)" % len(errs))
    return 1 if errs else 0


def subject_of(payload, raw):
    if isinstance(payload, dict):
        tin = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
        return str(payload.get("prompt") or tin.get("command") or tin.get("file_path") or "")
    return raw if isinstance(raw, str) else ""


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")))
    ap.add_argument("--event")
    ap.add_argument("--payload")
    ap.add_argument("--agent", default="unknown")
    ap.add_argument("--window", default="unknown")
    ap.add_argument("--shadow-log", default=None)
    ap.add_argument("--declare", default=None)
    ap.add_argument("--mode", default="shadow", choices=["shadow"])
    ap.add_argument("--check-data", action="store_true")
    a = ap.parse_args(argv)
    if a.check_data:
        return check_data(a.root)
    path = a.shadow_log or os.environ.get("HELIX_CONTEXT_SHADOW_LOG") or os.path.join(
        os.environ.get("HOME", "."), ".local", "state", "helix-context", "router_shadow.jsonl")
    window = "unknown"
    if a.window != "unknown":
        window = int(a.window) if re.fullmatch(r"\d{1,12}", a.window) else "invalid"

    def closed(raw, why, rc=2):
        out = fail_closed(a.event, raw, why)
        text = dumps(out)
        sys.stdout.write(text)
        if a.event in EVENTS:
            log_record(path, a.event, a.agent, window, out, text, raw if isinstance(raw, str) else "", "")
        return rc

    if a.event not in EVENTS or not a.payload:
        sys.stdout.write(dumps(fail_closed(a.event, "", "unknown event or no payload")))
        sys.stderr.write("router: --event must be one of %s and --payload is required\n" % ", ".join(EVENTS))
        return 2
    try:
        raw = sys.stdin.read() if a.payload == "-" else open(a.payload, encoding="utf-8", errors="replace").read()
    except OSError as exc:
        return closed("", "payload unreadable: %s" % type(exc).__name__)
    try:
        payload = json.loads(raw)
    except (ValueError, RecursionError) as exc:
        return closed(raw, "payload is not usable json: %s" % type(exc).__name__)
    declare = {}
    if a.declare:
        try:
            dj = jload(a.declare)
            declare = {"class_names": [dj["class"]] if isinstance(dj.get("class"), str) else [],
                       "add": [x for x in dj.get("add", []) if isinstance(x, str)]}
        except (DataError, AttributeError, TypeError) as exc:
            return closed(raw, "declaration unreadable: %s" % type(exc).__name__)
    try:
        d = load_data(a.root)
    except DataError as exc:
        return closed(raw, "data unreadable: %s" % exc)
    try:
        out = build(d, a.event, payload, window, declare)
    except Exception as exc:        # any defect of the router itself fails closed with exit 2, never a traceback
        return closed(raw, "internal error: %s" % type(exc).__name__)
    out.update({"mode": "shadow", "event": a.event, "agent": a.agent, "catalog_sha256": d["catalog_sha256"],
                "window": window})
    text = dumps(out)
    sys.stdout.write(text)
    log_record(path, a.event, a.agent, window, out, text, subject_of(payload, raw), d["catalog_sha256"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
