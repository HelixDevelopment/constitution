#!/usr/bin/env python3
"""live_agent_harness.py — GUARDED, call-bearing LIVE harness: one minimal real prompt per agent CLI.

PURPOSE
  Closes runbook blocker B1: proves (or honestly fails to prove) that a prompt answers end-to-end THROUGH each
  agent's own headless CLI — Pi, OpenCode, Kimi Code and (gated) Claude Code — with a closed-form oracle:
      prompt  : "What is 17 + 25? Reply with only the number, nothing else."
      expected: "42"   (mechanical comparator in live_guard.compare, self-checked before any verdict)
  Built for the operator-approved window declared in scripts/testing/live_window.json (2026-12-08 20:50 ..
  2026-12-09 00:50 CET, USD 20 TOTAL, cheap tier only, §11.4.301).

GUARDS (all fail closed; scripts/testing/live_guard.py). Round 3 after review NO-GO rounds 1 and 2.
  * window config : ONE tracked file (live_window.json) holds the window, the total cap, sub-caps, maximum call
              counts (Kimi: 1), approved model ids, allowed providers, provider endpoints and the evidence base.
              In live mode no other config is honoured: EVERY LH_*/LM_*/LIVE_* variable outside the documented
              live set (LH_CALL_TIMEOUT, LH_CLAUDE_ALIAS[_SCOPE], LH_MODEL_PI/OPENCODE/CLAUDE) is a refusal before
              anything runs (binary, config and Kimi-home overrides, LH_MODEL_KIMI, LIVE_WINDOW_CONFIG ...).
  * binaries: live mode runs ONLY agent_binaries.<agent>.path from the window config (absolute or ~/ = the passwd
              home, never $HOME or $PATH); its sha256 is compared with agent_binaries.<agent>.sha256 before the
              help preflight: a mismatch is BLIND, a null pin (UNPINNED, the tracked state until the operator pins
              it) caps the verdict at PROVISIONAL. A path inside the repository is refused (a fixture cannot be
              run live).
  * spend   : ONE ledger per window, <evidence_base>/spend.jsonl, shared with live_model_matrix.py; header pinned
              to the window config; charge per call = max(reported usage cost, projection); --agent-cap may
              only lower a sub-cap; a call over the total, the sub-cap or the agent's maximum call count is refused.
              Every ledger row is hash-chained (seq, prev = sha256 of the previous line) and every append is
              anchored in <passwd home>/.local/state/helix-live-harness/live_window_anchors.jsonl, OUTSIDE the
              evidence base: deleting, truncating, rewriting or relocating the ledger (editing evidence_base) is a
              refusal, never a fresh USD 20. A usage report that cannot be priced charges the projection and the
              call is FAIL (the run continues). OVERSHOOT BOUND (N11): a call may end above its projection (the
              agent decides its own token use); the cap refuses the NEXT call, so the total can exceed the cap by
              at most the actual cost of the last call, itself bounded by the price row (<= 1000 USD/Mtok, floor
              0.01) times the token ceiling (1e9) — in practice by LH_CALL_TIMEOUT and the prompt.
  * window  : a call starts only inside the window and only if now + LH_CALL_TIMEOUT (5..600 s) + 15 s kill grace
              ends before the window end. Each call runs under `timeout -k 10 <ceil(T)+2>` (absolute coreutils
              path), a kernel-held bound that outlives a SIGKILLed harness. Live mode also requires the host clock
              to be NTP-synchronised (absolute timedatectl, clean environment, exact answer `yes`, rc 0).
  * tier    : the model id (agent config or LH_MODEL_<AGENT>) must be in the window's exact approved allowlist
              AND classify `cheap` in scripts/lib/model_cost_policy.sh run in a clean environment after a
              control-needle check. A responder that REPORTS an unapproved or non-cheap model ends that agent
              with FAIL_COST_TIER.
  * provider: pi/opencode must use an allowed provider (deepseek for this window); any Anthropic/Claude route is
              refused outside the Claude leg. The child environment is an ALLOWLIST (N5): HOME/USER/LOGNAME from
              the password database, fixed locale/TERM, PATH from child_path in the window config, and only the
              credential variable NAMES child_credential_env.<agent> declares (empty in the tracked config: the
              agents read their own login files). Nothing else of the caller reaches the child.
  * claude  : BLOCKED_BY_DESIGN unless LH_CLAUDE_ALIAS names exactly one of claude1..claude5 AND that alias is
              listed in LH_CLAUDE_ALIAS_SCOPE. Even then at most PROVISIONAL (D20 has not reached GO).
  * identity: PASS needs an observed TCP endpoint inside the provider's declared endpoint set, HELD by an attested
              executable (the pinned binary, or agent_binaries.<agent>.attested_exes such as pi's node
              interpreter, path + sha256), or a loopback endpoint whose listener hash is a registered real proxy;
              otherwise PROVISIONAL. Declared literals must be globally routable, and in live mode EVERY DNS
              answer for a declared hostname must be global (else refused). UNCONFIRMED: that a pinned binary
              talks to the provider itself and not through a helper process (N13 — the attestation then fails
              and the verdict is PROVISIONAL, never PASS).
  * stop    : SIGINT/SIGTERM/SIGHUP kill the in-flight call's process group, write a CANCELLED record (the
              reservation stays charged) and stop; a file <ledger>.STOP refuses every further call.
  * help preflight: the help output must list every flag the call uses (argv forms are UNCONFIRMED), and the
              agent's turn-limit flag when it has one; else BLIND and no model call.
  * dry-run : --dry-run starts no agent binary and makes no model call or network access; it does run the local
              tier classifier (bash) and `timedatectl`, and prints the plan with projected cost. A dry-run with a
              BLIND row exits 2, never 0.
  * files   : every evidence directory is created 0700 and every evidence/ledger/anchor file 0600 (O_NOFOLLOW).
  * hermetic: --hermetic-test (tests only) requires every binary to resolve inside tests/testing/fixtures and a
              test window config (LIVE_WINDOW_CONFIG); it is the only mode honouring LH_FAKE_NOW_UTC.

EVIDENCE (outside the repo): <evidence_base>/agents/run_<UTC>_<pid>/<agent>_call_<i>.json, .stdout.txt,
  .stderr.txt (redacted), summary.json, SHA256SUMS. Credential values are never stored or printed.

EXIT  0 all PASS · 1 any FAIL · 2 BLIND · 3 refused/stopped/cancelled · 4 only BLOCKED/PROVISIONAL/SKIP
      (precedence 1>2>3>4>0)
ENV   live: LH_CALL_TIMEOUT, LH_MODEL_PI, LH_MODEL_OPENCODE, LH_MODEL_CLAUDE, LH_CLAUDE_ALIAS, LH_CLAUDE_ALIAS_SCOPE
      (Kimi's model always comes from its own config.toml). Hermetic only: LH_<AGENT>_BIN, LH_PI_SETTINGS,
      LH_OPENCODE_CONFIG, LH_KIMI_HOME, LH_FAKE_NOW_UTC, LIVE_WINDOW_CONFIG.
INVOKE (operator, live) — start from an empty environment so nothing of the shell leaks in:
      env -i PATH=/usr/bin:/bin LANG=C.UTF-8 python3 scripts/testing/live_agent_harness.py --agents pi --dry-run
      Pin first: put each binary's `sha256sum` into agent_binaries.<agent>.sha256 (and the node interpreter pi
      execs into attested_exes) in live_window.json, through a reviewed change. KIMI ORDER: Kimi's ONE call of
      the window is shared with live_model_matrix.py through the window ledger; whichever tool runs first
      spends it and the other then reports REFUSED_SPEND for Kimi.
Classification: universal (§11.4.17); agents/prices/window are consumer DATA (§11.4.35).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import pathlib
import re
import signal
import subprocess
import sys
import tomllib

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import live_guard as G

PROMPT = "What is 17 + 25? Reply with only the number, nothing else."
EXPECTED = "42"
MODEL_KEYS = ("model", "modelID", "modelId", "replyModel", "model_id")
MSG_ID_KEYS = ("id", "responseId", "requestId", "messageID", "messageId")
HELP_TIMEOUT_S = 30
EXIT_RANK = {"1": 5, "2": 4, "3": 3, "4": 2, "0": 1}
VERDICT_EXIT = {"PASS": "0", "FAIL": "1", "FAIL_COST_TIER": "1", "BLIND": "2", "REFUSED_TIER": "3",
                "REFUSED_SPEND": "3", "REFUSED_WINDOW": "3", "REFUSED_PROVIDER": "3", "REFUSED_STOP": "3",
                "CANCELLED": "3", "BLOCKED_QUOTA": "4", "BLOCKED_AUTH": "4", "BLOCKED_BY_DESIGN": "4",
                "PROVISIONAL": "4", "SKIP": "4"}
QUOTA_RX = re.compile(r"usage limit|quota|rate.?limit|\b429\b|insufficient.?(balance|credit)|\b402\b", re.IGNORECASE)
AUTH_RX = re.compile(r"\b401\b|\b403\b|unauthori[sz]ed|not logged in|login required|auth(entication)?[_ .]error|token expired|expired token", re.IGNORECASE)


def refuse(msg: str, code: int = 3):
    print(f"live_agent_harness: REFUSED: {msg}", file=sys.stderr)
    sys.exit(code)


# ------------------------------------------------------------------ model resolution
def _split(v: str):
    return v.split("/", 1) if "/" in v else (None, v)


def _cfg_path(env_name: str, default: str, hermetic: bool) -> pathlib.Path:
    """Hermetic: the override variable is REQUIRED (a test never reads a real agent config). Live: the override
    variable is never read (live_env_refusals() already refused it) and `~/` is the passwd home, not HOME — the
    same file the agent child, which gets the passwd HOME, reads itself (N1/N7)."""
    if hermetic:
        v = os.environ.get(env_name)
        if not v:
            raise G.GuardRefused(f"hermetic mode requires {env_name} (a test never reads a real agent config)")
        return pathlib.Path(v)
    return G.expand_declared(default)


def resolve_model(name: str, spec: dict, hermetic: bool):
    """-> (provider, model, source). Raises G.GuardRefused when the agent's own config cannot be read."""
    ov = os.environ.get(f"LH_MODEL_{name.upper()}")
    if name == "kimi" and not hermetic:
        ov = None  # N7: the Kimi model is always read from the file the CLI itself reads (LH_MODEL_KIMI is refused)
    src = spec["model_source"]
    if src == "pi_settings":
        if ov and "/" in ov:
            prov, model = _split(ov)
            return prov, model, "LH_MODEL_PI"
        p = _cfg_path("LH_PI_SETTINGS", "~/.pi/agent/settings.json", hermetic)
        d = _read_json(p)
        if ov:
            return d.get("defaultProvider"), ov, "LH_MODEL_PI (provider from settings)"
        return d.get("defaultProvider"), d.get("defaultModel"), f"{p} defaultProvider/defaultModel"
    if src == "opencode_config":
        if ov:
            prov, model = _split(ov)
            return prov, model, "LH_MODEL_OPENCODE"
        p = _cfg_path("LH_OPENCODE_CONFIG", "~/.config/opencode/opencode.json", hermetic)
        prov, model = _split(_read_json(p).get("model") or "")
        return prov, model, f"{p} model"
    if src == "kimi_config":
        if ov:
            return spec["implied_provider"], ov, "LH_MODEL_KIMI"
        p = kimi_home(hermetic) / "config.toml"
        try:
            d = tomllib.loads(p.read_text())
        except (OSError, tomllib.TOMLDecodeError) as e:
            raise G.GuardRefused(f"cannot read {p}: {type(e).__name__}; set LH_MODEL_KIMI") from e
        return spec["implied_provider"], d.get("default_model"), f"{p} default_model (key name UNCONFIRMED)"
    if src == "claude_fixed":
        return spec["implied_provider"], ov or spec["default_model"], "LH_MODEL_CLAUDE" if ov else "harness default"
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


def kimi_home(hermetic: bool = False) -> pathlib.Path:
    return _cfg_path("LH_KIMI_HOME", "~/.kimi-code", hermetic)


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


def sum_usage(per_message: dict, anonymous: list, totals: list):
    """F4: every usage record counts. Per-message usages (keyed by message id) are counted once each, anonymous
    ones each count, and a run-total record (a `result` event) can only raise the sum. -> (in, out) or None."""
    parts = list(per_message.values()) + anonymous
    acc = None
    for u in parts:
        t = G.usage_tokens(u)
        if t is not None:
            acc = (t[0] + (acc[0] if acc else 0), t[1] + (acc[1] if acc else 0))
    for u in totals:
        t = G.usage_tokens(u)
        if t is not None:
            acc = t if acc is None else (max(acc[0], t[0]), max(acc[1], t[1]))
    return acc


def extract(events: list, id_keys: list):
    """Answer text + identity as REPORTED by the agent stream. Nothing is inferred."""
    texts, results, models, ids, errors, is_error = [], [], [], [], [], False
    per_msg, anon, totals = {}, [], []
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
                if G.usage_tokens(o.get(uk)) is None:
                    continue
                if o is ev and ev.get("type") == "result":
                    totals.append(o[uk])
                    continue
                mid = next((o[k] for k in MSG_ID_KEYS if isinstance(o.get(k), str) and o[k]), None)
                if mid:
                    per_msg[mid] = o[uk]
                else:
                    anon.append(o[uk])
            if isinstance(o.get("error"), (dict, str)):
                errors.append(G.dumps_redacted(o["error"])[:400])  # R5/Q3: redact BEFORE truncating
    answer = results[-1] if results else (texts[-1] if texts else None)
    return {"answer": answer, "models": models, "ids": ids, "usage_tokens": sum_usage(per_msg, anon, totals),
            "usage_records": len(per_msg) + len(anon) + len(totals), "errors": errors, "is_error": is_error}


def kimi_wires(home: pathlib.Path, scratch_name: str):
    return set(home.glob(f"sessions/wd_{scratch_name}_*/*/agents/main/wire.jsonl"))


def kimi_wire_fields(f: pathlib.Path):
    w, usages = {}, []
    for line in f.read_text(errors="replace").splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if not isinstance(j, dict):
            continue
        if j.get("type") == "usage.record":
            w["model"] = j.get("model")
            usages.append(j.get("usage"))
        elif j.get("type") == "turn.ended":
            w["request_id"], w["reason"], w["reply_model"] = j.get("requestId"), j.get("reason"), j.get("replyModel")
            if isinstance(j.get("error"), dict):
                e = j["error"]
                det = e.get("details") if isinstance(e.get("details"), dict) else {}
                w["error"] = {"code": e.get("code"), "name": e.get("name"), "retryable": e.get("retryable"),
                              "status_code": det.get("statusCode"), "message": G.redact(str(e.get("message", "")))[:200]}
    w["usage_records"] = len(usages)
    w["usage_tokens"] = sum_usage({}, usages, [])
    return w


# ------------------------------------------------------------------ the harness
class _Verdict(Exception):
    def __init__(self, v, why):
        super().__init__(why)
        self.v, self.why = v, why


class Run:
    def __init__(self, a):
        self.a = a
        self.hermetic = a.hermetic_test
        self.cancelled = None
        self.current = None
        if not self.hermetic:
            bad = G.live_env_refusals()
            if bad:
                refuse(f"live mode does not honour {bad}: unset them (only {sorted(G.LIVE_ALLOWED)} are read)")
        fake = os.environ.get("LH_FAKE_NOW_UTC")
        if fake and not self.hermetic:
            refuse("LH_FAKE_NOW_UTC is set in live mode (a fake clock could bypass the window): unset it")
        if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
            refuse("HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; the window is cheap-tier only (§11.4.301)")
        try:
            # P10: hermetic tests use a deterministic clock moved only by the advance file the fixtures write
            cf = os.environ.get("LH_FAKE_CLOCK_FILE") if self.hermetic else None
            self.clock = G.Clock(G._ts(fake, "LH_FAKE_NOW_UTC") if (fake and self.hermetic) else None,
                                 cf if (fake and cf) else None)
            self.cfg = G.WindowConfig.load(self.hermetic, "LIVE_WINDOW_CONFIG")
            self.window = self.cfg.window()
            self.timeout = G.parse_seconds(os.environ.get("LH_CALL_TIMEOUT", "180"), "LH_CALL_TIMEOUT", 5, 600)
            # N8: the window check reserves the call timeout PLUS the kill grace of the kernel-held bound below
            self.budget_s = self.timeout + G.KILL_GRACE_S
            self.timeout_bin = G.tool_path("timeout")
            self.git_bin = G.tool_path("git")
            if not self.hermetic:  # P9
                G.assert_trusted_tool(self.timeout_bin)
                G.assert_trusted_tool(self.git_bin)
            self.lower_caps = {}
            for item in a.agent_cap or []:
                k, _, v = item.partition("=")
                self.lower_caps[k] = G.parse_money(v, f"--agent-cap {item}")
            for k, v in self.lower_caps.items():
                if k not in self.cfg.agent_caps or v > self.cfg.agent_caps[k]:
                    raise G.GuardRefused(f"--agent-cap {k}={v}: may only LOWER an existing sub-cap")
            self.caps = {k: min(v, self.lower_caps.get(k, v)) for k, v in self.cfg.agent_caps.items()}
            self.ev_root = self.cfg.evidence_base / "agents"
            self.specs = G.strict_json((HERE / "live_harness_agents.json").read_text(), "agents config")
            self.prices = G.Prices.load(HERE / "live_harness_prices.json")
        except G.GuardRefused as e:
            refuse(str(e))
        if not self.hermetic:
            ok, why = G.clock_synchronised()
            if not ok:
                refuse(f"host clock not proven synchronised ({why}): the window check needs a true clock")
        ok_c, det_c = G.comparator_self_check()
        ok_r, _det_r = G.redaction_self_check()
        try:
            ok_t, det_t = G.tier_self_check()
        except G.GuardRefused as e:
            ok_t, det_t = False, {"error": str(e)}
        if not (ok_c and ok_r and ok_t):
            refuse(f"self-check failed: comparator={det_c} redaction_ok={ok_r} tier={det_t}", 2)
        self.self_checks = {"comparator": det_c, "comparator_ok": ok_c, "redaction_ok": ok_r, "tier": det_t}
        stamp = self.now().strftime("%Y%m%dT%H%M%SZ")
        self.run_dir = self.ev_root / f"run_{stamp}_{os.getpid()}"
        if self.run_dir.exists():
            refuse(f"run directory {self.run_dir} already exists")
        G.secure_mkdir(self.run_dir)
        self.ledger = None
        self.planned = 0.0
        self.pins = {}
        self.file_pins = {}
        self.cur_agent = None
        if not a.dry_run:
            try:
                self.ledger = G.Ledger(self.cfg, lower_caps=self.lower_caps)
            except G.GuardRefused as e:
                refuse(str(e))
        for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(s, self._on_signal)

    # ---- stop / cancel (F10)
    def _on_signal(self, signum, _frame):
        self.cancelled = signal.Signals(signum).name
        self._kill_current()

    def _kill_current(self):
        p = self.current
        if p is None or p.poll() is not None:
            return
        pgid = p.pid  # start_new_session=True: the child leads its own group, pgid == pid
        if isinstance(pgid, int) and pgid > 1:  # §11.4.263: never signal pgid <= 1
            try:
                os.killpg(pgid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass

    def now(self):
        return self.clock.now()

    def evidence_class(self):
        return ("UNIT-HERMETIC (fixture binaries only; proves harness logic only, NOT any real agent; §11.4.289(C)(2))"
                if self.hermetic else "LIVE (real agent CLIs; PROVISIONAL while this vehicle is unreviewed, §11.4.290)")

    def write(self, name: str, obj):
        p = self.run_dir / name
        if isinstance(obj, str):
            G.write_private(p, G.redact(obj))
        else:  # R5/Q3: redact the object, never its serialised text (default=str applied once, before redaction)
            safe = json.loads(json.dumps(obj, default=str))
            G.write_private(p, G.dumps_redacted(safe, indent=2, sort_keys=True) + "\n")
        return p

    def resolve_bin(self, name, spec):
        """N1: LIVE mode takes the binary ONLY from the tracked window config (agent_binaries.<agent>.path, absolute
        or ~/ = passwd home): never from PATH, HOME or an environment variable. A null path is SKIP. HERMETIC mode
        takes LH_<AGENT>_BIN, confined to the fixture root. Either way the file's sha256 is compared with the
        window config's pin before anything runs: a mismatch is BLIND (no help preflight, no call)."""
        if name == "claude":
            alias, why = G.claude_gate()
            if not alias:
                raise _Verdict("BLOCKED_BY_DESIGN", why)
        decl = self.cfg.binaries[name]
        if self.hermetic:
            b = os.environ.get(spec["bin_env"])
            if not b:
                raise _Verdict("BLIND", f"hermetic mode requires {spec['bin_env']} (a fixture binary)")
        else:
            b = decl["path"]
            if not b:
                raise _Verdict("SKIP", f"binary_not_declared: agent_binaries.{name}.path is null in the window config")
        if not (os.path.isfile(b) and os.access(b, os.X_OK)):
            raise _Verdict("SKIP", f"binary_absent: {b}")
        try:
            real = G.confine_binary(b, self.hermetic, f"{name} binary")
            if not self.hermetic:
                G.assert_outside_repo(real)
        except G.GuardRefused as e:
            raise _Verdict("BLIND", str(e))
        try:
            fpin = G.pin_file(real)  # P5: hashed from the descriptor of the realpath that is then executed
        except OSError as e:
            raise _Verdict("BLIND", f"{name} binary {real} cannot be opened for pinning ({type(e).__name__})")
        got = fpin["sha256"]
        pin = decl["sha256"]
        self.pins[name] = {"path": b, "realpath": real, "exec_path": real, "sha256": got, "pinned_sha256": pin,
                           "stat": fpin["stat"],
                           "pin_status": "UNPINNED" if pin is None else ("MATCH" if pin == got else "MISMATCH")}
        self.file_pins[name] = fpin
        if pin is not None and pin != got:
            raise _Verdict("BLIND", f"{name} binary {real} sha256 {got[:16]} differs from the window config pin "
                                    f"{pin[:16]}: refused before any run")
        return real

    def attested(self, name):
        """-> (executables, scripts, native) allowed to HOLD the provider socket: the declared attested interpreters
        (e.g. node for pi) and the declared attested scripts, plus the pinned binary itself (as an executable AND,
        for a script run through its shebang, as the script). `native` is the pinned binary alone: option A, only a
        socket held by it can PASS. An unpinned binary is never attested (P1)."""
        pin = self.pins.get(name) or {}
        att = dict(self.cfg.binaries[name]["attested"])
        scr = dict(self.cfg.binaries[name]["attested_scripts"])
        native = {}
        if pin.get("pin_status") == "MATCH":
            att[pin["realpath"]] = pin["sha256"]
            scr[pin["realpath"]] = pin["sha256"]
            native[pin["realpath"]] = pin["sha256"]
        return att, scr, native

    def help_tokens(self, b, spec):
        argv = [x.replace("{bin}", b) for x in spec["help_argv"]]
        try:
            r = subprocess.run([self.timeout_bin, "-k", "5", str(HELP_TIMEOUT_S), *argv], capture_output=True,
                               text=True, encoding="utf-8", errors="replace", timeout=HELP_TIMEOUT_S + 10, stdin=subprocess.DEVNULL,
                               env=G.child_env(self.cfg, self.cur_agent, self.hermetic), check=False,
                               start_new_session=True)
        except (OSError, subprocess.SubprocessError) as e:
            raise _Verdict("BLIND", f"help preflight could not run: {type(e).__name__}")
        words = set(re.findall(r"(?<![\w-])(-{1,2}[\w-]+|\w[\w-]*)", r.stdout + r.stderr))
        missing = [t for t in spec["help_tokens"] if t not in words]
        if missing:
            raise _Verdict("BLIND", f"help preflight: flags {missing} not listed by {' '.join(spec['help_argv'])} "
                                    "(argv form UNCONFIRMED; a turn-limit flag is required where declared)")
        return words

    @staticmethod
    def build_argv(spec, b, model, prov, words):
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

    def scratch_dir(self, name, i):
        scratch = self.run_dir / "scratch" / f"lh_{name}_{i}_{os.getpid()}"
        if scratch.exists():
            raise _Verdict("BLIND", f"scratch {scratch} already exists")
        G.secure_mkdir(scratch)
        inside = subprocess.run([self.git_bin, "-C", str(scratch), "rev-parse", "--is-inside-work-tree"],
                                capture_output=True, text=True, check=False,
                                env={"PATH": G.CLEAN_PATH, "LC_ALL": "C"}).returncode == 0
        if inside:
            raise _Verdict("BLIND", "scratch cwd is inside a git work tree (the agent would load repo context)")
        return scratch

    # ---- one call
    def base_record(self, name, spec, i, argv, model, scratch):
        """Round 6 (F-1): the call record exists BEFORE the call, owned by the caller, so that whatever happens
        after the provider call (a decode fault, a read fault, a redaction fault) the record, the settle and the
        verdict are still written: see agent()."""
        bound = str(math.ceil(self.timeout) + 2)
        return {"agent": name, "call": i, "model": model, "argv": argv, "cwd": str(scratch),
                "kill_bound": {"wrapper": self.timeout_bin, "seconds": bound, "kill_after_s": 10},
                "binary": dict(self.pins.get(name) or {}),
                "turn_bound": spec.get("turn_bound") or "NONE: cost bounded only by the call timeout and the prompt",
                "evidence_class": self.evidence_class(), "started_utc": G.iso(G.utcnow()), "outcome": "NOT_STARTED",
                "identity": {"answer": None, "models": [], "ids": [], "usage_tokens": None, "usage_records": 0,
                             "errors": [], "is_error": False}}

    def call(self, name, spec, i, b, argv, model, scratch, rec):
        """Runs one agent call, filling the caller-owned `rec`; returns the agent's stderr. May raise after the
        provider call: the caller's envelope turns that into BLIND and still settles and records (F-1)."""
        khome = kimi_home(self.hermetic) if name == "kimi" else None
        wires_before = kimi_wires(khome, scratch.name) if khome else set()
        bound = rec["kill_bound"]["seconds"]
        env = G.child_env(self.cfg, name, self.hermetic)
        rec["child_env_names"] = sorted(env)
        if self.cancelled:  # P8: a stop that arrived after the reservation starts nothing
            rec.update({"ended_utc": G.iso(G.utcnow()), "rc": None, "outcome": "CANCELLED", "endpoints": [],
                        "sampler_samples": 0, "stderr_excerpt": "",
                        "identity": {"answer": None, "models": [], "ids": [], "usage_tokens": None,
                                     "usage_records": 0, "errors": [], "is_error": False}})
            return ""
        # N8: a kernel-held bound (coreutils timeout, SIGKILL 10 s after TERM) outlives a SIGKILLed harness
        p = subprocess.Popen([self.timeout_bin, "-k", "10", bound, *argv], cwd=scratch, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding="utf-8",
                             errors="replace", env=env, start_new_session=True)  # F-1: agent bytes never raise
        self.current = p
        smp = G.ConnSampler(p.pid, interval=0.1)
        smp.start()
        outcome, out, err = "EXITED", "", ""
        try:
            if self.cancelled:
                self._kill_current()
            out, err = p.communicate(timeout=self.timeout)
        except subprocess.TimeoutExpired:
            outcome = "TIMEOUT"
            self._kill_current()
            try:
                out, err = p.communicate(timeout=10)
            except subprocess.TimeoutExpired:  # F18a: a detached grandchild holds the pipes
                for s in (p.stdout, p.stderr):
                    if s:
                        s.close()
                p.wait(timeout=10)
                outcome = "TIMEOUT_PIPES_HELD"
        finally:
            self._kill_current()  # F-1: whatever raised, the process group never outlives the call
            self.current = None
            smp.stop()
        rec["outcome"] = outcome
        # the raw (redacted) streams are kept FIRST, before any parsing that could fault
        G.write_private(self.run_dir / f"{name}_call_{i}.stdout.txt", G.redact_ndjson(out or ""))
        G.write_private(self.run_dir / f"{name}_call_{i}.stderr.txt", G.redact(err or ""))
        rec["stderr_excerpt"] = G.redact(err or "")[-600:]
        if self.cancelled:
            outcome = "CANCELLED"
        fpin = self.file_pins.get(name)
        if fpin is not None and not G.pin_unchanged(fpin):  # P5: the file run must still be the file hashed
            rec["binary_changed"] = f"{fpin['realpath']} changed (inode, metadata or content) during the call"
        rec.update({"ended_utc": G.iso(G.utcnow()), "rc": p.returncode, "outcome": outcome})
        eps = smp.endpoints()
        for e in eps:
            ip = G.endpoint_ip(e["remote"])
            if ip.startswith("127.") or ip == "::1":
                e["local_listener"] = G.listener_identity(int(e["remote"].rsplit(":", 1)[1]))
        rec["endpoints"] = eps
        rec["sampler_samples"] = smp.samples
        try:
            ident = extract(json_events(out or ""), spec.get("id_keys", []))
        except G.GuardRefused as e:
            ident = {"answer": None, "models": [], "ids": [], "usage_tokens": None, "usage_records": 0,
                     "errors": [str(e)], "is_error": True}
        if khome:
            new = sorted(kimi_wires(khome, scratch.name) - wires_before)
            try:
                wire = kimi_wire_fields(new[0]) if len(new) == 1 else {}
            except G.GuardRefused as e:
                wire = {"error_parse": str(e)}
            ident["wire"] = wire
            ident["wire_sessions_new"] = len(new)
            for k in ("model", "reply_model"):
                if wire.get(k) and wire[k] not in ident["models"]:
                    ident["models"].append(wire[k])
            if wire.get("request_id"):
                ident["ids"].append({"wire.requestId": wire["request_id"]})
            if wire.get("usage_tokens"):
                cur = ident["usage_tokens"]
                ident["usage_tokens"] = (wire["usage_tokens"] if cur is None else
                                         (max(cur[0], wire["usage_tokens"][0]), max(cur[1], wire["usage_tokens"][1])))
            if not ident["answer"]:
                for ev in json_events(out or ""):
                    if ev.get("role") == "assistant":
                        ident["answer"] = _text_of(ev.get("content"))
        rec["identity"] = ident
        return err or ""

    def evaluate(self, name, rec, err, expected_ips):
        ident = rec["identity"]
        cmp_v = G.compare(ident["answer"], EXPECTED)
        rec["comparator"] = {"expected": EXPECTED, "verdict": cmp_v, "self_check_ok": self.self_checks["comparator_ok"]}
        if rec["outcome"] == "CANCELLED":
            return "CANCELLED", f"stopped by {self.cancelled}: process group killed, reservation kept"
        for m in ident["models"]:
            try:
                G.require_cheap(m, self.cfg.approved[name])
            except G.GuardRefused as e:
                return "FAIL_COST_TIER", f"responder reported model {m!r}: {e}"
        if rec["outcome"].startswith("TIMEOUT"):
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
        if rec.get("binary_changed"):
            return "BLIND", rec["binary_changed"]
        att, scr, native = self.attested(name)
        ok, why = G.identity_match(rec["endpoints"], expected_ips, self.cfg.registered_proxies, att, scr, native)
        nat, nwhy = G.native_holder(rec["endpoints"], expected_ips, native)
        rec["identity_match"] = {"ok": ok, "reason": why, "expected_ips": sorted(expected_ips),
                                 "attested_exes": sorted(att), "attested_scripts": sorted(scr),
                                 "native_holder": nat, "native_reason": nwhy}
        missing = []
        if (self.pins.get(name) or {}).get("pin_status") != "MATCH":
            missing.append("binary sha256 pin (agent_binaries." + name + ".sha256 is null)")
        if rec.get("cost_error"):
            return "FAIL", f"usage report could not be priced ({rec['cost_error']}); the projection was charged"
        if not ident["models"]:
            missing.append("model id")
        if not ident["ids"]:
            missing.append("provider response/request id")
        if not ok:
            missing.append("provider endpoint identity (" + why + ")")
        elif not nat:  # option A: an attested interpreter running a pinned script is never PASS
            missing.append(nwhy)
        if missing:
            return "PROVISIONAL", f"answer correct but {'; '.join(missing)} absent: not proven live (§11.4.289(D))"
        return "PASS", ""

    def budget(self, name):
        if self.ledger:
            return self.ledger.remaining(name), self.ledger.calls_made(name)
        calls = G.readonly_cumulative(self.cfg)
        tot = sum(c["usd"] for c in calls.values()) + self.planned
        mine = [c for c in calls.values() if c["agent"] == name]
        return min(self.cfg.cap - tot, self.caps[name] - sum(c["usd"] for c in mine)), len(mine)

    # ---- one agent
    def agent(self, name):
        spec = self.specs[name]
        self.cur_agent = name
        res = {"agent": name, "calls": [], "repeats_done": 0}
        try:
            b = self.resolve_bin(name, spec)
            try:
                prov, model, src = resolve_model(name, spec, self.hermetic)
                res.update({"provider": prov, "model": model, "model_source": src})
                if not model:
                    raise _Verdict("BLIND", f"no model id found ({src})")
                G.require_provider(name, prov, self.cfg, claude_open=name == "claude")
                G.require_cheap(model, self.cfg.approved[name])
            except G.ProviderRefused as e:
                raise _Verdict("REFUSED_PROVIDER", str(e))
            except G.TierRefused as e:
                raise _Verdict("REFUSED_TIER", str(e))
            except G.GuardRefused as e:
                raise _Verdict("BLIND", str(e))
            proj, pst = self.prices.projected(model, spec["projected_in_tokens"], spec["projected_out_tokens"])
            res.update({"projected_usd_per_call": round(proj, 4), "price_status": pst})
            want = self.a.repeats or spec["default_repeats"]
            remaining, made = self.budget(name)
            n = min(want, self.cfg.agent_max_calls[name] - made)
            if n < 1:
                raise _Verdict("REFUSED_SPEND", f"{name}: maximum call count {self.cfg.agent_max_calls[name]} reached")
            fit = math.floor((remaining + 1e-12) / proj)
            if fit < 1:
                raise _Verdict("REFUSED_SPEND", f"projected {proj:.4f} USD/call exceeds remaining budget {remaining:.4f} USD")
            if fit < n:
                res["repeats_reduced"] = f"{n} -> {fit} (budget)"
                n = fit
            res["repeats_planned"] = n
            try:
                self.window.check(self.now(), reserve_s=self.budget_s)
            except G.WindowRefused as e:
                raise _Verdict("REFUSED_WINDOW", str(e))
            if self.a.dry_run:
                self.planned += n * proj
                res["binary"] = dict(self.pins.get(name) or {})
                res["plan_argv"] = self.build_argv(spec, b, model, prov, {x["if_help"] for x in spec["argv"] if isinstance(x, dict)})
                raise _Verdict("PLANNED", "dry-run: no agent binary started")
            words = self.help_tokens(b, spec)
            argv = self.build_argv(spec, b, model, prov, words)
            expected_ips = set()
            for p in [prov.lower()] if prov else []:
                expected_ips |= G.resolve_endpoint_ips(self.cfg.endpoints.get(p, []), self.hermetic)
            verdicts = []
            for i in range(1, n + 1):
                if self.cancelled:
                    res["stopped"] = f"cancelled: {self.cancelled}"
                    break
                try:
                    self.window.check(self.now(), reserve_s=self.budget_s)
                except G.WindowRefused as e:
                    res["stopped"] = f"window: {e}"
                    break
                scratch = self.scratch_dir(name, i)
                cid = f"{self.run_dir.name}:{name}:{i}"
                # F-1: the record is built BEFORE the reservation, so nothing that can fault sits between them
                rec = self.base_record(name, spec, i, argv, model, scratch)
                try:
                    self.ledger.reserve(cid, name, model, proj, pst)
                except G.StopRequested as e:
                    res["stopped"] = f"stop: {e}"
                    break
                except G.SpendRefused as e:
                    res["stopped"] = f"spend: {e}"
                    break
                v, why = self.envelope(name, spec, i, b, argv, model, scratch, rec, cid, proj, pst, expected_ips)
                res["calls"].append({"call": i, "verdict": v, "reason": why})
                res["repeats_done"] = i
                verdicts.append(v)
                if v in ("FAIL_COST_TIER", "BLIND", "BLOCKED_QUOTA", "BLOCKED_AUTH", "CANCELLED") or str(rec.get("outcome")).startswith("TIMEOUT"):
                    res["stopped"] = f"after call {i}: {v}"
                    break
            v, why = self.aggregate(name, verdicts, res)
            raise _Verdict(v, why)
        except _Verdict as e:
            res["verdict"], res["reason"] = e.v, e.why
        return res

    def envelope(self, name, spec, i, b, argv, model, scratch, rec, cid, proj, pst, expected_ips):
        """Round 6 (F-1), the ONE post-reservation envelope: any exception after the reservation maps to BLIND;
        the settle and the call record are written in `finally`, so a reserved (possibly spent) call is never left
        unsettled and never left without a record. Returns (verdict, reason)."""
        err, v, why = "", "BLIND", "post-call envelope did not complete"
        try:
            err = self.call(name, spec, i, b, argv, model, scratch, rec)
        except Exception as e:  # noqa: BLE001 — every post-call fault is BLIND, never a crash
            rec["post_call_error"] = f"{type(e).__name__}: {G.redact(str(e))[:300]}"
            self._kill_current()
        finally:
            try:  # F-1: the settle preamble never raises; a malformed identity settles at the reservation
                u = (rec.get("identity") or {}).get("usage_tokens")
            except Exception as e:  # noqa: BLE001
                u = None
                rec.setdefault("post_call_error", f"{type(e).__name__}: call identity is not a mapping")
            st = G.settle_usage(self.ledger, self.prices, cid, model, u)  # P2: the one never-raising path
            if st["cost_error"]:
                rec["cost_error"] = st["cost_error"]
            rec["cost"] = {"projected_usd": round(proj, 6),
                           "actual_usd": None if st["actual_usd"] is None else round(st["actual_usd"], 6),
                           "charged_usd": None if st["charged_usd"] is None else round(st["charged_usd"], 6),
                           "basis": st["basis"], "settled": st["settled"], "usage_tokens": u,
                           "price_status": pst}
            try:
                if rec.get("post_call_error"):
                    v, why = "BLIND", f"post-call fault ({rec['post_call_error']}); call settled and recorded"
                else:
                    v, why = self.evaluate(name, rec, err, expected_ips)
            except Exception as e:  # noqa: BLE001
                rec["post_call_error"] = f"{type(e).__name__} in evaluation: {G.redact(str(e))[:300]}"
                v, why = "BLIND", f"evaluation fault ({rec['post_call_error']}); call settled and recorded"
            rec["verdict"], rec["reason"] = v, why
            try:
                self.write(f"{name}_call_{i}.json", rec)
            except Exception as e:  # noqa: BLE001 — the record could not be written: BLIND, never silent
                v, why = "BLIND", f"call record could not be written ({type(e).__name__}); call settled"
        return v, why

    @staticmethod
    def aggregate(name, vs, res):
        stopped = res.get("stopped", "")
        if not vs:
            for key, v in (("cancelled", "CANCELLED"), ("stop", "REFUSED_STOP"), ("spend", "REFUSED_SPEND")):
                if stopped.startswith(key):
                    return v, stopped
            return "REFUSED_WINDOW", stopped or "no call made"
        for v in ("FAIL_COST_TIER", "FAIL", "BLIND", "CANCELLED", "BLOCKED_QUOTA", "BLOCKED_AUTH", "PROVISIONAL"):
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
            if x not in G.WindowConfig.AGENTS:
                refuse(f"unknown agent {x!r}")
        results = {}
        for x in agents:
            if self.cancelled:
                results[x] = {"agent": x, "verdict": "CANCELLED", "reason": f"stopped by {self.cancelled}",
                              "calls": [], "repeats_done": 0}
                continue
            try:
                results[x] = self.agent(x)
            except Exception as e:  # noqa: BLE001 — F-1: one agent's fault never stops the next agent
                self._kill_current()
                results[x] = {"agent": x, "verdict": "BLIND", "calls": [], "repeats_done": 0,
                              "reason": f"harness fault outside a call ({type(e).__name__}: {G.redact(str(e))[:200]})"}
        cum = (self.ledger.cumulative() if self.ledger else
               round(sum(c["usd"] for c in G.readonly_cumulative(self.cfg).values()), 6))
        summary = {"evidence_class": self.evidence_class(), "dry_run": self.a.dry_run, "prompt": PROMPT,
                   "expected": EXPECTED, "window_id": self.cfg.window_id,
                   "window_utc": [G.iso(self.window.start), G.iso(self.window.end)], "cap_usd": self.cfg.cap,
                   "agent_caps_usd": self.caps, "agent_max_calls": self.cfg.agent_max_calls,
                   "self_checks": self.self_checks, "ledger": str(self.cfg.ledger_path), "window_config": self.cfg.path,
                   "cumulative_usd": round(cum, 6), "dry_run_planned_usd": round(self.planned, 6),
                   "cancelled_by": self.cancelled, "agents": results, "harness_sha256": G.sha256_file(__file__),
                   "guard_sha256": G.sha256_file(G.__file__), "finished_utc": G.iso(G.utcnow())}
        summary_ok = True
        try:
            self.write("summary.json", summary)
        except Exception as e:  # noqa: BLE001
            summary_ok = False
            print(f"live_agent_harness: summary.json could not be written ({type(e).__name__}): BLIND", file=sys.stderr)
        lines = [f"{G.sha256_file(p)}  {p.name}" for p in sorted(self.run_dir.glob("*"))
                 if p.is_file() and p.name != "SHA256SUMS"]
        G.write_private(self.run_dir / "SHA256SUMS", "\n".join(lines) + "\n")
        hdr = "DRY-RUN (no agent binary started, no model call)" if self.a.dry_run else self.evidence_class()
        print(f"live_agent_harness: {hdr}")
        for x, r in results.items():
            extra = f" projected_usd={r.get('projected_usd_per_call')}/call x{r.get('repeats_planned', 0)} price={r.get('price_status')}" \
                if self.a.dry_run else f" calls={r['repeats_done']}"
            print(f"  {x:9s} {r['verdict']:18s} provider={r.get('provider')} model={r.get('model')}{extra}  {r.get('reason', '')}")
            if self.a.dry_run and r.get("plan_argv"):
                print(f"            argv(UNCONFIRMED, before help preflight): {r['plan_argv']}")
        print(f"  evidence: {self.run_dir}\n  ledger  : {self.cfg.ledger_path} cumulative_usd={summary['cumulative_usd']}"
              + (f" planned_usd={summary['dry_run_planned_usd']}" if self.a.dry_run else ""))
        if self.a.dry_run:  # N12: a dry-run with a BLIND row is not a clean plan
            if self.cancelled:
                return 3
            return 2 if (not summary_ok or any(r["verdict"] == "BLIND" for r in results.values())) else 0
        code = "0" if summary_ok else "2"
        for r in results.values():
            c = VERDICT_EXIT.get(r["verdict"], "2")
            if EXIT_RANK[c] > EXIT_RANK[code]:
                code = c
        return int(code)


def parse_args(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--agents", required=True, help="comma list of pi,opencode,kimi,claude")
    ap.add_argument("--agent-cap", action="append", help="agent=USD (may only LOWER the window sub-cap)")
    ap.add_argument("--repeats", default="0", help="repeats per agent, 0..3 (0 = agent default; kimi max 1)")
    ap.add_argument("--dry-run", action="store_true", help="start no agent binary; print the plan")
    ap.add_argument("--hermetic-test", action="store_true", help="tests only: fixture binaries, test window config")
    a = ap.parse_args(argv)
    try:
        a.repeats = G.parse_int(a.repeats, "--repeats", 0, 3)
    except G.GuardRefused as e:
        refuse(str(e))
    return a


if __name__ == "__main__":
    sys.exit(Run(parse_args()).main())
