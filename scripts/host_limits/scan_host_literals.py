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
  annotated - the line (or the line above) carries `host-limit: <class> <reason>`
              with class in {derived, override, constant, test-fixture}
  literal   - none of the above (candidate defect)

Usage
  scan_host_literals.py [--root DIR] [--tsv OUT] [--summary]
  scan_host_literals.py --gate --baseline FILE [--root DIR]
     gate mode: FAIL (exit 1) on any `literal` hit whose key (path<TAB>kind<TAB>
     normalised line text) is not in the baseline; BLIND (exit 2) when the control
     needles fail or the corpus is empty; PASS (exit 0) otherwise.
  scan_host_literals.py --selftest   run the needle fixtures only.

Exit codes: 0 PASS / table written, 1 FAIL (new unjustified literal), 2 BLIND, 64 usage.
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
    ("load-psi", re.compile(r"avg10\D{0,20}\d+|loadavg|LOAD\w*\s*[:=]\s*\d+|load(?:_?avg)?\s*[<>]=?\s*\d+|PSI\w*\s*[:=]\s*\d+", re.I)),
    ("timeout", re.compile(r"(?<![\w-])timeout\s+(?:-\w+\s+\S+\s+)*\d+[smh]?\b|timeout\s*=\s*\d+|TIMEOUT\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|--timeout[= ]\d+|deadline\w*\s*[:=]\s*\d+|WATCHDOG\w*\s*[:=]\s*\d+|TimeoutSec=\d+|BUDGET\w*_S(?:EC)?S?\s*[:=]\s*\d+|wait_for\(.*timeout", re.I)),
    ("sleep", re.compile(r"(?<![\w.])sleep\s+\d+(?:\.\d+)?\b|time\.sleep\(\s*\d|SLEEP\w*\s*[:=]\s*\d+|INTERVAL\w*\s*[:=]\s*\d+|POLL\w*\s*[:=]\s*\d+", re.I)),
    ("retry", re.compile(r"(?:RETRIES|RETRY|ATTEMPTS?|BACKOFF)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|max_(?:retries|attempts)\s*=\s*\d+|retries\s*=\s*\d+|seq\s+1\s+\d+.*(?:retry|attempt|try)", re.I)),
    ("batch", re.compile(r"(?:BATCH|CHUNK)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|batch_size\s*=\s*\d+", re.I)),
]

DERIVED = re.compile(
    r"nproc|cpu_count|sched_getaffinity|MemTotal|MemAvailable|/proc/meminfo|sysconf|"
    r"RLIMIT_NPROC\b(?!\D{0,30}\d{3})|getrlimit|ulimit -u\b(?!\s+\d)|/proc/self/limits|statvfs|"
    r"df\s+-|cpu\.max|memory\.max|host_capacity|hc_derive|hc_measure|/proc/pressure|getloadavg|"
    r"total_kb|mem_avail|MemFree|psutil", re.I)
OVERRIDE = re.compile(
    r"\$\{\w+:-|\$\{\w+-\d|os\.environ\.get\(|getenv\(|environ\[\s*['\"]\w+['\"]\s*\]\s*if|"
    r"default\s*=\s*\d|\.get\(\s*['\"]\w+['\"]\s*,\s*\d|cm_gate_env_set|: \"\$\{\w+:=", re.I)
ANNOT = re.compile(r"host-limit:\s*(derived|override|constant|test-fixture)\b\s*(\S.*)?", re.I)

DIRS = ("scripts/", "tests/", "progressive/", "actions/", "plugins/", "mcp/", "upstreams/", "skills/", "templates/")
EXTS = (".sh", ".bash", ".py", ".js", ".mjs", ".ts", ".go", ".yaml", ".yml", ".service", ".timer", ".toml")
SELF = "scripts/host_limits/"


def tracked_files(root: str) -> list[str]:
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], capture_output=True, check=False)
    if out.returncode != 0:
        return []
    files = []
    for p in out.stdout.decode("utf-8", "replace").split("\0"):
        if not p or p.startswith("submodules/") or p.startswith(SELF):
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


def scan_lines(path: str, lines: list[str]):
    prev = ""
    for i, raw in enumerate(lines, 1):
        line = raw.rstrip("\n")[:600]  # long lines are data/minified; bounded regex cost
        s = line.strip()
        if not s:
            prev = s
            continue
        is_comment = s.startswith(("#", "//", "*", '"""', "'''"))
        for kind, rx in KINDS:
            m = rx.search(line)
            if not m:
                continue
            # A line-above annotation counts only when that line is a pure comment: a trailing annotation on
            # a code line covers that line alone, never the next one (it must not mask a new literal below it).
            prev_ann = ANNOT.search(prev) if prev.startswith(("#", "//")) else None
            ann = ANNOT.search(line) or prev_ann
            if ann and (ann.group(2) or "").strip():
                cls = "annotated:" + ann.group(1).lower()
            elif DERIVED.search(line):
                cls = "derived"
            elif OVERRIDE.search(line):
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
        prev = s


def scan(root: str):
    hits = []
    files = tracked_files(root)
    for p in files:
        fp = os.path.join(root, p)
        try:
            if os.path.getsize(fp) > 1_000_000:  # data, not source
                continue
            with open(fp, encoding="utf-8", errors="replace") as fh:
                lines = fh.readlines()
        except (OSError, ValueError):
            continue
        hits.extend(scan_lines(p, lines))
    return files, hits


NEEDLE_POS = [  # (text, expected kind, expected class)
    ('FLOOR_DEFAULT_KB=$((32 * 1048576))', "memory", "literal"),
    ('make -j 8 all', "parallelism", "literal"),
    ('timeout 30 curl x', "timeout", "literal"),
    ('J="${FC_JOBS:-4}"', "parallelism", "override"),
    ('n="$(nproc)"; JOBS=$((n / 2))', "parallelism", "derived"),
    ('sleep 5  # host-limit: constant protocol backoff', "sleep", "annotated:constant"),
    ('sleep 5  # host-limit: constant', "sleep", "literal"),
    ('min_free=$((60 * GIB))', "disk", "literal"),
    ('minh="${CG_SAFE_MIN_THREAD_HEADROOM:-1024}"', "threads", "override"),
]
NEEDLE_NEG = ['echo "hello world"', 'x_zq_fabricated_token_9 = "abc"', 'version = "1.2.3"']


def selftest() -> int:
    bad = 0
    for text, kind, cls in NEEDLE_POS:
        got = list(scan_lines("<needle>", [text]))
        if not got or got[0]["kind"] != kind or got[0]["class"] != cls:
            print(f"NEEDLE FAIL positive: {text!r} -> {got[0]['kind'] + '/' + got[0]['class'] if got else 'no hit'} (want {kind}/{cls})")
            bad += 1
    for text in NEEDLE_NEG:
        got = list(scan_lines("<needle>", [text]))
        if got:
            print(f"NEEDLE FAIL negative: {text!r} matched {got[0]['kind']}")
            bad += 1
    print(f"NEEDLES: {len(NEEDLE_POS)} positive, {len(NEEDLE_NEG)} negative, {bad} failed")
    return 0 if bad == 0 else 2


def key(h) -> str:
    return f"{h['path']}\t{h['kind']}\t{h['text']}"


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--root", default=os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..")))
    ap.add_argument("--tsv")
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--gate", action="store_true")
    ap.add_argument("--baseline")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args(argv)
    rc = selftest()
    if a.selftest or rc:
        if rc:
            print("VERDICT: BLIND (control needles failed)")
        return rc
    files, hits = scan(a.root)
    print(f"CORPUS: {len(files)} files scanned under {a.root}; {len(hits)} hits")
    if not files:
        print("VERDICT: BLIND (empty corpus)")
        return 2
    if a.tsv:
        with open(a.tsv, "w", encoding="utf-8") as fh:
            fh.write("path:line\tkind\tvalue\tclass\tcode_or_comment\tdirection\ttext\n")
            for h in hits:
                fh.write(f"{h['path']}:{h['line']}\t{h['kind']}\t{h['value']}\t{h['class']}\t{h['comment']}\t{h['direction']}\t{h['text']}\n")
    if a.summary or a.tsv:
        from collections import Counter
        c = Counter((h["kind"], h["class"], h["comment"]) for h in hits)
        for (k, cl, cm), n in sorted(c.items()):
            print(f"COUNT\t{k}\t{cl}\t{cm}\t{n}")
    if a.gate:
        if not a.baseline or not os.path.isfile(a.baseline):
            print("VERDICT: BLIND (baseline missing)")
            return 2
        with open(a.baseline, encoding="utf-8") as fh:
            base = {ln.rstrip("\n") for ln in fh if ln.strip() and not ln.startswith("#")}
        new = [h for h in hits if h["class"] == "literal" and h["comment"] == "code" and key(h) not in base]
        for h in new:
            print(f"NEW-LITERAL\t{h['path']}:{h['line']}\t{h['kind']}\t{h['text']}")
        cur = {key(h) for h in hits if h["class"] == "literal" and h["comment"] == "code"}
        stale = len(base - cur)
        print(f"BASELINE: {len(base)} entries, {stale} no longer present (ratchet may shrink)")
        if new:
            print(f"VERDICT: FAIL ({len(new)} new host-dependent literal(s) without derivation, override or host-limit annotation)")
            return 1
        print("VERDICT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
