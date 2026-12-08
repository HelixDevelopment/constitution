#!/usr/bin/env python3
"""live_guard.py — the guard library for operator-approved LIVE model calls (spend, window, tier, provider,
identity, oracle, redaction). Shared by scripts/testing/live_agent_harness.py and scripts/testing/live_model_matrix.py.

PURPOSE
  Every real, billable agent/model call passes through these guards BEFORE it starts. Round-2 design (review
  NO-GO round 1, findings F1-F19): every input is validated by ONE strict parser per kind, and the shared state
  (window, caps, approved models, providers, endpoints, ledger location) comes from ONE tracked window config
  (scripts/testing/live_window.json), never from per-invocation arguments.

  * WindowConfig  — the tracked DATA for the operator-approved window: window id + start/end (may only narrow the
                    hard outer bound DEFAULT_WINDOW_*), total cap (hard maximum USD 20.00), per-agent sub-caps,
                    per-agent maximum call counts (Kimi: 1), approved model ids per agent (exact allowlist),
                    allowed providers per agent, provider endpoint hosts, registered real-proxy executable hashes,
                    and the evidence base. The ledger path is DERIVED: <evidence_base>/spend.jsonl. In live mode
                    the config is always the tracked file; another config is honoured only in hermetic tests.
  * Ledger        — ONE append-only JSONL ledger per window (flock-serialised, fsync). The header pins window id,
                    cap, sub-caps and max calls; a mismatching header is refused. Every row is validated on read
                    (non-finite or negative values => BLIND). settle() charges max(actual, projected): absent,
                    zero or under-reported usage can never free a reservation. A genesis marker next to the
                    ledger makes a deleted ledger a refusal instead of a silent reset. A STOP file next to the
                    ledger refuses every further call.
  * Window        — refuses before the start and when now + call budget passes the end; the call budget must be
                    finite and > 0 (a negative timeout can no longer reach past the end).
  * require_cheap — the model id must be in the window's exact approved allowlist AND classify `cheap` in the ONE
                    resolver scripts/lib/model_cost_policy.sh (§11.4.301), run in a CLEAN environment (env -i, no
                    BASH_ENV, no exported functions) after a control-needle self-check (a known-expensive id must
                    answer `expensive`, a known-cheap one `cheap`, an unknown one `unknown`; otherwise BLIND).
                    fable and HELIX_ALLOW_EXPENSIVE_MODELS=1 are refusals.
  * identity_match — PASS identity requires an observed TCP endpoint inside the provider's declared endpoint
                    set; a loopback endpoint counts only when its listener executable hash is a registered real
                    proxy. Loopback/private literals in the endpoint set are refused outside hermetic tests.
  * compare       — closed-form oracle with golden-good / golden-bad / control-needle self-check (§11.4.107(10)).
  * redact        — removes credential values (by variable-name class, plus values registered by the caller) and
                    token shapes before anything is stored or printed (§11.4.10); self-checked.

INPUTS   explicit arguments; DATA files scripts/testing/live_window.json and live_harness_prices.json.
OUTPUTS  the ledger, its .lock, .genesis files only. No network (endpoint hostnames are resolved only by
         resolve_endpoint_ips(), which the harness calls in live mode). No model call.
EXIT     library; raises GuardRefused and its subclasses.
Classification: universal (§11.4.17); window, caps, prices, providers are consumer DATA (§11.4.35).
"""
from __future__ import annotations

import datetime as dt
import decimal
import fcntl
import hashlib
import ipaddress
import json
import math
import os
import pathlib
import re
import socket
import subprocess
import threading
import time

REPO = pathlib.Path(__file__).resolve().parents[2]
POLICY_LIB = REPO / "scripts/lib/model_cost_policy.sh"
WINDOW_CONFIG = REPO / "scripts/testing/live_window.json"
FIXTURE_ROOT = REPO / "tests/testing/fixtures"
UTC = dt.UTC

HARD_MAX_CAP_USD = 20.00
DEFAULT_WINDOW_START = dt.datetime(2026, 12, 8, 19, 50, tzinfo=UTC)  # 20:50 CET
DEFAULT_WINDOW_END = dt.datetime(2026, 12, 8, 23, 50, tzinfo=UTC)    # 00:50 CET on 2026-12-09
SAFETY_FACTOR = 1.25  # every cost estimate is multiplied by this: conservative
CONSERVATIVE_IN_PER_MTOK = 5.00   # model without a price row: UNCONFIRMED_CONSERVATIVE_DEFAULT
CONSERVATIVE_OUT_PER_MTOK = 25.00
CLEAN_PATH = "/usr/bin:/bin"
TIER_NEEDLES = (("claude-opus-4-8", "expensive"), ("deepseek-v4-pro", "expensive"),
                ("deepseek-v4-flash", "cheap"), ("zz-needle-unknown-model-q7", "unknown"))
NATIVE_ALIASES = tuple(f"claude{i}" for i in range(1, 6))
ANTHROPIC_ENV = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL")


class GuardRefused(Exception):
    """A guard refused or could not decide (fail closed)."""


class SpendRefused(GuardRefused):
    pass


class WindowRefused(GuardRefused):
    pass


class TierRefused(GuardRefused):
    pass


class ProviderRefused(GuardRefused):
    pass


class StopRequested(GuardRefused):
    pass


def utcnow() -> dt.datetime:
    return dt.datetime.now(UTC)


class Clock:
    """Wall clock, or (hermetic tests only) a fake START time that keeps running at real elapsed speed, so a
    per-call window re-check sees time pass exactly as it would in a live run."""

    def __init__(self, fake: dt.datetime | None = None):
        self.fake, self.t0 = fake, time.monotonic()

    def now(self) -> dt.datetime:
        if self.fake is None:
            return utcnow()
        return self.fake + dt.timedelta(seconds=time.monotonic() - self.t0)


def iso(t: dt.datetime) -> str:
    return t.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%S.%fZ")


# ---------------------------------------------------------------- ONE strict parser per kind
def parse_decimal(value, what: str, *, minimum: float, inclusive: bool, maximum: float | None = None) -> float:
    """The one strict number validator. Accepts int, float or a decimal string; refuses bool, NaN, Infinity,
    values below the minimum (or equal to it when not inclusive) and above the maximum. Returns a float."""
    if isinstance(value, bool) or value is None:
        raise GuardRefused(f"{what}: {value!r} is not a number")
    try:
        d = decimal.Decimal(value.strip() if isinstance(value, str) else repr(value))
    except (decimal.InvalidOperation, ValueError, TypeError) as e:
        raise GuardRefused(f"{what}: {value!r} is not a decimal number") from e
    if not d.is_finite():
        raise GuardRefused(f"{what}: {value!r} is not finite")
    lo = decimal.Decimal(repr(float(minimum)))
    if d < lo or (d == lo and not inclusive):
        raise GuardRefused(f"{what}: {value!r} must be {'>=' if inclusive else '>'} {minimum}")
    if maximum is not None and d > decimal.Decimal(repr(float(maximum))):
        raise GuardRefused(f"{what}: {value!r} must be <= {maximum}")
    return float(d)


def parse_money(value, what: str, *, allow_zero: bool = False, maximum: float | None = None) -> float:
    return parse_decimal(value, what, minimum=0.0, inclusive=allow_zero, maximum=maximum)


def parse_seconds(value, what: str, lo: float, hi: float) -> float:
    return parse_decimal(value, what, minimum=lo, inclusive=True, maximum=hi)


def parse_int(value, what: str, lo: int, hi: int) -> int:
    f = parse_decimal(value, what, minimum=lo, inclusive=True, maximum=hi)
    if f != int(f):
        raise GuardRefused(f"{what}: {value!r} is not an integer")
    return int(f)


def _no_constants(name):
    raise ValueError(f"non-finite JSON constant {name} is refused")


def strict_json(text: str, what: str):
    try:
        return json.loads(text, parse_constant=_no_constants)
    except ValueError as e:
        raise GuardRefused(f"{what}: not strict JSON ({e})") from e


# ---------------------------------------------------------------- window config
def _ts(v, what):
    try:
        t = dt.datetime.fromisoformat(str(v))
    except ValueError as e:
        raise GuardRefused(f"{what}: {v!r} is not an ISO timestamp") from e
    if t.tzinfo is None:
        raise GuardRefused(f"{what}: {v!r} has no time zone")
    return t


def _is_local_literal(host: str) -> bool:
    if host.lower() in ("localhost", "localhost.localdomain"):
        return True
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        return False
    return ip.is_loopback or ip.is_private or ip.is_link_local or ip.is_unspecified


class WindowConfig:
    AGENTS = ("pi", "opencode", "kimi", "claude")

    def __init__(self, d: dict, path, hermetic: bool):
        if not isinstance(d, dict):
            raise GuardRefused(f"window config {path}: not an object")
        self.path, self.hermetic = str(path), hermetic
        self.window_id = str(d.get("window_id") or "")
        if not re.fullmatch(r"[A-Za-z0-9._-]{4,80}", self.window_id):
            raise GuardRefused("window config: window_id missing or malformed")
        self.start = _ts(d.get("start_utc"), "start_utc")
        self.end = _ts(d.get("end_utc"), "end_utc")
        self.cap = parse_money(d.get("cap_usd"), "cap_usd", maximum=HARD_MAX_CAP_USD)
        caps, maxc, appr, provs = (d.get(k) for k in ("agent_caps_usd", "agent_max_calls", "approved_models",
                                                     "allowed_providers"))
        for name, obj in (("agent_caps_usd", caps), ("agent_max_calls", maxc), ("approved_models", appr),
                          ("allowed_providers", provs)):
            if not isinstance(obj, dict) or set(obj) != set(self.AGENTS):
                raise GuardRefused(f"window config: {name} must name exactly {list(self.AGENTS)}")
        self.agent_caps = {a: parse_money(caps[a], f"agent_caps_usd.{a}", maximum=self.cap) for a in self.AGENTS}
        self.agent_max_calls = {a: parse_int(maxc[a], f"agent_max_calls.{a}", 0, 3) for a in self.AGENTS}
        self.approved = {}
        for a in self.AGENTS:
            ids = appr[a]
            if not isinstance(ids, list) or not all(isinstance(x, str) and x for x in ids):
                raise GuardRefused(f"window config: approved_models.{a} must be a list of ids")
            if any("fable" in x.lower() for x in ids):
                raise GuardRefused(f"window config: approved_models.{a} contains a fable id")
            self.approved[a] = list(ids)
        self.providers = {}
        for a in self.AGENTS:
            ps = provs[a]
            if not isinstance(ps, list) or not all(isinstance(x, str) and x for x in ps):
                raise GuardRefused(f"window config: allowed_providers.{a} must be a list")
            self.providers[a] = [x.lower() for x in ps]
        eps = d.get("provider_endpoints")
        if not isinstance(eps, dict):
            raise GuardRefused("window config: provider_endpoints must be an object")
        self.endpoints = {}
        for p, hosts in eps.items():
            if not isinstance(hosts, list) or not hosts or not all(isinstance(h, str) and h for h in hosts):
                raise GuardRefused(f"window config: provider_endpoints.{p} must be a non-empty list")
            if not hermetic and any(_is_local_literal(h) for h in hosts):
                raise GuardRefused(f"window config: provider_endpoints.{p} names a loopback/private host "
                                   "(only a hermetic test config may)")
            self.endpoints[p.lower()] = list(hosts)
        for a in self.AGENTS:
            for p in self.providers[a]:
                if p not in self.endpoints:
                    raise GuardRefused(f"window config: provider {p} of {a} has no provider_endpoints entry")
        proxies = d.get("registered_proxies_sha256", [])
        if not isinstance(proxies, list) or not all(isinstance(x, str) and re.fullmatch(r"[0-9a-f]{64}", x)
                                                     for x in proxies):
            raise GuardRefused("window config: registered_proxies_sha256 must be a list of sha256 hex digests")
        self.registered_proxies = set(proxies)
        eb = d.get("evidence_base")
        if not isinstance(eb, str) or not eb.startswith("/"):
            raise GuardRefused("window config: evidence_base must be an absolute path")
        self.evidence_base = assert_outside_repo(eb)
        self.ledger_path = self.evidence_base / "spend.jsonl"

    @classmethod
    def load(cls, hermetic: bool, override_env: str):
        """Live mode: always the tracked file; the override variable is itself a refusal. Hermetic: the override
        variable is required (a test must never write the real window ledger)."""
        ov = os.environ.get(override_env)
        if not hermetic:
            if ov:
                raise GuardRefused(f"{override_env} is set in live mode: the window config is the tracked file only")
            path = WINDOW_CONFIG
        else:
            if not ov:
                raise GuardRefused(f"hermetic mode requires {override_env} (a test config outside the repo)")
            path = assert_outside_repo(ov)
        try:
            text = pathlib.Path(path).read_text()
        except OSError as e:
            raise GuardRefused(f"cannot read window config {path}: {type(e).__name__}") from e
        return cls(strict_json(text, f"window config {path}"), path, hermetic)

    def window(self):
        return Window(self.start, self.end)


# ---------------------------------------------------------------- ledger
class Ledger:
    """ONE append-only JSONL ledger per window. Line kinds: header {window_id, cap_usd, agent_caps_usd,
    agent_max_calls}, reserve {call_id, agent, model, projected_usd, price_status}, settle {call_id,
    actual_usd|null, charged_usd, basis}. charged = max(actual, projected); cumulative() sums charged for settled
    calls and projected for unsettled ones."""

    def __init__(self, cfg: WindowConfig, lower_caps: dict | None = None):
        self.cfg, self.path, self.cap = cfg, cfg.ledger_path, cfg.cap
        self.agent_caps = dict(cfg.agent_caps)
        for a, v in (lower_caps or {}).items():
            if a not in self.agent_caps:
                raise GuardRefused(f"agent cap for unknown agent {a!r}")
            v = parse_money(v, f"agent cap {a}")
            if v > self.agent_caps[a]:
                raise GuardRefused(f"agent cap {a}={v} would RAISE the window sub-cap {self.agent_caps[a]}")
            self.agent_caps[a] = v
        self.path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        genesis = pathlib.Path(str(self.path) + ".genesis")
        hdr = {"kind": "header", "window_id": cfg.window_id, "cap_usd": cfg.cap, "agent_caps_usd": cfg.agent_caps,
               "agent_max_calls": cfg.agent_max_calls}
        with self._locked():
            if not self.path.exists():
                if genesis.exists():
                    raise GuardRefused(f"{genesis} exists but the ledger is gone: refusing a silent reset of the "
                                       "window total (restore the ledger or record an operator decision)")
                self._append(dict(hdr, created_utc=iso(utcnow())))
                genesis.write_text(json.dumps({"window_id": cfg.window_id, "created_utc": iso(utcnow())}) + "\n")
            rows = self._rows()
            h = rows[0] if rows else {}
            if h.get("kind") != "header" or any(h.get(k) != hdr[k] for k in hdr):
                raise GuardRefused(f"ledger {self.path} header does not match the window config (window id, cap, "
                                   "sub-caps or max calls differ): refusing")

    def _locked(self):
        lg = self

        class _L:
            def __enter__(self):
                self.f = open(str(lg.path) + ".lock", "a")
                fcntl.flock(self.f, fcntl.LOCK_EX)
                return self

            def __exit__(self, *a):
                fcntl.flock(self.f, fcntl.LOCK_UN)
                self.f.close()
        return _L()

    def _rows(self) -> list:
        if not self.path.exists():
            return []
        rows = []
        for n, line in enumerate(self.path.read_text().splitlines(), 1):
            if not line.strip():
                continue
            r = strict_json(line, f"ledger line {n}")
            if not isinstance(r, dict):
                raise GuardRefused(f"ledger line {n} is not an object")
            rows.append(r)
        return rows

    def _append(self, row: dict):
        with open(self.path, "a") as f:
            f.write(json.dumps(row, sort_keys=True, allow_nan=False) + "\n")
            f.flush()
            os.fsync(f.fileno())

    @staticmethod
    def totals(rows):
        """call_id -> {agent, usd}. Every value is validated; a malformed row raises (BLIND, fail closed)."""
        calls = {}
        for n, r in enumerate(rows, 1):
            k = r.get("kind")
            if k == "reserve":
                calls[r["call_id"]] = {"agent": r["agent"], "projected": parse_money(r["projected_usd"],
                                                                                   f"ledger row {n} projected_usd")}
                calls[r["call_id"]]["usd"] = calls[r["call_id"]]["projected"]
            elif k == "settle":
                c = calls.get(r.get("call_id"))
                if c is None:
                    raise GuardRefused(f"ledger row {n}: settle for an unknown call")
                ch = parse_money(r.get("charged_usd"), f"ledger row {n} charged_usd", allow_zero=True)
                if ch < c["projected"]:
                    raise GuardRefused(f"ledger row {n}: charged {ch} below the reservation {c['projected']}")
                c["usd"] = ch
            elif k != "header":
                raise GuardRefused(f"ledger row {n}: unknown kind {k!r}")
        return calls

    def cumulative(self, agent: str | None = None) -> float:
        with self._locked():
            calls = self.totals(self._rows())
        return sum(c["usd"] for c in calls.values() if agent is None or c["agent"] == agent)

    def calls_made(self, agent: str) -> int:
        with self._locked():
            return sum(1 for c in self.totals(self._rows()).values() if c["agent"] == agent)

    def remaining(self, agent: str) -> float:
        return min(self.cap - self.cumulative(), self.agent_caps[agent] - self.cumulative(agent))

    def stop_file(self) -> pathlib.Path:
        return pathlib.Path(str(self.path) + ".STOP")

    def reserve(self, call_id: str, agent: str, model: str, projected_usd, price_status: str):
        projected_usd = parse_money(projected_usd, "projected_usd")
        if self.stop_file().exists():
            raise StopRequested(f"stop file {self.stop_file()} exists: no further call")
        if agent not in self.agent_caps:
            raise GuardRefused(f"unknown agent {agent!r} for the window ledger")
        with self._locked():
            calls = self.totals(self._rows())
            if call_id in calls:
                raise GuardRefused(f"duplicate call id {call_id}")
            total = sum(c["usd"] for c in calls.values())
            if total + projected_usd > self.cap + 1e-12:
                raise SpendRefused(f"projected total {total + projected_usd:.4f} USD would exceed cap {self.cap:.2f}")
            mine = [c for c in calls.values() if c["agent"] == agent]
            at = sum(c["usd"] for c in mine)
            if at + projected_usd > self.agent_caps[agent] + 1e-12:
                raise SpendRefused(f"{agent}: projected {at + projected_usd:.4f} USD would exceed sub-cap "
                                   f"{self.agent_caps[agent]:.2f}")
            if len(mine) >= self.cfg.agent_max_calls[agent]:
                raise SpendRefused(f"{agent}: {len(mine)} call(s) already made in this window; the maximum is "
                                   f"{self.cfg.agent_max_calls[agent]}")
            self._append({"kind": "reserve", "call_id": call_id, "agent": agent, "model": model,
                          "projected_usd": round(projected_usd, 6), "price_status": price_status, "utc": iso(utcnow())})

    def settle(self, call_id: str, actual_usd, basis: str) -> float:
        """Charges max(actual, projected) and returns the charged amount. actual None = usage absent."""
        actual = None if actual_usd is None else parse_money(actual_usd, "actual_usd", allow_zero=True)
        with self._locked():
            c = self.totals(self._rows()).get(call_id)
            if c is None:
                raise GuardRefused(f"settle for unknown call {call_id}")
            charged = max(c["projected"], actual if actual is not None else 0.0)
            self._append({"kind": "settle", "call_id": call_id,
                          "actual_usd": None if actual is None else round(actual, 6),
                          "charged_usd": round(charged, 6), "basis": basis, "utc": iso(utcnow())})
        return charged


def readonly_cumulative(cfg: WindowConfig) -> dict:
    """Dry-run view of the window ledger without writing anything. Missing file = empty."""
    p = cfg.ledger_path
    if not p.exists():
        return {}
    rows = []
    for n, line in enumerate(p.read_text().splitlines(), 1):
        if line.strip():
            rows.append(strict_json(line, f"ledger line {n}"))
    return Ledger.totals(rows)


# ---------------------------------------------------------------- window
class Window:
    def __init__(self, start: dt.datetime | None = None, end: dt.datetime | None = None):
        self.start = start or DEFAULT_WINDOW_START
        self.end = end or DEFAULT_WINDOW_END
        if self.start < DEFAULT_WINDOW_START or self.end > DEFAULT_WINDOW_END or self.start >= self.end:
            raise GuardRefused("the window may only be narrowed inside the operator window, never extended")

    def check(self, now: dt.datetime, reserve_s):
        reserve_s = parse_seconds(reserve_s, "call budget (s)", 1, 3600)
        if now < self.start:
            raise WindowRefused(f"now {iso(now)} is before the window start {iso(self.start)}")
        if now + dt.timedelta(seconds=reserve_s) > self.end:
            raise WindowRefused(f"now {iso(now)} + {reserve_s:.0f}s call budget passes the window end {iso(self.end)}")


def clock_synchronised() -> tuple[bool, str]:
    """Live-mode clock check (F18c): systemd-timesyncd/chrony via timedatectl. Unknown is not synchronised."""
    try:
        r = subprocess.run(["timedatectl", "show", "-p", "NTPSynchronized", "--value"], capture_output=True,
                           text=True, timeout=10, check=False)
    except (OSError, subprocess.SubprocessError) as e:
        return False, f"timedatectl unavailable ({type(e).__name__})"
    v = r.stdout.strip()
    return v == "yes", f"NTPSynchronized={v or '?'}"


# ---------------------------------------------------------------- tier (§11.4.301), clean environment
_TIER_CACHE: dict = {}


def model_tier(model: str, policy_lib=POLICY_LIB) -> str:
    lib = pathlib.Path(policy_lib)
    if not lib.is_file():
        raise GuardRefused(f"cost-policy library not found: {lib} (cannot classify: BLIND)")
    # F5: env -i equivalent — nothing of the caller's environment (BASH_ENV, BASH_FUNC_*, PATH, HELIX_*) reaches it
    env = {"PATH": CLEAN_PATH, "LC_ALL": "C"}
    r = subprocess.run(["/bin/bash", "--noprofile", "--norc", "-c", '. "$1" && helix_model_tier "$2"', "_",
                        str(lib), model], capture_output=True, text=True, timeout=20, env=env, check=False)
    out = r.stdout.strip()
    if out not in ("cheap", "expensive", "unknown"):
        raise GuardRefused(f"cost-policy classifier gave no answer (rc={r.returncode}): BLIND")
    return out


def tier_self_check(policy_lib=POLICY_LIB):
    """Control needles: the classifier must still tell expensive, cheap and unknown apart. Cached per library."""
    key = str(policy_lib)
    if key not in _TIER_CACHE:
        got = [(m, want, model_tier(m, policy_lib)) for m, want in TIER_NEEDLES]
        bad = [g for g in got if g[1] != g[2]]
        _TIER_CACHE[key] = (not bad, {"needles": len(got), "mismatches": bad})
    return _TIER_CACHE[key]


def approved_match(model: str, approved) -> bool:
    """Exact id, or the id with a provider date suffix (-YYYYMMDD; UNCONFIRMED convention of reported ids)."""
    return any(model == a or re.fullmatch(re.escape(a) + r"-20\d{6}", model) for a in approved)


def require_cheap(model: str, approved, policy_lib=POLICY_LIB) -> str:
    if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
        raise TierRefused("HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; this window is cheap-tier only: unset it")
    if not model:
        raise TierRefused("empty model id")
    if "fable" in model.lower():
        raise TierRefused(f"model {model!r}: fable is never permitted (§11.4.209/§11.4.231/§11.4.301)")
    if not approved_match(model, approved):
        raise TierRefused(f"model {model!r} is not in the window's approved allowlist {list(approved)}")
    ok, det = tier_self_check(policy_lib)
    if not ok:
        raise GuardRefused(f"cost-policy classifier failed its control needles {det['mismatches']}: BLIND")
    tier = model_tier(model, policy_lib)
    if tier != "cheap":
        raise TierRefused(f"model {model!r} classified {tier!r} by model_cost_policy.sh; only cheap is permitted")
    return tier


# ---------------------------------------------------------------- provider (F6)
def require_provider(agent: str, provider, cfg: WindowConfig, claude_open: bool) -> str:
    p = (provider or "").lower()
    if not p:
        raise ProviderRefused(f"{agent}: provider unknown; only {cfg.providers[agent]} are allowed")
    if p not in cfg.providers[agent]:
        raise ProviderRefused(f"{agent}: provider {p!r} is not allowed (allowed: {cfg.providers[agent]})")
    if agent != "claude" and re.search(r"anthropic|claude", p):
        raise ProviderRefused(f"{agent}: a Claude/Anthropic route is refused outside the Claude leg")
    if agent == "claude" and not claude_open:
        raise ProviderRefused("claude leg is closed")
    return p


def claude_gate(env=None):
    """-> (alias or None, reason). Open only when LH_CLAUDE_ALIAS is exactly one of claude1..5 and is listed in
    the operator-supplied LH_CLAUDE_ALIAS_SCOPE. Shared by the harness and the matrix."""
    env = os.environ if env is None else env
    alias = env.get("LH_CLAUDE_ALIAS", "")
    scope = [s.strip() for s in env.get("LH_CLAUDE_ALIAS_SCOPE", "").split(",") if s.strip()]
    if not alias:
        return None, "default refuse: LH_CLAUDE_ALIAS not set (D20 jail/verifier has not reached GO)"
    if alias not in NATIVE_ALIASES:
        return None, f"LH_CLAUDE_ALIAS={alias!r} is not exactly one of claude1..claude5"
    if alias not in scope:
        return None, f"alias {alias} is not in the operator-supplied LH_CLAUDE_ALIAS_SCOPE"
    return alias, ""


def child_env(base: dict, drop_prefixes=("LH_", "LM_")) -> dict:
    """Environment for an agent child: harness variables and EVERY Anthropic credential/route variable removed
    (F6, §11.4.187)."""
    return {k: v for k, v in base.items() if not k.startswith(drop_prefixes) and k not in ANTHROPIC_ENV}


# ---------------------------------------------------------------- binaries (F2)
def confine_binary(path, hermetic: bool, what: str) -> str:
    """Hermetic mode: the binary must resolve (realpath) inside FIXTURE_ROOT, else refuse — a hermetic run can
    never execute a real agent or curl. Live mode: returned as is."""
    real = os.path.realpath(path)
    if hermetic:
        root = str(FIXTURE_ROOT.resolve())
        if not (real == root or real.startswith(root + os.sep)):
            raise GuardRefused(f"hermetic mode: {what} resolves to {real}, outside the fixture root {root}")
    return real


# ---------------------------------------------------------------- prices
class Prices:
    def __init__(self, table: dict):
        if not isinstance(table, dict):
            raise GuardRefused("price table is not an object")
        self.table = {}
        for k, v in table.items():
            if k.startswith("_"):
                continue
            if not isinstance(v, dict):
                raise GuardRefused(f"price row {k} is not an object")
            self.table[k] = (parse_money(v.get("in_per_mtok"), f"price {k}.in_per_mtok"),
                             parse_money(v.get("out_per_mtok"), f"price {k}.out_per_mtok"),
                             str(v.get("status", "UNCONFIRMED")))

    @classmethod
    def load(cls, path):
        return cls(strict_json(pathlib.Path(path).read_text(), f"price table {path}"))

    def row(self, model: str):
        return self.table.get(model, (CONSERVATIVE_IN_PER_MTOK, CONSERVATIVE_OUT_PER_MTOK,
                                      "UNCONFIRMED_CONSERVATIVE_DEFAULT"))

    def projected(self, model: str, in_tokens: int, out_tokens: int):
        pi, po, st = self.row(model)
        in_tokens = parse_int(in_tokens, "in_tokens", 0, 10**9)
        out_tokens = parse_int(out_tokens, "out_tokens", 0, 10**9)
        return (in_tokens * pi + out_tokens * po) / 1_000_000 * SAFETY_FACTOR, st


_IN_KEYS = ("input_tokens", "prompt_tokens", "input", "cache_read_input_tokens", "cache_creation_input_tokens",
            "cacheRead", "cacheWrite", "cache_read", "cache_write")
_OUT_KEYS = ("output_tokens", "completion_tokens", "output", "reasoning_tokens", "reasoning")


def _count(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    if not math.isfinite(v) or v < 0:
        raise GuardRefused(f"usage count {v!r} is not a finite non-negative number")
    return int(v)


def usage_tokens(u):
    """(input_total, output_total) from a usage object, or None when it carries no counts. A negative or
    non-finite count raises (the caller then charges the projection)."""
    if not isinstance(u, dict):
        return None
    ins = [c for c in (_count(u.get(k)) for k in _IN_KEYS) if c is not None]
    outs = [c for c in (_count(u.get(k)) for k in _OUT_KEYS) if c is not None]
    if isinstance(u.get("cache"), dict):
        ins += [c for c in (_count(v) for v in u["cache"].values()) if c is not None]
    if not ins and not outs:
        return None
    return sum(ins), sum(outs)


# ---------------------------------------------------------------- endpoint identity (F11)
def resolve_endpoint_ips(hosts, hermetic: bool) -> set:
    """IP literals are taken as is. Hostnames are resolved only in live mode (a DNS lookup, as the agent itself
    makes); in hermetic tests they contribute nothing, so tests never touch the network."""
    ips = set()
    for h in hosts:
        try:
            ips.add(str(ipaddress.ip_address(h)))
            continue
        except ValueError:
            pass
        if hermetic:
            continue
        try:
            for fam, _t, _p, _c, sa in socket.getaddrinfo(h, 443, proto=socket.IPPROTO_TCP):
                ips.add(str(ipaddress.ip_address(sa[0])))
        except OSError:
            continue
    return ips


def endpoint_ip(remote: str) -> str:
    host = remote.rsplit(":", 1)[0].strip("[]")
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        return host
    if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped:
        return str(ip.ipv4_mapped)
    return str(ip)


def identity_match(endpoints, expected_ips: set, registered_proxies: set) -> tuple[bool, str]:
    """True when at least one observed endpoint is a declared provider IP, or a loopback endpoint whose listener
    executable hash is a registered real proxy (§11.4.289(D))."""
    for e in endpoints:
        ip = endpoint_ip(e["remote"])
        if ip in expected_ips:
            return True, f"endpoint {e['remote']} is a declared provider address"
        li = e.get("local_listener") or {}
        try:
            loop = ipaddress.ip_address(ip).is_loopback
        except ValueError:
            loop = False
        if loop and li.get("exe_sha256") in registered_proxies:
            return True, f"loopback endpoint {e['remote']} is a registered real proxy"
    return False, "no observed endpoint is a declared provider address or a registered real proxy"


# ---------------------------------------------------------------- oracle
_WRAP = re.compile(r"^[\s*`_\"']*(.*?)[\s*`_\"'.]*$", re.DOTALL)


def compare(text, expected: str) -> str:
    """PASS only when the answer, stripped of whitespace / markdown emphasis / a trailing period, IS the expected
    token. Containing it among other words is FAIL_FORMAT, a different value FAIL_WRONG_ANSWER, nothing FAIL_EMPTY."""
    if text is None or not str(text).strip():
        return "FAIL_EMPTY"
    core = _WRAP.match(str(text).strip()).group(1).strip()
    if core == expected:
        return "PASS"
    if re.search(rf"(?<![0-9A-Za-z]){re.escape(expected)}(?![0-9A-Za-z])", core):
        return "FAIL_FORMAT"
    return "FAIL_WRONG_ANSWER"


GOLDEN = [("42", "PASS"), ("  42.\n", "PASS"), ("**42**", "PASS"),
          ("43", "FAIL_WRONG_ANSWER"), ("420", "FAIL_WRONG_ANSWER"), ("", "FAIL_EMPTY"),
          ("The answer is 42", "FAIL_FORMAT")]


def comparator_self_check(compare_fn=compare, expected="42"):
    got = [(s, want, compare_fn(s, expected)) for s, want in GOLDEN]
    bad = [g for g in got if g[1] != g[2]]
    return (not bad), {"cases": len(got), "mismatches": [{"input": s, "want": w, "got": g} for s, w, g in bad]}


# ---------------------------------------------------------------- redaction (§11.4.10, F17)
_CRED_NAME = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH|COOKIE|SESSION)", re.IGNORECASE)
_SHAPES = [re.compile(p) for p in (
    r"sk-[A-Za-z0-9_\-]{8,}", r"(?i)bearer\s+[A-Za-z0-9._~+/=\-]+",
    r"eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+",
    (r"(?i)(authorization|x-api-key|api[_-]?key|password|secret|token|access|refresh|access_token|refresh_token)"
     r"(\"?\s*[:=]\s*\"?)[^\s\",}]+"))]
_REGISTERED: set = set()


def register_secret(value):
    """Values read from a credential FILE (not the environment) must be registered so redact() removes them."""
    if isinstance(value, str) and len(value) >= 6:
        _REGISTERED.add(value)


def redact(text: str, env=None) -> str:
    if not text:
        return text
    env = os.environ if env is None else env
    vals = {v for k, v in env.items() if _CRED_NAME.search(k) and v and len(v) >= 6} | _REGISTERED
    for v in sorted(vals, key=len, reverse=True):
        text = text.replace(v, "<REDACTED:value>")
    for rx in _SHAPES:
        if rx.groups >= 2:
            text = rx.sub(lambda m: m.group(1) + m.group(2) + "<REDACTED:shape>", text)
        else:
            text = rx.sub("<REDACTED:shape>", text)
    return text


def redaction_self_check():
    env = {"X_API_KEY": "needleSecretValue123", "PATH": "/usr/bin"}
    s = ("a needleSecretValue123 b sk-ant-needle00000 c Bearer abc.def+/= d access=QWxhZGRpbjpvcGVu e "
         "answer 42 /usr/bin")
    out = redact(s, env)
    ok = ("needleSecretValue123" not in out and "sk-ant-needle00000" not in out and "abc.def" not in out
          and "QWxhZGRpbjpvcGVu" not in out and "answer 42" in out and "/usr/bin" in out)
    return ok, {"output": out}


# ---------------------------------------------------------------- paths / files
def assert_outside_repo(path, repo=REPO):
    p = pathlib.Path(path).expanduser()
    probe, tail = p, []
    while not probe.exists() and probe != probe.parent:
        tail.append(probe.name)
        probe = probe.parent
    real = probe.resolve().joinpath(*reversed(tail))
    r = pathlib.Path(repo).resolve()
    if real == r or r in real.parents:
        raise GuardRefused(f"{path} resolves inside the repository {r}: evidence/ledger must live outside the tree")
    return real


def sha256_file(path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------- endpoint sampling via /proc
def _hex_addr(h: str) -> str:
    ip, port = h.split(":")
    port = int(port, 16)
    if len(ip) == 8:
        b = bytes.fromhex(ip)[::-1]
        return f"{'.'.join(str(x) for x in b)}:{port}"
    words = [bytes.fromhex(ip[i:i + 8])[::-1] for i in range(0, 32, 8)]
    raw = b"".join(words)
    if raw[:12] == b"\x00" * 10 + b"\xff\xff":
        return f"{'.'.join(str(x) for x in raw[12:])}:{port}"
    return f"[{ipaddress.IPv6Address(raw)}]:{port}"


def _tcp_table():
    out = {}
    for fn in ("/proc/net/tcp", "/proc/net/tcp6"):
        try:
            lines = pathlib.Path(fn).read_text().splitlines()[1:]
        except OSError:
            continue
        for ln in lines:
            f = ln.split()
            if len(f) < 10:
                continue
            try:
                out[f[9]] = (_hex_addr(f[1]), _hex_addr(f[2]), f[3])
            except ValueError:
                continue
    return out


def _children_map():
    kids = {}
    for d in pathlib.Path("/proc").iterdir():
        if not d.name.isdigit():
            continue
        try:
            stat = (d / "stat").read_text()
            ppid = int(stat[stat.rindex(")") + 2:].split()[1])
        except (OSError, ValueError, IndexError):
            continue
        kids.setdefault(ppid, []).append(int(d.name))
    return kids


def _descendants(root: int):
    kids, seen, stack = _children_map(), [], [root]
    while stack:
        p = stack.pop()
        if p in seen:
            continue
        seen.append(p)
        stack.extend(kids.get(p, []))
    return seen


def _socket_inodes(pid: int):
    res = set()
    try:
        for fd in pathlib.Path(f"/proc/{pid}/fd").iterdir():
            try:
                t = os.readlink(fd)
            except OSError:
                continue
            if t.startswith("socket:["):
                res.add(t[8:-1])
    except OSError:
        pass
    return res


def _exe(pid: int):
    try:
        return os.readlink(f"/proc/{pid}/exe")
    except OSError:
        return None


class ConnSampler:
    """Polls the process tree of `root_pid` and records every ESTABLISHED TCP remote endpoint it holds."""

    def __init__(self, root_pid: int, interval: float = 0.1):
        self.root, self.interval = root_pid, interval
        self._seen, self._stop, self.samples = {}, threading.Event(), 0
        self._t = threading.Thread(target=self._run, daemon=True)

    def _sample(self):
        table = _tcp_table()
        for pid in _descendants(self.root):
            for ino in _socket_inodes(pid):
                row = table.get(ino)
                if row and row[2] == "01":
                    key = (row[1], pid)
                    if key not in self._seen:
                        self._seen[key] = {"remote": row[1], "local": row[0], "pid": pid, "exe": _exe(pid),
                                           "first_seen_utc": iso(utcnow())}
        self.samples += 1

    def _run(self):
        while not self._stop.is_set():
            self._sample()
            self._stop.wait(self.interval)

    def start(self):
        self._sample()
        self._t.start()

    def stop(self):
        self._stop.set()
        self._t.join(timeout=5)

    def endpoints(self):
        return sorted(self._seen.values(), key=lambda e: (e["remote"], e["pid"]))


def listener_identity(port: int):
    inodes = {ino for ino, (loc, _rem, st) in _tcp_table().items() if st == "0A" and loc.rsplit(":", 1)[1] == str(port)}
    if not inodes:
        return None
    for d in pathlib.Path("/proc").iterdir():
        if d.name.isdigit() and _socket_inodes(int(d.name)) & inodes:
            exe = _exe(int(d.name))
            sha = None
            if exe:
                try:
                    sha = sha256_file(exe)
                except OSError:
                    sha = None
            return {"pid": int(d.name), "exe": exe, "exe_sha256": sha}
    return {"pid": None, "exe": None, "exe_sha256": None, "note": "listener owner not readable by this uid"}
