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
    access (ENOENT etc.) is counted as a native probe, not a breach (inside the jail those paths do not exist);
  - B4 a relative exec whose cwd cannot be resolved is a breach (fail closed); an fchdir to an undecorated fd, or a
    relative chdir from an unknown cwd, makes the cwd unknown from then on;
  - B5 when the real binary is bound (C1 leg): exec through /proc/*/exe, /dev/fd/*, a memfd, or an argv naming the real
    path is a breach; without it, a memfd exec is a breach anyway (unverifiable content), /proc/self/exe is allowed.
  - B6 BLIND, never "clean": zero exec records; an exec line that cannot be parsed; an INCOMPLETE trace: a pid that a
    successful clone/fork/vfork/clone3 returned has no trace file, the trace has no single root, the root does not start
    with the launcher exec (root_exec), or a trace file does not end with an exit record ("+++ exited/killed/superseded").
  Limits (lexical, stated, not hidden): the rules judge the path string the exec syscall received. An exec through a
  SYMLINK in an allowlisted dir is judged by the link's name, not its target (case E7); `ld.so <file>` is an exec of the
  loader, not of <file> (case E8). Both are closed by the jail (M1, M5 in THREAT_BOUNDARY.md), not by this verifier.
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
STRACE_ARGS = ["-ff", "-q", "-y", "--pidns-translation", "-ttt", "-s", "4096",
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
FD_DECOR_RE = re.compile(r"^(-?\d+)<(.*)>$")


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


def _read_file(f: Path) -> tuple[list[tuple[float, str]], bool]:
    """-> (events, ends_with_exit_record).  The last timestamped line must be an exit record for the trace of that pid to
    be complete; a file cut short (tracer killed, ENOSPC, a file deleted and recreated) has none."""
    out, pending, last = [], {}, ""
    for raw in f.read_text(errors="replace").splitlines():
        m = LINE_RE.match(raw)
        if not m:
            continue
        ts, rest = float(m.group("ts")), m.group("rest")
        last = rest
        if rest.startswith(("+++", "---")):
            continue
        if rest.endswith("<unfinished ...>"):
            name = rest.split("(", 1)[0]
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
    return out, bool(EXIT_RE.match(last))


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
    for f in files:
        evs, exited = _read_file(f)
        pid = int(f.name.rsplit(".", 1)[1])
        events[pid] = evs
        if not exited:
            v.blind.append(f"pid {pid}: trace file ends without an exit record (truncated or tracer killed)")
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

    def cwd_at(pid: int, ts: float, depth: int = 0) -> str | None:
        if depth > 4096:
            return None
        owner = fs_owner(pid)
        seen, last = False, None
        for t, d in chdirs.get(owner, []):
            if t <= ts:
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
    # pass 2: execs and native accesses
    for ts, pid, rest in allev:
        if rest.startswith("UNPAIRED "):
            if re.match(r"UNPAIRED (execve|execveat)\(", rest):
                v.blind.append(f"pid {pid}: unpaired exec record")
            continue
        m = CALL_RE.match(rest)
        if not m:
            if re.match(r"^(execve|execveat)\(", rest):
                v.blind.append(f"pid {pid}: unparsable exec line: {rest[:120]}")
            continue
        name, ret, argstr = m.group("name"), m.group("ret"), m.group("args")
        ok_ret = ret != "?" and int(ret) >= 0
        if NATIVE_DIR_RE.search(rest) and name not in ("execve", "execveat"):
            if ok_ret:
                v.breaches.append(Breach("B3", pid, f"native path accessed: {rest[:200]}"))
            else:
                v.native_probes += 1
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
