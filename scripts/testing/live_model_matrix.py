#!/usr/bin/env python3
"""live_model_matrix.py — deterministic LIVE model-availability evidence (§11.4.50/§11.4.105/§11.4.262), GUARDED.

WHY THIS EXISTS
Ad-hoc curl calls are not evidence: they leave no artefact, are not repeatable, and cannot distinguish
"the model is down" from "the probe was wrong". This harness produces a MACHINE-READABLE evidence file
with, per model, N iterations, a content hash of each response, and a closed verdict.

GUARDS (fix of runbook blocker B3, 2026-12-08; shared with live_agent_harness.py via live_guard.py)
  * Every candidate model id is classified by scripts/lib/model_cost_policy.sh (§11.4.301); only `cheap` ids are
    probed. Expensive, unknown and `fable` ids are recorded REFUSED_TIER and never sent. The known 404 phantom
    `claude-sonnet-4-5` is removed from the candidate list. HELIX_ALLOW_EXPENSIVE_MODELS=1 set is a refusal.
  * Spend: every request reserves its projected cost in the ledger LM_LEDGER (required, OUTSIDE the repo,
    cap 20.00 USD hard maximum, LM_CAP may only lower it) and settles with the usage the provider REPORTED.
  * Window: requests start only inside 2026-12-08 19:50Z .. 23:50Z (20:50 .. 00:50 CET) and only when the
    request timeout ends before the window end. LM_FAKE_NOW_UTC is honoured only with LM_HERMETIC_TEST=1.
  * Evidence: LM_EVID_DIR (required, OUTSIDE the repo). Never under docs/qa any more.
  * Responder identity (§11.4.289(D)): per request the remote ip:port curl actually connected to
    (-w %{remote_ip}/%{remote_port}), the provider's own response id, reported model and usage; for the
    loopback proxy route the LISTENING process (pid, exe, exe sha256) is recorded before any probe, and a
    missing listener makes that route BLIND (never probed). A responder reporting a non-cheap model ends that
    provider with FAIL_COST_TIER.

CONTRACT
  PASS only when EVERY iteration is HTTP 200 with the same status/error class (§11.4.50: stable outcome, not
  identical bytes — an LLM samples) AND every iteration carries the provider's response id and reported model
  (otherwise PROVISIONAL). Missing credential => SKIP with the reason named.

EVIDENCE  $LM_EVID_DIR/<UTC>/matrix.json (+ .sha256) and matrix.tsv. Credential values are never stored.
EXIT  0 every probed model PASSED · 1 a FAIL · 2 BLIND · 3 refused by a guard, nothing probeable, or PROVISIONAL
ENV   LM_N_ITER (3) LM_TIMEOUT (45) LM_EVID_DIR LM_LEDGER LM_CAP LM_PI_AUTH LM_PROXY_URL LM_PROXY_KEY LM_CURL_BIN
Classification: universal (§11.4.17). Consumer data: the provider/model table below.
"""
from __future__ import annotations

import datetime
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import time
import urllib.parse

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import live_guard as G

N_ITER = int(os.environ.get("LM_N_ITER", "3"))
TIMEOUT = int(os.environ.get("LM_TIMEOUT", "45"))
PROXY = os.environ.get("LM_PROXY_URL", "http://127.0.0.1:41977/anthropic/v1/messages")
# UNCONFIRMED whether this is a real secret: the original harness sent this fixed string to the local
# multi-account proxy. It stays overridable and is REDACTED (sk- shape) from every stored artefact.
ANTH_PROXY_KEY = os.environ.get("LM_PROXY_KEY", "sk-ant-oat01-pi-multi-account-proxy")
KIMI_URL = "https://api.kimi.ai/coding/v1/messages"
CURL = os.environ.get("LM_CURL_BIN", "curl")
PROJECTED_IN, PROJECTED_OUT = 64, 8

# Candidates (consumer data). Each is classified at run time; only `cheap` ids are ever sent.
# `claude-sonnet-4-5` removed: recorded 404 phantom (plan item 1.1).
CLAUDE_MODELS = ["claude-haiku-4-5", "claude-sonnet-4-6", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-5"]
KIMI_MODELS = ["kimi-for-coding-highspeed", "kimi-for-coding", "k3", "k3-256k"]


def auth() -> dict:
    """Reads the credential file only to obtain header values in-process; nothing of it is printed or stored."""
    p = pathlib.Path(os.path.expanduser(os.environ.get("LM_PI_AUTH", "~/.pi/agent/auth.json")))
    try:
        d = json.loads(p.read_text())
        return d if isinstance(d, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def now():
    fake = os.environ.get("LM_FAKE_NOW_UTC")
    if fake:
        return datetime.datetime.fromisoformat(fake)
    return G.utcnow()


def probe(url: str, model: str, headers: dict) -> dict:
    body = json.dumps({"model": model, "max_tokens": PROJECTED_OUT,
                       "messages": [{"role": "user", "content": "Say OK"}]})
    cmd = [CURL, "-sS", "-m", str(TIMEOUT), "-w", "\n%{http_code} %{remote_ip} %{remote_port}", "-X", "POST", url,
           "-H", "content-type: application/json", "-H", "anthropic-version: 2023-06-01"]
    for k, v in headers.items():
        cmd += ["-H", f"{k}: {v}"]
    cmd += ["-d", body]
    t0 = time.time()
    started = G.iso(G.utcnow())
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=TIMEOUT + 10, check=False)
        raw = r.stdout
    except (OSError, subprocess.SubprocessError) as exc:
        return {"http": "?", "error_type": type(exc).__name__, "text": "", "ms": int((time.time() - t0) * 1000),
                "sha256": "", "raw_len": 0, "started_utc": started}
    payload, _, tail = raw.rpartition("\n")
    parts = tail.split()
    code = parts[0] if parts else "?"
    remote = f"{parts[1]}:{parts[2]}" if len(parts) >= 3 else None
    err_type, text, rid, rmodel, usage = "", "", None, None, None
    try:
        j = json.loads(payload)
        text = "".join(b.get("text", "") for b in j.get("content", []) if isinstance(b, dict))
        err_type = (j.get("error") or {}).get("type", "") if isinstance(j.get("error"), dict) else ""
        rid, rmodel, usage = j.get("id"), j.get("model"), j.get("usage")
    except (json.JSONDecodeError, TypeError, AttributeError):
        # A non-JSON body is a legitimate provider/proxy response; its length and hash still identify it.
        err_type = err_type or "non-json-body"
    return {"http": code, "error_type": err_type, "text": text, "ms": int((time.time() - t0) * 1000),
            "sha256": hashlib.sha256(payload.encode()).hexdigest(), "raw_len": len(payload),
            "remote": remote, "response_id": rid, "reported_model": rmodel, "usage": usage,
            "started_utc": started, "ended_utc": G.iso(G.utcnow()), "curl_stderr": G.redact(r.stderr)[-300:]}


def run() -> int:
    if os.environ.get("LM_FAKE_NOW_UTC") and os.environ.get("LM_HERMETIC_TEST") != "1":
        print("LM: REFUSED — LM_FAKE_NOW_UTC set outside LM_HERMETIC_TEST=1", file=sys.stderr)
        return 3
    if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
        print("LM: REFUSED — HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; cheap tier only (§11.4.301)", file=sys.stderr)
        return 3
    try:
        ev_raw = os.environ.get("LM_EVID_DIR") or ""
        led = os.environ.get("LM_LEDGER") or ""
        if not ev_raw or not led:
            raise G.GuardRefused("LM_EVID_DIR and LM_LEDGER are required (both outside the repository)")
        ev_base = G.assert_outside_repo(ev_raw)
        G.assert_outside_repo(led)
        ledger = G.Ledger(led, float(os.environ.get("LM_CAP", G.HARD_MAX_CAP_USD)))
        window = G.Window()
        window.check(now(), reserve_s=0)
    except (G.GuardRefused, ValueError) as e:
        print(f"LM: REFUSED — {e}", file=sys.stderr)
        return 3
    prices = G.Prices.load(HERE / "live_harness_prices.json")

    a = auth()
    kimi_tok = (a.get("kimi-coding") or {}).get("access")
    plan, refused = [], []
    for provider, models, ok, url in (("claude", CLAUDE_MODELS, "anthropic" in a, PROXY),
                                      ("kimi", KIMI_MODELS, bool(kimi_tok), KIMI_URL)):
        if not ok:
            refused.append({"provider": provider, "verdict": "SKIP", "reason": "credentials_absent (by name)"})
            continue
        for m in models:
            try:
                G.require_cheap(m)
            except G.TierRefused as e:
                refused.append({"provider": provider, "model": m, "verdict": "REFUSED_TIER", "reason": str(e)})
                continue
            hdr = {"x-api-key": ANTH_PROXY_KEY} if provider == "claude" else {"authorization": f"Bearer {kimi_tok}"}
            plan.append((provider, m, url, hdr))

    pu = urllib.parse.urlparse(PROXY)
    proxy_ident = G.listener_identity(pu.port) if pu.port else None
    if any(p[0] == "claude" for p in plan) and pu.hostname in ("127.0.0.1", "localhost") and proxy_ident is None:
        refused.append({"provider": "claude", "verdict": "BLIND", "reason": f"no process listens on proxy port {pu.port}"})
        plan = [p for p in plan if p[0] != "claude"]

    stamp = now().strftime("%Y%m%dT%H%M%SZ")
    evid = ev_base / stamp
    evid.mkdir(parents=True, exist_ok=False, mode=0o700)
    records, rows, stopped = [], [], set()
    for provider, model, url, hdrs in plan:
        iters = []
        for i in range(N_ITER):
            if provider in stopped:
                break
            try:
                window.check(now(), reserve_s=TIMEOUT + 10)
                proj, pst = prices.projected(model, PROJECTED_IN, PROJECTED_OUT)
                cid = f"lm:{stamp}:{os.getpid()}:{provider}:{model}:{i + 1}"
                ledger.reserve(cid, provider, model, proj, pst)
            except G.GuardRefused as e:
                stopped.add(provider)
                refused.append({"provider": provider, "model": model, "verdict": "REFUSED", "reason": str(e)})
                break
            it = probe(url, model, hdrs)
            u = G.usage_tokens(it.get("usage"))
            if u:
                ledger.settle(cid, prices.projected(model, *u)[0], "usage_reported")
            else:
                ledger.settle(cid, None, "usage_missing_projection_charged")
            iters.append(it)
            rm = it.get("reported_model")
            if rm:
                try:
                    G.require_cheap(rm)
                except G.TierRefused:
                    stopped.add(provider)
                    it["cost_tier_violation"] = rm
        if not iters:
            continue
        codes = [i["http"] for i in iters]
        errs = [i["error_type"] for i in iters]
        deterministic = len(set(codes)) == 1 and len(set(errs)) == 1
        if any(i.get("cost_tier_violation") for i in iters):
            verdict = "FAIL_COST_TIER"
        elif all(c == "200" for c in codes) and deterministic and len(iters) == N_ITER:
            verdict = "PASS" if all(i.get("response_id") and i.get("reported_model") for i in iters) else "PROVISIONAL"
        elif any(c == "200" for c in codes):
            verdict = "FAIL-FLAKY"
        else:
            verdict = "FAIL"
        rec = {"provider": provider, "model": model, "url": url, "n": len(iters), "codes": codes,
               "deterministic": deterministic, "verdict": verdict, "error_type": iters[0]["error_type"],
               "text": iters[0]["text"], "iterations": iters,
               "proxy_listener": proxy_ident if provider == "claude" else None}
        records.append(rec)
        rows.append((provider, model, verdict, "/".join(codes), str(deterministic), iters[0]["error_type"] or "-",
                     (iters[0]["text"] or "")[:24]))
        print(f"  {provider:8s} {model:30s} {verdict:14s} codes={'/'.join(codes):12s} remote={iters[0].get('remote')}")
    for r in refused:
        print(f"  {r['provider']:8s} {r.get('model', '-'):30s} {r['verdict']:14s} {r['reason']}")

    doc = {"captured_utc": G.iso(G.utcnow()), "n_iter": N_ITER, "records": records, "refused": refused,
           "hermetic_test": os.environ.get("LM_HERMETIC_TEST") == "1", "ledger": str(led),
           "cumulative_usd": round(ledger.cumulative(), 6), "harness_sha256": G.sha256_file(__file__)}
    (evid / "matrix.json").write_text(G.redact(json.dumps(doc, indent=2)) + "\n")
    (evid / "matrix.tsv").write_text(G.redact(
        "provider\tmodel\tverdict\tcodes\tdeterministic\terror_type\ttext\n" + "\n".join("\t".join(r) for r in rows) + "\n"))
    digest = G.sha256_file(evid / "matrix.json")
    (evid / "matrix.json.sha256").write_text(digest + "\n")
    print(f"\n  evidence: {evid}\n  sha256  : {digest}\n  ledger cumulative_usd={doc['cumulative_usd']}")
    vs = [r[2] for r in rows]
    if any(v.startswith("FAIL") for v in vs):
        return 1
    if any(r["verdict"] == "BLIND" for r in refused):
        return 2
    if not vs:
        return 3
    return 0 if all(v == "PASS" for v in vs) else 3


if __name__ == "__main__":
    sys.exit(run())
