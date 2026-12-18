#!/usr/bin/env python3
"""fixture_site_property.py - the property check of scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh

STATUS (round 7, review S1): a SECONDARY TRIPWIRE, not a proof and not the protection. It reads text; spellings it
  does not list (sed `e`, env -S, bash /dev/stdin, python spawn, a git argument after the first, CDPATH) pass it.
  The protection is physical containment (scripts/lib/fixture_contain.sh), proven by tests/test_fixture_containment.sh.

Purpose
  The mutation test builds throwaway fixture repositories. A fixture that failed inside $(...) left an empty
  path, and an empty path reaching `git -C ""`, `cd ""` or `"$F/..."` acts on the caller's repository. This
  tool derives from the TEXT of the script, without matching the names or spellings of its helpers, whether
  that can still happen:
    * creator functions = functions that make directories, copies or repositories, directly, through a
      creator they call, or through a creator they substitute (so a new wrapper is found by its behaviour);
    * S1  every command substitution of a creator is a plain assignment `V="$(creator ...)"` followed by
          `|| exit N` (N not 0) or `|| setup_bug`/`die`; `local V=...`, `export V=...`, `|| true`, no handler
          at all, or a substitution used as an argument are findings;
    * S3  every function that uses a path argument (`$1` or an alias of it) in a path position (`-C`, `--root`,
          `cd`, `rm`, `"$1/..."`, a redirection) must refuse an empty argument itself: a first-command guard,
          `${1:?}`, or only pass it whole to a function that does (derived to a fixpoint);
    * S4  every expansion of a variable that holds a creator's result is `${V:?}`, or the whole word as the
          first argument of such a guarded function, or printed;
    * S4b every variable that is USED as a place (git -C V, --root V, cd V, an argument of rm/mkdir/chmod/touch/..., the last
          argument of cp/mv, a redirection target, the target of git init/clone), wherever it came from, must be non-empty by
          construction (every assignment is a literal, `${V:?}`, a path under such a variable, or a substitution followed by a
          terminating handler) or be guarded at the use;
    * S5  constructs the analysis cannot follow are findings (a NAMED list, not a proof that nothing else exists): eval, alias,
          source/., builtin, coproc, the `function` keyword, `command` other than -v/-V, `bash -c`, `export -f`, namerefs, `printf
          -v`, `mapfile -C`, `${!x}`, `${x@P}`, a trap with a command string, command_not_found_handle, PS0-PS4 and PROMPT_COMMAND,
          set -a, unset of a function or nameref, process substitution, backticks, a command substitution inside arithmetic or in an
          unquoted heredoc body, grouping (subshell, brace group) inside a substitution, a command word that is not a plain literal
          (a backslash, quotes, a variable, a line continuation), a function defined twice, nested, spelled `name ()` or shadowing
          a command, `set -o pipefail` missing or switched off;
    * S6  SINKS (the round-5 replacement of the source-chasing proof): git, cd, pushd and popd may be spelled only inside the guarded
          helpers (gitc, ginit, fixdir for git; cdt for cd), after the helper's first call of `fixdir`; every function that takes a
          path and acts on it (gitc ginit cdt runner gate genv fingerprint ixstate) must call `fixdir`; a shell started with -c/-s/-
          or without a script, a wrapper (env, timeout, nice, nohup, exec, time) that runs anything but a shell, `find -exec`, a command
          head that is neither a builtin, a function of the file nor on a closed list of tools, a GIT_* variable that can redirect git,
          T assigned more than once or not readonly, and a python snippet that can start a process, change directory or evaluate
          text are findings. `fixdir` itself (run time: the resolved path must lie under the scratch dir, and for `repo` the git top
          level too) is proven by executing its body, not by this text analysis;
    * S1b a creator substitution must be ONE command (the status of `clone x; true` is true's) and its assignment must not run in
          a subshell or a pipeline stage (the variable would be lost to the caller).
  Modes: check, info, sites, cut, cutcall, funcs (they feed the injection runs of the test) and instrument, census (the run-time
  census: `instrument` writes a copy whose creator functions log their caller line, `census` compares the log of one unchanged run
  with the creator calls of the text and demands EQUALITY, so a call the text analysis does not see, or a site the run never made, fails).
Limits (stated, not hidden)
  This is a lexical analysis of bash, not a bash interpreter, and NO claim is made that every spelling of a creator, of git or of a
  directory change is found. What the analysis DOES claim: the named constructs of S5 and the sink rules of S6 are findings, and a
  text it does not understand in those respects is not silently accepted. It does not model: a function body built at run time, a
  command word produced by a glob or by IFS splitting, `case` patterns inside a subshell (the paren depth is approximate),
  `declare` forms other than -n/-f, and any construct that neither list names. The test file that proves the property
  (tests/test_fixture_failure_leaves_repo_untouched.sh) runs git and cd itself and is outside this analysis. What stands behind the
  gaps is not the lexical analysis: the run-time guard `fixdir` on every sink (proven by executing it and mutants of it), the census of an
  unchanged run (every creator call of the run is a call of the text, as a multiset), the injection of a failure at every site with
  each layer alone, and the empty-argument call of every path-taking function. A construct that evades the lists AND reaches
  git or cd only through a helper cannot reach outside the scratch dir; one that reaches them without a helper is not claimed caught.
Usage:   fixture_site_property.py <mode> <script> [args]
Exit:    check: 0 no finding, 1 findings (printed), other modes 0, 2 usage.
Dependencies: python3 (standard library only). Classification: universal (§11.4.17).
"""
import re, sys
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

LEX_FLAGS = set()  # (line, kind): constructs the analysis cannot follow; analyse() turns each into a finding (closed world)

KW_OPEN = {"for", "while", "until", "if", "case", "select"}
KW_CLOSE = {"done", "fi", "esac"}
KW_SKIP = {"then", "do", "else", "elif", "!", "time", "if", "while", "until"}
HANDLERS = {"exit", "setup_bug", "die", "return"}
CONSUMERS = {"cd", "rm", "mkdir", "mv", "cp", "touch", "ln", "chmod", "git", "find", "sed", "tee", "install"}
PATH_FLAGS = {"-C", "--root", "-d"}


def lex(text, base_line=1):
    """tokens: (kind, text, line); kind W word, O operator. Heredoc bodies and comments are skipped."""
    toks, i, n, line = [], 0, len(text), base_line
    pend = []  # heredoc tags waiting for the end of the line

    def read_word(i, line):
        j, start = i, i
        while j < n:
            c = text[j]
            if c == "(" and text.startswith("()", j) and j > start:
                j += 2
                continue
            if c == "&" and ((j > start and text[j - 1] in "<>") or (j == start and text.startswith("&>", j))):
                j += 1  # >&2, 2>&1, &>file: part of the redirection word
                continue
            if c in " \t\n;&|()":
                break
            if c == "\\" and j + 1 < n:
                if text[j + 1] == "\n":
                    line += 1
                j += 2
                continue
            if c == "'":
                k = text.find("'", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k + 1
                continue
            if c == '"':
                j, line = skip_dq(j, line)
                continue
            if c == "$" and j + 1 < n and text[j + 1] == "'":
                k = j + 2
                while k < n and text[k] != "'":
                    k += 2 if text[k] == "\\" else 1
                line += text.count("\n", j, k)
                j = k + 1
                continue
            if c == "$" and j + 1 < n and text[j + 1] == "(":
                j, line = skip_paren(j + 1, line)
                continue
            if c == "$" and j + 1 < n and text[j + 1] == "{":
                j, line = skip_brace(j + 1, line)
                continue
            if c == "`":
                LEX_FLAGS.add((line, "backtick command substitution"))
                k = text.find("`", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k + 1
                continue
            if c in "<>" and j + 1 < n and text[j + 1] == "(":
                LEX_FLAGS.add((line, "process substitution"))
            if c == "<" and text.startswith("<<<", j):
                j += 3  # a here-string: its word is read as a word, never as a here-document tag (round 5, R5-3)
                continue
            if c == "<" and text.startswith("<<", j):
                m = re.match(r"<<-?\s*(['\"]?)([A-Za-z_][\w]*)\1", text[j:])
                if m:
                    pend.append((m.group(2), m.group(1) != ""))
                    j += m.end()
                    continue
                LEX_FLAGS.add((line, "here-document whose tag the lexer does not model"))
            j += 1
        return j, line

    def skip_dq(j, line):
        j += 1
        while j < n and text[j] != '"':
            c = text[j]
            if c == "\\":
                j += 2
                continue
            if c == "\n":
                line += 1
            if c == "$" and j + 1 < n and text[j + 1] == "(":
                j, line = skip_paren(j + 1, line)
                continue
            if c == "$" and j + 1 < n and text[j + 1] == "{":
                j, line = skip_brace(j + 1, line)
                continue
            if c == "`":
                LEX_FLAGS.add((line, "backtick command substitution"))
                k = text.find("`", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k
            j += 1
        return j + 1, line

    def skip_paren(j, line):  # text[j] == "("
        depth = 0
        if text.startswith("((", j):  # arithmetic: a command substitution inside it would never be seen
            e = text.find("))", j)
            seg = text[j:(n if e < 0 else e)]
            if "$(" in seg or "`" in seg:
                LEX_FLAGS.add((line, "command substitution inside arithmetic"))
        while j < n:
            c = text[j]
            if c == "\n":
                line += 1
            if c == "'":
                k = text.find("'", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k
            elif c == '"':
                j, line = skip_dq(j, line)
                continue
            elif c == "\\":
                j += 1
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
                if depth == 0:
                    return j + 1, line
            j += 1
        return j, line

    def skip_brace(j, line):  # text[j] == "{"
        depth = 0
        while j < n:
            c = text[j]
            if c == "\n":
                line += 1
            if c == "'":
                k = text.find("'", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k
            elif c == '"':
                j, line = skip_dq(j, line)
                continue
            elif c == "\\":
                j += 1
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    return j + 1, line
            j += 1
        return j, line

    while i < n:
        c = text[i]
        if c == "\n":
            toks.append(("O", "\n", line))
            line += 1
            i += 1
            if pend:
                for tag, quoted in pend:
                    found = False
                    while i < n:
                        e = text.find("\n", i)
                        e = n if e < 0 else e
                        row = text[i:e]
                        i = min(e + 1, n)
                        line += 1
                        if row.strip() == tag:
                            found = True
                            break
                        if not quoted and ("$(" in row or "`" in row):
                            LEX_FLAGS.add((line - 1, "command substitution in an unquoted heredoc body"))
                    if not found:
                        LEX_FLAGS.add((line, "here-document %s never terminated (the rest of the file was skipped)" % tag))
                pend = []
            continue
        if c in " \t":
            i += 1
            continue
        if c == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if text.startswith("&&", i) or text.startswith("||", i):
            toks.append(("O", text[i:i + 2], line))
            i += 2
            continue
        if c in ";&|()":
            if c == "|" and text.startswith("|&", i):
                toks.append(("O", "|&", line))
                i += 2
                continue
            toks.append(("O", c, line))
            i += 1
            continue
        j, line2 = read_word(i, line)
        if j == i:
            j = i + 1
        toks.append(("W", text[i:j], line))
        line = line2
        i = j
    return toks


def commands(toks):
    """split tokens into commands: dict(words, op (the operator after it), line, end, sub). `sub` > 0 when the command runs in a
    subshell (inside `( )`, or in a brace group that is a pipeline stage or is backgrounded): its assignments are lost to the caller."""
    out, cur, first, pd = [], [], None, 0
    opens = []  # indexes (in out) of the open brace groups
    for kind, t, ln in toks:
        if kind == "W":
            if t in ("{", "}") and (not cur or cur[-1][0].endswith("()")):
                if cur:
                    out.append({"words": [w for w, _ in cur], "op": "", "line": first, "end": cur[-1][1], "sub": pd})
                    cur = []
                out.append({"words": [t], "op": "", "line": ln, "end": ln, "brace": True, "sub": pd})
                if t == "{":
                    opens.append(len(out) - 1)
                elif opens:
                    o = opens.pop()
                    out[-1]["close_of"] = o
                continue
            if not cur:
                first = ln
            cur.append((t, ln))
        else:
            pd_cmd = pd  # the depth the command before this operator ran at (a `)` closes the subshell AFTER it)
            if t == "(" and not (cur and cur[-1][0].endswith("=")):
                pd += 1
            elif t == ")" and pd > 0:
                pd -= 1
            if cur:
                out.append({"words": [w for w, _ in cur], "op": t, "line": first, "end": cur[-1][1], "sub": pd_cmd if t == ")" else pd})
                cur = []
            elif t in ("&&", "||", "|", "|&", "&") and out:
                out[-1]["op"] = out[-1]["op"] or t
    if cur:
        out.append({"words": [w for w, _ in cur], "op": "", "line": first, "end": cur[-1][1], "sub": pd})
    # a brace group that is a pipeline stage or is backgrounded runs in a subshell
    for k, c in enumerate(out):
        if "close_of" in c:
            o = c["close_of"]
            if c["op"] in ("|", "|&", "&") or (o > 0 and out[o - 1]["op"] in ("|", "|&")):
                for i in range(o, k + 1):
                    out[i]["sub"] = out[i].get("sub", 0) + 1
    # drop leading shell keywords so the first word is the real command
    for c in out:
        w = c["words"]
        c["lead"] = []
        while w and w[0] in KW_SKIP:
            c["lead"].append(w.pop(0))
        c["words"] = w
    return [c for c in out if c["words"]]


def find_subst(raw):
    """(masked, inners): command substitutions of a raw word, outermost only; masked has them replaced."""
    inners, masked, i, n = [], [], 0, len(raw)
    sq = False
    while i < n:
        c = raw[i]
        if c == "'" and not sq:
            k = raw.find("'", i + 1)
            k = n - 1 if k < 0 else k
            masked.append("'" + "x" * (k - i - 1) + "'")
            i = k + 1
            continue
        if c == "\\":
            masked.append(raw[i:i + 2])
            i += 2
            continue
        if c == "$" and i + 1 < n and raw[i + 1] == "(" and not raw.startswith("$((", i):
            depth, j = 0, i + 1
            while j < n:
                d = raw[j]
                if d == "'":
                    k = raw.find("'", j + 1)
                    j = n - 1 if k < 0 else k
                elif d == '"':
                    j += 1
                    while j < n and raw[j] != '"':
                        if raw[j] == "\\":
                            j += 1
                        elif raw[j] == "$" and j + 1 < n and raw[j + 1] == "(":
                            dd, jj = 0, j + 1
                            while jj < n:
                                if raw[jj] == "(":
                                    dd += 1
                                elif raw[jj] == ")":
                                    dd -= 1
                                    if dd == 0:
                                        break
                                jj += 1
                            j = jj
                        j += 1
                elif d == "\\":
                    j += 1
                elif d == "(":
                    depth += 1
                elif d == ")":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            inners.append(raw[i + 2:j])
            masked.append("$(S)")
            i = j + 1
            continue
        masked.append(c)
        i += 1
    return "".join(masked), inners


def functions(cmds):
    """name -> (start index, end index) in cmds; body = cmds[start+1:end]."""
    fns, i = {}, 0
    while i < len(cmds):
        w = cmds[i]["words"]
        name = None
        if w[0].endswith("()") and len(w[0]) > 2:
            name = w[0][:-2]
        elif len(w) >= 3 and w[1] == "()":
            name = w[0]
        if name:
            # the opening brace is either a word of this command ("{") or the next command
            depth, j = 0, i
            opened = False
            while j < len(cmds):
                ws = cmds[j]["words"]
                for x in ws:
                    if x == "{":
                        depth += 1
                        opened = True
                    elif x == "}":
                        depth -= 1
                if opened and depth <= 0:
                    break
                j += 1
            fns[name] = (i + 1, j)
            i = j + 1
            continue
        i += 1
    return fns


def is_assign(word):
    return re.match(r"^[A-Za-z_]\w*\+?=", word) is not None


def first_cmd_word(inner):
    cs = commands(lex(inner))
    for c in cs:
        for w in c["words"]:
            if not is_assign(w):
                return w, c["words"]
    return "", []


def all_subst(cmds):
    """every command substitution at any depth: (inner text, containing command)."""
    out, work = [], [(c, c["words"]) for c in cmds]
    while work:
        c, words = work.pop()
        for w in words:
            _, inners = find_subst(w)
            for s in inners:
                out.append((s, c))
                for ic in commands(lex(s, c["line"])):
                    work.append((c, ic["words"]))
    return out


def creator_head(inner, creators):
    """(name, single): the creator called by ANY command of a substitution's text, and whether that text is exactly one command."""
    cs = commands(lex(inner))
    heads = []
    for c in walk(cs):
        k = cmd_word(c["words"])
        if k < len(c["words"]) and c["words"][k] in creators:
            heads.append(c["words"][k])
    return (heads[0] if heads else ""), len(cs) == 1


def cmd_word(w):
    """the command word of a command: the first word that is not a variable assignment."""
    i = 0
    while i < len(w):
        x = w[i]
        if is_assign(x):
            i += 1
        elif re.fullmatch(r"[0-9]*(>>?|<|>\||&>>?|<>)", x):  # a redirection operator with its target as the next word
            i += 2
        elif re.match(r"^[0-9]*(>>?|<<?<?|>\||&>>?|<>|>&|<&)\S", x):  # redirection with the target attached
            i += 1
        else:
            return i
    return len(w)


def creator_set(cmds, fns):
    """functions that create a fixture: they make directories / copies / repositories, directly, through a
    creator they call, or through a creator they substitute."""
    creators = set()
    changed = True
    while changed:
        changed = False
        for f, (a, b) in fns.items():
            if f in creators:
                continue
            body = cmds[a:b + 1]
            hit = False
            for c in body:
                w = c["words"]
                k = cmd_word(w)
                if k < len(w):
                    h = w[k]
                    if (h in ("mkdir", "ginit", "mktemp", "install", "rsync", "tar", "mkfifo") or h in creators
                            or (h in ("cp", "mv") and any(re.fullmatch(r"-[A-Za-z]*[arRlsT][A-Za-z]*|--(archive|recursive|link|symbolic-link)", x) for x in w[k + 1:]))
                            or (h == "git" and any(x in ("init", "clone", "worktree") for x in w[k + 1:]))):
                        hit = True
                for s_, _ in all_subst([c]):
                    if first_cmd_word(s_)[0] in creators:
                        hit = True
            if hit:
                creators.add(f)
                changed = True
    return creators


def terminator(w):
    """a command that ends the whole script: `exit <non-zero number>`, `setup_bug`, `die` (`return` only leaves a function)."""
    if not w:
        return False
    if w[0] == "exit":
        return len(w) == 2 and re.fullmatch(r"[1-9][0-9]*", w[1]) is not None
    return w[0] in ("setup_bug", "die")


def handler_ok(cmds, k):
    """the statement at k is followed by `|| <handler>` and the handler stops the script: a terminator, or a brace group
    whose LAST command is a terminator (`|| { echo ...; exit 2; }`); `|| echo`, `|| return`, `|| exit "$v"`, `|| true` are not."""
    c = cmds[k]
    if c["op"] != "||" or k + 1 >= len(cmds):
        return False
    w = cmds[k + 1]["words"]
    if w[0] != "{":
        return terminator(w) and cmds[k + 1]["op"] not in ("|", "|&", "&") and cmds[k + 1].get("sub", 0) <= c.get("sub", 0)
    depth, j, last = 0, k + 1, None
    while j < len(cmds):
        ws = cmds[j]["words"]
        if ws[0] == "{":
            depth += 1
        elif ws[0] == "}":
            depth -= 1
            if depth == 0:
                break
        elif depth == 1:
            last = ws
            if cmds[j].get("sub", 0) > c.get("sub", 0):
                return False  # the terminator would run in a subshell: it would not stop the script (round 5, R5-5)
        j += 1
    # the group must not be a pipeline stage or be backgrounded: `|| { ...; exit 2; } | cat` stops nothing
    return (j < len(cmds) and last is not None and terminator(last)
            and cmds[j]["op"] not in ("|", "|&", "&") and cmds[k + 1].get("sub", 0) <= c.get("sub", 0))


def expansions(masked, var):
    """forms of var in a masked word: list of (kind, text)."""
    out = []
    for m in re.finditer(r"\$\{(%s)(?![\w])(:?[-=+?])?([^}]*)\}|\$(%s)(?![\w])" % (re.escape(var), re.escape(var)), masked):
        if m.group(1):
            op = m.group(2) or ""
            out.append(("guard" if op == ":?" else ("default" if op else "braced"), m.group(0)))
        else:
            out.append(("bare", m.group(0)))
    return out


def whole(masked, var):
    return re.fullmatch(r'"?\$\{?%s\}?"?' % re.escape(var), masked) is not None


def cmdhead(words):
    """the effective command word (after variable-assignment prefixes), '' when the command is only assignments."""
    k = cmd_word(words)
    return words[k] if k < len(words) else ""


def argno(words, wi):
    """the argument position of words[wi] counted from the effective command word (the command word itself is 0)."""
    return wi - cmd_word(words)


def pathbearing(words, wi, masked, var):
    """a bare expansion of var in words[wi] is used as a path root."""
    if re.search(r"\$\{?%s\}?[/.]" % re.escape(var), masked):
        return True
    if masked[:1] in "<>" or re.match(r"^[0-9]*[<>]", masked):
        return True
    prev = words[wi - 1] if wi else ""
    if prev in PATH_FLAGS:
        return True
    if argno(words, wi) >= 1 and cmdhead(words) in CONSUMERS and whole(masked, var):
        return True
    return False


PLAIN = re.compile(r"[A-Za-z_][A-Za-z0-9_.+-]*")  # a plain literal command word: no quote, backslash, expansion or continuation
OK_HEADS = {"[", "[[", ":", "{", "}", "((", "!", '"$BASH"', '"${BASH}"'}
# Only text run by the CURRENT shell can reach a shell function: external wrappers (env, timeout, xargs, nice, ...) cannot call
# a function that is not exported, and exporting one (export -f) is itself a finding.
RUNNERS = {"eval", "alias", "unalias", "source", ".", "builtin", "coproc", "function"}
SHELLS = {"bash", "sh", "dash", "ksh", "zsh", "ash", "busybox", "fish", "csh", "tcsh"}
SHADOW = {"cd", "git", "cp", "mkdir", "rm", "mv", "command", "test", "printf", "echo", "find", "sed", "grep", "cat", "tee", "touch",
          "ln", "bash", "sh", "python3", "python", "timeout", "pwd", "dirname", "basename", "mktemp", "sort", "chmod", "read", "local",
          "export", "unset", "set", "shift", "return", "exit", "true", "false", "wait", "kill", "trap", "readlink", "realpath",
          "tail", "head", "sha256sum", "stat", "diff", "cmp", "awk", "tr", "wc", "ls", "rmdir", "install", "tar", "rsync", "mapfile"}


def walk(cmds):
    """every command, with the commands of every command substitution at any depth."""
    pats = case_patterns(cmds)
    for k, c in enumerate(cmds):
        if k in pats:
            continue
        yield c
        for w in c["words"]:
            for s_ in find_subst(w)[1]:
                yield from walk(commands(lex(s_, c["line"])))


def case_patterns(cmds):
    """indexes of the commands that are case patterns (`a | b)`), not commands."""
    skip, depth = set(), 0
    for k, c in enumerate(cmds):
        if c["words"][0] == "case":
            depth += 1
        elif c["words"][0] == "esac":
            depth -= 1
        if depth > 0 and c["op"] == ")" and c["words"][0] != "case":
            skip.add(k)
            j = k - 1
            while j >= 0 and cmds[j]["op"] == "|":
                skip.add(j)
                j -= 1
    return skip


def kw_depths(cmds):
    out, d = [], 0
    for c in cmds:
        out.append(d)
        if any(x in ("if", "while", "until") for x in c["lead"]) or c["words"][0] in ("for", "case", "select"):
            d += 1
        if c["words"][0] in KW_CLOSE:
            d -= 1
    return out


def closed_world(cmds, fns, text):
    """S5: everything the analysis cannot follow is a finding. A creator reached through a spelling or a mechanism the checker does
    not model would be neither checked here nor injected at run time, so such a construct may not appear at all."""
    bad = []
    pats = case_patterns(cmds)
    names = {}
    for k, c in enumerate(cmds):
        w = c["words"]
        if k in pats or c.get("brace"):
            continue
        # function definition spellings
        if w[0].endswith("()") and len(w[0]) > 2:
            names.setdefault(w[0][:-2], []).append(k)
            continue
        if len(w) >= 3 and w[1] == "()":
            names.setdefault(w[0], []).append(k)
            continue
        if c["op"] == "(" and len(w) == 1 and PLAIN.fullmatch(w[0]) and k + 1 < len(cmds) and cmds[k + 1]["words"][0] == "{":
            bad.append("S5 function definition spelled `name ()`: line %d" % c["line"])
    for nm, ks in names.items():
        if len(ks) > 1:
            bad.append("S5 function %s is defined %d times (a later definition replaces the one analysed): lines %s" % (nm, len(ks), ",".join(str(cmds[k]["line"]) for k in ks)))
        if nm in SHADOW:
            bad.append("S5 function %s shadows a command or builtin: line %d" % (nm, cmds[ks[0]]["line"]))
    depths = kw_depths(cmds)
    for nm, ks in names.items():
        for k in ks:
            inside = [f for f, (a, b) in fns.items() if f != nm and a <= k <= b]
            if inside or depths[k] > 0:
                bad.append("S5 function %s is defined inside %s: line %d" % (nm, "function " + inside[0] if inside else "a compound command", cmds[k]["line"]))
    for c in walk(cmds):
        w = c["words"]
        if c.get("brace"):
            continue
        for word in w:
            for s_ in find_subst(word)[1]:
                for t in lex(s_, c["line"]):
                    if (t[0] == "O" and t[1] in "()") or (t[0] == "W" and t[1] in ("{", "}")):
                        bad.append("S5 grouping inside a command substitution (subshell or brace group): line %d: %s" % (c["line"], s_.strip()[:60]))
                        break
        k = cmd_word(w)
        if k >= len(w):
            continue
        h = w[k]
        if h.endswith("()") or (len(w) > k + 1 and w[k + 1] == "()"):
            continue
        if not (PLAIN.fullmatch(h) or h in OK_HEADS):
            bad.append("S5 command word is not a plain literal (%r): line %d: %s" % (h, c["line"], " ".join(w)[:70]))
            continue
        rest = w[k + 1:]
        if h in ("mapfile", "readarray") and any(re.fullmatch(r"-[A-Za-z]*[Cc][A-Za-z]*", x) for x in rest):
            bad.append("S5 %s -C/-c runs a callback string the check cannot follow: line %d" % (h, c["line"]))
        if h in ("compgen", "complete", "bind", "enable", "let", "caller"):
            bad.append("S5 %s evaluates text or installs a handler the check cannot follow: line %d" % (h, c["line"]))
        if h in RUNNERS:
            bad.append("S5 %s runs text or another command the check cannot follow: line %d" % (h, c["line"]))
        if h in SHELLS and any(re.fullmatch(r"-[A-Za-z]*c[A-Za-z]*", x) for x in rest):
            bad.append("S5 %s -c runs a command string the check cannot follow: line %d" % (h, c["line"]))
        if h == "command" and not (rest and rest[0] in ("-v", "-V")):
            bad.append("S5 `command` other than -v/-V runs a command the check cannot follow: line %d" % c["line"])
        if h in ("declare", "typeset", "local", "export", "readonly") and any(re.fullmatch(r"-[A-Za-z]*[nf][A-Za-z]*", x) for x in rest):
            bad.append("S5 %s -n/-f (nameref or exported function): line %d" % (h, c["line"]))
        if h == "unset" and "-f" in rest or h == "unset" and "-n" in rest:
            bad.append("S5 unset -f/-n: line %d" % c["line"])
        if h == "shopt" and any("alias" in x for x in rest):
            bad.append("S5 shopt expand_aliases: line %d" % c["line"])
        if h == "printf" and rest and rest[0] == "-v":
            bad.append("S5 printf -v assigns a variable the check cannot follow: line %d" % c["line"])
        if h == "trap" and rest and len(rest) >= 2 and not PLAIN.fullmatch(rest[0].strip("'\"")) and rest[0] not in ("-", "-p", "--"):
            bad.append("S5 trap with a command string: line %d" % c["line"])
        if h == "set" and any(re.fullmatch(r"-[A-Za-z]*[a][A-Za-z]*", x) for x in rest):
            bad.append("S5 set -a: line %d" % c["line"])
    # string-evaluation sinks that are not commands: a word that holds one is a finding wherever it stands (round 6; round 5 R5-1)
    for c in walk(cmds):
        for word in c["words"]:
            if "${!" in word:
                bad.append("S5 indirect expansion ${!x} (the name it reads is not visible): line %d" % c["line"])
            if re.search(r"\$\{[^}]*@[A-Za-z]\}", word):
                bad.append("S5 ${x@op} parameter transformation (@P expands a prompt string, running command substitutions): line %d" % c["line"])
            if "command_not_found_handle" in word or re.search(r"(?<![\w])(PS[0-4]|PROMPT_COMMAND|BASH_ENV|BASH_XTRACEFD|SHELLOPTS|PS4)(?![\w])", word):
                bad.append("S5 a hook variable or handler that runs text (command_not_found_handle, PS0-PS4, PROMPT_COMMAND, BASH_ENV, SHELLOPTS): line %d" % c["line"])
    if not re.search(r"(?m)^\s*set\b[^#\n]*-[A-Za-z]*o\s+pipefail", text) and not re.search(r"(?m)^\s*set\s+-[A-Za-z]*e[A-Za-z]*\s+-o\s+pipefail", text):
        bad.append("S5 `set -o pipefail` is not enabled: a pipeline in a substitution would hide a creator's status")
    if re.search(r"set\s+\+[A-Za-z]*o\s+pipefail", text):
        bad.append("S5 `set +o pipefail` switches the status of pipelines off")
    for ln, kind in sorted(LEX_FLAGS):
        bad.append("S5 construct the property check cannot follow (%s): line %d" % (kind, ln))
    return bad


def assignments(cmds):
    """var -> list of (value word or None for an opaque assignment, command index, command)."""
    out = {}
    for k, c in enumerate(cmds):
        w = c["words"]
        h = w[0]
        if h == "for" and len(w) >= 3:
            vals = w[3:] if len(w) > 3 and w[2] == "in" else None
            out.setdefault(w[1], []).append(("for", vals, k, c))
        if h in ("read", "mapfile", "readarray", "getopts"):
            for x in w[1:]:
                if PLAIN.fullmatch(x) and not x.startswith("-"):
                    out.setdefault(x, []).append((None, None, k, c))
        for x in w:
            m = re.match(r"^([A-Za-z_]\w*)\+?=(.*)$", x, re.S)
            if m and (cmd_word(w) >= len(w) or w.index(x) < cmd_word(w) or h in ("local", "export", "declare", "readonly", "typeset")):
                out.setdefault(m.group(1), []).append(("=", m.group(2), k, c))
    return out


def established(cmds, strict):
    """variables that are non-empty wherever they are used: EVERY assignment is a literal, `${V:?}`, a path under an established
    variable, or a command substitution followed by a terminating handler."""
    asg = assignments(cmds)
    est, changed = set(), True

    def value_ok(kind, val, k):
        if kind == "for":
            return val is not None and all("$" not in x and "`" not in x and x not in ("", '""') for x in val)
        if kind is None:
            return False
        v = val.strip()
        if v.startswith("$(") or v.startswith('"$('):
            return handler_ok(cmds, k)
        if re.match(r'^"?\$\{[A-Za-z_]\w*:\?', v) or re.match(r'^"?\$\{\d+:\?', v):
            return True
        m = re.match(r'^"?\$\{?([A-Za-z_]\w*)\}?/', v)
        if m:
            return m.group(1) in est
        return v not in ("", '""', "''") and "$" not in v and "`" not in v

    while changed:
        changed = False
        for var, occ in asg.items():
            if var in est:
                continue
            if all(value_ok(kind, val, k) for kind, val, k, _ in occ):
                est.add(var)
                changed = True
    return est


WRITERS = {"rm", "mkdir", "rmdir", "chmod", "touch", "tee", "ln", "install", "sed", "find", "mktemp", "truncate", "chown", "shred"}


def usepos(words, wi, masked):
    """the word at wi is a place the command acts on: -C/--root/-d value, cd target, a writer's argument, the last argument of
    cp/mv (or after -t), a redirection target, the target of `git init`."""
    prev = words[wi - 1] if wi else ""
    h = cmdhead(words)
    a = argno(words, wi)
    if prev in PATH_FLAGS or (prev == "-t" and h in ("cp", "mv", "install")):
        return True
    if re.match(r"^[0-9]*[<>]", masked):
        return True
    if h in ("cd", "pushd") and a >= 1:
        return True
    if h in WRITERS and a >= 1:
        return True
    if h in ("cp", "mv") and wi == len(words) - 1:
        return True
    if h == "git" and prev in ("init", "clone"):
        return True
    return False


def loop_depths(cmds):
    """for every command: the number of loops (for/while/until/select) it stands in (a `case` or `if` does not count)."""
    out, stack = [], []
    for c in cmds:
        out.append(len(stack))
        w0 = c["words"][0]
        if w0 in ("for", "select") or "while" in c["lead"] or "until" in c["lead"]:
            stack.append("loop")
        elif w0 in ("case",) or "if" in c["lead"]:
            stack.append("other")
        elif w0 == "done" and stack:
            stack.pop()
        elif w0 in ("fi", "esac") and stack:
            stack.pop()
    return out


def call_sites(cmds, creators, fns=None):
    """every call of a creator function (a command, or a command of a substitution), one entry per call (a second call on the
    same line is a second entry): (line, end line, name, straight) where `straight` is True when the call runs exactly once per
    run of the script: not in a function body, not in a loop."""
    fns = fns or {}
    inside = set()
    for f, (a, b) in fns.items():
        inside.update(range(a - 1, b + 1))
    ld = loop_depths(cmds)
    pats = case_patterns(cmds)
    out = []
    for k, c in enumerate(cmds):
        if k in pats:
            continue
        stack = [(c, c["words"])]
        while stack:
            cc, words = stack.pop()
            kk = cmd_word(words)
            if kk < len(words) and words[kk] in creators:
                out.append((cc["line"], cc["end"], words[kk], k not in inside and ld[k] == 0))
            for w in words:
                for s_ in find_subst(w)[1]:
                    for ic in commands(lex(s_, cc["line"])):
                        stack.append((cc, ic["words"]))
    return out


# S6: the sinks (round 6). The earlier rounds chased the SOURCES of a fixture path (which function makes one, in which spelling)
# and lost to a new spelling each time. The SINKS are few: git, cd, pushd and the scripts that run git. This script may run them
# only inside the helpers listed here, and each of those must call `fixdir` before the sink; fixdir (a run-time check, proven by
# the injection legs of the test) refuses an empty path and any path or repository outside the scratch directory.
SINK_WORDS = ("git", "cd", "pushd", "popd")
# every function that takes a path and acts on it must refuse a path outside the scratch dir by calling fixdir itself
GUARDED_FUNCS = ("gitc", "ginit", "cdt", "runner", "gate", "genv", "fingerprint", "ixstate")
SINK_HELPERS = {"git": {"gitc": "repo", "ginit": "path", "fixdir": None}, "cd": {"cdt": "path"}}
BUILTIN_OK = {"[", "[[", ":", "{", "}", "((", "!", "if", "then", "else", "elif", "fi", "for", "while", "until", "do", "done", "case",
              "esac", "in", "select", "local", "return", "shift", "unset", "export", "readonly", "set", "trap", "exit", "echo",
              "printf", "command", "read", "true", "false", "wait", "test", "declare"}
EXTERNAL_OK = {"mkdir", "tail", "cp", "realpath", "bash", "find", "ln", "rm", "grep", "sha256sum", "python3", "sed", "dirname",
               "mktemp", "tr", "diff", "sort", "stat", "cat", "touch", "chmod", "env", "git", "cd", "head", "wc", "cmp"}
MESSAGE_HEADS = {"expect", "ok", "ko", "setup_bug", "echo", "printf", "grep", "tail"}  # their arguments are text that is printed or compared
GIT_ENV_OK = {"GIT_CONFIG_NOSYSTEM", "GIT_CONFIG_GLOBAL", "GIT_CEILING_DIRECTORIES"}
PY_SINKS = re.compile(r"\b(subprocess|os\.system|os\.popen|os\.exec\w*|os\.spawn\w*|os\.chdir|os\.fork|pty|shutil\.copytree|shutil\.move|"
                      r"ctypes|importlib|__import__|runpy)\b|\b(eval|exec|compile)\(")


def is_shell_word(x):
    return x in SHELLS or x in ('"$BASH"', '"${BASH}"', "$BASH", "${BASH}")


def sinks(cmds, fns, text):
    """S6: raw git/cd/pushd only inside the guarded helpers, shells only with a script argument, a closed list of command heads,
    the scratch dir variable assigned once, no GIT_* variable set except the allowed ones, no interpreter that can start a process."""
    bad = []
    owner = {}
    for f, (a, b) in fns.items():
        for k in range(a, b + 1):
            owner[k] = f

    def traverse():
        for k, c in enumerate(cmds):
            stack = [(c, c["words"])]
            while stack:
                cc, words = stack.pop()
                yield k, cc, words
                for w in words:
                    for s_ in find_subst(w)[1]:
                        for ic in commands(lex(s_, cc["line"])):
                            stack.append((cc, ic["words"]))

    pats = case_patterns(cmds)
    seen_guard = {}  # helper -> index of its first call of fixdir
    for k, c in enumerate(cmds):
        if k in pats or c.get("brace"):
            continue
        f = owner.get(k)
        if f in GUARDED_FUNCS and cmdhead(c["words"]) == "fixdir" and f not in seen_guard:
            seen_guard[f] = k
    for k, c, words in traverse():
        if k in pats or c.get("brace"):
            continue
        kk = cmd_word(words)
        h = words[kk] if kk < len(words) else ""
        f = owner.get(k)
        line = c["line"]
        in_for_list = words and words[0] == "for"
        # raw sink words: any word that IS git/cd/pushd/popd, as a command word or as an argument of a wrapper
        for wi, word in enumerate(words):
            if word in SINK_WORDS and not in_for_list and not (h == "command" and wi > kk and words[kk + 1] in ("-v", "-V")):
                allowed = SINK_HELPERS.get(word, {})
                if f in allowed and wi == kk:
                    if f in seen_guard and seen_guard[f] <= k:
                        continue
                    if f == "fixdir":
                        continue
                    bad.append("S6 %s runs %s before it calls fixdir: line %d" % (f, word, line))
                    continue
                bad.append("S6 raw `%s` outside the guarded helpers (%s): line %d: %s" % (word, "/".join(sorted(allowed)) or "none", line, " ".join(words)[:70]))
            # text that looks like a command line for a sink inside a quoted word (a string that a sink could evaluate)
            if word not in SINK_WORDS and h not in MESSAGE_HEADS and re.search(r"""(?:^|["'`;&|({]\s*)(?:git|cd|pushd|popd)(?=\s)""", word) and not in_for_list:
                bad.append("S6 a quoted word holds a command line that starts with git/cd/pushd (it could be evaluated): line %d: %s" % (line, word[:60]))
        if kk < len(words) and h:
            # a command head must be a builtin, a function defined here, or on the closed list of externals
            if not (h in BUILTIN_OK or h in fns or h in EXTERNAL_OK or h.endswith("()") or is_shell_word(h) or re.fullmatch(r"GIT_[A-Z_]+", h)
                    or h in ("{", "}", "(", ")")):
                bad.append("S6 command %r is neither a builtin, a function of this script nor on the closed list of commands: line %d" % (h, line))
            # shells: a script argument, never a command string, stdin script, here-document or here-string
            for wi in range(kk, len(words)):
                if is_shell_word(words[wi]):
                    rest = words[wi + 1:]
                    first = rest[0] if rest else ""
                    if any(re.fullmatch(r"-[A-Za-z]*[cs][A-Za-z]*|-", x) for x in rest if x.startswith("-")):
                        bad.append("S6 a shell reads a command string or its stdin (-c / -s / -): line %d: %s" % (line, " ".join(words)[:70]))
                    elif not first or first.startswith("-") or first.startswith("<"):
                        bad.append("S6 a shell without a script argument, or fed by a redirection of text: line %d: %s" % (line, " ".join(words)[:70]))
            # wrappers that run another command may run only a shell with a script
            if h in ("env", "timeout", "nice", "nohup", "exec", "time"):
                tail = [x for x in words[kk + 1:] if not is_assign(x) and not x.startswith("-") and x != '"$@"' and not re.fullmatch(r'"?\$\{?[@*0-9]', x)]
                if tail and not is_shell_word(tail[0]) and not re.fullmatch(r"[0-9.]+[smhd]?", tail[0]):
                    bad.append("S6 %s runs a command other than a shell script: line %d: %s" % (h, line, " ".join(words)[:70]))
            if h == "find" and any(x in ("-exec", "-execdir", "-ok", "-okdir") for x in words[kk + 1:]):
                bad.append("S6 find -exec runs a command the check cannot follow: line %d" % line)
        # GIT_* variables other than the allowed ones may not be set (GIT_DIR / GIT_WORK_TREE redirect git to the caller)
        for word in words:
            m = re.match(r"^(?:export\s+)?(GIT_[A-Z_]+)\+?=", word)
            if m and m.group(1) not in GIT_ENV_OK:
                bad.append("S6 %s is set: git may be redirected to another repository: line %d" % (m.group(1), line))
        if h in ("export", "declare", "readonly", "local", "typeset"):
            for word in words[kk + 1:]:
                m = re.match(r"^(GIT_[A-Z_]+)\+?=", word)
                if m and m.group(1) not in GIT_ENV_OK:
                    bad.append("S6 %s is set: git may be redirected to another repository: line %d" % (m.group(1), line))
    # the scratch dir variable: assigned once (the resolved path), then readonly
    asg = assignments(cmds)
    if len(asg.get("T", [])) != 1:
        bad.append("S6 the scratch dir variable T must be assigned exactly once (it is assigned %d times)" % len(asg.get("T", [])))
    if not any(c["words"][0] == "readonly" and "T" in c["words"][1:] for c in cmds):
        bad.append("S6 the scratch dir variable T is not made readonly")
    for nm in GUARDED_FUNCS:
        if nm in fns and nm not in seen_guard:
            bad.append("S6 helper %s never calls fixdir" % nm)
    for nm in ("fixdir",) + GUARDED_FUNCS:
        if nm not in fns:
            bad.append("S6 guarded helper %s is not defined" % nm)
    # python snippets (the lexer skips heredoc bodies, so look at the raw text): no process, chdir or code-evaluation API
    for i, row in enumerate(text.split("\n"), 1):
        if row.lstrip().startswith("#"):
            continue
        if re.search(r"python3?\b", row) or re.match(r"^(import |from \w+ import |[a-z_]+ = |sys\.|open\()", row.strip()):
            if PY_SINKS.search(row):
                bad.append("S6 a python snippet can start a process, change directory or evaluate text: line %d" % i)
    return bad


def analyse(path):
    text = open(path, encoding="utf-8").read()
    LEX_FLAGS.clear()
    cmds = commands(lex(text))
    fns = functions(cmds)
    creators = creator_set(cmds, fns)
    bad = closed_world(cmds, fns, text)
    bad += sinks(cmds, fns, text)

    def loc(c):
        return "line %d: %s" % (c["line"], " ".join(c["words"])[:80])

    # S1 creator substitutions: a plain assignment followed by a terminating handler
    pathvars, sites = set(), []
    for k, c in enumerate(cmds):
        w = c["words"]
        for wi, word in enumerate(w):
            masked, inners = find_subst(word)
            for s in inners:
                head, single = creator_head(s, creators)
                if not head:
                    continue
                sites.append((c["line"], k, head))
                plain = wi == 0 and len(w) == 1 and is_assign(word) and masked.count("$(S)") == 1
                if not plain:
                    bad.append("S1 creator substitution that is not a plain assignment (status masked): " + loc(c))
                    continue
                if not single:
                    bad.append("S1 creator substitution that is not one single command (the status of the last command is the result): " + loc(c))
                if c.get("sub", 0) > 0 or (k > 0 and cmds[k - 1]["op"] in ("|", "|&")):
                    bad.append("S1 creator assignment inside a subshell or a pipeline stage (the variable is lost to the caller): " + loc(c))
                if not handler_ok(cmds, k):
                    bad.append("S1 creator substitution with no terminating handler (|| exit N / setup_bug): " + loc(c))
                pathvars.add(word.split("=", 1)[0])
        # nested creator substitutions inside inner commands are reported through all_subst below
    for s, c in all_subst(cmds):
        head, _ = creator_head(s, creators)
        if head and not any(x == c["line"] for x, _, _ in sites):
            bad.append("S1 creator substitution not reached by the statement scan: " + loc(c))
    # assignments that alias a path variable propagate the taint
    changed = True
    while changed:
        changed = False
        for c in cmds:
            for word in c["words"][:1]:
                m = re.match(r'^([A-Za-z_]\w*)="?\$\{?(\w+)(?::\?[^}]*)?\}?"?$', word)
                if m and m.group(2) in pathvars and m.group(1) not in pathvars:
                    pathvars.add(m.group(1))
                    changed = True

    # function parameters: guarded functions (derived), then the uses of path arguments
    guarded = set()
    pfun = {}  # function -> set of positional aliases ("1", local names assigned from it)

    def fn_body(f):
        a, b = fns[f]
        return cmds[a + 1:b]

    for f in fns:
        body = fn_body(f)
        if not body:
            continue
        first = body[0]
        fw = first["words"]
        if fw[0] == "local" and len(fw) >= 2 and re.search(r"\$\{1:\?", " ".join(fw)):
            guarded.add(f)
        elif any("${1:?" in x for x in fw) or (fw[0] == "[" and any("${1:-}" in x for x in fw) and first["op"] == "||" and len(body) > 1 and body[1]["words"][0] in ("setup_bug", "die", "exit", "return")):
            guarded.add(f)

    def param_uses(f):
        """bare path-bearing expansions of $1 or an alias of it, outside a guard."""
        body, uses, aliases = fn_body(f), [], {"1"}
        for c in body:
            w = c["words"]
            for word in w:
                m = re.match(r'^(?:local\s+)?([A-Za-z_]\w*)="?\$\{?1(?::\?[^}]*)?\}?"?$', word)
                if m:
                    aliases.add(m.group(1))
            if w[0] == "local":
                for word in w[1:]:
                    m = re.match(r'^([A-Za-z_]\w*)="?\$\{?1(?::\?[^}]*)?\}?"?$', word)
                    if m:
                        aliases.add(m.group(1))
        for c in body:
            work = [(c["words"], c)]
            while work:
                words, cc = work.pop()
                for wi, word in enumerate(words):
                    masked, inners = find_subst(word)
                    for s in inners:
                        work.append(([x for ic in commands(lex(s, cc["line"])) for x in ic["words"]], cc))
                    for al in aliases:
                        for kind, txt in expansions(masked, al):
                            if kind == "guard":
                                continue
                            if pathbearing(words, wi, masked, al):
                                uses.append((cc, al, txt, words, wi, masked))
                            elif cmdhead(words) in fns and argno(words, wi) == 1 and whole(masked, al):
                                uses.append((cc, al, txt, words, wi, masked))
        return uses

    taking = set()
    for f in fns:
        for u in param_uses(f):
            taking.add(f)
            break
        if any("${1:?" in " ".join(c["words"]) for c in fn_body(f)):
            taking.add(f)
    changed = True
    while changed:
        changed = False
        for f in fns:
            if f in guarded:
                continue
            ok = True
            for cc, al, txt, words, wi, masked in param_uses(f):
                if cmdhead(words) in guarded and argno(words, wi) == 1 and whole(masked, al):
                    continue
                ok = False
                break
            if ok and f in taking:
                guarded.add(f)
                changed = True
    for f in sorted(fns):
        if f in guarded:
            continue
        for cc, al, txt, words, wi, masked in param_uses(f):
            if cmdhead(words) in guarded and argno(words, wi) == 1 and whole(masked, al):
                continue
            bad.append("S3 function %s uses its path argument unguarded (%s): %s" % (f, txt, loc(cc)))

    # S4 every expansion of a fixture path variable: ${V:?} anywhere, or the whole word as the first argument of a guarded function
    for k, c in enumerate(cmds):
        work = [(c["words"], c)]
        while work:
            words, cc = work.pop()
            for wi, word in enumerate(words):
                masked, inners = find_subst(word)
                for s in inners:
                    work.append(([x for ic in commands(lex(s, cc["line"])) for x in ic["words"]], cc))
                for v in pathvars:
                    for kind, txt in expansions(masked, v):
                        if kind == "guard":
                            continue
                        if is_assign(word) and wi == 0 and re.match(r"^\w+=", word) and word.split("=", 1)[0] == v:
                            continue
                        if whole(masked, v) and argno(words, wi) == 1 and cmdhead(words) in guarded:
                            continue
                        if cmdhead(words) in ("[", "[[", "test", "printf", "echo") and whole(masked, v):
                            continue
                        bad.append("S4 unguarded expansion %s of the fixture path variable %s: %s" % (txt, v, loc(cc)))
    # S4b every variable that is USED as a place (git -C V, cd V, a writer's argument, a redirection target, ...) wherever it
    # came from, not only the results of recognised creator sites: it must be established (non-empty by construction) or guarded
    est = established(cmds, pathvars)
    for c in walk(cmds):
        words = c["words"]
        for wi, word in enumerate(words):
            masked, _ = find_subst(word)
            for m in sorted(set(re.findall(r"\$\{?([A-Za-z_]\w*)", masked))):
                if m in pathvars or m in est or not usepos(words, wi, masked):
                    continue
                for kind, txt in expansions(masked, m):
                    if kind == "guard":
                        continue
                    if whole(masked, m) and argno(words, wi) == 1 and cmdhead(words) in guarded:
                        continue
                    bad.append("S4 path-position expansion %s of %s, which is neither guarded nor non-empty by construction: line %d: %s" % (txt, m, c["line"], " ".join(words)[:70]))
    return {"bad": sorted(set(bad)), "sites": sites, "creators": creators, "pathvars": pathvars,
            "taking": taking, "guarded": guarded, "fns": fns, "cmds": cmds, "text": text}


def statements(r):
    """top-level statements (outside function bodies): list of dict(first, last_cmd_index, line)."""
    cmds, fns = r["cmds"], r["fns"]
    inside = set()
    for f, (a, b) in fns.items():
        inside.update(range(a - 1, b + 1))
    out, depth, cur = [], 0, None
    for k, c in enumerate(cmds):
        if k in inside:
            continue
        if depth == 0 and cur is None:
            cur = {"first": k, "line": c["line"]}
        if any(x in ("if", "while", "until") for x in c["lead"]) or c["words"][0] in ("for", "case", "select"):
            depth += 1
        if c["words"][0] in KW_CLOSE:
            depth -= 1
        if depth <= 0:
            cur["last"] = k
            out.append(cur)
            cur, depth = None, 0
    return out


def site_table(r):
    """one entry per creator substitution: line, the top-level statement to run, and the glob that makes the creator fail."""
    cmds, fns, creators = r["cmds"], r["fns"], r["creators"]
    sts = statements(r)

    def stmt_of(k):
        for i, st in enumerate(sts):
            if st["first"] <= k <= st["last"]:
                return i
        return None

    def calls(st, name):
        for k in range(st["first"], st["last"] + 1):
            c = cmds[k]
            if c["words"][cmd_word(c["words"]) if cmd_word(c["words"]) < len(c["words"]) else 0] == name:
                return True
            for s_, _ in all_subst([c]):
                if first_cmd_word(s_)[0] == name:
                    return True
        return False

    def pattern(inner):
        _, ws = first_cmd_word(inner)
        arg = ws[1] if len(ws) > 1 else ""
        arg = arg.strip("\"'")
        return re.sub(r"\$\{?\w+\}?", "*", arg)

    table = []
    for k, c in enumerate(cmds):
        for word in c["words"]:
            _, inners = find_subst(word)
            for s_ in inners:
                head, ws = first_cmd_word(s_)
                if head not in creators:
                    continue
                owner = None
                for f, (a, b) in fns.items():
                    if a < k < b:
                        owner = f
                if owner is None:
                    i, name = stmt_of(k), pattern(s_)
                else:
                    i = next((j for j, st in enumerate(sts) if calls(st, owner)), None)
                    name = None
                    if i is not None:
                        for kk in range(sts[i]["first"], sts[i]["last"] + 1):
                            for s2, _ in all_subst([cmds[kk]]):
                                if first_cmd_word(s2)[0] == owner:
                                    name = pattern(s2)
                if i is not None and name:
                    table.append({"line": c["line"], "stmt": i, "name": name, "head": head, "owner": owner or ""})
    return table, sts


def heredoc_end(lines, ln):
    """the last line of every here-document that starts on lines[ln-1] (the line itself when there is none)"""
    end = ln
    for m in re.finditer(r"<<(-?)\s*(?:'([^']*)'|\"([^\"]*)\"|\\?([A-Za-z_][A-Za-z0-9_]*))", lines[ln - 1]):
        delim = m.group(2) or m.group(3) or m.group(4)
        for k in range(ln, len(lines)):
            cand = lines[k].lstrip("\t") if m.group(1) else lines[k]
            if cand == delim:
                end = max(end, k + 1)
                break
    return end


def cut(r, stmt, tail_extra=1, call=None):
    """the script reduced to its header, a stub fixture base, every function, the plain assignments and the statement(s)
    to run; `call` replaces the statements by one line."""
    text, cmds = r["text"], r["cmds"]
    lines = text.split("\n")
    sts = statements(r)
    base_k = next(k for k, c in enumerate(cmds) if c["words"][0].startswith("BASE="))
    base_line = cmds[base_k]["line"]
    keep = lines[:base_line - 1]
    for f, (a, b) in sorted(r["fns"].items(), key=lambda kv: kv[1]):
        if cmds[a]["line"] > base_line:
            keep.extend(lines[cmds[a - 1]["line"] - 1:cmds[b]["line"]])
    for st in sts:
        c = cmds[st["first"]]
        if c["line"] > base_line and st["first"] == st["last"] and len(c["words"]) == 1 and is_assign(c["words"][0]) and "$(" not in " ".join(c["words"]) and not (st["first"] > 0 and cmds[st["first"] - 1].get("op") in ("||", "&&", "|")):
            keep.append(" ".join(c["words"]))  # the assignment alone, never the rest of its source line
    # a stub fixture base WITH a commit: `git add -A` of a caller that has this directory inside it must be able to succeed
    keep.append('BASE="$T/base"; mkdir -p "$BASE/config" && ginit "$BASE" && : >"$BASE/seed" && : >"$BASE/config/seed" && gitc "$BASE" add -A && gitc "$BASE" commit -q -m seed || exit 2')
    if call is not None:
        keep.append(call)
    else:
        # whole source lines, each once (several statements may share one line)
        taken = set()
        for j in range(stmt, min(stmt + 1 + tail_extra, len(sts))):
            first, last = cmds[sts[j]["first"]]["line"], cmds[sts[j]["last"]]["end"]
            last = heredoc_end(lines, last)   # a here-document's body lines belong to the statement (round 7, S1-7)
            for ln in range(first, last + 1):
                if ln not in taken:
                    taken.add(ln)
                    keep.append(lines[ln - 1])
        keep.append("exit 0")
    return "\n".join(keep) + "\n"


def instrument(r):
    """the script with one log line at the start of every creator function: `<caller line> <name>` appended to $CENSUS_LOG."""
    lines, cmds = r["text"].split("\n"), r["cmds"]
    for f in sorted(r["creators"]):
        a, _ = r["fns"][f]
        ln = cmds[a - 1]["line"] - 1
        for off in (0, 1):  # the `{` is on the line of the name, or on the next one
            m = re.search(r"\b%s\s*\(\)\s*\{" % re.escape(f), lines[ln + off]) if off == 0 else re.match(r"^\s*\{", lines[ln + off])
            if m:
                lines[ln + off] = lines[ln + off][:m.end()] + ' printf "%s %s\\n" "${BASH_LINENO[0]}" ' + f + ' >>"${CENSUS_LOG:?}";' + lines[ln + off][m.end():]
                break
        else:
            raise SystemExit("cannot instrument creator %s (no opening brace next to its name)" % f)
    return "\n".join(lines)


def census_compare(r, logpath):
    """the creator calls of one real run (<line> <name>) must equal the creator calls of the text, as MULTISETS: every call of the
    text ran at least once, a call that runs exactly once per run (not in a function or a loop) ran exactly as often as the text
    shows it on its line (a second call hidden on a line that already holds one is seen), and no run-time call falls outside
    every call of the text (the name is part of the match)."""
    static = call_sites(r["cmds"], r["creators"], r["fns"])
    groups = {}
    for a, b, nm, straight in static:
        g = groups.setdefault((a, b, nm), {"n": 0, "straight": True, "ran": 0})
        g["n"] += 1
        g["straight"] = g["straight"] and straight
    seen = {}
    for row in open(logpath, encoding="utf-8").read().split("\n"):
        if row.strip():
            ln, name = row.split()
            seen[(int(ln), name)] = seen.get((int(ln), name), 0) + 1
    bad = []
    for (ln, name), cnt in sorted(seen.items()):
        keys = [k for k in groups if k[0] <= ln <= k[1] and k[2] == name]
        if not keys:
            bad.append("run-time creator call %s at line %d is not a call site of the text (a site the analysis does not see)" % (name, ln))
            continue
        groups[keys[0]]["ran"] += cnt
    for (a, b, nm), g in sorted(groups.items()):
        if g["ran"] == 0:
            bad.append("call site of %s at line %d was never executed by the unchanged run (the census is not equal)" % (nm, a))
        elif g["straight"] and g["ran"] != g["n"]:
            bad.append("%s at line %d: the text shows %d call(s) and the run made %d (a call the analysis does not see)" % (nm, a, g["n"], g["ran"]))
    return bad, sum(g["n"] for g in groups.values()), sum(seen.values())


def main():
    mode, path = sys.argv[1], sys.argv[2]
    r = analyse(path)
    if mode == "check":
        bad = list(r["bad"])
        if "clone" not in r["creators"] or "gitc" not in r["guarded"]:
            bad.append("S0 the creator and guarded functions were not derived")
        print("\n".join(bad))
        sys.exit(1 if bad else 0)
    if mode == "instrument":  # instrument <script> <out>
        open(sys.argv[3], "w", encoding="utf-8").write(instrument(r))
        return
    if mode == "census":  # census <script> <run-time log>: exit 0 equal, 1 not
        bad, ns, nr = census_compare(r, sys.argv[3])
        print("\n".join(bad) if bad else "census equal: %d static creator call sites, %d distinct run-time calls" % (ns, nr))
        sys.exit(1 if bad or ns == 0 or nr == 0 else 0)
    if mode == "info":
        print("sites=%d creators=%s pathvars=%s taking=%s guarded=%s" % (len(r["sites"]), sorted(r["creators"]), sorted(r["pathvars"]), sorted(r["taking"]), sorted(r["guarded"])))
        return
    if mode == "sites":  # tab separated: index, line, glob
        table, _ = site_table(r)
        for i, e in enumerate(table):
            print("%d\t%d\t%s\t%s" % (i, e["line"], e["name"], e["head"]))
        return
    if mode == "cut":  # cut <script> <site index> <out> [<statements after the site>]
        table, sts = site_table(r)
        e = table[int(sys.argv[3])]
        open(sys.argv[4], "w", encoding="utf-8").write(cut(r, e["stmt"], int(sys.argv[5]) if len(sys.argv) > 5 else 1))
        return
    if mode == "cutd5":  # cutd5 <script> <out>: the script cut at the site `d5` through the line that commits it (a speed tool of the containment test)
        table, sts = site_table(r)
        e = [x for x in table if x["name"] == "d5"]
        if len(e) != 1:
            print("cutd5: %d sites named d5" % len(e))
            sys.exit(3)
        lines = r["text"].split("\n")
        endl = next((i for i, l in enumerate(lines, 1) if 'commit "$F" d5; committed_changed "$F"' in l), None)
        if endl is None:
            print("cutd5: end marker not found")
            sys.exit(3)
        j = next(j for j, st in enumerate(sts) if r["cmds"][st["first"]]["line"] <= endl <= r["cmds"][st["last"]]["end"])
        while j + 1 < len(sts) and r["cmds"][sts[j + 1]["first"]]["line"] <= endl:
            j += 1
        open(sys.argv[3], "w", encoding="utf-8").write(cut(r, e[0]["stmt"], j - e[0]["stmt"]))
        return
    if mode == "funcs":
        print("\n".join(sorted(f for f in r["taking"] if f not in ("clone", "mkfix", "rm_fixture", "fixdir"))))
        return
    if mode == "cutcall":  # cutcall <script> <function> <out>
        open(sys.argv[4], "w", encoding="utf-8").write(cut(r, 0, call='%s "" a b c d; exit $?' % sys.argv[3]))
        return
    sys.exit(2)


if __name__ == "__main__":
    main()
