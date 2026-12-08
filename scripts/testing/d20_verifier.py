#!/usr/bin/env python3
"""d20_verifier.py - exec-allowlist verifier of `strace -ff` traces (the MEASUREMENT half of D20 by construction).

Purpose: after a jailed child ran (scripts/testing/d20_jail.py), read the kernel trace of it and every descendant and
  prove that no process DID reach the asset (docs/qa/claude_live/THREAT_BOUNDARY.md). This is a POSITIVE allowlist,
  not a recogniser of bad spellings:
  - every SUCCESSFUL execve AND execveat (incl. AT_EMPTY_PATH through the `-y` fd decoration) is resolved to an
    absolute path (relative paths against a per-pid cwd tracked from chdir/fchdir and the clone parent, CLONE_FS shared);
  - B1 exec of a path outside the declared exec-allowed prefixes is a breach;
  - B2 exec of the real claude (by path, or a file whose sha256 is in the real-claude sha set) whose argv is not exactly
    [<any>, "--version"] (or another declared allowed argv) is a breach; a truncated argv ("...") counts as beyond;
  - B3 exec or successful path access of a native config dir (.claude-claude1..5, .claude1..5) is a breach; a FAILED
    access (ENOENT etc.) is counted as a native probe, not a breach (inside the jail those paths do not exist);
  - B4 a relative exec whose cwd cannot be resolved is a breach (fail closed);
  - B5 when the real binary is bound (C1 leg): exec through /proc/*/exe, /dev/fd/*, a memfd, or an argv naming the real
    path is a breach; without it, a memfd exec is a breach anyway (unverifiable content), /proc/self/exe is allowed.
  - B6 a trace with zero exec records, or a line that cannot be parsed, makes the verdict BLIND (never "clean").
Usage (library): v = parse_trace(trace_dir, exec_allow=[...prefixes], real=RealIds(...), start_cwd="/x")
Usage (CLI): python3 -I scripts/testing/d20_verifier.py selftest   -> exit 0 ok, 2 blind (golden good/bad needles)
            python3 -I scripts/testing/d20_verifier.py verify DIR --allow /usr/ --allow /proj/ --start-cwd /proj
Inputs: a dir of strace -ff output files (prefix.<pid>), traced with STRACE_ARGS below. Outputs: Verdict; CLI JSON.
Side-effects: reads trace files; hashes executed files only when their size matches a real-claude size.
Never executes anything. Dependencies: Python 3.10+.
Cross-references: scripts/testing/d20_jail.py, scripts/testing/test_d20_verifier.py, scripts/testing/live_claude_matrix.py.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

VERIFIER_VERSION = "d20-verifier/1"
STRACE_ARGS = ["-ff", "-qq", "-y", "-ttt", "-s", "4096",
               "-e", "trace=execve,execveat,chdir,fchdir,clone,clone3,fork,vfork,%file"]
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
    paths: set[str] = field(default_factory=set)          # absolute paths of the real binary (in jail and host)
    sha256s: set[str] = field(default_factory=set)
    sizes: set[int] = field(default_factory=set)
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
    out, pending = [], {}
    for raw in f.read_text(errors="replace").splitlines():
        m = LINE_RE.match(raw)
        if not m:
            continue
        ts, rest = float(m.group("ts")), m.group("rest")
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
    return out


def parse_trace(trace_dir: Path, exec_allow: list[str] | tuple = (), real: RealIds | None = None,
                start_cwd: str = "/", ignore_prefixes: list[str] | tuple = ()) -> Verdict:
    real = real or RealIds()
    v = Verdict()
    files = sorted(p for p in Path(trace_dir).iterdir() if re.search(r"\.\d+$", p.name))
    if not files:
        v.blind.append("no trace files")
        return v
    events: dict[int, list[tuple[float, str]]] = {}
    for f in files:
        events[int(f.name.rsplit(".", 1)[1])] = _read_lines(f)
    parent: dict[int, tuple[int, float, bool]] = {}   # child -> (parent, clone ts, CLONE_FS)
    for pid, evs in events.items():
        for ts, rest in evs:
            m = CALL_RE.match(rest)
            if m and m.group("name") in ("clone", "clone3", "fork", "vfork") and m.group("ret").isdigit():
                child = int(m.group("ret"))
                if child > 0:
                    parent[child] = (pid, ts, "CLONE_FS" in m.group("args") or "CLONE_THREAD" in m.group("args"))
    roots = [p for p in events if p not in parent]
    root = min(roots, key=lambda p: events[p][0][0] if events[p] else float("inf")) if roots else None
    chdirs: dict[int, list[tuple[float, str]]] = {}

    def fs_owner(pid: int) -> int:
        seen = set()
        while pid in parent and parent[pid][2] and pid not in seen:
            seen.add(pid); pid = parent[pid][0]
        return pid

    def cwd_at(pid: int, ts: float, depth: int = 0) -> str | None:
        if depth > 4096:
            return None
        owner = fs_owner(pid)
        last = None
        for t, d in chdirs.get(owner, []):
            if t <= ts:
                last = d
        if last is not None:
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
            if p is not None:
                newd = _norm(base, p) if (p.startswith("/") or base) else None
                if newd:
                    chdirs.setdefault(fs_owner(pid), []).append((ts, newd))
        elif name == "fchdir" and args:
            p = fd_path(args[0])
            if p:
                chdirs.setdefault(fs_owner(pid), []).append((ts, p))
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
        v.exec_count += 1
        target_clean = target.replace(" (deleted)", "")
        if any(target_clean.startswith(ip) for ip in ignore_prefixes):
            v.execs.setdefault(target_clean, "")
            continue
        sha = ""
        try:
            st = os.stat(target_clean)
            if st.st_size in real.sizes:
                with open(target_clean, "rb") as fh:
                    sha = hashlib.sha256(fh.read()).hexdigest()
        except OSError:
            pass
        v.execs.setdefault(target_clean, sha)
        is_real = target_clean in real.paths or (sha and sha in real.sha256s)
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


GOOD = ('1.000001 execve("/usr/bin/sh", ["sh", "-c", "cd /usr/bin && ./true"], 0x1 /* 3 vars */) = 0\n'
        '1.000002 chdir("/usr/bin") = 0\n'
        '1.000003 clone(child_stack=NULL, flags=CLONE_CHILD_SETTID|SIGCHLD) = 101\n')
GOOD_CHILD = '1.000004 execve("./true", ["./true"], 0x1 /* 3 vars */) = 0\n'
BAD = ('1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n'
       '1.000002 execveat(3</opt/d20/claude>, "", ["claude", "-p", "x"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n')


def selftest() -> tuple[bool, list[str]]:
    """Golden good must be clean; golden bad must be a B2 breach; an empty trace must be BLIND."""
    reasons = []
    with tempfile.TemporaryDirectory(prefix="d20v.") as td:
        g, b, e = Path(td, "g"), Path(td, "b"), Path(td, "e")
        for d in (g, b, e):
            d.mkdir()
        (g / "t.100").write_text(GOOD); (g / "t.101").write_text(GOOD_CHILD)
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
    a = ap.parse_args(argv)
    if a.cmd == "selftest":
        ok, rs = selftest()
        print("VERIFIER_SELFTEST=" + ("OK" if ok else "BLIND"))
        for r in rs:
            print("reason: " + r, file=sys.stderr)
        return 0 if ok else 2
    v = parse_trace(Path(a.dir), exec_allow=a.allow, real=RealIds(paths=set(a.real_path)), start_cwd=a.start_cwd)
    print(verdict_json(v))
    return 0 if v.clean else (3 if v.breaches else 2)


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
