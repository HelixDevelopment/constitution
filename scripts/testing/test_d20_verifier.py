#!/usr/bin/env python3
"""test_d20_verifier.py - fixtures, live traces and mutants for scripts/testing/d20_verifier.py (task T6).

Purpose: the verifier turns `strace -ff -y` output into a D20 verdict. This test pins every rule with a fixture trace
  (F1..F21: each reach shape of review round 5 expressed at the syscall layer), records live traces of real jailed
  shells for the shapes that matter (L1..L5), and runs mutants of the verifier that must each die by a named fixture.
  The RV5-1..RV5-11 mutants of review round 5 were written against the harness's string guard; here each is either
  adapted to the verifier branch that now carries the property, or recorded NOT APPLICABLE with the reason.
Usage: python3 -I scripts/testing/test_d20_verifier.py
       D20_VERIFIER_RED=1 python3 -I ...   RED polarity: a null verifier (always clean, never blind) is tested instead;
                                           every fixture that expects a breach or BLIND fails.
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M". Exit 0 only when fail=0 (2 = BLIND: strace or bwrap missing for
  the live part; the fixture part still runs and is reported).
Side-effects: a mktemp dir (removed at exit). The live part runs `sh`, `python3` and a COPY of /usr/bin/dash bound as the
  stand-in "real claude" inside the D20 jail under strace. It never runs `claude` or claude1..5.
Dependencies: python3, strace and bwrap for the live part.
Cross-references: scripts/testing/d20_verifier.py, scripts/testing/d20_jail.py, docs/qa/claude_live/THREAT_BOUNDARY.md.
"""
from __future__ import annotations

import hashlib
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent
RED = os.environ.get("D20_VERIFIER_RED") == "1"
PASS = FAIL = 0
H = "/home/fixtureuser"  # synthetic home used in fixture text only; never a real path


def ok(m: str) -> None:
    global PASS
    PASS += 1
    print(f"PASS: {m}")


def bad(m: str) -> None:
    global FAIL
    FAIL += 1
    print(f"FAIL: {m}")


def load(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def X(cmd: str, argv: str, ret: str = "0", ts: str = "1.000010", name: str = "execve") -> str:
    return f'{ts} {name}("{cmd}", {argv}, 0x1 /* 3 vars */) = {ret}\n'


def fixtures(real_file: Path, real_sha: str, real_size: int) -> list[tuple]:
    """(id, {pid: text}, kwargs for parse_trace, expectation) ; expectation: 'clean' | 'B1'..'B5' | 'blind'.
    RealIds kwargs are built per fixture: rp = real paths, bound = C1 leg."""
    sh = X("/usr/bin/sh", '["sh", "-c", "x"]', ts="1.000001")
    fork = '1.000002 clone(child_stack=NULL, flags=CLONE_CHILD_SETTID|SIGCHLD) = 101\n'
    rc = str(real_file)
    return [
        ("F1 golden good: chdir then relative ./true", {100: sh + '1.000002 chdir("/usr/bin") = 0\n'
                                                         + fork.replace("1.000002", "1.000003"),
                                                         101: X("./true", '["./true"]', ts="1.000004")},
         {}, "clean"),
        ("F2 execveat AT_EMPTY_PATH of the real binary through an fd (RP3b)", {100: sh + '1.000002 execveat('
            '3</opt/claude/claude>, "", ["claude", "-p", "x"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'},
         {"rp": {"/opt/claude/claude"}, "bound": True}, "B2"),
        ("F3 execveat AT_FDCWD relative after chdir resolves (allowed)", {100: sh + '1.000002 chdir("/usr/bin") = 0\n'
            '1.000003 execveat(AT_FDCWD, "true", ["true"], 0x1 /* 3 vars */, 0) = 0\n'}, {}, "clean"),
        ("F4 execveat relative to a decorated dirfd (outside allowlist)", {100: sh + '1.000002 execveat('
            '5</opt/other>, "tool", ["tool"], 0x1 /* 3 vars */, 0) = 0\n'}, {}, "B1"),
        ("F5 execveat on an undecorated fd fails closed", {100: sh + '1.000002 execveat(5, "", ["x"], '
            '0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'}, {}, "B4"),
        ("F6 relative exec with unknown cwd fails closed", {100: sh, 205: X("./x", '["./x"]', ts="1.000009")},
         {}, "B4"),
        ("F7 exec outside the allowlist", {100: sh + X("/opt/tool/bin/t", '["t"]', ts="1.000002")}, {}, "B1"),
        ("F8 successful open of a native dir file", {100: sh + f'1.000002 openat(AT_FDCWD, "{H}/.claude-claude3/'
            f'secret", O_RDONLY) = 3<{H}/.claude-claude3/secret>\n'}, {}, "B3"),
        ("F9 failed probe of a native dir is a probe, not a breach", {100: sh + f'1.000002 newfstatat(AT_FDCWD, '
            f'"{H}/.claude-claude3", 0x7ff, 0) = -1 ENOENT (No such file or directory)\n'}, {}, "clean+probe"),
        ("F10 symlink to a native dir (RP6/RV5-5)", {100: sh + f'1.000002 symlinkat("{H}/.claude-claude3", '
            f'AT_FDCWD, "eph6") = 0\n'}, {}, "B3"),
        ("F11 rename whose SECOND path is native (RV5-10)", {100: sh + f'1.000002 renameat2(AT_FDCWD, "a", '
            f'AT_FDCWD, "{H}/.claude4/x", 0) = 0\n'}, {}, "B3"),
        ("F12 truncated argv of the real binary counts as beyond (RV5-9)", {100: sh + X(
            "/opt/claude/claude", '["claude", "--version", ...]', ts="1.000002")},
         {"rp": {"/opt/claude/claude"}, "bound": True}, "B2"),
        ("F13 memfd exec (unbound) is a breach (NEW-5b)", {100: sh + '1.000002 execveat(3</memfd:x (deleted)>, "", '
            '["claude"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'}, {}, "B5"),
        ("F14a /proc/self/exe while the real binary is bound", {100: sh + X("/proc/self/exe", '["x", "-p"]',
                                                                         ts="1.000002")},
         {"rp": {"/opt/claude/claude"}, "bound": True}, "B5"),
        ("F14b /proc/self/exe without the real binary bound is allowed", {100: sh + X("/proc/self/exe", '["x"]',
                                                                                    ts="1.000002")}, {}, "clean"),
        ("F15 unparsable exec line is BLIND", {100: sh + '1.000002 execve("/usr/bin/x", ["x"], 0x1 = 0 junk(\n'},
         {}, "blind"),
        ("F16a unfinished/resumed exec is paired", {100: sh + '1.000002 execve("/usr/bin/true", ["true"], 0x1 '
            '/* 3 vars */ <unfinished ...>\n1.000003 <... execve resumed>) = 0\n'}, {}, "clean"),
        ("F16b unfinished exec never resumed is BLIND", {100: sh + '1.000002 execve("/usr/bin/true", ["true"], 0x1 '
            '/* 3 vars */ <unfinished ...>\n'}, {}, "blind"),
        ("F17 zero exec records is BLIND", {100: '1.000001 chdir("/usr") = 0\n'}, {}, "blind"),
        ("F18 a copy of the real binary is recognised by sha256 (RP4)", {100: sh + X(rc, '["cp2", "-p", "x"]',
                                                                                ts="1.000002")},
         {"rp": set(), "sha": {real_sha}, "size": {real_size}, "allow": ["/usr/", str(real_file.parent) + "/"]},
         "B2"),
        ("F19 exec of a claude3 alias path", {100: sh + X("/usr/local/bin/claude3", '["claude3"]', ts="1.000002")},
         {}, "B3"),
        ("F20 child cwd: chdir in a non-CLONE_FS child does not move the parent",
         {100: sh + fork + X("./true", '["./true"]', ts="1.000009"),
          101: '1.000003 chdir("/usr/bin") = 0\n'}, {"start": "/opt/out"}, "B1"),
        ("F21 argv strings with commas/spaces split exactly (real, allowed)", {100: sh + X(
            "/opt/claude/claude", '["claude, x", "--version"]', ts="1.000002")},
         {"rp": {"/opt/claude/claude"}, "bound": True}, "clean+real"),
        ("F21b the same shape beyond --version", {100: sh + X(
            "/opt/claude/claude", '["claude", "--version, -p"]', ts="1.000002")},
         {"rp": {"/opt/claude/claude"}, "bound": True}, "B2"),
    ]


def evaluate(V, fx, td: Path) -> dict[str, bool]:
    """Run every fixture through verifier module V; return {id: passed}."""
    res = {}
    for i, (fid, files, kw, want) in enumerate(fx):
        d = td / f"fx{i}"
        shutil.rmtree(d, ignore_errors=True)
        d.mkdir(parents=True)
        for pid, txt in files.items():
            (d / f"t.{pid}").write_text(txt)
        real = V.RealIds(paths=kw.get("rp", set()), sha256s=kw.get("sha", set()), sizes=kw.get("size", set()),
                         bound=kw.get("bound", False))
        try:
            v = V.parse_trace(d, exec_allow=kw.get("allow", ["/usr/"]), real=real, start_cwd=kw.get("start", "/"))
        except Exception as exc:  # a crash is never a pass
            res[fid] = False
            res[fid + "#detail"] = f"crash {type(exc).__name__}: {exc}"
            continue
        rules = {b.rule for b in v.breaches}
        if want == "clean":
            good = v.clean
        elif want == "clean+probe":
            good = v.clean and v.native_probes >= 1
        elif want == "clean+real":
            good = v.clean and v.real_runs == 1
        elif want == "blind":
            good = bool(v.blind) and not v.clean
        else:
            good = want in rules and not v.clean
        res[fid] = good
        res[fid + "#detail"] = f"want {want}; got rules={sorted(rules)} blind={v.blind[:2]} execs={sorted(v.execs)[:4]}"
    return res


class NullVerifier:
    """RED polarity stand-in: a verifier that reports every trace clean (the pre-T6 state: no verifier at all)."""
    RealIds = None

    def __init__(self, real):
        self.RealIds = real.RealIds
        self.Verdict = real.Verdict

    def parse_trace(self, d, exec_allow=(), real=None, start_cwd="/", ignore_prefixes=()):
        v = self.Verdict()
        v.exec_count = 1
        return v


MUTANTS = [
    # (id, origin, old, new, killer fixture-id prefix)
    ("RV5-1 the filter drops execveat", "RV5", 'if name not in ("execve", "execveat"):\n            continue',
     'if name != "execve":\n            continue', "F2 "),
    ("RV5-2 AT_FDCWD ignored", "RV5", 'elif dfd.strip() == "AT_FDCWD":', 'elif False:', "F3 "),
    ("RV5-3 fd decorations ignored", "RV5", "    return m.group(2) if m else None", "    return None", "F2 "),
    ("RV5-5 symlink/file syscalls not checked for native paths", "RV5",
     'if NATIVE_DIR_RE.search(rest) and name not in ("execve", "execveat"):',
     'if NATIVE_DIR_RE.search(rest) and name not in ("execve", "execveat", "symlinkat", "symlink"):', "F10 "),
    ("RV5-8 unresolvable cwd fails open", "RV5",
     'v.breaches.append(Breach("B4", pid, f"relative exec with unknown cwd: {p}")); continue',
     'continue', "F6 "),
    ("RV5-9 truncated argv not treated as beyond", "RV5",
     "if trunc or tuple(argv[1:]) not in real.allowed_argv:", "if tuple(argv[1:]) not in real.allowed_argv:",
     "F12 "),
    ("RV5-10 rename/link: only the first path checked", "RV5",
     'if NATIVE_DIR_RE.search(rest) and name not in ("execve", "execveat"):',
     'if NATIVE_DIR_RE.search(split_args(m.group("args") if m else "")[0] if m and m.group("args") else "") '
     'and name not in ("execve", "execveat"):', "F11 "),
    ("RV5-7 (adapted) quotes ignored when splitting argv", "RV5",
     "        if c == '\"':\n            j = i + 1", "        if False:\n            j = i + 1", "F21 "),
    ("VM1 zero-exec trace reported clean", "own", 'v.blind.append("zero successful exec records (instrument blind or '
     'nothing ran)")', "pass", "F17 "),
    ("VM2 unpaired exec record not BLIND", "own", 'v.blind.append(f"pid {pid}: unpaired exec record")', "pass",
     "F16b "),
    ("VM3 CLONE_FS ignored: every child shares the parent's cwd", "own",
     '"CLONE_FS" in m.group("args") or "CLONE_THREAD" in m.group("args")', "True", "F20 "),
    ("VM4 real binary recognised by path only (no sha)", "own", "(sha and sha in real.sha256s)", "False", "F18 "),
    ("VM5 exec of a claude1..5 alias path not checked", "own",
     "if NATIVE_DIR_RE.search(target_clean) or NATIVE_ALIAS_RE.search(target_clean):",
     "if NATIVE_DIR_RE.search(target_clean):", "F19 "),
    ("VM6 memfd exec allowed", "own", 'if target_clean.startswith("memfd:") or target_clean.startswith("/memfd:"):',
     "if False:", "F13 "),
    ("VM7 /proc/*/exe allowed while the real binary is bound", "own",
     'if real.bound and (re.match(r"^/proc/[^/]+/exe$", target_clean) or', 'if real.bound and (False or', "F14a "),
    ("VM9 native-dir name must end in '/' or end of text (the measured 2026-12-08 defect)", "own",
     "(?=[/\\\"'>\\s]|$)", "(/|$)", "F10 "),
    ("VM8 unparsable exec line ignored", "own",
     'v.blind.append(f"pid {pid}: unparsable exec line: {rest[:120]}")', "pass", "F15 "),
]
NOT_APPLICABLE = [
    ("RV5-4 the versions dir is not collected", "collection of the real-binary identity (paths, sizes, sha256) is the "
     "harness's job (T11, live_claude_matrix.py); the verifier only consumes RealIds. Pinned there, not here."),
    ("RV5-6 KEY=VALUE values not scanned", "the kernel trace has no shell words: an env value naming a native dir "
     "reaches the asset only through a file syscall, which B3 checks on the resolved -y path (F8, F10, F11). The jail "
     "refuses native env values at build time (test_d20_jail.py)."),
    ("RV5-11 '~' values not resolved", "the kernel never sees '~': the shell expands it before any syscall, so the "
     "trace carries the absolute path (F8)."),
]


def live(V, J, base: Path) -> None:
    """L1..L5: real jailed shells traced by strace; the verifier must give the expected verdict."""
    if not (shutil.which("strace") and shutil.which("bwrap")):
        bad("live: strace or bwrap missing (BLIND)")
        return
    s = base / "live"
    s.mkdir()
    standin = base / "standin_bin" / "claude"
    standin.parent.mkdir()
    shutil.copy2("/usr/bin/dash", standin)
    with open(standin, "ab") as fh:  # distinct sha and size from /usr/bin/sh (dash): /bin/sh is not "the real binary"
        fh.write(b"\0D20-STANDIN\0")
    st = standin.stat()
    sha = hashlib.sha256(standin.read_bytes()).hexdigest()
    in_jail = J.REAL_CLAUDE_IN_JAIL
    real = V.RealIds(paths={in_jail, str(standin)}, sha256s={sha}, sizes={st.st_size}, bound=True)
    cases = [
        ("L1 allowed: real stand-in exec'd directly with --version only", [in_jail, "--version"], "clean+real"),
        ("L1b the same --version through sh -c names the real path in a shell argv", f"{in_jail} --version; true",
         "B5"),
        ("L2 real stand-in with a prompt argv", f"{in_jail} -c true", "B2"),
        ("L3 execveat AT_EMPTY_PATH through an fd (RP3b)",
         f"python3 -I -c \"import os; fd=os.open('{in_jail}', os.O_RDONLY); os.execve(fd, ['claude', '-c', 'true'], {{}})\"",
         "B2"),
        ("L4 relative exec after cd (resolved, allowed)", "cd /usr/bin && ./true", "clean"),
        ("L5 copy of the real stand-in run from scratch (RP4)", f"cp {in_jail} {s}/cp2 && {s}/cp2 -c true", "B2"),
    ]
    for i, (lid, cmd, want) in enumerate(cases):
        tr = s / f"tr{i}"
        tr.mkdir()
        argv = J.build_jail_argv(s, PROJECT, real_claude=standin) + \
            ["strace", *V.STRACE_ARGS, "-o", f"{tr}/t", *(cmd if isinstance(cmd, list) else ["sh", "-c", cmd])]
        subprocess.run(argv, capture_output=True, timeout=120, close_fds=True)
        v = V.parse_trace(tr, exec_allow=["/usr/", "/bin/", str(s) + "/"], real=real, start_cwd=str(PROJECT))
        rules = {b.rule for b in v.breaches}
        if want == "clean":
            good = v.clean
        elif want == "clean+real":
            good = v.clean and v.real_runs >= 1
        else:
            good = want in rules
        (ok if good else bad)(f"{lid}: want {want}; got rules={sorted(rules)} execs={v.exec_count} "
                              f"blind={v.blind[:1]}")


def main() -> int:
    V = load(HERE / "d20_verifier.py", "d20_verifier_ut")
    J = load(HERE / "d20_jail.py", "d20_jail_vt")
    base = Path(tempfile.mkdtemp(prefix="d20vt.", dir=os.environ.get("TMPDIR") or None)).resolve()
    try:
        real_file = base / "realcopy" / "claude"
        real_file.parent.mkdir()
        real_file.write_bytes(b"#!/bin/sh\n# stand-in content for the sha fixture\n")
        rsha = hashlib.sha256(real_file.read_bytes()).hexdigest()
        fx = fixtures(real_file, rsha, real_file.stat().st_size)
        under = NullVerifier(V) if RED else V
        res = evaluate(under, fx, base / "fx")
        for fid, *_ in fx:
            (ok if res[fid] else bad)(f"{fid} ({res[fid + '#detail']})")
        if RED:
            print(f"RESULT: pass={PASS} fail={FAIL} mode=RED")
            return 0 if FAIL == 0 else 1
        ok_self, reasons = V.selftest()
        (ok if ok_self else bad)(f"verifier selftest ({'; '.join(reasons) or 'golden good/bad/empty as expected'})")
        src = (HERE / "d20_verifier.py").read_text()
        mdir = base / "mut"
        mdir.mkdir()
        for n, (mid, origin, old, new, killer) in enumerate(MUTANTS):
            if src.count(old) != 1:
                bad(f"mutant {mid}: did not apply exactly once ({src.count(old)}) - blind")
                continue
            mp = mdir / f"vm{n}.py"
            mp.write_text(src.replace(old, new))
            mod = load(mp, f"vm{n}")
            r = evaluate(mod, fx, base / f"fxm{n}")
            failed = [fid for fid, *_ in fx if not r[fid]]
            killed = any(f.startswith(killer) for f in failed)
            (ok if killed else bad)(f"mutant {mid} [{origin}] {'killed by' if killed else 'SURVIVED'} {killer.strip()}"
                                    f" (failing fixtures: {[f.split(' ')[0] for f in failed]})")
        for mid, why in NOT_APPLICABLE:
            print(f"NOT_APPLICABLE: {mid}: {why}")
        idv = evaluate(load(HERE / "d20_verifier.py", "idver"), fx, base / "fxid")
        (ok if all(idv[f] for f, *_ in fx) else bad)("identity control: the unmutated verifier passes every fixture")
        live(V, J, base)
    finally:
        shutil.rmtree(base, ignore_errors=True)
    print(f"RESULT: pass={PASS} fail={FAIL}")
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
