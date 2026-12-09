#!/usr/bin/env python3
"""live_claude_matrix.py - deterministic LIVE Claude Code wiring matrix C1-C8 (§11.4.50/§11.4.262/§11.4.289).

HARD RULE (operator decision D20, 2026-12-03): this harness NEVER uses or triggers the native aliases
claude1..claude5 (nor their config dirs) and NEVER spends a model call.  C2/C3/C4 (and the live-session half of
C6) are SKIP(needs_operator_approval).  What runs for real: version, hook guard (registered copy), MCP server
start + MCP initialize handshake (no model), agent-label generator dry run, the guard test suites.

Isolation (measured, not asserted; T5-T11 of the structural re-fix).  Three layers, each tested:
  1. A logged LEXICAL pre-check (guard()): refuses (D20Refused) a child whose argv, env values, cwd or PATH resolve into a
     native alias dir.  It is a pre-check, not the boundary: it cannot see names built at run time.
  2. The JAIL (d20_jail.py): every child runs inside bwrap with --clearenv, --unshare-pid and an ALLOWLIST of mounts
     (system dirs read-only, the project read-only unless a test declares project_rw, the scratch dir, bound tools).
     /home, /tmp, /mnt and /opt are empty tmpfs, so native alias dirs and the real `claude` binary do not exist inside.
     The real binary is bound ONLY for C1, ONLY when CC_ALLOW_REAL_CLAUDE_VERSION is exactly "1", and only with the
     argv --version (plus a negative-control flag).  No bwrap or a failed jail self-check: nothing runs (exit 2, BLIND).
  3. The KERNEL verifier (d20_verifier.py): strace runs OUTSIDE the jail (it launches bwrap and follows every jailed
     descendant: execve + execveat + file syscalls); its trace root is a separate temp dir outside the scratch and the
     project, never bound, so no child can see or forge a trace file.  The verifier judges the trace (rules B1-B5) and
     its completeness (the launcher's file and every cloned pid's file must exist).  A breach (native path reached, the
     real binary run beyond the allowed argv, a claude1..5 exec, an exec outside the allowlist) raises D20Breach: the
     trace, the full verifier JSON and a hashed record are saved into the evidence dir, then the WHOLE run halts
     (exit 3).  A trace it cannot read is BLIND.  No strace: nothing runs (BLIND).  A failed access to a native path is
     a probe, not a breach.  The harness hashes exec'd files ONLY through its own bind table (same-path binds, tool
     binds, the real-claude bind), with a walk that never leaves those binds; a copy or hard link of the real binary
     executed anywhere else is a B2 breach.

Honest boundary: the jail has no --unshare-net (OD-7 open; the network is not part of the D20 surface but is not
isolated); the verifier sees syscalls that carry a path, not reads through an fd inherited from outside the jail; C8
runs with the project read-write (it regenerates files; after C8 the project is treated as child-writable: harness
reads there never leave the project and the evidence dir is written through a directory fd); a tool outside the
project that needs files under HOME is not reachable inside the jail (residual R-1); a copy of the real binary that a
child deletes or rewrites before the harness hashes it is not detected as a copy (the primary guarantee is that the
binary is not mounted outside C1).  docs/qa/claude_live/THREAT_BOUNDARY.md lists every host-side path access and every
jail bind.  docs/qa/claude_live/live3 was produced by an older harness and is STALE; no newer live evidence exists
(the real-run leg is BLOCKED on operator decisions OD-1..OD-8).

Verdicts: PASS | FAIL | SKIP(reason) | BLIND (BLOCKED_QUOTA exists in the contract but cannot occur: no model call).
Each test runs N times (default 3); PASS needs identical normalised hashes (§11.4.50).  Null outcomes carry control
needles.  Every record carries: harness sha256, project-root HEAD + dirty summary, sha256 of every inspected
file, ambient/child CLAUDE_CONFIG_DIR CLASS (native|other|unset|scratch - never the value), measured native touch.
Evidence: <CC_EVID_DIR>/<id>.json + index.json (sha256 of every record).

Env: CC_PROJECT_ROOT (checkout whose wiring is judged; default = repo root), CC_N_ITER, CC_EVID_DIR,
CC_ONLY (comma list of test ids, for development; a full evidence set must not set it).
Exit: 0 no FAIL/BLIND; 1 any FAIL; 2 any BLIND or a preflight failure; 3 a D20 breach (run halted).
SKIP and NOT_RUN are listed, never counted as PASS.
"""
from __future__ import annotations
import collections, datetime, hashlib, json, os, pathlib, re, secrets, select, shlex, shutil, signal, stat, subprocess, sys, tempfile, time

# D20 class-exhaustive native-reach model (§11.4.276(C), round 5).  A native alias dir is reached when a path RESOLVES
# (after symlinks, `..`, relative-to-cwd) into ~/.claude-claudeN / ~/.claudeN, or a command RESOLVES to the real `claude`
# binary (or a claudeN alias).  Two layers:
#   1. static refusal before exec (guard): every argv token, every `sh -c` sub-token, every KEY=VALUE value, every env
#      key/value, the child cwd and every child PATH entry are checked LEXICALLY and by RESOLVED path (d20_resolve), and
#      every token that resolves to the real `claude` (same inode, versioned names, wrappers env/timeout/sh -c) is a
#      model_call unless it is argv[0] with an allowed --version argv.
#   2. kernel measurement after exec (strace -ff -y on every child): every execve and every file syscall path of every
#      descendant is read back; a native path or a real-claude exec beyond --version is a BREACH that stops the run.
#      real_claude_runs is counted from the kernel's execve records, never from argv[0] names.
# Channels: argv | env_key | env_value | cfg_dir | cwd | path | model_call (static) ; BREACH (kernel).
NATIVE_PAT = re.compile(r"\.claude(?:-claude)?[1-5](?![0-9])|(?:^|[/\s=:~])claude[1-5](?![0-9A-Za-z_-])")
SHIM_NAMES = ("claude", "claude1", "claude2", "claude3", "claude4", "claude5")


_CW: list[str] = []  # child-writable roots (the scratch; the project once a child ran with it read-write)


def _under(p: str, root: str) -> bool:
    return p == root or p.startswith(root.rstrip("/") + "/")


def _above(p: str, root: str) -> bool:
    """p is a proper ancestor of root."""
    return p != root and root.startswith(p.rstrip("/") + "/")


def _near(p: str, roots) -> bool:
    return any(_under(p, r) or _above(p, r) for r in roots)


def _walk(p: str, bound=None, cw=()) -> tuple[str | None, str]:
    """Resolve p component by component.  -> (path, why): why "" (resolved, no symlink left), "native", "loop",
    "missing" (path = the unresolved rest) or "outside".  Nothing is lstat-ed when its path names a native dir.
    bound: a predicate every lstat-ed path must satisfy (the bind-bounded walk of the exec hashing).
    cw: child-writable roots: once a symlink INSIDE one of them is followed, every later lstat must stay under or above
    those roots; leaving them is "outside", decided BEFORE the outside path is touched (F2/F3: a child-planted symlink
    never makes the harness stat or open what it points at)."""
    queue = p.split("/")
    cur, hops, tainted = "/", 0, False
    while queue:
        c = queue.pop(0)
        if c in ("", "."):
            continue
        if c == "..":
            cur = os.path.dirname(cur) or "/"
            continue
        nxt = os.path.join(cur, c)
        if NATIVE_PAT.search(nxt):
            return os.path.join(nxt, *queue), "native"
        if (bound is not None and not bound(nxt)) or (tainted and not _near(nxt, cw)):
            return os.path.join(nxt, *queue), "outside"
        try:
            st = os.lstat(nxt)  # never applied to a native-named path or (bounded/tainted) an outside path
        except OSError:
            return os.path.join(nxt, *queue), "missing"
        if stat.S_ISLNK(st.st_mode):
            hops += 1
            if hops > 40:
                return None, "loop"
            if any(_under(nxt, r) for r in cw):
                tainted = True
            try:
                tgt = os.readlink(nxt)
            except OSError:
                return None, "loop"
            if NATIVE_PAT.search(tgt):
                return tgt, "native"
            if tgt.startswith("/"):
                cur = "/"
            queue = tgt.split("/") + queue
        else:
            cur = nxt
    return cur, ""


def _d20_walk(p: str) -> tuple[str | None, bool]:
    r, why = _walk(p, cw=tuple(_CW))
    if why == "missing":
        return r, bool(NATIVE_PAT.search(r or ""))
    return r, why != ""  # native, a symlink loop, or a child-planted symlink leading out of the child-writable roots: fail closed


def d20_resolve(p, base: str | None = None) -> tuple[str | None, bool]:
    """Resolve `p` component by component WITHOUT ever lstat-ing a component whose path names a native alias dir.
    -> (resolved_path_or_None, native).  A symlink pointing into a native dir is detected from readlink alone; a path
    that does not exist is judged lexically from the first missing component on; a symlink loop is native (fail closed)."""
    p = str(p)
    if not p:
        return None, False
    if p.startswith("~"):
        p = os.path.expanduser(p)
    if not p.startswith("/"):
        b = base if base is not None else _getcwd_lexical()
        if b is None:
            return None, True
        p = os.path.join(b, p)
    if NATIVE_PAT.search(p):
        return p, True
    return _d20_walk(p)  # never cached: fixtures and children change the tree between calls


def _getcwd_lexical() -> str | None:
    try:
        return os.getcwd()
    except OSError:
        return None


def is_native(p, base: str | None = None) -> bool:
    return d20_resolve(p, base)[1]


def _refuse_at_import(what: str, p) -> None:
    raise SystemExit(f"D20 refused at import: {what} {str(p)[:80]!r} resolves into a native alias dir")


HARNESS = pathlib.Path(__file__).resolve()
ROOT = HARNESS.parents[2]
_cwd = _getcwd_lexical()
if _cwd is None or is_native(_cwd, "/"):
    _refuse_at_import("cwd", _cwd)
if is_native(os.environ.get("HOME", "")):
    _refuse_at_import("home", os.environ.get("HOME"))
_proj_raw = os.environ.get("CC_PROJECT_ROOT", str(ROOT))
_proj_res, _proj_nat = d20_resolve(_proj_raw)
if _proj_nat or not _proj_res:
    _refuse_at_import("project root (CC_PROJECT_ROOT)", _proj_raw)
PROJ = pathlib.Path(_proj_res)
N = int(os.environ.get("CC_N_ITER", "3"))
UTC = datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")
EVID = pathlib.Path(os.environ.get("CC_EVID_DIR", ROOT / "docs/qa/claude_live" / UTC))
if is_native(EVID):
    _refuse_at_import("evidence dir (CC_EVID_DIR)", EVID)
TMPBASE = os.environ.get("TMPDIR", "/tmp")
if is_native(TMPBASE):
    _refuse_at_import("tmpdir (TMPDIR)", TMPBASE)


def _parent_path_scan() -> tuple[str | None, list[str]]:
    """First `claude` on the PARENT PATH, never stat-ing a native PATH entry.  -> (path, native_entries_before_it).
    A native entry ahead of the first hit makes the claude a shell would run UNKNOWN (C1 then reports BLIND).
    Round-2 class sweep (F2/F3): the `claude` in a non-native dir may itself be a symlink into a native dir, so it is
    resolved with d20_resolve (readlink only) BEFORE any stat; a native-resolving one counts as a native entry (J23)."""
    pre = []
    for d in os.environ.get("PATH", "").split(":"):
        if not d:
            continue
        r, nat = d20_resolve(d)
        if nat or not r:
            pre.append(d)
            continue
        c = os.path.join(r, "claude")
        cr, cnat = d20_resolve(c)
        if cnat:
            pre.append(c)
            continue
        if cr and os.path.isfile(cr) and os.access(cr, os.X_OK):
            return c, pre
    return None, pre


def _which_safe(name: str, dirs) -> str | None:
    """shutil.which() without following a candidate into a native dir (round-2 class sweep of F2/F3, J24): each
    `<dir>/<name>` is d20-resolved (readlink only) BEFORE it is stat-ed, and a native-resolving one is skipped.
    shutil.which stats the joined path first, which follows a symlink into a native dir."""
    for d in dirs:
        if not d:
            continue
        r, nat = d20_resolve(d)
        if nat or not r:
            continue
        c = os.path.join(r, name)
        cr, cnat = d20_resolve(c)
        if cnat or not cr:
            continue
        if os.path.isfile(cr) and os.access(cr, os.X_OK):
            return c
    return None


REAL_CLAUDE, PARENT_PATH_NATIVE_BEFORE_CLAUDE = _parent_path_scan()  # resolved BEFORE the shim dir is put on PATH
STRACE = _which_safe("strace", os.environ.get("PATH", "").split(":"))


def _load_sibling(name: str):
    import importlib.util
    sp = importlib.util.spec_from_file_location(name, HARNESS.parent / f"{name}.py")
    mod = importlib.util.module_from_spec(sp)
    sys.modules.setdefault(name, mod)
    sp.loader.exec_module(mod)
    return mod


J = _load_sibling("d20_jail")      # the jail: the native dirs do not exist in the child's mount namespace (T5)
V = _load_sibling("d20_verifier")  # the kernel verifier: every child trace is read back against an exec allowlist (T6)


class D20Error(Exception):
    """Base of the harness's D20 outcomes (never SystemExit, T9)."""


class D20Refused(D20Error):
    """A launch was refused before exec (lexical pre-check or jail builder).  The test FAILs, the run goes on (OD-5)."""


class D20Breach(D20Error):
    """The verifier found a breach in a child's kernel trace.  The WHOLE run halts: index.json aborted=d20_breach, exit 3."""


class D20Blind(D20Error):
    """The instrument cannot see (no jail, no trace, a blind trace).  The test is BLIND; nothing is claimed."""


TOOLS_IN_JAIL = "/opt/d20-tools"  # tool binds (guard copies, lumen binary) are mounted read-only under this dir
JAIL_PY = "/usr/bin/python3"      # the interpreter the jailed children use (the host /usr is bound read-only)
SCRATCH = pathlib.Path(tempfile.mkdtemp(prefix="ccm.", dir=TMPBASE))
SCRATCH_REAL = pathlib.Path(os.path.realpath(SCRATCH))
_CW.append(str(SCRATCH_REAL))
SHIM_DIR = SCRATCH / "shim"
SHIM_LOG = SCRATCH / "shim.log"
CFG_SCRATCH = SCRATCH / "cfg"
# F1: the kernel-trace root is its OWN temp dir, outside the scratch and the project; it is never bound into a jail
# (strace runs outside the jail and writes there), so no child can see, read or forge a trace file.
TRACE_DIR = pathlib.Path(os.path.realpath(tempfile.mkdtemp(prefix="cct.", dir=TMPBASE)))
KEEP_TRACE = [False]  # set when a breach trace could not be saved into the evidence dir: the cleanup keeps the trace root
PROJ_EXPOSED_RW = [False]  # set when a child ran with the project read-write (C8): the project is child-writable after
BREACH_RECORDS: list[dict] = []  # F6: {file, sha256} of every breach record saved into the evidence dir
_EVID_FD: list = [None, None]  # (dir fd, fstat) of the evidence dir once main() opened it
SHIM_SHA: dict[str, str] = {}
CMD_LOG: list[dict] = []
FILES: dict[str, str] = {}
KERNEL: collections.Counter = collections.Counter()
NEG_CONTROL_SPEC = {"command": "/usr/bin/python3", "args": ["-I", "-c", "print('this is not an MCP server')"], "env": {}}
LUMEN_PROVENANCE: dict = {}
# child env is an ALLOWLIST (m-6): nothing else (CLAUDE_CODE_*, ANTHROPIC_*, tokens) reaches a child.
ENV_ALLOW_EXACT = frozenset({"PATH", "HOME", "LANG", "LANGUAGE", "TERM", "TMPDIR", "USER", "LOGNAME", "SHELL", "TZ"})
ENV_ALLOW_PREFIX = ("LC_", "XDG_", "LUMEN_", "OLLAMA_", "CODEGRAPH_")
ENV_DROPPED_NATIVE_VALUED: set[str] = set()
_SEQ = [0]


def h(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


def fsha(p) -> str | None:
    """sha256 of a HARNESS-chosen file (its own source, /proc/<pid>/exe).  Never used on a path a child could name."""
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return None


_HASH_CACHE: dict = {}
_O_SAFE = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC


def _read_nofollow(p: str, dir_fd: int | None = None) -> tuple[bytes | None, os.stat_result | None, str]:
    """Bytes of one REGULAR file, opened without following a final symlink and without blocking on a FIFO.
    -> (data, stat, why); why "" on success."""
    try:
        fd = os.open(p, _O_SAFE, dir_fd=dir_fd)
    except OSError as e:
        return None, None, f"open: {e.strerror}"
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None, st, "not a regular file"
        chunks = []
        while True:
            b = os.read(fd, 1 << 20)
            if not b:
                break
            chunks.append(b)
        return b"".join(chunks), st, ""
    except OSError as e:
        return None, None, f"read: {e.strerror}"
    finally:
        os.close(fd)


def _hash_nofollow(p: str) -> tuple[str | None, os.stat_result | None, str]:
    """sha256 of one regular file (O_NOFOLLOW), cached by (dev, inode, size, mtime)."""
    try:
        fd = os.open(p, _O_SAFE)
    except OSError as e:
        return None, None, f"open: {e.strerror}"
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None, st, "not a regular file"
        key = (st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns)
        if key not in _HASH_CACHE:
            hs = hashlib.sha256()
            while True:
                b = os.read(fd, 1 << 20)
                if not b:
                    break
                hs.update(b)
            _HASH_CACHE[key] = hs.hexdigest()
        return _HASH_CACHE[key], st, ""
    except OSError as e:
        return None, None, f"read: {e.strerror}"
    finally:
        os.close(fd)


def inspect(p) -> str | None:
    """Record sha256 of every file a verdict depends on.  Never reads a path that RESOLVES into a native alias dir (D20),
    and never follows a child-planted symlink out of a child-writable root (d20_resolve)."""
    r, nat = d20_resolve(p)
    if nat or not r:
        FILES[str(p)] = "NOT-READ(D20)"
        return None
    d = _hash_nofollow(r)[0]
    FILES[str(p)] = d if d else "ABSENT"
    return d


def cfg_class(v: str | None) -> str:
    if not v:
        return "unset"
    return "native" if (NATIVE_PAT.search(v) or is_native(v)) else "other"


def _valueish_native(v: str) -> bool:
    """A value is native if it names one lexically, or any ':'-separated absolute part resolves into one."""
    if NATIVE_PAT.search(v):
        return True
    return any(part.startswith(("/", "~")) and is_native(part) for part in v.split(":"))


def child_env(extra: dict | None = None) -> dict:
    e = {}
    for k, v in os.environ.items():
        if k in ENV_ALLOW_EXACT or k.startswith(ENV_ALLOW_PREFIX):
            if k != "PATH" and _valueish_native(v):
                ENV_DROPPED_NATIVE_VALUED.add(k)
                continue
            e[k] = v
    e["PATH"] = ":".join(x for x in e.get("PATH", "").split(":") if x and not NATIVE_PAT.search(x) and not is_native(x))
    e["CLAUDE_CONFIG_DIR"] = str(CFG_SCRATCH)
    e["PATH"] = f"{SHIM_DIR}:{e['PATH']}"
    e["CC_SHIM_LOG"] = str(SHIM_LOG)
    if extra:
        e.update(extra)
    return e


def native_channels(cmd: list[str], env: dict | None) -> list[str]:
    """LEXICAL channels by which `cmd` under `env` (None = inherited os.environ) names a native alias."""
    eff = env if env is not None else os.environ
    ch = []
    if any(NATIVE_PAT.search(str(t)) for t in cmd):
        ch.append("argv")
    if any(NATIVE_PAT.search(k) for k in eff):
        ch.append("env_key")
    if cfg_class(eff.get("CLAUDE_CONFIG_DIR")) == "native":
        ch.append("cfg_dir")
    if any(k != "CLAUDE_CONFIG_DIR" and NATIVE_PAT.search(str(v)) for k, v in eff.items()):
        ch.append("env_value")
    return ch


def native_guard(cmd: list[str], env: dict | None) -> None:
    ch = native_channels(cmd, env)
    if ch:
        raise D20Refused(f"D20 VIOLATION refused: channel={','.join(ch)}: {[str(t)[:60] for t in cmd][:4]}")


# The static layer below is a LOGGED LEXICAL PRE-CHECK of the harness's own inputs (T7).  It is never the guarantee:
# the guarantee is the jail (the native dirs and the real binary do not exist in the child's mount namespace) plus the
# kernel verifier (every exec of every descendant is read back against an allowlist).  The round-5 shell sub-tokenizer
# (_tokens) and the PATH/inode model-call resolver were removed with that role change: a string scan cannot see a path
# built at run time (IR5-1), and the jail + verifier no longer depend on it.


def _scratch_fd() -> int | None:
    """The scratch dir itself (a bind mount point inside every jail: a child cannot rename or replace it)."""
    try:
        return os.open(SCRATCH_REAL, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return None


def _shims_intact() -> bool:
    """Every claude/claudeN shim is still the regular, executable file the harness wrote (sha256).  Read through the
    scratch dir fd with O_NOFOLLOW at every step: a child-replaced shim dir or shim is reported, never followed."""
    sfd = _scratch_fd()
    if sfd is None:
        return False
    try:
        try:
            dfd = os.open(SHIM_DIR.name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=sfd)
        except OSError:
            return False
        try:
            for n in SHIM_NAMES:
                data, st, why = _read_nofollow(n, dir_fd=dfd)
                if why or not (st.st_mode & stat.S_IXUSR) or hashlib.sha256(data).hexdigest() != SHIM_SHA.get(n):
                    return False
            return True
        finally:
            os.close(dfd)
    finally:
        os.close(sfd)


def path_channel(cmd: list[str], env: dict, cwd: str | None = None) -> list[str]:
    """`path` channel (RV1/RV6): the child PATH's FIRST entry is exactly the harness shim dir, and every claude/claudeN shim
    file there is still the file the harness wrote (sha256)."""
    path = env.get("PATH", "")
    first = path.split(":")[0] if path else ""
    if first != str(SHIM_DIR) or not _shims_intact():
        return ["path"]
    return []


def resolved_channels(cmd: list[str], env: dict, cwd: str | None) -> list[str]:
    """RESOLVED channels: an argv token (or the value of a KEY=VALUE token), an env value or the cwd that resolves
    (symlinks, relative paths) into a native dir."""
    ch = []
    base = cwd or str(PROJ)
    if cwd is not None and is_native(cwd):
        ch.append("cwd")
    toks = [str(t) for t in cmd] + [str(t).split("=", 1)[1] for t in cmd if "=" in str(t) and not str(t).startswith("-")]
    if any(("/" in t or t.startswith("~")) and is_native(t, base) for t in toks):
        ch.append("argv")
    if any(_valueish_native(str(v)) for v in env.values()):
        ch.append("env_value")
    return ch


def guard(cmd: list[str], env: dict | None, cwd: str | None = None) -> None:
    """The lexical pre-check every child launch passes before the jail.  Refusals are LOGGED (measured)."""
    eff = dict(env if env is not None else os.environ)
    # path_channel reads only the harness's own shim files through the scratch dir fd (never a PATH lookup), so it
    # always runs: a refusal names every channel that fired
    ch = native_channels(cmd, env) + resolved_channels(cmd, eff, cwd) + path_channel(cmd, eff, cwd)
    ch = list(dict.fromkeys(ch))
    if ch:
        _log(cmd, eff, cwd, refused=",".join(ch), named=bool(NATIVE_PAT.search(" ".join(map(str, cmd)))))
        raise D20Refused(f"D20 VIOLATION refused: channel={','.join(ch)}: {[str(t)[:60] for t in cmd][:4]}")


def _log(cmd, env: dict, cwd, refused: str | None = None, named: bool | None = None, **kw) -> dict:
    cc = "scratch" if env.get("CLAUDE_CONFIG_DIR") == str(CFG_SCRATCH) else cfg_class(env.get("CLAUDE_CONFIG_DIR"))
    a0 = str(cmd[0]) if cmd else ""
    nm = bool(NATIVE_PAT.search(pathlib.Path(a0).name)) if named is None else named
    ent = {"argv": [str(x) for x in cmd], "argv0": pathlib.Path(a0).name, "cwd": cwd, "cfg_class": cc, "refused": refused, "named_native": nm,
           "rc": None, "execs": {}, "real_claude_runs": 0, "real_claude_runs_beyond_version": 0, "kernel_native_events": [], **kw}
    CMD_LOG.append(ent)
    return ent


# ------------------------------------------------------------------------------------------- jail + kernel verifier
ALLOWED_REAL_CLAUDE_ARGV = (("--version",), ("--version-nonexistent-flag",))  # C1's two fixed argvs (positive + control)
_REAL_ID: dict = {}


def real_ids(bound: bool = False) -> "V.RealIds":
    """The verifier knows the real binary ONLY by its in-jail bind path (F2/F3: it never stats or opens a child-named
    path).  Outside C1 the binary is not mounted and the path set is empty: an exec of the jail path is then an exec
    outside the allowlist (B1), never a counted run.  Copies elsewhere are found by the harness (_hash_execs, B2)."""
    return V.RealIds(paths={J.REAL_CLAUDE_IN_JAIL} if bound else set(), allowed_argv=ALLOWED_REAL_CLAUDE_ARGV, bound=bound)


def _real_candidates() -> dict:
    """The real `claude` (the parent-PATH one, resolved) and every regular file in its `versions` dir: (path, stat).
    Harness-chosen paths only; native-resolving candidates are never stat-ed.  sha256 values are computed lazily, only
    for a candidate whose size equals the size of an exec'd file (RV5-4: a copy of a versioned sibling is the binary)."""
    key = REAL_CLAUDE
    if key not in _REAL_ID:
        cands, out = [], []
        r, nat = d20_resolve(REAL_CLAUDE) if REAL_CLAUDE else (None, True)
        if r and not nat:
            cands.append(r)
            if os.path.basename(os.path.dirname(r)) == "versions":
                try:
                    cands += [os.path.join(os.path.dirname(r), n) for n in sorted(os.listdir(os.path.dirname(r)))]
                except OSError:
                    pass
        for c in dict.fromkeys(cands):
            cr, cnat = d20_resolve(c)
            if cnat or not cr:
                continue
            try:
                st = os.stat(cr)
            except OSError:
                continue
            if stat.S_ISREG(st.st_mode):
                out.append((cr, st))
        _REAL_ID[key] = {"c": out, "sha": {}}
    return _REAL_ID[key]


def _is_real_copy(st: os.stat_result, sha: str) -> bool:
    ent = _real_candidates()
    for cr, cst in ent["c"]:
        if (cst.st_dev, cst.st_ino) == (st.st_dev, st.st_ino):
            return True  # a hard link (same inode) under another name
        if cst.st_size == st.st_size:
            if cr not in ent["sha"]:
                ent["sha"][cr] = _hash_nofollow(cr)[0]
            if ent["sha"][cr] == sha:
                return True
    return False


def _proj_r() -> str | None:
    try:
        return str(J.resolve_bind_source(PROJ))
    except J.JailError:
        return None


def _same_roots() -> list[str]:
    """Host dirs bound into the jail at THEIR OWN path: the same string names the same file inside and outside."""
    roots = list(J.SYSTEM_RO) + [ln for ln in J.SYSTEM_LINKS if os.path.lexists(ln)]
    pr = _proj_r()
    if pr:
        roots.append(pr)
    roots.append(str(SCRATCH_REAL))
    return roots


class Launch:
    """One jailed launch: the full argv (strace ... -- bwrap ... --), the jail argv, its tool binds, the seccomp fd
    (passed to the child with pass_fds, closed by close()), the host path of the real-claude bind (C1 only) and the
    same-path roots (the bind table the harness uses to map an in-jail exec path back to a host file).  start_cwd is the
    child's start directory exactly as the jail argv names it (--chdir), fixed at launch: the verifier resolves relative
    paths against it, and nothing is re-resolved on the host after the child ran (round 3, N2)."""

    def __init__(self, argv, jail, tool_binds, fd, real_src, same_roots):
        self.argv, self.jail, self.tool_binds, self.fd = argv, jail, tool_binds, fd
        self.real_src, self.same_roots = real_src, same_roots
        self.start_cwd = os.path.normpath(jail[jail.index("--chdir") + 1])

    def close(self) -> None:
        if self.fd is not None:
            os.close(self.fd)
            self.fd = None


def exec_allow(launch: Launch | None = None) -> list[str]:
    """Exec-allowed prefixes for every jailed child except C1: the system dirs bound read-only, the project and the
    harness scratch, plus the EXACT destination of each tool bind (RX15: never the whole tool dir, which is a writable
    tmpfs inside the jail).  The real binary is never inside any of them (not mounted)."""
    base = ["/usr", "/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32", _proj_r() or str(PROJ), str(SCRATCH_REAL)]
    return base + ([t.dest for t in launch.tool_binds] if launch is not None else [])


def _new_trace() -> pathlib.Path:
    _SEQ[0] += 1
    d = TRACE_DIR / f"{_SEQ[0]:05d}"
    d.mkdir(parents=True)
    return d


def _jail_env(env: dict) -> dict:
    """T10: the jail starts from --clearenv; only the allowlisted child env is set again (--setenv).  HOME and TMPDIR are
    the jail's own (inside the scratch); CLAUDE_CONFIG_DIR is the scratch cfg dir; PATH starts with the shim dir."""
    out = {k: v for k, v in env.items() if k not in ("HOME", "TMPDIR")}
    out["CLAUDE_CONFIG_DIR"] = str(CFG_SCRATCH)
    return out


def _close_fd(fd) -> None:
    if fd is not None:
        os.close(fd)


def launch_prefix(tdir: pathlib.Path, cwd: str, env: dict, binds=(), real_claude: str | None = None,
                  project_rw: bool = False) -> Launch:
    """strace (OUTSIDE the jail, trace into tdir) running bwrap.  A jail refusal is D20Refused; a builder that returns no
    jail, a jail argv failing the structural check (F4) or no strace is D20Blind - nothing launched in any case."""
    fd = None
    try:
        fd = J.seccomp_memfd()
        tb = [J.make_tool_bind(pathlib.Path(s), d) for s, d in binds]
        rc_src = J.resolve_bind_source(pathlib.Path(real_claude)) if real_claude else None
        jail = J.build_jail_argv(SCRATCH, PROJ, tool_binds=tb, real_claude=rc_src, env=_jail_env(env),
                                 project_rw=project_rw, chdir=pathlib.Path(cwd), seccomp_fd=fd)
    except J.JailError as e:
        _close_fd(fd)
        raise D20Refused(f"jail refused the launch: {e}") from None
    except OSError as e:
        _close_fd(fd)
        raise D20Blind(f"BLIND: the jail could not be prepared: {type(e).__name__}: {e}") from None
    bw = J.bwrap_path()
    # N8: the launcher is the real bwrap by IDENTITY (dev+ino of the resolved bwrap), never by its name
    if (not isinstance(jail, list) or len(jail) < 2 or jail[-1] != "--" or not bw
            or not J._same_file(str(jail[0]), bw)):
        _close_fd(fd)
        raise D20Blind("BLIND: the jail builder returned no jail: nothing launched (m5-4)")
    probs = J.check_argv(jail, tb, rc_src, scratch=SCRATCH, project=PROJ)
    if probs:
        _close_fd(fd)
        raise D20Blind("BLIND: the jail argv fails the structural check: " + "; ".join(probs)[:300])
    if not STRACE:
        _close_fd(fd)
        raise D20Blind("BLIND: kernel trace (strace) unavailable: nothing launched")
    argv = [STRACE, *V.STRACE_ARGS, "--kill-on-exit", "-o", str(tdir / "t"), "--", *jail]
    return Launch(argv, jail, tb, fd, str(rc_src) if rc_src else None, _same_roots())


def _host_file(jpath: str, launch: Launch) -> tuple[str | None, str]:
    """Map an IN-JAIL exec path to the host file it names, through the launch's bind table only (F2/F3).  The walk never
    stats a path outside the same-path binds (or their ancestors) and never follows a symlink out of them."""
    if launch.real_src and jpath == J.REAL_CLAUDE_IN_JAIL:
        return launch.real_src, ""
    for t in launch.tool_binds:
        if jpath == t.dest:
            return str(t.src), ""
    roots = launch.same_roots
    if not any(_under(jpath, r) for r in roots):
        return None, "jail-only path (tmpfs or not a same-path bind): no host file"
    r, why = _walk(jpath, bound=lambda q: _near(q, roots))
    if why or not r or not any(_under(r, x) for x in roots):
        return None, f"not hashed: the path {why or 'resolves'} outside the binds"
    return r, ""


def _hash_execs(execs: dict, launch: Launch) -> tuple[dict, dict, list[str]]:
    """-> (path -> sha256 or "", path -> why-not-hashed, paths that are a copy or hard link of the real binary)."""
    out, notes, copies = {}, {}, []
    for jp in sorted(execs):
        host, why = _host_file(jp, launch)
        if host is None:
            out[jp], notes[jp] = "", why
            continue
        sha, st, why = _hash_nofollow(host)
        if not sha:
            out[jp], notes[jp] = "", f"not hashed: {why}"
            continue
        out[jp] = sha
        if jp != J.REAL_CLAUDE_IN_JAIL and _is_real_copy(st, sha):
            copies.append(jp)
    return out, notes, copies


def _evid_write(name: str, data: bytes, dir_fd: int | None = None) -> str:
    """Write one evidence file through the evidence dir fd: an O_EXCL|O_NOFOLLOW temp name, then a rename inside the
    same dir.  A child that replaced the evidence dir (or a file in it) with a symlink redirects nothing.  -> sha256."""
    dfd = dir_fd if dir_fd is not None else _EVID_FD[0]
    if dfd is None:
        raise OSError("evidence dir not open")
    tmp = f".{name}.{secrets.token_hex(6)}.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o644, dir_fd=dfd)
    try:
        view = memoryview(data)
        while view:
            view = view[os.write(fd, view):]
    finally:
        os.close(fd)
    os.rename(tmp, name, src_dir_fd=dfd, dst_dir_fd=dfd)
    return hashlib.sha256(data).hexdigest()


def _save_breach(ent: dict, tdir: pathlib.Path, vj: dict, launch: Launch) -> bool:
    """F6: BEFORE the run halts, save every trace file, the full verifier JSON and a hashed record into the evidence
    dir.  -> True when saved (the trace dir may then be removed); False when no evidence dir is open (sh() called
    outside main(): the trace dir is kept for the caller)."""
    if _EVID_FD[0] is None:
        return False
    sub = f"breach-{tdir.name}"
    os.mkdir(sub, 0o755, dir_fd=_EVID_FD[0])
    sfd = os.open(sub, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=_EVID_FD[0])
    tfs = []
    try:
        for f in sorted(tdir.iterdir()):  # the trace root is never bound into a jail: its files are the tracer's own
            data = f.read_bytes()
            tfs.append({"file": f"{sub}/{f.name}", "sha256": _evid_write(f.name, data, dir_fd=sfd)})
    finally:
        os.close(sfd)
    rec = {"verifier": vj, "argv": ent["argv"], "cwd": ent["cwd"], "jail_argv_sha256": ent.get("jail_argv_sha256"),
           "jail_argv": launch.jail, "tool_binds": ent.get("tool_binds"), "execs": ent.get("execs"),
           "exec_hash_notes": ent.get("exec_hash_notes"), "trace_files": tfs, "verifier_version": vj.get("version"),
           "harness_sha256": fsha(HARNESS)}
    body = json.dumps(rec, indent=2, sort_keys=True).encode()
    BREACH_RECORDS.append({"file": f"{sub}.json", "sha256": _evid_write(f"{sub}.json", body)})
    return True


def _verify(ent: dict, tdir: pathlib.Path, cwd: str, launch: Launch, real=None, allow: list[str] | None = None) -> None:
    """Read the child's kernel trace back.  A breach saves the evidence and raises D20Breach (halts the run); a blind
    trace raises D20Blind.  The trace dir is removed only after it was verified CLEAN: a breach trace is removed only
    once saved, a BLIND trace is kept (N6).  Round 3 (N2): no exception escapes untyped - any non-D20 error while
    verifying is BLIND, with the error recorded and the trace kept."""
    try:
        _verify_trace(ent, tdir, launch, real, allow)
    except D20Error:
        raise
    except Exception as e:  # noqa: BLE001 - every failure to verify is BLIND, never an untyped crash (exit 1)
        KEEP_TRACE[0] = True
        ent["verifier_error"] = f"{type(e).__name__}: {e}"[:300]
        raise D20Blind(f"kernel verifier BLIND: the verifier failed: {type(e).__name__}: {e}"[:300]) from None


def _verify_trace(ent: dict, tdir: pathlib.Path, launch: Launch, real, allow) -> None:
    real = real or real_ids()
    v = V.parse_trace(tdir, exec_allow=allow if allow is not None else exec_allow(launch), real=real,
                      start_cwd=launch.start_cwd, root_exec=launch.jail[0])
    execs, notes, copies = _hash_execs(v.execs, launch)
    for jp in copies:  # RV5-4: a byte-identical copy (or hard link) of the real binary, executed outside its bind path
        v.real_runs += 1
        v.real_runs_beyond_version += 1
        v.breaches.append(V.Breach("B2", 0, f"B2-copy: a copy or hard link of the real claude (sha256 {execs[jp][:12]}) executed at {jp}"))
    if launch.real_src:  # C1: every exec must be identified; an unhashable one under the scratch or project is BLIND
        roots = [r for r in (_proj_r(), str(SCRATCH_REAL)) if r]
        v.blind += [f"exec not identified while the real binary is bound: {jp} ({notes[jp]})"
                    for jp in notes if any(_under(jp, r) for r in roots)]
    vj = json.loads(V.verdict_json(v))
    ent.update({"execs": execs, "exec_hash_notes": notes, "real_claude_runs": v.real_runs,
                "real_claude_runs_beyond_version": v.real_runs_beyond_version,
                "kernel_native_events": [b["detail"][:200] for b in vj["breaches"] if b["rule"] == "B3"],
                "native_probes_failed": v.native_probes, "verifier": vj, "verifier_version": v.version})
    KERNEL["real_claude_runs"] += v.real_runs
    KERNEL["real_claude_runs_beyond_version"] += v.real_runs_beyond_version
    KERNEL["kernel_native_events"] += len(ent["kernel_native_events"])
    if v.breaches:
        KERNEL["breaches"] += 1
        try:
            saved = _save_breach(ent, tdir, vj, launch)
        except OSError as e:
            saved = False
            ent["breach_evidence_error"] = f"{type(e).__name__}: {e}"[:300]
        if saved:
            shutil.rmtree(tdir, ignore_errors=True)
        else:
            KEEP_TRACE[0] = True  # F6: an unsaved breach trace is never deleted by the cleanup
        raise D20Breach("D20 BREACH measured by the kernel verifier: "
                        + "; ".join(f"{b.rule} {b.detail[:120]}" for b in v.breaches[:3]) + f" argv={ent['argv'][:4]}")
    if v.blind:
        KEEP_TRACE[0] = True  # N6: the raw trace that explains a BLIND is evidence; the cleanup keeps the trace root
        ent["blind_trace_dir"] = str(tdir)
        raise D20Blind("kernel verifier BLIND: " + "; ".join(v.blind)[:200])
    shutil.rmtree(tdir, ignore_errors=True)  # tdir is TRACE_DIR/<seq>, inside our own mkdtemp trace root


def _children_of(pid: int) -> list[int]:
    out = []
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                if int(pathlib.Path(f"/proc/{d}/stat").read_text().rsplit(")", 1)[1].split()[1]) == pid:
                    out.append(int(d))
            except (OSError, IndexError, ValueError):
                continue
    return out


def _kill_jail(p: subprocess.Popen, grace: float = 15.0) -> bool:
    """Stop a jailed launch: SIGKILL the bwrap process(es) strace runs (verified: a child of OUR strace whose exe is
    bwrap, pid > 1); --die-with-parent then ends every jailed process and strace records each exit (complete trace).
    If strace has not exited after `grace`, its own process group is killed (§11.4.263: only pgid == strace pid > 1)
    and the trace is incomplete (the verifier reports BLIND).  -> True when strace exited by itself."""
    if p.poll() is not None:
        return True
    for c in _children_of(p.pid):
        try:
            exe = os.readlink(f"/proc/{c}/exe")
        except OSError:
            continue
        if c > 1 and os.path.basename(exe) == "bwrap":
            try:
                os.kill(c, signal.SIGKILL)
            except ProcessLookupError:
                pass
    try:
        p.wait(timeout=grace)
        return True
    except subprocess.TimeoutExpired:
        pass
    try:
        pg = os.getpgid(p.pid)
        if p.pid > 1 and pg > 1 and pg == p.pid:
            os.killpg(pg, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass
    try:
        p.wait(timeout=grace)  # structural round 2: a strace that survives even its own pgid SIGKILL is reported, not raised
    except subprocess.TimeoutExpired:
        pass
    return False


def _expose_project_rw() -> None:
    if not PROJ_EXPOSED_RW[0]:
        PROJ_EXPOSED_RW[0] = True
        for r in dict.fromkeys((_proj_r() or str(PROJ), str(PROJ))):
            if r not in _CW:
                _CW.append(r)


# R4-4 (round 5): a child that outlives its harness budget proves NOTHING about the property under test - it is
# INCONCLUSIVE (BLIND), never a FAIL and never rc 124 (which a child can return by itself).  F5-3 (structural
# replacement after the round-5 review): sh() FAILS CLOSED on a harness timeout by DEFAULT - it raises D20Blind after
# the trace was verified, so no caller can forget the check.  Only a caller that must keep going past a timed-out child
# (C8: three suites, a per-suite verdict) opts in with on_timeout="sentinel" and gets this sentinel (outside every exit
# status 0..255 and every negative signal number); the marker is appended to stderr in both modes.
HARNESS_TIMEOUT_RC = -1024
HARNESS_TIMEOUT_MARK = "D20-HARNESS-TIMEOUT"
# Structural round 2 (pre-existing gap found by the round-1 review): after _kill_jail, sh() drained the pipes with an
# UNBOUNDED p.communicate(); a process that keeps a pipe open (a strace that survived both kills, a descendant holding
# stdout) hung the whole run.  The drain is now bounded and a stuck drain is marked in stderr and in the command log.
KILL_DRAIN_S = 15.0
HARNESS_DRAIN_MARK = "D20-HARNESS-DRAIN-TIMEOUT"


def _drain_after_kill(p, grace: float = KILL_DRAIN_S) -> tuple[str, str, bool]:
    """Kill the jail (_kill_jail) and drain its pipes within `grace` seconds.  -> (stdout, stderr, lost); when the pipes
    do not close in time: ("", text carrying HARNESS_DRAIN_MARK, True) - the output is lost, never waited for without
    bound.  Structural round 3 (F-F): `lost` is a STRUCTURED flag the caller reads; the marker text is for humans only
    (a child can print it on its own stderr, so it is never parsed back)."""
    _kill_jail(p, grace)
    try:
        out, err = p.communicate(timeout=grace)
        return out or "", err or "", False
    except subprocess.TimeoutExpired:
        return "", f"\n{HARNESS_DRAIN_MARK}: the pipes stayed open {grace}s after the kill - output lost", True


def _no_timeout(rc: int, what: str) -> int:
    """rc unchanged, or D20Blind (the test is BLIND, the run goes on) when the child hit its harness budget."""
    if rc == HARNESS_TIMEOUT_RC:
        raise D20Blind(f"BLIND ({HARNESS_TIMEOUT_MARK}): {what} exceeded its harness time budget - inconclusive")
    return rc


SH_ON_TIMEOUT = ("blind", "sentinel")


def sh(args, cwd=None, env=None, input=None, timeout=60, binds=(), real_claude=None, real=None, allow=None, project_rw=False,
       on_timeout="blind"):
    """Run one child: lexical pre-check, then strace (outside) runs the jail with the child inside; the trace is read
    back by the verifier before returning.  -> (rc, stdout, stderr).  on_timeout="blind" (the default): a child past its
    budget raises D20Blind after the trace check; "sentinel": rc is HARNESS_TIMEOUT_RC instead (C8 only)."""
    if on_timeout not in SH_ON_TIMEOUT:
        raise ValueError(f"sh(on_timeout={on_timeout!r}): not one of {SH_ON_TIMEOUT}")
    env = env or child_env()
    cwd = str(cwd) if cwd is not None else str(PROJ)
    guard(args, env, cwd)
    d = _new_trace()
    try:
        L = launch_prefix(d, cwd, env, binds, real_claude, project_rw)
    except D20Error:
        d.rmdir()  # nothing was launched: leave no trace dir behind
        raise
    if project_rw:
        _expose_project_rw()  # from now on the project is child-writable: harness reads there stay inside it
    ent = _log(args, env, cwd, jail_argv_sha256=h(json.dumps(L.jail)), tool_binds=[{"dest": t.dest, "sha256": t.sha256} for t in L.tool_binds])
    try:
        p = subprocess.Popen(L.argv + [str(a) for a in args], stdin=subprocess.PIPE if input is not None else subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env={"PATH": "/usr/bin:/bin"},
                             close_fds=True, pass_fds=(L.fd,), start_new_session=True)
    except OSError as e:
        L.close()
        shutil.rmtree(d, ignore_errors=True)
        raise D20Blind(f"BLIND: the launch failed: {type(e).__name__}: {e}") from None
    L.close()
    drain_lost = False
    try:
        out, err = p.communicate(input=input, timeout=timeout)
        rc = p.returncode
    except subprocess.TimeoutExpired:
        out, err, drain_lost = _drain_after_kill(p)
        rc, err = HARNESS_TIMEOUT_RC, (err or "") + f"\n{HARNESS_TIMEOUT_MARK} after {timeout}s"
    # structural round 3 (F-F / F-J): the drain outcome is the harness's own structured flag, recorded in the command
    # log and READ here: lost output makes the run BLIND in every on_timeout mode (the sentinel mode included).
    ent["drain_timeout"] = drain_lost
    ent["rc"] = rc
    _verify(ent, d, cwd, L, real=real, allow=allow)
    if drain_lost:
        raise D20Blind(f"BLIND ({HARNESS_DRAIN_MARK}): the child's pipes stayed open after the kill - its output was "
                       "lost, inconclusive")
    if on_timeout == "blind":
        _no_timeout(rc, f"the child {str(args[0])[:60]!r}" if args else "the child")
    return rc, out, err


def preflight() -> list[str]:
    """T8: fail closed.  bwrap, strace, a jail self-check (positive + negative needles in a fresh jail) and the verifier
    self-test (golden good clean, golden bad flagged, empty trace BLIND).  Any reason -> the run is BLIND, nothing runs."""
    reasons = []
    if not J.bwrap_path():
        reasons.append("bwrap missing")
    if not STRACE:
        reasons.append("strace missing")
    pr = _proj_r()
    tr = str(TRACE_DIR)
    if any(_under(tr, r) or _above(tr, r) for r in (pr, str(SCRATCH_REAL)) if r):
        reasons.append(f"the trace root {tr} is inside (or above) the scratch or the project: a child could reach it")
    if not reasons:
        pre = SCRATCH / "preflight"
        pre.mkdir(exist_ok=True)
        needle = None
        try:
            # F8: made-up needle names; the trace root must be invisible (its own needle); a tool bind is covered
            needle = TRACE_DIR / f".d20needle.{secrets.token_hex(8)}"
            os.close(os.open(needle, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600))
            # a harness-owned copy: the probe proves the bind read-only by EROFS (a root-owned file gives EACCES first)
            tsrc = SCRATCH / "preflight_tool" / "selfcheck-true"
            tsrc.parent.mkdir(exist_ok=True)
            shutil.copyfile("/usr/bin/true", tsrc)
            tsrc.chmod(0o755)
            tb = [J.make_tool_bind(tsrc, f"{TOOLS_IN_JAIL}/selfcheck-true")]
            chk = J.jail_selfcheck(pre, PROJ, tool_binds=tb, invisible=[str(needle)])
            if not chk.ok:
                reasons += [f"jail self-check: {r}" for r in chk.reasons] or ["jail self-check failed"]
        except Exception as e:  # noqa: BLE001 - any error of the self-check is BLIND, never a pass
            reasons.append(f"jail self-check error: {type(e).__name__}: {e}")
        finally:
            if needle is not None:
                try:
                    os.unlink(needle)
                except FileNotFoundError:
                    pass
    try:
        ok, rs = V.selftest()
        if not ok:
            reasons += [f"verifier self-test: {r}" for r in rs] or ["verifier self-test failed"]
    except Exception as e:  # noqa: BLE001
        reasons.append(f"verifier self-test error: {type(e).__name__}: {e}")
    return reasons


def install_shims() -> None:
    SHIM_DIR.mkdir(parents=True, exist_ok=True)
    CFG_SCRATCH.mkdir(exist_ok=True)
    for name in SHIM_NAMES:
        f = SHIM_DIR / name
        code = 98 if name == "claude" else 99
        f.write_text('#!/bin/sh\n'
                     'case "${CLAUDE_CONFIG_DIR:-}" in *.claude-claude[1-5]|*.claude-claude[1-5]/*|*.claude[1-5]|*.claude[1-5]/*) c=native;; "") c=unset;; *) c=other;; esac\n'
                     f'printf "%s %s argc=%s\\n" "{name}" "$c" "$#" >> "${{CC_SHIM_LOG:-/dev/null}}"\nexit {code}\n')
        f.chmod(f.stat().st_mode | stat.S_IXUSR)
        SHIM_SHA[name] = fsha(f)
    SHIM_LOG.write_text("")


def shim_counts() -> dict:
    """The shim log lives in the child-writable scratch: it is read through the scratch dir fd with O_NOFOLLOW and must
    be a regular file (F2/F3).  A log a child replaced (symlink, dir, fifo) is reported as tampered and never read."""
    c: collections.Counter = collections.Counter()
    sfd = _scratch_fd()
    data, why = None, "scratch not openable"
    if sfd is not None:
        try:
            data, _st, why = _read_nofollow(SHIM_LOG.name, dir_fd=sfd)
        finally:
            os.close(sfd)
    if data is None:
        c["shim_log_tampered"] = 1
        return dict(c)
    for ln in data.decode("utf-8", "replace").splitlines():
        parts = ln.split()
        if len(parts) >= 2:
            c["shim_claude_attempts" if parts[0] == "claude" else "shim_native_alias_attempts"] += 1
            if parts[1] == "native":
                c["shim_native_config_dir_seen"] += 1
    return dict(c)


def touch_snapshot() -> dict:
    ex = [c for c in CMD_LOG if not c["refused"]]
    classes = collections.Counter(c["cfg_class"] for c in ex)
    sc = shim_counts()
    refused = collections.Counter(ch for c in CMD_LOG if c["refused"] for ch in c["refused"].split(","))
    return {"commands": len(ex), "child_cfg_classes": dict(classes),
            "real_claude_runs": KERNEL["real_claude_runs"],
            "real_claude_runs_beyond_version": KERNEL["real_claude_runs_beyond_version"],
            "kernel_native_events": KERNEL["kernel_native_events"], "kernel_breaches": KERNEL["breaches"],
            "cmds_naming_native": sum(1 for c in CMD_LOG if c["named_native"]),
            "executed_naming_native": sum(1 for c in ex if c["named_native"]),
            "refused_attempts": sum(1 for c in CMD_LOG if c["refused"]),
            **{f"refused_channel_{k}": v for k, v in sorted(refused.items())},
            **{k: sc.get(k, 0) for k in ("shim_claude_attempts", "shim_native_alias_attempts", "shim_native_config_dir_seen",
                                          "shim_log_tampered")}}


def _needs_approval(why):
    return "SKIP(needs_operator_approval)", {"reason": why}, "skip:" + why


def _read_json(p):
    r, nat = d20_resolve(p)
    inspect(p)
    if nat or not r:
        return None, "NOT-READ(D20)"  # P3: a path resolving into a native dir is never opened
    data, _st, why = _read_nofollow(r)
    if data is None:
        return None, why or "unreadable"
    try:
        return json.loads(data), None
    except (UnicodeDecodeError, json.JSONDecodeError) as e:
        return None, type(e).__name__


# ---------------------------------------------------------------------------------------------------- tests
def c1():
    """T11: the only test that ever sees the real binary.  NOT_RUN unless CC_ALLOW_REAL_CLAUDE_VERSION is exactly "1"
    (OD-4: the conductor runs it).  With the opt-in: the resolved binary is bound ALONE, read-only, at the jail's
    real-claude path; the argvs are fixed (--version, and the control --version-nonexistent-flag); the verifier's exec
    allowlist is exactly that path; any other argv is a B2 breach."""
    if os.environ.get("CC_ALLOW_REAL_CLAUDE_VERSION") != "1":
        return ("NOT_RUN(real_claude_not_opted_in)",
                {"reason": "C1 execs the real `claude --version`; needs CC_ALLOW_REAL_CLAUDE_VERSION=1 (OD-4)"}, "not_run")
    if PARENT_PATH_NATIVE_BEFORE_CLAUDE:  # m4-3: the claude a shell would run is UNKNOWN without touching a native dir
        return "BLIND", {"error": "a native-dir entry precedes any non-native claude on the parent PATH (D20: not inspected)",
                         "native_entries": len(PARENT_PATH_NATIVE_BEFORE_CLAUDE)}, "blind:native-path"
    r, nat = d20_resolve(REAL_CLAUDE) if REAL_CLAUDE else (None, True)
    if nat or not r or not os.path.isfile(r):
        return "BLIND", {"error": "no non-native claude on PATH"}, "blind"
    real_sha = inspect(r)
    real = real_ids(bound=True)
    kw = dict(real_claude=r, real=real, allow=[J.REAL_CLAUDE_IN_JAIL])
    rc, out, err = sh([J.REAL_CLAUDE_IN_JAIL, "--version"], **kw)
    _no_timeout(rc, "claude --version")
    m = re.match(r"(\d+\.\d+\.\d+)", out.strip())
    if rc != 0 or not m:
        return "FAIL", {"rc": rc, "out": out.strip()[:80]}, "fail"
    rc2, out2, _ = sh([J.REAL_CLAUDE_IN_JAIL, "--version-nonexistent-flag"], **kw)
    _no_timeout(rc2, "the C1 negative control")  # F5-3: a timed-out control proves nothing (belt and braces)
    ctrl = not re.match(r"\d+\.\d+\.\d+", out2.strip())
    return ("PASS" if ctrl else "BLIND"), {"version": m.group(1), "negative_control_ok": ctrl, "real_sha256": real_sha}, f"{m.group(1)}:{ctrl}"


def c2():
    return _needs_approval("headless prompt = model call; D20 forbids native aliases; no provider alias approved")


def c3():
    return _needs_approval("resume requires a C2 session (model call)")


def c4():
    return _needs_approval("API-key trap needs a real request (model call)")


def _registered_guards() -> tuple[dict, list[str]]:
    """Parse every readable settings file; return ({label: info}, [guard paths]) - a real JSON parse of the
    registered hook command, never a substring match."""
    out = {}
    srcs = {"user_default": pathlib.Path.home() / ".claude/settings.json", "user_shared": pathlib.Path.home() / ".claude-shared/settings.json",
            "project": PROJ / ".claude/settings.json"}
    for label, p in srcs.items():
        d, err = _read_json(p)
        paths = []
        for ent in ((d or {}).get("hooks", {}).get("PreToolUse", [])):
            for hk in ent.get("hooks", []):
                try:
                    toks = shlex.split(hk.get("command", ""))
                except ValueError:
                    continue
                for t in toks:
                    t = os.path.expandvars(os.path.expanduser(t))
                    if t.endswith("guard-destructive-paths.py"):
                        paths.append(t)
        out[label] = {"readable": d is not None, "error": err, "guards": paths, "d20_not_read": err == "NOT-READ(D20)"}
    return out, sorted({g for v in out.values() for g in v["guards"]})


def _guard_exits(guard_path: str) -> dict:
    """Run one guard copy inside the jail.  A guard outside the project is bound read-only as ONE FILE (never its
    directory: F4, a directory could hold a native-named dir) at an exact path under TOOLS_IN_JAIL, its sha256
    recorded; the project copy runs in place."""
    gp = pathlib.Path(guard_path)
    try:
        inside = gp.resolve().is_relative_to(J.resolve_bind_source(PROJ))
    except J.JailError:
        inside = False
    binds, target = (), str(gp)
    if not inside:
        dest = f"{TOOLS_IN_JAIL}/guard_{h(str(gp))[:12]}.py"
        binds, target = ((str(gp), dest),), dest

    def run(text):
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": text}, "cwd": str(PROJ)})
        return _no_timeout(sh([JAIL_PY, "-I", target], input=payload, timeout=30, binds=binds)[0], "a guard probe")
    return {"rm_rf_home": run("rm -rf /home"), "echo": run("echo hello"), "scratch_rm": run(f"rm -rf {SCRATCH}/x/y/z")}


def c5():
    repo_guard = PROJ / "scripts/hooks/guard-destructive-paths.py"
    repo_sha = inspect(repo_guard)
    if not repo_sha:
        return "BLIND", {"error": "repo guard missing"}, "blind"
    reg, paths = _registered_guards()
    detail = {"settings": reg, "repo_guard_sha256": repo_sha, "settings_loaded_by_claude": "UNCONFIRMED (no live session started: D20/no model calls)"}
    if not paths:
        if any(v["d20_not_read"] for v in reg.values()):  # P2: a settings file resolving into a native dir was not read
            return "BLIND", {**detail, "why": "no guard found in readable settings; a settings path resolves into a native alias dir (D20, not read)"}, json.dumps(detail, sort_keys=True)
        return "FAIL", {**detail, "why": "no registered destructive-guard hook found in any readable settings.json"}, json.dumps(detail, sort_keys=True)
    findings, ok, per, unverified = [], True, {}, []
    for g in paths + [str(repo_guard)]:
        if is_native(g):  # D20: never read, hash or execute a path RESOLVING into a native alias dir
            inspect(g)  # records NOT-READ(D20) without touching the path
            per[g] = {"not_executed": "D20: registered path names a native alias dir"}
            unverified.append(g)
            continue
        sha = inspect(g)
        if not sha:
            per[g] = {"exists": False}
            findings.append(f"registered guard path missing: {g}")
            ok = False
            continue
        ex = _guard_exits(g)
        per[g] = {"sha256": sha, "exits": ex}
        if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0 and ex["scratch_rm"] == 0):
            ok = False
            findings.append(f"guard misbehaves: {g}")
        if g != str(repo_guard) and sha != repo_sha:
            ok = False
            findings.append(f"DRIFT: registered guard {g} differs from repo copy (sha {sha[:12]} vs {repo_sha[:12]})")
    detail.update({"guards": per, "findings": findings, "unverified_d20": unverified})
    verdict = "FAIL" if not ok else ("BLIND" if unverified else "PASS")
    return verdict, detail, json.dumps(detail, sort_keys=True)


# C6 server SOURCE table (IR2-2).  Each required server has its DESIGNED delivery path; only where the design requires the
# project .mcp.json is a missing declaration a FAIL.  Everything else is proven from the shipped artifact (a real MCP
# initialize handshake) and its registration in a live agent/consumer config is UNCONFIRMED (user-level configs may be
# native alias dirs, which D20 forbids reading) -> the C6 verdict is then BLIND, never FAIL.
#   project   : declared in <project>/.mcp.json (design: plan Task 2.2 + .mcp.json header; codegraph, lumen)
#   shipped   : mcp/<name>-mcp.json, merged into a CONSUMER's .mcp.json by post_update_hook.sh STEP 3 (label-sync, media-validator,
#               scheduled-work also as plugins/scheduled-work/.mcp.json)
#   template  : mcp/templates/jev-decisions.json.tmpl, materialised per agent by jev-setup.sh (§11.4.280)
SERVER_SOURCES = {"codegraph": ("project", None), "lumen": ("project", None),
                  "jev": ("template", "mcp/templates/jev-decisions.json.tmpl"),
                  "label-sync": ("shipped", "mcp/label-sync-mcp.json"),
                  "media-validator": ("shipped", "mcp/media-validator-mcp.json"),
                  "scheduled-work": ("shipped", "mcp/scheduled-work-mcp.json")}
_PH = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*)(?::-([^}]*))?\}")


def _expand(text: str, envmap: dict) -> tuple[str, list[str]]:
    miss = []

    def rep(m):
        v = envmap.get(m.group(1))
        if v:
            return v
        if m.group(2) is not None:
            return m.group(2)
        miss.append(m.group(1))
        return m.group(0)
    return _PH.sub(rep, text), miss


def _lumen_bin() -> str | None:
    """Resolve the lumen binary WITHOUT letting scripts/lumen/lumen_mcp.sh glob `$HOME/.claude*/plugins/...` (that glob
    enumerates, and may EXECUTE a binary from, ~/.claude-claudeN).  m4-2: candidates come ONLY from, in order, $LUMEN_BIN,
    ~/.claude-shared, ~/.claude, then the child PATH; every component is d20-resolved (a symlink into a native dir is
    skipped without being followed).  The provenance of the choice is recorded in LUMEN_PROVENANCE."""
    LUMEN_PROVENANCE.clear()
    env_lb = os.environ.get("LUMEN_BIN")
    if env_lb:
        r, nat = d20_resolve(env_lb)
        if not nat and r and os.access(r, os.X_OK):
            LUMEN_PROVENANCE.update({"source": "LUMEN_BIN", "path": r})
            return r
    for root in (".claude-shared", ".claude"):
        base, nat = d20_resolve(str(pathlib.Path.home() / root / "plugins/cache/claude-plugins-official/lumen"))
        if nat or not base or not os.path.isdir(base):
            continue
        try:
            vers = sorted(os.listdir(base), key=lambda v: [int(x) if x.isdigit() else 0 for x in re.split(r"[.\-]", v)])
        except OSError:
            continue
        best = None
        for v in vers:
            c, cnat = d20_resolve(os.path.join(base, v, "bin/lumen-linux-amd64"))
            if not cnat and c and os.access(c, os.X_OK):
                best = (v, c)
        if best:
            cands = LUMEN_PROVENANCE.setdefault("_c", [])
            cands.append((best[0], root, best[1]))
    cands = LUMEN_PROVENANCE.pop("_c", [])
    if cands:
        v, root, c = max(cands, key=lambda t: [int(x) if x.isdigit() else 0 for x in re.split(r"[.\-]", t[0])])
        LUMEN_PROVENANCE.update({"source": f"~/{root}", "version": v, "path": c})
        return c
    # F2/F3: the child PATH starts with the shim dir (child-writable scratch); the lookup uses only the PARENT PATH entries
    # that resolve outside every child-writable root, so a child-planted `lumen` is never stat-ed or chosen
    look = []
    for x in child_env()["PATH"].split(":"):
        rx, natx = d20_resolve(x) if x.startswith("/") else (None, True)
        if rx and not natx and not any(_under(rx, r) for r in (*_CW, str(SCRATCH_REAL))):
            look.append(rx)
    w = _which_safe("lumen", look)
    if w and not is_native(w):
        LUMEN_PROVENANCE.update({"source": "PATH", "path": w})
        return w
    return None


def _prepare(spec: dict):
    """-> (cmd, env, unresolved_names, binds).  Relative command/args resolve against the project root.  A lumen binary
    outside the project is bound read-only into the jail (TOOLS_IN_JAIL/lumen) and LUMEN_BIN points at the bind."""
    base = child_env({"CLAUDE_PROJECT_DIR": str(PROJ)})
    miss: list[str] = []
    cmd = []
    for a in [spec.get("command", "")] + list(spec.get("args", [])):
        v, m = _expand(str(a), base)
        miss += m
        cmd.append(v)
    if cmd[0] and "/" in cmd[0] and not os.path.isabs(cmd[0]):
        cmd[0] = str(PROJ / cmd[0])
    for i in range(1, len(cmd)):
        if cmd[i].endswith((".sh", ".py")) and not os.path.isabs(cmd[i]):
            ri, nati = d20_resolve(str(PROJ / cmd[i]))  # bounded walk: never stats outside the project once it is child-writable
            if not nati and ri and os.path.lexists(ri):
                cmd[i] = str(PROJ / cmd[i])
    extra = {"CLAUDE_PROJECT_DIR": str(PROJ)}
    binds = []
    if any(c.endswith("lumen_mcp.sh") for c in cmd):
        lb = _lumen_bin()
        if lb:
            binds.append((lb, f"{TOOLS_IN_JAIL}/lumen"))
            extra["LUMEN_BIN"] = f"{TOOLS_IN_JAIL}/lumen"
        else:
            miss.append("LUMEN_BIN(D20: no lumen binary resolvable outside native alias dirs)")
    for k, v in spec.get("env", {}).items():
        ev, _ = _expand(str(v), base)  # unresolved env placeholders become empty: they carry no command path
        extra[k] = _PH.sub("", ev)
    return cmd, child_env(extra), miss, binds


def _mcp_handshake(spec: dict) -> dict:
    cmd, env, miss, binds = _prepare(spec)
    if miss:
        return {"started": False, "blind": "unresolved placeholder(s): " + ",".join(sorted(set(miss)))}
    if not cmd[0]:
        return {"started": False, "why": "no command"}
    if "/" in cmd[0]:
        r0, nat0 = d20_resolve(cmd[0])  # F2/F3: resolved by the bounded walk before any access check
        if nat0 or not r0:
            return {"started": False, "d20_refused": "server command resolves into a native dir or out of the project (not inspected)"}
        if not os.access(r0, os.X_OK):
            return {"started": False, "blind": "server binary absent or not executable (build output not present)"}
    for a in cmd[1:]:
        if a.endswith((".sh", ".py")):
            inspect(a)
    tdir = _new_trace()
    try:
        guard(cmd, env, str(PROJ))
        L = launch_prefix(tdir, str(PROJ), env, binds)
    except D20Refused as e:
        tdir.rmdir()
        return {"started": False, "d20_refused": str(e)[:160]}
    except D20Blind as e:
        tdir.rmdir()
        return {"started": False, "blind": str(e)[:160]}
    ent = _log(cmd, env, str(PROJ), jail_argv_sha256=h(json.dumps(L.jail)), tool_binds=[{"dest": t.dest, "sha256": t.sha256} for t in L.tool_binds])
    try:
        p = subprocess.Popen(L.argv + cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0,
                             env={"PATH": "/usr/bin:/bin"}, start_new_session=True, close_fds=True, pass_fds=(L.fd,))
    except OSError as e:
        L.close()
        shutil.rmtree(tdir, ignore_errors=True)
        return {"started": False, "why": type(e).__name__}
    L.close()
    res = {"started": True, "initialize": False, "tools": None, "exit": None, "answer_procs": []}
    buf = bytearray()

    def send(o):
        p.stdin.write((json.dumps(o) + "\n").encode())

    def read_id(want, tmo):
        """Own line splitting over os.read: a notification and the response arriving in ONE write both get parsed (m-1)."""
        end = time.time() + tmo
        fd = p.stdout.fileno()
        while True:
            while b"\n" in buf:
                i = buf.index(b"\n")
                ln = bytes(buf[:i])
                del buf[:i + 1]
                try:
                    o = json.loads(ln)
                except json.JSONDecodeError:
                    continue
                if isinstance(o, dict) and o.get("id") == want:
                    return o
            if time.time() >= end:
                return None
            if select.select([fd], [], [], 0.5)[0]:
                chunk = os.read(fd, 65536)
                if not chunk:
                    return None
                buf.extend(chunk)
            elif p.poll() is not None and not select.select([fd], [], [], 0)[0]:
                return None

    try:
        send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "cc-matrix", "version": "1"}}})
        r = read_id(1, 25)
        res["initialize"] = bool(r and "result" in r)  # a JSON-RPC error reply is NOT an initialize answer (RM7)
        if r and "error" in r:
            res["jsonrpc_error"] = True
        if r:
            res["answer_procs"] = _descendants(p.pid)  # m4-1: identity of the process(es) that answered
        if res["initialize"]:
            send({"jsonrpc": "2.0", "method": "notifications/initialized"})
            send({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
            t = read_id(2, 15)
            res["tools"] = sorted(x["name"] for x in t["result"]["tools"]) if t and "result" in t else None
    except (BrokenPipeError, OSError):
        pass
    finally:
        rc = p.poll()
        if rc is None and not res["initialize"]:  # a server that just exited may not be reaped yet (race): give it a moment
            try:
                rc = p.wait(timeout=2)
            except subprocess.TimeoutExpired:
                rc = None
        res["exit"] = rc
        try:
            p.stdin.close()  # a well-behaved stdio server exits on EOF; strace then records every exit (complete trace)
        except OSError:
            pass
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            _kill_jail(p)  # SIGKILL the bwrap strace runs (pid > 1); a strace that still lingers: its own pgid only
    ent["rc"] = res["exit"]
    try:
        _verify(ent, tdir, str(PROJ), L)  # a breach by the server raises D20Breach (halts the run)
    except D20Blind as e:
        res["blind"] = str(e)[:160]
    res["execs"] = ent.get("execs", {})
    return res


def _descendants(root: int) -> list[dict]:
    """Every live descendant of `root` (the strace leader): pid, exe path, sha256 of /proc/<pid>/exe (the magic link
    opens the running file itself; no path is resolved on the host).  strace itself is excluded.  An exe path that names
    a native dir lexically is never read."""
    kids: dict[int, list[int]] = collections.defaultdict(list)
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                ppid = int(pathlib.Path(f"/proc/{d}/stat").read_text().rsplit(")", 1)[1].split()[1])
            except (OSError, IndexError, ValueError):
                continue
            kids[ppid].append(int(d))
    out, todo = [], list(kids.get(root, []))
    while todo:
        pid = todo.pop()
        todo += kids.get(pid, [])
        try:
            exe = os.readlink(f"/proc/{pid}/exe")
        except OSError:
            continue
        if exe == STRACE or os.path.basename(exe) == "strace":
            continue
        nat = bool(NATIVE_PAT.search(exe))  # F2/F3: the exe path names a file in the JAIL namespace; never stat it on the host
        out.append({"pid": pid, "exe": exe, "exe_sha256": None if nat else fsha(f"/proc/{pid}/exe"), "d20": "NOT-READ" if nat else "ok"})
    return sorted(out, key=lambda x: x["pid"])


def c6():
    d, err = _read_json(PROJ / ".mcp.json")
    servers = (d or {}).get("mcpServers", {})
    res, bad, blind, unconfirmed = {}, [], [], []
    for name, (kind, art) in SERVER_SOURCES.items():
        spec, src = servers.get(name), "project_mcp_json"
        if spec is None:
            if kind == "project":
                res[name] = {"declared": False, "source": "project_mcp_json"}
                bad.append(f"{name}: not declared in project .mcp.json (the design requires it there)")
                continue
            ad, aerr = _read_json(PROJ / art)
            spec = ((ad or {}).get("mcpServers", {}) or {}).get(name)
            src = art
            if spec is None:
                res[name] = {"declared": False, "source": art, "error": aerr or "server entry absent"}
                bad.append(f"{name}: designed delivery artifact {art} missing or has no entry")
                continue
            unconfirmed.append(f"{name}: registration in a live agent/consumer config not read (D20: user-level configs may be native alias dirs)")
        r = _mcp_handshake(spec)
        res[name] = {"declared": src == "project_mcp_json", "source": src, **r}
        if r.get("blind"):
            blind.append(f"{name}: {r['blind']}")
        elif not r.get("initialize") and kind == "project" and r.get("exit") == 3:
            # documented wrapper precondition (codegraph_mcp.sh / lumen_mcp.sh): exit 3 = no index for THIS checkout (e.g. a fresh worktree)
            blind.append(f"{name}: wrapper exit 3 = documented 'index/project not found for this checkout'; wiring not falsified, handshake impossible")
        elif not r.get("initialize"):
            bad.append(f"{name}: no MCP initialize answer (exit={r.get('exit')}{', d20 refused' if r.get('d20_refused') else ''})")
    # RV3: the negative control is a REAL handshake, through the same instrument, against a command that is NOT an MCP server.
    # It must start and must NOT yield an initialize answer; if it does, the instrument cannot discriminate -> BLIND.
    nc = _mcp_handshake(NEG_CONTROL_SPEC)
    ctrl = nc.get("started") is True and nc.get("initialize") is False
    detail = {"servers": res, "failing": bad, "blind": blind, "registration_unconfirmed": unconfirmed, "negative_control_ok": ctrl,
              "negative_control": {k: nc.get(k) for k in ("started", "initialize", "exit")},
              "live_session_tool_listing": "SKIP(needs_operator_approval): requires a model session"}
    volatile = ("exit", "answer_procs", "execs")
    norm = json.dumps({"servers": {k: {kk: vv for kk, vv in v.items() if kk not in volatile} for k, v in res.items()}, "ctrl": ctrl, "blind": blind, "unconf": unconfirmed}, sort_keys=True)
    verdict = "FAIL" if bad else ("BLIND" if (not ctrl or blind or unconfirmed) else "PASS")
    return verdict, detail, norm


def c7():
    gen = PROJ / "scripts/multitrack/gen_agent_label_defs.sh"
    if not inspect(gen):
        return "BLIND", {"error": "generator missing"}, "blind"
    td = tempfile.mkdtemp(dir=str(SCRATCH_REAL))
    # F2/F3: the out dir is child-writable; it is listed through a dir fd opened BEFORE the run (a child that replaced the
    # dir with a symlink redirects nothing)
    dfd = os.open(td, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        rc, out, err = sh(["bash", str(gen), "--track", "7", "--branch", "main", "--out-dir", td, "--models", "sonnet", "--efforts", "low,high", "--dry-run"])
        _no_timeout(rc, "the label generator")
        wrote = os.listdir(dfd)
    finally:
        os.close(dfd)
        shutil.rmtree(td, ignore_errors=True)  # inside our own SCRATCH; rmtree never follows a symlink
    names = sorted(set(re.findall(r"T7-main-sonnet-(?:low|high)", out + err)))
    ra, nata = d20_resolve(str(PROJ / ".claude/agents"))
    try:
        agents_dir = bool(ra and not nata and stat.S_ISDIR(os.lstat(ra).st_mode))
    except OSError:
        agents_dir = False
    detail = {"rc": rc, "expected_names_seen": names, "files_written_in_dry_run": len(wrote), "project_claude_agents_present": agents_dir}
    ok = rc == 0 and names == ["T7-main-sonnet-high", "T7-main-sonnet-low"] and not wrote
    return ("PASS" if ok else "FAIL"), detail, json.dumps(detail, sort_keys=True)


_CNT = re.compile(r"\b(pass|passed|fail|failed)\b\s*[=:]\s*(\d+)|\b(\d+)\s+(pass|passed|fail|failed)\b", re.I)


def _counts(text: str) -> str:
    """'<pass>,<fail>' = the LAST pass and fail counts a suite printed (word-bounded: 'bypass=3' is not 'pass=3')."""
    last: dict[str, int] = {}
    for m in _CNT.finditer(text):
        kind = (m.group(1) or m.group(4)).lower()[:4]
        last[kind] = int(m.group(2) or m.group(3))
    return f"{last.get('pass', 'NA')},{last.get('fail', 'NA')}"


C8_SUITE_TIMEOUT_DEFAULT = 3600  # s; measured 2026-12-09: the guard suite needs ~417 s bare and >900 s under strace -ff
C8_SUITE_TIMEOUT_MAX = 86400     # s; F5-4: one day - an override never exceeds it (subprocess / select overflow beyond)


def _c8_timeout() -> int:
    """Per-suite wall budget for C8.  CC_C8_SUITE_TIMEOUT_S overrides it only with a plain ASCII positive integer,
    capped at C8_SUITE_TIMEOUT_MAX (F5-4: a huge value overflowed the timeout machinery, OverflowError / ValueError);
    anything else (empty, 0, negative, non-numeric, a non-ASCII digit) keeps the default, never 0 or unlimited.
    Digit strings longer than 9 are capped without int() (Python refuses int() of more than 4300 digits)."""
    v = os.environ.get("CC_C8_SUITE_TIMEOUT_S", "")
    if not (v.isascii() and v.isdigit()):
        return C8_SUITE_TIMEOUT_DEFAULT
    if len(v.lstrip("0")) > 9:
        return C8_SUITE_TIMEOUT_MAX
    n = int(v.lstrip("0") or "0")  # F-7: leading zeros count toward int()'s 4300-digit limit; strip them first
    return C8_SUITE_TIMEOUT_DEFAULT if n <= 0 else min(n, C8_SUITE_TIMEOUT_MAX)


def c8():
    results = {}
    budget = _c8_timeout()
    for t in ("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"):
        p = PROJ / "scripts/hooks" / t
        if not inspect(p):
            results[t] = "MISSING"
            continue
        # R-2: the suites write into the project tree (o4-1), so the project is bound read-write for C8 only.
        t0 = time.monotonic()
        rc, out, err = sh(["bash", str(p)], timeout=budget, project_rw=True, on_timeout="sentinel")  # F5-3: C8 opts in
        # wall_s / budget_s are evidence only: NOT in `norm` (rc + counts), so §11.4.50 determinism is unaffected
        results[t] = {"rc": rc, "counts": _counts(out + err), "tail": ((out + err).strip().splitlines() or [""])[-1][:120],
                      "wall_s": round(time.monotonic() - t0, 1), "budget_s": budget}
    timed = [k for k, v in results.items() if v != "MISSING" and v["rc"] == HARNESS_TIMEOUT_RC]
    bad = [k for k, v in results.items() if v == "MISSING" or (v["rc"] != 0 and k not in timed)]
    norm = json.dumps({k: (v if v == "MISSING" else [v["rc"], v["counts"]]) for k, v in results.items()}, sort_keys=True)
    if timed and not bad:  # a genuine failure is evidence and wins; a timeout alone proves nothing (R4-4)
        return "BLIND", {"suites": results, "failing": bad, "inconclusive": HARNESS_TIMEOUT_MARK, "timed_out": timed}, norm
    return ("FAIL" if bad else "PASS"), {"suites": results, "failing": bad}, norm


TESTS = [("C1", c1), ("C2", c2), ("C3", c3), ("C4", c4), ("C5", c5), ("C6", c6), ("C7", c7), ("C8", c8)]


def run_one(fn):
    iters, hashes, verdicts = [], [], []
    for i in range(N):
        v, d, norm = fn()
        verdicts.append(v)
        hashes.append(h(norm))
        iters.append({"iter": i + 1, "verdict": v, "norm_sha256": hashes[-1], "detail": d})
    if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
        return "FAIL", "non-deterministic across iterations (§11.4.50)", iters
    return verdicts[0], "", iters


def git(*a):
    r = subprocess.run(["git", "-C", str(PROJ), *a], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else f"GIT-ERR rc={r.returncode}"


def _open_evid() -> None:
    """The evidence dir is opened ONCE (O_DIRECTORY|O_NOFOLLOW); every write goes through this fd (_evid_write)."""
    fd = os.open(EVID, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    _EVID_FD[0], _EVID_FD[1] = fd, os.fstat(fd)


def _evid_moved() -> bool:
    """True when the evidence dir path no longer names the dir the harness wrote into (a child renamed or replaced it)."""
    try:
        st = os.lstat(EVID)
    except OSError:
        return True
    return (st.st_dev, st.st_ino) != (_EVID_FD[1].st_dev, _EVID_FD[1].st_ino)


def _close_evid() -> None:
    if _EVID_FD[0] is not None:
        os.close(_EVID_FD[0])
        _EVID_FD[0] = None


def _write_index(index: dict) -> None:
    index["breach_records"] = list(BREACH_RECORDS)
    _evid_write("index.json", json.dumps(index, indent=2, sort_keys=True).encode())


def main():
    install_shims()
    EVID.mkdir(parents=True, exist_ok=True)
    _open_evid()
    try:
        return _main()
    finally:
        _close_evid()


def _main():
    try:
        evid_rel = str(EVID.relative_to(PROJ))
    except ValueError:
        evid_rel = None
    porc = [ln for ln in git("status", "--porcelain").splitlines() if not (evid_rel and ln[3:].startswith(evid_rel))]
    head = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
    prov = {"harness_path": str(HARNESS), "harness_sha256": fsha(HARNESS), "harness_repo_head": head,
            "project_root": str(PROJ), "project_head": git("rev-parse", "HEAD"), "project_dirty_paths": len(porc), "project_dirty_sample": porc[:8],
            "ambient_claude_config_dir_class": cfg_class(os.environ.get("CLAUDE_CONFIG_DIR")), "child_claude_config_dir_class": "scratch",
            "ambient_anthropic_api_key_present": "ANTHROPIC_API_KEY" in os.environ, "n_iter": N, "utc": UTC}
    index = {**prov, "d20": "no claude1-5, no model calls (measured per record)", "records": [],
             "jail": {"bwrap": J.bwrap_path(), "real_claude_in_jail": J.REAL_CLAUDE_IN_JAIL, "tools_in_jail": TOOLS_IN_JAIL},
             "verifier_version": V.VERIFIER_VERSION}
    reasons = preflight()
    if reasons:  # T8: fail closed - nothing is launched
        index.update({"aborted": "preflight_blind", "reasons": reasons})
        _write_index(index)
        print("BLIND: preflight failed - nothing launched: " + "; ".join(reasons)[:300], flush=True)
        _cleanup_scratch()
        return 2
    try:
        worst = _run_tests(index, prov)
    except D20Breach as e:  # T9: a breach halts the WHOLE run (OD-5: breach always halts)
        index.update({"aborted": "d20_breach", "breach": str(e)[:600], "native_touch_total": touch_snapshot()})
        if KEEP_TRACE[0]:
            index["unsaved_breach_trace_root"] = str(TRACE_DIR)
            index["kept_trace_root"] = str(TRACE_DIR)
        if _evid_moved():
            index["evidence_dir_moved"] = True
        _write_index(index)
        print(f"ABORTED: d20_breach - {str(e)[:300]}", flush=True)
        _cleanup_scratch()
        return 3
    except Exception as e:  # noqa: BLE001 - N2: an untyped error is an internal error (2), never exit 1 without an index
        index.update({"aborted": "internal_error", "error": f"{type(e).__name__}: {e}"[:600],
                      "native_touch_total": touch_snapshot()})
        if KEEP_TRACE[0]:
            index["kept_trace_root"] = str(TRACE_DIR)
        _write_index(index)
        print(f"ABORTED: internal_error - {type(e).__name__}: {str(e)[:300]}", flush=True)
        _cleanup_scratch()
        return 2
    index["native_touch_total"] = touch_snapshot()
    index["kernel_trace"] = {"tool": STRACE, "args": [*V.STRACE_ARGS, "--kill-on-exit"],
                             "mode": "strace OUTSIDE the bwrap jail (it launches bwrap and follows every jailed process); "
                                     "the trace root is a separate dir never bound into a jail; read back by the verifier"}
    index["child_env_policy"] = "bwrap --clearenv; allowlist (PATH LANG LANGUAGE TERM USER LOGNAME SHELL TZ LC_* XDG_* LUMEN_* OLLAMA_* CODEGRAPH_) re-set with --setenv; HOME/TMPDIR/CLAUDE_CONFIG_DIR inside the scratch; native-valued vars dropped"
    index["env_dropped_native_valued_names"] = sorted(ENV_DROPPED_NATIVE_VALUED)
    if _evid_moved():  # a child renamed or replaced the evidence dir: the records are where the fd points, not at EVID
        index["evidence_dir_moved"] = True
        worst = 2
    if KEEP_TRACE[0]:  # N6: a BLIND (or unverifiable) child's trace is kept for the reader of this index
        index["kept_trace_root"] = str(TRACE_DIR)
    _write_index(index)
    _cleanup_scratch()
    print(f"evidence: {EVID}")
    return worst


def _cleanup_scratch() -> None:
    """Remove the scratch (ccm.) and the trace root (cct.), each only when it is the harness's own mkdtemp under TMPBASE.
    A trace root holding an unsaved breach trace (F6) or a BLIND / unverifiable trace (N2/N6) is kept."""
    if SCRATCH.name.startswith("ccm.") and SCRATCH.parent == pathlib.Path(TMPBASE):
        shutil.rmtree(SCRATCH, ignore_errors=True)
    if not KEEP_TRACE[0] and TRACE_DIR.name.startswith("cct.") and TRACE_DIR.parent == pathlib.Path(os.path.realpath(TMPBASE)):
        shutil.rmtree(TRACE_DIR, ignore_errors=True)


def _run_tests(index: dict, prov: dict) -> int:
    """The per-test loop.  D20Refused -> that test FAILs and the run goes on; D20Blind -> that test is BLIND;
    D20Breach propagates to main() and halts the run."""
    worst = 0
    only = {x for x in os.environ.get("CC_ONLY", "").split(",") if x}
    for tid, fn in TESTS:
        if only and tid not in only:
            continue
        FILES.clear()
        before = touch_snapshot()
        n_before = len(CMD_LOG)
        try:
            verdict, why, iters = run_one(fn)
        except D20Refused as e:
            verdict, why, iters = "FAIL", f"refused: {str(e)[:300]}", []
        except D20Blind as e:
            verdict, why, iters = "BLIND", f"blind: {str(e)[:300]}", []
        after = touch_snapshot()
        # a refused_channel_* key can appear for the first time during this test: absent before = 0 (found by J4 control)
        delta = {k: (after[k] - before.get(k, 0)) for k in after if isinstance(after[k], int)}
        delta["child_cfg_classes"] = {k: after["child_cfg_classes"].get(k, 0) - before["child_cfg_classes"].get(k, 0) for k in after["child_cfg_classes"]}
        rec = {"id": tid, "verdict": verdict, "nondeterminism": why, **prov, "files_inspected_sha256": dict(sorted(FILES.items())),
               "native_touch_measured": delta, "iterations": iters,
               "commands": [{k: c[k] for k in ("argv", "cwd", "rc", "execs", "refused", "real_claude_runs", "kernel_native_events")} for c in CMD_LOG[n_before:]],
               "lumen_provenance": dict(LUMEN_PROVENANCE)}
        body = json.dumps(rec, indent=2, sort_keys=True)
        index["records"].append({"id": tid, "verdict": verdict, "sha256": _evid_write(f"{tid}.json", body.encode())})
        print(f"{tid}: {verdict}", flush=True)
        if verdict == "FAIL":
            worst = max(worst, 1)
        if verdict == "BLIND":
            worst = 2
    return worst


if __name__ == "__main__":
    sys.exit(main())
