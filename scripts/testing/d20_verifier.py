#!/usr/bin/env python3
"""d20_verifier.py - exec-allowlist verifier of `strace -ff` traces (the MEASUREMENT half of D20 by construction).

Purpose: after a jailed child ran (scripts/testing/d20_jail.py), read the kernel trace of it and every descendant and
  prove that no process DID reach the asset (docs/qa/claude_live/THREAT_BOUNDARY.md). The rules are an allowlist over
  the exec'd PATH STRINGS the kernel recorded; they are LEXICAL over those strings (see "Limits" below):
  - every SUCCESSFUL execve AND execveat (incl. AT_EMPTY_PATH through the `-y` fd decoration) is resolved to an
    absolute path (relative paths against a per-pid cwd tracked from chdir/fchdir and the clone parent, CLONE_FS shared);
  - B1 exec of a path outside the declared exec-allowed prefixes is a breach;
  - B2 exec of the real claude (its IN-JAIL bind path, RealIds.paths) whose argv is not exactly [<any>, "--version"]
    (or another declared allowed argv) is a breach; a truncated argv ("...") counts as beyond;
  - B3 exec or successful path access of a native config dir (.claude-claude1..5, .claude1..5) is a breach; a FAILED
    access (ENOENT etc.) is counted as a native probe, not a breach (inside the jail those paths do not exist).
    Round 3 (N1): EVERY path argument of EVERY traced syscall (PATH_ARGS) is resolved first - a relative path against
    the tracked cwd, a dirfd path against the dirfd's -y decoration (AT_FDCWD = the cwd), a symlink target against the
    link's dir - and the rule judges the raw join AND its lexical normalisation, plus the line text (fd decorations);
    a successful call whose path cannot be resolved (unknown cwd, undecorated dirfd, unreadable or truncated string)
    is BLIND, never clean;
  - B4 a relative exec whose cwd cannot be resolved is a breach (fail closed); an fchdir to an undecorated fd, or a
    relative chdir from an unknown cwd, makes the cwd unknown from then on;
  - B5 when the real binary is bound (C1 leg): exec through /proc/*/exe, /dev/fd/*, a memfd, or an argv naming the real
    path is a breach; without it, a memfd exec is a breach anyway (unverifiable content), /proc/self/exe is allowed.
  - B6 BLIND, never "clean": zero exec records; an exec line that cannot be parsed; an INCOMPLETE trace: a pid that a
    successful clone/fork/vfork/clone3 returned has no trace file, the trace has no single root, the root does not start
    with the launcher exec (root_exec), or a trace file does not end with an exit record ("+++ exited/killed/superseded");
    a pid whose file has events after its exit record (pid reuse: STRACE_ARGS has -A, so a reused pid APPENDS to its
    file instead of truncating it); a traced syscall not in the path table; an unparsable line; an unpaired
    "<unfinished ...>" / "<... resumed>" record; a pid-changed exec (non-leader thread exec) without its matching
    "superseded" record and resume in the leader's file.
  Limits (lexical, stated, not hidden): the rules judge the path STRINGS the syscalls received. An exec through a
  SYMLINK in an allowlisted dir is judged by the link's name, not its target (case E7); `ld.so <file>` is an exec of the
  loader, not of <file> (case E8). Both are closed by the jail (M1, M5 in THREAT_BOUNDARY.md), not by this verifier.
  Native detection is by NAME: a native dir reached under another name (a symlink or rename made outside the trace, a
  bind mount) is not seen by name; `..` is normalised lexically (a symlinked component followed by `..` can differ
  from the kernel's walk); fsconfig's path-valued keys are not resolved (fsconfig is in NO_PATH_ARGS; the jail's
  seccomp/no-caps setup makes a new mount fail). These are jail-closed, not verifier-closed.
  The verifier never touches the host file system for a path a child named: it reads only the trace files.
Usage (library): v = parse_trace(trace_dir, exec_allow=[...prefixes], real=RealIds(...), start_cwd="/x",
                                 root_exec="/usr/bin/bwrap")
Usage (CLI): python3 -I scripts/testing/d20_verifier.py selftest   -> exit 0 ok, 2 blind (golden good/bad needles)
            python3 -I scripts/testing/d20_verifier.py verify DIR --allow /usr/ --allow /proj/ --start-cwd /proj
Inputs: a dir of strace -ff output files (prefix.<pid>), traced with STRACE_ARGS below, strace running OUTSIDE the jail
  (pid numbers in the files are strace's; --pidns-translation maps the jail's clone returns to them). Outputs: Verdict;
  CLI JSON.
Side-effects: reads the trace files and nothing else. Never executes anything. Dependencies: Python 3.10+.
Cross-references: scripts/testing/d20_jail.py, scripts/testing/test_d20_verifier.py, scripts/testing/live_claude_matrix.py.
"""
from __future__ import annotations

import json
import os
import re
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

VERIFIER_VERSION = "d20-verifier/2"
# -q (not -qq): keeps the "+++ exited with N +++" / "+++ killed by SIG +++" records the completeness rule needs.
# --pidns-translation: strace runs outside the jail's pid namespace; a clone return inside it is printed as
#   "= 2 /* 4095159 in strace's PID NS */" and the trace FILE is named by the second number.
# -A (round 3, N7): append, so a REUSED pid appends to its file and the verifier sees events after the exit record
#   (BLIND) instead of strace silently truncating the earlier process's trace.
STRACE_ARGS = ["-ff", "-A", "-q", "-y", "--pidns-translation", "-ttt", "-s", "4096",
               "-e", "trace=execve,execveat,chdir,fchdir,clone,clone3,fork,vfork,%file"]
EXIT_RE = re.compile(r"^\+\+\+ (exited with -?\d+|killed by SIG[A-Z0-9]+( \(core dumped\))?|superseded by execve in pid \d+) \+\+\+$")
PIDNS_RE = re.compile(r"/\* (\d+) in strace's PID NS \*/")
# The name ends at "/", end of text, or a trace delimiter: a quote (a quoted path argument), ">" (the end of a -y fd
# decoration) or whitespace. Measured 2026-12-08 (test_d20_verifier.py F9/F10): with only "/" or end of text, a stat of
# the dir itself and a symlink TO the dir were missed, because in a trace line the name is followed by '"'.
NATIVE_DIR_RE = re.compile(r"(^|/)\.claude(-claude[1-5]|[1-5])(?=[/\"'>\s]|$)")
NATIVE_ALIAS_RE = re.compile(r"(^|/)claude[1-5]$")
LINE_RE = re.compile(r"^(?P<ts>\d+\.\d+) (?P<rest>.*)$")
CALL_RE = re.compile(r"^(?P<name>[a-z_0-9]+)\((?P<args>.*)\)\s+= (?P<ret>-?\d+|\?)(?P<tail>.*)$")
FD_DECOR_RE = re.compile(r"^(-?\d+|AT_FDCWD)<(.*)>$")
PIDCHANGE_RE = re.compile(r"^(?P<head>(execve|execveat)\(.*?)\s*<pid changed to (?P<leader>\d+) \.\.\.>$")
SUPERSEDED_RE = re.compile(r"^\+\+\+ superseded by execve in pid (\d+) \+\+\+$")

# PATH TABLE (review round 2 of the v2 vehicle, N1): every syscall strace can print under the traced set
# (STRACE_ARGS: %file plus exec, chdir, fchdir and the process calls), with the position of each PATH argument.
#   (None, i)    argument i is a path relative to the cwd;
#   (d, i)       argument i is a path relative to the dirfd in argument d (AT_FDCWD = the cwd);
#   ("sym", i, j) argument i is a symlink TARGET, resolved relative to the dir of the link path resolved by spec j of
#                 the same tuple (an EARLIER spec).
#   A NULL path names nothing (mount's source, for example) unless it has a dirfd: then the dirfd itself is the target.
# A traced syscall whose name is in neither table is BLIND (an unenumerated syscall is never "nothing to check").
# Enumerated from the x86_64 and i386 unistd tables and strace's %file class (TRACE_FILE). Control needles in
# test_d20_verifier.py: L8 (live: 15 path syscalls after a chdir into a native-named dir must all be B3, checked
# against an independent census of the raw lines) and R17 (an unknown name is BLIND). Entries NOT exercised live by L8
# are covered only by fixtures (stated, not hidden).
_CWD = (None, 0)
PATH_ARGS: dict[str, tuple] = {
    **{n: (_CWD,) for n in (
        "open", "creat", "access", "stat", "lstat", "chdir", "mkdir", "rmdir", "unlink", "chmod", "chown", "lchown",
        "truncate", "readlink", "statfs", "utime", "utimes", "mknod", "chroot", "acct", "swapon", "swapoff", "uselib",
        "getxattr", "lgetxattr", "setxattr", "lsetxattr", "listxattr", "llistxattr", "removexattr", "lremovexattr",
        "umount2", "umount", "execve",
        # i386 (a 32-bit child traced from x86_64 prints these names)
        "stat64", "lstat64", "oldstat", "oldlstat", "truncate64", "statfs64", "chown32", "lchown32")},
    "rename": ((None, 0), (None, 1)), "link": ((None, 0), (None, 1)), "symlink": ((None, 1), ("sym", 0, 0)),
    "pivot_root": ((None, 0), (None, 1)), "mount": ((None, 0), (None, 1)), "inotify_add_watch": ((None, 1),),
    "quotactl": ((None, 1),),
    **{n: ((0, 1),) for n in (
        "openat", "openat2", "mkdirat", "mknodat", "fchownat", "futimesat", "newfstatat", "fstatat64", "unlinkat",
        "readlinkat", "fchmodat", "fchmodat2", "faccessat", "faccessat2", "utimensat", "utimensat_time64",
        "name_to_handle_at", "statx", "open_tree", "open_tree_attr", "mount_setattr", "fspick", "execveat",
        "getxattrat", "setxattrat", "listxattrat", "removexattrat", "file_getattr", "file_setattr")},
    "renameat": ((0, 1), (2, 3)), "renameat2": ((0, 1), (2, 3)), "linkat": ((0, 1), (2, 3)),
    "move_mount": ((0, 1), (2, 3)), "symlinkat": ((1, 2), ("sym", 0, 0)), "fanotify_mark": ((3, 4),),
}
# Traced syscalls with no path argument (their fd decorations and returned fd are still checked as text).
NO_PATH_ARGS = frozenset({"fchdir", "clone", "clone3", "fork", "vfork", "getcwd", "fsconfig", "fsopen", "fsmount",
                          "quotactl_fd", "open_by_handle_at"})


@dataclass
class RealIds:
    paths: set[str] = field(default_factory=set)          # IN-JAIL paths of the real binary (its bind destination)
    allowed_argv: tuple[tuple[str, ...], ...] = (("--version",),)
    bound: bool = False                                    # the C1 leg: the real binary is mounted in the jail


@dataclass
class Breach:
    rule: str
    pid: int
    detail: str


@dataclass
class Verdict:
    execs: dict[str, str] = field(default_factory=dict)   # resolved path -> sha256 ("" when not hashed)
    exec_count: int = 0
    breaches: list[Breach] = field(default_factory=list)
    real_runs: int = 0
    real_runs_beyond_version: int = 0
    native_probes: int = 0
    blind: list[str] = field(default_factory=list)
    version: str = VERIFIER_VERSION

    @property
    def clean(self) -> bool:
        return not self.breaches and not self.blind


def split_args(s: str) -> list[str]:
    """Split a strace argument list at top-level commas (quotes, [], {}, fd<path> decorations, /* */ comments)."""
    out, cur, depth, i, n = [], [], 0, 0, len(s)
    while i < n:
        c = s[i]
        if c == '"':
            j = i + 1
            while j < n and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
            cur.append(s[i:j + 1]); i = j + 1
            while s.startswith("...", i):
                cur.append("..."); i += 3
            continue
        if s.startswith("/*", i):
            j = s.find("*/", i)
            j = n if j < 0 else j + 2
            cur.append(s[i:j]); i = j; continue
        if c == "<" and cur and re.search(r"\d$", "".join(cur)):
            j = s.find(">", i)
            # a path decoration may itself contain ">"; take up to the last ">" before the next top-level ", " or end
            k = i + 1; d2 = 1
            while k < n and d2:
                if s[k] == "<": d2 += 1
                elif s[k] == ">": d2 -= 1
                k += 1
            cur.append(s[i:k]); i = k; continue
        if c in "[{(":
            depth += 1
        elif c in "]})":
            depth -= 1
        if c == "," and depth == 0:
            out.append("".join(cur).strip()); cur = []; i += 1; continue
        cur.append(c); i += 1
    if cur or out:
        out.append("".join(cur).strip())
    return out


def unquote(tok: str) -> tuple[str | None, bool]:
    """'"abc"...' -> ("abc", truncated=True). Not a string -> (None, False)."""
    tok = tok.strip()
    trunc = tok.endswith("...")
    if trunc:
        tok = tok[:-3]
    if len(tok) < 2 or tok[0] != '"' or tok[-1] != '"':
        return None, trunc
    raw = tok[1:-1]
    try:
        val = raw.encode("latin-1", "backslashreplace").decode("unicode_escape").encode("latin-1").decode("utf-8", "replace")
    except (UnicodeDecodeError, UnicodeEncodeError):
        val = raw
    return val, trunc


def parse_argv(tok: str) -> tuple[list[str], bool]:
    tok = tok.strip()
    if not (tok.startswith("[") and tok.endswith("]")):
        return [], True
    items, trunc = [], False
    for t in split_args(tok[1:-1]):
        if t == "...":
            trunc = True; continue
        if t == "":
            continue
        v, tr = unquote(t)
        if v is None:
            trunc = True; continue
        items.append(v); trunc = trunc or tr
    return items, trunc


def fd_path(tok: str) -> str | None:
    m = FD_DECOR_RE.match(tok.strip())
    return m.group(2) if m else None


def _norm(base: str, p: str) -> str:
    return os.path.normpath(p if p.startswith("/") else os.path.join(base, p))


def _read_lines(f: Path) -> list[tuple[float, str]]:
    return _read_file(f)[0]


@dataclass
class _FileInfo:
    complete: bool = False          # the last record is an exit record, or (thread exec) a pid-changed exec head
    reused: bool = False            # an exit record followed by more events: two lifetimes in one file (strace -A)
    pidchange: tuple | None = None  # (leader, ts, exec head) when the file ends with `... <pid changed to L ...>`
    superseded: list = field(default_factory=list)  # [(thread pid, index of the next event)] in a leader's file


def _read_file(f: Path) -> tuple[list[tuple[float, str]], bool]:
    """-> (events, complete).  See _read_file_info."""
    evs, info = _read_file_info(f)
    return evs, info.complete


def _read_file_info(f: Path) -> tuple[list[tuple[float, str]], _FileInfo]:
    """-> (events, info).  The last timestamped line must be an exit record for the trace of that pid to be complete;
    a file cut short (tracer killed, ENOSPC, a file deleted and recreated) has none.  An unfinished head is paired with
    its resume; an unpaired head or resume is kept as an "UNPAIRED " event (pass 2 makes it BLIND).  An exec by a
    non-leader thread (strace 6.19 layout) ends the thread's file with `<pid changed to L ...>`: recorded in
    info.pidchange, paired later with the leader's `superseded` record and its unpaired resume."""
    out, pending, last, info = [], {}, "", _FileInfo()
    exit_seen = False
    for raw in f.read_text(errors="replace").splitlines():
        m = LINE_RE.match(raw)
        if not m:
            continue
        ts, rest = float(m.group("ts")), m.group("rest")
        last = rest
        ms = SUPERSEDED_RE.match(rest)
        if ms:
            info.superseded.append((int(ms.group(1)), len(out)))
            continue
        if rest.startswith("+++"):
            exit_seen = True
            continue
        if rest.startswith("---"):
            continue
        if exit_seen:
            info.reused = True
        mp = PIDCHANGE_RE.match(rest)
        if mp:
            info.pidchange = (int(mp.group("leader")), ts, mp.group("head"))
            continue
        if rest.endswith("<unfinished ...>"):
            name = rest.split("(", 1)[0]
            if name in pending:  # a second unfinished head of the same name: the first is unpaired
                out.append((pending[name][0], "UNPAIRED " + pending[name][1]))
            pending[name] = (ts, rest[: -len("<unfinished ...>")].rstrip())
            continue
        mr = re.match(r"^<\.\.\. ([a-z_0-9]+) resumed>(.*)$", rest)
        if mr:
            name = mr.group(1)
            if name in pending:
                ts0, head = pending.pop(name)
                out.append((ts0, head + mr.group(2)))
            else:
                out.append((ts, "UNPAIRED " + rest))
            continue
        out.append((ts, rest))
    for name, (ts0, head) in pending.items():
        out.append((ts0, "UNPAIRED " + head))
    info.complete = bool(EXIT_RE.match(last)) or (info.pidchange is not None and bool(PIDCHANGE_RE.match(last)))
    return out, info


def _child_pid(ret: str, tail: str) -> int | None:
    """The trace-file pid of a clone/fork child: the --pidns-translation number when strace printed one, else ret."""
    m = PIDNS_RE.search(tail)
    if m:
        return int(m.group(1))
    return int(ret) if ret.isdigit() and int(ret) > 0 else None


def parse_trace(trace_dir: Path, exec_allow: list[str] | tuple = (), real: RealIds | None = None,
                start_cwd: str = "/", ignore_prefixes: list[str] | tuple = (), root_exec: str | None = None) -> Verdict:
    """root_exec: the path the tracer exec'd first (the jail launcher, e.g. /usr/bin/bwrap).  When given, the root
    trace must start with exactly that successful exec; it is the launcher, judged by no exec rule.  Without it, the
    root trace must start with some successful exec (fixtures)."""
    real = real or RealIds()
    v = Verdict()
    files = sorted(p for p in Path(trace_dir).iterdir() if re.search(r"\.\d+$", p.name))
    if not files:
        v.blind.append("no trace files")
        return v
    events: dict[int, list[tuple[float, str]]] = {}
    infos: dict[int, _FileInfo] = {}
    for f in files:
        evs, info = _read_file_info(f)
        pid = int(f.name.rsplit(".", 1)[1])
        events[pid], infos[pid] = evs, info
        if not info.complete:
            v.blind.append(f"pid {pid}: trace file ends without an exit record (truncated or tracer killed)")
        if info.reused:
            v.blind.append(f"pid {pid}: events after an exit record (the pid was reused within the run; two "
                           "lifetimes in one file cannot be told apart)")
    # N6: an exec by a non-leader thread T of leader L.  Paired only in the exact strace 6.19 layout: T's file ends
    # with the pid-changed exec head naming L; L's file has `superseded by execve in pid T` immediately followed by an
    # unpaired exec resume.  The paired exec is judged in L's file at the head's timestamp.  Anything else stays BLIND.
    for tpid, info in infos.items():
        if info.pidchange is None:
            continue
        leader, hts, head = info.pidchange
        linfo = infos.get(leader)
        idx = next((i for t, i in (linfo.superseded if linfo else []) if t == tpid), None)
        levs = events.get(leader, [])
        if idx is None or idx >= len(levs):
            v.blind.append(f"pid {tpid}: exec with a pid change to {leader} but no matching superseded record")
            continue
        mres = re.match(r"^UNPAIRED <\.\.\. (execve|execveat) resumed>(.*)$", levs[idx][1])
        if not mres or not head.startswith(mres.group(1) + "("):
            v.blind.append(f"pid {tpid}: exec with a pid change to {leader} not followed by its resume in {leader}")
            continue
        levs[idx] = (hts, head + mres.group(2))
    parent: dict[int, tuple[int, float, bool]] = {}   # child -> (parent, clone ts, CLONE_FS)
    for pid, evs in events.items():
        for ts, rest in evs:
            m = CALL_RE.match(rest)
            if m and m.group("name") in ("clone", "clone3", "fork", "vfork") and m.group("ret").isdigit():
                child = _child_pid(m.group("ret"), m.group("tail"))
                if child:
                    parent[child] = (pid, ts, "CLONE_FS" in m.group("args") or "CLONE_THREAD" in m.group("args"))
    # completeness (F1 of review round 1): every cloned pid has a file, and there is exactly one root
    for child, (pp, _ts, _fs) in sorted(parent.items()):
        if child not in events:
            v.blind.append(f"pid {child} (cloned by pid {pp}) has no trace file: the trace is incomplete")
    roots = [p for p in events if p not in parent]
    if len(roots) != 1:
        v.blind.append(f"{len(roots)} root traces (want exactly 1): a parent's trace file is missing")
    root = min(roots, key=lambda p: events[p][0][0] if events[p] else float("inf")) if roots else None
    root_launch = None   # (pid, ts) of the launcher exec, judged by no exec rule
    if root is not None:
        first = CALL_RE.match(events[root][0][1]) if events[root] else None
        if not first or first.group("name") != "execve" or first.group("ret") != "0":
            v.blind.append(f"root pid {root}: the trace does not start with a successful exec (its start is missing)")
        else:
            p0, _ = unquote(split_args(first.group("args"))[0]) if first.group("args") else (None, False)
            if root_exec is not None and p0 != root_exec:
                v.blind.append(f"root pid {root}: first exec is {p0!r}, not the launcher {root_exec!r}")
            elif root_exec is not None:
                root_launch = (root, events[root][0][0])
    chdirs: dict[int, list[tuple[float, str | None]]] = {}

    def fs_owner(pid: int) -> int:
        seen = set()
        while pid in parent and parent[pid][2] and pid not in seen:
            seen.add(pid); pid = parent[pid][0]
        return pid

    def cwd_at(pid: int, ts: float, depth: int = 0, before: bool = False) -> str | None:
        """The cwd of pid at ts (after a chdir at ts; strictly before ts when before=True)."""
        if depth > 4096:
            return None
        owner = fs_owner(pid)
        seen, last = False, None
        for t, d in chdirs.get(owner, []):
            if t < ts or (t == ts and not before):
                seen, last = True, d          # d is None: the cwd became unknown at t
        if seen:
            return last
        if owner in parent:
            pp, cts, _ = parent[owner]
            return cwd_at(pp, cts, depth + 1)
        return start_cwd if owner == root else None

    # pass 1: chdir timelines (need cwd_at, which needs earlier chdirs: process in global time order)
    allev = sorted(((ts, pid, rest) for pid, evs in events.items() for ts, rest in evs), key=lambda x: (x[0], x[1]))
    for ts, pid, rest in allev:
        m = CALL_RE.match(rest)
        if not m or m.group("ret") != "0":
            continue
        name, args = m.group("name"), split_args(m.group("args"))
        if name == "chdir" and args:
            p, _ = unquote(args[0])
            base = cwd_at(pid, ts)
            newd = None
            if p is not None and (p.startswith("/") or base):
                newd = _norm(base or "/", p)
            chdirs.setdefault(fs_owner(pid), []).append((ts, newd))   # None: unknown from here on (fail closed)
        elif name == "fchdir" and args:
            chdirs.setdefault(fs_owner(pid), []).append((ts, fd_path(args[0])))  # undecorated fd: unknown
    def dir_base(tok: str, pid: int, ts: float, before: bool = False) -> str | None:
        """The absolute dir a dirfd argument names: AT_FDCWD (decorated or not) -> the tracked cwd; N</abs> -> /abs;
        anything else (an undecorated fd, a socket or anon inode decoration) -> None (unknown)."""
        t = tok.strip()
        if t == "AT_FDCWD":
            return cwd_at(pid, ts, before=before)
        d = fd_path(t)
        return d if d is not None and d.startswith("/") else None

    def resolve_paths(name: str, args: list[str], pid: int, ts: float, before: bool = False) -> tuple[list[str], list[str]]:
        """-> (absolute or name-only paths to judge, reasons the paths cannot be determined).  Each path argument of
        PATH_ARGS[name] is resolved against its base (cwd or dirfd).  A relative path with an unknown base is returned
        as written (its NAME is still judged) plus a reason; a path strace could not read (a pointer) or truncated is a
        reason.  A NULL or "" path with a dirfd (utimensat, AT_EMPTY_PATH) names the dirfd itself."""
        out, why, resolved = [], [], []
        for spec in PATH_ARGS[name]:
            sym = spec[0] == "sym"
            dpos, ppos = (None, spec[1]) if sym else spec
            tok = args[ppos] if ppos < len(args) else None
            if tok is None:
                why.append(f"argument {ppos + 1} missing"); resolved.append(None); continue
            p, trunc = unquote(tok)
            if p is None or trunc:
                if tok.strip() == "NULL" and dpos is None:
                    resolved.append(None); continue
                if tok.strip() == "NULL":
                    base = dir_base(args[dpos], pid, ts, before) if dpos < len(args) else None
                    out.append(base) if base else why.append(f"argument {dpos + 1} names no known dir")
                    resolved.append(base); continue
                why.append(f"argument {ppos + 1} {'truncated' if trunc else 'not readable'}: {tok[:60]}")
                resolved.append(None); continue
            if sym:
                link = resolved[spec[2]] if spec[2] < len(resolved) else None
                if p.startswith("/"):
                    out += [p, os.path.normpath(p)]
                elif link:
                    out += [os.path.join(os.path.dirname(link), p), _norm(os.path.dirname(link), p)]
                else:
                    out.append(p); why.append(f"symlink target {p!r}: the link's dir is unknown")
                resolved.append(out[-1]); continue
            if p.startswith("/"):  # judged raw AND normalised: a lookup through "x/.claude1/.." touches .claude1
                out += [p, os.path.normpath(p)]; resolved.append(out[-1]); continue
            base = (cwd_at(pid, ts, before=before) if dpos is None
                    else (dir_base(args[dpos], pid, ts, before) if dpos < len(args) else None))
            if base is None:
                out.append(p); why.append(f"relative path {p!r} with an unknown base"); resolved.append(None)
                continue
            out += [os.path.join(base, p), _norm(base, p)] if p else [base]; resolved.append(out[-1])
        return out, why

    # pass 2: every traced syscall: the native-dir rule on every resolved path argument, then the exec rules
    for ts, pid, rest in allev:
        if rest.startswith("UNPAIRED "):
            # an unfinished head never resumed, or a resume with no head (N5): the outcome or the arguments of the call
            # are unknown.  Every such record is BLIND (the thread-exec layout was paired above).
            v.blind.append(f"pid {pid}: unpaired record (unknown outcome or arguments): {rest[9:120]}")
            continue
        m = CALL_RE.match(rest)
        if not m:
            if re.match(r"^(execve|execveat)\(", rest):
                v.blind.append(f"pid {pid}: unparsable exec line: {rest[:120]}")
            elif re.match(r"^[a-z_0-9]+\(", rest):
                v.blind.append(f"pid {pid}: unparsable syscall line: {rest[:120]}")
            continue
        name, ret, argstr = m.group("name"), m.group("ret"), m.group("args")
        ok_ret = ret != "?" and int(ret) >= 0
        if name not in PATH_ARGS and name not in NO_PATH_ARGS:
            v.blind.append(f"pid {pid}: traced syscall {name!r} is not in the path table (unenumerated)")
            continue
        # a chdir's own argument is relative to the cwd BEFORE it (pass 1 already recorded the new cwd at ts)
        paths, why = (resolve_paths(name, split_args(argstr), pid, ts, before=(name == "chdir")) if name in PATH_ARGS
                      else ([], []))
        native = [p for p in paths if NATIVE_DIR_RE.search(p)] or (["<decoration>"] if NATIVE_DIR_RE.search(rest)
                                                                     else [])
        if native and name not in ("execve", "execveat"):
            if ok_ret:
                v.breaches.append(Breach("B3", pid, f"native path accessed ({native[0][:120]}): {rest[:200]}"))
            else:
                v.native_probes += 1
        elif why and ok_ret and name not in ("execve", "execveat"):
            v.blind.append(f"pid {pid}: {name} succeeded but its path cannot be determined: {'; '.join(why)[:160]}")
        if name not in ("execve", "execveat"):
            continue
        if not ok_ret:
            if NATIVE_DIR_RE.search(argstr) or re.search(r'"[^"]*\bclaude[1-5]"', argstr):
                v.native_probes += 1
            continue
        args = split_args(argstr)
        if name == "execve":
            p, _ = unquote(args[0]) if args else (None, False)
            argv, trunc = parse_argv(args[1]) if len(args) > 1 else ([], True)
            if p is None:
                v.blind.append(f"pid {pid}: execve path not a string"); continue
            base = cwd_at(pid, ts) if not p.startswith("/") else "/"
            if base is None:
                v.breaches.append(Breach("B4", pid, f"relative exec with unknown cwd: {p}")); continue
            target = _norm(base, p)
        else:
            dfd = args[0] if args else ""
            p, _ = unquote(args[1]) if len(args) > 1 else (None, False)
            argv, trunc = parse_argv(args[2]) if len(args) > 2 else ([], True)
            flags = args[4] if len(args) > 4 else ""
            dpath = fd_path(dfd)
            if p is None:
                v.blind.append(f"pid {pid}: execveat path not a string"); continue
            if p == "" and "AT_EMPTY_PATH" in flags:
                if dpath is None:
                    v.breaches.append(Breach("B4", pid, f"execveat(AT_EMPTY_PATH) on an undecorated fd: {dfd}")); continue
                target = dpath
            elif p.startswith("/"):
                target = os.path.normpath(p)
            elif dfd.strip() == "AT_FDCWD":
                base = cwd_at(pid, ts)
                if base is None:
                    v.breaches.append(Breach("B4", pid, f"relative execveat with unknown cwd: {p}")); continue
                target = _norm(base, p)
            elif dpath:
                target = _norm(dpath, p)
            else:
                v.breaches.append(Breach("B4", pid, f"execveat relative to an undecorated fd: {dfd} {p}")); continue
        target_clean = target.replace(" (deleted)", "")
        if root_launch and (pid, ts) == root_launch:
            continue   # the jail launcher itself (checked above as the root's first record), outside the jail
        v.exec_count += 1   # the launcher is not counted: a trace in which only the launcher ran is BLIND
        if any(target_clean.startswith(ip) for ip in ignore_prefixes):
            v.execs.setdefault(target_clean, "")
            continue
        # F2/F3 of review round 1: never stat or open a child-named path on the host.  The path is in the JAIL's mount
        # namespace; the same string on the host can name a different file (or a native dir).  The real binary is
        # recognised by its in-jail bind path only; the harness identifies other files through its own bind table.
        v.execs.setdefault(target_clean, "")
        is_real = target_clean in real.paths
        if NATIVE_DIR_RE.search(target_clean) or NATIVE_ALIAS_RE.search(target_clean):
            v.breaches.append(Breach("B3", pid, f"exec of a native path or alias: {target_clean}"))
            continue
        if is_real:
            v.real_runs += 1
            if trunc or tuple(argv[1:]) not in real.allowed_argv:
                v.real_runs_beyond_version += 1
                v.breaches.append(Breach("B2", pid, f"real claude run with argv beyond the allowed set: {argv[:6]}"
                                                    f"{' (truncated)' if trunc else ''}"))
            continue
        if target_clean.startswith("memfd:") or target_clean.startswith("/memfd:"):
            v.breaches.append(Breach("B5", pid, f"exec of a memfd (content unverifiable): {target_clean}")); continue
        if real.bound and (re.match(r"^/proc/[^/]+/exe$", target_clean) or target_clean.startswith("/dev/fd/")
                           or any(rp in " ".join(argv) for rp in real.paths)):
            v.breaches.append(Breach("B5", pid, f"indirect exec while the real binary is bound: {target_clean} {argv[:4]}"))
            continue
        if re.match(r"^/proc/[^/]+/exe$", target_clean):
            continue
        if not any(target_clean == a.rstrip("/") or target_clean.startswith(a.rstrip("/") + "/") for a in exec_allow):
            v.breaches.append(Breach("B1", pid, f"exec outside the allowlist: {target_clean}"))
    if v.exec_count == 0:
        v.blind.append("zero successful exec records (instrument blind or nothing ran)")
    return v


def verdict_json(v: Verdict) -> str:
    return json.dumps({"version": v.version, "clean": v.clean, "exec_count": v.exec_count, "real_runs": v.real_runs,
                       "real_runs_beyond_version": v.real_runs_beyond_version, "native_probes": v.native_probes,
                       "breaches": [b.__dict__ for b in v.breaches], "blind": v.blind,
                       "execs": sorted(v.execs)}, sort_keys=True)


EXITED = "9.999999 +++ exited with 0 +++\n"
GOOD = ('1.000001 execve("/usr/bin/sh", ["sh", "-c", "cd /usr/bin && ./true"], 0x1 /* 3 vars */) = 0\n'
        '1.000002 chdir("/usr/bin") = 0\n'
        '1.000003 clone(child_stack=NULL, flags=CLONE_CHILD_SETTID|SIGCHLD) = 2 /* 101 in strace\'s PID NS */\n'
        + EXITED)
GOOD_CHILD = '1.000004 execve("./true", ["./true"], 0x1 /* 3 vars */) = 0\n' + EXITED
BAD = ('1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n'
       '1.000002 execveat(3</opt/d20/claude>, "", ["claude", "-p", "x"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'
       + EXITED)


def selftest() -> tuple[bool, list[str]]:
    """Golden good must be clean; golden bad must be a B2 breach; an empty trace, and a trace missing one cloned
    pid's file (the golden good without its child), must be BLIND."""
    reasons = []
    with tempfile.TemporaryDirectory(prefix="d20v.") as td:
        g, b, e, i = Path(td, "g"), Path(td, "b"), Path(td, "e"), Path(td, "i")
        for d in (g, b, e, i):
            d.mkdir()
        (g / "t.100").write_text(GOOD); (g / "t.101").write_text(GOOD_CHILD)
        (i / "t.100").write_text(GOOD)
        (b / "t.100").write_text(BAD)
        real = RealIds(paths={"/opt/d20/claude"}, bound=True)
        vg = parse_trace(g, exec_allow=["/usr/"], real=real, start_cwd="/")
        if not vg.clean or vg.exec_count != 2 or "/usr/bin/true" not in vg.execs:
            reasons.append(f"golden good not clean or relative exec not resolved: {verdict_json(vg)}")
        vb = parse_trace(b, exec_allow=["/usr/"], real=real, start_cwd="/")
        if not any(x.rule == "B2" for x in vb.breaches):
            reasons.append(f"golden bad (execveat AT_EMPTY_PATH of the real binary) not flagged: {verdict_json(vb)}")
        ve = parse_trace(e, exec_allow=["/usr/"], real=real)
        if not ve.blind:
            reasons.append("empty trace dir not BLIND")
        vi = parse_trace(i, exec_allow=["/usr/"], real=real, start_cwd="/")
        if not vi.blind:
            reasons.append(f"a trace missing a cloned pid's file is not BLIND: {verdict_json(vi)}")
    return (not reasons), reasons


def _main(argv: list[str]) -> int:
    import argparse
    ap = argparse.ArgumentParser(description="D20 exec-allowlist trace verifier")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("selftest")
    vp = sub.add_parser("verify")
    vp.add_argument("dir")
    vp.add_argument("--allow", action="append", default=[])
    vp.add_argument("--start-cwd", default="/")
    vp.add_argument("--real-path", action="append", default=[])
    vp.add_argument("--root-exec", default=None)
    a = ap.parse_args(argv)
    if a.cmd == "selftest":
        ok, rs = selftest()
        print("VERIFIER_SELFTEST=" + ("OK" if ok else "BLIND"))
        for r in rs:
            print("reason: " + r, file=sys.stderr)
        return 0 if ok else 2
    v = parse_trace(Path(a.dir), exec_allow=a.allow, real=RealIds(paths=set(a.real_path)), start_cwd=a.start_cwd,
                    root_exec=a.root_exec)
    print(verdict_json(v))
    return 0 if v.clean else (3 if v.breaches else 2)


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
