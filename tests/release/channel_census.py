#!/usr/bin/env python3
"""tests/release/channel_census.py — channel census of the release scripts (round 6, structural).

Every external command a release script runs is one row of tests/release/channels.tsv, with the channels
through which data reaches it (argv, environment, stdin), the files it writes and its time bound. This tool
finds the invocations in the scripts and checks the table against them.

Usage:
  channel_census.py list SCRIPT...          print one line per invocation: script, line, command, key
  channel_census.py lint TABLE SCRIPT...    check the table; exit 0 clean, 1 findings, 2 blind or bad table
  channel_census.py commands TABLE          print the command names of the table (for runtime recorders)

How invocations are found (a static instrument; its limits are stated in the threat model):
  * single-quoted text (awk and sed programs, also across lines) and double-quoted text without a command
    substitution carry no command and are blanked first; comments are dropped;
  * a word in command position (line start, after ; & | ( $( && || ! { then do else) that names an
    executable on PATH, or one of the release tools that may be absent here (curl gh glab jq sqlite3 timeout),
    is an invocation; shell keywords, builtins, functions of the script and words followed by '=' are not;
  * a wrapper function (nt, net) is followed into its argument: "nt gh api" is the command gh, "net ls-remote"
    is git. The wrappers themselves are rows too (timeout inside nt, git inside net).
  * an exec with a command word ("exec -c -a NAME "$BASH" ...", round 7) is an invocation of that command;
  * the key is the script name, the command and the first 8 hex digits of sha256 of the whitespace-
    normalised line, so a row goes stale when its line changes.

Lint findings: an invocation with no row; a row whose invocation is gone; a value outside the closed
vocabulary; a secret channel on any row but the two allowed ones; a line that names a secret variable
(_rpg_tok, TOKEN_VAR, M3W_GITEA_TOKEN) that is neither an allowed secret row nor listed as a secret-ref row.
"""
import hashlib
import re
import shutil
import sys

KW = set("""if then else elif fi for while until do done case esac in function select time { } [[ ]] ! return
exit local declare export unset set shift break continue read printf echo test [ true false : . source trap
eval exec command type wait kill cd pwd readonly let builtin mapfile readarray getopts umask ulimit alias hash
""".split())
MAYBE_ABSENT = {"curl", "gh", "glab", "jq", "sqlite3", "timeout"}
WRAPPERS = {"nt": None, "net": "git"}   # nt runs its first argument; net runs git with its arguments
POS = re.compile(r'(?:^|[;&|(]|\$\(|\bthen\s|\bdo\s|\belse\s|\{\s|!\s|\|\||&&)\s*'
                 r'(?:[A-Za-z_][A-Za-z0-9_]*=(?:"(?:[^"$]|\$[A-Za-z_{][A-Za-z0-9_}]*)*"|\'[^\']*\'|[^ ;|&$"()]*)\s+)*'
                 r'([A-Za-z_./][A-Za-z0-9_./+-]*)(=?)(?=(\s+([A-Za-z_./][A-Za-z0-9_./+-]*))?)')
SECRET = re.compile(r'_rpg_tok|TOKEN_VAR|M3W_GITEA_TOKEN')
COLS = ["script", "command", "key", "argv", "env", "stdin", "files", "bound", "note"]
VOCAB = {
    "argv": {"fixed", "validated-data", "url-validated", "caller-path", "own-argv"},
    "env": {"allowlist", "allowlist+token", "empty"},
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
# exec [-c] [-l] [-a NAME] CMD: an exec with a command word is an invocation of CMD ("$BASH" is bash); an exec
# with redirections only is not (round 7)
EXEC = re.compile(r'(?:^|[;&|]|\bthen\s|\bdo\s|\belse\s|\{\s)\s*exec\s+((?:-[cl]+\s+|-a\s+\S+\s+)*)(\S+)')


def blank_quotes(text):
    """Blank single-quoted spans (also across lines), comments and the literal text of double-quoted spans;
    keep every command substitution $( ... ) as code, also inside double quotes and nested; keep newlines."""
    out, n = [], len(text)

    def top(i, inner):
        depth = 0
        while i < n:
            c = text[i]
            if c == "#" and (i == 0 or text[i - 1] in " \t\n;("):
                j = text.find("\n", i)
                i = n if j < 0 else j
                continue
            if c == "\\" and i + 1 < n:
                out.append("  " if text[i + 1] != "\n" else " \n")
                i += 2
                continue
            if c == "'":
                j = text.find("'", i + 1)
                j = n if j < 0 else j
                out.append("''" + "\n" * text.count("\n", i, j))
                i = j + 1
                continue
            if c == '"':
                out.append('"')
                i = dq(i + 1)
                continue
            if text.startswith("$(", i):
                out.append("$(")
                i = top(i + 2, True)
                continue
            if inner and c == "(":
                depth += 1
            if inner and c == ")":
                if depth == 0:
                    out.append(")")
                    return i + 1
                depth -= 1
            out.append(c)
            i += 1
        return i

    def dq(i):
        while i < n:
            c = text[i]
            if c == "\\" and i + 1 < n:
                out.append("  ")
                i += 2
                continue
            if c == '"':
                out.append('"')
                return i + 1
            if text.startswith("$(", i):
                out.append("$(")
                i = top(i + 2, True)
                continue
            out.append("\n" if c == "\n" else " ")
            i += 1
        return i

    top(0, False)
    return "".join(out)


def case_arms(l):
    """Mark the command position after a case-arm pattern: a ')' that closes no '(' or '$(' opened on the same
    line ('-h|--help) sed ...') gets a ';' after it (round 6: the first instrument missed these). A '$(' opened
    on an earlier line and closed here is read the same way: an extra invocation, which the lint reports."""
    out, depth = [], 0
    for c in l:
        out.append(c)
        if c == "(":
            depth += 1
        elif c == ")":
            if depth == 0:
                out.append(" ;")
            else:
                depth -= 1
    return "".join(out)


def cmd_words(l):
    """Every word in command position of one blanked line; a keyword (then, do, else, !, {, ...) starts a new
    command position after itself, so 'then timeout' yields both 'then' and 'timeout'."""
    pos = 0
    while True:
        m = POS.search(l, pos)
        if not m:
            return
        yield m.group(1), m.group(2), m.group(4), l[m.end(1):], l[m.start(0):m.start(1)].rstrip().endswith("$(")
        if m.group(1) in KW and not m.group(2):
            yield from cmd_words(" ; " + l[m.end(1):])
            return
        pos = m.end(1)


def invocations(path):
    raw = open(path).read()
    funcs = set(re.findall(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{', raw, re.M))
    rawlines = raw.split("\n")
    code = [case_arms(l) for l in blank_quotes(raw).split("\n")]
    name = path.rsplit("/", 1)[-1]
    seen = []
    for i, l in enumerate(code, 1):
        raw_l = blank_comments(rawlines[i - 1])
        for m in EXEC.finditer(raw_l):
            w = m.group(2)
            if re.match(r'^[0-9]*[<>]', w):
                continue   # exec with redirections only
            w = "bash" if w in ('"$BASH"', "$BASH", '"${BASH}"') else w.strip('"')
            if shutil.which(w) is None and w not in MAYBE_ABSENT:
                continue
            norm = " ".join(rawlines[i - 1].split())
            seen.append((name, i, w, hashlib.sha256(norm.encode()).hexdigest()[:8], norm))
        for w, eq, nxt, after, insub in cmd_words(l):
            if eq or after[:1] == "(" or (not insub and (after[:1] == ")" or (after[:1] == "|" and after[:2] != "||"))):
                continue   # an assignment, a function definition, or a case pattern (word followed by ')' or '|')
            if w in WRAPPERS:
                cmd = WRAPPERS[w] or nxt
                if not cmd:
                    continue
                w = cmd
            elif w in KW or w in funcs or w.startswith("rc_"):
                continue
            if shutil.which(w) is None and w not in MAYBE_ABSENT:
                continue
            norm = " ".join(rawlines[i - 1].split())
            key = hashlib.sha256(norm.encode()).hexdigest()[:8]
            seen.append((name, i, w, key, norm))
    return seen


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
    if a[:1] == ["commands"] and len(a) == 2:
        rows, _ = read_table(a[1])
        print("\n".join(sorted({r["command"] for r in rows if r["command"] != "-"})))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
