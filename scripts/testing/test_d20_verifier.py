#!/usr/bin/env python3
"""test_d20_verifier.py - fixtures, live traces and mutants for scripts/testing/d20_verifier.py (task T6).

Purpose: the verifier turns `strace -ff -y` output into a D20 verdict. This test pins every rule with a fixture trace
  (F1..F23: each reach shape of review round 5 expressed at the syscall layer; C1..C7: trace completeness, review
  round 1 of the v2 vehicle, F1; C8..C16: thread/clone completeness, pid changes and reuse; R1..R27: round 3's
  resolution of every path argument against the cwd/dirfd; E7/E8: the documented lexical limits), records live traces
  of real jailed shells for the shapes that matter (L1..L8, strace OUTSIDE the jail; L8 is the live census of relative
  path syscalls inside a native-named cwd), and runs mutants of the verifier (own, RV5, and the reviewer's RX/NX rows)
  that must each die by a named fixture. Every fixture runs under a host-touch spy: the verifier may open only the trace files (review round 1,
  F2/F3) - any stat/open/listdir of another path fails that fixture.
  The RV5-1..RV5-11 mutants of review round 5 were written against the harness's string guard; here each is either
  adapted to the verifier branch that now carries the property, or recorded NOT APPLICABLE with the reason.
Usage: python3 -I scripts/testing/test_d20_verifier.py
       D20_VERIFIER_RED=1 python3 -I ...   RED polarity: a null verifier (always clean, never blind) is tested instead;
                                           every fixture that expects a breach or BLIND fails.
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M". Exit 0 only when fail=0 (2 = BLIND: strace or bwrap missing for
  the live part; the fixture part still runs and is reported).
Side-effects: a mktemp dir (removed at exit). The live part runs `sh`, `python3` and a COPY of /usr/bin/dash bound as the
  stand-in "real claude" inside the D20 jail under strace (strace outside the jail, the trace dir never bound into it).
  It never runs `claude` or claude1..5.
Dependencies: python3, strace and bwrap for the live part.
Cross-references: scripts/testing/d20_verifier.py, scripts/testing/d20_jail.py, docs/qa/claude_live/THREAT_BOUNDARY.md.
"""
from __future__ import annotations

import builtins
import dataclasses
import hashlib
import importlib.util
import io
import os
import re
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
# L8 program: run INSIDE the jail with cwd = the scratch; every path call after the chdir names only "f"/"g"/"d".
L8_PY = r"""
import os
os.mkdir("{s}/.claude1"); os.chdir("{s}/.claude1")
fd = os.open("f", os.O_CREAT | os.O_WRONLY, 0o600); os.close(fd)
os.stat("f"); os.lstat("f"); os.access("f", os.R_OK); os.chmod("f", 0o600); os.utime("f")
os.truncate("f", 0); os.rename("f", "g"); os.link("g", "h"); os.symlink("g", "l"); os.readlink("l")
os.listxattr("g"); os.mkdir("d"); os.rmdir("d"); os.unlink("h"); os.unlink("l")
dfd = os.open(".", os.O_RDONLY); os.stat("g", dir_fd=dfd); os.unlink("g", dir_fd=dfd); os.close(dfd)
"""


# Syscalls with no path argument that python may make after the chdir (excluded from the census by name; any OTHER
# successful syscall after the chdir is counted, so a path syscall missing from the verifier's table is caught).
L8_NOT_PATH = frozenset({"getcwd", "fchdir", "clone", "clone3", "fork", "vfork"})


def l8_census(files, V) -> set[str]:
    """Independent instrument for L8: the names of successful path syscalls after the chdir into the native dir, read
    from the raw lines by a separate regex (not the verifier's parser)."""
    names: set[str] = set()
    for f in files:
        after = False
        for line in f.read_text(errors="replace").splitlines():
            if 'chdir("' in line and line.rstrip().endswith("= 0") and ".claude1" in line:
                after = True
                continue
            m = re.match(r"^\d+\.\d+ ([a-z_0-9]+)\(.*\) += (\d+)", line)
            if after and m and m.group(1) not in L8_NOT_PATH:
                names.add(m.group(1))
    return names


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
    RealIds kwargs are built per fixture: rp = real paths, bound = C1 leg.  Every file gets an exit record appended
    (strace -q writes one per traced pid) unless kwargs "noexit" names its pid; "root" is parse_trace's root_exec."""
    sh = X("/usr/bin/sh", '["sh", "-c", "x"]', ts="1.000001")
    fork = '1.000002 clone(child_stack=NULL, flags=CLONE_CHILD_SETTID|SIGCHLD) = 101\n'
    rc = str(real_file)
    unk = '1.000002 fchdir(5) = 0\n'  # an undecorated fd: the cwd is unknown from here on
    hcd = f'1.000002 chdir("{H}") = 0\n'  # `cd "$HOME"` (the synthetic fixture home) before a relative operand
    thr = ('1.000003 clone3({flags=CLONE_VM|CLONE_FS|CLONE_FILES|CLONE_SIGHAND|CLONE_THREAD|CLONE_SYSVSEM, '
           'exit_signal=0}, 88) = 101\n')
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
        ("F6 relative exec after fchdir to an undecorated fd fails closed", {100: sh + unk + X("./x", '["./x"]',
                                                                                            ts="1.000009")},
         {}, "B4"),
        ("F6b fchdir to a decorated fd moves the cwd (RX1)", {100: sh + '1.000002 fchdir(5</usr/bin>) = 0\n'
                                                             + X("./true", '["./true"]', ts="1.000009")},
         {"allow": ["/usr/bin/"]}, "clean"),
        ("F6c relative execveat(AT_FDCWD) with unknown cwd fails closed (RX3)", {100: sh + unk + '1.000009 execveat('
            'AT_FDCWD, "x", ["x"], 0x1 /* 3 vars */, 0) = 0\n'}, {}, "B4"),
        ("F6d relative chdir resolves against the tracked cwd (RX4)", {100: sh + '1.000002 chdir("/usr") = 0\n'
            '1.000003 chdir("bin") = 0\n' + X("./true", '["./true"]', ts="1.000009")}, {"allow": ["/usr/bin/"]},
         "clean"),
        ("F6e relative chdir from an unknown cwd stays unknown", {100: sh + unk + '1.000003 chdir("bin") = 0\n'
            + X("./x", '["./x"]', ts="1.000009")}, {}, "B4"),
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
        ("F17b a trace in which only the launcher ran is BLIND (the jailed command never exec'd)",
         {100: X("/opt/launch/bw", '["bw"]', ts="1.000001")}, {"root": "/opt/launch/bw"}, "blind"),
        ("F18 a path that names the real binary on the HOST is not the real binary in the jail (F3)", {100: sh + X(
            rc, '["c", "-p", "hi"]', ts="1.000002")},
         {"rp": {"/opt/claude/claude"}, "sha": {real_sha}, "size": {real_size},
          "allow": ["/usr/", str(real_file.parent) + "/"]}, "clean+noreal"),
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
        ("F22 no host touch: an exec of an existing host file, a native open, a real-sized file (F2)", {100: sh + X(
            rc, '["c"]', ts="1.000002") + f'1.000003 openat(AT_FDCWD, "{H}/.claude-claude3/x", O_RDONLY) = -1 ENOENT '
            '(No such file or directory)\n'},
         {"rp": {"/opt/claude/claude"}, "sha": {real_sha}, "size": {real_size},
          "allow": ["/usr/", str(real_file.parent) + "/"]}, "clean+probe"),
        ("F23 execveat on the fd of a DELETED claude3 file is B3 (RX6)", {100: sh + '1.000002 execveat(3</tmp/s/claude3'
            ' (deleted)>, "", ["x"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'}, {"allow": ["/usr/", "/tmp/s/"]}, "B3"),
        # ---- completeness (review round 1 of the v2 vehicle, F1): a missing file is BLIND, never clean
        ("C1 a cloned pid without a trace file is BLIND", {100: sh + fork}, {}, "blind"),
        ("C2 a trace file without an exit record is BLIND", {100: sh + X("/usr/bin/true", '["true"]', ts="1.000002")},
         {"noexit": {100}}, "blind"),
        ("C3 two root traces are BLIND (a parent's file is missing)", {100: sh, 205: X("/usr/bin/true", '["true"]',
                                                                                      ts="1.000009")}, {}, "blind"),
        ("C4 the root trace must start with a successful exec", {100: '1.000001 chdir("/usr") = 0\n'
                                                                 + X("/usr/bin/true", '["true"]', ts="1.000002")},
         {}, "blind"),
        ("C5 a pidns-translated clone return names the child's file", {100: sh + '1.000002 clone(child_stack=NULL, '
            "flags=CLONE_CHILD_SETTID|SIGCHLD) = 2 /* 101 in strace's PID NS */\n",
                                                                         101: X("/usr/bin/true", '["true"]')},
         {}, "clean"),
        ("C5b a pidns-translated child whose file is missing is BLIND", {100: sh + '1.000002 clone(child_stack=NULL, '
            "flags=CLONE_CHILD_SETTID|SIGCHLD) = 2 /* 101 in strace's PID NS */\n",
                                                                           2: X("/usr/bin/true", '["true"]')},
         {}, "blind"),
        ("C6 the launcher exec (root_exec) is judged by no exec rule", {100: X("/opt/launch/bw", '["bw"]',
                                                                               ts="1.000001") + fork,
                                                                          101: X("/usr/bin/true", '["true"]')},
         {"root": "/opt/launch/bw"}, "clean"),
        ("C6b a root that does not start with the launcher exec is BLIND", {100: sh + fork,
                                                                           101: X("/usr/bin/true", '["true"]')},
         {"root": "/opt/launch/bw"}, "blind"),
        ("C7 killed and superseded exit records count as complete", {100: sh + fork + '1.000020 +++ killed by SIGKILL '
                                                                     '+++\n',
                                                                     101: X("/usr/bin/true", '["true"]') +
                                                                     '1.000021 +++ superseded by execve in pid 100 +++\n'},
         {"noexit": {100, 101}}, "clean"),
        # ---- documented LEXICAL limits (THREAT_BOUNDARY.md M1/M5 close them; the verifier does not): pinned so a rule
        #      change updates the documentation
        ("E7 LIMIT: an exec through a symlink in an allowlisted dir is judged by the link's name", {100: sh +
            '1.000002 symlinkat("/tmp/s/claude3", AT_FDCWD, "/tmp/s/zz") = 0\n' + X("/tmp/s/zz", '["zz"]',
                                                                                    ts="1.000003")},
         {"allow": ["/usr/", "/tmp/s/"]}, "clean"),
        ("E8 LIMIT: `ld.so <file>` is an exec of the loader, not of <file>", {100: sh + X(
            "/usr/lib64/ld-linux-x86-64.so.2", '["ld.so", "/tmp/s/claude3"]', ts="1.000002")}, {}, "clean"),
        # ---- review round 2 of the v2 vehicle, N1: EVERY path argument of EVERY traced path syscall is resolved
        #      against the tracked cwd / dirfd before the native-dir rule (class "path judged lexically").  The layouts
        #      are strace 6.19's, measured 2026-12-08: a relative mkdir prints `mkdir("x", 0777) = 0` with no
        #      decoration; an *at call prints `AT_FDCWD</abs/cwd>` with -y.
        ("R1 relative mkdir of a native name in the home (NEW-D)", {100: sh + hcd + '1.000003 mkdir(".claude-claude1",'
            ' 0777) = 0\n'}, {}, "B3"),
        ("R2 relative rename whose SOURCE is native (NEW-D)", {100: sh + hcd + '1.000003 rename(".claude-claude1", '
            '"renamed_dir") = 0\n'}, {}, "B3"),
        ("R3 relative rename whose TARGET is native", {100: sh + hcd + '1.000003 rename("x", ".claude2") = 0\n'},
         {}, "B3"),
        ("R4 relative chmod of a native name (NEW-E)", {100: sh + hcd + '1.000003 chmod(".claude1", 0700) = 0\n'},
         {}, "B3"),
        ("R5 relative newfstatat(AT_FDCWD) with no decoration (NEW-E stat)", {100: sh + hcd + '1.000003 newfstatat('
            'AT_FDCWD, ".claude1", {st_mode=S_IFDIR|0700, st_size=40, ...}, AT_SYMLINK_NOFOLLOW) = 0\n'}, {}, "B3"),
        ("R6 relative rmdir of a native name (NEW-E)", {100: sh + hcd + '1.000003 rmdir(".claude1") = 0\n'}, {}, "B3"),
        ("R7 mkdirat relative to a decorated dirfd", {100: sh + f'1.000003 mkdirat(3<{H}>, ".claude3", 0777) = 0\n'},
         {}, "B3"),
        ("R8 renameat2 into a decorated dirfd (second pair)", {100: sh + f'1.000003 renameat2(AT_FDCWD</tmp/s>, "a", '
            f'4<{H}>, ".claude5", 0) = 0\n'}, {}, "B3"),
        ("R9 relative symlink TARGET resolved against the link's dir", {100: sh + hcd + '1.000003 symlink(".claude2", '
            '"lnk") = 0\n'}, {}, "B3"),
        ("R10 a '..' path resolved after a chdir", {100: sh + f'1.000002 chdir("{H}/sub") = 0\n1.000003 mkdir('
            f'"../.claude4", 0777) = 0\n'}, {}, "B3"),
        ("R11 relative native mkdir that FAILED is a probe, not a breach", {100: sh + hcd + '1.000003 mkdir('
            '".claude1", 0777) = -1 EACCES (Permission denied)\n'}, {}, "clean+probe"),
        ("R12 successful relative path access with an unknown cwd is BLIND", {100: sh + unk + '1.000003 mkdir("x", '
            '0777) = 0\n'}, {}, "blind"),
        ("R13 a native name with an unknown cwd is a breach by its name", {100: sh + unk + '1.000003 mkdir('
            '".claude1", 0777) = 0\n'}, {}, "B3"),
        ("R14 successful relative access through an undecorated dirfd is BLIND", {100: sh + '1.000003 mkdirat(5, '
            '"x", 0777) = 0\n'}, {}, "blind"),
        ("R15 a successful path syscall whose path strace could not read is BLIND", {100: sh + '1.000003 openat('
            'AT_FDCWD</tmp>, 0x7ffd1000, O_RDONLY) = 3</usr/lib/x>\n'}, {}, "blind"),
        ("R16 a successful path syscall whose path is truncated is BLIND", {100: sh + hcd + '1.000003 mkdir("abc"...,'
            ' 0777) = 0\n'}, {}, "blind"),
        ("R17 an unknown traced syscall name is BLIND (the path table is the enumeration)", {100: sh + '1.000003 '
            'frobnicate_at(AT_FDCWD</tmp>, "x") = 0\n'}, {}, "blind"),
        ("R18 fanotify_mark: dirfd and path are arguments 4 and 5", {100: sh + f'1.000003 fanotify_mark(3, '
            f'FAN_MARK_ADD, FAN_OPEN, AT_FDCWD<{H}>, ".claude1") = 0\n'}, {}, "B3"),
        ("R19 inotify_add_watch: the path is argument 2, relative to the cwd", {100: sh + hcd + '1.000003 '
            'inotify_add_watch(3, ".claude1", IN_ALL_EVENTS) = 1\n'}, {}, "B3"),
        ("R20 relative link whose NEW path is native", {100: sh + hcd + '1.000003 link("f", ".claude-claude5") = 0\n'},
         {}, "B3"),
        ("R21 golden false: benign relative path syscalls in a scratch dir stay clean", {100: sh + '1.000002 chdir('
            '"/tmp/s") = 0\n1.000003 mkdir("work", 0777) = 0\n1.000004 symlink("../x", "lnk") = 0\n1.000005 '
            'getcwd("/tmp/s", 4096) = 7\n1.000006 newfstatat(AT_FDCWD</tmp/s>, "work", {st_mode=S_IFDIR|0755, ...}, 0)'
            ' = 0\n1.000007 utimensat(3</tmp/s/work>, NULL, NULL, 0) = 0\n'}, {}, "clean"),
        ("R22 AT_EMPTY_PATH: the dirfd IS the target", {100: sh + f'1.000003 newfstatat(4<{H}/.claude-claude2>, "", '
            '{st_mode=S_IFDIR|0700, ...}, AT_EMPTY_PATH) = 0\n'}, {}, "B3"),
        ("R24 the inherited cwd is inside a native dir: a relative mkdir resolves into it", {100: sh + '1.000003 '
            'mkdir("x", 0777) = 0\n'}, {"start": f"{H}/.claude-claude1"}, "B3"),
        ("R25 golden false: a dirfd-relative path with a known dirfd is resolved even when the cwd is unknown",
         {100: sh + unk + '1.000003 mkdirat(3</tmp/s>, "x", 0777) = 0\n'}, {}, "clean"),
        ("R27 a chdir's own argument is resolved against the cwd BEFORE it (here: a lookup of '..' inside a native "
         "dir)", {100: sh + '1.000003 chdir("..") = 0\n'}, {"start": f"{H}/.claude-claude1"}, "B3"),
        ("F24 a native dir named only by an fd decoration (fchdir) is B3", {100: sh + f'1.000003 fchdir(4<{H}/'
            '.claude-claude3>) = 0\n'}, {}, "B3"),
        ("R23 a 32-bit child's stat64 is resolved like stat", {100: sh + hcd + '1.000003 stat64(".claude3", '
            '{st_mode=S_IFDIR|0700, ...}) = 0\n'}, {}, "B3"),
        # ---- N5: every BLIND rule has its own fixture (and its own mutant below)
        ("C8 a missing trace file of a CLONE_THREAD child is BLIND (NX3)", {100: sh + '1.000002 clone3({flags='
            'CLONE_VM|CLONE_FS|CLONE_FILES|CLONE_SIGHAND|CLONE_THREAD|CLONE_SYSVSEM, exit_signal=0}, 88) = 101\n'},
         {}, "blind"),
        ("C9 a missing trace file of a CLONE_FS (no CLONE_THREAD) child is BLIND (NX3)", {100: sh + '1.000002 clone('
            'child_stack=0x1, flags=CLONE_FS|SIGCHLD) = 101\n'}, {}, "blind"),
        ("C10 an unfinished execveat never resumed is BLIND (NX4)", {100: sh + '1.000002 execveat(3</usr/bin/true>, '
            '"", ["true"], 0x1 /* 3 vars */, AT_EMPTY_PATH <unfinished ...>\n'}, {}, "blind"),
        ("C11 an execve resumed with no unfinished head and no superseded record is BLIND", {100: sh + '1.000003 '
            '<... execve resumed>) = 0\n'}, {}, "blind"),
        ("C12 a path syscall resumed with no unfinished head is BLIND", {100: sh + '1.000003 <... mkdir resumed>) = 0\n'},
         {}, "blind"),
        # ---- N6: strace 6.19's layout of an exec by a NON-leader thread (measured 2026-12-08, probes/threxec.py):
        #      the thread's file ends with `execve(...) <pid changed to L ...>`; the leader's file has
        #      `+++ superseded by execve in pid T +++` then `<... execve resumed>) = 0`.  The exec is judged at the
        #      leader, never skipped; any other shape stays BLIND.
        ("C13 an exec by a non-leader thread is paired and judged (allowed target: clean)",
         {100: sh + thr + '1.000020 +++ superseded by execve in pid 101 +++\n1.000021 <... execve resumed>) = 0\n',
          101: '1.000019 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */ <pid changed to 100 ...>\n'},
         {"noexit": {101}}, "clean"),
        ("C14 the same layout exec'ing outside the allowlist is B1 (the exec is judged, not skipped)",
         {100: sh + thr + '1.000020 +++ superseded by execve in pid 101 +++\n1.000021 <... execve resumed>) = 0\n',
          101: '1.000019 execve("/opt/tool/t", ["t"], 0x1 /* 3 vars */ <pid changed to 100 ...>\n'},
         {"noexit": {101}}, "B1"),
        ("C15 a pid-changed exec with no superseded record in the leader is BLIND",
         {100: sh + thr, 101: '1.000019 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */ <pid changed to 100 ...>\n'},
         {"noexit": {101}}, "blind"),
        # ---- N7: strace runs with -A (append): a reused pid writes a second lifetime into the same file; the
        #      verifier cannot tell the two cwd timelines apart, so it is BLIND, never silently merged.
        ("C16 a pid reused within the run (an exit record before more events) is BLIND",
         {100: sh + fork + '1.000030 clone(child_stack=NULL, flags=CLONE_CHILD_SETTID|SIGCHLD) = 101\n',
          101: X("/usr/bin/true", '["true"]', ts="1.000004") + '1.000005 +++ exited with 0 +++\n'
          + X("/usr/bin/true", '["true"]', ts="1.000031")}, {}, "blind"),
    ]


EXIT_REC = "9.999999 +++ exited with 0 +++\n"


class HostTouchSpy:
    """Records every path the code under test stats, opens, lists or reads outside `allowed` (the fixture dir; its
    ANCESTORS are allowed too: resolving the trace dir itself lstat()s them, which names no child path).
    Patched: os.stat/lstat/open/access/readlink/listdir/scandir, io.open/builtins.open.  The verifier may read only the
    trace files; any other host access is the F2 defect of review round 1 (a child-named path looked up on the host)."""
    NAMES = ("stat", "lstat", "open", "access", "readlink", "listdir", "scandir")

    def __init__(self, allowed: Path):
        self.allowed = str(allowed)
        self.touched: list[str] = []
        self.saved: dict = {}

    def _wrap(self, fn):
        def w(path=None, *a, **k):
            if isinstance(path, (str, bytes, os.PathLike)):
                ps = os.fsdecode(os.fspath(path))
                if not (ps == self.allowed or ps.startswith(self.allowed + "/")
                        or (ps.startswith("/") and (self.allowed + "/").startswith(ps.rstrip("/") + "/"))):
                    self.touched.append(ps)
            return fn(path, *a, **k) if path is not None else fn(*a, **k)
        return w

    def __enter__(self):
        for n in self.NAMES:
            self.saved[("os", n)] = getattr(os, n)
            setattr(os, n, self._wrap(getattr(os, n)))
        self.saved[("io", "open")] = io.open
        self.saved[("builtins", "open")] = builtins.open
        io.open = self._wrap(io.open)
        builtins.open = io.open
        return self

    def __exit__(self, *exc):
        for (mod, n), fn in self.saved.items():
            setattr({"os": os, "io": io, "builtins": builtins}[mod], n, fn)
        return False


def evaluate(V, fx, td: Path) -> dict[str, bool]:
    """Run every fixture through verifier module V under the host-touch spy; return {id: passed}."""
    res = {}
    fields = set(getattr(V.RealIds, "__dataclass_fields__", {}) or {})
    for i, (fid, files, kw, want) in enumerate(fx):
        d = td / f"fx{i}"
        shutil.rmtree(d, ignore_errors=True)
        d.mkdir(parents=True)
        for pid, txt in files.items():
            (d / f"t.{pid}").write_text(txt + ("" if pid in kw.get("noexit", ()) else EXIT_REC))
        rk = {"paths": kw.get("rp", set()), "bound": kw.get("bound", False)}
        # identity data the harness used to supply before review round 1 (host sha/size): passed only to a module that
        # still has the fields, so the pre-fix verifier is tested with the same inputs it was given (RED polarity)
        if "sha256s" in fields:
            rk.update(sha256s=kw.get("sha", set()), sizes=kw.get("size", set()))
        real = V.RealIds(**rk)
        pk = {"exec_allow": kw.get("allow", ["/usr/"]), "real": real, "start_cwd": kw.get("start", "/")}
        if "root" in kw:
            pk["root_exec"] = kw["root"]
        spy = HostTouchSpy(d.resolve())
        try:
            with spy:
                v = V.parse_trace(d.resolve(), **pk)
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
        elif want == "clean+noreal":
            good = v.clean and v.real_runs == 0
        elif want == "blind":
            good = bool(v.blind) and not v.clean
        else:
            good = want in rules and not v.clean
        if spy.touched:
            good = False
        res[fid] = good
        res[fid + "#detail"] = (f"want {want}; got rules={sorted(rules)} blind={v.blind[:2]} execs={sorted(v.execs)[:4]}"
                                + (f" HOST-TOUCH={spy.touched[:3]}" if spy.touched else ""))
    return res


class NullVerifier:
    """RED polarity stand-in: a verifier that reports every trace clean (the pre-T6 state: no verifier at all)."""
    RealIds = None

    def __init__(self, real):
        self.RealIds = real.RealIds
        self.Verdict = real.Verdict

    def parse_trace(self, d, exec_allow=(), real=None, start_cwd="/", ignore_prefixes=(), root_exec=None):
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
     'if native and name not in ("execve", "execveat"):',
     'if native and name not in ("execve", "execveat", "symlinkat", "symlink"):', "F10 "),
    ("RV5-8 unresolvable cwd fails open", "RV5",
     'v.breaches.append(Breach("B4", pid, f"relative exec with unknown cwd: {p}")); continue',
     'continue', "F6 "),
    ("RV5-9 truncated argv not treated as beyond", "RV5",
     "if trunc or tuple(argv[1:]) not in real.allowed_argv:", "if tuple(argv[1:]) not in real.allowed_argv:",
     "F12 "),
    ("RV5-10 rename/link: only the first path checked (F11's absolute second path is still seen in the line text, so "
     "the killer is R3, a RELATIVE native target)", "RV5",
     "        for spec in PATH_ARGS[name]:", "        for spec in PATH_ARGS[name][:1]:", "R3 "),
    ("RV5-7 (adapted) quotes ignored when splitting argv", "RV5",
     "        if c == '\"':\n            j = i + 1", "        if False:\n            j = i + 1", "F21 "),
    ("VM1 zero-exec trace reported clean", "own", 'v.blind.append("zero successful exec records (instrument blind or '
     'nothing ran)")', "pass", "F17b "),
    ("VM2 unpaired record not BLIND", "own",
     'v.blind.append(f"pid {pid}: unpaired record (unknown outcome or arguments): {rest[9:120]}")', "pass", "F16b "),
    ("VM3 CLONE_FS ignored: every child shares the parent's cwd", "own",
     '"CLONE_FS" in m.group("args") or "CLONE_THREAD" in m.group("args")', "True", "F20 "),
    ("VM5 exec of a claude1..5 alias path not checked", "own",
     "if NATIVE_DIR_RE.search(target_clean) or NATIVE_ALIAS_RE.search(target_clean):",
     "if NATIVE_DIR_RE.search(target_clean):", "F19 "),
    ("VM6 memfd exec allowed", "own", 'if target_clean.startswith("memfd:") or target_clean.startswith("/memfd:"):',
     "if False:", "F13 "),
    ("VM7 /proc/*/exe allowed while the real binary is bound", "own",
     'if real.bound and (re.match(r"^/proc/[^/]+/exe$", target_clean) or', 'if real.bound and (False or', "F14a "),
    ("VM9 native-dir name must end in '/' or end of text (the measured 2026-12-08 defect; with every path argument "
     "resolved, the decoration-only fd case F24 is the killer)", "own", "(?=[/\\\"'>\\s]|$)", "(/|$)", "F24 "),
    ("VM8 unparsable exec line ignored", "own",
     'v.blind.append(f"pid {pid}: unparsable exec line: {rest[:120]}")', "pass", "F15 "),
    # ---- review round 1 of the v2 vehicle: completeness (F1), no host touch (F2/F3), the reviewer's survivors
    ("VC1 a cloned pid without a trace file is not BLIND", "F1",
     '            v.blind.append(f"pid {child} (cloned by pid {pp}) has no trace file: the trace is incomplete")',
     "            pass", "C1 "),
    ("VC2 a file without an exit record is not BLIND", "F1",
     'v.blind.append(f"pid {pid}: trace file ends without an exit record (truncated or tracer killed)")', "pass", "C2 "),
    ("VC3 several root traces accepted", "F1", "    if len(roots) != 1:", "    if len(roots) == 0:", "C3 "),
    ("VC4 the root's first record is not checked", "F1",
     'v.blind.append(f"root pid {root}: the trace does not start with a successful exec (its start is missing)")',
     "pass", "C4 "),
    ("VC5 --pidns-translation ignored (the clone return names no file)", "F1", "    m = PIDNS_RE.search(tail)",
     "    m = None", "C5 "),
    ("VC6 the launcher exec judged by the exec rules", "F1",
     "            continue   # the jail launcher itself", "            pass   # the jail launcher itself", "C6 "),
    ("VC7 a root that is not the launcher accepted", "F1",
     "            if root_exec is not None and p0 != root_exec:", "            if False:", "C6b "),
    ("VH1 the verifier stats a child-named path on the host", "F2",
     '        v.execs.setdefault(target_clean, "")\n        is_real',
     '        os.path.exists(target_clean)\n        v.execs.setdefault(target_clean, "")\n        is_real', "F22 "),
    ("RX1 fchdir timeline dropped", "reviewer",
     "            chdirs.setdefault(fs_owner(pid), []).append((ts, fd_path(args[0])))  # undecorated fd: unknown",
     "            pass", "F6b "),
    ("RX3 relative execveat with unknown cwd resolved against /", "reviewer",
     '                    v.breaches.append(Breach("B4", pid, f"relative execveat with unknown cwd: {p}")); continue',
     '                    base = "/"', "F6c "),
    ("RX4 relative chdir ignored (cwd unchanged)", "reviewer",
     "            chdirs.setdefault(fs_owner(pid), []).append((ts, newd))   # None: unknown from here on (fail closed)",
     "            chdirs.setdefault(fs_owner(pid), []).append((ts, newd)) if p is None or p.startswith('/') else None",
     "F6d "),
    ("RX4b relative chdir turned into an unknown cwd", "reviewer",
     "            if p is not None and (p.startswith(\"/\") or base):",
     "            if p is not None and p.startswith(\"/\"):", "F6d "),
    ("RX6 ' (deleted)' not stripped from an fd path", "reviewer",
     '        target_clean = target.replace(" (deleted)", "")', "        target_clean = target", "F23 "),
    # ---- review round 2 of the v2 vehicle: the reviewer's mutants adopted as committed rows (RX2/RX5r/RX7 of round
    #      1 had no committed row; NX3/NX4 survived round 2).  Anchors are on the round-3 code, same property.
    ("RX2 native access counted only when ret == 0 (an fd return is a success)", "reviewer",
     'ok_ret = ret != "?" and int(ret) >= 0', 'ok_ret = ret != "?" and int(ret) == 0', "F8 "),
    ("RX5r real binary path match dropped", "reviewer", "is_real = target_clean in real.paths", "is_real = False",
     "F2 "),
    ("RX7 B4 for an undecorated AT_EMPTY_PATH fd -> skipped", "reviewer",
     'v.breaches.append(Breach("B4", pid, f"execveat(AT_EMPTY_PATH) on an undecorated fd: {dfd}")); continue',
     "continue", "F5 "),
    ("NX3 a missing trace file of a CLONE_THREAD/CLONE_FS child is not BLIND", "reviewer",
     "        if child not in events:", "        if child not in events and not _fs:", "C8 "),
    ("NX4 (adapted) an unpaired execveat no longer BLIND", "reviewer",
     'v.blind.append(f"pid {pid}: unpaired record (unknown outcome or arguments): {rest[9:120]}")',
     'v.blind.append(f"pid {pid}: unpaired record (unknown outcome or arguments): {rest[9:120]}") '
     'if not rest.startswith("UNPAIRED execveat") else None', "C10 "),
    ("NX5 root_exec mismatch accepted (any first exec is the launcher; verbatim reviewer row, same property as VC7)",
     "reviewer", "            if root_exec is not None and p0 != root_exec:", "            if False:", "C6b "),
    ("NX7 two roots accepted (only zero roots is BLIND; verbatim reviewer row, same property as VC3)", "reviewer",
     "    if len(roots) != 1:", "    if len(roots) < 1:", "C3 "),
    # ---- round 3 (structural, N1/N5/N6/N7): the resolver, the enumeration and the layouts, each with its killer
    ("RS1 relative paths not joined to the cwd (judged by name only)", "own",
     "            out += [os.path.join(base, p), _norm(base, p)] if p else [base]; resolved.append(out[-1])",
     "            out += [p]; resolved.append(out[-1])", "R24 "),
    ("RS2 an unknown traced syscall name skipped", "own",
     "        if name not in PATH_ARGS and name not in NO_PATH_ARGS:", "        if False:", "R17 "),
    ("RS3 a successful path syscall with an undeterminable path not BLIND", "own",
     '        elif why and ok_ret and name not in ("execve", "execveat"):', "        elif False:", "R12 "),
    ("RS4 a dirfd argument resolved as the cwd", "own",
     "            base = (cwd_at(pid, ts, before=before) if dpos is None",
     "            base = (cwd_at(pid, ts, before=before) if True", "R25 "),
    ("RS5 an unreadable or truncated path treated as no path", "own",
     '                why.append(f"argument {ppos + 1} {\'truncated\' if trunc else \'not readable\'}: {tok[:60]}")',
     "                pass", "R15 "),
    ("RS6 the native rule judges only the returned fd text (pre-round-3 behaviour)", "own",
     "        native = [p for p in paths if NATIVE_DIR_RE.search(p)] or",
     "        native = [] or", "R1 "),
    ("RS7 fanotify_mark's path read from the wrong argument", "own", '"fanotify_mark": ((3, 4),)',
     '"fanotify_mark": ((0, 1),)', "R18 "),
    ("RS8 the thread-exec pairing dropped (a pid-changed exec stays unjudged)", "own",
     "        levs[idx] = (hts, head + mres.group(2))", "        pass", "C14 "),
    ("RS9 a pid-changed exec head counted as a complete file without its pairing", "own",
     '            v.blind.append(f"pid {tpid}: exec with a pid change to {leader} but no matching superseded record")',
     "            pass", "C15 "),
    ("RS10 a reused pid (events after an exit record) accepted", "own",
     "        if info.reused:", "        if False:", "C16 "),
    ("RS11 a resume without a head accepted when it is not an exec", "own",
     "        if rest.startswith(\"UNPAIRED \"):", "        if rest.startswith(\"UNPAIRED \") and \"exec\" in rest:",
     "C12 "),
    ("RS12 a chdir's own argument resolved against the NEW cwd", "own",
     'pid, ts, before=(name == "chdir"))', 'pid, ts, before=False)', "R27 "),
]
NOT_APPLICABLE = [
    ("VM4 real binary recognised by path only (no sha)", "retired by review round 1 of the v2 vehicle (F2/F3): the "
     "verifier no longer hashes host files at all (a jail path is not a host path). The real binary is identified by "
     "its in-jail bind path (F2, L1-L3); a byte copy of it is found by the harness's bind-table scans "
     "(test_live_claude_matrix_jail.py J7, J12). F18 now pins the opposite property (no host identity)."),
    ("RV5-4 the versions dir is not collected", "collection of the real-binary identity (paths, sizes, sha256) is the "
     "harness's job (T11, live_claude_matrix.py); the verifier only consumes RealIds. Pinned there, not here."),
    ("RV5-6 KEY=VALUE values not scanned", "the kernel trace has no shell words: an env value naming a native dir "
     "reaches the asset only through a file syscall, which B3 checks on the resolved -y path (F8, F10, F11). The jail "
     "refuses native env values at build time (test_d20_jail.py)."),
    ("RV5-11 '~' values not resolved", "the kernel never sees '~': the shell expands it before any syscall, so the "
     "trace carries the absolute path (F8)."),
]


def live(V, J, base: Path) -> None:
    """L1..L7 and E9: real jailed shells, strace OUTSIDE the jail (the trace dir is never bound into it); the verifier
    must give the expected verdict."""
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
    in_jail = J.REAL_CLAUDE_IN_JAIL
    real = V.RealIds(paths={in_jail}, bound=True)   # identity = the in-jail bind path only (review round 1, F2/F3)
    trs = base / "traces"   # OUTSIDE the scratch: never bound into the jail (review round 1, F1)
    trs.mkdir()
    cases = [
        ("L1 allowed: real stand-in exec'd directly with --version only", [in_jail, "--version"], "clean+real"),
        ("L1b the same --version through sh -c names the real path in a shell argv", f"{in_jail} --version; true",
         "B5"),
        ("L2 real stand-in with a prompt argv", f"{in_jail} -c true", "B2"),
        ("L3 execveat AT_EMPTY_PATH through an fd (RP3b)",
         f"python3 -I -c \"import os; fd=os.open('{in_jail}', os.O_RDONLY); os.execve(fd, ['claude', '-c', 'true'], {{}})\"",
         "B2"),
        ("L4 relative exec after cd (resolved, allowed)", "cd /usr/bin && ./true", "clean"),
        # E9: the copy is made without the real path in any exec argv (a `cp /opt/claude/claude ...` IS caught: B5,
        # an argv naming the real path while it is bound); python builds the source path at run time.
        ("E9 LIMIT: a copy of the real stand-in made IN the run and run from scratch is judged by its path (the "
         "harness's bind-table scan identifies copies, J7/J12; in the C1 leg only `--version` runs)",
         f"python3 -I -c \"import shutil; shutil.copy('/opt/claude/' + 'claude', '{s}/cp2')\" && {s}/cp2 -c true",
         "clean+noreal"),
        ("L1c a cp that names the real path while it is bound is B5 (an argv naming the real path)",
         f"cp {in_jail} {s}/cp3 && {s}/cp3 -c true", "B5"),
        ("L6 the trace dir does not exist inside the jail: a child cannot delete its own trace (F1)",
         "ls -d {tr} || true; rm -f {tr}/t.* ; /usr/bin/true", "clean+files"),
        ("L7 a trace whose child file was removed after the run is BLIND (F1, live)", "/usr/bin/true; /usr/bin/true",
         "blind-after-rm"),
        # L8 (round 3, N1 control needle): after a chdir INTO a native-named scratch dir every path syscall names only
        # a RELATIVE path (no native text in the line). Every successful path syscall after the chdir must be a B3,
        # cross-checked against an independent census of the raw lines (l8_census).
        ("L8 relative path syscalls inside a native-named cwd are all B3 (live census of the path table)",
         ["python3", "-I", "-c", L8_PY.replace("{s}", "__S__")], "l8"),
    ]
    strace = shutil.which("strace")
    for i, (lid, cmd, want) in enumerate(cases):
        tr = trs / f"tr{i}"
        tr.mkdir()
        if isinstance(cmd, str):
            cmd = cmd.replace("{tr}", str(tr))
        else:
            cmd = [c.replace("__S__", str(s)) for c in cmd]
        fd = J.seccomp_memfd()
        try:
            jail = J.build_jail_argv(s, PROJECT, real_claude=standin, seccomp_fd=fd)
            argv = [strace, *V.STRACE_ARGS, "-o", f"{tr}/t", "--", *jail,
                    *(cmd if isinstance(cmd, list) else ["sh", "-c", cmd])]
            p = subprocess.run(argv, capture_output=True, timeout=120, close_fds=True, pass_fds=(fd,),
                               env={"PATH": "/usr/bin:/bin"})
        finally:
            os.close(fd)
        files = sorted(tr.iterdir())
        if want == "blind-after-rm":
            kids = [f for f in files if "execve(\"/usr/bin/true\"" in f.read_text(errors="replace")]
            if kids:
                kids[0].unlink()
        v = V.parse_trace(tr, exec_allow=["/usr/", "/bin/", str(s) + "/"], real=real, start_cwd=str(PROJECT),
                          root_exec=jail[0])
        rules = {b.rule for b in v.breaches}
        if want == "clean":
            good = v.clean
        elif want == "clean+real":
            good = v.clean and v.real_runs >= 1
        elif want == "clean+noreal":
            good = v.clean and v.real_runs == 0
        elif want == "clean+files":
            good = v.clean and len(files) >= 3 and b"No such file" in p.stdout + p.stderr
        elif want == "blind-after-rm":
            good = bool(v.blind) and not v.clean and len(files) >= 3
        elif want == "l8":
            census = l8_census(files, V)
            seen = {m.group(1) for b in v.breaches if b.rule == "B3"
                    for m in [re.search(r"\): ([a-z_0-9]+)\(", b.detail)] if m}
            good = len(census) >= 12 and census <= seen and not v.blind
            (ok if good else bad)(f"{lid}: census={sorted(census)} missing={sorted(census - seen)} "
                                  f"blind={v.blind[:1]} rc={p.returncode} err={p.stderr[-200:]!r}")
            continue
        else:
            good = want in rules
        (ok if good else bad)(f"{lid}: want {want}; got rules={sorted(rules)} execs={v.exec_count} files={len(files)} "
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
        try:
            live(V, J, base)
        except Exception as exc:  # noqa: BLE001 - a crash of the live part is a FAIL, never a pass
            bad(f"live part crashed: {type(exc).__name__}: {exc}")
    finally:
        shutil.rmtree(base, ignore_errors=True)
    print(f"RESULT: pass={PASS} fail={FAIL}")
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
