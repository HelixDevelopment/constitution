#!/usr/bin/env python3
"""kimi_live_matrix.py — deterministic LIVE Kimi Code matrix K1..K10 (§11.4.289/§11.4.262/§11.4.50).

Verdicts (closed): PASS | FAIL | BLOCKED_QUOTA | SKIP(reason) | BLIND.
  BLOCKED_QUOTA = the provider's own 429 quota refusal was captured; NEVER a PASS.
  BLIND         = the instrument could not see (control needle failed / unknown input); NEVER a PASS.
Budget: at most KM_CALL_BUDGET (default 1) tiny model call per run (K4). Non-model checks run N=3 times
and must give identical verdicts (§11.4.50). Read-only on ~/.kimi*; tokens are never printed or stored.
Evidence: <evid>/<Kn>.json + summary.json + summary.json.sha256 (+ per-file .sha256).
Env (for fixture-based gate-logic tests only): KM_KIMI_BIN KM_KIMI_HOME KM_PI_AUTH KM_EVID_DIR KM_CALL_BUDGET.
EXIT 0 no FAIL/BLIND  1 any FAIL  2 any BLIND (no FAIL)
"""
from __future__ import annotations
import datetime, hashlib, json, os, pathlib, re, subprocess, sys, time

HOME = pathlib.Path.home()
ROOT = pathlib.Path(__file__).resolve().parents[2]
BIN = os.environ.get("KM_KIMI_BIN", str(HOME / ".kimi-code/bin/kimi"))
KH = pathlib.Path(os.environ.get("KM_KIMI_HOME", str(HOME / ".kimi-code")))
PIAUTH = pathlib.Path(os.environ.get("KM_PI_AUTH", str(HOME / ".pi/agent/auth.json")))
BUDGET = int(os.environ.get("KM_CALL_BUDGET", "1"))
N = 3
EVID = pathlib.Path(os.environ.get("KM_EVID_DIR") or
        ROOT / "docs/qa/kimi_live" / datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ"))
SECRET = re.compile(r"(sk-[A-Za-z0-9_\-]{8,}|eyJ[A-Za-z0-9_\-\.]{20,}|Bearer\s+[A-Za-z0-9_\-\.]{8,}|(?:KEY|TOKEN)=\S+)")


def redact(s: str) -> str:
    return SECRET.sub("<redacted>", s)


def sh(cmd, timeout=30, stdin=None):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=stdin, check=False)
        return r.returncode, redact(r.stdout), redact(r.stderr)
    except (OSError, subprocess.SubprocessError) as e:
        return -1, "", f"{type(e).__name__}"


def read(p):
    try:
        return pathlib.Path(p).read_text()
    except OSError:
        return None


def V(verdict, reason="", **ev):
    return {"verdict": verdict, "reason": reason, "evidence": ev}


def k1():
    rc, out, err = sh([BIN, "doctor"])
    needle = "config.toml" in out  # control needle: doctor must at least name the file it checks
    if rc == -1 or not needle:
        return V("BLIND", "doctor output lacks control needle", rc=rc, out=out[:400])
    ok = rc == 0 and "OK config.toml" in out
    return V("PASS" if ok else "FAIL", "", rc=rc, out=out[:600])


def k2():
    rc, out, _ = sh([BIN, "provider", "list"])
    if rc == -1:
        return V("BLIND", "cannot run kimi", rc=rc)
    return V("PASS" if "managed:kimi-code" in out else "FAIL", "", rc=rc, out=out[:300])


def k3():
    cfg, reg = read(KH / "config.toml"), read(KH / "region")
    if cfg is None or reg is None:
        return V("BLIND", "config.toml or region unreadable")
    if '[providers."managed:kimi-code"]' not in cfg:  # control needle
        return V("BLIND", "provider section needle absent")
    m = re.search(r'base_url\s*=\s*"https?://([^/"]+)', cfg)
    region = reg.strip()
    want = {"mainland-cn": "kimi.com", "global": "kimi.ai"}
    if not m or region not in want:
        return V("BLIND", "unknown region value or no base_url", region=region)
    host = m.group(1)
    ok = host.endswith(want[region])
    return V("PASS" if ok else "FAIL", "" if ok else f"region={region} expects *{want[region]} but base_url host={host}",
             region=region, base_url_host=host)


def assistant_said_ok(out):
    """PASS needs an assistant-role stream-json event whose content is exactly OK (not 'OK' inside an error)."""
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(j, dict) and j.get("role") == "assistant" and str(j.get("content", "")).strip().strip(".") == "OK":
            return True
    return False


def k4():
    if BUDGET < 1:
        return V("SKIP", "call_budget_zero")
    rc, out, err = sh([BIN, "-p", "Reply with the single word OK", "--output-format", "stream-json"], timeout=120)
    blob = out + err
    if re.search(r"exceeded_current_quota|\b429\b|quota", blob, re.I):
        et = re.search(r'"type"\s*:\s*"([a-z_]*(?:quota|rate)[a-z_]*)"', blob)
        return V("BLOCKED_QUOTA", "provider 429 captured", error_type=et.group(1) if et else "unparsed", rc=rc, captured=blob[:800], calls=1)
    if rc == 0 and assistant_said_ok(out):
        return V("PASS", "", rc=rc, captured=blob[:500], calls=1, determinism="single call under budget; N=1 for model path")
    if rc == -1:
        return V("BLIND", "kimi not runnable", captured=blob[:200])
    return V("FAIL", "no OK and no quota signature", rc=rc, captured=blob[:800], calls=1)


def k5(k4v):
    return V("BLOCKED_QUOTA", "derived from K4 captured 429; no extra call", error_type=k4v["evidence"].get("error_type")) \
        if k4v["verdict"] == "BLOCKED_QUOTA" else V("SKIP", "call_budget_1_per_run")


def k6():
    cfg = read(KH / "config.toml")
    if cfg is None:
        return V("BLIND", "config unreadable")
    hooks = re.findall(r"^\[\[hooks\]\]", cfg, re.M)
    gate = "jev-gate" in cfg or "label-sync" in cfg
    return V("PASS" if hooks and gate else "FAIL", "static registration only; hook EXECUTION needs a model call (budget)",
             hook_blocks=len(hooks), gate_referenced=gate)


def k7(doctor_out):
    cfg = read(KH / "config.toml")
    if cfg is None or "OK config.toml" not in doctor_out:  # needle: doctor parsed the config
        return V("BLIND", "config/doctor needle absent")
    reg = "[mcp_servers.jev]" in cfg
    ignored = "mcp_servers" in doctor_out and "ignored" in doctor_out
    if not reg:
        return V("FAIL", "jev MCP not registered")
    if ignored:
        return V("FAIL", "jev MCP registered under mcp_servers, which kimi doctor reports as IGNORED by the v2 engine", registered=True, ignored_by_engine=True)
    return V("PASS", "registered and not reported ignored (call not exercised)", registered=True)


def k8():
    req = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n"
    rc, out, _ = sh([BIN, "acp"], timeout=20, stdin=req)
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if j.get("id") == 1 and "result" in j:
            return V("PASS", "", protocolVersion=j["result"].get("protocolVersion"), agent=(j["result"].get("agentInfo") or {}))
    return V("FAIL" if rc != -1 else "BLIND", "no valid initialize result", out=out[:300])


def k9():
    try:
        d = json.loads(PIAUTH.read_text())
        exp = int(d["kimi-coding"]["expires"])
    except (OSError, ValueError, KeyError, TypeError):
        return V("BLIND", "auth.json unreadable or no kimi-coding.expires")
    left = exp / 1000 - time.time()
    return V("PASS" if left > 0 else "FAIL", "" if left > 0 else "token expired",
             expires_utc=datetime.datetime.fromtimestamp(exp / 1000, datetime.timezone.utc).isoformat(), seconds_left=int(left))


def k10():
    cred = list((KH / "credentials").glob("*.json")) if (KH / "credentials").is_dir() else None
    if cred is None:
        return V("BLIND", "credentials dir unreadable")
    if len(cred) < 2:
        return V("SKIP", f"subscription_2_not_logged_in (credential files={len(cred)}); operator login required")
    return V("SKIP", "second credential present; rerun K4 per-subscription is an operator-scheduled run")


def collect_static():
    rc, dout, _ = sh([BIN, "doctor"])
    return {"K1": k1(), "K2": k2(), "K3": k3(), "K6": k6(), "K7": k7(dout), "K8": k8(), "K9": k9(), "K10": k10()}


def main():
    EVID.mkdir(parents=True, exist_ok=True)
    rc, ver, _ = sh([BIN, "--version"])
    runs = [collect_static() for _ in range(N)]
    checks, nondet = {}, []
    for k in runs[0]:
        vs = [r[k]["verdict"] for r in runs]
        if len(set(vs)) != 1:
            nondet.append(k)
        checks[k] = dict(runs[0][k], iterations=vs, deterministic=len(set(vs)) == 1)
    checks["K4"] = k4()
    checks["K5"] = k5(checks["K4"])
    for k in nondet:
        checks[k]["verdict"] = "FAIL"; checks[k]["reason"] = "non-deterministic across 3 iterations"
    for k, v in checks.items():
        p = EVID / f"{k}.json"
        p.write_text(json.dumps(v, indent=2, sort_keys=True) + "\n")
        (EVID / f"{k}.json.sha256").write_text(hashlib.sha256(p.read_bytes()).hexdigest() + "\n")
    order = sorted(checks, key=lambda x: int(x[1:]))
    summ = {"captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(), "kimi_version": ver.strip(),
            "model_calls_budget": BUDGET, "n_iter_static": N, "checks": {k: checks[k] for k in order}}
    p = EVID / "summary.json"
    p.write_text(json.dumps(summ, indent=2, sort_keys=True) + "\n")
    dg = hashlib.sha256(p.read_bytes()).hexdigest()
    (EVID / "summary.json.sha256").write_text(dg + "\n")
    for k in order:
        print(f"  {k:4s} {checks[k]['verdict']:14s} {checks[k]['reason'][:110]}")
    print(f"  evidence: {EVID}\n  sha256  : {dg}")
    vs = {c["verdict"] for c in checks.values()}
    return 1 if "FAIL" in vs else 2 if "BLIND" in vs else 0


if __name__ == "__main__":
    sys.exit(main())
