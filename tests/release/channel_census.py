#!/usr/bin/env python3
"""tests/release/channel_census.py — channel census of the release scripts (round 6, structural).

Every external command a release script runs is one row of tests/release/channels.tsv, with the channels
through which data reaches it (argv, environment, stdin), the files it writes and its time bound. This tool
finds the invocations in the scripts and checks the table against them.

Usage:
  channel_census.py list SCRIPT...          print one line per invocation: script, line, command, key
  channel_census.py lint TABLE SCRIPT...    check the table; exit 0 clean, 1 findings, 2 blind or bad table
  channel_census.py commands TABLE          print the command names of the table (for runtime recorders)
  channel_census.py netgate SCRIPT...       round 11: every network child goes through rc_net (see netgate below);
                                            exit 0 clean, 1 findings, 2 blind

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
WRAPPERS = {"nt": None, "net": "git", "rc_net": None}   # nt and rc_net run their first argument; net runs git (round 11: rc_net)
POS = re.compile(r'(?:^|[;&|(]|\$\(|\bthen\s|\bdo\s|\belse\s|\{\s|!\s|\|\||&&)\s*'
                 r'(?:[A-Za-z_][A-Za-z0-9_]*=(?:"(?:[^"$]|\$[A-Za-z_{][A-Za-z0-9_}]*)*"|\'[^\']*\'|[^ ;|&$"()]*)\s+)*'
                 r'([A-Za-z_./][A-Za-z0-9_./+-]*)(=?)(?=(\s+([A-Za-z_./][A-Za-z0-9_./+-]*))?)')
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
            if c == "`":
                i = bq(i)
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
            if c == "`":
                i = bq(i)
                continue
            if text.startswith("${", i):
                out.append("  ")
                i = pe(i + 2)
                continue
            out.append("\n" if c == "\n" else " ")
            i += 1
        return i

    def pe(i):
        """round 11: the body of ${...} inside double quotes, blanked; nested quotes and $( ) are followed"""
        depth = 0
        while i < n:
            c = text[i]
            if c == "\\" and i + 1 < n:
                out.append("  ")
                i += 2
                continue
            if c == '"':
                out.append(" ")
                i = dq(i + 1)
                out[-1] = " "
                continue
            if text.startswith("$(", i):
                out.append("$(")
                i = top(i + 2, True)
                continue
            if text.startswith("${", i):
                out.append("  ")
                depth += 1
                i += 2
                continue
            if c == "}":
                out.append(" ")
                i += 1
                if depth == 0:
                    return i
                depth -= 1
                continue
            out.append("\n" if c == "\n" else " ")
            i += 1
        return i

    def bq(i):
        """round 11: a backtick command substitution is code, read as $( ... )"""
        j = i + 1
        while j < n and text[j] != "`":
            j += 2 if text[j] == "\\" else 1
        out.append("$(" + blank_quotes(text[i + 1:j]) + ")")
        return j + 1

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
    return [(a, i, c, k, norm) for a, i, c, k, norm, _ in scan(path)]


def scan(path):
    """invocations with the wrapper each was reached through: (script, line, command, key, line text, via);
    via is "rc_net", "nt", "net", "exec" or "" (a plain command position)"""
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
            seen.append((name, i, w, hashlib.sha256(norm.encode()).hexdigest()[:8], norm, "exec"))
        for w, eq, nxt, after, insub in cmd_words(l):
            if eq or after[:1] == "(" or (not insub and (after[:1] == ")" or (after[:1] == "|" and after[:2] != "||"))):
                continue   # an assignment, a function definition, or a case pattern (word followed by ')' or '|')
            via = ""
            if w in WRAPPERS:
                cmd = WRAPPERS[w] or nxt
                if not cmd:
                    continue
                via, w = w, cmd
            elif w in KW or w in funcs or w.startswith("rc_"):
                continue
            if shutil.which(w) is None and w not in MAYBE_ABSENT:
                continue
            norm = " ".join(rawlines[i - 1].split())
            key = hashlib.sha256(norm.encode()).hexdigest()[:8]
            seen.append((name, i, w, key, norm, via))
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


# ---- round 11 (R10-1 of the round-10 review): the network-spawn gate ----
# Every network child of a release script (a command that can open a connection itself, or that runs one that can)
# is started through rc_net, whose environment is the fixed network allow-list; nothing else may start one. The
# gate reads each script with the same tokenizer as the census (quotes blanked, $( ), backticks and process
# substitutions kept as code, case arms, wrappers followed) and reports, DEFAULT-DENY:
#   * a network command (NETCMDS) or timeout(1) that is not reached through rc_net or a trusted wrapper;
#   * an interpreter or exec wrapper (EXECWRAP) that is not one of the three allowed calls (ALLOW_EXEC): it could
#     run a network command the gate cannot see;
#   * a command that is neither of those nor on the closed local list (LOCAL_OK);
#   * a command word that is an expansion ($X, "$@", $(...)), and eval, outside the functions that must have them
#     (DYN_OK: rc_net's own exec "$@"; rc_env_clean's re-execution; _rc_env_closefds's eval "exec N<&-");
#   * an awk program that can run a command (system(, a pipe to or from a command string, getline from one).
# nt and net are trusted only when every command their own definition line runs is reached through rc_net or a
# trusted wrapper and the line has no other command (computed, not assumed: a nt that drops rc_net is a finding).
# Limits (stated, §11.4.6): a static reader of one dialect of bash; a command built from data (an argument list
# that a later rc_net runs) is seen as the word rc_net runs; a function of the script is followed only when it is
# nt or net; the closed lists below are the specification and are reviewed with every new command.
NETCMDS = {"git", "ssh", "scp", "sftp", "curl", "wget", "gh", "glab", "nc", "ncat", "netcat", "socat", "rsync",
           "telnet", "ftp", "lftp", "aria2c", "http", "https", "openssl", "gpg", "timeout"}
EXECWRAP = {"bash", "sh", "dash", "zsh", "ksh", "mksh", "busybox", "python", "python3", "perl", "ruby", "node",
            "env", "nice", "nohup", "setsid", "stdbuf", "xargs", "sudo", "doas", "chrt", "ionice", "taskset", "flock",
            "unshare", "nsenter", "script", "watch", "parallel", "find", "make", "expect", "su", "runuser", "systemd-run"}
LOCAL_OK = {"awk", "cat", "chmod", "cp", "cut", "date", "grep", "jq", "mktemp", "rm", "rmdir", "sed", "sha256sum",
            "sort", "sqlite3", "tr", "unlink", "wc"}
# (script, via, text the line must contain): the only interpreter calls a release script makes
ALLOW_EXEC = {("tag_and_release.sh", "rc_net", "rc_net bash scripts/badges/compute_badges.sh"),
              ("tag_and_release.sh", "", "bash scripts/release_publish_gitea.sh"),
              ("redact_cut.sh", "exec", 'exec -c -a "$_RC_ENV_MARK" "$BASH" "$0" "$@"')}
DYN_OK = {("redact_cut.sh", "rc_net"), ("redact_cut.sh", "rc_env_clean"), ("redact_cut.sh", "_rc_env_closefds")}
# the operands of [[ ]] and (( )) are not command positions (a regex group "($X)" in [[ =~ ]] is not a subshell);
# a span that holds a command substitution is kept, so a command hidden there is still read
TESTSPAN = re.compile(r'\[\[.*?\]\]|\$?\(\(.*?\)\)')


def operands_blanked(l):
    return TESTSPAN.sub(lambda m: m.group() if "$(" in m.group()[2:] else " " * len(m.group()), l)
TRUST_CAND = ("nt", "net")
DYN = re.compile(r'(?:^|[;&|(`]|\$\(|\bthen\s|\bdo\s|\belse\s|\{\s|!\s|\|\||&&)\s*'
                 r'(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*(?:builtin\s+|command\s+|exec\s+(?:-[cl]+\s+|-a\s+\S+\s+)*)?'
                 r'("?\$[A-Za-z_{@*0-9!(#?$-])')
EVAL = re.compile(r'(?:^|[;&|(`]|\$\(|\bthen\s|\bdo\s|\belse\s|\{\s|!\s|\|\||&&)\s*(?:builtin\s+)?eval\b')
AWKRUN = re.compile(r'system\s*\(|\|\s*getline|"\s*\|\s*getline|print[^;}]*\|\s*"|\|&')
FUNDEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')


def functions_of(path):
    """line number -> the name of the function whose body holds that line ("" outside any function)"""
    code = blank_quotes(open(path).read()).split("\n")
    where, cur, depth = {}, "", 0
    for i, l in enumerate(code, 1):
        m = FUNDEF.match(l)
        if m and not cur:
            cur, depth = m.group(1), 0
        where[i] = cur
        if cur:
            depth += l.count("{") - l.count("}")
            if depth <= 0:
                cur = ""
    return where


def netgate(scripts):
    findings, n_inv, n_net = [], 0, 0
    for s in scripts:
        name = s.rsplit("/", 1)[-1]
        inv = scan(s)
        where = functions_of(s)
        raw = open(s).read().split("\n")
        code = blank_quotes(open(s).read()).split("\n")
        n_inv += len(inv)
        # trusted wrappers: computed from their own definition line
        trusted = {"rc_net"}
        defs = {}
        for i, l in enumerate(code, 1):
            m = FUNDEF.match(l)
            if m and m.group(1) in TRUST_CAND:
                defs.setdefault(m.group(1), []).append(i)
        changed = True
        while changed:
            changed = False
            for f, lines in defs.items():
                if f in trusted or len(lines) != 1 or where.get(lines[0] + 1) == f:
                    continue   # defined more than once, or on more than one line: never trusted
                on = [x for x in inv if x[1] == lines[0]]
                if on and all(x[5] in trusted for x in on) and not DYN.search(code[lines[0] - 1].split("{", 1)[1]):
                    trusted.add(f)
                    changed = True
        for a, i, c, k, norm, via in inv:
            if c in NETCMDS:
                if via in trusted:
                    n_net += 1
                else:
                    findings.append("network command outside rc_net: %s:%d %s (via %s) | %s" % (a, i, c, via or "-", norm[:100]))
            elif c in EXECWRAP:
                if not any(a == x and via == v and t in norm for x, v, t in ALLOW_EXEC):
                    findings.append("interpreter or exec wrapper not on the allow-list: %s:%d %s (via %s) | %s" % (a, i, c, via or "-", norm[:100]))
            elif c not in LOCAL_OK:
                findings.append("unclassified command (default deny): %s:%d %s | %s" % (a, i, c, norm[:100]))
            if c == "awk" and AWKRUN.search(raw[i - 1]):
                findings.append("awk program that can run a command: %s:%d | %s" % (a, i, norm[:100]))
        for i, l in enumerate(code, 1):
            fn = where.get(i, "")
            l = operands_blanked(l)
            if DYN.search(l) and (name, fn) not in DYN_OK and fn not in trusted:
                findings.append("expansion in command position (a command the gate cannot name): %s:%d in %s | %s" % (name, i, fn or "-", " ".join(raw[i - 1].split())[:100]))
            if EVAL.search(l) and (name, fn) not in DYN_OK:
                findings.append("eval: %s:%d in %s | %s" % (name, i, fn or "-", " ".join(raw[i - 1].split())[:100]))
    for f in findings:
        print("FINDING " + f)
    print("NETGATE invocations=%d network_through_rc_net=%d findings=%d" % (n_inv, n_net, len(findings)))
    if findings:
        return 1
    if not n_inv:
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
    if a[:1] == ["netgate"] and len(a) > 1:
        return netgate(a[1:])
    if a[:1] == ["commands"] and len(a) == 2:
        rows, _ = read_table(a[1])
        print("\n".join(sorted({r["command"] for r in rows if r["command"] != "-"})))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
