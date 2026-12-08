#!/usr/bin/env python3
"""live_claude_matrix.py - deterministic LIVE Claude Code wiring matrix C1-C8 (§11.4.50/§11.4.262/§11.4.289).

HARD RULE (operator decision D20, 2026-12-03): this harness NEVER uses or triggers the native aliases
claude1..claude5 (nor their config dirs) and NEVER spends a model call.  C2/C3/C4 (and the live-session half of
C6) are SKIP(needs_operator_approval).  What runs for real: version, hook guard (registered copy), MCP server
start + MCP initialize handshake (no model), agent-label generator dry run, the guard test suites.

Isolation (measured, not asserted): every child runs with CLAUDE_CONFIG_DIR set to a scratch dir (the ambient
value is never inherited, never printed), ANTHROPIC_API_KEY removed, and PATH prefixed with a shim dir whose
`claude` / `claude1..5` stubs only LOG the attempt and exit - so a suite that tries to start claude cannot reach a
model, and the attempts are counted in each record's `native_touch_measured`.

Verdicts: PASS | FAIL | SKIP(reason) | BLIND (BLOCKED_QUOTA exists in the contract but cannot occur: no model call).
Each test runs N times (default 3); PASS needs identical normalised hashes (§11.4.50).  Null outcomes carry control
needles.  Every record carries: harness sha256, project-root HEAD + dirty summary, sha256 of every inspected
file, ambient/child CLAUDE_CONFIG_DIR CLASS (native|other|unset|scratch - never the value), measured native touch.
Evidence: <CC_EVID_DIR>/<id>.json + index.json (sha256 of every record).

Env: CC_PROJECT_ROOT (checkout whose wiring is judged; default = repo root), CC_N_ITER, CC_EVID_DIR,
CC_ONLY (comma list of test ids, for development; a full evidence set must not set it).
Exit: 0 no FAIL/BLIND; 1 any FAIL; 2 any BLIND.  SKIPs are listed, never counted as PASS.
"""
from __future__ import annotations
import collections, datetime, hashlib, json, os, pathlib, re, select, shlex, shutil, signal, stat, subprocess, sys, tempfile, time

HARNESS = pathlib.Path(__file__).resolve()
ROOT = HARNESS.parents[2]
PROJ = pathlib.Path(os.environ.get("CC_PROJECT_ROOT", ROOT)).resolve()
N = int(os.environ.get("CC_N_ITER", "3"))
UTC = datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")
EVID = pathlib.Path(os.environ.get("CC_EVID_DIR", ROOT / "docs/qa/claude_live" / UTC))
# D20 class-exhaustive native-reach scan (§11.4.276(C)).  Channels by which a native alias can reach a child:
#   argv      - any argv token naming ~/.claude-claudeN, ~/.claudeN (stale) or a claudeN command (incl. `--settings <dir>/..`)
#   env_key   - an env KEY naming one
#   env_value - any env VALUE naming one (not only CLAUDE_CONFIG_DIR)
#   cfg_dir   - the effective CLAUDE_CONFIG_DIR classifies as native
#   path      - PATH lookup of claude/claude1..5 does not resolve to the harness shim FIRST
#   model_call- the real `claude` with any argv beyond --version (a model call)
# One needle per channel lives in test_live_claude_matrix.py; every channel is refused regardless of the ambient value.
NATIVE_PAT = re.compile(r"\.claude(?:-claude)?[1-5](?![0-9])|(?:^|[/\s=:~])claude[1-5](?![0-9A-Za-z_-])")
SHIM_NAMES = ("claude", "claude1", "claude2", "claude3", "claude4", "claude5")
REAL_CLAUDE = shutil.which("claude")  # resolved BEFORE the shim dir is put on PATH
TMPBASE = os.environ.get("TMPDIR", "/tmp")
SCRATCH = pathlib.Path(tempfile.mkdtemp(prefix="ccm.", dir=TMPBASE))
SHIM_DIR = SCRATCH / "shim"
SHIM_LOG = SCRATCH / "shim.log"
CFG_SCRATCH = SCRATCH / "cfg"
CMD_LOG: list[dict] = []
FILES: dict[str, str] = {}
ALLOWED_REAL_CLAUDE_ARGV = ({"--version"}, {"--version-nonexistent-flag"})
# child env is an ALLOWLIST (m-6): nothing else (CLAUDE_CODE_*, ANTHROPIC_*, tokens) reaches a child.
ENV_ALLOW_EXACT = frozenset({"PATH", "HOME", "LANG", "LANGUAGE", "TERM", "TMPDIR", "USER", "LOGNAME", "SHELL", "TZ"})
ENV_ALLOW_PREFIX = ("LC_", "XDG_", "LUMEN_", "OLLAMA_", "CODEGRAPH_")
ENV_DROPPED_NATIVE_VALUED: set[str] = set()


def h(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


def fsha(p) -> str | None:
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return None


def inspect(p) -> str | None:
    """Record sha256 of every file a verdict depends on.  Never reads a path naming a native alias dir (D20)."""
    p = pathlib.Path(p)
    if NATIVE_PAT.search(str(p)):
        FILES[str(p)] = "NOT-READ(D20)"
        return None
    d = fsha(p)
    FILES[str(p)] = d if d else "ABSENT"
    return d


def cfg_class(v: str | None) -> str:
    if not v:
        return "unset"
    return "native" if NATIVE_PAT.search(v) else "other"


def child_env(extra: dict | None = None) -> dict:
    e = {}
    for k, v in os.environ.items():
        if k in ENV_ALLOW_EXACT or k.startswith(ENV_ALLOW_PREFIX):
            if k != "PATH" and NATIVE_PAT.search(v):
                ENV_DROPPED_NATIVE_VALUED.add(k)
                continue
            e[k] = v
    e["PATH"] = ":".join(x for x in e.get("PATH", "").split(":") if x and not NATIVE_PAT.search(x))
    e["CLAUDE_CONFIG_DIR"] = str(CFG_SCRATCH)
    e["PATH"] = f"{SHIM_DIR}:{e['PATH']}"
    e["CC_SHIM_LOG"] = str(SHIM_LOG)
    if extra:
        e.update(extra)
    return e


def native_channels(cmd: list[str], env: dict | None) -> list[str]:
    """Every channel by which `cmd` under `env` (None = inherited os.environ) can reach a native alias."""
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
        raise SystemExit(f"D20 VIOLATION refused: channel={','.join(ch)}: {[str(t)[:60] for t in cmd][:4]}")


def _in_shim(p: str | None) -> bool:
    return bool(p) and pathlib.Path(p).resolve().parent == SHIM_DIR.resolve()


def path_channel(cmd: list[str], env: dict) -> list[str]:
    """`path` channel: every claude/claudeN name must resolve to the shim from the CHILD PATH (never the real binary),
    and the real `claude` may only run with an argv that is not a model call."""
    ch = []
    path = env.get("PATH", "")
    for n in SHIM_NAMES:
        if not _in_shim(shutil.which(n, path=path)):
            ch.append("path")
            break
    a0 = str(cmd[0]) if cmd else ""
    w = shutil.which(a0, path=path) if "/" not in a0 else a0
    if w and pathlib.Path(w).name == "claude" and not _in_shim(w) and set(cmd[1:]) not in ALLOWED_REAL_CLAUDE_ARGV:
        ch.append("model_call")
    return ch


def guard(cmd: list[str], env: dict | None) -> None:
    """The one gate every child launch passes: native channels + PATH/shim + model-call.  Refusals are LOGGED (measured)."""
    eff = env if env is not None else os.environ
    ch = native_channels(cmd, env) + path_channel(cmd, dict(eff))
    if ch:
        _log(str(cmd[0]) if cmd else "", dict(eff), False, list(cmd[1:]), refused=",".join(ch), named=bool(NATIVE_PAT.search(" ".join(map(str, cmd)))))
        raise SystemExit(f"D20 VIOLATION refused: channel={','.join(ch)}: {[str(t)[:60] for t in cmd][:4]}")


def _log(argv0: str, env: dict, real: bool, rest: list[str], refused: str | None = None, named: bool | None = None) -> None:
    cc = "scratch" if env.get("CLAUDE_CONFIG_DIR") == str(CFG_SCRATCH) else cfg_class(env.get("CLAUDE_CONFIG_DIR"))
    nm = bool(NATIVE_PAT.search(pathlib.Path(argv0).name)) if named is None else named
    CMD_LOG.append({"argv0": pathlib.Path(argv0).name, "cfg_class": cc, "real_claude": real, "argv_rest": rest, "refused": refused, "named_native": nm})


def sh(args, **kw):
    kw.setdefault("timeout", 60)
    env = kw.pop("env", None) or child_env()
    guard(args, env)
    real = bool(REAL_CLAUDE and args[0] == REAL_CLAUDE)
    _log(args[0], env, real, args[1:] if real else [])
    p = subprocess.run(args, capture_output=True, text=True, env=env, **kw)
    return p.returncode, p.stdout, p.stderr


def install_shims() -> None:
    SHIM_DIR.mkdir(parents=True)
    CFG_SCRATCH.mkdir()
    for name in SHIM_NAMES:
        f = SHIM_DIR / name
        code = 98 if name == "claude" else 99
        f.write_text('#!/bin/sh\n'
                     'case "${CLAUDE_CONFIG_DIR:-}" in *.claude-claude[1-5]|*.claude-claude[1-5]/*|*.claude[1-5]) c=native;; "") c=unset;; *) c=other;; esac\n'
                     f'printf "%s %s argc=%s\\n" "{name}" "$c" "$#" >> "${{CC_SHIM_LOG:-/dev/null}}"\nexit {code}\n')
        f.chmod(f.stat().st_mode | stat.S_IXUSR)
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
            "real_claude_runs": sum(1 for c in ex if c["real_claude"]),
            "real_claude_runs_beyond_version": sum(1 for c in ex if c["real_claude"] and set(c["argv_rest"]) not in ALLOWED_REAL_CLAUDE_ARGV),
            "cmds_naming_native": sum(1 for c in CMD_LOG if c["named_native"]),
            "executed_naming_native": sum(1 for c in ex if c["named_native"]),
            "refused_attempts": sum(1 for c in CMD_LOG if c["refused"]),
            **{f"refused_channel_{k}": v for k, v in sorted(refused.items())},
            **{k: sc.get(k, 0) for k in ("shim_claude_attempts", "shim_native_alias_attempts", "shim_native_config_dir_seen")}}


def _needs_approval(why):
    return "SKIP(needs_operator_approval)", {"reason": why}, "skip:" + why


def _read_json(p):
    inspect(p)
    try:
        return json.loads(pathlib.Path(p).read_text()), None
    except (OSError, json.JSONDecodeError) as e:
        return None, type(e).__name__


# ---------------------------------------------------------------------------------------------------- tests
def c1():
    if not REAL_CLAUDE:
        return "BLIND", {"error": "claude not on PATH"}, "blind"
    inspect(REAL_CLAUDE)
    rc, out, err = sh([REAL_CLAUDE, "--version"])
    m = re.match(r"(\d+\.\d+\.\d+)", out.strip())
    if rc != 0 or not m:
        return "FAIL", {"rc": rc, "out": out.strip()[:80]}, "fail"
    rc2, out2, _ = sh([REAL_CLAUDE, "--version-nonexistent-flag"])
    ctrl = not re.match(r"\d+\.\d+\.\d+", out2.strip())
    return ("PASS" if ctrl else "BLIND"), {"version": m.group(1), "negative_control_ok": ctrl}, f"{m.group(1)}:{ctrl}"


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
        out[label] = {"readable": d is not None, "error": err, "guards": paths}
    return out, sorted({g for v in out.values() for g in v["guards"]})


def _guard_exits(guard_path: str) -> dict:
    def run(text):
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": text}, "cwd": str(PROJ)})
        return sh([sys.executable, "-I", guard_path], input=payload, timeout=30)[0]  # through the D20 guard (m-4)
    return {"rm_rf_home": run("rm -rf /home"), "echo": run("echo hello"), "scratch_rm": run(f"rm -rf {SCRATCH}/x/y/z")}


def c5():
    repo_guard = PROJ / "scripts/hooks/guard-destructive-paths.py"
    repo_sha = inspect(repo_guard)
    if not repo_sha:
        return "BLIND", {"error": "repo guard missing"}, "blind"
    reg, paths = _registered_guards()
    detail = {"settings": reg, "repo_guard_sha256": repo_sha, "settings_loaded_by_claude": "UNCONFIRMED (no live session started: D20/no model calls)"}
    if not paths:
        return "FAIL", {**detail, "why": "no registered destructive-guard hook found in any readable settings.json"}, json.dumps(detail, sort_keys=True)
    findings, ok, per, unverified = [], True, {}, []
    for g in paths + [str(repo_guard)]:
        if NATIVE_PAT.search(g):  # D20: never read, hash or execute a path inside a native alias dir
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
    enumerates, and may EXECUTE a binary from, ~/.claude-claudeN: a D20 channel found in round 3).  Only non-native
    `~/.claude*` dirs are listed; the home directory itself is listed, never a native dir."""
    cands = []
    try:
        names = sorted(os.listdir(pathlib.Path.home()))
    except OSError:
        names = []
    for n in names:
        if n.startswith(".claude") and not NATIVE_PAT.search(n):
            cands += sorted(pathlib.Path.home().glob(f"{n}/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64"),
                            key=lambda q: [int(x) if x.isdigit() else 0 for x in re.split(r"[.\-]", q.parents[1].name)])
    for c in reversed(cands):
        if os.access(c, os.X_OK):
            return str(c)
    w = shutil.which("lumen", path=child_env()["PATH"])
    return w if w and not NATIVE_PAT.search(w) else None


def _prepare(spec: dict):
    """-> (cmd, env, unresolved_names).  Relative command/args resolve against the project root."""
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
        if cmd[i].endswith((".sh", ".py")) and not os.path.isabs(cmd[i]) and (PROJ / cmd[i]).exists():
            cmd[i] = str(PROJ / cmd[i])
    extra = {"CLAUDE_PROJECT_DIR": str(PROJ)}
    if any(c.endswith("lumen_mcp.sh") for c in cmd) and not os.environ.get("LUMEN_BIN"):
        lb = _lumen_bin()
        if lb:
            extra["LUMEN_BIN"] = lb
        else:
            miss.append("LUMEN_BIN(D20: no lumen binary resolvable outside native alias dirs)")
    for k, v in spec.get("env", {}).items():
        ev, _ = _expand(str(v), base)  # unresolved env placeholders become empty: they carry no command path
        extra[k] = _PH.sub("", ev)
    return cmd, child_env(extra), miss


def _mcp_handshake(spec: dict) -> dict:
    cmd, env, miss = _prepare(spec)
    if miss:
        return {"started": False, "blind": "unresolved placeholder(s): " + ",".join(sorted(set(miss)))}
    if not cmd[0]:
        return {"started": False, "why": "no command"}
    if "/" in cmd[0] and not os.access(cmd[0], os.X_OK):
        return {"started": False, "blind": "server binary absent or not executable (build output not present)"}
    for a in cmd[1:]:
        if a.endswith((".sh", ".py")):
            inspect(a)
    try:
        guard(cmd, env)
    except SystemExit as e:
        return {"started": False, "d20_refused": str(e)[:160]}
    _log(cmd[0], env, False, [])
    try:
        p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0, env=env, cwd=str(PROJ), start_new_session=True)
    except OSError as e:
        return {"started": False, "why": type(e).__name__}
    res = {"started": True, "initialize": False, "tools": None, "exit": None}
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
    return res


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
    ctrl = "nonexistent-server-xyz" not in servers and "nonexistent-server-xyz" not in SERVER_SOURCES
    detail = {"servers": res, "failing": bad, "blind": blind, "registration_unconfirmed": unconfirmed, "negative_control_ok": ctrl,
              "live_session_tool_listing": "SKIP(needs_operator_approval): requires a model session"}
    norm = json.dumps({"servers": {k: {kk: vv for kk, vv in v.items() if kk != "exit"} for k, v in res.items()}, "ctrl": ctrl, "blind": blind, "unconf": unconfirmed}, sort_keys=True)
    verdict = "FAIL" if (bad or not ctrl) else ("BLIND" if (blind or unconfirmed) else "PASS")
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
        rc, out, err = sh(["bash", str(p)], timeout=900)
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
    index = {**prov, "d20": "no claude1-5, no model calls (measured per record)", "records": []}
    worst = 0
    only = {x for x in os.environ.get("CC_ONLY", "").split(",") if x}
    for tid, fn in TESTS:
        if only and tid not in only:
            continue
        FILES.clear()
        before = touch_snapshot()
        verdict, why, iters = run_one(fn)
        after = touch_snapshot()
        delta = {k: (after[k] - before[k]) for k in after if isinstance(after[k], int)}
        delta["child_cfg_classes"] = {k: after["child_cfg_classes"].get(k, 0) - before["child_cfg_classes"].get(k, 0) for k in after["child_cfg_classes"]}
        rec = {"id": tid, "verdict": verdict, "nondeterminism": why, **prov, "files_inspected_sha256": dict(sorted(FILES.items())),
               "native_touch_measured": delta, "iterations": iters}
        body = json.dumps(rec, indent=2, sort_keys=True)
        (EVID / f"{tid}.json").write_text(body)
        index["records"].append({"id": tid, "verdict": verdict, "sha256": h(body)})
        print(f"{tid}: {verdict}", flush=True)
        if verdict == "FAIL":
            worst = max(worst, 1)
        if verdict == "BLIND":
            worst = 2
    index["native_touch_total"] = touch_snapshot()
    index["child_env_policy"] = "allowlist (PATH HOME LANG LANGUAGE TERM TMPDIR USER LOGNAME SHELL TZ LC_* XDG_* LUMEN_* OLLAMA_* CODEGRAPH_); native-valued vars dropped"
    index["env_dropped_native_valued_names"] = sorted(ENV_DROPPED_NATIVE_VALUED)
    (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
    if SCRATCH.name.startswith("ccm.") and SCRATCH.parent == pathlib.Path(TMPBASE):
        shutil.rmtree(SCRATCH, ignore_errors=True)
    print(f"evidence: {EVID}")
    return worst


if __name__ == "__main__":
    sys.exit(main())
