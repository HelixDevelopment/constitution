#!/usr/bin/env python3
"""tests/release/channel_census.py — channel census of the release scripts (round 6, structural; round 12 parser).

Every external command a release script runs is one row of tests/release/channels.tsv, with the channels
through which data reaches it (argv, environment, stdin), the files it writes and its time bound. This tool
finds the invocations in the scripts and checks the table against them.

Usage:
  channel_census.py list SCRIPT...          print one line per invocation: script, line, command, key
  channel_census.py lint TABLE SCRIPT...    check the table; exit 0 clean, 1 findings, 2 blind or bad table
  channel_census.py commands TABLE          print the command names of the table (for runtime recorders)
  channel_census.py netgate SCRIPT...       every network child goes through rc_net and every command is
                                            classified by its syntax, default deny (see netgate below);
                                            exit 0 clean, 1 findings, 2 blind
  channel_census.py netgate --sites SCRIPT...  the same, and first one SITE line per invocation:
                                            script, line, program, wrapper (or -), class

How invocations are found (a static instrument; its limits are stated in the threat model and in the netgate
section below). Round 12: from the parser of the network-spawn gate (class Parser, class Gate), with no lookup on the
checking host, so the result is the same on every host and with an empty PATH (§11.4.50). Rounds 6 to 11 used a
regular expression and kept only the words that shutil.which() found on the host; the round-11 review showed that
this dropped every program absent on the checking host (F1). The parser finds the same 128 invocations of the
release scripts, with the same lines, keys and wrappers (docs/qa/con227_234_2026_11_11/round12/parity.txt):
  * every simple command, also inside a command or process substitution, a here-document, a trap string, a
    compound command or a function body, is read with its quotes, escapes, redirections and assignments;
  * a call of a function of the scripts is not an invocation (its body is read like any other code); a call of a
    function of the helper library (a name starting with rc_ or _rc_) is not an invocation either;
  * a wrapper function (rc_net, nt, net) is followed into its argument: "nt gh api" is the command gh, "net
    ls-remote" is git. The wrappers themselves are rows too (timeout inside nt, git inside net).
  * an exec with a command word ("exec -c -a NAME "$BASH" ...", round 7) is an invocation of that command;
  * the key is the script name, the command and the first 8 hex digits of sha256 of the whitespace-
    normalised line, so a row goes stale when its line changes.
  * a script the parser cannot read is a lint finding (never a short census).

Lint findings: an invocation with no row; a row whose invocation is gone; a value outside the closed
vocabulary; a secret channel on any row but the two allowed ones; a line that names a secret variable
(_rpg_tok, TOKEN_VAR, M3W_GITEA_TOKEN) that is neither an allowed secret row nor listed as a secret-ref row;
a parse error.
"""
import bisect
import hashlib
import re
import sys

SECRET = re.compile(r'_rpg_tok|TOKEN_VAR|M3W_GITEA_TOKEN')
COLS = ["script", "command", "key", "argv", "env", "stdin", "files", "bound", "note"]
VOCAB = {
    "argv": {"fixed", "validated-data", "url-validated", "caller-path", "own-argv"},
    "env": {"allowlist", "net-allowlist", "allowlist+token", "empty"},
    "stdin": {"none", "pipe-local", "pipe-network-text", "token-config", "file-local", "state-pipe"},
    "files": {"none", "rundir", "repo-refs", "repo-tags", "temp-create", "temp-remove"},
    "bound": {"local", "nt-timeout", "curl-m60", "publisher"},
}
# the only two rows allowed to carry the token, and the channel each may use
# (round 7: the re-execution of rc_env_clean carries the token variable on its fd 9 state pipe, never in an argv or
# in its environment, which is empty)
ALLOWED_SECRET = {("release_publish_gitea.sh", "curl"): ("stdin", "token-config"),
                  ("tag_and_release.sh", "bash"): ("env", "allowlist+token"),
                  ("redact_cut.sh", "bash"): ("stdin", "state-pipe")}


def invocations(path):
    return [(a, i, c, k, norm) for a, i, c, k, norm, _ in scan(path)]


def scan(path):
    """invocations with the wrapper each was reached through: (script, line, command, key, line text, via);
    via is "rc_net", "nt", "net", "exec" or "" (a plain command position).

    Round 12 (F1 of the round-11 review): read from the parser of the network-spawn gate (class Gate below), with no
    lookup on the checking host: the census of round 6 to 11 found command words with a regular expression and kept
    only the words shutil.which() found on the host. The parser finds the same 128 invocations of the release
    scripts, with the same lines, keys and wrappers, alone and together (docs/qa/con227_234_2026_11_11/round12,
    parity.txt), and it finds every program, also one absent on the host. A call of a function of the helper
    library (a name starting with rc_ or _rc_) that is not analysed here is a call, not an invocation, as before."""
    g = Gate([path]).run()
    out = [(n, l, p, hashlib.sha256(norm.encode()).hexdigest()[:8], norm, via)
           for n, l, p, via, _cls, norm in g.sites if not p.startswith(("rc_", "_rc_"))]
    return sorted(out, key=lambda x: x[1])


def parse_errors(path):
    return [f for f in Gate([path]).findings if f.startswith("parse error")]


def secret_lines(path):
    name = path.rsplit("/", 1)[-1]
    out = []
    for i, l in enumerate(open(path).read().split("\n"), 1):
        t = l.strip()
        if not t or t.startswith("#"):
            continue
        if SECRET.search(blank_comments(l)):
            norm = " ".join(l.split())
            out.append((name, i, hashlib.sha256(norm.encode()).hexdigest()[:8], norm))
    return out


def blank_comments(l):
    return re.sub(r'(^|\s)#\s.*$', r'\1', l)


def read_table(path):
    rows, bad = [], []
    for n, l in enumerate(open(path).read().split("\n"), 1):
        if not l.strip() or l.startswith("#"):
            continue
        f = l.split("\t")
        if len(f) != len(COLS):
            bad.append("table line %d: %d fields, want %d" % (n, len(f), len(COLS)))
            continue
        rows.append(dict(zip(COLS, f), _line=n))
    return rows, bad


def lint(table, scripts):
    rows, findings = read_table(table)
    if not rows:
        print("BLIND: the table has no rows")
        return 2
    inv = []
    for s in scripts:
        inv += invocations(s)
    if not inv:
        print("BLIND: no invocation found in the scripts")
        return 2
    for s in scripts:
        findings += parse_errors(s)   # round 12: a script the parser cannot read is a finding, never a short census
    netvia = {}
    for s in scripts:
        for a, i, c, k, norm, via in scan(s):
            netvia.setdefault((a, c, k), set()).add(via)
    have = {(r["script"], r["command"], r["key"]) for r in rows if r["command"] != "-"}
    found = {(a, c, k) for a, _, c, k, _ in inv}
    for a, i, c, k, norm in inv:
        if (a, c, k) not in have:
            findings.append("no row: %s:%d %s key=%s | %s" % (a, i, c, k, norm[:100]))
    for r in rows:
        if r["command"] == "-":
            continue
        if (r["script"], r["command"], r["key"]) not in found:
            findings.append("stale row (table line %d): %s %s key=%s" % (r["_line"], r["script"], r["command"], r["key"]))
        for col, vals in VOCAB.items():
            if r[col] not in vals:
                findings.append("table line %d: %s=%r is not in the vocabulary" % (r["_line"], col, r[col]))
        # round 11: env 'net-allowlist' exactly on the rows whose command is reached through rc_net (or nt/net)
        vias = netvia.get((r["script"], r["command"], r["key"]), set())
        if vias and (r["env"] == "net-allowlist") != (vias <= {"rc_net", "nt", "net"}):
            findings.append("table line %d: env=%s but the command is reached via %s" % (r["_line"], r["env"], ",".join(sorted(v or "-" for v in vias))))
        allowed = ALLOWED_SECRET.get((r["script"], r["command"]))
        for col, sv in (("stdin", "token-config"), ("env", "allowlist+token"), ("stdin", "state-pipe")):
            if r[col] == sv and allowed != (col, sv):
                findings.append("table line %d: secret channel %s=%s on a row that may not carry the token" % (r["_line"], col, sv))
    for s in scripts:
        lines = open(s).read().split("\n")
        # round 7: the first command after loading the helper is rc_env_clean (the positive environment)
        lock = next((i for i, l in enumerate(lines, 1) if re.match(r"rc_env_clean\s", l)), None)
        if lock is None and any(l.strip().startswith(". ") and "redact_cut.sh" in l for l in lines):
            findings.append("%s loads redact_cut.sh but never calls rc_env_clean" % s.rsplit("/", 1)[-1])
        if lock is not None:
            for a, i, c, k, norm in invocations(s):
                if i < lock:
                    findings.append("external command before rc_env_clean: %s:%d %s (it gets the caller's whole environment)" % (a, i, c))
    secret_refs = {(r["script"], r["key"]) for r in rows if r["command"] == "-"}
    secret_rows = {(r["script"], r["key"]) for r in rows
                   if (r["script"], r["command"]) in ALLOWED_SECRET and
                   r[ALLOWED_SECRET[(r["script"], r["command"])][0]] == ALLOWED_SECRET[(r["script"], r["command"])][1]}
    for s in scripts:
        for a, i, k, norm in secret_lines(s):
            if (a, k) not in secret_refs and (a, k) not in secret_rows:
                findings.append("secret reference with no secret-ref or allowed row: %s:%d key=%s | %s" % (a, i, k, norm[:100]))
    for f in findings:
        print("FINDING " + f)
    print("CENSUS invocations=%d rows=%d secret_lines=%d findings=%d" %
          (len(inv), sum(1 for r in rows if r["command"] != "-"), sum(len(secret_lines(s)) for s in scripts), len(findings)))
    return 1 if findings else 0


# ---- round 12 (F1 of the round-11 review): the network-spawn gate reads the shell syntax and denies by default ----
# Every network child of a release script (a command that can open a connection itself, or that runs one that can)
# is started through rc_net, whose environment is the fixed network allow-list; nothing else may start one. Round 11
# found command words with a regular expression and dropped every word that shutil.which() could not find on the
# checking host, so a quoted, escaped, redirection-prefixed or path command word, a trap string, coproc, alias,
# command -p, and every program absent from that host passed (the round-11 review, F1). Round 12 parses the scripts
# (class Parser: quotes, escapes, line continuations, comments, every substitution form, here-documents, redirections,
# assignments, pipelines, lists, compound commands, function definitions) and classifies every command by its
# syntax alone, with no lookup on the host (deterministic on every host, §11.4.50). DEFAULT-DENY: a command the gate
# cannot classify is a finding. The classes (class Gate, and docs/qa/con227_234_2026_11_11/round12/class_inventory.md):
#   * the command word must be a plain literal name (no quote, escape, expansion, glob or brace character, no '/');
#     otherwise "command word the gate cannot classify";
#   * a function of the analysed scripts is a call (its body is checked like any other code); rc_net runs its first
#     argument as a network child; nt and net are trusted wrappers only when computed so (every command of their body
#     is a test builtin or a call of rc_net or of a trusted wrapper; each defined exactly once);
#   * a builtin is classified by its own rule (BUILTIN_SAFE; exec, command, builtin, eval, trap, source/., hash,
#     mapfile/readarray, compgen, declare/local/typeset have rules; alias, enable, complete, compopt, fc, bind and
#     history are refused);
#   * an external program must be a network command reached through rc_net or a trusted wrapper (NETCMDS), one of
#     the three allowed interpreter calls (ALLOW_EXEC), a local program that cannot start a process (LOCAL_SIMPLE),
#     or a programmable local program whose program text is static and checked (awk, sed, sort, sqlite3 -safe);
#     anything else is "unclassified command (default deny)";
#   * coproc, ${ cmd; } (bash 5.3), ${x@P}, a /dev/tcp or /dev/udp redirection, an assignment to a name that changes
#     how a command is found or run (PATH, BASH_CMDS, LD_*, ... DANGER_NAMES), and a parse error are findings.
# Limits (stated, §11.4.6): a static reader of the bash syntax the release scripts use (an unsupported form is a
# parse error, a finding, never a pass); a value that arrives as data at run time is not seen: an argument list that
# rc_net later runs is seen as the word rc_net runs, an option such as -cmd smuggled into an expanded sqlite3 argument,
# the arithmetic evaluation of a variable's text (a[$(cmd)] in a value), the path of a sourced file behind its
# expanded prefix, the target of an expanded redirection; the PATH and the hash table bash inherits from its caller.
NETCMDS = {"git", "ssh", "scp", "sftp", "curl", "wget", "gh", "glab", "nc", "ncat", "netcat", "socat", "rsync",
           "telnet", "ftp", "lftp", "aria2c", "http", "https", "openssl", "gpg", "timeout"}
EXECWRAP = {"bash", "sh", "dash", "zsh", "ksh", "mksh", "busybox", "python", "python3", "perl", "ruby", "node",
            "env", "nice", "nohup", "setsid", "stdbuf", "xargs", "sudo", "doas", "chrt", "ionice", "taskset", "flock",
            "unshare", "nsenter", "script", "watch", "parallel", "find", "make", "expect", "su", "runuser", "systemd-run"}
# local programs that cannot start a process (none of them has an option or a program text that runs a command)
LOCAL_SIMPLE = {"cat", "chmod", "cp", "cut", "date", "grep", "jq", "mktemp", "rm", "rmdir", "sha256sum", "tr",
                "unlink", "wc"}
# local programs whose program text or options can start a process: allowed only after their own check
LOCAL_PROG = {"awk", "sed", "sort", "sqlite3"}
LOCAL_OK = LOCAL_SIMPLE | LOCAL_PROG
# (script, via, text the line must contain): the only interpreter calls a release script makes
ALLOW_EXEC = {("tag_and_release.sh", "rc_net", "rc_net bash scripts/badges/compute_badges.sh"),
              ("tag_and_release.sh", "", "bash scripts/release_publish_gitea.sh"),
              ("redact_cut.sh", "exec", 'exec -c -a "$_RC_ENV_MARK" "$BASH" "$0" "$@"')}
# (script, function) that may run a command named by an expansion or assign a name read at run time: rc_net's
# builtin exec "$@"; _rc_env_closefds's eval "exec $n<&-" ($n matched ^[0-9]+$); _rc_env_restore's printf -v "$n"
# (n matched ^[A-Za-z_][A-Za-z0-9_]{0,63}$ and not _rc_env_reserved: the caller's own environment, re-read after the
# re-exec; rc_env_lockdown then decides again)
DYN_OK = {("redact_cut.sh", "rc_net"), ("redact_cut.sh", "_rc_env_closefds"), ("redact_cut.sh", "_rc_env_restore")}
TRUST_CAND = ("nt", "net")
# what a trusted wrapper runs: None = its first argument (nt), a name = that program with the call's arguments (net)
GATE_WRAPPERS = {"nt": None, "net": "git"}
BUILTIN_SAFE = {":", "[", "test", "true", "false", "echo", "printf", "cd", "pwd", "read", "readonly", "declare",
                "typeset", "local", "export", "unset", "set", "shift", "break", "continue", "return", "exit", "let",
                "getopts", "umask", "ulimit", "wait", "kill", "shopt", "type", "times", "dirs", "pushd", "popd",
                "jobs", "disown", "caller", "help", "logout", "suspend", "unalias", "bg", "fg"}
BUILTIN_RULE = {"exec", "command", "builtin", "eval", "trap", "source", ".", "hash", "mapfile", "readarray", "compgen"}
BUILTIN_DENY = {"alias", "enable", "complete", "compopt", "fc", "bind", "history"}
BUILTINS = BUILTIN_SAFE | BUILTIN_RULE | BUILTIN_DENY
# names whose value changes how bash finds or runs a command, or what a child loads before main()
DANGER_NAMES = {"PATH", "EXECIGNORE", "BASH_ENV", "ENV", "PS0", "PS1", "PS2", "PS4", "PROMPT_COMMAND", "SHELLOPTS",
                "BASHOPTS", "BASH_LOADABLES_PATH", "BASH_CMDS", "BASH_ALIASES", "GCONV_PATH"}
BASH_WORDS = ('"$BASH"', "$BASH", '"${BASH}"', "${BASH}")
RESERVED = {"if", "then", "else", "elif", "fi", "do", "done", "case", "esac", "while", "until", "for", "in",
            "select", "function", "time", "{", "}", "!", "[[", "]]", "coproc"}
METACH = " \t\n;&|()<>"
NAME_RE = re.compile(r'[A-Za-z_][A-Za-z0-9_]*\Z')
FUNC_RE = re.compile(r'[A-Za-z_][A-Za-z0-9_-]*\Z')
# a command word the gate classifies: [ : . or a name of letters, digits, _ . + - (no quote, escape, expansion, glob,
# brace, tilde or path character: bash would expand or look such a word up in a way the gate does not follow)
CMDNAME_RE = re.compile(r'(\[|:|\.|[A-Za-z0-9_][A-Za-z0-9_.+-]*)\Z')
SUBST_RE = re.compile(r'\$\(|`')
ASSIGN_RE = re.compile(r'[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=')
FDVAR_RE = re.compile(r'\{[A-Za-z_][A-Za-z0-9_]*\}\Z')
PEEK_RE = re.compile(r'[^\s;&|()<>\'"\\$`]+')
REDIR_OPS = ("&>>", "&>", "<<<", "<<-", "<<", "<>", "<&", ">&", ">>", ">|", "<", ">")
DIGITS = "0123456789"
LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"


class ParseError(Exception):
    pass


class Word(object):
    """one shell word: raw text; lit (plain unquoted characters only); sval (its value after quote removal, None
    when it holds an expansion); tail (the static text after its last expansion); dyn (holds an expansion)"""
    __slots__ = ("raw", "lit", "sval", "tail", "dyn", "line")


class Cmd(object):
    """one simple command (or the redirections of a compound command): assignments, words, redirections"""
    __slots__ = ("line", "func", "assigns", "words", "redirs", "heredocs")

    def __init__(self, line, func):
        self.line, self.func = line, func
        self.assigns, self.words, self.redirs, self.heredocs = [], [], [], []


def is_danger(name):
    return name in DANGER_NAMES or name.startswith("LD_")


class Parser(object):
    """A recursive-descent reader of the bash syntax the release scripts use. Every simple command (also inside a
    function, a compound command, a command substitution, a process substitution, a backquote, an unquoted
    here-document, a parameter or arithmetic expansion) is recorded in cmds with the line of its first word and the
    function it belongs to. A form it does not support raises ParseError; a form the gate refuses is a problem."""

    def __init__(self, text, script, line0=1, func="", shared=None):
        self.t, self.n, self.i = text, len(text), 0
        self.script, self.line0, self.func = script, line0, func
        self.nls = [k for k, c in enumerate(text) if c == "\n"]
        if shared is None:
            shared = ([], [], [])
        self.cmds, self.problems, self.funcdefs = shared
        self.heredocs = []

    # -- positions --
    def line(self, i):
        return self.line0 + bisect.bisect_left(self.nls, i)

    def err(self, msg):
        raise ParseError("%s:%d: %s" % (self.script, self.line(self.i), msg))

    def problem(self, i, msg):
        self.problems.append((self.line(i), self.func, msg))

    def child(self, text, pos):
        return Parser(text, self.script, self.line(pos), self.func, (self.cmds, self.problems, self.funcdefs))

    def parse_all(self):
        self.parse_list(set(), "")
        self.skip_ws_nl()
        if self.i < self.n:
            self.err("unexpected %r" % self.t[self.i])
        if self.heredocs:
            self.err("here-document without a body")

    # -- blanks, comments, newlines --
    def skip_blank(self):
        t, n = self.t, self.n
        while self.i < n:
            c = t[self.i]
            if c in " \t":
                self.i += 1
            elif c == "\\" and self.i + 1 < n and t[self.i + 1] == "\n":
                self.i += 2
            else:
                return

    def skip_comment(self):
        j = self.t.find("\n", self.i)
        self.i = self.n if j < 0 else j

    def skip_ws_nl(self):
        while True:
            self.skip_blank()
            if self.i < self.n and self.t[self.i] == "#":
                self.skip_comment()
            if self.i < self.n and self.t[self.i] == "\n":
                self.newline()
                continue
            return

    def newline(self):
        """consume a newline, then the bodies of the here-documents opened on that line"""
        self.i += 1
        pend, self.heredocs = self.heredocs, []
        for delim, strip, quoted, cmd in pend:
            start, body = self.i, []
            while True:
                if self.i >= self.n:
                    self.err("here-document %r ended by the end of the file" % delim)
                j = self.t.find("\n", self.i)
                j = self.n if j < 0 else j
                ln = self.t[self.i:j]
                self.i = min(j + 1, self.n)
                if (ln.lstrip("\t") if strip else ln) == delim:
                    break
                body.append(ln)
            text = "".join(x + "\n" for x in body)
            cmd.heredocs.append((text, quoted))
            if not quoted:
                c = self.child(text, start)
                c.read_dq(None)

    def peek_word(self):
        m = PEEK_RE.match(self.t, self.i)
        if not m:
            return None
        j = m.end()
        if j < self.n and self.t[j] not in METACH:
            return None
        return m.group()

    # -- lists, pipelines, commands --
    def parse_list(self, stop_words, stop_chars):
        t = self.t
        while True:
            self.skip_ws_nl()
            if self.i >= self.n:
                return
            c = t[self.i]
            if c in stop_chars:
                return
            if t.startswith(";;", self.i) or t.startswith(";&", self.i):
                return
            if c in ";)":
                self.err("unexpected %r" % c)
            if self.peek_word() in stop_words:
                return
            self.parse_andor()
            self.skip_blank()
            if self.i >= self.n:
                return
            c = t[self.i]
            if c == "#":
                self.skip_comment()
            elif c == "\n":
                self.newline()
            elif c == "&":
                self.i += 1
            elif c == ";":
                if t.startswith(";;", self.i) or t.startswith(";&", self.i):
                    return
                self.i += 1
            elif c in stop_chars:
                return
            elif self.peek_word() in stop_words:
                return
            else:
                self.err("unexpected %r" % c)

    def parse_andor(self):
        self.parse_pipeline()
        while True:
            self.skip_blank()
            if self.t.startswith("&&", self.i) or self.t.startswith("||", self.i):
                self.i += 2
                self.skip_ws_nl()
                self.parse_pipeline()
            else:
                return

    def parse_pipeline(self):
        while True:
            self.skip_blank()
            w = self.peek_word()
            if w == "!":
                self.i += 1
                continue
            if w == "time":
                self.i += 4
                self.skip_blank()
                if self.peek_word() == "-p":
                    self.i += 2
                continue
            break
        self.parse_command()
        while True:
            self.skip_blank()
            if self.t.startswith("||", self.i):
                return
            if self.t.startswith("|&", self.i):
                self.i += 2
            elif self.t.startswith("|", self.i):
                self.i += 1
            else:
                return
            self.skip_ws_nl()
            self.parse_command()

    def expect(self, kw):
        self.skip_ws_nl()
        if self.peek_word() != kw:
            self.err("expected %r" % kw)
        self.i += len(kw)

    def parse_command(self):
        self.skip_blank()
        if self.i >= self.n:
            self.err("a command was expected")
        t, i = self.t, self.i
        w = self.peek_word()
        if w == "if":
            self.i += 2
            self.parse_list({"then"}, "")
            self.expect("then")
            self.parse_list({"elif", "else", "fi"}, "")
            while True:
                self.skip_ws_nl()
                k = self.peek_word()
                if k == "elif":
                    self.i += 4
                    self.parse_list({"then"}, "")
                    self.expect("then")
                    self.parse_list({"elif", "else", "fi"}, "")
                    continue
                if k == "else":
                    self.i += 4
                    self.parse_list({"fi"}, "")
                self.expect("fi")
                break
        elif w in ("while", "until"):
            self.i += len(w)
            self.parse_list({"do"}, "")
            self.expect("do")
            self.parse_list({"done"}, "")
            self.expect("done")
        elif w in ("for", "select"):
            self.i += len(w)
            self.skip_blank()
            if t.startswith("((", self.i):
                self.i += 2
                self.arith()
            else:
                v = self.read_word()
                if not (v.lit and NAME_RE.match(v.sval)):
                    self.err("a loop variable that is not a name")
                if is_danger(v.sval):
                    self.problem(i, "assignment to %s (it changes how a command is found or run)" % v.sval)
                self.skip_ws_nl()
                if self.peek_word() == "in":
                    self.i += 2
                    while True:
                        self.skip_blank()
                        if self.i >= self.n or t[self.i] in ";\n":
                            break
                        if t[self.i] == "#":
                            self.skip_comment()
                            continue
                        self.read_word()
            self.skip_blank()
            if self.i < self.n and t[self.i] == ";":
                self.i += 1
            self.expect("do")
            self.parse_list({"done"}, "")
            self.expect("done")
        elif w == "case":
            self.case()
        elif w == "{":
            self.i += 1
            self.parse_list({"}"}, "")
            self.expect("}")
        elif t[i] == "(":
            if t.startswith("((", i):
                self.i += 2
                self.arith()
            else:
                self.i += 1
                self.parse_list(set(), ")")
                self.skip_ws_nl()
                if self.i >= self.n or t[self.i] != ")":
                    self.err("missing ) of a subshell")
                self.i += 1
        elif w == "[[":
            self.cond()
        elif w == "function":
            self.i += 8
            self.skip_blank()
            v = self.read_word()
            if not (v.lit and FUNC_RE.match(v.sval)):
                self.err("a function name that is not a plain name")
            self.skip_blank()
            if t.startswith("(", self.i):
                self.i += 1
                self.skip_blank()
                if not t.startswith(")", self.i):
                    self.err("bad function definition")
                self.i += 1
            self.funcbody(v.sval, v.line)
            return
        elif w == "coproc":
            self.problem(i, "coproc (a coprocess the gate does not follow)")
            self.i += 6
            self.parse_command()
            return
        elif w in RESERVED and w not in ("!", "time"):
            self.err("unexpected reserved word %r" % w)
        else:
            self.simple()
            return
        cmd = Cmd(self.line(i), self.func)   # the redirections of a compound command (recorded when it has one)
        while True:
            self.skip_blank()
            if self.at_redir():
                if not cmd.redirs:
                    self.cmds.append(cmd)
                self.redirect(cmd, None)
                continue
            m = re.match(r'[0-9]+(?=[<>])|\{[A-Za-z_][A-Za-z0-9_]*\}(?=[<>])', t[self.i:self.i + 40])
            if m and not t.startswith("(", self.i + m.end() + 1):
                if not cmd.redirs:
                    self.cmds.append(cmd)
                self.i += m.end()
                self.redirect(cmd, m.group())
                continue
            return

    def funcbody(self, name, line):
        if name in BUILTINS:
            self.problem(self.i, "a function named like the builtin %s (POSIX mode and command run the builtin)" % name)
        self.skip_ws_nl()
        w = self.peek_word()
        if not (w in ("{", "if", "while", "until", "for", "case", "select", "[[") or self.t.startswith("(", self.i)):
            self.err("a function body that is not a compound command")
        outer, self.func = self.func, name
        rec = [name, line, len(self.cmds), None]
        self.funcdefs.append(rec)
        self.parse_command()
        rec[3] = len(self.cmds)
        self.func = outer

    def case(self):
        t = self.t
        self.i += 4
        self.skip_blank()
        self.read_word()
        self.skip_ws_nl()
        if self.peek_word() != "in":
            self.err("case without in")
        self.i += 2
        while True:
            self.skip_ws_nl()
            if self.peek_word() == "esac":
                self.i += 4
                return
            if self.i >= self.n:
                self.err("case without esac")
            if t[self.i] == "(":
                self.i += 1
            while True:
                self.skip_blank()
                if self.i >= self.n or t[self.i] in "|)\n;":
                    self.err("an empty case pattern")
                self.read_word()
                self.skip_blank()
                if t.startswith("|", self.i):
                    self.i += 1
                    continue
                if t.startswith(")", self.i):
                    self.i += 1
                    break
                self.err("a bad case pattern")
            self.parse_list({"esac"}, "")
            self.skip_blank()
            for term in (";;&", ";;", ";&"):
                if t.startswith(term, self.i):
                    self.i += len(term)
                    break

    def cond(self):
        t = self.t
        self.i += 2
        while True:
            self.skip_blank()
            if self.i >= self.n:
                self.err("[[ without ]]")
            c = t[self.i]
            if c == "\n":
                self.newline()
                continue
            if t.startswith("]]", self.i) and (self.i + 2 >= self.n or t[self.i + 2] in METACH):
                self.i += 2
                return
            if c in "()|&<>!":
                self.i += 1
                continue
            if c == ";":
                self.err("; inside [[ ]]")
            ws = self.i
            w = self.read_word()
            if w.sval is not None and SUBST_RE.search(w.sval):
                self.problem(ws, "a quoted command substitution inside [[ ]] (an operand is evaluated as arithmetic)")

    def simple(self):
        t, n = self.t, self.n
        cmd = Cmd(self.line(self.i), self.func)
        self.cmds.append(cmd)
        while True:
            self.skip_blank()
            if self.i >= n:
                return
            c = t[self.i]
            if c == "#" or c in "\n;|)" or (c == "&" and not t.startswith("&>", self.i)):
                return
            if c == "(":
                if (len(cmd.words) == 1 and not cmd.assigns and not cmd.redirs and cmd.words[0].lit and
                        FUNC_RE.match(cmd.words[0].sval)):
                    self.i += 1
                    self.skip_blank()
                    if not t.startswith(")", self.i):
                        self.err("bad function definition")
                    self.i += 1
                    self.cmds.remove(cmd)
                    self.funcbody(cmd.words[0].sval, cmd.line)
                    return
                self.err("unexpected (")
            if self.at_redir():
                self.redirect(cmd, None)
                continue
            w = self.read_word()
            if (w.lit and (w.sval.isdigit() or FDVAR_RE.match(w.sval)) and self.i < n and t[self.i] in "<>" and
                    not t.startswith("(", self.i + 1)):
                self.redirect(cmd, w.sval)
                continue
            assign = bool(ASSIGN_RE.match(w.raw))
            if assign and w.raw.endswith("=") and self.i < n and t[self.i] == "(":
                self.i += 1
                self.array_elems()
                w.lit, w.sval, w.dyn = False, None, True
            if not cmd.words and assign:
                cmd.assigns.append(w)
                continue
            if not cmd.words and not cmd.assigns and not cmd.redirs and w.lit and w.sval in RESERVED:
                self.err("unexpected reserved word %r" % w.sval)
            cmd.words.append(w)

    def array_elems(self):
        while True:
            self.skip_ws_nl()
            if self.i >= self.n:
                self.err("missing ) of an array")
            if self.t[self.i] == ")":
                self.i += 1
                return
            self.read_word()

    def at_redir(self):
        t, i = self.t, self.i
        if t.startswith("&>", i):
            return True
        return i < self.n and t[i] in "<>" and not t.startswith("(", i + 1)

    def redirect(self, cmd, fd):
        t = self.t
        op = next(o for o in REDIR_OPS if t.startswith(o, self.i))
        self.i += len(op)
        self.skip_blank()
        if self.i >= self.n or t[self.i] in "\n;|&)":
            self.err("a redirection without a target")
        start = self.i
        w = self.read_word()
        cmd.redirs.append((fd, op, w))
        if op in ("<<", "<<-"):
            if w.sval is None:
                self.err("a here-document delimiter with an expansion")
            self.heredocs.append((w.sval, op == "<<-", not w.lit, cmd))
            return
        target = w.sval if w.sval is not None else w.raw
        if "/dev/tcp/" in target or "/dev/udp/" in target:
            self.problem(start, "a /dev/tcp or /dev/udp redirection (bash opens a network connection itself)")

    # -- words --
    def read_word(self):
        t, n = self.t, self.n
        w = Word()
        start = self.i
        w.line = self.line(start)
        sv, tail = [], []
        lit, dyn = True, False
        while self.i < n:
            c = t[self.i]
            if c in METACH:
                if c in "<>" and self.i == start and t.startswith("(", self.i + 1):
                    self.i += 2
                    self.until_paren("a process substitution")
                    lit, dyn, tail = False, True, []
                    continue
                break
            if c == "\\":
                if self.i + 1 >= n:
                    self.err("a backslash at the end of the file")
                if t[self.i + 1] == "\n":
                    self.i += 2
                    continue
                lit = False
                sv.append(t[self.i + 1])
                tail.append(t[self.i + 1])
                self.i += 2
                continue
            if c == "'":
                j = t.find("'", self.i + 1)
                if j < 0:
                    self.err("an unterminated single quote")
                sv.append(t[self.i + 1:j])
                tail.append(t[self.i + 1:j])
                lit = False
                self.i = j + 1
                continue
            if c == '"':
                self.i += 1
                d_sv, d_dyn, d_tail = self.read_dq('"')
                lit = False
                sv.extend(d_sv)
                if d_dyn:
                    dyn, tail = True, list(d_tail)
                else:
                    tail.extend(d_tail)
                continue
            if c == "`":
                self.backtick()
                lit, dyn, tail = False, True, []
                continue
            if c == "$":
                k = self.dollar(False)
                lit = False
                if k is None:
                    dyn, tail = True, []
                else:
                    sv.append(k)
                    tail.append(k)
                continue
            sv.append(c)
            tail.append(c)
            self.i += 1
        if self.i == start:
            self.err("unexpected %r" % (t[start] if start < n else "end of file"))
        w.raw = t[start:self.i]
        w.dyn = dyn
        w.lit = lit and not dyn
        w.sval = None if dyn else "".join(sv)
        w.tail = "".join(tail)
        return w

    def read_dq(self, term):
        """the inside of a double-quoted string (term '"') or of an unquoted here-document body (term None):
        returns (static characters, holds an expansion, static text after the last expansion)"""
        t, n = self.t, self.n
        esc = '$`"\\' if term else "$`\\"
        sv, tail, dyn = [], [], False
        while True:
            if self.i >= n:
                if term is None:
                    return sv, dyn, tail
                self.err("an unterminated double quote")
            c = t[self.i]
            if term is not None and c == term:
                self.i += 1
                return sv, dyn, tail
            if c == "\\" and self.i + 1 < n:
                d = t[self.i + 1]
                if d == "\n":
                    self.i += 2
                    continue
                if d in esc:
                    sv.append(d)
                    tail.append(d)
                    self.i += 2
                    continue
            if c == "`":
                self.backtick()
                dyn, tail = True, []
                continue
            if c == "$" and t[self.i + 1:self.i + 2] not in ("'", '"'):
                k = self.dollar(True)
                if k is None:
                    dyn, tail = True, []
                else:
                    sv.append(k)
                    tail.append(k)
                continue
            sv.append(c)
            tail.append(c)
            self.i += 1

    def dollar(self, in_dq):
        """a '$' form at self.i: returns its static text ($'..', $".." and a lone $) or None for an expansion"""
        t, n, i = self.t, self.n, self.i
        nx = t[i + 1] if i + 1 < n else ""
        if nx == "'" and not in_dq:
            self.i = i + 2
            return self.ansi_c()
        if nx == '"' and not in_dq:
            self.i = i + 2
            s, d, _ = self.read_dq('"')
            return None if d else "".join(s)
        if t.startswith("$((", i):
            self.i = i + 3
            self.arith()
            return None
        if nx == "(":
            self.i = i + 2
            self.until_paren("a command substitution")
            return None
        if nx == "{":
            self.i = i + 2
            self.param(in_dq)
            return None
        if nx and (nx in DIGITS or nx in "@*#?$!-"):
            self.i = i + 2
            return None
        if nx and nx in LETTERS:
            j = i + 1
            while j < n and (t[j] in LETTERS or t[j] in DIGITS):
                j += 1
            self.i = j
            return None
        self.i = i + 1
        return "$"

    def ansi_c(self):
        t, n = self.t, self.n
        out = []
        simple = {"n": "\n", "t": "\t", "r": "\r", "a": "\a", "b": "\b", "f": "\f", "v": "\v", "e": "\x1b",
                  "E": "\x1b", "\\": "\\", "'": "'", '"': '"', "?": "?"}
        while self.i < n:
            c = t[self.i]
            if c == "'":
                self.i += 1
                return "".join(out)
            if c == "\\" and self.i + 1 < n:
                d = t[self.i + 1]
                if d in simple:
                    out.append(simple[d])
                    self.i += 2
                    continue
                m = re.match(r'x([0-9A-Fa-f]{1,2})|u([0-9A-Fa-f]{1,4})|U([0-9A-Fa-f]{1,8})|([0-7]{1,3})',
                             t[self.i + 1:self.i + 10])
                if m:
                    hx = m.group(1) or m.group(2) or m.group(3)
                    out.append(chr(int(hx, 16)) if hx else chr(int(m.group(4), 8) & 0xff))
                    self.i += 1 + m.end()
                    continue
                if d == "c" and self.i + 2 < n:
                    out.append(chr(ord(t[self.i + 2]) & 0x1f))
                    self.i += 3
                    continue
                out.append("\\" + d)
                self.i += 2
                continue
            out.append(c)
            self.i += 1
        self.err("an unterminated $'...' string")

    def backtick(self):
        t, n = self.t, self.n
        start = self.i
        j, buf = self.i + 1, []
        while j < n and t[j] != "`":
            if t[j] == "\\" and j + 1 < n and t[j + 1] in "`\\$":
                buf.append(t[j + 1])
                j += 2
                continue
            buf.append(t[j])
            j += 1
        if j >= n:
            self.err("an unterminated backquote")
        self.i = j + 1
        c = self.child("".join(buf), start + 1)
        c.parse_all()

    def until_paren(self, what):
        self.parse_list(set(), ")")
        self.skip_ws_nl()
        if self.i >= self.n or self.t[self.i] != ")":
            self.err("missing ) of %s" % what)
        self.i += 1

    def param(self, in_dq):
        """the inside of ${...}; ${ cmd; } and ${| cmd; } (bash 5.3) run a command list and are a problem"""
        t, n = self.t, self.n
        start = self.i
        if self.i < n and t[self.i] in " \t\n|":
            self.problem(start, "${ command; } substitution (bash 5.3): a command list inside a parameter expansion")
            if t[self.i] == "|":
                self.i += 1
            self.parse_list({"}"}, "")
            self.expect("}")
            return
        while self.i < n:
            c = t[self.i]
            if c == "\\":
                self.i += 2
                continue
            if c == "'" and not in_dq:
                j = t.find("'", self.i + 1)
                if j < 0:
                    self.err("an unterminated single quote")
                self.i = j + 1
                continue
            if c == '"':
                self.i += 1
                self.read_dq('"')
                continue
            if c == "`":
                self.backtick()
                continue
            if c == "$":
                self.dollar(in_dq)
                continue
            if c == "}":
                inner = t[start:self.i]
                self.i += 1
                m = re.match(r'[!#]?[A-Za-z_][A-Za-z0-9_]*\[', inner)
                if m:
                    d, e = 1, m.end()
                    while e < len(inner) and d:
                        d += {"[": 1, "]": -1}.get(inner[e], 0)
                        e += 1
                    if SUBST_RE.search(inner[m.end():e]):
                        self.problem(start, "a command substitution inside an array subscript of ${...} (it is evaluated)")
                if re.search(r'@P\Z', inner):
                    self.problem(start, "${...@P} (prompt expansion runs the command substitutions of the value)")
                return
            self.i += 1
        self.err("missing } of a parameter expansion")

    def arith(self):
        """an arithmetic text after $(( or ((, up to the matching ))"""
        t, n = self.t, self.n
        depth = 0
        while self.i < n:
            c = t[self.i]
            if c == ")" and depth == 0:
                if t.startswith("))", self.i):
                    self.i += 2
                    return
                self.err("an arithmetic expression closed by a single )")
            if c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            elif c == "\\":
                self.i += 2
                continue
            elif c == "'":
                j = t.find("'", self.i + 1)
                if j < 0:
                    self.err("an unterminated single quote")
                if SUBST_RE.search(t[self.i + 1:j]):
                    self.problem(self.i, "a quoted command substitution in arithmetic (it is evaluated)")
                self.i = j + 1
                continue
            elif c == '"':
                q = self.i
                self.i += 1
                sv, _d, _tl = self.read_dq('"')
                if SUBST_RE.search("".join(sv)):
                    self.problem(q, "a quoted command substitution in arithmetic (it is evaluated)")
                continue
            elif c == "`":
                self.backtick()
                continue
            elif c == "$":
                self.dollar(False)
                continue
            self.i += 1
        self.err("an unterminated arithmetic expression")


def awk_strip(prog):
    """the awk program with its string literals, regular-expression literals and comments blanked (a regular
    expression is read only where awk's grammar allows no division: after ( , ~ ! { } ; ? : = & | or a newline)"""
    out, i, n, prev = [], 0, len(prog), "\n"
    while i < n:
        c = prog[i]
        if c == "#":
            j = prog.find("\n", i)
            i = n if j < 0 else j
            continue
        if c == '"':
            j = i + 1
            while j < n and prog[j] != '"':
                j += 2 if prog[j] == "\\" else 1
            out.append('""')
            i, prev = j + 1, '"'
            continue
        if c == "/" and prev in "(,~!{};?:=&|\n":
            j, br = i + 1, False
            while j < n and prog[j] != "\n" and (prog[j] != "/" or br):
                if prog[j] == "\\":
                    j += 2
                    continue
                if prog[j] == "[":
                    br = True
                elif prog[j] == "]":
                    br = False
                j += 1
            out.append("//")
            i, prev = j + 1, "/"
            continue
        out.append(c)
        if c not in " \t":
            prev = c
        i += 1
    return "".join(out)


def awk_runs(prog):
    """why an awk program can start a process or open a network connection, or None"""
    if "/inet" in prog:
        return "a /inet special file"
    s = awk_strip(prog)
    if re.search(r'\bsystem\b', s):
        return "system()"
    if "|" in s.replace("||", "  "):
        return "a pipe to or from a command (|, |&)"
    if "@" in s:
        return "@load, @include or an indirect call"
    return None


def sed_runs(sc):
    """why a sed script can start a process or open a file, or None (a small reader of the GNU sed syntax)"""
    i, n = 0, len(sc)

    def delimited(i, parts):
        if i >= n or sc[i] in "\n\\":
            return -1
        d = sc[i]
        i += 1
        for _ in range(parts):
            while i < n and sc[i] != d:
                i += 2 if sc[i] == "\\" else 1
            if i >= n:
                return -1
            i += 1
        return i

    while i < n:
        while i < n and sc[i] in " \t\n;":
            i += 1
        if i >= n:
            return None
        if sc[i] == "#":
            j = sc.find("\n", i)
            i = n if j < 0 else j
            continue
        for _ in range(2):   # an address, and the second one after ','
            if i < n and sc[i] in DIGITS + "$":
                while i < n and sc[i] in DIGITS + "$~+":
                    i += 1
            elif i < n and sc[i] in "/\\":
                j = delimited(i + 1, 1) if sc[i] == "\\" else delimited(i, 1)
                if j < 0:
                    return "an address the gate cannot read"
                i = j
                while i < n and sc[i] in "IM":
                    i += 1
            while i < n and sc[i] in " \t":
                i += 1
            if i < n and sc[i] == ",":
                i += 1
                while i < n and sc[i] in " \t":
                    i += 1
                continue
            break
        while i < n and sc[i] in " \t!":
            i += 1
        if i >= n:
            return None
        c = sc[i]
        i += 1
        if c in "{}=dDgGhHnNpPxzF":
            continue
        if c in "lqQL":
            while i < n and sc[i] in " \t" + DIGITS:
                i += 1
            continue
        if c in ":btT":
            while i < n and sc[i] not in ";\n":
                i += 1
            continue
        if c in "aic":
            while i < n:
                j = sc.find("\n", i)
                j = n if j < 0 else j
                more = sc[i:j].endswith("\\")
                i = j + 1
                if not more:
                    break
            continue
        if c == "y":
            i = delimited(i, 2)
            if i < 0:
                return "a y command the gate cannot read"
            continue
        if c == "s":
            i = delimited(i, 2)
            if i < 0:
                return "an s command the gate cannot read"
            j = i
            while i < n and sc[i] in "gpiImM" + DIGITS:
                i += 1
            if i < n and sc[i] in "ewW":
                return "the s///%s flag (it runs a command or writes a file)" % sc[i]
            continue
        if c in "erRwWv":
            return "the %s command (it runs a command or opens a file)" % c
        return "a sed command the gate does not know (%r)" % c
    return None


class Gate(object):
    """the network-spawn gate over a set of scripts (netgate), also the parser-based invocation census (sites)"""

    def __init__(self, scripts):
        self.findings, self.sites, self.n_net = [], [], 0
        self.parsed = []
        for s in scripts:
            name = s.rsplit("/", 1)[-1]
            text = open(s).read()
            p = Parser(text, name)
            try:
                p.parse_all()
            except ParseError as e:
                self.findings.append("parse error (the gate refuses what it cannot read): %s" % e)
            self.parsed.append((name, p, text.split("\n")))
        self.names = {x[0] for x in self.parsed}
        self.defs = {}
        for name, p, _ in self.parsed:
            for fname, line, _k0, _k1 in p.funcdefs:
                self.defs.setdefault(fname, []).append((name, p, line))
        self.funcs = set(self.defs)
        # a process is a script and every analysed script it sources (transitively); a call resolves to a function
        # only when every process the calling script runs in defines it (bash resolves functions at run time)
        fdef = {n: set() for n in self.names}
        src = {n: set() for n in self.names}
        for name, p, _ in self.parsed:
            fdef[name] = {d[0] for d in p.funcdefs}
            for c in p.cmds:
                ws, k = c.words, 0
                while k < len(ws) and ws[k].lit and ws[k].sval in ("builtin", "command"):
                    k += 1
                if k + 1 < len(ws) and ws[k].lit and ws[k].sval in ("source", "."):
                    base = ws[k + 1].tail.rsplit("/", 1)[-1]
                    if base in self.names:
                        src[name].add(base)
        self.procs = []
        for n in sorted(self.names):
            seen, todo = set(), [n]
            while todo:
                x = todo.pop()
                if x not in seen:
                    seen.add(x)
                    todo.extend(src[x])
            self.procs.append(frozenset(seen))
        self.fdef = fdef
        self.trusted = {"rc_net"}
        changed = True
        while changed:
            changed = False
            for f in TRUST_CAND:
                if f in self.trusted or len(self.defs.get(f, [])) != 1:
                    continue
                _n, p, _l = self.defs[f][0]
                body = [c for c in p.cmds if c.func == f]
                if body and all(self.wrapper_cmd_ok(f, c) for c in body) and any(
                        c.words and c.words[0].sval in self.trusted for c in body):
                    self.trusted.add(f)
                    changed = True

    def wrapper_cmd_ok(self, f, c):
        """a command of the body of candidate wrapper f: a test builtin, or a call of rc_net or of a trusted
        argument-running wrapper whose target is what f declares it runs (GATE_WRAPPERS): for an argument-running
        wrapper its own arguments ("$@", or timeout ... "$@"); for a fixed-program wrapper that program"""
        if c.assigns or c.redirs or c.heredocs or not c.words or not c.words[0].lit:
            return False
        s = c.words[0].sval
        if s in ("[", "test", "true", "false", ":"):
            return True
        if s not in self.trusted or GATE_WRAPPERS.get(s) or len(c.words) < 2:
            return False
        tg = c.words[1]
        prog = GATE_WRAPPERS.get(f)
        if prog is None:
            return tg.raw == '"$@"' or (tg.lit and tg.sval == "timeout" and c.words[-1].raw == '"$@"')
        return tg.lit and tg.sval == prog

    def fn_kind(self, script, f):
        """True when f is a function in every process script runs in, False in none, None when it differs"""
        k = {any(f in self.fdef[x] for x in P) for P in self.procs if script in P}
        return k.pop() if len(k) == 1 else None

    # -- reporting --
    def norm(self, lines, line):
        return " ".join(lines[line - 1].split()) if 0 < line <= len(lines) else ""

    def find(self, msg, lines, line):
        self.findings.append("%s | %s" % (msg, self.norm(lines, line)[:100]))

    def run(self):
        for name, p, lines in self.parsed:
            for line, func, msg in p.problems:
                self.find("%s: %s:%d in %s" % (msg, name, line, func or "-"), lines, line)
            for c in list(p.cmds):
                self.classify(name, c, lines)
        return self

    # -- classification --
    def classify(self, name, c, lines):
        for w in c.assigns:
            m = ASSIGN_RE.match(w.raw)
            mn = re.match(r'[A-Za-z_][A-Za-z0-9_]*', w.raw)
            if mn is None:   # the parser only files NAME= words here; anything else is unreadable, so it is refused
                self.find("an assignment the gate cannot read: %s:%d" % (name, w.line), lines, w.line)
                continue
            nm = mn.group()
            if is_danger(nm):
                self.find("assignment to %s (it changes how a command is found or run): %s:%d" % (nm, name, w.line), lines, w.line)
            if m and m.group(1) and SUBST_RE.search(m.group(1)):
                self.find("a command substitution in the subscript of an assignment (it is evaluated): %s:%d" % (name, w.line), lines, w.line)
        if c.words:
            self.command(name, c, 0, lines)

    def cannot(self, name, c, w, lines, why):
        self.find("command word the gate cannot classify (%s): %s:%d %s in %s" % (why, name, w.line, w.raw[:40], c.func or "-"), lines, w.line)

    def plain(self, name, c, w, lines):
        """the word is a plain literal name; otherwise a finding"""
        if w.lit and CMDNAME_RE.match(w.sval):
            return True
        if w.dyn:
            why = "expansion in command position"
        elif not w.lit:
            why = "quoted or escaped"
        elif "/" in w.sval:
            why = "a path"
        else:
            why = "a glob, brace, tilde or other character bash expands"
        self.cannot(name, c, w, lines, why)
        return False

    def command(self, name, c, k, lines):
        """the command named by c.words[k] in bash's order: a function, a builtin, a program"""
        w = c.words[k]
        if not self.plain(name, c, w, lines):
            return
        s = w.sval
        kind = self.fn_kind(name, s)
        if s == "rc_net":
            self.external(name, c, k + 1, lines, "rc_net")
        elif kind is None:
            self.find("a name that is a function in one process and a command in another: %s:%d %s" % (name, w.line, s), lines, w.line)
        elif kind:
            if s in TRUST_CAND:
                if GATE_WRAPPERS.get(s):
                    self.site(name, c, w, GATE_WRAPPERS[s], s, lines, c.words[k + 1:])
                else:
                    self.external(name, c, k + 1, lines, s)
        elif s in BUILTINS:
            self.builtin(name, c, k, lines)
        else:
            self.external(name, c, k, lines, "")

    def builtin(self, name, c, k, lines):
        ws = c.words
        s, args = ws[k].sval, ws[k + 1:]
        line = ws[k].line
        if s in BUILTIN_DENY:
            self.find("builtin %s (it defines or loads a command the gate cannot follow): %s:%d" % (s, name, line), lines, line)
            return
        if s in ("declare", "typeset", "local", "export", "readonly", "read", "printf", "mapfile", "readarray",
                 "getopts", "unset", "let", "[", "test"):
            self.names_of(name, c, k, lines)
        if s == "builtin":
            if args and self.plain(name, c, args[0], lines):
                if args[0].sval in BUILTINS:
                    self.builtin(name, c, k + 1, lines)
                else:
                    self.find("builtin of a name that is not a builtin: %s:%d %s" % (name, line, args[0].sval), lines, line)
        elif s == "command":
            j, lookup = k + 1, False
            while j < len(ws) and ws[j].lit and ws[j].sval.startswith("-") and ws[j].sval != "-":
                o = ws[j].sval
                j += 1
                if o == "--":
                    break
                if not re.match(r'-[pvV]+\Z', o):
                    self.find("command with an option the gate does not know: %s:%d %s" % (name, line, o), lines, line)
                    return
                lookup = lookup or "v" in o or "V" in o
            if lookup or j >= len(ws):
                return
            if ws[j].lit and ws[j].sval in BUILTINS:
                self.builtin(name, c, j, lines)
            else:
                self.external(name, c, j, lines, "")
        elif s == "exec":
            j = k + 1
            while j < len(ws) and ws[j].lit and ws[j].sval.startswith("-"):
                o = ws[j].sval
                if o == "--":
                    j += 1
                    break
                if o == "-a":
                    j += 2
                    continue
                if not re.match(r'-[cl]+\Z', o):
                    self.find("exec with an option the gate does not know: %s:%d %s" % (name, line, o), lines, line)
                    return
                j += 1
            if j < len(ws):
                self.external(name, c, j, lines, "exec")
        elif s == "eval":
            if (name, c.func) not in DYN_OK:
                self.find("eval: %s:%d in %s" % (name, line, c.func or "-"), lines, line)
        elif s == "trap":
            j = k + 1
            if j < len(ws) and ws[j].lit and ws[j].sval in ("-l", "-p", "-P"):
                return
            if j < len(ws) and ws[j].lit and ws[j].sval == "--":
                j += 1
            if j >= len(ws):
                return
            a = ws[j]
            if j + 1 == len(ws) and a.lit and re.match(r'(SIG)?[A-Z0-9+-]+\Z', a.sval):
                return   # trap SIG: the default action
            if a.sval is None:
                self.find("trap action the gate cannot read: %s:%d" % (name, line), lines, line)
                return
            if a.sval in ("", "-"):
                return
            p = Parser(a.sval, name, a.line, (c.func or "-") + "/trap")
            try:
                p.parse_all()
            except ParseError as e:
                self.findings.append("parse error in a trap action (the gate refuses what it cannot read): %s" % e)
            for pl, pf, msg in p.problems:
                self.find("%s: %s:%d in %s" % (msg, name, pl, pf), lines, pl)
            for c2 in p.cmds:
                self.classify(name, c2, lines)
        elif s in ("source", "."):
            if not args:
                return
            base = args[0].tail.rsplit("/", 1)[-1]
            if base not in self.names or not args[0].tail.endswith(base):
                self.find("source of a file the gate does not read: %s:%d %s" % (name, line, args[0].raw[:60]), lines, line)
        elif s == "hash":
            if [w.sval for w in args] != ["-r"]:
                self.find("hash other than hash -r (it changes how a command is found): %s:%d" % (name, line), lines, line)
        elif s in ("mapfile", "readarray"):
            if any(w.sval is None or (w.sval.startswith("-") and "C" in w.sval) for w in args):
                self.find("%s with a callback or an argument the gate cannot read (-C runs a command): %s:%d" % (s, name, line), lines, line)
        elif s == "compgen":
            if any(w.sval is None or (w.sval.startswith("-") and re.search(r'[CFWX]', w.sval)) for w in args):
                self.find("compgen with -C, -F, -W, -X or an argument the gate cannot read (they run code): %s:%d" % (name, line), lines, line)
        elif s in ("set", "shopt"):
            vals = [w.sval for w in args]
            bad = None in vals or any(v in ("xtrace", "verbose", "posix", "extdebug") for v in vals) or any(
                v.startswith("-") and v != "--" and re.search(r'[xv]', v[1:]) for v in vals if s == "set")
            if bad:
                self.find("%s that turns on xtrace, verbose, posix or extdebug, or with an argument the gate cannot read (PS4 and the special builtins of POSIX mode run or find commands the gate does not follow): %s:%d" % (s, name, line), lines, line)
        elif s == "unset":
            # unset NAME removes a function when no variable has that name: a later call would run a program
            opts = [w.sval for w in args if w.lit and w.sval.startswith("-")]
            if any("f" in o for o in opts) or (any(w.sval is None for w in args) and "-v" not in opts):
                self.find("unset -f, or unset of a name the gate cannot read without -v (a later call of the name would run a program): %s:%d" % (name, line), lines, line)
        elif s in ("declare", "typeset", "local"):
            if any(w.lit and w.sval.startswith("-") and "n" in w.sval for w in args):
                self.find("%s -n (a name reference can alias any variable): %s:%d" % (s, name, line), lines, line)

    def names_of(self, name, c, k, lines):
        """the variable names a builtin assigns or evaluates: none may be one of DANGER_NAMES, none may hold a
        command substitution (an array subscript is evaluated), none may be an expansion outside DYN_OK"""
        ws = c.words
        s = ws[k].sval
        line = ws[k].line
        if s == "printf":
            idx = [j + 1 for j in range(k + 1, len(ws) - 1) if ws[j].sval == "-v"]
        elif s in ("[", "test"):
            idx = [j + 1 for j in range(k + 1, len(ws) - 1) if ws[j].sval == "-v"]
        elif s == "getopts":
            idx = [k + 2] if len(ws) > k + 2 else []
        elif s == "let":
            idx = list(range(k + 1, len(ws)))
        else:
            idx = []
            j = k + 1
            while j < len(ws):
                w = ws[j]
                if s == "local" and w.lit and w.sval == "-":
                    j += 1   # local -: the shell options are restored when the function returns
                    continue
                if w.lit and w.sval.startswith("-") and w.sval != "-":
                    if s == "read" and re.match(r'-[^-]*[adinNptu]\Z', w.sval) and not w.sval.endswith("a"):
                        j += 2
                        continue
                    if s in ("mapfile", "readarray") and re.match(r'-[^-]*[dnOsuc]\Z', w.sval):
                        j += 2
                        continue
                    j += 1
                    continue
                idx.append(j)
                j += 1
        arith_val = s in ("declare", "typeset", "local") and any(
            x.lit and x.sval.startswith("-") and re.search(r'[iaA]', x.sval) for x in ws[k + 1:])
        for j in idx:
            if j >= len(ws):
                continue
            w = ws[j]
            text = w.sval if w.sval is not None else w.raw
            if s == "let":
                # the whole word is arithmetic text: an array subscript in it is expanded and evaluated
                if SUBST_RE.search(text):
                    self.find("let with a command substitution in its text: %s:%d" % (name, w.line), lines, w.line)
                m = re.match(r'\s*([A-Za-z_][A-Za-z0-9_]*)\s*(\[[^\]]*\])?\s*[-+*/%&|^<>]*=', text)
                if m and is_danger(m.group(1)):
                    self.find("assignment to %s (it changes how a command is found or run): %s:%d" % (m.group(1), name, w.line), lines, w.line)
                continue
            m = re.match(r'([A-Za-z_][A-Za-z0-9_]*)(\[[^\]]*\])?(\+?=|\Z)', text)
            if not m:
                if s not in ("[", "test", "export", "unset") and (name, c.func) not in DYN_OK:
                    self.find("%s assigns a name the gate cannot read: %s:%d %s" % (s, name, w.line, w.raw[:40]), lines, w.line)
                continue
            if m.group(2) and SUBST_RE.search(m.group(2)):
                self.find("%s with a command substitution in a name (an array subscript is evaluated): %s:%d" % (s, name, w.line), lines, w.line)
            if arith_val and m.group(3) and SUBST_RE.search(text[m.end():]):
                self.find("%s of an integer or array value holding a command substitution (it is evaluated): %s:%d" % (s, name, w.line), lines, w.line)
            if is_danger(m.group(1)) and s != "unset":
                self.find("assignment to %s (it changes how a command is found or run): %s:%d" % (m.group(1), name, w.line), lines, w.line)

    def external(self, name, c, k, lines, via):
        """c.words[k] is run as a program, reached through via (rc_net, nt, net, exec or "")"""
        if k >= len(c.words):
            return
        w = c.words[k]
        if not w.lit:
            if w.dyn and via in self.trusted and c.func in self.trusted and w.raw == '"$@"':
                return   # a trusted wrapper runs its own arguments
            if w.dyn and via == "exec" and (name, c.func) in DYN_OK:
                return
            if via == "exec" and w.raw in BASH_WORDS:
                return self.site(name, c, w, "bash", via, lines, c.words[k + 1:])
        if not self.plain(name, c, w, lines):
            return
        self.site(name, c, w, w.sval, via, lines, c.words[k + 1:])

    def site(self, name, c, w, prog, via, lines, args):
        line = w.line
        norm = self.norm(lines, line)
        cls = None
        if prog in NETCMDS:
            if via in self.trusted:
                self.n_net += 1
                cls = "network-through-" + via
            else:
                self.find("network command outside rc_net: %s:%d %s (via %s)" % (name, line, prog, via or "-"), lines, line)
        elif prog in EXECWRAP:
            if any(name == x and via == v and t in norm for x, v, t in ALLOW_EXEC):
                cls = "interpreter-allow-listed"
            else:
                self.find("interpreter or exec wrapper not on the allow-list: %s:%d %s (via %s)" % (name, line, prog, via or "-"), lines, line)
        elif prog in LOCAL_SIMPLE:
            cls = "local"
        elif prog in LOCAL_PROG:
            why = self.prog_check(prog, args)
            if why:
                if prog == "awk":
                    self.find("awk program that can run a command: %s:%d (%s)" % (name, line, why), lines, line)
                else:
                    self.find("%s that can run a command: %s:%d (%s)" % (prog, name, line, why), lines, line)
            else:
                cls = "local-checked-" + prog
        else:
            self.find("unclassified command (default deny): %s:%d %s" % (name, line, prog), lines, line)
        self.sites.append((name, line, prog, via, cls or "FINDING", norm))

    def prog_check(self, prog, args):
        if prog == "awk":
            j = 0
            while j < len(args):
                s = args[j].sval
                if s is None:
                    break
                if s == "--":
                    j += 1
                    break
                if s in ("-F", "-v"):
                    j += 2
                    continue
                if s[:2] in ("-F", "-v") and len(s) > 2:
                    j += 1
                    continue
                if s.startswith("-") and s != "-":
                    return "the option %s (-f, -e, -E, -i, -l and the long options read or load program text)" % s
                break
            if j >= len(args):
                return None
            if args[j].sval is None:
                return "a program the gate cannot read"
            return awk_runs(args[j].sval)
        if prog == "sed":
            scripts, j, files = [], 0, False
            while j < len(args):
                s = args[j].sval
                if s is None or files or not s.startswith("-") or s == "-":
                    if not scripts:
                        if s is None:
                            return "a script the gate cannot read"
                        scripts.append(s)
                    j += 1
                    continue
                if s == "--":
                    files = True
                elif re.match(r'-[nErsuz]*e\Z', s) or s == "--expression":
                    if j + 1 >= len(args) or args[j + 1].sval is None:
                        return "a script the gate cannot read"
                    scripts.append(args[j + 1].sval)
                    j += 1
                elif s.startswith("--expression="):
                    scripts.append(s.split("=", 1)[1])
                elif not (re.match(r'-[nErsuz]+\Z', s) or s in ("--quiet", "--silent", "--regexp-extended", "--posix",
                                                                    "--sandbox", "--null-data", "--separate", "--unbuffered")):
                    return "the option %s (-f reads a script, -i and the others are not on the list)" % s
                j += 1
            for sc in scripts:
                why = sed_runs(sc)
                if why:
                    return why
            return None
        if prog == "sort":
            files = False
            for w in args:
                s = w.sval
                if files:
                    continue
                if s is None:
                    return "an argument the gate cannot read before -- (a --compress-program option could be there)"
                if s == "--":
                    files = True
                elif s.startswith("--"):
                    return "the long option %s (--compress-program and its prefixes run a program)" % s
            return None
        if prog == "sqlite3":
            safe = False
            for w in args:
                s = w.sval
                if s is None:
                    continue
                o = s.lstrip("-") if s.startswith("-") else ""
                if o == "safe":
                    safe = True
                elif o in ("cmd", "init", "nonce", "unsafe-testing"):
                    return "the option %s" % s
            if not safe:
                return "no -safe (the dot-commands .system, .shell and the |command forms of .output, .once, .import and .read run programs)"
            return None
        return None


def gate_sites(scripts):
    """(script, line, command, key, line text, via) of every program a script runs, from the parser"""
    g = Gate(scripts).run()
    out = []
    for name, line, prog, via, _cls, norm in g.sites:
        out.append((name, line, prog, hashlib.sha256(norm.encode()).hexdigest()[:8], norm, via))
    return out


def netgate(scripts, show_sites=False):
    g = Gate(scripts).run()
    if show_sites:
        for name, line, prog, via, cls, norm in sorted(g.sites):
            print("SITE\t%s\t%d\t%s\t%s\t%s" % (name, line, prog, via or "-", cls))
    for f in g.findings:
        print("FINDING " + f)
    print("NETGATE invocations=%d network_through_rc_net=%d findings=%d" % (len(g.sites), g.n_net, len(g.findings)))
    if g.findings:
        return 1
    if not g.sites:
        print("BLIND: no invocation found")
        return 2
    return 0


def main():
    a = sys.argv[1:]
    if a[:1] == ["list"]:
        for s in a[1:]:
            for name, i, c, k, norm in invocations(s):
                print("%s\t%d\t%s\t%s\t%s" % (name, i, c, k, norm[:120]))
        for s in a[1:]:
            for name, i, k, norm in secret_lines(s):
                print("%s\t%d\t-\t%s\t%s" % (name, i, k, norm[:120]))
        return 0
    if a[:1] == ["lint"] and len(a) > 2:
        return lint(a[1], a[2:])
    if a[:2] == ["netgate", "--sites"] and len(a) > 2:
        return netgate(a[2:], show_sites=True)
    if a[:1] == ["netgate"] and len(a) > 1:
        return netgate(a[1:])
    if a[:1] == ["commands"] and len(a) == 2:
        rows, _ = read_table(a[1])
        print("\n".join(sorted({r["command"] for r in rows if r["command"] != "-"})))
        return 0
    sys.stderr.write(__doc__ or "")
    return 2


if __name__ == "__main__":
    sys.exit(main())
