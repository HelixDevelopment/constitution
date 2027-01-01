#!/usr/bin/env python3
"""evidence_census.py - the mention census of release evidence (design note rev 5, section 1).

Engine behind scripts/release/lib/evidence_census.sh. It is a MENTION scanner with a small lexer, not a shell parser:
it prints one TSV row per statement that mentions an evidence token in executable text, and it refuses to print
(exit 2) unless every control needle behaves as declared (section 11.4.273).

Usage (through the wrapper):
  evidence_census.sh [--root DIR] [--needles DIR] [--allowlist FILE] [--mode census|needles|counts|check]
Exit codes: 0 census printed, 1 allowlist inconsistent (check mode) , 2 blind/broken, 64 usage.

Rows: <file> <function> <class: call|allow|FAIL> <tokens> <sha256 of the normalised statement>

KNOWN BLIND SPOTS (design section 10; stated, NOT claimed as coverage; none occurs literally in the census set today):
  - git add -A class: command strings handed to an interpreter as one argument (`bash -c "git add -A"`, `sh -c '...'`, `eval "..."`);
    a pathspec that is the whole tree through a variable (`git add "$ROOT"`, `"$PROJECT_ROOT"`, `"${REPO}/"`, `$(pwd)`,
    `"$(git rev-parse --show-toplevel)"`); Python variants (`[GIT,"add","-A"]`, `GIT + [...]`, `["git", *opts, "add", "-A"]`,
    f-string commands, a wrapper `git(["add","-A"])`, `["/usr/bin/git", ...]`).
  - scripts/release/land_vehicle.sh runs CALLER-SUPPLIED strings (`bash -c "$VERIFY_CMD"`, `bash -c "$MINT_CMD"`): no static count can see
    what they stage.
  - the one over-count: `print("git add -A")` in Python counts as one (conservative false positive).
  - tag reads: `git log -1 "$TAG"` and `git rev-parse "$TAG"` are not seen (no tag-specific token); `git name-rev --tags` is now seen.
  - guard rule: it requires the guard call as the previous statement or ahead of `&&` and rejects a swallowed refusal (`|| true`); that the
    guard itself DIES on refusal is an obligation of the guard's implementation in pass 1b, not something this rule can read.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import hashlib
import io
import os
import re
import subprocess
import sys
import tokenize

# ---------------------------------------------------------------- declared lists (closed; edited only with the needles)
VAR_TOKENS = ["RETEST_EVIDENCE", "QA_EVIDENCE", "RELEASE_EVIDENCE_DIR", "ENGINE_QA_APPROVAL",
              "HUGE_BLOCKER_REGISTER", "REPORT", "RUN_START_HEAD"]
PATH_TOKENS = ["release-evidence", ".confirmed", "huge_blockers", "parity.log", "manual-qa-", "engine-written",
               "retest-latest", "docs/qa/releases"]
API_TOKENS = ["ev_path", "ev_rel", "ev_show_tail", "ev_init", "ev_classify_dirty"]
CALL_WORDS = ["ev_require", "ev_probe", "ev_list", "ev_write"]
TAG_WORDS = ["cat-file", "verify-tag", "describe", "show", "for-each-ref", "ls-remote", "show-ref", "name-rev"]
TAG_TAG_OPTS = ["-l", "--list", "-n", "-v", "--verify", "--contains", "--points-at", "--merged", "--no-merged",
                "--sort", "--format"]
TAG_FRAGMENTS = ["refs/tags", "^{commit}", "^{tag}", "^{}", "%(contents", "%(objecttype", "%(subject",
                 "%(taggername", "%(refname"]
MESSAGE_COMMANDS = ["say", "die", "warn", "printf", "echo"]
HEREDOC_MESSAGE_COMMANDS = MESSAGE_COMMANDS + ["cat"]
KEYWORDS = ["if", "then", "do", "else", "elif", "while", "until", "!", "time", "{", "}", "fi", "done", "esac"]
SCAN_GLOBS = ["scripts/release/*.sh", "scripts/release/**/*.sh", "scripts/release/*.py", "scripts/release/**/*.py"]
# exclusions of the scanned set, each with its reason (every entry must exist or the census exits 2)
EXCLUSIONS = {
    "scripts/release/lib/evidence.sh": "the module itself (self-scanned by the structural test, section 1.5)",
    "scripts/release/lib/evidence_census.sh": "the census wrapper (names every token by construction)",
    "scripts/release/lib/evidence_census.py": "the census engine (names every token by construction)",
}
ALLOW_KINDS = ["read", "write", "report", "display", "tag-op", "not-evidence"]
ALLOW_REASONS = ["report-writer", "report-reader-probe-pending", "display-only", "tag-existence-check", "tag-push",
                 "tag-remote-probe", "tagger-self-validation", "version-derivation", "confirm-mode-commit-binding",
                 "parity-log-writer", "parity-log-display", "report-dir-create", "run-start-head-init", "refusal-text",
                 "release-notes-tag-order", "landing-tool-read", "token-overmatch", "platform-api-tag-lookup"]

WORDC = r"[A-Za-z0-9_-]"
MUTATIONS = set(filter(None, os.environ.get("EVC_MUTATE", "").split(",")))  # test-only: instrument mutants


def mut(name):
    return name in MUTATIONS


# ---------------------------------------------------------------- shell lexer
class Cmd:
    __slots__ = ("words", "strings", "piped", "nested", "frame_kind", "redir_bad", "lo", "hi")

    def __init__(self, nested, frame_kind):
        self.words = []      # (start, end) char ranges in the statement text
        self.strings = []    # list of lists of char indices (literal chars of quoted strings opened in this command)
        self.piped = False
        self.nested = nested
        self.frame_kind = frame_kind
        self.redir_bad = False
        self.lo = self.hi = 0


class Frame:
    def __init__(self, kind, nested):
        self.kind = kind      # top | cmdsub | bt | procsub | sub
        self.nested = nested
        self.cmd = Cmd(nested, kind)
        self.pipe = []
        self.done = []


class Stmt:
    def __init__(self, line):
        self.line = line
        self.text = []
        self.cls = []
        self.cmds = []
        self.heredocs = []   # dicts: delim quoted strip cmd body[(lineno,text)]


def lex_sh(src):
    """Return a list of (line, text, cls_list, cmds, heredocs); heredoc bodies are attached."""
    lines = src.split("\n")
    n_lines = len(lines)
    res = []
    li = 0
    # character stream over the whole file, tracking line numbers
    pos = 0
    text = src
    n = len(text)
    line = 1

    st = None
    stack = []   # contexts: ('top',frame) ('cmdsub',frame) ... ('dq',owner,idxs) ('sq',owner,idxs) ('brace',) ('arith',depth)
    pending = []  # heredocs awaiting their body

    def new_stmt():
        nonlocal st, stack
        st = Stmt(line)
        stack = [["top", Frame("top", False)]]

    def cur_frame():
        for c in reversed(stack):
            if c[0] in ("top", "cmdsub", "bt", "procsub", "sub"):
                return c[1]
        raise RuntimeError("no frame")

    def add(ch, cls="E"):
        st.text.append(ch)
        st.cls.append(cls)

    def finish_cmd(fr, also_pipe=False):
        c = fr.cmd
        if c.words:
            c.lo = c.words[0][0]
            c.hi = c.words[-1][1]
            fr.pipe.append(c)
        fr.cmd = Cmd(fr.nested, fr.kind)

    def end_pipeline(fr):
        if len(fr.pipe) > 1:
            for c in fr.pipe:
                c.piped = True
        fr.done.extend(fr.pipe)
        fr.pipe = []

    def word_end(fr):
        c = fr.cmd
        if c.words and c.words[-1][1] is None:
            s = c.words[-1][0]
            c.words[-1] = (s, len(st.text))
            wtxt = "".join(st.text[s:len(st.text)])
            if len(c.words) == 1 and wtxt in KEYWORDS and all(k == "E" for k in st.cls[s:len(st.text)]):
                c.words.pop()

    def word_char(fr):
        c = fr.cmd
        if not c.words or c.words[-1][1] is not None:
            c.words.append((len(st.text), None))

    def close_frame(fr):
        word_end(fr)
        finish_cmd(fr)
        end_pipeline(fr)
        st.cmds.extend(fr.done)

    def finalize():
        nonlocal st, stack
        # close every frame still open (unterminated input)
        for c in reversed(stack):
            if c[0] in ("top", "cmdsub", "bt", "procsub", "sub"):
                close_frame(c[1])
        # strings of commands that are not message commands are executable text
        qualified = set()
        for cmd in st.cmds:
            if message_qualified(st, cmd, MESSAGE_COMMANDS):
                qualified.add(id(cmd))
        sidx = set()
        for cmd in st.cmds:
            for idxs in cmd.strings:
                if id(cmd) in qualified:
                    sidx.update(idxs)
        for i, k in enumerate(st.cls):
            if k == "S" and i not in sidx:
                st.cls[i] = "E"
        for h in st.heredocs:
            h["msg"] = (h["cmd"] is not None and message_qualified(st, h["cmd"], HEREDOC_MESSAGE_COMMANDS, heredoc=True))
        res.append(st)
        st = None
        stack = []

    def read_heredocs():
        nonlocal pos, line
        # pos is just after the newline that ended the command line
        while pending:
            h = pending.pop(0)
            body = []
            while pos < n or (pos == n and False):
                nl = text.find("\n", pos)
                if nl < 0:
                    ln = text[pos:]
                    nxt = n
                else:
                    ln = text[pos:nl]
                    nxt = nl + 1
                chk = ln.lstrip("\t") if h["strip"] else ln
                if chk == h["delim"]:
                    pos = nxt
                    line += 1
                    break
                body.append((line, ln))
                pos = nxt
                line += 1
                if nl < 0:
                    break
            h["body"] = body

    new_stmt()
    at_line_start = True
    while pos < n:
        ch = text[pos]
        ctx = stack[-1]
        kind = ctx[0]
        nxt2 = text[pos + 1] if pos + 1 < n else ""
        # ---------------- single quote
        if kind == "sq":
            add(ch, "S")
            ctx[2].append(len(st.text) - 1)
            if ch == "\n":
                line += 1
            if ch == "'":
                st.cls[-1] = "E"
                ctx[2].pop()
                stack.pop()
                owner = ctx[1]
                owner.strings.append(ctx[2])
            pos += 1
            continue
        # ---------------- double quote
        if kind == "dq":
            if ch == "\\" and pos + 1 < n:
                add(ch, "S"); ctx[2].append(len(st.text) - 1)
                add(nxt2, "S"); ctx[2].append(len(st.text) - 1)
                if nxt2 == "\n":
                    line += 1
                pos += 2
                continue
            if ch == '"':
                add(ch, "E")
                stack.pop()
                ctx[1].strings.append(ctx[2])
                pos += 1
                continue
            if ch == "$" and nxt2 == "(" and text[pos + 2:pos + 3] != "(":
                add("$"); add("(")
                fr = Frame("cmdsub", True)
                stack.append(["cmdsub", fr])
                pos += 2
                continue
            if ch == "$" and nxt2 == "(" and text[pos + 2:pos + 3] == "(":
                add("$"); add("("); add("(")
                stack.append(["arith", 0])
                pos += 3
                continue
            if ch == "`":
                add(ch)
                stack.append(["bt", Frame("bt", True)])
                pos += 1
                continue
            if ch == "$" and nxt2 == "{":
                add("$"); add("{")
                stack.append(["brace"])
                pos += 2
                continue
            add(ch, "S"); ctx[2].append(len(st.text) - 1)
            if ch == "\n":
                line += 1
            pos += 1
            continue
        # ---------------- ${ ... }
        if kind == "brace":
            if ch == "}":
                add(ch); stack.pop(); pos += 1; continue
            if ch == "$" and nxt2 == "{":
                add("$"); add("{"); stack.append(["brace"]); pos += 2; continue
            if ch == '"' or ch == "'":
                add(ch)
                owner = cur_frame().cmd
                stack.append(["dq" if ch == '"' else "sq", owner, []])
                pos += 1
                continue
            add(ch)
            if ch == "\n":
                line += 1
            pos += 1
            continue
        # ---------------- $(( ... ))
        if kind == "arith":
            add(ch)
            if ch == "\n":
                line += 1
            if ch == "(":
                ctx[1] += 1
            elif ch == ")":
                if ctx[1] > 0:
                    ctx[1] -= 1
                elif nxt2 == ")":
                    add(")"); pos += 1; stack.pop()
            pos += 1
            continue
        # ---------------- command modes
        fr = ctx[1]
        # line start comment (full-line, in executable-text state)
        if at_line_start:
            j = pos
            while j < n and text[j] in " \t":
                j += 1
            if j < n and text[j] == "#":
                if mut("comment-anywhere") is False:
                    # full-line comment: skip it entirely
                    k = text.find("\n", j)
                    if k < 0:
                        pos = n
                    else:
                        pos = k  # newline handled below as a separator
                    at_line_start = False
                    if pos < n and text[pos] == "\n":
                        # consume the newline as if blank
                        pos += 1
                        line += 1
                        at_line_start = True
                        if len(stack) == 1 and not st.text:
                            st.line = line
                        if pending:
                            read_heredocs()
                            at_line_start = True
                        continue
                    continue
            at_line_start = False
        if ch == "\n":
            if pending:
                # a pending heredoc: the body follows this newline
                pos += 1
                line += 1
                read_heredocs()
                at_line_start = True
                if len(stack) == 1:
                    word_end(fr); finish_cmd(fr); end_pipeline(fr)
                    finalize()
                    new_stmt(); st.line = line
                else:
                    word_end(fr); finish_cmd(fr); end_pipeline(fr)
                    add(" ")
                continue
            if len(stack) == 1:
                word_end(fr)
                finish_cmd(fr)
                end_pipeline(fr)
                pos += 1
                line += 1
                at_line_start = True
                if st.text or st.cmds or st.heredocs:
                    finalize()
                    new_stmt(); st.line = line
                else:
                    st.line = line
                continue
            word_end(fr); finish_cmd(fr); end_pipeline(fr)
            add(" ")
            pos += 1
            line += 1
            at_line_start = True
            continue
        if ch == "\\":
            if nxt2 == "\n":
                add(" ")
                pos += 2
                line += 1
                continue
            word_char(fr)
            add(ch); add(nxt2) if nxt2 else None
            pos += 2
            continue
        if ch in " \t":
            word_end(fr)
            add(" ")
            pos += 1
            continue
        if ch == "#" and (not st.text or st.text[-1] in " \t;|&(") and not (fr.cmd.words and fr.cmd.words[-1][1] is None):
            # trailing comment: lexed as text, quotes inside it are not parsed
            word_end(fr)
            k = text.find("\n", pos)
            seg = text[pos:k] if k >= 0 else text[pos:]
            word_char(fr)
            for c2 in seg:
                add(c2)
            word_end(fr)
            pos += len(seg)
            continue
        if ch == "'" or ch == '"':
            word_char(fr)
            add(ch)
            stack.append(["dq" if ch == '"' else "sq", fr.cmd, []])
            pos += 1
            continue
        if ch == "`":
            if kind == "bt":
                add(ch)
                close_frame(fr)
                stack.pop()
                pos += 1
                continue
            word_char(fr)
            add(ch)
            stack.append(["bt", Frame("bt", True)])
            pos += 1
            continue
        if ch == "$" and nxt2 == "(":
            word_char(fr)
            if text[pos + 2:pos + 3] == "(":
                add("$"); add("("); add("(")
                stack.append(["arith", 0]); pos += 3; continue
            add("$"); add("(")
            stack.append(["cmdsub", Frame("cmdsub", True)])
            pos += 2
            continue
        if ch == "$" and nxt2 == "{":
            word_char(fr)
            add("$"); add("{")
            stack.append(["brace"])
            pos += 2
            continue
        if ch in "<>" and nxt2 == "(":
            word_char(fr)
            add(ch); add("(")
            stack.append(["procsub", Frame("procsub", True)])
            pos += 2
            continue
        if ch == "(":
            if not fr.cmd.words or fr.cmd.words[-1][1] is not None:
                add(ch)
                stack.append(["sub", Frame("sub", True)])
                pos += 1
                continue
            word_char(fr); add(ch); pos += 1
            continue
        if ch == ")":
            if kind in ("cmdsub", "procsub", "sub"):
                close_frame(fr)
                add(ch)
                stack.pop()
                pos += 1
                continue
            # case-pattern end / function parens at top level
            word_end(fr)
            add(ch)
            finish_cmd(fr); end_pipeline(fr)
            pos += 1
            continue
        if ch == "<" and text[pos:pos + 3] == "<<<":
            word_char(fr); add("<"); add("<"); add("<"); pos += 3
            continue
        if ch == "<" and nxt2 == "<" and text[pos + 2:pos + 3] != "<":
            # heredoc operator
            word_char(fr)
            add("<"); add("<")
            pos += 2
            strip = False
            if pos < n and text[pos] == "-":
                strip = True
                add("-"); pos += 1
            while pos < n and text[pos] in " \t":
                add(" "); pos += 1
            quoted = False
            delim = []
            if pos < n and text[pos] in "'\"":
                q = text[pos]
                quoted = True
                add(q); pos += 1
                while pos < n and text[pos] != q:
                    delim.append(text[pos]); add(text[pos]); pos += 1
                if pos < n:
                    add(q); pos += 1
            else:
                while pos < n and text[pos] not in " \t\n;&|()<>":
                    if text[pos] == "\\":
                        quoted = True
                        pos += 1
                        continue
                    delim.append(text[pos]); add(text[pos]); pos += 1
            h = {"delim": "".join(delim), "strip": strip, "quoted": quoted, "cmd": fr.cmd, "frame": fr, "body": [],
                 "nested": fr.nested, "msg": False, "stack_depth": len(stack)}
            pending.append(h)
            st.heredocs.append(h)
            continue
        if ch == ";":
            word_end(fr); finish_cmd(fr); end_pipeline(fr)
            add(ch)
            if nxt2 == ";":
                add(";"); pos += 1
            pos += 1
            continue
        if ch == "&":
            prev = st.text[-1] if st.text else ""
            if prev in "<>" or nxt2 == ">":
                word_char(fr); add(ch); pos += 1; continue
            word_end(fr); finish_cmd(fr); end_pipeline(fr)
            add(ch)
            if nxt2 == "&":
                add("&"); pos += 1
            pos += 1
            continue
        if ch == "|":
            word_end(fr)
            add(ch)
            if nxt2 == "|":
                add("|"); pos += 1
                finish_cmd(fr); end_pipeline(fr)
                pos += 1
                continue
            if nxt2 == "&":
                add("&"); pos += 1
            finish_cmd(fr)   # next command joins the same pipeline
            pos += 1
            continue
        word_char(fr)
        add(ch)
        pos += 1
    if st is not None and (st.text or st.heredocs):
        for c in stack:
            pass
        word_end(cur_frame())
        finalize()
    return res


def word_texts(st, cmd):
    return ["".join(st.text[s:e]) for (s, e) in cmd.words]


def assign_prefix(st, cmd):
    ws = word_texts(st, cmd)
    return bool(ws) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=", ws[0]) is not None


def message_qualified(st, cmd, names, heredoc=False):
    """Context conditions of the message exclusion (design note 1.1 + review R4-1): a top-level simple command, first word a
    message command, not piped, no assignment prefix, no -v, no redirection other than >&2."""
    if mut("message-any-context"):
        ws = word_texts(st, cmd)
        return bool(ws) and ws[0] in names
    if cmd.nested or cmd.piped:
        return False
    ws = word_texts(st, cmd)
    if not ws or assign_prefix(st, cmd) or ws[0] not in names:
        return False
    if "-v" in ws[1:]:
        return False
    for (s, e) in cmd.words:
        w = "".join(st.text[s:e])
        if w.startswith("<<"):
            continue
        for k in range(s, e):
            if st.text[k] in "<>" and st.cls[k] == "E":
                if w in (">&2", "2>&1") or re.fullmatch(r"1?>&2", w):
                    break
                return False
    return True


# ---------------------------------------------------------------- token matching
def re_word(w):
    return re.compile(r"(?<!" + WORDC + r")" + re.escape(w) + r"(?!" + WORDC + r")")


VAR_RES = [(t, re.compile(r"(?<![A-Za-z0-9_])" + re.escape(t) + r"(?![A-Za-z0-9_])")) for t in VAR_TOKENS]
API_RES = [(t, re.compile(r"(?<![A-Za-z0-9_])" + re.escape(t) + r"(?![A-Za-z0-9_])")) for t in API_TOKENS]
TAGW_RES = [(w, re_word(w)) for w in TAG_WORDS]
# `git tag` that LISTS or reads tag objects: a listing option anywhere in the option run after `tag` (not only first), or a bare `git tag`.
# The option run stops at the first non-option word; creation / deletion options (-a -s -d -f -m -u -F and their long forms) never start a listing.
_TAG_NOLIST = r"(?!-[asdfmuFSG](?![A-Za-z0-9_-])|--(?:annotate|sign|delete|force|message|local-user|file|cleanup|create-reflog)(?![A-Za-z0-9_-]))"
_TAG_LISTOPT = (r"(?:-l|--list|-n[0-9]*|-v|--verify|--contains|--no-contains|--points-at|--merged|--no-merged|--sort|--format|"
                r"--ignore-case|-i|--column|--no-column|--omit-empty|--color|--no-color)")
TAGOPT_RE = re.compile(r"(?<!" + WORDC + r")tag\s+(?:" + _TAG_NOLIST + r"-[-A-Za-z0-9]+(?:=\S*)?\s+)*" + _TAG_LISTOPT + r"(?:=|(?!" + WORDC + r"))")
TAGBARE_RES = None  # built lazily from _PRE (the git-word prefix of the add class)


def tag_tokens(masked):
    out = []
    if not mut("drop-tagopt"):
        if TAGOPT_RE.search(masked):
            out.append("tag-opt")
        elif not mut("drop-tagbare") and re.search(_PRE + r"tag(?=\s*(?:$|[)|;&<>\"'`]))", masked):
            out.append("tag-opt")
    for w, r in TAGW_RES:
        if mut("drop-" + w):
            continue
        if r.search(masked):
            out.append(w)
    for f in TAG_FRAGMENTS:
        if mut("drop-" + f):
            continue
        if f in masked:
            out.append(f)
    return out


def mask_for_tags(st):
    """Statement text with message-text characters blanked (TAG tokens only exclude message text, R4-1)."""
    chars = []
    for ch, k in zip(st.text, st.cls):
        chars.append(" " if (k == "S" and not mut("msg-all-tokens")) else ch)
    return "".join(chars)


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def sha(s):
    return hashlib.sha256(s.encode("utf-8", "surrogateescape")).hexdigest()


REL_SUB = re.compile(r"\$\(\s*ev_rel\s+[a-z][a-z-]*(?:\s+(?:\"?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?\"?|[A-Za-z0-9._/-]+))?\s*\)")


def cmd_of(st, idx):
    """Innermost-by-range top-level classification: the command (any frame) whose range holds idx and is smallest."""
    best = None
    for c in st.cmds:
        if c.words and c.lo <= idx < c.hi:
            if best is None or (c.hi - c.lo) < (best.hi - best.lo):
                best = c
    return best


def classify_sh(st):
    """Return (tokens, bad_tokens) for a shell statement (heredoc bodies excluded)."""
    text = "".join(st.text)
    masked = mask_for_tags(st)
    found = {}
    for t, r in VAR_RES:
        for m in r.finditer(text):
            found.setdefault(t, []).append(m.start())
    low = text.lower()
    for t in PATH_TOKENS:
        i = low.find(t.lower())
        while i >= 0:
            found.setdefault(t, []).append(i)
            i = low.find(t.lower(), i + 1)
    for t, r in API_RES:
        for m in r.finditer(text):
            found.setdefault(t, []).append(m.start())
    for t in tag_tokens(masked):
        found.setdefault(t, []).append(masked.find(t) if t in masked else 0)
    return text, found


def ok_form(st, text, tok, idx):
    """Is this mention of tok at idx in an allowed form (call / ev_rel / ev_show_tail / ev_init)?"""
    c = cmd_of(st, idx)
    ws = word_texts(st, c) if c else []
    first = ws[0] if ws else ""
    if first in CALL_WORDS and not mut("call-anywhere-off"):
        # a call: every mention is an ARGUMENT of this call (the call is a simple command of the statement); a token inside a
        # redirection of the call (ev_write retest > "$QA_EVIDENCE", a raw write of an evidence file) is not an argument
        if c is None or assign_prefix(st, c):
            return False
        if mut("call-redirect-allowed"):
            return True
        for k, (s0, e0) in enumerate(c.words):
            if s0 <= idx < e0:
                w = "".join(st.text[s0:e0])
                if re.match(r"^(?:[0-9]*|&)[<>]", w):
                    return False
                if k > 0 and re.fullmatch(r"(?:[0-9]*|&)(?:<<?<?|>>?|>\|)&?", "".join(st.text[c.words[k - 1][0]:c.words[k - 1][1]])):
                    return False
        return True
    if tok == "ev_rel":
        # strictest simple form: whole statement holds no other substitution
        cc = c
        # find the enclosing top-level command that holds the substitution
        top = None
        for x in st.cmds:
            if x.words and x.lo <= idx < x.hi and not x.nested:
                if top is None or (x.hi - x.lo) < (top.hi - top.lo):
                    top = x
        if top is None or not message_qualified(st, top, MESSAGE_COMMANDS):
            return False
        if st.heredocs and not mut("rel-allow-heredoc"):
            return False
        subs = REL_SUB.findall(text)
        extra = text.count("$(") + text.count("`") + text.count("<(") + text.count(">(")
        if extra != len(subs) and not mut("rel-allow-nested"):
            return False
        return True
    if tok in ("ev_show_tail", "ev_init", "ev_classify_dirty"):
        top = None
        for x in st.cmds:
            if x.words and x.lo <= idx < x.hi:
                if top is None or (x.hi - x.lo) < (top.hi - top.lo):
                    top = x
        if top is None or top.nested:
            return False
        w0 = word_texts(st, top)[0]
        if w0 != tok:
            return False
        if top.piped and not mut("showtail-allow-pipe"):
            return False
        if tok == "ev_classify_dirty":
            return not top.piped and not top.nested
        for (s, e) in top.words:
            w = "".join(st.text[s:e])
            if re.match(r"^[0-9]*>", w) and not re.match(r"^(2>|>&2)", w):
                return False
        return True
    return False


def scan_sh(path, src):
    rows = []
    func_by_line = {}
    cur = "<main>"
    for ln, raw in enumerate(src.split("\n"), 1):
        m = re.match(r"^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{?", raw) or re.match(r"^function\s+([A-Za-z_][A-Za-z0-9_]*)", raw)
        if m and not raw.startswith((" ", "\t")):
            cur = m.group(1)
            func_by_line[ln] = cur
            if raw.rstrip().endswith("}"):
                cur = "<main>"
            continue
        func_by_line[ln] = cur
        if raw == "}":
            cur = "<main>"
    for st in lex_sh(src):
        text, found = classify_sh(st)
        fn = func_by_line.get(st.line, "<main>")
        if found:
            bad = []
            for tok, idxs in found.items():
                for idx in idxs:
                    if not ok_form(st, text, tok, idx):
                        bad.append(tok)
                        break
            toks = sorted(found)
            cls = "FAIL" if bad else "call"
            rows.append((path, fn, cls, ",".join(toks), sha(norm(text))))
        # heredoc bodies: line by line
        for h in st.heredocs:
            depth = 0
            for (ln, body) in h["body"]:
                fn2 = func_by_line.get(ln, fn)
                found2 = {}
                for t, r in VAR_RES:
                    if r.search(body):
                        found2[t] = 1
                lowb = body.lower()
                for t in PATH_TOKENS:
                    if t.lower() in lowb:
                        found2[t] = 1
                for t, r in API_RES:
                    if r.search(body):
                        found2[t] = 1
                msg = h["msg"] and not mut("heredoc-all-excluded-off")
                mtext = body
                if msg:
                    # tag tokens excluded except inside $(...) / backticks of an unquoted body
                    keep = []
                    d = depth
                    i = 0
                    while i < len(body):
                        c2 = body[i]
                        if not h["quoted"] and c2 == "$" and body[i:i + 2] == "$(":
                            d += 1; keep.append("$("); i += 2; continue
                        if d > 0 and c2 == ")":
                            d -= 1; keep.append(c2); i += 1; continue
                        keep.append(c2 if d > 0 else " ")
                        i += 1
                    depth = d
                    mtext = "".join(keep)
                for t in tag_tokens(mtext):
                    found2[t] = 1
                if found2:
                    rows.append((path, fn2, "FAIL", ",".join(sorted(found2)), sha(norm(body))))
    return rows


# ---------------------------------------------------------------- python scanner
def scan_py(path, src):
    rows = []
    try:
        toks = list(tokenize.generate_tokens(io.StringIO(src).readline))
    except (tokenize.TokenError, IndentationError, SyntaxError) as e:
        raise RuntimeError("cannot tokenize %s: %s" % (path, e))
    lines = src.split("\n")
    # logical lines
    cur = []
    logical = []
    for t in toks:
        if t.type in (tokenize.NEWLINE,):
            logical.append(cur); cur = []
        elif t.type in (tokenize.NL, tokenize.INDENT, tokenize.DEDENT, tokenize.ENDMARKER):
            continue
        else:
            cur.append(t)
    if cur:
        logical.append(cur)
    funcs = []  # (indent, name)
    for toks_l in logical:
        sig = [t for t in toks_l if t.type != tokenize.COMMENT]
        if not sig:
            continue
        first = sig[0]
        # docstring / bare-expression string statement
        if all(t.type in (tokenize.STRING,) for t in sig):
            continue
        indent = first.start[1]
        while funcs and funcs[-1][0] >= indent:
            funcs.pop()
        if first.type == tokenize.NAME and first.string in ("def", "class") and len(sig) > 1:
            name = sig[1].string
            fn = ".".join([f[1] for f in funcs] + [name]) if funcs else name
            funcs.append((indent, name))
        else:
            fn = ".".join(f[1] for f in funcs) or "<main>"
        # text of the logical line without comments
        (r0, c0), (r1, c1) = first.start, sig[-1].end
        comments = [t for t in toks_l if t.type == tokenize.COMMENT]
        seg = []
        for r in range(r0, r1 + 1):
            ln = lines[r - 1]
            a = c0 if r == r0 else 0
            b = c1 if r == r1 else len(ln)
            piece = ln[a:b]
            for cm in comments:
                if cm.start[0] == r:
                    cs = cm.start[1] - a
                    if 0 <= cs <= len(piece):
                        piece = piece[:cs]
            seg.append(piece)
        text = "\n".join(seg)
        norm_text = text.replace("{{", "{").replace("}}", "}") if not mut("py-no-brace-normalise") else text
        found = {}
        for t, r in VAR_RES + API_RES:
            if r.search(norm_text):
                found[t] = 1
        low = norm_text.lower()
        for t in PATH_TOKENS:
            if t.lower() in low:
                found[t] = 1
        for t in tag_tokens(norm_text):
            found[t] = 1
        if found:
            rows.append((path, fn, "FAIL", ",".join(sorted(found)), sha(norm(text))))
    return rows


# ---------------------------------------------------------------- scan set, needles, allowlist
def git_files(root):
    r = subprocess.run(["git", "-C", root, "ls-files", "-z", "--"] + SCAN_GLOBS, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        raise RuntimeError("git ls-files failed: " + r.stderr.decode("utf-8", "replace")[:200])
    files = sorted(set(x for x in r.stdout.decode("utf-8", "surrogateescape").split("\0") if x))
    return files


def census(root, exclusions=None):
    ex = EXCLUSIONS if exclusions is None else exclusions
    for e in ex:
        if not os.path.exists(os.path.join(root, e)):
            raise RuntimeError("declared exclusion does not exist: " + e)
    if mut("find-instead-of-git"):
        files = []
        for dp, dn, fns in os.walk(os.path.join(root, "scripts/release")):
            for f in fns:
                if f.endswith((".sh", ".py")):
                    files.append(os.path.relpath(os.path.join(dp, f), root))
        files = sorted(files)
    else:
        files = git_files(root)
    files = [f for f in files if f not in ex]
    if not files:
        raise RuntimeError("the scanned file set is empty")
    rows = []
    for f in files:
        with open(os.path.join(root, f), "rb") as fh:
            src = fh.read().decode("utf-8", "surrogateescape")
        rows.extend(scan_py(f, src) if f.endswith(".py") else scan_sh(f, src))
    rows.sort()
    return files, rows


NEEDLE_MARK = re.compile(r"^#@needle\s+(\S+)\s+expect=(\S+)(?:\s+tokens=(\S+))?\s*$")


def load_needles(path):
    """A needle file is blocks introduced by '#@needle <id> expect=<FAIL|none|call> [tokens=a,b]'."""
    blocks = []
    cur = None
    with open(path, "r", encoding="utf-8") as fh:
        for raw in fh.read().split("\n"):
            m = NEEDLE_MARK.match(raw)
            if m:
                cur = {"id": m.group(1), "expect": m.group(2), "tokens": m.group(3), "lines": []}
                blocks.append(cur)
            elif raw.startswith("#@end"):
                cur = None
            elif cur is not None:
                cur["lines"].append(raw)
    return blocks


def run_needles(needle_dir):
    """Every positive needle must be found with its class; no negative needle may be flagged.  Returns a list of failures."""
    fails = []
    seen_tokens = set()
    seen_add = set()
    seen_rules = {}
    n = 0
    for fname, scanner in (("evidence_census_needle.sh", scan_sh), ("evidence_census_needle.py", scan_py)):
        p = os.path.join(needle_dir, fname)
        if not os.path.exists(p):
            fails.append("needle file missing: " + p)
            continue
        blocks = load_needles(p)
        if not blocks:
            fails.append("needle file holds no needle: " + p)
        for b in blocks:
            n += 1
            src = "\n".join(b["lines"]).rstrip("\n") + "\n"
            if b["expect"].startswith("rows:"):
                # a needle of a structural rule: expect=rows:N tokens=<rule> -> the rule must report exactly N violations on this block
                rname = b["tokens"] or ""
                try:
                    want_n = int(b["expect"][5:])
                    got = RULES[rname]("needle", src)
                except Exception as e:  # noqa
                    fails.append("%s: structural-rule needle error %s" % (b["id"], e))
                    continue
                if len(got) != want_n:
                    fails.append("%s: rule %s expected %d violation(s), got %d: %s" % (b["id"], rname, want_n, len(got), [r[3] for r in got]))
                    continue
                seen_rules.setdefault(rname, set()).add("true" if want_n else "false")
                continue
            if b["expect"].startswith("add:"):
                # a needle of the git add -A class: expect=add:N counts N statements; tokens= names the patterns it must hit
                try:
                    want_n = int(b["expect"][4:])
                    hits = count_add_text(src, py=fname.endswith(".py"))
                except Exception as e:  # noqa
                    fails.append("%s: add-class needle error %s" % (b["id"], e))
                    continue
                if len(hits) != want_n:
                    fails.append("%s: expected %d add-class statement(s), got %d" % (b["id"], want_n, len(hits)))
                    continue
                got_names = set(x for _l, names in hits for x in names)
                if b["tokens"]:
                    want_names = set(b["tokens"].split(","))
                    if not want_names <= got_names:
                        fails.append("%s: expected add-class pattern(s) %s, got %s" % (b["id"], sorted(want_names), sorted(got_names)))
                        continue
                    seen_add |= (want_names & got_names)
                continue
            try:
                rows = scanner("needle", src)
            except Exception as e:  # noqa
                fails.append("%s: lexer error %s" % (b["id"], e))
                continue
            exp = b["expect"]
            if exp == "none":
                if rows:
                    fails.append("%s: negative needle flagged: %s" % (b["id"], [r[2:4] for r in rows]))
            elif exp == "ok":
                if any(r[2] == "FAIL" for r in rows):
                    fails.append("%s: expected no FAIL row, got %s" % (b["id"], [r[2:4] for r in rows]))
            elif exp == "call":
                if not rows or any(r[2] != "call" for r in rows):
                    fails.append("%s: expected only call rows, got %s" % (b["id"], [r[2:4] for r in rows]))
                elif b["tokens"]:
                    seen_tokens |= (set(b["tokens"].split(",")) & set(",".join(r[3] for r in rows).split(",")))
            else:
                hit = [r for r in rows if r[2] == exp]
                if not hit:
                    fails.append("%s: expected a %s row, got %s" % (b["id"], exp, [r[2:4] for r in rows]))
                elif b["tokens"]:
                    want = set(b["tokens"].split(","))
                    got = set(",".join(r[3] for r in hit).split(","))
                    if not want <= got:
                        fails.append("%s: expected tokens %s, got %s" % (b["id"], sorted(want), sorted(got)))
                    seen_tokens |= (want & got)
    # set coverage (11.4.273(f)): every declared token must be seen by at least one positive needle
    declared = set(VAR_TOKENS + PATH_TOKENS + API_TOKENS + TAG_FRAGMENTS + TAG_WORDS + ["tag-opt"])
    missing = sorted(declared - seen_tokens)
    if missing:
        fails.append("set coverage: no positive needle carries token(s): " + ", ".join(missing))
    # every structural rule needs a golden-TRUE needle (it reports) and a golden-FALSE needle (it stays quiet)
    for rname in sorted(RULES):
        got = seen_rules.get(rname, set())
        if got != {"true", "false"}:
            fails.append("set coverage: structural rule %s lacks its %s needle" % (rname, " and ".join(sorted({"true", "false"} - got)) or "?"))
    # set coverage of the git add -A class (11.4.273(f)): every pattern needs a positive needle of its own
    miss_add = sorted(set(ADD_PATTERNS) - seen_add)
    if miss_add:
        fails.append("set coverage: no positive add-class needle for pattern(s): " + ", ".join(miss_add))
    if n == 0:
        fails.append("no needle ran")
    return fails


def load_allowlist(path):
    rows = []
    if not os.path.exists(path):
        return rows
    with open(path, "r", encoding="utf-8") as fh:
        for i, raw in enumerate(fh.read().split("\n"), 1):
            if not raw or raw.startswith("#"):
                continue
            f = raw.split("\t")
            rows.append((i, f))
    return rows


def check_allowlist(rows, census_rows):
    """Return (errors, matched_keys).  Key = (file, function, sha); count must equal the census count."""
    errs = []
    counts = {}
    for r in census_rows:
        if r[2] in ("FAIL", "allow"):
            counts[(r[0], r[1], r[4])] = counts.get((r[0], r[1], r[4]), 0) + 1
    matched = set()
    seen = set()
    for i, f in rows:
        if len(f) < 6:
            errs.append("allowlist line %d: fewer than 6 fields" % i)
            continue
        file_, fn, shav, cnt, kind, reason = f[:6]
        note = f[6] if len(f) > 6 else ""
        key = (file_, fn, shav)
        if key in seen and not mut("allow-no-dup-check"):
            errs.append("allowlist line %d: duplicate key" % i)
        seen.add(key)
        if kind == "call":
            errs.append("allowlist line %d: kind call is never allowlisted" % i)
        elif kind not in ALLOW_KINDS:
            errs.append("allowlist line %d: kind %r outside the closed set" % (i, kind))
        if reason not in ALLOW_REASONS and not mut("allow-any-reason"):
            errs.append("allowlist line %d: reason %r outside the closed vocabulary" % (i, reason))
        if kind == "not-evidence" and not note.strip():
            errs.append("allowlist line %d: kind not-evidence requires a note naming what is read" % i)
        if not re.fullmatch(r"[0-9]+", cnt) or int(cnt) < 1:
            errs.append("allowlist line %d: count %r is not a positive integer" % (i, cnt))
            continue
        have = counts.get(key)
        if have is None:
            errs.append("allowlist line %d: matches no census row (stale): %s %s" % (i, file_, fn))
        elif have != int(cnt) and not mut("allow-no-count-check"):
            errs.append("allowlist line %d: count %s but the census finds %d" % (i, cnt, have))
        else:
            matched.add(key)
    return errs, matched


def apply_allowlist(census_rows, matched):
    out = []
    for r in census_rows:
        if r[2] == "FAIL" and (r[0], r[1], r[4]) in matched:
            out.append((r[0], r[1], "allow", r[3], r[4]))
        else:
            out.append(r)
    return out


GIT_ADD_RE = re.compile(r"(?<![A-Za-z0-9_-])git(?![A-Za-z0-9_-])|(?<![A-Za-z0-9_-])(?:g|rgit|rc_net|net|nt)(?![A-Za-z0-9_-])")

# ---- the git add -A class (design note 3.1): which statements stage or remove everything, or commit with -a.
# One word that runs git: git, a wrapper function of the engines, or a variable that holds git ("$GIT", $LDC_GIT, "${G}").
_GITW = r"""(?:git|g|rgit|rc_net|net|nt|["']?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?["']?)"""
# git/wrapper, then any run of options (-C path, -c k=v, --opt, a second git), then the sub-command
_PRE = r"""(?<![A-Za-z0-9_$"'-])""" + _GITW + r"""(?:\s+(?:-[Cc]\s+\S+|-\S+|git))*\s+"""
_END = r"""(?=\s|$|;|&|\||\)|["'])"""
_Q = r"""["']?"""
ADD_PATTERNS = {
    # stage everything: -A --all -u --update, clustered flags (-Af, -fA), or a pathspec naming everything (. :/ * :(top)), quoted or not
    "add-all": re.compile(_PRE + r"(?:add|stage)\s+(?:[^;&|\n]*\s)?(?:-[A-Za-z]*[Au][A-Za-z]*|--all|--update|" + _Q + r"(?:\.|:/|\*|:\(top\))" + _Q + r")" + _END),
    # commit -a, -am, -qam, -aq, --all
    "commit-a": re.compile(_PRE + r"commit\s+(?:[^;&|\n]*\s)?(?:-[A-Za-z]*a[A-Za-z]*|--all)" + _END),
    # git rm -r / -rf / -fr / -R
    "rm-r": re.compile(_PRE + r"rm\s+(?:[^;&|\n]*\s)?-[A-Za-z]*[rR][A-Za-z]*" + _END),
    # staging a whole directory named by a *_DIR variable or ending in /
    "add-dir": re.compile(_PRE + r"""add\s+(?:-[A-Za-z-]+\s+)*(\"?\$\{?[A-Za-z_]*_DIR\}?\"?|\S*/)(?=\s|$|;)"""),
}
ADD_INTERPRETERS = {"bash", "sh", "zsh", "dash", "ksh"}
_PIPE_INTERP = re.compile(r"\|\s*(?:env\s+)?(?:/usr/bin/|/bin/)?(?:bash|sh|zsh|dash|ksh)(?![A-Za-z0-9_-])")


_MSG_VALUE = re.compile(r"""(?<![A-Za-z0-9_-])(?:-m|--message|-F|--file|-C|--reuse-message)(?:\s+|=)(?:"[^"]*"|'[^']*'|\S+)""")


def add_patterns_hit(text):
    """The names of the git add -A class patterns that match one executable text (a statement, or the body of an interpreter heredoc).
    The value of -m / --message / -F / -C is message text, never a flag: it is removed before the commit pattern looks for -a."""
    out = []
    for n, r in ADD_PATTERNS.items():
        if mut("add-drop-" + n):
            continue
        t = text if (n != "commit-a" or mut("add-keep-message-values")) else _MSG_VALUE.sub(" ", text)
        if r.search(t):
            out.append(n)
    return out


def _py_logical_lines(src):
    """Yield (line, [tokens]) per logical line of Python source; tokens are (type, string) with comments and NL dropped."""
    import io
    import tokenize
    cur = []
    first = None
    try:
        for tok in tokenize.generate_tokens(io.StringIO(src).readline):
            if tok.type in (tokenize.COMMENT, tokenize.NL, tokenize.INDENT, tokenize.DEDENT, tokenize.ENCODING):
                continue
            if tok.type in (tokenize.NEWLINE, tokenize.ENDMARKER):
                if cur:
                    yield first, cur
                cur, first = [], None
                continue
            if first is None:
                first = tok.start[0]
            cur.append((tok.type, tok.string))
    except (tokenize.TokenError, IndentationError, SyntaxError):
        if cur:
            yield first, cur


def py_command_texts(src):
    """Command lines a Python file runs: every list or tuple that STARTS with a string naming git ("git", "-C", x, "add", "-A") is
    flattened (a non-string element becomes the word X, so a variable never hides a sub-command), and a call such as
    subprocess.run("git add -A", shell=True) contributes its string. Docstrings and messages are not commands."""
    import ast
    import tokenize
    out = []
    for line, toks in _py_logical_lines(src):
        n = len(toks)
        for k, (tt, ts) in enumerate(toks):
            if tt != tokenize.OP or ts not in "([" or k + 1 >= n or toks[k + 1][0] != tokenize.STRING:
                continue
            try:
                first = ast.literal_eval(toks[k + 1][1])
            except Exception:
                continue
            if not isinstance(first, str):
                continue
            callname = toks[k - 1][1] if k > 0 and toks[k - 1][0] == tokenize.NAME else ""
            if ts == "(" and callname in ("run", "call", "check_call", "check_output", "Popen", "system", "getoutput", "getstatusoutput") and " " in first.strip():
                out.append((line, first))
                continue
            if not GIT_ADD_RE.fullmatch(first.strip()) and not first.startswith("git"):
                continue
            depth = 0
            words = []
            elem_nonstring = False
            for tt2, ts2 in toks[k:]:
                if tt2 == tokenize.OP and ts2 in "([{":
                    depth += 1
                    if depth > 1:
                        elem_nonstring = True
                    continue
                if tt2 == tokenize.OP and ts2 in ")]}":
                    depth -= 1
                    if depth <= 0:
                        break
                    continue
                if tt2 == tokenize.OP and ts2 == "," and depth == 1:
                    if elem_nonstring:
                        words.append("X")
                    elem_nonstring = False
                    continue
                if tt2 == tokenize.STRING:
                    try:
                        v = ast.literal_eval(ts2)
                    except Exception:
                        v = None
                    if isinstance(v, str) and not ts2.lstrip("rRbBuU").startswith(('f"', "f'")) and not ts2[:1] in "fF":
                        words.append(v)
                        elem_nonstring = False
                        continue
                elem_nonstring = True
            if elem_nonstring:
                words.append("X")
            out.append((line, " ".join(words)))
    return out


def count_add_text(src, py=False):
    """Return a list of (line, [pattern names]) for every statement of one source text that belongs to the git add -A class."""
    hits = []
    if py and mut("add-py-skip"):
        return hits
    if py:
        for line, text in py_command_texts(src):
            names = add_patterns_hit(text)
            if names:
                hits.append((line, names))
        return hits
    for st in lex_sh(src):
        text = mask_for_tags(st)  # message text of say/die/printf/echo is blanked, as for the tag tokens
        names = add_patterns_hit(text)
        # an interpreter-fed heredoc (bash <<EOF, ... | bash <<EOF) is executable text: its body is counted as part of the statement
        for h in st.heredocs:
            ws = word_texts(st, h["cmd"]) if h["cmd"] is not None else []
            if ws and os.path.basename(ws[0]) == "env" and len(ws) > 1:
                ws = ws[1:]
            cmd = os.path.basename(ws[0]) if ws else ""
            if (cmd in ADD_INTERPRETERS or _PIPE_INTERP.search(text)) and not mut("add-heredoc-off"):
                body = "\n".join(t for (_ln, t) in h["body"])
                for n in add_patterns_hit(body):
                    if n not in names:
                        names.append(n)
        if names:
            hits.append((st.line, names))
    return hits


def add_counts(root, files):
    """Count the git add -A class statements (executable text only), per file (design note 3.1); .sh and .py files alike."""
    counts = {}
    detail = []
    for f in files:
        with open(os.path.join(root, f), "rb") as fh:
            src = fh.read().decode("utf-8", "surrogateescape")
        hits = count_add_text(src, py=f.endswith(".py"))
        counts[f] = len(hits)
        for line, names in hits:
            detail.append((f, line, ",".join(names)))
    return counts, detail


# ---------------------------------------------------------------- structural rules (design 1.5, 1.6, 3.1; pass 1a defines them, pass 1b turns them green)
GUARD_WORD = "guard_release_evidence_paths"
EV_ARMS = ("VALID", "INVALID", "ABSENT", "UNREADABLE")
# ev_write KIND -> functions of the engine that may call it (design 2.6); the *-written kinds are the module's own
EV_WRITE_PLACES = {
    "qa-record": ("confirm_manual_qa",),
    "owed": ("require_qa_after_tag_seams",),
    "retest": ("record_retest_pass", "record_retest_from_log"),
}
EV_WRITTEN_KINDS = ("qa-record-written", "owed-written")


def _func_by_line(src):
    func_by_line = {}
    cur = "<main>"
    for ln, raw in enumerate(src.split("\n"), 1):
        m = re.match(r"^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{?", raw) or re.match(r"^function\s+([A-Za-z_][A-Za-z0-9_]*)", raw)
        if m and not raw.startswith((" ", "\t")):
            cur = m.group(1)
            func_by_line[ln] = cur
            if raw.rstrip().endswith("}"):
                cur = "<main>"
            continue
        func_by_line[ln] = cur
        if raw == "}":
            cur = "<main>"
    return func_by_line


def _stmt_starts_with(text, word):
    return re.match(r"^\s*(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*" + re.escape(word) + r"(?![A-Za-z0-9_-])", text) is not None


def _guard_swallowed(text):
    """True when the guard call is followed by an `||` alternative that is not a die / exit: its refusal would be ignored."""
    return re.search(r"\|\|(?!\s*(?:die|exit)\b)", text) is not None


def rule_guard(path, src):
    """Guard-adjacency (3.1): every git add -A class statement of the engine is immediately preceded, in the same list, by a call to
    guard_release_evidence_paths (the previous statement, or the guard call earlier in the same && / ; chain)."""
    rows = []
    stmts = list(lex_sh(src))
    for k, st in enumerate(stmts):
        text = mask_for_tags(st)
        if not add_patterns_hit(text) and not any(add_patterns_hit("\n".join(t for (_l, t) in h["body"])) for h in st.heredocs
                                                   if _PIPE_INTERP.search(text)):
            continue
        guarded = False
        # a guard whose refusal is swallowed (`guard || true`, `guard || :`, any `||` list on the guard statement) guards nothing
        if k > 0 and _stmt_starts_with(mask_for_tags(stmts[k - 1]), GUARD_WORD) and not mut("guard-any-previous") \
                and (mut("guard-allow-or") or not _guard_swallowed(mask_for_tags(stmts[k - 1]))):
            guarded = True
        if _stmt_starts_with(text, GUARD_WORD):
            m = re.search(r"&&\s*", text)  # `;` ends the statement, so a `guard; add` pair is the previous-statement form
            guarded = guarded or (m is not None and not _guard_swallowed(text[:m.start()]))
        if mut("guard-any-previous") and k > 0 and GUARD_WORD in "".join(mask_for_tags(x) for x in stmts[max(0, k - 5):k]):
            guarded = True
        if not guarded:
            rows.append(("guard", path, st.line, norm(text)[:100]))
    return rows


def _case_arms(stmts, k):
    """For the statement k = `case ... in`, return (labels, star_has_die, end_index) of the case block (labels at statement start)."""
    labels = []
    star_die = None
    j = k + 1
    cur = None
    cur_text = []
    while j < len(stmts):
        t = mask_for_tags(stmts[j])
        if t.strip() == "esac":
            break
        m = re.match(r"^\s*([A-Za-z_*][A-Za-z0-9_*|]*)\)\s*(.*)$", t, re.S)
        if m and cur is None:
            cur = m.group(1).split("|")
            cur_text = [m.group(2)]
        elif cur is not None:
            cur_text.append(t)
        if cur is not None and ";;" in (cur_text[-1] if cur_text else ""):
            labels.extend(cur)
            if "*" in cur:
                star_die = any(re.search(r"(?<![A-Za-z0-9_-])die(?![A-Za-z0-9_-])", x) for x in cur_text)
            cur = None
            cur_text = []
        j += 1
    return labels, star_die, j


def rule_arms(path, src):
    """Every ev_probe statement is followed by case "$EV_OUTCOME" with the four literal arms VALID INVALID ABSENT UNREADABLE (design 1.6);
    an extra *) arm is allowed only when it calls die; nothing else may stand between the probe and the case."""
    rows = []
    stmts = list(lex_sh(src))
    for k, st in enumerate(stmts):
        text = mask_for_tags(st)
        if not _stmt_starts_with(text, "ev_probe"):
            continue
        nxt = mask_for_tags(stmts[k + 1]) if k + 1 < len(stmts) else ""
        if not re.match(r'^\s*case\s+"\$\{?EV_OUTCOME\}?"\s+in\s*$', nxt):
            rows.append(("arms", path, st.line, "ev_probe is not followed by case \"$EV_OUTCOME\" in"))
            continue
        labels, star_die, _e = _case_arms(stmts, k + 1)
        missing = [a for a in EV_ARMS if a not in labels]
        if missing and not mut("arms-allow-missing"):
            rows.append(("arms", path, st.line, "case lacks the literal arm(s): " + ",".join(missing)))
        extra = [x for x in labels if x not in EV_ARMS and x != "*"]
        if extra:
            rows.append(("arms", path, st.line, "case has arm(s) outside the four outcomes: " + ",".join(extra)))
        if "*" in labels and not star_die and not mut("arms-star-without-die"):
            rows.append(("arms", path, st.line, "the *) arm does not call die"))
    return rows


def rule_placement(path, src):
    """ev_write KIND only inside the functions design 2.6 names; the *-written kinds are the module's own and never named by the engine."""
    rows = []
    fbl = _func_by_line(src)
    for st in lex_sh(src):
        text = mask_for_tags(st)
        fn = fbl.get(st.line, "<main>")
        for m in re.finditer(r"(?<![A-Za-z0-9_-])ev_write\s+([a-z][a-z-]*)", text):
            kind = m.group(1)
            ok = EV_WRITE_PLACES.get(kind)
            if ok is None:
                rows.append(("placement", path, st.line, "ev_write of an unknown kind '%s'" % kind))
            elif fn not in ok and not mut("placement-any-function"):
                rows.append(("placement", path, st.line, "ev_write %s in %s (allowed only in %s)" % (kind, fn, ",".join(ok))))
        for w in EV_WRITTEN_KINDS:
            if re.search(r"(?<![A-Za-z0-9_-])" + re.escape(w) + r"(?![A-Za-z0-9_-])", text):
                rows.append(("placement", path, st.line, "the module-only kind '%s' is named outside the module" % w))
    return rows


def rule_module(path, src):
    """Module self-scan (1.5): every _ev_k_* reader is called only from ev_probe (the dispatcher), exactly once there, and ends by setting
    its outcome (_ev_set, directly or through a helper that does)."""
    rows = []
    fbl = _func_by_line(src)
    lines = src.split("\n")
    bodies = {}
    for ln, raw in enumerate(lines, 1):
        fn = fbl.get(ln, "<main>")
        bodies.setdefault(fn, []).append(raw)
    texts = {f: "\n".join(b) for f, b in bodies.items()}
    defined = [f for f in texts if f.startswith("_ev_k_")]
    for f in sorted(defined):
        callers = [g for g, t in texts.items() if g != f and re.search(r"(?<![A-Za-z0-9_-])" + f + r"(?![A-Za-z0-9_-])", t)]
        for g in callers:
            if g != "ev_probe" and not mut("module-allow-any-caller"):
                rows.append(("module", path, 0, "%s is called from %s (only the dispatcher ev_probe may call it)" % (f, g)))
        if "ev_probe" not in callers:
            rows.append(("module", path, 0, "%s is never called from the dispatcher ev_probe" % f))
    # which functions set the outcome: directly (_ev_set) or by calling one that does (fixpoint)
    sets = {f for f, t in texts.items() if re.search(r"(?<![A-Za-z0-9_-])_ev_set(?![A-Za-z0-9_-])", t)}
    changed = True
    while changed:
        changed = False
        for f, t in texts.items():
            if f in sets:
                continue
            for g in list(sets):
                if re.search(r"(?<![A-Za-z0-9_-])" + re.escape(g) + r"(?![A-Za-z0-9_-])", t):
                    sets.add(f); changed = True; break
    for f in sorted(defined):
        if f not in sets and not mut("module-no-outcome-check"):
            rows.append(("module", path, 0, "%s never sets an outcome (_ev_set)" % f))
    return rows


RULES = {"guard": rule_guard, "arms": rule_arms, "placement": rule_placement, "module": rule_module}


def main(argv):
    root = os.getcwd()
    needles = None
    allow = None
    mode = "census"
    rule = None
    rfile = None
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--root":
            root = argv[i + 1]; i += 2
        elif a == "--needles":
            needles = argv[i + 1]; i += 2
        elif a == "--allowlist":
            allow = argv[i + 1]; i += 2
        elif a == "--mode":
            mode = argv[i + 1]; i += 2
        elif a == "--rule":
            rule = argv[i + 1]; i += 2
        elif a == "--file":
            rfile = argv[i + 1]; i += 2
        else:
            sys.stderr.write("usage: evidence_census.sh [--root DIR] [--needles DIR] [--allowlist FILE] [--mode census|needles|counts|check]\n")
            return 64
    here = os.path.dirname(os.path.abspath(__file__))
    if needles is None:
        needles = os.path.join(root, "tests/release/fixtures/evidence_census")
    if allow is None:
        allow = os.path.join(root, "tests/release/evidence_raw_read_allowlist.tsv")
    try:
        fails = run_needles(needles)
        if fails:
            sys.stderr.write("evidence_census: BLIND - control needles failed (no census printed):\n")
            for f in fails:
                sys.stderr.write("  " + f + "\n")
            return 2
        if mode == "needles":
            print("NEEDLES-OK")
            return 0
        if mode == "rules":
            # structural rules over ONE file (design 1.5, 1.6, 3.1): prints rule<TAB>file<TAB>line<TAB>message per violation, rc 0
            if rule not in RULES or not rfile:
                sys.stderr.write("usage: --mode rules --rule guard|arms|placement|module --file PATH\n")
                return 64
            with open(rfile, "rb") as fh:
                src = fh.read().decode("utf-8", "surrogateescape")
            rel = os.path.relpath(rfile, root) if rfile.startswith(root) else rfile
            for r in sorted(RULES[rule](rel, src), key=lambda x: (x[2], x[3])):
                print("\t".join(str(x) for x in r))
            return 0
        files, rows = census(root)
        if not rows:
            sys.stderr.write("evidence_census: BLIND - the census is empty\n")
            return 2
        if mode == "counts":
            counts, detail = add_counts(root, files)
            for f in sorted(counts):
                print("%s\t%d" % (f, counts[f]))
            return 0
        al = load_allowlist(allow)
        errs, matched = check_allowlist(al, rows)
        out = apply_allowlist(rows, matched)
        if mode == "check":
            for e in errs:
                sys.stderr.write(e + "\n")
            return 1 if errs else 0
        for e in errs:
            sys.stderr.write("allowlist: " + e + "\n")
        for r in out:
            print("\t".join(r))
        return 0
    except RuntimeError as e:
        sys.stderr.write("evidence_census: BLIND - %s\n" % e)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
