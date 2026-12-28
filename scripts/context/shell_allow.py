#!/usr/bin/env python3
"""shell_allow.py - allow-list classifier for Bash commands (context-efficiency plan, WP3 structural replacement).

Purpose : decide, from the command text alone, whether a Bash command is `safe` or `unknown` for the shadow router.
          `safe` is a positive statement and is made ONLY when ALL of these hold:
            1. the whole text parses under the small grammar below (words, single and double quotes without any
               expansion, the separators ; && || | & and newline, the redirects 2>&1, >&2, >/dev/null, </path);
            2. every simple command starts with a word that is on the allow-list;
            3. the arguments of that command have the shape the allow-list models for it (a table of options and
               positional forms; an option whose value is the next word may not take a word that starts with `-`;
               ps takes one word of an exact list, awk one fixed program shape, date a fixed option list and a `+FORMAT`).
               A word with an unquoted glob character or a leading `~` is `unknown` unless the verb only lists, counts or
               prints names (echo ls wc du stat): the shell turns it into other words (options, secret paths, a second file
               for a writer such as `uniq a b`). GENERAL RULE: when in doubt the answer is `unknown`; a doubtful verb or
               option is left out, not modelled (touch, mkdir, git add/fetch, grep -r, kubectl, npx, go ...).
          The tables are exercised against the real programs by tests/context/shell_allow_realprog.py over a stratified
          sample and a list of pinned effect shapes; that is a sample, not a proof.
          "safe" means: the text starts no unlisted program, writes no file of the project and opens no connection as far as the tables
          and that sample can show. A listed tool may still create its OWN first-use state (a podman storage database and the
          setuid newuidmap helper, `podman --version` creating a config directory, a gh device-id file, a java hsperfdata
          file under /tmp); that is a documented residual, not modelled. It does NOT mean the OUTPUT is free of secrets (git log -p, ps -ef, a tracked .env), a
          listed network client (gh) or `systemctl status` may still reach a network, and a helper named in repository
          configuration (diff.external, textconv, a pager) is outside the text.
          EVERYTHING else is `unknown`: an unlisted command, an unlisted option, an expansion ($, `, ~ in a command
          word, brace or glob in a command word), a comment, a heredoc, a function, a group, a keyword (if, for, case,
          time, !), a prefix assignment, a wrapper (sudo, env, timeout, xargs, nohup), an interpreter, a gate script
          that is given any argument or follows a `cd`, a redirect to a file, text outside printable ASCII outside quotes, a quote that
          does not close. Silence is never safe: the caller must treat `unknown` as "this tool does not know" and keep
          the enforcing layers (the deny hooks) in charge.
Why     : a text DENY-list cannot be complete (three review rounds of PR 152 found new spellings each round). An
          allow-list inverts the default: what is not modelled is flagged, so a new spelling is flagged until someone
          proves it harmless and adds it.
Usage   : import (router.py loads it by path); or `shell_allow.py [--json] 'COMMAND'` prints the verdict.
Exit    : 0 safe, 1 unknown (command line use).
Pure    : standard library only, no file system, network or process access, no model call.
Limits  : see docs/scripts/shell_allow.md (residuals): glob expansion can yield option-like file names, PATH shims, secret output,
          shell options and functions of the calling shell are outside the text, `jq`/`awk`/`sed` programs are accepted
          only in the narrow forms checked below.
See also: docs/scripts/shell_allow.md, tests/context/shell_allow_cases.py, tests/context/shell_allow_fuzz.py
"""
import json
import re
import sys

MAX_CHARS = 20000
MAX_COMMANDS = 200
MAX_WORDS = 2000


class Reject(Exception):
    """kind 'syntax' = bash itself would refuse the text (a quote that does not close); 'unsupported' = outside the grammar."""

    def __init__(self, kind, why):
        Exception.__init__(self, why)
        self.kind, self.why = kind, why


class Exp(str):
    """a word that holds a plain variable expansion ($NAME or ${NAME}); its text is kept as written."""


class Pat(Exp):
    """a word with an UNQUOTED glob character (`*`, `?`, `[`) or a leading `~`: the shell turns it into any number of other words,
    options and secret paths included, so only a short list of verbs (GLOB_SAFE) accepts it as an operand."""


VAR = re.compile(r"\$(?:[A-Za-z_][A-Za-z0-9_]*|\{[A-Za-z_][A-Za-z0-9_]*\})")
UNQUOTED = set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_@%+=:,./~*?[]^!-")


def tokenize(text):
    """-> list of tokens: ("w", value, quoted) | ("op", ";"|"&&"|"||"|"|"|"&") | ("r", fd, op) for >, >>, <, >&, <&."""
    if len(text) > MAX_CHARS:
        raise Reject("unsupported", "too long")
    for ch in text:
        o = ord(ch)
        if (o < 32 and ch not in "\n\t") or o == 127:
            raise Reject("unsupported", "control character")
    toks, buf, quoted, i, n = [], [], False, 0, len(text)
    have = False                          # a word is being built (an empty quoted string `''` is a word)
    exp = False
    glob = False

    def flush():
        nonlocal buf, quoted, have, exp, glob
        if have:
            w = "".join(buf)
            toks.append(("w", Pat(w) if glob and w != "[" else Exp(w) if exp else w, quoted))
        buf, quoted, have, exp, glob = [], False, False, False, False

    while i < n:
        c = text[i]
        if c in " \t":
            flush()
            i += 1
        elif c == "\n":
            flush()
            toks.append(("op", "\n"))
            i += 1
        elif c == "'":
            j = text.find("'", i + 1)
            if j < 0:
                raise Reject("syntax", "unterminated single quote")
            buf.append(text[i + 1:j])
            have = quoted = True
            i = j + 1
        elif c == '"':
            j = text.find('"', i + 1)
            if j < 0:
                raise Reject("syntax", "unterminated double quote")
            body, k = text[i + 1:j], 0
            while k < len(body):
                if body[k] == "$":
                    m = VAR.match(body, k)
                    if not m:
                        raise Reject("unsupported", "expansion other than a plain variable inside double quotes")
                    exp = True
                    k = m.end()
                elif body[k] in "`\\":
                    raise Reject("unsupported", "escape or command substitution inside double quotes")
                else:
                    k += 1
            buf.append(body)
            have = quoted = True
            i = j + 1
        elif c in "<>&|;":
            two = text[i:i + 2]
            if c in "<>" and have and not quoted and "".join(buf).isdigit() and len(buf) <= 2:
                fd = "".join(buf)
                buf, have = [], False
            else:
                flush()
                fd = ""
            if two == "&&":
                toks.append(("op", "&&"))
                i += 2
            elif two == "||":
                toks.append(("op", "||"))
                i += 2
            elif c == ";" and two != ";;":
                toks.append(("op", ";"))
                i += 1
            elif c == "|" and two not in ("|&",):
                toks.append(("op", "|"))
                i += 1
            elif c == "&" and two not in ("&>", "&;"):
                toks.append(("op", "&"))
                i += 1
            elif two == ">>":
                toks.append(("r", fd, ">>"))
                i += 2
            elif two in (">&", "<&"):
                toks.append(("r", fd, two))
                i += 2
            elif c in "<>" and two not in ("<<", "<(", ">(", "<>", ">|"):
                toks.append(("r", fd, c))
                i += 1
            else:
                raise Reject("unsupported", "operator " + two)
        elif c == "$":
            m = VAR.match(text, i)
            if not m:
                raise Reject("unsupported", "expansion other than a plain variable")
            buf.append(m.group(0))
            have = exp = True
            i = m.end()
        elif c == "#":
            if have:                      # in the middle of a word `#` is an ordinary character
                buf.append(c)
                i += 1
            else:                         # a comment: up to the end of the line (the newline itself is kept)
                j = text.find("\n", i)
                i = n if j < 0 else j
        elif c in UNQUOTED:
            if c in "*?[" or (c == "~" and not have):
                glob = True
            buf.append(c)
            have = True
            i += 1
        elif ord(c) > 127:
            raise Reject("unsupported", "non-ASCII outside quotes")
        else:
            raise Reject("unsupported", "character %r outside quotes" % c)
        if len(toks) > MAX_WORDS:
            raise Reject("unsupported", "too many words")
    flush()
    return toks


def parse(toks):
    """-> list of simple commands {argv, redirs, op}; Reject on any shape the grammar does not allow.  A newline may stand
    for an empty command (blank lines, a newline after `;`, `&&`, `||` or `|`); a `;`, `&&`, `||`, `|` or `&` may not."""
    cmds, cur, redirs, pending = [], [], [], None
    for t in toks:
        if t[0] == "w":
            if pending is not None:
                redirs.append((pending[0], pending[1], t[1]))
                pending = None
            else:
                cur.append(t[1])
        elif t[0] == "r":
            if pending is not None:
                raise Reject("unsupported", "two redirect operators in a row")
            pending = (t[1], t[2])
        else:
            if pending is not None:
                raise Reject("unsupported", "redirect without a target")
            if not cur:
                if redirs:
                    raise Reject("unsupported", "redirect without a command")
                if t[1] == "\n":
                    continue
                raise Reject("unsupported", "empty command")
            cmds.append({"argv": cur, "redirs": redirs, "op": t[1]})
            cur, redirs = [], []
    if pending is not None:
        raise Reject("unsupported", "redirect without a target")
    if cur:
        cmds.append({"argv": cur, "redirs": redirs, "op": ";"})
    elif redirs:
        raise Reject("unsupported", "redirect without a command")
    if not cmds:
        raise Reject("unsupported", "no command")
    if len(cmds) > MAX_COMMANDS:
        raise Reject("unsupported", "too many commands")
    return cmds


# ---------------------------------------------------------------- redirects
def redirect_ok(fd, op, target):
    if op in (">&", "<&"):
        return re.fullmatch(r"[0-9]|-", target) is not None
    if op == ">" or op == ">>":
        return target in ("/dev/null", "/dev/stderr", "/dev/stdout")
    if op == "<":
        if target == "/dev/null":
            return True
        return re.fullmatch(r"[A-Za-z0-9_./~-]{1,300}", target) is not None and ".." not in target.split("/") \
            and not target.startswith("/dev/") and not secret_word(target)
    return False


# ---------------------------------------------------------------- option modelling
def value_ok(v):
    """a value taken from the NEXT word must not look like an option (a program may read `--output=f` as an option, not a value),
    except a negative number (`head -n -5`)."""
    return not v.startswith("-") or re.fullmatch(r"-[0-9]{1,9}", v) is not None


def scan(args, short="", short_arg="", longs=None, digits=False, pos_min=0, pos_max=None, pos_ok=None):
    """Check args against a flag model.  short: letters that are flags; short_arg: letters that take a value (the rest of
    the cluster or the next word); longs: {name: None|"arg"|"num"|"opt"} (`--name`, `--name=VALUE`, a value-taking long
    option may take the next word); digits: -NUM allowed.  Returns the positional list, or None when anything is not modelled."""
    longs = longs or {}
    pos, i, n = [], 0, len(args)
    while i < n:
        a = args[i]
        if a == "--":
            pos += args[i + 1:]
            break
        if a == "-" or not a.startswith("-"):
            pos.append(a)
            i += 1
            continue
        if a.startswith("--"):
            name, eq, val = a[2:].partition("=")
            kind = longs.get(name, False)
            if kind is False:
                return None
            if kind is None:
                if eq:
                    return None
            elif kind == "num":
                if eq:
                    if not re.fullmatch(r"[0-9]{1,9}", val):
                        return None
                else:
                    i += 1
                    if i >= n or not re.fullmatch(r"[0-9]{1,9}", args[i]):
                        return None
            elif kind == "arg":
                if not eq:
                    i += 1
                    if i >= n or not value_ok(args[i]):
                        return None
            # kind == "opt": value only through =
            i += 1
            continue
        if digits and re.fullmatch(r"-[0-9]{1,6}", a):
            i += 1
            continue
        k = 1
        while k < len(a):
            ch = a[k]
            if ch in short:
                k += 1
            elif ch in short_arg:
                if k + 1 >= len(a):           # the value is the next word (otherwise it is glued to the letter)
                    i += 1
                    if i >= n or not value_ok(args[i]):
                        return None
                break
            else:
                return None
        i += 1
    if len(pos) < pos_min or (pos_max is not None and len(pos) > pos_max):
        return None
    if pos_ok is not None and not all(pos_ok(p) for p in pos):
        return None
    return pos


ANY = lambda p: True                                     # noqa: E731
NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.+-]{0,100}")


def m_simple(**kw):
    return lambda args: scan(args, **kw) is not None


def v_echo(args):
    i = 0
    while i < len(args) and re.fullmatch(r"-[neE]+", args[i]):
        i += 1
    return True


PRINTF_SPEC = re.compile(r"%(?:%|[-+ #0]?[0-9]{0,3}(?:\.[0-9]{1,3})?[sdiouxXcfeEgG])")


def v_printf(args):
    """printf with a plain format: -v is unknown, and so is every % conversion outside a fixed list (bash `%n` assigns a variable, `%(..)T` reads the clock)."""
    if not args or args[0].startswith("-"):
        return False
    return PRINTF_SPEC.sub("", args[0]).count("%") == 0


def v_true(args):
    return True


def v_cd(args):
    p = scan(args, short="PLe@", pos_max=1)
    return p is not None


def v_test(args):
    """test / [ with plain operands only: no -v, no arithmetic operands, no quoted subscript."""
    a = list(args)
    if a and a[-1] == "]":
        a = a[:-1]
    ops = {"-f", "-d", "-e", "-r", "-w", "-x", "-s", "-n", "-z", "-L", "-h", "-p", "-S", "-b", "-c", "-g", "-k", "-u", "-O", "-G",
           "=", "==", "!=", "-eq", "-ne", "-lt", "-le", "-gt", "-ge", "-nt", "-ot", "-ef", "!", "(", ")", "-a", "-o", "<", ">"}
    for w in a:
        if w in ops:
            continue
        if not re.fullmatch(r"[A-Za-z0-9_@%+:,./~*?^{}-]{0,300}", w) or w.startswith("-v") or w == "-R":
            return False
    return True


def v_sleep(args):
    return len(args) == 1 and re.fullmatch(r"[0-9]{1,6}(?:\.[0-9]{1,3})?[smhd]?", args[0]) is not None


DATE_OPTS = frozenset(["-u", "--utc", "--universal", "-I", "-Idate", "-Ihours", "-Iminutes", "-Iseconds", "-Ins", "--iso-8601", "-R", "--rfc-email"])


def v_date(args):
    """options from a fixed list (`-I` takes its value only attached) and at most one `+FORMAT` operand; a bare operand is a time to SET."""
    pos = [x for x in args if x not in DATE_OPTS]
    return all(x in DATE_OPTS or x.startswith("+") for x in args) and len(pos) <= 1


def v_seq(args):
    p = scan(args, short="w", short_arg="fs", digits=False, pos_min=1, pos_max=3, pos_ok=lambda x: re.fullmatch(r"-?[0-9.]{1,20}", x) is not None)
    return p is not None


def v_which(args):
    p = scan(args, short="a", pos_min=1, pos_ok=lambda x: NAME.fullmatch(x) is not None)
    return p is not None


def v_type(args):
    p = scan(args, short="aftpP", pos_min=1, pos_ok=lambda x: NAME.fullmatch(x) is not None)
    return p is not None


def v_command(args):
    # only `command -v NAME` / `command -V NAME`
    return len(args) >= 2 and args[0] in ("-v", "-V") and all(NAME.fullmatch(x) for x in args[1:])


def v_tr(args):
    return scan(args, short="cdsC", pos_min=1, pos_max=2) is not None


def v_uniq(args):
    return scan(args, short="cdiuD", short_arg="fsw", pos_max=1) is not None


def v_sort(args):
    return scan(args, short="nrubdiMhsVcCmzf", short_arg="tkST", longs={"reverse": None, "numeric-sort": None, "unique": None, "version-sort": None}) is not None


def v_cut(args):
    return scan(args, short="sz", short_arg="dfcb", longs={"complement": None}) is not None


def v_diff(args):
    return scan(args, short="uqbBwicsEyaTt", short_arg="UC", longs={"brief": None, "unified": "opt", "ignore-all-space": None,
                "ignore-case": None, "no-dereference": None, "color": "opt", "side-by-side": None}) is not None


def v_cmp(args):
    return scan(args, short="lsb", short_arg="in", pos_min=2, pos_max=2) is not None


def v_md5(args):
    return scan(args, short="bctqw", longs={"check": None, "binary": None, "text": None, "quiet": None, "status": None, "warn": None}) is not None


def v_stat(args):
    return scan(args, short="LftZ", short_arg="c", longs={"format": "arg", "printf": "arg", "dereference": None, "file-system": None, "terse": None}) is not None


def v_file(args):
    return scan(args, short="bhiLs", pos_min=1) is not None


def v_du(args):
    return scan(args, short="ahsckmxLSbH", short_arg="d", longs={"summarize": None, "human-readable": None, "total": None, "max-depth": "num",
                "apparent-size": None}) is not None


def v_df(args):
    return scan(args, short="hTkPilaH", longs={"human-readable": None}) is not None


def v_free(args):
    return scan(args, short="hmgkbtwl", longs={"human": None}) is not None


PS_ARGS = frozenset(["aux", "axu", "ax", "-ef", "-e", "-A", "-ae"])


def v_ps(args):
    """an exact list of argument words: BSD `e` and UNIX `e` after `u`/`x` print the ENVIRONMENT of other processes, so every
    other spelling is unknown (the table is not modelled)."""
    return len(args) == 0 or (len(args) == 1 and args[0] in PS_ARGS)


def v_ls(args):
    return scan(args, short="adlAhFRrStu1ciGgLnopqsvXxbBCDfHkmNQTUZ", short_arg="Iw", longs={
        "all": None, "almost-all": None, "human-readable": None, "classify": None, "recursive": None, "reverse": None, "directory": None,
        "color": "opt", "group-directories-first": None, "time-style": "arg", "si": None, "dereference": None, "inode": None, "size": None}) is not None


def v_cat(args):
    return scan(args, short="nbsAEeTtuv", longs={"number": None, "show-all": None, "squeeze-blank": None, "number-nonblank": None, "show-ends": None}) is not None


def v_head(args):
    return scan(args, short="qvz", short_arg="nc", digits=True, longs={"lines": "num", "bytes": "num", "quiet": None, "verbose": None}) is not None


def v_tail(args):
    return scan(args, short="qvzfF", short_arg="nc", digits=True, longs={"lines": "num", "bytes": "num", "quiet": None, "verbose": None, "follow": "opt"}) is not None


def v_wc(args):
    return scan(args, short="lwcmL", longs={"lines": None, "words": None, "bytes": None, "chars": None, "max-line-length": None}) is not None


def v_basename(args):
    return scan(args, short="az", short_arg="s", pos_min=1) is not None


def v_dirname(args):
    return scan(args, short="z", pos_min=1) is not None


def v_realpath(args):
    return scan(args, short="emsLP", longs={"relative-to": "arg"}, pos_min=1) is not None


def v_readlink(args):
    return scan(args, short="femnqsvz", pos_min=1) is not None


def v_noargs(args):
    return scan(args, short="", longs={}) is not None and not [a for a in args if not a.startswith("-")]


def v_id(args):
    return scan(args, short="ugGnrZ", pos_max=1) is not None


def v_uname(args):
    return scan(args, short="asnrvmpio", longs={}) is not None and not [a for a in args if not a.startswith("-")]


def v_hostname(args):
    return not args or (len(args) == 1 and args[0] in ("-s", "-f", "-i", "-I"))


def v_uptime(args):
    return scan(args, short="ps") is not None


GREP_SHORT = "EFGPivwxcLloqshHaIUzZTbnV"       # no -r/-R: a recursive search reads dotfiles such as .env
GREP_ARG = "efmABC"
GREP_LONG = {"ignore-case": None, "invert-match": None, "word-regexp": None, "line-regexp": None, "count": None,
             "files-with-matches": None, "files-without-match": None, "only-matching": None, "quiet": None, "silent": None,
             "no-messages": None, "line-number": None, "with-filename": None, "no-filename": None, "extended-regexp": None,
             "fixed-strings": None, "basic-regexp": None, "perl-regexp": None, "color": "opt", "colour": "opt", "include": "arg",
             "exclude": "arg", "exclude-dir": "arg", "max-count": "num", "after-context": "num", "before-context": "num", "context": "num",
             "text": None, "null": None, "binary-files": "arg", "regexp": "arg", "file": "arg", "no-ignore-case": None, "null-data": None}


def v_grep(args):
    return scan(args, short=GREP_SHORT, short_arg=GREP_ARG, digits=True, longs=GREP_LONG) is not None


RG_SHORT = "ivnclLoqshHwxFSaUPV"
RG_ARG = "eftgABCmjTEM"
RG_LONG = {"files": None, "count": None, "files-with-matches": None, "files-without-match": None,
           "line-number": None, "ignore-case": None, "smart-case": None, "fixed-strings": None, "word-regexp": None, "glob": "arg",
           "type": "arg", "type-not": "arg", "max-count": "num", "no-heading": None, "heading": None, "color": "arg", "only-matching": None,
           "context": "num", "after-context": "num", "before-context": "num", "no-line-number": None, "with-filename": None,
           "no-filename": None, "invert-match": None, "multiline": None, "max-depth": "num", "follow": None, "sort": "arg", "stats": None,
           "regexp": "arg", "no-messages": None, "quiet": None, "case-sensitive": None, "line-regexp": None, "column": None, "vimgrep": None}


def v_rg(args):
    return scan(args, short=RG_SHORT, short_arg=RG_ARG, longs=RG_LONG) is not None


FIND_ARITY = {"-name": 1, "-iname": 1, "-path": 1, "-ipath": 1, "-wholename": 1, "-iwholename": 1, "-regex": 1, "-type": 1, "-maxdepth": 1,
              "-mindepth": 1, "-mtime": 1, "-atime": 1, "-ctime": 1, "-mmin": 1, "-newer": 1, "-size": 1, "-perm": 1, "-user": 1, "-group": 1,
              "-print": 0, "-print0": 0, "-prune": 0, "-o": 0, "-a": 0, "-and": 0, "-or": 0, "-not": 0, "!": 0, "(": 0, ")": 0, "-empty": 0,
              "-readable": 0, "-writable": 0, "-executable": 0, "-depth": 0, "-xdev": 0, "-mount": 0, "-true": 0, "-false": 0, "-follow": 0,
              "-L": 0, "-H": 0, "-P": 0, "-lname": 1, "-nouser": 0, "-nogroup": 0}


def v_find(args):
    i, n = 0, len(args)
    while i < n and args[i] in ("-L", "-H", "-P"):
        i += 1
    while i < n and not args[i].startswith("-") and args[i] not in ("!", "(", ")"):
        i += 1                            # start paths
    while i < n:
        a = args[i]
        k = FIND_ARITY.get(a)
        if k is None:
            return False                  # -exec, -execdir, -ok, -okdir, -delete, -fprint*, -fls and anything else unknown
        i += 1 + k
        if i > n:
            return False
    return True


JQ_LONG = {"raw-output": None, "compact-output": None, "slurp": None, "null-input": None, "exit-status": None, "sort-keys": None,
           "raw-input": None, "join-output": None, "tab": None, "indent": "num", "arg": "x2", "argjson": "x2", "monochrome-output": None,
           "color-output": None, "ascii-output": None, "slurpfile": "x2", "rawfile": "x2", "seq": None, "stream": None}


def v_jq(args):
    pos, i, n = [], 0, len(args)
    while i < n:
        a = args[i]
        if a == "--":
            pos += args[i + 1:]
            break
        if a.startswith("--"):
            name, eq, val = a[2:].partition("=")
            kind = JQ_LONG.get(name, False)
            if kind is False or (eq and kind != "num"):
                return False
            if kind == "x2":
                i += 3
            elif kind == "num" and not eq:
                i += 2
            else:
                i += 1
            if i > n:
                return False
            continue
        if a.startswith("-") and len(a) > 1:
            if not re.fullmatch(r"-[rceSsnMCRjaf]+", a):
                return False
            if "f" in a[1:]:
                return False              # -f FILE: the program is a file the text does not show
            i += 1
            continue
        pos.append(a)
        i += 1
    if not pos:
        return False
    return re.search(r"(?<!\w)(?:env|ENV|input_filename)(?!\w)", pos[0]) is None


# awk is accepted in ONE narrow shape only (round 3: gawk opens /inet sockets, reads ENVIRON and rewrites ARGV, so a blacklist cannot close it):
# an optional `NR` comparison, then `{ print }` with field references. Operands are plain relative or absolute file names.
AWK_FIELD = r"\$(?:[0-9]{1,2}|NF)"
AWK_PROG = re.compile(r"(?:NR\s?(?:==|<=|>=|<|>)\s?[0-9]{1,6}\s?)?\{\s?print(?:\s" + AWK_FIELD + r"(?:\s?,\s?" + AWK_FIELD + r")*)?\s?\}")
AWK_SEP = re.compile(r"-F(?:[^A-Za-z0-9\\\s'\"$`]|[:,;|])")


def v_awk(args):
    i, n = 0, len(args)
    while i < n and AWK_SEP.fullmatch(args[i]) and len(args[i]) == 3:
        i += 1
    if i < n and args[i] == "-F" and i + 1 < n and re.fullmatch(r"[:,;|/ \t.-]", args[i + 1]):
        i += 2
    if i >= n or AWK_PROG.fullmatch(args[i]) is None:
        return False
    return all(re.fullmatch(r"[A-Za-z0-9_./-]{1,300}", x) and not x.startswith("-") and not x.startswith("/") and "inet" not in x and ".." not in x.split("/")
               for x in args[i + 1:])


_ADDR = r"(?:[0-9]+|\$|/[A-Za-z0-9_ .,:^$*-]{0,60}/)"
_PAT = r"(?:[A-Za-z0-9_ .,:^$*+?(){}-]|\[\^?[A-Za-z0-9_ .,:-]{1,30}\])"
_SUBST = r"s(?P<d>[/|#])" + _PAT + r"{0,80}(?P=d)(?:[A-Za-z0-9_ .,:&-]|\\[0-9])" + r"{0,80}(?P=d)[gpiI0-9]{0,4}"
_STMT = re.compile(r"[ \t]*(?:" + _ADDR + r"(?:," + _ADDR + r")?!?[ \t]*)?(?:[pdq=]|" + _SUBST + r")[ \t]*")


def sed_prog_ok(p):
    """a program made only of address + p/d/q/= statements and s/PAT/REPL/FLAGS statements (flags g p i I digits: never e or w),
    each s command closed by its own delimiter, statements joined by `;`."""
    pos, n = 0, len(p)
    if n == 0:
        return False
    while pos < n:
        m = _STMT.match(p, pos)
        if not m or m.end() == pos:
            return False
        pos = m.end()
        if pos < n:
            if p[pos] != ";":
                return False
            pos += 1
            if pos >= n:
                return False
    return True


def v_sed(args):
    progs, files, i, n, seen_prog = [], [], 0, len(args), False
    while i < n:
        a = args[i]
        if a == "--":
            files += args[i + 1:]
            break
        if a in ("-e", "--expression") and i + 1 < n:
            progs.append(args[i + 1])
            seen_prog = True
            i += 2
            continue
        if re.fullmatch(r"-[nErsu]+", a) or a in ("--quiet", "--silent", "--regexp-extended", "--separate", "--unbuffered", "--null-data"):
            i += 1
            continue
        if a.startswith("-") and a != "-":
            return False                  # -i, -f, -z? --in-place, --file, -s? (unlisted)
        if not seen_prog and not progs:
            progs.append(a)
            seen_prog = True
        else:
            files.append(a)
        i += 1
    return bool(progs) and all(sed_prog_ok(p) for p in progs)


# ---------------------------------------------------------------- git
GIT_GLOBAL_FLAGS = {"--no-pager", "-P", "--no-optional-locks", "--no-replace-objects", "--literal-pathspecs", "--bare"}
GIT_REMOTE = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,60}")
GIT_LOG_LONG = {"oneline": None, "graph": None, "decorate": "opt", "all": None, "stat": "opt", "name-only": None, "name-status": None,
                "no-merges": None, "merges": None, "first-parent": None, "reverse": None, "abbrev-commit": None, "no-color": None,
                "color": "opt", "patch": None, "max-count": "num", "since": "arg", "until": "arg", "after": "arg", "before": "arg",
                "author": "arg", "committer": "arg", "grep": "arg", "format": "arg", "pretty": "opt", "shortstat": None, "numstat": None,
                "summary": None, "no-patch": None, "date": "arg", "relative-date": None, "follow": None, "no-decorate": None,
                "full-history": None, "ancestry-path": None, "branches": "opt", "tags": "opt", "remotes": "opt", "cherry-pick": None,
                "left-right": None, "diff-filter": "arg", "skip": "num", "topo-order": None, "date-order": None, "no-abbrev-commit": None,
                "abbrev": "opt", "stdin": None, "source": None, "check": None, "raw": None, "unified": "opt",
                "name-status-only": None, "exit-code": None, "quiet": None, "cached": None, "staged": None, "no-renames": None,
                "find-renames": "opt", "word-diff": "opt", "ignore-all-space": None, "ignore-space-change": None, "minimal": None,
                "histogram": None, "patience": None, "no-ext-diff": None, "relative": "opt", "dirstat": "opt", "compact-summary": None,
                "ignore-blank-lines": None, "function-context": None, "textconv": False}
GIT_DIFF_LONG = dict(GIT_LOG_LONG)


def git_flags(**kw):
    return dict(short="pnsuwMCRbaq", short_arg="UGSn", digits=True, **kw)


def v_git(args):
    i, n = 0, len(args)
    while i < n:
        a = args[i]
        if a in GIT_GLOBAL_FLAGS:
            i += 1
        elif a == "-C" and i + 1 < n and re.fullmatch(r"[A-Za-z0-9_./~-]{1,300}", args[i + 1]):
            i += 2
        else:
            break
    if i >= n:
        return False
    sub, rest = args[i], args[i + 1:]
    if any("%" in x for x in rest):
        return False                      # any placeholder: %G.. %+G.. %(signature) start gpg on a signed commit; no custom format is modelled
    if sub in ("log", "show", "diff", "whatchanged"):
        return scan(rest, longs=GIT_LOG_LONG, **git_flags()) is not None
    if sub == "status":
        return scan(rest, short="sbzuv", longs={"short": None, "branch": None, "porcelain": "opt", "long": None, "ignored": "opt",
                    "untracked-files": "opt", "no-renames": None, "ahead-behind": None, "no-ahead-behind": None}) is not None
    if sub == "rev-parse":
        return scan(rest, longs={"abbrev-ref": "opt", "short": "opt", "verify": None, "show-toplevel": None, "is-inside-work-tree": None,
                    "show-cdup": None, "git-dir": None, "show-prefix": None, "symbolic-full-name": None, "git-common-dir": None,
                    "is-bare-repository": None, "absolute-git-dir": None, "symbolic": None, "default": "arg", "quiet": None},
                    short="q") is not None
    if sub == "rev-list":
        return scan(rest, longs={"count": None, "max-count": "num", "all": None, "no-merges": None, "first-parent": None, "reverse": None,
                    "left-right": None, "oneline": None, "since": "arg", "until": "arg", "author": "arg", "merges": None, "parents": None},
                    short="n", digits=True) is not None
    if sub == "ls-files":
        return scan(rest, short="smodukzct", longs={"cached": None, "others": None, "stage": None, "deleted": None, "modified": None,
                    "exclude-standard": None, "error-unmatch": None, "unmerged": None}) is not None
    if sub == "branch":
        p = scan(rest, short="arvl", longs={"list": None, "show-current": None, "all": None, "remotes": None, "verbose": None,
                 "merged": "opt", "no-merged": "opt", "contains": "opt", "no-contains": "opt", "format": "arg",
                 "points-at": "arg"})
        # a positional word names a branch to CREATE unless the list mode is asked for explicitly
        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))
    if sub == "describe":
        return scan(rest, longs={"tags": None, "always": None, "abbrev": "opt", "dirty": "opt", "long": None, "exact-match": None,
                    "all": None, "match": "arg"}) is not None
    if sub == "blame":
        return scan(rest, short="wesl", short_arg="L", longs={"porcelain": None, "line-porcelain": None}) is not None
    if sub == "shortlog":
        return scan(rest, short="sne", longs={"summary": None, "numbered": None, "email": None}) is not None
    if sub == "cat-file":
        return scan(rest, short="ptse") is not None
    if sub == "for-each-ref":
        return scan(rest, longs={"format": "arg", "count": "num", "contains": "arg", "merged": "arg", "points-at": "arg"}) is not None
    if sub == "remote":
        return not rest                   # `git remote -v` and `show` print URLs that can hold a token
    if sub == "config":
        return len(rest) == 2 and rest[0] in ("--get", "--get-all") and re.fullmatch(r"[A-Za-z0-9_.-]{1,100}", rest[1]) is not None \
            and re.search(r"(?i)url|token|cred|pass|secret|key|helper|auth|proxy", rest[1]) is None
    if sub == "stash":
        return rest == ["list"]
    if sub == "tag":
        p = scan(rest, short="ln", digits=True, longs={"list": None, "contains": "opt", "no-contains": "opt", "merged": "opt", "no-merged": "opt",
                 "points-at": "arg", "format": "arg"})
        # a positional word names a tag to CREATE unless the list mode is asked for explicitly
        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))
    if sub == "merge-base":
        p = scan(rest, longs={"is-ancestor": None, "fork-point": None, "all": None, "octopus": None})
        return p is not None and len(p) >= 1 and all(re.fullmatch(r"[A-Za-z0-9_./~^@{}-]{1,200}", x) for x in p)
    if sub == "cherry":
        return scan(rest, short="v", pos_max=3) is not None
    if sub == "check-ignore":
        p = scan(rest, short="vnq", longs={"verbose": None, "non-matching": None, "quiet": None})
        return p is not None and len(p) >= 1
    if sub == "worktree":
        return rest in (["list"], ["list", "--porcelain"])
    if sub == "submodule":
        return rest in (["status"], ["status", "--recursive"])
    if sub == "version" or sub == "--version":
        return not rest
    return False


# read-only sub-commands of tools that are otherwise out of reach (a sub-command from the list, then plain option/operand words only)
RO_SUBS = {
    "docker": {"ps", "images", "version", "info", "port", "history"},
    "podman": {"ps", "images", "version", "info", "port", "history"},
    "systemctl": {"status", "is-active", "is-enabled", "list-units", "list-unit-files", "list-timers"},
    "pip": {"list", "show", "freeze", "check"}, "pip3": {"list", "show", "freeze", "check"},
}
RO_OPTS = {"-a", "--all", "-q", "--quiet", "--no-trunc", "--no-pager", "-l", "--latest", "--user", "--failed", "--full"}
RO_OPT_EQ = re.compile(r"--(?:type|state)=[A-Za-z0-9_.,-]{1,60}")
RO_WORD = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./:@-]{0,100}")


def v_ro(verb, args):
    a = list(args)
    if a in (["--version"], ["-V"]):
        return True
    # options come from a fixed list: no `--host`, `--log`, `--kubeconfig`, `-H` or any other option that names a host or a file
    while a and a[0].startswith("-") and (a[0] in RO_OPTS or RO_OPT_EQ.fullmatch(a[0])):
        a = a[1:]
    return len(a) >= 1 and a[0] in RO_SUBS[verb] and all(
        (x in RO_OPTS or RO_OPT_EQ.fullmatch(x) or RO_WORD.fullmatch(x)) and not re.search(r"(?i)secret|token|password|cred", x) for x in a[1:])


GH_FLAGS = {"json": "arg", "jq": "arg", "limit": "num", "state": "arg", "repo": "arg", "label": "arg", "author": "arg", "assignee": "arg",
            "base": "arg", "head": "arg", "search": "arg", "branch": "arg", "workflow": "arg", "comments": None, "name-only": None,
            "patch": None, "color": "arg", "status": "arg", "user": "arg", "event": "arg", "commit": "arg", "log": None, "log-failed": None,
            "exit-status": None, "all": None, "watch": False, "web": False, "template": False}
GH_SUBS = {"pr": {"view", "list", "status", "checks", "diff"}, "issue": {"view", "list", "status"}, "run": {"list", "view"},
           "repo": {"view"}, "workflow": {"list", "view"}, "label": {"list"}}


def v_gh(args):
    i, n = 0, len(args)
    while i + 1 < n and args[i] in ("-R", "--repo"):
        if not re.fullmatch(r"[A-Za-z0-9_.-]{1,100}(?:/[A-Za-z0-9_.-]{1,100}){0,2}", args[i + 1]):
            return False
        i += 2
    if n - i < 2 or args[i] not in GH_SUBS or args[i + 1] not in GH_SUBS[args[i]]:
        return False
    rest = args[i + 2:]
    if any(re.search(r"(?<!\w)(?:env|ENV|input_filename)(?!\w)", x) for x in rest):
        return False                      # a jq program that reads the environment
    return scan(rest, short="c", short_arg="qLRsSBHlab", longs=GH_FLAGS) is not None


GATE = re.compile(r"(?:\./)?scripts/gates/[a-z0-9_]{1,80}\.sh")


def v_version(verb, args):
    """only `--version` or `--help`, for the listed tools. NOT npx (it starts a shell or fetches a package) and NOT go (any `go` run writes
    its telemetry counters under the home directory: found by shell_allow_realprog.py). The bare word `version`
    is never accepted (for python, node, perl, ruby, make it names a FILE or a target that would run)."""
    return len(args) == 1 and args[0] in ("--version", "--help")


ALLOW = {
    "echo": v_echo, "printf": v_printf, "true": v_true, "false": v_true, ":": v_true, "cd": v_cd, "test": v_test, "[": v_test,
    "sleep": v_sleep, "date": v_date, "seq": v_seq, "which": v_which, "type": v_type, "command": v_command,
    "tr": v_tr, "uniq": v_uniq, "sort": v_sort, "cut": v_cut, "diff": v_diff, "cmp": v_cmp, "md5sum": v_md5,
    "sha1sum": v_md5, "sha256sum": v_md5, "sha512sum": v_md5, "cksum": v_md5, "b2sum": v_md5, "stat": v_stat, "file": v_file, "du": v_du,
    "df": v_df, "free": v_free, "ps": v_ps, "ls": v_ls, "cat": v_cat, "head": v_head, "tail": v_tail, "wc": v_wc, "basename": v_basename,
    "dirname": v_dirname, "realpath": v_realpath, "readlink": v_readlink, "pwd": v_noargs, "whoami": v_noargs, "id": v_id,
    "uname": v_uname, "hostname": v_hostname, "nproc": v_noargs, "uptime": v_uptime, "grep": v_grep, "egrep": v_grep, "fgrep": v_grep,
    "rg": v_rg, "find": v_find, "jq": v_jq, "awk": v_awk, "sed": v_sed, "git": v_git, "gh": v_gh,
}
# verbs that only list, count or print names or sizes and never write: the only ones that accept a glob or a tilde operand
GLOB_SAFE = frozenset("echo ls wc du stat".split())
OPTION_SAFE = frozenset("echo cat ls head tail wc stat file du df grep egrep fgrep diff cmp basename dirname realpath readlink cd md5sum sha1sum sha256sum sha512sum cksum b2sum type which seq sleep".split())
VERSION_TOOLS = frozenset("python python3 node cargo rustc gcc make shellcheck pandoc java ruby perl php".split())
# variables whose value is harmless to print or pass: the text cannot assign a variable (a prefix assignment is unknown), so every
# variable in a safe text comes from the environment, and only these names are known not to hold a secret, an option or code
SAFE_VARS = frozenset("HOME PWD OLDPWD USER LOGNAME SHELL LANG TERM HOSTNAME TMPDIR PATH".split())
VAR_NAME = re.compile(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)")
SECRET_PATH = re.compile(
    r"(?:^|/)proc(?:/|$)|(?:^|/)environ$|/etc/(?:shadow|sudoers|gshadow)|(?:^|/)(?:id_[a-z0-9]+|\.netrc|\.pgpass|\.git-credentials|\.npmrc|\.pypirc|\.bash_history)$|"
    r"(?:^|/)[^/]*\.env(?:\.[^/]*)?$|(?:^|/)\.env(?:\.[^/]*)?$|(?:^|/)\.(?:ssh|aws|gnupg|kube|docker|password-store)(?:/|$)|"
    r"(?:^|/)[^/]*\.(?:pem|key|p12|pfx)$|(?:^|/)[^/]*credentials?[^/]*$|^/dev/(?:tcp|udp|mem|kmem|port)|^/dev/(?:tcp|udp)/")


def secret_word(w):
    """True for a word that names (after collapsing `//` and `/./`), or can glob to, a place that holds credentials or opens a connection."""
    t = re.sub(r"/(?:\./)+", "/", re.sub(r"/{2,}", "/", str(w)))
    if SECRET_PATH.search(t) or SECRET_PATH.search(t + "/"):
        return True
    base = t.rsplit("/", 1)[-1]
    return base.startswith(".") and re.search(r"[*?\[]", base) is not None


ASSIGN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])?\+?=")


def check_simple(argv, cd_seen=False):
    """-> (allowed, why).  cd_seen: an earlier command of the same text was `cd` (a relative gate script then names another file)."""
    verb, args = argv[0], argv[1:]
    if isinstance(verb, Exp):
        return False, "the command word is an expansion"
    for a in args:
        if isinstance(a, Pat) and verb not in GLOB_SAFE:
            return False, "a glob or tilde operand: the shell turns it into other words (options, secret paths, a second file for a writer)"
        if isinstance(a, Exp) and any(m not in SAFE_VARS for m in VAR_NAME.findall(str(a))):
            return False, "a variable outside the harmless list"
        if isinstance(a, Pat) and "$" in str(a):
            return False, "a word that mixes a variable with a glob or tilde"
        if secret_word(a):
            return False, "a path that can hold credentials or open a connection"
    if ASSIGN.match(verb):
        return False, "prefix assignment"
    if any(isinstance(a, Exp) and not isinstance(a, Pat) for a in args):
        # a variable may hold an option: only commands that have no option that runs a program or writes a file accept one
        if verb not in OPTION_SAFE:
            return False, "variable argument to a command whose options are modelled"
        args = ["X" if isinstance(a, Exp) and not isinstance(a, Pat) else a for a in args]
    if GATE.fullmatch(verb) or (verb == "bash" and len(argv) == 2 and GATE.fullmatch(argv[1])):
        if cd_seen:
            return False, "gate script after a cd: the relative path names another file"
        if verb != "bash" and args:
            return False, "gate script with arguments"
        return True, ""
    if verb in VERSION_TOOLS:
        return (True, "") if v_version(verb, args) else (False, "tool %s is allowed only for --version/--help" % verb)
    if verb in RO_SUBS:
        return (True, "") if v_ro(verb, args) else (False, "sub-command or arguments of %s are not on its read-only list" % verb)
    fn = ALLOW.get(verb)
    if fn is None:
        return False, "command not on the allow-list: %s" % (verb[:40])
    try:
        ok = fn(args)
    except (IndexError, ValueError):
        ok = False
    return (True, "") if ok else (False, "arguments of %s are not modelled" % verb)


def analyse(cmd):
    """-> {"status": "safe"|"unknown", "kind": ""|"syntax"|"unsupported"|"command", "reason": str, "commands": [{"argv","redirs","allowed","why"}]}"""
    if not isinstance(cmd, str):
        return {"status": "unknown", "kind": "unsupported", "reason": "not a string", "commands": []}
    try:
        cmds = parse(tokenize(cmd))
    except Reject as e:
        return {"status": "unknown", "kind": e.kind, "reason": e.why, "commands": []}
    except RecursionError:
        return {"status": "unknown", "kind": "unsupported", "reason": "too deep", "commands": []}
    out, status, why, cd_seen = [], "safe", "", False
    for c in cmds:
        ok, w = check_simple(c["argv"], cd_seen)
        cd_seen = cd_seen or c["argv"][0] == "cd"
        rd_ok = all(redirect_ok(fd, op, t) for fd, op, t in c["redirs"])
        if ok and not rd_ok:
            ok, w = False, "redirect target not allowed"
        out.append({"argv": c["argv"], "redirs": c["redirs"], "allowed": ok, "why": w})
        if not ok and status == "safe":
            status, why = "unknown", w
    return {"status": status, "kind": "" if status == "safe" else "command", "reason": why, "commands": out}


def main(argv):
    as_json = "--json" in argv
    rest = [a for a in argv if a != "--json"]
    if len(rest) != 1:
        sys.stderr.write("usage: shell_allow.py [--json] COMMAND\n")
        return 2
    r = analyse(rest[0])
    if as_json:
        print(json.dumps(r, sort_keys=True))
    else:
        print("%s %s" % (r["status"], r["reason"]))
    return 0 if r["status"] == "safe" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
