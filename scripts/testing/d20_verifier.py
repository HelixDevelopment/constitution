#!/usr/bin/env python3
"""d20_verifier.py - exec-allowlist verifier of `strace -ff` traces (the MEASUREMENT half of D20 by construction).

Purpose: after a jailed child ran (scripts/testing/d20_jail.py), read the kernel trace of it and every descendant and
  prove that no process DID reach the asset (docs/qa/claude_live/THREAT_BOUNDARY.md). The rules are an allowlist over
  the exec'd PATH STRINGS the kernel recorded; they are LEXICAL over those strings (see "Limits" below):
  - every SUCCESSFUL execve AND execveat (incl. AT_EMPTY_PATH through the `-y` fd decoration) is resolved to an
    absolute path (relative paths against a per-pid cwd tracked from chdir/fchdir and the clone parent; the cwd is
    SHARED only on CLONE_FS - a thread without CLONE_FS has its own, round 4 F-H);
  - B1 exec of a path outside the declared exec-allowed prefixes is a breach;
  - B2 exec of the real claude (its IN-JAIL bind path, RealIds.paths) whose argv is not exactly [<any>, "--version"]
    (or another declared allowed argv) is a breach; a truncated argv ("...") counts as beyond;
  - B3 ONE native-name rule (round 4, F-B) for EVERY traced call, exec included, applied BEFORE any other rule: the
    resolved name arguments (PATH_ARGS: a relative path against the tracked cwd, a dirfd path against the dirfd's -y
    decoration, a symlink target against the link's dir; judged raw AND lexically normalised), every -y fd decoration
    of the line OUTSIDE quoted strings (dirfds, fds, the returned fd), every AF_UNIX sun_path (SOCKADDR_ARGS) and the
    getcwd output.  A native name on a successful call is a breach, on a failed call a native probe (inside the jail
    those paths do not exist), on a call whose outcome is unknown ("= ?", F-C) BLIND.  Quoted data that is not a name
    (argv, xattr values, buffers) is never judged.  A successful call whose name cannot be resolved (unknown cwd,
    undecorated dirfd, unreadable or truncated string, an undecoded socket address, an indirect carrier - INDIRECT) is
    BLIND, never clean; so is an exec, or a call with an unresolvable name, whose outcome is "= ?".
    The traced set is derived from the kernel's syscall table by scripts/testing/d20_syscall_inventory.py (F-A);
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
  from the kernel's walk); indirect carriers (bpf pathname, perf uprobe path, fsconfig values, io_uring rings) are not
  resolved - a successful one is BLIND; a walk the KERNEL derives from file content (a shebang interpreter, the
  ELF PT_INTERP loader, a binfmt_misc handler) prints no syscall of its own. These are jail-closed, not
  verifier-closed (THREAT_BOUNDARY.md R14..R18).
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

VERIFIER_VERSION = "d20-verifier/3"
# -q (not -qq): keeps the "+++ exited with N +++" / "+++ killed by SIG +++" records the completeness rule needs.
# --pidns-translation: strace runs outside the jail's pid namespace; a clone return inside it is printed as
#   "= 2 /* 4095159 in strace's PID NS */" and the trace FILE is named by the second number.
# -A (round 3, N7): append, so a REUSED pid appends to its file and the verifier sees events after the exit record
#   (BLIND) instead of strace silently truncating the earlier process's trace.
# trace= (round 4, F-A): strace's %file class PLUS every name of the inventory that %file does not carry - the exec,
#   cwd and process calls, the AF_UNIX socket-address calls and the indirect carriers.  The set is DERIVED, not chosen:
#   scripts/testing/d20_syscall_inventory.py classifies every kernel syscall with a string or socket-address parameter,
#   and test_d20_verifier.py (I1..I6) proves, live and in both directions, that the names strace prints under this
#   expression are exactly the keys of the verifier's tables.
TRACE_EXTRA = ("bind", "bpf", "chdir", "clone", "clone3", "connect", "execve", "execveat", "fchdir", "fork",
               "fsmount", "fsopen", "io_uring_enter", "io_uring_register", "io_uring_setup", "perf_event_open", "sendmmsg",
               "sendmsg", "sendto", "setns", "unshare", "vfork")
STRACE_ARGS = ["-ff", "-A", "-q", "-y", "--pidns-translation", "-ttt", "-s", "4096",
               "-e", "trace=%file," + ",".join(TRACE_EXTRA)]
EXIT_RE = re.compile(r"^\+\+\+ (exited with -?\d+|killed by SIG[A-Z0-9]+( \(core dumped\))?|superseded by execve in pid \d+) \+\+\+$")
PIDNS_RE = re.compile(r"/\* (\d+) in strace's PID NS \*/")
# The name ends at "/", end of text, or a trace delimiter: a quote (a quoted path argument), ">" (the end of a -y fd
# decoration) or whitespace. Measured 2026-12-08 (test_d20_verifier.py F9/F10): with only "/" or end of text, a stat of
# the dir itself and a symlink TO the dir were missed, because in a trace line the name is followed by '"'.
NATIVE_DIR_RE = re.compile(r"(^|/)\.claude(-claude[1-5]|[1-5])(?=[/\"'>\s]|$)")
NATIVE_ALIAS_RE = re.compile(r"(^|/)claude[1-5]$")
LINE_RE = re.compile(r"^(?P<ts>\d+\.\d+) (?P<rest>.*)$")
# Structural round 3 (review of 0cace7c8, F-A/F-B/F-C): the strace text grammar is read by ONE scanner (_scan below)
# and nothing else - no regex across a line, no second hand-written scanner.  These two regexes only match SINGLE
# tokens the scanner has already delimited (the call name before "(", the return tail after the return value).
CALL_NAME_RE = re.compile(r"[a-z_0-9]+")
RET_RE = re.compile(r"-?\d+(?!x)|0x[0-9a-f]+|\?")
# the return tail strace 6.19 prints after the value (and after a returned fd's decoration): nothing, an errno with its
# text, the pid-namespace comment of a clone return.  Anything else is not this grammar: the line is BLIND.
TAIL_RE = re.compile(r"(?: [A-Z][A-Z0-9_]*(?: \([^()<>\"]*\))?)?(?: /\* \d+ in strace's PID NS \*/)?")
# strace prints the interrupted call's NAME, or the literal "system call" when it cannot name it (measured on
# this host: "restart_syscall(<... resuming interrupted system call ...>)" in the inventory probe).
RESTART_RE = re.compile(r"restart_syscall\(<\.\.\. resuming interrupted (?:[a-z_0-9]+|system call) \.\.\.>\)")
PIDCHANGE_RE = re.compile(r"^(?P<head>(execve|execveat)\(.*?)\s*<pid changed to (?P<leader>\d+) \.\.\.>$")
SUPERSEDED_RE = re.compile(r"^\+\+\+ superseded by execve in pid (\d+) \+\+\+$")

# PATH TABLE (review round 2 of the v2 vehicle, N1; re-derived in round 4 from the kernel table, F-A): every traced
# syscall with a FILE SYSTEM path argument, with the position of each.
#   (None, i)    argument i is a path relative to the cwd;
#   (d, i)       argument i is a path relative to the dirfd in argument d (AT_FDCWD = the cwd);
#   ("sym", i, j) argument i is a symlink TARGET, resolved relative to the dir of the link path resolved by spec j of
#                 the same tuple (an EARLIER spec).
#   A NULL path names nothing (mount's source, for example) unless it has a dirfd: then the dirfd itself is the target.
# A traced syscall whose name is in neither table is BLIND (an unenumerated syscall is never "nothing to check").
# The keys equal the "path" kind of d20_syscall_inventory.CLASSIFY (test I2) and the argument positions agree with
# the strings strace prints for every name (test I3, live).  Control needles in test_d20_verifier.py: L8 (live: path
# syscalls after a chdir into a native-named dir must all be B3, checked against an independent census of the raw
# lines) and R17 (an unknown name is BLIND).  Entries NOT exercised live by L8 are covered by fixtures (stated).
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
# Top-level string arguments of PATH_ARGS calls that are NOT paths (xattr names, a mount's type and data).  The live
# inventory test (I3) checks that every string strace prints for a traced call is at a PATH_ARGS position or here.
STRING_NOT_PATH: dict[str, tuple[int, ...]] = {
    **{n: (1, 2) for n in ("getxattr", "lgetxattr", "setxattr", "lsetxattr", "removexattr", "lremovexattr")},
    **{n: (3, 4) for n in ("getxattrat", "setxattrat", "removexattrat")},
    "mount": (2, 4),
}
# AF_UNIX socket addresses (round 4, F-A): the argument holding the sockaddr (bind, connect, sendto) or the msghdr /
# mmsghdr array whose msg_name is one (sendmsg, sendmmsg).  A sun_path names a FILE SYSTEM path (bind creates it,
# connect and sendto open it) and is judged by the native rule like any path; an abstract name (@"...") is not in the
# file system.  An address strace could not decode (a bare pointer) on a successful call is BLIND.
SOCKADDR_ARGS: dict[str, int] = {"bind": 1, "connect": 1, "sendto": 4, "sendmsg": 1, "sendmmsg": 1}
# Indirect carriers (round 4, F-A): a path reached through a structure or a ring strace does not decode.  A SUCCESSFUL
# call is BLIND unless the decoded form shows no path (bpf without pathname=, perf_event_open of a builtin PMU type,
# fsconfig with a command that takes no path or string value).  Inside the jail io_uring is denied by seccomp.
INDIRECT = frozenset({"bpf", "perf_event_open", "fsconfig", "io_uring_setup", "io_uring_enter", "io_uring_register"})
PERF_BUILTIN_RE = re.compile(r"\btype=PERF_TYPE_(HARDWARE|SOFTWARE|TRACEPOINT|HW_CACHE|RAW|BREAKPOINT)\b")
# Strings the KERNEL writes back: judged as output (a native cwd reported by getcwd is a breach on success).
OUTPUT_ARGS: dict[str, int] = {"getcwd": 0}
# Traced syscalls with no name argument at all (their fd decorations and returned fd are still judged).
NO_PATH_ARGS = frozenset({"fchdir", "clone", "clone3", "fork", "vfork", "unshare", "setns", "fsmount", "fsopen"})
# PATH-RESOLUTION STATE TRANSITIONS (round 5, R4-2; structural replacement after the round-5 review, F5-1/F5-2): every
# call that changes HOW a later path string is resolved - the cwd (chdir, fchdir), the root (chroot, pivot_root, setns
# of a mount namespace), the mount table or a mount object (the whole MOUNT API: mount, umount, umount2, open_tree,
# open_tree_attr, fsopen, fspick, fsconfig, fsmount, move_mount, mount_setattr; a new mount namespace through unshare /
# clone / clone3) or which processes SHARE a cwd (clone / clone3 / fork / vfork CLONE_FS, unshare CLONE_FS).  The set
# equals d20_syscall_inventory.STATE_TRANSITION, checked against a lower bound derived from the kernel's own sources
# (test I4: the clone/unshare/setns flag parameters and the mount API the uapi mount.h documents, live trace set).
# The verifier MODELS the cwd transitions (per fs object: a CLONE_FS child shares its parent's object at clone time; an
# unshare whose flags hold CLONE_FS, CLONE_NEWNS or CLONE_NEWUSER gives the caller a copy - ksys_unshare forces CLONE_FS
# for both namespace flags) and judges the rest by an ALLOWLIST, never a denylist:
#   - every MOUNT_STATE call that may have taken effect is BLIND outside the launcher phase;
#   - unshare / clone / clone3 are BLIND outside the launcher phase unless their DECODED flags are all in the modelled
#     allowlist (UNSHARE_MODELLED / CLONE_MODELLED); flags strace could not decode are BLIND everywhere (a launcher's
#     undecoded unshare could have split a shared cwd either way);
#   - setns is BLIND unless its nstype is exactly one decoded namespace of SETNS_SAFE.
# The launcher phase: the root (the jail launcher) and every process it cloned, until that process's first successful
# exec - the launcher builds the jail with exactly these calls.  TRUST ASSUMPTION: the launcher binary (root_exec) is
# trusted to build the jail; its calls are not judged (THREAT_BOUNDARY.md revision 5, row I15).
STATE = frozenset({"chdir", "fchdir", "chroot", "pivot_root", "clone", "clone3", "fork", "vfork", "unshare", "setns",
                   "mount", "umount", "umount2", "move_mount", "mount_setattr", "fsmount", "open_tree",
                   "open_tree_attr", "fsopen", "fspick", "fsconfig"})
MOUNT_STATE = frozenset({"chroot", "pivot_root", "mount", "umount", "umount2", "move_mount", "mount_setattr", "fsmount",
                         "open_tree", "open_tree_attr", "fsopen", "fspick", "fsconfig"})
# Namespace / sharing flags whose effect on path resolution is nil or modelled (the dispatcher's safe set, round-5
# structural item 1): a new net / uts / ipc / cgroup / time / pid namespace changes no path lookup; SYSVSEM and FILES
# unshare semaphore undo lists and the fd table (fd decorations are read from strace, not modelled from sharing).
SAFE_NS_FLAGS = frozenset({"CLONE_NEWNET", "CLONE_NEWUTS", "CLONE_NEWIPC", "CLONE_NEWCGROUP", "CLONE_NEWTIME",
                           "CLONE_NEWPID", "CLONE_SYSVSEM", "CLONE_FILES"})
# unshare: CLONE_FS is MODELLED (the caller gets a copy of its fs object).  NEWNS and NEWUSER are not in the allowlist.
UNSHARE_MODELLED = SAFE_NS_FLAGS | {"CLONE_FS"}
# the flags after which the caller no longer shares its fs object (kernel/fork.c ksys_unshare: NEWNS and NEWUSER imply FS)
FS_SPLIT_FLAGS = frozenset({"CLONE_FS", "CLONE_NEWNS", "CLONE_NEWUSER"})
# clone / clone3: the process-creation flags (none changes a path lookup; CLONE_FS is modelled through `parent`)
CLONE_PROC_FLAGS = frozenset({"CLONE_VM", "CLONE_FS", "CLONE_SIGHAND", "CLONE_PIDFD", "CLONE_PTRACE", "CLONE_VFORK",
                              "CLONE_PARENT", "CLONE_THREAD", "CLONE_SETTLS", "CLONE_PARENT_SETTID",
                              "CLONE_CHILD_CLEARTID", "CLONE_DETACHED", "CLONE_UNTRACED", "CLONE_CHILD_SETTID",
                              "CLONE_IO", "CLONE_CLEAR_SIGHAND", "CLONE_INTO_CGROUP"})
CLONE_MODELLED = CLONE_PROC_FLAGS | SAFE_NS_FLAGS
SETNS_SAFE = frozenset({"CLONE_NEWNET", "CLONE_NEWUTS", "CLONE_NEWIPC", "CLONE_NEWCGROUP", "CLONE_NEWTIME",
                        "CLONE_NEWPID", "CLONE_NEWUSER"})
CLONE_FLAGS_RE = re.compile(r"(0|CLONE_[A-Z_]+)(\|CLONE_[A-Z_]+)*")
CLONE_TOKEN_RE = re.compile(r"CLONE_[A-Z_]+|SIG[A-Z0-9]+|0")


def unshare_flags(args: list[str]) -> frozenset[str] | None:
    """The decoded flag set of an unshare, or None when strace did not decode it (a hex residue, a missing argument)."""
    f = args[0].strip() if args else ""
    if not CLONE_FLAGS_RE.fullmatch(f):
        return None
    return frozenset(t for t in f.split("|") if t != "0")


def clone_flags(name: str, args: list[str]) -> frozenset[str] | None:
    """The decoded CLONE_* set of a clone / clone3 (the exit signal is dropped), or None when strace printed no single
    flags= field, an undecoded clone3 struct, or any token that is not a CLONE_ name, a signal name or 0."""
    if name == "clone3":
        a0 = args[0].strip() if args else ""
        # strace 6.19: `{entering struct}` or `{entering struct} => {exiting values}` (re-measured, round 3).  The
        # entering struct is the text up to the brace that closes the FIRST one, found on THE scanner's skeleton
        # (strings / decorations masked); anything else is undecoded (None), never guessed.
        try:
            sk = _scan(a0).skeleton
        except TraceSyntaxError:
            return None
        sk0 = sk[0] if len(sk) == 1 else ""
        if not sk0.startswith("{"):
            return None
        depth, end = 0, -1
        for k, ch in enumerate(sk0):
            depth += ch in "{[(" ; depth -= ch in "}])"
            if depth == 0:
                end = k; break
        if end < 0 or (sk0[end + 1:] and not re.fullmatch(r" => \{.*\}", sk0[end + 1:])):
            return None
        try:
            fields = split_args(sk0[1:end])
        except TraceSyntaxError:
            return None
    else:
        fields = args
    vals = [a.strip()[6:] for a in fields if a.strip().startswith("flags=")]
    if len(vals) != 1 or not vals[0]:
        return None
    toks = vals[0].split("|")
    if not all(CLONE_TOKEN_RE.fullmatch(t) for t in toks):
        return None
    return frozenset(t for t in toks if t.startswith("CLONE_"))


def flags_of(name: str, args: list[str]) -> frozenset[str] | None:
    return unshare_flags(args) if name == "unshare" else clone_flags(name, args)


def table_names() -> frozenset[str]:
    """Every name the verifier judges: the live trace set must equal this (test I1)."""
    return frozenset(PATH_ARGS) | frozenset(SOCKADDR_ARGS) | INDIRECT | frozenset(OUTPUT_ARGS) | NO_PATH_ARGS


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


class TraceSyntaxError(ValueError):
    """strace text that has no single reading under the strace 6.19 grammar the verifier models.  Every caller turns
    it into BLIND: an ambiguous line is never guessed (structural round 3)."""


@dataclass(frozen=True)
class Decor:
    """One -y fd decoration.  raw: the text between "<" and ">" as strace printed it (escaped); value: the decoded path;
    deleted: strace's "(deleted)" marker printed AFTER ">" (strace 6.19, a deleted file or dir); cwd: an AT_FDCWD<...>
    decoration (strace reads it from /proc/PID/cwd, so the kernel's own " (deleted)" suffix sits INSIDE the value and
    cannot be told from a directory with that name - see cwd_ambiguous)."""
    raw: str
    value: str
    deleted: bool
    cwd: bool

    @property
    def cwd_ambiguous(self) -> bool:
        return self.cwd and self.value.endswith(" (deleted)")


_OPENERS = {"(": ")", "[": "]", "{": "}"}
STR_MARK = "\x00"     # a quoted string in a skeleton
OPAQUE_MARK = "\x02"  # a decoration or a comment in a skeleton
_FD_TOKEN_RE = re.compile(r"-?\d+|AT_FDCWD")
_WORD_BREAK = set(",([{=| \t")
DELETED_MARK = "(deleted)"


def _unescape(raw: str) -> str:
    """Decode strace's C escapes (\\", \\\\, \\n, \\t, octal \\74 / \\76, \\xHH) of a string body or a decoration."""
    try:
        return raw.encode("latin-1", "backslashreplace").decode("unicode_escape").encode("latin-1").decode("utf-8", "replace")
    except (UnicodeDecodeError, UnicodeEncodeError):
        raise TraceSyntaxError(f"undecodable escapes: {raw[:60]!r}") from None


def _skip_string(s: str, i: int) -> int:
    """i is at an opening quote: -> the index just past the closing quote (backslash escapes honoured).  An
    unterminated string is a TraceSyntaxError (it used to run silently to the end of the text)."""
    j, n = i + 1, len(s)
    while j < n and s[j] != '"':
        j += 2 if s[j] == "\\" else 1
    if j >= n:
        raise TraceSyntaxError(f"unterminated string at {i}: {s[i:i + 60]!r}")
    return j + 1


def _decoration_at(s: str, i: int, cwd: bool) -> tuple[Decor, int]:
    """s[i] is the "<" that opens a decoration: -> (Decor, index past it).  strace 6.19 prints "<" and ">" INSIDE a
    decoration as \\74 and \\76, so the decoration ends at the FIRST ">"; a raw "<" before it, a missing ">", or text
    glued after it (other than strace's "(deleted)" marker) is not this grammar."""
    k = s.find(">", i + 1)
    if k < 0:
        raise TraceSyntaxError(f"unterminated decoration at {i}: {s[i:i + 60]!r}")
    raw = s[i + 1:k]
    if "<" in raw:
        raise TraceSyntaxError(f"raw '<' inside a decoration (strace escapes it): {s[i:k + 1][:80]!r}")
    k += 1
    deleted = s.startswith(DELETED_MARK, k)
    if deleted:
        k += len(DELETED_MARK)
    if k < len(s) and s[k] not in ",)]} \t":
        raise TraceSyntaxError(f"text glued after a decoration: {s[i:k + 20][:80]!r}")
    return Decor(raw, _unescape(raw), deleted, cwd), k


@dataclass
class _Scan:
    args: list[str]            # the top-level arguments, raw text (strings, decorations and comments kept verbatim)
    decors: list[Decor]        # every decoration found at ANY depth (never inside a string or a comment)
    skeleton: list[str]        # per argument: the text, each string as STR_MARK, each decoration / comment OPAQUE_MARK
    strings: list[list[str]]   # per argument: the raw string tokens (with quotes and any "..." suffix), in order
    end: int                   # index just past the scanned text (past the closing ")" when close=")")


def _scan(s: str, i: int = 0, close: str | None = None) -> _Scan:
    """THE scanner of the strace argument grammar (structural round 3).  Strings, /* */ comments and -y decorations
    are OPAQUE: no character inside them is ever read as syntax.  A decoration starts at "<" only right after a token
    that is a whole decimal fd or AT_FDCWD.  Brackets must balance and match; a "<" or ">" anywhere else, an
    unterminated string / comment / decoration, or an unbalanced bracket is a TraceSyntaxError.  close=")" scans an
    argument list up to its own closing ")" (the call's), else the whole text."""
    out, decors, skel, strs = [], [], [], []
    cur, cur_sk, cur_str, stack = [], [], [], []
    n, wstart = len(s), i

    def flush():
        out.append("".join(cur).strip()); skel.append("".join(cur_sk).strip()); strs.append(list(cur_str))
        cur.clear(); cur_sk.clear(); cur_str.clear()
    while i < n:
        c = s[i]
        if c == '"':
            j = _skip_string(s, i)
            while s.startswith("...", j):
                j += 3
            cur.append(s[i:j]); cur_sk.append(STR_MARK); cur_str.append(s[i:j]); i = j; wstart = i; continue
        if s.startswith("/*", i):
            j = s.find("*/", i + 2)
            if j < 0:
                raise TraceSyntaxError(f"unterminated comment at {i}")
            cur.append(s[i:j + 2]); cur_sk.append(OPAQUE_MARK); i = j + 2; wstart = i; continue
        if s.startswith("<<", i):
            # strace's shift notation in a decoded flag (`21<<MAP_HUGE_SHIFT`, re-measured): a decoration never starts
            # with a raw "<" (strace prints it \\74), so "<<" is always the operator
            cur.append("<<"); cur_sk.append("<<"); i += 2; wstart = i; continue
        if c == "<":
            word = s[wstart:i]
            if not _FD_TOKEN_RE.fullmatch(word):
                raise TraceSyntaxError(f"'<' not after an fd token at {i}: {s[max(0, i - 20):i + 20]!r}")
            d, j = _decoration_at(s, i, word == "AT_FDCWD")
            decors.append(d); cur.append(s[i:j]); cur_sk.append(OPAQUE_MARK); i = j; wstart = i; continue
        if c == ">" and not (i > 0 and s[i - 1] == "=" and cur and cur[-1] == "="):
            raise TraceSyntaxError(f"'>' outside a decoration at {i}: {s[max(0, i - 20):i + 20]!r}")
        if c in _OPENERS:
            stack.append(_OPENERS[c])
        elif c in ")]}":
            if not stack:
                if c == close:
                    flush()
                    if out == [""]:
                        out.clear(); skel.clear(); strs.clear()
                    return _Scan(out, decors, skel, strs, i + 1)
                raise TraceSyntaxError(f"unbalanced {c!r} at {i}: {s[max(0, i - 20):i + 20]!r}")
            if stack.pop() != c:
                raise TraceSyntaxError(f"mismatched {c!r} at {i}: {s[max(0, i - 20):i + 20]!r}")
        if c == "," and not stack:
            flush(); i += 1; wstart = i; continue
        cur.append(c); cur_sk.append(c); i += 1
        if c in _WORD_BREAK or c in ")]}":
            wstart = i
    if close is not None:
        raise TraceSyntaxError(f"argument list not closed by {close!r}")
    if stack:
        raise TraceSyntaxError(f"unclosed {stack[-1]!r} at end of text")
    if cur or out:
        flush()
    return _Scan(out, decors, skel, strs, i)


@dataclass
class Call:
    """One parsed syscall record.  group() keeps the interface of the regex match it replaced (name, args, ret,
    tail) so the rules read the same fields; every field comes from _scan."""
    name: str
    argstr: str
    ret: str
    tail: str
    scan: _Scan
    ret_decor: Decor | None

    def group(self, k: str) -> str:
        return {"name": self.name, "args": self.argstr, "ret": self.ret, "tail": self.tail}[k]

    @property
    def decors(self) -> list[Decor]:
        return self.scan.decors + ([self.ret_decor] if self.ret_decor else [])


def parse_call(rest: str) -> Call:
    """`name(args) = ret[<returned fd>][tail]` -> Call, or TraceSyntaxError when the text has no single reading."""
    j = rest.find("(")
    if j <= 0 or not CALL_NAME_RE.fullmatch(rest[:j]):
        raise TraceSyntaxError(f"no call name: {rest[:60]!r}")
    mrs = RESTART_RE.match(rest)
    # restart_syscall prints a fixed resume marker as its argument list (re-measured on strace 6.19): the one place a
    # "<" opens no decoration.  Matched as a whole fixed form, never by relaxing the scanner.
    sc = _Scan([], [], [], [], mrs.end()) if mrs else _scan(rest, j + 1, close=")")
    k = sc.end
    m = re.compile(r"\s+= ").match(rest, k)
    if not m:
        raise TraceSyntaxError(f"no ' = ' after the argument list: {rest[k:k + 40]!r}")
    k = m.end()
    mr = RET_RE.match(rest, k)
    if not mr:
        raise TraceSyntaxError(f"no return value: {rest[k:k + 40]!r}")
    ret, k = mr.group(0), mr.end()
    ret_decor = None
    if rest.startswith("<", k):
        if not ret.isdigit():
            raise TraceSyntaxError(f"a decoration after a non-fd return {ret!r}")
        ret_decor, k = _decoration_at(rest, k, False)
    tail = rest[k:]
    if not TAIL_RE.fullmatch(tail):
        raise TraceSyntaxError(f"return tail is not strace grammar: {tail[:60]!r}")
    return Call(rest[:j], rest[j + 1:sc.end - 1], ret, tail, sc, ret_decor)


def try_call(rest: str) -> Call | None:
    """parse_call, or None when the line has no single reading (the caller reports it BLIND)."""
    try:
        return parse_call(rest)
    except TraceSyntaxError:
        return None


def split_args(s: str) -> list[str]:
    """Split a strace argument list at top-level commas, through THE scanner (raises TraceSyntaxError)."""
    return _scan(s).args


def unquote(tok: str) -> tuple[str | None, bool]:
    """'"abc"...' -> ("abc", truncated=True). Not a string -> (None, False)."""
    tok = tok.strip()
    trunc = tok.endswith("...")
    if trunc:
        tok = tok[:-3]
    if len(tok) < 2 or tok[0] != '"' or tok[-1] != '"':
        return None, trunc
    try:
        return _unescape(tok[1:-1]), trunc
    except TraceSyntaxError:
        return None, trunc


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


def decor_of(tok: str) -> Decor | None:
    """The decoration when the token is exactly one decorated fd (N<...> or AT_FDCWD<...>, with strace's (deleted)
    marker allowed after it), else None.  Read through THE scanner."""
    t = tok.strip()
    m = _FD_TOKEN_RE.match(t)
    if not m or not t.startswith("<", m.end()):
        return None
    try:
        d, k = _decoration_at(t, m.end(), m.group(0) == "AT_FDCWD")
    except TraceSyntaxError:
        return None
    return d if k == len(t) else None


def fd_path(tok: str) -> str | None:
    """The decoded path of a decorated fd token; None when the token is undecorated, or when the decoration does not
    name a dir the verifier can resolve against: a DELETED fd (its name is the path it HAD) and an AT_FDCWD decoration
    ending " (deleted)" (a deleted cwd and a dir with that name print the same: ambiguous)."""
    d = decor_of(tok)
    if d is None or d.deleted or d.cwd_ambiguous:
        return None
    return d.value


def decorations(text: str) -> list[str]:
    """The decoded value of every -y fd decoration in a call line (or in an argument list), never from inside a quoted
    string or a comment: the dirfd and fd arguments and the returned fd.  Raises TraceSyntaxError."""
    c = try_call(text) if CALL_NAME_RE.match(text) and "(" in text else None
    ds = c.decors if c is not None else _scan(text).decors
    return [d.value for d in ds]


def sun_paths(tok: str) -> tuple[list[tuple[str, bool]], bool]:
    """-> ([(sun_path, truncated)], undecoded) for the socket-address token of bind/connect/sendto or the msghdr /
    mmsghdr token of sendmsg/sendmmsg.  Abstract names (sun_path=@"...") are not file system paths and are skipped.
    undecoded: the address is a bare pointer strace could not read (sockaddr 0x..., msg_name=0x...) or the token is
    cut short.  Read through THE scanner's skeleton (structural round 3): a field name inside a quoted data buffer, a
    decoration or a comment is never read as a field."""
    t = tok.strip()
    undecoded = bool(re.fullmatch(r"0x[0-9a-f]+", t)) or t.endswith("...]") or t.endswith("...}")
    sc = _scan(t)
    sk = STR_MARK.join(sc.skeleton) if len(sc.skeleton) > 1 else (sc.skeleton[0] if sc.skeleton else "")
    strs = [x for a in sc.strings for x in a]
    out, si, i, n = [], 0, 0, len(sk)
    while i < n:
        if sk[i] == STR_MARK:
            si += 1; i += 1; continue
        if sk.startswith("msg_name=0x", i):
            undecoded = True
        if sk.startswith("sun_path=", i):
            j = i + len("sun_path=")
            if j < n and sk[j] == STR_MARK:
                v, trunc = unquote(strs[si])
                if v is not None:
                    out.append((v, trunc))
                else:
                    undecoded = True
                si += 1; i = j + 1; continue
            # sun_path=@"..." (abstract) or something strace could not print as a string: not a file system name
            # unless it is not the abstract form
            if not sk.startswith("@", j):
                undecoded = True
        i += 1
    return out, undecoded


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


def state_change(name: str, args: list[str], launcher: bool = False) -> str | None:
    """-> why a (possibly effective) call changes path resolution in a way the verifier does not model, else None.
    ALLOWLIST (round-5 structural replacement): modelled (None) are chdir, fchdir, fork, vfork, and an unshare / clone /
    clone3 whose DECODED flags are all in UNSHARE_MODELLED / CLONE_MODELLED, and a setns of exactly one SETNS_SAFE
    namespace.  launcher=True (the jail launcher builds the jail): only an UNDECODED unshare / clone / clone3 is judged -
    the verifier cannot tell whether it split a shared cwd, so it cannot model the cwd timeline after it."""
    if name in ("unshare", "clone", "clone3"):
        fl = flags_of(name, args)
        if fl is None:
            a0 = args[0].strip() if args else ""
            return f"undecoded {name} flags {a0[:40]!r}"
        if launcher:
            return None
        bad = sorted(fl - (UNSHARE_MODELLED if name == "unshare" else CLONE_MODELLED))
        return f"{name} flags outside the modelled allowlist: {'|'.join(bad)}" if bad else None
    if launcher:
        return None
    if name in MOUNT_STATE:
        return "the root, the mount table or a mount object changed"
    if name == "setns":
        nst = args[1].strip() if len(args) > 1 else ""
        return None if nst in SETNS_SAFE else f"setns into {nst[:40]!r} (a mount namespace, several, or undecoded)"
    return None


def parse_trace(trace_dir: Path, exec_allow: list[str] | tuple = (), real: RealIds | None = None,
                start_cwd: str = "/", ignore_prefixes: list[str] | tuple = (), root_exec: str | None = None) -> Verdict:
    """Fail closed (structural round 3): a trace text with no single reading under the strace grammar, wherever it
    is met, makes the whole verdict BLIND; it never escapes as a crash and is never skipped."""
    try:
        return _parse_trace(trace_dir, exec_allow, real, start_cwd, ignore_prefixes, root_exec)
    except TraceSyntaxError as exc:
        v = Verdict()
        v.blind.append(f"trace text with no single reading under the strace grammar: {exc}")
        return v


def _parse_trace(trace_dir: Path, exec_allow: list[str] | tuple = (), real: RealIds | None = None,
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
            m = try_call(rest)
            if m and m.group("name") in ("clone", "clone3", "fork", "vfork") and m.group("ret").isdigit():
                child = _child_pid(m.group("ret"), m.group("tail"))
                if child:
                    # F-H / RY15 (round 4): only CLONE_FS shares the cwd.  A thread (CLONE_THREAD) WITHOUT CLONE_FS has
                    # its own fs_struct (the kernel requires CLONE_VM and CLONE_SIGHAND for a thread, not CLONE_FS).
                    # F-4 (structural round 2): sharing is read from the DECODED flag set (flags_of), never from a regex
                    # over the raw arguments: a clone3 decoration such as cgroup=4</sys/fs/cgroup/CLONE_FS> names
                    # CLONE_FS without setting it.  fork / vfork never share the fs object.  An undecoded clone is
                    # BLIND by state_change; its sharing is taken as SHARED, the conservative reading for the cwd model.
                    if m.group("name") in ("fork", "vfork"):
                        shares_fs = False
                    else:
                        fl = flags_of(m.group("name"), m.scan.args)
                        shares_fs = fl is None or "CLONE_FS" in fl
                    parent[child] = (pid, ts, shares_fs)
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
        first = try_call(events[root][0][1]) if events[root] else None
        if not first or first.group("name") != "execve" or first.group("ret") != "0":
            v.blind.append(f"root pid {root}: the trace does not start with a successful exec (its start is missing)")
        else:
            p0, _ = unquote(first.scan.args[0]) if first.scan.args else (None, False)
            if root_exec is not None and p0 != root_exec:
                v.blind.append(f"root pid {root}: first exec is {p0!r}, not the launcher {root_exec!r}")
            elif root_exec is not None:
                root_launch = (root, events[root][0][0])
    # R4-1 (round 5): ONE predicate for "the call may have taken effect": a success OR an unknown outcome (= ?, the
    # process died or exec'd inside the call).  The indirect rule, the native rule and the cwd timeline all use it.
    def may_effect(ret: str) -> bool:
        return ret == "?" or int(ret, 0) >= 0

    # R4-2 (round 5): fs objects instead of a static owner.  unshare(CLONE_FS) gives the caller a COPY of its fs_struct
    # (same cwd at that instant); every later chdir of the caller moves only the copy, and a process that shared the
    # old object keeps it.  An unshare whose outcome is unknown makes the caller's cwd unknown from then on.
    unshares: dict[int, list[tuple[float, bool]]] = {}   # pid -> [(ts, outcome known)]
    for pid, evs in events.items():
        for ts, rest in evs:
            m = try_call(rest)
            if m and m.group("name") == "unshare" and may_effect(m.group("ret")):
                fl = unshare_flags(m.scan.args)
                if fl is not None and not (fl & FS_SPLIT_FLAGS):
                    continue
                unshares.setdefault(pid, []).append((ts, m.group("ret") != "?"))
    chdirs: dict[tuple, list[tuple[float, str | None]]] = {}

    def fsid_at(pid: int, ts: float, strict: bool = False, depth: int = 0) -> tuple:
        """The fs object pid uses at ts: (pid, ts of its latest unshare(CLONE_FS) at or before ts) when it unshared,
        else the object its CLONE_FS parent used AT THE CLONE, else its own (pid, None)."""
        us = [t for t, _k in unshares.get(pid, ()) if t < ts or (t == ts and not strict)]
        if us:
            return (pid, max(us))
        if depth < 4096 and pid in parent and parent[pid][2]:
            pp, cts, _ = parent[pid]
            return fsid_at(pp, cts, depth=depth + 1)
        return (pid, None)

    def cwd_obj(obj: tuple, ts: float, depth: int = 0, before: bool = False) -> str | None:
        if depth > 4096:
            return None
        seen, last = False, None
        for t, d in chdirs.get(obj, []):
            if t < ts or (t == ts and not before):
                seen, last = True, d          # d is None: the cwd became unknown at t
        if seen:
            return last
        p0, t0 = obj
        if t0 is not None:                    # a copy made by unshare(CLONE_FS): the cwd of the old object then
            if not dict(unshares.get(p0, ())).get(t0, False):
                return None                   # the unshare's outcome is unknown: fail closed
            return cwd_obj(fsid_at(p0, t0, strict=True), t0, depth + 1)
        if p0 in parent:                      # a child without CLONE_FS: a copy of the parent's cwd at the clone
            pp, cts, _ = parent[p0]
            return cwd_obj(fsid_at(pp, cts), cts, depth + 1)
        return start_cwd if p0 == root else None

    def cwd_at(pid: int, ts: float, depth: int = 0, before: bool = False) -> str | None:
        """The cwd of pid at ts (after a chdir at ts; strictly before ts when before=True)."""
        return cwd_obj(fsid_at(pid, ts), ts, depth, before)

    # the launcher phase (R4-2): the root, and every process a launcher-phase process cloned, until its first
    # successful exec (the root: until its first exec after the launcher exec).  The jail is built in this phase.
    first_exec: dict[int, float] = {}
    for pid, evs in events.items():
        for ts, rest in evs:
            m = try_call(rest)
            if (m and m.group("name") in ("execve", "execveat") and m.group("ret") != "?" and int(m.group("ret")) >= 0
                    and not (root_launch and (pid, ts) == root_launch)):
                first_exec.setdefault(pid, ts)

    def in_launcher(pid: int, ts: float, depth: int = 0) -> bool:
        if root_launch is None or depth > 4096 or ts >= first_exec.get(pid, float("inf")):
            return False
        if pid == root_launch[0]:
            return True
        return pid in parent and in_launcher(parent[pid][0], parent[pid][1], depth + 1)

    # pass 1: chdir timelines (need cwd_at, which needs earlier chdirs: process in global time order)
    allev = sorted(((ts, pid, rest) for pid, evs in events.items() for ts, rest in evs), key=lambda x: (x[0], x[1]))
    for ts, pid, rest in allev:
        m = try_call(rest)
        if not m or not may_effect(m.group("ret")):
            continue
        name, args = m.group("name"), m.scan.args
        known = m.group("ret") != "?"         # "= ?": the cwd may or may not have moved: unknown from here on
        if name == "chdir" and args:
            p, _ = unquote(args[0])
            base = cwd_at(pid, ts)
            newd = None
            if p is not None and (p.startswith("/") or base):
                newd = _norm(base or "/", p)
            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, newd if known else None))   # None: unknown (fail closed)
        elif name == "fchdir" and args:
            chdirs.setdefault(fsid_at(pid, ts), []).append((ts, fd_path(args[0]) if known else None))  # undecorated fd: unknown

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
        try:
            m = parse_call(rest)
        except TraceSyntaxError as exc:
            # structural round 3: a line with no single reading under the strace grammar is BLIND, whatever it is
            # (an exec line keeps its own message); it is never guessed and never skipped.
            kind = ("exec" if re.match(r"^(execve|execveat)\(", rest)
                    else "syscall" if re.match(r"^[a-z_0-9]+\(", rest) else "trace")
            v.blind.append(f"pid {pid}: unparsable {kind} line: {rest[:120]} (no single reading under the strace grammar: {exc})")
            continue
        name, ret, argstr = m.group("name"), m.group("ret"), m.group("args")
        # F-C (round 4): "= ?" means the call never returned (the process died or exec'd in it); its outcome is unknown
        # and is neither a success nor a failure.
        unknown_ret = ret == "?"
        ok_ret = ret != "?" and int(ret, 0) >= 0
        if name not in table_names():
            v.blind.append(f"pid {pid}: traced syscall {name!r} is not in the path table (unenumerated)")
            continue
        args_l = m.scan.args
        skel = ",".join(m.scan.skeleton)  # the argument text with strings/decorations/comments blanked
        # F-B (round 4): ONE native-name rule for every traced call, exec included, applied to the RESOLVED name
        # arguments (raw join AND lexical normalisation), the -y fd decorations (outside quoted strings) and AF_UNIX
        # socket paths.  Argument data that is not a name (argv, xattr values, buffers) is never judged.
        if name in PATH_ARGS:
            # a chdir's own argument is relative to the cwd BEFORE it (pass 1 already recorded the new cwd at ts)
            paths, why = resolve_paths(name, args_l, pid, ts, before=(name == "chdir"))
        else:
            paths, why = [], []
        if name in SOCKADDR_ARGS:
            pos = SOCKADDR_ARGS[name]
            sps, undec = sun_paths(args_l[pos]) if pos < len(args_l) else ([], False)
            if undec:
                why.append(f"socket address not decoded: {args_l[pos][:60] if pos < len(args_l) else '(missing)'}")
            for sp, trunc in sps:
                if trunc:
                    why.append(f"sun_path truncated: {sp[:60]}"); continue
                if sp.startswith("/"):
                    paths += [sp, os.path.normpath(sp)]
                else:
                    base = cwd_at(pid, ts)
                    if base is None:
                        paths.append(sp); why.append(f"relative sun_path {sp!r} with an unknown cwd")
                    else:
                        paths += [os.path.join(base, sp), _norm(base, sp)]
        if name in OUTPUT_ARGS and ok_ret:
            o, trunc = unquote(args_l[OUTPUT_ARGS[name]]) if OUTPUT_ARGS[name] < len(args_l) else (None, False)
            if o is None or trunc:
                why.append(f"{name} output not readable")
            else:
                paths.append(o)
        if name in INDIRECT and may_effect(ret):
            if name.startswith("io_uring_"):
                why.append("io_uring ring operations are not decoded by the tracer")
            elif name == "bpf" and "pathname=" in skel:
                why.append("bpf object path inside bpf_attr is not resolved")
            elif name == "perf_event_open" and not PERF_BUILTIN_RE.search(skel):
                why.append("perf_event_open of a dynamic PMU (a uprobe takes a file path in config1)")
            elif name == "fsconfig" and re.search(r"\bFSCONFIG_SET_(PATH|PATH_EMPTY|STRING)\b", skel):
                why.append("fsconfig value may name a path or a mount source")
        is_exec = name in ("execve", "execveat")
        judged = paths + decorations(rest)
        native = [p for p in judged if NATIVE_DIR_RE.search(p)]
        if native:
            if ok_ret:
                v.breaches.append(Breach("B3", pid, f"native path {'exec' if is_exec else 'accessed'} "
                                                    f"({native[0][:120]}): {rest[:200]}"))
            elif unknown_ret:
                v.blind.append(f"pid {pid}: {name} named a native path and its outcome is unknown (= ?): {rest[:160]}")
            else:
                v.native_probes += 1
            continue
        st_why = state_change(name, args_l, in_launcher(pid, ts)) if may_effect(ret) else None
        if st_why:
            v.blind.append(f"pid {pid}: {name} changes how later paths resolve ({st_why}); {'outcome unknown (= ?)' if unknown_ret else 'it succeeded'} outside the launcher phase: {rest[:120]}")
            continue
        if unknown_ret and (why or is_exec):
            v.blind.append(f"pid {pid}: {name} outcome unknown (= ?) and {'it is an exec' if is_exec else 'its path cannot be determined: ' + '; '.join(why)[:120]}")
            continue
        if why and ok_ret and not is_exec:
            v.blind.append(f"pid {pid}: {name} succeeded but its path cannot be determined: {'; '.join(why)[:160]}")
        if not is_exec:
            continue
        if not ok_ret:
            p0, _ = unquote(args_l[1 if name == "execveat" else 0]) if len(args_l) > 1 else (None, False)
            if p0 is not None and NATIVE_ALIAS_RE.search(p0):
                v.native_probes += 1
            continue
        args = args_l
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
            dd = decor_of(dfd)
            if p is None:
                v.blind.append(f"pid {pid}: execveat path not a string"); continue
            if p == "" and "AT_EMPTY_PATH" in flags:
                if dd is None or dd.cwd:
                    v.breaches.append(Breach("B4", pid, f"execveat(AT_EMPTY_PATH) on an undecorated fd: {dfd}")); continue
                target = dd.value   # a DELETED file ran: judged by the path it had (strace's marker is dd.deleted)
            elif p.startswith("/"):
                target = os.path.normpath(p)
            elif dfd.strip() == "AT_FDCWD":
                base = cwd_at(pid, ts)
                if base is None:
                    v.breaches.append(Breach("B4", pid, f"relative execveat with unknown cwd: {p}")); continue
                target = _norm(base, p)
            elif dpath:
                target = _norm(dpath, p)
            elif dd is not None:
                v.breaches.append(Breach("B4", pid, f"execveat relative to a deleted or ambiguous dir: {dfd} {p}")); continue
            else:
                v.breaches.append(Breach("B4", pid, f"execveat relative to an undecorated fd: {dfd} {p}")); continue
        # structural round 3 (F-C): the exec path is judged EXACTLY as the kernel received it - " (deleted)" is never
        # removed (a child can name a directory "x (deleted)"; strace 6.19 prints a deleted fd's marker OUTSIDE the
        # decoration, Decor.deleted).  Only the alias rule also judges the name without such a trailing suffix: more
        # readings judged can add a breach, never remove one.
        target_clean = target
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
        # a native DIR in the exec path was judged by the unified rule above; here only the claude1..5 alias names
        if any(NATIVE_ALIAS_RE.search(t) for t in (target_clean, target_clean.removesuffix(" (deleted)"))):
            v.breaches.append(Breach("B3", pid, f"exec of a native alias: {target_clean}"))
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
