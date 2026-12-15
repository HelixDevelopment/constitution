#!/usr/bin/env python3
"""scan_host_literals.py - enumerate host-dependent literals (operator mandate 2026-12-09).

Purpose
  Find every line in tracked, first-party source (scripts/, tests/, hooks, gates,
  progressive/, actions/, plugins/, mcp/, upstreams/, skills/, top-level *.sh) that
  carries a literal whose correct value depends on the host it runs on: memory
  floors and ceilings, RAM fractions, heap sizes, parallelism and worker counts,
  thread / process limits, timeouts and watchdog budgets, sleeps, load / PSI
  thresholds, disk floors and scratch budgets, retry counts, batch sizes.
  Submodules (separate repositories) are NOT scanned; they are reported as out of scope.

Classification per hit (heuristic, then reviewable):
  derived   - the line itself measures capacity (nproc, MemTotal, MemAvailable,
              os.cpu_count, RLIMIT_NPROC, df/statvfs, host_capacity helper, ...)
  override  - the literal is a default behind an override (${VAR:-N},
              os.environ.get(.., N), getenv, argparse default)
  annotated - a real COMMENT on the line (or a pure-comment line directly above) carries
              `host-limit: <class> <reason>`, class in {derived, override, constant,
              test-fixture}, reason of at least two words
  literal   - none of the above (candidate defect)
  The derivation and override tests read only the CODE part of the line (quote-aware comment
  split; string literals blanked for the derivation test), and an override counts only when the
  matched literal sits INSIDE the override expression (${VAR:-N}, getenv(.., N), default=N, ...):
  a token in a trailing comment or an unrelated ${x:-} elsewhere never classifies a literal.
  Comments: `#` (shell: at line start or after whitespace), `//`, and lines inside /* */ blocks
  (C-like languages only); Python docstring lines. A leading `*` outside a block is CODE.

Usage
  scan_host_literals.py [--root DIR] [--tsv OUT] [--summary] [--write-baseline OUT]
  scan_host_literals.py --gate --baseline FILE [--root DIR] [--base-ref REF]
     gate mode, the baseline is a MULTISET (path<TAB>kind<TAB>text<TAB>count):
       FAIL (1) when a literal code key occurs more often than the baseline allows (new
            literal, or a new copy of a baselined one);
       FAIL (1) when a baseline row is stale (fewer occurrences now): prune it in the same change;
       FAIL (1) when --base-ref is given and the baseline at that ref allows fewer copies of
            any key than the working baseline (the ratchet may only shrink);
       BLIND (2) when an in-memory needle fails, the corpus control needle (a line containing
            `host-limit-control-needle`) is not seen through the real file walk, a walked file
            cannot be read, the corpus is empty, or the baseline is missing/unreadable;
       PASS (0) otherwise. Files over 1 MB and text past column 600 are listed as GAP lines.
  scan_host_literals.py --selftest   run the in-memory needle fixtures only.

Exit codes: 0 PASS / table written, 1 FAIL, 2 BLIND (also: any unexpected scanner error), 64 usage.
Honest boundary: the scanner sees inline literal SHAPES. A literal moved into a variable
(`PB=30; timeout "$PB"`) is not seen at its use; the assignment is seen only if its own shape
matches a kind. A shrinking baseline is therefore not by itself evidence of derivation.
Side effects: writes --tsv OUT only. Read-only otherwise; no network.
Cross-refs: Constitution §12.6, §12.11, §12.12, §11.4.6, §11.4.35, §11.4.201, §11.4.273.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys

KINDS = [
    # (kind, regex) - order matters: first match wins for a line
    ("heap", re.compile(r"max[-_]old[-_]space[-_]size[= ]*\d+|HEAP\w*(?:MB|_MB|GIB|_GB)\s*[:=]\s*\$?\(?\(?\s*\d+|Xmx\d+")),
    ("mem-fraction", re.compile(r"\*\s*\d{2}\s*/\s*100\b|\b0\.[1-9]\d?\s*\*\s*(?:mem|total|avail)|(?:mem|total|avail|ram)\w*\s*\*\s*0\.\d+|MEM\w*(?:PCT|PERCENT|FRACTION|RATIO)\w*\s*[:=]\s*\d+", re.I)),
    ("disk", re.compile(r"(?:DISK|FREE|SCRATCH|SPACE)\w*(?:_GIB|_GB|_MB|_BYTES|_KB)\s*[:=]\s*\$?\(?\(?\s*\d+|min_free\w*\s*[:=]\s*\$?\(*\s*\d+|tripwire[-_]min[-_]gib\D{0,20}\d+", re.I)),
    ("memory", re.compile(r"\b\d+\s*\*\s*(?:1024\s*\*\s*1024|1048576|1073741824|GIB|GiB|MIB|MiB)\b|(?:MEM|RAM|AVAIL|FLOOR|CEIL|RESERVE|BUDGET)\w*_(?:KB|MB|GB|GIB|MIB|BYTES)\s*[:=]\s*\$?\(?\(?\s*\d+|(?:mem|ram|avail|floor|reserve|budget|heap)\w*[^\n]{0,40}?(?<![\w.])\d+\s*(?:GiB|MiB|GB)\b|MemoryMax=\d|MemoryHigh=\d|mem_?limit\w*\s*[:=]\s*\d+", re.I)),
    ("threads", re.compile(r"(?:THREAD|NPROC|HEADROOM)\w*\s*[:=-]+\s*\$?\{?\w*:?-?\d{2,}|ulimit\s+-u\s+\d+|RLIMIT_NPROC\D{0,30}\d{3,}|TasksMax=\d+", re.I)),
    ("parallelism", re.compile(r"(?<![\w-])-j\s*\d+\b|--jobs[= ]\d+|max_workers\s*=\s*\d+|(?:PARALLEL|WORKERS?|CONCURRENCY|JOBS|SHARDS)\w*\s*[:=]\s*[^#\n]{0,40}?\d+|xargs\s+(?:-\w+\s+)*-P\s*\d+|Pool\(\s*\d+|GOMAXPROCS=\d+|processes\s*=\s*\d+", re.I)),
    # host-limit: constant classifier regex text, not a limit
    ("load-psi", re.compile(r"avg10\D{0,20}\d+|loadavg|LOAD\w*\s*[:=]\s*\d+|load(?:_?avg)?\s*[<>]=?\s*\d+|PSI\w*\s*[:=]\s*\d+", re.I)),
    ("timeout", re.compile(r"(?<![\w-])timeout\s+(?:-\w+\s+\S+\s+)*\d+[smh]?\b|timeout\s*=\s*\d+|TIMEOUT\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|--timeout[= ]\d+|deadline\w*\s*[:=]\s*\d+|WATCHDOG\w*\s*[:=]\s*\d+|TimeoutSec=\d+|BUDGET\w*_S(?:EC)?S?\s*[:=]\s*\d+|wait_for\(.*timeout", re.I)),
    ("sleep", re.compile(r"(?<![\w.])sleep\s+\d+(?:\.\d+)?\b|time\.sleep\(\s*\d|SLEEP\w*\s*[:=]\s*\d+|INTERVAL\w*\s*[:=]\s*\d+|POLL\w*\s*[:=]\s*\d+", re.I)),
    ("retry", re.compile(r"(?:RETRIES|RETRY|ATTEMPTS?|BACKOFF)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|max_(?:retries|attempts)\s*=\s*\d+|retries\s*=\s*\d+|seq\s+1\s+\d+.*(?:retry|attempt|try)", re.I)),
    ("batch", re.compile(r"(?:BATCH|CHUNK)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|batch_size\s*=\s*\d+", re.I)),
]

DERIVED = re.compile(
    r"nproc|cpu_count|sched_getaffinity|MemTotal|MemAvailable|/proc/meminfo|sysconf|"
    r"RLIMIT_NPROC\b(?!\D{0,30}\d{3})|getrlimit|ulimit -u\b(?!\s+\d)|/proc/self/limits|statvfs|"
    # host-limit: constant classifier regex text, not a limit
    r"df\s+-|cpu\.max|memory\.max|host_capacity|hc_derive|hc_measure|/proc/pressure|getloadavg|"
    r"total_kb|mem_avail|MemFree|psutil", re.I)
OVERRIDE = re.compile(
    r"\$\{\w+:-|\$\{\w+-\d|os\.environ\.get\(|getenv\(|environ\[\s*['\"]\w+['\"]\s*\]\s*if|"
    r"default\s*=\s*\d|\.get\(\s*['\"]\w+['\"]\s*,\s*\d|cm_gate_env_set|: \"\$\{\w+:=", re.I)
ANNOT = re.compile(r"host-limit:\s*(derived|override|constant|test-fixture)\b\s*(\S.*)?", re.I)

C_LIKE = (".js", ".mjs", ".ts", ".go")
LIT_IN_MATCH = re.compile(r"\d+(?:\.\d+)?")
OVERRIDE_SPAN = re.compile(
    r"\$\{\w+:?[-=][^}]*\}|os\.environ\.get\([^)]*\)|getenv\([^)]*\)|"
    r"environ\[\s*['\"]\w+['\"]\s*\]\s*if[^#]*|default\s*=\s*\d+(?:\.\d+)?|"
    r"\.get\(\s*['\"]\w+['\"]\s*,\s*\d+[^)]*\)|cm_gate_env_set\b.*", re.I)


def split_code(line: str, path: str) -> tuple[str, str, str]:
    """Quote-aware split -> (code, code_without_strings, comment). `#` starts a comment in shell /
    Python / YAML / TOML (shell: only at line start or after whitespace); `//` in C-like files."""
    c_like = path.endswith(C_LIKE)
    shellish = not c_like and not path.endswith(".py")
    q = None
    nostr = []
    i, n = 0, len(line)
    while i < n:
        ch = line[i]
        if q:
            if ch == "\\" and q != "'" and i + 1 < n:
                nostr.append("  "); i += 2; continue
            if ch == q:
                q = None; nostr.append(ch)
            else:   # shell double quotes hold live expansions ($(nproc)): keep them; other strings are blanked
                nostr.append(ch if (shellish and q == '"') else " ")
            i += 1; continue
        if ch in ("'", '"') or (c_like and ch == "`"):
            q = ch; nostr.append(ch); i += 1; continue
        if not c_like and ch == "#" and (not shellish or i == 0 or line[i - 1] in " \t;"):
            return line[:i], "".join(nostr), line[i:]
        if c_like and line.startswith("//", i):
            return line[:i], "".join(nostr), line[i:]
        nostr.append(ch); i += 1
    return line, "".join(nostr), ""


def literal_in_override(code: str, m) -> bool:
    """True when the number of the matched literal sits inside an override expression."""
    nums = list(LIT_IN_MATCH.finditer(m.group(0)))
    if not nums:
        return False
    pos = m.start() + nums[-1].start()
    if pos >= len(code):
        return False
    return any(sp.start() <= pos < sp.end() for sp in OVERRIDE_SPAN.finditer(code))


STMT_SEP = re.compile(r"&&|\|\||;|\|")   # Python / C-like files only (lexical, unchanged)
SHELL_SEPS = ("&&", "||", "|&", ";", "&", "|")   # shell statement separators, longest first (review r3 R3-C)
ASSIGNED = re.compile(r"([A-Za-z_]\w*)\s*:?=(?!=)")
_DQ_VAR = re.compile(r"\$(?:[A-Za-z_]\w*|[0-9#?$!@*-])")


def shell_split(line: str):
    """Shell tokenizer (review r3 R3-C). Returns (code, nostr, comment, seps, ariths):
    code     the line up to a `#` comment that starts at depth 0 (line start or after blank / `;`);
    nostr    code with the same length, single-quoted text blanked, double-quoted PLAIN text blanked, and the live
             expansions inside double quotes kept ($name, ${ }, $( ), $(( )), backticks);
    seps     (start, end) of every statement separator (`&&` `||` `|&` `;` `&` `|`) that sits at depth 0, that is
             outside every quote, $( ), $(( )), (( )), ${ }, backtick and ( ) group; an `&` or `|` that belongs to
             a redirection (`2>&1`, `&>f`, `<&0`, `>|f`) is not a separator;
    ariths   (start, end) of every $(( )) / (( )) body (an arithmetic body uses a variable by its bare name).
    The tokenizer works one line at a time and never raises: a frame still open at the end of the line simply ends
    there (a multi-line construct is seen line by line, as before)."""
    stack: list[str] = []      # frames: sq dq cmd bt arith brace paren
    arith_open: list[int] = []
    out: list[str] = []
    seps: list[tuple[int, int]] = []
    ariths: list[tuple[int, int]] = []
    i, n = 0, len(line)

    def push(frame: str, text: str) -> None:
        nonlocal i
        stack.append(frame); out.append(text); i += len(text)
        if frame == "arith":
            arith_open.append(i)

    while i < n:
        ch = line[i]
        top = stack[-1] if stack else None
        if top == "sq":
            if ch == "'":
                stack.pop(); out.append(ch)
            else:
                out.append(" ")
            i += 1; continue
        if ch == "\\" and i + 1 < n:
            out.append("  "); i += 2; continue
        if top == "dq":
            if ch == '"':
                stack.pop(); out.append(ch); i += 1
            elif ch == "`":
                push("bt", ch)
            elif line.startswith("$((", i):
                push("arith", "$((")
            elif line.startswith("$(", i):
                push("cmd", "$(")
            elif line.startswith("${", i):
                push("brace", "${")
            elif ch == "$" and _DQ_VAR.match(line, i):
                v = _DQ_VAR.match(line, i).group(0); out.append(v); i += len(v)
            else:
                out.append(" "); i += 1
            continue
        # code context: top level, or inside $( ) / backticks / $(( )) / ${ } / ( )
        if ch == "#" and not stack and (i == 0 or line[i - 1] in " \t;"):
            ariths.extend((a, i) for a in arith_open)
            return line[:i], "".join(out), line[i:], seps, ariths
        if ch == "'":
            push("sq", ch); continue
        if ch == '"':
            push("dq", ch); continue
        if ch == "`":
            if top == "bt":
                stack.pop(); out.append(ch); i += 1
            else:
                push("bt", ch)
            continue
        if line.startswith("$((", i):
            push("arith", "$(("); continue
        if line.startswith("$(", i):
            push("cmd", "$("); continue
        if line.startswith("${", i):
            push("brace", "${"); continue
        if ch == "(":
            if top != "arith" and line.startswith("((", i):
                push("arith", "((")
            else:
                push("paren", ch)
            continue
        if ch == ")":
            if top == "arith":
                stack.pop(); ariths.append((arith_open.pop(), i))
                if line.startswith("))", i):
                    out.append("))"); i += 2; continue
            elif top in ("cmd", "paren"):
                stack.pop()
            out.append(ch); i += 1; continue
        if ch == "}" and top == "brace":
            stack.pop(); out.append(ch); i += 1; continue
        if not stack:
            sep = next((s for s in SHELL_SEPS if line.startswith(s, i)), None)
            redirect = sep in ("&", "|") and ((i > 0 and line[i - 1] in "<>") or (sep == "&" and line.startswith(">", i + 1)))
            if sep and not redirect:
                seps.append((i, i + len(sep))); out.append(sep); i += len(sep); continue
        out.append(ch); i += 1
    ariths.extend((a, n) for a in arith_open)
    return line, "".join(out), "", seps, ariths


def uses_var(seg: str, v: str, base: int, ariths) -> bool:
    """review r3 R3-C: a shell variable counts as USED only as `$v` / `${v...}`, or by its bare name inside an
    arithmetic body ($(( )) / (( ))). A name inside an option word (`make -x`) or plain text is not a use."""
    if re.search(r"\$(?:\{[#!]?)?" + re.escape(v) + r"(?!\w)", seg):
        return True
    for mm in re.finditer(r"(?<![\w$])" + re.escape(v) + r"(?!\w)", seg):
        p = base + mm.start()
        if any(a0 <= p < a1 for a0, a1 in ariths):
            return True
    return False


def derived_near(nostr: str, m, seps=None, ariths=()) -> bool:
    """True when a derivation token sits in the SAME statement as the matched literal, or that statement uses a
    variable an EARLIER statement of the line assigned from a derivation (`n=$(nproc); J=$((n / 2))`). A token
    anywhere else on the line does not launder the literal (review r2 F-C: a time-out literal followed by
    `; nproc >/dev/null` stays a literal). Shell lines pass `seps`/`ariths` from shell_split (separators at depth 0
    only, variables used only as $v / ${v} / bare in arithmetic; review r3 R3-C); Python / C-like lines pass
    seps=None and keep the lexical split at `;` `&&` `||` `|` with a bare-name variable use."""
    nums = list(LIT_IN_MATCH.finditer(m.group(0)))
    if not nums:   # a number-free shape holds no literal: the whole line decides, as before
        return bool(DERIVED.search(nostr))
    pos = m.start() + nums[-1].start()
    if pos >= len(nostr):
        return False   # the literal sits in the comment part: no code derives it
    shell = seps is not None
    if not shell:
        seps = [(sep.start(), sep.end()) for sep in STMT_SEP.finditer(nostr)]
    bounds, start = [], 0
    for s0, s1 in seps:
        bounds.append((start, s0)); start = s1
    bounds.append((start, len(nostr)))
    derived_vars = set()
    for b0, b1 in bounds:
        seg = nostr[b0:b1]
        if b0 <= pos < b1 or (b1 == len(nostr) and pos >= b0):
            if DERIVED.search(seg):
                return True
            if shell:
                return any(uses_var(seg, v, b0, ariths) for v in derived_vars)
            return any(re.search(r"(?<![\w])" + re.escape(v) + r"(?!\w)", seg) for v in derived_vars)
        if DERIVED.search(seg):
            derived_vars.update(ASSIGNED.findall(seg))
    return False


def annotation(comment: str):
    a = ANNOT.search(comment) if comment else None
    if not a:
        return None
    reason = (a.group(2) or "").strip()
    return a if len(reason.split()) >= 2 else None


DIRS = ("scripts/", "tests/", "progressive/", "actions/", "plugins/", "mcp/", "upstreams/", "skills/", "templates/")
EXTS = (".sh", ".bash", ".py", ".js", ".mjs", ".ts", ".go", ".yaml", ".yml", ".service", ".timer", ".toml")
CONTROL = "host-limit-control-needle"


def tracked_files(root: str) -> list[str]:
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], capture_output=True, check=False)
    if out.returncode != 0:
        return []
    files = []
    for p in out.stdout.decode("utf-8", "replace").split("\0"):
        if not p or p.startswith("submodules/"):
            continue
        top = "/" not in p
        if (p.startswith(DIRS) or top) and p.endswith(EXTS):
            files.append(p)
        elif p.startswith(DIRS) and "." not in os.path.basename(p):
            files.append(p)  # extension-less scripts
    return files


def norm(s: str) -> str:
    return re.sub(r"\s+", " ", s.strip())[:240]


def direction(kind: str, text: str) -> str:
    t = text.lower()
    if kind in ("timeout", "sleep", "load-psi", "retry"):
        return "breaks-on-weaker" if kind != "sleep" else "wastes-on-stronger"
    if kind in ("memory", "disk", "heap"):
        if re.search(r"floor|min|lower|reserve|need|require|at least|-lt|<", t):
            return "breaks-on-weaker"
        if re.search(r"cap|max|ceil|limit|-gt|>", t):
            return "wastes-on-stronger"
        return "both"
    if kind == "threads":
        return "breaks-on-weaker"
    return "both"


def scan_lines(path: str, lines: list[str], gaps: list | None = None):
    prev_comment = ""          # the comment text of the previous line when that line was a pure comment
    in_block = False           # inside a /* */ block (C-like files only)
    c_like = path.endswith(C_LIKE)
    shellish = not c_like and not path.endswith(".py")
    for i, raw in enumerate(lines, 1):
        full = raw.rstrip("\n")
        if len(full) > 600 and gaps is not None:
            gaps.append(f"GAP\ttruncated\t{path}:{i}\t{len(full)} chars, scanned to column 600")
        line = full[:600]  # long lines are data/minified; bounded regex cost (listed as a GAP above)
        s = line.strip()
        if not s:
            prev_comment = ""
            continue
        block_line = False
        if c_like:
            if in_block:
                block_line = True
                if "*/" in s:
                    in_block = False
            elif s.startswith("/*"):
                block_line = True
                in_block = "*/" not in s[2:]
        seps, ariths = None, ()
        if block_line:
            code, nostr, comment = "", "", line
        elif shellish:
            code, nostr, comment, seps, ariths = shell_split(line)
        else:
            code, nostr, comment = split_code(line, path)
        pure_comment = not code.strip()
        is_comment = pure_comment or (path.endswith(".py") and s.startswith(('"""', "'''")))
        for kind, rx in KINDS:
            m = rx.search(line)
            if not m:
                continue
            # annotation: only in a real comment of THIS line, or in a pure-comment line directly above
            ann = annotation(comment) or annotation(prev_comment)
            if ann:
                cls = "annotated:" + ann.group(1).lower()
            elif derived_near(nostr, m, seps, ariths):
                cls = "derived"
            elif literal_in_override(code, m):
                cls = "override"
            else:
                cls = "literal"
            yield {
                "path": path, "line": i, "kind": kind, "class": cls,
                "comment": "comment" if is_comment else "code",
                "direction": direction(kind, line),
                "value": m.group(0)[:60], "text": norm(line),
            }
            break
        prev_comment = comment if pure_comment else ""


def scan(root: str):
    """Returns (files, hits, gaps, unreadable). Never skips silently: an oversize file is a GAP line,
    an unreadable one is listed in `unreadable` (the gate turns that into BLIND)."""
    hits, gaps, unreadable = [], [], []
    files = tracked_files(root)
    for p in files:
        fp = os.path.join(root, p)
        if os.path.islink(fp):  # a tracked symlink stores a path, not source; its target is scanned where tracked
            gaps.append(f"GAP\tsymlink\t{p}\tnot followed")
            continue
        try:
            size = os.path.getsize(fp)
            if size > 1_000_000:  # data, not source
                gaps.append(f"GAP\toversize\t{p}\t{size} bytes, not scanned")
                continue
            with open(fp, encoding="utf-8", errors="replace") as fh:
                lines = fh.readlines()
        except (OSError, ValueError) as e:
            unreadable.append(f"UNREADABLE\t{p}\t{type(e).__name__}")
            continue
        hits.extend(scan_lines(p, lines, gaps))
    return files, hits, gaps, unreadable


NEEDLE_POS = [  # (text, expected kind, expected class) -- host-limit: test-fixture control needle texts below
    ('FLOOR_DEFAULT_KB=$((32 * 1048576))', "memory", "literal"),  # host-limit: test-fixture control needle text
    ('make -j 8 all', "parallelism", "literal"),  # host-limit: test-fixture control needle text
    ('timeout 30 curl x', "timeout", "literal"),  # host-limit: test-fixture control needle text
    ('J="${FC_JOBS:-4}"', "parallelism", "override"),  # host-limit: test-fixture control needle text
    ('n="$(nproc)"; JOBS=$((n / 2))', "parallelism", "derived"),  # host-limit: test-fixture control needle text
    ('sleep 5  # host-limit: constant protocol backoff', "sleep", "annotated:constant"),  # host-limit: test-fixture control needle text
    ('sleep 5  # host-limit: constant', "sleep", "literal"),  # host-limit: test-fixture control needle text
    ('sleep 5  # host-limit: constant x', "sleep", "literal"),  # host-limit: test-fixture one-word reason refused
    ('min_free=$((60 * GIB))', "disk", "literal"),  # host-limit: test-fixture control needle text
    ('minh="${CG_SAFE_MIN_THREAD_HEADROOM:-1024}"', "threads", "override"),  # host-limit: test-fixture control needle text
    ('timeout 30 curl x  # nproc', "timeout", "literal"),  # host-limit: test-fixture bypass F6 trailing token
    ('timeout 30 curl "${_z:-}"', "timeout", "literal"),  # host-limit: test-fixture bypass F6 unrelated override
    ('echo "# host-limit: constant two words"; sleep 5', "sleep", "literal"),  # host-limit: test-fixture bypass F6 annotation in string
    ('*) timeout 30 x ;;', "timeout", "literal"),  # host-limit: test-fixture bypass F9 case arm is code
    ('timeout 9999 make; nproc >/dev/null', "timeout", "literal"),  # host-limit: test-fixture bypass r2 F-C token in another statement
    ('FLOOR_KB=$((99 * 1048576)); x=$total_kb', "memory", "literal"),  # host-limit: test-fixture bypass r2 F-C token in another statement
    ('sleep 600; : cpu.max', "sleep", "literal"),  # host-limit: test-fixture bypass r2 F-C token in another statement
    ('timeout 30 make && nproc', "timeout", "literal"),  # host-limit: test-fixture bypass r2 F-C token after &&
    ('W=$(nproc); timeout 30 x', "timeout", "literal"),  # host-limit: test-fixture bypass r2 F-C derived var not used by the literal
    ('JOBS=$(( $(nproc) - 2 ))', "parallelism", "derived"),  # host-limit: test-fixture derivation in the same expression
    # review r3 R3-C: statements are split by a shell tokenizer (quotes, $( ), $(( )), ${ }, backticks, ( ) at depth 0)
    ('timeout 9999 make & nproc >/dev/null', "timeout", "literal"),  # host-limit: test-fixture bypass r3 R3-C token after a background &
    ('sleep 600 & : cpu.max', "sleep", "literal"),  # host-limit: test-fixture bypass r3 R3-C token after a background &
    ('x=$(nproc); timeout 9999 make -x', "timeout", "literal"),  # host-limit: test-fixture bypass r3 R3-C derived name only inside an option word
    ('timeout 9999 echo "nproc is the tool"', "timeout", "literal"),  # host-limit: test-fixture bypass r3 R3-C token inside plain string text
    ('timeout 9999 make | grep nproc', "timeout", "literal"),  # host-limit: test-fixture bypass r3 R3-C token after a pipe (SM1 killer)
    ('JOBS="$(nproc | awk \'{print $1 - 2}\')"', "parallelism", "derived"),  # host-limit: test-fixture r3 R3-C pipe inside $( ) does not split
    ('JOBS=$( { nproc || echo 4; } )', "parallelism", "derived"),  # host-limit: test-fixture r3 R3-C || and ; inside $( ) do not split
    ('make -j 4 2>&1 "$(nproc)"', "parallelism", "derived"),  # host-limit: test-fixture r3 R3-C a redirection & is not a separator
    ('n=$(nproc); JOBS="${n}"; make -j 2', "parallelism", "literal"),  # host-limit: test-fixture r3 R3-C a later unrelated literal stays literal
]
NEEDLE_PY = [  # Python lines keep the lexical statement split (STMT_SEP) and the bare-name variable use
    ('n = os.cpu_count(); time.sleep(30)', "sleep", "literal"),  # host-limit: test-fixture derivation in another Python statement
]
NEEDLE_NEG = ['echo "hello world"', 'x_zq_fabricated_token_9 = "abc"', 'version = "1.2.3"']
NEEDLE_COMMENT = [('timeout 30 x  # (no class) ', "code"), ('# timeout 30 in prose', "comment")]  # host-limit: test-fixture comment detection


def selftest() -> int:
    bad = 0
    for text, kind, cls in NEEDLE_POS:
        got = list(scan_lines("<needle>", [text]))
        if not got or got[0]["kind"] != kind or got[0]["class"] != cls:
            print(f"NEEDLE FAIL positive: {text!r} -> {got[0]['kind'] + '/' + got[0]['class'] if got else 'no hit'} (want {kind}/{cls})")
            bad += 1
    for text, kind, cls in NEEDLE_PY:
        got = list(scan_lines("<needle>.py", [text]))
        if not got or got[0]["kind"] != kind or got[0]["class"] != cls:
            print(f"NEEDLE FAIL python: {text!r} -> {got[0]['kind'] + '/' + got[0]['class'] if got else 'no hit'} (want {kind}/{cls})")
            bad += 1
    for text in NEEDLE_NEG:
        got = list(scan_lines("<needle>", [text]))
        if got:
            print(f"NEEDLE FAIL negative: {text!r} matched {got[0]['kind']}")
            bad += 1
    for text, want in NEEDLE_COMMENT:
        got = list(scan_lines("<needle>.sh", [text]))
        if not got or got[0]["comment"] != want:
            print(f"NEEDLE FAIL comment: {text!r} -> {got[0]['comment'] if got else 'no hit'} (want {want})")
            bad += 1
    print(f"NEEDLES: {len(NEEDLE_POS)} positive, {len(NEEDLE_PY)} python, {len(NEEDLE_NEG)} negative, {len(NEEDLE_COMMENT)} comment, {bad} failed")
    return 0 if bad == 0 else 2


def key(h) -> str:
    return f"{h['path']}\t{h['kind']}\t{h['text']}"


def read_baseline(text: str):
    """Multiset baseline: path<TAB>kind<TAB>text<TAB>count. Raises ValueError on a malformed row."""
    from collections import Counter
    c = Counter()
    for n, ln in enumerate(text.splitlines(), 1):
        if not ln.strip() or ln.startswith("#"):
            continue
        parts = ln.split("\t")
        if len(parts) != 4 or not parts[3].isdigit() or int(parts[3]) < 1:
            raise ValueError(f"baseline row {n} malformed (want path<TAB>kind<TAB>text<TAB>count)")
        k = "\t".join(parts[:3])
        if k in c:
            raise ValueError(f"baseline row {n} duplicates a key")
        c[k] = int(parts[3])
    return c


class _Usage(argparse.ArgumentParser):
    def error(self, message):  # usage errors are 64, never mistaken for FAIL/BLIND
        self.print_usage(sys.stderr)
        print(f"usage error: {message}", file=sys.stderr)
        sys.exit(64)


def gate(a, files, hits, gaps, unreadable) -> int:
    from collections import Counter
    if unreadable:
        for u in unreadable:
            print(u)
        print(f"VERDICT: BLIND ({len(unreadable)} walked file(s) unreadable)")
        return 2
    if not any(CONTROL in h["text"] for h in hits):
        print(f"VERDICT: BLIND (corpus control needle `{CONTROL}` not seen through the file walk)")
        return 2
    if not a.baseline or not os.path.isfile(a.baseline):
        print("VERDICT: BLIND (baseline missing)")
        return 2
    try:
        with open(a.baseline, encoding="utf-8") as fh:
            base = read_baseline(fh.read())
    except (OSError, UnicodeDecodeError, ValueError) as e:
        print(f"VERDICT: BLIND (baseline unreadable: {type(e).__name__}: {e})")
        return 2
    cur = Counter(key(h) for h in hits if h["class"] == "literal" and h["comment"] == "code")
    fails = 0
    first = {}
    for h in hits:
        if h["class"] == "literal" and h["comment"] == "code":
            first.setdefault(key(h), f"{h['path']}:{h['line']}")
    for k, n in sorted(cur.items()):
        if n > base.get(k, 0):
            path, kind, text = k.split("\t", 2)
            print(f"NEW-LITERAL\t{first[k]}\t{kind}\t{text}\t(found {n}, baseline allows {base.get(k, 0)})")
            fails += 1
    for k, n in sorted(base.items()):
        if cur.get(k, 0) < n:
            path, kind, text = k.split("\t", 2)
            print(f"STALE-BASELINE\t{path}\t{kind}\t{text}\t(baseline {n}, found {cur.get(k, 0)}) - prune the row in this change")
            fails += 1
    if a.base_ref:
        rel = os.path.relpath(os.path.abspath(a.baseline), a.root)
        out = subprocess.run(["git", "-C", a.root, "show", f"{a.base_ref}:{rel}"], capture_output=True, check=False)
        if out.returncode != 0:
            msg = out.stderr.decode("utf-8", "replace").strip().splitlines()[-1:] or [""]
            if "exists on disk, but not in" in msg[0] or "does not exist in" in msg[0]:
                print(f"BASE: baseline absent at {a.base_ref} (first introduction; growth not checkable)")
            else:
                print(f"VERDICT: BLIND (cannot read the baseline at --base-ref {a.base_ref}: {msg[0]})")
                return 2
        else:
            try:
                old = read_baseline(out.stdout.decode("utf-8"))
            except (UnicodeDecodeError, ValueError):
                old = None
            if old is None:
                print(f"BASE: baseline at {a.base_ref} is in the pre-multiset format; growth checked by key only")
                old_keys = set()
                for ln in out.stdout.decode("utf-8", "replace").splitlines():
                    if ln.strip() and not ln.startswith("#"):
                        old_keys.add("\t".join(ln.split("\t")[:3]))
                old = Counter({k: 10**9 for k in old_keys})
            for k, n in sorted(base.items()):
                if n > old.get(k, 0):
                    path, kind, text = k.split("\t", 2)
                    print(f"BASELINE-GREW\t{path}\t{kind}\t{text}\t(base-ref {old.get(k, 0)}, now {n}) - the ratchet may only shrink")
                    fails += 1
    print(f"BASELINE: {len(base)} keys / {sum(base.values())} occurrences; current literal code lines: {sum(cur.values())}")
    if fails:
        print(f"VERDICT: FAIL ({fails} ratchet violation(s): new literal, extra copy, stale row or grown baseline)")
        return 1
    print("VERDICT: PASS")
    return 0


def main(argv=None) -> int:
    ap = _Usage(add_help=True)
    ap.add_argument("--root", default=os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..")))
    ap.add_argument("--tsv")
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--gate", action="store_true")
    ap.add_argument("--baseline")
    ap.add_argument("--base-ref")
    ap.add_argument("--write-baseline")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args(argv)
    rc = selftest()
    if a.selftest or rc:
        if rc:
            print("VERDICT: BLIND (control needles failed)")
        return rc
    files, hits, gaps, unreadable = scan(a.root)
    print(f"CORPUS: {len(files)} files scanned under {a.root}; {len(hits)} hits; {len(gaps)} gap(s); {len(unreadable)} unreadable")
    for g in gaps:
        print(g)
    if not files:
        print("VERDICT: BLIND (empty corpus)")
        return 2
    if a.tsv:
        with open(a.tsv, "w", encoding="utf-8") as fh:
            fh.write("path:line\tkind\tvalue\tclass\tcode_or_comment\tdirection\ttext\n")
            for h in hits:
                fh.write(f"{h['path']}:{h['line']}\t{h['kind']}\t{h['value']}\t{h['class']}\t{h['comment']}\t{h['direction']}\t{h['text']}\n")
    if a.write_baseline:
        from collections import Counter
        c = Counter(key(h) for h in hits if h["class"] == "literal" and h["comment"] == "code")
        with open(a.write_baseline, "w", encoding="utf-8") as fh:
            fh.write("# CM-HOST-LIMITS-DERIVED ratchet baseline (§11.4.135 pattern): pre-existing host-dependent literals.\n")
            fh.write("# Rows may only be REMOVED or their count lowered (the gate FAILs on growth vs --base-ref and on stale rows).\n")
            fh.write("# Columns: path<TAB>kind<TAB>normalised text<TAB>count of identical lines in that file\n")
            for k in sorted(c):
                fh.write(f"{k}\t{c[k]}\n")
    if a.summary or a.tsv:
        from collections import Counter
        c = Counter((h["kind"], h["class"], h["comment"]) for h in hits)
        for (k, cl, cm), n in sorted(c.items()):
            print(f"COUNT\t{k}\t{cl}\t{cm}\t{n}")
    if a.gate:
        return gate(a, files, hits, gaps, unreadable)
    return 0


def _safe_main() -> int:
    try:
        return main()
    except SystemExit:
        raise
    except BaseException as e:  # an instrument crash is BLIND, never FAIL (§11.4.201(6))
        print(f"VERDICT: BLIND (scanner error: {type(e).__name__}: {e})")
        return 2


if __name__ == "__main__":
    sys.exit(_safe_main())
