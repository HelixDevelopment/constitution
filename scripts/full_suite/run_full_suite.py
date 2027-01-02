#!/usr/bin/env python3
"""scripts/full_suite/run_full_suite.py -- engine of the section 11.4.40 full-suite runner.

Invoked through scripts/run_full_suite.sh (python3 -I -B). Full contract: the header of that
wrapper and docs/guides/full_suite_runner_guide.md. This one file holds:

* the SHELL MODEL (lexer, parser, abstract interpreter) that decides, from the executable code of a
  run_all / driver script, which test files it invokes (manifest membership is proved by structure,
  never by a name in a comment, an echo string or a here-document);
* the CENSUS (every test-like file, with a control-needle self-check), the MANIFEST checks, the
  PLAN, unit EXECUTION (clean env, own session, capped streamed log, token reaping), the summary
  VERDICT PARSER, the hash-chained results.jsonl and the RESULT labels.

Shell model notes:
Used by run_full_suite.py to decide manifest membership BY STRUCTURE (N3 of review round 2): a test
counts as a member of an entry only when the entry's executable code invokes it. A name that appears
only in a comment, an echo / printf string or a here-document body is not an invocation.

The model lexes and parses a bash subset (words with quoting, $VAR / ${VAR...} / $(...) / `...` /
<(...), arrays NAME=(...) / NAME+=(...), redirections, here-documents, ; & && || | ( ) { },
if / elif / else / fi, for / in / do / done, while / until, case / esac, function definitions) and
then INTERPRETS it abstractly with the given positional arguments:

* variables hold candidate values; an assignment under an unknown condition adds a candidate;
* `[ ... ]` / `test` with = == != -eq -ne -n -z on known values decide && || if; else unknown;
* for loops iterate literal words, globs (expanded against the files on disk under the root) and
  "${ARR[@]}"; case arms match with fnmatch when the subject is known (continue / break honoured);
* $(cd X && pwd), $(dirname X), $(basename X [suffix]) are evaluated; other substitutions run
  (their invocations count) but give an unknown value;
* a command whose word (after nice / ionice / timeout / env / exec / command / time / setsid / !
  and NAME=value prefixes, and after a call through a shell function that runs "$@") is bash / sh /
  python3 / python (or a variable whose candidates are such words) invokes its first non-option
  operand; a command word that is itself a file under the root is a direct invocation; `.` / source
  records the sourced file and interprets it (so functions it defines are known).

Every invocation is recorded as `definite` (on a path whose conditions are all known true) or
`conditional`. Anything the lexer / parser cannot handle (unterminated quote, parenthesis or
here-document, an unexpected keyword) raises ShParseError: the caller fails closed.
Honest limits: dynamic names built in ways not listed above (eval, indirect expansion, names read
from files) give unknown paths and are not counted as invocations; loops run their body once per
known item, a while / until body once as conditional.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE",
    "GIT_REPLACE_REF_BASE",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_QUARANTINE_PATH",
    "GIT_INTERNAL_SUPER_PREFIX",
]:
    _ge_os.environ.pop(_ge_v, None)
import fnmatch
import glob
import os
import re


class ShParseError(Exception):
    pass


def _split_assign(segs):
    """(name, append, value segments) when the word is NAME=... / NAME+=... by its unquoted literal
    prefix; else None."""
    buf = ""
    for i, sg in enumerate(segs):
        if sg[0] != "lit" or sg[2]:
            return None
        j = sg[1].find("=")
        if j < 0:
            buf += sg[1]
            if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*\+?$", buf):
                return None
            continue
        head = buf + sg[1][:j]
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)(\+?)$", head)
        if not m:
            return None
        rest = ([("lit", sg[1][j + 1 :], False)] if sg[1][j + 1 :] else []) + list(
            segs[i + 1 :]
        )
        return m.group(1), bool(m.group(2)), (rest or [("lit", "", False)])
    return None


class _Stop(Exception):
    def __init__(self, kind, definite):
        Exception.__init__(self, kind)
        self.kind = kind  # exit | return | continue | break
        self.definite = definite


NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)(\+?)=")
KEYWORDS = {
    "if",
    "then",
    "elif",
    "else",
    "fi",
    "for",
    "in",
    "do",
    "done",
    "while",
    "until",
    "case",
    "esac",
    "function",
    "{",
    "}",
    "!",
}
OPS2 = {"&&", "||", ";;", ";&", "|&"}
SH_INTERP = {
    "bash",
    "sh",
    "dash",
    "/bin/bash",
    "/usr/bin/bash",
    "/bin/sh",
    "/usr/bin/sh",
    "/bin/dash",
}
PY_INTERP = {"python3", "python", "/usr/bin/python3", "/usr/bin/python"}
ENV_KNOWN = {
    "HOME",
    "TMPDIR",
    "PATH",
    "PWD",
    "OLDPWD",
    "USER",
    "LOGNAME",
    "LANG",
    "LC_ALL",
    "LC_CTYPE",
    "TERM",
    "TZ",
    "XDG_CONFIG_HOME",
    "XDG_CACHE_HOME",
    "XDG_DATA_HOME",
    "XDG_STATE_HOME",
    "FULL_SUITE_UNIT_TOKEN",
    "RANDOM",
    "SECONDS",
    "BASHPID",
    "PPID",
    "UID",
    "EUID",
    "HOSTNAME",
    "IFS",
    "OPTARG",
    "OPTIND",
    "GOCACHE",
    "GOMODCACHE",
    "GOFLAGS",
    "GOPROXY",
    "GOTOOLCHAIN",
    "GOTELEMETRY",
    "REPLY",
}
MAXV = 64


# ----------------------------------------------------------------------------- lexer
def _match_close(s, i, opener, closer):
    """s[i] is just after `opener`; return the index of the matching closer (quote / escape / comment aware)."""
    depth, n = 1, len(s)
    while i < n:
        c = s[i]
        if c == "\\":
            i += 2
            continue
        if c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                raise ShParseError("unterminated single quote")
            i = j + 1
            continue
        if c == '"':
            i = _skip_dq(s, i + 1)
            continue
        if c == "`":
            j = s.find("`", i + 1)
            if j < 0:
                raise ShParseError("unterminated backtick")
            i = j + 1
            continue
        if c == "#" and (i == 0 or s[i - 1] in " \t\n;&|("):
            j = s.find("\n", i)
            i = n if j < 0 else j
            continue
        if c == "$" and i + 1 < n and s[i + 1] in "({":
            i = _match_close(s, i + 2, s[i + 1], ")" if s[i + 1] == "(" else "}") + 1
            continue
        if c == opener and opener != closer:
            depth += 1
        elif c == closer:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ShParseError(f"unterminated {opener}")


def _skip_dq(s, i):
    n = len(s)
    while i < n:
        c = s[i]
        if c == "\\":
            i += 2
        elif c == '"':
            return i + 1
        elif c == "$" and i + 1 < n and s[i + 1] in "({":
            i = _match_close(s, i + 2, s[i + 1], ")" if s[i + 1] == "(" else "}") + 1
        elif c == "`":
            j = s.find("`", i + 1)
            if j < 0:
                raise ShParseError("unterminated backtick")
            i = j + 1
        else:
            i += 1
    raise ShParseError("unterminated double quote")


def _expansion(s, i, quoted):
    """s[i] == '$'; return (segment, next index)."""
    n = len(s)
    if i + 1 >= n:
        return ("lit", "$", quoted), i + 1
    c = s[i + 1]
    if s.startswith("$((", i):
        j = _match_close(s, i + 2, "(", ")")
        return ("lit", "0", True), j + 1
    if c == "(":
        j = _match_close(s, i + 2, "(", ")")
        return ("cmd", s[i + 2 : j], quoted), j + 1
    if c == "{":
        j = _match_close(s, i + 2, "{", "}")
        return ("param", s[i + 2 : j], quoted), j + 1
    m = re.match(r"[A-Za-z_][A-Za-z0-9_]*|[0-9@*#?$!-]", s[i + 1 :])
    if m:
        return ("param", m.group(0), quoted), i + 1 + len(m.group(0))
    return ("lit", "$", quoted), i + 1


def lex(s):
    """Return tokens: ("W", segs) | ("OP", op) | ("ARR", name, append, [segs...]) | ("PROC", text)."""
    toks = []
    # `cur` is the segment list of the word being built: None between words. Declared here rather
    # than in the tuple unpack below so its type is stated once, not inferred from `None` alone.
    cur: list[tuple] | None = None
    i, n = 0, len(s)
    heredocs = []
    skipnext = [False]

    def flush():
        nonlocal cur
        if cur is not None:
            if skipnext[0]:
                skipnext[0] = False
            else:
                toks.append(("W", cur))
            cur = None

    def add(seg):
        nonlocal cur
        if cur is None:
            cur = []
        cur.append(seg)

    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            if s[i + 1] == "\n":
                i += 2
                continue
            add(("lit", s[i + 1], True))
            i += 2
            continue
        if c in " \t\r":
            flush()
            i += 1
            continue
        if c == "\n":
            flush()
            toks.append(("OP", "\n"))
            i += 1
            for delim, strip in heredocs:
                while True:
                    if i >= n:
                        raise ShParseError(
                            f"unterminated here-document (delimiter {delim!r})"
                        )
                    j = s.find("\n", i)
                    line = s[i:] if j < 0 else s[i:j]
                    i = n if j < 0 else j + 1
                    if (line.lstrip("\t") if strip else line) == delim:
                        break
            heredocs = []
            continue
        if c == "#" and cur is None:
            j = s.find("\n", i)
            i = n if j < 0 else j
            continue
        if (
            c == "("
            and cur is not None
            and all(sg[0] == "lit" and not sg[2] for sg in cur)
        ):
            wtxt = "".join(sg[1] for sg in cur)
            m = ASSIGN.match(wtxt)
            if m and wtxt == m.group(0):
                j = _match_close(s, i + 1, "(", ")")
                elems = [t[1] for t in lex(s[i + 1 : j]) if t[0] == "W"]
                cur = None
                toks.append(("ARR", m.group(1), m.group(2) == "+", elems))
                i = j + 1
                continue
        if c in ";&|()":
            if c == "&" and s.startswith("&>", i):
                flush()
                i += 2 if not s.startswith("&>>", i) else 3
                skipnext[0] = True
                continue
            flush()
            two = s[i : i + 2]
            if two in OPS2:
                toks.append(("OP", two))
                i += 2
            else:
                toks.append(("OP", c))
                i += 1
            continue
        if c in "<>":
            if cur is not None and all(
                sg[0] == "lit" and not sg[2] and sg[1].isdigit() for sg in cur
            ):
                cur = None
            flush()
            if s.startswith("<(", i) or s.startswith(">(", i):
                j = _match_close(s, i + 2, "(", ")")
                toks.append(("PROC", s[i + 2 : j]))
                skipnext[0] = (
                    False  # the process substitution is the target of `< <(...)`
                )
                i = j + 1
                continue
            if s.startswith("<<<", i):
                i += 3
                skipnext[0] = True
                continue
            if s.startswith("<<", i):
                strip = s.startswith("<<-", i)
                i += 3 if strip else 2
                while i < n and s[i] in " \t":
                    i += 1
                m = re.match(r"""(['"]?)([A-Za-z0-9_.\-]+)\1""", s[i:])
                if not m:
                    raise ShParseError("unparseable here-document delimiter")
                heredocs.append((m.group(2), strip))
                i += len(m.group(0))
                continue
            j = i
            while j < n and s[j] in "<>":
                j += 1
            if j < n and s[j] == "&":
                j += 1
                while j < n and (s[j].isdigit() or s[j] == "-"):
                    j += 1
                i = j
                continue
            i = j
            skipnext[0] = True
            continue
        if c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                raise ShParseError("unterminated single quote")
            add(("lit", s[i + 1 : j], True))
            i = j + 1
            continue
        if c == '"':
            j = _skip_dq(s, i + 1)
            inner, k = s[i + 1 : j - 1], 0
            if inner == "":
                add(("lit", "", True))
            buf = ""
            while k < len(inner):
                d = inner[k]
                if d == "\\" and k + 1 < len(inner) and inner[k + 1] in '$`"\\\n':
                    buf += inner[k + 1]
                    k += 2
                elif d == "$":
                    if buf:
                        add(("lit", buf, True))
                        buf = ""
                    seg, k = _expansion(inner, k, True)
                    add(seg)
                elif d == "`":
                    e = inner.find("`", k + 1)
                    if buf:
                        add(("lit", buf, True))
                        buf = ""
                    add(("cmd", inner[k + 1 : e], True))
                    k = e + 1
                else:
                    buf += d
                    k += 1
            if buf:
                add(("lit", buf, True))
            i = j
            continue
        if c == "$":
            seg, i = _expansion(s, i, False)
            add(seg)
            continue
        if c == "`":
            j = s.find("`", i + 1)
            if j < 0:
                raise ShParseError("unterminated backtick")
            add(("cmd", s[i + 1 : j], False))
            i = j + 1
            continue
        add(("lit", c, False))
        i += 1
    flush()
    if heredocs:
        raise ShParseError(f"unterminated here-document (delimiter {heredocs[0][0]!r})")
    return toks


def lit_text(segs):
    """The word's text if it is purely literal, else None."""
    if all(sg[0] == "lit" for sg in segs):
        return "".join(sg[1] for sg in segs)
    return None


# ----------------------------------------------------------------------------- parser
class _Bg(list):
    """An and-or list run with a trailing `&` (its exit status reaches nobody)."""

    bg = True


def _reads_status(item):
    """Does this and-or list read the previous command's status ($?, PIPESTATUS, or a bare exit/return)?"""
    r = repr(item)
    if "('param', '?'" in r or "$?" in r or "PIPESTATUS" in r:
        return True
    first = item[0][1][2][0] if item and item[0][1][2] else None
    if first and first[0] == "simple" and len(first[1]) == 1:
        return lit_text(first[1][0]) in ("exit", "return")
    return False


ABSORB = ("true", ":", "echo", "printf")


def _flat_text(node, acc=None):
    """Text of a parsed node: literal characters, ${name} for parameters, a space between words."""
    if acc is None:
        acc = []
    if (
        isinstance(node, tuple)
        and node
        and node[0] == "lit"
        and len(node) == 3
        and isinstance(node[1], str)
    ):
        acc.append(node[1])
    elif isinstance(node, tuple) and node and node[0] == "param" and len(node) == 3:
        acc.append(f"${{{node[1]}}}")
    elif isinstance(node, (list, tuple)):
        for x in node:
            _flat_text(x, acc)
        acc.append(" ")
    return "".join(acc) if acc is not None and node is not None else ""


def _first_words(item):
    """Literal text of the first command's words of an and-or list ([] when it is not a simple command)."""
    try:
        cmd = item[0][1][2][0]
    except (IndexError, TypeError):
        return None
    if cmd[0] != "simple":
        return None
    return [lit_text(w) if all(sg[0] == "lit" for sg in w) else None for w in cmd[1]]


def _print_only(item):
    """Every command of this and-or list is true / : / echo / printf (its outcome reaches nothing)."""
    for _conn, pipe in item:
        for cmd in pipe[2]:
            if cmd[0] != "simple" or not cmd[1] or lit_text(cmd[1][0]) not in ABSORB:
                return False
    return True


def _assigned_names(item):
    """Names assigned by an and-or list made of ONE assignment-only simple command, else None."""
    if len(item) != 1 or len(item[0][1][2]) != 1:
        return None
    cmd = item[0][1][2][0]
    if cmd[0] != "simple" or not cmd[1]:
        return None
    names = []
    for w in cmd[1]:
        pre = ""
        for sg in w:
            if sg[0] != "lit":
                break
            pre += sg[1]
        mm = ASSIGN.match(pre)
        if not mm:
            return None
        names.append(mm.group(1))
    return names


def _status_decides(items, j):
    """F3 (review r4): the status that items[j] reads ($?, PIPESTATUS) reaches a decision. A read that is
    only printed (echo / printf / : / true), or stored into variables that no later command of the same
    list uses outside echo / printf, reaches nothing."""
    item = items[j]
    if len(item) > 1:
        return True  # `[ $? -eq 0 ] || exit 1`: the list reacts
    if _print_only(item):
        return False
    names = _assigned_names(item)
    if names is None:
        return True
    for later in items[j + 1 :]:
        if _print_only(later):
            continue
        txt = _flat_text(later)
        for n in names:
            if re.search(rf"\$\{{{re.escape(n)}(?![A-Za-z0-9_])", txt) or re.search(
                rf"(?<![A-Za-z0-9_${{]){re.escape(n)}(?![A-Za-z0-9_])", txt
            ):
                return True
    return False


def _trivial(lst):
    """A list whose every command is true / : / echo / printf (an if branch that decides nothing)."""
    return lst is None or all(_print_only(item) for item in lst)


def _absorbing(pipe):
    """`x || <pipe>` throws x's status away when <pipe> is one of true / : / echo / printf."""
    cmds = pipe[2]
    if len(cmds) != 1 or cmds[0][0] != "simple" or not cmds[0][1] or pipe[1]:
        return False
    return lit_text(cmds[0][1][0]) in ABSORB


class P:
    def __init__(self, toks):
        self.t, self.i = toks, 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def word_is(self, tok, *vals):
        return (
            tok is not None
            and tok[0] == "W"
            and lit_text(tok[1]) in vals
            and all(sg[0] == "lit" and not sg[2] for sg in tok[1])
        )

    def skip_nl(self):
        while (
            self.peek() is not None
            and self.peek()[0] == "OP"
            and self.peek()[1] in ("\n", ";")
        ):
            self.i += 1

    def expect_word(self, *vals):
        self.skip_nl()
        tok = self.peek()
        if not self.word_is(tok, *vals):
            raise ShParseError("expected {}, got {!r}".format("/".join(vals), tok))
        self.i += 1

    def parse_list(self, stops):
        items = []
        while True:
            self.skip_nl()
            tok = self.peek()
            if tok is None:
                if stops:
                    raise ShParseError(
                        "unexpected end of script (wanted {})".format(
                            "/".join(sorted(stops))
                        )
                    )
                return items
            if tok[0] == "W" and self.word_is(tok, *stops):
                return items
            if tok[0] == "OP" and tok[1] in stops:
                return items
            if tok[0] == "OP" and tok[1] in (")", ";;", ";&") and tok[1] not in stops:
                raise ShParseError(f"unexpected {tok[1]!r}")
            items.append(self.parse_andor(stops))
            tok = self.peek()
            if tok is not None and tok[0] == "OP" and tok[1] in (";", "\n", "&"):
                if tok[1] == "&":
                    items[-1] = _Bg(items[-1])
                self.i += 1

    def parse_andor(self, stops):
        parts = [(None, self.parse_pipeline(stops))]
        while True:
            tok = self.peek()
            if tok is not None and tok[0] == "OP" and tok[1] in ("&&", "||"):
                self.i += 1
                while self.peek() is not None and self.peek() == ("OP", "\n"):
                    self.i += 1
                parts.append((tok[1], self.parse_pipeline(stops)))
            else:
                return parts

    def parse_pipeline(self, stops):
        neg = False
        if self.word_is(self.peek(), "!"):
            self.i += 1
            neg = True
        cmds = [self.parse_command(stops)]
        while (
            self.peek() is not None
            and self.peek()[0] == "OP"
            and self.peek()[1] in ("|", "|&")
        ):
            self.i += 1
            while self.peek() == ("OP", "\n"):
                self.i += 1
            cmds.append(self.parse_command(stops))
        return ("pipe", neg, cmds)

    def trailing(self):
        """redirection-only tail and PROC tokens after a compound command (procsubs run)."""
        procs = []
        while self.peek() is not None and self.peek()[0] == "PROC":
            procs.append(self.peek()[1])
            self.i += 1
        return procs

    def parse_command(self, stops):
        tok = self.peek()
        if tok is None:
            raise ShParseError("missing command")
        if tok[0] == "OP" and tok[1] == "(":
            self.i += 1
            body = self.parse_list({")"})
            self.i += 1
            return ("sub", body, self.trailing())
        if self.word_is(tok, "{"):
            self.i += 1
            body = self.parse_list({"}"})
            self.i += 1
            return ("group", body, self.trailing())
        if self.word_is(tok, "if"):
            self.i += 1
            clauses, other = [], None
            cond = self.parse_list({"then"})
            self.expect_word("then")
            body = self.parse_list({"elif", "else", "fi"})
            clauses.append((cond, body))
            while True:
                t = self.peek()
                if self.word_is(t, "elif"):
                    self.i += 1
                    c = self.parse_list({"then"})
                    self.expect_word("then")
                    clauses.append((c, self.parse_list({"elif", "else", "fi"})))
                elif self.word_is(t, "else"):
                    self.i += 1
                    other = self.parse_list({"fi"})
                else:
                    break
            self.expect_word("fi")
            return ("if", clauses, other, self.trailing())
        if self.word_is(tok, "for"):
            self.i += 1
            if self.peek() == ("OP", "("):
                depth = 0
                while True:
                    t = self.peek()
                    if t is None:
                        raise ShParseError("unterminated arithmetic for")
                    self.i += 1
                    if t == ("OP", "("):
                        depth += 1
                    elif t == ("OP", ")"):
                        depth -= 1
                        if depth == 0:
                            break
                self.expect_word("do")
                body = self.parse_list({"done"})
                self.i += 1
                return ("afor", body, self.trailing())
            v = self.peek()
            if v is None or v[0] != "W" or not NAME.match(lit_text(v[1]) or ""):
                raise ShParseError("bad for variable")
            var = lit_text(v[1])
            self.i += 1
            items = None
            while self.peek() == ("OP", "\n"):
                self.i += 1
            if self.word_is(self.peek(), "in"):
                self.i += 1
                items = []
                while (
                    self.peek() is not None
                    and self.peek()[0] == "W"
                    and not self.word_is(self.peek(), "do")
                ):
                    items.append(self.peek()[1])
                    self.i += 1
            self.expect_word("do")
            body = self.parse_list({"done"})
            self.i += 1
            return ("for", var, items, body, self.trailing())
        if self.word_is(tok, "while", "until"):
            self.i += 1
            cond = self.parse_list({"do"})
            self.expect_word("do")
            body = self.parse_list({"done"})
            self.i += 1
            return ("while", cond, body, self.trailing())
        if self.word_is(tok, "case"):
            self.i += 1
            subj = self.peek()
            if subj is None or subj[0] != "W":
                raise ShParseError("bad case subject")
            self.i += 1
            self.expect_word("in")
            arms = []
            while True:
                self.skip_nl()
                t = self.peek()
                if self.word_is(t, "esac"):
                    self.i += 1
                    break
                if t is not None and t[0] == "OP" and t[1] == "(":
                    self.i += 1
                pats = []
                while True:
                    t = self.peek()
                    if t is None or t[0] != "W":
                        raise ShParseError("bad case pattern")
                    pats.append(t[1])
                    self.i += 1
                    t = self.peek()
                    if t == ("OP", "|"):
                        self.i += 1
                        continue
                    if t == ("OP", ")"):
                        self.i += 1
                        break
                    raise ShParseError("bad case arm")
                body = self.parse_list({";;", ";&", "esac"})
                if (
                    self.peek() is not None
                    and self.peek()[0] == "OP"
                    and self.peek()[1] in (";;", ";&")
                ):
                    self.i += 1
                arms.append((pats, body))
            return ("case", subj[1], arms, self.trailing())
        if self.word_is(tok, "function"):
            self.i += 1
            nm = (
                lit_text(self.peek()[1])
                if self.peek() and self.peek()[0] == "W"
                else None
            )
            if not nm:
                raise ShParseError("bad function name")
            self.i += 1
            if self.peek() == ("OP", "("):
                self.i += 2
            while self.peek() == ("OP", "\n"):
                self.i += 1
            return ("func", nm, self.parse_command(stops))
        if (
            tok[0] == "W"
            and self.i + 2 < len(self.t)
            and self.t[self.i + 1] == ("OP", "(")
            and self.t[self.i + 2] == ("OP", ")")
            and NAME.match(lit_text(tok[1]) or ".")
        ):
            self.i += 3
            while self.peek() == ("OP", "\n"):
                self.i += 1
            return ("func", lit_text(tok[1]), self.parse_command(stops))
        words, arrs, procs = [], [], []
        while True:
            t = self.peek()
            if t is None or t[0] == "OP":
                break
            if t[0] == "W" and not words and self.word_is(t, *stops):
                break
            if t[0] == "W":
                words.append(t[1])
            elif t[0] == "ARR":
                arrs.append(t[1:])
            elif t[0] == "PROC":
                procs.append(t[1])
            self.i += 1
        if not words and not arrs and not procs:
            raise ShParseError(f"empty command near {self.peek()!r}")
        return ("simple", words, arrs, procs)


def parse(text):
    return P(lex(text)).parse_list(set())


# ----------------------------------------------------------------------------- interpreter
class Model:
    """Abstract interpretation of a parsed script. invoked / sourced: rel -> 'definite' | 'conditional'."""

    def __init__(self, root, rel, args):
        self.root = os.path.realpath(root)
        self.script = os.path.join(self.root, rel)
        self.cwd = self.root
        self.vars = {}  # name -> list of candidate strings (None in the list = unknown)
        self.arrays = {}  # name -> list of (value or None, definite)
        self.funcs = {}
        self.pos = [self.script] + list(args)
        self.invoked = {}
        self.sourced = {}
        self.unknown = 0
        self.depth = 0
        self.cur_def = True
        self.steps = 0
        # P5 (status consumption): consumed = the current command's exit status reaches a decision
        # (the script's exit status, an if/while condition, a && / || that reacts, $? / PIPESTATUS
        # read next, set -e). discarded = invoked paths whose status was thrown away at least once.
        self.consumed = True
        self.errexit = False
        self.pipefail = False
        self.in_assign = False
        self.discarded = set()

    def tick(self):
        self.steps += 1
        if self.steps > 200000:
            raise ShParseError("model step budget exceeded (runaway loop)")

    # -- values
    def lookup(self, name):
        if name in self.vars:
            return self.vars[name]
        if name == "PWD":
            return [self.cwd]
        if name in ENV_KNOWN:
            return [None]
        return [""]

    def setvar(self, name, vals, definite):
        vals = list(vals)[:MAXV]
        if definite or name not in self.vars:
            self.vars[name] = vals
        else:
            merged = list(self.vars[name])
            for v in vals:
                if v not in merged:
                    merged.append(v)
            self.vars[name] = merged[:MAXV]

    def param(self, expr):
        """Candidates (list) for a ${...} / $x expression; None inside the list = unknown."""
        if expr == "0" or expr in ("BASH_SOURCE", "BASH_SOURCE[0]"):
            return [self.script]
        if re.match(r"^[1-9]$", expr):
            k = int(expr)
            return [self.pos[k]] if k < len(self.pos) else [""]
        if expr in ("@", "*"):
            return [" ".join(x for x in self.pos[1:] if x is not None)]
        if expr in ("#",):
            return [str(len(self.pos) - 1)]
        if expr in ("?", "$", "!", "-"):
            return [None]
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*|[1-9])(:?[-=+?])(.*)$", expr, re.DOTALL)
        if m:
            nm, op, rest = m.groups()
            base = self.param(nm)
            isset = (
                nm in self.vars
                or nm in self.arrays
                or nm in ENV_KNOWN
                or (nm.isdigit() and int(nm) < len(self.pos))
            )
            if op in (":-", "-", ":=", "="):
                res = []
                for b in base:
                    if b is None:
                        res.append(None)
                    elif (b == "" and op.startswith(":")) or not isset:
                        res.extend(self.eval_text(rest))
                    else:
                        res.append(b)
                if op in (":=", "=") and NAME.match(nm):
                    self.setvar(nm, res, True)
                return res[:MAXV]
            if op in (":+", "+"):
                res = []
                for b in base:
                    if b is None:
                        res.append(None)
                    elif (b == "" and op.startswith(":")) or not isset:
                        res.append("")
                    else:
                        res.extend(self.eval_text(rest))
                return res[:MAXV]
            return base
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\[([@*])\]$", expr)
        if m:
            return [
                " ".join(
                    v for v, _d in self.arrays.get(m.group(1), []) if v is not None
                )
            ]
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\[(\d+)\]$", expr)
        if m:
            el = self.arrays.get(m.group(1), [])
            k = int(m.group(2))
            return [el[k][0]] if k < len(el) else [""]
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)([%#]{1,2})(.*)$", expr, re.DOTALL)
        if m:
            nm, op, pat = m.groups()
            res = []
            for b in self.param(nm):
                pv = self.eval_text(pat)
                if b is None or len(pv) != 1 or pv[0] is None:
                    res.append(None)
                    continue
                res.append(_strip(b, op, pv[0]))
            return res
        if NAME.match(expr):
            if expr in self.arrays and expr not in self.vars:
                el = self.arrays[expr]
                return [el[0][0]] if el else [""]
            return self.lookup(expr)
        return [None]

    def eval_text(self, text):
        toks = [t for t in lex(text) if t[0] == "W"]
        if not toks:
            return [""]
        return self.eval_word(toks[0][1], glob_ok=False)

    def cmdsub(self, text):
        """Run a $(...) / <(...) body in a subshell model (its invocations count); return its value
        when it is pwd / cd X && pwd / dirname / basename, else unknown."""
        try:
            ast = parse(text)
        except ShParseError:
            self.unknown += 1
            return [None]
        saved = (
            dict(self.vars),
            {k: list(v) for k, v in self.arrays.items()},
            self.cwd,
            self.errexit,
            self.pipefail,
        )
        try:
            self._cons(
                self.consumed if self.in_assign else False,
                self.run_list,
                ast,
                self.cur_def,
            )
        except _Stop:
            pass
        finally:
            self.vars, self.arrays, self.cwd, self.errexit, self.pipefail = saved
        flat = []
        for item in ast:
            for _conn, pipe in item:
                if len(pipe[2]) == 1 and pipe[2][0][0] == "simple" and not pipe[1]:
                    flat.append(pipe[2][0])
                else:
                    return [None]
        if not flat:
            return [None]
        cwd = self.cwd
        value = [None]
        for cmd in flat:
            words = [self.eval_word(w, glob_ok=False) for w in cmd[1]]
            if not words or any(len(w) != 1 or w[0] is None for w in words):
                return [None]
            argv = [w[0] for w in words]
            if argv[0] == "cd":
                tgt = [x for x in argv[1:] if x not in ("-P", "-L", "--")]
                if len(tgt) != 1 or not tgt[0]:
                    return [None]
                cwd = self.absp(tgt[0], cwd)
                value = [""]
            elif argv[0] == "pwd":
                value = [cwd]
            elif argv[0] == "dirname" and len(argv) == 2:
                value = [os.path.dirname(argv[1]) or "."]
            elif argv[0] == "basename" and len(argv) in (2, 3):
                b = os.path.basename(argv[1].rstrip("/"))
                if len(argv) == 3 and b.endswith(argv[2]) and b != argv[2]:
                    b = b[: -len(argv[2])]
                value = [b]
            elif argv[0] == "realpath" and len(argv) == 2:
                value = [self.absp(argv[1], cwd)]
            else:
                return [None]
        return value

    def absp(self, p, cwd=None):
        return os.path.normpath(
            p if os.path.isabs(p) else os.path.join(cwd or self.cwd, p)
        )

    def eval_word_ex(self, segs, glob_ok=True):
        """(list of candidate strings (None = unknown), split) -- split=True when the values are the
        separate fields of one glob expansion (not alternative candidates)."""
        cands = [("", False)]
        for sg in segs:
            if sg[0] == "lit":
                parts = [(sg[1], (not sg[2]) and any(ch in sg[1] for ch in "*?["))]
            elif sg[0] == "param":
                parts = [(v, False) for v in self.param(sg[1])]
            else:
                parts = [(v, False) for v in self.cmdsub(sg[1])]
            nxt = []
            for c, g in cands:
                for v, vg in parts:
                    if c is None or v is None:
                        nxt.append((None, False))
                    else:
                        nxt.append((c + v, g or vg))
            cands = nxt[:MAXV]
        if glob_ok and len(cands) == 1 and cands[0][0] is not None and cands[0][1]:
            c = cands[0][0]
            pat = self.absp(c) if not os.path.isabs(c) else c
            hits = sorted(glob.glob(pat))
            if hits:
                if not os.path.isabs(c):
                    hits = [os.path.relpath(h, self.cwd) for h in hits]
                return hits, True
            return [c], False
        return [c for c, _g in cands], False

    def eval_word(self, segs, glob_ok=True):
        return self.eval_word_ex(segs, glob_ok)[0]

    def eval_words(self, words, definite):
        """argv variants: list of (argv list (entries str or None), definite)."""
        variants = [([], definite)]
        for w in words:
            arr = None
            if len(w) == 1 and w[0][0] == "param":
                m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\[[@*]\]$", w[0][1])
                if m:
                    arr = self.arrays.get(m.group(1), [])
                elif w[0][1] in ("@", "*") and w[0][2]:
                    arr = [(p, True) for p in self.pos[1:]]
            nxt = []
            if arr is not None:
                for argv, d in variants:
                    nxt.append(
                        (argv + [v for v, _x in arr], d and all(x for _v, x in arr))
                    )
            else:
                vals, split = self.eval_word_ex(w)
                if split:
                    for argv, d in variants:
                        nxt.append((argv + vals, d))
                else:
                    for argv, d in variants:
                        for v in vals:
                            nxt.append((argv + [v], d and len(vals) == 1))
            variants = nxt[:256]
        return variants

    # -- execution
    def record(self, path, definite, table):
        if path is None:
            self.unknown += 1
            return None
        p = self.absp(path)
        if not (p == self.root or p.startswith(self.root + os.sep)):
            return None
        rel = os.path.relpath(p, self.root)
        if table is self.invoked and not self.consumed:
            self.discarded.add(rel)
        if table.get(rel) != "definite":
            table[rel] = "definite" if definite else "conditional"
        return rel

    def test_cond(self, argv):
        a = argv[1:]
        close = {"[": "]", "[[": "]]"}.get(argv[0])
        if close:
            if not a or a[-1] != close:
                return None
            a = a[:-1]
        if any(x is None for x in a):
            return None
        if len(a) == 1:
            return a[0] != ""
        if len(a) == 2 and a[0] in ("-n", "-z"):
            return (a[1] != "") == (a[0] == "-n")
        if len(a) == 3:
            x, op, y = a
            if op in ("=", "=="):
                return fnmatch.fnmatchcase(x, y) if argv[0] == "[[" else x == y
            if op == "!=":
                return not fnmatch.fnmatchcase(x, y) if argv[0] == "[[" else x != y
            if op in ("-eq", "-ne", "-lt", "-le", "-gt", "-ge"):
                try:
                    x, y = int(x), int(y)
                except ValueError:
                    return None
                return {
                    "-eq": x == y,
                    "-ne": x != y,
                    "-lt": x < y,
                    "-le": x <= y,
                    "-gt": x > y,
                    "-ge": x >= y,
                }[op]
        return None

    def run_simple(self, cmd, definite):
        _k, words, arrs, procs = cmd
        for p in procs:
            self.cmdsub(p)
        for name, append, elems in arrs:
            vals = []
            for e in elems:
                ev, split = self.eval_word_ex(e)
                for v in ev:
                    vals.append((v, definite and (split or len(ev) == 1)))
            if append:
                self.arrays.setdefault(name, []).extend(vals)
            elif definite:
                self.arrays[name] = vals
            else:
                self.arrays.setdefault(name, []).extend(vals)
        # Leading NAME=value words are assignments by their literal prefix, whatever the value
        # evaluates to: an unknown value (a command substitution) assigns UNKNOWN, never nothing.
        k = 0
        pending = []
        while k < len(words):
            sp = _split_assign(words[k])
            if sp is None:
                break
            pending.append(sp)
            k += 1
        if pending and k == len(words):
            for nm, app, segs in pending:
                was, self.in_assign = self.in_assign, True
                try:
                    vals = self.eval_word(segs, glob_ok=False)
                finally:
                    self.in_assign = was
                if app:
                    old = self.lookup(nm)
                    vals = [
                        None if (o is None or v is None) else o + v
                        for o in old
                        for v in vals
                    ]
                self.setvar(nm, vals, definite and len(vals) == 1)
            return True
        for _nm, _app, segs in pending:
            self.eval_word(segs, glob_ok=False)
        status = None
        for argv, d in self.eval_words(words[k:], definite):
            status = self.exec_argv(argv, d)
        return status

    def assign(self, word, definite):
        m = ASSIGN.match(word)
        nm, val = m.group(1), word[len(m.group(0)) :]
        if m.group(2):
            old = self.lookup(nm)
            self.setvar(nm, [None if o is None else o + val for o in old], definite)
        else:
            self.setvar(nm, [val], definite)

    def exec_argv(self, argv, definite):
        self.tick()
        if argv and all(x is not None and ASSIGN.match(x) for x in argv):
            for x in argv:
                self.assign(x, definite)
            return True
        while argv and argv[0] is not None and ASSIGN.match(argv[0]):
            argv = argv[1:]
        if not argv:
            return True
        w = argv[0]
        if w is None:
            self.unknown += 1
            return None
        if w in (":", "true"):
            return True
        if w == "false":
            return False
        if w == "set":
            self.set_opts(argv[1:], definite)
            return True
        if w in ("local", "export", "readonly", "declare", "typeset"):
            for x in argv[1:]:
                if x is not None and ASSIGN.match(x):
                    self.assign(x, definite)
            return True
        if w in ("[", "[[", "test"):
            return self.test_cond(argv if w != "test" else ["["] + argv[1:] + ["]"])
        if w in ("exit", "return", "continue", "break"):
            raise _Stop(w, definite)
        if w == "cd":
            tgt = [x for x in argv[1:] if x not in ("-P", "-L", "--")]
            if len(tgt) == 1 and tgt[0] is not None and tgt[0] != "-":
                if definite:
                    self.cwd = self.absp(tgt[0])
            elif definite:
                self.cwd = self.root if not tgt else self.cwd
            return None
        if w in (
            "nice",
            "ionice",
            "timeout",
            "env",
            "exec",
            "command",
            "builtin",
            "time",
            "setsid",
            "stdbuf",
            "nohup",
        ):
            rest = argv[1:]
            while (
                rest
                and rest[0] is not None
                and (rest[0].startswith("-") or (w == "env" and ASSIGN.match(rest[0])))
            ):
                o = rest.pop(0)
                if (w, o) in (
                    ("nice", "-n"),
                    ("ionice", "-c"),
                    ("ionice", "-n"),
                    ("timeout", "-k"),
                    ("timeout", "-s"),
                    ("env", "-u"),
                    ("stdbuf", "-o"),
                    ("stdbuf", "-e"),
                ) and rest:
                    rest.pop(0)
            if w == "timeout" and rest:
                rest.pop(0)
            if w == "command" and argv[1:2] == ["-v"]:
                return None
            if w == "exec":
                return self._cons(
                    True, self.exec_argv, rest, definite
                )  # exec: its status is the script's
            return self.exec_argv(rest, definite)
        if w in (".", "source"):
            if len(argv) >= 2:
                rel = self.record(argv[1], definite, self.sourced)
                if (
                    rel
                    and self.depth < 6
                    and os.path.isfile(os.path.join(self.root, rel))
                ):
                    self.interpret_file(rel, definite)
            return None
        if w in self.funcs and self.depth < 8:
            saved = self.pos
            self.pos = [self.pos[0]] + argv[1:]
            self.depth += 1
            try:
                self.run_list(self.funcs[w], definite)
            except _Stop as e:
                if e.kind != "return" and (e.definite and definite):
                    raise
            finally:
                self.depth -= 1
                self.pos = saved
            return None
        base = os.path.basename(w)
        if base == "bwrap":
            return self.exec_bwrap(argv[1:], definite)
        if base in ("bash", "sh", "dash", "python3", "python"):
            py = base.startswith("python")
            rest = argv[1:]
            while rest:
                o = rest[0]
                if o is None:
                    self.unknown += 1
                    return None
                if o == "-c":
                    if not py and len(rest) >= 2 and rest[1] is not None:
                        try:
                            ast = parse(rest[1])
                        except ShParseError:
                            return None
                        saved = self.pos
                        self.pos = [rest[2] if len(rest) > 2 else self.pos[0]] + list(
                            rest[3:]
                        )
                        try:
                            self.run_list(ast, definite)
                        except _Stop:
                            pass
                        finally:
                            self.pos = saved
                    return None
                if py and o == "-m":
                    if rest[1:2] == ["unittest"]:
                        self.record_unittest(rest[2:], definite)
                    return None
                if o == "-" or o == "--":
                    if o == "-":
                        return None
                    rest = rest[1:]
                    break
                if o.startswith("-") or (not py and o.startswith("+")):
                    rest = rest[1:]
                    if (py and o in ("-W", "-X")) or (
                        not py and o in ("-o", "-O", "+o", "+O")
                    ):
                        rest = rest[1:]
                    continue
                break
            if rest:
                self.record(rest[0], definite, self.invoked)
            return None
        if "/" in w and os.path.isfile(self.absp(w)):
            self.record(w, definite, self.invoked)
        return None

    def exec_bwrap(self, rest, definite):
        """`bwrap OPTIONS... COMMAND`: model COMMAND, in the --chdir directory when one is given. An option whose
        arity is not listed here makes the command unreadable, so nothing is recorded (fail closed)."""
        chdir = None
        while rest and rest[0] is not None and rest[0].startswith("--"):
            o = rest[0]
            if o == "--":
                rest = rest[1:]
                break
            n = BWRAP_ARITY.get(o)
            if n is None or len(rest) <= n:
                self.unknown += 1
                return None
            if o == "--chdir":
                if rest[1] is None:
                    self.unknown += 1
                    return None
                chdir = rest[1]
            rest = rest[1 + n :]
        if not rest:
            return None
        saved = self.cwd
        if chdir is not None:
            self.cwd = self.absp(chdir)
        try:
            return self.exec_argv(rest, definite)
        finally:
            self.cwd = saved

    def record_unittest(self, args, definite):
        """`python -m unittest a.b.Class.test path/x.py`: record the test files named. `discover` and option
        values name no file; a dotted name is the longest prefix that is a .py file under the current directory."""
        skip = False
        for a in args:
            if skip:
                skip = False
            elif a is None:
                self.unknown += 1
            elif a == "discover":
                return
            elif a.startswith("-"):
                skip = a == "-k"
            elif a.endswith(".py"):
                if os.path.isfile(self.absp(a)):
                    self.record(a, definite, self.invoked)
            else:
                parts = a.split(".")
                for n in range(len(parts), 0, -1):
                    f = os.path.join(*parts[:n]) + ".py" if all(parts[:n]) else None
                    if f and os.path.isfile(self.absp(f)):
                        self.record(f, definite, self.invoked)
                        break

    def _cons(self, v, fn, *a):
        saved = self.consumed
        self.consumed = v
        try:
            return fn(*a)
        finally:
            self.consumed = saved

    def set_opts(self, a, definite):
        """`set -e` / `set -o errexit|pipefail` (only a definite set turns an option on; +e always off)."""
        j = 0
        while j < len(a):
            x = a[j]
            j += 1
            if x is None:
                continue
            if x in ("-o", "+o") and j < len(a):
                on = x == "-o"
                if a[j] in ("errexit", "pipefail") and (definite or not on):
                    setattr(self, a[j], on)
                j += 1
                continue
            if re.match(r"^[-+][A-Za-z]+$", x):
                on = x[0] == "-"
                if "e" in x[1:] and (definite or not on):
                    self.errexit = on
                if x.endswith("o") and j < len(a) and a[j] in ("errexit", "pipefail"):
                    if definite or not on:
                        setattr(self, a[j], on)
                    j += 1

    def run_pipe(self, pipe, definite):
        _k, neg, cmds = pipe
        status = None
        cons = self.consumed
        if neg and cons != "cond":
            cons = False  # F3: `! cmd` outside an if / while condition turns a failure into success
        for j, c in enumerate(cmds):
            last = j == len(cmds) - 1
            self.consumed = (
                cons if last else (cons == "all" or (bool(cons) and self.pipefail))
            )
            try:
                status = self.run_cmd(c, definite)
            finally:
                self.consumed = cons
        if len(cmds) > 1:
            status = None if status is None else status
        if neg and status is not None:
            status = not status
        return status

    def soft(self, fn, *args):
        """Run a non-definite branch: a stop raised on a conditional path does not end the model."""
        try:
            return fn(*args)
        except _Stop as e:
            if e.definite:
                raise
            return None

    def run_andor(self, parts, definite):
        cons = self.consumed
        try:
            return self._run_andor(parts, definite, cons)
        finally:
            self.consumed = cons

    def _run_andor(self, parts, definite, cons):
        status, ran_def = None, definite
        for k, (conn, pipe) in enumerate(parts):
            # part k's status flows through the && chain to the first || after it (which reacts unless it
            # absorbs: true / : / echo / printf); with no || after it, it is the list's status
            orr = next((pp for cc, pp in parts[k + 1 :] if cc == "||"), None)
            self.consumed = cons if orr is None else (not _absorbing(orr))
            if conn is None:
                status = self.run_pipe(pipe, definite)
                continue
            if conn == "&&":
                if status is False:
                    continue
                d = ran_def and status is True
            else:
                if status is True:
                    continue
                d = ran_def and status is False
            status = self.run_pipe(pipe, d) if d else self.soft(self.run_pipe, pipe, d)
            ran_def = d
        return status

    def run_list(self, items, definite):
        saved, parent = self.cur_def, self.consumed
        status = None
        try:
            for i, parts in enumerate(items):
                self.cur_def = definite
                nxt = items[i + 1] if i + 1 < len(items) else None
                if getattr(parts, "bg", False):
                    c = False
                elif nxt is not None and "PIPESTATUS" in repr(nxt):
                    c = "all" if _status_decides(items, i + 1) else self.errexit
                elif nxt is None:
                    c = parent or self.errexit
                else:
                    c = self.errexit or _reads_status(nxt)
                    if (
                        c is True
                        and not self.errexit
                        and not _status_decides(items, i + 1)
                    ):
                        c = False
                self.consumed = c
                status = self.run_andor(parts, definite)
        finally:
            self.cur_def, self.consumed = saved, parent
        return status

    def run_cmd(self, c, definite):
        k = c[0]
        self.cur_def = definite
        if k == "simple":
            return self.run_simple(c, definite)
        if k in ("sub", "group"):
            for p in c[2]:
                self.cmdsub(p)
            if k == "sub":
                saved = (
                    dict(self.vars),
                    {a: list(v) for a, v in self.arrays.items()},
                    self.cwd,
                    self.errexit,
                    self.pipefail,
                )
                try:
                    self.run_list(c[1], definite)
                except _Stop:
                    pass
                finally:
                    self.vars, self.arrays, self.cwd, self.errexit, self.pipefail = (
                        saved
                    )
                return None
            return self.run_list(c[1], definite)
        if k == "func":
            self.funcs[c[1]] = [[(None, ("pipe", False, [c[2]]))]]
            return True
        if k == "if":
            for p in c[3]:
                self.cmdsub(p)
            d = definite
            # F3: an if whose every branch is true / : / echo / printf decides nothing with its conditions
            cv = (
                False
                if all(_trivial(b) for _c, b in c[1]) and _trivial(c[2])
                else "cond"
            )
            for cond, body in c[1]:
                st = (
                    self._cons(cv, self.run_list, cond, d)
                    if d
                    else self.soft(self._cons, cv, self.run_list, cond, d)
                )
                if st is True:
                    return (
                        self.run_list(body, d)
                        if d
                        else self.soft(self.run_list, body, d)
                    )
                if st is None:
                    self.soft(self.run_list, body, False)
                    d = False
            if c[2] is not None:
                if d:
                    self.run_list(c[2], d)
                else:
                    self.soft(self.run_list, c[2], False)
            return None
        if k == "while":
            for p in c[3]:
                self.cmdsub(p)
            self.soft(self._cons, "cond", self.run_list, c[1], False)
            try:
                self._cons(False, self.run_list, c[2], False)
            except _Stop:
                pass
            return None
        if k == "afor":
            try:
                self._cons(False, self.run_list, c[1], False)
            except _Stop:
                pass
            return None
        if k == "for":
            _k, var, items, body, procs = c
            for p in procs:
                self.cmdsub(p)
            if items is None:
                values = [(v, definite) for v in self.pos[1:]]
            else:
                values = []
                for argv, d in self.eval_words(items, definite):
                    values.extend((x, d) for x in argv)
            for val, d in values[:2000]:
                self.setvar(var, [val], True)
                try:
                    self._cons(False, self.run_list, body, d)
                except _Stop as e:
                    if e.kind == "continue":
                        continue
                    if e.kind == "break":
                        if e.definite and d:
                            break
                        continue
                    if not (e.definite and d):
                        continue
                    raise
            return None
        if k == "case":
            _k, subj, arms, procs = c
            for p in procs:
                self.cmdsub(p)
            vals = self.eval_word(subj, glob_ok=False)
            s = vals[0] if len(vals) == 1 else None
            for pats, body in arms:
                hit = False
                for pw in pats:
                    pv = self.eval_word(pw, glob_ok=False)
                    if s is None or len(pv) != 1 or pv[0] is None:
                        hit = "unknown"
                        continue
                    if fnmatch.fnmatchcase(s, pv[0]):
                        hit = True
                        break
                if hit is True:
                    return (
                        self.run_list(body, definite)
                        if definite
                        else self.soft(self.run_list, body, False)
                    )
                if hit == "unknown":
                    self.soft(self.run_list, body, False)
            return None
        raise ShParseError(f"unknown node {k!r}")

    def interpret_file(self, rel, definite):
        with open(
            os.path.join(self.root, rel), errors="replace"
        ) as fh:  # io: not-gov (a python test's source, parsed)
            ast = parse(fh.read())
        self.depth += 1
        try:
            self.run_list(ast, definite)
        except _Stop as e:
            if e.kind not in ("exit", "return"):
                raise
        finally:
            self.depth -= 1


# bwrap options the shell model can step over, with the number of values each takes
BWRAP_ARITY = {
    **dict.fromkeys(
        ("--unshare-all", "--unshare-user", "--unshare-ipc", "--unshare-pid", "--unshare-net", "--unshare-uts",
         "--unshare-cgroup", "--share-net", "--die-with-parent", "--new-session", "--clearenv", "--as-pid-1"), 0),
    **dict.fromkeys(("--chdir", "--dev", "--proc", "--tmpfs", "--dir", "--unsetenv", "--hostname", "--uid", "--gid",
                     "--remount-ro", "--mqueue"), 1),
    **dict.fromkeys(("--ro-bind", "--ro-bind-try", "--bind", "--bind-try", "--dev-bind", "--dev-bind-try",
                     "--symlink", "--setenv", "--chmod", "--file", "--bind-data", "--ro-bind-data"), 2),
}


def _strip(b, op, pat):
    """${x%pat} ${x%%pat} ${x#pat} ${x##pat} with fnmatch patterns."""
    rng = range(len(b) + 1)
    if op == "#":
        for i in rng:
            if fnmatch.fnmatchcase(b[:i], pat):
                return b[i:]
    elif op == "##":
        for i in reversed(rng):
            if fnmatch.fnmatchcase(b[:i], pat):
                return b[i:]
    elif op == "%":
        for i in reversed(rng):
            if fnmatch.fnmatchcase(b[i:], pat):
                return b[:i]
    elif op == "%%":
        for i in rng:
            if fnmatch.fnmatchcase(b[i:], pat):
                return b[:i]
    return b


def model(root, rel, args):
    """Interpret `rel` (relative to `root`) with positional `args`; return the Model."""
    m = Model(root, rel, args)
    with open(
        m.script, errors="replace"
    ) as fh:  # io: not-gov (a runall script's source, parsed as shell)
        text = fh.read()
    if re.match(r"^#![^\n]*\s-[A-Za-z]*e", text):
        m.errexit = True
    ast = parse(text)
    try:
        m.run_list(ast, True)
    except _Stop:
        pass
    m.invoked.pop(rel, None)
    return m


# =============================================================================== runner engine
import collections
import fcntl
import hashlib
import json
import secrets
import select
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unicodedata

SCHEMA = "fsr/4"
VERDICTS = ("PASS", "FAIL", "SKIP", "TIMEOUT", "ERROR", "SKIPPED-heavy", "NOT-RUN")
# RETEST_RESULTS: the closed set of words a run of this runner ends with ("RESULT: <word> ..."), with the exit code
# main() returns after printing it and its class for a release entry: retest = a section 11.4.40 retest only when
# the run had --include-heavy; fail; gap = a run that is not a full retest; gap-not-run = nothing was run. It is the
# ONE source of the verdict words scripts/release/render_release_entry.py accepts (B-M1 of the v73.4 dry run, read
# there with ast.literal_eval, never imported); class retest-gaps = a full retest in which every SKIP unit is an
# enumerated, reviewed topology gap of config/full_suite_topology_skips.tsv (section 11.4.135 topology map, 11.4.118
# honest gaps; NOT a waiver, 11.4.271); tests/release/test_render_release_entry.sh checks it against the
# RESULT lines and return codes of main(). Exit 2 (usage, configuration, results integrity, lock) has no word.
RETEST_RESULTS = (
    ("PASS-FULL", 0, "retest"),
    ("FAIL", 1, "fail"),
    ("MANIFEST-MISMATCH", 3, "gap-not-run"),
    ("PARTIAL-NOT-RUN", 4, "gap"),
    ("PARTIAL-DEFAULT-SET", 5, "gap"),
    ("PARTIAL-SKIPS", 6, "gap"),
    ("PASS-FULL-WITH-KNOWN", 7, "gap"),
    ("PARTIAL-TOPOLOGY", 8, "gap"),
    ("REFUSED-TOPOLOGY", 9, "gap-not-run"),
    ("PARTIAL-DIRTY-TREE", 10, "gap"),
    ("PARTIAL-EXCLUSIONS-UNACCEPTED", 11, "gap"),
    ("PASS-FULL-WITH-TOPOLOGY-GAPS", 13, "retest-gaps"),
)
EXECUTED = ("PASS", "FAIL", "SKIP", "TIMEOUT", "ERROR")
BAD = ("FAIL", "TIMEOUT", "ERROR")
RANK = {"PASS": 0, "SKIP": 1, "FAIL": 2, "TIMEOUT": 2, "ERROR": 2}
HEAVY_NAME = re.compile(
    r"(mutation|mutant|mutate|chaos|stress|perf|meta_test|smoke)", re.IGNORECASE
)
SH_PATTERNS = (
    re.compile(r"^test_.*\.sh$"),
    re.compile(r"^.*_test\.sh$"),
    re.compile(r"^.*selftest.*\.sh$"),
    re.compile(r"^run_all\.sh$"),
)
PY_PATTERNS = (re.compile(r"^test_.*\.py$"), re.compile(r"^.*_test\.py$"))
GO_PATTERN = re.compile(r"^.*_test\.go$")
JS_PATTERNS = (
    re.compile(r"^test_.*\.(js|mjs|cjs)$"),
    re.compile(r"^.*[._]test\.(js|mjs|cjs)$"),
    re.compile(r"^.*\.spec\.(js|mjs|cjs)$"),
)
JS_EXT = re.compile(r"\.(js|mjs|cjs)$", re.IGNORECASE)
BATS_EXT = re.compile(r"\.bats$", re.IGNORECASE)
SCRIPT_EXT = re.compile(r"\.(sh|bash|py)$", re.IGNORECASE)
TEST_KEYWORD = re.compile(r"(test|mutant|mutation|smoke|selftest)", re.IGNORECASE)
TEST_DIRS = ("tests", "test")
KINDS = ("sh", "py", "go", "runall", "js", "bats")
CLASSES = ("entry", "member", "fixture", "excluded")
TIERS = ("default", "heavy", "-")
RUNNERS = (
    "bash",
    "sh",
    "python3",
    "go-test",
    "node",
    "bats",
    "runall-whole",
    "runall-quick",
    "runall-members",
    "-",
)
KIND_RUNNERS = {
    "py": ("python3",),
    "sh": ("bash", "sh"),
    "js": ("node",),
    "bats": ("bats",),
}
# P4: an excluded row's note is `reason: <category>: <text>`; the category is from this closed list.
# helper  -- sourced by a test (the text `sourced by <path>` is checked against the shell model)
# library -- shared code imported by tests, never run on its own
# oracle  -- a reference implementation / analyzer the tests call
# fake    -- a stand-in program the tests launch (a fake binary on PATH)
# gate    -- a gate or check run by the pre-build sweep, not by this runner
# tool    -- an operator tool that is not a test
# data    -- input data with a script extension
EXCL_CATS = ("helper", "library", "oracle", "fake", "gate", "tool", "data")
EXCL_LOCK = "full_suite_excluded.lock"
EXCL_ITEMS = "full_suite_excluded_items.tsv"  # per-row justification of a row added after adoption (R-05)
EXCL_RATCHET = (
    "full_suite_excluded_ratchet_baseline.txt"  # monotone-decreasing ceiling (R-05)
)
ROSTER = "full_suite_operators.roster"
UNIT_TIMEOUTS = "full_suite_unit_timeouts.tsv"
# host-limit: constant operator-set upper cap of 14400 s on a declared per-unit timeout, a policy ceiling not derived from host capacity
UNIT_TIMEOUT_MAX = 14400
WHO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._@+-]{0,79}$")
# A tracked-item id (§11.4.54 shape): a project key, then dash-separated groups ending in a number —
# CON-118, ATM-1117, R20-669, OWED-GATE-191. The grammar is decidable; whether the id NAMES a real item is
# a reviewer's duty (R-05's honest boundary, docs/scripts/run_full_suite.md). A placeholder-shaped id is
# refused outright, so "TBD-1" or "XXX-9" can never stand in for a tracking reference.
ITEM_RE = re.compile(r"^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[0-9]{1,9}$")
ITEM_PLACEHOLDER = frozenset(
    {
        "TBD",
        "TODO",
        "FIXME",
        "XXX",
        "XX",
        "NONE",
        "NIL",
        "NA",
        "FAKE",
        "DUMMY",
        "MOCK",
        "SAMPLE",
        "EXAMPLE",
        "TEST",
        "WHATEVER",
        "PLACEHOLDER",
        "UNKNOWN",
        "MISC",
    }
)
# The reason a reviewer must be able to FALSIFY: an empty or placeholder token is not a reason.
REASON_PLACEHOLDER = frozenset(
    {
        "-",
        "--",
        "n/a",
        "na",
        "nil",
        "none",
        "null",
        "tbd",
        "todo",
        "fixme",
        "x",
        "xx",
        "?",
        "??",
        "unknown",
        "misc",
        "whatever",
        "no reason",
        "same as above",
        "see above",
        "as before",
        "because",
        "obvious",
    }
)
CHAIN0 = "0" * 16
IGNORED_NOT_HASHED = (
    re.compile(r"(^|/)__pycache__/"),
    re.compile(r"\.pyc$"),
    re.compile(r"(^|/)\.pytest_cache/"),
    re.compile(r"^qa-results/"),
)
GUIDE_REL = os.path.join("docs", "guides", "full_suite_runner_guide.md")
GUIDE_BEGIN, GUIDE_END = "<!-- census:begin -->", "<!-- census:end -->"
TAIL_BYTES = 1 << 20
MANIFEST_HEADER = (
    "# config/full_suite_manifest.tsv -- declared set of test entry points for scripts/run_full_suite.sh\n"
    "# (section 11.4.40). Generated by `bash scripts/run_full_suite.sh --generate-manifest --write`, then\n"
    "# reviewed; regeneration keeps existing rows as they are. Every census file must have exactly one row;\n"
    "# a census file without a row, or a row without a file, makes the runner refuse (exit 3).\n"
    "# Columns (TAB): path kind class tier runner covered_by note\n"
    "#   kind    sh | py | go (path = Go module dir) | runall | js | bats\n"
    "#   class   entry (run as a unit) | member (run only through covered_by, which must invoke it)\n"
    "#           | fixture (under a fixtures/ dir, never run) | excluded (not a test; see note)\n"
    "#   tier    default | heavy (run only with --include-heavy) | - (fixture, excluded)\n"
    "#   runner  bash | sh | python3 | go-test | node | bats | runall-whole | runall-quick | runall-members | -\n"
    "#   note    free text; `override:` documents a curated deviation; excluded rows need\n"
    "#           `reason: <category>: <why>` with category helper|library|oracle|fake|gate|tool|data;\n"
    "#           `reason: helper: sourced by <path>` is checked against the shell model of <path>; a\n"
    "#           test-named file is excluded only with `override: reason: <category>: <why>`. The excluded\n"
    "#           set is pinned by config/full_suite_excluded.lock (accept a change with\n"
    "#           --verify-manifest --accept-excluded-change <reviewer>).\n"
)


class Fatal(Exception):
    def __init__(self, code, msg):
        Exception.__init__(self, msg)
        self.code = code


# Every C0 control except TAB (LF and CR included), DEL, every C1 control (NEL included) and the two Unicode line
# and paragraph separators: the characters that end, overwrite or split a line in some reader (a terminal, Python
# text mode, str.splitlines()). CON-030 round 4 (review r3 H2, H3): ONE class, used by the one governance-file
# reader, by the census name check and by the one output escaping function.
LINE_BREAKERS = re.compile("[\x00-\x08\x0a-\x1f\x7f-\x9f\u2028\u2029]")
CHAR_NAMES = {
    "\n": "LF",
    "\r": "CR",
    "\x0b": "VT",
    "\x0c": "FF",
    "\x00": "NUL",
    "\x1b": "ESC",
    "\x7f": "DEL",
    "\x85": "NEL",
    "\u2028": "LINE SEPARATOR",
    "\u2029": "PARAGRAPH SEPARATOR",
}


def char_name(c):
    """`U+0085 (NEL)`: how a refused character is named in a message."""
    return "U+{:04X}{}".format(ord(c), f" ({CHAR_NAMES[c]})" if c in CHAR_NAMES else "")


def esc_out(s):
    """THE output escaping function (review r3 H3): every LINE_BREAKERS character as \\r, \\n or \\xNN / \\uNNNN, and
    a lone surrogate (a non-UTF-8 byte kept by os.fsdecode) as \\xNN. One message is one line on every reader, so no
    path, unit id, label, gap or git text can forge or overwrite a line (a `RESULT:` line above all). TAB is kept
    (the manifest printed to stdout is TAB separated, and a TAB ends no line)."""

    def one(mm):
        c = mm.group(0)
        return {"\n": "\\n", "\r": "\\r"}.get(c) or (
            f"\\x{ord(c):02x}" if ord(c) < 0x100 else f"\\u{ord(c):04x}"
        )

    # review r4 K3: the round trip first. Surrogates that together hold the bytes of a valid UTF-8 sequence decode
    # back to that character (\udcc2\udc85 is NEL), so the line-breaker substitution must see the decoded text.
    try:
        s = s.encode("utf-8", "surrogateescape").decode("utf-8", "backslashreplace")
    except UnicodeEncodeError:
        s = s.encode("utf-8", "backslashreplace").decode("utf-8")
    return LINE_BREAKERS.sub(one, s)


def out(msg):
    sys.stdout.write(esc_out(msg) + "\n")
    sys.stdout.flush()


def err(msg):
    sys.stderr.write(esc_out(msg) + "\n")
    sys.stderr.flush()


class GovLineError(Exception):
    """A governance-file line that holds a LINE_BREAKERS character (other than the CR of a CRLF line end)."""

    def __init__(self, path, n, c):
        Exception.__init__(
            self,
            f"{path} line {n} holds the character {char_name(c)}, which a governance file may not hold (a reader that splits on it would see another line than git shows)",
        )


def gov_lines(path):
    """THE reader of every governance file (manifest, known-failures table, excluded lock, operator roster, guide):
    [(line number, line)]. Bytes are read and split on "\\n" only; the CR of a CRLF line end is dropped (a CRLF file
    stays readable); any other LINE_BREAKERS character in a line raises GovLineError, so no NEL, LS, PS, VT, FF or
    bare CR can make one committed line read as two (review r3 H2: str.splitlines() split a `#` comment line on a
    NEL and read an operator id hidden behind it). OSError propagates to the caller."""
    with open(path, "rb") as fh:  # io: gov (the one governance reader)
        text = fh.read().decode("utf-8", "replace")
    res = []
    for n, line in enumerate(text.split("\n"), 1):
        line = line.removesuffix("\r")
        mm = LINE_BREAKERS.search(line)
        if mm:
            raise GovLineError(path, n, mm.group(0))
        res.append((n, line))
    return res


def shown(path):
    """A path for a message: never raises on output. A path decoded with os.fsdecode() (surrogateescape) may hold
    the bytes of a name that is not UTF-8; they are shown as \\xNN (review r2 G1)."""
    return os.fsencode(path).decode("utf-8", "backslashreplace")


def git(root, *args, binary=False, check=True):
    p = subprocess.run(
        ["git", "-C", root] + list(args), capture_output=True, check=False
    )
    if check and p.returncode != 0:
        raise Fatal(
            2,
            "git {} failed: {}".format(
                " ".join(args), p.stderr.decode(errors="replace").strip()
            ),
        )
    return p.stdout if binary else p.stdout.decode(errors="replace")


def invoked(root, rel, args):
    """Set of root-relative paths the shell script `rel` invokes when run with `args` (shell model)."""
    return set(model(root, rel, args).invoked)


def sourced(root, rel):
    return set(model(root, rel, []).sourced)


# ----------------------------------------------------------------------------- census
def submodule_paths(root):
    """Top-level submodule paths: the `path` values of .gitmodules and the gitlinks of the index. Both are read from
    NUL-separated machine formats (`git config --null`: `<key>\\n<value>\\0`; `git ls-files -s -z`:
    `<mode> <sha> <stage>\\t<path>\\0`), so a path with a space, a TAB, a leading or trailing space or a non-ASCII
    character is read whole (CON-030 round 2, review r1 F4; the key holds the submodule name, which may contain a
    space, so splitting `<key> <value>` on whitespace was wrong)."""
    p = subprocess.run(
        [
            "git",
            "-C",
            root,
            "config",
            "-f",
            ".gitmodules",
            "--null",
            "--get-regexp",
            r"^submodule\..*\.path$",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    paths = []
    for rec in os.fsdecode(p.stdout).split("\0"):
        _key, nl, val = rec.partition("\n")
        if nl and val.rstrip("/"):
            paths.append(val.rstrip("/"))
    for rec in os.fsdecode(git(root, "ls-files", "-s", "-z", binary=True)).split("\0"):
        meta, tab, path = rec.partition("\t")
        if tab and meta.startswith("160000 "):
            paths.append(path)
    return sorted(set(paths))


def name_test(b):
    return (
        any(p.match(b) for p in SH_PATTERNS)
        or any(p.match(b) for p in PY_PATTERNS)
        or any(p.match(b) for p in JS_PATTERNS)
        or BATS_EXT.search(b) is not None
    )


def broad_candidate(f):
    """Name/dir rule (no content read): could this path be a test-like script?"""
    b = os.path.basename(f)
    parts = f.split("/")[:-1]
    ext = SCRIPT_EXT.search(b) is not None
    in_tdir = any(p in TEST_DIRS for p in parts)
    if name_test(b) or GO_PATTERN.match(b):
        return True
    if ext and (in_tdir or TEST_KEYWORD.search(b)):
        return True
    if JS_EXT.search(b) and in_tdir and TEST_KEYWORD.search(b):
        return True
    return "." not in b and (in_tdir or TEST_KEYWORD.search(b) is not None)


def _head_bytes(path, n):
    """The first n bytes of path, or b"" if unreadable.

    A plain `open(p).read(n)` leaks the file handle: it relies on refcounting to
    close, which CPython does but no other implementation guarantees, and it never
    closes on an exception between open and read. This is the one site in this
    module that was written that way.
    """
    try:
        with open(
            path, "rb"
        ) as fh:  # io: not-gov (the first n bytes of a file passed in by a caller)
            return fh.read(n)
    except OSError:
        return b""


def has_shebang(path):
    try:
        with open(path, "rb") as fh:  # io: not-gov (a script's first bytes, shebang)
            return (
                re.match(
                    rb"^#!\s*\S*(sh|bash|python3?|env\s+(ba)?sh|env\s+python3?)\b",
                    fh.read(128),
                )
                is not None
            )
    except OSError:
        return False


def census(root):
    """Return (scripts {rel: kind}, gofiles [rel], problems [str]). Fatal(2) when not a git work tree."""
    if (
        subprocess.run(
            ["git", "-C", root, "rev-parse", "--git-dir"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        ).returncode
        != 0
    ):
        raise Fatal(2, f"census impossible: {root} is not a git work tree")
    subs = submodule_paths(root)
    raw = os.fsdecode(
        git(root, "ls-files", "-co", "--exclude-standard", "-z", binary=True)
    )
    listed = sorted({x for x in raw.split("\0") if x})
    if not listed:
        raise Fatal(
            3,
            f"census instrument blind: git ls-files listed nothing under {root} (positive control failed)",
        )
    scripts, gofiles, probs = {}, [], []
    for f in listed:
        if any(f == s or f.startswith(s + "/") for s in subs):
            continue
        if not broad_candidate(f):
            continue
        p = os.path.join(root, f)
        bad = LINE_BREAKERS.search(f) or ("\t" if "\t" in f else None)
        if bad:
            # a TAB splits a manifest column; a LINE_BREAKERS character (LF, CR, NEL, LS, ...) is refused by the one
            # governance reader (gov_lines) and could forge an output line (review r3 H3), so no table can hold it
            c = bad if isinstance(bad, str) else bad.group(0)
            probs.append(
                f"census: file name with a newline, TAB or other control or line-separator character ({char_name(c)}) "
                f"cannot be listed in the manifest: {f!r}"
            )
            continue
        if f != os.fsencode(f).decode("utf-8", "replace"):
            # not UTF-8 (os.fsdecode kept the bytes as surrogates): the manifest is UTF-8 text, so the name cannot be
            # written there; before CON-030 round 3 it was decoded to U+FFFD, not found on disk, and dropped silently
            probs.append(
                f"census: file name that is not UTF-8 cannot be listed in the manifest: {shown(f)}"
            )
            continue
        if f.startswith("#"):
            # a manifest line that starts with `#` is a comment, so such a row would be read as one and lost
            probs.append(
                "census: file name that starts with '#' (the manifest comment marker) cannot be listed in "
                f"the manifest: {f!r}"
            )
            continue
        if os.path.islink(p) and not os.path.exists(p):
            if "/fixtures/" in "/" + f:
                scripts[f] = (
                    "sh"  # fixture data: listed, so it needs a declared fixture row; never run
                )
            else:
                probs.append(f"census: dangling symlink: {f}")
            continue
        if not os.path.isfile(p):
            continue  # deleted in the work tree, or a gitlink
        b = os.path.basename(f)
        if GO_PATTERN.match(b):
            gofiles.append(f)
            continue
        if JS_EXT.search(b):
            scripts[f] = "js"
            continue
        if BATS_EXT.search(b):
            scripts[f] = "bats"
            continue
        if not SCRIPT_EXT.search(b) and not has_shebang(p):
            continue
        if b.lower().endswith(".py") or (
            not SCRIPT_EXT.search(b)
            and has_shebang(p)
            and b"python" in _head_bytes(p, 64)
        ):  # io: not-gov (a script's first bytes)
            scripts[f] = "py"
        elif b == "run_all.sh":
            scripts[f] = "runall"
        else:
            scripts[f] = "sh"
    return scripts, gofiles, probs


NEEDLE = {
    "a/test_x.sh": 1,
    "a/y_test.sh": 1,
    "a/z_selftest.sh": 1,
    "a/w_selftest_mutations.sh": 1,
    "a/run_all.sh": 1,
    "a/test_p.py": 1,
    "a/q_test.py": 1,
    "tests/helper.sh": 1,
    "tests/UPPER.SH": 1,
    "tests/noext": 1,
    "test/t.bash": 1,
    "b/live_smoke.sh": 1,
    "b/meta_mutation.sh": 1,
    "b/x_mutants.py": 1,
    "m/k_test.go": 2,
    "a/test_n.js": 1,
    "a/w.test.mjs": 1,
    "tests/test_cli.js": 1,
    "a/k.bats": 1,
    "tools/smoke_run": 1,
    "a/app.js": 0,
    "tests/lib/util.js": 0,
    "tools/notes": 0,
    "a/plain.sh": 0,
    "a/test_x.txt": 0,
    "a/run_all.sh.bak": 0,
    "a/k_test.go.orig": 0,
    "tests/data.txt": 0,
    "tests/noshebang": 0,
    "sub/test_in_submodule.sh": 0,
}


def census_needle(scratch):
    """Control needle: census() on a fixture with known positives, decoys, a submodule path, then a
    dangling test symlink that MUST be reported (proves the instrument sees, section 11.4.273)."""
    d = tempfile.mkdtemp(prefix="fsr_needle.", dir=scratch)
    try:
        for f in NEEDLE:
            os.makedirs(os.path.join(d, os.path.dirname(f)), exist_ok=True)
            with open(os.path.join(d, f), "w") as fh:  # io: write
                fh.write(
                    "#!/usr/bin/env bash\necho x\n"
                    if f != "tests/noshebang"
                    else "data\n"
                )
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": d,
            "GIT_CONFIG_NOSYSTEM": "1",
        }
        subprocess.run(
            ["git", "init", "-q", d],
            env=env,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        with open(os.path.join(d, ".gitmodules"), "w") as fh:  # io: write
            fh.write('[submodule "sub"]\n\tpath = sub\n\turl = x\n')
        scripts, gofiles, probs = census(d)
        want_s = sorted(f for f, v in NEEDLE.items() if v == 1)
        want_g = sorted(f for f, v in NEEDLE.items() if v == 2)
        if sorted(scripts) != want_s or sorted(gofiles) != want_g or probs:
            raise Fatal(
                3,
                f"census instrument blind: needle fixture gave scripts={sorted(scripts)} go={gofiles} problems={probs}, want scripts={want_s} go={want_g}",
            )
        os.symlink("nowhere", os.path.join(d, "tests", "test_dangle.sh"))
        _s, _g, probs = census(d)
        if not any("tests/test_dangle.sh" in p for p in probs):
            raise Fatal(
                3,
                "census instrument blind: a dangling test symlink in the needle fixture was not reported",
            )
    finally:
        rm_tree(d, scratch)


# ----------------------------------------------------------------------------- deletion
SAFE_RM = None


def rm_tree(path, scratch):
    """Delete a directory this run created, through scripts/lib/safe_rm.sh (section 11.4.287)."""
    real = os.path.realpath(path)
    sreal = os.path.realpath(scratch)
    if not real.startswith(sreal + os.sep) or not os.path.basename(real).startswith(
        "fsr_"
    ):
        raise Fatal(
            2, f"refusing to delete {path}: not a runner-made directory under {scratch}"
        )
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "TMPDIR": sreal,
        "SAFE_RM_ALLOWED_ROOTS": sreal,
        "HOME": os.environ.get("HOME", "/nonexistent"),
    }
    p = subprocess.run(
        ["bash", "-c", '. "$1" || exit 2; safe_rm_rf "$2"', "_", SAFE_RM, real],
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
        check=False,
    )
    if p.returncode != 0:
        err(
            f"WARN: could not remove {real} (safe_rm_rf rc={p.returncode}): {p.stderr.decode(errors='replace').strip()}"
        )


# ----------------------------------------------------------------------------- manifest
def read_text(root, rel):
    try:
        with open(
            os.path.join(root, rel), errors="replace"
        ) as fh:  # io: not-gov (a script's source)
            return fh.read()
    except OSError:
        return ""


def shebang_runner(root, rel):
    first = read_text(root, rel).split("\n", 1)[0]
    if re.match(r"^#!\s*(/bin/sh|/usr/bin/env\s+sh)\s*$", first):
        return "sh"
    return "bash"


def go_module(root, rel):
    d = os.path.dirname(rel)
    while True:
        if os.path.isfile(os.path.join(root, d, "go.mod")):
            return d if d else "."
        if not d:
            return None
        d = os.path.dirname(d)


class Models:
    """Cache of shell-model results: (rel, args) -> Model or ShParseError."""

    def __init__(self, root):
        self.root, self.c = root, {}

    def get(self, rel, args=()):
        k = (rel, tuple(args))
        if k not in self.c:
            try:
                self.c[k] = model(self.root, rel, list(args))
            except (ShParseError, RecursionError, OSError) as e:
                self.c[k] = ShParseError(str(e))
        return self.c[k]

    def inv(self, rel, args=()):
        m = self.get(rel, args)
        if isinstance(m, ShParseError):
            raise m
        return set(m.invoked)


def generate(root, existing):
    """Draft manifest and the census problems: (rows, problems). Rows already in `existing` (path -> row) are
    kept as they are. A file the census refuses (review r4 K12) is in problems, never silently left out of rows."""
    scripts, gofiles, probs = census(root)
    ms = Models(root)
    rows = {}
    shells = [
        f
        for f, k in scripts.items()
        if k in ("sh", "runall") and "/fixtures/" not in "/" + f
    ]
    runalls = sorted(f for f in shells if scripts[f] == "runall")
    inv = {}
    for r in runalls:
        try:
            inv[r] = ms.inv(r)
        except ShParseError:
            inv[r] = set()
    srcby = {}
    for s in sorted(shells):
        m = ms.get(s)
        if not isinstance(m, ShParseError):
            for x in m.sourced:
                srcby.setdefault(x, s)
    for f in sorted(scripts):
        kind = scripts[f]
        if f in existing:
            rows[f] = existing[f]
            continue
        b = os.path.basename(f)
        if "/fixtures/" in "/" + f:
            rows[f] = [
                f,
                kind,
                "fixture",
                "-",
                "-",
                "-",
                "fixture path (not a test entry point)",
            ]
            continue
        if not name_test(b) and not TEST_KEYWORD.search(b):
            if f in srcby:
                rows[f] = [
                    f,
                    kind,
                    "excluded",
                    "-",
                    "-",
                    "-",
                    f"reason: helper: sourced by {srcby[f]}",
                ]
            else:
                rows[f] = [
                    f,
                    kind,
                    "excluded",
                    "-",
                    "-",
                    "-",
                    "UNREVIEWED: helper-like file; write `reason: <why>` or reclassify",
                ]
            continue
        tier = "heavy" if HEAVY_NAME.search(b) else "default"
        cover = "-"
        if kind != "runall":
            same = [r for r in runalls if os.path.dirname(r) == os.path.dirname(f)]
            for r in same + [r for r in runalls if r not in same]:
                if f in inv[r]:
                    cover = r
                    break
            if cover == "-" and kind == "py":
                for s in sorted(
                    x
                    for x in shells
                    if os.path.dirname(x) == os.path.dirname(f) and scripts[x] == "sh"
                ):
                    if tier != "heavy" and HEAVY_NAME.search(os.path.basename(s)):
                        continue
                    try:
                        if f in ms.inv(s):
                            cover = s
                            break
                    except ShParseError:
                        continue
        if cover != "-":
            rows[f] = [f, kind, "member", tier, "-", cover, f"auto: invoked by {cover}"]
        elif kind == "py":
            rows[f] = [f, kind, "entry", tier, "python3", "-", "auto"]
        elif kind in ("js", "bats"):
            rows[f] = [f, kind, "entry", tier, KIND_RUNNERS[kind][0], "-", "auto"]
        elif kind == "sh":
            rows[f] = [f, kind, "entry", tier, shebang_runner(root, f), "-", "auto"]
        else:
            rows[f] = [f, kind, "entry", "default", "runall-whole", "-", "auto"]
    for r in runalls:
        if r in existing:
            continue
        heavy = [
            x
            for x in rows.values()
            if x[2] == "member" and x[5] == r and x[3] == "heavy"
        ]
        if heavy:
            rows[r][4] = "runall-members"
            rows[r][6] = f"auto: invokes {len(heavy)} heavy member(s)"
    for m in sorted(
        {mm for mm in (go_module(root, g) for g in gofiles) if mm is not None}
    ):
        # a *_test.go outside every module gives None and no row; the old `"?" + path` marker also dropped a real
        # module whose directory name starts with `?` (CON-030 round 3 class)
        if m in existing:
            rows[m] = existing[m]
        else:
            rows[m] = [
                m,
                "go",
                "entry",
                "default",
                "go-test",
                "-",
                "auto: Go module with *_test.go",
            ]
    return [rows[k] for k in sorted(rows)], probs


def read_manifest(path):
    if not os.path.isfile(path):
        raise Fatal(
            3, f"manifest missing: {path} (generate with --generate-manifest --write)"
        )
    rows, seen = [], set()
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        raise Fatal(3, f"manifest: {e}")
    for n, line in lines:
        if not line or line.startswith("#"):
            continue
        cols = line.split("\t")
        if len(cols) != 7:
            raise Fatal(3, f"manifest line {n}: want 7 TAB columns, got {len(cols)}")
        if cols[0] in seen:
            raise Fatal(3, f"manifest line {n}: duplicate path {cols[0]}")
        seen.add(cols[0])
        rows.append(cols)
    return rows


def census_line(rows):
    cls_counts = {}
    for r in rows:
        k = f"{r[1]}/{r[2]}"
        cls_counts[k] = cls_counts.get(k, 0) + 1
    return (
        "census: "
        + " ".join(f"{k}={cls_counts[k]}" for k in sorted(cls_counts))
        + f" total={len(rows)}"
    )


def guide_block(rows):
    return "census (generated by `bash scripts/run_full_suite.sh --sync-guide`; do not edit by hand): {}".format(
        census_line(rows)[len("census: ") :]
    )


# Default_Ignorable_Code_Point (Unicode DerivedCoreProperties.txt): the code points a renderer may show as nothing.
# The ranges are those of Perl's Unicode 15.0.0 tables (`\p{Default_Ignorable_Code_Point}`); the self-test compares
# this table with perl's when perl is installed. CON-030 round 7 (review r6 G3).
DEFAULT_IGNORABLE = (
    (0x00AD, 0x00AD),
    (0x034F, 0x034F),
    (0x061C, 0x061C),
    (0x115F, 0x1160),
    (0x17B4, 0x17B5),
    (0x180B, 0x180F),
    (0x200B, 0x200F),
    (0x202A, 0x202E),
    (0x2060, 0x206F),
    (0x3164, 0x3164),
    (0xFE00, 0xFE0F),
    (0xFEFF, 0xFEFF),
    (0xFFA0, 0xFFA0),
    (0xFFF0, 0xFFF8),
    (0x1BCA0, 0x1BCA3),
    (0x1D173, 0x1D17A),
    (0xE0000, 0xE0FFF),
)


def marker_ignorable(c):
    """True for a character the near-marker test removes: white space (str.isspace), a space separator (Zs), a format
    character (Cf), a Default_Ignorable_Code_Point, or U+FFFD (what gov_lines() reads a byte that is not UTF-8 as).
    One class, CON-030 round 7 (review r6 G3)."""
    o = ord(c)
    return (
        c.isspace()
        or c == "\ufffd"
        or unicodedata.category(c) in ("Cf", "Zs")
        or any(lo <= o <= hi for lo, hi in DEFAULT_IGNORABLE)
    )


def marker_norm(entry):
    """l with every marker_ignorable character removed, anywhere in the line: the text the near-marker test compares
    (CON-030 round 7, review r6 G3; round 6 removed only leading white space and Cf)."""
    return "".join(c for c in entry if not marker_ignorable(c))


GUIDE_MARK_NORM = (marker_norm(GUIDE_BEGIN), marker_norm(GUIDE_END))


def guide_parse(root):
    """Read the guide and find its census block. Returns (lines, begin, end, problem): lines from gov_lines() (None
    when there is no guide), begin and end the line numbers of the marker lines (None, None when the guide has no
    block), problem a string or None. GovLineError (a refused character) propagates to the caller. CON-030 round 5 (review r4 K1): a marker is a WHOLE line equal to GUIDE_BEGIN or
    GUIDE_END (after the CR of a CRLF line end), never a substring, so prose or code that quotes a marker is text, not
    a marker; the guide must hold exactly one begin line and, after it, exactly one end line. CON-030 round 7 (review
    r6 G3, the class of round 6's F3 rule): every marker_ignorable character (white space, Zs, Cf,
    Default_Ignorable_Code_Point, U+FFFD for a byte that is not UTF-8) is removed from the whole line, the markers
    are compared the same way, and a line whose remaining text STARTS with a marker but which is not exactly that
    marker is a NEAR-MARKER and is refused. So trailing text (`<!-- census:begin --> (generated)`), white space in or
    around the marker, and an invisible or ignorable character before, inside or after the marker cannot hide a
    block or make a marker look like text. A marker quoted inside other visible text (prose, a backticked
    `<!-- census:begin -->`, a line whose first visible character is another one, a marker in upper case or written
    with full-width characters) stays text, as K1 requires."""
    p = os.path.join(root, GUIDE_REL)
    if not os.path.isfile(p):
        return None, None, None, None
    lines = gov_lines(p)
    begins = [n for n, entry in lines if entry == GUIDE_BEGIN]
    ends = [n for n, entry in lines if entry == GUIDE_END]
    near = [
        n
        for n, entry in lines
        if entry not in (GUIDE_BEGIN, GUIDE_END)
        and marker_norm(entry).startswith(GUIDE_MARK_NORM)
    ]
    if near:
        return (
            lines,
            None,
            None,
            (
                f"{GUIDE_REL}: line(s) {near} start with a census marker but are not exactly one (white space, an "
                f"invisible or ignorable character, or text in or around it); a marker line must be exactly {GUIDE_BEGIN} or {GUIDE_END}, "
                "and a marker quoted in prose must sit inside other text (for example in backticks)"
            ),
        )
    if not begins and not ends:
        return lines, None, None, None
    if len(begins) != 1 or len(ends) != 1 or ends[0] < begins[0]:
        return (
            lines,
            None,
            None,
            (
                f"{GUIDE_REL}: the census block needs exactly one line {GUIDE_BEGIN} and, after it, exactly one line {GUIDE_END} "
                f"(begin line(s) {begins}, end line(s) {ends})"
            ),
        )
    return lines, begins[0], ends[0], None


def replace_lines(p, a, b, want):
    """Write file p with the lines strictly between line numbers a and b (1-based, as gov_lines() numbers them)
    replaced by want, atomically. Every other byte is copied unchanged: the file is split on b"\\n" exactly as
    gov_lines() splits it, so a CRLF line end or a byte that is not UTF-8 outside the block is kept (CON-030 round 5);
    a new line gets the CR of the begin-marker line when that line has one. The bytes are copied, never parsed. The
    file mode is kept (CON-030 round 6, review r5 F9); the caller refuses a symbolic link, so a link is never
    replaced by a regular file."""
    mode = stat.S_IMODE(os.lstat(p).st_mode)
    with (
        open(p, "rb") as fh
    ):  # io: not-gov (bytes copied unchanged around the block; the parse is gov_lines in guide_parse)
        raw = fh.read().split(b"\n")
    eol = b"\r" if raw[a - 1].endswith(b"\r") else b""
    data = b"\n".join(raw[:a] + [w.encode("utf-8") + eol for w in want] + raw[b - 1 :])
    tmp = p + f".tmp.{os.getpid()}"
    with open(tmp, "wb") as fh:  # io: write
        fh.write(data)
    os.chmod(tmp, mode)
    os.replace(tmp, p)


def guide_check(root, rows, fix=False):
    """None when the guide has no census block or it is current; else a problem string. With fix=True a stale block is
    rewritten (and None returned); every other problem is returned with fix=True too and nothing is written (review r4
    K2: the caller must never report a rewrite that did not happen)."""
    try:
        lines, a, b, prob = guide_parse(root)
    except GovLineError as e:
        return str(e)
    if prob:
        return prob
    if a is None:
        return None
    want = [guide_block(rows)]
    if [entry for n, entry in lines if a < n < b] == want:
        return None
    if fix:
        gp = os.path.join(root, GUIDE_REL)
        if os.path.islink(gp):
            return (
                f"{GUIDE_REL} is a symbolic link; --sync-guide does not rewrite through a link (it would replace the link "
                "with a regular file); the block is stale"
            )
        replace_lines(gp, a, b, want)
        return None
    return f"{GUIDE_REL}: census block is stale (run --sync-guide)"


def verify(root, rows):
    """Return a list of problems (empty = manifest matches census and every rule)."""
    scripts, gofiles, probs = census(root)
    probs = list(probs)
    ms = Models(root)
    by = {r[0]: r for r in rows}
    gomods = set()
    for g in gofiles:
        m = go_module(root, g)
        if m is None:
            probs.append(f"unclassifiable: {g} has no go.mod ancestor")
        else:
            gomods.add(m)
    want = set(scripts) | gomods
    for f in sorted(want - set(by)):
        probs.append(f"census file without manifest row: {f}")
    for f in sorted(set(by) - want):
        probs.append(f"stale manifest row (no such test file / module): {f}")
    for path, kind, cls, tier, runner, cover, note in rows:
        o = note.startswith("override:")
        if (
            kind not in KINDS
            or cls not in CLASSES
            or tier not in TIERS
            or runner not in RUNNERS
        ):
            probs.append(
                f"{path}: value outside closed set ({kind}/{cls}/{tier}/{runner})"
            )
            continue
        if path in scripts and kind != scripts[path]:
            probs.append(f"{path}: kind {kind} but the census says {scripts[path]}")
        b = os.path.basename(path)
        if kind in ("sh", "py") and path in scripts:
            # the own-unit header (run_all.sh skips such a test) and the entry class must agree both ways (review R2-2):
            # a header on a member would drop the test silently, an entry that claims it without the header would
            # run twice
            has_hdr = any(
                x.startswith("# fastcycle-own-unit: ") and len(x) > len("# fastcycle-own-unit: ")
                # host-limit: constant the own-unit header is read from the first 10 lines of a script, a text-format window, not a host limit
                for x in read_text(root, path).split("\n")[:10]
            )
            if has_hdr and cls != "entry":
                probs.append(
                    f"{path}: has a `# fastcycle-own-unit:` header (run_all.sh skips it) but is class {cls}, not entry: no unit would run it"
                )
            if cls == "entry" and not has_hdr and "fastcycle-own-unit" in note:
                probs.append(
                    f"{path}: the note claims an own unit but the file has no `# fastcycle-own-unit:` header"
                )
        if cls in ("fixture", "excluded"):
            if tier != "-" or runner != "-" or cover != "-":
                probs.append(f"{path}: {cls} rows take tier/runner/covered_by '-'")
            if cls == "fixture" and "/fixtures/" not in "/" + path and not o:
                probs.append(
                    f"{path}: fixture outside a fixtures/ dir needs an override: note"
                )
            if cls == "excluded":
                m = re.match(r"^(?:override:\s*)?reason:\s*([a-z]+):\s*(\S.*)$", note)
                if not m:
                    probs.append(
                        f"{path}: excluded row needs a `reason: <category>: <why>` note (got {note!r})"
                    )
                    continue
                if m.group(1) not in EXCL_CATS:
                    probs.append(
                        "{}: exclusion category {!r} is not one of {}".format(
                            path, m.group(1), "|".join(EXCL_CATS)
                        )
                    )
                    continue
                if (name_test(b) or GO_PATTERN.match(b)) and not o:
                    probs.append(
                        f"{path}: test-named file excluded without an `override:` note"
                    )
                s = (
                    re.match(r"^sourced by (\S+)$", m.group(2))
                    if m.group(1) == "helper"
                    else None
                )
                if m.group(1) == "helper" and not s:
                    probs.append(
                        f"{path}: helper exclusion must read `reason: helper: sourced by <path>`"
                    )
                if s:
                    src = s.group(1)
                    mm = (
                        ms.get(src)
                        if os.path.isfile(os.path.join(root, src))
                        else ShParseError("no such file")
                    )
                    if isinstance(mm, ShParseError) or path not in mm.sourced:
                        probs.append(
                            f"{path}: excluded as sourced by {src}, but the shell model of {src} does not source it"
                        )
            continue
        if tier == "-":
            probs.append(f"{path}: non-fixture row needs tier default|heavy")
        if HEAVY_NAME.search(b) and tier != "heavy" and not o:
            probs.append(
                f"{path}: heavy-looking name but tier {tier} (use heavy, or an override: note)"
            )
        if kind == "go":
            if not (cls == "entry" and runner == "go-test"):
                probs.append(f"{path}: go rows are entry/go-test")
        elif kind == "runall":
            if cls != "entry" or not runner.startswith("runall-"):
                probs.append(f"{path}: run_all rows are entry/runall-*")
        elif cls == "entry" and (
            runner not in KIND_RUNNERS.get(kind, ()) or cover != "-"
        ):
            probs.append(
                f"{path}: entry {kind} row has runner {runner} covered_by {cover}"
            )
        if cls == "member":
            if runner != "-":
                probs.append(f"{path}: member rows take runner '-'")
            c = by.get(cover)
            if c is None or c[2] not in ("entry", "member") or c[1] == "go":
                probs.append(
                    f"{path}: covered_by {cover} is not an entry/member shell row"
                )
                continue
            try:
                if path not in ms.inv(cover):
                    probs.append(
                        f"{path}: covered_by {cover} does not run it (no invocation in its executable code)"
                    )
            except ShParseError as e:
                probs.append(
                    f"{path}: covered_by {cover} cannot be modelled ({e}); fail closed"
                )
            if c[3] == "heavy" and tier != "heavy":
                probs.append(f"{path}: member of a heavy entry must be tier heavy")
    for path, kind, cls, tier, runner, cover, note in rows:
        if kind != "runall" or cls != "entry":
            continue
        members = [r for r in rows if r[2] == "member" and r[5] == path]
        heavy = [r for r in members if r[3] == "heavy"]
        if runner == "runall-whole" and heavy:
            probs.append(
                f"{path}: runall-whole covers heavy members {[os.path.basename(r[0]) for r in heavy]} (use runall-quick or runall-members)"
            )
        if runner == "runall-quick":
            if "--quick" not in read_text(root, path):
                probs.append(
                    f"{path}: runall-quick but the script never mentions --quick"
                )
            try:
                q = ms.inv(path, ["--quick"])
            except ShParseError as e:
                probs.append(
                    f"{path}: cannot be modelled with --quick ({e}); fail closed"
                )
                continue
            for r in heavy:
                if r[0] in q:
                    probs.append(
                        f"{path}: heavy member {r[0]} is still run by {path} --quick"
                    )
            for r in members:
                if r[3] == "default" and r[0] not in q:
                    probs.append(
                        f"{path}: default member {r[0]} is not run by {path} --quick"
                    )
    g = guide_check(root, rows)
    if g:
        probs.append(g)
    return probs


def excluded_rows(rows):
    return sorted((r[0], r[6]) for r in rows if r[2] == "excluded")


def excl_set_hash(ex):
    return hashlib.sha256("".join(f"{p_}\t{n}\n" for p_, n in ex).encode()).hexdigest()[
        :16
    ]


def acc_chain(prev, ts, who, seth, rows):
    return hashlib.sha256((f"{prev}|{ts}|{who}|{seth}|{rows}").encode()).hexdigest()[
        :16
    ]


ACC_RE = re.compile(
    r"^# accepted (\S+) accepted_by=(\S+)(?: \(([^)]*)\))?(?: item=(\S+))? set=([0-9a-f]{16}) rows=(\d+)(?: chain=([0-9a-f]{16}))?$"
)


def excl_item_problem(value):
    """'' when `value` is a well-formed tracked-item id, else why it is not (R-05)."""
    if not ITEM_RE.match(value):
        return f"tracked item id {value!r} is not of the form <KEY>-<number> (for example CON-118)"
    if value.split("-")[0] in ITEM_PLACEHOLDER:
        return f"tracked item id {value!r} is a placeholder, not a tracked item"
    return ""


def excl_reason_problem(value):
    """'' when `value` is a reason a reviewer can falsify, else why it is not (R-05)."""
    v = value.strip()
    if not v:
        return "the reason is empty"
    if v.lower() in REASON_PLACEHOLDER:
        return f"the reason {value!r} is a placeholder, not a reason a reviewer can falsify"
    return ""


def acc_problems(acc, adopted=None):
    """Integrity of the `# accepted` lines (O5), plus R-05's two refusals of an acceptance that authorises
    ITSELF: (a) the acceptance IN FORCE may carry no free-text parenthetical — the shape this file's own
    first line records, "accepted_by=<author> (pending independent review)", which past every check and
    said nothing; (b) an acceptance that grows the excluded set past the ADOPTED count must name the tracked
    item that justified the growth, because growth is the operation a reviewer has to be able to audit.
    Every chained line's chain= is recomputed from the line before it; once a chained line exists every
    later line must be chained (no downgrade)."""
    probs, prev, chained = [], CHAIN0, False
    for i, line in enumerate(acc):
        mm = ACC_RE.match(line)
        if not mm:
            probs.append(f"malformed acceptance line: {line[:120]!r}")
            continue
        ts, who, qual, item, seth, rows, ch = mm.groups()
        n = int(rows)
        grew = adopted is not None and n > adopted
        if qual is not None:
            if i == len(acc) - 1:
                probs.append(
                    "the acceptance in force carries a free-text qualifier, so it is not an acceptance by an "
                    f"identity: {line[:140]!r} (append an unqualified acceptance instead of annotating one)"
                )
            elif grew:
                probs.append(
                    "an acceptance that grows the excluded set past the adopted count carries a free-text "
                    f"qualifier instead of a review: {line[:140]!r}"
                )
        if grew and not item:
            probs.append(
                f"an acceptance line grows the excluded set past the adopted count {adopted} without naming "
                f"the tracked item that justified it (item=<id>): {line[:140]!r}"
            )
        if item is not None:
            ip = excl_item_problem(item)
            if ip:
                probs.append(f"acceptance line: {ip} ({line[:140]!r})")
        if ch is None:
            if chained:
                probs.append(
                    f"acceptance line without chain= after a chained line (edited by hand?): {line[:120]!r}"
                )
            prev = CHAIN0
            continue
        chained = True
        if ch != acc_chain(prev, ts, who, seth, rows):
            probs.append(
                f"acceptance chain broken at {line[:120]!r} (edited, reordered or deleted line?)"
            )
        prev = ch
    return probs


def last_acceptor(acc):
    mm = ACC_RE.match(acc[-1]) if acc else None
    return mm.group(2) if mm else None


def read_roster(root, path):
    """(set of operator ids, problem or None). The roster must exist, be tracked and equal HEAD (F6)."""
    if os.path.islink(path):
        return (
            set(),
            f"operator roster {path} is a symlink (its edits would leave no trace in git history)",
        )
    if not os.path.isfile(path):
        return (
            set(),
            f"no operator roster {path} (one `id<TAB>who` line per operator, committed)",
        )
    rel = os.path.relpath(path, root)
    t = subprocess.run(
        ["git", "-C", root, "ls-files", "--error-unmatch", "--", rel],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    d = subprocess.run(
        ["git", "-C", root, "diff", "--quiet", "HEAD", "--", rel],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    ids = set()
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        # review r3 H2: a NEL / LS / CR inside a committed `#` comment line hid an operator id that git shows as
        # part of the comment; such a roster names nobody (an acceptance by any id is refused, a run ends exit 11)
        return set(), f"operator roster {e}"
    for _n, line in lines:
        if not line.strip() or line.startswith("#"):
            continue
        i = line.split("\t", 1)[0].strip()
        if WHO_RE.match(i):
            ids.add(i)
    if t.returncode != 0 or d.returncode != 0:
        return (
            ids,
            f"operator roster {path} is not committed (untracked or differs from HEAD)",
        )
    return ids, None


def excl_unaccepted(root, lock_path, rows, roster_path):
    """'' when the excluded set is empty or its last acceptance names an operator of a committed roster;
    else the reason the exclusions are not operator-accepted (a run cannot end green, exit 11)."""
    if not excluded_rows(rows):
        return ""
    lk = read_excl_lock(lock_path)
    who = last_acceptor(lk[2]) if lk else None
    ids, prob = read_roster(root, roster_path)
    if prob:
        return f"excluded set last accepted by {who!r}, but {prob}"
    if who not in ids:
        return f"excluded set last accepted by {who!r}, who is not on the operator roster {roster_path}"
    return ""


def read_excl_lock(path):
    """(body {path: note_hash}, last accepted set hash or None, accepted lines) or None when absent."""
    if not os.path.isfile(path):
        return None
    body, last, acc = {}, None, []
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        raise Fatal(3, f"excluded lock: {e}")
    for _n, line in lines:
        if line.startswith("# accepted "):
            acc.append(line)
            mm = re.search(r"\bset=([0-9a-f]{16})\b", line)
            last = mm.group(1) if mm else None
        elif line and not line.startswith("#"):
            c = line.split("\t")
            if len(c) == 2:
                body[c[0]] = c[1]
            else:
                body["\0malformed"] = line
    return body, last, acc


def read_excl_ratchet(path):
    """(ceiling, adopted_rows, problem or None) — R-05's monotone-decreasing ratchet declaration.

    `ceiling` is the most `excluded` rows the manifest may carry; it may only fall (lowering it is the
    intended direction, raising it is an explicit reviewed commit, never a silent bump to make room).
    `adopted_rows` is the FIXED historical count at which the ratchet was adopted: acceptance lines whose
    rows= does not exceed it are pre-ratchet history and are read as such, and it is never edited."""
    if not os.path.isfile(path):
        return (
            None,
            None,
            (
                f"{EXCL_RATCHET} is absent: the excluded set has no monotone-decreasing ceiling to hold it, so a row "
                "removed from the run would cost nothing; declare `ceiling=<n>` and `adopted_rows=<n>` (R-05)"
            ),
        )
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        return None, None, f"excluded-set ratchet: {e}"
    vals, prob = {}, ""
    for n, line in lines:
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        k, _eq, v = s.partition("=")
        k, v = k.strip(), v.strip()
        if k not in ("ceiling", "adopted_rows"):
            prob = f"{path}:{n} — only `ceiling=<n>` and `adopted_rows=<n>` lines are read (got {s[:80]!r})"
            break
        if not re.match(r"^[0-9]{1,9}$", v):
            prob = f"{path}:{n} — {k} must be a bare non-negative integer (got {v!r})"
            break
        if k in vals:
            prob = f"{path}:{n} — {k} is declared twice"
            break
        vals[k] = int(v)
    if prob:
        return None, None, prob
    if "ceiling" not in vals or "adopted_rows" not in vals:
        return (
            None,
            None,
            (
                f"{path} must declare both `ceiling=<n>` and `adopted_rows=<n>` (found {sorted(vals)}); a half-declared "
                "ratchet is never read as a complete one"
            ),
        )
    return vals["ceiling"], vals["adopted_rows"], None


def read_excl_items(path):
    """({path: (item, reason)}, problems) — the justification of every excluded row added after adoption.

    Columns: path TAB tracked-item-id TAB reason. An absent file justifies nothing (the rows added after
    adoption then fail one by one, naming it); a malformed, duplicated, placeholder or stale row fails."""
    if not os.path.isfile(path):
        return {}, []
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        return {}, [f"excluded-set justification ledger: {e}"]
    out, probs = {}, []
    for n, line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        c = [x.strip() for x in line.split("\t")]
        if len(c) != 3:
            probs.append(
                f"{path}:{n} — a justification row needs 3 TAB fields (path, tracked item id, reason), got {len(c)}"
            )
            continue
        p_, item, reason = c
        if not p_:
            probs.append(f"{path}:{n} — the path column is empty")
            continue
        if p_ in out:
            probs.append(f"{path}:{n} — {p_} is justified twice")
            continue
        bad = excl_item_problem(item) or excl_reason_problem(reason)
        if bad:
            probs.append(f"{path}:{n} — {bad}")
            continue
        out[p_] = (item, reason)
    return out, probs


def excl_check(lock_path, rows):
    """Problems between the manifest's excluded rows and the reviewed lock (P4), plus R-05's three refusals:
    the set may not exceed its checked-in ceiling, every row added since the accepted review needs its own
    tracked item and falsifiable reason, and the acceptance in force may not be a qualified note about itself."""
    ex = excluded_rows(rows)
    probs = []
    cfg = os.path.dirname(lock_path)
    ceiling = adopted = None
    if ex:
        ceiling, adopted, rprob = read_excl_ratchet(os.path.join(cfg, EXCL_RATCHET))
        if rprob:
            probs.append(rprob)
        elif len(ex) > ceiling:
            probs.append(
                f"excluded-set ratchet violated — {len(ex)} row(s) exceed the checked-in ceiling {ceiling} in "
                f"{EXCL_RATCHET}: the excluded set may only shrink. Removing a unit from the run needs a reviewed "
                f"commit that raises the ceiling AND a justification row (tracked item + reason) for each added "
                f"path in {EXCL_ITEMS}; it is never a side effect of an acceptance"
            )
    lk = read_excl_lock(lock_path)
    if lk is None:
        if ex:
            return [
                f"excluded set ({len(ex)} row(s)) is not accepted: {lock_path} is absent; review the rows and run --verify-manifest --accept-excluded-change <reviewer>"
            ]
        return []
    body, last, acc = lk
    if os.path.islink(lock_path):
        return [
            f"{lock_path} is a symlink (its edits would leave no trace in git history); commit it as a regular file"
        ]
    want = {p_: hashlib.sha256(n.encode()).hexdigest()[:16] for p_, n in ex}
    # ACCUMULATE, never rebind: this was `probs = [...]`, which silently DISCARDED the R-05 refusals appended
    # above (an absent ratchet baseline, a half-declared one, a set over its ceiling) and made --verify-manifest
    # -- the pre-build gate -- answer MANIFEST-OK rc 0 exactly when its own ratchet input was missing. A gate that
    # passes when its input is absent is a fail-open inversion of section 11.4.252, and the missing file is the
    # state an accident produces.
    probs += [f"{lock_path}: {x}" for x in acc_problems(acc, adopted)]
    if last is None or last != excl_set_hash(sorted((p_, h) for p_, h in body.items())):
        probs.append(
            f"{lock_path}: body does not match its last `# accepted ... set=` line (edited by hand?)"
        )
    added = sorted(set(want) - set(body))
    removed = sorted(set(body) - set(want))
    changed = sorted(p_ for p_ in set(want) & set(body) if want[p_] != body[p_])
    if added or removed or changed:
        probs.append(
            f"excluded set differs from the accepted lock {lock_path} (added {added}, removed {removed}, note changed {changed}); review and "
            "run --verify-manifest --accept-excluded-change <reviewer>"
        )
    # R-05: a row ADDED since the accepted review is not covered by that review, so it carries its own
    # justification — a tracked item and a reason a reviewer can falsify. A justification whose path is no
    # longer excluded is stale and fails too, so the ledger can only shrink.
    just, jprobs = read_excl_items(os.path.join(cfg, EXCL_ITEMS))
    probs += jprobs
    for p_ in added:
        if p_ not in just:
            probs.append(
                f"excluded row {p_} was added since the accepted review of {lock_path} and has no justification row "
                f"in {EXCL_ITEMS}: give it a tracked item id and a reason a reviewer can falsify, then accept the set"
            )
    for p_ in sorted(set(just) - set(want)):
        probs.append(
            f"{EXCL_ITEMS}: {p_} is justified but is not an excluded row (stale row — delete it, so the ledger can "
            "only shrink)"
        )
    return probs


def excl_r05_admit(cfg, body, who, item, old):
    """Raise Fatal(3) when an acceptance would LAUNDER growth (R-05). Every brake is checked BEFORE the lock is
    written, so a refused acceptance leaves the reviewed set exactly as it was: the ceiling, the tracked item a
    growth acceptance must name, and a justification row for every path added since the accepted review."""
    if not body:
        return
    n = len(body)
    ceiling, adopted, rprob = read_excl_ratchet(os.path.join(cfg, EXCL_RATCHET))
    if rprob:
        raise Fatal(3, f"--accept-excluded-change {who!r} refused: {rprob}")
    if n > ceiling:
        raise Fatal(
            3,
            f"--accept-excluded-change {who!r} refused: the set has {n} excluded row(s) and the ceiling in "
            f"{EXCL_RATCHET} is {ceiling}; raise the ceiling in a reviewed commit first (the ratchet may only "
            "shrink on its own)",
        )
    if n > adopted and not item:
        raise Fatal(
            3,
            f"--accept-excluded-change {who!r} refused: the set grows past the adopted count {adopted} (now {n}), "
            "so the acceptance must name the tracked item that justified the growth: --accept-excluded-item <id>",
        )
    just, jprobs = read_excl_items(os.path.join(cfg, EXCL_ITEMS))
    if jprobs:
        raise Fatal(3, f"--accept-excluded-change {who!r} refused: {'; '.join(jprobs)}")
    if old is None:
        return
    missing = [p_ for p_, _h in body if p_ not in old[0] and p_ not in just]
    if missing:
        raise Fatal(
            3,
            f"--accept-excluded-change {who!r} refused: added row(s) with no justification row in {EXCL_ITEMS}: "
            f"{missing} — give each a tracked item id and a reason a reviewer can falsify",
        )


def excl_accept(root, lock_path, rows, who, roster_path, item=None):
    ids, prob = read_roster(root, roster_path)
    if prob or who not in ids:
        raise Fatal(
            3,
            "--accept-excluded-change {!r} refused: {}".format(
                who, prob or f"{who!r} is not an operator id in {roster_path}"
            ),
        )
    if item is not None:
        ip = excl_item_problem(item)
        if ip:
            raise Fatal(3, f"--accept-excluded-item {item!r} refused: {ip}")
    if os.path.islink(lock_path):
        # CON-235: fail closed; never replace a symlinked lock (dangling or not) or write through it.
        raise Fatal(
            3,
            f"--accept-excluded-change {who!r} refused: {lock_path} is a symlink (its edits would leave no trace in git "
            "history); commit it as a regular file, then accept",
        )
    ex = excluded_rows(rows)
    body = sorted((p_, hashlib.sha256(n.encode()).hexdigest()[:16]) for p_, n in ex)
    old = read_excl_lock(lock_path)
    acc = old[2] if old else []
    if acc_problems(acc):
        raise Fatal(
            3,
            f"--accept-excluded-change refused: the acceptance lines of {lock_path} are not intact",
        )
    # R-05: an acceptance may not LAUNDER a grown set (ceiling, tracked item, justification rows).
    excl_r05_admit(os.path.dirname(lock_path), body, who, item, old)
    prev = CHAIN0
    mm = ACC_RE.match(acc[-1]) if acc else None
    if mm and mm.group(7):
        prev = mm.group(7)
    ts, seth = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), excl_set_hash(body)
    named = f" item={item}" if item else ""
    acc.append(
        f"# accepted {ts} accepted_by={who}{named} set={seth} rows={len(body)} chain={acc_chain(prev, ts, who, seth, len(body))}"
    )
    tmp = lock_path + f".tmp.{os.getpid()}"
    with open(tmp, "w") as fh:  # io: write
        fh.write(
            f"# {EXCL_LOCK} -- reviewed set of excluded rows of the full-suite manifest (path TAB sha256-16 of the note).\n"
            "# --verify-manifest refuses any difference; a reviewer accepts a change with\n"
            "# --verify-manifest --accept-excluded-change <reviewer>, which appends one `# accepted` line.\n"
        )
        fh.writelines(line + "\n" for line in acc)
        fh.writelines(f"{p_}\t{h}\n" for p_, h in body)
    os.replace(tmp, lock_path)


_HEX = frozenset("0123456789abcdef")


def known_sub_paths(root):
    """Every submodule path `git submodule status --recursive` can print, from the machine format `git ls-files -s -z`
    (NUL-separated, never quoted): the gitlinks of the root and, recursively, of every submodule whose working tree
    holds a `.git` (only those can be recursed into; without that check `git -C <empty dir>` would read the parent).
    Nested paths are `<parent>/<path>`, as git prints them. A failing `ls-files` contributes nothing, so its lines do
    not match and become gaps (fail closed). CON-030 round 2: the paths come from here, never from the status text."""
    out_, todo = set(), [""]
    while todo:
        rel = todo.pop()
        p = subprocess.run(
            [
                "git",
                "-C",
                os.path.join(root, rel) if rel else root,
                "ls-files",
                "-s",
                "-z",
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        if p.returncode != 0:
            continue
        for rec in os.fsdecode(p.stdout).split("\0"):
            meta, tab, path = rec.partition("\t")
            if not tab or not meta.startswith("160000 "):
                continue
            full = rel + "/" + path if rel else path
            if full not in out_:
                out_.add(full)
                if os.path.lexists(os.path.join(root, full, ".git")):
                    todo.append(full)
    return out_


def status_lines(stdout):
    """The lines of `git submodule status` output, split on "\\n" only (review r1 F2: str.splitlines() also splits on
    CR, FF, VT, FS, GS, RS, NEL, LS and PS, which git allows in a path). Empty lines are dropped."""
    return [entry for entry in os.fsdecode(stdout).split("\n") if entry]


def parse_sub_status(line, known):
    """(flag, sha, path) of one `git submodule status` line, or None. The line is `<flag><sha> <path>[ (<describe>)]`
    with the path printed raw (not quoted), so the path is never cut out of the text (CON-030): it must be one of
    `known` (known_sub_paths(), a machine format). The sha is exactly 40 or 64 lowercase hex digits followed by a
    space. The rest of the line must equal a known path, or, on a ` ` or `+` line only, a known path followed by
    ` (<describe>)` where the describe is non-empty and has no space (git prints a describe only on those two flags,
    and a ref name or an abbreviated sha cannot contain a space; it may contain `(` and `)`, review r1 F1). Only the
    last ` (` can start such a describe. Zero candidates (unknown path, malformed line, a fragment of a path that
    contains a newline) or more than one (the rest reads both as a path and as a path plus a describe, for
    example `x (y)` with both `x` and `x (y)` known) give None, which topology() turns into a gap (fail closed);
    nothing is guessed."""
    flag, cands = line[:1], set()
    for w in (40, 64):
        sha = line[1 : 1 + w]
        if len(sha) != w or line[1 + w : 2 + w] != " " or not _HEX.issuperset(sha):
            continue
        rest = line[2 + w :]
        if rest in known:
            cands.add((flag, sha, rest))
        i = rest.rfind(" (")
        if flag in (" ", "+") and i >= 0 and rest.endswith(")"):
            d = rest[i + 2 : -1]
            if d and " " not in d and rest[:i] in known:
                cands.add((flag, sha, rest[:i]))
    return cands.pop() if len(cands) == 1 else None


def topology(root):
    """(layout, n_submodules, gaps) of the checkout (P7). gaps: uninitialised (`-`), conflicted (`U`) and
    drifted (`+`: checked out at another commit than the superproject records) submodules, submodules whose
    recorded commit is absent from their object store, and a failing `git submodule status` (fail closed)."""
    sup = (
        subprocess.run(
            ["git", "-C", root, "rev-parse", "--show-superproject-working-tree"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        .stdout.decode(errors="replace")
        .strip()
    )
    layout = f"consumer (inside {sup})" if sup else "standalone"
    p = subprocess.run(
        ["git", "-C", root, "submodule", "status", "--recursive"],
        capture_output=True,
        check=False,
    )
    gaps, n, known, seen = [], 0, known_sub_paths(root), set()
    for path in sorted(x for x in known if "\n" in x):
        # git prints such a path across lines, so its own status cannot be read, and its fragments may each equal a
        # known path (review r2 G2, fixture nlD): a gap always, whatever the fragments parse as (fail closed)
        gaps.append(
            f"submodule path contains a newline (git prints it across lines; its status cannot be read): {path!r}"
        )
    for line in status_lines(p.stdout):
        n += 1
        parsed = parse_sub_status(line, known)
        if parsed is None:
            gaps.append(
                "unparseable git submodule status line (not <flag><sha> <one known submodule path>"
                f"[ (<describe>)]): {line!r}"
            )
            continue
        flag, sha, path = parsed
        if path in seen:
            gaps.append(
                f"submodule {shown(path)} is named by more than one status line"
            )
            continue
        seen.add(path)
        if flag == "-":
            gaps.append(f"uninitialised submodule: {shown(path)}")
            continue
        if flag == "U":
            gaps.append(f"submodule with merge conflicts: {shown(path)}")
            continue
        if flag == "+":
            gaps.append(
                f"drifted submodule: {shown(path)} is checked out at {sha[:12]}, not the recorded commit"
            )
            continue
        if flag != " ":
            gaps.append(f"submodule {shown(path)}: unknown status flag {flag!r}")
            continue
        q = subprocess.run(
            [
                "git",
                "-C",
                os.path.join(root, path),
                "cat-file",
                "-e",
                sha + "^{commit}",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        if q.returncode != 0:
            gaps.append(
                f"submodule {shown(path)}: recorded commit {sha[:12]} is not in its object store"
            )
    if p.returncode != 0:
        msg = (
            p.stderr.decode(errors="replace").strip().splitlines()
        )  # io: not-gov (git stderr)
        gaps.append(
            f"git submodule status failed (rc {p.returncode}): {msg[-1] if msg else ''}"
        )
    return layout, n, gaps


def ignored_digest(root):
    """`<count>:<sha256 16 hex>` over the ignored files the tree hash covers (relative name + content identity),
    or None when git cannot list them. CON-024: an ignored file can SHADOW a committed module and so change the
    code that runs while `git status` stays clean, so a digest of those files belongs in the identity of the code
    that ran. The set and the exclusions are the tree hash's (IGNORED_NOT_HASHED), so the two can never disagree
    about which ignored file was planted."""
    p = subprocess.run(
        ["git", "-C", root, "ls-files", "-o", "-i", "--exclude-standard", "-z"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if p.returncode != 0:
        return None
    h, n = hashlib.sha256(), 0
    for f in sorted(x for x in p.stdout.split(b"\0") if x):
        if any(rx.search(os.fsdecode(f)) for rx in IGNORED_NOT_HASHED):
            continue
        n += 1
        hrec(h, b"I", f)
        hrec(h, b"D", file_digest(os.path.join(os.fsencode(root), f)))
    return f"{n}:{h.hexdigest()[:16]}"


def ident_core(ident):
    """The identity without its trailing `ign=` field: the fields that describe a DIFFERENCE from HEAD (head,
    subs, dirty). The end-of-run comparison uses this, never the whole identity: a unit that writes an ignored
    file (a build cache, a coverage file) changes ign= but is not a change of the code under test, and aborting a
    run for it would turn a tolerated write into a hard FAIL. CON-024."""
    return ident.split(" ign=")[0]


def tree_ident(root):
    """Identity of the code that is about to run (F1, review r4): HEAD, the commits the submodules are
    actually checked out at, whether anything differs from them, and the ignored files. Returns (ident string,
    dirty paths). dirty = `git status --porcelain` of the root (untracked files, modified or drifted submodules
    included) plus the same inside every submodule (recursive). Ignored files are not counted as dirty and cannot
    be: they are not a difference from HEAD. They ARE named in the identity as `ign=<count>:<hash>` (CON-024: a
    planted ignored file can shadow a committed module and change the code that runs while the tree reads clean).
    Any git failure here reads as dirty=unknown / ign=unknown (fail closed)."""
    head = subprocess.run(
        ["git", "-C", root, "rev-parse", "HEAD"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    head_s = (
        head.stdout.decode(errors="replace").strip()
        if head.returncode == 0
        else "nogit"
    )
    sub = subprocess.run(
        ["git", "-C", root, "submodule", "status", "--recursive"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    subs = (
        hashlib.sha256(
            b"\n".join(
                sorted(
                    entry.strip().encode()
                    for entry in sub.stdout.decode(
                        errors="replace"
                    ).splitlines()  # io: not-gov (git submodule output)
                    if entry.strip()
                )
            )
        ).hexdigest()[:16]
        if sub.returncode == 0
        else "unknown"
    )
    st = subprocess.run(
        [
            "git",
            "-C",
            root,
            "status",
            "--porcelain=v1",
            "--untracked-files=all",
            "--ignore-submodules=none",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    fe = subprocess.run(
        [
            "git",
            "-C",
            root,
            "submodule",
            "foreach",
            "--recursive",
            "--quiet",
            # ONE argv entry (CON-652): `git submodule foreach` takes a SINGLE command
            # string. Two entries become that shell's positional parameters, git fails with
            # rc 128 and every checkout holding an initialised submodule reads dirty=unknown.
            # Explicit `+`, never two list elements.
            (
                "o=$(git status --porcelain=v1 --untracked-files=all --ignore-submodules=none) || exit 1; "
                + '[ -z "$o" ] || printf "%s\\n" "$o" | sed "s|^|$displaypath: |"'
            ),
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    dirty = [
        entry
        for entry in st.stdout.decode(errors="replace").splitlines()
        if entry.strip()
    ]  # io: not-gov (git status output)
    dirty += [
        "(in submodule) " + entry
        for entry in fe.stdout.decode(errors="replace").splitlines()
        if entry.strip()
    ]  # io: not-gov (git status output)
    if st.returncode != 0 or fe.returncode != 0 or head.returncode != 0:
        dirty.append(
            f"git status failed (rc {st.returncode} / {fe.returncode}): the tree state is unknown"
        )
        dh = "unknown"
    elif dirty:
        h = hashlib.sha256("\n".join(dirty).encode())
        h.update(
            git(
                root,
                "diff",
                "HEAD",
                "--binary",
                "--no-ext-diff",
                "--no-color",
                binary=True,
                check=False,
            )
        )
        dh = h.hexdigest()[:16]
    else:
        dh = "clean"
    ign = ignored_digest(root) if st.returncode == 0 else None
    return (
        f"head={head_s[:12]} subs={subs} dirty={dh} ign={ign if ign is not None else 'unknown'}",
        dirty,
    )


def sub_paths(root):
    """Paths of the initialised submodules (recursive), from `git submodule status --recursive`."""
    p = subprocess.run(
        ["git", "-C", root, "submodule", "status", "--recursive"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    out_, known = [], known_sub_paths(root)
    for line in status_lines(p.stdout):
        parsed = parse_sub_status(line, known)
        if parsed is not None and parsed[0] != "-" and parsed[2] not in out_:
            out_.append(parsed[2])
    return out_


QuickIdent = collections.namedtuple("QuickIdent", "heads status gen")
QuickIdent.__doc__ = """In-memory quick identity (never written, never parsed back). heads: a tuple of (path, value)
pairs in the order quick_ident() was given, the root first with path None (a path is always a str, so the root can
never be confused with a submodule); status: the root status hash. A value is the hex string git printed, or None
when git failed (None is not a str, so no value git prints can read as unknown). CON-030 round 3 (review r2 G3,
section 11.4.276(E)(3)): this replaces the flat `<path>=<value>` text, whose `status` key and `.`/`?` markers a
submodule path could collide with. gen (WIT-C02, merged in CON-030 round 5): the fingerprint of the generated
command sets (gen_fingerprint), or None when an entry could not be read."""


def quick_ident(root, subs):
    """R5-1 (review r5): cheap identity checked before every unit and at the end -- HEAD of the root and
    of every initialised submodule, and the sha256 of the root `git status --porcelain -z` (tracked,
    untracked and submodule changes). A git failure gives None, which never equals a start value and makes
    ident_unknown() true. Returns a QuickIdent (structured, no in-band keys or sentinels)."""
    heads = []
    for rel in [None] + list(subs):
        q = subprocess.run(
            [
                "git",
                "-C",
                os.path.join(root, rel) if rel is not None else root,
                "rev-parse",
                "HEAD",
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        heads.append(
            (rel, os.fsdecode(q.stdout).strip() if q.returncode == 0 else None)
        )
    st = subprocess.run(
        [
            "git",
            "-C",
            root,
            "status",
            "--porcelain=v1",
            "-z",
            "--untracked-files=all",
            "--ignore-submodules=none",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    status = hashlib.sha256(st.stdout).hexdigest()[:16] if st.returncode == 0 else None
    return QuickIdent(tuple(heads), status, gen_fingerprint(root))


def ident_unknown(q):
    """True when any value of the quick identity is None (a git failure, or an unreadable entry of the generated
    sets), whatever the submodule is called."""
    if q.gen is None:
        return True
    return q.status is None or any(v is None for _p, v in q.heads)


def ident_label(field):
    """Report label of one identity field: ("head", None) root HEAD, ("head", path) a submodule (the path in repr(),
    so a CR, a TAB, a quote, `=`, `?` or non-UTF-8 bytes are shown exactly and never read as a separator),
    ("status",) the root status, ("gen",) the fingerprint of the generated sets. The four shapes cannot produce the
    same label."""
    if field[0] == "status":
        return "root status"
    if field[0] == "gen":
        return "generated sets"
    return "root HEAD" if field[1] is None else f"submodule {field[1]!r}"


# WIT-C02 (ownership wave 2 review r2, F5): the tracked generated command sets that installer and generator
# tests must never rewrite in the real tree. `git status` cannot see an identical-content rewrite, so the
# fingerprint covers inode, mtime and size of every entry (directories included) plus the content hash.
GENERATED_SETS = (
    "plugins/helix/commands",
    "plugins/helix/README.md",
    "actions/generated",
)


def gen_fingerprint(root):
    """sha256 (16 hex) over (path, type, inode, mtime_ns, size, content sha256 or link target) of every entry of the
    generated sets under the root and under a vendored constitution/. An absent set is recorded as absent; an
    unreadable entry gives None (fail closed: None never equals a start value and makes ident_unknown() true).
    CON-030 round 5 (review r4 K5): every field is a length-framed record (hrec), names and link targets are fed as
    the bytes the file system holds (os.fsencode, so a non-UTF-8 name neither raises nor collides), and unknown is
    None instead of the in-band "?"."""
    h = hashlib.sha256()
    for pre in ("", "constitution"):
        for rel in GENERATED_SETS:
            top = os.path.join(root, pre, rel)
            if not os.path.lexists(top):
                hrec(h, b"absent", os.fsencode(os.path.join(pre, rel)))
                continue
            todo = [top]
            while todo:  # RULE:C02-gen-walk
                p = todo.pop()
                try:
                    st = os.lstat(p)
                    kind = (
                        b"d"
                        if stat.S_ISDIR(st.st_mode)
                        else (b"l" if stat.S_ISLNK(st.st_mode) else b"f")
                    )
                    dig = b""
                    if kind == b"f":
                        with open(p, "rb") as fh:  # io: not-gov
                            dig = hashlib.sha256(fh.read()).hexdigest().encode()
                    elif kind == b"l":
                        dig = os.fsencode(os.readlink(p))
                    else:
                        todo.extend(
                            os.path.join(p, n)
                            for n in sorted(os.listdir(p), reverse=True)
                        )
                except OSError:
                    return None
                hrec(
                    h, b"p", os.fsencode(os.path.relpath(p, root))
                )  # RULE:C02-gen-stat
                hrec(h, b"k", kind)
                hrec(h, b"i", b"%d" % st.st_ino)
                hrec(h, b"m", b"%d" % st.st_mtime_ns)
                hrec(h, b"s", b"%d" % st.st_size)
                hrec(h, b"c", dig)
    return h.hexdigest()[:16]


def ident_diff(a, b):
    """The fields of two quick identities that differ, or that are unknown (None) in b, compared by position (both
    identities are built from the same submodule list); unknown is shown as `?`."""
    fa = [(("head", p), v) for p, v in a.heads] + [
        (("status",), a.status),
        (("gen",), a.gen),
    ]
    fb = [(("head", p), v) for p, v in b.heads] + [
        (("status",), b.status),
        (("gen",), b.gen),
    ]
    if [k for k, _v in fa] != [k for k, _v in fb]:
        return f"the two identities list different fields ({len(fa)} / {len(fb)})"

    def show(v):
        return "?" if v is None else v[:12]

    return ", ".join(
        f"{ident_label(k)} {show(va)} -> {show(vb)}"
        # strict=True: the guard immediately above already refused the case where the
        # two field lists differ, and the join pairs field k of one identity with
        # field k of the other; a truncated `zip` would quietly OMIT a changed field
        # from the diff, i.e. report two different builds as identical.
        for (k, va), (_k, vb) in zip(fa, fb, strict=True)
        if va != vb or vb is None
    )


def discarded_members(root, rows, heavy_mode):
    """Member rows whose covering script throws their exit status away (P5): they are also run alone."""
    by = {r[0]: r for r in rows}
    ms = Models(root)
    out_ = set()
    for r in rows:
        if r[2] != "member":
            continue
        c = by.get(r[5])
        if c is None:
            continue
        if c[4] == "runall-members" and not heavy_mode:
            continue  # members already run alone in this mode
        args = ["--quick"] if c[4] == "runall-quick" and not heavy_mode else []
        m = ms.get(r[5], args)
        if isinstance(m, ShParseError) or r[0] in m.discarded:
            out_.add(r[0])
    return out_


def write_manifest(path, rows):
    tmp = path + f".tmp.{os.getpid()}"
    with open(tmp, "w") as fh:  # io: write
        fh.write(MANIFEST_HEADER)
        fh.writelines("\t".join(c.replace("\t", " ") for c in r) + "\n" for r in rows)
    os.replace(tmp, path)


# ----------------------------------------------------------------------------- plan
# Default slice of heavy gate-mutation units; --rotate-heavy overrides it. The name is DELIBERATELY not
# `rotate_heavy`: a module-level binding of that name plus a `rotate_heavy = int(val())` in main() made every
# non-heavy run die with `UnboundLocalError: cannot access local variable 'rotate_heavy'` -- the assignment
# turned the name local for the WHOLE function, so the default branch read it before it was ever set. Parsing
# proves syntax, never that a name resolves at run time; this default is read only through DEFAULT_ROTATE_HEAVY.
DEFAULT_ROTATE_HEAVY = 20


def _mutation_cursor_path():
    """Cursor path, resolved LAZILY and OUTSIDE the repository.

    Two defects came from an earlier version of this function:

      1. `ROOT` is not in scope at module import time here -- a module-level
         `MUTATION_CURSOR = os.path.join(ROOT, ...)` raised NameError on import while `ast.parse`
         was perfectly happy. Parsing proves syntax; it never proves a name resolves.

      2. Worse, resolving it INSIDE the repo made the runner DIRTY THE TREE IT WAS JUDGING. The
         cursor write happens before the tree snapshot, untracked counts as dirty, and the runner
         then reports RESULT: PARTIAL-DIRTY-TREE (exit 10) -- so a clean run could never be a valid
         §11.4.40 full retest, the exact opposite of the point. It also perturbed the resume key,
         because untracked content is hashed into the tree state, so resume never matched.

    The cursor therefore lives under the user cache, keyed by the repo path so two checkouts do not
    share a rotation position.
    """
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(
        os.path.expanduser("~"), ".cache"
    )
    root = globals().get("ROOT") or os.getcwd()
    key = hashlib.sha256(os.path.abspath(root).encode("utf-8")).hexdigest()[:16]
    return os.path.join(base, "helix", "full_suite", f"mutation_cursor-{key}.json")


def apply_heavy_rotation(units, n, cursor_path=None):
    """Enable the next `n` heavy gate-mutation units in a persistent rotation.

    WHY (R-01, measured 2026-12-07): 358 of 360 `*_mutation_test.sh` rows are tier `heavy`, and the
    default run skips every `heavy` row, so the 1.1 paired-mutation discipline -- the thing that stops
    a gate from being a bluff -- was exercised for roughly ONE gate per run out of 353. A discipline
    that runs 0.3% of the time is not a discipline.

    Running all 353 by default is not affordable (about 80 s each, about 8 h). So the default run takes
    a BOUNDED SLICE that ADVANCES every run; over ceil(353/n) runs every mutation proof is exercised.
    That is standing detection pressure (11.4.226(G)) made mechanical, not a permanent exemption.

    Returns (enabled_ids, cursor_after, pool_size).
    """
    import json as _json

    cand = sorted(
        (
            u
            for u in units
            if not u["run"]
            and u["path"].endswith("_mutation_test.sh")
            and u["tier"] == "heavy"
        ),
        key=lambda u: u["path"],
    )
    pool = len(cand)
    if pool == 0 or n <= 0:
        return [], 0, pool
    path = cursor_path or _mutation_cursor_path()
    start = 0
    try:
        with open(path) as fh:  # io: not-gov (the heavy-rotation cursor, engine state)
            start = int(_json.load(fh).get("cursor", 0)) % pool
    except (OSError, ValueError, _json.JSONDecodeError):
        start = 0
    picked = [cand[(start + i) % pool] for i in range(min(n, pool))]
    for u in picked:
        u["run"] = True
        u["why"] = "heavy-rotation"
    nxt = (start + len(picked)) % pool
    try:
        d = os.path.dirname(path)
        if d:
            os.makedirs(d, exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w") as fh:  # io: write (the heavy-rotation cursor, engine state)
            _json.dump({"cursor": nxt, "pool": pool}, fh, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)
    except OSError as exc:
        out(
            f"NOTE: heavy-rotation cursor not persisted ({exc}); rotation restarts at 0"
        )
    return [u["id"] for u in picked], nxt, pool


# host-limit: constant the digit pattern of the shard-count line format; a text grammar, not a host limit
SHARDS_LINE = re.compile(r"^# fastcycle-shards: ([1-9][0-9]?)$")


def shard_count(root, path):
    """How many shard units a heavy run starts for the run_all.sh `path`: the N of its `# fastcycle-shards: N` line
    (first 60 lines; N 2..99), else 0 = one unit. A line that starts `# fastcycle-shards` but does not match, a
    second such line, or N = 1 is a Fatal 3: a shard count that silently fails to apply would put the whole
    aggregate back on one timer, which is the failure sharding exists to prevent."""
    try:
        with open(os.path.join(root, path)) as fh:  # io: not-gov (a run_all script's own shard-count line)
            # host-limit: constant the shard-count line is read from the first 60 lines of the script, a text-format window, not a host limit
            head = [next(fh, "") for _ in range(60)]
    except OSError:
        return 0
    hits = [x.rstrip("\n") for x in head if x.startswith("# fastcycle-shards")]
    if not hits:
        return 0
    m = SHARDS_LINE.match(hits[0])
    if len(hits) != 1 or not m or int(m.group(1)) < 2:
        # host-limit: constant exit code 3 and the quoted text of a refusal message, not host limits
        raise Fatal(3, f"{path}: malformed or repeated `# fastcycle-shards: N` line (want one, N 2..99): {hits[:2]}")
    return int(m.group(1))


def plan(rows, heavy_mode, alone=()):
    """Units: list of dicts {id, path, runner, args, tier, run (bool), why}. `alone`: member paths whose cover
    discards their status (P5); each is also planned as its own unit."""
    by = {r[0]: r for r in rows}
    units = []

    def add(path, runner, args, tier, run, why=""):
        # `key` is the unit's identity (resume, nondeterminism grouping): a structure, never a joined string (review
        # r3 H1: path + " " + args gave a Go module in a directory named `x/run_all.sh --quick` the id of the
        # runall-quick unit of x/run_all.sh, which resumed it from that unit's PASS record). `id` is display only.
        uid = path + ("" if not args else " " + " ".join(args))
        units.append(
            {
                "id": uid,
                "key": (path, tuple(args)),
                "path": path,
                "runner": runner,
                "args": list(args),
                "tier": tier,
                "run": run,
                "why": why,
            }
        )

    def eff_heavy(r):
        while r[2] == "member":
            if r[3] == "heavy":
                return True
            r = by[r[5]]
        return r[3] == "heavy"

    for r in rows:
        path, kind, cls, tier, runner, cover, _note = r
        if cls in ("fixture", "excluded"):
            continue
        if cls == "member":
            c = by[cover]
            if c[1] == "runall" and c[4] == "runall-members" and not heavy_mode:
                if tier == "default":
                    add(
                        path,
                        "python3" if kind == "py" else shebang_runner(ROOT, path),
                        [],
                        tier,
                        True,
                    )
                else:
                    add(
                        path,
                        "-",
                        [],
                        tier,
                        False,
                        f"heavy_excluded (member of {cover})",
                    )
            elif (
                c[1] == "runall"
                and c[4] == "runall-quick"
                and not heavy_mode
                and tier == "heavy"
            ):
                add(
                    path,
                    "-",
                    [],
                    tier,
                    False,
                    f"heavy_excluded (dropped by --quick of {cover})",
                )
            elif path in alone:
                run = heavy_mode or not eff_heavy(r)
                add(
                    path,
                    "python3" if kind == "py" else shebang_runner(ROOT, path),
                    [],
                    tier,
                    run,
                    "" if run else "heavy_excluded",
                )
                units[-1]["alone"] = True
            continue
        if kind == "runall":
            if runner == "runall-quick":
                add(path, "bash", [] if heavy_mode else ["--quick"], tier, True)
            elif runner == "runall-members":
                if heavy_mode:
                    n_shards = shard_count(globals().get("ROOT") or os.getcwd(), path)
                    if n_shards:
                        # one unit per shard: a run_all.sh of ~180 members does not fit one timer (B9 / review F4)
                        for k in range(1, n_shards + 1):
                            add(path, "bash", ["--shard", f"{k}/{n_shards}"], "heavy", True)
                    else:
                        add(path, "bash", [], "heavy", True)
                else:
                    add(
                        path,
                        "-",
                        [],
                        "heavy",
                        False,
                        "heavy_excluded (covers heavy members; default members run alone)",
                    )
            else:
                add(
                    path,
                    "bash",
                    [],
                    tier,
                    heavy_mode or tier == "default",
                    "" if heavy_mode or tier == "default" else "heavy_excluded",
                )
            continue
        run = heavy_mode or not eff_heavy(r)
        add(path, runner, [], tier, run, "" if run else "heavy_excluded")
    keys, ids = {}, {}
    for u in units:
        if u["key"] in keys:
            raise Fatal(
                3,
                "plan: two units have one key (path {!r}, args {!r})".format(*u["key"]),
            )
        keys[u["key"]] = u
        if u["id"] in ids:
            # distinct keys, one display text: every message, --only filter and summary line would name both units
            # at once, so the run refuses (exit 3) rather than print evidence a reader cannot attribute
            o = ids[u["id"]]
            raise Fatal(
                3,
                "plan: two different units are both shown as {!r} (path {!r} args {!r}, and path {!r} args {!r}); "
                "rename one of the paths".format(
                    u["id"], o["path"], o["args"], u["path"], u["args"]
                ),
            )
        ids[u["id"]] = u
    return units


def rec_key(o):
    """The structured unit key of a result record: (path, tuple of its args), or None when the record carries no
    list of string args (an older record, never resumed). Compared with a unit's `key`, never its display id."""
    a = o.get("args")
    if not isinstance(a, list) or not all(isinstance(x, str) for x in a):
        return None
    return (o["path"], tuple(a))


def rec_matches(o, u, sha, tree, rhash, ctx):
    """True when result record `o` was written for unit `u` in this run's resume key: the structured unit key
    (path, args), HEAD sha, working-tree hash, runner hash and context hash. The display id is never compared."""
    return (
        rec_key(o) == u["key"]
        and o["sha"] == sha
        and o["tree"] == tree
        and o["runner_hash"] == rhash
        and o["ctx"] == ctx
    )


def resume_problem(o, u, outdir):
    """CON-027: a record that THIS run will resume or count must be re-provable from its own artifacts, because
    the hash chain of results.jsonl proves only that the file was not edited in place -- a forger who recomputes
    seq and prev writes a chain that verifies, and the record would then be resumed without anyone re-judging the
    log it claims to summarise. Returns "" when the record is as trustworthy as the moment it was written, or a
    problem sentence. Two checks, both cheap and both decisive:
      * the log it names exists and hashes to its log_sha256 (a rewritten log, or a deleted log, is caught here);
      * when the verdict was DECIDED by judge() from the log (`exit-code`, `exit-code-only`, `summary`), the log
        re-judges to the same verdict at the recorded rc. A record written by another decider (a runner timer, a
        log-cap overflow, a runner-absent SKIP, the go-test network reclassification) is not re-judged: its
        verdict comes from a fact the log does not carry, so re-judging would report a false integrity error."""
    if not o["log"]:
        return ""
    body = file_bytes(os.path.join(outdir, o["log"]))
    if body is None:
        return f"its log {o['log']} is missing"
    if hashlib.sha256(body).hexdigest() != o["log_sha256"]:
        return f"its log {o['log']} does not hash to its recorded log_sha256"
    if o["verdict_source"] not in ("exit-code", "exit-code-only", "summary"):
        return ""
    verdict, _reason, _source, _counts = judge(
        o["rc"],
        o["reason"] == "per_unit_timeout_reached",
        body[-TAIL_BYTES:].decode("utf-8", errors="replace"),
        u["runner"],
    )
    if verdict != o["verdict"]:
        return f"its log re-judges to {verdict} at rc {o['rc']}, not the recorded {o['verdict']}"
    return ""


# ----------------------------------------------------------------------------- verdict parsing
# Structural summary-line model (review round 3, P1-P3, P9; replaces the round-2/3 count matcher and
# its line-PREFIX rule). Every normalised line of the window is classified by GRAMMAR:
#   summary   the whole line is covered by counter items (key=N, key: N, N word, word N, NOT ok N,
#             N of T, out of T, 1..N), status words (PASS, OK, FAIL, SKIP, ...), filler words,
#             punctuation and an optional label ("name:"), plus an optional trailing comment
#             ("(...)", "; ...", " -- ...") that may only add a skip or fail word;
#   tapfail   a TAP "not ok" line (not # TODO / # SKIP);
#   failsig   any other line with a fail-class word (fail*, error*, fatal, not ok, panic, traceback,
#             a cross mark), unless it is a passing check line (head PASS/PASSED/ok/OK/[PASS]/tick)
#             whose fail words are only inside parentheses or quotes or carry no bound number;
#   other     description and log lines: never counted.
# Decision: the LAST summary line decides; an earlier summary that disagrees, or a fail signal
# after the last summary (or with no summary at all), is ERROR; failed>0 / a fail word / a TAP
# "not ok" is FAIL; no summary and no fail signal is PASS with verdict_source exit-code-only.
WIN = 12
ESC = re.compile(
    r"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[P^_][^\x1b]*(?:\x1b\\)?|\x1b[@-Z\\-_]"
)
CTRL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")
FAILV = r"fail|fails|failed|failure|failures|failing|error|errors|errored|survivor|survivors|survived|broken|blind"
PASSV = (
    r"pass|passes|passed|passing|ok|killed|succeeded|success|successes|green|pass-lines"
)
SKIPV = r"skip|skips|skipped|pending|todo|ignored|disabled"
TOTALV = r"total|totals|tests?|cases?|checks?|assertions?|ran|run|suites?|files?|units?|mutants|items"
CLASS_OF = {}
for _c, _v in (("f", FAILV), ("p", PASSV), ("s", SKIPV), ("t", TOTALV)):
    for _w in _v.split("|"):
        CLASS_OF[_w.replace("?", "")] = _c
        if _w.endswith("s?"):
            CLASS_OF[_w[:-2]] = _c
            CLASS_OF[_w[:-2] + "s"] = _c
CW = rf"(?:{FAILV}|{PASSV}|{SKIPV}|{TOTALV})"
NOUN = r"(?:tests?|cases?|checks?|assertions?|suites?|files?|units?)"
STATUS = {
    "pass": "p",
    "passed": "p",
    "ok": "p",
    "green": "p",
    "success": "p",
    "fail": "f",
    "failed": "f",
    "failure": "f",
    "error": "f",
    "skip": "s",
    "skipped": "s",
}
FILLER = {
    "all",
    "and",
    "of",
    "out",
    "in",
    "the",
    "summary",
    "result",
    "results",
    "verdict",
    "overall",
    "status",
    "run_all",
    "count",
    "counts",
    "s",
    "total",
    "totals",
    "tests",
    "test",
    "cases",
    "case",
    "checks",
    "check",
    "assertions",
    "assertion",
    "suites",
    "suite",
    "files",
    "file",
    "units",
    "unit",
    "lines",
    "line",
    "run",
    "ran",
    "items",
}
ITEM = re.compile(
    (
        r"(?P<notok>(?<![\w-])not\s+ok\s*[=:]?\s*(?P<nv>\d+)(?![\w.]))"
        r"|(?P<plan>^\s*1\.\.(?P<pv>\d+)\s*$)"
        r"|(?P<kv>(?<![\w.-])(?P<k>[A-Za-z][\w-]*)\s*(?P<sep>=|:)\s*(?P<v>\d+)(?![\w.%]))"
        r"|(?P<kw>(?<![\w.-])(?P<k2>[A-Za-z][\w-]*)=(?P<v2>[^\s,;()]+))"
        r"|(?P<out>(?<![\w-])out\s+of\s+(?P<ov>\d+)(?![\w.]))"
        r"|(?P<of>(?<![\w.])(?P<ofa>\d+)\s*(?:/|of)\s*(?P<ofb>\d+)(?![\w.%]))"
        r"|(?P<dur>(?<![\w.])\d+(?:\.\d+)?\s*(?:ms|s|sec|secs|seconds|m|min)(?![\w.]))"
        r"|(?P<pct>(?<![\w.])\d+(?:\.\d+)?%)"
        r"|(?P<nw>(?<![\w.])(?P<nwv>\d+)(?:\s+NOUN)?(?:\s*\(s\))?\s+(?P<nww>CW)(?![\w-]))"
        r"|(?P<nx>(?<![\w.])\d+\s+(?:findings?|warnings?|notes?)(?:\s*\(s\))?(?![\w-]))"
        r"|(?P<nn>(?<![\w.])(?P<nnv>\d+)\s+(?P<nnw>NOUN)(?![\w-]))"
        r"|(?P<wn>(?<![\w-])(?P<wnw>CW)\s+(?P<wnv>\d+)(?![\w.%]))"
        r"|(?P<st>(?<![\w-])(?P<stw>pass|passed|ok|green|success|fail|failed|failure|error|skip|skipped)(?![\w-]))"
    )
    .replace("NOUN", NOUN)
    .replace("CW", CW),
    re.IGNORECASE,
)
_FAILWORD = re.compile(
    r"(?<![\w-])(fail|fails|failed|failure|failures|failing|errors?|errored|fatal|panic|traceback|not\s+ok)(?![\w-])"
    r"|[\u2717\u2718\u274c]",
    re.IGNORECASE,
)
# F5 (review r4): crash text a unit can print and still exit 0. Decided conservatively: each is a fail
# signal (no summary => ERROR unparsed_fail_signal; after the last summary => ERROR). `Killed` is matched
# case-sensitively in bash's own shapes only ("Killed" at line start or after a pid), so a mutation
# harness line "killed M3 ..." stays description. Measured on the author's r4 run (176 PASS logs): one
# log has "command not found" anywhere; see the guide for the false-refusal count.
_CRASH_I = re.compile(
    r"(?<![\w-])(assertionerror|segmentation fault|command not found|core dumped|permission denied)(?![\w-])",
    re.IGNORECASE,
)
_CRASH_K = re.compile(r"(?:^\s*|\d\s+)Killed(?:\s|$)")
# crash text that a unit with a success line must not carry above it (review round 1 of PR 193, F2); only the
# shapes a program prints when it dies, so an ordinary description line stays description
_CRASH_T = re.compile(r"Traceback \(most recent call last\)|(?<![\w-])panic:|(?<![\w-])FATAL:")


class _AnyRe:
    def __init__(self, *rs):
        self.rs = rs

    def search(self, s):
        for r in self.rs:
            m = r.search(s)
            if m:
                return m
        return None


FAILTOK = _AnyRe(_FAILWORD, _CRASH_I, _CRASH_K)
TAPTODO = re.compile(r"^not ok\b.*#\s*(?:todo|skip)\b", re.IGNORECASE)
SKIPTOK = re.compile(r"(?<![\w-])(skip|skips|skipped|skipping)(?![\w-])", re.IGNORECASE)
PASSHEAD = re.compile(
    r"^\s*(?:\[\s*)?(?:pass(?:ed)?|ok|\u2713|\u2714|\u2705|\u2611)(?:\s*\])?(?=$|[\s:\-\]])",
    re.IGNORECASE,
)
BOUNDFAIL = re.compile(
    rf"(\d+\s*(?:{FAILV})\b)|((?:fail\w*|errors?)\s*[=:]?\s*\d+)", re.IGNORECASE
)
SKIPHEAD = re.compile(
    r"^\s*(?:\[\s*)?(?:skip|skipped)(?:\s*\])?(?=$|[\s:\-])", re.IGNORECASE
)
TAPFAIL = re.compile(r"^not ok\b(?!.*#\s*(?:todo|skip)\b)", re.IGNORECASE)
HEADWORD = re.compile(
    r"^\W*(?:[\w-]+\s+)?(?:result|verdict|summary|status|overall|run_all|totals?)\s*[:=]",
    re.IGNORECASE,
)
LABEL = re.compile(r"^\s*[^\s:][^:]{0,80}?:\s+")
COMMENT = re.compile(
    r"(\s*\([^()]*\)\s*$)|(\s*\[[^\[\]]*\]\s*$)|(\s+--\s+.*$)|(\s*;\s+.*$)"
)
TRAIL = re.compile(r"[\s=#*~\-]+$")


def norm_lines(text, resid=None):
    """Non-empty display lines: CRLF trimmed, a CR progress overwrite reduced to what the terminal
    finally shows, ANSI CSI/OSC/DCS escapes and other control bytes removed (P2). When `resid` is a set,
    the index of every kept line whose OVERWRITTEN CR segments carried a fail word is added to it (F4):
    a fail word that a progress update painted over is still a fail signal."""
    res = []
    for raw in text.split("\n"):
        entry = raw.rstrip("\r")
        over = ""
        if "\r" in entry:
            over, entry = entry.rsplit("\r", 1)
        entry = CTRL.sub("", ESC.sub("", entry)).rstrip()
        if entry.strip():
            if (
                resid is not None
                and over
                and FAILTOK.search(CTRL.sub("", ESC.sub("", over.replace("\r", " "))))
            ):
                resid.add(len(res))
            res.append(entry)
    return res


def key_class(k):
    """Counter class of a key=N key, or None (a key that is not a counter: refusals_observed=2)."""
    parts = [x for x in re.split(r"[_-]+", k.lower()) if x]
    if not parts:
        return None
    rest_ok = {
        "count",
        "counts",
        "suites",
        "tests",
        "cases",
        "checks",
        "lines",
        "total",
        "assertions",
    }
    if parts[0] in CLASS_OF and all(x in rest_ok for x in parts[1:]):
        return CLASS_OF[parts[0]]
    if parts[-1] in CLASS_OF and CLASS_OF[parts[-1]] in "fps" and len(parts) <= 3:
        return CLASS_OF[parts[-1]]
    return None


def cover(core):
    """Return (counts, statuses, kvs) when `core` is entirely counter items / statuses / filler /
    punctuation, else None. counts: {p,f,s,t: int}; statuses: set of p/f/s; kvs: {key: value}."""
    counts, statuses, kvs, rest, n_items = {}, set(), {}, [], 0
    pos = 0
    for mm in ITEM.finditer(core):
        rest.append(core[pos : mm.start()])
        pos = mm.end()
        g = mm.lastgroup
        if g == "notok":
            counts["f"] = counts.get("f", 0) + int(mm.group("nv"))
        elif g == "plan":
            counts["t"] = counts.get("t", 0) + int(mm.group("pv"))
        elif g == "kv":
            kc = key_class(mm.group("k"))
            if kc is None:
                if mm.group("sep") == ":":
                    rest.append(mm.group(0))  # "phase: 3" is not a counter
                    continue
                kvs[mm.group("k").lower()] = mm.group("v")
                continue
            counts[kc] = counts.get(kc, 0) + int(mm.group("v"))
        elif g == "kw":
            if key_class(mm.group("k2")) is not None:
                return None  # a counter key with a non-number value: not a summary
            kvs[mm.group("k2").lower()] = mm.group("v2")
            continue
        elif g == "out":
            counts["t"] = counts.get("t", 0) + int(mm.group("ov"))
        elif g == "of":
            counts.setdefault("p", int(mm.group("ofa")))
            counts["t"] = counts.get("t", 0) + int(mm.group("ofb"))
        elif g in ("dur", "pct", "nx"):
            continue
        elif g == "nw":
            c = CLASS_OF[mm.group("nww").lower()]
            counts[c] = counts.get(c, 0) + int(mm.group("nwv"))
        elif g == "nn":
            counts["t"] = counts.get("t", 0) + int(mm.group("nnv"))
        elif g == "wn":
            c = CLASS_OF[mm.group("wnw").lower()]
            counts[c] = counts.get(c, 0) + int(mm.group("wnv"))
        elif g == "st":
            statuses.add(STATUS[mm.group("stw").lower()])
            continue
        n_items += 1
    rest.append(core[pos:])
    first = ITEM.search(core)
    if (
        first
        and first.lastgroup == "kv"
        and first.group("sep") == "="
        and key_class(first.group("k"))
    ):
        # "RESULT: e2e pass=21 fail=0", "SELFCHECK<TAB>SUMMARY<TAB>pass=8": up to 4 label words before
        # an unambiguous key=N counter
        pre = re.findall(r"[^\W_]+", rest[0])
        if len(pre) <= 4:
            rest[0] = ""
    left = [
        w for w in re.findall(r"[^\W_]+", " ".join(rest)) if w.lower() not in FILLER
    ]
    if left:
        return None
    if not n_items and not statuses:
        return None
    return counts, statuses, kvs


def classify(line):
    """('summary', info) | ('tapfail'|'headfail'|'failsig'|'other', None)."""
    if TAPFAIL.match(line.strip()):
        return "tapfail", None
    line = TRAIL.sub("", line) or line
    for core_full, comment in ((line, ""),) + tuple(
        (line[: m.start()], m.group(0)) for m in [COMMENT.search(line)] if m
    ):
        for core in (core_full, LABEL.sub("", core_full, count=1)):
            r = cover(core)
            if r is None:
                continue
            counts, statuses, kvs = r
            info = {
                "counts": counts,
                "status": statuses,
                "kvs": kvs,
                "c_fail": bool(FAILTOK.search(comment)),
                "c_skip": bool(SKIPTOK.search(comment)),
            }
            return "summary", info
    if SKIPHEAD.match(line) and not FAILTOK.search(line):
        return "skiphead", None
    if TAPTODO.match(line.strip()):
        return "other", None  # F9: a TAP `not ok ... # TODO|SKIP` line is not a failure
    if FAILTOK.search(line):
        h = HEADWORD.match(line)
        if h and FAILTOK.search(line[h.end() :]):
            return "headfail", None
        if PASSHEAD.match(line):
            bare = re.sub(r"\([^()]*\)|'[^']*'|\"[^\"]*\"", " ", line)
            if not BOUNDFAIL.search(bare):
                return "other", None
        return "failsig", None
    return "other", None


def summary_verdict(info):
    """(verdict, reason) of one summary line."""
    c, st, kvs = info["counts"], info["status"], info["kvs"]
    p, f, s, t = c.get("p"), c.get("f"), c.get("s"), c.get("t")
    reason = kvs.get("reason", "")
    if (f or 0) > 0:
        return "FAIL", "summary_reports_failures"
    if "f" in st or info["c_fail"]:
        return "FAIL", "summary_word_FAIL"
    skipish = "s" in st or info["c_skip"] or (s or 0) > 0
    if t is not None and (p or 0) + (f or 0) + (s or 0) > t:
        return "ERROR", "inconsistent_counts"
    zero = (t == 0) or (t is None and p is not None and (p or 0) + (s or 0) == 0)
    if (
        (p or 0) == 0
        and (t is None or t == 0 or (s or 0) >= (t or 0))
        and skipish
        and "p" not in st
    ):
        return "SKIP", reason or (
            "all_skipped" if (s or 0) > 0 else "suite_reported_skip"
        )
    if zero and "p" not in st:
        return "ERROR", "zero_tests"
    if zero and "p" in st and (t == 0 or p == 0):
        return "ERROR", "zero_tests"
    return "PASS", ""


# CON-PENDING-V74-JUDGE-SUCCESS-FORMS: a CLOSED set of explicit final success lines. Mutation and meta-test
# scripts print a long description of every planted defect (each one a fail-word line) and then one line that
# says, in words, that every arm behaved as required; that line is not a counter line, so the summary grammar
# cannot read it and the fail words above it made the unit ERROR unparsed_fail_signal although it exited 0.
# A line is accepted only when ALL hold (see final_success()): it is the LAST non-empty line, the unit exited 0
# (this function only runs then), no summary line was recognised (a recognised summary always decides), no
# crash signal (including traceback / panic / FATAL text) or CR-painted-over fail word is in the window, the
# line starts with one family's fixed head and matches that family's form, and it carries none of the refusal
# words below (a survivor, mismatch, blind or failed count, a partial or zero kill count, "except", "not
# killed / caught / proven", "still alive", "no cases", "skipped:", a zero count of mutants / mutations /
# cases / rows / directions). The free-text tail of a family is NOT otherwise checked: this is a refusal
# list, so a success line that contradicts itself in words the list does not name is still accepted. A line
# that starts like a family but is refused or does not match is ERROR, never PASS.
_FD = "\u2014"
_FINAL_HEAD = re.compile(
    r"^(?:MUTATION-TEST:|=== MUTATION PAIR|META:|MUT-SUMMARY\b|RESULT: caught\b|(?:[\w./-]+: )?\d+/\d+ mutants killed|"
    r"\[mutation:[\w-]+\]|oracle-test:|=== SUB-SUITE WIRING PAIR|PASS: \u00a71\.1 paired mutation)"
)
_FINAL_BAD = re.compile(
    r"survivor|survived|mismatch|not load-bearing|did not behave"
    r"|(?<![\w/])[1-9]\d*\s+(?:blind|failed|failures?|errors?)(?![\w-])"
    r"|(?<![\w-])(?:blind|failed|failures?|errors?)\s*[=:]\s*[1-9]",
    re.IGNORECASE,
)
# Tail refusals (review round 1 of PR 193, F1): words and counts a family's free text can carry that say the
# run did NOT fully succeed. Case-insensitive; digits are ASCII only.
_FINAL_TAIL_BAD = re.compile(
    r"(?<![\w-])(?:except|failed|skipped:|no\s+cases|still\s+alive)(?![\w-])"
    r"|(?<![\w-])not\s+(?:killed|caught|proven)(?![\w-])"
    r"|(?<![\w./-])0\s+(?:[\w-]+\s+){0,2}(?:mutants?|mutations?|cases|rows|directions?)(?![\w-])",
    re.IGNORECASE | re.ASCII,
)
# any K/N count in the line must be complete (K == N) and non-zero
_FINAL_RATIO = re.compile(r"(?<![\w/.-])([0-9]+)/([0-9]+)(?![\w/]|\.[0-9])", re.ASCII)
# the forms are ASCII-only on purpose: a non-ASCII digit (for example Arabic-Indic) must not read as a count
_FINAL_FORMS = (
    re.compile(r"^MUTATION-TEST: PASS " + _FD + r" \S", re.ASCII),
    re.compile(r"^MUTATION-TEST: RESULT: every sub-case behaved as required\b", re.ASCII),
    re.compile(r"^=== MUTATION PAIR VALID(?:(?: " + _FD + r" |: ).+)? ===$", re.ASCII),
    re.compile(r"^META: PASS " + _FD + r" \S", re.ASCII),
    # mutated_rc: 1..125 only, the codes that mean the mutated test ran and failed (0 = the mutation was not
    # noticed; 126 / 127 = not executable / not found; above 128 = a signal)
    re.compile(
        r"^MUT-SUMMARY\s+bad=0\s+baseline_rc=0\s+mutated_rc=(?:[1-9]|[1-9][0-9]|1[01][0-9]|12[0-5])$",
        re.ASCII,
    ),
    re.compile(r"^oracle-test: PASS " + _FD + r" every row agrees\b", re.ASCII),
    re.compile(r"^PASS: \u00a71\.1 paired mutation " + _FD + r" \S", re.ASCII),
    re.compile(
        r"^\[mutation:[\w-]+\] PASS: \S+ genuinely discriminates \(GREEN genuine / RED mutated\)$",
        re.ASCII,
    ),
)
_FINAL_KILLED = re.compile(r"^(?:[\w./-]+: )?([0-9]+)/([0-9]+) mutants killed$", re.ASCII)
_FINAL_CASES = re.compile(
    r"^\[mutation:[\w-]+\] PASS: ([0-9]+) RED/BLIND cases and ([0-9]+) GREEN cases\b.* behaved as required\b",
    re.ASCII,
)
# CON-PENDING-V74-JUDGE-MUTANT-CAUGHT: the checker-mutation runner prints one CAUGHT line per generated mutant
# ("... CAUGHT targeted run ...: SUMMARY: passed 0 failed 1 ...", an EXPECTED result, each a fail-word line) and
# an "unmutated: ... failed 0" control line, then ends with this one line. Accepted only when caught == applied
# and > 0, stale is exactly 0 and every needle-absent case is reported ported; anything else is refused.
_FINAL_CAUGHT = re.compile(
    r"^RESULT: caught ([0-9]+) of ([0-9]+) applied; needle-absent [0-9]+ \(every one ported: yes\); "
    r"stale 0 \(control exit 0, renderer control exit 0\)$",
    re.ASCII,
)
# Window refusals for the CAUGHT family (review round 1 of PR 199, F3): a valid final RESULT line does not excuse an
# earlier line in the window that says the run was not clean.
_CAUGHT_WIN_BAD = re.compile(
    r"^mutant\s+\S+\s+\S+\s+(?:SURVIVED|STALE|TIMEOUT)(?![\w-])"
    r"|^repository files unchanged by the run: NO(?![\w-])"
    r"|^RESULT: caught [0-9]+ of [0-9]+",
    re.ASCII,
)
_FINAL_SUBSUITE = re.compile(
    r"^=== SUB-SUITE WIRING PAIR VALID: ([0-9]+) directions demonstrated\b.* ===$", re.ASCII
)


def final_success(line):
    """None when `line` does not start like a final-success family; True for a line that matches a family
    form and carries no refusal word or bad count; False for a family line that is refused or does not match
    (partial kill, zero count, survivor, contradiction in words, ...)."""
    line = line.strip()
    if not _FINAL_HEAD.match(line):
        return None
    if _FINAL_BAD.search(line) or _FINAL_TAIL_BAD.search(line):
        return False
    for km in _FINAL_RATIO.finditer(line):
        if km.group(1) != km.group(2) or int(km.group(1)) == 0:
            return False
    for pat in _FINAL_FORMS:
        if pat.match(line):
            return True
    if _FINAL_KILLED.match(line):
        return True  # K == N and K > 0 was enforced by the ratio loop above
    m = _FINAL_CASES.match(line)
    if m:
        return int(m.group(1)) > 0 and int(m.group(2)) > 0
    m = _FINAL_CAUGHT.match(line)
    if m:
        return m.group(1) == m.group(2) and int(m.group(1)) > 0
    m = _FINAL_SUBSUITE.match(line)
    if m:
        dm = re.search(r"demonstrated of ([0-9]+)", line, re.ASCII)
        if dm and dm.group(1) != m.group(1):
            return False
        return True  # a zero count was refused by _FINAL_TAIL_BAD above
    return False


def judge_exit0(text, kind):
    """Return (verdict, reason, source, counts) for a unit that exited 0."""
    resid = set()
    lines = norm_lines(text, resid)
    if kind == "go-test":
        oks = sum(1 for entry in lines if re.match(r"^ok\s", entry))
        fails = sum(1 for entry in lines if re.match(r"^(FAIL|--- FAIL)\b", entry))
        if fails:
            return "FAIL", "go_test_reports_failure", "summary", {"p": oks, "f": fails}
        if oks == 0:
            return "ERROR", "zero_tests", "summary", {"p": 0, "f": 0}
        return "PASS", "", "summary", {"p": oks, "f": 0}
    win = lines[-WIN:]
    off = len(lines) - len(win)
    rw = {i - off for i in resid if i >= off}
    cls = [classify(entry) for entry in win]
    if any(k == "tapfail" for k, _ in cls):
        return "FAIL", "tap_not_ok", "summary", None
    if any(k == "headfail" for k, _ in cls):
        return "FAIL", "summary_word_FAIL", "summary", None
    sums = [
        (i, info, summary_verdict(info))
        for i, (k, info) in enumerate(cls)
        if k == "summary"
    ]
    fails = sorted({i for i, (k, _x) in enumerate(cls) if k == "failsig"} | rw)
    # Checked before any summary decides (round 2 of PR 199, R2-2): a refused mutant line that carries a counter-like
    # `SUMMARY: passed N failed 0` must not let that summary win over the window check.
    if win and final_success(win[-1]) and _FINAL_CAUGHT.match(win[-1].strip()) and any(
        _CAUGHT_WIN_BAD.match(e.strip()) for e in win[:-1]
    ):
        return "ERROR", "unparsed_fail_signal", "summary", None
    if sums:
        li, linfo, (lv, lr) = sums[-1]
        counts = dict(linfo["counts"])
        if lv == "FAIL":
            return "FAIL", lr, "summary", counts
        if any(v == "FAIL" for _i, _inf, (v, _r) in sums[:-1]):
            return "ERROR", "conflicting_summary", "summary", counts
        if any(i > li or i in rw for i in fails):
            return "ERROR", "fail_signal_after_summary", "summary", counts
        if lv == "PASS" and any(k == "skiphead" for k, _x in cls[li + 1 :]):
            return "ERROR", "conflicting_summary", "summary", counts
        if lv == "SKIP" and any(v == "PASS" for _i, _inf, (v, _r) in sums[:-1]):
            return "ERROR", "conflicting_summary", "summary", counts
        return lv, lr, "summary", counts
    fin = final_success(win[-1]) if win else None
    if fin is False:
        return "ERROR", "unparsed_fail_signal", "summary", None
    if fin and not rw and not any(_CRASH_I.search(e) or _CRASH_K.search(e) or _CRASH_T.search(e) for e in win[:-1]):
        return "PASS", "", "summary", None
    if fails:
        return "ERROR", "unparsed_fail_signal", "summary", None
    if cls and cls[-1][0] == "skiphead":
        r = re.search(r"reason[=: ]+([A-Za-z0-9_]+)", win[-1])
        return "SKIP", r.group(1) if r else "suite_reported_skip", "summary", None
    return "PASS", "", "exit-code-only", None


def judge(rc, timed_out, text, runner):
    if timed_out:
        return "TIMEOUT", "per_unit_timeout_reached", "runner-timer", None
    if rc < 0:
        return "ERROR", f"killed_by_signal_{-rc}", "exit-code", None
    if rc == 0:
        return judge_exit0(text, runner)
    if rc == 77:
        lines = [
            entry for entry in text.splitlines() if entry.strip()
        ]  # io: not-gov (suite output)
        r = re.search(r"reason[= ]([A-Za-z0-9_]+)", lines[-1]) if lines else None
        return "SKIP", (r.group(1) if r else "suite_reported_skip"), "exit-code", None
    if rc in (124, 137):
        return "ERROR", f"rc_{rc}_without_runner_timeout", "exit-code", None
    if rc >= 128:
        return "ERROR", f"killed_by_signal_{rc - 128}", "exit-code", None
    if rc in (126, 127):
        return "ERROR", f"exec_failed_rc_{rc}", "exit-code", None
    return "FAIL", f"rc_{rc}", "exit-code", None


# ----------------------------------------------------------------------------- execution
def uid_procs():
    me = os.getuid()
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                if os.stat("/proc/" + d).st_uid == me:
                    yield int(d)
            except OSError:
                pass


def reap_token(token):
    """Kill every own-uid process whose environment carries the unit token; return the count."""
    needle = ("FULL_SUITE_UNIT_TOKEN=" + token).encode()
    killed = 0
    for _ in range(3):
        found = []
        for pid in uid_procs():
            if pid <= 1 or pid == os.getpid():
                continue
            try:
                with open(
                    f"/proc/{pid}/environ", "rb"
                ) as fh:  # io: not-gov (/proc environ)
                    env = fh.read()
            except OSError:
                continue
            if needle in env.split(b"\0"):
                found.append(pid)
        if not found:
            break
        for pid in found:
            assert pid > 1
            try:
                os.kill(pid, signal.SIGKILL)
                killed += 1
            except OSError:
                pass
        time.sleep(0.2)
    return killed


def killpg_checked(pgid, sig):
    # section 11.4.263: never signal a group id <= 1 or our own group
    if not isinstance(pgid, int) or pgid <= 1 or pgid == os.getpgrp():
        raise Fatal(2, f"refusing to signal process group {pgid!r}")
    try:
        os.killpg(pgid, sig)
    except ProcessLookupError:
        pass


ENV_BASE = ("PATH", "LANG", "LC_ALL", "LC_CTYPE", "TERM", "USER", "LOGNAME", "TZ")
# Work-data DECLARATION names (review R4-2): where scripts/lib/scratch_root.sh may put a checkout copy. They are host configuration, not
# secrets and not behaviour switches, and without them a unit that needs a copy cannot find the declared location. Allowlisted by
# name; the values reach the unit unchanged. For a DECLARED root the library refuses /tmp, a relative path and the checkout (except .helix/work);
# a declared root under the passwd home is accepted by design (the declaration is the consent). See docs/scripts/scratch_root.md.
ENV_WORK = ("HELIX_WORK_DIR", "HELIX_WORK_DIR_FILE", "HELIX_WORK_VOLUMES")

# Operator-declared passthrough (decision 2026-12-23, CON-PENDING-OPERATOR-DECISIONS-1223). A retest runner started from a stripped
# environment lacks tools that live outside its PATH (sqlite3, mmdc) and Puppeteer's cache location (PUPPETEER_CACHE_DIR), so units that
# need them fail for environment reasons. XDG_RUNTIME_DIR and DBUS_SESSION_BUS_ADDRESS are deliberately NOT shipped (they expose the user
# session bus and keyring; an operator may opt XDG_RUNTIME_DIR in through an out-of-tree file). config/full_suite_env_passthrough.tsv (or
# --env-passthrough FILE) names what may be passed, as DATA, one row per line, TAB separated:
#   var<TAB>NAME        copy the variable NAME when it is set in the caller (the name is logged, never the value)
#   tool<TAB>NAME       find the command NAME (first match on the caller PATH, then on the searchdir rows) and append its directory
#                       to the unit PATH; a tool that is not found is skipped and reported, never an error
#   searchdir<TAB>DIR   an absolute directory (or ~/...) searched for tool rows; it is NOT added to the unit PATH by itself
# Fail closed: an unknown kind, a malformed row or name, a duplicate, a relative directory, or any variable name matching the deny
# list below stops the run with exit 2; no error message echoes the rejected text (it may hold a value). The deny list also
# applies to --env-extra. A tty is not an environment item: units have no controlling terminal by design and none is passed.
# A tripwire over common secret-bearing names, NOT a guarantee that a name outside it is harmless: the operator who writes a row
# owns that choice. Substrings, whole underscore-separated words and exact process-steering names are refused (case-insensitive).
ENV_DENY = re.compile(
    r"(TOKEN|KEY|SECRET|PASSWORD|PASSWD|PASSPHRASE|PASSFILE|CREDENTIAL|COOKIE|BEARER|AUTH)", re.I
)
ENV_DENY_WORDS = frozenset(("PAT", "PWD", "PW", "PASS", "DSN", "URL", "URI", "CERT", "SESSION"))
ENV_DENY_EXACT = frozenset(
    ("PATH", "HOME", "TMPDIR", "LD_PRELOAD", "LD_LIBRARY_PATH", "BASH_ENV", "ENV", "PYTHONPATH", "PYTHONSTARTUP", "NODE_OPTIONS", "IFS", "SHELLOPTS", "PS4")
)
ENV_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
TOOL_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")
PT_KEY = []  # the bytes of the passthrough file used and the resolved directories (resume key)
PASSTHROUGH_PATH = []  # directories appended to every unit PATH (set once by main from the tool rows)


def env_name_ok(name, what):
    if not ENV_NAME.match(name):
        raise Fatal(2, f"bad {what} name (the rejected text is not echoed: it may hold a value)")
    if (
        ENV_DENY.search(name)
        or name.upper() in ENV_DENY_EXACT
        or any(w in ENV_DENY_WORDS for w in name.upper().split("_"))
    ):
        raise Fatal(2, f"{what} name {name!r} matches the secret deny pattern and is never passed")
    return name


def load_env_passthrough(path):
    """Parse the passthrough file. Returns (vars, tools, searchdirs); raises Fatal(2) on anything not understood."""
    try:
        with open(path, "rb") as fh:  # io: not-gov (read-only config)
            raw = fh.read()
        PT_KEY.append(raw)
        lines = raw.decode("utf-8").split("\n")
    except OSError as e:
        raise Fatal(2, f"cannot read --env-passthrough {path}: {e.strerror}")
    except UnicodeDecodeError:
        raise Fatal(2, f"{path} is not valid UTF-8")
    vs, ts, ds = [], [], []
    for n, line in enumerate(lines, 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cols = line.split("\t")
        if len(cols) != 2 or not cols[1] or cols[1] != cols[1].strip():
            raise Fatal(2, f"{path}:{n}: want 'kind<TAB>value' with no stray blanks")
        kind, val = cols
        if kind == "var":
            env_name_ok(val, f"{path}:{n} var")
            tgt = vs
        elif kind == "tool":
            if not TOOL_NAME.match(val):
                raise Fatal(2, f"{path}:{n}: bad tool name")
            tgt = ts
        elif kind == "searchdir":
            val = os.path.expanduser(val) if val.startswith("~/") else val
            if not os.path.isabs(val) or ".." in val.split("/") or ":" in val:
                raise Fatal(2, f"{path}:{n}: searchdir must be absolute (or ~/...), no '..' and no ':'")
            tgt = ds
        else:
            raise Fatal(2, f"{path}:{n}: unknown kind (var, tool, searchdir)")
        if val in tgt:
            raise Fatal(2, f"{path}:{n}: duplicate {kind} {val!r}")
        tgt.append(val)
    return vs, ts, ds


def resolve_tool_dirs(tools, searchdirs, base_path):
    """Directories to append to the unit PATH so each named tool resolves; returns (dirs, not_found)."""
    have = [d for d in base_path.split(":") if d]
    dirs, missing = [], []
    for t in tools:
        found = ""
        for d in have + list(searchdirs):
            f = os.path.join(d, t)
            if os.path.isfile(f) and os.access(f, os.X_OK):
                found = d
                break
        if not found:
            missing.append(t)
        elif found not in have and found not in dirs:
            dirs.append(found)
    return dirs, missing


def unit_env_path():
    return os.environ.get("PATH") or "/usr/local/bin:/usr/bin:/bin"


def unit_env(home, token, runner, extras, gomodcache, gocache):
    env = {k: os.environ[k] for k in ENV_BASE + ENV_WORK if k in os.environ}
    if not env.get("PATH"):
        env["PATH"] = "/usr/local/bin:/usr/bin:/bin"
    if PASSTHROUGH_PATH:
        env["PATH"] = ":".join([env["PATH"]] + [d for d in PASSTHROUGH_PATH if d not in env["PATH"].split(":")])
    for k in extras:
        if k in os.environ:
            env[k] = os.environ[k]
    tmp = os.path.join(home, "tmp")
    # Private unit roots: every directory of the unit's HOME/TMPDIR chain is created 0700 whatever umask the runner
    # was started under (a 0002 umask made the chain 0775 and the owner-only-chain checks of the review_record family
    # refuse; triage batch B1). The mode is applied with chmod too because makedirs applies it under the umask only.
    old_umask = os.umask(0o077)
    try:
        os.makedirs(home, mode=0o700, exist_ok=True)
        os.chmod(home, 0o700)
        for sub in ("tmp", ".config", ".cache", ".local", ".local/share", ".local/state"):
            d = os.path.join(home, sub)
            os.makedirs(d, mode=0o700, exist_ok=True)
            os.chmod(d, 0o700)
    finally:
        os.umask(old_umask)
    env.update(
        {
            "HOME": home,
            "TMPDIR": tmp,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_CACHE_HOME": os.path.join(home, ".cache"),
            "XDG_DATA_HOME": os.path.join(home, ".local/share"),
            "XDG_STATE_HOME": os.path.join(home, ".local/state"),
            "FULL_SUITE_UNIT_TOKEN": token,
        }
    )
    if runner == "go-test":
        env.update(
            {
                "GOCACHE": os.path.join(home, ".cache", "go-build"),
                "GOFLAGS": "-mod=readonly",
                "GOPROXY": "off",
                "GOTOOLCHAIN": "local",
                "GOTELEMETRY": "off",
            }
        )
        # The Go BUILD cache is shared with the host's own, for the same reason GOMODCACHE is: it is a cache of
        # content-addressed compile actions (the key covers toolchain + inputs + flags), never an input to the
        # verdict, so sharing it cannot change a verdict -- but a per-unit fresh GOCACHE forces a full stdlib
        # compile every time. Measured on this host for a no-dependency module under the runner's own
        # `nice -n 15 ionice -c3`: 43.8s cold against 1.04s warm, which is what pushed the Go unit past its
        # timeout whenever the disk was busy. Falls back to the per-unit cache when the host cache is unknown.
        env["GOCACHE"] = gocache or os.path.join(home, ".cache", "go-build")
    # Sweep finding: python/shell units that drive `go` themselves (workable-items mutation runners) need the
    # host module cache too, or they fail "module lookup disabled by GOPROXY=off" in the fresh HOME.
    if gomodcache:
        env["GOMODCACHE"] = gomodcache
    if gocache and runner != "go-test":
        env["GOCACHE"] = gocache
    if runner != "go-test" and (gomodcache or gocache):
        # A non-Go unit that now sees the host caches must not be able to WRITE a download into them: with no
        # network proxy the `go` it drives can only use what is already cached (review F2 of PR 111).
        env["GOPROXY"] = "off"
    return env


# A Go unit always runs. Only a FAILED run is examined, and only the unit's OWN `go test` output decides
# whether the failure is "Go had to reach the network" (section 11.4.201: the condition itself, reported by Go,
# not a prediction made by a different command). Ground truth, measured on Go 1.26.8 with a private file proxy
# (tests/test_run_full_suite_go.sh pins each shape): under GOFLAGS=-mod=readonly and GOPROXY=off
#   - a module that is not in the module cache prints `module lookup disabled by GOPROXY=off`;
#   - a go.sum gap prints `missing go.sum entry ...`, also with an empty cache (a repository defect: FAIL);
#   - in workspace mode a missing checksum prints `<mod>@<ver>: module lookup disabled`, because only the
#     checksum database (network) can supply it; with network the same unit passes, so it is an environment case.
# The output grammar below is closed: one line that is not in it (a test failure, a compile error, a panic, a
# message this classifier does not know) keeps the FAIL (fail closed, section 11.4.201(4)).
GO_NET_LINE = re.compile(
    r"^(?:go: (?P<a>[^\s:]+@[^\s:]+): |[^\s:]+\.go:\d+:\d+: (?:(?P<b>[^\s:]+@[^\s:]+): )?)"
    r"module lookup disabled by GOPROXY=off$"
)
GO_ABORT_NET = re.compile(
    r"^go: [^\s:]+@[^\s:]+: module lookup disabled by GOPROXY=off$"
)
GO_SETUP_FAIL = re.compile(r"^FAIL\t\S+ \[setup failed\]$")
GO_DOWNLOADING = re.compile(r"^go: downloading (\S+) (v\S+)$")
GO_PKG_HDR = re.compile(r"^# \S+$")
GO_OK_PKG = re.compile(r"^ok  \t\S+\t(?:[0-9.]+s|\(cached\))$")
GO_NOTEST_PKG = re.compile(r"^\?   \t\S+\t\[no test files\]$")
GO_POLICY = {"GOPROXY": "off", "GOFLAGS": "-mod=readonly"}


def go_test_needs_network(rc, text, complete, env, vendored):
    """Pure classifier. Returns None when the failed Go unit stays as judged (FAIL), else the sorted list of
    `<module>@<version>` Go said it tried to fetch (possibly empty when Go named none). It is SKIP-worthy only when
    ALL of these hold: the unit exited 1 (go test's failure status); its whole output is at hand (`complete`);
    it ran under the runner's offline policy (`env` has GOPROXY=off and GOFLAGS=-mod=readonly: the ground truth
    above holds only there); the module has no vendor/ directory (with vendor/modules.txt the module IS in the
    repository and the runner's -mod=readonly merely ignores it; a vendor/ WITHOUT modules.txt is a repository defect
    that plain `go test` reports offline as "inconsistent vendoring" (measured, Go 1.26.8, review round 4 G4-1); either
    way not reclassified, fail-closed); every non-empty output line is in the closed
    grammar; at least one network line exists; and a package failed setup or Go aborted on a network line."""
    if rc != 1 or not complete or vendored:
        return None
    if any(env.get(k) != v for k, v in GO_POLICY.items()):
        return None
    names, net, failed = set(), False, False
    for ln in (
        text.splitlines()
    ):  # io: not-gov (the unit's own go test output, parsed by the closed grammar)
        ln = ln.rstrip("\r")
        if (
            not ln.strip()
            or ln == "FAIL"
            or GO_PKG_HDR.match(ln)
            or GO_OK_PKG.match(ln)
            or GO_NOTEST_PKG.match(ln)
        ):
            continue
        m = GO_DOWNLOADING.match(ln)
        if m:
            names.add(f"{m.group(1)}@{m.group(2)}")
            continue
        m = GO_NET_LINE.match(ln)
        if m:
            net = True
            failed = failed or GO_ABORT_NET.match(ln) is not None
            mv = m.group("a") or m.group("b")
            if mv:
                names.add(mv)
            continue
        if GO_SETUP_FAIL.match(ln):
            failed = True
            continue
        return None
    if not (net and failed):
        return None
    return sorted(names)


def unit_child_setup():
    """Runs in the forked unit process before exec. A unit gets a deterministic process state whatever the runner
    inherited: umask 077 (units create owner-only files) and SIGHUP / SIGINT / SIGQUIT / SIGXFSZ / SIGPIPE back at their
    default action and an empty blocked-signal mask. A runner started under `nohup` or as a background job (`&`) has SIGHUP / SIGINT ignored, and an ignored
    disposition survives exec, so units that test signal handling (test_check_deps, test_run_all) failed only because
    of how the runner was launched (triage batch B1). Only async-signal-safe calls; the runner has no threads."""
    os.umask(0o077)
    for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE):
        signal.signal(sig, signal.SIG_DFL)
    signal.pthread_sigmask(signal.SIG_SETMASK, ())  # an inherited blocked-signal mask survives exec too


def run_unit(u, tmo, log, scratch, extras, gomodcache, gocache, cap, token=None, home=None):
    """Run one unit; stream its output into `log` up to `cap` bytes. Returns
    (rc, timed_out, secs, leaked, env_names, tail_text, overflow, log_sha256, go_env), where go_env holds the
    values of the GO_POLICY variables the unit really ran with (read by go_test_needs_network).
    `token` and `home` are made by the caller when it must be able to reap them itself (the pool parent: a worker that
    dies leaves nobody else who knows them); None makes them here."""
    if home is None:
        home = tempfile.mkdtemp(prefix="fsr_home.", dir=scratch)
    if token is None:
        token = secrets.token_hex(16)
    env = unit_env(home, token, u["runner"], extras, gomodcache, gocache)
    if u["runner"] == "go-test":
        argv, cwd = ["go", "test", "-count=1", "./..."], os.path.join(ROOT, u["path"])
    else:
        argv, cwd = [u["runner"], u["path"]] + u["args"], ROOT
    argv = ["nice", "-n", "15", "ionice", "-c3"] + argv
    t0 = time.time()
    timed_out = overflow = False
    written, tail, h = 0, bytearray(), hashlib.sha256()
    proc = subprocess.Popen(
        argv,
        cwd=cwd,
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        start_new_session=True,
        preexec_fn=unit_child_setup,  # preexec-ok: no threads in the runner; umask + default signal dispositions
    )
    pgid = proc.pid
    fd = proc.stdout.fileno()
    try:
        with open(log, "wb") as fh:  # io: write
            term_at = exit_at = None
            killed = False
            while True:
                now = time.time()
                if exit_at is None and proc.poll() is not None:
                    exit_at = now
                if exit_at is not None and now - exit_at > 2:
                    break  # a grandchild holds the pipe; it is reaped by token below
                if exit_at is None and not timed_out and now - t0 > tmo:
                    timed_out, term_at = True, now
                    killpg_checked(pgid, signal.SIGTERM)
                if timed_out and exit_at is None and not killed and now - term_at > 10:
                    killpg_checked(pgid, signal.SIGKILL)
                    killed = True
                r, _w, _x = select.select([fd], [], [], 0.25)
                if not r:
                    continue
                chunk = os.read(fd, 65536)
                if not chunk:
                    break
                room = cap - written
                if room > 0:
                    part = chunk[:room]
                    fh.write(part)
                    h.update(part)
                    written += len(part)
                if len(chunk) > max(room, 0):
                    overflow = True
                tail += chunk
                if len(tail) > TAIL_BYTES:
                    del tail[:-TAIL_BYTES]
            if overflow:
                note = (
                    f"\n[full-suite runner: log capped at {cap} bytes; output beyond the cap was read and dropped]\n"
                ).encode()
                fh.write(note)
                h.update(note)
        rc = proc.wait()
    except BaseException:
        # the cleanup of an interrupted unit must not itself be interrupted: a second SIGTERM / SIGINT (the pool parent's
        # kill_all follows a Ctrl-C) would leave the unit's HOME and its setsid grandchildren behind. Blocked signals are
        # delivered after the cleanup, when the exception is already on its way out.
        old_mask = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGTERM, signal.SIGINT, signal.SIGHUP})
        try:
            killpg_checked(pgid, signal.SIGKILL)
            proc.wait()
            reap_token(token)
            rm_tree(home, scratch)
        finally:
            signal.pthread_sigmask(signal.SIG_SETMASK, old_mask)
        raise
    finally:
        proc.stdout.close()
    secs = round(time.time() - t0, 1)
    leaked = reap_token(token)
    rm_tree(home, scratch)
    go_env = {k: env.get(k) for k in GO_POLICY}
    return (
        rc,
        timed_out,
        secs,
        leaked,
        sorted(env),
        tail.decode("utf-8", errors="replace"),
        overflow,
        h.hexdigest(),
        go_env,
    )


# ----------------------------------------------------------------------------- parallel pool (CON-PENDING-PARALLEL-RETEST)
# `--jobs auto|N` runs the units of the `parallel` lane in worker processes while every other unit runs ALONE
# (a serial-lane unit starts only when no other unit runs, and nothing starts while it runs). Verdict semantics are
# unchanged: results are committed to results.jsonl and printed in MANIFEST ORDER whatever finishes first, the RESULT
# precedence is untouched, and a unit that cannot be shown parallel-safe is serial (fail-safe, section 11.4.201(4)).
# Workers are forked processes of a single-threaded parent (no threads: unit_child_setup's preexec_fn stays safe).
LANES = "full_suite_parallel_lanes.tsv"
LANE_PARALLEL, LANE_SERIAL = "parallel", "serial"
# PSI values above which no NEW unit is dispatched while another one runs. Memory: the section 11.4.277(E)(3) start-gate
# values. IO: this runner's own value, UNCONFIRMED against a measured stall (a stated bound, tune with evidence).
# host-limit: constant memory PSI some avg10 pause value, the section 11.4.277(E)(3) reference value (policy, not derived)
PSI_MEM_SOME_MAX = 10.0
# host-limit: constant memory PSI full avg10 pause value, the section 11.4.277(E)(3) reference value (policy, not derived)
PSI_MEM_FULL_MAX = 2.0
# host-limit: constant IO PSI full avg10 pause value, a stated bound with no measurement behind it (UNCONFIRMED)
PSI_IO_FULL_MAX = 60.0
# host-limit: override per-worker memory in KiB; consumer DATA FULL_SUITE_PER_JOB_KB, default 2 GiB (UNCONFIRMED p95 unit RSS)
DEFAULT_PER_JOB_KB = 2097152
# host-limit: override threads one worker's unit may need; consumer DATA FULL_SUITE_THREADS_PER_JOB, default 8
DEFAULT_THREADS_PER_JOB = 8
# host-limit: constant seconds between two live re-derivations of the worker limit (a measurement cadence)
REDERIVE_EVERY_S = 15


def _hc_lib():
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "host_capacity.sh")


def _env_int(name, default):
    v = os.environ.get(name, "")
    return int(v) if re.match(r"^[1-9][0-9]{0,17}$", v) else default


def measure_host():
    """Live capacity from scripts/lib/host_capacity.sh (cgroup-aware) plus /proc/pressure. A value that cannot be read is
    None, never guessed; derive_workers() and pressure() read None as 'serial' (fail-safe)."""
    script = (
        '. "$1" || exit 2\n'
        'for k in cores mem_avail_kb mem_total_kb nproc_limit threads_used pids_headroom load_x100; do\n'
        '  v=$(hc_measure_$k 2>/dev/null) || v=""\n'
        '  printf "%s=%s\\n" "$k" "$v"\n'
        "done\n"
    )
    p = subprocess.run(
        ["bash", "-c", script, "_", _hc_lib()],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    m = {}
    for line in p.stdout.decode(errors="replace").splitlines():  # io: not-gov (the output of the measuring subprocess, in memory)
        k, _, v = line.partition("=")
        m[k] = v.strip() or None
    h = {
        "cores": m.get("cores"),
        "mem_avail_kb": m.get("mem_avail_kb"),
        "mem_total_kb": m.get("mem_total_kb"),
        "nproc_limit": m.get("nproc_limit"),
        "threads_used": m.get("threads_used"),
        "pids": m.get("pids_headroom"),
        "load_x100": m.get("load_x100"),
    }
    for k in ("cores", "mem_avail_kb", "mem_total_kb", "threads_used", "load_x100"):
        h[k] = int(h[k]) if h[k] and h[k].isdigit() else None
    h.update(read_psi())
    return h


def read_psi(base=None):
    """avg10 of memory some/full and io full; None when the file or the field cannot be read."""
    base = base or os.environ.get("FULL_SUITE_PSI_DIR") or "/proc/pressure"  # FULL_SUITE_PSI_DIR: test seam, a /proc/pressure-shaped directory
    r = {"psi_mem_some": None, "psi_mem_full": None, "psi_io_full": None}
    for res, kind, key in (
        ("memory", "some", "psi_mem_some"),
        ("memory", "full", "psi_mem_full"),
        ("io", "full", "psi_io_full"),
    ):
        try:
            with open(os.path.join(base, res), "rb") as fh:  # io: not-gov (/proc/pressure)
                text = fh.read().decode(errors="replace")
        except OSError:
            continue
        for line in text.splitlines():  # io: not-gov (the text of /proc/pressure, in memory)
            f = line.split()
            if f and f[0] == kind:
                for tok in f[1:]:
                    if tok.startswith("avg10="):
                        try:
                            r[key] = float(tok[6:])
                        except ValueError:
                            pass
    return r


def derive_workers(h, per_job_kb, threads_per_job=None):
    """Upper bound of concurrent workers for capacity `h`: scripts/lib/host_capacity.sh hc_derive_jobs (min of cores minus
    the reserve, min(MemAvailable, the section 12.6 60% ceiling) / per-worker memory, RLIMIT_NPROC headroom after the
    section 12.12 reserve, cgroup pids slack). Returns (n >= 1, reason). Anything unmeasurable, or a requirement that
    exceeds the ceiling, gives 1 (serial)."""
    need = ("cores", "mem_avail_kb", "mem_total_kb", "nproc_limit", "threads_used", "pids")
    if any(h.get(k) in (None, "") for k in need):
        return 1, "capacity unmeasurable (" + ",".join(k for k in need if h.get(k) in (None, "")) + "): 1 worker"
    tpj = threads_per_job or _env_int("FULL_SUITE_THREADS_PER_JOB", DEFAULT_THREADS_PER_JOB)
    p = subprocess.run(
        [
            "bash",
            "-c",
            '. "$1" || exit 2; shift; hc_derive_jobs "$@"',
            "_",
            _hc_lib(),
            str(h["cores"]),
            str(h["mem_avail_kb"]),
            str(h["mem_total_kb"]),
            str(per_job_kb),
            str(h["nproc_limit"]),
            str(h["threads_used"]),
            str(tpj),
            str(h["pids"]),
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    txt = p.stdout.decode(errors="replace").strip()
    if p.returncode not in (0, 3) or not txt.isdigit():
        return 1, f"hc_derive_jobs failed (rc={p.returncode}): 1 worker"
    n = max(1, int(txt))
    return n, ("derived from host capacity" if p.returncode == 0 else "one worker does not fit the memory/thread bounds: 1 worker")


def pressure(h):
    """A reason string when new dispatch must wait (host pressure, or PSI unreadable), else None."""
    ms, mf, io = h.get("psi_mem_some"), h.get("psi_mem_full"), h.get("psi_io_full")
    if ms is None or mf is None or io is None:
        return "pressure (PSI) unreadable"
    if ms > PSI_MEM_SOME_MAX:
        return f"memory PSI some avg10 {ms} > {PSI_MEM_SOME_MAX}"
    if mf > PSI_MEM_FULL_MAX:
        return f"memory PSI full avg10 {mf} > {PSI_MEM_FULL_MAX}"
    if io > PSI_IO_FULL_MAX:
        return f"IO PSI full avg10 {io} > {PSI_IO_FULL_MAX}"
    return None


def read_lanes(path, rows):
    """The declared lane table: rows `pattern<TAB>lane<TAB>evidence`. `pattern` is an entry path or a glob over entry paths
    (fnmatch; it must match at least one entry row, so a stale row cannot silently stop applying); `lane` is parallel or
    serial; `evidence` is non-empty. Returns ([(pattern, lane)], problems). First matching row wins. An absent file means
    every unit is serial."""
    table, probs = [], []
    if not os.path.lexists(path):
        return table, probs
    if not os.path.isfile(path):
        return table, [f"parallel-lanes: {path} exists but is not a readable regular file"]
    entries = sorted(r[0] for r in rows if r[2] == "entry")
    try:
        lines = gov_lines(path)
    except (GovLineError, OSError) as e:
        return table, [f"parallel-lanes: {e}"]
    seen = set()
    for n, line in lines:
        if not line or line.startswith("#"):
            continue
        c = line.split("\t")
        if len(c) != 3 or not c[0] or not c[2].strip():
            probs.append(f"parallel-lanes line {n}: want 3 TAB columns pattern, lane, evidence (all non-empty)")
            continue
        if c[1] not in (LANE_PARALLEL, LANE_SERIAL):
            probs.append(f"parallel-lanes line {n}: bad lane {c[1]!r} (parallel or serial)")
            continue
        if c[0] in seen:
            probs.append(f"parallel-lanes line {n}: duplicate pattern {c[0]}")
            continue
        seen.add(c[0])
        if not any(fnmatch.fnmatchcase(e, c[0]) for e in entries):
            probs.append(f"parallel-lanes line {n}: {c[0]} matches no manifest row of class entry")
            continue
        table.append((c[0], c[1]))
    return table, probs


def lane_of(u, table):
    """Lane of a unit. FAIL-SAFE: only a table row that says `parallel` makes a unit parallel; a run_all.sh unit, a unit
    run alone because its covering script discards its status, a unit that has no row, and a unit whose FIRST matching row
    says serial are all serial."""
    if u.get("alone") or u["path"].endswith("run_all.sh") or u["runner"] in ("-",):
        return LANE_SERIAL
    for pat, lane in table:
        if fnmatch.fnmatchcase(u["path"], pat):
            return lane
    return LANE_SERIAL


def fast_heads(root, subs):
    """HEAD of the root and of every submodule without starting git for the submodules: read `.git` (a gitdir pointer) and
    the HEAD file. Anything irregular (a symbolic HEAD, an unreadable file) falls back to `git rev-parse HEAD` for that
    one repository. Same values and order as quick_ident()."""
    heads = []
    for rel in [None] + list(subs):
        d = os.path.join(root, rel) if rel is not None else root
        val = None
        try:
            g = os.path.join(d, ".git")
            if os.path.isfile(g):
                with open(g, "rb") as fh:  # io: not-gov (.git pointer file)
                    t = fh.read().decode().strip()
                if t.startswith("gitdir: "):
                    gd = t[8:]
                    g = gd if os.path.isabs(gd) else os.path.normpath(os.path.join(d, gd))
            with open(os.path.join(g, "HEAD"), "rb") as fh:  # io: not-gov (a HEAD file)
                h = fh.read().decode().strip()
            if re.match(r"^[0-9a-f]{40,64}$", h):
                val = h
        except (OSError, UnicodeDecodeError):
            val = None
        if val is None:
            q = subprocess.run(
                ["git", "-C", d, "rev-parse", "HEAD"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            val = os.fsdecode(q.stdout).strip() if q.returncode == 0 else None
        heads.append((rel, val))
    return tuple(heads)


def cheap_ident(root, subs):
    """The per-check identity of a pooled run: every HEAD (fast_heads), the sha256 of the root `git status --porcelain=v1 -z
    --untracked-files=all --ignore-submodules=none` (tracked, untracked and submodule changes) and the generated-set
    fingerprint. It reads the same fields as quick_ident (same values), without 35 git processes. Returns (QuickIdent,
    status_bytes) so a change can be named."""
    st = subprocess.run(
        ["git", "-C", root, "status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    status = hashlib.sha256(st.stdout).hexdigest()[:16] if st.returncode == 0 else None
    return QuickIdent(fast_heads(root, subs), status, gen_fingerprint(root)), (st.stdout if st.returncode == 0 else b"")


def status_paths(raw):
    """Paths named by a `git status --porcelain=v1 -z` byte string, as strings."""
    out_, parts = [], raw.split(b"\0")
    i = 0
    while i < len(parts):
        e = parts[i]
        if len(e) > 3:
            out_.append(os.fsdecode(e[3:]))
            if e[:1] in (b"R", b"C"):
                i += 1  # a rename or copy carries the source path as the next field
        i += 1
    return out_


def pool_child(conn, payload):
    """Runs in a forked worker: one unit, its judgement, the go-test reclassification. Sends one picklable dict and exits."""
    try:
        # a Ctrl-C reaches the whole foreground process group, workers included: the PARENT decides how everything ends
        # (SIGTERM from Pool.kill_all after it has stopped scheduling), so a worker ignores SIGINT
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        (u, t, log, scratch, extras, gomodcache, gocache, cap, token, home) = payload
        rc, timed_out, secs, leaked, env_names, tail, overflow, logsha, go_env = run_unit(
            u, t, log, scratch, extras, gomodcache, gocache, cap, token, home
        )
        notes = []
        if overflow and not timed_out:
            verdict, reason, source, counts = "ERROR", "log_overflow", "runner-log-cap", None
        else:
            verdict, reason, source, counts = judge(rc, timed_out, tail, u["runner"])
        if u["runner"] == "go-test" and verdict == "FAIL" and not timed_out:
            complete = not overflow and os.path.getsize(log) < TAIL_BYTES
            vendored = os.path.isdir(os.path.join(ROOT, u["path"], "vendor"))
            fetch = go_test_needs_network(rc, tail, complete, go_env, vendored)
            if fetch is not None:
                verdict, reason, source, counts = "SKIP", "network_unreachable_external", "go-test-output", None
                notes.append(
                    f"note: go_test_needs_network: {' '.join(fetch) or '(module not named by go)'} (GOPROXY=off by runner policy; prepare the module cache: `go -C {u['path']} mod download`, see the guide) {u['id']}"
                )
            elif vendored and go_test_needs_network(rc, tail, complete, go_env, False) is not None:
                notes.append(
                    "note: vendor/ present: the runner's GOFLAGS=-mod=readonly does not use vendor/; with "
                    "vendor/modules.txt the module is in the repository, without it plain `go test` fails with "
                    f"inconsistent vendoring; not reclassified {u['id']}"
                )
        conn.send(
            {
                "ok": True,
                "verdict": verdict,
                "reason": reason,
                "source": source,
                "rc": rc,
                "secs": secs,
                "leaked": leaked,
                "env_names": env_names,
                "counts": counts,
                "logsha": logsha,
                "timed_out": timed_out,
                "notes": notes,
            }
        )
    except BaseException as e:  # a worker that cannot report is an ERROR verdict in the parent, never a PASS
        try:
            conn.send({"ok": False, "why": f"{type(e).__name__}: {e}"[:300]})
        except BaseException:
            pass
    finally:
        try:
            conn.close()
        except BaseException:
            pass


class Pool:
    """Forked workers, one per running unit; no threads. start() forks, wait() collects, kill_all() ends everything."""

    def __init__(self, scratch):
        import multiprocessing

        self.mp = multiprocessing
        self.ctx = multiprocessing.get_context("fork")
        self.scratch = scratch
        self.run = {}  # idx -> (process, parent conn, t0, unit token, unit home)

    def start(self, idx, payload):
        """payload = (u, timeout, log, scratch, extras, gomodcache, gocache, cap). The PARENT makes the unit's token and
        HOME and keeps them: when the worker is killed (OOM, SIGKILL) nobody else can reap the unit it started
        (parent-side seam of the pool, see the guide section Parallel pool)."""
        home = tempfile.mkdtemp(prefix="fsr_home.", dir=self.scratch)
        token = secrets.token_hex(16)
        a, b = self.ctx.Pipe(duplex=False)
        p = self.ctx.Process(target=pool_child, args=(b, tuple(payload) + (token, home)), daemon=False)
        p.start()
        b.close()
        self.run[idx] = (p, a, time.time(), token, home)

    def _reap(self, token, home):
        """Parent-side backstop: end every own-uid process that carries the unit token (ownership proven by the token in its
        environment, pid > 1 asserted inside reap_token) and remove the unit HOME. Idempotent."""
        reap_token(token)
        if os.path.lexists(home):
            rm_tree(home, self.scratch)

    def wait(self, timeout):
        """[(idx, result dict)] of workers that finished; a worker that died without a report gives ok=False."""
        if not self.run:
            return []
        conns = {v[1]: k for k, v in self.run.items()}
        procs = {v[0].sentinel: k for k, v in self.run.items()}
        ready = self.mp.connection.wait(list(conns) + list(procs), timeout)
        idxs = sorted({conns.get(r, procs.get(r)) for r in ready})
        done = []
        for idx in idxs:
            p, a, _t0, token, home = self.run.pop(idx)
            res = None
            try:
                if a.poll(0.5):
                    res = a.recv()
            except (EOFError, OSError):
                res = None
            if res is None:
                res = {"ok": False, "why": "worker ended without a report (rc=%r)" % (p.exitcode,)}
            a.close()
            p.join(10)  # host-limit: constant seconds a finished worker may take to exit (a shutdown bound)
            if not res.get("ok"):
                self._reap(token, home)  # a worker that died without a report: its unit must not run on beside the next one
            done.append((idx, res))
        return done

    def kill_all(self):
        """End every running worker AND its unit. A worker is our own forked child (pid known from the Process object, > 1
        asserted before each signal); its unit is found by the token only the parent and the unit hold."""
        for p, a, _t, _tok, _home in self.run.values():
            if p.pid and p.pid > 1 and p.is_alive():
                os.kill(p.pid, signal.SIGTERM)  # the worker's handler raises KeyboardInterrupt in run_unit, which ends the unit's group
        end = time.time() + 15  # host-limit: constant grace seconds before a worker is killed (a shutdown bound)
        for p, a, _t, _tok, _home in self.run.values():
            p.join(max(0.1, end - time.time()))
            if p.is_alive() and p.pid and p.pid > 1:
                os.kill(p.pid, signal.SIGKILL)
                p.join(5)  # host-limit: constant seconds after SIGKILL before the worker is given up (a shutdown bound)
            a.close()
        for _p, _a, _t, token, home in self.run.values():
            self._reap(token, home)  # a worker that was SIGKILLed after its grace could not clean up
        self.run.clear()


# ----------------------------------------------------------------------------- results (hash chain)
REQ = {
    "schema": str,
    "seq": int,
    "prev": str,
    "unit": str,
    "path": str,
    "sha": str,
    "tree": str,
    "ctx": str,
    "runner_hash": str,
    "verdict": str,
    "reason": str,
    "verdict_source": str,
    "rc": int,
    "secs": (int, float),
    "leaked": int,
    "log": str,
    "log_sha256": str,
    "ident": str,
}
GENESIS = "0" * 64


def line_hash(b):
    """sha256 of one results.jsonl line (bytes, without the newline)."""
    return hashlib.sha256(b).hexdigest()


def valid_record(o):
    if not isinstance(o, dict) or o.get("schema") != SCHEMA:
        return False
    for k, t in REQ.items():
        if (
            k not in o
            or not isinstance(o[k], t)
            or (t is int and isinstance(o[k], bool))
        ):
            return False
    return o["verdict"] in VERDICTS


class Results:
    """results.jsonl: every line is a record carrying seq (its index) and prev (sha256 of the previous
    line, GENESIS for the first). Any break of the chain, an invalid record or a duplicate log path is an
    integrity error (exit 2): a hand-appended, edited or deleted line cannot be resumed from."""

    def __init__(self, path):
        self.path, self.recs, self.last = path, [], None
        if not os.path.exists(path):
            return
        with open(
            path, "rb"
        ) as fh:  # io: not-gov (results.jsonl: JSON lines, CR/LF escaped by json.dumps)
            data = fh.read()
        if data and not data.endswith(b"\n"):
            cut = data.rfind(b"\n") + 1
            err(
                f"WARN: torn last line in {path} dropped ({len(data) - cut} bytes; an interrupted write left no complete record)"
            )
            data = data[:cut]
            with open(path, "r+b") as fh:  # io: write
                fh.truncate(cut)
        logs = set()
        for n, raw in enumerate(data.splitlines()):  # io: not-gov (results.jsonl bytes)
            try:
                o = json.loads(raw.decode("utf-8"))
            except (ValueError, UnicodeDecodeError):
                raise Fatal(2, f"results integrity: {path} line {n + 1} is not JSON")
            if not valid_record(o):
                raise Fatal(
                    2,
                    f"results integrity: {path} line {n + 1} is not a valid {SCHEMA} record",
                )
            want_prev = GENESIS if self.last is None else line_hash(self.last)
            if o["seq"] != n or o["prev"] != want_prev:
                raise Fatal(
                    2,
                    f"results integrity: {path} line {n + 1} breaks the hash chain (seq {o['seq']!r}, want {n})",
                )
            if o["log"]:
                if o["log"] in logs:
                    raise Fatal(
                        2,
                        f"results integrity: {path} line {n + 1} reuses log {o['log']}",
                    )
                logs.add(o["log"])
            self.recs.append(o)
            self.last = raw

    def append(self, o):
        o["seq"] = len(self.recs)
        o["prev"] = GENESIS if self.last is None else line_hash(self.last)
        raw = json.dumps(o, sort_keys=True).encode()
        with open(self.path, "ab") as fh:  # io: write
            fh.write(raw + b"\n")
            fh.flush()
            os.fsync(fh.fileno())
        self.recs.append(o)
        self.last = raw


def tree_state(root):
    """Hash of the working tree: status, diff vs HEAD, untracked contents, every submodule's own status
    and diff (recursive), and ignored files (name, size, content hash) except IGNORED_NOT_HASHED."""
    h = hashlib.sha256()
    hrec(
        h,
        b"status",
        git(
            root,
            "status",
            "--porcelain=v1",
            "-z",
            "--untracked-files=all",
            "--ignore-submodules=none",
            binary=True,
        ),
    )
    hrec(
        h,
        b"diff",
        git(
            root,
            "diff",
            "HEAD",
            "--binary",
            "--no-ext-diff",
            "--no-color",
            binary=True,
            check=False,
        ),
    )
    for f in sorted(
        x
        for x in git(
            root, "ls-files", "-o", "--exclude-standard", "-z", binary=True
        ).split(b"\0")
        if x
    ):
        hrec(h, b"U", f)
        hrec(h, b"D", file_digest(os.path.join(os.fsencode(root), f)))
    if os.path.isfile(os.path.join(root, ".gitmodules")) or "160000 " in git(
        root, "ls-files", "-s", check=False
    ):
        hrec(
            h,
            b"subs",
            git(
                root,
                "submodule",
                "foreach",
                "--recursive",
                "--quiet",
                "git status --porcelain=v1 -z --untracked-files=all; git diff HEAD --binary --no-ext-diff --no-color",
                binary=True,
                check=False,
            ),
        )
    ign = git(
        root,
        "ls-files",
        "-o",
        "-i",
        "--exclude-standard",
        "-z",
        binary=True,
        check=False,
    )
    for f in sorted(x for x in ign.split(b"\0") if x):
        if any(p.search(os.fsdecode(f)) for p in IGNORED_NOT_HASHED):
            continue
        hrec(h, b"I", f)
        hrec(h, b"D", file_digest(os.path.join(os.fsencode(root), f)))
    return h.hexdigest()


def file_digest(p):
    """Content identity of one path (bytes): b"L" + the symlink target, b"F" + the sha256 of a file, None when it
    cannot be read. The path and the target are bytes, so a name or a target that is not UTF-8 is hashed as git
    gave it (review r2 G1 class; the old str path crashed on such a target). Callers frame it with hrec()."""
    try:
        if os.path.islink(p):
            return b"L" + os.readlink(p)
        hh = hashlib.sha256()
        with open(p, "rb") as fh:  # io: not-gov (file content hash)
            for blk in iter(lambda: fh.read(1 << 20), b""):
                hh.update(blk)
        return b"F" + hh.digest()
    except OSError:
        return None


def read_unit_timeouts(path, rows):
    """The declared per-unit timeout table (CON-PENDING-MANIFEST-PER-ROW-TIMEOUT). Returns ({path: seconds}, problems).
    Columns (TAB): path, seconds, evidence. `path` must be a manifest row of class entry (a member or fixture is not run
    as a unit, so a timeout for it would never apply); `seconds` is a positive integer of at most UNIT_TIMEOUT_MAX;
    `evidence` is a non-empty free-text pointer to the measurement. An absent file means no override (every unit keeps the
    --timeout default); a malformed, duplicate or unknown-path row is a problem, never skipped, so a stale row cannot
    silently stop applying."""
    table, probs = {}, []
    if not os.path.lexists(path):
        return table, probs
    # a dangling symlink or a directory at the path is a defect, never "absent" (review F4)
    if not os.path.isfile(path):
        return table, [f"unit-timeouts: {path} exists but is not a readable regular file"]
    entries = {r[0] for r in rows if r[2] == "entry"}
    try:
        lines = gov_lines(path)
    except (GovLineError, OSError) as e:
        return table, [f"unit-timeouts: {e}"]
    for n, line in lines:
        if not line or line.startswith("#"):
            continue
        c = line.split("\t")
        if len(c) != 3 or not c[0] or not c[2].strip():
            probs.append(
                f"unit-timeouts line {n}: want 3 TAB columns path, seconds, evidence (all non-empty)"
            )
            continue
        if not re.match(r"^[1-9][0-9]{0,5}$", c[1]) or int(c[1]) > UNIT_TIMEOUT_MAX:
            probs.append(
                f"unit-timeouts line {n}: bad seconds {c[1]!r} (positive integer, at most {UNIT_TIMEOUT_MAX})"
            )
            continue
        if c[0] in table:
            probs.append(f"unit-timeouts line {n}: duplicate path {c[0]}")
            continue
        if c[0] not in entries:
            probs.append(
                f"unit-timeouts line {n}: {c[0]} is not a manifest row of class entry"
            )
            continue
        table[c[0]] = int(c[1])
    return table, probs


def unit_timeout(u, tmo, table):
    """The per-unit timer: the default (run_all and Go units 2x) unless the declared table gives this unit's path a
    larger value. The table only RAISES the default, never lowers it, so a low --timeout cannot shorten a unit below
    what was measured and a row cannot make a unit more fragile."""
    t = (
        tmo * 2
        if u["runner"] in ("go-test",) or u["path"].endswith("run_all.sh")
        else tmo
    )
    return max(t, table.get(u["path"], 0))


def load_known(path):
    rows = []
    if not os.path.isfile(path):
        return rows, "absent"
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        raise Fatal(2, f"known-failures: {e}")
    for n, line in lines:
        if not line or line.startswith("#"):
            continue
        c = line.split("\t")
        if len(c) != 4 or not c[0] or not c[1] or not c[2]:
            raise Fatal(
                2,
                f"known-failures {path} line {n}: want 4 TAB columns path, signature, tracked_id, note (first three non-empty)",
            )
        # The signature FORM is validated here, when the table is loaded, not first met at match time. It used to
        # be met only by match_known(), whose ValueError escaped as a traceback in the middle of a run: no RESULT
        # line, and rc 1 -- indistinguishable to a caller from an ordinary unit FAIL, so a table written in the
        # removed free-text form turned into a crash that LOOKED like the run working. A row is refused up front
        # with the same clean exit 2 the malformed-row check above uses. The code is parsed exactly as
        # match_known() parses it, so a row this check accepts is a row match_known can act on.
        sig = c[1]
        code = sig[len("reason:") :] if sig.startswith("reason:") else ""
        code = code.removesuffix("+tracked")
        if not code.strip():
            raise Fatal(
                2,
                f"known-failures {path} line {n}: signature {sig!r} is not a usable `reason:<code>` or "
                f"`reason:<code>+tracked` (the free-text log-substring form is REMOVED)",
            )
        rows.append(c)
    return rows, f"{len(rows)} open row(s)"


TRACKED_RE = re.compile(r"\[tracked ([^\]\s]+)\]")


def match_known(known, path, reason, logtext):
    """A row matches on EXACT path plus its signature. Exactly one signature form is accepted:
    `reason:<code>` (the verdict reason equals <code>) or `reason:<code>+tracked` (that reason AND the log
    names at least one `[tracked <id>]` token AND every such token names the row's tracked_id, so an outcome
    owned by another item is never attributed to this row; CON-047 review F047-1).

    The former free-text log-substring branch is GONE, deliberately. Its weakness, measured: a row recorded
    'known fail because FATAL-SIGNATURE-ALPHA' kept excusing that test after the failure MODE changed, as long
    as the old text lingered anywhere in the log -- so a row could silently absorb an unrelated new defect.
    Path matching was already exact, so a test whose NAME merely contains a known substring was never excused
    (that audit finding was false; verified by probe). Both live rows already used `reason:+tracked`, so
    removing the branch changes no current verdict. A row using the old form now raises rather than being
    ignored, because a silently-unmatched row would exempt nothing while LOOKING like it exempted something.
    """
    for p, sig, tid, _note in known:
        if p != path:
            continue
        if not sig.startswith("reason:"):
            raise ValueError(
                f"known-failures row for {path!r} uses the REMOVED free-text signature {sig!r}; "
                f"use 'reason:<code>' or 'reason:<code>+tracked'"
            )
        code = sig[len("reason:") :]
        need_tracked = code.endswith("+tracked")
        if need_tracked:
            code = code[: -len("+tracked")]
        if reason != code:
            continue
        if need_tracked:
            ids = set(TRACKED_RE.findall(logtext))
            if ids != {tid}:
                continue
        return tid
    return ""


# ----------------------------------------------------------------------------- topology map (section 11.4.135)
# config/full_suite_topology_skips.tsv: the reviewed list of members that honestly SKIP on a host that lacks the
# consumer layout they test. A run whose every SKIP unit is on the list, with the reason the unit really reported,
# ends PASS-FULL-WITH-TOPOLOGY-GAPS (every other PASS-FULL condition unchanged); one SKIP unit that is not on the
# list, or is on it with another reason, keeps the run at PARTIAL-SKIPS. It is not a waiver (section 11.4.271): it
# has no expiry and no authoriser; it states a fact about the topology, and the gaps are printed in every run.
# Reason codes: the closed set of section 11.4.69 (the file's own header names it); no code is invented here.
TOPO_REASONS = (
    "geo_restricted",
    "operator_attended",
    "hardware_not_present",
    "topology_unsupported",
    "network_unreachable_external",
    "feature_disabled_by_config",
    "artifact_not_yet_built",
)
TOPO_MEMBER_RE = re.compile(r"^SKIP (\S+)[ \t]*$", re.M)
TOPO_COUNT_RE = re.compile(r"^run_all: ([0-9]+) skipped\b", re.M)


def load_topology(path, root):
    """{member path: (reason, evidence, tracked_id)}, state text. An absent file is an EMPTY map (nothing is
    excused), never a refusal; a malformed row is Fatal 2 (a silently ignored row would excuse nothing while looking
    like it did). A row for a file that does not exist under the root is Fatal 2 too: it can never match a unit, so it
    would sit in the map as a promise nobody checks (review F7)."""
    rows = {}
    if not os.path.isfile(path):
        return rows, "absent"
    try:
        lines = gov_lines(path)
    except GovLineError as e:
        raise Fatal(2, f"topology map: {e}")
    for n, line in lines:
        if not line or line.startswith("#"):
            continue
        c = line.split("\t")
        if len(c) != 4 or not all(x.strip() for x in c):
            raise Fatal(
                2,
                f"topology map {path} line {n}: want 4 non-empty TAB columns path, reason, evidence, tracked_id",
            )
        p_, reason, evid, tid = c
        if p_.startswith("/") or ".." in p_.split("/") or p_ != p_.strip():
            raise Fatal(2, f"topology map {path} line {n}: path must be repository-relative, with no `..`")
        if not os.path.isfile(os.path.join(root, p_)):
            raise Fatal(2, f"topology map {path} line {n}: path {p_!r} does not exist under the root {root}")
        if reason not in TOPO_REASONS:
            raise Fatal(
                2,
                f"topology map {path} line {n}: reason {reason!r} is not in the closed section 11.4.69 set ({', '.join(TOPO_REASONS)})",
            )
        if p_ in rows:
            raise Fatal(2, f"topology map {path} line {n}: duplicate path {p_}")
        rows[p_] = (reason, evid, tid)
    return rows, f"{len(rows)} row(s)"


def topo_classify(u, reason, body, rows):
    """For one SKIP unit: (mapped member paths, "") when every skip it reports is on the map, else ([], why).
    A run_all.sh style unit names its skipped members on `SKIP <file>` lines; each must have a row (the member's own
    unit, run alone, is classified by its own reason). Any other unit needs a row for its own path, with the reason
    the unit reported. Missing log text is never read as mapped."""
    path = u["path"]
    if body is None:
        return [], "log missing or does not match its recorded sha256"
    names = TOPO_MEMBER_RE.findall(body) if path.endswith("run_all.sh") else []
    if names:
        # The unit's own count line must agree with the names found: a `SKIP file` line glued to unterminated output
        # is missed by the name scan, and a member that prints a fake `SKIP file` line adds a name (review F6).
        cm_ = TOPO_COUNT_RE.findall(body)
        if len(cm_) != 1 or int(cm_[0]) != len(names):
            return [], (
                f"skip count mismatch: {len(names)} `SKIP <file>` name(s) in the log, "
                f"`run_all: N skipped` line(s) say {', '.join(cm_) or 'none'}"
            )
        d = os.path.dirname(path)
        mem, bad = [], []
        for nm in names:
            mp = os.path.join(d, nm) if d else nm
            if "/" in nm or not nm.endswith(".sh"):
                bad.append(nm)
            elif mp in rows:
                mem.append(mp)
            else:
                bad.append(mp)
        if bad:
            return [], "skipped member(s) not on the map: " + ", ".join(sorted(set(bad)))
        return sorted(set(mem)), ""
    row = rows.get(path)
    if row is None:
        return [], "not on the map"
    if row[0] != reason:
        return [], f"reported reason {reason!r} but the map row says {row[0]!r}"
    return [path], ""


def check_known_open(known, db):
    """--check-known-open: every row of the known-failures table must name a tracked item that is still open
    (current_location Issues) in the workable-items DB; a row for a closed or unknown item is STALE and must be
    removed (CON-047 review F047-2). Exit 0 all open (or no rows), 1 stale row(s), 2 blind / unreadable."""
    import sqlite3

    rows, state = load_known(known)
    out(f"known-failures table: {known} ({state})")
    if not rows:
        out("RESULT: KNOWN-OPEN (no rows to check)")
        return 0
    if not os.path.isfile(db):
        err(f"BLIND: workable-items DB not found: {db}")
        return 2
    try:
        con = sqlite3.connect(f"file:{db}?mode=ro&immutable=1", uri=True)
        total = con.execute("SELECT count(*) FROM items").fetchone()[0]
    except sqlite3.Error as e:
        err(f"BLIND: cannot read {db}: {e}")
        return 2
    if not total:
        err(
            f"BLIND: {db} holds no items (control needle: an empty DB cannot show a row is open)"
        )
        return 2
    stale = 0
    for p, _sig, tid, _note in rows:
        r = con.execute(
            "SELECT status, current_location FROM items WHERE atm_id = ?", (tid,)
        ).fetchone()
        if r is None:
            stale += 1
            out(f"STALE {tid}  {p}  (no such item in the DB)")
        elif r[1] != "Issues":
            stale += 1
            out(f"STALE {tid}  {p}  (item is closed: {r[0]}, {r[1]}; remove the row)")
        else:
            out(f"open  {tid}  {p}  ({r[0]})")
    if stale:
        out(f"RESULT: KNOWN-STALE ({stale} stale row(s) of {len(rows)})")
        return 1
    out(f"RESULT: KNOWN-OPEN ({len(rows)} row(s), every tracked item open)")
    return 0


def file_bytes(p):
    """The bytes of a file, or None when it cannot be read (an absent file is not a content any file can have;
    CON-030 round 3 class: the old b"<absent>" marker equalled a file with exactly that content)."""
    try:
        with open(p, "rb") as fh:  # io: not-gov (file bytes, hashed whole)
            return fh.read()
    except OSError:
        return None


def hrec(h, tag, data):
    """Feed one length-framed record into a hash: tag, the byte count, then the data (None: an absent record).
    Two different sequences of records can never feed the same bytes, so no name, symlink target or file content
    can absorb or imitate a neighbouring record (CON-030 round 3 class, section 11.4.276(C))."""
    if data is None:
        h.update(tag + b"-;")
    else:
        h.update(tag + b"%d:" % len(data))
        h.update(data)


# ----------------------------------------------------------------------------- main
ROOT = ""


def usage():
    with open(
        os.path.join(
            os.path.dirname(os.path.abspath(__file__)), "..", "run_full_suite.sh"
        )
    ) as fh:  # io: not-gov (the runner's own usage header)
        for line in fh.read().splitlines()[
            1:
        ]:  # io: not-gov (the runner's own usage header)
            if not line.startswith("#"):
                break
            out(line[2:] if line.startswith("# ") else line[1:])


def lock_out(outdir):
    os.makedirs(os.path.join(outdir, "logs"), exist_ok=True)
    fd = os.open(
        os.path.join(outdir, ".lock"), os.O_RDWR | os.O_CREAT, 0o600
    )  # io: not-gov (the --out lock file descriptor)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        raise Fatal(2, f"--out {outdir} is locked by another running full-suite runner")
    return fd


def known_options():
    """The options main() accepts, read from its own `x == "--opt"` / `x in ("--opt", ...)` branches."""
    import inspect

    src = inspect.getsource(main)
    return set(re.findall(r'"(-{1,2}[A-Za-z][A-Za-z0-9-]*)"', "\n".join(l for l in src.splitlines() if l.lstrip().startswith(("if x", "elif x")))))  # io: not-gov (splits an in-memory source string, reads no file)


CACHE_AD = None  # CACHE-ADAPTER hook: set by main(); the NullAdapter when --cache is off


def load_cache_adapter(here, mode, cache_dir, root, outdir):
    """CACHE-ADAPTER hook (CON-PENDING-CACHE-ADAPTER). Loads scripts/full_suite/verdict_cache_adapter.py BY PATH (this
    engine runs with python3 -I, so no sys.path import). Mode off never imports it; any fault in loading it is a recorded
    "adapter unavailable" (fails only a verify run), never a traceback. Logic and docs: that module."""

    class _Off:
        def __init__(self, why=None):
            self.why = why

        def before_unit(self, u): pass
        def after_unit(self, u, v, r, s): pass
        def abandon(self, u): pass
        def seal(self, clean): pass
        def set_changed(self, paths): pass

        def finish(self, o):
            if self.why:
                o(f"cache: adapter unavailable ({self.why}); no cache record was made")

        def verify_failure(self):
            return f"adapter unavailable: {self.why}" if self.why and mode == "verify" else None

    if mode == "off":
        return _Off()
    cd = cache_dir or os.environ.get("HELIX_FULL_SUITE_CACHE_DIR") or os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"), "helix", "full_suite", "verdict_cache")
    rc_ = os.path.realpath(cd)
    rr_ = os.path.realpath(root)
    if rc_ == rr_ or rc_.startswith(rr_ + os.sep) or rr_.startswith(rc_ + os.sep):
        raise Fatal(2, "the verdict-cache dir must lie outside the repository (a store inside it would change the tree under test): " + cd)
    try:
        import importlib.util

        sp = importlib.util.spec_from_file_location("verdict_cache_adapter", os.path.join(here, "verdict_cache_adapter.py"))
        mod = importlib.util.module_from_spec(sp)
        sp.loader.exec_module(mod)
        return mod.make_adapter(mode, root, cd, outdir)
    except Exception as ex:  # noqa: BLE001
        return _Off(f"{type(ex).__name__}: {str(ex)[:120]}")


def main(argv):
    global ROOT, SAFE_RM
    here = os.path.dirname(os.path.abspath(__file__))
    SAFE_RM = os.path.realpath(os.path.join(here, "..", "lib", "safe_rm.sh"))
    root = os.path.realpath(os.path.join(here, "..", ".."))
    outdir = known = only = manifest = accept = accept_item = kdb = topo_map = ""
    kopen = False
    allow_topo = False
    tmo, heavy, rerun, lst, gen, write, verify_only, sync = (
        900,
        False,
        False,
        False,
        False,
        False,
        False,
        False,
    )
    cap_mb = 64
    jobs_arg = ""  # "" = not given (one unit at a time, no `jobs:` line), "auto", or a positive integer
    extras = []
    passthrough = ""
    # Seeded from the module default so the --rotate-heavy branch only OVERRIDES it; without this the name is
    # local to main() and unset on every run that does not pass the flag (the UnboundLocalError above).
    rotate_heavy = DEFAULT_ROTATE_HEAVY
    affected_base = ""  # CACHE-ADAPTER hook (S12): --affected-base REF, shadow/verify observation only
    cache_mode, cache_dir = "off", ""  # CACHE-ADAPTER hook (CON-PENDING-CACHE-ADAPTER): shadow/verify only, no `use`
    a = list(argv)
    while a:
        x = a.pop(0)

        def val(x=x):
            if not a or a[0] == "":
                raise Fatal(2, f"{x} needs a value")
            return a.pop(0)

        if x == "--root":
            root = os.path.realpath(val())
        elif x == "--out":
            outdir = val()
        elif x == "--timeout":
            v = val()
            if not re.match(r"^[1-9][0-9]{0,5}$", v):
                raise Fatal(
                    2,
                    f"bad --timeout {v!r} (positive integer seconds, at most 6 digits)",
                )
            tmo = int(v)
        elif x == "--log-cap-mb":
            v = val()
            if not re.match(r"^[1-9][0-9]{0,4}$", v):
                raise Fatal(2, f"bad --log-cap-mb {v!r} (positive integer MiB)")
            cap_mb = int(v)
        elif x in ("--include-heavy", "--heavy"):
            heavy = True
        elif x == "--rotate-heavy":
            try:
                rotate_heavy = int(val())
                if rotate_heavy < 0:
                    raise ValueError
            except (TypeError, ValueError):
                raise Fatal(2, "bad --rotate-heavy (non-negative integer)")
        elif x == "--cache":  # CACHE-ADAPTER hook
            cache_mode = val()
            if cache_mode not in ("off", "shadow", "verify"):
                raise Fatal(2, f"bad --cache {cache_mode!r} (off, shadow or verify; reusing a verdict is not available)")
        elif x == "--cache-dir":  # CACHE-ADAPTER hook
            cache_dir = val()
        elif x == "--affected-base":  # CACHE-ADAPTER hook (S12)
            affected_base = val()
        elif x == "--jobs":
            jobs_arg = val()
            if jobs_arg != "auto" and not re.match(r"^[1-9][0-9]{0,2}$", jobs_arg):
                raise Fatal(2, f"bad --jobs {jobs_arg!r} (auto or a positive integer of at most 3 digits)")
        elif x == "--known":
            known = val()
        elif x == "--topology-map":
            topo_map = val()
        elif x == "--check-known-open":
            kopen = True
        elif x == "--db":
            kdb = val()
        elif x == "--manifest":
            manifest = val()
        elif x == "--rerun-nonpass":
            rerun = True
        elif x == "--list":
            lst = True
        elif x == "--only":
            only = val()
        elif x == "--env-extra":
            v = val()
            if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", v):
                raise Fatal(2, "bad --env-extra name (the rejected text is not echoed: it may hold a value)")
            env_name_ok(v, "--env-extra")
            extras.append(v)
        elif x == "--env-passthrough":
            passthrough = val()
        elif x == "--generate-manifest":
            gen = True
        elif x == "--write":
            write = True
        elif x == "--verify-manifest":
            verify_only = True
        elif x == "--sync-guide":
            sync = True
        elif x == "--accept-excluded-change":
            accept = val()
            if not WHO_RE.match(accept):
                raise Fatal(2, f"bad --accept-excluded-change reviewer {accept!r}")
        elif x == "--accept-excluded-item":
            accept_item = val()
            if not accept_item:
                raise Fatal(2, "--accept-excluded-item needs a tracked item id")
        elif x == "--allow-topology-gaps":
            allow_topo = True
        elif x in ("-h", "--help"):
            usage()
            return 0
        else:
            # A value can ride along (`--env-extra=NAME=value`) or arrive as a positional word (`--env-extra FOO value`): echo only
            # the part of an option before its first `=`, and nothing of a positional word (review round 3, R2).
            # B2 (review of PR 118): a word that starts with `-` can be a value too (`--env-extra FOO -VALUE`), so it is
            # named only when it is a KNOWN option, read from this function's own option branches (it cannot drift).
            name = x.split("=", 1)[0]
            shown = name if name in known_options() else None
            raise Fatal(2, f"unknown arg: {shown}" if shown else "unknown or unexpected argument (not echoed: it may hold a value)")
    # CACHE-ADAPTER hook (S12): refused here, with the other argument checks, before identity/topology/resume work. The release path
    # (a --include-heavy retest, section 11.4.40) never takes part in a cache or affected-set observation: it is the full, fresh
    # retest and nothing may even look like it was shortened.
    if heavy and (cache_mode != "off" or affected_base):
        raise Fatal(2, "the release path (--include-heavy) refuses --cache and --affected-base: a release retest is complete and fresh (section 11.4.40)")
    if affected_base and cache_mode == "off":
        raise Fatal(2, "--affected-base needs --cache shadow or --cache verify (it only adds an observation to the cache adapter)")
    if not os.path.isdir(root):
        raise Fatal(2, f"no such root: {root}")
    ROOT = root
    scratch = os.environ.get("FULL_SUITE_TMPDIR") or os.environ.get("TMPDIR") or "/tmp"
    if not os.path.isabs(scratch) or not os.path.isdir(scratch):
        raise Fatal(2, f"scratch dir {scratch!r} is not an existing absolute directory")
    manifest = manifest or os.path.join(root, "config", "full_suite_manifest.tsv")
    known = known or os.path.join(root, "config", "full_suite_known_failures.tsv")
    topo_map = topo_map or os.path.join(root, "config", "full_suite_topology_skips.tsv")
    if not (gen or verify_only or lst or sync or kopen):
        # Operator-declared passthrough: explicit FILE must exist; the default file is used only when present.
        ptfile = passthrough or os.path.join(root, "config", "full_suite_env_passthrough.tsv")
        if passthrough or os.path.isfile(ptfile):
            pvars, ptools, psearch = load_env_passthrough(ptfile)
            extras.extend(v for v in pvars if v not in extras)
            dirs, missing = resolve_tool_dirs(ptools, psearch, os.environ.get("PATH") or "")
            PASSTHROUGH_PATH[:] = dirs
            PT_KEY.append("\0".join(dirs).encode())
            setv = [v for v in pvars if v in os.environ]
            unsetv = [v for v in pvars if v not in os.environ]
            out(f"env passthrough: vars={','.join(setv) or '-'} vars_unset={','.join(unsetv) or '-'} tool_dirs={len(dirs)} tools_not_found={','.join(missing) or '-'}")
    if kdb and not kopen:
        raise Fatal(2, "--db is used with --check-known-open")
    if kopen:
        return check_known_open(
            known, kdb or os.path.join(root, "docs", "workable_items.db")
        )
    if only:
        try:
            rx = re.compile(only)
        except re.error as e:
            raise Fatal(2, f"bad --only regex: {e}")
    _lockfd = None
    running = not (gen or verify_only or lst or sync)
    if outdir and running:
        outdir = os.path.realpath(outdir)
        if outdir == root or outdir.startswith(root + os.sep):
            raise Fatal(
                2,
                f"--out {outdir} is inside the repository root; suites that scan the tree could read the logs",
            )
        _lockfd = lock_out(outdir)

    census_needle(scratch)
    if gen:
        existing = {}
        if os.path.isfile(manifest):
            existing = {r[0]: r for r in read_manifest(manifest)}
        rows, cprobs = generate(root, existing)
        if cprobs:
            # review r4 K12: a manifest without a census file would be reported as written while it is not complete
            for c in cprobs:
                err("MANIFEST: " + c)
            out(
                f"RESULT: MANIFEST-NOT-GENERATED ({len(cprobs)} census problem(s); nothing was {'written' if write else 'printed'})"
            )
            return 3
        if write:
            os.makedirs(os.path.dirname(manifest), exist_ok=True)
            write_manifest(manifest, rows)
            out(f"wrote {manifest} ({len(rows)} rows)")
        else:
            sys.stdout.write(MANIFEST_HEADER)
            for r in rows:
                out("\t".join(r))
        return 0
    rows = read_manifest(manifest)
    lock_path = os.path.join(os.path.dirname(manifest), EXCL_LOCK)
    roster_path = os.path.join(os.path.dirname(manifest), ROSTER)
    if accept and not verify_only:
        raise Fatal(2, "--accept-excluded-change is used with --verify-manifest")
    if accept_item and not accept:
        raise Fatal(2, "--accept-excluded-item is used with --accept-excluded-change")
    if sync:
        prob = guide_check(root, rows, fix=True) or guide_check(root, rows)
        if prob:
            # review r4 K2: a problem the rewrite cannot fix (a refused character, a missing or doubled marker) is
            # reported and the command fails; it never prints the census line as if the block had been written
            err("GUIDE: " + prob)
            out("RESULT: GUIDE-NOT-SYNCED (nothing was written)")
            return 3
        lines, a, _b, _prob = guide_parse(root)
        if lines is None or a is None:
            out(
                f"guide census block: {GUIDE_REL} has no census block; nothing was written"
            )
            return 0
        out(f"guide census block: {guide_block(rows)}")
        return 0
    probs = verify(root, rows)
    eprobs = excl_check(lock_path, rows)
    if accept and not probs and eprobs:
        excl_accept(root, lock_path, rows, accept, roster_path, accept_item or None)
        out(
            f"accepted the excluded set ({len(excluded_rows(rows))} row(s)) as {accept} in {lock_path}"
        )
        eprobs = excl_check(lock_path, rows)
    probs = probs + eprobs
    unit_tmo, tprobs = read_unit_timeouts(
        os.path.join(os.path.dirname(manifest), UNIT_TIMEOUTS), rows
    )
    probs = probs + tprobs
    lane_table, lprobs = read_lanes(os.path.join(os.path.dirname(manifest), LANES), rows)
    probs = probs + lprobs
    if unit_tmo and not tprobs:
        out(
            f"NOTE: {len(unit_tmo)} declared per-unit timer(s) in {UNIT_TIMEOUTS}, maximum {max(unit_tmo.values())} s "
            f"(each only raises the default; a hung unit holds the run that long)"
        )
    if verify_only and not probs:
        # review r4 K9: the pre-flight answer is the run's answer; plan() refuses two units with one key or one display
        # id, so verify asks it too, in both modes
        for hv in (False, True):
            try:
                plan(rows, hv, discarded_members(root, rows, hv))
            except Fatal as e:
                probs.append(
                    "plan ({} mode): {}".format("full" if hv else "default", e)
                )
    cline = census_line(rows)
    if probs:
        for p in probs:
            err("MANIFEST: " + p)
        out(cline)
        out(f"RESULT: MANIFEST-MISMATCH ({len(probs)} problem(s); nothing was run)")
        return 3
    excl_who = excl_unaccepted(root, lock_path, rows, roster_path)
    if verify_only:
        out(cline)
        if excl_who:
            out(
                f"NOTE: {excl_who}; a run cannot end green until an operator on the roster accepts it (exit 11)"
            )
        # R-05: the headroom is SURFACED, never left silent — the ratchet's only direction is down, and a
        # ceiling nobody is told about is never lowered.
        n_ex = len(excluded_rows(rows))
        if n_ex:
            ceiling, _adopted, rprob = read_excl_ratchet(
                os.path.join(os.path.dirname(manifest), EXCL_RATCHET)
            )
            if not rprob and n_ex < ceiling:
                out(
                    f"NOTE: excluded-set ratchet: {n_ex} row(s) is below the checked-in ceiling {ceiling} in "
                    f"{EXCL_RATCHET}; lower the ceiling to {n_ex} so it can only shrink"
                )
        out("RESULT: MANIFEST-OK")
        return 0
    alone = discarded_members(root, rows, heavy)
    units = plan(rows, heavy, alone)
    if not heavy and rotate_heavy:
        _rot, _cur, _pool = apply_heavy_rotation(units, rotate_heavy)
        if _rot:
            out(
                f"HEAVY-ROTATION: enabling {len(_rot)} of {_pool} heavy gate-mutation unit(s) "
                f"(cursor -> {_cur}); full coverage over ceil({_pool}/{rotate_heavy}) runs. "
                "The default set remains PARTIAL by construction -- this bounds the gap, it does not close it."
            )
    if lst:
        out(cline)
        for u in units:
            out(
                "{} {}{}".format(
                    "RUN" if u["run"] else "SKIPPED-heavy",
                    u["id"],
                    "" if u["run"] else "  ({})".format(u["why"]),
                )
            )
        out(
            f"units={len(units)} run={sum(u['run'] for u in units)} skipped_heavy={sum(not u['run'] for u in units)} mode={'full' if heavy else 'default'}"
        )
        return 0

    layout, nsub, gaps = topology(root)
    topo_line = f"topology: layout={layout} submodules={nsub} gaps={len(gaps)}{' (allowed)' if gaps and allow_topo else ''}"
    if gaps and not allow_topo:
        for g in gaps:
            err("TOPOLOGY: " + g)
        out(topo_line)
        out(
            f"RESULT: REFUSED-TOPOLOGY ({len(gaps)} gap(s); nothing was run). Prepare a full checkout (git clone --reference <existing> <url> && git submodule update --init --recursive), or pass --allow-topology-gaps for a PARTIAL-TOPOLOGY run"
        )
        return 9
    sha = git(root, "rev-parse", "HEAD", check=False).strip() or "nogit"
    tree = tree_state(root)
    ident, dirty = tree_ident(root)
    subs0 = sub_paths(root)
    qid0 = quick_ident(root, subs0)
    id_changed = ""
    with open(
        os.path.abspath(__file__), "rb"
    ) as fh:  # io: not-gov (the engine's own bytes, hashed)
        rhash = hashlib.sha256(fh.read()).hexdigest()[:16]
    ch = hashlib.sha256()
    for tag, fp in (
        (b"manifest", manifest),
        (b"known", known),
        (b"excluded", lock_path),
    ):
        hrec(ch, tag, file_bytes(fp))
    if PT_KEY:
        hrec(ch, b"passthrough", b"\0".join(PT_KEY))
    ctx = ch.hexdigest()[:16]
    if not outdir:
        base = os.environ.get("XDG_CACHE_HOME") or os.path.join(
            os.environ.get("HOME", "/nonexistent"), ".cache"
        )
        outdir = os.path.realpath(
            os.path.join(
                base,
                "full_suite_runner",
                f"{os.path.basename(root)}-{sha[:12]}-{tree[:12]}",
            )
        )
        if outdir == root or outdir.startswith(root + os.sep):
            raise Fatal(2, f"--out {outdir} is inside the repository root")
        _lockfd = lock_out(outdir)
    res = Results(os.path.join(outdir, "results.jsonl"))
    known_rows, known_state = load_known(known)
    topo_rows, topo_state = load_topology(topo_map, root)
    topo_sha = (
        hashlib.sha256(file_bytes(topo_map) or b"").hexdigest()[:16]
        if os.path.isfile(topo_map)
        else "-"
    )
    topo_ok, topo_bad = {}, []  # mapped member path -> unit ids that reported it; unmapped SKIP units + why
    gomodcache = gocache = ""
    if any(u["runner"] == "go-test" and u["run"] for u in units):

        def go_env_dir(var):
            p = subprocess.run(
                ["go", "env", var],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            return p.stdout.decode().strip()

        gomodcache, gocache = go_env_dir("GOMODCACHE"), go_env_dir("GOCACHE")

    def key_ok(o, u):
        return rec_matches(o, u, sha, tree, rhash, ctx)

    # CON-027: every record this run may resume from, or count in its summary, is re-proved from its own log
    # BEFORE the first unit runs. The chain check in Results proves the file was not edited in place; only this
    # proves the record still says what its log says.
    for o_ in res.recs:
        if o_["verdict"] not in EXECUTED:
            continue
        u_ = next((x for x in units if key_ok(o_, x)), None)
        if u_ is None:
            continue
        prob = resume_problem(o_, u_, outdir)
        if prob:
            raise Fatal(
                2,
                f"results integrity: {res.path} line {o_['seq'] + 1} ({u_['id']}, {o_['verdict']}) "
                f"cannot be re-proved: {prob}",
            )

    mode = "full" if heavy else "default"
    out(
        f"full-suite runner  sha={sha[:12]} tree={tree[:12]} ctx={ctx} mode={mode} out={outdir}"
    )
    out(cline)
    out(topo_line)
    for g in gaps:
        out("TOPOLOGY GAP (allowed): " + g)
    out(f"identity: {ident}")
    for d_ in dirty:
        out("DIRTY: " + d_)
    total = len(units)
    interrupted = False

    def emit(
        u, verdict, reason, source, rc, secs, leaked, env_names, counts, logrel, logsha
    ):
        res.append(
            {
                "schema": SCHEMA,
                "unit": u["id"],
                "path": u["path"],
                "args": u["args"],
                "sha": sha,
                "tree": tree,
                "ctx": ctx,
                "runner_hash": rhash,
                "mode": mode,
                "verdict": verdict,
                "reason": reason,
                "verdict_source": source,
                "rc": rc,
                "secs": secs,
                "ident": ident,
                "timeout": u.get("tmo", 0),
                "log": logrel,
                "log_sha256": logsha,
                "leaked": leaked,
                "env_names": env_names,
                "counts": counts or {},
                "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            }
        )

    def handler(signum, frame):
        raise KeyboardInterrupt()

    signal.signal(signal.SIGTERM, handler)
    global CACHE_AD
    # CACHE-ADAPTER hook (S12): the release path (a --include-heavy retest, section 11.4.40) never takes part in a cache or
    # affected-set observation: it is the full, fresh retest and nothing may even look like it was shortened.
    changed_paths = None
    if affected_base:
        # tracked changes against the ref plus untracked files; an unresolvable ref is a usage error, never a silent no-base run
        if git(root, "rev-parse", "--verify", "-q", affected_base + "^{commit}", check=False).strip() == "":
            raise Fatal(2, f"--affected-base {affected_base!r} does not resolve to a commit")
        # --no-renames: a rename out of a declared input must list the OLD path too (the default lists only the new one)
        # review R2-1: the config of the work tree must not hide a change: -c core.fileMode=true shows an exec-bit flip even where the
        # repository config says false, and --ignore-submodules=none overrides submodule.<name>.ignore=all and lists a submodule whose
        # pointer moved OR whose work tree holds a modified or untracked file (its path, which the adapter treats as an ancestor).
        changed_paths = [x for x in (
            git(root, "-c", "core.fileMode=true", "diff", "--name-only", "--no-renames", "--ignore-submodules=none", "-z",
                affected_base, "--").split("\0")
            + git(root, "ls-files", "-o", "--exclude-standard", "-z").split("\0")) if x]
    CACHE_AD = load_cache_adapter(here, cache_mode, cache_dir, root, outdir)  # CACHE-ADAPTER hook
    CACHE_AD.set_changed(changed_paths)  # CACHE-ADAPTER hook (S12): None = no base, nothing recorded

    # ---- the unit loop: a pool of forked workers (CON-PENDING-PARALLEL-RETEST). With no --jobs, or --jobs 1, one unit
    # runs at a time, exactly as before. Results are committed (results.jsonl, console) in MANIFEST ORDER.
    lanes_of = [lane_of(u, lane_table) if u["run"] else LANE_SERIAL for u in units]
    eff_jobs, derived_n = 1, None
    if jobs_arg:
        if jobs_arg == "1":  # host-limit: constant the literal request of one worker, not a limit
            derived_n = None
        else:
            hm0 = measure_host()
            derived_n, why_n = derive_workers(hm0, _env_int("FULL_SUITE_PER_JOB_KB", DEFAULT_PER_JOB_KB))
            eff_jobs = derived_n if jobs_arg == "auto" else min(int(jobs_arg), derived_n)
        n_par = sum(1 for k, u in enumerate(units) if u["run"] and lanes_of[k] == LANE_PARALLEL)
        n_ser = sum(1 for k, u in enumerate(units) if u["run"] and lanes_of[k] == LANE_SERIAL)
        out(
            f"jobs: requested={jobs_arg} derived={'n/a' if derived_n is None else derived_n} effective={eff_jobs} "
            f"lanes: parallel={n_par} serial={n_ser} (per unit: root HEAD, every submodule HEAD, root status hash and "
            f"generated-set fingerprint are re-checked after each batch of finished units; the full 'identity:' above is "
            f"read at the start and the end)"
        )
    pool = None
    done_res = {}  # index -> worker result, run units only (finished, not necessarily committed yet)
    committed = set()
    committing = None  # the index being committed right now (an interrupt in the middle of it is not committed again)
    running = {}  # index -> unit
    commit = None
    tmp_log = None
    try:
        qc0, stat0 = cheap_ident(root, subs0)
        # per unit: what to do with it, decided now (a record of another unit never changes it)
        todo = []
        for n, u in enumerate(units, 1):
            if not u["run"]:
                todo.append(("skipped-heavy", None))
            elif only and not rx.search(u["id"]):
                todo.append(("none", None))
            else:
                prior = [o for o in res.recs if key_ok(o, u) and o["verdict"] in EXECUTED]
                if prior and not (rerun and prior[-1]["verdict"] != "PASS"):
                    todo.append(("resumed", prior[-1]["verdict"]))
                elif u["runner"] in ("node", "bats") and shutil.which(u["runner"], path=unit_env_path()) is None:
                    todo.append(("runner-absent", None))
                else:
                    u["tmo"] = unit_timeout(u, tmo, unit_tmo)
                    todo.append(("run", None))
        pool = Pool(scratch)
        win = []  # indexes that ran (or run) since the last identity check
        tainted = set()  # indexes whose verdict must not be stored: they ran on a tree that moved (review r2 of PR 136, F1)
        next_commit = next_start = 0
        stop = False
        started_any = False  # the first unit is checked against the start identity (below); every later start is checked too
        last_derive = time.time()
        limit = eff_jobs
        pause = pressure(hm0) if jobs_arg and jobs_arg != "1" else None
        tmp_log = lambda k: os.path.join(outdir, "logs", f".pending-{k:06d}.log")  # noqa: E731

        # The identity read at the start of the loop must equal the start identity (qid0, read before anything else): a tree
        # that moved in between is not a baseline to adopt (review r1 of PR 136, B1; the serial loop did this before).
        # Unknown counts as changed. Nothing is started; the units that did not run are NOT-RUN in the summary.
        def drop_pending(running_):
            """Remove the temporary logs of units that were ended before they finished (no record refers to them)."""
            for k_ in list(running_):
                try:
                    os.unlink(tmp_log(k_))
                except OSError:
                    pass

        first_run = next((units[k]["id"] for k in range(total) if todo[k][0] == "run"), None)
        if first_run is not None and (qc0 != qid0 or ident_unknown(qc0)):
            id_changed = "before unit {}: {}".format(first_run, ident_diff(qid0, qc0))
            out(f"IDENTITY CHANGED {id_changed}; no further unit is run")
            stop = True

        def check_identity(where_idx, phase):
            """Compare the cheap identity with the start; on a change name the unit, the window and the paths."""
            nonlocal id_changed, stop, qc0, stat0
            q, st = cheap_ident(root, subs0)
            if q == qc0 and not ident_unknown(q):
                return True
            names = sorted(set(win + list(where_idx)))
            # every unit of the window ran (or is about to start) on a tree that is not the one the keys name: none of them
            # may leave a reusable verdict behind (review r2 of PR 136, F1); the summary shows them NOT-RUN
            tainted.update(names)
            first = units[names[0]]["id"] if names else "?"
            extra = f" (one of {len(names)} units in the window: {', '.join(units[k]['id'] for k in names[:4])})" if len(names) > 1 else ""
            gone = sorted((set(status_paths(st)) ^ set(status_paths(stat0))))[:8]
            id_changed = "{} unit {}{}: {}{}".format(
                phase, first, extra, ident_diff(qc0, q), f"; paths: {', '.join(gone)}" if gone else ""
            )
            out(f"IDENTITY CHANGED {id_changed}; no further unit is run")
            stop = True
            return False

        def commit(k):
            u = units[k]
            kind, lv = todo[k]
            n = k + 1
            if kind == "skipped-heavy":
                if not any(key_ok(o, u) and o["verdict"] == "SKIPPED-heavy" for o in res.recs):
                    emit(u, "SKIPPED-heavy", u["why"], "plan", 0, 0, 0, [], None, "", "")
                out(f"[{n}/{total}] SKIPPED-heavy {u['id']}  ({u['why']})")
            elif kind == "resumed":
                out(f"[{n}/{total}] resumed {u['id']} ({lv})")
            elif kind == "runner-absent":
                emit(u, "SKIP", "runner_not_installed", "runner-absent", 0, 0, 0, [], None, "", "")
                out(f"[{n}/{total}] SKIP (runner_not_installed: {u['runner']}) {u['id']}")
            elif kind == "run" and k in tainted:
                # this unit ran, or was started, while the tree differed from the start identity (F1): a verdict stored under
                # the old key would be resumed by a rerun on the restored tree and could end PASS-FULL
                try:
                    os.unlink(tmp_log(k))
                except OSError:
                    pass
                CACHE_AD.abandon(u)  # CACHE-ADAPTER hook: a tainted window is never stored, never recorded
                out(f"[{n}/{total}] NOT-RUN {u['id']}  (the tree changed while it ran; no verdict is stored)")
            elif kind == "run":
                r = done_res[k]
                logrel = ""
                if r["ok"]:
                    logrel = f"logs/{len(res.recs):06d}.log"
                    os.replace(tmp_log(k), os.path.join(outdir, logrel))
                    verdict, reason, source, rc, secs = r["verdict"], r["reason"], r["source"], r["rc"], r["secs"]
                    leaked, env_names, counts, logsha = r["leaked"], r["env_names"], r["counts"], r["logsha"]
                    for note in r["notes"]:
                        out(f"[{n}/{total}] {note}")
                else:
                    verdict, reason, source, rc, secs = "ERROR", "pool_worker_failed", "runner-pool", -1, 0
                    leaked, env_names, counts, logsha = 0, [], None, ""
                    out(f"[{n}/{total}] note: the pool worker of {u['id']} failed: {r.get('why')}")
                emit(u, verdict, reason, source, rc, secs, leaked, env_names, counts, logrel, logsha)
                CACHE_AD.after_unit(u, verdict, reason, logsha)  # CACHE-ADAPTER hook: parent side, at commit, record only
                out(
                    f"[{n}/{total}] {verdict}{f' ({reason})' if reason else ''} {u['id']} {secs}s{f' leaked={leaked}' if leaked else ''}"
                )
                if verdict == "TIMEOUT":
                    out(
                        f"[{n}/{total}] TIMEOUT: no verdict exists for {u['id']}; it ran {secs} s of its {u['tmo']} s timer and was "
                        f"stopped (a declared timer is a row of config/{UNIT_TIMEOUTS}; the default is --timeout)"
                    )

        def committable(k):
            kind = todo[k][0]
            return kind in ("none", "skipped-heavy", "resumed", "runner-absent") or k in done_res

        def pick_commit():
            """The ONE unit to commit now: the lowest uncommitted index, and only when its result is in (manifest order)."""
            k = next_commit
            return k if k < total and committable(k) and (not stop or k < next_start) else None

        def start_unit(k):
            u = units[k]
            CACHE_AD.before_unit(u)  # CACHE-ADAPTER hook: parent side, key from the inputs BEFORE the unit starts
            pool.start(
                k,
                (u, u["tmo"], tmp_log(k), scratch, extras, gomodcache, gocache, cap_mb << 20),
            )
            running[k] = u

        while True:
            # 1. commit, in manifest order, every unit whose result is in; after a stop only what already ran
            while True:
                k = pick_commit()
                if k is None:
                    break
                if todo[k][0] != "none":
                    committing = k
                    commit(k)
                    committing = None
                committed.add(k)
                while next_commit in committed:
                    next_commit += 1
            if next_commit >= total:
                break
            if stop and not running:
                # a stop (identity changed): units that had finished are still committed, in manifest order
                for k in range(next_commit, next_start):
                    if k not in committed and committable(k) and todo[k][0] != "none":
                        commit(k)
                        committed.add(k)
                break
            # 2. dispatch
            if not stop:
                if jobs_arg and jobs_arg != "1" and time.time() - last_derive >= REDERIVE_EVERY_S:
                    hm = measure_host()
                    dn, _w = derive_workers(hm, _env_int("FULL_SUITE_PER_JOB_KB", DEFAULT_PER_JOB_KB))
                    limit = dn if jobs_arg == "auto" else min(int(jobs_arg), dn)
                    pause = pressure(hm)
                    last_derive = time.time()
                while next_start < total:
                    k = next_start
                    if todo[k][0] != "run":
                        next_start += 1
                        continue
                    serial_now = lanes_of[k] == LANE_SERIAL
                    if running:
                        if serial_now or any(lanes_of[j] == LANE_SERIAL for j in running):
                            break
                        if len(running) >= limit or pause is not None:
                            break
                    if started_any:  # before EVERY start, while other units run too (review r2 of PR 136, F1)
                        if not check_identity([k], "before"):
                            if running:  # they run on a moved tree: ended, never recorded
                                pool.kill_all()
                                drop_pending(running)
                                running.clear()
                            break
                    start_unit(k)
                    started_any = True
                    win.append(k)
                    next_start += 1
                    if serial_now:
                        break
            # 3. wait for a worker
            if running:
                finished = pool.wait(1.0)  # host-limit: constant poll interval in seconds of the scheduler, not a limit
                for k, r in finished:
                    done_res[k] = r
                    running.pop(k, None)
                if finished:
                    clean = check_identity(sorted(running), "after")
                    if clean:
                        win[:] = sorted(running)  # a unit that still runs was not checked at its end: it stays in the window
                    else:
                        pool.kill_all()
                        drop_pending(running)
                        running.clear()
            elif next_start >= total:
                # nothing running, nothing left to start: whatever is uncommitted cannot become committable
                for k in range(next_commit, total):
                    if k not in committed and committable(k) and todo[k][0] != "none":
                        commit(k)
                        committed.add(k)
                break
    except KeyboardInterrupt:
        interrupted = True
        if pool is not None:
            pool.kill_all()
            for k_ in list(running):
                if tmp_log is not None:
                    try:
                        os.unlink(tmp_log(k_))
                    except OSError:
                        pass
        # a unit that FINISHED but waited for the manifest-order commit is a verdict like any other: recorded now, in index
        # order, so a rerun resumes it (review r1 of PR 136, B3). Units that were still running have no verdict and are
        # NOT-RUN. (A SIGKILL or crash of the runner itself cannot do this: the rerun then runs those units again.)
        try:
            for k in sorted(done_res):
                if k not in committed and k != committing and commit is not None and todo[k][0] == "run":
                    commit(k)
                    committed.add(k)
        except BaseException as e:  # a second signal here must not lose the summary
            err(f"WARN: finished results could not all be recorded after the interrupt: {type(e).__name__}")
        out("INTERRUPTED: stopping; the summary below is partial")
    finally:
        if pool is not None:
            pool.kill_all()  # idempotent; an exception anywhere above must not leave workers or their units behind

    # ---------------------------------------------------------------- summary
    cats = {v: 0 for v in VERDICTS}
    lines = []
    exit_only = known_n = leaks = bad = nondet = 0
    for u in units:
        if not u["run"]:
            cats["SKIPPED-heavy"] += 1
            continue
        mine = [o for o in res.recs if key_ok(o, u) and o["verdict"] in EXECUTED]
        if not mine:
            cats["NOT-RUN"] += 1
            lines.append("NOT-RUN  {}".format(u["id"]))
            continue
        o = max(
            mine, key=lambda r: (RANK[r["verdict"]], r["seq"])
        )  # worst verdict; a resume never upgrades
        flip = len({r["verdict"] for r in mine}) > 1
        v = o["verdict"]
        cats[v] += 1
        kid = ""
        if v == "SKIP":
            lp_ = os.path.join(outdir, o["log"])
            body_ = file_bytes(lp_)
            txt_ = (
                body_.decode("utf-8", errors="replace")
                if body_ is not None
                and hashlib.sha256(body_).hexdigest() == o["log_sha256"]
                else None
            )
            mem_, why_ = topo_classify(u, o["reason"], txt_, topo_rows)
            if mem_ and not flip:
                for m_ in mem_:
                    topo_ok.setdefault(m_, []).append(u["id"])
            else:
                topo_bad.append(
                    f"{u['id']}: " + (why_ or "the unit's records disagree (nondeterministic)")
                )
        if v in BAD:
            lp = os.path.join(outdir, o["log"])
            body = file_bytes(lp)
            if body is not None and hashlib.sha256(body).hexdigest() == o["log_sha256"]:
                kid = match_known(
                    known_rows,
                    u["path"],
                    o["reason"],
                    body.decode("utf-8", errors="replace"),
                )
            elif known_rows:
                err(
                    f"WARN: log {lp} does not match its recorded sha256; KNOWN not applied"
                )
        if v == "PASS" and o["verdict_source"] == "exit-code-only":
            exit_only += 1
        if kid and not flip:
            known_n += 1
        elif v in BAD or flip:
            bad += 1
        if flip:
            nondet += 1
        leaks += sum(r["leaked"] for r in mine)
        if v != "PASS" or o["verdict_source"] == "exit-code-only" or flip:
            tag = f" [KNOWN {kid}]" if kid and not flip else ""
            src = " [exit-code-only]" if v == "PASS" else ""
            nd = (
                " [NONDETERMINISTIC: {}]".format("/".join(r["verdict"] for r in mine))
                if flip
                else ""
            )
            lines.append(
                "{}{}{}{}  {}  ({}) {}".format(
                    v, tag, src, nd, u["id"], o["reason"], o["log"]
                )
            )
    if sum(cats.values()) != total:
        raise Fatal(
            2, f"internal: category counts {sum(cats.values())} != units {total}"
        )
    tree_end = tree_state(root)
    if not id_changed:
        qid = quick_ident(root, subs0)
        ident_end = tree_ident(root)[0]
        if qid != qid0 or ident_unknown(qid):
            id_changed = f"at the end of the run: {ident_diff(qid0, qid)}"
        elif ident_core(ident_end) != ident_core(ident):
            id_changed = f"at the end of the run: {ident} -> {ident_end}"
    summ = [
        f"full-suite summary  sha={sha} tree={tree} ctx={ctx} mode={mode} root={root}",
        cline,
        f"units={total} (run in this mode={sum(u['run'] for u in units)}, heavy not run={sum(not u['run'] for u in units)}); known-failures table: {known_state} ({known})",
    ]
    for v in VERDICTS:
        summ.append(f"{v:<14} {cats[v]}")
    summ.append(
        f"PASS with verdict_source=exit-code-only (no suite summary recognised): {exit_only}"
    )
    summ.append(
        f"KNOWN (failing, matched to an open row of the CURRENT table): {known_n}"
    )
    summ.append(
        f"NONDETERMINISTIC (records of one key disagree; the worst verdict counts): {nondet}"
    )
    summ.append(f"leaked processes killed after their unit: {leaks}")
    summ.append(topo_line)
    # Topology map (section 11.4.135): the gap lines are printed in EVERY run, mapped or not, so the release
    # changelog can enumerate them; a mapped row whose unit ran and no longer skipped is STALE (listed, not fatal).
    run_paths = {u["path"] for u in units if u["run"]}
    stale_rows = sorted(p_ for p_ in topo_rows if p_ in run_paths and p_ not in topo_ok)
    summ.append(
        f"topology map: {topo_map} ({topo_state}) sha256={topo_sha}; mapped SKIP member(s)={len(topo_ok)} unmapped SKIP unit(s)={len(topo_bad)} stale row(s)={len(stale_rows)}"
    )
    for p_ in sorted(topo_ok):
        r_, ev_, ti_ = topo_rows[p_]
        summ.append(f"TOPOLOGY-SKIP  {p_}  reason={r_}  item={ti_}  evidence: {ev_}")
    for b_ in topo_bad:
        summ.append("UNMAPPED-SKIP  " + b_)
    for p_ in stale_rows:
        summ.append(f"STALE topology row (the unit ran and did not skip; remove or re-verify the row): {p_}")
    for g in gaps:
        summ.append("TOPOLOGY GAP (allowed): " + g)
    summ.append(f"identity of the code that ran: {ident}")
    for d_ in dirty:
        summ.append("DIRTY (differs from HEAD / the recorded submodule commits): " + d_)
    summ.append(
        f"members also run alone because their covering script discards their exit status: {sum(1 for u in units if u.get('alone'))}"
    )
    ex = excluded_rows(rows)
    summ.append(
        f"EXCLUDED (manifest rows never run; reviewed set pinned by {lock_path}): {len(ex)}"
    )
    for p_, note in ex:
        summ.append(f"EXCLUDED  {p_}  ({note})")
    if ex:
        lk_ = read_excl_lock(lock_path)
        summ.append(
            "EXCLUDED set last accepted_by: {}{}".format(
                last_acceptor(lk_[2]) if lk_ else None,
                " -- NOT OPERATOR-ACCEPTED: " + excl_who if excl_who else "",
            )
        )
    if id_changed:
        summ.append(
            f"IDENTITY CHANGED {id_changed} (the units after the change did not run the commit this run names)"
        )
    if tree_end != tree:
        summ.append(
            f"TREE CHANGED during the run (start {tree[:12]}, end {tree_end[:12]}): a suite wrote into the repository"
        )
    summ.append("--- non-PASS, nondeterministic and exit-code-only units")
    summ.extend(lines)
    with open(os.path.join(outdir, "summary.txt"), "w") as fh:  # io: write
        # one escaping function for every line of the evidence file and of stdout (review r3 H3)
        fh.write("".join(esc_out(entry) + "\n" for entry in summ))
    for entry in summ:
        out(entry)
    try:
        if CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree) == "interrupted":  # CACHE-ADAPTER hook (N1): the only store write, after the end-of-run identity comparison
            interrupted = True  # r3 P1: an interrupt that stopped the seal ends the run like any other interrupt
            out("INTERRUPTED: the cache store was not (completely) written; no verdict was reused")
    except KeyboardInterrupt:  # backstop (r3 P1): an interrupt that reaches here still ends in the RESULT line, status of an interrupted run
        interrupted = True
        out("INTERRUPTED: the cache store was not (completely) written; no verdict was reused")
    CACHE_AD.finish(out)  # CACHE-ADAPTER hook: one summary line, nothing else
    cache_fail = CACHE_AD.verify_failure()  # CACHE-ADAPTER hook: verify mode only; decided BEFORE the RESULT line
    tail = f"SKIP={cats['SKIP']} exit-code-only-PASS={exit_only} KNOWN={known_n} NONDETERMINISTIC={nondet}; {len(ex)} excluded (listed in summary.txt); {ident}"
    nf = " -- not a section 11.4.40 full retest"
    if cache_fail:  # CACHE-ADAPTER hook: the RESULT line and the exit status must agree
        out(f"RESULT: FAIL (verdict-cache verify: {cache_fail}; {tail})")
        return 1
    if id_changed:
        out(
            "RESULT: FAIL ({}identity changed during the run {}; {})".format(
                "repository tree changed during the run; " if tree_end != tree else "",
                id_changed,
                tail,
            )
        )
        return 1
    if bad:
        out(
            f"RESULT: FAIL ({bad} unexplained FAIL/TIMEOUT/ERROR/NONDETERMINISTIC; {tail})"
        )
        return 1
    if tree_end != tree:
        out(f"RESULT: FAIL (repository tree changed during the run; {tail})")
        return 1
    if gaps:
        out(
            f"RESULT: PARTIAL-TOPOLOGY ({len(gaps)} topology gap(s) allowed by --allow-topology-gaps; {tail}){nf}"
        )
        return 8
    if interrupted or cats["NOT-RUN"]:
        out(
            f"RESULT: PARTIAL-NOT-RUN ({cats['NOT-RUN']} unit(s) not run{', interrupted' if interrupted else ''}; {tail}){nf}"
        )
        return 4
    if cats["SKIPPED-heavy"]:
        out(
            f"RESULT: PARTIAL-DEFAULT-SET ({cats['SKIPPED-heavy']} heavy unit(s) NOT run; {tail}){nf}; run with --include-heavy"
        )
        return 5
    topo_gaps = bool(cats["SKIP"]) and not topo_bad and bool(topo_ok)
    if cats["SKIP"] and not topo_gaps:
        out(
            f"RESULT: PARTIAL-SKIPS ({cats['SKIP']} unit(s) SKIPPED, listed in summary.txt; {tail}){nf}"
        )
        return 6
    if dirty:
        out(
            f"RESULT: PARTIAL-DIRTY-TREE ({len(dirty)} difference(s) from HEAD / the recorded submodule commits, listed in summary.txt: the code that ran is not the commit; {tail}){nf}"
        )
        return 10
    if excl_who:
        out(f"RESULT: PARTIAL-EXCLUSIONS-UNACCEPTED ({excl_who}; {tail}){nf}")
        return 11
    if known_n:
        out(
            f"RESULT: PASS-FULL-WITH-KNOWN (every unit run, {'none skipped' if not topo_gaps else str(len(topo_ok)) + ' mapped topology gap(s) skipped'}; {known_n} FAIL/TIMEOUT/ERROR matched to open rows of the known-failures table; {tail}){nf}"
        )
        return 7
    if topo_gaps:
        # Only the committed map is the reviewed one; any other file named by --topology-map is labelled external, so the
        # release record (which reads this very wording) refuses it (review F1).
        map_word = (
            "reviewed"
            if os.path.realpath(topo_map)
            == os.path.realpath(os.path.join(root, "config", "full_suite_topology_skips.tsv"))
            else "external"
        )
        map_note = "" if map_word == "reviewed" else " (NOT the committed reviewed one)"
        out(
            f"RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS (every unit run; {cats['SKIP']} SKIP unit(s), all {len(topo_ok)} skipped member(s) on the {map_word} topology map{map_note} {topo_map} sha256={topo_sha}, each with the reported reason; {len(topo_ok)} mapped topology gap(s) listed as TOPOLOGY-SKIP lines; no unexplained FAIL/TIMEOUT/ERROR; {tail})"
        )
        return 13
    out(
        f"RESULT: PASS-FULL (every unit run, none skipped, no unexplained FAIL/TIMEOUT/ERROR; {tail})"
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Fatal as e:
        err(f"run_full_suite: {e}")
        if e.code == 3:
            out(f"RESULT: MANIFEST-MISMATCH ({e})")
        sys.exit(e.code)
