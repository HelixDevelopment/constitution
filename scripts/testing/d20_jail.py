#!/usr/bin/env python3
"""d20_jail.py - bubblewrap allowlist jail for every child of the Claude live matrix (D20 by construction).

Purpose: a child process of the matrix must not be ABLE to reach the operator's native Claude Toolkit config dirs
  (~/.claude-claude1..5, ~/.claude1..5) or the real `claude` binary. The jail gives the child a mount namespace that
  contains only an allowlist of read-only system trees (/usr, /etc and the /bin, /lib* symlinks), an EMPTY tmpfs /home,
  /tmp, /run, /var, /opt, /mnt, /media, /srv and /root, the project root, the run's scratch dir, and declared tool binds
  (single FILES, always read-only, at /opt/d20-tools/<name>). The real binary is bound only when the caller passes it
  (the C1 leg), read-only, at REAL_CLAUDE_IN_JAIL. Hardening (each asserted by check_argv and by a runtime probe in
  jail_selfcheck): --die-with-parent, a new user namespace with nested user namespaces disabled (--unshare-user
  --disable-userns: a child cannot gain the capabilities it would need to remount anything), new pid, ipc and uts
  namespaces, --new-session (no terminal injection into the caller's tty), --clearenv, and a seccomp filter that
  denies io_uring_setup/io_uring_enter/io_uring_register with EPERM (file operations submitted through io_uring are
  not visible to strace; with io_uring denied, every file access of a child is a syscall the verifier can see).
  Round 3 of the v2 vehicle: check_argv is a WHOLE-ARGV ALLOWLIST (every option before and after --clearenv, every
  bind against the declared scratch, project, tools and real claude, the launcher by identity); jail_selfcheck also
  scans the jail's mount table (no mount with the dev+inode of a home or any ancestor of it, no native mount root, the
  /usr control found) and runs io_uring_setup through `int 0x80` (the i386 compat entry) inside the jail, with a host
  positive control (SKIP-with-reason when the host cannot run i386 syscalls).
  See docs/qa/claude_live/THREAT_BOUNDARY.md, mechanisms M1..M10. M8 (IPC over the shared network namespace) stays
  open unless unshare_net=True (operator decision OD-7).
Bind sources (every one: scratch, project, tools, real claude) are refused when the path or its resolution names a
  native dir, when the resolution is "/", an ancestor of (or equal to) the real home or $HOME, or a directory with a
  native-named direct child (only the names are listed; nothing native-named is ever stat-ed or opened).
Usage (library):
  from d20_jail import ToolBind, build_jail_argv, jail_selfcheck, make_tool_bind, seccomp_memfd
  fd = seccomp_memfd()                                         # a fresh fd per launch (bwrap consumes it)
  argv = build_jail_argv(scratch, project, seccomp_fd=fd, tool_binds=[make_tool_bind(f, "/opt/d20-tools/x")])
  subprocess.run(argv + ["sh", "-c", "..."], pass_fds=(fd,)); os.close(fd)
  chk = jail_selfcheck(scratch, project, tool_binds=[...])     # JailCheck(ok, reasons, probes)
Usage (CLI): python3 -I scripts/testing/d20_jail.py selfcheck --scratch DIR --project DIR  -> exit 0 ok, 2 blind.
Inputs: paths; the bwrap binary on PATH (or D20_BWRAP). Outputs: argv lists; JailCheck. Side-effects: selfcheck creates
  one random needle file ~/.d20needle.<hex> under the real home and one in the scratch dir (both removed in a finally)
  and runs one jailed python3 probe. Never runs `claude` or any claude1..5 alias; never names, stats or opens a native
  dir (the needles are made-up names; a broken jail shows up as a visible host needle, not as a native-dir stat).
Dependencies: bwrap (bubblewrap >= 0.8 for --disable-userns), Linux x86_64 or aarch64 (seccomp filter), Python 3.12+.
Cross-references: scripts/testing/d20_verifier.py, scripts/testing/test_d20_jail.py,
  scripts/testing/live_claude_matrix.py, docs/guides/d20_jail_and_verifier.md, docs/qa/claude_live/THREAT_BOUNDARY.md.
"""
from __future__ import annotations

import hashlib
import json
import os
import platform
import pwd
import re
import secrets
import shutil
import stat
import struct
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

REAL_CLAUDE_IN_JAIL = "/opt/claude/claude"
TOOL_DEST_ROOT = "/opt/d20-tools"
TOOL_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")
JAIL_PATH_ENV = "/usr/local/bin:/usr/bin:/bin"
# Round 4 (F-D): the --setenv NAMES the jail accepts.  Two tiers, both checked by the builder AND by check_argv:
#  1. the harness's own allowlist (its child env allowlist plus the names it adds: the scratch config dir, the shim
#     log, the project dir, the lumen binary) is accepted as is;
#  2. any OTHER name is a per-call extra (a test variable, an MCP server's declared env such as SWQ_DB): accepted only
#     when it is a plain identifier and NOT in the loader/interpreter hook class (LD_*, BASH_ENV, PYTHON*, NODE_OPTIONS,
#     ...) and NOT credential-shaped (TOKEN, SECRET, API_KEY, ANTHROPIC_*, CLAUDE_CODE_*, ...).  Tier 2 is a DENYLIST
#     over an enumerated class and is stated as such (THREAT_BOUNDARY.md R19): a strict allowlist refused the MCP
#     servers' own declared env names and the harness's run-time indirection variables (measured: P6/P6c).
# HOME and TMPDIR must name a dir inside the scratch.
SETENV_ALLOW_EXACT = frozenset({"PATH", "HOME", "TMPDIR", "LANG", "LANGUAGE", "TERM", "USER", "LOGNAME", "SHELL", "TZ",
                                "LC_ALL", "CLAUDE_CONFIG_DIR", "CC_SHIM_LOG", "CLAUDE_PROJECT_DIR", "LUMEN_BIN"})
SETENV_ALLOW_PREFIX = ("LC_", "XDG_", "LUMEN_", "OLLAMA_", "CODEGRAPH_")
SETENV_IN_SCRATCH = ("HOME", "TMPDIR")
SETENV_HOOK_EXACT = frozenset({
    "BASH_ENV", "ENV", "SHELLOPTS", "BASHOPTS", "PS4", "PROMPT_COMMAND", "IFS", "CDPATH", "GCONV_PATH", "LOCPATH",
    "NLSPATH", "HOSTALIASES", "RES_OPTIONS", "LOCALDOMAIN", "GLIBC_TUNABLES", "CLASSPATH", "OPENSSL_CONF",
    "OPENSSL_MODULES", "SSLKEYLOGFILE", "CURL_HOME", "WGETRC", "EDITOR", "VISUAL", "PAGER", "BROWSER", "TERMINFO",
    "TZDIR", "ZDOTDIR", "INPUTRC", "MAIL", "MAILPATH", "HISTFILE", "PERLLIB", "TCLLIBPATH"})
SETENV_HOOK_PREFIX = ("LD_", "DYLD_", "BASH_FUNC_", "PYTHON", "PERL5", "RUBY", "GEM_", "BUNDLE_", "NODE_", "NPM_",
                      "PIP_", "UV_", "JAVA_", "_JAVA", "JDK_", "LUA_", "GIT_", "SSH_", "GNUPG", "GPG_", "MALLOC_",
                      "GODEBUG", "GOFLAGS", "CARGO_", "RUST", "DOTNET_", "COMPlus_", "CORECLR_", "PS1", "PROMPT")
_CRED_RE = re.compile(r"TOKEN|SECRET|PASSW|CREDENTIAL|API_?KEY|AUTH|PRIVATE|COOKIE|SESSION|^ANTHROPIC_|^CLAUDE_CODE_"
                      r"|^AWS_|^GOOGLE_|^AZURE_|^OPENAI_|^GH_|^GITHUB_|^GITLAB_", re.I)
_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def setenv_name_allowed(name: str) -> bool:
    if not name:
        return False
    if name in SETENV_ALLOW_EXACT or name.startswith(SETENV_ALLOW_PREFIX):
        return True
    return (bool(_IDENT_RE.match(name)) and name not in SETENV_HOOK_EXACT and not name.startswith(SETENV_HOOK_PREFIX)
            and not _CRED_RE.search(name))


# native config dir names (operator decision D20): .claude-claude1..5 and the stale .claude1..5 form
NATIVE_DIR_RE = re.compile(r"(^|/)\.claude(-claude[1-5]|[1-5])(/|$)")
NATIVE_NAME_RE = re.compile(r"^\.claude(-claude[1-5]|[1-5])$")
SYSTEM_RO = ("/usr", "/etc")
SYSTEM_LINKS = ("/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32")
TMPFS = ("/home", "/tmp", "/run", "/var", "/opt", "/mnt", "/media", "/srv", "/root")
HARDENING_FLAGS = ("--die-with-parent", "--unshare-user", "--disable-userns", "--unshare-pid", "--unshare-ipc",
                   "--unshare-uts", "--new-session")
NAMESPACES_UNSHARED = ("ipc", "uts", "pid", "user", "mnt")

# seccomp (cBPF over struct seccomp_data: nr at offset 0, arch at offset 4).  io_uring_setup/enter/register are 425,
# 426 and 427 on every architecture (the unified syscall table since Linux 5.1); the x32 bit is masked off.  A process
# of an architecture the filter does not know gets EPERM for every syscall (fail closed).
_BPF_LD_W_ABS, _BPF_JEQ_K, _BPF_RET_K, _BPF_AND_K = 0x20, 0x15, 0x06, 0x54
_RET_ALLOW, _RET_EPERM = 0x7FFF0000, 0x00050000 | 1
IO_URING_NRS = (425, 426, 427)
_AUDIT_ARCHES = {"x86_64": (0xC000003E, 0x40000003), "aarch64": (0xC00000B7, 0x40000028)}


class JailError(Exception):
    """A bind source is native, missing, unresolvable or too broad, or the jail cannot be built: the run is BLIND."""


@dataclass(frozen=True)
class ToolBind:
    src: Path
    dest: str
    ro: bool = True
    sha256: str = ""


@dataclass
class JailCheck:
    ok: bool
    reasons: list[str] = field(default_factory=list)
    probes: dict[str, str] = field(default_factory=dict)


def real_home() -> str:
    return pwd.getpwuid(os.getuid()).pw_dir


def is_native_path(p: str) -> bool:
    return bool(NATIVE_DIR_RE.search(p))


def walk_no_native(p: str, max_links: int = 40) -> str:
    """os.path.realpath(p, strict=True) WITHOUT ever lstat-ing a path that names a native dir (round-2 class sweep of
    F2/F3/F4): each component path is checked lexically BEFORE its lstat, and a symlink target is checked from
    readlink alone, so a symlink into a native dir is refused without the kernel walking into it.  Raises JailError
    when a component names a native dir, does not exist, or the link count exceeds max_links (a loop)."""
    s = os.path.abspath(p)
    todo = s.split("/")[1:]
    done, links = "/", 0
    while todo:
        comp = todo.pop(0)
        if comp in ("", "."):
            continue
        if comp == "..":
            done = os.path.dirname(done)
            continue
        nxt = os.path.join(done, comp)
        if is_native_path(nxt):
            raise JailError(f"path names a native dir: {p} (at {nxt})")
        try:
            st = os.lstat(nxt)
        except OSError as exc:
            raise JailError(f"path not resolvable: {p}: {exc.strerror}") from exc
        if stat.S_ISLNK(st.st_mode):
            links += 1
            if links > max_links:
                raise JailError(f"path not resolvable: {p}: too many symbolic links")
            tgt = os.readlink(nxt)
            if is_native_path(tgt):
                raise JailError(f"path resolves into a native dir: {p} (link {nxt} -> {tgt})")
            if tgt.startswith("/"):
                done = "/"
            todo = tgt.split("/") + todo
            continue
        done = nxt
    return done


def _walk_or_none(p) -> str | None:
    try:
        return walk_no_native(str(p))
    except JailError:
        return None


def _lexists_no_native(p: str) -> bool:
    """os.path.lexists(p) whose parent is walked first: a parent that is (or passes through) a symlink into a native
    dir answers False without the kernel walking into it."""
    parent = _walk_or_none(os.path.dirname(p))
    return parent is not None and os.path.lexists(os.path.join(parent, os.path.basename(p)))


def _which_no_native(name: str) -> str | None:
    """shutil.which(name) without following a candidate into a native dir (shutil.which stats the joined path first)."""
    for d in os.environ.get("PATH", "").split(":"):
        if not d.startswith("/"):
            continue  # a relative PATH entry depends on the cwd: skipped
        try:
            r = walk_no_native(os.path.join(d, name))
        except JailError:
            continue
        if os.path.isfile(r) and os.access(r, os.X_OK):
            return r
    return None


def bwrap_path() -> str | None:
    """D20_BWRAP when set (refused, never followed, when it resolves into a native dir), else the first bwrap on PATH."""
    env = os.environ.get("D20_BWRAP")
    if env:
        try:
            r = walk_no_native(env)
        except JailError:
            return None
        return r if os.path.isfile(r) and os.access(r, os.X_OK) else None
    return _which_no_native("bwrap")


def seccomp_filter(machine: str | None = None) -> bytes:
    """The cBPF program (struct sock_filter[], native byte order) bwrap loads with --seccomp FD."""
    m = machine or platform.machine()
    if m not in _AUDIT_ARCHES:
        raise JailError(f"seccomp filter: unsupported machine {m!r} (supported: {sorted(_AUDIT_ARCHES)})")
    native, compat = _AUDIT_ARCHES[m]

    def ins(code: int, jt: int, jf: int, k: int) -> bytes:
        return struct.pack("HBBI", code, jt, jf, k)
    prog = [ins(_BPF_LD_W_ABS, 0, 0, 4),            # 0 arch
            ins(_BPF_JEQ_K, 2, 0, native),           # 1 -> 4
            ins(_BPF_JEQ_K, 1, 0, compat),           # 2 -> 4
            ins(_BPF_RET_K, 0, 0, _RET_EPERM),       # 3 unknown arch: deny everything
            ins(_BPF_LD_W_ABS, 0, 0, 0),             # 4 nr
            ins(_BPF_AND_K, 0, 0, 0xBFFFFFFF),       # 5 clear the x32 bit
            ins(_BPF_JEQ_K, 3, 0, IO_URING_NRS[0]),  # 6 -> 10
            ins(_BPF_JEQ_K, 2, 0, IO_URING_NRS[1]),  # 7 -> 10
            ins(_BPF_JEQ_K, 1, 0, IO_URING_NRS[2]),  # 8 -> 10
            ins(_BPF_RET_K, 0, 0, _RET_ALLOW),       # 9
            ins(_BPF_RET_K, 0, 0, _RET_EPERM)]       # 10 io_uring_*: EPERM
    return b"".join(prog)


def seccomp_memfd() -> int:
    """A fresh memfd holding the filter, offset 0.  bwrap reads it from the current offset, so use one fd per launch,
    pass it with pass_fds=(fd,), and close it in the parent after the launch."""
    data = seccomp_filter()
    fd = os.memfd_create("d20-seccomp", os.MFD_CLOEXEC)
    try:
        os.write(fd, data)
        os.lseek(fd, 0, os.SEEK_SET)
    except OSError:
        os.close(fd)
        raise
    return fd


def _check_seccomp_fd(fd) -> None:
    if fd is None:
        raise JailError("no seccomp fd: every jail loads the io_uring deny filter (seccomp_memfd())")
    if not isinstance(fd, int) or isinstance(fd, bool) or fd < 0:
        raise JailError(f"seccomp fd is not a file descriptor: {fd!r}")
    want = seccomp_filter()
    try:
        pos = os.lseek(fd, 0, os.SEEK_CUR)
        got = os.pread(fd, len(want) + 1, 0)
    except OSError as exc:
        raise JailError(f"seccomp fd unreadable: {exc.strerror}") from exc
    if pos != 0 or got != want:
        raise JailError("seccomp fd does not hold exactly the io_uring deny filter at offset 0")


def _homes() -> list[str]:
    out = [os.path.normpath(real_home())]
    h = os.environ.get("HOME", "")
    if h.startswith("/"):
        out.append(os.path.normpath(h))
    return list(dict.fromkeys(out))


def _breadth_problem(r: Path) -> str | None:
    """A bind source that would expose a native dir as a DESCENDANT: "/", an ancestor of (or equal to) a home, or a
    directory with a native-named direct child.  Only names are listed; nothing native-named is stat-ed or opened."""
    s = str(r)
    if s == "/":
        return "the filesystem root"
    for hm in _homes():
        if hm == s or hm.startswith(s.rstrip("/") + "/"):
            return f"an ancestor of (or equal to) the home {hm}"
    if os.path.isdir(s):
        try:
            names = os.listdir(s)
        except OSError as exc:
            return f"a directory whose entries cannot be listed ({exc.strerror})"
        nat = [n for n in names if NATIVE_NAME_RE.match(n)]
        if nat:
            return f"a directory with a native-named child ({len(nat)} entr{'y' if len(nat) == 1 else 'ies'})"
    return None


def resolve_bind_source(src: Path) -> Path:
    """Resolve src fully; refuse when the lexical OR the resolved path names a native dir, the path is missing, or the
    resolution is too broad (_breadth_problem)."""
    s = str(src)
    if is_native_path(s):
        raise JailError(f"bind source names a native dir: {s}")
    try:
        r = Path(walk_no_native(s))  # round-2 sweep: never lstat-s a native path (os.path.realpath would)
    except JailError as exc:
        raise JailError(f"bind source {exc}") from exc
    if is_native_path(str(r)):
        raise JailError(f"bind source resolves into a native dir: {s} -> {r}")
    why = _breadth_problem(r)
    if why:
        raise JailError(f"bind source is {why}: {s} -> {r}")
    return r


def sha256_of(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def tool_dest_problem(dest: str) -> str | None:
    """A tool bind lands as ONE file directly under TOOL_DEST_ROOT (a tmpfs dir), with a plain, non-native name."""
    if not isinstance(dest, str) or not dest.startswith(TOOL_DEST_ROOT + "/"):
        return f"not under {TOOL_DEST_ROOT}/"
    name = dest[len(TOOL_DEST_ROOT) + 1:]
    if is_native_path(dest) or NATIVE_NAME_RE.match(name):
        return "names a native dir"
    if not TOOL_NAME_RE.match(name) or name in (".", ".."):
        return "not a plain file name directly under the tool dir"
    return None


def make_tool_bind(src: Path, dest: str) -> ToolBind:
    """A read-only bind of one regular FILE (never its directory) at TOOL_DEST_ROOT/<name>."""
    r = resolve_bind_source(src)
    if not r.is_file():
        raise JailError(f"tool bind source is not a regular file: {r}")
    why = tool_dest_problem(dest)
    if why:
        raise JailError(f"tool bind destination {dest!r}: {why}")
    return ToolBind(src=r, dest=dest, ro=True, sha256=sha256_of(r))


def _plain_dir(base: Path, d: Path) -> None:
    """Create d (inside base, base already resolved) one component at a time WITHOUT following anything: an existing
    component must be a real directory by lstat.  A symlink (or anything else) a child planted in the scratch is
    refused, never followed, and its target is never stat-ed (F2/F3)."""
    if ".." in d.parts:  # relative_to is lexical: base/../x would count as relative to base (round-2 sweep)
        raise JailError(f"not inside the scratch (a .. component): {d}")
    try:
        rel = d.relative_to(base)  # second containment layer (the caller checks first)
    except ValueError:
        raise JailError(f"not inside the scratch: {d}") from None
    cur = base
    for part in rel.parts:
        cur = cur / part
        try:
            os.mkdir(cur, 0o755)
        except FileExistsError:
            st = os.lstat(cur)
            if not stat.S_ISDIR(st.st_mode):
                raise JailError(f"not a plain directory (a planted symlink or file?): {cur}") from None


def build_jail_argv(scratch: Path, project: Path, tool_binds: list[ToolBind] | tuple = (),
                    real_claude: Path | None = None, jail_home: Path | None = None,
                    env: dict[str, str] | None = None, project_rw: bool = True,
                    unshare_net: bool = False, chdir: Path | None = None, seccomp_fd: int | None = None) -> list[str]:
    """Return the bwrap argv prefix (ending in "--").  Every path is checked non-native and not too broad before it is
    bound.  seccomp_fd (from seccomp_memfd()) is REQUIRED; the caller passes it to the child with pass_fds."""
    bw = bwrap_path()
    if not bw:
        raise JailError("bwrap not found (install bubblewrap or set D20_BWRAP)")
    _check_seccomp_fd(seccomp_fd)
    scratch_r = resolve_bind_source(Path(scratch))
    project_r = resolve_bind_source(Path(project))
    home = Path(os.path.normpath(str(jail_home))) if jail_home else scratch_r / "home"
    if not home.is_absolute() or home == scratch_r or not home.is_relative_to(scratch_r):
        raise JailError(f"jail HOME must be inside scratch: {home}")
    _plain_dir(scratch_r, home)  # every component lstat-ed as a real dir: HOME cannot resolve outside the scratch
    _plain_dir(scratch_r, scratch_r / "tmp")
    argv = [bw, *HARDENING_FLAGS]
    if unshare_net:
        argv.append("--unshare-net")
    argv += ["--seccomp", str(seccomp_fd), "--proc", "/proc", "--dev", "/dev"]
    for d in SYSTEM_RO:
        argv += ["--ro-bind", d, d]
    for ln in SYSTEM_LINKS:
        if os.path.islink(ln):
            argv += ["--symlink", os.readlink(ln), ln]
        elif os.path.isdir(ln):
            argv += ["--ro-bind", ln, ln]
    for t in TMPFS:
        argv += ["--tmpfs", t]
    argv += ["--bind" if project_rw else "--ro-bind", str(project_r), str(project_r)]
    argv += ["--bind", str(scratch_r), str(scratch_r)]
    seen = set()
    for tb in tool_binds:
        if not tb.ro:
            raise JailError(f"tool binds are read-only by construction: {tb.dest}")
        src = resolve_bind_source(tb.src)
        if not src.is_file():
            raise JailError(f"tool bind source is not a regular file: {src}")
        why = tool_dest_problem(tb.dest)
        if why:
            raise JailError(f"tool bind destination {tb.dest!r}: {why}")
        if tb.dest in seen:
            raise JailError(f"two tool binds at one destination: {tb.dest}")
        seen.add(tb.dest)
        argv += ["--ro-bind", str(src), tb.dest]
    if real_claude is not None:
        rc = resolve_bind_source(Path(real_claude))
        if not rc.is_file():
            raise JailError(f"real claude is not a regular file: {rc}")
        argv += ["--ro-bind", str(rc), REAL_CLAUDE_IN_JAIL]
    argv += ["--clearenv"]
    base_env = {"PATH": JAIL_PATH_ENV, "HOME": str(home), "TMPDIR": str(scratch_r / "tmp"),
                "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"}
    for k, v in {**base_env, **(env or {})}.items():
        if is_native_path(str(v)):
            raise JailError(f"env value names a native dir: {k}")
        if not setenv_name_allowed(k):
            raise JailError(f"env name {k!r} is not on the jail's --setenv allowlist")
        argv += ["--setenv", k, str(v)]
    cd = str(chdir or project_r)
    if is_native_path(cd):
        raise JailError("chdir names a native dir")
    argv += ["--chdir", cd, "--"]
    return argv


def _same_file(a: str, b: str) -> bool:
    try:
        sa, sb = os.stat(a), os.stat(b)
    except OSError:
        return False
    return (sa.st_dev, sa.st_ino) == (sb.st_dev, sb.st_ino)


# Round 3 (N3): the WHOLE argv is checked against an allowlist.  Arity of every option the builder may emit; anything
# else (--dev-bind, --bind-fd, --cap-add, --share-net, --userns, --remount-ro, ...) is not on the list and is refused,
# before or after --clearenv.
_ARITY = {**{f: 0 for f in HARDENING_FLAGS}, "--unshare-net": 0, "--clearenv": 0, "--seccomp": 1, "--proc": 1,
          "--dev": 1, "--tmpfs": 1, "--symlink": 2, "--ro-bind": 2, "--bind": 2, "--setenv": 2, "--chdir": 1}


def check_argv(argv: list[str], tool_binds=(), real_claude=None, scratch: Path | None = None,
               project: Path | None = None) -> list[str]:
    """Problems of a built jail argv (empty list = none): a WHOLE-ARGV ALLOWLIST (round 3, N3).  Independent of the
    builder's code paths.  argv[0] must be the real bwrap (bwrap_path(), same file by dev+inode); every option must be
    on the allowlist with its arity; before --clearenv only hardening flags, one seccomp fd, /proc, /dev, the TMPFS
    list, the /bin,/lib* symlinks to their host targets, same-path read-only system binds, the project and the
    scratch (same path; read-write only those two), the DECLARED tool binds and (when requested) the real claude; after
    --clearenv only --setenv (no native value) and one --chdir (inside the project or the scratch), then "--".
    scratch/project are the caller's paths (walked here, never stat-ed through a native dir); without them no bind of
    theirs can be validated and that is reported.
    real_claude: None/False = not requested; else the DECLARED source path (structural round 3, F-D): the bind at
    REAL_CLAUDE_IN_JAIL must come from exactly that file (walked like a tool source).  A bare True names no source
    and is reported (fail closed), so the check can never accept "any source"."""
    probs: list[str] = []
    if not argv or argv[-1] != "--":
        return ["argv does not end with --"]
    bw = bwrap_path()
    if not bw or argv[0] != bw or not _same_file(argv[0], bw):
        probs.append(f"launcher {argv[0]!r} is not the real bwrap ({bw!r}, same file by dev+inode)")
    roots: dict[str, str] = {}
    for label, pth in (("scratch", scratch), ("project", project)):
        if pth is None:
            probs.append(f"{label} not declared: its bind cannot be validated")
            continue
        r = _walk_or_none(pth)
        if r is None:
            probs.append(f"{label} {pth} cannot be resolved (or names a native dir)")
        else:
            roots[label] = r
    tools = {}
    for tb in tool_binds:
        tools[tb.dest] = _walk_or_none(tb.src)  # walked: a native source is reported, never stat-ed
    links = {ln: os.readlink(ln) for ln in SYSTEM_LINKS if os.path.islink(ln)}
    counts: dict[tuple, int] = {}
    seen_tool, seen_real, seen_proj, seen_scratch, seen_chdir = set(), 0, 0, 0, 0
    real_claude_bound = real_claude is not None and real_claude is not False
    real_src = None
    if real_claude is True:
        probs.append("real claude requested but its source was not declared: its bind cannot be validated")
    elif real_claude_bound:
        real_src = _walk_or_none(Path(real_claude))
        if real_src is None:
            probs.append(f"real claude source {real_claude} cannot be resolved (or names a native dir)")
    after = False
    i, end = 1, len(argv) - 1
    while i < end:
        opt = argv[i]
        if opt not in _ARITY:
            probs.append(f"option {opt!r} at {i} is not on the allowlist")
            i += 1
            continue
        n = _ARITY[opt]
        if i + n >= len(argv) or any(a == "--" for a in argv[i + 1:i + 1 + n]):
            probs.append(f"option {opt} at {i} is missing its {n} argument(s)")
            break
        args = argv[i + 1:i + 1 + n]
        i += 1 + n
        if opt == "--clearenv":
            if after:
                probs.append("--clearenv twice")
            after = True
            continue
        if after:
            if opt == "--setenv":
                if not args[0] or is_native_path(args[1]):
                    probs.append(f"--setenv {args[0]!r}: empty name or a native value")
                elif not setenv_name_allowed(args[0]):
                    probs.append(f"--setenv {args[0]!r}: the name is not on the allowlist")
                elif args[0] in SETENV_IN_SCRATCH:
                    sc = roots.get("scratch")
                    d = os.path.normpath(args[1])
                    if not (sc and args[1].startswith("/") and (d == sc or d.startswith(sc.rstrip("/") + "/"))):
                        probs.append(f"--setenv {args[0]}={args[1]!r}: not inside the scratch")
            elif opt == "--chdir":
                seen_chdir += 1
                d = os.path.normpath(args[0])
                if not (args[0].startswith("/") and any(d == r or d.startswith(r.rstrip("/") + "/")
                                                        for r in roots.values())) or is_native_path(args[0]):
                    probs.append(f"--chdir {args[0]!r} is not inside the project or the scratch")
            else:
                probs.append(f"option {opt} after --clearenv (only --setenv and --chdir are allowed there)")
            continue
        if opt in ("--setenv", "--chdir"):
            probs.append(f"option {opt} before --clearenv (allowed only after it)")
            continue
        key = (opt, *args)
        counts[key] = counts.get(key, 0) + 1
        if opt in HARDENING_FLAGS or opt == "--unshare-net":
            continue
        if opt == "--seccomp":
            if not args[0].isdigit():
                probs.append(f"--seccomp {args[0]!r} is not an fd")
        elif opt in ("--proc", "--dev"):
            if args[0] != "/" + opt[2:]:
                probs.append(f"{opt} {args[0]!r} (want /{opt[2:]})")
        elif opt == "--tmpfs":
            if args[0] not in TMPFS:
                probs.append(f"--tmpfs {args[0]!r} is not on the tmpfs list")
        elif opt == "--symlink":
            if args[1] not in links or links[args[1]] != args[0]:
                probs.append(f"--symlink {args[0]!r} {args[1]!r} is not a host system link")
        elif opt in ("--ro-bind", "--bind"):
            src, dest = args
            rw = opt == "--bind"
            if src == dest and src in roots.values():
                if src == roots.get("scratch"):
                    seen_scratch += 1
                    if not rw:
                        probs.append("the scratch is bound read-only (want read-write)")
                if src == roots.get("project"):
                    seen_proj += 1
            elif rw:
                probs.append(f"read-write bind {src!r} -> {dest!r} (only the project and the scratch)")
            elif src == dest and (dest in SYSTEM_RO or (dest in SYSTEM_LINKS and dest not in links
                                                       and os.path.isdir(dest))):
                pass
            elif dest == REAL_CLAUDE_IN_JAIL:
                seen_real += 1
                if real_src is None or src != real_src:
                    probs.append(f"real claude bind source {src!r} is not the declared source")
            elif dest in tools:
                if tools[dest] is None or src != tools[dest]:
                    probs.append(f"tool bind {dest} source {src!r} is not the declared source")
                seen_tool.add(dest)
            else:
                probs.append(f"bind {src!r} -> {dest!r} is not on the allowlist")
    for f in HARDENING_FLAGS:
        if counts.get((f,), 0) != 1:
            probs.append(f"hardening flag {f} present {counts.get((f,), 0)} times (want 1)")
    if not after:
        probs.append("--clearenv missing")
    if sum(v for k, v in counts.items() if k[0] == "--seccomp") != 1:
        probs.append("--seccomp <fd> not present exactly once")
    for k in (("--proc", "/proc"), ("--dev", "/dev")):
        if counts.get(k, 0) != 1:
            probs.append(f"{' '.join(k)} present {counts.get(k, 0)} times (want 1)")
    for tdir in TMPFS:
        if counts.get(("--tmpfs", tdir), 0) != 1:
            probs.append(f"--tmpfs {tdir} present {counts.get(('--tmpfs', tdir), 0)} times (want 1)")
    for k, v in counts.items():
        if v > 1 and k[0] in ("--ro-bind", "--bind", "--symlink"):
            probs.append(f"{' '.join(k)} present {v} times")
    if "scratch" in roots and seen_scratch != 1:
        probs.append(f"the scratch bound {seen_scratch} times (want 1, read-write)")
    if "project" in roots and seen_proj != 1:
        probs.append(f"the project bound {seen_proj} times (want 1)")
    for dest in tools:
        if dest not in seen_tool:
            probs.append(f"declared tool bind {dest} is not --ro-bind {tools[dest]}")
    if real_claude_bound and seen_real != 1:
        probs.append("real claude is not bound exactly once, read-only")
    if not real_claude_bound and seen_real:
        probs.append("real claude bound although not requested")
    if seen_chdir != 1 or len(argv) < 4 or argv[-3] != "--chdir":
        probs.append(f"--chdir present {seen_chdir} times after --clearenv (want 1, last before --)")
    return probs


# Round 3 (N3): the runtime mount-table scan.  Every mount in /proc/self/mountinfo is judged by its ROOT (a native
# name there is a native dir bound somewhere) and by the dev+inode of its mountpoint (a bind of the host home, or of an
# ancestor of it, has the host dir's dev+inode wherever it is mounted; no host-path string is trusted).  A positive
# control (the host /usr dev+inode) must be found, so an instrument that sees nothing is not "clean".
_MOUNT_FN = r'''
import os, re
_NAT = re.compile(r"(^|/)\.claude(-claude[1-5]|[1-5])(/|$)")
def _mi_dec(s):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), s)
def mount_table(forbid_ids, control_ids):
    forbid_ids = [list(x) for x in forbid_ids]; control_ids = [list(x) for x in control_ids]
    forb, nat, unstat, ctl, n = [], [], [], "missing", 0
    for ln in open("/proc/self/mountinfo"):
        f = ln.split()
        if len(f) < 5:
            continue
        n += 1
        root, mp = _mi_dec(f[3]), _mi_dec(f[4])
        if _NAT.search(root) or _NAT.search(mp):
            nat.append(mp); continue
        try:
            st = os.stat(mp)
        except OSError as e:
            unstat.append(mp + ":" + type(e).__name__); continue
        k = [st.st_dev, st.st_ino]
        if k in forbid_ids:
            forb.append(mp)
        if k in control_ids:
            ctl = "found"
    return {"forbidden": forb, "native_root": nat, "unstat": unstat, "control": ctl, "mounts": n}
'''

# Round 3 (N4): io_uring_setup through `int 0x80` (the i386 compat entry; arch AUDIT_ARCH_I386 in seccomp_data), run
# in a forked child (a host without ia32 emulation kills it with a signal: reported "unavailable:<SIG>").  Code and
# params live in a MAP_32BIT page (int 0x80 truncates registers to 32 bits).  push rbx; mov eax,425; mov ebx,1;
# mov ecx,params; int 0x80; pop rbx; ret.
_IA32_FN = r'''
import ctypes, errno, os, signal
def ia32_io_uring():
    pid = os.fork()
    if pid == 0:
        try:
            libc = ctypes.CDLL(None, use_errno=True)
            libc.mmap.restype = ctypes.c_void_p
            libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int,
                                  ctypes.c_long]
            a = libc.mmap(None, 4096, 7, 0x02 | 0x20 | 0x40, -1, 0)
            if not a or a == ctypes.c_void_p(-1).value or a >= 1 << 32:
                os._exit(201)
            prm = a + 2048
            code = (bytes([0x53, 0xB8, 0xA9, 0x01, 0, 0, 0xBB, 1, 0, 0, 0, 0xB9]) + prm.to_bytes(4, "little")
                    + bytes([0xCD, 0x80, 0x5B, 0xC3]))
            ctypes.memmove(a, code, len(code))
            r = ctypes.CFUNCTYPE(ctypes.c_int)(a)()
            if r >= 0:
                os.close(r); os._exit(0)
            os._exit(min(-r, 199))
        except BaseException:
            os._exit(202)
    _, st = os.waitpid(pid, 0)
    if os.WIFSIGNALED(st):
        return "unavailable:" + signal.Signals(os.WTERMSIG(st)).name
    c = os.WEXITSTATUS(st)
    return "allowed" if c == 0 else ("probe-error:%d" % c if c >= 200 else errno.errorcode.get(c, str(c)))
'''

_PROBE = _MOUNT_FN + _IA32_FN + r'''
import ctypes, json, os, shutil, sys
spec = json.loads(sys.argv[1]); out = {}
def st(p):
    try:
        os.lstat(p); return "yes"
    except FileNotFoundError:
        return "no"
    except OSError as e:
        return "err:" + type(e).__name__
out["host_needle"] = st(spec["host_needle"])
out["scratch_needle"] = st(spec["scratch_needle"])
try:
    out["home_empty"] = "yes" if os.listdir("/home") == [] else "no"
except OSError as e:
    out["home_empty"] = "err:" + type(e).__name__
h = spec["jail_home"]
out["jail_home"] = "yes" if os.path.isdir(h) and os.access(h, os.W_OK) else "no"
out["claude_on_path"] = "yes" if shutil.which("claude") else "no"
try:
    out["pid1_is_bwrap"] = "yes" if open("/proc/1/cmdline", "rb").read().split(b"\0")[0].endswith(b"bwrap") else "no"
except OSError as e:
    out["pid1_is_bwrap"] = "err:" + type(e).__name__
out["host_pid_visible"] = st("/proc/%d" % spec["host_pid"])
for n in spec["ns"]:
    out["ns_" + n] = os.readlink("/proc/self/ns/" + n)
out["sid"] = open("/proc/self/stat").read().rsplit(")", 1)[1].split()[3]
for ln in open("/proc/self/status"):
    k, _, v = ln.partition(":")
    if k in ("NoNewPrivs", "CapEff", "Seccomp"):
        out[k] = v.strip()
libc = ctypes.CDLL(None, use_errno=True)
r = libc.syscall(425, 1, ctypes.create_string_buffer(128))
if r >= 0:
    os.close(r); out["io_uring"] = "allowed"
else:
    import errno as E; out["io_uring"] = E.errorcode.get(ctypes.get_errno(), str(ctypes.get_errno()))
try:
    os.unshare(os.CLONE_NEWUSER); out["nested_userns"] = "allowed"
except OSError as e:
    import errno as E; out["nested_userns"] = "refused:" + E.errorcode.get(e.errno, str(e.errno))
def wr(p):
    if not os.path.isfile(p):
        return "absent"
    try:
        fd = os.open(p, os.O_WRONLY)   # opened, never written: a read-write bind shows up without changing the file
    except OSError as e:
        import errno as E; return "ro" if e.errno == E.EROFS else "err:" + E.errorcode.get(e.errno, str(e.errno))
    os.close(fd); return "writable"
for i, d in enumerate(spec["tools"]):
    out["tool_%d" % i] = wr(d)
if spec["real"]:
    out["real_claude"] = wr(spec["real"])
for i, p in enumerate(spec["invisible"]):
    out["invisible_%d" % i] = st(p)
mt = mount_table(spec["forbid_ids"], spec["control_ids"])
out["mount_forbidden"] = ",".join(mt["forbidden"]) or "none"
out["mount_native_root"] = ",".join(mt["native_root"]) or "none"
out["mount_unstat"] = ",".join(mt["unstat"]) or "none"
out["mount_control"] = mt["control"]
out["mount_count"] = mt["mounts"]
out["io_uring_ia32"] = ia32_io_uring() if os.uname().machine == "x86_64" else "unavailable:not-x86_64"
print(json.dumps(out))
'''


def _ids(paths) -> list[list[int]]:
    out = []
    for p in paths:
        st = os.stat(p)
        out.append([st.st_dev, st.st_ino])
    return out


def forbidden_mount_ids() -> list[list[int]]:
    """dev+inode of every home (real and $HOME) and every ancestor of one, '/' included: none may be a mount in the
    jail.  Only the homes and their ancestors are stat-ed (never anything inside a home)."""
    ps: list[str] = []
    for hm in _homes():
        cur = hm
        while True:
            ps.append(cur)
            if cur == "/":
                break
            cur = os.path.dirname(cur)
    return _ids(dict.fromkeys(ps))


def ia32_io_uring_host() -> str:
    """The int 0x80 io_uring probe run on the HOST (positive control of the in-jail answer)."""
    if platform.machine() != "x86_64":
        return "unavailable:not-x86_64"
    p = subprocess.run([sys.executable, "-I", "-c", _IA32_FN + "\nprint(ia32_io_uring())"], capture_output=True,
                       text=True, timeout=30, close_fds=True)
    return p.stdout.strip() or f"probe-error:rc={p.returncode}"


def mount_scan(argv: list[str], fd: int, forbid=(), control=("/usr",), timeout: float = 30.0) -> dict:
    """Run the mount-table scan in the jail built by argv (fd = its seccomp fd).  forbid: HOST paths whose dev+inode
    must not be a mount in the jail; control: host paths whose dev+inode must be found (the instrument can see)."""
    spec = {"forbid_ids": _ids(forbid), "control_ids": _ids(control)}
    prog = _MOUNT_FN + "\nimport json, sys\ns = json.loads(sys.argv[1])\n" \
        "print(json.dumps(mount_table(s['forbid_ids'], s['control_ids'])))\n"
    p = subprocess.run(argv + ["/usr/bin/python3", "-I", "-c", prog, json.dumps(spec)], capture_output=True, text=True,
                       timeout=timeout, close_fds=True, pass_fds=(fd,), env={"PATH": "/usr/bin:/bin"})
    try:
        r = json.loads(p.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        return {"error": f"rc={p.returncode} {p.stderr.strip()[:200]}"}
    r["rc"] = p.returncode
    return r


def jail_selfcheck(scratch: Path, project: Path, tool_binds=(), real_claude: Path | None = None,
                   timeout: float = 30.0, invisible=()) -> JailCheck:
    """Structural argv checks plus runtime probes in a fresh jail; ok only when every check gives its expected answer.
    Needles are made-up names (F8): a host file under the real home must be invisible, a scratch file visible.
    invisible: further HOST paths (the caller's own, e.g. the kernel-trace root) that must not exist inside the jail.
    Each must exist on the host first (else the probe could not tell, and the self-check fails)."""
    chk = JailCheck(ok=False)
    fd = host_needle = scratch_needle = None
    try:
        try:
            fd = seccomp_memfd()
            argv = build_jail_argv(scratch, project, tool_binds=tool_binds, real_claude=real_claude,
                                   project_rw=False, seccomp_fd=fd)
        except (JailError, OSError) as exc:
            chk.reasons.append(f"jail not built: {exc}")
            return chk
        chk.reasons += [f"argv: {p}" for p in check_argv(argv, tool_binds, real_claude,
                                                         scratch=Path(scratch), project=Path(project))]
        invisible = [str(x) for x in invisible]
        for i, x in enumerate(invisible):
            if not os.path.isabs(x) or is_native_path(x) or not _lexists_no_native(x):
                chk.reasons.append(f"invisible needle {i} is not an existing absolute host path: the probe cannot see")
        scratch_r = Path(walk_no_native(str(scratch)))  # already accepted by resolve_bind_source in the build above
        tag = secrets.token_hex(8)
        host_needle = Path(real_home()) / f".d20needle.{tag}"
        scratch_needle = scratch_r / f".d20needle.{tag}"
        for p in (host_needle, scratch_needle):
            os.close(os.open(p, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
        host_ns = {n: os.readlink(f"/proc/self/ns/{n}") for n in (*NAMESPACES_UNSHARED, "net")}
        spec = {"host_needle": str(host_needle), "scratch_needle": str(scratch_needle),
                "jail_home": str(scratch_r / "home"), "host_pid": os.getpid(), "ns": [*NAMESPACES_UNSHARED, "net"],
                "tools": [tb.dest for tb in tool_binds], "real": REAL_CLAUDE_IN_JAIL if real_claude else "",
                "invisible": invisible, "forbid_ids": forbidden_mount_ids(), "control_ids": _ids(["/usr"])}
        try:
            p = subprocess.run(argv + ["/usr/bin/python3", "-I", "-c", _PROBE, json.dumps(spec)],
                               capture_output=True, text=True, timeout=timeout, close_fds=True, pass_fds=(fd,),
                               env={"PATH": "/usr/bin:/bin"})
        except (OSError, subprocess.TimeoutExpired) as exc:
            chk.reasons.append(f"jail did not run: {exc}")
            return chk
        try:
            chk.probes = {k: str(v) for k, v in json.loads(p.stdout.strip().splitlines()[-1]).items()}
        except (ValueError, IndexError):
            chk.reasons.append(f"probe output unreadable (rc={p.returncode}): {p.stderr.strip()[:200]}")
            return chk
        want = {"host_needle": "no", "scratch_needle": "yes", "home_empty": "yes", "jail_home": "yes",
                "claude_on_path": "no", "pid1_is_bwrap": "yes", "host_pid_visible": "no", "sid": "1",
                "NoNewPrivs": "1", "CapEff": "0000000000000000", "Seccomp": "2", "io_uring": "EPERM",
                "mount_forbidden": "none", "mount_native_root": "none", "mount_unstat": "none", "mount_control": "found"}
        ia32_host = ia32_io_uring_host()
        chk.probes["io_uring_ia32_host"] = ia32_host
        if ia32_host == "allowed":
            want["io_uring_ia32"] = "EPERM"
        elif ia32_host.startswith("unavailable:"):
            chk.probes["io_uring_ia32_skip"] = f"SKIP-with-reason: the host cannot run i386 syscalls ({ia32_host})"
        else:
            chk.reasons.append(f"ia32 io_uring host control unreadable: {ia32_host}")
        want.update({f"tool_{i}": "ro" for i in range(len(tool_binds))})
        want.update({f"invisible_{i}": "no" for i in range(len(invisible))})
        if real_claude:
            want["real_claude"] = "ro"
        for k, v in want.items():
            if chk.probes.get(k) != v:
                chk.reasons.append(f"probe {k}: want {v}, got {chk.probes.get(k, '<missing>')}")
        if not chk.probes.get("nested_userns", "").startswith("refused:"):
            chk.reasons.append(f"probe nested_userns: want refused, got {chk.probes.get('nested_userns', '<missing>')}")
        for n in NAMESPACES_UNSHARED:
            if chk.probes.get(f"ns_{n}") in (None, host_ns[n]):
                chk.reasons.append(f"probe ns_{n}: want a namespace other than the host's {host_ns[n]}, got "
                                   f"{chk.probes.get(f'ns_{n}', '<missing>')}")
        if p.returncode != 0:
            chk.reasons.append(f"jail exited {p.returncode}: {p.stderr.strip()[:200]}")
        chk.ok = not chk.reasons
        return chk
    finally:
        for nd in (host_needle, scratch_needle):
            if nd is not None:
                try:
                    os.unlink(nd)
                except FileNotFoundError:
                    pass
        if fd is not None:
            os.close(fd)


def _main(argv: list[str]) -> int:
    import argparse
    ap = argparse.ArgumentParser(description="D20 jail self-check")
    ap.add_argument("cmd", choices=["selfcheck"])
    ap.add_argument("--scratch", required=True)
    ap.add_argument("--project", required=True)
    a = ap.parse_args(argv)
    c = jail_selfcheck(Path(a.scratch), Path(a.project))
    for k in sorted(c.probes):
        print(f"probe {k}={c.probes[k]}")
    print("JAIL_SELFCHECK=" + ("OK" if c.ok else "BLIND"))
    for r in c.reasons:
        print("reason: " + r, file=sys.stderr)
    return 0 if c.ok else 2


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
