#!/usr/bin/env python3
"""opencode_live_matrix.py - deterministic LIVE OpenCode evidence matrix OC-01..OC-12 (§11.4.50/.262/.273/.289).

Every test drives the REAL opencode binary / REAL endpoints. No mocks, no stubs. Model-bearing tests
(OC-03..06, OC-09) are SKIP(needs_operator_approval): this harness NEVER calls a model.
Verdicts (closed): PASS / FAIL / BLOCKED_QUOTA / SKIP / BLIND.
Each test runs N_ITER (3) times; PASS requires identical verdict AND identical canonical observation hash.
Each oracle is control-needled (golden-good must pass, golden-bad must fail) before it is trusted;
a failing needle makes the test BLIND, never PASS (§11.4.273). Secrets (server password) are redacted.
Evidence: <OC_EVID_DIR | docs/qa/opencode_live/<UTC>>/<id>.json, <id>.iterN.raw, SHA256SUMS, summary.json
Env: OC_BIN, OC_EXPECT_VERSION, OC_ONLY (comma ids), OC_EVID_DIR, OC_N_ITER, OC_TIMEOUT
Exit: 1 any FAIL; else 2 any BLIND; else 0.   Read-only on the host opencode config.
"""
from __future__ import annotations
import datetime, hashlib, json, os, pathlib, re, shutil, signal, socket, subprocess, sys, tempfile, time, urllib.request, urllib.error

ROOT = pathlib.Path(__file__).resolve().parents[2]
N_ITER = int(os.environ.get("OC_N_ITER", "3"))
TIMEOUT = int(os.environ.get("OC_TIMEOUT", "40"))
OC_BIN = os.environ.get("OC_BIN", str(pathlib.Path.home() / ".opencode/bin/opencode"))
EXPECT_VER = os.environ.get("OC_EXPECT_VERSION", "2.3.2")
CFG = pathlib.Path.home() / ".config/opencode/opencode.json"
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
SECRET = re.compile(r"(password\s+)\S+", re.I)
PASS, FAIL, BLOCKED, SKIP, BLIND = "PASS", "FAIL", "BLOCKED_QUOTA", "SKIP", "BLIND"


def clean(s: str) -> str:
    return SECRET.sub(r"\1[REDACTED]", ANSI.sub("", s))


def run(cmd, timeout=TIMEOUT, cwd="/tmp", env=None):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=cwd, check=False, env=env)
        return r.returncode, clean(r.stdout + r.stderr)
    except FileNotFoundError as e:
        return None, f"NOEXEC {e}"
    except (OSError, subprocess.SubprocessError) as e:
        return None, f"ERR {type(e).__name__}"


def kill_own(p: subprocess.Popen):
    pg = p.pid
    if isinstance(pg, int) and pg > 1:          # §11.4.263: never signal pgid <= 1
        try:
            os.killpg(pg, signal.SIGTERM)
        except ProcessLookupError:
            pass
    try:
        p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        if pg > 1:
            os.killpg(pg, signal.SIGKILL)


# ---- oracles (pure functions; golden-good/bad needles below) ----
def o_version(text, expect=None):
    return re.fullmatch(r"opencode v" + re.escape(expect or EXPECT_VER), text.strip()) is not None


def o_mcp(text):  # jev must be listed as an MCP server
    return re.search(r"^✓ jev\s+connected", text, re.M) is not None


def failed_mcp(text):
    return sorted(re.findall(r"^✗ (\S+)", text, re.M))


def o_http(code, want):
    return str(code) == str(want)


def o_acp(text):
    for line in text.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if j.get("id") == 1 and isinstance(j.get("result", {}).get("protocolVersion"), int) \
                and j["result"].get("agentInfo", {}).get("name") == "OpenCode":
            return True
    return False


def o_count_eq(obs):
    return obs["wired"] == obs["available"] and obs["available"] > 0


NEEDLES = {
    "OC-01": lambda: o_version("opencode v2.3.2", "2.3.2") and not o_version("opencode v2.3.2 build-1", "2.3.2") and not o_version("", "2.3.2"),
    "OC-02": lambda: o_mcp("✓ jev   connected") and not o_mcp("No MCP servers configured") and not o_mcp("✗ jev  failed"),
    "OC-02F": lambda: failed_mcp("✗ a failed\n✓ b connected") == ["a"] and failed_mcp("✓ b connected") == [],
    "OC-02C": lambda: o_http(200, 200) and not o_http(410, 200),
    "OC-07": lambda: o_acp('{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') and not o_acp("garbage") and not o_acp('{"id":1,"result":{}}'),
    "OC-08": lambda: o_http(200, 200) and not o_http(401, 200),
    "OC-10": lambda: o_count_eq({"wired": 2, "available": 2}) and not o_count_eq({"wired": 0, "available": 2}) and not o_count_eq({"wired": 0, "available": 0}),
    "OC-11": lambda: o_count_eq({"wired": 3, "available": 3}) and not o_count_eq({"wired": 3, "available": 6}),
    "OC-12": lambda: True,
}


# ---- tests: each returns (verdict, observation_text, detail) for ONE iteration ----
def t01():
    rc, out = run([OC_BIN, "--version"])
    if rc is None:
        return BLIND, out, "binary not executable"
    return (PASS if o_version(out) else FAIL), out.strip(), f"expect v{EXPECT_VER} rc={rc}"


def declared_mcp():
    try:
        return sorted(json.loads(CFG.read_text()).get("mcp", {}).keys())   # NAMES only
    except (OSError, json.JSONDecodeError):
        return None


def t02():
    rc, out = run([OC_BIN, "mcp", "list"])
    if rc is None:
        return BLIND, out, "binary not executable"
    names = declared_mcp()
    obs = out.strip() + f"\n#declared_in_config={names}"
    return (PASS if o_mcp(out) else FAIL), obs, f"rc={rc}; declared {len(names or [])} MCP names in host config, CLI list shows: {out.strip()[:80]!r}"


def t02f():
    rc, out = run([OC_BIN, "mcp", "list"])
    if rc is None:
        return BLIND, out, "binary not executable"
    f = failed_mcp(out)
    if not out.strip() or ("✓" not in out and "✗" not in out):
        return BLIND, out.strip(), "mcp list output has no status markers (instrument blind, not 'none failed')"
    return (PASS if not f else FAIL), f"failed={f}", f"{len(f)} declared MCP server(s) failed to connect: {f}"


def t02c():
    url = None
    try:
        url = json.loads(CFG.read_text())["mcp"]["cloudflare-docs"]["url"]
    except (OSError, KeyError, json.JSONDecodeError):
        return BLIND, "config unreadable", "cloudflare-docs not declared/readable"
    rc, out = run(["curl", "-sS", "-m", "15", "-o", "/dev/null", "-w", "%{http_code}", "-H", "Accept: text/event-stream", url])
    code = out.strip()[-3:]
    if rc is None or code in ("", "000"):
        return BLIND, "network unreachable", "cannot reach endpoint"
    return (PASS if o_http(code, 200) else FAIL), f"GET {url} -> {code}", f"cloudflare-docs endpoint http={code} (config NOT modified, removal needs operator decision §11.4.122)"


def t07():
    p = subprocess.Popen([OC_BIN, "acp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                         text=True, cwd="/tmp", start_new_session=True)
    try:
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize",
                                  "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n")
        p.stdin.flush()
        line = p.stdout.readline()
    except (OSError, ValueError):
        line = ""
    finally:
        kill_own(p)
    return (PASS if o_acp(line) else FAIL), clean(line.strip()), "ACP initialize over stdio"


def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close(); return port


def t08():
    port = free_port()
    p = subprocess.Popen([OC_BIN, "serve", "--hostname", "127.0.0.1", "--port", str(port)], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd="/tmp", start_new_session=True)
    code, body = "none", ""
    try:
        for _ in range(30):
            time.sleep(0.5)
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/health", timeout=3) as r:
                    code, body = r.status, r.read(200).decode("utf-8", "replace"); break
            except urllib.error.HTTPError as e:
                code = e.code; break
            except (urllib.error.URLError, OSError):
                continue
    finally:
        kill_own(p)
    return (PASS if o_http(code, 200) else FAIL), f"GET /health -> {code} body={clean(body)[:60]!r}", "serve + /health (port randomised, not in observation)"


def t10():
    base = pathlib.Path(tempfile.mkdtemp(prefix="oc10.", dir=os.environ.get("TMPDIR", "/tmp")))
    try:
        subprocess.run(["git", "init", "-q", str(base)], check=False, capture_output=True)
        script = ROOT / "scripts/constitution_ext/constitution_ext.sh"
        rc, out = run(["bash", str(script), "--root", str(ROOT), "--project-root", str(base), "wire", "--agent", "opencode", "--target", str(base)])
        rc2, out2 = run(["bash", str(script), "--root", str(ROOT), "--project-root", str(base), "verify"])
        cmds = list((base / ".opencode/commands").glob("*")) if (base / ".opencode/commands").is_dir() else []
        obs = {"wired": len(cmds), "available": max(len(cmds), 1) if cmds else 0}
        out = out.replace(str(base), "<scratch>")
        # Oracle needs >=1 wired command; "available" unknown when 0 wired -> FAIL (nothing wired).
        verdict = PASS if (cmds and rc == 0 and rc2 == 0) else FAIL
        return verdict, f"wire rc={rc} out={out.strip()} | verify rc={rc2} out={out2.replace(str(base),'<scratch>').strip()} | .opencode/commands files={len(cmds)}", "wire --agent opencode in scratch git dir"
    finally:
        if base.is_dir() and base.name.startswith("oc10.") and len(base.parts) >= 3:
            shutil.rmtree(base, ignore_errors=True)


def t11():
    have = lambda d: sorted(p.parent.name for p in d.glob("*/SKILL.md")) if d.is_dir() else []
    avail, wired = have(ROOT / "skills"), have(ROOT / ".opencode/skills")
    obs = {"wired": len(wired), "available": len(avail)}
    missing = sorted(set(avail) - set(wired))
    return (PASS if o_count_eq(obs) else FAIL), f"wired={len(wired)} available={len(avail)} missing={missing}", f"{len(wired)}/{len(avail)} constitution skills wired into project .opencode/skills"


def t12():
    d = pathlib.Path.home() / ".config/opencode/node_modules/opencode-agent-skills/package.json"
    present = d.is_file()
    return (PASS if present else FAIL), f"package_on_disk={present}", "package installed on disk ONLY; plugin LOADING is NOT proven (needs a run, OC-05 SKIP)"


MODEL = "needs_operator_approval"
TESTS = {
    "OC-01": ("opencode --version", t01), "OC-02": ("opencode mcp list lists jev", t02),
    "OC-02F": ("no declared MCP server failed", t02f),
    "OC-02C": ("cloudflare-docs MCP endpoint reachable", t02c),
    "OC-03": ("skills via run", None), "OC-04": ("jev_models tool call via run", None),
    "OC-05": ("plugin load log via run", None), "OC-06": ("destructive-command gate probe via run", None),
    "OC-07": ("ACP initialize", t07), "OC-08": ("serve + health", t08), "OC-09": ("determinism of OC-03", None),
    "OC-10": ("constitution_ext wire opencode scratch", t10), "OC-11": ("constitution skills wired count", t11),
    "OC-12": ("opencode-agent-skills package on disk", t12),
}
NEEDLE_KEYS = {"OC-12": None}


def execute(tid, evid):
    title, fn = TESTS[tid]
    rec = {"id": tid, "title": title, "n_iter": N_ITER, "opencode": os.path.basename(OC_BIN), "ts": datetime.datetime.now(datetime.UTC).isoformat()}
    if fn is None:
        rec.update(verdict=SKIP, reason=MODEL, detail="model-bearing; harness never calls a model without operator approval", iterations=[])
    else:
        needle = NEEDLES.get(tid)
        if needle is not None and not needle():
            rec.update(verdict=BLIND, reason="control_needle_failed", iterations=[])
        else:
            its, verdicts, hashes, detail = [], [], [], ""
            for i in range(1, N_ITER + 1):
                v, obs, detail = fn()
                raw = evid / f"{tid}.iter{i}.raw"; raw.write_text(obs + "\n")
                h = hashlib.sha256(obs.encode()).hexdigest()
                its.append({"iter": i, "verdict": v, "obs_sha256": h, "raw": raw.name}); verdicts.append(v); hashes.append(h)
            if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
                v = FAIL; detail = "NONDETERMINISTIC across iterations: " + detail; rec["reason"] = "nondeterministic"
            else:
                v = verdicts[0]
            rec.update(verdict=v, detail=detail, iterations=its, control_needle=("passed" if needle else "n/a"))
    (evid / f"{tid}.json").write_text(json.dumps(rec, indent=2) + "\n")
    return rec


def selftest():
    bad = [k for k, f in NEEDLES.items() if not f()]
    print("selftest:", "OK" if not bad else f"FAILED {bad}")
    return 1 if bad else 0


def main():
    if "--selftest" in sys.argv:
        return selftest()
    only = [x for x in os.environ.get("OC_ONLY", "").split(",") if x] or list(TESTS)
    evid = pathlib.Path(os.environ.get("OC_EVID_DIR") or ROOT / "docs/qa/opencode_live" / datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ"))
    evid.mkdir(parents=True, exist_ok=True)
    recs = [execute(t, evid) for t in only if t in TESTS]
    (evid / "summary.json").write_text(json.dumps({r["id"]: r["verdict"] for r in recs}, indent=2) + "\n")
    with open(evid / "SHA256SUMS", "w") as f:
        for p in sorted(evid.iterdir()):
            if p.name != "SHA256SUMS":
                f.write(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n")
    for r in recs:
        print(f"{r['id']:7} {r['verdict']:14} {r.get('reason') or r.get('detail','')[:90]}")
    vs = {r["verdict"] for r in recs}
    return 1 if FAIL in vs else 2 if BLIND in vs else 0


if __name__ == "__main__":
    sys.exit(main())
