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
# any native alias dir/name: ~/.claude-claude1..5, ~/.claude5 (stale), command names claude1..5
NATIVE_DIR = re.compile(r"\.claude(?:-claude)?[1-5](?![0-9])")
NATIVE_CMD = re.compile(r"(?:^|[/\s=])claude[1-5](?![0-9A-Za-z_-])")
REAL_CLAUDE = shutil.which("claude")  # resolved BEFORE the shim dir is put on PATH
TMPBASE = os.environ.get("TMPDIR", "/tmp")
SCRATCH = pathlib.Path(tempfile.mkdtemp(prefix="ccm.", dir=TMPBASE))
SHIM_DIR = SCRATCH / "shim"
SHIM_LOG = SCRATCH / "shim.log"
CFG_SCRATCH = SCRATCH / "cfg"
CMD_LOG: list[dict] = []
FILES: dict[str, str] = {}
ALLOWED_REAL_CLAUDE_ARGV = ({"--version"}, {"--version-nonexistent-flag"})


def h(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


def fsha(p) -> str | None:
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return None


def inspect(p) -> str | None:
    """Record sha256 of every file a verdict depends on."""
    p = pathlib.Path(p)
    d = fsha(p)
    FILES[str(p)] = d if d else "ABSENT"
    return d


def cfg_class(v: str | None) -> str:
    if not v:
        return "unset"
    return "native" if NATIVE_DIR.search(v) else "other"


def child_env(extra: dict | None = None) -> dict:
    e = {k: v for k, v in os.environ.items() if k not in ("CLAUDE_CONFIG_DIR", "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")}
    e["CLAUDE_CONFIG_DIR"] = str(CFG_SCRATCH)
    e["PATH"] = f"{SHIM_DIR}:{e.get('PATH', '')}"
    e["CC_SHIM_LOG"] = str(SHIM_LOG)
    if extra:
        e.update(extra)
    return e


def native_guard(cmd: list[str], env: dict | None) -> None:
    """D20 guard over the EFFECTIVE environment: env if given, else the inherited os.environ.  Refuses
    (SystemExit) a command naming claude1-5 or an effective CLAUDE_CONFIG_DIR that is a native alias dir."""
    eff = env if env is not None else os.environ
    if NATIVE_CMD.search(" ".join(cmd)):
        raise SystemExit(f"D20 VIOLATION refused: native alias in command: {cmd}")
    if cfg_class(eff.get("CLAUDE_CONFIG_DIR")) == "native":
        raise SystemExit("D20 VIOLATION refused: effective CLAUDE_CONFIG_DIR is a native alias dir")


def _log(argv0: str, env: dict, real: bool, rest: list[str]) -> None:
    cc = "scratch" if env.get("CLAUDE_CONFIG_DIR") == str(CFG_SCRATCH) else cfg_class(env.get("CLAUDE_CONFIG_DIR"))
    CMD_LOG.append({"argv0": argv0, "cfg_class": cc, "real_claude": real, "argv_rest": rest})


def sh(args, **kw):
    kw.setdefault("timeout", 60)
    env = kw.pop("env", None) or child_env()
    native_guard(args, env)
    real = bool(REAL_CLAUDE and args[0] == REAL_CLAUDE)
    _log(pathlib.Path(args[0]).name, env, real, args[1:] if real else [])
    p = subprocess.run(args, capture_output=True, text=True, env=env, **kw)
    return p.returncode, p.stdout, p.stderr


def install_shims() -> None:
    SHIM_DIR.mkdir(parents=True)
    CFG_SCRATCH.mkdir()
    for name in ("claude", "claude1", "claude2", "claude3", "claude4", "claude5"):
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
    classes = collections.Counter(c["cfg_class"] for c in CMD_LOG)
    beyond = sum(1 for c in CMD_LOG if c["real_claude"] and set(c["argv_rest"]) not in ALLOWED_REAL_CLAUDE_ARGV)
    sc = shim_counts()
    return {"commands": len(CMD_LOG), "child_cfg_classes": dict(classes), "real_claude_runs_beyond_version": beyond,
            "cmds_naming_native": sum(1 for c in CMD_LOG if NATIVE_CMD.search(c["argv0"])),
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


def _guard_exits(guard: str) -> dict:
    def run(text):
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": text}, "cwd": str(PROJ)})
        _log("python3", child_env(), False, [])
        return subprocess.run([sys.executable, "-I", guard], input=payload, capture_output=True, text=True, timeout=30, env=child_env()).returncode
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
    findings, ok, per = [], True, {}
    for g in paths + [str(repo_guard)]:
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
    detail.update({"guards": per, "findings": findings})
    return ("PASS" if ok else "FAIL"), detail, json.dumps(detail, sort_keys=True)


REQUIRED_SERVERS = ("codegraph", "lumen", "jev", "label-sync", "media-validator", "scheduled-work")


def _mcp_handshake(spec: dict) -> dict:
    cmd = [os.path.expandvars(a.replace("${CLAUDE_PROJECT_DIR:-.}", str(PROJ))) for a in [spec.get("command", "")] + spec.get("args", [])]
    if not cmd[0]:
        return {"started": False, "why": "no command"}
    for a in cmd[1:]:
        if a.endswith((".sh", ".py")):
            inspect(a)
    env = child_env({"CLAUDE_PROJECT_DIR": str(PROJ), **{k: str(v) for k, v in spec.get("env", {}).items()}})
    native_guard(cmd, env)
    _log(pathlib.Path(cmd[0]).name, env, False, [])
    try:
        p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=env, cwd=str(PROJ), start_new_session=True)
    except OSError as e:
        return {"started": False, "why": type(e).__name__}
    res = {"started": True, "initialize": False, "tools": None, "exit": None}

    def send(o):
        p.stdin.write(json.dumps(o) + "\n")
        p.stdin.flush()

    def read_id(want, tmo):
        end = time.time() + tmo
        while time.time() < end:
            if select.select([p.stdout], [], [], 0.5)[0]:
                ln = p.stdout.readline()
                if not ln:
                    return None
                try:
                    o = json.loads(ln)
                except json.JSONDecodeError:
                    continue
                if o.get("id") == want:
                    return o
            elif p.poll() is not None:
                return None
        return None

    try:
        send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "cc-matrix", "version": "1"}}})
        r = read_id(1, 25)
        res["initialize"] = bool(r and "result" in r)
        if res["initialize"]:
            send({"jsonrpc": "2.0", "method": "notifications/initialized"})
            send({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
            t = read_id(2, 15)
            res["tools"] = sorted(x["name"] for x in t["result"]["tools"]) if t and "result" in t else None
    except (BrokenPipeError, OSError):
        pass
    finally:
        res["exit"] = p.poll()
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
    if d is None:
        return "FAIL", {"error": err}, "fail"
    servers = d.get("mcpServers", {})
    res, bad = {}, []
    for name in REQUIRED_SERVERS:
        if name not in servers:
            res[name] = {"declared": False}
            bad.append(f"{name}: not declared in project .mcp.json")
            continue
        r = _mcp_handshake(servers[name])
        res[name] = {"declared": True, **r}
        if not r.get("initialize"):
            bad.append(f"{name}: no MCP initialize answer (exit={r.get('exit')})")
    ctrl = "nonexistent-server-xyz" not in servers
    detail = {"servers": res, "failing": bad, "negative_control_ok": ctrl, "live_session_tool_listing": "SKIP(needs_operator_approval): requires a model session"}
    norm = json.dumps({"servers": {k: {kk: vv for kk, vv in v.items() if kk != "exit"} for k, v in res.items()}, "ctrl": ctrl}, sort_keys=True)
    return ("PASS" if not bad and ctrl else "FAIL"), detail, norm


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


def _counts(text: str) -> str:
    """Normalised pass/fail counts from a suite's output, so the determinism hash covers them."""
    nums = re.findall(r"(?:passed|PASS(?:ED)?|failed|FAIL(?:ED)?)[=: ]+(\d+)|(\d+)\s+(?:passed|failed|PASS|FAIL)", text)
    return ",".join(a or b for a, b in nums[-6:])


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
    (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
    if SCRATCH.name.startswith("ccm.") and SCRATCH.parent == pathlib.Path(TMPBASE):
        shutil.rmtree(SCRATCH, ignore_errors=True)
    print(f"evidence: {EVID}")
    return worst


if __name__ == "__main__":
    sys.exit(main())
