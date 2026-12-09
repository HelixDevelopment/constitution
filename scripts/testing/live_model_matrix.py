#!/usr/bin/env python3
"""live_model_matrix.py — deterministic LIVE model-availability evidence (§11.4.50/§11.4.105/§11.4.262), GUARDED.

WHY THIS EXISTS
Ad-hoc curl calls are not evidence: they leave no artefact, are not repeatable, and cannot distinguish
"the model is down" from "the probe was wrong". This harness produces a MACHINE-READABLE evidence file
with, per model, N iterations, a content hash of each response, and a closed verdict.

This file SUPERSEDES the unguarded variant of the same path (no window, no ledger, no tier check, evidence in
docs/qa). Run it only from a checkout that carries this guarded version.

GUARDS (round 3 after review NO-GO rounds 1 and 2; shared with live_agent_harness.py via live_guard.py)
  * Window config: ONE tracked file, scripts/testing/live_window.json (window, total cap, sub-caps, maximum
    call counts, approved ids, providers, endpoints, evidence base). LIVE_WINDOW_CONFIG is honoured only with
    LM_HERMETIC_TEST=1, where it is required. In live mode EVERY LH_*/LM_*/LIVE_* variable outside the documented
    live set (LM_N_ITER, LM_TIMEOUT, LM_PI_AUTH, LM_PROXY_URL, LM_PROXY_KEY, LH_CLAUDE_ALIAS[_SCOPE]) is refused
    before anything runs.
  * Spend: ONE ledger per window, <evidence_base>/spend.jsonl, shared with the agent harness (same sub-caps and
    call counts: the window's single Kimi call is one call across BOTH tools; whichever tool runs first spends it,
    the other reports REFUSED for Kimi). Charge = max(usage cost, projection). Hash-chained and anchored outside
    the evidence base (see live_agent_harness.py).
  * Models: only ids in the window's approved allowlist that also classify `cheap` (clean-environment classifier
    with control needles) are sent. Others are recorded REFUSED_TIER and never sent.
  * Claude: excluded unless the SAME gate as the harness is open (LH_CLAUDE_ALIAS in LH_CLAUDE_ALIAS_SCOPE) AND
    LM_PROXY_KEY is set (no default key in source). Kimi: at most the window's maximum call count (1).
  * LM_N_ITER 1..3, LM_TIMEOUT 5..120 s; the window is checked per request with the request budget. PASS needs
    N >= 3 iterations (§11.4.50): Kimi's single allowed call is PROVISIONAL at best.
  * curl: live mode runs the absolute curl found on /usr/bin:/bin (its realpath and sha256 are recorded), with
    `-q` FIRST (no ~/.curlrc or CURL_HOME), in an ALLOWLISTED environment (no proxy variables, no credentials).
    UNCONFIRMED: KIMI_URL below is the endpoint observed in earlier ad-hoc use; it is not documented by the
    provider for this client and is recorded, not asserted.
  * Secrets never in argv: headers reach curl through `-K -` on stdin. Token values read from the auth file are
    registered for redaction.
  * Responder identity (§11.4.289(D)): the remote ip:port curl connected to must be a declared provider address
    (or a registered real proxy) for PASS; the provider's response id and reported model are recorded; a
    responder reporting an unapproved or non-cheap model ends that provider with FAIL_COST_TIER.
  * SIGINT/SIGTERM/SIGHUP kill the in-flight curl group, record CANCELLED and stop; <ledger>.STOP refuses
    every further request.
  * LM_HERMETIC_TEST=1 (tests only) requires LM_CURL_BIN inside tests/testing/fixtures, LM_PI_AUTH and a test
    window config; it is the only mode honouring LM_FAKE_NOW_UTC. In live mode LM_CURL_BIN is refused.

CONTRACT
  PASS only when EVERY planned iteration is HTTP 200 with the same status/error class AND carries the provider's
  response id and reported model AND a declared provider endpoint; otherwise PROVISIONAL. A model stopped by a
  guard is REFUSED (never FAIL-FLAKY).

EVIDENCE  <evidence_base>/matrix/<UTC>_<pid>/matrix.json (+ .sha256) and matrix.tsv. Credential values are never stored.
EXIT  0 every probed model PASSED · 1 a FAIL · 2 BLIND · 3 refused, cancelled, nothing probeable, or PROVISIONAL
ENV   LM_N_ITER (3) LM_TIMEOUT (45) LM_PI_AUTH (~/ = passwd home) LM_PROXY_URL LM_PROXY_KEY; hermetic only:
      LM_CURL_BIN, LM_FAKE_NOW_UTC, LIVE_WINDOW_CONFIG.
INVOKE (operator, live): env -i PATH=/usr/bin:/bin LANG=C.UTF-8 python3 scripts/testing/live_model_matrix.py
EVIDENCE FILES are 0600 in 0700 directories.
Classification: universal (§11.4.17). Consumer data: the candidate table below and live_window.json.
"""
from __future__ import annotations

import hashlib
import json
import os
import pathlib
import signal
import subprocess
import sys
import time
import urllib.parse

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import live_guard as G

PROJECTED_IN, PROJECTED_OUT = 64, 8
KIMI_URL = "https://api.kimi.ai/coding/v1/messages"
DEFAULT_PROXY = "http://127.0.0.1:41977/anthropic/v1/messages"
# Candidates (consumer data). Each is checked against the window allowlist and the classifier at run time.
# `claude-sonnet-4-5` removed: recorded 404 phantom (plan item 1.1).
CLAUDE_MODELS = ["claude-haiku-4-5", "claude-sonnet-4-6", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-5"]
KIMI_MODELS = ["kimi-for-coding-highspeed", "kimi-for-coding", "k3", "k3-256k"]

STATE = {"cancelled": None, "current": None}


def _kill(p):
    if p is not None and p.poll() is None and isinstance(p.pid, int) and p.pid > 1:  # §11.4.263
        try:
            os.killpg(p.pid, signal.SIGKILL)  # start_new_session=True: pgid == pid
        except (ProcessLookupError, PermissionError):
            pass


def _on_signal(signum, _frame):
    STATE["cancelled"] = signal.Signals(signum).name
    _kill(STATE["current"])


def auth(path) -> dict:
    """Reads the credential file only to obtain header values in-process; nothing of it is printed or stored."""
    try:
        d = json.loads(pathlib.Path(path).read_text())
        return d if isinstance(d, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def _curl_quote(v: str) -> str:
    return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'


# F-1 (round 6): the provider-controlled iteration fields that are later hashed, joined or used as evidence ids
PROVIDER_STR_FIELDS = ("error_type", "response_id", "text")


def probe(curl: str, url: str, model: str, headers: dict, timeout: float, env: dict) -> dict:
    body = json.dumps({"model": model, "max_tokens": PROJECTED_OUT, "messages": [{"role": "user", "content": "Say OK"}]})
    # N9: -q FIRST, so ~/.curlrc / CURL_HOME (proxies, extra headers, trace files with the token) never apply
    cmd = [curl, "-q", "-sS", "-m", str(int(timeout)), "-K", "-", "-w", "\n%{http_code} %{remote_ip} %{remote_port}",
           "-X", "POST", url, "-H", "content-type: application/json", "-H", "anthropic-version: 2023-06-01",
           "-d", body]
    cfg = "".join(f"header = {_curl_quote(f'{k}: {v}')}\n" for k, v in headers.items())  # F8: never in argv
    t0, started = time.time(), G.iso(G.utcnow())
    try:
        p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                             encoding="utf-8", errors="replace", start_new_session=True, env=env)
        STATE["current"] = p
        try:
            raw, err = p.communicate(input=cfg, timeout=timeout + 10)
        except subprocess.TimeoutExpired:
            _kill(p)
            try:
                raw, err = p.communicate(timeout=10)
            except subprocess.TimeoutExpired:  # a detached grandchild holds the pipes (F18a)
                for st in (p.stdout, p.stderr):
                    if st:
                        st.close()
                p.wait(timeout=10)
                raw, err = "", "timeout: pipes held after kill"
    except (OSError, subprocess.SubprocessError) as exc:
        return {"http": "?", "error_type": type(exc).__name__, "text": "", "ms": int((time.time() - t0) * 1000),
                "sha256": "", "raw_len": 0, "started_utc": started, "argv": cmd}
    finally:
        STATE["current"] = None
    payload, _, tail = (raw or "").rpartition("\n")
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
        err_type = err_type or "non-json-body"
    return {"http": code, "error_type": err_type, "text": text, "ms": int((time.time() - t0) * 1000),
            "sha256": hashlib.sha256(payload.encode()).hexdigest(), "raw_len": len(payload),
            "remote": remote, "response_id": rid, "reported_model": rmodel, "usage": usage, "argv": cmd,
            "started_utc": started, "ended_utc": G.iso(G.utcnow()), "curl_stderr": G.redact(err or "")[-300:]}


def setup():
    """-> dict of validated settings, or raises GuardRefused."""
    hermetic = os.environ.get("LM_HERMETIC_TEST") == "1"
    if not hermetic:
        bad = G.live_env_refusals()
        if bad:
            raise G.GuardRefused(f"live mode does not honour {bad}: unset them (only {sorted(G.LIVE_ALLOWED)} are read; "
                                 "the real curl from /usr/bin:/bin is used)")
    fake = os.environ.get("LM_FAKE_NOW_UTC")
    if fake and not hermetic:
        raise G.GuardRefused("LM_FAKE_NOW_UTC set outside LM_HERMETIC_TEST=1")
    if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
        raise G.GuardRefused("HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; cheap tier only (§11.4.301)")
    cfg = G.WindowConfig.load(hermetic, "LIVE_WINDOW_CONFIG")
    cf = os.environ.get("LM_FAKE_CLOCK_FILE") if hermetic else None  # P10: deterministic hermetic clock
    s = {"hermetic": hermetic, "cfg": cfg,
         "clock": G.Clock(G._ts(fake, "LM_FAKE_NOW_UTC") if fake else None, cf if (fake and cf) else None),
         "n_iter": G.parse_int(os.environ.get("LM_N_ITER", "3"), "LM_N_ITER", 1, 3),
         "timeout": G.parse_seconds(os.environ.get("LM_TIMEOUT", "45"), "LM_TIMEOUT", 5, 120)}
    if hermetic:
        cb = os.environ.get("LM_CURL_BIN")
        if not cb or not os.environ.get("LM_PI_AUTH"):
            raise G.GuardRefused("hermetic mode requires LM_CURL_BIN (a fixture) and LM_PI_AUTH (a test file)")
        s["curl"] = G.confine_binary(cb, True, "curl")
        s["auth_path"] = os.environ["LM_PI_AUTH"]
    else:
        s["curl"] = os.path.realpath(G.assert_trusted_tool(G.tool_path("curl")))  # P9
        s["auth_path"] = str(G.expand_declared(os.environ.get("LM_PI_AUTH", "~/.pi/agent/auth.json")))
        ok, why = G.clock_synchronised()
        if not ok:
            raise G.GuardRefused(f"host clock not proven synchronised ({why})")
    ok_t, det_t = G.tier_self_check()
    if not ok_t:
        raise G.GuardRefused(f"cost-policy classifier failed its control needles {det_t}: BLIND")
    s["curl_pin"] = G.pin_file(s["curl"])  # P5: the realpath executed is the file hashed
    s["curl_sha256"] = s["curl_pin"]["sha256"]
    s["env"] = G.child_env(cfg, None, hermetic)
    s["window"] = cfg.window()
    s["ledger"] = G.Ledger(cfg)
    return s


def run() -> int:
    for sg in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sg, _on_signal)
    try:
        s = setup()
    except G.GuardRefused as e:
        print(f"LM: REFUSED — {e}", file=sys.stderr)
        return 3
    cfg, ledger, window, n_iter, timeout = s["cfg"], s["ledger"], s["window"], s["n_iter"], s["timeout"]

    def now():
        return s["clock"].now()

    prices = G.Prices.load(HERE / "live_harness_prices.json")
    a = auth(s["auth_path"])
    kimi_tok = (a.get("kimi-coding") or {}).get("access")
    G.register_secret(kimi_tok)
    proxy_key = os.environ.get("LM_PROXY_KEY") or ""
    G.register_secret(proxy_key)
    proxy = os.environ.get("LM_PROXY_URL", DEFAULT_PROXY)
    alias, gate_why = G.claude_gate()
    plan, refused = [], []
    for agent, models, url, prov in (("claude", CLAUDE_MODELS, proxy, "anthropic"), ("kimi", KIMI_MODELS, KIMI_URL, "kimi")):
        if agent == "claude" and not alias:
            refused.append({"provider": agent, "verdict": "BLOCKED_BY_DESIGN", "reason": gate_why})
            continue
        if agent == "claude" and not proxy_key:
            refused.append({"provider": agent, "verdict": "SKIP", "reason": "LM_PROXY_KEY not set (by name)"})
            continue
        if agent == "kimi" and not kimi_tok:
            refused.append({"provider": agent, "verdict": "SKIP", "reason": "credentials_absent (kimi-coding.access, by name)"})
            continue
        for m in models:
            try:
                G.require_cheap(m, cfg.approved[agent])
            except G.GuardRefused as e:
                refused.append({"provider": agent, "model": m, "verdict": "REFUSED_TIER", "reason": str(e)})
                continue
            hdr = {"x-api-key": proxy_key} if agent == "claude" else {"authorization": f"Bearer {kimi_tok}"}
            plan.append((agent, prov, m, url, hdr))

    pu = urllib.parse.urlparse(proxy)
    claude_planned = any(p[0] == "claude" for p in plan)
    proxy_ident = G.listener_identity(pu.port) if (pu.port and claude_planned) else None
    if claude_planned and pu.hostname in ("127.0.0.1", "localhost") and proxy_ident is None:
        refused.append({"provider": "claude", "verdict": "BLIND", "reason": f"no process listens on proxy port {pu.port}"})
        plan = [p for p in plan if p[0] != "claude"]

    stamp = now().strftime("%Y%m%dT%H%M%SZ")
    evid = cfg.evidence_base / "matrix" / f"{stamp}_{os.getpid()}"
    if evid.exists():
        print(f"LM: REFUSED — evidence directory {evid} already exists", file=sys.stderr)
        return 3
    G.secure_mkdir(evid)
    records, rows, stopped = [], [], set()
    for agent, prov, model, url, hdrs in plan:
        expected = G.resolve_endpoint_ips(cfg.endpoints.get(prov, []), s["hermetic"])
        planned_n = min(n_iter, cfg.agent_max_calls[agent])
        iters, stop_reason = [], None
        for i in range(planned_n):
            if agent in stopped or STATE["cancelled"]:
                stop_reason = f"cancelled: {STATE['cancelled']}" if STATE["cancelled"] else "provider stopped"
                break
            try:
                window.check(now(), reserve_s=timeout + 10)
                proj, pst = prices.projected(model, PROJECTED_IN, PROJECTED_OUT)
                cid = f"lm:{stamp}:{os.getpid()}:{agent}:{model}:{i + 1}"
                ledger.reserve(cid, agent, model, proj, pst)
            except G.GuardRefused as e:
                stopped.add(agent)
                stop_reason = str(e)
                break
            # Round 6 (F-1): the ONE post-reservation envelope. Any fault after the reservation is recorded on the
            # iteration as post_call_error (verdict BLIND); the settle runs in `finally`, exactly once.
            it = {"http": "000", "error_type": None, "text": None, "remote": None}
            u = None
            try:
                it = probe(s["curl"], url, model, hdrs, timeout, s["env"])
                if not G.pin_unchanged(s["curl_pin"]):
                    it["curl_changed"] = True
                rm = it.get("reported_model")
                if rm is not None and not isinstance(rm, str):
                    raise TypeError(f"reported model is a {type(rm).__name__}, not a string")
                for fk in PROVIDER_STR_FIELDS:  # F-1: every provider-controlled field later hashed/joined is a str
                    fv = it.get(fk)
                    if fv is not None and not isinstance(fv, str):
                        raise TypeError(f"provider field {fk} is a {type(fv).__name__}, not a string")
                try:
                    u = G.usage_tokens(it.get("usage"))
                except G.GuardRefused as e:
                    u, it["cost_error"] = None, str(e)
                if rm:
                    try:
                        G.require_cheap(rm, cfg.approved[agent])
                    except G.GuardRefused:
                        stopped.add(agent)
                        it["cost_tier_violation"] = rm
            except Exception as e:  # noqa: BLE001 — never a crash between a sent call and its settle
                it["post_call_error"] = f"{type(e).__name__}: {G.redact(str(e))[:300]}"
                stopped.add(agent)
                for fk in PROVIDER_STR_FIELDS + ("reported_model",):  # F-1: never leave a poisoned value behind
                    fv = it.get(fk)
                    if fv is not None and not isinstance(fv, str):
                        it[fk] = f"<non-string {type(fv).__name__}>"
            finally:
                st = G.settle_usage(ledger, prices, cid, model, u)  # P2: the one never-raising settle path
                it["charged_usd"], it["settle_basis"], it["settled"] = st["charged_usd"], st["basis"], st["settled"]
                if st["cost_error"]:
                    it["cost_error"] = st["cost_error"]
                if STATE["cancelled"]:
                    it["cancelled"] = STATE["cancelled"]
                iters.append(it)
        if not iters:
            refused.append({"provider": agent, "model": model, "verdict": "REFUSED", "reason": stop_reason or "no request"})
            continue
        codes = [str(i.get("http")) for i in iters]
        errs = [i.get("error_type") for i in iters]
        deterministic = len(set(codes)) == 1 and len(set(errs)) == 1

        def ident_ok(it, expected=expected):
            ip = G.endpoint_ip(it["remote"]) if it.get("remote") else None
            if ip is None or it.get("curl_changed"):
                return False
            if ip in expected:
                return True
            return bool(proxy_ident and ip.startswith("127.") and proxy_ident.get("exe_sha256") in cfg.registered_proxies)

        identity = all(ident_ok(i) for i in iters)
        if any(i.get("post_call_error") for i in iters):
            verdict = "BLIND"  # F-1: a fault after a sent call; settled and recorded, never a crash
        elif any(i.get("cost_tier_violation") for i in iters):
            verdict = "FAIL_COST_TIER"
        elif any(i.get("cancelled") for i in iters):
            verdict = "CANCELLED"
        elif any(i.get("cost_error") for i in iters):
            verdict = "FAIL"  # P2: a usage report that cannot be priced is a failure, recorded, never a Traceback
        elif len(iters) < planned_n:
            verdict = "REFUSED"  # F13: stopped by a guard, never called flaky
        elif all(c == "200" for c in codes) and deterministic:
            # N10: PASS needs the §11.4.50 N >= 3 bar; Kimi's single allowed call is therefore PROVISIONAL at best
            verdict = ("PASS" if identity and len(iters) >= 3
                       and all(i.get("response_id") and i.get("reported_model") for i in iters) else "PROVISIONAL")
        elif any(c == "200" for c in codes):
            verdict = "FAIL-FLAKY"
        else:
            verdict = "FAIL"
        rec = {"provider": agent, "model": model, "url": url, "n": len(iters), "planned_n": planned_n,
               "codes": codes, "deterministic": deterministic, "verdict": verdict, "stop_reason": stop_reason,
               "error_type": iters[0].get("error_type"), "text": iters[0].get("text"), "iterations": iters,
               "expected_endpoint_ips": sorted(expected), "identity_ok": identity,
               "proxy_listener": proxy_ident if agent == "claude" else None}
        records.append(rec)
        rows.append((agent, model, verdict, "/".join(codes), str(deterministic), str(iters[0].get("error_type") or "-"),
                     G.redact(str(iters[0].get("text") or ""))[:24]))  # R5/Q3: redact BEFORE truncating
        print(f"  {agent:8s} {model:30s} {verdict:14s} codes={'/'.join(codes):12s} remote={iters[0].get('remote')}")
    for r in refused:
        print(f"  {r['provider']:8s} {r.get('model', '-'):30s} {r['verdict']:17s} {r['reason']}")

    doc = {"captured_utc": G.iso(G.utcnow()), "n_iter": n_iter, "records": records, "refused": refused,
           "hermetic_test": s["hermetic"], "window_id": cfg.window_id,
           "curl": {"path": s["curl"], "sha256": s["curl_sha256"]}, "child_env_names": sorted(s["env"]), "ledger": str(cfg.ledger_path),
           "cancelled_by": STATE["cancelled"], "cumulative_usd": round(ledger.cumulative(), 6),
           "harness_sha256": G.sha256_file(__file__), "guard_sha256": G.sha256_file(G.__file__)}
    G.write_private(evid / "matrix.json", G.dumps_redacted(doc, indent=2) + "\n")  # R5/Q3: object, not text
    G.write_private(evid / "matrix.tsv", G.redact(
        "provider\tmodel\tverdict\tcodes\tdeterministic\terror_type\ttext\n" + "\n".join("\t".join(r) for r in rows) + "\n"))
    digest = G.sha256_file(evid / "matrix.json")
    G.write_private(evid / "matrix.json.sha256", digest + "\n")
    print(f"\n  evidence: {evid}\n  sha256  : {digest}\n  ledger cumulative_usd={doc['cumulative_usd']}")
    vs = [r[2] for r in rows]
    if any(v.startswith("FAIL") for v in vs):
        return 1
    if any(v == "BLIND" for v in vs) or any(r["verdict"] == "BLIND" for r in refused):
        return 2
    if STATE["cancelled"] or not vs or any(r["verdict"] in ("REFUSED", "CANCELLED") for r in refused) \
            or any(v != "PASS" for v in vs):
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(run())
