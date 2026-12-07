#!/usr/bin/env python3
"""kimi_live_matrix.py — deterministic LIVE Kimi Code matrix K1..K10 (§11.4.289/§11.4.262/§11.4.50).

Verdicts (closed): PASS | FAIL | BLOCKED_QUOTA | PROVISIONAL | SKIP(reason) | BLIND.
  PROVISIONAL   = configuration/registration was observed but the runtime behaviour was NOT exercised
                  (K6 hook execution, K7 MCP call). Never a PASS (§11.4.226: evidence class below the layer).
  BLOCKED_QUOTA = the provider's own structured 429 quota error was captured and no assistant answer was; never a PASS.
  BLIND         = the instrument could not see (control needle failed / unknown input); never a PASS.
Budget: at most KM_CALL_BUDGET (default 1) tiny model call per run (K4); a non-integer budget is BLIND. The static
checks run N=3 times and must agree (§11.4.50). K4 is N=1 for the model path (the plan's 3-call K4 needs approval).

SIDE EFFECTS (honest): this harness invokes the real `kimi` CLI, which WRITES under ~/.kimi-code (credentials refresh,
sessions/, projects.json, updates/ when auto-update is on) and may use the network. It sets KIMI_CODE_NO_AUTO_UPDATE=1
and runs every kimi call from an EMPTY scratch cwd (no repo context loaded, no project-trust warning). Our own file
reads of ~/.kimi* are read-only; tokens are never printed or stored (redacted).
Evidence: <evid>/<Kn>.json + summary.json (+ .sha256 each). summary names harness sha256/commit, kimi binary path and
sha256, and every KM_* override. When ANY target override (KM_KIMI_BIN/KM_KIMI_HOME/KM_PI_AUTH/KM_PROJECT_ROOT) is set,
KM_EVID_DIR is mandatory and docs/qa is refused, so doubles can never write into the evidence tree.
  python3 kimi_live_matrix.py                       run the matrix
  python3 kimi_live_matrix.py --provisional-k4 OLD_K4.json SESSION_ID   relabel an old K4 record PROVISIONAL from kimi's
                                                    own wire.jsonl (offline, NO model call)
EXIT 0 no FAIL/BLIND  1 any FAIL  2 any BLIND (no FAIL)  3 refused (override without KM_EVID_DIR)
"""
from __future__ import annotations
import base64, datetime, hashlib, json, os, pathlib, re, subprocess, sys, tempfile, time

HOME = pathlib.Path.home()
ROOT = pathlib.Path(__file__).resolve().parents[2]
SELF = pathlib.Path(__file__).resolve()
BIN = os.environ.get("KM_KIMI_BIN", str(HOME / ".kimi-code/bin/kimi"))
KH = pathlib.Path(os.environ.get("KM_KIMI_HOME", str(HOME / ".kimi-code")))
PIAUTH = pathlib.Path(os.environ.get("KM_PI_AUTH", str(HOME / ".pi/agent/auth.json")))
PROJ = pathlib.Path(os.environ.get("KM_PROJECT_ROOT", str(ROOT)))
OVERRIDES = [k for k in ("KM_KIMI_BIN", "KM_KIMI_HOME", "KM_PI_AUTH", "KM_PROJECT_ROOT") if k in os.environ]
N = 3
SECRET = re.compile(r"(sk-[A-Za-z0-9_\-]{8,}|eyJ[A-Za-z0-9_\-\.]{20,}|Bearer\s+[A-Za-z0-9_\-\.]{8,}|(?:KEY|TOKEN)=\S+)")
SCRATCH = pathlib.Path(".")  # replaced in main() by an empty temp dir


def redact(s: str) -> str:
    return SECRET.sub("<redacted>", s).replace(str(HOME), "~")


def sha_file(p) -> str:
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return "UNREADABLE"


def sh(cmd, timeout=30, stdin=None):
    env = dict(os.environ, KIMI_CODE_NO_AUTO_UPDATE="1", KIMI_CODE_HOME=str(KH))
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=stdin, check=False,
                           cwd=str(SCRATCH), env=env)
        return r.returncode, redact(r.stdout), redact(r.stderr)
    except (OSError, subprocess.SubprocessError) as e:
        return -1, "", type(e).__name__


def read(p):
    try:
        return pathlib.Path(p).read_text()
    except OSError:
        return None


def V(verdict, reason="", **ev):
    return {"verdict": verdict, "reason": reason, "evidence": ev}


def jwt_claims(tok):
    try:
        p = tok.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))
    except (IndexError, ValueError, AttributeError):
        return {}


def own_cred(home):
    """(credential dict, path) of the first readable credential JSON under <home>/credentials, else (None, None)."""
    d = pathlib.Path(home) / "credentials"
    for f in sorted(d.glob("*.json")) if d.is_dir() else []:
        try:
            return json.loads(f.read_text()), f
        except (OSError, ValueError):
            continue
    return None, None


def to_s(v):
    v = int(v)
    return v / 1000 if v > 10**11 else v


def iso(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).isoformat()


# ------------------------------------------------------------------ checks
def k1(doctor):
    rc, out, _ = doctor
    if rc == -1 or "config.toml" not in out:  # control needle: doctor must name the file it checks
        return V("BLIND", "doctor output lacks control needle", rc=rc, out=out[:400])
    return V("PASS" if rc == 0 and "OK config.toml" in out else "FAIL", "", rc=rc, out=out[:600])


def k2():
    rc, out, _ = sh([BIN, "provider", "list"])
    if rc == -1:
        return V("BLIND", "cannot run kimi", rc=rc)
    return V("PASS" if "managed:kimi-code" in out else "FAIL", "", rc=rc, out=out[:300])


REGION_HOST = {"global": "kimi.ai", "mainland-cn": "kimi.com"}
OAUTH_REGION = {"auth.kimi.ai": "global", "auth.kimi.com": "mainland-cn"}
CLAIM_REGION = {"overseas": "global", "global": "global", "cn": "mainland-cn", "mainland-cn": "mainland-cn"}


def k3():
    cfg, reg = read(KH / "config.toml"), (read(KH / "region") or "").strip()
    if cfg is None:
        return V("BLIND", "config.toml unreadable")
    if '[providers."managed:kimi-code"]' not in cfg:  # control needle
        return V("BLIND", "provider section needle absent")
    m = re.search(r'base_url\s*=\s*"https?://([^/"]+)', cfg)
    if not m:
        return V("BLIND", "no base_url")
    # kimi 2.9.0 resolution order: env oauth host > configured oauth_host > token region claim > marker file.
    eff, src = None, None
    env_host = os.environ.get("KIMI_CODE_OAUTH_HOST") or os.environ.get("KIMI_OAUTH_HOST")
    for cand, name in ((env_host, "env"), ((re.search(r'oauth_host\s*=\s*"https?://([^/"]+)', cfg) or [None, None])[1], "config oauth_host")):
        if cand and cand in OAUTH_REGION:
            eff, src = OAUTH_REGION[cand], name
            break
    if eff is None:
        cred, _ = own_cred(KH)
        claim = jwt_claims((cred or {}).get("access_token", "")).get("region")
        if claim in CLAIM_REGION:
            eff, src = CLAIM_REGION[claim], "token region claim"
    if eff is None and reg in REGION_HOST:
        eff, src = reg, "region marker file"
    if eff is None:
        return V("BLIND", "no resolvable effective region", marker=reg)
    host, want = m.group(1), REGION_HOST[eff]
    ok = host == want or host.endswith("." + want)
    ev = {"effective_region": eff, "source": src, "base_url_host": host}
    if reg in REGION_HOST and reg != eff:
        ev["warn_stale_region_marker"] = f"marker file says {reg} but kimi resolves {eff} via {src}; matters only when logged out"
    return V("PASS" if ok else "FAIL", "" if ok else f"effective region {eff} expects *.{want} but base_url host={host}", **ev)


def hook_blocks(cfg):
    blocks, cur = [], None
    for line in cfg.splitlines():
        if line.startswith("["):
            cur = [] if line.strip() == "[[hooks]]" else None
            if cur is not None:
                blocks.append(cur)
        elif cur is not None:
            cur.append(line)
    return ["\n".join(b) for b in blocks]


def k6():
    cfg = read(KH / "config.toml")
    if cfg is None:
        return V("BLIND", "config unreadable")
    blocks = hook_blocks(cfg)
    gated = [b for b in blocks if re.search(r"^\s*command\s*=.*(jev-gate|label-sync)", b, re.M)]
    if not gated:
        return V("FAIL", "no [[hooks]] block whose command runs jev-gate/label-sync", hook_blocks=len(blocks))
    return V("PROVISIONAL", "hook registered in config only; execution (a hook log entry) is UNPROVEN and needs a model call (needs_operator_approval)",
             hook_blocks=len(blocks), gated_blocks=len(gated))


def has_jev(obj):
    if isinstance(obj, dict):
        for k in ("mcpServers", "servers", "mcp_servers"):
            if isinstance(obj.get(k), dict) and "jev" in obj[k]:
                return True
        return "jev" in obj and isinstance(obj["jev"], dict)
    return False


def k7(doctor):
    rc, dout, _ = doctor
    cfg = read(KH / "config.toml")
    if cfg is None or "OK config.toml" not in dout:  # needle: doctor parsed the config
        return V("BLIND", "config/doctor needle absent")
    found = []
    for p in (KH / "mcp.json", PROJ / ".mcp.json", PROJ / ".kimi-code" / "mcp.json"):
        t = read(p)
        try:
            if t and has_jev(json.loads(t)):
                found.append(p.name if p.parent == KH else str(p.relative_to(PROJ)) if PROJ in p.parents else p.name)
        except ValueError:
            pass
    if found:
        return V("PROVISIONAL", f"jev registered in {found}; MCP call not exercised (needs a model call)", locations=found)
    ign = re.search(r"ignored by the v2 engine:\s*([^\n]+)", dout)
    ignored_keys = [k.strip(" .") for k in re.split(r"[,\s]+", ign.group(1))] if ign else []
    if "[mcp_servers.jev]" in cfg and "mcp_servers" in ignored_keys:
        return V("FAIL", "jev MCP registered under mcp_servers, which kimi doctor reports as IGNORED by the v2 engine; not in mcp.json locations",
                 registered_in="config.toml mcp_servers", ignored_by_engine=True)
    if "[mcp_servers.jev]" in cfg:
        return V("PROVISIONAL", "registered in config.toml mcp_servers and not reported ignored; call not exercised", registered_in="config.toml")
    return V("FAIL", "jev MCP not registered in any location the v2 engine reads")


def k8():
    req = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n"
    rc, out, _ = sh([BIN, "acp"], timeout=20, stdin=req)
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if isinstance(j, dict) and j.get("id") == 1 and "result" in j and "error" not in j:
            return V("PASS", "", protocolVersion=(j["result"] or {}).get("protocolVersion"), agent=(j["result"] or {}).get("agentInfo") or {})
    return V("FAIL" if rc != -1 else "BLIND", "no valid initialize result (error reply or none)", out=out[:300])


def k9():
    cred, path = own_cred(KH)
    if cred is None:
        return V("BLIND", "Kimi Code's own credential unreadable")
    info = {}
    try:
        pa = json.loads(PIAUTH.read_text())["kimi-coding"]["expires"]
        info["pi_copy_expires_utc"] = iso(to_s(pa))
        info["pi_copy_note"] = "informational only: pi's own copy of the token, not Kimi Code's credential"
    except (OSError, ValueError, KeyError, TypeError):
        pass
    try:
        exp = to_s(cred["expires_at"])
    except (KeyError, ValueError, TypeError):
        return V("BLIND", "no expires_at in credential")
    refresh = bool(cred.get("refresh_token"))
    expired = exp < time.time()
    ev = dict(info, access_expires_utc=iso(exp), access_expired=expired, refresh_token_present=refresh,
              last_refresh_utc=iso(path.stat().st_mtime), refresh_usable="UNKNOWN without a network call")
    if refresh or not expired:
        return V("PASS", "credential present with refresh token (or unexpired access); refreshability itself not proven", **ev)
    return V("FAIL", "access token expired and no refresh token", **ev)


def k10():
    mainc, _ = own_cred(KH)
    uid = jwt_claims((mainc or {}).get("access_token", "")).get("user_id")
    sibs = sorted(p for p in KH.parent.glob(KH.name + "-*") if p.is_dir())
    if not sibs:
        return V("SKIP", "no_second_account: no sibling kimi homes found; operator login required for a second subscription")
    notes = []
    for s in sibs:
        c, _ = own_cred(s)
        if c is None:
            notes.append(f"{s.name}: no readable credential")
            continue
        cl = jwt_claims(c.get("access_token", ""))
        try:
            exp = iso(to_s(c["expires_at"]))
        except (KeyError, ValueError, TypeError):
            exp = "unknown"
        if uid and cl.get("user_id") == uid:
            notes.append(f"{s.name}: same user_id as main (not a second subscription)")
        else:
            notes.append(f"{s.name}: credential for a different user_id than main; access token expired/expires {exp}; refresh usable UNKNOWN without a network call")
    return V("SKIP", "second-account rerun is operator-scheduled; " + "; ".join(notes), siblings=[s.name for s in sibs])


def assistant_said_ok(out):
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if isinstance(j, dict) and j.get("role") == "assistant" and str(j.get("content", "")).strip().strip(".") == "OK":
            return True
    return False


def wire_fields(sid):
    for f in KH.glob(f"sessions/*/{sid}/agents/main/wire.jsonl"):
        w = {}
        for line in (read(f) or "").splitlines():
            try:
                j = json.loads(line)
            except ValueError:
                continue
            if j.get("type") == "usage.record":
                w["model"], w["usage"] = j.get("model"), j.get("usage")
            elif j.get("type") == "turn.ended":
                w["request_id"], w["reason"], w["reply_model"] = j.get("requestId"), j.get("reason"), j.get("replyModel")
        return w
    return {}


def error_quota(out):
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        e = j.get("error") if isinstance(j, dict) else None
        if j.get("type") == "error" or isinstance(e, dict):
            e = e if isinstance(e, dict) else j
            et = str(e.get("type", ""))
            if e.get("status") == 429 or re.search(r"quota|rate_limit", et, re.I):
                return et or "429"
    return None


def endpoint():
    m = re.search(r'base_url\s*=\s*"([^"]+)"', read(KH / "config.toml") or "")
    return m.group(1) if m else "UNKNOWN"


def k4(budget):
    if budget is None:
        return V("BLIND", "KM_CALL_BUDGET is not an integer")
    if budget < 1:
        return V("SKIP", "call_budget_zero")
    rc, out, err = sh([BIN, "-p", "Reply with the single word OK", "--output-format", "stream-json"], timeout=240)
    sid = (re.search(r'"session_id"\s*:\s*"([^"]+)"', out) or [None, None])[1]
    ev = {"rc": rc, "calls": 1, "captured": (out + err)[:800], "session_id": sid, "endpoint": endpoint(),
          "kimi_bin": BIN.replace(str(HOME), "~"), "kimi_bin_sha256": sha_file(BIN), "wire": wire_fields(sid) if sid else {},
          "determinism": "single call under budget; N=1 for model path"}
    if rc == 0 and assistant_said_ok(out):  # success is decided FIRST; stderr noise cannot turn it into a quota block
        return V("PASS", "", **ev)
    q = error_quota(out)
    if q:
        return V("BLOCKED_QUOTA", "provider structured quota/429 error captured, no assistant answer", error_type=q, **ev)
    if rc == -1:
        return V("BLIND", "kimi not runnable", **ev)
    return V("FAIL", "no assistant OK and no structured quota error", **ev)


def k5(k4v):
    if k4v["verdict"] == "BLOCKED_QUOTA":
        return V("BLOCKED_QUOTA", "derived from K4's captured quota error; no extra call", error_type=k4v["evidence"].get("error_type"))
    return V("SKIP", "call_budget_1_per_run")


def collect_static():
    doc = sh([BIN, "doctor"])
    return {"K1": k1(doc), "K2": k2(), "K3": k3(), "K6": k6(), "K7": k7(doc), "K8": k8(), "K9": k9(), "K10": k10()}


def provisional_k4(old_path, sid):
    old = json.loads(pathlib.Path(old_path).read_text())
    cap = (old.get("evidence") or {}).get("captured", "")
    return V("PROVISIONAL", "committed K4 PASS was produced by an earlier, looser harness with no producer identity; corroborated offline from kimi's own wire.jsonl; not VERIFIED until K4 is re-run with the fixed harness",
             original_verdict=old.get("verdict"), offline_rescore_assistant_ok=assistant_said_ok(cap),
             wire=wire_fields(sid), session_id=sid, model_call_made_this_round=False,
             kimi_bin_sha256=sha_file(BIN), harness_sha256=sha_file(SELF))


def main():
    global SCRATCH
    if len(sys.argv) >= 4 and sys.argv[1] == "--provisional-k4":
        print(json.dumps(provisional_k4(sys.argv[2], sys.argv[3]), indent=2, sort_keys=True))
        return 0
    evid_env = os.environ.get("KM_EVID_DIR")
    if OVERRIDES and not evid_env:
        print(f"REFUSED: target override {OVERRIDES} requires KM_EVID_DIR (doubles must never write into docs/qa)", file=sys.stderr)
        return 3
    evid = pathlib.Path(evid_env) if evid_env else ROOT / "docs/qa/kimi_live" / datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    try:
        budget = int(os.environ.get("KM_CALL_BUDGET", "1"))
    except ValueError:
        budget = None
    evid.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="kimi_matrix_cwd_") as td:
        SCRATCH = pathlib.Path(td)
        _, ver, _ = sh([BIN, "--version"])
        runs = [collect_static() for _ in range(N)]
        checks, nondet = {}, []
        for k in runs[0]:
            vs = [r[k]["verdict"] for r in runs]
            if len(set(vs)) != 1:
                nondet.append(k)
            checks[k] = dict(runs[0][k], iterations=vs, deterministic=len(set(vs)) == 1)
        for k in nondet:
            checks[k]["verdict"], checks[k]["reason"] = "FAIL", "non-deterministic across 3 iterations: " + "/".join(checks[k]["iterations"])
        checks["K4"] = k4(budget)
        checks["K5"] = k5(checks["K4"])
    order = sorted(checks, key=lambda x: int(x[1:]))
    for k in order:
        p = evid / f"{k}.json"
        p.write_text(json.dumps(checks[k], indent=2, sort_keys=True) + "\n")
        (evid / f"{k}.json.sha256").write_text(sha_file(p) + "\n")
    try:
        commit = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], capture_output=True, text=True, check=False).stdout.strip() or "UNKNOWN"
    except OSError:
        commit = "UNKNOWN"
    summ = {"captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(), "harness_sha256": sha_file(SELF), "harness_commit": commit,
            "kimi_bin": BIN.replace(str(HOME), "~"), "kimi_bin_sha256": sha_file(BIN), "kimi_version": ver.strip(), "overrides": OVERRIDES,
            "model_calls_budget": os.environ.get("KM_CALL_BUDGET", "1"), "n_iter_static": N,
            "k4_qualifier": "N=1 model call; plan's 3-run determinism for K4 not met" if checks["K4"]["verdict"] in ("PASS", "BLOCKED_QUOTA") else "no model call made",
            "checks": {k: checks[k] for k in order}}
    p = evid / "summary.json"
    p.write_text(json.dumps(summ, indent=2, sort_keys=True) + "\n")
    dg = sha_file(p)
    (evid / "summary.json.sha256").write_text(dg + "\n")
    for k in order:
        print(f"  {k:4s} {checks[k]['verdict']:14s} {checks[k]['reason'][:110]}")
    print(f"  evidence: {evid}\n  sha256  : {dg}")
    vs = {c["verdict"] for c in checks.values()}
    return 1 if "FAIL" in vs else 2 if "BLIND" in vs else 0


if __name__ == "__main__":
    sys.exit(main())
