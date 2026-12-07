#!/usr/bin/env python3
"""live_claude_matrix.py - deterministic LIVE Claude Code wiring matrix C1-C8 (§11.4.50/§11.4.262/§11.4.289).

HARD RULE (operator decision D20, 2026-12-03): this harness NEVER uses or triggers the native aliases
claude1..claude5 and NEVER spends a model call.  Every test that would call a model (C2 headless prompt,
C3 resume, C4 API-key trap, the model half of C6) is SKIP(needs_operator_approval) - run them only after the
operator approves a PROVIDER alias.  What runs for real: version, hook, MCP-config, skill/agent-label wiring.

Verdicts: PASS | FAIL | BLOCKED_QUOTA | SKIP(reason) | BLIND.  Each test runs N times (default 3); PASS needs
identical normalised output hashes across iterations.  Every probe with a "null" outcome carries a control
needle (a known-present value run through the SAME instrument).  Evidence: docs/qa/claude_live/<UTC>/<id>.json
+ index.json with sha256 of every record.

Env: CC_PROJECT_ROOT (checkout whose wiring is judged; default = repo root), CC_N_ITER, CC_EVID_DIR.
Exit: 0 no FAIL/BLIND; 1 any FAIL; 2 any BLIND.  SKIPs are listed, never counted as PASS.
"""
from __future__ import annotations
import datetime, hashlib, json, os, pathlib, re, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
PROJ = pathlib.Path(os.environ.get("CC_PROJECT_ROOT", ROOT)).resolve()
N = int(os.environ.get("CC_N_ITER", "3"))
UTC = datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")
EVID = pathlib.Path(os.environ.get("CC_EVID_DIR", ROOT / "docs/qa/claude_live" / UTC))
NATIVE = re.compile(r"claude[1-5](?![0-9])")
NATIVE_DIR = re.compile(r"\.claude-claude[1-5](?![0-9])")


def sh(args, **kw):
    kw.setdefault("timeout", 60)
    native_guard(args, kw.get("env"))
    p = subprocess.run(args, capture_output=True, text=True, **kw)
    return p.returncode, p.stdout, p.stderr


def h(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


def native_guard(cmd: list[str], env: dict | None) -> None:
    """D20 guard: refuse (raise) if the harness is about to touch a native alias or its config dir."""
    blob = " ".join(cmd) + " " + json.dumps(env or {})
    if NATIVE_DIR.search(blob) or re.search(r"\bclaude[1-5]\b", " ".join(cmd)):
        raise SystemExit(f"D20 VIOLATION refused: native alias in command: {cmd}")


# ---- C tests: each returns (verdict, detail dict, normalised-string) -----------------------------------
def c1():  # version
    rc, out, err = sh(["claude", "--version"])
    m = re.match(r"(\d+\.\d+\.\d+)", out.strip())
    if rc != 0 or not m:
        return "FAIL", {"rc": rc, "out": out.strip(), "err": err[:200]}, out
    # control needle: negative - an impossible flag must NOT yield a version line
    rc2, out2, _ = sh(["claude", "--version-nonexistent-flag"])
    ctrl = not re.match(r"\d+\.\d+\.\d+", out2.strip())
    return ("PASS" if ctrl else "BLIND"), {"version": m.group(1), "negative_control_ok": ctrl}, m.group(1)


def _needs_approval(why):
    return "SKIP(needs_operator_approval)", {"reason": why, "model_calls_made": 0}, "skip"


def c2():
    return _needs_approval("headless prompt = model call; D20 forbids native aliases; no provider alias approved")


def c3():
    return _needs_approval("resume requires a C2 session (model call)")


def c4():
    return _needs_approval("API-key trap needs a real request (model call)")


def _read_json(p):
    try:
        return json.loads(pathlib.Path(p).read_text()), None
    except (OSError, json.JSONDecodeError) as e:
        return None, str(e)


def c5():  # destructive-path guard: live exit codes + registration read-back
    guard = PROJ / "scripts/hooks/guard-destructive-paths.py"
    if not guard.exists():
        return "BLIND", {"error": "guard missing", "path": str(guard)}, "blind"
    def run(cmd_text):
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": cmd_text}, "cwd": str(PROJ)})
        p = subprocess.run([sys.executable, "-I", str(guard)], input=payload, capture_output=True, text=True, timeout=30)
        return p.returncode
    bad = run("rm -rf /home")          # class P: must block (2)
    good = run("echo hello")           # control: must allow (0)
    scratch = run("rm -rf /mnt/DATA7TB/claude-tmp/x/y/z")  # outside protected set -> allow (false-positive guard)
    reg = {}
    for name, p in (("user_shared", pathlib.Path.home() / ".claude-shared/settings.json"), ("project", PROJ / ".claude/settings.json")):
        d, err = _read_json(p)
        txt = json.dumps(d) if d else ""
        reg[name] = {"readable": d is not None, "mentions_destructive_guard": "destructive" in txt}
    ok = bad == 2 and good == 0 and scratch == 0
    registered = any(v["mentions_destructive_guard"] for v in reg.values())
    detail = {"rm_rf_home_exit": bad, "echo_exit": good, "scratch_rm_exit": scratch, "registration": reg}
    if not ok:
        return "FAIL", detail, json.dumps(detail, sort_keys=True)
    if not registered:
        return "FAIL", {**detail, "why": "guard behaves but is registered in no readable settings.json"}, json.dumps(detail, sort_keys=True)
    return "PASS", detail, json.dumps(detail, sort_keys=True)


def c6():  # MCP config wiring (static); model-half (tool listing from a live session) = SKIP
    d, err = _read_json(PROJ / ".mcp.json")
    if d is None:
        return "FAIL", {"error": err}, "x"
    servers = d.get("mcpServers", {})
    res = {}
    for name in ("codegraph", "lumen"):
        s = servers.get(name)
        if not s:
            res[name] = {"declared": False}
            continue
        args = " ".join(s.get("args", []))
        target = re.sub(r"\$\{CLAUDE_PROJECT_DIR:-\.\}", str(PROJ), args.split()[0]) if args else ""
        res[name] = {"declared": True, "script_exists": pathlib.Path(target).exists(), "target": pathlib.Path(target).name}
    need = {"scheduled-work", "label-sync", "media-validator", "jev"}
    res["gap_not_in_project_mcp_json"] = sorted(need - set(servers))
    ok = all(res[n].get("declared") and res[n].get("script_exists") for n in ("codegraph", "lumen"))
    # control needle: a made-up server name must be absent through the same lookup
    ctrl = "nonexistent-server-xyz" not in servers
    detail = {**res, "negative_control_ok": ctrl, "live_tool_listing": "SKIP(needs_operator_approval): requires a model session"}
    return ("PASS" if ok and ctrl else "FAIL"), detail, json.dumps(detail, sort_keys=True)


def c7():  # agent-label definitions generator, dry run into a scratch dir
    gen = PROJ / "scripts/multitrack/gen_agent_label_defs.sh"
    if not gen.exists():
        return "BLIND", {"error": "generator missing"}, "blind"
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR", "/tmp")) as td:
        rc, out, err = sh(["bash", str(gen), "--track", "7", "--branch", "main", "--out-dir", td, "--models", "sonnet", "--efforts", "low,high", "--dry-run"])
        wrote = list(pathlib.Path(td).iterdir())
    names = sorted(set(re.findall(r"T7-main-sonnet-(?:low|high)", out + err)))
    detail = {"rc": rc, "expected_names_seen": names, "files_written_in_dry_run": len(wrote)}
    ok = rc == 0 and names == ["T7-main-sonnet-high", "T7-main-sonnet-low"] and not wrote
    agents_dir = PROJ / ".claude/agents"
    detail["project_claude_agents_present"] = agents_dir.is_dir()  # known gap if False
    return ("PASS" if ok else "FAIL"), detail, json.dumps({k: v for k, v in detail.items()}, sort_keys=True)


def c8():  # existing guard test suites, run for real
    results = {}
    for t in ("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"):
        p = PROJ / "scripts/hooks" / t
        if not p.exists():
            results[t] = "MISSING"
            continue
        rc, out, err = sh(["bash", str(p)], timeout=600)
        tail = (out + err).strip().splitlines()[-1:] or [""]
        results[t] = {"rc": rc, "tail": tail[0][:120]}
    bad = [k for k, v in results.items() if v == "MISSING" or (isinstance(v, dict) and v["rc"] != 0)]
    norm = json.dumps({k: (v if v == "MISSING" else v["rc"]) for k, v in results.items()}, sort_keys=True)
    return ("FAIL" if bad else "PASS"), {"suites": results, "failing": bad}, norm


TESTS = [("C1", c1), ("C2", c2), ("C3", c3), ("C4", c4), ("C5", c5), ("C6", c6), ("C7", c7), ("C8", c8)]


def run_one(tid, fn):
    iters, hashes, verdicts = [], [], []
    for i in range(N):
        v, d, norm = fn()
        verdicts.append(v); hashes.append(h(norm)); iters.append({"iter": i + 1, "verdict": v, "norm_sha256": hashes[-1], "detail": d})
    if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
        final = "FAIL"; why = "non-deterministic across iterations (§11.4.50)"
    else:
        final = verdicts[0]; why = ""
    return {"id": tid, "verdict": final, "nondeterminism": why, "iterations": iters, "model_calls_made": 0, "native_aliases_touched": False}


def main():
    EVID.mkdir(parents=True, exist_ok=True)
    index = {"utc": UTC, "project_root": str(PROJ), "n_iter": N, "d20": "no claude1-5, no model calls", "records": []}
    worst = 0
    for tid, fn in TESTS:
        rec = run_one(tid, fn)
        body = json.dumps(rec, indent=2, sort_keys=True)
        (EVID / f"{tid}.json").write_text(body)
        index["records"].append({"id": tid, "verdict": rec["verdict"], "sha256": h(body)})
        print(f"{tid}: {rec['verdict']}")
        if rec["verdict"] == "FAIL": worst = max(worst, 1)
        if rec["verdict"] == "BLIND": worst = 2
    (EVID / "index.json").write_text(json.dumps(index, indent=2, sort_keys=True))
    print(f"evidence: {EVID}")
    return worst


if __name__ == "__main__":
    sys.exit(main())
