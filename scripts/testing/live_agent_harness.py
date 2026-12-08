#!/usr/bin/env python3
"""live_agent_harness.py — GUARDED, call-bearing LIVE harness: one minimal real prompt per agent CLI.

PURPOSE
  Closes runbook blocker B1: proves (or honestly fails to prove) that a prompt answers end-to-end THROUGH each
  agent's own headless CLI — Pi, OpenCode, Kimi Code and (gated) Claude Code — with a closed-form oracle:
      prompt  : "What is 17 + 25? Reply with only the number, nothing else."
      expected: "42"   (mechanical comparator in live_guard.compare, self-checked before any verdict)
  Built for the operator-approved window 2026-12-08 20:50 .. 2026-12-09 00:50 CET, USD 20 TOTAL cap,
  cheap tier only (§11.4.301).

GUARDS (all fail closed; scripts/testing/live_guard.py)
  * spend   : ledger OUTSIDE the repo (--ledger, required); a call starts only if projected cumulative total
              <= cap (default and hard maximum 20.00 USD; --cap may only lower it) and <= the agent sub-cap
              (live_harness_agents.json, --agent-cap may only lower it). Unknown prices use a conservative
              default and are labelled UNCONFIRMED_CONSERVATIVE_DEFAULT; every estimate x1.25.
  * window  : a call starts only inside the window and only if now + LH_CALL_TIMEOUT ends before 23:50Z.
  * tier    : the model id is resolved from the agent's OWN config (Pi settings defaultProvider/defaultModel,
              OpenCode `model`, Kimi config.toml `default_model`; Claude: claude-haiku-4-5) or LH_MODEL_<AGENT>,
              and must classify `cheap` in scripts/lib/model_cost_policy.sh. Expensive, unknown and any `fable`
              id are refused; HELIX_ALLOW_EXPENSIVE_MODELS=1 set is itself a refusal. A responder that REPORTS a
              non-cheap model ends that agent with FAIL_COST_TIER and no further call.
  * repeats : N=3 by default (§11.4.50) only when 3 projected calls fit the remaining budget, else fewer and
              the agent verdict is PROVISIONAL (N<3). Kimi is fixed at ONE call (operator: single K4 call).
  * claude  : BLOCKED_BY_DESIGN unless LH_CLAUDE_ALIAS names exactly one of claude1..claude5 AND that alias is
              listed in the operator-supplied LH_CLAUDE_ALIAS_SCOPE. Even then the verdict is at most
              PROVISIONAL because the D20 jail/verifier vehicle has not reached GO. ANTHROPIC_API_KEY is removed
              from the child environment (§11.4.187).
  * help preflight: before the first call each agent's help output must list the flags the call uses
              (argv forms are UNCONFIRMED until then), else BLIND and no model call.
  * dry-run : --dry-run executes NOTHING (not even --help) and prints the plan with projected cost.

EVIDENCE (outside the repo; --evidence-dir, required, mode 0700)
  run_<UTC>_<pid>/<agent>_call_<i>.json  command (redacted), binary realpath+sha256, scratch cwd, start/end UTC,
      rc, TCP endpoints the process tree actually held (+ local listener identity for loopback), responder
      model ids / response ids / usage as REPORTED by the agent stream (and kimi wire.jsonl), answer,
      comparator verdict + self-check, cost basis; <agent>_call_<i>.stdout.txt/.stderr.txt (redacted);
      summary.json; SHA256SUMS. Credential VALUES are never stored or printed (live_guard.redact).
  --hermetic-test marks every record UNIT-HERMETIC (fake CLIs; §11.4.289(C)(2)) and is the only mode in
  which LH_FAKE_NOW_UTC is honoured; in live mode its presence is a refusal.

EXIT  0 all PASS · 1 any FAIL · 2 BLIND · 3 refused by a guard · 4 only BLOCKED/PROVISIONAL/SKIP (precedence 1>2>3>4>0)
ENV   LH_<AGENT>_BIN, LH_MODEL_<AGENT>, LH_PI_SETTINGS, LH_OPENCODE_CONFIG, LH_KIMI_HOME, LH_CALL_TIMEOUT (s,
      default 180), LH_CLAUDE_ALIAS, LH_CLAUDE_ALIAS_SCOPE, LH_FAKE_NOW_UTC (hermetic only).
Classification: universal (§11.4.17); agents/prices/window are consumer DATA (§11.4.35).
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tomllib

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import live_guard as G

PROMPT = "What is 17 + 25? Reply with only the number, nothing else."
EXPECTED = "42"
NATIVE_ALIASES = {f"claude{i}" for i in range(1, 6)}
MODEL_KEYS = ("model", "modelID", "modelId", "replyModel", "model_id")
EXIT_RANK = {"1": 5, "2": 4, "3": 3, "4": 2, "0": 1}
VERDICT_EXIT = {"PASS": "0", "FAIL": "1", "FAIL_COST_TIER": "1", "BLIND": "2", "REFUSED_TIER": "3",
                "REFUSED_SPEND": "3", "REFUSED_WINDOW": "3", "BLOCKED_QUOTA": "4", "BLOCKED_AUTH": "4",
                "BLOCKED_BY_DESIGN": "4", "PROVISIONAL": "4", "SKIP": "4"}
QUOTA_RX = re.compile(r"usage limit|quota|rate.?limit|\b429\b|insufficient.?(balance|credit)|\b402\b", re.IGNORECASE)
AUTH_RX = re.compile(r"\b401\b|\b403\b|unauthori[sz]ed|not logged in|login required|auth(entication)?[_ .]error|token expired|expired token", re.IGNORECASE)


def refuse(msg: str, code: int = 3):
    print(f"live_agent_harness: REFUSED: {msg}", file=sys.stderr)
    sys.exit(code)


# ------------------------------------------------------------------ model resolution
def _split(v: str):
    return v.split("/", 1) if "/" in v else (None, v)


def resolve_model(name: str, spec: dict):
    """-> (provider, model, source). Raises G.GuardRefused when the agent's own config cannot be read."""
    ov = os.environ.get(f"LH_MODEL_{name.upper()}")
    src = spec["model_source"]
    prov = None
    if src == "pi_settings":
        p = pathlib.Path(os.path.expanduser(os.environ.get("LH_PI_SETTINGS") or
                                            os.path.join(os.environ.get("PI_AGENT_DIR") or "~/.pi/agent", "settings.json")))
        if ov:
            prov, model = _split(ov)
            if prov is None:
                prov = _read_json(p).get("defaultProvider")
            return prov, model, "LH_MODEL_PI"
        d = _read_json(p)
        return d.get("defaultProvider"), d.get("defaultModel"), f"{p} defaultProvider/defaultModel"
    if src == "opencode_config":
        p = pathlib.Path(os.path.expanduser(os.environ.get("LH_OPENCODE_CONFIG") or "~/.config/opencode/opencode.json"))
        v = ov or _read_json(p).get("model") or ""
        prov, model = _split(v)
        return prov, model, "LH_MODEL_OPENCODE" if ov else f"{p} model"
    if src == "kimi_config":
        if ov:
            return None, ov, "LH_MODEL_KIMI"
        p = kimi_home() / "config.toml"
        try:
            d = tomllib.loads(p.read_text())
        except (OSError, tomllib.TOMLDecodeError) as e:
            raise G.GuardRefused(f"cannot read {p}: {type(e).__name__}; set LH_MODEL_KIMI") from e
        return None, d.get("default_model"), f"{p} default_model (key name UNCONFIRMED)"
    if src == "claude_fixed":
        return None, ov or spec["default_model"], "LH_MODEL_CLAUDE" if ov else "harness default (cheapest Claude id)"
    raise G.GuardRefused(f"unknown model_source {src}")


def _read_json(p: pathlib.Path) -> dict:
    """Reads ONLY to extract the model keys; nothing else of the file is printed or stored."""
    try:
        d = json.loads(p.read_text())
    except (OSError, ValueError) as e:
        raise G.GuardRefused(f"cannot read model from {p}: {type(e).__name__} (set LH_MODEL_* explicitly)") from e
    if not isinstance(d, dict):
        raise G.GuardRefused(f"{p} is not a JSON object")
    return d


def kimi_home() -> pathlib.Path:
    return pathlib.Path(os.path.expanduser(os.environ.get("LH_KIMI_HOME") or "~/.kimi-code"))


# ------------------------------------------------------------------ stream parsing
def json_events(out: str):
    ev = []
    for line in out.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if isinstance(j, dict):
            ev.append(j)
    return ev


def _walk(o, parent_key=None):
    if isinstance(o, dict):
        yield o, parent_key
        for k, v in o.items():
            yield from _walk(v, k)
    elif isinstance(o, list):
        for v in o:
            yield from _walk(v, parent_key)


def _text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "".join(c.get("text", "") for c in content if isinstance(c, dict) and c.get("type") == "text")
    return ""


def extract(events: list, id_keys: list):
    """Answer text + identity as REPORTED by the agent stream. Nothing is inferred."""
    texts, results, models, ids, usages, errors, is_error = [], [], [], [], [], [], False
    for ev in events:
        if ev.get("type") == "result":
            if isinstance(ev.get("result"), str):
                results.append(ev["result"])
            is_error = is_error or bool(ev.get("is_error"))
        for o, pk in _walk(ev):
            if o.get("role") == "assistant":
                t = _text_of(o.get("content"))
                if t:
                    texts.append(t)
            if o.get("type") == "text" and isinstance(o.get("text"), str) and pk == "part":
                texts.append(o["text"])
            for k in MODEL_KEYS:
                if isinstance(o.get(k), str) and o[k] and o[k] not in models:
                    models.append(o[k])
            for k in id_keys:
                if "." in k:
                    parent, key = k.split(".", 1)
                    if pk == parent and isinstance(o.get(key), str) and o[key]:
                        ids.append({k: o[key]})
                elif isinstance(o.get(k), str) and o[k]:
                    ids.append({k: o[k]})
            for uk in ("usage", "tokens"):
                if G.usage_tokens(o.get(uk)) is not None:
                    usages.append(o[uk])
            if isinstance(o.get("error"), (dict, str)):
                errors.append(json.dumps(o["error"])[:400])
    answer = results[-1] if results else (texts[-1] if texts else None)
    return {"answer": answer, "models": models, "ids": ids, "usage": usages[-1] if usages else None,
            "errors": errors, "is_error": is_error}


def kimi_wires(scratch_name: str):
    return set(kimi_home().glob(f"sessions/wd_{scratch_name}_*/*/agents/main/wire.jsonl"))


def kimi_wire_fields(f: pathlib.Path):
    w = {}
    for line in f.read_text(errors="replace").splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if not isinstance(j, dict):
            continue
        if j.get("type") == "usage.record":
            w["model"], w["usage"] = j.get("model"), j.get("usage")
        elif j.get("type") == "turn.ended":
            w["request_id"], w["reason"], w["reply_model"] = j.get("requestId"), j.get("reason"), j.get("replyModel")
            if isinstance(j.get("error"), dict):
                e = j["error"]
                det = e.get("details") if isinstance(e.get("details"), dict) else {}
                w["error"] = {"code": e.get("code"), "name": e.get("name"), "retryable": e.get("retryable"),
                              "status_code": det.get("statusCode"), "message": G.redact(str(e.get("message", "")))[:200]}
    return w


# ------------------------------------------------------------------ the harness
class Run:
    def __init__(self, a):
        self.a = a
        self.hermetic = a.hermetic_test
        fake = os.environ.get("LH_FAKE_NOW_UTC")
        if fake and not self.hermetic:
            refuse("LH_FAKE_NOW_UTC is set in live mode (a fake clock could bypass the window): unset it")
        self._fake_now = dt.datetime.fromisoformat(fake) if (fake and self.hermetic) else None
        if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
            refuse("HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; the window is cheap-tier only (§11.4.301)")
        try:
            self.ev_root = G.assert_outside_repo(a.evidence_dir)
            self.ledger_path = G.assert_outside_repo(a.ledger)
            if a.cap > G.HARD_MAX_CAP_USD or a.cap <= 0:
                raise G.GuardRefused(f"--cap {a.cap} outside (0, {G.HARD_MAX_CAP_USD}]")
            self.window = G.Window()
        except G.GuardRefused as e:
            refuse(str(e))
        ok_c, det_c = G.comparator_self_check()
        ok_r, _det_r = G.redaction_self_check()
        if not (ok_c and ok_r):
            refuse(f"oracle/redaction self-check failed: comparator={det_c} redaction_ok={ok_r}", 2)
        self.self_checks = {"comparator": det_c, "comparator_ok": ok_c, "redaction_ok": ok_r}
        self.specs = json.loads((HERE / "live_harness_agents.json").read_text())
        self.prices = G.Prices.load(HERE / "live_harness_prices.json")
        self.timeout = float(os.environ.get("LH_CALL_TIMEOUT", "180"))
        caps = {k: v["sub_cap_usd"] for k, v in self.specs.items() if not k.startswith("_")}
        for item in a.agent_cap or []:
            k, _, v = item.partition("=")
            if k not in caps or float(v) > caps[k] or float(v) <= 0:
                refuse(f"--agent-cap {item}: may only LOWER an existing sub-cap")
            caps[k] = float(v)
        self.caps = caps
        stamp = self.now().strftime("%Y%m%dT%H%M%SZ")
        self.run_dir = self.ev_root / f"run_{stamp}_{os.getpid()}"
        self.run_dir.mkdir(parents=True, mode=0o700, exist_ok=False)
        os.chmod(self.ev_root, 0o700)
        self.ledger = None
        if not a.dry_run:
            try:
                self.ledger = G.Ledger(self.ledger_path, a.cap, agent_caps=caps)
            except G.GuardRefused as e:
                refuse(str(e))

    def now(self):
        return self._fake_now or G.utcnow()

    def evidence_class(self):
        return ("UNIT-HERMETIC (fake CLIs; proves harness logic only, NOT any real agent; §11.4.289(C)(2))"
                if self.hermetic else "LIVE (real agent CLIs; PROVISIONAL while this vehicle is unreviewed, §11.4.290)")

    def write(self, name: str, obj):
        p = self.run_dir / name
        txt = obj if isinstance(obj, str) else json.dumps(obj, indent=2, sort_keys=True, default=str) + "\n"
        p.write_text(G.redact(txt))
        return p

    # ---- claude gate
    @staticmethod
    def claude_gate():
        alias = os.environ.get("LH_CLAUDE_ALIAS", "")
        scope = [s.strip() for s in os.environ.get("LH_CLAUDE_ALIAS_SCOPE", "").split(",") if s.strip()]
        if not alias:
            return None, "default refuse: LH_CLAUDE_ALIAS not set (D20 jail/verifier has not reached GO)"
        if alias not in NATIVE_ALIASES:
            return None, f"LH_CLAUDE_ALIAS={alias!r} is not exactly one of claude1..claude5"
        if alias not in scope:
            return None, f"alias {alias} is not in the operator-supplied LH_CLAUDE_ALIAS_SCOPE"
        return alias, ""

    def resolve_bin(self, name, spec):
        if name == "claude":
            alias, why = self.claude_gate()
            if not alias:
                raise _Verdict("BLOCKED_BY_DESIGN", why)
            b = shutil.which(alias)
            if not b:
                raise _Verdict("SKIP", f"binary_absent: alias {alias} not on PATH")
            return b
        b = os.path.expanduser(os.environ.get(spec["bin_env"]) or spec["default_bin"])
        if os.sep not in b:
            b = shutil.which(b) or b
        if not (os.path.isfile(b) and os.access(b, os.X_OK)):
            raise _Verdict("SKIP", f"binary_absent: {spec['bin_env']} -> {b}")
        return b

    def help_tokens(self, b, spec):
        argv = [x.replace("{bin}", b) for x in spec["help_argv"]]
        try:
            r = subprocess.run(argv, capture_output=True, text=True, timeout=30, stdin=subprocess.DEVNULL,
                               env=self.child_env("claude" in spec.get("model_source", "")), check=False)
        except (OSError, subprocess.SubprocessError) as e:
            raise _Verdict("BLIND", f"help preflight could not run: {type(e).__name__}")
        words = set(re.findall(r"(?<![\w-])(-{1,2}[\w-]+|\w[\w-]*)", r.stdout + r.stderr))
        missing = [t for t in spec["help_tokens"] if t not in words]
        if missing:
            raise _Verdict("BLIND", f"help preflight: flags {missing} not listed by {' '.join(spec['help_argv'])} (argv form UNCONFIRMED)")
        return words

    def build_argv(self, spec, b, model, prov, words):
        out = []
        for x in spec["argv"]:
            if isinstance(x, dict):
                if x["if_help"] in words:
                    out += x["args"]
                continue
            out.append(x)
        sub = {"{bin}": b, "{prompt}": PROMPT, "{model}": model or "", "{provider}": prov or ""}
        res = []
        for x in out:
            for k, v in sub.items():
                x = x.replace(k, v)
            res.append(x)
        return res

    @staticmethod
    def child_env(is_claude: bool):
        e = {k: v for k, v in os.environ.items() if not k.startswith("LH_")}
        if is_claude:
            e.pop("ANTHROPIC_API_KEY", None)  # §11.4.187 precedence trap
        return e

    # ---- one call
    def call(self, name, spec, i, b, argv, model):
        scratch = self.run_dir / "scratch" / f"lh_{name}_{i}_{os.getpid()}"
        scratch.mkdir(parents=True)
        inside = subprocess.run(["git", "-C", str(scratch), "rev-parse", "--is-inside-work-tree"],
                                capture_output=True, text=True, check=False).returncode == 0
        if inside:
            raise _Verdict("BLIND", "scratch cwd is inside a git work tree (the agent would load repo context)")
        wires_before = kimi_wires(scratch.name) if name == "kimi" else set()
        rec = {"agent": name, "call": i, "model": model, "argv": argv, "cwd": str(scratch),
               "binary": {"path": b, "realpath": os.path.realpath(b), "sha256": G.sha256_file(os.path.realpath(b))},
               "evidence_class": self.evidence_class(), "started_utc": G.iso(G.utcnow())}
        p = subprocess.Popen(argv, cwd=scratch, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, env=self.child_env(name == "claude"), start_new_session=True)
        smp = G.ConnSampler(p.pid, interval=0.1)
        smp.start()
        outcome = "EXITED"
        try:
            out, err = p.communicate(timeout=self.timeout)
        except subprocess.TimeoutExpired:
            outcome = "TIMEOUT"
            pgid = os.getpgid(p.pid)
            if isinstance(pgid, int) and pgid > 1 and pgid == p.pid:  # §11.4.263: only our own new session
                os.killpg(pgid, 9)
            out, err = p.communicate(timeout=30)
        smp.stop()
        rec.update({"ended_utc": G.iso(G.utcnow()), "rc": p.returncode, "outcome": outcome})
        eps = smp.endpoints()
        for e in eps:
            host, _, port = e["remote"].rpartition(":")
            if host.startswith("127.") or host in ("[0000:0000:0000:0000:0000:0000:0000:0001]",):
                e["local_listener"] = G.listener_identity(int(port))
        rec["endpoints"] = eps
        rec["sampler_samples"] = smp.samples
        ident = extract(json_events(out), spec.get("id_keys", []))
        if name == "kimi":
            new = sorted(kimi_wires(scratch.name) - wires_before)
            wire = kimi_wire_fields(new[0]) if len(new) == 1 else {}
            ident["wire"] = wire
            ident["wire_sessions_new"] = len(new)
            for k in ("model", "reply_model"):
                if wire.get(k) and wire[k] not in ident["models"]:
                    ident["models"].append(wire[k])
            if wire.get("request_id"):
                ident["ids"].append({"wire.requestId": wire["request_id"]})
            if wire.get("usage") is not None and G.usage_tokens(wire["usage"]) is not None:
                ident["usage"] = wire["usage"]
            if not ident["answer"]:
                for ev in json_events(out):
                    if ev.get("role") == "assistant":
                        ident["answer"] = _text_of(ev.get("content"))
        rec["identity"] = ident
        (self.run_dir / f"{name}_call_{i}.stdout.txt").write_text(G.redact(out))
        (self.run_dir / f"{name}_call_{i}.stderr.txt").write_text(G.redact(err))
        rec["stderr_excerpt"] = G.redact(err)[-600:]
        return rec, out, err

    def evaluate(self, name, rec, err):
        ident = rec["identity"]
        cmp_v = G.compare(ident["answer"], EXPECTED)
        rec["comparator"] = {"expected": EXPECTED, "verdict": cmp_v, "self_check_ok": self.self_checks["comparator_ok"]}
        for m in ident["models"]:
            try:
                G.require_cheap(m)
            except G.TierRefused as e:
                return "FAIL_COST_TIER", f"responder reported model {m!r}: {e}"
        if rec["outcome"] == "TIMEOUT":
            return "FAIL", f"no answer within LH_CALL_TIMEOUT={self.timeout:.0f}s (process group killed)"
        if cmp_v != "PASS":
            blob = err + " " + " ".join(ident["errors"]) + " " + json.dumps(ident.get("wire", {}).get("error") or {})
            w = ident.get("wire", {}).get("error") or {}
            if w.get("name") == "APIProviderQuotaExhaustedError" or w.get("status_code") == 429 or QUOTA_RX.search(blob):
                return "BLOCKED_QUOTA", "provider quota/rate refusal captured; no assistant answer"
            if AUTH_RX.search(blob):
                return "BLOCKED_AUTH", "authentication refusal captured; operator login needed"
            return "FAIL", f"comparator {cmp_v} (answer {str(ident['answer'])[:60]!r}), rc={rec['rc']}"
        if rec["rc"] != 0 or ident["is_error"]:
            return "FAIL", f"answer correct but agent reported an error (rc={rec['rc']}, is_error={ident['is_error']})"
        missing = []
        if not ident["models"]:
            missing.append("model id")
        if not ident["ids"]:
            missing.append("provider response/request id")
        if not rec["endpoints"]:
            missing.append("observed TCP endpoint")
        if missing:
            return "PROVISIONAL", f"answer correct but {', '.join(missing)} absent: not proven live (§11.4.289(D)(iv))"
        return "PASS", ""

    # ---- one agent
    def agent(self, name):
        spec = self.specs[name]
        res = {"agent": name, "calls": [], "repeats_done": 0}
        try:
            b = self.resolve_bin(name, spec)
            try:
                prov, model, src = resolve_model(name, spec)
                res.update({"provider": prov, "model": model, "model_source": src})
                if not model:
                    raise _Verdict("BLIND", f"no model id found ({src})")
                G.require_cheap(model)
                if prov and "fable" in prov.lower():
                    raise G.TierRefused("fable provider")
            except G.TierRefused as e:
                raise _Verdict("REFUSED_TIER", str(e))
            except G.GuardRefused as e:
                raise _Verdict("BLIND", str(e))
            proj, pst = self.prices.projected(model, spec["projected_in_tokens"], spec["projected_out_tokens"])
            res.update({"projected_usd_per_call": round(proj, 4), "price_status": pst})
            want = self.a.repeats if self.a.repeats else spec["default_repeats"]
            n = min(want, spec.get("max_repeats", want))
            remaining = (self.ledger.remaining(name) if self.ledger else
                         min(self.a.cap, self.caps[name]) - _readonly_cumulative(self.ledger_path, name))
            fit = math.floor((remaining + 1e-12) / proj) if proj > 0 else n
            if fit < 1:
                raise _Verdict("REFUSED_SPEND", f"projected {proj:.4f} USD/call exceeds remaining budget {remaining:.4f} USD")
            if fit < n:
                res["repeats_reduced"] = f"{n} -> {fit} (budget)"
                n = fit
            res["repeats_planned"] = n
            try:
                self.window.check(self.now(), reserve_s=self.timeout)
            except G.WindowRefused as e:
                raise _Verdict("REFUSED_WINDOW", str(e))
            if self.a.dry_run:
                res["plan_argv"] = self.build_argv(spec, b, model, prov, {x["if_help"] for x in spec["argv"] if isinstance(x, dict)})
                raise _Verdict("PLANNED", "dry-run: nothing executed")
            words = self.help_tokens(b, spec)
            argv = self.build_argv(spec, b, model, prov, words)
            verdicts = []
            for i in range(1, n + 1):
                try:
                    self.window.check(self.now(), reserve_s=self.timeout)
                except G.WindowRefused as e:
                    res["stopped"] = f"window: {e}"
                    break
                cid = f"{self.run_dir.name}:{name}:{i}"
                try:
                    self.ledger.reserve(cid, name, model, proj, pst)
                except G.SpendRefused as e:
                    res["stopped"] = f"spend: {e}"
                    break
                rec, _out, err = self.call(name, spec, i, b, argv, model)
                u = G.usage_tokens(rec["identity"]["usage"])
                if u:
                    actual, _ = self.prices.projected(model, u[0], u[1])
                    self.ledger.settle(cid, actual, "usage_reported")
                    rec["cost"] = {"basis": "usage_reported", "in_tokens": u[0], "out_tokens": u[1], "usd": round(actual, 6), "price_status": pst}
                else:
                    self.ledger.settle(cid, None, "usage_missing_projection_charged")
                    rec["cost"] = {"basis": "usage_missing_projection_charged", "usd": round(proj, 6), "price_status": pst}
                v, why = self.evaluate(name, rec, err)
                rec["verdict"], rec["reason"] = v, why
                self.write(f"{name}_call_{i}.json", rec)
                res["calls"].append({"call": i, "verdict": v, "reason": why})
                res["repeats_done"] = i
                verdicts.append(v)
                if v in ("FAIL_COST_TIER", "BLOCKED_QUOTA", "BLOCKED_AUTH") or rec["outcome"] == "TIMEOUT":
                    res["stopped"] = f"after call {i}: {v}"
                    break
            v, why = self.aggregate(name, verdicts, res)
            raise _Verdict(v, why)
        except _Verdict as e:
            res["verdict"], res["reason"] = e.v, e.why
        return res

    @staticmethod
    def aggregate(name, vs, res):
        if not vs:
            return ("REFUSED_SPEND" if "spend" in res.get("stopped", "") else "REFUSED_WINDOW"), res.get("stopped", "no call made")
        for v in ("FAIL_COST_TIER", "FAIL", "BLOCKED_QUOTA", "BLOCKED_AUTH", "PROVISIONAL"):
            if v in vs:
                return v, next(c["reason"] for c in res["calls"] if c["verdict"] == v)
        if name == "claude":
            return "PROVISIONAL", "all calls PASS but the D20 jail/verifier has not reached GO: Claude evidence stays PROVISIONAL"
        if len(vs) < 3:
            return "PROVISIONAL", f"all calls PASS but N={len(vs)} is below the §11.4.50 N=3 determinism bar"
        return "PASS", f"{len(vs)}/{len(vs)} calls PASS"

    def main(self):
        agents = [x.strip() for x in self.a.agents.split(",") if x.strip()]
        for x in agents:
            if x not in self.specs or x.startswith("_"):
                refuse(f"unknown agent {x!r}")
        results = {}
        for x in agents:
            results[x] = self.agent(x)
        summary = {"evidence_class": self.evidence_class(), "dry_run": self.a.dry_run, "prompt": PROMPT,
                   "expected": EXPECTED, "window_utc": [G.iso(self.window.start), G.iso(self.window.end)],
                   "cap_usd": self.a.cap, "agent_caps_usd": self.caps, "self_checks": self.self_checks,
                   "ledger": str(self.ledger_path),
                   "cumulative_usd": round(self.ledger.cumulative(), 6) if self.ledger else _readonly_cumulative(self.ledger_path),
                   "agents": results, "harness_sha256": G.sha256_file(__file__),
                   "guard_sha256": G.sha256_file(G.__file__), "finished_utc": G.iso(G.utcnow())}
        self.write("summary.json", summary)
        lines = []
        for p in sorted(self.run_dir.glob("*")):
            if p.is_file() and p.name != "SHA256SUMS":
                lines.append(f"{G.sha256_file(p)}  {p.name}")
        (self.run_dir / "SHA256SUMS").write_text("\n".join(lines) + "\n")
        hdr = "DRY-RUN (no binary executed, no model call)" if self.a.dry_run else self.evidence_class()
        print(f"live_agent_harness: {hdr}")
        for x, r in results.items():
            extra = f" projected_usd={r.get('projected_usd_per_call')}/call x{r.get('repeats_planned', 0)} price={r.get('price_status')}" \
                if self.a.dry_run else f" calls={r['repeats_done']}"
            print(f"  {x:9s} {r['verdict']:18s} model={r.get('model')}{extra}  {r.get('reason', '')}")
            if self.a.dry_run and r.get("plan_argv"):
                print(f"            argv(UNCONFIRMED, before help preflight): {r['plan_argv']}")
        print(f"  evidence: {self.run_dir}\n  ledger  : {self.ledger_path} cumulative_usd={summary['cumulative_usd']}")
        if self.a.dry_run:
            return 0
        code = "0"
        for r in results.values():
            c = VERDICT_EXIT.get(r["verdict"], "2")
            if EXIT_RANK[c] > EXIT_RANK[code]:
                code = c
        return int(code)


class _Verdict(Exception):
    def __init__(self, v, why):
        super().__init__(why)
        self.v, self.why = v, why


def _readonly_cumulative(path, agent=None) -> float:
    """Dry-run view of an existing ledger without writing it (missing file = 0)."""
    p = pathlib.Path(path)
    if not p.exists():
        return 0.0
    rows = []
    for line in p.read_text().splitlines():
        if line.strip():
            try:
                rows.append(json.loads(line))
            except ValueError:
                refuse("ledger is not valid JSONL (fail closed)", 2)
    calls = G.Ledger._totals(rows)
    return sum(c["usd"] for c in calls.values() if agent is None or c["agent"] == agent)


def parse_args(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--agents", required=True, help="comma list of pi,opencode,kimi,claude")
    ap.add_argument("--ledger", required=True, help="spend ledger JSONL path OUTSIDE the repo")
    ap.add_argument("--evidence-dir", required=True, help="evidence base OUTSIDE the repo")
    ap.add_argument("--cap", type=float, default=G.HARD_MAX_CAP_USD, help="total USD cap (may only lower 20.00)")
    ap.add_argument("--agent-cap", action="append", help="agent=USD (may only lower the sub-cap)")
    ap.add_argument("--repeats", type=int, default=0, help="repeats per agent (default per agent; kimi max 1)")
    ap.add_argument("--dry-run", action="store_true", help="execute nothing; print the plan")
    ap.add_argument("--hermetic-test", action="store_true", help="tests only: fake CLIs, fake clock allowed")
    a = ap.parse_args(argv)
    if a.repeats < 0:
        refuse("--repeats must be >= 0")
    return a


if __name__ == "__main__":
    sys.exit(Run(parse_args()).main())
