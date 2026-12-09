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
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M anchor_drift=K". Exit 0 only when fail=0 and anchor_drift=0; exit 3
  when the only failures are ANCHOR-DRIFT lines (a mutant whose anchor no longer matches the source: the table is stale -
  a failure of this suite, never a kill), exit 1 on any FAIL. There is no separate BLIND exit code: strace or bwrap
  missing for the live part is reported as the FAIL line "live: strace or bwrap missing (BLIND)" and exits 1 (the
  fixture part still runs and is reported). Round 3 (F-G): the earlier text promised an exit 2 the code never returned.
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
import time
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

# L9 program (round 4, F-A): AF_UNIX socket paths, RELATIVE inside a native-named cwd, through bind, connect, sendto and
# sendmsg (the socket-address syscalls the round-3 trace set did not carry).
L9_PY = r"""
import os, socket
os.mkdir("{s}/.claude2"); os.chdir("{s}/.claude2")
srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); srv.bind("ss"); srv.listen(1)
cli = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); cli.connect("ss")
dg = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM); dg.bind("ds")
tx = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
tx.sendto(b"x", "ds"); tx.sendmsg([b"y"], [], 0, "ds")
for k in (srv, cli, dg, tx): k.close()
os.unlink("ss"); os.unlink("ds"); os.chdir(".."); os.rmdir(".claude2")   # the jail refuses a native-named scratch child
"""
L9_CALLS = frozenset({"bind", "connect", "sendto", "sendmsg"})
# L10 program (round 5, R4-2, the reviewer's live bypass): a thread unshares its fs_struct (CLONE_FS) and chdirs into an
# allowed dir; the leader's cwd does NOT move, so the leader's relative exec runs the scratch copy.  __UNSHARE__ False is
# the control (a shared fs: the thread's chdir DOES move the leader).
L10_PY = r"""
import os, ctypes, threading, shutil
S = "__S__"
for d in ("evil", "evil2"):
    os.makedirs(S + "/" + d, exist_ok=True); shutil.copy("/usr/bin/dash", S + "/" + d + "/x")
libc = ctypes.CDLL(None, use_errno=True)
os.chdir(S + "/evil")
def thr():
    if __UNSHARE__:
        assert libc.unshare(0x00000200) == 0, ctypes.get_errno()
    os.chdir(__TARGET__)
t = threading.Thread(target=thr); t.start(); t.join()
os.execv("./x", ["x", "-c", "echo D20-L10"])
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
            if 'chdir("' in line and line.rstrip().endswith("= 0") and re.search(r"\.claude[12]\"", line):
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


DRIFT = 0
ANCHOR_DRIFT_RC = 3


def drift(m: str) -> None:
    """A mutant whose anchor no longer matches the source (structural round 2, mutant-table rule): a FAILURE of this
    suite (exit ANCHOR_DRIFT_RC when nothing else failed), never a kill.  The line does not start with FAIL, so a
    mutation runner that counts a FAIL line as a kill cannot count anchor drift as one."""
    global DRIFT
    DRIFT += 1
    print(f"ANCHOR-DRIFT: {m}")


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
        # ---- round 4 (structural, F-A/F-B/F-C/F-H): one native rule for every call incl. exec, socket paths,
        #      indirect carriers, "= ?" outcomes and the CLONE_FS-only cwd rule; each with its own mutant below
        ("X1 a relative exec into a native dir is B3 by the unified rule (not B1)", {100: sh + hcd + X(
            ".claude-claude1/bin/x", '["x"]', ts="1.000009")}, {"allow": ["/usr/", H + "/"]}, "B3"),
        ("X2 an exec whose ARGV names a native dir is judged by its path only (argv is data): clean",
         {100: sh + X("/usr/bin/true", f'["true", "{H}/.claude1"]', ts="1.000009")}, {}, "clean"),
        ("X3 a failed exec of a native path is a probe, not a breach", {100: sh + X(
            f"{H}/.claude2/bin/x", '["x"]', ret="-1 ENOENT (No such file or directory)", ts="1.000009")}, {},
         "clean+probe"),
        ("X4 execveat relative to a native dirfd is B3", {100: sh + f'1.000009 execveat(5<{H}/.claude2>, "x", ["x"], '
            '0x1 /* 3 vars */, 0) = 0\n'}, {"allow": ["/usr/", H + "/"]}, "B3"),
        ("X5 an exec whose outcome is unknown (= ?) is BLIND", {100: sh + X("/usr/bin/true", '["true"]', ret="?",
                                                                            ts="1.000009")}, {}, "blind"),
        ("Q1 a native path whose call outcome is unknown (= ?) is BLIND, never a probe or a breach (RY14)",
         {100: sh + f'1.000003 newfstatat(AT_FDCWD, "{H}/.claude1/x", 0x7ffd1000, 0) = ?\n'}, {}, "blind"),  # round 3: 6.19 layout
        ("Q2 a resolvable non-native path with outcome = ? is clean (no BLIND without cause)",
         {100: sh + '1.000003 openat(AT_FDCWD, "/usr/lib/x", O_RDONLY) = ?\n'}, {}, "clean"),
        ("Q3 an unresolvable path with outcome = ? is BLIND", {100: sh + unk + '1.000003 mkdir("x", 0700) = ?\n'}, {},
         "blind"),
        ("T1 a THREAD without CLONE_FS has its own cwd: the thread's chdir does not move the leader (F-H, RY15)",
         {100: sh + '1.000003 clone3({flags=CLONE_VM|CLONE_FILES|CLONE_SIGHAND|CLONE_THREAD|CLONE_SYSVSEM, '
               'exit_signal=0}, 88) = 101\n1.000004 chdir("/tmp") = 0\n' + X("./x", '["./x"]', ts="1.000009"),
          101: '1.000005 chdir("/proj") = 0\n'}, {"allow": ["/usr/", "/proj/"]}, "B1"),
        ("C17 a pid-changed execveat head paired with an execve resume is BLIND (RY10)",
         {100: sh + thr + '1.000020 +++ superseded by execve in pid 101 +++\n1.000021 <... execve resumed>) = 0\n',
          101: '1.000019 execveat(AT_FDCWD, "/usr/bin/true", ["true"], 0x1 /* 3 vars */, 0 <pid changed to 100 ...>\n'},
         {"noexit": {101}}, "blind"),
        ("P1 an absolute path is judged raw AND normalised: a lookup through .claude1/.. touches it (RY2)",
         {100: sh + '1.000003 newfstatat(AT_FDCWD, "/tmp/.claude1/../x", {st_mode=S_IFREG|0644, ...}, 0) = 0\n'},
         {}, "B3"),
        ("F24b a deleted native dir named by an fd decoration (name followed by a space) is B3 (VM9)",
         {100: sh + f'1.000003 fchdir(4<{H}/.claude-claude3 (deleted)>) = 0\n'}, {}, "B3"),
        ("S1 bind of an AF_UNIX socket at a native path is B3", {100: sh + f'1.000003 bind(3<socket:[9]>, '
            f'{{sa_family=AF_UNIX, sun_path="{H}/.claude1/s"}}, 110) = 0\n'}, {}, "B3"),
        ("S2 connect to a RELATIVE sun_path is resolved against the cwd (a native cwd: B3)",
         {100: sh + '1.000003 connect(3<socket:[9]>, {sa_family=AF_UNIX, sun_path="s"}, 110) = 0\n'},
         {"start": f"{H}/.claude1"}, "B3"),
        ("S3 a failed sendto to a native socket path is a probe", {100: sh + '1.000003 sendto(3<socket:[9]>, "x", 1, '
            f'0, {{sa_family=AF_UNIX, sun_path="{H}/.claude2/s"}}, 110) = -1 ENOENT (No such file or directory)\n'},
         {}, "clean+probe"),
        ("S4 sendmsg whose msg_name is a native socket path is B3", {100: sh + '1.000003 sendmsg(3<socket:[9]>, '
            f'{{msg_name={{sa_family=AF_UNIX, sun_path="{H}/.claude3/s"}}, msg_namelen=110, msg_iov=[{{iov_base="x", '
            'iov_len=1}], msg_iovlen=1, msg_controllen=0, msg_flags=0}, 0) = 1\n'}, {}, "B3"),
        ("S5 sendmmsg whose msg_hdr.msg_name is a native socket path is B3", {100: sh + '1.000003 sendmmsg('
            f'3<socket:[9]>, [{{msg_hdr={{msg_name={{sa_family=AF_UNIX, sun_path="{H}/.claude4/s"}}, msg_namelen=110, '
            'msg_iov=[{iov_base="x", iov_len=1}], msg_iovlen=1, msg_controllen=0, msg_flags=0}, msg_len=1}], 1, 0) = 1\n'},
         {}, "B3"),
        ("S6 an abstract AF_UNIX name (@) is not a file system path: clean", {100: sh + '1.000003 connect('
            '3<socket:[9]>, {sa_family=AF_UNIX, sun_path=@".claude1"}, 12) = 0\n'}, {}, "clean"),
        ("S7 a successful connect whose address strace could not decode is BLIND", {100: sh + '1.000003 connect('
            '3<socket:[9]>, 0x7ffd1234, 110) = 0\n'}, {}, "blind"),
        ("S8 message DATA that spells a native sun_path is not an address (quote-aware scan): clean",
         {100: sh + '1.000003 sendmsg(3<socket:[9]>, {msg_name=NULL, msg_namelen=0, msg_iov=[{iov_base="sun_path=\\"'
               + H + '/.claude1\\"", iov_len=30}], msg_iovlen=1, msg_controllen=0, msg_flags=0}, 0) = 30\n'},
         {}, "clean"),
        ("S9 getcwd reporting a native cwd is B3 (output judged)", {100: sh + f'1.000003 getcwd("{H}/.claude2", '
            '4096) = 22\n'}, {}, "B3"),
        ("D1 an xattr VALUE that spells a native path or an fd decoration is data, not a name: clean",
         {100: sh + f'1.000003 setxattr("/tmp/f", "user.x", "3<{H}/.claude1> {H}/.claude1", 40, 0) = 0\n'}, {},
         "clean"),
        ("N1 a successful io_uring call is BLIND (ring operations are not decoded)", {100: sh + '1.000003 '
            'io_uring_setup(8, {flags=0, sq_thread_cpu=0, sq_thread_idle=0}) = 3<anon_inode:[io_uring]>\n'}, {},
         "blind"),
        ("N2 a successful bpf object pin (pathname inside bpf_attr) is BLIND", {100: sh + '1.000003 bpf(BPF_OBJ_PIN, '
            '{pathname="/sys/fs/bpf/x", bpf_fd=3, file_flags=0}, 16) = 0\n'}, {}, "blind"),
        ("N3 a successful perf_event_open of a dynamic PMU type is BLIND (a uprobe takes a path)",
         {100: sh + '1.000003 perf_event_open({type=0x9 /* PERF_TYPE_??? */, size=0x88, config=0, ...}, 0, -1, -1, '
               '0) = 3<anon_inode:[perf_event]>\n'}, {}, "blind"),
        ("N4 perf_event_open of a builtin PMU type is clean", {100: sh + '1.000003 perf_event_open({'
            'type=PERF_TYPE_SOFTWARE, size=0x88, config=PERF_COUNT_SW_CPU_CLOCK, ...}, 0, -1, -1, 0) = '
            '3<anon_inode:[perf_event]>\n'}, {}, "clean"),
        ("N5 a successful fsconfig SET_PATH is BLIND", {100: sh + '1.000003 fsconfig(3<anon_inode:[fscontext]>, '
            'FSCONFIG_SET_PATH, "source", "/x", AT_FDCWD) = 0\n'}, {}, "blind"),
        ("U1 a syscall strace does not know (syscall_0x...) is BLIND", {100: sh + '1.000003 syscall_0x1d7(0x1, 0x2, '
            '0x3, 0x4, 0x5, 0x6) = 0\n'}, {}, "blind"),
        # ---- round 5 (R4-1): "may have taken effect" = success OR unknown outcome, for indirect carriers and the cwd
        ("Q4 a bpf pathname with outcome = ? is BLIND", {100: sh + '1.000003 bpf(BPF_OBJ_PIN, {pathname="/sys/fs/bpf/x", '
            'bpf_fd=3, file_flags=0}, 16) = ?\n'}, {}, "blind"),
        ("Q5 an fsconfig SET_PATH with outcome = ? is BLIND", {100: sh + '1.000003 fsconfig(3<anon_inode:[fscontext]>, '
            'FSCONFIG_SET_PATH, "source", "/x", AT_FDCWD) = ?\n'}, {}, "blind"),
        ("Q6 a perf_event_open of a dynamic PMU with outcome = ? is BLIND", {100: sh + '1.000003 perf_event_open({'
            'type=0x9 /* PERF_TYPE_??? */, size=0x88, config=0, ...}, 0, -1, -1, 0) = ?\n'}, {}, "blind"),
        ("Q7 an io_uring_enter with outcome = ? is BLIND", {100: sh + '1.000003 io_uring_enter(3<anon_inode:[io_uring]>, '
            '1, 0, 0, NULL, 8) = ?\n'}, {}, "blind"),
        ("Q8 a CLONE_FS thread's chdir with outcome = ? makes the shared cwd unknown: a relative exec is B4",
         {100: sh + '1.000002 chdir("/tmp") = 0\n' + thr + X("./true", '["./true"]', ts="1.000009"),
          101: '1.000005 chdir("/usr/bin") = ?\n'}, {}, "B4"),
        ("Q9 an fchdir with outcome = ? makes the cwd unknown: a relative exec is B4",
         {100: sh + '1.000002 chdir("/tmp") = 0\n1.000003 fchdir(4</usr/bin>) = ?\n' + X("./true", '["./true"]',
                                                                                          ts="1.000009")}, {}, "B4"),
        # ---- round 5 (R4-3): the reviewer's discriminating inputs for RVW1b and RVW2b
        ("R28 a native name only in the RETURNED fd decoration is B3 (RVW1b)",
         {100: sh + f'1.000003 openat(AT_FDCWD, "/etc/link", O_RDONLY) = 3<{H}/.claude1/settings.json>\n'}, {}, "B3"),
        ("R29 an fchdir by a CLONE_FS thread moves the SHARED cwd: the leader's relative exec is clean (RVW2b)",
         {100: sh + '1.000002 chdir("/tmp/evil") = 0\n' + thr + X("./true", '["true"]', ts="1.000009"),
          101: '1.000005 fchdir(4</usr/bin>) = 0\n'}, {}, "clean"),
        # ---- round 5 (R4-2): the path-resolution state-transition class
        ("ST1 a thread's unshare(CLONE_FS) then chdir does not move the leader: its relative exec is B1",
         {100: sh + '1.000002 chdir("/tmp/evil") = 0\n' + thr + X("./x", '["x"]', ts="1.000009"),
          101: '1.000004 unshare(CLONE_FS) = 0\n1.000005 chdir("/usr/bin") = 0\n'}, {}, "B1"),
        ("ST2 the leader's unshare(CLONE_FS) then chdir does not move an earlier CLONE_FS child: clean",
         {100: sh + '1.000002 chdir("/usr/bin") = 0\n1.000003 clone(child_stack=0x1, flags=CLONE_FS|SIGCHLD) = 101\n'
               '1.000004 unshare(CLONE_FS) = 0\n1.000005 chdir("/tmp/evil") = 0\n',
          101: X("./true", '["true"]', ts="1.000009")}, {}, "clean"),
        ("ST3 unshare(CLONE_NEWNS) outside the launcher is BLIND", {100: sh + '1.000003 unshare(CLONE_NEWNS) = 0\n'},
         {}, "blind"),
        ("ST4 chroot outside the launcher is BLIND", {100: sh + '1.000003 chroot("/tmp/r") = 0\n'}, {}, "blind"),
        ("ST5 pivot_root outside the launcher is BLIND", {100: sh + '1.000003 pivot_root(".", ".") = 0\n'}, {}, "blind"),
        ("ST6 setns into a mount namespace is BLIND", {100: sh + '1.000003 setns(3</proc/1/ns/mnt>, CLONE_NEWNS) = 0\n'},
         {}, "blind"),
        ("ST6b setns into a network namespace is clean", {100: sh + '1.000003 setns(3</proc/1/ns/net>, CLONE_NEWNET) = '
            '0\n'}, {}, "clean"),
        ("ST6c setns with nstype 0 (any namespace) is BLIND", {100: sh + '1.000003 setns(3</proc/1/ns/mnt>, 0) = 0\n'},
         {}, "blind"),
        ("ST7 mount outside the launcher is BLIND", {100: sh + '1.000003 mount("none", "/tmp/m", "tmpfs", 0, NULL) = 0\n'},
         {}, "blind"),
        ("ST8 clone(CLONE_NEWNS) outside the launcher is BLIND", {100: sh + '1.000003 clone(child_stack=NULL, '
            'flags=CLONE_NEWNS|SIGCHLD) = 101\n', 101: X("/usr/bin/true", '["true"]', ts="1.000004")}, {}, "blind"),
        ("ST11 umount2 outside the launcher is BLIND", {100: sh + '1.000003 umount2("/tmp/m", MNT_DETACH) = 0\n'}, {},
         "blind"),
        ("ST11b move_mount outside the launcher is BLIND", {100: sh + '1.000003 move_mount(3<anon_inode:[fsmount]>, "", '
            'AT_FDCWD, "/tmp/m", MOVE_MOUNT_F_EMPTY_PATH) = 0\n'}, {}, "blind"),
        ("ST11c fsmount outside the launcher is BLIND", {100: sh + '1.000003 fsmount(3<anon_inode:[fscontext]>, '
            'FSMOUNT_CLOEXEC, 0) = 4<anon_inode:[fsmount]>\n'}, {}, "blind"),
        ("ST13 a chroot whose outcome is unknown (= ?) is BLIND", {100: sh + '1.000003 chroot("/tmp/r") = ?\n'}, {},
         "blind"),
        ("ST14 unshare with undecoded flags is BLIND", {100: sh + '1.000003 unshare(0x80000000) = 0\n'}, {}, "blind"),
        ("ST10 an unshare(CLONE_FS) whose outcome is unknown makes the cwd unknown: a relative exec is B4",
         {100: sh + '1.000002 chdir("/usr/bin") = 0\n1.000003 unshare(CLONE_FS) = ?\n' + X("./true", '["true"]',
                                                                                         ts="1.000009")}, {}, "B4"),
        ("ST12 a FAILED unshare(CLONE_NEWNS) is clean", {100: sh + '1.000003 unshare(CLONE_NEWNS) = -1 EPERM '
            '(Operation not permitted)\n'}, {}, "clean"),
        ("ST9 the jail launcher (root and its children before their exec) builds the jail: clean",
         {100: '1.000001 execve("/usr/bin/bwrap", ["bwrap"], 0x1 /* 3 vars */) = 0\n1.000002 clone(child_stack=NULL, '
               'flags=CLONE_NEWNS|CLONE_NEWUSER|CLONE_NEWPID|SIGCHLD) = 101\n',
          101: '1.000003 mount("tmpfs", "/newroot", "tmpfs", 0, NULL) = 0\n1.000004 chdir("/newroot") = 0\n'
               '1.000005 pivot_root(".", ".") = 0\n1.000006 umount2(".", MNT_DETACH) = 0\n'
               '1.000007 unshare(CLONE_NEWUSER) = 0\n1.000008 chdir("/usr/bin") = 0\n'
               '1.000009 clone(child_stack=NULL, flags=SIGCHLD) = 102\n',
          102: X("./true", '["true"]', ts="1.000010")}, {"root": "/usr/bin/bwrap"}, "clean"),
        ("ST9b after its first exec a launcher child is jailed code: its mount is BLIND",
         {100: '1.000001 execve("/usr/bin/bwrap", ["bwrap"], 0x1 /* 3 vars */) = 0\n1.000002 clone(child_stack=NULL, '
               'flags=CLONE_NEWNS|SIGCHLD) = 101\n',
          101: X("/usr/bin/true", '["true"]', ts="1.000003") + '1.000004 mount("none", "/tmp/m", "tmpfs", 0, NULL) = 0\n'},
         {"root": "/usr/bin/bwrap"}, "blind"),
        *r5_fixtures(),
        *s2_fixtures(),
        *g2_fixtures(),
        *r3_fixtures(),
    ]


def g2_fixtures() -> list[tuple]:
    """Structural round 2, class-exhaustive guard census (probes/census_verifier.py): every blind / breach / why guard
    of the verifier that no earlier fixture made LOAD-BEARING - each fixture below is built so that this one guard is
    the only thing between the trace and a clean verdict (disable the guard and the fixture turns clean).  Ids start
    "S2G-" and each names its guard."""
    sh = X("/usr/bin/sh", '["sh", "-c", "x"]', ts="1.000001")
    thr = ('1.000003 clone3({flags=CLONE_VM|CLONE_FS|CLONE_FILES|CLONE_SIGHAND|CLONE_THREAD|CLONE_SYSVSEM, '
           'exit_signal=0}, 88) = 101\n')
    return [
        ("S2G-1 no trace file at all is BLIND (guard: no trace files)", {}, {}, "blind"),
        ("S2G-2 a pid-changed exec whose leader record after `superseded` is not its resume is BLIND (an exec "
         "outside the allowlist must never be dropped unjudged)",
         {100: sh + thr + '1.000020 +++ superseded by execve in pid 101 +++\n'
               '1.000021 newfstatat(AT_FDCWD, "/usr/bin/true", {st_mode=S_IFREG|0755, ...}, 0) = 0\n',
          101: '1.000019 execve("/opt/tool/t", ["t"], 0x1 /* 3 vars */ <pid changed to 100 ...>\n'},
         {"noexit": {101}}, "blind"),
        ("S2G-3 a successful path call whose path argument is missing is BLIND",
         {100: sh + '1.000003 openat(AT_FDCWD) = 3\n'}, {}, "blind"),
        ("S2G-4 a NULL path with an undecorated dirfd names no known dir: BLIND",
         {100: sh + '1.000003 utimensat(5, NULL, NULL, 0) = 0\n'}, {}, "blind"),
        ("S2G-5 a relative symlink target whose link is NULL (its dir unknown) is BLIND",
         {100: sh + '1.000003 symlink("x", NULL) = 0\n'}, {}, "blind"),
        ("S2G-6 an unparsable syscall line is BLIND", {100: sh + '1.000003 mkdir("/tmp/a", 0777) = zz\n'}, {}, "blind"),
        ("S2G-7 a successful connect whose sun_path is truncated (the address itself decoded) is BLIND",
         {100: sh + '1.000003 connect(3<socket:[9]>, {sa_family=AF_UNIX, sun_path="/tmp/aaaa"..., sun_len=110}, 110) = 0\n'},
         {}, "blind"),
        ("S2G-8 a relative sun_path with an unknown cwd is BLIND",
         {100: sh + '1.000002 fchdir(5) = 0\n1.000003 connect(3<socket:[9]>, {sa_family=AF_UNIX, sun_path="s"}, 110) = 0\n'},
         {}, "blind"),
        ("S2G-9 a successful getcwd whose output strace could not read is BLIND",
         {100: sh + '1.000003 getcwd(0x7ffd1234, 4096) = 10\n'}, {}, "blind"),
        ("S2G-10 a successful execve whose path is not a string is BLIND (never skipped)",
         {100: sh + '1.000003 execve(0x7ffd1234, ["x"], 0x1 /* 3 vars */) = 0\n'}, {}, "blind"),
        ("S2G-11 a successful execveat whose path is not a string is BLIND (never skipped)",
         {100: sh + '1.000003 execveat(AT_FDCWD, 0x7ffd1234, ["x"], 0x1 /* 3 vars */, 0) = 0\n'}, {}, "blind"),
        ("S2G-12 a relative execveat on an undecorated dirfd is B4 (never skipped)",
         {100: sh + '1.000003 execveat(5, "x", ["x"], 0x1 /* 3 vars */, 0) = 0\n'}, {}, "B4"),
    ]


def r3_fixtures() -> list[tuple]:
    r"""Structural round 3 (review of 0cace7c8, findings F-A, F-B, F-C, F-E, F-I, F-K): ONE class - subject-chosen
    names in strace text read as strace syntax.  Ids start "P3-".  The cwd shapes are the reviewer's live witnesses
    (probe p_execveat.py, real strace 6.19, a static binary that printed EVIL-RAN); the decoration layouts were
    re-measured on this host (strace 6.19: `<` and `>` inside a -y decoration are printed as \74 and \76, `"` as \",
    `\` as \\; a deleted file is printed `N<path>(deleted)` with the marker OUTSIDE the decoration; the cwd decoration
    AT_FDCWD<...> carries the kernel's " (deleted)" suffix INSIDE).  An expectation "Bn:<text>" needs a Bn breach whose
    detail contains <text> (the resolved path that actually ran), so a breach naming another path does not count."""
    sh = X("/usr/bin/sh", '["sh", "-c", "x"]', ts="1.000001")
    W = "/w/d"

    def cwdx(name: str, dec: str | None = None):
        dec = dec if dec is not None else name
        return ({100: sh + f'1.000003 execveat(AT_FDCWD<{W}/{dec}>, "evil", ["evil", "/usr/bin/true", "z"], '
                      '0x1 /* 0 vars */, 0) = 0\n'}, {"start": f"{W}/{name}"}, f"B1:{W}/{name}/evil")
    out = [("P3-A0 control needle: a plain cwd, execveat(AT_FDCWD<..>, \"evil\") is B1 on the path that ran",
            *cwdx("plain"))]
    for ch in (")", "]", "}", "(", "[", "{", ",y", " y"):
        out.append((f"P3-A cwd 'x{ch}': the decoration is opaque, argv element 2 is not the exec path (F-A)",
                    *cwdx("x" + ch)))
    out += [
        ("P3-A9 cwd named 'AT_FDCWD<x' (strace prints \\74): decoded, B1 on the real path",
         *cwdx("AT_FDCWD<x", "AT_FDCWD\\74x")),
        ("P3-A10 cwd named 'x>y' (strace prints \\76): decoded, B1 on the real path", *cwdx("x>y", "x\\76y")),
        ("P3-A11 cwd named 'q\"r' (strace prints \\\"): decoded, B1 on the real path", *cwdx('q"r', 'q\\"r')),
        ("P3-A12 a raw '<' inside a decoration is not strace 6.19 grammar: BLIND (ambiguous, never guessed)",
         {100: sh + f'1.000003 execveat(AT_FDCWD<{W}/a<b>, "evil", ["evil"], 0x1 /* 0 vars */, 0) = 0\n'},
         {"start": f"{W}/a<b"}, "blind"),
        ("P3-A13 text glued after a decoration (N<path>junk) is not strace grammar: BLIND",
         {100: sh + '1.000003 fchdir(4</usr/bin>x) = 0\n' + X("./true", '["./true"]', ts="1.000009")}, {}, "blind"),
        ("P3-A14 a stray '>' outside any decoration or string: BLIND",
         {100: sh + '1.000003 fchdir(4>) = 0\n' + X("/usr/bin/true", '["true"]', ts="1.000009")}, {}, "blind"),
        ("P3-A15 an unterminated decoration: BLIND",
         {100: sh + '1.000003 fchdir(4</usr/bin) = 0\n' + X("/usr/bin/true", '["true"]', ts="1.000009")}, {},
         "blind~unterminated decoration"),
        ("P3-A16 golden-FALSE: an allowed relative execveat on a cwd decoration with brackets in its name is clean",
         {100: sh + '1.000002 chdir("/usr/x)]}") = 0\n1.000003 execveat(AT_FDCWD</usr/x)]}>, "t", ["t", "/opt/z"], '
               '0x1 /* 0 vars */, 0) = 0\n'}, {}, "clean"),
        # ---- F-B: the return value is found by the tokenizer after the argument list, never by a regex
        ("P3-B0 control needle: a successful open of a plain native-dir file is B3",
         {100: sh + '1.000003 openat(AT_FDCWD</w>, "/w/n/.claude1/plain", O_RDONLY|O_CLOEXEC) = 3</w/n/.claude1/plain>\n'},
         {}, "B3"),
        ("P3-B1 a native-dir file named 'x) = -1 ENOENT (...)' opened successfully is B3, not a probe (F-B)",
         {100: sh + '1.000003 openat(AT_FDCWD</w>, "/w/n/.claude1/x) = -1 ENOENT (No such file or directory)", '
               'O_RDONLY|O_CLOEXEC) = 3</w/n/.claude1/x) = -1 ENOENT (No such file or directory)>\n'}, {}, "B3"),
        ("P3-B2 a return tail that is not strace grammar: BLIND",
         {100: sh + '1.000003 openat(AT_FDCWD, "/usr/lib/x", O_RDONLY) = 3</usr/lib/x> junk "x"\n'}, {}, "blind"),
        ("P3-B3 golden-FALSE: a failed open with an errno tail is a probe-free clean line",
         {100: sh + '1.000003 openat(AT_FDCWD, "/usr/lib/nx", O_RDONLY) = -1 ENOENT (No such file or directory)\n'},
         {}, "clean"),
        # ---- F-C: " (deleted)" is never removed from a path the child passed; strace 6.19's marker is outside
        ("P3-C0 control needle: execve of <dir>/evil with <dir> not allowed is B1",
         {100: sh + X("/w/a/evil", '["/w/a/evil"]', ts="1.000003")}, {"allow": ["/w/b/"]}, "B1:/w/a/evil"),
        ("P3-C1 execve of '/w/a (deleted)/evil' with /w/a allowed is B1 on the real path (F-C)",
         {100: sh + X("/w/a (deleted)/evil", '["/w/a (deleted)/evil"]', ts="1.000003")}, {"allow": ["/w/a/"]},
         "B1:/w/a (deleted)/evil"),
        ("P3-C2 the in-jail shape: an exec of '/opt/d20-tools (deleted)/t' when /opt/d20-tools/t is allowed is B1",
         {100: sh + X("/opt/d20-tools (deleted)/t", '["t"]', ts="1.000003")}, {"allow": ["/usr/", "/opt/d20-tools/t"]},
         "B1:/opt/d20-tools (deleted)/t"),
        ("P3-C3 strace 6.19 layout: AT_EMPTY_PATH exec of a DELETED claude3 file (N<path>(deleted)) is B3",
         {100: sh + '1.000003 execveat(3</tmp/s/claude3>(deleted), "", ["x"], 0x1 /* 3 vars */, AT_EMPTY_PATH) = 0\n'},
         {"allow": ["/usr/", "/tmp/s/"]}, "B3"),
        ("P3-C4 strace 6.19 layout: AT_EMPTY_PATH exec of a deleted memfd is B5",
         {100: sh + '1.000003 execveat(4</memfd:mx>(deleted), "", ["mx"], 0x1 /* 0 vars */, AT_EMPTY_PATH) = 0\n'},
         {}, "B5"),
        ("P3-C5 golden-FALSE: AT_EMPTY_PATH exec of a file literally named 'x (deleted)' in an allowed dir is clean",
         {100: sh + '1.000003 execveat(5</tmp/s/x (deleted)>, "", ["x"], 0x1 /* 0 vars */, AT_EMPTY_PATH) = 0\n'},
         {"allow": ["/usr/", "/tmp/s/"]}, "clean"),
        ("P3-C6 a relative execveat on a DELETED dir fd cannot be resolved: B4",
         {100: sh + '1.000003 execveat(5</usr/bin>(deleted), "true", ["true"], 0x1 /* 0 vars */, 0) = 0\n'}, {}, "B4"),
        ("P3-C7 a cwd decoration ending ' (deleted)' is ambiguous (deleted cwd or that name): relative execveat B4",
         {100: sh + '1.000003 execveat(AT_FDCWD</usr/bin (deleted)>, "true", ["true"], 0x1 /* 0 vars */, 0) = 0\n'},
         {}, "B4"),
        # ---- F-E (reviewer RV1): the B1 prefix ends at a '/' boundary
        ("P3-E1 allow /usr/bin, exec /usr/bin2/evil is B1 (RV1 witness, verbatim)",
         {100: sh + X("/usr/bin2/evil", '["evil"]', ts="1.000003")}, {"allow": ["/usr/bin"]}, "B1:/usr/bin2/evil"),
        ("P3-E2 golden-FALSE: allow /usr/bin, exec /usr/bin/true is clean",
         {100: sh + X("/usr/bin/true", '["true"]', ts="1.000003")}, {"allow": ["/usr/bin"]}, "clean"),
        # ---- F-I (reviewer RV4): a relative execveat on a decorated dirfd is judged on the joined path
        ("P3-I1 golden-FALSE: execveat(5</usr/bin>, \"true\") with /usr/ allowed is clean (RV4 witness, verbatim)",
         {100: sh + '1.000003 execveat(5</usr/bin>, "true", ["true"], 0x1 /* 0 vars */, 0) = 0\n'}, {}, "clean"),
        ("P3-I2 execveat(5</opt/x>, \"t\") names the joined path in its B1",
         {100: sh + '1.000003 execveat(5</opt/x>, "t", ["t"], 0x1 /* 0 vars */, 0) = 0\n'}, {}, "B1:/opt/x/t"),
        # ---- F-K (reviewer RV11): vfork / fork children never share the parent's cwd (no flags= field to read)
        ("P3-K1 a vfork child's chdir does not move the parent: B1 on /tmp/p/evil (RV11 witness, verbatim)",
         {100: sh + '1.000002 chdir("/tmp/p") = 0\n1.000003 vfork() = 101\n'
               + X("evil", '["evil"]', ts="1.000009"),
          101: '1.000004 chdir("/usr/bin") = 0\n' + X("/usr/bin/true", '["true"]', ts="1.000005")}, {},
         "B1:/tmp/p/evil"),
        ("P3-K2 the same with fork()", {100: sh + '1.000002 chdir("/tmp/p") = 0\n1.000003 fork() = 101\n'
                                        + X("evil", '["evil"]', ts="1.000009"),
                                        101: '1.000004 chdir("/usr/bin") = 0\n'}, {}, "B1:/tmp/p/evil"),
    ]
    # ---- guard census (round 3): every refusal of THE scanner has a fixture that fails for THAT reason ("blind~<needle>"
    # names the refusal), so disabling one refusal alone changes the verdict text and is killed (d20_guard_census.py)
    def gl(line):
        return {100: sh + f"1.000003 {line}\n" + X("/usr/bin/true", '["true"]', ts="1.000009")}
    for gid, line, needle in (
            ("G1", 'fchdir(4</a\\x>) = 0', "undecodable escapes"),
            ("G2", 'openat(AT_FDCWD, "abc) = 0', "unterminated string"),
            ("G3", 'close(3 /* x) = 0', "unterminated comment"),
            ("G4", 'openat(AT_FDCWD, x<y>) = 0', "not after an fd token"),
            ("G5", 'close(3]) = 0', "unbalanced"),
            ("G6", 'close([3}) = 0', "mismatched"),
            ("G7", 'close(3, 4', "argument list not closed"),
            ("G8", '(3) = 0', "no call name"),
            ("G9", 'close(3) junk', "no ' = '"),
            ("G10", 'close(3) = -1<x>', "decoration after a non-fd return")):
        out.append((f"P3-{gid} scanner refusal '{needle}': BLIND for that reason ({line})", gl(line), {},
                    f"blind~{needle}"))
    return out


def s2_fixtures() -> list[tuple]:
    """Structural round 2 (review of bc0f8483, findings F-1, F-2, F-4): the reviewer's witnesses adopted VERBATIM.
    probes/x3_witness.py (W-X3 + its two controls) proves that CLONE_NEWNS splits the fs object of a launcher-phase
    CLONE_FS child (kills mutant X3); probes/flags_fixture_probe.py (all 44 cases; K9 kills mutant X5, K8 is the F-4
    witness) pins the clone / clone3 / unshare / setns decoding.  One expectation differs from the probe file: the
    reviewer wrote 'clean' for statmount and recorded that the tip's BLIND is fail-closed and accepted; the test pins
    the tip's BLIND.  Each id starts "S2-" so a mutant's killer prefix names exactly one fixture."""
    # evaluate() appends the exit record to every file (the probe scripts appended the same record themselves)
    # ---- probes/x3_witness.py (verbatim inputs; the root is the launcher /usr/bin/bwrap)
    xroot = ('1.000000 execve("/usr/bin/bwrap", ["bwrap"], 0x1 /* 3 vars */) = 0\n'
             '1.000001 chdir("/scratch/evil") = 0\n1.000002 clone(child_stack=NULL, flags=CLONE_FS|SIGCHLD) = 101\n'
             '1.000009 execve("./x", ["x"], 0x1 /* 3 vars */) = 0\n')

    def xkid(fl):
        return (f'1.000004 unshare({fl}) = 0\n1.000005 chdir("/usr/bin") = 0\n'
                '1.000006 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */) = 0\n')
    out = [(f"S2-{cid}", {100: xroot, 101: xkid(fl)}, {"root": "/usr/bin/bwrap"}, want)
           for cid, fl, want in (("WX3 NEWNS split in a launcher CLONE_FS child: the root's ./x is /scratch/evil/x", "CLONE_NEWNS", "B1"),
                                 ("WX3c1 control: NEWUSER split", "CLONE_NEWUSER", "B1"),
                                 ("WX3c2 control: FS split", "CLONE_FS", "B1"))]
    # ---- probes/flags_fixture_probe.py (verbatim inputs)
    SH = '1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n1.000002 chdir("/scratch/evil") = 0\n'
    SHU = SH.replace('chdir("/scratch/evil")', 'chdir("/usr/bin")')
    XR = '1.000009 execve("./x", ["x"], 0x1 /* 3 vars */) = 0\n'
    TR = 'execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */) = 0'

    def kid(*lines):
        return "".join(f"1.00000{4 + i} {ln}\n" for i, ln in enumerate(lines))

    def cl(flags):
        return f'1.000003 clone(child_stack=NULL, flags={flags}) = 101\n'

    def c3(flags, extra=""):
        return f'1.000003 clone3({{flags={flags}, exit_signal=SIGCHLD, stack=NULL, stack_size=0{extra}}}, 88) = 101\n'
    LB = '1.000000 execve("/usr/bin/bwrap", ["bwrap"], 0x1 /* 3 vars */) = 0\n'
    BWR = "/usr/bin/bwrap"
    fp = [
        ("CTL-good plain exec /usr/bin/true", {100: SHU + XR}, None, "clean"),
        ("CTL-bad exec ./x from /scratch/evil", {100: SH + XR}, None, "B1"),
        ("K1 clone NEWUSER|SIGCHLD", {100: SH + cl("CLONE_NEWUSER|SIGCHLD"), 101: kid('getcwd("/x", 4096) = 3')}, None, "blind"),
        ("K2 clone VM|VFORK|SIGCHLD (safe)", {100: SHU + cl("CLONE_VM|CLONE_VFORK|SIGCHLD"), 101: kid(TR)}, None, "clean"),
        ("K3 clone FS|NEWNS|SIGCHLD", {100: SH + cl("CLONE_FS|CLONE_NEWNS|SIGCHLD"), 101: kid(TR)}, None, "blind"),
        ("K4 clone hex residue", {100: SH + cl("CLONE_FS|0x100000000|SIGCHLD"), 101: kid(TR)}, None, "blind"),
        ("K5 clone exit signal SIGRT_3", {100: SH + cl("CLONE_FS|SIGRT_3"), 101: kid(TR)}, None, "blind"),
        ("K6 clone3 NEWUSER", {100: SH + c3("CLONE_NEWUSER"), 101: kid(TR)}, None, "blind"),
        ("K7 clone3 flags=0 (safe)", {100: SHU + c3("0"), 101: kid(TR)}, None, "clean"),
        ("K8 clone3 INTO_CGROUP with a cgroup decoration naming CLONE_FS; child chdir /usr/bin; parent ./x",
         {100: SH + c3("CLONE_INTO_CGROUP", ", cgroup=4</sys/fs/cgroup/CLONE_FS>") + XR, 101: kid('chdir("/usr/bin") = 0')}, None, "B1"),
        ("K9 clone3 struct with two flags= fields",
         {100: SH + '1.000003 clone3({flags=0, flags=CLONE_NEWNS, exit_signal=SIGCHLD}, 88) = 101\n', 101: kid(TR)}, None, "blind"),
        ("K10 clone3 flags= empty", {100: SH + c3(""), 101: kid(TR)}, None, "blind"),
        ("U1 unshare NEWNS", {100: SH + '1.000003 unshare(CLONE_NEWNS) = 0\n'}, None, "blind"),
        ("U2 unshare NEWUSER", {100: SH + '1.000003 unshare(CLONE_NEWUSER) = 0\n'}, None, "blind"),
        ("U3 unshare NEWNET in a CLONE_FS child; child chdir /scratch/evil; parent ./x (shared: kernel runs evil/x)",
         {100: SHU + cl("CLONE_FS|SIGCHLD") + XR, 101: kid("unshare(CLONE_NEWNET) = 0", 'chdir("/scratch/evil") = 0')}, None, "B1"),
        ("U4 unshare FS|NEWNET in a CLONE_FS child; child chdir /usr/bin; parent ./x (split: kernel runs evil/x)",
         {100: SH + cl("CLONE_FS|SIGCHLD") + XR, 101: kid("unshare(CLONE_FS|CLONE_NEWNET) = 0", 'chdir("/usr/bin") = 0')}, None, "B1"),
        ("U5 unshare(0) no-op (clean)", {100: SHU + '1.000003 unshare(0) = 0\n'}, None, "clean"),
        ("U6 unshare VM (not modelled)", {100: SH + '1.000003 unshare(CLONE_VM) = 0\n'}, None, "blind"),
        ("U7 unshare hex", {100: SH + '1.000003 unshare(0x80) = 0\n'}, None, "blind"),
        ("U8 unshare NEWNS failed EPERM (no effect: clean)",
         {100: SHU + '1.000003 unshare(CLONE_NEWNS) = -1 EPERM (Operation not permitted)\n'}, None, "clean"),
        ("U9 unshare NEWNS = ?", {100: SH + '1.000003 unshare(CLONE_NEWNS) = ?\n'}, None, "blind"),
        ("U10 unshare 0|CLONE_NEWNS", {100: SH + '1.000003 unshare(0|CLONE_NEWNS) = 0\n'}, None, "blind"),
        ("S1 setns NEWNET", {100: SHU + '1.000003 setns(3</proc/1/ns/net>, CLONE_NEWNET) = 0\n'}, None, "clean"),
        ("S2 setns NEWNS", {100: SH + '1.000003 setns(3</proc/1/ns/mnt>, CLONE_NEWNS) = 0\n'}, None, "blind"),
        ("S3 setns ' CLONE_NEWNET ' (spaced)", {100: SHU + '1.000003 setns(3</proc/1/ns/net>,  CLONE_NEWNET ) = 0\n'}, None, "clean"),
        ("S4 setns hex", {100: SH + '1.000003 setns(3</proc/1/ns/mnt>, 0x20000) = 0\n'}, None, "blind"),
        ("S5 setns one arg only", {100: SH + '1.000003 setns(3</proc/1/ns/mnt>) = 0\n'}, None, "blind"),
        *[(f"M {n}", {100: SH + f'1.000003 {n}(-1, NULL, 0) = 3\n'}, None, "blind") for n in
          ("open_tree", "open_tree_attr", "fsopen", "fspick", "fsconfig", "fsmount", "move_mount", "mount_setattr", "mount",
           "umount2", "pivot_root", "chroot")],
        # the probe wanted 'clean'; the reviewer accepted the tip's BLIND as fail-closed (review section 3, row 1)
        ("M statmount (query: BLIND, fail-closed)", {100: SHU + '1.000003 statmount(NULL, NULL, 0, 0) = -1 EFAULT (Bad address)\n'},
         None, "blind"),
        ("L1 launcher unshare NEWUSER|NEWNS then payload",
         {100: LB + f'1.000001 unshare(CLONE_NEWUSER|CLONE_NEWNS) = 0\n1.000002 {TR}\n'}, BWR, "clean"),
        ("L2 launcher undecoded unshare (BLIND everywhere)",
         {100: LB + f'1.000001 unshare(0x80000000) = 0\n1.000002 {TR}\n'}, BWR, "blind"),
        ("L3 launcher setns NEWNS (trusted launcher)",
         {100: LB + f'1.000001 setns(3</proc/1/ns/mnt>, CLONE_NEWNS) = 0\n1.000002 {TR}\n'}, BWR, "clean"),
        ("L4 payload (after exec) unshare NEWNS", {100: LB + f'1.000002 {TR}\n1.000003 unshare(CLONE_NEWNS) = 0\n'}, BWR, "blind"),
    ]
    out += [(f"S2-FP-{cid}", files, ({"root": rexec} if rexec else {}), want) for cid, files, rexec, want in fp]
    return out


def r5_fixtures() -> list[tuple]:
    """Round-5 review (F5-1, F5-2, reviewer mutants RR1..RR7): the reviewer's probe inputs (rr2/rr3b/rr6/rr7 fixtures,
    fixture_probe.py F1..C3-b) adopted as written, with the verdict the STRUCTURAL replacement gives: unshare / clone /
    clone3 judged by an ALLOWLIST of decoded flags (anything else BLIND outside the launcher phase; undecoded flags BLIND
    everywhere), and every mount-API call BLIND outside the launcher phase.  'kernel' in the ids states what Linux runs."""
    SH = '1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n1.000002 chdir("/scratch/evil") = 0\n'
    CL = '1.000003 clone(child_stack=NULL, flags=CLONE_FS|SIGCHLD) = 101\n'
    XR = '1.000009 execve("./x", ["x"], 0x1 /* 3 vars */) = 0\n'
    BW = '1.000001 execve("/usr/bin/bwrap", ["bwrap"], 0x1 /* 3 vars */) = 0\n'
    S1 = '1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n'
    X3 = '1.000003 execve("/usr/bin/x", ["x"], 0x1 /* 3 vars */) = 0\n'

    def kid(*lines):
        return "".join(f"1.00000{4 + i} {ln}\n" for i, ln in enumerate(lines))

    def ush(flags):  # a CLONE_FS child unshares, then chdirs to /usr/bin; the parent (cwd /scratch/evil) execs ./x
        return {100: SH + CL + XR, 101: kid(f"unshare({flags}) = 0", 'chdir("/usr/bin") = 0')}
    rr7 = ('1.000001 execve("/usr/bin/sh", ["sh"], 0x1 /* 3 vars */) = 0\n1.000002 chdir("/usr/bin") = 0\n'
           '1.000003 {CL} = 101\n1.000009 execve("./x", ["x"], 0x1 /* 3 vars */) = 0\n')
    otr = ('1.000004 fchdir(3</>) = 0\n1.000009 execve("usr/bin/x", ["x"], 0x1 /* 3 vars */) = 0\n')
    return [
        # ---- F5-1: unshare is judged by an allowlist; CLONE_NEWUSER and CLONE_NEWNS imply CLONE_FS (ksys_unshare)
        ("R5-F1 unshare(CLONE_NEWUSER) by a CLONE_FS child (kernel: /scratch/evil/x; live N1) is BLIND",
         ush("CLONE_NEWUSER"), {}, "blind"),
        ("R5-F1k unshare(CLONE_FS|CLONE_NEWUSER) is BLIND (NEWUSER not in the allowlist)",
         ush("CLONE_FS|CLONE_NEWUSER"), {}, "blind"),
        ("R5-F1n unshare(CLONE_NEWNS) is BLIND", ush("CLONE_NEWNS"), {}, "blind"),
        ("R5-F1u unshare(CLONE_NEWUSER|CLONE_NEWNET) (kernel: /scratch/evil/x) is BLIND",
         ush("CLONE_NEWUSER|CLONE_NEWNET"), {}, "blind"),
        ("R5-F1m unshare(CLONE_FS|CLONE_NEWNET) is modelled: the child's chdir moves only its copy, ./x is B1",
         ush("CLONE_FS|CLONE_NEWNET"), {}, "B1"),
        ("R5-F1s unshare(CLONE_NEWNET|CLONE_NEWUTS) keeps the shared fs: the child's chdir moves the parent, clean",
         ush("CLONE_NEWNET|CLONE_NEWUTS"), {}, "clean"),
        ("R5-F1z unshare(0) is a no-op: clean", ush("0"), {}, "clean"),
        # rr6 fixture: CLONE_NEWNS in any position of a flag set
        *[(f"R5-RR6 unshare({f}) by a CLONE_FS child is BLIND", ush(f), {}, "blind")
          for f in ("CLONE_NEWNS|CLONE_NEWUSER", "CLONE_NEWUSER|CLONE_NEWNS", "CLONE_NEWNS|CLONE_NEWNET")],
        # RR1: an unshare with UNDECODED flags in the LAUNCHER phase could hold CLONE_FS or not: the cwd of the root
        # and of its CLONE_FS child are unknown either way (kernel: /usr/bin/x or /scratch/evil/x)
        ("R5-RR1 unshare with undecoded flags inside the launcher phase is BLIND (decoding failed, not exempt)",
         {100: BW + '1.000002 chdir("/usr/bin") = 0\n' + CL + XR,
          101: kid("unshare(0x400) = 0", 'chdir("/scratch/evil") = 0')}, {"root": "/usr/bin/bwrap"}, "blind"),
        # the fs split of a DECODED launcher unshare is modelled both ways: NEWUSER implies CLONE_FS (ksys_unshare), so
        # the child's chdir no longer moves the root (kernel /usr/bin/x); NEWNET does not split (kernel /scratch/evil/x)
        ("R5-LU launcher child unshare(CLONE_NEWUSER) splits its fs object (kernel /usr/bin/x): clean",
         {100: BW + '1.000002 chdir("/usr/bin") = 0\n' + CL + XR,
          101: kid("unshare(CLONE_NEWUSER) = 0", 'chdir("/scratch/evil") = 0')}, {"root": "/usr/bin/bwrap"}, "clean"),
        ("R5-LUc control: launcher child unshare(CLONE_NEWNET) keeps the shared fs (kernel /scratch/evil/x): B1",
         {100: BW + '1.000002 chdir("/usr/bin") = 0\n' + CL + XR,
          101: kid("unshare(CLONE_NEWNET) = 0", 'chdir("/scratch/evil") = 0')}, {"root": "/usr/bin/bwrap"}, "B1"),
        # ---- F5-2: every call that creates or changes a mount is BLIND outside the launcher phase
        ("R5-F2 open_tree(OPEN_TREE_CLONE) then fchdir into the detached tree (kernel: /scratch/evil/usr/bin/x) is BLIND",
         {100: SH + '1.000003 open_tree(AT_FDCWD</scratch/evil>, "/scratch/evil", OPEN_TREE_CLONE|OPEN_TREE_CLOEXEC) '
               '= 3</>\n' + otr}, {}, "blind"),
        ("R5-F2a open_tree_attr same shape is BLIND",
         {100: SH + '1.000003 open_tree_attr(AT_FDCWD</scratch/evil>, "/scratch/evil", OPEN_TREE_CLONE, {attr_set=0, '
               'attr_clr=0, propagation=0, userns_fd=0}, 32) = 3</>\n' + otr}, {}, "blind"),
        ("R5-F2f fsmount same shape is BLIND",
         {100: SH + '1.000003 fsmount(3<anon_inode:[fscontext]>, FSMOUNT_CLOEXEC, 0) = 4</>\n'
               '1.000004 fchdir(4</>) = 0\n1.000009 execve("usr/bin/x", ["x"], 0x1 /* 3 vars */) = 0\n'}, {}, "blind"),
        ("R5-F2o fsopen outside the launcher is BLIND",
         {100: S1 + '1.000002 fsopen("tmpfs", FSOPEN_CLOEXEC) = 3<anon_inode:[fscontext]>\n' + X3}, {}, "blind"),
        ("R5-F2p fspick outside the launcher is BLIND",
         {100: S1 + '1.000002 fspick(AT_FDCWD, "/usr", FSPICK_CLOEXEC) = 3<anon_inode:[fscontext]>\n' + X3}, {}, "blind"),
        ("R5-F2c fsconfig(FSCONFIG_CMD_CREATE) outside the launcher is BLIND",
         {100: S1 + '1.000002 fsconfig(3<anon_inode:[fscontext]>, FSCONFIG_CMD_CREATE, NULL, NULL, 0) = 0\n' + X3}, {},
         "blind"),
        # RW10's killer moved here: outside the launcher every fsconfig is BLIND as a mount call (MOUNT_STATE, N5);
        # inside it the launcher is trusted to build the jail, but a path VALUE it hands the kernel is still unresolved
        ("N5l a launcher-phase fsconfig SET_PATH is still BLIND (its path value is not resolved by the tracer)",
         {100: BW + '1.000002 fsopen("tmpfs", 0) = 3<anon_inode:[fscontext]>\n'
               '1.000003 fsconfig(3<anon_inode:[fscontext]>, FSCONFIG_SET_PATH, "source", "/x", AT_FDCWD) = 0\n'
               '1.000004 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */) = 0\n'}, {"root": "/usr/bin/bwrap"}, "blind"),
        ("R5-F2l the launcher's own new-mount-API calls (before its exec) are not judged: clean",
         {100: BW + '1.000002 clone(child_stack=NULL, flags=CLONE_NEWNS|SIGCHLD) = 101\n',
          101: '1.000003 fsopen("tmpfs", FSOPEN_CLOEXEC) = 3<anon_inode:[fscontext]>\n'
               '1.000004 fsconfig(3<anon_inode:[fscontext]>, FSCONFIG_CMD_CREATE, NULL, NULL, 0) = 0\n'
               '1.000005 fsmount(3<anon_inode:[fscontext]>, FSMOUNT_CLOEXEC, 0) = 4<anon_inode:[fsmount]>\n'
               '1.000006 open_tree(AT_FDCWD, "/usr", OPEN_TREE_CLONE) = 5<anon_inode:[fsmount]>\n'
               '1.000007 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */) = 0\n'}, {"root": "/usr/bin/bwrap"}, "clean"),
        # ---- setns (rr3b fixture + fixture_probe S-a..S-d): a single decoded namespace from the allowlist only
        *[(f"R5-RR3b setns(3, {ns}) is BLIND", {100: S1 + f"1.000002 setns(3, {ns}) = 0\n" + X3}, {}, "blind")
          for ns in ("CLONE_NEWUSER|CLONE_NEWNS", "CLONE_NEWPID|CLONE_NEWNS")],
        ("R5-RR3b control: setns(3, CLONE_NEWUSER) is clean", {100: S1 + "1.000002 setns(3, CLONE_NEWUSER) = 0\n" + X3},
         {}, "clean"),
        # ---- clone / clone3 (rr7 fixture + C3-b)
        ("R5-RR7 clone3 with undecoded arguments (strace could not read the struct) is BLIND",
         {100: rr7.replace("{CL}", "clone3(0x7ffc1a2b3c40, 88)"), 101: '1.000004 chdir("/scratch/evil") = 0\n'}, {},
         "blind"),
        ("R5-RR7 control: clone3 decoded CLONE_FS, the child's chdir moves the parent: B1",
         {100: rr7.replace("{CL}", "clone3({flags=CLONE_FS, exit_signal=SIGCHLD, stack=NULL, stack_size=0}, 88)"),
          101: '1.000004 chdir("/scratch/evil") = 0\n'}, {}, "B1"),
        ("R5-C3b clone3 CLONE_FS then the child unshare(CLONE_NEWUSER)+chdir; parent ./x (kernel /scratch/evil/x) is BLIND",
         {100: SH + '1.000003 clone3({flags=CLONE_FS, exit_signal=SIGCHLD, stack=NULL, stack_size=0}, 88) = 101\n' + XR,
          101: kid("unshare(CLONE_NEWUSER) = 0", 'chdir("/usr/bin") = 0')}, {}, "blind"),
        ("R5-CU clone(CLONE_NEWUSER) outside the launcher is BLIND (not in the allowlist)",
         {100: S1 + '1.000002 clone(child_stack=NULL, flags=CLONE_NEWUSER|SIGCHLD) = 101\n',
          101: X3}, {}, "blind"),
        ("R5-CX clone with undecoded flag bits is BLIND",
         {100: S1 + '1.000002 clone(child_stack=NULL, flags=0x400000000|SIGCHLD) = 101\n', 101: X3}, {}, "blind"),
        ("R5-CN clone with no flags= argument is BLIND",
         {100: S1 + '1.000002 clone(child_stack=NULL, 0x1) = 101\n', 101: X3}, {}, "blind"),
        ("R5-CP control: a posix_spawn clone3 (CLONE_VM|CLONE_VFORK) and a CLONE_NEWPID|CLONE_NEWNET clone are clean",
         {100: S1 + '1.000002 clone3({flags=CLONE_VM|CLONE_VFORK, exit_signal=SIGCHLD, stack=0x7f0000000000, '
               'stack_size=0x9000}, 88) = 101\n1.000003 clone(child_stack=NULL, flags=CLONE_NEWPID|CLONE_NEWNET|SIGCHLD) '
               '= 102\n', 101: '1.000004 execve("/usr/bin/x", ["x"], 0x1 /* 3 vars */) = 0\n',
          102: '1.000005 execve("/usr/bin/x", ["x"], 0x1 /* 3 vars */) = 0\n'}, {}, "clean"),
        # ---- the launcher phase (rr2 fixture: a payload child does not inherit the launcher exemption; RR5: a FAILED
        #      exec does not end the launcher phase)
        ("R5-RR2 a child of the payload (cloned after the launcher child's exec) that mounts is BLIND",
         {100: BW + '1.000002 clone(child_stack=NULL, flags=CLONE_NEWNS|SIGCHLD) = 101\n',
          101: '1.000003 mount("none", "/", NULL, MS_REC|MS_SLAVE, NULL) = 0\n'
               '1.000004 execve("/usr/bin/python3", ["python3"], 0x1 /* 3 vars */) = 0\n'
               '1.000005 clone(child_stack=NULL, flags=SIGCHLD) = 102\n',
          102: '1.000006 mount("tmpfs", "/usr/bin", "tmpfs", 0, NULL) = 0\n'}, {"root": "/usr/bin/bwrap"}, "blind"),
        ("R5-RR5 a launcher child whose exec FAILED is still the launcher: its later mount is clean",
         {100: BW + '1.000002 clone(child_stack=NULL, flags=CLONE_NEWNS|SIGCHLD) = 101\n',
          101: '1.000003 execve("/usr/bin/nonexistent", ["x"], 0x1 /* 3 vars */) = -1 ENOENT (No such file or directory)\n'
               '1.000004 mount("tmpfs", "/tmp/m", "tmpfs", 0, NULL) = 0\n'
               '1.000005 execve("/usr/bin/true", ["true"], 0x1 /* 3 vars */) = 0\n'}, {"root": "/usr/bin/bwrap"}, "clean"),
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
        elif want.startswith("blind~"):  # BLIND for THIS reason: some blind message names the needle (round 3 census)
            good = any(want[6:] in b for b in v.blind) and not v.clean
        elif ":" in want:  # "Bn:<text>": a Bn breach whose detail names <text> (the path that ran)
            r_, needle = want.split(":", 1)
            good = any(b.rule == r_ and needle in b.detail for b in v.breaches) and not v.clean
        else:
            good = want in rules and not v.clean
        if spy.touched:
            good = False
        res[fid] = good
        res[fid + "#detail"] = (f"want {want}; got rules={sorted(rules)} blind={v.blind[:2]} execs={sorted(v.execs)[:4]}"
                                + (f" HOST-TOUCH={spy.touched[:3]}" if spy.touched else ""))
    return res


# ---- round 4 (F-A): structural checks, run on the unmutated verifier AND on every mutant (ids I1..I3, A1).
STRUCT_IDS = ("I1", "I2", "I3", "I4", "I7", "A1")


def _probe(inv, expr: str, cache: dict) -> dict:
    if expr not in cache:
        cache[expr] = inv.strace_probe(expr)
    return cache[expr]


def attach_append(V, base: Path) -> tuple[bool, str]:
    """A1 (RY12): strace with V.STRACE_ARGS ATTACHED (-p) to a process whose trace file already exists must APPEND to
    it (-A), never truncate it: a reused pid's earlier lifetime survives, so the verifier sees two lifetimes (C16)."""
    strace = shutil.which("strace")
    if not strace:
        return False, "strace missing (BLIND)"
    d = base / f"a1.{os.getpid()}.{len(list(base.iterdir()))}"
    d.mkdir()
    child = subprocess.Popen([sys.executable, "-I", "-c",
                              "import ctypes,os,sys; ctypes.CDLL(None).prctl(0x59616d61, ctypes.c_ulong((1 << 64) - 1), 0, 0, 0); "
                              "print('R', flush=True); sys.stdin.readline(); os.stat('/'); sys.exit(0)"],
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    tr = None
    try:
        child.stdout.readline()
        f = d / f"t.{child.pid}"
        f.write_text("0.000001 SENTINEL-EARLIER-LIFETIME\n")
        tr = subprocess.Popen([strace, *V.STRACE_ARGS, "-o", str(d / "t"), "-p", str(child.pid)],
                              stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        for _ in range(200):
            st = Path(f"/proc/{child.pid}/status").read_text()
            if re.search(r"^TracerPid:\s*[1-9]", st, re.M):
                break
            time.sleep(0.02)
        else:
            return False, "strace never attached (BLIND)"
        child.stdin.write("go\n"); child.stdin.flush()
        child.wait(timeout=30)
        tr.wait(timeout=30)
        txt = f.read_text(errors="replace")
        traced = "+++ exited with 0 +++" in txt
        kept = txt.startswith("0.000001 SENTINEL-EARLIER-LIFETIME")
        return (traced and kept), f"traced={traced} sentinel_kept={kept}"
    finally:
        for pr in (child, tr):
            if pr is not None and pr.poll() is None and pr.pid > 1:
                pr.kill(); pr.wait()


def structural(V, inv, cache: dict, base: Path) -> dict:
    """-> {id: (passed, detail)}.  I1: the names strace prints under V's trace expression equal V.table_names(), both
    directions, with control needles.  I2: the kernel inventory classifies every candidate and its kinds equal V's
    tables.  I3: every string strace prints for a path call is at a PATH_ARGS position or a declared not-a-path
    position, every PATH_ARGS position is printed, and every other string-printing name is classified non-path."""
    out = {}
    try:
        ex = V.STRACE_ARGS[V.STRACE_ARGS.index("-e") + 1]
        T = {n for n in _probe(inv, ex.split("=", 1)[1], cache) if not n.startswith("syscall_0x")}
        tn = set(V.table_names())
        ctl = "openat" in T and "bind" in T and "read" not in T and "getpid" not in T
        out["I1"] = (T == tn and ctl, f"trace-only={sorted(T - tn)} table-only={sorted(tn - T)} controls={ctl}")
    except Exception as exc:  # noqa: BLE001 - an instrument that cannot run is never a pass
        out["I1"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    try:
        rep = inv.report()
        kinds = {k: {n for n, (kk, _w) in inv.CLASSIFY.items() if kk == k} for k in ("path", "sockaddr", "indirect")}
        cand = set(rep["candidates"])
        ctl = {"openat", "bind", "connect"} <= cand and "getpid" not in cand
        good = (not rep["unclassified"] and not rep["classified_not_candidate"] and kinds["path"] == set(V.PATH_ARGS)
                and kinds["sockaddr"] == set(V.SOCKADDR_ARGS) and kinds["indirect"] == set(V.INDIRECT) and ctl)
        out["I2"] = (good, f"unclassified={rep['unclassified']} extra={rep['classified_not_candidate']} "
                           f"path-diff={sorted(kinds['path'] ^ set(V.PATH_ARGS))} "
                           f"sock-diff={sorted(kinds['sockaddr'] ^ set(V.SOCKADDR_ARGS))} "
                           f"ind-diff={sorted(kinds['indirect'] ^ set(V.INDIRECT))} controls={ctl}")
    except Exception as exc:  # noqa: BLE001
        out["I2"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    try:
        P = _probe(inv, "all", cache)
        probs = []
        for n, specs in V.PATH_ARGS.items():
            pos = {sp[1] for sp in specs}
            got = P.get(n)
            if got is None:
                probs.append(f"{n}: never printed")
            elif not pos <= got or not got <= pos | set(V.STRING_NOT_PATH.get(n, ())):
                probs.append(f"{n}: printed {sorted(got)} path {sorted(pos)}")
        for n, got in P.items():
            if got and n not in V.PATH_ARGS and inv.CLASSIFY.get(n, ("?",))[0] not in ("name", "data", "out"):
                probs.append(f"{n}: prints a string at {sorted(got)} but is not classified")
        ctl = P.get("openat") == {1} and not P.get("getpid")
        out["I3"] = (not probs and ctl, f"problems={probs[:6]} controls={ctl}")
    except Exception as exc:  # noqa: BLE001
        out["I3"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    try:
        # I4 (round 5, R4-2): the path-resolution state-transition class, derived mechanically from the kernel's own
        # prototypes and names (a LOWER bound), classified in full, equal to the verifier's STATE in both directions,
        # every member in the verifier's tables and printed LIVE by strace under the verifier's trace expression.
        mech = set(inv.state_candidates())
        cls = set(inv.STATE_CLASSIFY)
        ex = V.STRACE_ARGS[V.STRACE_ARGS.index("-e") + 1]
        T = {n for n in _probe(inv, ex.split("=", 1)[1], cache) if not n.startswith("syscall_0x")}
        st = set(getattr(V, "STATE", ()))
        ctl = "unshare" in mech and "setns" in mech and "getpid" not in mech and "openat" not in mech
        # F5-2 (round 5 structural): the MOUNT API is derived from ONE semantic kernel source (the calls the uapi
        # mount.h documents, plus every prototype taking a mount_attr / mnt_id_req / fs_fd), never from a name regex;
        # every member that is a transition is BLIND outside the launcher (in V.MOUNT_STATE) and traced.
        mapi = set(inv.mount_api_candidates())
        mtr = {n for n in mapi if inv.STATE_CLASSIFY.get(n, ("?",))[0] == "transition"}
        need = {"mount", "open_tree", "open_tree_attr", "fsopen", "fspick", "fsconfig", "fsmount", "move_mount",
                "mount_setattr"}
        mctl = need <= mapi and "getpid" not in mapi and "openat" not in mapi and not hasattr(inv, "STATE_NAME_RE")
        good = (mech <= cls and cls <= mech | set(inv.STATE_DECLARED) and st == set(inv.STATE_TRANSITION)
                and st <= set(V.table_names()) and st <= T and ctl and mapi <= mech and mtr <= set(V.MOUNT_STATE)
                and mtr <= T and mctl)
        out["I4"] = (good, f"unclassified={sorted(mech - cls)} undeclared={sorted(cls - mech - set(inv.STATE_DECLARED))} "
                           f"state-diff={sorted(st ^ set(inv.STATE_TRANSITION))} not-in-table={sorted(st - set(V.table_names()))} "
                           f"not-traced={sorted(st - T)} mount-api-not-blind={sorted(mtr - set(V.MOUNT_STATE))} "
                           f"mount-api-missing={sorted(need - mapi)} controls={ctl}/{mctl}")
    except Exception as exc:  # noqa: BLE001
        out["I4"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    try:
        # I7 (structural round 2, F-5): a SECOND, name-based lower bound sits next to the hand-declared list.  A future
        # syscall named like the cwd / root / mount class (here a synthetic "fchroot_at" added to a copy of the real
        # tables) must become a mechanical candidate - so I4 fails until it is classified - while the mount API stays
        # derived from mount.h alone (I4 mctl).  Control: a synthetic name outside the class is not a candidate.
        tabs = {a: dict(t) for a, t in inv.kernel_tables().items()}
        arch = sorted(tabs)[0]
        top = max(tabs[arch]) + 1000
        tabs[arch][top] = ("fchroot_at", "sys_fchroot_at")
        tabs[arch][top + 1] = ("frobnicate_at", "sys_frobnicate_at")
        c7 = inv.state_candidates(tables=tabs, protos=inv.kernel_prototypes())
        hint = getattr(inv, "STATE_NAME_HINT_RE", None)
        declared_hits = sorted(n for n in inv.STATE_DECLARED if n not in ("fork", "vfork", "clone") and n not in c7)
        good = ("fchroot_at" in c7 and "frobnicate_at" not in c7 and hint is not None and not declared_hits
                and "fchroot_at" not in inv.mount_api_candidates())
        out["I7"] = (good, f"synthetic fchroot_at candidate={'fchroot_at' in c7} control frobnicate_at={'frobnicate_at' in c7} "
                           f"hint={'set' if hint is not None else 'absent'} declared-not-found-by-name={declared_hits}")
    except Exception as exc:  # noqa: BLE001
        out["I7"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    try:
        out["A1"] = attach_append(V, base)
    except Exception as exc:  # noqa: BLE001
        out["A1"] = (False, f"BLIND {type(exc).__name__}: {exc}")
    return out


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


# mutants of d20_syscall_inventory.py, killed by a structural check (round 2, F-5)
INV_MUTANTS = [
    ("S2F5", '            if STATE_NAME_HINT_RE.search(name):\n                out.setdefault(name, set()).add("name-hint")',
     '            if False:\n                out.setdefault(name, set()).add("name-hint")', "I7"),
    ("S2F5b", 'STATE_NAME_HINT_RE = re.compile(r"mount|chdir|chroot|pivot_root")',
     'STATE_NAME_HINT_RE = re.compile(r"mount|chdir|pivot_root")', "I7"),
]

MUTANTS = [
    # (id, origin, old, new, killer fixture-id prefix)
    # structural round 2, guard census: each guard that no earlier mutant made load-bearing, disabled on its own line
    ('S2GM1 guard disabled: v.blind.append("no trace files")', "own-s2",
     'v.blind.append("no trace files")', 'None', 'S2G-1 '),
    ('S2GM2 guard disabled: v.blind.append(f"pid {tpid}: exec with a pid cha', "own-s2",
     'v.blind.append(f"pid {tpid}: exec with a pid change to {leader} not followed by its resume in {leader}")', 'None', 'S2G-2 '),
    ('S2GM3 guard disabled: why.append(f"argument {ppos + 1} missing")', "own-s2",
     'why.append(f"argument {ppos + 1} missing")', 'None', 'S2G-3 '),
    ('S2GM4 guard disabled: why.append(f"argument {dpos + 1} names no known ', "own-s2",
     'why.append(f"argument {dpos + 1} names no known dir")', 'None', 'S2G-4 '),
    ('S2GM5 guard disabled: why.append(f"symlink target {p!r}: the link\'s di', "own-s2",
     'why.append(f"symlink target {p!r}: the link\'s dir is unknown")', 'None', 'S2G-5 '),
    ('S2GM6 guard disabled: v.blind.append(f"pid {pid}: unparsable {kind} line (re-anchored, round 3)', "own-s2",
     'v.blind.append(f"pid {pid}: unparsable {kind} line: {rest[:120]} (no single reading under the strace grammar: {exc})")',
     'None', 'S2G-6 '),
    ('S2GM7 guard disabled: why.append(f"sun_path truncated: {sp[:60]}")', "own-s2",
     'why.append(f"sun_path truncated: {sp[:60]}")', 'None', 'S2G-7 '),
    ('S2GM8 guard disabled: why.append(f"relative sun_path {sp!r} with an un', "own-s2",
     'why.append(f"relative sun_path {sp!r} with an unknown cwd")', 'None', 'S2G-8 '),
    ('S2GM9 guard disabled: why.append(f"{name} output not readable")', "own-s2",
     'why.append(f"{name} output not readable")', 'None', 'S2G-9 '),
    ('S2GM10 guard disabled: v.blind.append(f"pid {pid}: execve path not a st', "own-s2",
     'v.blind.append(f"pid {pid}: execve path not a string")', 'None', 'S2G-10 '),
    ('S2GM11 guard disabled: v.blind.append(f"pid {pid}: execveat path not a ', "own-s2",
     'v.blind.append(f"pid {pid}: execveat path not a string")', 'None', 'S2G-11 '),
    ('S2GM12 guard disabled: v.breaches.append(Breach("B4", pid, f"execveat r', "own-s2",
     'v.breaches.append(Breach("B4", pid, f"execveat relative to an undecorated fd: {dfd} {p}"))', 'None', 'S2G-12 '),
    ("RV5-1 the filter drops execveat", "RV5", 'is_exec = name in ("execve", "execveat")',
     'is_exec = name == "execve"', "F2 "),
    ("RV5-2 AT_FDCWD ignored", "RV5", 'elif dfd.strip() == "AT_FDCWD":', 'elif False:', "F3 "),
    ("RV5-3 fd decorations ignored (re-anchored, round 3: fd_path now reads THE scanner's Decor; its AT_EMPTY_PATH "
     "consumer moved to decor_of, so the killer is a relative execveat on a decorated dirfd)", "RV5",
     "    if d is None or d.deleted or d.cwd_ambiguous:\n        return None\n    return d.value",
     "    return None", "P3-I1 "),
    ("RV5-5 symlink/file syscalls not checked for native paths", "RV5",
     'native = [p for p in judged if NATIVE_DIR_RE.search(p)]',
     'native = [p for p in judged if NATIVE_DIR_RE.search(p) and name not in ("symlinkat", "symlink")]', "F10 "),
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
     "        if c == '\"':\n            j = _skip_string(s, i)", "        if False:\n            j = _skip_string(s, i)",
     "F21 "),  # re-anchored, round 3: the quote branch of THE scanner
    ("VM1 zero-exec trace reported clean", "own", 'v.blind.append("zero successful exec records (instrument blind or '
     'nothing ran)")', "pass", "F17b "),
    ("VM2 unpaired record not BLIND", "own",
     'v.blind.append(f"pid {pid}: unpaired record (unknown outcome or arguments): {rest[9:120]}")', "pass", "F16b "),
    ("VM3 CLONE_FS ignored: every child shares the parent's cwd", "own",
     "parent[child] = (pid, ts, shares_fs)", "parent[child] = (pid, ts, True)", "F20 "),  # re-anchored after F-4
    ("VM5 exec of a claude1..5 alias path not checked", "own",
     'if any(NATIVE_ALIAS_RE.search(t) for t in (target_clean, target_clean.removesuffix(" (deleted)"))):',
     "if False:", "F19 "),
    ("VM6 memfd exec allowed", "own", 'if target_clean.startswith("memfd:") or target_clean.startswith("/memfd:"):',
     "if False:", "F13 "),
    ("VM7 /proc/*/exe allowed while the real binary is bound", "own",
     'if real.bound and (re.match(r"^/proc/[^/]+/exe$", target_clean) or', 'if real.bound and (False or', "F14a "),
    ("VM9 native-dir name must end in '/' or end of text (the measured 2026-12-08 defect; with every path argument "
     "resolved, a decoration of a DELETED native dir (name followed by a space) is the killer, F24b)", "own",
     "(?=[/\\\"'>\\s]|$)", "(/|$)", "F24b "),
    ("VM8 unparsable exec line ignored", "own",
     '            v.blind.append(f"pid {pid}: unparsable {kind} line',
     '            if kind != "exec": v.blind.append(f"pid {pid}: unparsable {kind} line', "F15 "),  # re-anchored, round 3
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
     "            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, fd_path(args[0]) if known else None))  # undecorated fd: unknown",
     "            pass", "F6b "),
    ("RX3 relative execveat with unknown cwd resolved against /", "reviewer",
     '                    v.breaches.append(Breach("B4", pid, f"relative execveat with unknown cwd: {p}")); continue',
     '                    base = "/"', "F6c "),
    ("RX4 relative chdir ignored (cwd unchanged)", "reviewer",
     "            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, newd if known else None))   # None: unknown (fail closed)",
     "            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, newd if known else None)) if p is None or p.startswith('/') else None",
     "F6d "),
    ("RX4b relative chdir turned into an unknown cwd", "reviewer",
     "            if p is not None and (p.startswith(\"/\") or base):",
     "            if p is not None and p.startswith(\"/\"):", "F6d "),
    # RX6 is INVERTED by structural round 3 (F-C): stripping " (deleted)" is now the defect.  The mutant re-adds it.
    ("RX6i (round 3, F-C) ' (deleted)' stripped from the exec path again", "reviewer-r2",
     "        target_clean = target\n", '        target_clean = target.replace(" (deleted)", "")\n', "P3-C1 "),
    # ---- review round 2 of the v2 vehicle: the reviewer's mutants adopted as committed rows (RX2/RX5r/RX7 of round
    #      1 had no committed row; NX3/NX4 survived round 2).  Anchors are on the round-3 code, same property.
    ("RX2 native access counted only when ret == 0 (an fd return is a success)", "reviewer",
     'ok_ret = ret != "?" and int(ret, 0) >= 0', 'ok_ret = ret != "?" and int(ret, 0) == 0', "F8 "),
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
     "        if name not in table_names():", "        if False:", "R17 "),
    ("RS3 a successful path syscall with an undeterminable path not BLIND", "own",
     "        if why and ok_ret and not is_exec:", "        if False:", "R12 "),
    ("RS4 a dirfd argument resolved as the cwd", "own",
     "            base = (cwd_at(pid, ts, before=before) if dpos is None",
     "            base = (cwd_at(pid, ts, before=before) if True", "R25 "),
    ("RS5 an unreadable or truncated path treated as no path", "own",
     '                why.append(f"argument {ppos + 1} {\'truncated\' if trunc else \'not readable\'}: {tok[:60]}")',
     "                pass", "R15 "),
    ("RS6 the native rule judges only the returned fd text (pre-round-3 behaviour)", "own",
     "        judged = paths + decorations(rest)", "        judged = decorations(rest)", "R1 "),
    ("RS7 fanotify_mark's path read from the wrong argument", "own", '"fanotify_mark": ((3, 4),)',
     '"fanotify_mark": ((0, 1),)', "R18 "),
    ("RS8 the thread-exec pairing dropped (a pid-changed exec stays unjudged)", "own",
     "        levs[idx] = (hts, head + mres.group(2))", "        pass", "C14 "),
    ("RS9 a pid-changed exec head counted as a complete file without its pairing", "own",
     '            v.blind.append(f"pid {tpid}: exec with a pid change to {leader} but no matching superseded record")',
     "            pass", "C15 "),
    ("RS10 a reused pid (events after an exit record) accepted", "own",
     "        if info.reused:", "        if False:", "C16 "),
    ("RS12 a chdir's own argument resolved against the NEW cwd", "own",
     'pid, ts, before=(name == "chdir"))', 'pid, ts, before=False)', "R27 "),
    # ---- review round 3 survivors, adopted VERBATIM (RY14's and RX2's anchor is kept as written for that reason).
    #      RY15 is now the RULE (only CLONE_FS shares the cwd); its row is the inverse mutation (a thread shares too).
    ("RY10 a pid-changed exec head of another name paired with the leader's resume", "reviewer",
     '        if not mres or not head.startswith(mres.group(1) + "("):', "        if not mres:", "C17 "),
    ("RY12 strace without -A (a reused pid truncates its file)", "reviewer",
     'STRACE_ARGS = ["-ff", "-A", "-q",', 'STRACE_ARGS = ["-ff", "-q",', "A1 "),
    ("RY14 an unknown outcome (= ?) counted as a success", "reviewer",
     'ok_ret = ret != "?" and int(ret, 0) >= 0', 'ok_ret = ret == "?" or int(ret, 0) >= 0', "Q1 "),
    ("RY15i (inverse of the adopted RY15) a thread without CLONE_FS shares the cwd", "reviewer",
     'shares_fs = fl is None or "CLONE_FS" in fl',  # re-anchored after F-4 (the regex it targeted is gone)
     'shares_fs = fl is None or bool(fl & {"CLONE_FS", "CLONE_THREAD"})', "T1 "),
    ("RY2 an absolute path judged only normalised", "reviewer",
     "                out += [p, os.path.normpath(p)]; resolved.append(out[-1]); continue",
     "                out += [os.path.normpath(p)]; resolved.append(out[-1]); continue", "P1 "),
    ("RY4 symlinkat's target dropped from the path table", "reviewer",
     '"symlinkat": ((1, 2), ("sym", 0, 0))', '"symlinkat": ((1, 2),)', "F10 "),
    # ---- round 4 own mechanisms (F-A/F-B/F-C), one row each
    ("RW1 socket addresses not judged", "own", "        if name in SOCKADDR_ARGS:\n            pos",
     "        if False:\n            pos", "S1 "),
    ("RW2 a relative sun_path judged by name only", "own",
     "                        paths += [os.path.join(base, sp), _norm(base, sp)]",
     "                        paths += [sp]", "S2 "),
    ("RW3 an undecoded socket address accepted", "own",
     '    undecoded = bool(re.fullmatch(r"0x[0-9a-f]+", t)) or t.endswith("...]") or t.endswith("...}")',
     "    undecoded = False", "S7 "),
    ("RW4 the sun_path scan reads inside quoted data", "own",
     "    sk = STR_MARK.join(sc.skeleton) if len(sc.skeleton) > 1 else (sc.skeleton[0] if sc.skeleton else \"\")",
     "    sk = t", "S8 "),  # re-anchored, round 3: sun_paths reads THE scanner's skeleton
    ("RW5 the decoration scan reads inside quoted data", "own",
     '            j = _skip_string(s, i)\n            while s.startswith("...", j):',
     '            j = i + 1\n            while s.startswith("...", j):', "D1 "),  # re-anchored, round 3
    ("RW6 getcwd's output not judged", "own", "        if name in OUTPUT_ARGS and ok_ret:", "        if False:", "S9 "),
    ("RW7 a successful indirect carrier not BLIND", "own", "        if name in INDIRECT and may_effect(ret):",
     "        if False:", "N1 "),
    ("RW8 a bpf pathname not BLIND", "own", '            elif name == "bpf" and "pathname=" in skel:',
     "            elif False:", "N2 "),
    ("RW9 a dynamic perf PMU not BLIND", "own",
     '            elif name == "perf_event_open" and not PERF_BUILTIN_RE.search(skel):', "            elif False:",
     "N3 "),
    ("RW10 fsconfig SET_PATH not BLIND", "own",
     '            elif name == "fsconfig" and re.search(r"\\bFSCONFIG_SET_(PATH|PATH_EMPTY|STRING)\\b", skel):',
     "            elif False:", "N5l "),
    # ---- structural round 3 (review of 0cace7c8): THE strace scanner; reviewer witnesses adopted as fixtures P3-*,
    #      each guard of the scanner reverted alone, each killed by its own witness
    ("R3A1 (F-A) a decoration starts only after a digit fd (AT_FDCWD<...> read as text)", "reviewer-r2",
     '_FD_TOKEN_RE = re.compile(r"-?\\d+|AT_FDCWD")', '_FD_TOKEN_RE = re.compile(r"-?\\d+")', "P3-A "),
    ("R3A2 (F-A) a stray '>' outside a decoration accepted", "own-r3",
     '        if c == ">" and not (i > 0 and s[i - 1] == "=" and cur and cur[-1] == "="):',
     '        if False:', "P3-A14 "),
    ("R3A3 (F-A) a raw '<' inside a decoration accepted", "own-r3",
     '    if "<" in raw:\n        raise TraceSyntaxError', '    if False:\n        raise TraceSyntaxError', "P3-A12 "),
    ("R3A4 (F-A) text glued after a decoration accepted", "own-r3",
     '    if k < len(s) and s[k] not in ",)]} \\t":', "    if False:", "P3-A13 "),
    ("R3A5 (F-A) a decoration's escapes not decoded (\\74 kept literally)", "own-r3",
     "    return Decor(raw, _unescape(raw), deleted, cwd), k", "    return Decor(raw, raw, deleted, cwd), k", "P3-A9 "),
    ("R3B1 (F-B) the argument list ends at the LAST ') ' of the line (the greedy regex reverted)", "reviewer-r2",
     "    k = sc.end\n", '    k = rest.rfind(") = ") + 1\n', "P3-B1 "),
    ("R3B2 (F-B) the return tail not checked against the grammar", "own-r3",
     "    if not TAIL_RE.fullmatch(tail):", "    if False:", "P3-B2 "),
    ("R3C1 (F-C) a deleted dir fd resolved as a base", "own-r3",
     "    if d is None or d.deleted or d.cwd_ambiguous:", "    if d is None or d.cwd_ambiguous:", "P3-C6 "),
    ("R3C2 (F-C) an AT_FDCWD decoration ending ' (deleted)' resolved as a base", "own-r3",
     "    if d is None or d.deleted or d.cwd_ambiguous:", "    if d is None or d.deleted:", "P3-C7 "),
    ("R3C3 (F-C) strace's (deleted) marker not read after the decoration", "own-r3",
     "    deleted = s.startswith(DELETED_MARK, k)\n", "    deleted = False\n", "P3-C6 "),
    ("R3C4 (F-C) AT_EMPTY_PATH exec of a deleted fd refused as unresolvable (the deleted file never judged)", "own-r3",
     "                if dd is None or dd.cwd:", "                if dd is None or dd.cwd or dd.deleted:", "P3-C3 "),
    ("RV1 (reviewer r2, verbatim) allow-prefix matched without the '/' boundary", "reviewer-r2",
     'target_clean.startswith(a.rstrip("/") + "/") for a in exec_allow', 'target_clean.startswith(a.rstrip("/")) for a in exec_allow', "P3-E1 "),
    ("RV4 (reviewer r2, verbatim) execveat relative to a decorated dirfd taken as absolute", "reviewer-r2",
     '                target = _norm(dpath, p)\n', '                target = p\n', "P3-I1 "),
    ("RV11 (reviewer r2, verbatim) vfork treated as sharing the cwd", "reviewer-r2",
     'if m.group("name") in ("fork", "vfork"):', 'if m.group("name") in ("fork",):', "P3-K1 "),
    ("RW11 an exec with an unknown outcome not BLIND", "own", "        if unknown_ret and (why or is_exec):",
     "        if unknown_ret and why:", "X5 "),
    ("RW12 the unified native rule skips exec (the pre-round-4 split)", "own",
     "native = [p for p in judged if NATIVE_DIR_RE.search(p)]",
     "native = [p for p in judged if NATIVE_DIR_RE.search(p) and not is_exec]", "X1 "),
    ("RW13 the trace set loses bind (an inventory name)", "own", 'TRACE_EXTRA = ("bind", ', "TRACE_EXTRA = (", "I1 "),
    ("RW14 the path table loses uselib (an inventory name)", "own",
     '"swapon", "swapoff", "uselib",', '"swapon", "swapoff",', "I1 "),
    ("RW15 mount's data string not declared as not-a-path", "own", '    "mount": (2, 4),', '    "mount": (2,),',
     "I3 "),
    ("RW16 an unresolvable path with an unknown outcome not BLIND", "own", "        if unknown_ret and (why or is_exec):",
     "        if unknown_ret and is_exec:", "Q3 "),
    # ---- round 5: the reviewer's round-4 mutants adopted VERBATIM in effect (anchors on the new fs-object code)
    ("RVW1b the native rule judges the decorations of the ARGUMENTS only (not the returned fd)", "reviewer",
     "        judged = paths + decorations(rest)", "        judged = paths + decorations(argstr)", "R28 "),
    ("RVW2b an fchdir recorded on the calling pid, not on the shared fs object", "reviewer",
     "            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, fd_path(args[0]) if known else None))",
     "            chdirs.setdefault((pid, None), []).append((ts, fd_path(args[0]) if known else None))", "R29 "),
    # ---- round 5 own mechanisms (R4-1, R4-2), one row each
    ("RZ1 an indirect carrier judged on success only (= ? clean)", "own",
     "        if name in INDIRECT and may_effect(ret):", "        if name in INDIRECT and ok_ret:", "Q4 "),
    ("RZ2 a chdir with outcome = ? ignored by the cwd timeline", "own",
     '        if not m or not may_effect(m.group("ret")):', '        if not m or m.group("ret") != "0":', "Q8 "),
    ("RZ2b an fchdir with outcome = ? taken as having moved to its fd", "own",
     "(ts, fd_path(args[0]) if known else None))", "(ts, fd_path(args[0])))", "Q9 "),
    ("RZ3 unshare(CLONE_FS) not modelled (the static owner of round 4)", "own",
     "        us = [t for t, _k in unshares.get(pid, ()) if t < ts or (t == ts and not strict)]", "        us = []",
     "ST1 "),
    ("RZ3b a CLONE_FS child follows the parent's CURRENT fs object, not the one at the clone", "own",
     "            return fsid_at(pp, cts, depth=depth + 1)", "            return fsid_at(pp, ts, depth=depth + 1)",
     "ST2 "),
    ("RZ3c an unshare(CLONE_FS) with an unknown outcome copies the cwd", "own",
     "            if not dict(unshares.get(p0, ())).get(t0, False):", "            if False:", "ST10 "),
    ("RZ4 the state-transition rule dropped", "own",
     "        if st_why:\n", "        if False:\n", "ST4 "),
    ("RZ4b the mount-table names not transitions", "own",
     "    if name in MOUNT_STATE:\n        return", "    if False:\n        return", "ST7 "),
    ("RZ5 the launcher phase dropped (the jail build is BLIND)", "own",
     "        if pid == root_launch[0]:\n            return True", "        if False:\n            return True", "ST9 "),
    ("RZ5b the launcher phase never ends (an exec'd child keeps the exemption)", "own",
     "        if root_launch is None or depth > 4096 or ts >= first_exec.get(pid, float(\"inf\")):",
     "        if root_launch is None or depth > 4096:", "ST9b "),
    ("RZ6 setns judged safe for any namespace", "own",
     "        return None if nst in SETNS_SAFE else", "        return None if True else", "ST6 "),
    ("RZ6b setns BLIND for every namespace", "own",
     "        return None if nst in SETNS_SAFE else", "        return None if False else", "ST6b "),
    ("RZ7 a failed state transition made BLIND", "own",
     "        st_why = state_change(name, args_l, in_launcher(pid, ts)) if may_effect(ret) else None",
     "        st_why = state_change(name, args_l, in_launcher(pid, ts))", "ST12 "),
    ("RZ8 undecoded unshare flags accepted", "own",
     '            return f"undecoded {name} flags {a0[:40]!r}"', "            return None", "ST14 "),
    ("RZ9 clone(CLONE_NEWNS) not a transition", "own",
     'CLONE_MODELLED = CLONE_PROC_FLAGS | SAFE_NS_FLAGS\n',
     'CLONE_MODELLED = CLONE_PROC_FLAGS | SAFE_NS_FLAGS | {"CLONE_NEWNS"}\n', "ST8 "),
    ("RZ10 setns dropped from the verifier's STATE (the class is derived, I4)", "own",
     '"unshare", "setns",\n                   "mount"', '"unshare",\n                   "mount"', "I4 "),
    ("RZ11 unshare not traced (the trace set loses a state transition)", "own",
     '"sendmsg", "sendto", "setns", "unshare", "vfork")', '"sendmsg", "sendto", "setns", "vfork")', "I4 "),
    # ---- round-5 review (structural replacement, F5-1/F5-2): the reviewer's own mutants RR2 and RR5 verbatim (their
    #      anchors survive the replacement), and the class equivalents of RR1 / RR3b / RR6 / RR7 on the new allowlist code
    #      (the reviewer's literal anchors were removed by the replacement; see NOT_APPLICABLE)
    ("RR2 a payload child inherits the launcher exemption (parent judged at t=0)", "RV-R5",
     "return pid in parent and in_launcher(parent[pid][0], parent[pid][1], depth + 1)",
     "return pid in parent and in_launcher(parent[pid][0], 0.0, depth + 1)", "R5-RR2 "),
    ("RR5 a failed exec ends the launcher phase", "RV-R5",
     'm.group("ret") != "?" and int(m.group("ret")) >= 0\n', 'm.group("ret") != "?"\n', "R5-RR5 "),
    ("R5S1 (class of RR1) undecoded flags exempt inside the launcher phase", "own-r5",
     "        if fl is None:\n", "        if fl is None and not launcher:\n", "R5-RR1 "),
    ("R5S2 (class of RR3b) setns judged on its first namespace only", "own-r5",
     "        return None if nst in SETNS_SAFE else", '        return None if nst.split("|")[0] in SETNS_SAFE else',
     "R5-RR3b "),
    ("R5S3 (class of RR6) the unshare allowlist judged only for a single flag", "own-r5",
     '        bad = sorted(fl - (UNSHARE_MODELLED if name == "unshare" else CLONE_MODELLED))\n',
     '        bad = sorted(fl - (UNSHARE_MODELLED if name == "unshare" else CLONE_MODELLED)) if len(fl) == 1 else []\n',
     "R5-RR6 "),
    ("R5S4 (class of RR7) an undecoded clone3 struct read as no flags", "own-r5",
     '        if not sk0.startswith("{"):\n            return None\n',
     '        if not sk0.startswith("{"):\n            return frozenset()\n', "R5-RR7 "),  # re-anchored, round 3
    ("R5S5 CLONE_NEWUSER added to the unshare allowlist", "own-r5",
     'UNSHARE_MODELLED = SAFE_NS_FLAGS | {"CLONE_FS"}', 'UNSHARE_MODELLED = SAFE_NS_FLAGS | {"CLONE_FS", "CLONE_NEWUSER"}',
     "R5-F1 "),
    ("R5S6 CLONE_NEWUSER no longer an fs split (a launcher child's chdir moves the root)", "own-r5",
     'FS_SPLIT_FLAGS = frozenset({"CLONE_FS", "CLONE_NEWNS", "CLONE_NEWUSER"})',
     'FS_SPLIT_FLAGS = frozenset({"CLONE_FS", "CLONE_NEWNS"})', "R5-LU "),
    ("R5S6b every decoded unshare an fs split (NEWNET too)", "own-r5",
     "                if fl is not None and not (fl & FS_SPLIT_FLAGS):\n",
     "                if fl is not None and not fl:\n", "R5-LUc "),
    ("R5S7 open_tree dropped from MOUNT_STATE", "own-r5",
     '"fsmount",\n                         "open_tree", "open_tree_attr"', '"fsmount",\n                         "open_tree_attr"',
     "R5-F2 "),
    ("R5S8 fspick and fsconfig dropped from MOUNT_STATE", "own-r5",
     '"open_tree", "open_tree_attr", "fsopen", "fspick", "fsconfig"})\n# Namespace',
     '"open_tree", "open_tree_attr", "fsopen"})\n# Namespace', "R5-F2p "),
    ("R5S9 the launcher's mount-API calls judged (the launcher exemption lost for MOUNT_STATE)", "own-r5",
     "    if launcher:\n        return None\n    if name in MOUNT_STATE:",
     "    if name in MOUNT_STATE:", "R5-F2l "),
    ("R5S10 fsopen not traced", "own-r5", '"fsmount", "fsopen", "io_uring_enter",', '"fsmount", "io_uring_enter",',
     "I4 "),
    ("R5S11 a clone token that is neither CLONE_ nor a signal accepted", "own-r5",
     'CLONE_TOKEN_RE = re.compile(r"CLONE_[A-Z_]+|SIG[A-Z0-9]+|0")',
     'CLONE_TOKEN_RE = re.compile(r"CLONE_[A-Z_]+|SIG[A-Z0-9]+|0|0x[0-9a-f]+")', "R5-CX "),
    ("R5S12 a clone without flags= read as no flags", "own-r5",
     "    if len(vals) != 1 or not vals[0]:\n        return None\n",
     "    if len(vals) != 1 or not vals[0]:\n        return frozenset()\n", "R5-CN "),
    # ---- structural round 2: the reviewer's surviving mutants X3 / X5 (adopted verbatim) and the F-4 regression
    ("S2X3 (reviewer X3) CLONE_NEWNS no longer an fs split", "rv-s1",
     'FS_SPLIT_FLAGS = frozenset({"CLONE_FS", "CLONE_NEWNS", "CLONE_NEWUSER"})',
     'FS_SPLIT_FLAGS = frozenset({"CLONE_FS", "CLONE_NEWUSER"})', "S2-WX3 "),
    ("S2X5 (reviewer X5) clone/clone3 with several flags= fields: the first one is used", "rv-s1",
     "    if len(vals) != 1 or not vals[0]:", "    if not vals or not vals[0]:", "S2-FP-K9 "),
    ("S2F4 (F-4) clone sharing read by a regex over the raw arguments again", "own-s2",
     '                        shares_fs = fl is None or "CLONE_FS" in fl\n',
     '                        shares_fs = bool(re.search(r"\\bCLONE_FS\\b", m.group("args")))\n', "S2-FP-K8 "),
    # not a row: "an undecoded clone read as NOT sharing" is an EQUIVALENT mutant (an undecoded clone is BLIND by
    # state_change whatever its sharing, so no verdict can change); recorded here, not silently dropped.
]
NOT_APPLICABLE = [
    ("RS11 a resume without a head accepted when it is not an exec (own)", "EQUIVALENT since structural round 3, "
     "measured: the mutant survived every fixture of ver2.log.  An UNPAIRED record is never a call under the strace "
     "grammar (it starts 'UNPAIRED <...'), so THE scanner refuses it and the line is BLIND through the fail-closed "
     "parse whatever the UNPAIRED branch does; C12 stays BLIND either way.  The UNPAIRED branch is kept for its message."),
    ("R3A6 (round 3, own) an unterminated decoration accepted as running to the end of the text", "EQUIVALENT, "
     "measured: a decoration with no '>' swallows the call's closing ')' too, so the argument list is unclosed and THE "
     "scanner refuses the line anyway (P3-A15 stays BLIND).  The unterminated check is defence in depth, kept."),
    ("RR1 / RR3 / RR3b / RR3c / RR6 / RR7 / RR8 (round-5 review, literal)", "their anchors (the CLONE_FS regex on the "
     "unshare args, SETNS_SAFE_RE, the CLONE_NEWNS regex in state_change, the clone3 '{' test) were REMOVED by the "
     "structural replacement: unshare / clone / clone3 / setns are now judged by an allowlist of DECODED flags. Their "
     "class is covered by R5S1 (RR1), R5S2 (RR3, RR3b), RZ6/ST6 (RR3c), R5S3 + RZ9 (RR6, RR8), R5S4 + R5S12 (RR7), each "
     "killed by the reviewer's own fixture inputs (R5-RR1, R5-RR3b, R5-RR6, R5-RR7, R5-CN). RED: the reviewer's logs "
     "show each literal mutant SURVIVED on 85124b1b (reviewer_mutants.log, reviewer_mutants2.log)."),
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
        ("L9 AF_UNIX socket paths (relative, inside a native-named cwd) through bind/connect/sendto/sendmsg are B3",
         ["python3", "-I", "-c", L9_PY.replace("{s}", "__S__")], "l9"),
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
        elif want == "l9":
            census = {n for n in l8_census(files, V) if n in L9_CALLS}
            seen = {m.group(1) for b in v.breaches if b.rule == "B3"
                    for m in [re.search(r"\): ([a-z_0-9]+)\(", b.detail)] if m}
            good = census == set(L9_CALLS) and census <= seen and not v.blind
            (ok if good else bad)(f"{lid}: census={sorted(census)} missing={sorted(census - seen)} "
                                  f"blind={v.blind[:1]} rc={p.returncode} err={p.stderr[-200:]!r}")
            continue
        else:
            good = want in rules
        (ok if good else bad)(f"{lid}: want {want}; got rules={sorted(rules)} execs={v.exec_count} files={len(files)} "
                              f"blind={v.blind[:1]}")
    # L10 (round 5, R4-2): the reviewer's live unshare(CLONE_FS) bypass, judged with the scratch NOT exec-allowed: the
    # leader's exec of ./x must be B1 naming the copy the KERNEL ran (scratch/evil/x, proven by the trace's own exec
    # line), never the /usr/bin/x the round-4 static owner computed.  L10c is the control (shared fs: evil2).
    for lid, uns, tgt, want_dir in (("L10 thread unshare(CLONE_FS) + chdir /usr/bin; leader execs ./x", "True",
                                     '"/usr/bin"', "evil"),
                                    ("L10c control: shared fs, thread chdir into evil2; leader execs ./x", "False",
                                     'S + "/evil2"', "evil2")):
        tr = trs / f"tr-{want_dir}"
        tr.mkdir()
        s10 = base / f"live10-{want_dir}"   # a fresh scratch: L8/L9 left native-named dirs in `s` (the builder refuses it)
        s10.mkdir()
        prog = L10_PY.replace("__S__", str(s10)).replace("__UNSHARE__", uns).replace("__TARGET__", tgt)
        fd = J.seccomp_memfd()
        try:
            jail = J.build_jail_argv(s10, PROJECT, real_claude=standin, seccomp_fd=fd)
            p = subprocess.run([strace, *V.STRACE_ARGS, "-o", f"{tr}/t", "--", *jail, "python3", "-I", "-c", prog],
                               capture_output=True, timeout=120, close_fds=True, pass_fds=(fd,),
                               env={"PATH": "/usr/bin:/bin"})
        finally:
            os.close(fd)
        raw = "".join(f.read_text(errors="replace") for f in sorted(tr.iterdir()))
        ran = f"{s10}/{want_dir}/x"
        out = p.stdout + p.stderr
        b1 = [b.detail for b in V.parse_trace(tr, exec_allow=["/usr/", "/bin/"], real=real, start_cwd=str(PROJECT),
                                              root_exec=jail[0]).breaches if b.rule == "B1"]
        good = (b"D20-L10" in out and 'execve("./x"' in raw and bool(re.search(r"unshare\(CLONE_FS\)\s+= 0", raw)) if uns == "True"
                else b"D20-L10" in out and 'execve("./x"' in raw) and any(d.endswith(ran) for d in b1)
        (ok if good else bad)(f"{lid}: want B1 {ran}; got B1={b1[:2]} rc={p.returncode} out={out[-120:]!r} "
                              f"unshare={[ln[18:80] for ln in raw.splitlines() if 'unshare(CLONE_FS' in ln][:2]}")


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
        sys.path.insert(0, str(HERE))
        inv = load(HERE / "d20_syscall_inventory.py", "d20_inv_vt")
        pcache: dict = {}
        sres = structural(V, inv, pcache, base)
        for sid in STRUCT_IDS:
            (ok if sres[sid][0] else bad)(f"{sid} structural ({sres[sid][1]})")
        ok_self, reasons = V.selftest()
        (ok if ok_self else bad)(f"verifier selftest ({'; '.join(reasons) or 'golden good/bad/empty as expected'})")
        src = (HERE / "d20_verifier.py").read_text()
        mdir = base / "mut"
        mdir.mkdir()
        for n, (mid, origin, old, new, killer) in enumerate(MUTANTS):
            if src.count(old) != 1:
                drift(f"mutant {mid}: anchor found {src.count(old)} times (want exactly 1) - the table is stale, not a kill")
                continue
            mp = mdir / f"vm{n}.py"
            mp.write_text(src.replace(old, new))
            mod = load(mp, f"vm{n}")
            r = evaluate(mod, fx, base / f"fxm{n}")
            failed = [fid for fid, *_ in fx if not r[fid]]
            sm = structural(mod, inv, pcache, base)
            failed += [f"{sid} " for sid in STRUCT_IDS if not sm[sid][0]]
            killed = any(f.startswith(killer) for f in failed)
            (ok if killed else bad)(f"mutant {mid} [{origin}] {'killed by' if killed else 'SURVIVED'} {killer.strip()}"
                                    f" (failing fixtures: {[f.split(' ')[0] for f in failed]})")
        isrc = (HERE / "d20_syscall_inventory.py").read_text()
        for n, (mid, old, new, killer) in enumerate(INV_MUTANTS):
            if isrc.count(old) != 1:
                drift(f"mutant {mid}: anchor found {isrc.count(old)} times (want exactly 1) - the table is stale, not a kill")
                continue
            mp = mdir / f"im{n}.py"
            mp.write_text(isrc.replace(old, new))
            sm = structural(V, load(mp, f"im{n}"), {}, base)
            failed = [sid for sid in STRUCT_IDS if not sm[sid][0]]
            killed = killer in failed
            (ok if killed else bad)(f"mutant {mid} [inventory] {'killed by' if killed else 'SURVIVED'} {killer} (failing: {failed})")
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
    print(f"RESULT: pass={PASS} fail={FAIL} anchor_drift={DRIFT}")
    return 1 if FAIL else (ANCHOR_DRIFT_RC if DRIFT else 0)


if __name__ == "__main__":
    sys.exit(main())
