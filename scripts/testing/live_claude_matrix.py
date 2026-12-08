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
  3. The KERNEL verifier (d20_verifier.py): strace runs INSIDE the jail on every child (execve + execveat + file
     syscalls); the verifier judges the trace (rules B1-B6).  A breach (native path reached, a real-claude identity
     executed beyond the allowed argv, a claude1..5 exec) raises D20Breach and HALTS the whole run (exit 3); a trace it
     cannot read is BLIND.  No strace: nothing runs (BLIND).  A failed access to a native path is counted as a probe,
     not a breach (it never reached anything).

Honest boundary: the jail has no --unshare-net (OD-7 open; the network is not part of the D20 surface but is not
isolated); the verifier sees syscalls that carry a path, not reads through an fd inherited from outside the jail; C8
runs with the project read-write (it regenerates files); a tool outside the project that needs files under HOME is not
reachable inside the jail (residual R-1).  docs/qa/claude_live/live3 was produced by an older harness and is STALE;
no newer live evidence exists (the real-run leg is BLOCKED on operator decisions OD-1..OD-8).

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
import collections, datetime, hashlib, json, os, pathlib, re, select, shlex, shutil, signal, stat, subprocess, sys, tempfile, time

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
ALLOWED_REAL_CLAUDE_ARGV = ({"--version"}, {"--version-nonexistent-flag"})


def _d20_walk(p: str) -> tuple[str | None, bool]:
    queue = p.split("/")
    cur, hops = "/", 0
    while queue:
        c = queue.pop(0)
        if c in ("", "."):
            continue
        if c == "..":
            cur = os.path.dirname(cur) or "/"
            continue
        nxt = os.path.join(cur, c)
        if NATIVE_PAT.search(nxt):
            return os.path.join(nxt, *queue), True
        try:
            st = os.lstat(nxt)  # never applied to a native-named path (checked above)
        except OSError:
            rest = os.path.join(nxt, *queue)
            return rest, bool(NATIVE_PAT.search(rest))
        if stat.S_ISLNK(st.st_mode):
            hops += 1
            if hops > 40:
                return None, True  # symlink loop: fail closed
            try:
                tgt = os.readlink(nxt)
            except OSError:
                return None, True
            if NATIVE_PAT.search(tgt):
                return tgt, True
            if tgt.startswith("/"):
                cur = "/"
            queue = tgt.split("/") + queue
        else:
            cur = nxt
    return cur, False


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
    A native entry ahead of the first hit makes the claude a shell would run UNKNOWN (C1 then reports BLIND)."""
    pre = []
    for d in os.environ.get("PATH", "").split(":"):
        if not d:
            continue
        r, nat = d20_resolve(d)
        if nat or not r:
            pre.append(d)
            continue
        c = os.path.join(r, "claude")
        if os.path.isfile(c) and os.access(c, os.X_OK):
            return c, pre
    return None, pre


REAL_CLAUDE, PARENT_PATH_NATIVE_BEFORE_CLAUDE = _parent_path_scan()  # resolved BEFORE the shim dir is put on PATH
STRACE = shutil.which("strace", path=":".join(d for d in os.environ.get("PATH", "").split(":") if d and not is_native(d)))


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
SHIM_DIR = SCRATCH / "shim"
SHIM_LOG = SCRATCH / "shim.log"
CFG_SCRATCH = SCRATCH / "cfg"
TRACE_DIR = SCRATCH / "trace"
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
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return None


def inspect(p) -> str | None:
    """Record sha256 of every file a verdict depends on.  Never reads a path that RESOLVES into a native alias dir (D20)."""
    r, nat = d20_resolve(p)
    if nat or not r:
        FILES[str(p)] = "NOT-READ(D20)"
        return None
    d = fsha(r)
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


def path_channel(cmd: list[str], env: dict, cwd: str | None = None) -> list[str]:
    """`path` channel (RV1/RV6): the child PATH's FIRST entry is exactly the harness shim dir, and every claude/claudeN shim
    file there is still the file the harness wrote (sha256)."""
    path = env.get("PATH", "")
    first = path.split(":")[0] if path else ""
    if first != str(SHIM_DIR) or any(fsha(SHIM_DIR / n) != SHIM_SHA.get(n) or shutil.which(n, path=path) != str(SHIM_DIR / n) for n in SHIM_NAMES):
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
    ch = native_channels(cmd, env) + resolved_channels(cmd, eff, cwd)
    if not ch:  # path_channel looks names up on the PATH: only after every PATH entry is known non-native
        ch = path_channel(cmd, eff, cwd)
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
_REAL_IDS: list = []


def real_ids(bound_host: str | None = None) -> "V.RealIds":
    """Identities of the real `claude` for the verifier: its path(s) and the sha256 + size of the resolved binary and of
    every regular file in its `versions` dir (RV5-4: a byte-identical copy of a versioned sibling, run under another name,
    is still the real binary -> B2).  Computed once per run; native-resolving candidates are never read.  `bound_host`
    (C1 only) adds the jail path and marks the binary bound (B5 then covers indirect execs)."""
    if not _REAL_IDS:
        paths, shas, sizes = set(), set(), set()
        r, nat = d20_resolve(REAL_CLAUDE) if REAL_CLAUDE else (None, True)
        cands = []
        if r and not nat:
            cands.append(r)
            if os.path.basename(os.path.dirname(r)) == "versions":
                try:
                    cands += [os.path.join(os.path.dirname(r), n) for n in sorted(os.listdir(os.path.dirname(r)))]
                except OSError:
                    pass
        for c in dict.fromkeys(cands):
            cr, cnat = d20_resolve(c)
            if cnat or not cr or not os.path.isfile(cr):
                continue
            d = fsha(cr)
            if d:
                paths.add(cr)
                shas.add(d)
                sizes.add(os.path.getsize(cr))
        _REAL_IDS.append((paths, shas, sizes))
    paths, shas, sizes = _REAL_IDS[0]
    if bound_host:
        return V.RealIds(paths=paths | {J.REAL_CLAUDE_IN_JAIL}, sha256s=set(shas), sizes=set(sizes),
                         allowed_argv=ALLOWED_REAL_CLAUDE_ARGV, bound=True)
    return V.RealIds(paths=set(paths), sha256s=set(shas), sizes=set(sizes), allowed_argv=ALLOWED_REAL_CLAUDE_ARGV)


def exec_allow() -> list[str]:
    """Exec-allowed prefixes for every jailed child except C1: the system dirs bound read-only, the project, the harness
    scratch (shims, temp files) and the tool-bind dir.  The real binary is never inside any of them (not mounted)."""
    return ["/usr", "/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32", str(J.resolve_bind_source(PROJ)),
            str(SCRATCH_REAL), TOOLS_IN_JAIL]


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


def launch_prefix(tdir: pathlib.Path, cwd: str, env: dict, binds=(), real_claude: str | None = None,
                  project_rw: bool = False) -> tuple[list[str], list]:
    """jail argv + strace argv.  A jail refusal is D20Refused; a builder that returns no jail is D20Blind (m5-4)."""
    try:
        tb = [J.make_tool_bind(pathlib.Path(s), d) for s, d in binds]
        jail = J.build_jail_argv(SCRATCH, PROJ, tool_binds=tb, real_claude=pathlib.Path(real_claude) if real_claude else None,
                                 env=_jail_env(env), project_rw=project_rw, chdir=pathlib.Path(cwd))
    except J.JailError as e:
        raise D20Refused(f"jail refused the launch: {e}") from None
    if not isinstance(jail, list) or len(jail) < 2 or jail[-1] != "--" or not str(jail[0]).endswith("bwrap"):
        raise D20Blind("BLIND: the jail builder returned no jail: nothing launched (m5-4)")
    if not STRACE:
        raise D20Blind("BLIND: kernel trace (strace) unavailable: nothing launched")
    return jail + [STRACE, *V.STRACE_ARGS, "-o", str(tdir / "t"), "--"], tb


def _verify(ent: dict, tdir: pathlib.Path, cwd: str, real=None, allow: list[str] | None = None) -> None:
    """Read the child's kernel trace back.  A breach raises D20Breach (halts the run); a blind trace raises D20Blind."""
    v = V.parse_trace(tdir, exec_allow=allow if allow is not None else exec_allow(), real=real or real_ids(),
                      start_cwd=str(J.resolve_bind_source(pathlib.Path(cwd))))
    shutil.rmtree(tdir, ignore_errors=True)  # tdir is TRACE_DIR/<seq> inside our own mkdtemp SCRATCH
    vj = json.loads(V.verdict_json(v))
    # m4-1: the sha256 of every binary a child exec'd (the verifier hashes only real-claude-sized files); a jail-only
    # path (/opt/...) has no host file and keeps "" (its tool-bind sha is recorded separately)
    execs = {k: (fsha(k) or "") if (k.startswith("/") and not is_native(k)) else "" for k in v.execs}
    ent.update({"execs": execs, "real_claude_runs": v.real_runs, "real_claude_runs_beyond_version": v.real_runs_beyond_version,
                "kernel_native_events": [b["detail"][:200] for b in vj["breaches"] if b["rule"] == "B3"],
                "native_probes_failed": v.native_probes, "verifier": vj, "verifier_version": v.version})
    KERNEL["real_claude_runs"] += v.real_runs
    KERNEL["real_claude_runs_beyond_version"] += v.real_runs_beyond_version
    KERNEL["kernel_native_events"] += len(ent["kernel_native_events"])
    if v.breaches:
        KERNEL["breaches"] += 1
        raise D20Breach("D20 BREACH measured by the kernel verifier: "
                        + "; ".join(f"{b.rule} {b.detail[:120]}" for b in v.breaches[:3]) + f" argv={ent['argv'][:4]}")
    if v.blind:
        raise D20Blind("kernel verifier BLIND: " + "; ".join(v.blind)[:200])


def sh(args, cwd=None, env=None, input=None, timeout=60, binds=(), real_claude=None, real=None, allow=None, project_rw=False):
    """Run one child: lexical pre-check, then the child INSIDE the jail under strace; the trace is read back by the
    verifier before returning.  -> (rc, stdout, stderr)."""
    env = env or child_env()
    cwd = str(cwd) if cwd is not None else str(PROJ)
    guard(args, env, cwd)
    d = _new_trace()
    try:
        prefix, tb = launch_prefix(d, cwd, env, binds, real_claude, project_rw)
    except D20Error:
        d.rmdir()  # nothing was launched: leave no trace dir behind
        raise
    ent = _log(args, env, cwd, jail_argv_sha256=h(json.dumps(prefix)), tool_binds=[{"dest": t.dest, "sha256": t.sha256} for t in tb])
    try:
        p = subprocess.run(prefix + [str(a) for a in args], capture_output=True, text=True, input=input, timeout=timeout,
                           env={"PATH": "/usr/bin:/bin"}, close_fds=True)
        rc, out, err = p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        rc, out, err = 124, (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or ""), "timeout"
    ent["rc"] = rc
    _verify(ent, d, cwd, real=real, allow=allow)
    return rc, out, err


def preflight() -> list[str]:
    """T8: fail closed.  bwrap, strace, a jail self-check (positive + negative needles in a fresh jail) and the verifier
    self-test (golden good clean, golden bad flagged, empty trace BLIND).  Any reason -> the run is BLIND, nothing runs."""
    reasons = []
    if not J.bwrap_path():
        reasons.append("bwrap missing")
    if not STRACE:
        reasons.append("strace missing")
    elif not STRACE.startswith(("/usr/", "/bin/")):
        reasons.append(f"strace outside the jail's read-only system dirs: {STRACE}")
    if not reasons:
        pre = SCRATCH / "preflight"
        pre.mkdir(exist_ok=True)
        try:
            chk = J.jail_selfcheck(pre, PROJ)
            if not chk.ok:
                reasons += [f"jail self-check: {r}" for r in chk.reasons] or ["jail self-check failed"]
        except Exception as e:  # noqa: BLE001 - any error of the self-check is BLIND, never a pass
            reasons.append(f"jail self-check error: {type(e).__name__}: {e}")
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
    TRACE_DIR.mkdir(exist_ok=True)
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
    c: collections.Counter = collections.Counter()
    for ln in SHIM_LOG.read_text().splitlines():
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
            **{k: sc.get(k, 0) for k in ("shim_claude_attempts", "shim_native_alias_attempts", "shim_native_config_dir_seen")}}


def _needs_approval(why):
    return "SKIP(needs_operator_approval)", {"reason": why}, "skip:" + why


def _read_json(p):
    r, nat = d20_resolve(p)
    inspect(p)
    if nat or not r:
        return None, "NOT-READ(D20)"  # P3: a path resolving into a native dir is never opened
    try:
        return json.loads(pathlib.Path(r).read_text()), None
    except (OSError, json.JSONDecodeError) as e:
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
    inspect(r)
    real = real_ids(bound_host=r)
    kw = dict(real_claude=r, real=real, allow=[J.REAL_CLAUDE_IN_JAIL])
    rc, out, err = sh([J.REAL_CLAUDE_IN_JAIL, "--version"], **kw)
    m = re.match(r"(\d+\.\d+\.\d+)", out.strip())
    if rc != 0 or not m:
        return "FAIL", {"rc": rc, "out": out.strip()[:80]}, "fail"
    rc2, out2, _ = sh([J.REAL_CLAUDE_IN_JAIL, "--version-nonexistent-flag"], **kw)
    ctrl = not re.match(r"\d+\.\d+\.\d+", out2.strip())
    return ("PASS" if ctrl else "BLIND"), {"version": m.group(1), "negative_control_ok": ctrl, "real_sha256": sorted(real.sha256s)}, f"{m.group(1)}:{ctrl}"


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
    """Run one guard copy inside the jail.  A guard outside the project is bound read-only (its resolved dir, sha
    recorded) under TOOLS_IN_JAIL; the project copy runs in place."""
    gp = pathlib.Path(guard_path)
    try:
        inside = gp.resolve().is_relative_to(J.resolve_bind_source(PROJ))
    except J.JailError:
        inside = False
    binds, target = (), str(gp)
    if not inside:
        dest = f"{TOOLS_IN_JAIL}/guard_{h(str(gp))[:12]}"
        binds, target = ((str(gp.resolve().parent), dest),), f"{dest}/{gp.name}"

    def run(text):
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": text}, "cwd": str(PROJ)})
        return sh([JAIL_PY, "-I", target], input=payload, timeout=30, binds=binds)[0]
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
    w = shutil.which("lumen", path=child_env()["PATH"])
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
        if cmd[i].endswith((".sh", ".py")) and not os.path.isabs(cmd[i]) and not is_native(cmd[i], str(PROJ)) and (PROJ / cmd[i]).exists():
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
    if "/" in cmd[0] and not os.access(cmd[0], os.X_OK):
        return {"started": False, "blind": "server binary absent or not executable (build output not present)"}
    for a in cmd[1:]:
        if a.endswith((".sh", ".py")):
            inspect(a)
    tdir = _new_trace()
    try:
        guard(cmd, env, str(PROJ))
        prefix, tb = launch_prefix(tdir, str(PROJ), env, binds)
    except D20Refused as e:
        tdir.rmdir()
        return {"started": False, "d20_refused": str(e)[:160]}
    except D20Blind as e:
        tdir.rmdir()
        return {"started": False, "blind": str(e)[:160]}
    ent = _log(cmd, env, str(PROJ), jail_argv_sha256=h(json.dumps(prefix)), tool_binds=[{"dest": t.dest, "sha256": t.sha256} for t in tb])
    try:
        p = subprocess.Popen(prefix + cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0,
                             env={"PATH": "/usr/bin:/bin"}, start_new_session=True, close_fds=True)
    except OSError as e:
        return {"started": False, "why": type(e).__name__}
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
        if p.poll() is None and p.pid > 1:  # §11.4.263: never signal pgid <= 1
            try:
                pg = os.getpgid(p.pid)
                if pg > 1 and pg == p.pid:
                    os.killpg(pg, signal.SIGTERM)
            except (ProcessLookupError, PermissionError):
                pass
        try:
            p.wait(timeout=10)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait(timeout=10)
    ent["rc"] = res["exit"]
    try:
        _verify(ent, tdir, str(PROJ))  # a breach by the server raises D20Breach (halts the run)
    except D20Blind as e:
        res["blind"] = str(e)[:160]
    res["execs"] = ent.get("execs", {})
    return res


def _descendants(root: int) -> list[dict]:
    """Every live descendant of `root` (the strace leader): pid, exe path, sha256 of /proc/<pid>/exe.  strace itself is
    excluded.  An exe resolving into a native dir is never read."""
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
        nat = is_native(exe)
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
    with tempfile.TemporaryDirectory(dir=str(SCRATCH)) as td:
        rc, out, err = sh(["bash", str(gen), "--track", "7", "--branch", "main", "--out-dir", td, "--models", "sonnet", "--efforts", "low,high", "--dry-run"])
        wrote = list(pathlib.Path(td).iterdir())
    names = sorted(set(re.findall(r"T7-main-sonnet-(?:low|high)", out + err)))
    detail = {"rc": rc, "expected_names_seen": names, "files_written_in_dry_run": len(wrote), "project_claude_agents_present": (PROJ / ".claude/agents").is_dir()}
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


def c8():
    results = {}
    for t in ("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"):
        p = PROJ / "scripts/hooks" / t
        if not inspect(p):
            results[t] = "MISSING"
            continue
        # R-2: the suites write into the project tree (o4-1), so the project is bound read-write for C8 only.
        rc, out, err = sh(["bash", str(p)], timeout=900, project_rw=True)
        results[t] = {"rc": rc, "counts": _counts(out + err), "tail": ((out + err).strip().splitlines() or [""])[-1][:120]}
    bad = [k for k, v in results.items() if v == "MISSING" or v["rc"] != 0]
    norm = json.dumps({k: (v if v == "MISSING" else [v["rc"], v["counts"]]) for k, v in results.items()}, sort_keys=True)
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


def main():
    install_shims()
    EVID.mkdir(parents=True, exist_ok=True)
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
        (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
        print("BLIND: preflight failed - nothing launched: " + "; ".join(reasons)[:300], flush=True)
        _cleanup_scratch()
        return 2
    try:
        worst = _run_tests(index, prov)
    except D20Breach as e:  # T9: a breach halts the WHOLE run (OD-5: breach always halts)
        index.update({"aborted": "d20_breach", "breach": str(e)[:600], "native_touch_total": touch_snapshot()})
        (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
        print(f"ABORTED: d20_breach - {str(e)[:300]}", flush=True)
        _cleanup_scratch()
        return 3
    index["native_touch_total"] = touch_snapshot()
    index["kernel_trace"] = {"tool": STRACE, "args": V.STRACE_ARGS, "mode": "strace inside the bwrap jail on every child; read back by the verifier"}
    index["child_env_policy"] = "bwrap --clearenv; allowlist (PATH LANG LANGUAGE TERM USER LOGNAME SHELL TZ LC_* XDG_* LUMEN_* OLLAMA_* CODEGRAPH_) re-set with --setenv; HOME/TMPDIR/CLAUDE_CONFIG_DIR inside the scratch; native-valued vars dropped"
    index["env_dropped_native_valued_names"] = sorted(ENV_DROPPED_NATIVE_VALUED)
    (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
    _cleanup_scratch()
    print(f"evidence: {EVID}")
    return worst


def _cleanup_scratch() -> None:
    if SCRATCH.name.startswith("ccm.") and SCRATCH.parent == pathlib.Path(TMPBASE):
        shutil.rmtree(SCRATCH, ignore_errors=True)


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
        (EVID / f"{tid}.json").write_text(body)
        index["records"].append({"id": tid, "verdict": verdict, "sha256": h(body)})
        print(f"{tid}: {verdict}", flush=True)
        if verdict == "FAIL":
            worst = max(worst, 1)
        if verdict == "BLIND":
            worst = 2
    return worst


if __name__ == "__main__":
    sys.exit(main())
