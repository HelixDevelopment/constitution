#!/usr/bin/env python3
"""fixture_site_property.py - the property check of scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh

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
    * S0  the instrument is not blind: at least 40 creator sites and the known creators/guards were derived.
  Modes: check, info, sites, cut, cutcall, funcs (sites/cut/cutcall/funcs feed the injection runs of the test).
Usage:   fixture_site_property.py <mode> <script> [args]
Exit:    check: 0 no finding, 1 findings (printed), other modes 0, 2 usage.
Dependencies: python3 (standard library only). Classification: universal (§11.4.17).
"""
import re, sys
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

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
                k = text.find("`", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k + 1
                continue
            if c == "<" and text.startswith("<<", j) and not text.startswith("<<<", j):
                m = re.match(r"<<-?\s*(['\"]?)([A-Za-z_][\w]*)\1", text[j:])
                if m:
                    pend.append(m.group(2))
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
                k = text.find("`", j + 1)
                k = n - 1 if k < 0 else k
                line += text.count("\n", j, k)
                j = k
            j += 1
        return j + 1, line

    def skip_paren(j, line):  # text[j] == "("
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
                for tag in pend:
                    while i < n:
                        e = text.find("\n", i)
                        e = n if e < 0 else e
                        row = text[i:e]
                        i = min(e + 1, n)
                        line += 1
                        if row.strip() == tag:
                            break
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
    """split tokens into commands: dict(words, op (the operator after it), line, end)."""
    out, cur, first = [], [], None
    for kind, t, ln in toks:
        if kind == "W":
            if t in ("{", "}") and (not cur or cur[-1][0].endswith("()")):
                if cur:
                    out.append({"words": [w for w, _ in cur], "op": "", "line": first, "end": cur[-1][1]})
                    cur = []
                out.append({"words": [t], "op": "", "line": ln, "end": ln, "brace": True})
                continue
            if not cur:
                first = ln
            cur.append((t, ln))
        else:
            if cur:
                out.append({"words": [w for w, _ in cur], "op": t, "line": first, "end": cur[-1][1]})
                cur = []
            elif t in ("&&", "||") and out:
                out[-1]["op"] = out[-1]["op"] or t
    if cur:
        out.append({"words": [w for w, _ in cur], "op": "", "line": first, "end": cur[-1][1]})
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


def cmd_word(w):
    """the command word of a command: the first word that is not a variable assignment."""
    for i, x in enumerate(w):
        if not is_assign(x):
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
                    if h in ("mkdir", "ginit") or h in creators or (h == "cp" and any(x.startswith("-") and "a" in x for x in w[k + 1:])) or (h == "git" and "init" in w[k + 1:]):
                        hit = True
                for s_, _ in all_subst([c]):
                    if first_cmd_word(s_)[0] in creators:
                        hit = True
            if hit:
                creators.add(f)
                changed = True
    return creators


def handler_ok(cmds, k):
    c = cmds[k]
    if c["op"] != "||" or k + 1 >= len(cmds):
        return False
    w = cmds[k + 1]["words"]
    if w[0] == "exit":
        return len(w) > 1 and w[1] not in ("0", "")
    if w[0] == "return":
        return len(w) > 1 and w[1] not in ("0", "")
    return w[0] in ("setup_bug", "die") or (w[0] == "{" and len(cmds) > k + 2 and cmds[k + 2]["words"][0] in ("setup_bug", "die", "echo", "exit"))


def expansions(masked, var):
    """forms of var in a masked word: list of (kind, text)."""
    out = []
    for m in re.finditer(r"\$\{(%s)(:?[-=+?])?([^}]*)\}|\$(%s)(?![\w])" % (re.escape(var), re.escape(var)), masked):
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


def analyse(path):
    text = open(path, encoding="utf-8").read()
    cmds = commands(lex(text))
    fns = functions(cmds)
    creators = creator_set(cmds, fns)
    bad = []

    def loc(c):
        return "line %d: %s" % (c["line"], " ".join(c["words"])[:80])

    # S1 creator substitutions: a plain assignment followed by a terminating handler
    pathvars, sites = set(), []
    for k, c in enumerate(cmds):
        w = c["words"]
        for wi, word in enumerate(w):
            masked, inners = find_subst(word)
            for s in inners:
                head, _ = first_cmd_word(s)
                if head not in creators:
                    continue
                sites.append((c["line"], k, head))
                plain = wi == 0 and len(w) == 1 and is_assign(word) and masked.count("$(S)") == 1
                if not plain:
                    bad.append("S1 creator substitution that is not a plain assignment (status masked): " + loc(c))
                    continue
                if not handler_ok(cmds, k):
                    bad.append("S1 creator substitution with no terminating handler (|| exit N / setup_bug): " + loc(c))
                pathvars.add(word.split("=", 1)[0])
        # nested creator substitutions inside inner commands are reported through all_subst below
    for s, c in all_subst(cmds):
        head, _ = first_cmd_word(s)
        if head in creators and not any(x == c["line"] for x, _, _ in sites):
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
    keep.append('BASE="$T/base"; mkdir -p "$BASE" && ginit "$BASE" && : >"$BASE/seed" && gitc "$BASE" add -A && gitc "$BASE" commit -q -m seed || exit 2')
    if call is not None:
        keep.append(call)
    else:
        # whole source lines, each once (several statements may share one line)
        taken = set()
        for j in range(stmt, min(stmt + 1 + tail_extra, len(sts))):
            first, last = cmds[sts[j]["first"]]["line"], cmds[sts[j]["last"]]["end"]
            for ln in range(first, last + 1):
                if ln not in taken:
                    taken.add(ln)
                    keep.append(lines[ln - 1])
        keep.append("exit 0")
    return "\n".join(keep) + "\n"


def main():
    mode, path = sys.argv[1], sys.argv[2]
    r = analyse(path)
    if mode == "check":
        bad = list(r["bad"])
        if len(r["sites"]) < 40:
            bad.append("S0 only %d creator-substitution sites found (the instrument is blind?)" % len(r["sites"]))
        if "clone" not in r["creators"] or "gitc" not in r["guarded"]:
            bad.append("S0 the creator and guarded functions were not derived")
        print("\n".join(bad))
        sys.exit(1 if bad else 0)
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
    if mode == "funcs":
        print("\n".join(sorted(f for f in r["taking"] if f not in ("clone", "mkfix", "rm_fixture"))))
        return
    if mode == "cutcall":  # cutcall <script> <function> <out>
        open(sys.argv[4], "w", encoding="utf-8").write(cut(r, 0, call='%s "" a b c d; exit $?' % sys.argv[3]))
        return
    sys.exit(2)


if __name__ == "__main__":
    main()
