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
  derived   - the STATEMENT that holds the literal calls or reads a capacity source, recognised only as a whole
              token in a call shape (DERIVED_ALTS, 18 case-sensitive alternatives: the commands nproc / getconf /
              `ulimit -u` (a read, without a number) / df in command position; the calls cpu_count( ),
              sched_getaffinity( ), sysconf( ), getrlimit( ), statvfs( ) / disk_usage( ), getloadavg( ), psutil.*,
              runtime.NumCPU( ) / os.cpus( ) / os.totalmem( ) / os.freemem( ) / os.availableParallelism( ); the paths
              /proc/meminfo, /proc/self/limits, /proc/pressure/*, cgroup cpu.max / memory.max; the host_capacity.sh
              helpers; a capacity variable such as $nproc or $mem_avail_kb), or uses a variable an earlier statement
              of the same line assigned from one. A bare RLIMIT_NPROC, setrlimit( ), `ulimit -u N` (a number) or a longer
              word that contains a token (nproc_cache, memory.max_usage) is NOT a derivation.
  override  - the literal is a default behind an override (${VAR:-N},
              os.environ.get(.., N), getenv, argparse default)
  annotated - a real COMMENT on the line (or a pure-comment line directly above) carries
              `host-limit: <class> <reason>`, class in the CLOSED, case-sensitive set {derived, override,
              constant, test-fixture} (the class word must end there: `Constant` or `test-fixture-ish` do not
              count), reason of at least two words; a blank line or a code line between the comment and the
              literal breaks the link
  literal   - none of the above (candidate defect)
  The derivation and override tests read only the CODE part of the line (quote-aware comment
  split; string literals blanked for the derivation test), and an override counts only when the
  matched literal sits INSIDE the override expression (${VAR:-N}, getenv(.., N), default=N, ...):
  a token in a trailing comment or an unrelated ${x:-} elsewhere never classifies a literal.
  Comments: `#` (shell: at line start or after whitespace), `//`, and lines inside /* */ blocks
  (C-like languages only); Python docstring lines. A leading `*` outside a block is CODE. A literal that
  sits in the trailing comment of a code line is reported as `comment` (code_or_comment column), never as code.
  Language: .py is Python, .js .mjs .ts .go are C-like, .sh .bash are shell; an extension-less file
  is classified by its shebang (python / node / sh, bash, dash, zsh, ksh); anything else is read
  shell-like without carrying quote state across lines.
  Overrides are `${VAR:-N}` / `${VAR-N}` / `${VAR:=N}` / `${VAR=N}` with the literal inside; `${VAR:+N}`
  substitutes N only when VAR is SET, so it is not an override.

Literal shapes (review r7 N5)
  The KINDS regexes run first (the `timeout` command with short and long options and a duration with a fraction
  or a unit: `timeout -s KILL <n>`, `timeout --kill-after=<n> <n>`, `timeout -v <n>.<n>s`). Then 16 named GRAMMAR_ALTS
  add shapes the kinds miss: the kill-after grace, counted wait-loop bounds, `sleep .<n>` / `sleep <n>s`,
  signal.alarm / threading.Timer, positional waits (p.wait(N), setTimeout(f, N), wait_for(c, N), N*time.Second),
  *_THREADS=N, make -j"N", CPU affinity lists, Thread/ProcessPoolExecutor(N), CPUQuota= / --cpus, container
  memory options, ulimit -v / prlimit, setrlimit(RLIMIT_AS..), N * 1024 ** 3 / N << 30, *_BUDGET / *_S /
  *_MS = N, and quoted duration keys. The first kind that matches a number keeps it. A zero never matches the
  alternatives that use _NZ (an initial value or a cancel). Each alternative has needles in both directions
  (GRAMMAR_NEEDLES): a positive reported as a literal at the alternative's own number and NOT with the
  alternative off, and a near miss the alternative does not match.

Literal fallbacks after a measurement (review r9 C)
  A number that SUBSTITUTES for a measurement when the measurement fails is a literal of kind `fallback`, never
  derived or override, whatever surrounds it: `$(measure || echo N)`, `... || v=N`, `[ -n "$v" ] || v=N`, an
  `else v=N` after a measuring `if`, `${measured:-N}`, `measure() || N` (C-like), `measure() or N`, a Python
  conditional expression / `except` / `if x is None` arm, C `?:`. Each rule has needles in both directions
  (FALLBACK_NEEDLES). The rules OVER-report in places (for example `return 2` in an `except` arm of a measuring
  `try`, or `${count:-0}`); such a line is annotated or, when it predates the change, baselined.
  NOT SEEN (disclosed): a `case` default arm; a multi-line `if ... else` in shell or C beyond the one-statement
  forms above; an awk `END` default; a default assigned BEFORE the measurement; a default passed through a
  helper parameter; a Python `match` arm; a measured name defined in another file; Go `if err != nil { v = N }`.

Usage
  scan_host_literals.py [--root DIR] [--tsv OUT] [--summary] [--write-baseline OUT]
  scan_host_literals.py --gate --baseline FILE [--root DIR] [--base-ref REF]
     gate mode, the baseline is a MULTISET (path<TAB>kind<TAB>text<TAB>count):
       FAIL (1) when a literal code key occurs more often than the baseline allows (new
            literal, or a new copy of a baselined one);
       FAIL (1) when a baseline row is stale (fewer occurrences now): prune it in the same change;
       FAIL (1) when --base-ref is given and the baseline at that ref allows fewer copies of
            any key than the working baseline (the ratchet may only shrink);
       FAIL (1) when --base-ref is given and a baseline key allows more copies than the source at
            that ref held (NOT-PRE-EXISTING: a literal this change adds is never grandfathered),
            also on first introduction (no baseline at the ref);
       BLIND (2) when an in-memory needle fails, the corpus control needle (a line containing
            `host-limit-control-needle`) is not seen through the real file walk, a walked file
            cannot be read, the corpus is empty, or the baseline is missing/unreadable; with
            --base-ref also when the ref cannot be read, the base baseline is not UTF-8 or is
            malformed and not EXACTLY the legacy 3-column format, or a baselined file at the
            ref is a tree, a short or unexpected cat-file answer, or over 1 MB and changed;
       PASS (0) otherwise; the PASS line names what was and was not checked. Files over 1 MB
            is listed as a GAP line. A line over 20000 chars is a `truncated` GAP and FAILs the gate
            (review r1 F8: text past the cap was never scanned, so a literal there passed).
  scan_host_literals.py --selftest   run the in-memory needle fixtures only.

Exit codes: 0 PASS / table written, 1 FAIL, 2 BLIND (also: any unexpected scanner error), 64 usage.
Honest boundary: the scanner sees inline literal SHAPES. A literal moved into a variable
(`PB=30; timeout "$PB"`) is not seen at its use; the assignment is seen only if its own shape
matches a kind. A shrinking baseline is therefore not by itself evidence of derivation. Every match on a line is
reported; `derived` is decided per statement of a statement list (top level, $( ), backticks, ( ), <( )), never per
line. In shell files the open-frame stack (quotes and substitutions) carries across lines, but statements and
derivation credit stay within one line; heredoc bodies (<<EOF, <<-EOF with tab-indented terminator, <<'EOF', <<\\EOF)
never open or close a frame, and a `host-limit:` comment line inside a heredoc body still annotates the next body
line (the body is read as the generated script it usually is). docs/scripts/cm_host_limits_derived.md lists the
known false negatives.
Side effects: writes --tsv OUT only. Read-only otherwise; no network.
Cross-refs: Constitution §12.6, §12.11, §12.12, §11.4.6, §11.4.35, §11.4.201, §11.4.273.
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import io
import ast
import os
import re
import subprocess
import sys

KINDS = [
    # (kind, regex) - order matters: the first kind wins a number two kinds share
    ("heap", re.compile(r"max[-_]old[-_]space[-_]size[= ]*\d+|HEAP\w*(?:MB|_MB|GIB|_GB)\s*[:=]\s*\$?\(?\(?\s*\d+|Xmx\d+")),
    ("mem-fraction", re.compile(r"\*\s*\d{2}\s*/\s*100\b|\b0\.[1-9]\d?\s*\*\s*(?:mem|total|avail)|(?:mem|total|avail|ram)\w*\s*\*\s*0\.\d+|MEM\w*(?:PCT|PERCENT|FRACTION|RATIO)\w*\s*[:=]\s*\d+", re.I)),
    ("disk", re.compile(r"(?:DISK|FREE|SCRATCH|SPACE)\w*(?:_GIB|_GB|_MB|_BYTES|_KB)\s*[:=]\s*\$?\(?\(?\s*\d+|min_free\w*\s*[:=]\s*\$?\(*\s*\d+|tripwire[-_]min[-_]gib\D{0,20}\d+", re.I)),
    ("memory", re.compile(r"\b\d+\s*\*\s*(?:1024\s*\*\s*1024|1048576|1073741824|GIB|GiB|MIB|MiB)\b|(?:MEM|RAM|AVAIL|FLOOR|CEIL|RESERVE|BUDGET)\w*_(?:KB|MB|GB|GIB|MIB|BYTES)\s*[:=]\s*\$?\(?\(?\s*\d+|(?:mem|ram|avail|floor|reserve|budget|heap)\w*[^\n]{0,40}?(?<![\w.])\d+\s*(?:GiB|MiB|GB)\b|MemoryMax=\d|MemoryHigh=\d|mem_?limit\w*\s*[:=]\s*\d+", re.I)),
    ("threads", re.compile(r"(?:THREAD|NPROC|HEADROOM)\w*\s*[:=-]+\s*\$?\{?\w*:?-?\d{2,}|ulimit\s+-u\s+\d+|RLIMIT_NPROC\D{0,30}\d{3,}|TasksMax=\d+", re.I)),
    ("parallelism", re.compile(r"(?<![\w-])-j\s*\d+\b|--jobs[= ]\d+|max_workers\s*=\s*\d+|(?:PARALLEL|WORKERS?|CONCURRENCY|JOBS|SHARDS)\w*\s*[:=]\s*[^#\n]{0,40}?\d+|xargs\s+(?:-\w+\s+)*-P\s*\d+|Pool\(\s*\d+|GOMAXPROCS=\d+|processes\s*=\s*\d+", re.I)),
    # host-limit: constant classifier regex text, not a limit
    ("load-psi", re.compile(r"avg10\D{0,20}\d+|loadavg|LOAD\w*\s*[:=]\s*\d+|load(?:_?avg)?\s*[<>]=?\s*\d+|PSI\w*\s*[:=]\s*\d+", re.I)),
    # review r7 N5: the `timeout` command takes short options with or without an argument (-s KILL, -k5, -v), long ones
    # (--kill-after=5, --signal TERM, --preserve-status) and a duration with a fraction or a unit (0.5s, 2d)
    ("timeout", re.compile(r"(?<![\w-])timeout\s+(?:(?:-[A-Za-z]\s+(?!-)\S+|--?[A-Za-z][\w-]*(?:=\S+|\s+[A-Z]{3,}\b)?)\s+)*"
                           r"\d+(?:\.\d+)?[smhd]?(?!\w|\.\d)|TIMEOUT\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|--timeout[= ]\d+|deadline\w*\s*[:=]\s*\d+|WATCHDOG\w*\s*[:=]\s*\d+|BUDGET\w*_S(?:EC)?S?\s*[:=]\s*\d+|wait_for\(.*timeout", re.I)),
    ("sleep", re.compile(r"(?<![\w.])sleep\s+\d+(?:\.\d+)?\b|time\.sleep\(\s*\d|SLEEP\w*\s*[:=]\s*\d+|INTERVAL\w*\s*[:=]\s*\d+|POLL\w*\s*[:=]\s*\d+", re.I)),
    ("retry", re.compile(r"(?:RETRIES|RETRY|ATTEMPTS?|BACKOFF)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+|max_(?:retries|attempts)\s*=\s*\d+|seq\s+1\s+\d+.*(?:retry|attempt|try)", re.I)),
    ("batch", re.compile(r"(?:BATCH|CHUNK)\w*\s*[:=]\s*\$?\{?\w*:?-?\d+", re.I)),
]

# review r7 N5: named grammar alternatives for shapes the KINDS above missed. They run AFTER the KINDS, so a number a
# KIND already matched keeps its kind and class (dedup is by the literal's position on the line); a number only an
# alternative matches is a new hit. Every alternative has needles in both directions (GRAMMAR_NEEDLES): a positive
# needle the scan reports as a literal of the alternative's kind at the alternative's number and NOT with the alternative
# switched off (so the alternative is load-bearing), and a near-miss negative needle the alternative does not match.
# A zero ("sleep 0", "alarm(0)", "x_ms = 0") is an initial value or a cancel, not a limit, and is not matched.
# host-limit: constant classifier regex text, not a limit
_NZ = r"(?:[1-9]\d*(?:\.\d+)?|0\.\d*[1-9]\d*)"   # a non-zero number -- host-limit: constant classifier regex text, not a limit
GRAMMAR_ALTS = [   # (name, kind, regex) -- host-limit: constant classifier regex text, not a limit
    ("timeout-kill-after", "timeout", re.compile(   # the grace of `timeout -k N` / `--kill-after=N` before SIGKILL
        r"(?<![\w-])timeout\s+(?:(?:-[A-Za-z]\s+(?!-)\S+|--?[A-Za-z][\w-]*(?:=\S+|\s+[A-Z]{3,}\b)?)\s+)*?"
        r"(?:--kill-after[= ]|-k\s*)\d+(?:\.\d+)?[smhd]?(?!\w|\.\d)")),
    ("loop-counter-bound", "timeout", re.compile(   # the bound of a counted wait / poll loop
        r"\b(?:while|until)\s+\[\[?\s+\"?\$\{?\w+\}?\"?\s+-(?:lt|le|gt|ge)\s+\"?\d{2,}(?!\w)"
        r"|\b(?:while|until)\s+\(\(\s*\w+\s*[<>]=?\s*\d{2,}(?!\w)"
        r"|\bfor\s+\w+\s+in\s+(?:\$\(|`)\s*seq\s+(?:\d+\s+){0,2}\d{2,}(?!\w)"
        r"|\bfor\s+\w+\s+in\s+\{\d+\.\.\d{2,}\}"
        r"|\bfor\s*\(\(\s*\w+\s*=\s*\d+\s*;\s*\w+\s*<=?\s*\d{2,}(?!\w)"
        r"|\bfor\s+\w+\s+in\s+range\(\s*(?:\d+\s*,\s*)?\d{2,}\s*\)")),
    ("sleep-fraction-suffix", "sleep", re.compile(   # `sleep .5`, `sleep 2s`, `sleep 0.5m`
        r"(?<![\w.])sleep\s+(?:\d*\.\d+|\d+)[smhd](?!\w|\.\d)|(?<![\w.])sleep\s+\.\d+(?!\w|\.\d)")),
    ("py-alarm-timer", "timeout", re.compile(   # signal.alarm(N), threading.Timer(N, f)
        r"(?<![\w.])(?:signal\.)?alarm\(\s*" + _NZ + r"|(?<![\w.])(?:threading\.)?Timer\(\s*" + _NZ)),
    ("positional-wait", "timeout", re.compile(   # wait_for(c, N), p.wait(N), t.join(N), f.result(N), s.settimeout(N), setTimeout(f, N)
        r"(?<![\w.])(?:asyncio\.)?wait_for\([^#\n]*,\s*" + _NZ + r"\s*\)"
        r"|\.(?:wait|join|result|settimeout)\(\s*" + _NZ + r"\s*\)"
        r"|(?<![\w.])set(?:Timeout|Interval)\([^#\n]*,\s*" + _NZ + r"\s*\)"
        r"|(?<![\w.])\d+(?:\.\d+)?\s*\*\s*time\.(?:Millisecond|Second|Minute|Hour)\b")),
    ("threads-env", "threads", re.compile(   # OMP_NUM_THREADS=4 (a one-digit value the threads kind does not take)
        r"\b(?:[A-Z][A-Z0-9]*_)+THREADS(?:[\"']\]?)?\s*[:=]\s*[\"']?\d+")),
    ("make-j-quoted", "parallelism", re.compile(r"(?<![\w-])-j\s*[\"']\d+[\"']|--jobs[= ][\"']\d+[\"']")),
    ("cpu-affinity", "parallelism", re.compile(   # taskset -c 0-3, taskset -pc 0,2 PID, --cpuset-cpus 0-3
        r"(?<![\w-])taskset\s+(?:-[ap]+\s+)*(?:-[ap]*c|--cpu-list)\s+[\"']?\d+(?:[-,]\d+)*"
        r"|(?<![\w-])--cpuset-cpus[= ][\"']?\d+(?:[-,]\d+)*|\bAllowedCPUs=\d+(?:[-,]\d+)*")),
    ("pool-executor", "parallelism", re.compile(
        r"(?<![\w.])(?:concurrent\.futures\.)?(?:ThreadPoolExecutor|ProcessPoolExecutor)\(\s*(?:max_workers\s*=\s*)?\d+")),
    ("cpu-quota", "parallelism", re.compile(r"\bCPUQuota=\d+%|(?<![\w-])--cpus[= ][\"']?\d+(?:\.\d+)?")),
    ("container-memory", "memory", re.compile(
        r"(?<![\w-])--(?:memory(?:-swap|-reservation)?|shm-size|kernel-memory)[= ][\"']?\d+(?:\.\d+)?[A-Za-z]{0,3}(?!\w)")),
    ("ulimit-mem", "memory", re.compile(   # ulimit -v / -Sv / -H -m / -d / -s / -l N (memory sizes; -u is the threads kind)
        r"(?<![\w-])ulimit\s+(?:-[SH]\s+)?-[SH]?[vmdsl]\s+\d+|(?<![\w-])prlimit\s+[^#\n]*--(?:as|data|rss|stack|memlock)=\d+")),
    ("setrlimit-mem", "memory", re.compile(
        r"\bsetrlimit\(\s*(?:\w+\.)?RLIMIT_(?:AS|DATA|RSS|MEMLOCK|STACK)\s*,\s*\(\s*\d+")),
    ("pow-bytes", "memory", re.compile(   # 4 * 1024 ** 3, 8 << 30, 4 * 2 ** 30 (a bare `1024 ** 3` / `1 << 30` is a unit)
        r"(?<![\w.])\d+\s*\*\s*1024\s*\*\*\s*[234](?!\w)|(?<![\w.])(?:[2-9]|\d{2,})\s*<<\s*(?:20|30|40)(?!\w)"
        r"|(?<![\w.])\d+\s*\*\s*2\s*\*\*\s*(?:20|30|40)(?!\w)")),
    ("seconds-var", "timeout", re.compile(   # DEFAULT_TOTAL_BUDGET = 3600, DETERMINISM_OVERHEAD_S = 600, GRACE_MS=50
        r"\b(?:[A-Z][A-Z0-9]*_)*(?:BUDGET|OVERHEAD|GRACE|DEADLINE|TTL)\b\s*(?::-|:=|[:=])\s*" + _NZ
        + r"|\b(?:[A-Z][A-Z0-9]*_)+(?:S|SECS?|SECONDS|MS|MINS?|MINUTES)\b\s*(?::-|:=|[:=])\s*" + _NZ)),
    ("quoted-key-duration", "timeout", re.compile(   # {"timeout": 30}, kw["timeout_s"] = 30, "poll_interval": 5
        r"[\"'](?:[A-Za-z]\w*_)?(?:timeout|deadline|interval|budget)(?:_?(?:s|secs?|seconds|ms))?[\"']"
        r"(?:\s*:|\]\s*=)\s*" + _NZ, re.I)),
]
# review r8 F5 (class N5 recurs): the OPTION families of other tools and languages. Round 7 listed the shapes of `timeout`,
# `sleep` and a few Python/Go calls; the same class has the timeout, retry, worker and memory options of curl, wget, ssh,
# systemd, read, ping, nc, flock, docker, asyncio, Go and JVM. Each family is one alternative with needles in both
# directions, and EVERY top-level branch of EVERY alternative needs a needle that fails without that branch (the
# branch-coverage check of the self-test; round-7 mutants S-own2, S-own5/6/8 survived because only whole regexes were pinned).
# host-limit: constant classifier regex text, not a limit
_NU = _NZ + r"[A-Za-z]{0,3}(?![\w.$])"   # a non-zero number with an optional unit; a variable or an expansion is not matched
_Q = r"[\"']?"
GRAMMAR_ALTS += [
    ("cli-duration-option", "timeout", re.compile(
        r"(?<![\w-])--(?:max-time|connect-timeout|retry-max-time|speed-time|expect100-timeout|keepalive-time|read-timeout|dns-timeout"
        r"|contimeout|idle-timeout|wait-timeout|stop-timeout|request-timeout|time-limit|http-timeout|health-interval|health-timeout"
        r"|health-start-period)[= ]" + _Q + _NU)),
    ("curl-wget-short-timeout", "timeout", re.compile(
        r"(?<![\w-])curl\b[^\n#|;&]*?\s-m\s*" + _Q + _NU
        + r"|(?<![\w-])wget\b[^\n#|;&]*?\s-T\s*" + _Q + _NU)),
    ("ssh-systemd-interval-key", "sleep", re.compile(
        r"(?<![\w-])RestartSec\s*[= ]\s*" + _Q + _NU)),
    ("ssh-systemd-count-key", "retry", re.compile(
        r"(?<![\w-])(?:ServerAliveCountMax|StartLimitBurst)\s*[= ]\s*" + _Q + _NZ + r"(?![\w.$])")),
    ("runtime-max-sec", "timeout", re.compile(
        r"(?<![\w-])RuntimeMaxSec\s*[= ]\s*" + _Q + _NU)),
    ("read-timeout-flag", "timeout", re.compile(
        r"(?<![\w-])read\s+(?:[^\n#;|&]*?\s)?-t\s*" + _Q + _NU)),
    ("net-tool-wait-option", "timeout", re.compile(
        r"(?<![\w-])(?:ping6?|nc|ncat|netcat|flock|ssh-keyscan|(?:docker|podman)\s+stop)\s+(?:[^\n#;|&]*?\s)?-[WwTt]\s*" + _Q + _NU)),
    ("timeout-call", "timeout", re.compile(
        r"(?<![\w.])(?:asyncio\.|async_timeout\.)timeout\(\s*" + _NZ
        + r"|(?<![\w.])(?:socket\.)?setdefaulttimeout\(\s*" + _NZ
        + r"|(?<![\w.])AbortSignal\.timeout\(\s*" + _NZ
        + r"|(?<![\w.])time\.Duration\(\s*" + _NZ + r"\s*\)\s*\*\s*time\.(?:Millisecond|Second|Minute|Hour)\b"
        + r"|(?<![\w.])(?:time\.)?ParseDuration\(\s*\"" + _NZ)),
    ("timeout-tuple", "timeout", re.compile(
        r"(?<![\w.])(?:\w+_)?timeout\s*=\s*\(\s*" + _NZ + r"\s*(?:,\s*" + _NZ + r"\s*)?\)")),
    ("async-sleep-call", "sleep", re.compile(
        r"(?<![\w.])(?:asyncio|trio|anyio)\.sleep\(\s*" + _NZ + r"|(?<![\w.])await\s+sleep\(\s*" + _NZ)),
    ("poll-interval-option", "sleep", re.compile(
        r"(?<![\w-])watch\s+(?:[^\n#;|&]*?\s)?-n\s*" + _Q + _NU
        + r"|(?<![\w-])--(?:interval|poll-interval|sleep-interval|retry-delay|retry-wait|wait-interval|delay)[= ]" + _Q + _NU)),
    ("retry-count-option", "retry", re.compile(
        r"(?<![\w-])--(?:retry|retries|max-retries|tries|attempts|retry-count)[= ]" + _Q + _NZ + r"(?![\w.$])")),
    ("worker-count-option", "parallelism", re.compile(
        r"(?<![\w-])--(?:max-workers|workers|threads|num-threads|num-workers|concurrency|max-parallel|parallel|processes|procs"
        r"|n-jobs|numprocesses)[= ]" + _Q + _NZ + r"(?![\w.$])"
        + r"|(?<![\w-])pytest\b[^\n#;|&]*?\s-n\s*" + _Q + _NZ + r"(?![\w.$])"
        + r"|(?<![\w-])mvnw?\b[^\n#;|&]*?\s-T\s*" + _Q + _NZ + r"(?![\w.$])")),
    ("jvm-go-memory-flag", "heap", re.compile(
        r"(?<![\w-])-Xms\d+[kKmMgG]?|(?<![\w-])-XX:(?:MaxRAMPercentage|InitialRAMPercentage|MaxHeapSize|MaxRAM)=\d+")),
    ("ulimit-nofile", "threads", re.compile(
        r"(?<![\w-])ulimit\s+(?:-[SH]\s+)?-[SH]?n\s+\d+")),
    ("ulimit-cpu-time", "timeout", re.compile(
        r"(?<![\w-])ulimit\s+(?:-[SH]\s+)?-[SH]?t\s+\d+")),
]
_GDISABLED: set = set()   # self-test only: grammar alternatives switched off to prove each positive needle needs its own

# review r6 (structural replacement of the r1..r5 substring regex): a derivation is a CALL or a READ of a capacity source,
# recognised only as a whole token in a call shape. Every alternative is case-sensitive and has positive and negative
# needles (DERIVED_NEEDLES); the self-test proves each positive needle needs ITS alternative (disabled -> literal).
_CMDPOS = (r"(?:^|(?<=[(`|;&{!]))\s*(?:(?:if|then|do|while|until|elif|else|time|!)\s+)*"   # a command word of a statement
           r"(?:[A-Za-z_]\w*=\S*\s+)*(?:(?:command|exec|env|nice|builtin)\s+(?:-\S+\s+)*)?")
DERIVED_ALTS = [   # (name, regex) -- host-limit: constant classifier regex text, not a limit
    ("nproc-cmd", re.compile(_CMDPOS + r"nproc(?![\w.-])")),
    ("getconf-cmd", re.compile(_CMDPOS + r"getconf\s+_?(?:NPROCESSORS_(?:ONLN|CONF)|PHYS_PAGES|AVPHYS_PAGES)(?!\w)")),
    ("ulimit-u-read", re.compile(_CMDPOS + r"ulimit\s+-[SH]?u(?![\w-])(?!\s*(?:\d|unlimited(?!\w)))")),
    ("df-cmd", re.compile(_CMDPOS + r"df(?![\w.-])")),
    ("cpu-count-call", re.compile(r"(?<![\w])cpu_count\s*\(")),
    ("sched-getaffinity-call", re.compile(r"(?<![\w])sched_getaffinity\s*\(")),
    ("sysconf-call", re.compile(r"(?<![\w])sysconf\s*\(")),
    ("getrlimit-call", re.compile(r"(?<![\w])getrlimit\s*\(")),
    ("statvfs-call", re.compile(r"(?<![\w])(?:statvfs|disk_usage)\s*\(")),
    ("getloadavg-call", re.compile(r"(?<![\w])getloadavg\s*\(")),   # host-limit: constant classifier regex text, not a limit
    ("psutil-call", re.compile(r"(?<![\w.])psutil\.\w+")),
    ("js-go-capacity-call", re.compile(r"(?<![\w.])(?:runtime\.NumCPU|os\.(?:cpus|totalmem|freemem|availableParallelism))\s*\(")),
    ("proc-meminfo", re.compile(r"(?<![\w/.~-])/proc/meminfo(?![\w/.-])")),
    ("proc-self-limits", re.compile(r"(?<![\w/.~-])/proc/self/limits(?![\w/.-])")),
    ("proc-pressure", re.compile(r"(?<![\w/.~-])/proc/pressure/(?:cpu|memory|io)(?![\w/.-])")),
    ("cgroup-limit-file", re.compile(r"(?<![\w.-])(?:cpu|memory)\.max(?![\w.-])")),
    ("host-capacity-helper", re.compile(r"(?<![\w-])(?:hc_(?:derive|measure|cg_walk)\w*|host_capacity)(?![\w-])")),
    # a lowercase local variable named as a capacity MEASUREMENT (never an uppercase override / test hook, never a min_/max_
    # floor); in shell only a USE counts ($v, ${v}, bare in arithmetic), never the word itself (`LABEL=total_kb`)
    ("capacity-var", re.compile(r"(?<![\w])(?:nproc|mem_avail|(?:meas_|mem_|_)?(?:total|avail(?:able)?)_(?:kb|mb))(?![\w])")),
]
_DISABLED: set = set()   # self-test only: alternatives switched off to prove each positive needle needs its own


def derived_in(seg: str, base: int = 0, ariths=(), shell: bool = False, frames=None) -> bool:
    """True when statement text `seg` (string-blanked code) calls or reads a capacity source (DERIVED_ALTS)."""
    for name, rx in DERIVED_ALTS:
        if name in _DISABLED:
            continue
        if name == "capacity-var":
            if any(not shell or uses_var(seg, mm.group(0), base, ariths, frames) for mm in rx.finditer(seg)):
                return True
        elif rx.search(seg):
            return True
    return False


OVERRIDE = re.compile(
    r"\$\{\w+:-|\$\{\w+-\d|os\.environ\.get\(|getenv\(|environ\[\s*['\"]\w+['\"]\s*\]\s*if|"
    r"default\s*=\s*\d|\.get\(\s*['\"]\w+['\"]\s*,\s*\d|cm_gate_env_set|: \"\$\{\w+:=", re.I)
LINE_CAP = 20000   # review r1 F8: was 600, so a literal after column 600 passed; a line over this cap is a truncated GAP and the gate FAILs
ANNOT = re.compile(r"host-limit:\s*(derived|override|constant|test-fixture)(?=\s|$)\s*(\S.*)?")   # closed set, exact (r6)

C_LIKE = (".js", ".mjs", ".ts", ".go")
LIT_IN_MATCH = re.compile(r"\d+(?:\.\d+)?")
OVERRIDE_SPAN = re.compile(
    r"\$\{\w+:?[-=][^}]*\}|os\.environ\.get\([^)]*\)|getenv\([^)]*\)|"
    r"environ\[\s*['\"]\w+['\"]\s*\]\s*if[^#]*|default\s*=\s*\d+(?:\.\d+)?|"
    r"\.get\(\s*['\"]\w+['\"]\s*,\s*\d+[^)]*\)|cm_gate_env_set\b.*", re.I)


def lang_of(path: str, first: str) -> str:
    """review r6 S-7: the language of a file -> "py" / "c" / "sh" (a real shell script: quotes carry across lines) /
    "other" (YAML, TOML, units, an extension-less file without a known shebang: shell-like comments, no carry).
    An extension-less file is classified by its shebang."""
    if path.endswith(".py"):
        return "py"
    if path.endswith(C_LIKE):
        return "c"
    if path.endswith((".sh", ".bash")):
        return "sh"
    if "." not in os.path.basename(path) and first.startswith("#!"):
        if re.match(r"#!\S*?(?:/env(?:\s+-\S+)*\s+)?\S*python[\d.]*(?:\s|$)", first):
            return "py"
        if re.match(r"#!\S*?(?:/env(?:\s+-\S+)*\s+)?\S*node(?:\s|$)", first):
            return "c"
        if re.match(r"#!.*\b(?:ba|z|k|da)?sh\b", first):
            return "sh"
    return "other"


def split_code(line: str, lang: str) -> tuple[str, str, str]:
    """Quote-aware split -> (code, code_without_strings, comment). `#` starts a comment in shell /
    Python / YAML / TOML (shell: only at line start or after whitespace); `//` in C-like files."""
    c_like = lang == "c"
    shellish = lang not in ("c", "py")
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


STMT_FRAMES = ("cmd", "paren", "bt")   # frames that hold their own statement list (review r4 F-B)
QUOTE_FRAMES = ("sq", "dq", "ansi")
HEREDOC = re.compile(r"(?<!<)<<-?\s*\\?(['\"]?)([A-Za-z_]\w*)\1")   # <<EOF <<-EOF <<'EOF' <<"EOF" <<\EOF (r6)


def shell_split(line: str, carry=None):
    """Shell tokenizer (review r3 R3-C, r4 F-B). Returns (code, nostr, comment, seps, ariths, frames, carry_out):
    code     the line up to a `#` comment that starts at depth 0 (line start or after blank / `;`);
    nostr    code with the same length, single-quoted text blanked, double-quoted PLAIN text blanked, and the live
             expansions inside double quotes kept ($name, ${ }, $( ), $(( )), backticks);
    seps     (start, end, frame) of every statement separator (`&&` `||` `|&` `;` `&` `|`) of a statement list: the
             top level (frame 0) or the body of a $( ), backticks, ( ) group or <( ) process substitution; never inside
             a quote, $(( )), (( )) or ${ }. An `&` or `|` that belongs to a redirection (`2>&1`, `&>f`, `<&0`,
             `>|f`) is not a separator;
    ariths   (start, end) of every $(( )) / (( )) body (an arithmetic body uses a variable by its bare name);
    frames   [start, end, parent] of every statement list, frames[0] being the whole line;
    carry_out the frames still open at the end of the line (a tuple, innermost last), or None.
    `carry` is the previous line's carry_out: the line starts inside those quotes and frames, so the closing line of a
    multi-line string or of a multi-line $( ) / ( ) is read correctly (review r4 F-B). A frame carried in from an earlier
    line starts at column 0 of this line: statements and derivations are still credited within one line only.
    Never raises."""
    stack: list[str] = list(carry or ())   # frames: sq dq ansi cmd bt arith brace paren aparen
    fstack: list[int] = [0]    # open statement lists, innermost last
    frames: list[list[int]] = [[0, len(line), -1]]
    arith_open: list[int] = []
    out: list[str] = []
    seps: list[tuple[int, int, int]] = []
    ariths: list[tuple[int, int]] = []
    i, n = 0, len(line)
    for fr in stack:   # frames carried in from the previous line
        if fr in STMT_FRAMES:
            frames.append([0, n, fstack[-1]]); fstack.append(len(frames) - 1)
        elif fr == "arith":
            arith_open.append(0)

    def push(frame: str, text: str) -> None:
        nonlocal i
        if frame == "paren" and "arith" in stack:
            frame = "aparen"   # a ( ) inside arithmetic is grouping, not a statement list
        stack.append(frame); out.append(text); i += len(text)
        if frame == "arith":
            arith_open.append(i)
        if frame in STMT_FRAMES:
            frames.append([i, n, fstack[-1]]); fstack.append(len(frames) - 1)

    def pop() -> None:
        if stack.pop() in STMT_FRAMES:
            frames[fstack.pop()][1] = i

    while i < n:
        ch = line[i]
        top = stack[-1] if stack else None
        if top == "sq":
            if ch == "'":
                stack.pop(); out.append(ch)
            else:
                out.append(" ")
            i += 1; continue
        if top == "ansi":   # $'...': a backslash escapes, the text is blanked like '...'
            if ch == "\\" and i + 1 < n:
                out.append("  "); i += 2; continue
            if ch == "'":
                stack.pop()
            out.append(ch if ch == "'" else " "); i += 1; continue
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
        if ch == "#" and (not stack or top in STMT_FRAMES) and (i == 0 or line[i - 1] in " \t;"):
            ariths.extend((a, i) for a in arith_open)
            frames[0][1] = i
            return line[:i], "".join(out), line[i:], seps, ariths, frames, (tuple(stack) or None)
        if line.startswith("$'", i):
            push("ansi", "$'"); continue
        if ch == "'":
            push("sq", ch); continue
        if ch == '"':
            push("dq", ch); continue
        if ch == "`":
            if top == "bt":
                pop(); out.append(ch); i += 1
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
            elif top in ("cmd", "paren", "aparen"):
                pop()
            out.append(ch); i += 1; continue
        if ch == "}" and top == "brace":
            stack.pop(); out.append(ch); i += 1; continue
        if not stack or top in STMT_FRAMES:   # a statement list: the top level or the body of $( ) ` ` ( ) <( )
            sep = next((s for s in SHELL_SEPS if line.startswith(s, i)), None)
            redirect = sep in ("&", "|") and ((i > 0 and line[i - 1] in "<>") or (sep == "&" and line.startswith(">", i + 1)))
            if sep and not redirect:
                seps.append((i, i + len(sep), fstack[-1])); out.append(sep); i += len(sep); continue
        out.append(ch); i += 1
    ariths.extend((a, n) for a in arith_open)
    return line, "".join(out), "", seps, ariths, frames, (tuple(stack[-16:]) or None)


def uses_var(seg: str, v: str, base: int, ariths, frames=None) -> bool:
    """review r3 R3-C: a shell variable counts as USED only as `$v` / `${v...}`, or by its bare name inside an
    arithmetic body ($(( )) / (( ))). A name inside an option word (`make -x`) or plain text is not a use, and neither
    is a word of a command nested in the arithmetic (`$(( $(echo v) / 2 ))`, review r6)."""
    if re.search(r"\$(?:\{[#!]?)?" + re.escape(v) + r"(?!\w)", seg):
        return True
    for mm in re.finditer(r"(?<![\w$])" + re.escape(v) + r"(?!\w)", seg):
        p = base + mm.start()
        for a0, a1 in ariths:
            if a0 <= p < a1 and not any(k > 0 and a0 <= h0 <= p < h1 for k, (h0, h1, _q) in enumerate(frames or ())):
                return True
    return False


def _stmt_bounds(nostr: str, seps, frames, f: int):
    """(start, end) of every statement of statement list `f`."""
    f0, f1 = frames[f][0], frames[f][1]
    bounds, start = [], f0
    for s0, s1, sf in seps:
        if sf == f:
            bounds.append((start, s0)); start = s1
    bounds.append((start, f1))
    return bounds


def _assigned_here(nostr: str, b0: int, b1: int, frames, f: int):
    """Names an assignment of statement (b0, b1) of list `f` sets in THIS shell: the bodies of nested $( ) ( ) and
    backticks are blanked first, since an assignment there lives in a subshell (review r4 RV-S7)."""
    seg = list(nostr[b0:b1])
    for k, (h0, h1, _p) in enumerate(frames):
        if k != f and k > 0 and b0 <= h0 and h1 <= b1:
            seg[h0 - b0:h1 - b0] = " " * (h1 - h0)
    return ASSIGNED.findall("".join(seg))


def derived_near(nostr: str, m, seps=None, ariths=(), frames=None) -> bool:
    """True when a derivation token sits in the SAME statement as the matched literal, or that statement uses a
    variable an EARLIER statement assigned from a derivation (`n=$(nproc); J=$((n / 2))`). A token anywhere else on
    the line does not launder the literal (review r2 F-C: a time-out literal followed by `; nproc >/dev/null` stays a
    literal). Shell lines pass `seps`/`ariths`/`frames` from shell_split; the statement is the one of the innermost
    statement list ($( ), ( ), backticks, <( ) or the top level) that holds the literal (review r4 F-B: `( n=$(nproc);
    timeout N make )` is a literal), and also the one where the match starts when that is an ENCLOSING list
    (`JOBS=$( { nproc || echo N; } )` stays derived); the earlier statements are those of that list and of every
    enclosing list before it; a variable counts as used only as $v / ${v} / bare in arithmetic (review r3 R3-C). Python / C-like lines
    pass seps=None and keep the lexical split at `;` `&&` `||` `|` with a bare-name variable use."""
    shell = seps is not None
    nums = list(LIT_IN_MATCH.finditer(m.group(0)))
    if not nums:   # a number-free shape holds no literal: the whole line decides, as before
        return derived_in(nostr, 0, ariths, shell, frames)
    pos = m.start() + nums[-1].start()
    if pos >= len(nostr):
        return False   # the literal sits in the comment part: no code derives it
    if not shell:
        seps = [(sep.start(), sep.end(), 0) for sep in STMT_SEP.finditer(nostr)]
    if not frames:
        frames = [[0, len(nostr), -1]]
    f_pos, f_start = _frame_at(frames, pos), _frame_at(frames, min(m.start(), len(nostr) - 1))
    if _derived_at(nostr, pos, f_pos, seps, frames, ariths, shell):
        return True
    # the match starts in an ENCLOSING list (`JOBS=$( { nproc || echo 4; } )`): that statement holds the literal too
    return f_start != f_pos and _derived_at(nostr, m.start(), f_start, seps, frames, ariths, shell)


def _frame_at(frames, p: int) -> int:
    """The innermost statement list that holds position p (frame 0 is the whole line)."""
    return max((k for k, (h0, h1, _q) in enumerate(frames) if h0 <= p < h1 or k == 0), key=lambda k: frames[k][0])


def _derived_at(nostr: str, anchor: int, f: int, seps, frames, ariths, shell: bool) -> bool:
    bounds = _stmt_bounds(nostr, seps, frames, f)
    b0, b1 = next(((x0, x1) for x0, x1 in bounds if x0 <= anchor < x1), bounds[-1])
    seg = nostr[b0:b1]
    if derived_in(seg, b0, ariths, shell, frames):
        return True
    derived_vars = set()
    g, lim = f, b0
    while g >= 0:
        for x0, x1 in _stmt_bounds(nostr, seps, frames, g):
            if x1 <= lim and derived_in(nostr[x0:x1], x0, ariths, shell, frames):   # only statements BEFORE (review r4 RV-S2)
                derived_vars.update(_assigned_here(nostr, x0, x1, frames, g))
        parent = frames[g][2]
        if parent >= 0:
            lim = next((x0 for x0, x1 in _stmt_bounds(nostr, seps, frames, parent) if x0 <= frames[g][0] <= x1), frames[g][0])
        g = parent
    if shell:
        return any(uses_var(seg, v, b0, ariths, frames) for v in derived_vars)
    return any(re.search(r"(?<![\w])" + re.escape(v) + r"(?!\w)", seg) for v in derived_vars)


# review r9 C (structural): a literal FALLBACK after a measurement. `$(measure || echo N)`, `measure() or N`,
# `psutil... if psutil else N`, `nproc || echo N` put a fixed number in place of the measurement exactly when the host
# cannot be measured, so the number is a literal -- never "derived" and never "override", and it is found whether or not
# any KINDS / GRAMMAR shape sees the line (kind "fallback" when none does). A rule fires only after a MEASUREMENT: a
# capacity call / command / path on the same statement, or a name this file assigned from one (file-scoped, lexical).
# NOT seen (disclosed, see docs/host_limits/README.md): a `case` default arm, a multi-line `if ... else` in shell or
# C-like code, an awk / END{} default inside the measuring program, a default assigned BEFORE the measurement and kept
# when it fails (`n=4; n=$(nproc || true)` / `n=${m:-$n}`), a fallback through a helper's parameter, `case`/`match` in
# Python, a measured name handed to another file, and Go `if err != nil { n = 4 }`.
FALLBACK_RULES = ("sh-or-out", "sh-or-assign", "sh-empty-assign", "sh-else", "sh-param", "expr-or", "py-or",
                  "py-ifexp", "py-except", "py-if-none", "c-or", "c-ternary")
_FDISABLED: set = set()   # self-test only: rules switched off to prove each positive needle needs its own
# host-limit: constant classifier regex text, not a limit
MEASURE = re.compile(
    r"/proc/|/sys/fs/cgroup|(?<![\w.-])(?:nproc|getconf|df|free|sysctl|lscpu|ulimit)(?![\w=.-])|(?<![\w-])hc_\w+"
    r"|(?<![\w.])psutil\b|(?<![\w])(?:cpu_count|sched_getaffinity|sysconf|getrlimit|statvfs|disk_usage|getloadavg)\s*\("   # host-limit: constant classifier regex text, not a limit
    r"|(?<![\w])\w*(?:measure|derive)\w*\s*\(|\$\(\s*\w*(?:measure|derive)\w*"
    r"|(?<![\w.])(?:os\.(?:cpus|totalmem|freemem|availableParallelism)|runtime\.NumCPU)\s*\(")
_NUM = r"(?P<n>\d+(?:\.\d+)?)"
_Q_ = r"[\"']?(?:\$\(\(\s*)?"
# host-limit: constant classifier regex text, not a limit
SH_FALLBACKS = [
    ("sh-or-out", re.compile(r"\|\|\s*(?:\{\s*)?(?:command\s+)?(?:echo|printf)(?:\s+-\w+)*(?:\s+(['\"])%[sd](?:\\n)?\1)?\s+" + _Q_ + _NUM)),
    ("sh-or-assign", re.compile(r"\|\|\s*(?:\{\s*)?(?:(?:local|export|declare|readonly)\s+)?[A-Za-z_]\w*=" + _Q_ + _NUM)),
    ("sh-empty-assign", re.compile(r"-z\s+[\"']?\$\{?\w+\}?[\"']?\s*\]\]?\s*&&\s*(?:\{\s*)?[A-Za-z_]\w*=" + _Q_ + _NUM)),
    ("sh-else", re.compile(r"(?<![\w-])else\s+(?:(?:echo|printf)\s+|[A-Za-z_]\w*=)" + _Q_ + _NUM)),
    ("expr-or", re.compile(r"\)\s+(?:or|else)\s+" + _NUM)),
]
SH_CLAMP = re.compile(r"\s-(?:ge|le|gt|lt|eq|ne)\s+[\"']?[\w${}]+[\"']?\s*\]\]?\s*$")   # host-limit: constant classifier regex text, not a limit
SH_STATUS = re.compile(r"\|\|\s*(?:\{\s*)?(?:rc|bad|ok|fail\w*|err\w*|status|stale|found)=[01](?![\d.])")
_PY_MEASURE_NAME = re.compile(r"^(?:n?cpus?|ncpu\w*|nproc|cores|(?:mem_)?(?:avail|total)_(?:kb|mb|mib|bytes))$")
SH_PARAM = re.compile(r"\$\{(?P<v>[A-Za-z_]\w*):?[-=][\"']?" + _NUM)
C_FALLBACKS = [   # host-limit: constant classifier regex text, not a limit
    ("c-or", re.compile(r"(?:\|\||\?\?)\s*" + _NUM)),
    ("c-ternary", re.compile(r"\?[^?]*?\s:\s*" + _NUM)),
]
_SH_ASSIGN = re.compile(r"(?<![\w$-])([A-Za-z_]\w*)\+?=(?![=~])")
_PY_MEASURE_CALL = re.compile(
    r"(?:^|\.)(?:cpu_count|sched_getaffinity|sysconf|getrlimit|statvfs|disk_usage|getloadavg|virtual_memory|cpus|totalmem|freemem)$"   # host-limit: constant classifier regex text, not a limit
    r"|measure|derive|meminfo|cgroup|nproc|loadavg|mem_(?:avail|total)|^psutil\.")   # host-limit: constant classifier regex text, not a limit


def _measured_name_used(text: str, names) -> bool:
    return any(re.search(r"\$\{?" + re.escape(v) + r"(?!\w)|\(\([^)]*(?<![\w$])" + re.escape(v) + r"(?!\w)", text) for v in names)


def _sh_spans(lines):
    """line number -> [(start, end, rule)] of the fallback literals of a shell (or other line-based) file."""
    codes = []
    for i, code, _c in lines:
        codes.append((i, code))
    measured: set = set()
    for _round in (1, 2):   # twice: a name assigned from a measured name (`half=$((kb / 2))`)
        for _i, code in codes:
            for m in _SH_ASSIGN.finditer(code):
                rhs = code[m.end():].split(";")[0]
                if rhs.startswith(("$(", '"$(', "`", '"`', "$((", '"$((', "$", '"$')) and (MEASURE.search(rhs) or _measured_name_used(rhs, measured)):
                    measured.add(m.group(1))
    out: dict = {}
    chain = ""   # the earlier physical lines of this statement (trailing `\`, `|`, `&&`, `||`)
    for i, code in codes:
        for rule, rx in SH_FALLBACKS:
            for m in rx.finditer(code):
                before = chain + code[:m.start()]
                if rule == "sh-empty-assign":   # the tested name IS the evidence
                    before = chain + code[:m.end()]
                if rule.startswith("sh-or") and (SH_CLAMP.search(before) or SH_STATUS.match(code[m.start():])):
                    continue   # a numeric clamp (`[ "$n" -ge 1 ] || n=1`) or an exit-status flag is not a fallback
                if MEASURE.search(before) or _measured_name_used(before, measured):
                    out.setdefault(i, []).append((m.start("n"), m.end("n"), rule))
        for m in SH_PARAM.finditer(code):
            if m.group("v") in measured:
                out.setdefault(i, []).append((m.start("n"), m.end("n"), "sh-param"))
        t = code.rstrip()
        chain = (chain + t.rstrip("\\") + " ") if t.endswith(("\\", "|", "&&")) else ""
    return out


def _c_spans(lines):
    out: dict = {}
    for i, code, _c in lines:
        for rule, rx in C_FALLBACKS:
            for m in rx.finditer(code):
                if MEASURE.search(code[:m.start("n")]):
                    out.setdefault(i, []).append((m.start("n"), m.end("n"), rule))
    return out


def _dotted(node) -> str:
    parts = []
    while isinstance(node, ast.Attribute):
        parts.append(node.attr); node = node.value
    if isinstance(node, ast.Name):
        parts.append(node.id)
    elif isinstance(node, ast.Call):
        parts.append(_dotted(node.func))
    return ".".join(reversed(parts))


def _py_measures(node, names) -> bool:
    for n in ast.walk(node):
        if isinstance(n, ast.Call) and _PY_MEASURE_CALL.search(_dotted(n.func)):
            return True
        if isinstance(n, ast.Constant) and isinstance(n.value, str) and n.value.startswith(("/proc/", "/sys/fs/cgroup")):
            return True
        if isinstance(n, ast.Name) and (n.id in names or n.id == "psutil" or _PY_MEASURE_NAME.match(n.id)):
            return True
    return False


def _py_const(node) -> bool:
    """A number or arithmetic on numbers only (`8 * 1024**3`); booleans are not numbers."""
    if isinstance(node, ast.Constant):
        return type(node.value) in (int, float)
    if isinstance(node, ast.BinOp):
        return _py_const(node.left) and _py_const(node.right)
    if isinstance(node, ast.UnaryOp):
        return _py_const(node.operand)
    return False


def _py_spans(src: list, gaps, path: str):
    try:
        tree = ast.parse("\n".join(src) + "\n")
    except (SyntaxError, ValueError):
        if gaps is not None:
            gaps.append(f"GAP\tunparsed\t{path}\tnot valid Python: the fallback rules did not run")
        return {}
    measured: set = set()
    for _round in (1, 2):
        for n in ast.walk(tree):
            if isinstance(n, (ast.Assign, ast.AnnAssign, ast.NamedExpr)) and n.value is not None and _py_measures(n.value, measured):
                for t in (n.targets if isinstance(n, ast.Assign) else [n.target]):
                    measured.update(x.id for x in ast.walk(t) if isinstance(x, ast.Name))
    out: dict = {}

    def add(node, rule):
        raw = src[node.lineno - 1].encode()
        a = len(raw[:node.col_offset].decode("utf-8", "replace"))
        end = node.end_col_offset if node.end_lineno == node.lineno else len(raw)
        out.setdefault(node.lineno, []).append((a, len(raw[:end].decode("utf-8", "replace")), rule))

    def add_stmts(body, rule, names, returns):
        """The constants of `body` that SUBSTITUTE a measurement: assigned to one of `names`, or (when `returns`)
        returned where the measuring code returns the measured value. An exit code or a status is neither."""
        for st in body:
            for n in ast.walk(st):
                value = None
                if isinstance(n, (ast.Assign, ast.AnnAssign)) and n.value is not None:
                    tg = n.targets if isinstance(n, ast.Assign) else [n.target]
                    if any(isinstance(x, ast.Name) and x.id in names for t in tg for x in ast.walk(t)):
                        value = n.value
                elif isinstance(n, ast.Return) and returns:
                    value = n.value
                if value is not None:
                    for v in (value.elts if isinstance(value, ast.Tuple) else [value]):
                        if _py_const(v):
                            add(v, rule)

    for n in ast.walk(tree):
        if isinstance(n, ast.BoolOp) and isinstance(n.op, ast.Or):
            for k, v in enumerate(n.values[1:], 1):
                if _py_const(v) and any(_py_measures(x, measured) for x in n.values[:k]):
                    add(v, "py-or")
        elif isinstance(n, ast.IfExp):
            for c, other in ((n.body, n.orelse), (n.orelse, n.body)):
                if _py_const(c) and not _py_const(other) and _py_measures(other, measured):
                    add(c, "py-ifexp")
        elif isinstance(n, ast.Try):
            inner = [x for st in n.body for x in ast.walk(st)]
            names = {x.id for a in inner if isinstance(a, (ast.Assign, ast.AnnAssign, ast.NamedExpr)) and a.value is not None
                     and _py_measures(a.value, measured) for t in (a.targets if isinstance(a, ast.Assign) else [a.target])
                     for x in ast.walk(t) if isinstance(x, ast.Name)}
            returns = any(isinstance(a, ast.Return) and a.value is not None and _py_measures(a.value, measured) for a in inner)
            for h in n.handlers:
                add_stmts(h.body, "py-except", names, returns)
        elif isinstance(n, ast.If):
            t = n.test
            empty = (isinstance(t, ast.UnaryOp) and isinstance(t.op, ast.Not) and isinstance(t.operand, ast.Name) and t.operand.id in measured) or (
                isinstance(t, ast.Compare) and isinstance(t.left, ast.Name) and t.left.id in measured
                and isinstance(t.ops[0], (ast.Is, ast.Eq)) and isinstance(t.comparators[0], ast.Constant) and t.comparators[0].value is None)
            if empty:
                tested = t.operand if isinstance(t, ast.UnaryOp) else t.left
                add_stmts(n.body, "py-if-none", {tested.id}, True)
    return out


def fallback_spans(path: str, lines: list, gaps: list | None = None) -> dict:
    """line number -> [(start column, end column, rule)] of every literal fallback of the file."""
    text = [raw.rstrip("\n") for raw in lines]
    lang = lang_of(path, text[0] if text else "")
    if lang == "py":
        spans = _py_spans(text, gaps, path)
    else:
        coded = []
        for i, raw in enumerate(text, 1):
            line = raw[:LINE_CAP]
            if lang == "c":
                code, _n, comment = split_code(line, lang)
                if line.strip().startswith(("*", "/*")):
                    code = ""
            else:
                code, _n, comment = shell_split(line, None)[:3]
            coded.append((i, code, comment))
        spans = _c_spans(coded) if lang == "c" else _sh_spans(coded)
    return {ln: [sp for sp in v if sp[2] not in _FDISABLED] for ln, v in spans.items()}


def annotation(comment: str):
    a = ANNOT.search(comment) if comment else None
    if not a:
        return None
    reason = (a.group(2) or "").strip()
    return a if len(reason.split()) >= 2 else None


DIRS = ("scripts/", "tests/", "progressive/", "actions/", "plugins/", "mcp/", "upstreams/", "skills/", "templates/",
        ".specify/scripts/", ".pi/extensions/", "assets/")   # review r8 F9: the tooling trees outside scripts/ that run on a host (spec-kit scripts, pi extensions, asset generators)
# NOT in the corpus, on purpose: docs/ (evidence, analysis and mission scripts run once by an author, never as tooling), submodules/
# (a pinned dependency's own code is the dependency's), and everything that is not code or unit text.
EXTS = (".sh", ".bash", ".py", ".js", ".mjs", ".ts", ".go", ".yaml", ".yml", ".service", ".timer", ".toml")
CONTROL = "host-limit-control-needle"


def git_env() -> dict:
    """The caller's environment without any GIT_* variable (GIT_DIR, GIT_INDEX_FILE, GIT_CONFIG_PARAMETERS, ...): the
    scanner reads the repository at --root and nothing a caller exported may redirect it (review r6 G-3)."""
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}


def in_corpus(p: str) -> bool:
    """True when the git-tracked path p is scanned (one rule for tracked_files and the selftest)."""
    if not p or p.startswith("submodules/"):
        return False
    top = "/" not in p
    if (p.startswith(DIRS) or top) and p.endswith(EXTS):
        return True
    return p.startswith(DIRS) and "." not in os.path.basename(p)


def tracked_files(root: str) -> list[str]:
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], capture_output=True, check=False, env=git_env())
    if out.returncode != 0:
        return []
    files = [p for p in out.stdout.decode("utf-8", "replace").split("\0") if in_corpus(p)]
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
    lang = lang_of(path, lines[0] if lines else "")   # review r6 S-7: an extension-less file by its shebang
    c_like = lang == "c"
    shellish = lang in ("sh", "other")
    # quote state carries across lines only in real shell files (review r4 F-B); YAML / TOML / units never carry
    carries = lang == "sh"
    carry = None               # the frames the previous line ended inside
    saved = None               # the carry of the line that opened a heredoc, restored after its body
    heredocs: list[tuple[str, bool]] = []   # pending heredoc delimiters (word, strip leading tabs)
    kinds = KINDS + [(k, rx) for n, k, rx in GRAMMAR_ALTS if n not in _GDISABLED]   # review r7 N5: KINDS first
    fallbacks = fallback_spans(path, lines, gaps)   # review r9 C
    for i, raw in enumerate(lines, 1):
        full = raw.rstrip("\n")
        body = bool(heredocs)
        if body:   # a heredoc body is data: it never opens or carries a quote (review r4 F-B)
            word, tabs = heredocs[0]
            if (full.lstrip("\t") if tabs else full) == word:
                heredocs.pop(0)
            carry = None if heredocs else saved
        if len(full) > LINE_CAP and gaps is not None:
            gaps.append(f"GAP\ttruncated\t{path}:{i}\t{len(full)} chars, scanned to column {LINE_CAP}")
        line = full[:LINE_CAP]  # a line over the cap is a GAP and the gate FAILs on it (review r1 F8)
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
        seps, ariths, frames = None, (), None
        if block_line:
            code, nostr, comment = "", "", line
        elif shellish:
            code, nostr, comment, seps, ariths, frames, carry_out = shell_split(line, carry if carries else None)
            carry = carry_out if carries else None
            if carries and not body:
                for hm in HEREDOC.finditer(code):
                    if nostr[hm.start()] == "<" and not any(a0 <= hm.start() < a1 for a0, a1 in ariths):
                        heredocs.append((hm.group(2), code[hm.start():hm.start() + 3] == "<<-"))
                if heredocs:
                    saved, carry = carry, None
        else:
            code, nostr, comment = split_code(line, lang)
        pure_comment = not code.strip()
        is_comment = pure_comment or (lang == "py" and s.startswith(('"""', "'''")))
        seen = set()   # every match is reported once (review r4 F-B); the first kind wins a number it shares
        for kind, rx in kinds:
            for m in rx.finditer(line):
                nums = list(LIT_IN_MATCH.finditer(m.group(0)))
                lit = m.start() + nums[-1].start() if nums else m.start()
                dk = ("n", lit) if nums else ("k", kind)
                if dk in seen:
                    continue
                seen.add(dk)
                # annotation: only in a real comment of THIS line, or in a pure-comment line directly above
                ann = annotation(comment) or annotation(prev_comment)
                if ann:
                    cls = "annotated:" + ann.group(1).lower()
                elif any(a <= lit < b for a, b, _r in fallbacks.get(i, ())):
                    cls = "literal"   # review r9 C: a fallback after a measurement is never derived or override
                elif derived_near(nostr, m, seps, ariths, frames):
                    cls = "derived"
                elif literal_in_override(code, m):
                    cls = "override"
                else:
                    cls = "literal"
                yield {
                    "path": path, "line": i, "kind": kind, "class": cls, "col": lit,   # col: in-memory only, not in the TSV
                    # review r6 S-5: a literal whose number sits in the trailing comment is comment text, not code
                    "comment": "comment" if (is_comment or lit >= len(code)) else "code",
                    "direction": direction(kind, line),
                    "value": m.group(0)[:60], "text": norm(line),
                }
        for a, b, _rule in fallbacks.get(i, ()):   # review r9 C: a fallback number no kind shape saw
            if any(d[0] == "n" and a <= d[1] < b for d in seen) or a >= len(line):
                continue
            seen.add(("n", a))
            ann = annotation(comment) or annotation(prev_comment)
            yield {
                "path": path, "line": i, "kind": "fallback",
                "class": "annotated:" + ann.group(1).lower() if ann else "literal", "col": a,
                "comment": "code", "direction": "both", "value": line[a:b][:60], "text": norm(line),
            }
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
    # review r1 F4: the annotation class set is CLOSED; an invented class is no exemption (RV-S2 adds `reviewed` to ANNOT)
    ('timeout 4321 curl x  # host-limit: reviewed looks fine', "timeout", "literal"),  # host-limit: test-fixture F4 invented class reviewed
    ('timeout 4321 curl x  # host-limit: approved looks fine', "timeout", "literal"),  # host-limit: test-fixture F4 invented class approved
    ('timeout 4321 curl x  # host-limit: Constant looks fine', "timeout", "literal"),  # host-limit: test-fixture F4 class is case sensitive
    ('timeout 4321 curl x  # host-limit: constant-ish looks fine', "timeout", "literal"),  # host-limit: test-fixture F4 class must be exact
    # review r1 F8: a literal after column 600 is seen (the old scan cut every line at column 600 and passed it)
    ("echo " + "x" * 700 + "; timeout 4321 curl x", "timeout", "literal"),  # host-limit: test-fixture F8 literal after column 600
    ("echo " + "x" * 19900 + "; timeout 4321 curl x", "timeout", "literal"),  # host-limit: test-fixture F8 literal near the cap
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
    ('JOBS=$( { nproc || echo 4; } )', "parallelism", "literal"),  # host-limit: test-fixture r3 R3-C || and ; inside $( ) do not split
    ('make -j 4 2>&1 "$(nproc)"', "parallelism", "derived"),  # host-limit: test-fixture r3 R3-C a redirection & is not a separator
    ('n=$(nproc); JOBS="${n}"; make -j 2', "parallelism", "literal"),  # host-limit: test-fixture r3 R3-C a later unrelated literal stays literal
    # review r4 F-B: single-quoted text is never code, a variable assigned LATER never derives, and a statement inside
    # ( ), $( ), backticks or <( ) is split at its own separators (the statement that holds the literal decides)
    ("timeout 9999 make 'nproc is not called here'", "timeout", "literal"),  # host-limit: test-fixture bypass r4 RV-S1 token in single quotes
    ("make -j 64 --label 'cpu.max'", "parallelism", "literal"),  # host-limit: test-fixture bypass r4 RV-S1 token in single quotes
    ('JOBS=$((n / 2)); n=$(nproc)', "parallelism", "literal"),  # host-limit: test-fixture bypass r4 RV-S2 variable assigned in a LATER statement
    ('( n=$(nproc); timeout 9999 make )', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B statement inside a ( ) group
    ('x=$( n=$(nproc); timeout 9999 make )', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B statement inside $( )
    ('x=`n=$(nproc); timeout 9999 make`', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B statement inside backticks
    ('diff <(n=$(nproc); timeout 9999 make) y', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B statement inside <( )
    ('( n=$(nproc) ); timeout 9999 make $n', "timeout", "literal"),  # host-limit: test-fixture bypass r4 RV-S7 a ( ) subshell assignment does not escape
    ('n=$(nproc); ( JOBS=$((n / 2)) )', "parallelism", "derived"),  # host-limit: test-fixture r4 F-B a variable of an enclosing statement list derives
    ('x=$( n=$(nproc); JOBS=$((n / 2)) )', "parallelism", "derived"),  # host-limit: test-fixture r4 F-B an earlier statement of the same $( ) derives
    ('timeout 9999 make ${x//;/ } $(nproc)', "timeout", "derived"),  # host-limit: test-fixture r5 a ; inside ${ } does not split the statement
    # review r6: a redirection is never a separator, `${X:+N}` / `${X+N}` is not an override, the annotation class is exact
    ('make -j 4 &>log "$(nproc)"', "parallelism", "derived"),  # host-limit: test-fixture r6 S-13 &> is a redirection
    ('make -j 4 >|log "$(nproc)"', "parallelism", "derived"),  # host-limit: test-fixture r6 S-13 >| is a redirection
    ('JOBS=${X:+30}', "parallelism", "literal"),  # host-limit: test-fixture r6 S-11 alternate value is not a default
    ('JOBS=${X+30}', "parallelism", "literal"),  # host-limit: test-fixture r6 S-11 alternate value is not a default
    ('JOBS=${X-30}', "parallelism", "override"),  # host-limit: test-fixture r6 S-11 control: a real default
    ('sleep 5  # host-limit: constants protocol backoff', "sleep", "literal"),  # host-limit: test-fixture r6 class outside the closed set
    ('sleep 5  # host-limit: test-fixture-ish protocol backoff', "sleep", "literal"),  # host-limit: test-fixture r6 class outside the closed set
    ('sleep 5  # host-limit: Constant protocol backoff', "sleep", "literal"),  # host-limit: test-fixture r6 the class is case-sensitive
    ('sleep 5  # host-limit: test-fixture protocol backoff', "sleep", "annotated:test-fixture"),  # host-limit: test-fixture r6 control
    ('ulimit -u 4096', "threads", "literal"),  # host-limit: test-fixture r6 S-18 setting the limit is not reading it
    ('timeout --signal=TERM --preserve-status 5s make', "timeout", "literal"),  # host-limit: test-fixture r7 N5 long options, unit
    ('timeout -v 0.5s make', "timeout", "literal"),  # host-limit: test-fixture r7 N5 an option without argument, a fraction
    ('timeout --signal TERM 2d make', "timeout", "literal"),  # host-limit: test-fixture r7 N5 a separate option argument, days
    ('timeout -k5 30 make', "timeout", "literal"),  # host-limit: test-fixture r7 N5 an attached short-option argument
]
NEEDLE_MULTI = [  # (line, kind, class): SOME hit of the line must have this kind and class (review r4 F-B: every match is reported)
    ('MEM_PCT=$(( total_kb * 60 / 100 )); timeout 9999 make', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B second kind on the line
    ('timeout 30 a "$(nproc)"; timeout 9999 b', "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B second match of the same kind
]
NEEDLE_LINES = [  # (lines, line number, kind, class): quote state carries across lines in shell files (review r4 F-B)
    (['x="first part', 'nproc"; timeout 9999 make'], 2, "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B closing line of a "string"
    (["x='first part", "nproc' ; timeout 9999 make"], 2, "timeout", "literal"),  # host-limit: test-fixture bypass r4 F-B closing line of a 'string'
    (['x="a', 'b"; JOBS=$(( $(nproc) / 2 ))'], 2, "parallelism", "derived"),  # host-limit: test-fixture r4 F-B code after the closing quote is code
    (["cat <<EOF", "it's text", "EOF", "timeout 9999 make $(nproc)"], 4, "timeout", "derived"),  # host-limit: test-fixture r4 F-B a heredoc body does not carry quotes
    (["cat <<EOF", "x", "EOF", 'x="first part', 'nproc"; timeout 9999 make'], 5, "timeout", "literal"),  # host-limit: test-fixture bypass r5 quotes carry again after a heredoc ends
    (["cat <<'EOF'", 'a " quote', "EOF", "timeout 9999 make"], 4, "timeout", "literal"),  # host-limit: test-fixture r4 F-B quoted heredoc delimiter
    (['out="$(cmd \\', '  --x)"; JOBS=$(( $(nproc) / 2 ))'], 2, "parallelism", "derived"),  # host-limit: test-fixture r4 F-B closing line of a multi-line "$( )"
    (['(', '  # timeout 30 in prose', ')'], 2, "timeout", "comment"),  # host-limit: test-fixture r4 F-B a comment inside a multi-line ( )
    (['x="$(cat <<EOF', "it's", 'EOF', ')"; JOBS=$(( $(nproc) / 2 ))'], 4, "parallelism", "derived"),  # host-limit: test-fixture r4 F-B a heredoc inside "$( )"
]
NEEDLE_PY = [  # Python lines keep the lexical statement split (STMT_SEP) and the bare-name variable use
    ('n = os.cpu_count(); time.sleep(30)', "sleep", "literal"),  # host-limit: test-fixture derivation in another Python statement
]
# review r6 (S-3 class): every derivation alternative has needles in BOTH directions. A "derived" needle must also turn
# "literal" with its own alternative switched off (the alternative is load-bearing, not masked by another one).
DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below
    ("nproc-cmd", "n.sh", 'JOBS=$(( $(nproc) / 2 ))', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("nproc-cmd", "n.sh", 'JOBS=$(( $(echo nproc) / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 not a command word
    ("nproc-cmd", "n.sh", 'JOBS=$(( $(bash nprocs_check.sh) / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("nproc-cmd", "n.sh", 'JOBS=$(( RLIMIT_NPROC / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 case and word boundary
    ("getconf-cmd", "n.sh", 'JOBS=$(( $(getconf _NPROCESSORS_ONLN) / 2 ))', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("getconf-cmd", "n.sh", 'JOBS=$(( $(mygetconf _NPROCESSORS_ONLN) / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("ulimit-u-read", "n.sh", 'JOBS=$(( $(ulimit -u) / 64 ))', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("ulimit-u-read", "n.sh", 'ulimit -u 4096', "threads", "literal"),  # host-limit: test-fixture r6 S-18 a set is not a read
    ("ulimit-u-read", "n.sh", 'JOBS=$(( $(xulimit -u) / 64 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("df-cmd", "n.sh", 'JOBS=$(( $(df -P . | wc -l) / 2 ))', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("df-cmd", "n.sh", 'JOBS=$(( $(pdf -o x | wc -l) / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("df-cmd", "n.sh", 'JOBS=$(( $(du -sk . | wc -l) / 2 ))', "parallelism", "literal"),  # host-limit: test-fixture r8 S-own7 du is not a capacity measurement
    ("cpu-count-call", "n.py", 'JOBS = os.cpu_count() // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("cpu-count-call", "n.py", 'JOBS = my_cpu_count // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("cpu-count-call", "n.py", 'JOBS = cpu_count_cache // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 not a call
    ("sched-getaffinity-call", "n.py", 'JOBS = len(os.sched_getaffinity(0)) // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("sched-getaffinity-call", "n.py", 'JOBS = len(my_sched_getaffinity_list) // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 not a call
    ("sysconf-call", "n.py", 'JOBS = os.sysconf("SC_NPROCESSORS_ONLN") // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("sysconf-call", "n.py", 'JOBS = len(sysconfig_backup) // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("getrlimit-call", "n.py", 'JOBS = r.getrlimit(r.RLIMIT_NPROC)[0] // 64', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("getrlimit-call", "n.py", 'JOBS = RLIMIT_NPROC // 64', "parallelism", "literal"),  # host-limit: test-fixture r6 a constant name is not a read
    ("getrlimit-call", "n.py", 'r.setrlimit(r.RLIMIT_NPROC, (4096, 4096))', "threads", "literal"),  # host-limit: test-fixture r6 S-18 a set is not a read
    ("statvfs-call", "n.py", 'JOBS = os.statvfs(p).f_bavail // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("statvfs-call", "n.py", 'JOBS = statvfs_cache // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 not a call
    ("getloadavg-call", "n.py", 'JOBS = int(os.getloadavg()[0]) // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("getloadavg-call", "n.py", 'JOBS = mygetloadavg // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("psutil-call", "n.py", 'JOBS = psutil.virtual_memory().total // 2', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("psutil-call", "n.py", 'JOBS = mypsutil.total // 2', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("js-go-capacity-call", "n.js", 'const JOBS = Math.max(1, os.cpus().length - 2)', "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("js-go-capacity-call", "n.js", 'const JOBS = Math.max(1, myos.cpus - 2)', "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("proc-meminfo", "n.sh", "MEM_PCT=$(( $(awk '/MemTotal/{print $2}' /proc/meminfo) * 60 / 100 ))", "mem-fraction", "derived"),  # host-limit: test-fixture r6 needle text
    ("proc-meminfo", "n.sh", "MEM_PCT=$(( $(wc -l < /proc/meminfo.bak) * 60 / 100 ))", "mem-fraction", "literal"),  # host-limit: test-fixture r6 another file
    ("proc-meminfo", "n.sh", "MEM_PCT=$(( $(grep -c MemTotal f) * 60 / 100 ))", "mem-fraction", "literal"),  # host-limit: test-fixture r6 a field name alone is no read
    ("proc-self-limits", "n.sh", "T=$(grep processes /proc/self/limits); JOBS=$(( T / 64 ))", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("proc-self-limits", "n.sh", "T=$(grep processes /proc/self/limits.txt); JOBS=$(( T / 64 ))", "parallelism", "literal"),  # host-limit: test-fixture r6 another file
    ("proc-pressure", "n.sh", "T=$(cat /proc/pressure/memory); JOBS=$(( T / 2 ))", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("proc-pressure", "n.sh", "T=$(cat /proc/pressure/memory.old); JOBS=$(( T / 2 ))", "parallelism", "literal"),  # host-limit: test-fixture r6 another file
    ("cgroup-limit-file", "n.sh", "T=$(cat $cg/cpu.max); JOBS=$(( T / 2 ))", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("cgroup-limit-file", "n.sh", "T=$(cat $cg/xcpu.max); JOBS=$(( T / 2 ))", "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("cgroup-limit-file", "n.sh", "T=$(cat $cg/memory.max_usage); JOBS=$(( T / 2 ))", "parallelism", "literal"),  # host-limit: test-fixture r6 another file
    ("host-capacity-helper", "n.sh", "JOBS=$(hc_derive_jobs 4)", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("host-capacity-helper", "n.sh", "JOBS=$(my_hc_derive_jobs 4)", "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("host-capacity-helper", "n.sh", "JOBS=$(test_host_capacity 4)", "parallelism", "literal"),  # host-limit: test-fixture r6 part of a word
    ("capacity-var", "n.sh", "JOBS=$(( mem_total_kb / 1048576 ))", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("capacity-var", "n.sh", "JOBS=$(( CG_SAFE_MIN_MEM_AVAIL_KB / 1048576 ))", "parallelism", "literal"),  # host-limit: test-fixture r6 a floor or override is no measurement
    ("capacity-var", "n.sh", "LABEL=total_kb JOBS=8 make", "parallelism", "literal"),  # host-limit: test-fixture r6 a word is not a variable use
    ("capacity-var", "n.py", "JOBS = total_kb // 1048576", "parallelism", "derived"),  # host-limit: test-fixture r6 needle text
    ("capacity-var", "n.py", "JOBS = min_mem_avail_kb // 1048576", "parallelism", "literal"),  # host-limit: test-fixture r6 a floor is no measurement
]
NEEDLE_FILES = [  # (path, lines, line number, kind, field, expected): reset rules, heredocs and languages (review r6)
    ("n.sh", ["# host-limit: constant protocol backoff interval", "timeout 9999 make"], 2, "timeout", "class", "annotated:constant"),  # host-limit: test-fixture r6 S-2 control
    ("n.sh", ["# host-limit: constant protocol backoff interval", "", "timeout 9999 make"], 3, "timeout", "class", "literal"),  # host-limit: test-fixture r6 S-2 a blank line ends the annotation
    ("n.sh", ["# host-limit: constant protocol backoff interval", "true", "timeout 9999 make"], 3, "timeout", "class", "literal"),  # host-limit: test-fixture r6 S-2 a statement ends the annotation
    ("n.sh", ["cat <<EOF", "# host-limit: constant protocol backoff interval", "EOF", "timeout 9999 make"], 4, "timeout", "class", "literal"),  # host-limit: test-fixture r6 S-2 the heredoc end ends it
    ("n.sh", ["cat <<EOF", "", "it's", "EOF", "timeout 9999 make $(nproc)"], 5, "timeout", "class", "derived"),  # host-limit: test-fixture r6 S-2 a blank body line keeps the heredoc
    ("n.sh", ["cat <<EOF", "x", "EOF", 'echo "a', 'nproc"; timeout 9999 make'], 5, "timeout", "class", "literal"),  # host-limit: test-fixture r6 S-2 the heredoc end restores quote carrying
    ("n.sh", ["cat <<-EOF", "x", "\tEOF", 'echo "a', 'nproc"; timeout 9999 make'], 5, "timeout", "class", "literal"),  # host-limit: test-fixture r6 <<- ends at a tab-indented delimiter
    ("n.sh", ["cat <<\\EOF", "it's text", "EOF", "timeout 9999 make $(nproc)"], 4, "timeout", "class", "derived"),  # host-limit: test-fixture r6 S-12 escaped delimiter
    ("scripts/x", ["#!/bin/bash", 'x="first part', 'nproc"; timeout 9999 make'], 3, "timeout", "class", "literal"),  # host-limit: test-fixture r6 S-7 extension-less shell carries quotes
    ("scripts/x", ["#!/usr/bin/env python3", '"""timeout 30 in a docstring"""'], 2, "timeout", "comment", "comment"),  # host-limit: test-fixture r6 S-7 extension-less Python
    ("n.sh", ["sleep 5  # timeout 30 was the old budget"], 1, "timeout", "comment", "comment"),  # host-limit: test-fixture r6 S-5 literal in a trailing comment
    ("n.sh", ["sleep 5  # timeout 30 was the old budget"], 1, "sleep", "comment", "code"),  # host-limit: test-fixture r6 S-5 control: the code literal stays code
]
# review r7 N5: every grammar alternative in both directions. "hit": the scan reports a literal of the alternative's kind
# at the alternative's own number, and does NOT with the alternative switched off (load-bearing). "none": the
# alternative's regex does not match the near-miss text at all.
CORPUS_NEEDLES = [   # (tracked path, in the corpus?) -- host-limit: test-fixture r8 corpus boundary needles
    ("scripts/a.sh", True), ("scripts/tool", True), ("run.sh", True), (".specify/scripts/bash/common.sh", True),
    (".pi/extensions/x.ts", True), ("assets/process_logo.sh", True), ("tests/t.py", True),
    ("docs/qa/x/probe.sh", False), ("docs/mission/v74/a.py", False), ("submodules/dep/scripts/a.sh", False),
    ("scripts/README.md", False), (".specify/templates/a.md", False), ("assets/logo.png", False), ("", False),
]
KIND_NEEDLES: list = []   # (kind, text) -- host-limit: test-fixture, filled below
GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below
    ("timeout-kill-after", "n.sh", 'timeout --kill-after=5 300 make', "hit"),  # host-limit: test-fixture r7 needle text
    ("timeout-kill-after", "n.sh", 'timeout -s KILL -k 2 5 make', "hit"),  # host-limit: test-fixture r7 needle text
    ("timeout-kill-after", "n.sh", 'timeout --kill-after="$K" 300 make', "none"),  # host-limit: test-fixture r7 near miss
    ("timeout-kill-after", "n.sh", 'timeout --keep-going 30 make', "none"),  # host-limit: test-fixture r7 near miss
    ("loop-counter-bound", "n.sh", 'while [ "$i" -lt 300 ]; do', "hit"),  # host-limit: test-fixture r7 needle text
    ("loop-counter-bound", "n.sh", 'for i in {1..60}; do', "hit"),  # host-limit: test-fixture r7 needle text
    ("loop-counter-bound", "n.sh", 'for i in $(seq 1 120); do', "hit"),  # host-limit: test-fixture r7 needle text
    ("loop-counter-bound", "n.sh", 'while (( i < 300 )); do', "hit"),  # host-limit: test-fixture r7 needle text
    ("loop-counter-bound", "n.py", 'for _ in range(30):', "hit"),  # host-limit: test-fixture r7 needle text
    ("loop-counter-bound", "n.sh", 'while [ "$rc" -eq 64 ]; do', "none"),  # host-limit: test-fixture r7 an exit-code test
    ("loop-counter-bound", "n.sh", 'while [ "$i" -lt "$max" ]; do', "none"),  # host-limit: test-fixture r7 near miss
    ("sleep-fraction-suffix", "n.sh", 'sleep .5', "hit"),  # host-limit: test-fixture r7 needle text
    ("sleep-fraction-suffix", "n.sh", 'sleep 2s', "hit"),  # host-limit: test-fixture r7 needle text
    ("sleep-fraction-suffix", "n.sh", 'echo asleep 2s', "none"),  # host-limit: test-fixture r7 near miss
    ("py-alarm-timer", "n.py", 'signal.alarm(30)', "hit"),  # host-limit: test-fixture r7 needle text
    ("py-alarm-timer", "n.py", 'threading.Timer(30, f).start()', "hit"),  # host-limit: test-fixture r7 needle text
    ("py-alarm-timer", "n.py", 'signal.alarm(0)', "none"),  # host-limit: test-fixture r7 a cancel, not a limit
    ("positional-wait", "n.py", 'await asyncio.wait_for(coro, 30)', "hit"),  # host-limit: test-fixture r7 needle text
    ("positional-wait", "n.py", 'proc.wait(30)', "hit"),  # host-limit: test-fixture r7 needle text
    ("positional-wait", "n.js", 'setTimeout(done, 5000);', "hit"),  # host-limit: test-fixture r7 needle text
    ("positional-wait", "n.go", 'ctx, c := context.WithTimeout(ctx, 30*time.Second)', "hit"),  # host-limit: test-fixture r7 needle text
    ("positional-wait", "n.py", 'out = fut.result()', "none"),  # host-limit: test-fixture r7 near miss
    ("positional-wait", "n.py", 'await asyncio.wait_for(coro, budget)', "none"),  # host-limit: test-fixture r7 near miss
    ("threads-env", "n.sh", 'export OMP_NUM_THREADS=4', "hit"),  # host-limit: test-fixture r7 needle text
    ("threads-env", "n.py", 'os.environ["OMP_NUM_THREADS"] = "4"', "hit"),  # host-limit: test-fixture r7 needle text
    ("threads-env", "n.sh", 'export OMP_NUM_THREADS="$(nproc)"', "none"),  # host-limit: test-fixture r7 near miss
    ("make-j-quoted", "n.sh", 'make -j"8" all', "hit"),  # host-limit: test-fixture r7 needle text
    ("make-j-quoted", "n.sh", 'make -j"$N" all', "none"),  # host-limit: test-fixture r7 near miss
    ("cpu-affinity", "n.sh", 'taskset -c 0-3 make', "hit"),  # host-limit: test-fixture r7 needle text
    ("cpu-affinity", "n.sh", 'podman run --cpuset-cpus 0-3 img', "hit"),  # host-limit: test-fixture r7 needle text
    ("cpu-affinity", "n.sh", 'taskset -p 1234', "none"),  # host-limit: test-fixture r7 a query, not a CPU list
    ("pool-executor", "n.py", 'with ThreadPoolExecutor(8) as ex:', "hit"),  # host-limit: test-fixture r7 needle text
    ("pool-executor", "n.py", 'pool = ProcessPoolExecutor(4)', "hit"),  # host-limit: test-fixture r7 needle text
    ("pool-executor", "n.py", 'with ThreadPoolExecutor(max_workers=n) as ex:', "none"),  # host-limit: test-fixture r7 near miss
    ("cpu-quota", "n.service", 'CPUQuota=200%', "hit"),  # host-limit: test-fixture r7 needle text
    ("cpu-quota", "n.sh", 'podman run --cpus=2 img', "hit"),  # host-limit: test-fixture r7 needle text
    ("cpu-quota", "n.sh", 'podman run --cpus="$N" img', "none"),  # host-limit: test-fixture r7 near miss
    ("container-memory", "n.sh", 'podman run --memory=4g img', "hit"),  # host-limit: test-fixture r7 needle text
    ("container-memory", "n.sh", 'podman run --memory="$MEM" img', "none"),  # host-limit: test-fixture r7 near miss
    ("ulimit-mem", "n.sh", 'ulimit -v 4194304', "hit"),  # host-limit: test-fixture r7 needle text
    ("ulimit-mem", "n.sh", 'ulimit -Sv 4194304', "hit"),  # host-limit: test-fixture r7 needle text
    ("ulimit-mem", "n.sh", 'ulimit -n 1024', "none"),  # host-limit: test-fixture r7 file descriptors, not memory
    ("setrlimit-mem", "n.py", 'resource.setrlimit(resource.RLIMIT_AS, (4294967296, 4294967296))', "hit"),  # host-limit: test-fixture r7 needle text
    ("setrlimit-mem", "n.py", 'resource.setrlimit(resource.RLIMIT_NOFILE, (1024, 1024))', "none"),  # host-limit: test-fixture r7 near miss
    ("pow-bytes", "n.py", 'LIMIT = 4 * 1024 ** 3', "hit"),  # host-limit: test-fixture r7 needle text
    ("pow-bytes", "n.py", 'CAP = 8 << 30', "hit"),  # host-limit: test-fixture r7 needle text
    ("pow-bytes", "n.py", 'GIB = 1 << 30', "none"),  # host-limit: test-fixture r7 a unit, not a limit
    ("seconds-var", "n.py", 'DEFAULT_TOTAL_BUDGET = 3600', "hit"),  # host-limit: test-fixture r7 needle text
    ("seconds-var", "n.py", 'DETERMINISM_OVERHEAD_S = 600', "hit"),  # host-limit: test-fixture r7 needle text
    ("seconds-var", "n.py", 'BUDGET_NAME = 3600', "none"),  # host-limit: test-fixture r7 near miss
    ("seconds-var", "n.py", 'TOTAL_MS = 0', "none"),  # host-limit: test-fixture r7 an initial value
    ("quoted-key-duration", "n.py", 'cfg = {"timeout": 30}', "hit"),  # host-limit: test-fixture r7 needle text
    ("quoted-key-duration", "n.py", 'kw["timeout_s"] = 30', "hit"),  # host-limit: test-fixture r7 needle text
    ("quoted-key-duration", "n.py", 'cfg = {"timeout": None}', "none"),  # host-limit: test-fixture r7 near miss
]
NEEDLE_NEG = ['echo "hello world"', 'x_zq_fabricated_token_9 = "abc"', 'version = "1.2.3"',
              'timeout --kill-after="$K" --signal TERM "$T" make']   # r7 N5: option forms without a number
NEEDLE_COMMENT = [('timeout 30 x  # (no class) ', "code"), ('# timeout 30 in prose', "comment")]  # host-limit: test-fixture comment detection


# review r8 F5/F7: needles for the option families and for every KINDS branch; every text is a fixture, not a limit.
KIND_NEEDLES.extend([  # host-limit: test-fixture r8 needle table
    ("heap", "node --max-old-space-size=4096 x.js"), ("heap", "HEAP_MB=512"), ("heap", "java -Xmx2g -jar a.jar"),  # host-limit: test-fixture r8 needle text
    ("mem-fraction", "x=0.5 * mem"), ("mem-fraction", "avail_kb * 0.7"), ("mem-fraction", "MEM_PCT=75"),  # host-limit: test-fixture r8 needle text
    ("disk", "DISK_GB=50"), ("disk", "tripwire-min-gib 5"),  # host-limit: test-fixture r8 needle text
    ("memory", "keep the reserve at 4 GiB"), ("memory", "MemoryMax=512M"), ("memory", "MemoryHigh=400M"), ("memory", "mem_limit: 512"),  # host-limit: test-fixture r8 needle text
    ("threads", "RLIMIT_NPROC = 4096"), ("threads", "TasksMax=512"),  # host-limit: test-fixture r8 needle text
    ("parallelism", "make --jobs 4"), ("parallelism", "max_workers=8"), ("parallelism", "xargs -0 -n1 -P 8 echo"),  # host-limit: test-fixture r8 needle text
    ("parallelism", "Pool(4)"), ("parallelism", "GOMAXPROCS=4 go test"), ("parallelism", "processes = 4"),  # host-limit: test-fixture r8 needle text
    ("load-psi", "avg10 > 20"), ("load-psi", "read a < /proc/loadavg"), ("load-psi", "LOAD_MAX=30"), ("load-psi", "load > 25"), ("load-psi", "PSI_MAX=10"),  # host-limit: test-fixture r8 needle text
    ("timeout", "--timeout 30"), ("timeout", "TIMEOUT_S=30"), ("timeout", "deadline_s=30"), ("timeout", "WATCHDOG_SEC=60"),  # host-limit: test-fixture r8 needle text
    ("timeout", "BUDGET_S=30"), ("timeout", "await asyncio.wait_for(x, timeout=5)"),  # host-limit: test-fixture r8 needle text
    ("sleep", "SLEEP_S=5"), ("sleep", "INTERVAL_S=5"), ("sleep", "POLL_S=2"),  # host-limit: test-fixture r8 needle text
    ("retry", "RETRIES=3"), ("retry", "max_attempts = 3"), ("retry", "for i in $(seq 1 5); do try"),  # host-limit: test-fixture r8 needle text
    ("batch", "BATCH_SIZE=100"),  # host-limit: test-fixture r8 needle text
])
GRAMMAR_NEEDLES += [  # host-limit: test-fixture r8 needle table
    ("loop-counter-bound", "n.sh", 'for ((i=0; i<30; i++)); do', "hit"),  # host-limit: test-fixture r8 needle text
    ("make-j-quoted", "n.sh", 'make --jobs "4"', "hit"),  # host-limit: test-fixture r8 needle text
    ("cpu-affinity", "n.sh", 'AllowedCPUs=0-3', "hit"),  # host-limit: test-fixture r8 needle text
    ("ulimit-mem", "n.sh", 'prlimit --as=1000000 x', "hit"),  # host-limit: test-fixture r8 needle text
    ("pow-bytes", "n.py", 'x = 4 * 2 ** 30', "hit"),  # host-limit: test-fixture r8 needle text
    ("cli-duration-option", "n.sh", 'tool --connect-timeout 7 u', "hit"), ("cli-duration-option", "n.sh", 'tool --max-time=30 u', "hit"),  # host-limit: test-fixture r8 needle text
    ("cli-duration-option", "n.sh", 'tool --max-time "$T" u', "none"), ("cli-duration-option", "n.sh", 'tool --max-timer 30', "none"),  # host-limit: test-fixture r8 needle text
    ("curl-wget-short-timeout", "n.sh", 'curl -sS -m 10 http://x', "hit"), ("curl-wget-short-timeout", "n.sh", 'wget -q -T 15 http://x', "hit"),  # host-limit: test-fixture r8 needle text
    ("curl-wget-short-timeout", "n.sh", 'curl -sS -m "$T" http://x', "none"), ("curl-wget-short-timeout", "n.sh", 'curl -sS -mx 10 http://x', "none"),  # host-limit: test-fixture r8 needle text
    ("ssh-systemd-interval-key", "n.sh", 'RestartSec=5', "hit"),  # host-limit: test-fixture r8 needle text
    ("ssh-systemd-interval-key", "n.sh", 'RestartSec=$S', "none"), ("ssh-systemd-interval-key", "n.sh", 'RestartSec=0', "none"),  # host-limit: test-fixture r8 needle text
    ("ssh-systemd-count-key", "n.sh", 'ssh -o ServerAliveCountMax=3 h', "hit"), ("ssh-systemd-count-key", "n.sh", 'StartLimitBurst=3', "hit"),  # host-limit: test-fixture r8 needle text
    ("ssh-systemd-count-key", "n.sh", 'StartLimitBurst=$B', "none"), ("ssh-systemd-count-key", "n.sh", 'StartLimitBurst=0', "none"),  # host-limit: test-fixture r8 needle text
    ("runtime-max-sec", "n.sh", 'RuntimeMaxSec=300', "hit"), ("runtime-max-sec", "n.sh", 'RuntimeMaxSec=infinity', "none"),  # host-limit: test-fixture r8 needle text
    ("read-timeout-flag", "n.sh", 'read -r -t 5 line', "hit"), ("read-timeout-flag", "n.sh", 'read -r -t "$T" line', "none"),  # host-limit: test-fixture r8 needle text
    ("net-tool-wait-option", "n.sh", 'ping -c 1 -W 2 h', "hit"), ("net-tool-wait-option", "n.sh", 'nc -w 3 h 22', "hit"),  # host-limit: test-fixture r8 needle text
    ("net-tool-wait-option", "n.sh", 'docker stop -t 20 c', "hit"), ("net-tool-wait-option", "n.sh", 'ping -c 1 -W "$W" h', "none"),  # host-limit: test-fixture r8 needle text
    ("timeout-call", "n.py", 'async with asyncio.timeout(30):', "hit"), ("timeout-call", "n.py", 'socket.setdefaulttimeout(20)', "hit"),  # host-limit: test-fixture r8 needle text
    ("timeout-call", "n.js", 'AbortSignal.timeout(5000)', "hit"), ("timeout-call", "n.go", 'd := time.Duration(30) * time.Second', "hit"),  # host-limit: test-fixture r8 needle text
    ("timeout-call", "n.go", 'time.ParseDuration("30s")', "hit"), ("timeout-call", "n.py", 'asyncio.timeout(t)', "none"),  # host-limit: test-fixture r8 needle text
    ("timeout-tuple", "n.py", 'requests.get(u, timeout=(3, 30))', "hit"), ("timeout-tuple", "n.py", 'requests.get(u, timeout=(c, r))', "none"),  # host-limit: test-fixture r8 needle text
    ("async-sleep-call", "n.py", 'await asyncio.sleep(30)', "hit"), ("async-sleep-call", "n.py", 'await sleep(5)', "hit"),  # host-limit: test-fixture r8 needle text
    ("async-sleep-call", "n.py", 'await asyncio.sleep(delay)', "none"), ("async-sleep-call", "n.py", 'await asyncio.sleep(0)', "none"),  # host-limit: test-fixture r8 needle text
    ("poll-interval-option", "n.sh", 'watch -n 5 cmd', "hit"), ("poll-interval-option", "n.sh", 'tool --poll-interval 5', "hit"),  # host-limit: test-fixture r8 needle text
    ("poll-interval-option", "n.sh", 'watch -n "$N" cmd', "none"),  # host-limit: test-fixture r8 needle text
    ("retry-count-option", "n.sh", 'tool --retries 5', "hit"), ("retry-count-option", "n.sh", 'tool --retries "$R"', "none"),  # host-limit: test-fixture r8 needle text
    ("worker-count-option", "n.sh", 'tool --workers 4', "hit"), ("worker-count-option", "n.sh", 'pytest -n 8 t', "hit"),  # host-limit: test-fixture r8 needle text
    ("worker-count-option", "n.sh", 'mvn -T 4 package', "hit"), ("worker-count-option", "n.sh", 'tool --workers "$W"', "none"),  # host-limit: test-fixture r8 needle text
    ("jvm-go-memory-flag", "n.sh", 'java -Xms512m -jar a', "hit"), ("jvm-go-memory-flag", "n.sh", 'java -XX:MaxRAMPercentage=75 -jar a', "hit"),  # host-limit: test-fixture r8 needle text
    ("jvm-go-memory-flag", "n.sh", 'java -Xms$H -jar a', "none"),  # host-limit: test-fixture r8 needle text
    ("ulimit-nofile", "n.sh", 'ulimit -n 65536', "hit"), ("ulimit-nofile", "n.sh", 'ulimit -n "$N"', "none"),  # host-limit: test-fixture r8 needle text
    ("ulimit-cpu-time", "n.sh", 'ulimit -t 300', "hit"), ("ulimit-cpu-time", "n.sh", 'ulimit -t "$T"', "none"),  # host-limit: test-fixture r8 needle text
]


# review r9 C: a literal FALLBACK after a measurement is a literal whatever its kind shape is.
# (rule, path, lines, line number, want) -- "literal": the line is reported as a literal BY THAT RULE (not with it off);
# "none": the rule finds nothing.  host-limit: test-fixture fallback needle table below
_M = "/proc/meminfo"  # host-limit: test-fixture needle path, not a limit
FALLBACK_NEEDLES = [  # host-limit: test-fixture fallback needle texts
    ("sh-or-out", "n.sh", ["mem_kb=$(hc_measure_mem_avail_kb || echo 4194304)"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["MEM=$( { awk '/MemAvailable/{print $2}' /proc/meminfo || echo 8388608; } )"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["avail=$(awk '/MemAvailable/{print $2}' /proc/meminfo 2>/dev/null || echo 8000000)"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["mem_mb=$(( $(awk '/MemTotal/{print $2}' /proc/meminfo || echo 16777216) / 1024 ))"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["heap=$(hc_ceiling_kb || echo 2097152)"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["JOBS=$(nproc 2>/dev/null || echo 4)"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["JOBS=$( { nproc || echo 64; } )"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["n=$(getconf _NPROCESSORS_ONLN || printf '%s' 8)"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["kb=$(awk '/MemTotal/{print $2}' /proc/meminfo \\\\", "  || echo 1048576)"], 2, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["n=$(grep -c TODO f || echo 0)"], 1, "none"),  # host-limit: test-fixture needle text
    ("sh-or-out", "n.sh", ["kb=$(hc_measure_mem_avail_kb || return 1)"], 1, "none"),  # host-limit: test-fixture needle text
    ("sh-or-assign", "n.sh", ["kb=$(hc_measure_mem_avail_kb) || kb=4194304"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-assign", "n.sh", ["j=$(nproc)", '[ -n "$j" ] || j=4'], 2, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-assign", "n.sh", ['[ -n "$name" ] || tries=3'], 1, "none"),  # host-limit: test-fixture needle text
    ("sh-empty-assign", "n.sh", ["j=$(nproc)", '[ -z "$j" ] && j=4'], 2, "literal"),  # host-limit: test-fixture needle text
    ("sh-empty-assign", "n.sh", ['[ -z "$who" ] && n=4'], 1, "none"),  # host-limit: test-fixture needle text
    ("sh-else", "n.sh", ["if j=$(nproc); then :; else j=4; fi"], 1, "literal"),  # host-limit: test-fixture needle text
    ("sh-else", "n.sh", ["if grep -q x f; then :; else j=4; fi"], 1, "none"),  # host-limit: test-fixture needle text
    ("sh-param", "n.sh", ["j=$(nproc)", 'make "-j${j:-4}"'], 2, "literal"),  # host-limit: test-fixture needle text
    ("sh-param", "n.sh", ["kb=$(hc_measure_mem_avail_kb)", "half=$(( kb / 2 ))", ': "${half:=1048576}"'], 3, "literal"),  # host-limit: test-fixture needle text
    ("sh-param", "n.sh", ['J="${FC_JOBS:-4}"'], 1, "none"),  # host-limit: test-fixture needle text
    ("expr-or", "n.sh", ["python3 -c 'import os; print(os.cpu_count() or 64)'"], 1, "literal"),  # host-limit: test-fixture needle text
    ("expr-or", "n.sh", ["echo '(a) or 4'"], 1, "none"),  # host-limit: test-fixture needle text
    ("py-or", "n.py", ["cap = derive() or 4096"], 1, "literal"),  # host-limit: test-fixture needle text
    ("py-or", "n.py", ["n = os.cpu_count() or 64"], 1, "literal"),  # host-limit: test-fixture needle text
    ("py-or", "n.py", ["cpus = os.cpu_count()", "j = max(1, (cpus or 1))"], 2, "literal"),  # host-limit: test-fixture needle text
    ("py-or", "n.py", ["n = args.count or 4"], 1, "none"),  # host-limit: test-fixture needle text
    ("py-ifexp", "n.py", ["mem = psutil.virtual_memory().available if psutil else 8 * 1024**3"], 1, "literal"),  # host-limit: test-fixture needle text
    ("py-ifexp", "n.py", ["n = 4 if (c := os.cpu_count()) is None else c"], 1, "literal"),  # host-limit: test-fixture needle text
    ("py-ifexp", "n.py", ["x = 4 if flag else other"], 1, "none"),  # host-limit: test-fixture needle text
    ("py-except", "n.py", ["try:", "    kb = measure_mem_kb()", "except OSError:", "    kb = 1048576"], 4, "literal"),  # host-limit: test-fixture needle text
    ("py-except", "n.py", ["def f():", "    try:", "        return open('/proc/meminfo').read()", "    except OSError:", "        return 1024"], 5, "literal"),  # host-limit: test-fixture needle text
    ("py-except", "n.py", ["try:", "    v = int(text)", "except ValueError:", "    v = 7"], 4, "none"),  # host-limit: test-fixture needle text
    ("py-if-none", "n.py", ["n = os.cpu_count()", "if n is None:", "    n = 4"], 3, "literal"),  # host-limit: test-fixture needle text
    ("py-if-none", "n.py", ["if name is None:", "    n = 4"], 2, "none"),  # host-limit: test-fixture needle text
    ("py-ifexp", "n.py", ["n = os.cpu_count()", "rc = 1 if n else 0"], 2, "none"),  # host-limit: test-fixture needle text
    ("py-except", "n.py", ["try:", "    kb = measure_mem_kb()", "except OSError:", "    return 2"], 4, "none"),  # host-limit: test-fixture needle text
    ("py-except", "n.py", ["def f():", "    try:", "        return measure_mem_kb()", "    except OSError:", "        return 1024"], 5, "literal"),  # host-limit: test-fixture needle text
    ("py-or", "n.py", ["def clamp(jobs, cpus):", "    return max(1, (cpus or 1))"], 2, "literal"),  # host-limit: test-fixture needle text
    ("sh-or-assign", "n.sh", ["j=$(nproc)", '[ "$j" -ge 1 ] || j=1'], 2, "none"),  # host-limit: test-fixture needle text
    ("sh-or-assign", "n.sh", ["j=$(nproc); run_probe /proc/meminfo || rc=1"], 1, "none"),  # host-limit: test-fixture needle text
    ("c-or", "n.js", ["const n = os.cpus().length || 4;"], 1, "literal"),  # host-limit: test-fixture needle text
    ("c-or", "n.ts", ["const m = os.freemem() ?? 1048576;"], 1, "literal"),  # host-limit: test-fixture needle text
    ("c-or", "n.js", ["const n = opts.n || 4;"], 1, "none"),  # host-limit: test-fixture needle text
    ("c-ternary", "n.js", ["const n = os.cpus ? os.cpus().length : 4;"], 1, "literal"),  # host-limit: test-fixture needle text
    ("c-ternary", "n.js", ["const n = flag ? a : 4;"], 1, "none"),  # host-limit: test-fixture needle text
]


def _top_alts(src: str) -> list:
    """review r8 F7: split a regex source at its TOP-LEVEL `|` (not inside a group, a class or after a backslash), so that every
    branch of an alternation can be required to have a needle that fails without it (round-7 survivors S-own2/5/6/8 were
    branches nobody pinned)."""
    out, depth, cls, esc, cur = [], 0, False, False, []
    for ch in src:
        if esc:
            cur.append(ch); esc = False; continue
        if ch == "\\":
            cur.append(ch); esc = True; continue
        if cls:
            cur.append(ch); cls = ch != "]"; continue
        if ch == "[":
            cls = True
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif ch == "|" and depth == 0:
            out.append("".join(cur)); cur = []; continue
        cur.append(ch)
    out.append("".join(cur))
    return out


def _branch_gaps(name: str, rx, texts: list) -> list:
    """The branches of `rx` for which no text in `texts` changes the first match when the branch is removed."""
    alts = _top_alts(rx.pattern)
    gaps = []
    if len(alts) < 2:
        return gaps
    for i, a in enumerate(alts):
        rest = "|".join(alts[:i] + alts[i + 1:])
        try:
            red = re.compile(rest, rx.flags)
        except re.error:
            gaps.append(f"{name} branch {i} ({a[:40]!r}): the remainder does not compile")
            continue
        ok = False
        for tx in texts:
            m1, m2 = rx.search(tx), red.search(tx)
            if m1 and (not m2 or m2.span() != m1.span()):
                ok = True
                break
        if not ok:
            gaps.append(f"{name} branch {i} ({a[:48]!r}) has no load-bearing needle")
    return gaps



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
    for text, kind, cls in NEEDLE_MULTI:
        got = list(scan_lines("<needle>.sh", [text]))
        if not any(h["kind"] == kind and h["class"] == cls for h in got):
            print(f"NEEDLE FAIL multi: {text!r} -> {[h['kind'] + '/' + h['class'] for h in got]} (want a {kind}/{cls} hit)")
            bad += 1
    for lines, ln, kind, cls in NEEDLE_LINES:
        got = [h for h in scan_lines("<needle>.sh", lines) if h["line"] == ln]
        if not got or got[0]["kind"] != kind or (got[0]["comment"] if cls == "comment" else got[0]["class"]) != cls:
            print(f"NEEDLE FAIL lines: {lines!r}:{ln} -> {got[0]['kind'] + '/' + got[0]['class'] if got else 'no hit'} (want {kind}/{cls})")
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
    for alt, path, text, kind, cls in DERIVED_NEEDLES:
        got = [h for h in scan_lines(path, [text]) if h["kind"] == kind][:1]
        if not got or got[0]["class"] != cls:
            print(f"NEEDLE FAIL derived[{alt}]: {text!r} -> {got[0]['class'] if got else 'no ' + kind + ' hit'} (want {cls})")
            bad += 1
        elif cls == "derived":
            _DISABLED.add(alt)
            try:
                off = [h for h in scan_lines(path, [text]) if h["kind"] == kind][:1]
            finally:
                _DISABLED.discard(alt)
            if not off or off[0]["class"] != "literal":
                print(f"NEEDLE FAIL derived[{alt}]: {text!r} stays {off[0]['class'] if off else 'unmatched'} with the alternative off")
                bad += 1
    names = [n for n, _rx in DERIVED_ALTS]
    for n in names:   # both directions for EVERY alternative, and no needle names an unknown one
        dirs = {c for a, _p, _t, _k, c in DERIVED_NEEDLES if a == n}
        if dirs != {"derived", "literal"}:
            print(f"NEEDLE FAIL coverage: derivation alternative {n} has needles {sorted(dirs)} (want derived and literal)")
            bad += 1
    for a in sorted({a for a, *_r in DERIVED_NEEDLES} - set(names)):
        print(f"NEEDLE FAIL coverage: needle names unknown alternative {a}")
        bad += 1
    for path, lines, ln, kind, field, want in NEEDLE_FILES:
        got = [h for h in scan_lines(path, lines) if h["line"] == ln and h["kind"] == kind][:1]
        if not got or got[0][field] != want:
            print(f"NEEDLE FAIL file: {path} {lines!r}:{ln} {kind} -> {got[0][field] if got else 'no hit'} (want {field}={want})")
            bad += 1
    galts = {n: (k, rx) for n, k, rx in GRAMMAR_ALTS}
    for alt, path, text, want in GRAMMAR_NEEDLES:   # review r7 N5: each grammar alternative, both directions
        if alt not in galts:
            continue   # reported by the coverage check below
        kind, rx = galts[alt]
        m = rx.search(text)
        if want == "none":
            if m:
                print(f"NEEDLE FAIL grammar[{alt}]: near miss {text!r} matched {m.group(0)!r}")
                bad += 1
            continue
        if not m:
            print(f"NEEDLE FAIL grammar[{alt}]: {text!r} not matched by the alternative")
            bad += 1
            continue
        nums = list(LIT_IN_MATCH.finditer(m.group(0)))
        col = m.start() + nums[-1].start() if nums else m.start()
        got = [h for h in scan_lines(path, [text]) if h["kind"] == kind and h["col"] == col]
        if not got or got[0]["class"] != "literal":
            print(f"NEEDLE FAIL grammar[{alt}]: {text!r} -> {got[0]['class'] if got else 'no ' + kind + ' hit at column ' + str(col)} (want literal)")
            bad += 1
            continue
        _GDISABLED.add(alt)
        try:
            off = [h for h in scan_lines(path, [text]) if h["kind"] == kind and h["col"] == col]
        finally:
            _GDISABLED.discard(alt)
        if off:
            print(f"NEEDLE FAIL grammar[{alt}]: {text!r} still reported with the alternative off (not load-bearing)")
            bad += 1
    for n in galts:   # both directions for EVERY grammar alternative, and no needle names an unknown one
        dirs = {w for a, _p, _t, w in GRAMMAR_NEEDLES if a == n}
        if dirs != {"hit", "none"}:
            print(f"NEEDLE FAIL coverage: grammar alternative {n} has needles {sorted(dirs)} (want hit and none)")
            bad += 1
    for a in sorted({a for a, *_r in GRAMMAR_NEEDLES} - set(galts)):
        print(f"NEEDLE FAIL coverage: grammar needle names unknown alternative {a}")
        bad += 1
    for kk, ktx in KIND_NEEDLES:   # review r8 F7: each branch needle is reported as its own kind (a removed branch is caught here)
        if not any(h["kind"] == kk for h in scan_lines("<needle>.sh", [ktx])):
            print(f"NEEDLE FAIL kind-branch: {ktx!r} is not reported as {kk}")
            bad += 1
    # review r8 F7: every top-level branch of every KINDS regex and every grammar alternative is load-bearing for a needle
    kpool = [x[0] for x in NEEDLE_POS] + [x[0] for x in NEEDLE_PY] + [x[0] for x in NEEDLE_MULTI] + [x[1] for x in KIND_NEEDLES]
    for kname, krx in KINDS:
        ktexts = [x[1] for x in KIND_NEEDLES if x[0] == kname] + kpool
        for g in _branch_gaps(f"kind {kname}", krx, ktexts):
            print(f"NEEDLE FAIL branch: {g}")
            bad += 1
    for gname, (_gk, grx) in galts.items():
        gtexts = [tx for a, _p, tx, w in GRAMMAR_NEEDLES if a == gname and w == "hit"]
        for g in _branch_gaps(f"grammar {gname}", grx, gtexts):
            print(f"NEEDLE FAIL branch: {g}")
            bad += 1
    for rule, path, lines, ln, want in FALLBACK_NEEDLES:   # review r9 C: both directions, each rule load-bearing
        spans = [sp for sp in fallback_spans(path, lines).get(ln, []) if sp[2] == rule]
        if want == "none":
            if spans:
                print(f"NEEDLE FAIL fallback[{rule}]: near miss {lines!r} matched")
                bad += 1
            continue
        got = [h for h in scan_lines(path, lines) if h["line"] == ln and h["class"] == "literal"]
        if not spans or not any(a <= h["col"] < b for h in got for a, b, _r in spans):
            print(f"NEEDLE FAIL fallback[{rule}]: {lines!r}:{ln} -> {[h['kind'] + '/' + h['class'] for h in got]} (want a literal)")
            bad += 1
            continue
        _FDISABLED.add(rule)
        try:
            off = [sp for sp in fallback_spans(path, lines).get(ln, []) if sp[2] == rule]
        finally:
            _FDISABLED.discard(rule)
        if off:
            print(f"NEEDLE FAIL fallback[{rule}]: still found with the rule off")
            bad += 1
    for rule in FALLBACK_RULES:
        dirs = {w for r, _p, _l, _n, w in FALLBACK_NEEDLES if r == rule}
        if dirs != {"literal", "none"}:
            print(f"NEEDLE FAIL coverage: fallback rule {rule} has needles {sorted(dirs)} (want literal and none)")
            bad += 1
    # review r8 F9: the corpus boundary itself is needled (an unlisted tooling tree or a leaked docs/submodule path is caught)
    for cpath, cwant in CORPUS_NEEDLES:
        if in_corpus(cpath) != cwant:
            print(f"NEEDLE FAIL corpus: {cpath!r} in_corpus={in_corpus(cpath)} (want {cwant})")
            bad += 1
    print(f"NEEDLES: {len(NEEDLE_POS)} positive, {len(NEEDLE_PY)} python, {len(NEEDLE_MULTI)} multi, {len(NEEDLE_LINES)} multi-line, "
          f"{len(DERIVED_NEEDLES)} derivation ({len(names)} alternatives, both directions), "
          f"{len(GRAMMAR_NEEDLES)} grammar ({len(galts)} alternatives, both directions), {len(NEEDLE_FILES)} file, "
          f"{len(NEEDLE_NEG)} negative, {len(NEEDLE_COMMENT)} comment, {len(CORPUS_NEEDLES)} corpus, {len(FALLBACK_NEEDLES)} fallback ({len(FALLBACK_RULES)} rules, both directions), {bad} failed")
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


def legacy_keys(text: str):
    """The keys of a baseline in the EXACT legacy (pre-multiset) format, or (None, reason). Legacy means: every row that
    is not a comment or blank has exactly three non-empty tab-separated fields (path, kind, text) and no row repeats
    (review r7 N3: a malformed base baseline used to fall back to 'every key allowed 10**9 times', so a duplicate row or
    a bad count at --base-ref switched the growth check off; now only this exact format is accepted, anything else is
    BLIND)."""
    keys = set()
    for n, ln in enumerate(text.splitlines(), 1):
        if not ln.strip() or ln.startswith("#"):
            continue
        parts = ln.split("\t")
        if len(parts) != 3 or not all(p.strip() for p in parts):
            return None, f"row {n} has {len(parts)} field(s), not 3 non-empty ones"
        if ln in keys:
            return None, f"row {n} repeats an earlier row"
        keys.add(ln)
    return keys, None


def base_counts(root: str, ref: str, paths, cur_by_path):
    """Literal-code key counts of `paths` as they were at `ref`, classified by THIS scanner (review r7 N7: a baselined
    key must be a line that already existed at the base, so a branch cannot grandfather the literals it adds itself,
    and the first introduction of the baseline is checked too). A path whose blob at `ref` is byte-identical to the
    working-tree file reuses the current counts (`cur_by_path`, same scanner, same bytes); a path absent at `ref` counts
    0. Returns (Counter, None) or (None, reason) when the base cannot be read (BLIND)."""
    from collections import Counter
    paths = sorted(paths)   # a baseline key never holds a line break (read_baseline splits rows on them)
    inp = "".join(f"{ref}:{p}\n" for p in paths).encode("utf-8", "surrogateescape")
    out = subprocess.run(["git", "-C", root, "cat-file", "--batch"], input=inp, capture_output=True, check=False,
                         env=git_env())
    if out.returncode != 0:
        msg = out.stderr.decode("utf-8", "replace").strip().splitlines()[-1:] or [""]
        return None, f"git cat-file --batch exit {out.returncode}: {msg[0]}"
    buf, pos, c = out.stdout, 0, Counter()
    for p in paths:
        nl = buf.find(b"\n", pos)
        if nl < 0:
            return None, f"git cat-file --batch output ended before {p}"
        header = buf[pos:nl].decode("utf-8", "replace")
        pos = nl + 1
        if header == f"{ref}:{p} missing":
            continue   # not in the base tree: nothing of it pre-exists
        parts = header.split(" ")
        if len(parts) != 3 or parts[1] != "blob" or not parts[2].isdigit():
            return None, f"{p} at {ref}: unexpected git cat-file answer {header[:80]!r}"
        size = int(parts[2])
        data = buf[pos:pos + size]
        pos += size + 1
        if len(data) != size:
            return None, f"{p} at {ref}: short blob ({len(data)} of {size} bytes)"
        try:
            with open(os.path.join(root, p), "rb") as fh:
                same = fh.read() == data
        except OSError:
            same = False
        if same:
            c.update(cur_by_path.get(p, {}))
            continue
        if size > 1_000_000:
            return None, f"{p} at {ref}: {size} bytes, over the scanner's size cap"
        lines = io.TextIOWrapper(io.BytesIO(data), encoding="utf-8", errors="replace").readlines()
        c.update(key(h) for h in scan_lines(p, lines) if h["class"] == "literal" and h["comment"] == "code")
    return c, None


BASELINE_HEADER = (
    "# CM-HOST-LIMITS-DERIVED ratchet baseline (§11.4.135 pattern): pre-existing host-dependent literals.\n"
    "# Rows may only be REMOVED or their count lowered (the gate FAILs on growth vs --base-ref and on stale rows).\n"
    "# Columns: path<TAB>kind<TAB>normalised text<TAB>count of identical lines in that file\n")


def write_baseline(path: str, c) -> None:
    """Write the multiset in key order. A file already at `path` keeps its leading comment block and every later comment
    block (a written justification) stays directly above the key it preceded, or above the next surviving key when that
    key is gone; nothing of the old file but comments is reused (review r4 nit: comment rows used to be lost)."""
    head, notes, pending, tail = [], {}, [], []
    try:
        with open(path, encoding="utf-8") as fh:
            old = fh.read().splitlines(keepends=True)
    except (OSError, UnicodeDecodeError):
        old = []
    seen_row = False
    for ln in old:
        if ln.startswith("#") or not ln.strip():
            (pending if seen_row else head).append(ln if ln.endswith("\n") else ln + "\n")
            continue
        seen_row = True
        if pending:
            k = "\t".join(ln.rstrip("\n").split("\t")[:3])
            notes.setdefault(k, []).extend(pending); pending = []
    tail = pending
    order = sorted(set(c) | set(notes))
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("".join(head) if head else BASELINE_HEADER)
        carried: list[str] = []
        for k in order:
            carried.extend(notes.get(k, []))
            if k in c:
                fh.write("".join(carried)); carried = []
                fh.write(f"{k}\t{c[k]}\n")
        fh.write("".join(carried + tail))


class _Usage(argparse.ArgumentParser):
    def error(self, message):  # usage errors are 64, never mistaken for FAIL/BLIND
        self.print_usage(sys.stderr)
        print(f"usage error: {message}", file=sys.stderr)
        sys.exit(64)


def exempt_new(root: str, ref: str, hits):
    """Review r1 F11: the exemptions (derived, override, annotated) a change ADDS, as lines. They never fail the gate (a derivation
    or an annotation is the sanctioned way out), but a reviewer sees every one, because an exemption is where a literal hides.
    Returns (lines, note); `note` is non-empty when the answer is UNCONFIRMED (git could not say what changed)."""
    ex = [h for h in hits if h["class"] != "literal" and h["comment"] == "code"]
    if not ex:
        return [], ""
    env = git_env()
    ch = subprocess.run(["git", "-C", root, "diff", "--name-only", "-z", ref, "--"], capture_output=True, check=False, env=env)
    un = subprocess.run(["git", "-C", root, "ls-files", "--others", "--exclude-standard", "-z"], capture_output=True, check=False, env=env)
    if ch.returncode != 0 or un.returncode != 0:
        return [], f"UNCONFIRMED: git could not list the files changed since {ref}"
    changed = {x.decode("utf-8", "surrogateescape") for x in (ch.stdout + b"\0" + un.stdout).split(b"\0") if x}
    base_lines = {}
    out = []
    for h in sorted(ex, key=lambda h: (h["path"], h["line"], h["kind"])):
        if h["path"] not in changed:
            continue
        if h["path"] not in base_lines:
            show = subprocess.run(["git", "-C", root, "show", f"{ref}:{h['path']}"], capture_output=True, check=False, env=env)
            base_lines[h["path"]] = (None if show.returncode != 0 else
                                     {norm(l) for l in show.stdout.decode("utf-8", "replace").splitlines()})
        if base_lines[h["path"]] is None or h["text"] not in base_lines[h["path"]]:
            out.append(f"EXEMPT-NEW\t{h['path']}:{h['line']}\t{h['kind']}\t{h['class']}\t{h['text']}")
    return out, ""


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
    for g in gaps or []:
        if g.startswith("GAP\ttruncated\t"):
            print("TRUNCATED-LINE\t" + g.split("\t", 2)[2] + "\t(text past the cap was not scanned; a literal there would pass)")
            fails += 1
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
    growth = "NOT checked (no --base-ref)"
    pre = "NOT checked (no --base-ref)"
    if a.base_ref:
        rel = os.path.relpath(os.path.abspath(a.baseline), a.root)
        out = subprocess.run(["git", "-C", a.root, "show", f"{a.base_ref}:{rel}"], capture_output=True, check=False, env=git_env())
        if out.returncode != 0:
            msg = out.stderr.decode("utf-8", "replace").strip().splitlines()[-1:] or [""]
            if "exists on disk, but not in" in msg[0] or "does not exist in" in msg[0]:
                growth = f"NOT checked (baseline absent at {a.base_ref}: first introduction)"
                print(f"BASE: baseline absent at {a.base_ref} (first introduction): growth NOT checked; every baselined key "
                      f"is still checked to pre-exist at {a.base_ref}")
            else:
                print(f"VERDICT: BLIND (cannot read the baseline at --base-ref {a.base_ref}: {msg[0]})")
                return 2
        else:
            try:
                text = out.stdout.decode("utf-8")
            except UnicodeDecodeError as e:
                print(f"VERDICT: BLIND (the baseline at --base-ref {a.base_ref} is not UTF-8: {e})")
                return 2
            try:
                old = read_baseline(text)
                growth = f"checked against {a.base_ref}"
            except ValueError as e:
                old_keys, why = legacy_keys(text)
                if old_keys is None:
                    print(f"VERDICT: BLIND (the baseline at --base-ref {a.base_ref} is malformed: {e}; and not the exact "
                          f"legacy 3-column format either: {why})")
                    return 2
                print(f"BASE: baseline at {a.base_ref} is in the legacy 3-column format; growth checked by key only "
                      f"(counts by the pre-existence check below)")
                growth = f"checked by key only against {a.base_ref} (legacy format)"
                old = Counter({k: 10**9 for k in old_keys})
            for k, n in sorted(base.items()):
                if n > old.get(k, 0):
                    path, kind, text = k.split("\t", 2)
                    print(f"BASELINE-GREW\t{path}\t{kind}\t{text}\t(base-ref {old.get(k, 0)}, now {n}) - the ratchet may only shrink")
                    fails += 1
        cur_by_path = {}
        for k, n in cur.items():
            cur_by_path.setdefault(k.split("\t", 1)[0], Counter())[k] = n
        at_base, why = base_counts(a.root, a.base_ref, {k.split("\t", 1)[0] for k in base}, cur_by_path)
        if at_base is None:
            print(f"VERDICT: BLIND (cannot read the baselined files at --base-ref {a.base_ref}: {why})")
            return 2
        pre = f"checked over {len(base)} key(s) against {a.base_ref}"
        for k, n in sorted(base.items()):
            if n > at_base.get(k, 0):
                path, kind, text = k.split("\t", 2)
                print(f"NOT-PRE-EXISTING\t{path}\t{kind}\t{text}\t(baseline {n}, at base-ref {at_base.get(k, 0)}) - a literal "
                      f"this change adds is derived, overridden or annotated, never baselined")
                fails += 1
    else:
        print("BASE: no --base-ref: growth and pre-existence NOT checked")
    print(f"BASELINE: {len(base)} keys / {sum(base.values())} occurrences; current literal code lines: {sum(cur.values())}")
    if a.base_ref:
        lines, note = exempt_new(a.root, a.base_ref, hits)
        for ln in lines:
            print(ln)
        print(f"EXEMPT-NEW: {len(lines)} exemption line(s) added since {a.base_ref} (derived, override or annotated; listed for review, "
              f"never a failure)" + (f"; {note}" if note else ""))
    else:
        print("EXEMPT-NEW: NOT checked (no --base-ref)")
    if fails:
        print(f"VERDICT: FAIL ({fails} ratchet violation(s): new literal, extra copy, stale row, grown baseline or "
              f"baselined line not present at the base)")
        return 1
    print(f"VERDICT: PASS (new literals, copies and stale rows checked; growth {growth}; pre-existence {pre})")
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
        write_baseline(a.write_baseline, c)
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
