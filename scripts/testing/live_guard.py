#!/usr/bin/env python3
"""live_guard.py — the guard library for operator-approved LIVE model calls (spend, window, tier, provider,
identity, oracle, redaction). Shared by scripts/testing/live_agent_harness.py and scripts/testing/live_model_matrix.py.

PURPOSE
  Every real, billable agent/model call passes through these guards BEFORE it starts. Round-3 design (review
  NO-GO round 1, findings F1-F19; round 2, findings N1-N14): every input is validated by ONE strict parser per kind, and the shared state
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
                    zero or under-reported usage can never free a reservation. Rows are hash-chained (seq,
                    prev) and every append is anchored in an AnchorRegistry OUTSIDE the evidence base (live:
                    <passwd home>/.local/state/helix-live-harness): a deleted, truncated, rewritten, reordered or
                    relocated ledger is a refusal, never a reset (N4). A STOP file next to the ledger refuses
                    every further call. Files 0600 (O_NOFOLLOW), directories 0700.
  * Window        — refuses before the start and when now + call budget passes the end; the call budget must be
                    finite and > 0 (a negative timeout can no longer reach past the end).
  * require_cheap — the model id must be in the window's exact approved allowlist AND classify `cheap` in the ONE
                    resolver scripts/lib/model_cost_policy.sh (§11.4.301), run in a CLEAN environment (env -i, no
                    BASH_ENV, no exported functions) after a control-needle self-check (a known-expensive id must
                    answer `expensive`, a known-cheap one `cheap`, an unknown one `unknown`; otherwise BLIND).
                    fable and HELIX_ALLOW_EXPENSIVE_MODELS=1 are refusals.
  * identity_match — PASS identity requires an observed TCP endpoint inside the provider's declared endpoint
                    set HELD by an attested executable (realpath + sha256); a loopback endpoint counts only when
                    its listener executable hash is a registered real proxy. Every non-global literal in the
                    endpoint set is refused outside hermetic tests, and so is any non-global DNS answer (N1).
  * child_env     — the child environment is BUILT from an allowlist (passwd identity, fixed locale, child_path,
                    declared credential NAMES), never stripped from the caller's (N5).
  * live_env_refusals — every LH_/LM_/LIVE_ variable a live run does not honour is a refusal (N1).
  * numbers       — one strict parser; every value has a finite ceiling (1e9) and prices a floor (0.01) (N11).
  * compare       — closed-form oracle with golden-good / golden-bad / control-needle self-check (§11.4.107(10)).
  * redact        — removes credential values (by variable-name class, plus values registered by the caller) and
                    token shapes before anything is stored or printed (§11.4.10); self-checked.

INPUTS   explicit arguments; DATA files scripts/testing/live_window.json and live_harness_prices.json.
OUTPUTS  the ledger, its .lock, .genesis files and the anchor registry only. No network (endpoint hostnames are resolved only by
         resolve_endpoint_ips(), which the harness calls in live mode). No model call.
EXIT     library; raises GuardRefused and its subclasses.
Classification: universal (§11.4.17); window, caps, prices, providers are consumer DATA (§11.4.35).
"""
from __future__ import annotations

import base64
import datetime as dt
import decimal
import fcntl
import hashlib
import ipaddress
import json
import math
import os
import pathlib
import pwd
import re
import shutil
import socket
import stat
import subprocess
import threading
import time
import urllib.parse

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
FINITE_CEILING = 1e9          # N11: every parsed number has a finite ceiling, even when the caller names none
PRICE_FLOOR_PER_MTOK = 0.01   # N12: a price row below this (e.g. 0) would make the projection free: refused
KILL_GRACE_S = 15             # N8: kill + reap bound added to the call budget in every window check
ANCHOR_SUBDIR = ".local/state/helix-live-harness"
LEDGER_GENESIS = "live-ledger-genesis:"
ANCHOR_GENESIS = "live-anchor-genesis:v1"
ANCHOR_STRENGTH = "policy"  # P6: same-uid append-only file; no mechanism prevents a rewrite (§11.4.268(C))
# P1: an executable whose basename matches this runs a SCRIPT; the script, not only the interpreter, is pinned
INTERPRETER_RX = re.compile(r"^(node|nodejs|python[0-9.]*|bash|sh|dash|zsh|perl|ruby|deno|bun)$")
# R5 (class-wide, fail closed): the ONLY interpreter options skipped while looking for the script. Each takes no
# argument and cannot change WHICH file runs. Any other option before the script (it may take an argument that
# is a file, preload a module, or change the program) makes the script unidentifiable: the holder is refused.
# Round 6 (F-6): the safe set is PER INTERPRETER FAMILY. `-s`/`-S` are harmless to python but make bash/sh read
# the program from stdin and perl/ruby search PATH for the script; a family with no entry skips no option at all.
SAFE_INTERPRETER_FLAGS = {"python": frozenset({"-I", "-B", "-s", "-S", "-u", "-q", "-O", "-OO"}),
                          "node": frozenset({"--no-warnings", "--no-deprecation", "--enable-source-maps"})}


def interpreter_family(exe) -> str:
    """'python' for python*, 'node' for node/nodejs, else the basename itself (a family with no safe flags)."""
    base = os.path.basename(os.path.realpath(exe)) if exe else ""
    if re.fullmatch(r"python[0-9.]*", base):
        return "python"
    if base in ("node", "nodejs"):
        return "node"
    return base
# Operator decision (option A, round 5): PASS only when the process holding the provider socket is the agent's
# OWN pinned binary. An interpreter-held agent (pi runs under node) is capped at PROVISIONAL until a release-tree
# manifest pin exists (owed): an attested interpreter running a pinned entry script does not prove the modules it
# loads.
NATIVE_HOLDER_REASON = ("executed-program identity: the socket holder is not the agent's own pinned binary "
                        "(interpreter-held agents are capped at PROVISIONAL until a release-tree manifest pin "
                        "exists; operator decision option A)")
# N1/N5: the ONLY LH_/LM_/LIVE_ variables a LIVE run honours. Every other one (binary overrides, config/home
# overrides, fake clocks, the hermetic window config) is a refusal in live mode, checked FIRST by both tools.
LIVE_ALLOWED = frozenset({"LH_CALL_TIMEOUT", "LH_CLAUDE_ALIAS", "LH_CLAUDE_ALIAS_SCOPE", "LH_MODEL_PI",
                          "LH_MODEL_OPENCODE", "LH_MODEL_CLAUDE", "LM_N_ITER", "LM_TIMEOUT", "LM_PI_AUTH",
                          "LM_PROXY_URL", "LM_PROXY_KEY", "LM_HERMETIC_TEST"})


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
    """Wall clock, or (hermetic tests only) a DETERMINISTIC fake clock (P10): it starts at `fake` and moves ONLY by
    the seconds appended, one decimal number per line, to `advance_file` (the fixtures write there to simulate a
    call or a help preflight that takes time). Real elapsed time never moves it, so a window test does not depend
    on host load. A missing advance file is zero; an unparseable line is a refusal."""

    def __init__(self, fake: dt.datetime | None = None, advance_file=None):
        if advance_file is not None and fake is None:
            raise GuardRefused("a fake-clock advance file needs a fake start time")
        self.fake, self.advance_file = fake, advance_file

    def advanced(self) -> float:
        if self.advance_file is None:
            return 0.0
        try:
            text = pathlib.Path(self.advance_file).read_text()
        except FileNotFoundError:
            return 0.0
        except OSError as e:
            raise GuardRefused(f"fake-clock advance file unreadable ({type(e).__name__})") from e
        return sum(parse_seconds(x, "fake-clock advance", 0, 86400) for x in text.split())

    def now(self) -> dt.datetime:
        if self.fake is None:
            return utcnow()
        return self.fake + dt.timedelta(seconds=self.advanced())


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
    if maximum is None:
        maximum = FINITE_CEILING
    if d > decimal.Decimal(repr(float(maximum))):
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
    """True for a localhost name or ANY IP literal that is not globally routable (loopback, private, link-local,
    shared/CGNAT, unspecified, reserved, multicast, documentation ranges): N1 — whole class, not a list."""
    if host.lower().rstrip(".") in ("localhost", "localhost.localdomain") or host.lower().endswith(".localhost"):
        return True
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        return False
    if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped:
        ip = ip.ipv4_mapped
    return not ip.is_global


# ---------------------------------------------------------------- the real user, never the HOME variable (N1/N5)
def passwd_home() -> pathlib.Path:
    """The home directory of the real uid from the password database. HOME is never consulted: a caller cannot
    redirect a live run to other agent configs or binaries by exporting HOME."""
    return pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)


def expand_declared(path: str) -> pathlib.Path:
    """`~/x` -> <passwd home>/x; an absolute path as is; anything else is refused."""
    if path.startswith("~/"):
        return passwd_home() / path[2:]
    if path.startswith("/"):
        return pathlib.Path(path)
    raise GuardRefused(f"declared path {path!r} must be absolute or start with ~/")


def tool_path(name: str) -> str:
    """Absolute path of a system tool from CLEAN_PATH only (never the caller's PATH)."""
    p = shutil.which(name, path=CLEAN_PATH)
    if not p:
        raise GuardRefused(f"{name} not found on {CLEAN_PATH}")
    return p


def live_env_refusals(env=None) -> list:
    """N1: every LH_*/LM_*/LIVE_* variable a LIVE run does not honour, plus HELIX_ALLOW_EXPENSIVE_MODELS=1.
    Empty list = clean. Called first by both tools in live mode."""
    env = os.environ if env is None else env
    bad = sorted(k for k in env if k.startswith(("LH_", "LM_", "LIVE_")) and k not in LIVE_ALLOWED)
    if env.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
        bad.append("HELIX_ALLOW_EXPENSIVE_MODELS=1")
    return bad


def _hex64(x) -> bool:
    return isinstance(x, str) and re.fullmatch(r"[0-9a-f]{64}", x) is not None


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
        self._load_binaries(d.get("agent_binaries"), hermetic)
        cp = d.get("child_path")
        if not isinstance(cp, list) or not cp or not all(isinstance(x, str) and x.startswith("/") for x in cp):
            raise GuardRefused("window config: child_path must be a non-empty list of absolute directories")
        self.child_path = list(cp)
        ce = d.get("child_credential_env")
        if not isinstance(ce, dict) or set(ce) != set(self.AGENTS):
            raise GuardRefused(f"window config: child_credential_env must name exactly {list(self.AGENTS)}")
        self.child_credential_env = {}
        for a in self.AGENTS:
            names = ce[a]
            if not isinstance(names, list) or not all(isinstance(x, str) and re.fullmatch(r"[A-Z_][A-Z0-9_]*", x)
                                                      for x in names):
                raise GuardRefused(f"window config: child_credential_env.{a} must be a list of variable names")
            for x in names:
                if x.startswith(("LH_", "LM_", "LIVE_", "HELIX_", "FAKE_")) or x in ("PATH", "HOME", "LD_PRELOAD",
                                                                                   "LD_LIBRARY_PATH", "BASH_ENV"):
                    raise GuardRefused(f"window config: child_credential_env.{a} may not pass {x}")
                if a != "claude" and (x.startswith("ANTHROPIC_") or x.startswith("CLAUDE")):
                    raise GuardRefused(f"window config: child_credential_env.{a} may not pass {x} (Claude route)")
                if not CHILD_CRED_NAME.fullmatch(x) or x.startswith(CHILD_CRED_DENY):
                    # round 6 (F-3): an allowlist of names that END in a credential suffix, minus every prefix that
                    # changes what the child runs or trusts (NODE_TLS_REJECT_UNAUTHORIZED, SSLKEYLOGFILE,
                    # SSH_AUTH_SOCK, DBUS_SESSION_BUS_ADDRESS, XAUTHORITY all matched the round-5 substring test)
                    raise GuardRefused(f"window config: child_credential_env.{a} entry {x} is not a credential "
                                       "name (<SERVICE>_API_KEY / _TOKEN / _SECRET / _PASSWORD ...; behaviour-"
                                       "changing prefixes are refused)")
            self.child_credential_env[a] = list(names)
        ad = d.get("anchor_dir")
        if hermetic:
            if not isinstance(ad, str) or not ad.startswith("/"):
                raise GuardRefused("hermetic window config: anchor_dir (absolute, outside the repo) is required")
            self.anchor_dir = assert_outside_repo(ad)
        else:
            if ad is not None:
                raise GuardRefused("window config: anchor_dir is fixed in live mode (<passwd home>/" + ANCHOR_SUBDIR
                                   + "); the tracked config may not name one")
            self.anchor_dir = assert_outside_repo(passwd_home() / ANCHOR_SUBDIR)
        eb_s, an_s = str(self.evidence_base), str(self.anchor_dir)
        if an_s == eb_s or an_s.startswith(eb_s + os.sep) or eb_s.startswith(an_s + os.sep):
            raise GuardRefused("window config: the anchor directory must be outside the evidence base (and v.v.)")

    def _load_binaries(self, ab, hermetic):
        """agent_binaries: per agent {path: absolute|~/...|null, sha256: hex|null, attested_exes: [{path, sha256}]}.
        Live mode takes the binary ONLY from here (never from PATH or an environment variable); null = SKIP."""
        if not isinstance(ab, dict) or set(ab) != set(self.AGENTS):
            raise GuardRefused(f"window config: agent_binaries must name exactly {list(self.AGENTS)}")
        self.binaries = {}
        for a in self.AGENTS:
            e = ab[a]
            if not isinstance(e, dict) or set(e) - {"path", "sha256", "attested_exes", "attested_scripts", "_note"}:
                raise GuardRefused(f"window config: agent_binaries.{a} has unknown or missing keys")
            path = e.get("path")
            if path is not None:
                if not isinstance(path, str):
                    raise GuardRefused(f"window config: agent_binaries.{a}.path must be a string or null")
                path = expand_declared(path)
                if not hermetic:
                    assert_outside_repo(path)
            sha = e.get("sha256")
            if sha is not None and not _hex64(sha):
                raise GuardRefused(f"window config: agent_binaries.{a}.sha256 must be a sha256 hex digest or null")
            att = e.get("attested_exes", [])
            if not isinstance(att, list):
                raise GuardRefused(f"window config: agent_binaries.{a}.attested_exes must be a list")
            atts = {}
            for x in att:
                if not (isinstance(x, dict) and set(x) == {"path", "sha256"} and isinstance(x["path"], str)
                        and _hex64(x["sha256"])):
                    raise GuardRefused(f"window config: agent_binaries.{a}.attested_exes entries are {{path, sha256}}")
                atts[str(expand_declared(x["path"]))] = x["sha256"]
            # P1: the script an attested interpreter runs (pi: node + its cli.js) must itself be pinned
            scr = e.get("attested_scripts", [])
            if not isinstance(scr, list):
                raise GuardRefused(f"window config: agent_binaries.{a}.attested_scripts must be a list")
            scripts = {}
            for x in scr:
                if not (isinstance(x, dict) and set(x) == {"path", "sha256"} and isinstance(x["path"], str)
                        and _hex64(x["sha256"])):
                    raise GuardRefused(f"window config: agent_binaries.{a}.attested_scripts entries are "
                                       "{path, sha256}")
                scripts[str(expand_declared(x["path"]))] = x["sha256"]
            self.binaries[a] = {"path": None if path is None else str(path), "sha256": sha, "attested": atts,
                                "attested_scripts": scripts}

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


# ---------------------------------------------------------------- private files (N4: 0700 dirs, 0600 files)
def secure_mkdir(path) -> pathlib.Path:
    """mkdir -p where every component THIS call creates is 0700, and the leaf is tightened to 0700 when we own it."""
    path = pathlib.Path(path)
    missing = []
    probe = path
    while not probe.exists():
        missing.append(probe)
        probe = probe.parent
    for d in reversed(missing):
        try:
            os.mkdir(d, 0o700)
        except FileExistsError:
            pass
    if not path.is_dir():
        raise GuardRefused(f"{path} is not a directory")
    st = path.stat()
    if st.st_uid == os.getuid() and st.st_mode & 0o077:
        os.chmod(path, 0o700)
    return path


def _private_fd(path, flags) -> int:
    fd = os.open(path, flags | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    st = os.fstat(fd)
    if st.st_uid == os.getuid() and st.st_mode & 0o077:
        os.fchmod(fd, 0o600)
    return fd


def write_private(path, text: str):
    fd = _private_fd(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC)
    with os.fdopen(fd, "w") as f:
        f.write(text)


def _sha(text: str) -> str:
    return hashlib.sha256(text.encode()).hexdigest()


class _Lock:
    def __init__(self, path):
        self.path = str(path)

    def __enter__(self):
        self.f = os.fdopen(_private_fd(self.path, os.O_WRONLY | os.O_CREAT | os.O_APPEND), "a")
        fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def __exit__(self, *a):
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def read_chain(path, genesis_prev: str, what: str) -> tuple[list, list]:
    """Reads a hash-chained JSONL file. Row i carries seq == i and prev == sha256(line i-1), row 0 prev ==
    genesis_prev. Any blank line, gap, reorder, edit or splice raises (BLIND). -> (rows, raw lines)."""
    p = pathlib.Path(path)
    if not p.exists():
        return [], []
    try:
        raw = p.read_text(encoding="utf-8")
    except UnicodeError as e:
        raise GuardRefused(f"{what}: not valid UTF-8 ({type(e).__name__}): tampered or corrupt (BLIND)") from e
    except OSError as e:
        raise GuardRefused(f"{what}: unreadable ({type(e).__name__}) (BLIND)") from e
    if raw and not raw.endswith("\n"):
        raise GuardRefused(f"{what}: last line is incomplete (torn write or tamper)")
    lines = raw.splitlines()
    rows, prev = [], genesis_prev
    for n, line in enumerate(lines):
        r = strict_json(line, f"{what} line {n + 1}")
        if not isinstance(r, dict):
            raise GuardRefused(f"{what} line {n + 1} is not an object")
        if r.get("seq") != n or r.get("prev") != prev:
            raise GuardRefused(f"{what} line {n + 1}: hash chain broken (seq/prev mismatch): the file was edited, "
                               "truncated in the middle, reordered or spliced")
        rows.append(r)
        prev = _sha(line)
    return rows, lines


def _append_chained(path, row: dict, lines: list, genesis_prev: str) -> str:
    row = dict(row, seq=len(lines), prev=_sha(lines[-1]) if lines else genesis_prev)
    line = json.dumps(row, sort_keys=True, allow_nan=False)
    fd = _private_fd(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND)
    with os.fdopen(fd, "a") as f:
        f.write(line + "\n")
        f.flush()
        os.fsync(f.fileno())
    lines.append(line)
    return line


class AnchorRegistry:
    """N4: an append-only, hash-chained registry OUTSIDE the evidence base (live: <passwd home>/ANCHOR_SUBDIR)
    recording, for every window ledger, its window id, time range, evidence base, path, row count and head hash.
    It turns a deleted, truncated, rewritten or relocated ledger into a refusal: editing evidence_base (or the
    window id over the same time range) in the window config cannot reset the window's total."""
    NAME = "live_window_anchors.jsonl"

    def __init__(self, directory):
        self.dir = secure_mkdir(directory)
        self.path = self.dir / self.NAME

    def lock(self):
        return _Lock(str(self.path) + ".lock")

    def rows(self):
        return read_chain(self.path, _sha(ANCHOR_GENESIS), f"anchor registry {self.path}")

    def check(self, cfg, rows):
        return check_anchors(self.path, cfg, rows)

    def anchor(self, cfg, lines_ledger, rows_anchor_lines):
        return _append_chained(self.path, {"window_id": cfg.window_id, "start_utc": cfg.start.isoformat(),
                                           "end_utc": cfg.end.isoformat(), "evidence_base": str(cfg.evidence_base),
                                           "ledger": str(cfg.ledger_path), "rows": len(lines_ledger),
                                           "head": _sha(lines_ledger[-1]), "utc": iso(utcnow()),
                                           # P6 / §11.4.268(C): the registry is writable by the same uid as the
                                           # ledger, so the anchor is policy-strength, never mechanism-strength
                                           "strength": ANCHOR_STRENGTH},
                               rows_anchor_lines, _sha(ANCHOR_GENESIS))


def check_anchors(path, cfg, rows):
    """Refuses a conflicting window anchor; returns the latest anchor row of this window or None."""
    latest = None
    for r in rows:
        try:
            rs, re_ = _ts(r.get("start_utc"), "anchor start"), _ts(r.get("end_utc"), "anchor end")
        except GuardRefused:
            raise GuardRefused(f"anchor registry {path}: malformed row (BLIND)")
        overlap = rs < cfg.end and cfg.start < re_
        if r.get("window_id") == cfg.window_id:
            if r.get("evidence_base") != str(cfg.evidence_base) or r.get("ledger") != str(cfg.ledger_path):
                raise GuardRefused(f"window {cfg.window_id} is anchored with evidence base {r.get('evidence_base')}"
                                   f", not {cfg.evidence_base}: changing the evidence base would reset the window "
                                   "total (refused; record an operator decision)")
            latest = r
        elif overlap:
            raise GuardRefused(f"window {r.get('window_id')} already anchored over an overlapping time range "
                               f"({r.get('start_utc')}..{r.get('end_utc')}): a new window id cannot restart the "
                               "same window's spend (refused)")
    return latest



def verify_against_anchor(cfg, latest, ledger_lines) -> bool:
    """-> True when the ledger is exactly the anchored state, False when it is the anchored state plus ONE row
    (a crash between append and anchor; the caller re-anchors). Anything else raises."""
    n = len(ledger_lines)
    if latest is None:
        if n:
            raise GuardRefused(f"ledger {cfg.ledger_path} exists but has no anchor in the registry: refused (BLIND)")
        return True
    want = parse_int(latest.get("rows"), "anchor rows", 1, 10**7)
    head = latest.get("head")
    if n == 0:
        raise GuardRefused(f"ledger {cfg.ledger_path} is gone or empty but the window is anchored with {want} rows: "
                           "refusing a silent reset of the window total (restore it or record an operator decision)")
    if n < want:
        raise GuardRefused(f"ledger {cfg.ledger_path} has {n} rows, fewer than the anchored {want}: truncated (BLIND)")
    if _sha(ledger_lines[want - 1]) != head:
        raise GuardRefused(f"ledger {cfg.ledger_path}: row {want} does not match the anchored head: rewritten (BLIND)")
    if n > want + 1:
        raise GuardRefused(f"ledger {cfg.ledger_path} has {n - want} rows beyond its anchor (at most 1 after a "
                           "crash): appended outside the guard (BLIND)")
    return n == want


# ---------------------------------------------------------------- ledger
class Ledger:
    """ONE append-only, hash-chained JSONL ledger per window. Line kinds: header {window_id, cap_usd,
    agent_caps_usd, agent_max_calls, evidence_base, ledger}, reserve {call_id, agent, model, projected_usd,
    price_status}, settle {call_id, actual_usd|null, charged_usd, basis}. charged = max(actual, projected);
    cumulative() sums charged for settled calls and projected for unsettled ones. Every read verifies the chain and
    the anchor; every append re-anchors. Lock order: ledger lock, then anchor lock."""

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
        secure_mkdir(self.path.parent)
        self.anchors = AnchorRegistry(cfg.anchor_dir)
        self.genesis_prev = _sha(LEDGER_GENESIS + cfg.window_id)
        genesis = pathlib.Path(str(self.path) + ".genesis")
        hdr = self.header_fields(cfg)
        with self._locked():
            rows, lines = self._load(create_ok=True)
            if not lines:
                if genesis.exists():
                    raise GuardRefused(f"{genesis} exists but the ledger is gone: refusing a silent reset of the "
                                       "window total (restore the ledger or record an operator decision)")
                self._append(dict(hdr, created_utc=iso(utcnow())), lines)
                write_private(genesis, json.dumps({"window_id": cfg.window_id, "created_utc": iso(utcnow())}) + "\n")
                rows = [strict_json(lines[0], "ledger header")]
            h = rows[0]
            if h.get("kind") != "header" or any(h.get(k) != hdr[k] for k in hdr):
                raise GuardRefused(f"ledger {self.path} header does not match the window config (window id, cap, "
                                   "sub-caps, max calls or evidence base differ): refusing")

    @staticmethod
    def header_fields(cfg):
        return {"kind": "header", "window_id": cfg.window_id, "cap_usd": cfg.cap, "agent_caps_usd": cfg.agent_caps,
                "agent_max_calls": cfg.agent_max_calls, "evidence_base": str(cfg.evidence_base),
                "ledger": str(cfg.ledger_path)}

    def _locked(self):
        return _Lock(str(self.path) + ".lock")

    def _load(self, create_ok=False):
        """Verified rows. Holds the anchor lock while reading the registry; re-anchors a crash-left extra row."""
        rows, lines = read_chain(self.path, self.genesis_prev, f"ledger {self.path}")
        with self.anchors.lock():
            arows, alines = self.anchors.rows()
            latest = self.anchors.check(self.cfg, arows)
            if latest is None and not lines and not create_ok:
                raise GuardRefused(f"ledger {self.path} has no anchor and no rows (BLIND)")
            exact = verify_against_anchor(self.cfg, latest, lines)
            if not exact:
                self.anchors.anchor(self.cfg, lines, alines)
        self._lines = lines
        return rows, lines

    def _append(self, row: dict, lines: list):
        _append_chained(self.path, row, lines, self.genesis_prev)
        with self.anchors.lock():
            arows, alines = self.anchors.rows()
            self.anchors.check(self.cfg, arows)
            self.anchors.anchor(self.cfg, lines, alines)

    def _rows(self) -> list:
        return self._load()[0]

    @staticmethod
    def totals(rows):
        """call_id -> {agent, usd}. Every value is validated; a malformed row, a second reservation for one call id
        or a second settlement of one call raises (BLIND, fail closed)."""
        calls, settled = {}, set()
        for n, r in enumerate(rows, 1):
            k = r.get("kind")
            if k == "reserve":
                cid = r.get("call_id")
                if not isinstance(cid, str) or not cid:
                    raise GuardRefused(f"ledger row {n}: reserve without a call id")
                if cid in calls:
                    raise GuardRefused(f"ledger row {n}: second reservation for call {cid}")
                calls[cid] = {"agent": r.get("agent"), "projected": parse_money(r.get("projected_usd"),
                                                                                f"ledger row {n} projected_usd")}
                calls[cid]["usd"] = calls[cid]["projected"]
            elif k == "settle":
                cid = r.get("call_id")
                c = calls.get(cid)
                if c is None:
                    raise GuardRefused(f"ledger row {n}: settle for an unknown call")
                if cid in settled:
                    raise GuardRefused(f"ledger row {n}: second settlement of call {cid}")
                settled.add(cid)
                ch = parse_money(r.get("charged_usd"), f"ledger row {n} charged_usd", allow_zero=True)
                if ch < c["projected"]:
                    raise GuardRefused(f"ledger row {n}: charged {ch} below the reservation {c['projected']}")
                c["usd"] = ch
            elif not (k == "header" and n == 1):
                raise GuardRefused(f"ledger row {n}: unknown or misplaced kind {k!r}")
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
            rows, lines = self._load()
            calls = self.totals(rows)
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
                          "projected_usd": round(projected_usd, 6), "price_status": price_status, "utc": iso(utcnow())},
                         lines)

    def settle(self, call_id: str, actual_usd, basis: str) -> float:
        """Charges max(actual, projected) and returns the charged amount. actual None = usage absent. An actual
        that cannot be parsed (N8: e.g. beyond the finite ceiling) raises; the caller then settles the projection."""
        actual = None if actual_usd is None else parse_money(actual_usd, "actual_usd", allow_zero=True)
        with self._locked():
            rows, lines = self._load()
            c = self.totals(rows).get(call_id)
            if c is None:
                raise GuardRefused(f"settle for unknown call {call_id}")
            charged = max(c["projected"], actual if actual is not None else 0.0)
            self._append({"kind": "settle", "call_id": call_id,
                          "actual_usd": None if actual is None else round(actual, 6),
                          "charged_usd": round(charged, 6), "basis": basis, "utc": iso(utcnow())}, lines)
        return charged


def readonly_cumulative(cfg: WindowConfig) -> dict:
    """Dry-run view of the window ledger without writing anything: the chain and the anchor are verified exactly as
    for a live call (a truncated, rewritten, relocated or unanchored ledger is refused). Missing + unanchored = {}."""
    rows, lines = read_chain(cfg.ledger_path, _sha(LEDGER_GENESIS + cfg.window_id), f"ledger {cfg.ledger_path}")
    reg = pathlib.Path(cfg.anchor_dir) / AnchorRegistry.NAME
    arows, _ = read_chain(reg, _sha(ANCHOR_GENESIS), f"anchor registry {reg}")
    latest = check_anchors(reg, cfg, arows)
    verify_against_anchor(cfg, latest, lines)
    if rows:
        hdr = Ledger.header_fields(cfg)
        if rows[0].get("kind") != "header" or any(rows[0].get(k) != hdr[k] for k in hdr):
            raise GuardRefused(f"ledger {cfg.ledger_path} header does not match the window config: refusing")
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


def clock_synchronised(binary: str | None = None) -> tuple[bool, str]:
    """Live-mode clock check (F18c): systemd-timesyncd/chrony via timedatectl. Unknown is not synchronised.
    N1/V06: timedatectl is the ABSOLUTE path from CLEAN_PATH, run in a clean environment (a PATH or env spoof of the
    caller cannot answer `yes`); only the exact answer `yes` counts."""
    try:
        b = binary or assert_trusted_tool(tool_path("timedatectl"))  # P9
        r = subprocess.run([b, "show", "-p", "NTPSynchronized", "--value"], capture_output=True,
                           text=True, timeout=10, check=False, env={"PATH": CLEAN_PATH, "LC_ALL": "C"})
    except (OSError, subprocess.SubprocessError, GuardRefused) as e:
        return False, f"timedatectl unavailable ({type(e).__name__})"
    v = r.stdout.strip()
    return v == "yes" and r.returncode == 0, f"NTPSynchronized={v or '?'} rc={r.returncode}"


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
    if not isinstance(model, str):  # round 6: a non-string reported model is refused, never an AttributeError
        raise TierRefused(f"model id is a {type(model).__name__}, not a string")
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


HERMETIC_CHILD_PREFIXES = ("FAKE_",)
# round 6 (F-3): the ONLY shape of a variable the window config may pass to a child
CHILD_CRED_NAME = re.compile(r"[A-Z][A-Z0-9_]*_(API_KEY|KEY|TOKEN|ACCESS_TOKEN|AUTH_TOKEN|SECRET|SECRET_KEY|"
                             r"PASSWORD|PASSWD|CREDENTIALS?)")
CHILD_CRED_DENY = ("LD_", "NODE_", "NPM_", "SSL", "SSH_", "DBUS_", "XDG_", "XAUTH", "PYTHON", "PERL", "RUBY", "GIT_",
                   "GPG", "GNUPG", "HTTP", "ALL_PROXY", "NO_PROXY", "CURL", "WGET", "BASH", "ENV", "LH_", "LM_",
                   "LIVE_", "HELIX_", "FAKE_", "KRB5", "DOCKER_", "KUBE", "AWS_PROFILE", "AWS_CONFIG", "OPENSSL")
HERMETIC_CHILD_NAMES = ("LIVE_CANARY_FILE",)


def child_env(cfg: "WindowConfig", agent: str, hermetic: bool, base=None, path=None) -> dict:
    """N5: the environment of every child is BUILT FROM AN ALLOWLIST, never by stripping the caller's: identity of
    the real user from the password database (HOME/USER/LOGNAME), a fixed locale and terminal, PATH from the window
    config's child_path (or `path`), and only the credential variable NAMES the window config declares for this
    agent. In hermetic tests the fixture controls (FAKE_*, LIVE_CANARY_FILE) are added. Nothing else of the caller
    (BASH_ENV, LD_PRELOAD, proxies, *_BASE_URL, agent config dirs, unknown credentials) reaches the child."""
    base = os.environ if base is None else base
    pw = pwd.getpwuid(os.getuid())
    env = {"HOME": pw.pw_dir, "USER": pw.pw_name, "LOGNAME": pw.pw_name, "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8",
           "TERM": "dumb", "PATH": path or ":".join(cfg.child_path)}
    for k in cfg.child_credential_env.get(agent, []):
        if k in base:
            env[k] = base[k]
    if hermetic:
        for k, v in base.items():
            if k.startswith(HERMETIC_CHILD_PREFIXES) or k in HERMETIC_CHILD_NAMES:
                env[k] = v
    return env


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
            self.table[k] = (parse_decimal(v.get("in_per_mtok"), f"price {k}.in_per_mtok",
                                           minimum=PRICE_FLOOR_PER_MTOK, inclusive=True, maximum=1000),
                             parse_decimal(v.get("out_per_mtok"), f"price {k}.out_per_mtok",
                                           minimum=PRICE_FLOOR_PER_MTOK, inclusive=True, maximum=1000),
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
def resolve_endpoint_ips(hosts, hermetic: bool, resolver=None) -> set:
    """IP literals are taken as is. Hostnames are resolved only in live mode (a DNS lookup, as the agent itself
    makes); in hermetic tests they contribute nothing, so tests never touch the network. N1: in live mode EVERY
    resolved address must be globally routable — a hostile or split-horizon DNS answer naming a loopback/private
    address (where a local fake could answer) is a refusal, never an expected provider address."""
    resolver = resolver or socket.getaddrinfo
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
            infos = resolver(h, 443, proto=socket.IPPROTO_TCP)
        except OSError:
            continue
        for _fam, _t, _p, _c, sa in infos:
            a = str(ipaddress.ip_address(sa[0]))
            if _is_local_literal(a):
                raise GuardRefused(f"DNS answer for provider host {h} includes {a}, which is not globally routable: "
                                   "refused (a local responder could impersonate the provider)")
            ips.add(endpoint_ip(a))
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


def holder_script_detail(e) -> tuple:
    """P1 / R5: for a holder whose executable is an interpreter, the script it runs: the first argument after the
    interpreter that is not an option, resolved against the holder's cwd. -> (script or None, why). None when it
    cannot be identified: no cmdline, an inline program (`-c`/`-e`/`-m`/`--eval`/`-p`/`--print`/`-E`), an option
    that is not a known no-argument flag (fail closed), or no file argument."""
    argv = e.get("cmdline") or []
    safe = SAFE_INTERPRETER_FLAGS.get(interpreter_family(e.get("exe") or (argv[0] if argv else "")), frozenset())
    for x in argv[1:]:
        if x in ("-c", "-e", "-m", "--eval", "-p", "--print", "-E"):
            return None, f"runs an inline program ({x})"
        if x == "--":
            continue
        if x.startswith("-"):
            if x in safe:
                continue
            return None, f"has the unrecognised interpreter option {x} before its script (fail closed)"
        base = e.get("cwd") or "/"
        return os.path.realpath(os.path.join(base, x)), "script identified"
    return None, "has no script argument" if argv else "has no readable command line"


def holder_script(e):
    return holder_script_detail(e)[0]


def attest_holder(e, attested: dict, scripts=None, native=None) -> tuple[bool, str]:
    """N1: the process that HELD the provider socket must be an attested executable: its exe realpath is a key of
    `attested` and the file's sha256 (read now) equals the pinned value. When that executable is the agent's OWN
    pinned binary (a key of `native`) it is attested as such. P1: when it is an interpreter, the SCRIPT it runs must
    be a key of `scripts` with a matching sha256 too (an attested node running an unpinned cli.js is not attested).
    R5 (fail closed): an attested executable that is neither the agent's pinned binary nor a recognised interpreter
    is refused (an unknown runtime may run anything). -> (ok, why)."""
    exe = e.get("exe")
    if not exe:
        return False, f"holder of {e.get('remote')} not readable"
    real = os.path.realpath(exe)
    if real not in attested:
        return False, f"socket holder {real} is not an attested executable"
    try:
        got = sha256_file(real)
    except OSError:
        return False, f"socket holder {real} unreadable"
    if got != attested[real]:
        return False, f"socket holder {real} sha256 {got[:12]} differs from the pinned {attested[real][:12]}"
    if native and real in native and not INTERPRETER_RX.match(os.path.basename(real)):  # F-7: never an interpreter
        if native[real] != got:
            return False, f"socket holder {real} sha256 {got[:12]} differs from the agent pin {native[real][:12]}"
        return True, f"socket holder {real} attested: the agent's own pinned binary"
    if not INTERPRETER_RX.match(os.path.basename(real)):
        return False, (f"socket holder {real} is attested but is neither the agent's pinned binary nor a recognised "
                       "interpreter (fail closed)")
    script, swhy = holder_script_detail(e)
    if script is None:
        return False, f"socket holder {real} is an interpreter that {swhy}: no identifiable script file"
    if not scripts or script not in scripts:
        return False, f"socket holder {real} runs {script}, which is not a pinned script"
    try:
        sgot = sha256_file(script)
    except OSError:
        return False, f"script {script} of socket holder {real} unreadable"
    if sgot != scripts[script]:
        return False, f"script {script} sha256 {sgot[:12]} differs from the pinned {scripts[script][:12]}"
    return True, f"socket holder {real} attested, running pinned script {script}"


def native_holder(endpoints, expected_ips: set, native) -> tuple[bool, str]:
    """Option A (round 5): True only when an endpoint inside the declared provider set is held by the agent's OWN
    pinned binary (exe realpath a key of `native`, sha256 read now equal to the pin). A registered loopback proxy, an
    interpreter running a pinned script, or no pin at all is never native."""
    for e in endpoints:
        if endpoint_ip(e["remote"]) not in expected_ips or not e.get("exe") or not native:
            continue
        real = os.path.realpath(e["exe"])
        if real not in native or INTERPRETER_RX.match(os.path.basename(real)):  # F-7: an interpreter is never native
            continue
        try:
            if sha256_file(real) == native[real]:
                return True, f"socket holder {real} is the agent's own pinned binary"
        except OSError:
            continue
    return False, NATIVE_HOLDER_REASON


def identity_match(endpoints, expected_ips: set, registered_proxies: set, attested=None,
                   scripts=None, native=None) -> tuple[bool, str]:
    """True when at least one observed endpoint is a declared provider IP held by an attested executable, or a
    loopback endpoint whose listener executable hash is a registered real proxy (§11.4.289(D)). attested=None
    (no attestation possible) never yields True for a provider address."""
    why_last = "no observed endpoint is a declared provider address or a registered real proxy"
    for e in endpoints:
        ip = endpoint_ip(e["remote"])
        if ip in expected_ips:
            if attested is None:
                why_last = f"endpoint {e['remote']} is a provider address but no executable is attested"
                continue
            ok, why = attest_holder(e, attested, scripts, native)
            if ok:
                return True, f"endpoint {e['remote']} is a declared provider address; {why}"
            why_last = why
            continue
        li = e.get("local_listener") or {}
        try:
            loop = ipaddress.ip_address(ip).is_loopback
        except ValueError:
            loop = False
        if loop and li.get("exe_sha256") in registered_proxies:
            return True, f"loopback endpoint {e['remote']} is a registered real proxy"
    return False, why_last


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


# ---------------------------------------------------------------- redaction (§11.4.10, F17; structural round 6)
# Round 6 (structural replacement of the round-5 Q3 design, review F-1/F-2/F-8):
#   * redaction NEVER raises. A dict key holding a secret is REPLACED by a unique marker; a document that cannot be
#     proven clean after redaction is REPLACED by a marker document; free text that cannot be processed becomes a
#     marker. Nothing half-safe is written and nothing raises between a sent call and its settle/record (F-1).
#   * ONE matcher per secret set covers every spelling the evidence can hold (F-2): raw, JSON-escaped (ASCII and
#     non-ASCII, one and two levels), \u / \x / %HH / hex / HTML-entity spellings per character, case-folded
#     (IGNORECASE), base64 / URL-safe base64 at every byte alignment, with an optional line break between any two
#     characters (a wrapped or split secret). A secret split across JSON leaves or NDJSON events is found on the
#     concatenation of the string leaves, in document order.
#   * desktop-session and socket-path variables are not credentials (F-8).
_CRED_NAME = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH|COOKIE|SESSION)", re.IGNORECASE)
NON_SECRET_ENV = frozenset({"XDG_SESSION_TYPE", "XDG_SESSION_DESKTOP", "XDG_SESSION_CLASS", "XDG_SESSION_ID",
                            "XDG_SESSION_PATH", "DESKTOP_SESSION", "GDMSESSION", "SESSION_MANAGER",
                            "DBUS_SESSION_BUS_ADDRESS", "XAUTHORITY", "SSH_AUTH_SOCK", "GNOME_KEYRING_CONTROL",
                            "KRB5CCNAME"})
_SHAPES = [re.compile(p) for p in (
    r"sk-[A-Za-z0-9_\-]{8,}", r"(?i)bearer\s+[A-Za-z0-9._~+/=\-]+",
    r"eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+",
    (r"(?i)(authorization|x-api-key|api[_-]?key|password|secret|token|access|refresh|access_token|refresh_token)"
     r"(\"?\s*[:=]\s*\"?)[^\s\",}]+"))]
_REGISTERED: set = set()
REDACTED_VALUE = "<REDACTED:value>"
B64_MIN_FRAGMENT = 8   # a base64 fragment shorter than this is not matched (too many false hits)
_BREAK = r"(?:\r?\n|\\r?\\n|\\n)?"  # an optional (real or JSON-escaped) line break between two characters
_HTML_NAMED = {"&": ("&amp;",), "<": ("&lt;",), ">": ("&gt;",), '"': ("&quot;",), "'": ("&#39;", "&apos;")}
_JSON_ESC = {'"': ('\\"', '\\\\\\"'), "\\": ("\\\\", "\\\\\\\\"), "/": ("\\/",), "\b": ("\\b",), "\f": ("\\f",),
             "\n": ("\\n",), "\r": ("\\r",), "\t": ("\\t",)}


def register_secret(value):
    """Values read from a credential FILE (not the environment) must be registered so redact() removes them."""
    if isinstance(value, str) and len(value) >= 6:
        _REGISTERED.add(value)


def _secret_values(env=None) -> set:
    """The credential VALUES to remove: env values of credential-named variables (minus NON_SECRET_ENV), plus
    registered file secrets."""
    env = os.environ if env is None else env
    return {v for k, v in env.items()
            if _CRED_NAME.search(k) and k not in NON_SECRET_ENV and v and len(v) >= 6} | _REGISTERED


def _utf8(v: str) -> bytes:
    for errors in ("surrogateescape", "surrogatepass", "replace"):
        try:
            return v.encode("utf-8", errors)
        except UnicodeError:
            continue
    return b""


def _char_alternatives(ch: str) -> list:
    """Every spelling of ONE character that our evidence can hold (as regex alternatives)."""
    cp = ord(ch)
    b = _utf8(ch)
    alts = {re.escape(ch), re.escape("".join(f"{x:02x}" for x in b)), re.escape("".join(f"%{x:02x}" for x in b)),
            re.escape("".join(f"\\x{x:02x}" for x in b)), rf"&#0*{cp};", rf"&#x0*{cp:x};"}
    if cp <= 0xFFFF:
        alts.add(re.escape(f"\\u{cp:04x}"))
    else:
        hi, lo = 0xD800 + ((cp - 0x10000) >> 10), 0xDC00 + ((cp - 0x10000) & 0x3FF)
        alts.add(re.escape(f"\\u{hi:04x}\\u{lo:04x}"))
    alts |= {re.escape(x) for x in _HTML_NAMED.get(ch, ())}
    alts |= {re.escape(x) for x in _JSON_ESC.get(ch, ())}
    if ch == " ":
        alts.add(re.escape("+"))
    return sorted(alts, key=len, reverse=True)


def _base64_fragments(v: str) -> set:
    """The base64 text that MUST appear when v is base64-encoded inside any larger blob: for each of the 3 byte
    alignments, the encoding of the longest 3-byte-aligned run of v (standard and URL-safe alphabets). Up to 2 bytes
    at each end of v are encoded together with their neighbours and are NOT covered (honest limit)."""
    b, out = _utf8(v), set()
    for k in range(3):
        seg = b[k:]
        seg = seg[: len(seg) - len(seg) % 3]
        e = base64.b64encode(seg).decode()
        if len(e) >= B64_MIN_FRAGMENT:
            out.add(e)
            out.add(e.translate(str.maketrans("+/", "-_")))
    return out


def _secret_forms(vals) -> list:
    """Each secret's whole-string spellings: raw, JSON-escaped with and without ensure_ascii (one and two levels:
    a quote, backslash or non-ASCII character is escaped by json.dumps, so the raw form is absent from serialised
    text while the secret is fully recoverable from it), and its base64 fragments. Longest first."""
    forms = set()
    for v in vals:
        forms.add(v)
        forms.add(json.dumps(v)[1:-1])
        forms.add(json.dumps(v, ensure_ascii=False)[1:-1])
        forms.add(json.dumps(json.dumps(v))[1:-1])
        forms.add(json.dumps(json.dumps(v, ensure_ascii=False), ensure_ascii=False)[1:-1])
        forms |= _base64_fragments(v)
    return sorted(forms, key=len, reverse=True)


_MATCHER_CACHE: dict = {}


def _secret_matcher(vals):
    """ONE compiled, case-insensitive regex matching every spelling of every secret in `vals`, or None."""
    key = frozenset(vals)
    if not key:
        return None
    if key not in _MATCHER_CACHE:
        parts = [_BREAK.join(re.escape(c) for c in f) for f in _secret_forms(key)]
        parts += [_BREAK.join("(?:" + "|".join(_char_alternatives(c)) + ")" for c in v) for v in key]
        _MATCHER_CACHE[key] = re.compile("|".join(sorted(parts, key=len, reverse=True)), re.IGNORECASE)
    return _MATCHER_CACHE[key]


def redact(text: str, env=None) -> str:
    """Redacts FREE TEXT (logs, stderr, a TSV cell). Structured data goes through redact_obj / dumps_redacted and
    NEVER through this function after serialisation: a substitution in serialised text can hit a number, a key,
    a boolean or a list (R5/Q3). Never raises: text that cannot be processed is replaced by a marker."""
    try:
        if not text:
            return text
        if not isinstance(text, str):
            text = text.decode("utf-8", "replace") if isinstance(text, (bytes, bytearray)) else str(text)
        rx = _secret_matcher(_secret_values(env))
        if rx is not None:
            text = rx.sub(REDACTED_VALUE, text)
        for shape in _SHAPES:
            if shape.groups >= 2:
                text = shape.sub(lambda m: m.group(1) + m.group(2) + "<REDACTED:shape>", text)
            else:
                text = shape.sub("<REDACTED:shape>", text)
        return text
    except Exception as e:  # noqa: BLE001 — F-1: redaction never raises; nothing unprocessed is returned
        return f"<REDACTED:unredactable text ({type(e).__name__})>"


def _jsonable(o):
    """Normalise to plain JSON: str keys, finite numbers (a non-finite float becomes its name as a string), lists
    for tuples/sets, str() for any other object. Never raises."""
    if o is None or isinstance(o, (bool, int, str)):
        return o
    if isinstance(o, float):
        return o if math.isfinite(o) else repr(o)
    if isinstance(o, dict):
        return {(k if isinstance(k, str) else str(k)): _jsonable(v) for k, v in o.items()}
    if isinstance(o, (list, tuple, set, frozenset)):
        return [_jsonable(x) for x in (sorted(o, key=repr) if isinstance(o, (set, frozenset)) else o)]
    if isinstance(o, (bytes, bytearray)):
        return bytes(o).decode("utf-8", "replace")
    return str(o)


def _leaf_paths(o, path=()):
    """(path, value) of every str VALUE leaf, in document order."""
    if isinstance(o, str):
        yield path, o
    elif isinstance(o, dict):
        for k, v in o.items():
            yield from _leaf_paths(v, path + (k,))
    elif isinstance(o, list):
        for i, x in enumerate(o):
            yield from _leaf_paths(x, path + (i,))


def _set_path(o, path, value):
    if not path:
        return value
    cur = o
    for p in path[:-1]:
        cur = cur[p]
    cur[path[-1]] = value
    return o


def _redact_split(o, rx):
    """A secret split across several string leaves (streamed deltas, NDJSON events): match on the concatenation of
    the leaves in document order, and again on the concatenation of each group of leaves that share one key path
    (list indices ignored: every event's "text"), so that interleaved fields ("type": "delta") cannot hide a split;
    replace the covered part of every leaf a match spans."""
    groups: dict = {}
    for p, _s in _leaf_paths(o):
        groups.setdefault(tuple(x for x in p if not isinstance(x, int)), []).append(p)
    o = _redact_split_once(o, rx, None)
    for paths in groups.values():
        if len(paths) >= 2:
            o = _redact_split_once(o, rx, set(paths))
    return o


def _redact_split_once(o, rx, only):
    leaves = [(p, s) for p, s in _leaf_paths(o) if only is None or p in only]
    if len(leaves) < 2:
        return o
    joined, starts, pos = [], [], 0
    for _p, s in leaves:
        starts.append(pos)
        joined.append(s)
        pos += len(s)
    text = "".join(joined)
    cuts: dict = {}
    for m in rx.finditer(text):
        for i, (_p, s) in enumerate(leaves):
            a, b = max(m.start(), starts[i]), min(m.end(), starts[i] + len(s))
            if a < b:
                cuts.setdefault(i, []).append((a - starts[i], b - starts[i]))
    for i, spans in cuts.items():
        p, s = leaves[i]
        out, last = [], 0
        for a, b in sorted(spans):
            if a >= last:
                out.append(s[last:a] + "<REDACTED:split>")
                last = b
            else:
                last = max(last, b)
        out.append(s[last:])
        o = _set_path(o, p, "".join(out))
    return o


def redact_obj(obj, env=None):
    """R5/Q3 + round 6: structure-aware redaction. Only str leaves (and keys) are redacted; numbers, booleans, None
    and the shape of the document are never touched. A dict KEY that holds a secret is REPLACED by a unique marker
    (`<REDACTED:key:N>`): no value is dropped and nothing raises (F-1). Never raises."""
    try:
        vals = _secret_values(env)
        rx = _secret_matcher(vals)

        def walk(o):
            if isinstance(o, str):
                return redact(o, env)
            if isinstance(o, dict):
                out, n = {}, 0
                for k, v in o.items():
                    rk = redact(k, env)
                    if rk != k:
                        n += 1
                        rk = f"<REDACTED:key:{n}>"
                        while rk in o or rk in out:
                            n += 1
                            rk = f"<REDACTED:key:{n}>"
                    out[rk] = walk(v)
                return out
            if isinstance(o, list):
                return [walk(x) for x in o]
            return o
        red = walk(_jsonable(obj))
        return _redact_split(red, rx) if rx is not None else red
    except Exception as e:  # noqa: BLE001 — never raises
        return {"_redaction_failed": f"{type(e).__name__}: the object could not be redacted and was not kept"}


def _string_leaves(o):
    if isinstance(o, str):
        yield o
    elif isinstance(o, dict):
        for k, v in o.items():
            yield str(k)
            yield from _string_leaves(v)
    elif isinstance(o, list):
        for x in o:
            yield from _string_leaves(x)


def _unproven(kw, why: str) -> str:
    safe = {k: v for k, v in kw.items() if k in ("indent", "sort_keys")}
    return json.dumps({"_redaction_failed": why}, **safe)


def dumps_redacted(obj, env=None, **kw) -> str:
    """R5/Q3 + round 6: redact the OBJECT, serialise it, then prove the result: no spelling of any secret survives
    in any DECODED string leaf or key, nor across the concatenation of the leaves. Never raises (F-1): a document
    that cannot be proven clean is REPLACED by a marker document (fail closed, §11.4.252; nothing half-safe is
    written)."""
    try:
        red = redact_obj(obj, env)
        txt = json.dumps(red, allow_nan=False, **kw)
        back = json.loads(txt)
        rx = _secret_matcher(_secret_values(env))
        if rx is not None and (any(rx.search(leaf) for leaf in _string_leaves(back))
                               or rx.search("".join(s for _p, s in _leaf_paths(back)))):
            return _unproven(kw, "a credential value survived redaction; the document was not written")
        return txt
    except Exception as e:  # noqa: BLE001 — never raises
        return _unproven(kw, f"{type(e).__name__}: the document could not be serialised safely and was not written")


def redact_ndjson(text: str, env=None) -> str:
    """Agent stdout is often a JSON-per-line stream: a line that parses to an object or list is redacted as a
    structure (so it still parses afterwards); any other line is redacted as free text. A secret split across
    events is then found on the concatenation of all lines' string leaves (round 6). Never raises."""
    try:
        out = []
        for line in (text or "").split("\n"):
            try:
                obj = json.loads(line) if line.strip() else None
            except ValueError:
                obj = None
            if isinstance(obj, (dict, list)):
                out.append(dumps_redacted(obj, env))
            else:
                out.append(redact(line, env))
        return _redact_split_lines(out, env)
    except Exception as e:  # noqa: BLE001 — never raises
        return f"<REDACTED:unredactable stream ({type(e).__name__})>"


def _redact_split_lines(lines: list, env) -> str:
    """Cross-line pass of redact_ndjson: JSON lines contribute their string leaves, text lines themselves."""
    rx = _secret_matcher(_secret_values(env))
    if rx is None:
        return "\n".join(lines)
    units = []
    for ln in lines:
        try:
            obj = json.loads(ln) if ln.strip() else None
        except ValueError:
            obj = None
        units.append(["j", obj] if isinstance(obj, (dict, list)) else ["t", ln])
    doc = [u[1] for u in units]
    fixed = _redact_split(doc, rx)
    res = []
    for u, v in zip(units, fixed):
        res.append(dumps_redacted(v, env) if u[0] == "j" else v)
    return "\n".join(res)


def redaction_self_check():
    """Golden-good / golden-bad / control needles of the whole redaction path (§11.4.107(10)): every spelling is
    removed, numbers and ordinary words are kept, a key holding a secret is replaced and nothing raises."""
    sec = "needleSecretValue123"
    env = {"X_API_KEY": sec, "FAKE_IN_TOKENS": "2000000000", "XDG_SESSION_TYPE": "wayland", "PATH": "/usr/bin"}
    s = ("a needleSecretValue123 b sk-ant-needle00000 c Bearer abc.def+/= d access=QWxhZGRpbjpvcGVu e "
         "answer 42 /usr/bin wayland f " + base64.b64encode(b"zz" + sec.encode()).decode() + " g "
         + urllib.parse.quote(sec.upper()) + " h " + sec[:9] + "\n" + sec[9:])
    out = redact(s, env)
    ok = (sec not in out and sec.upper() not in out and "sk-ant-needle00000" not in out and "abc.def" not in out
          and "QWxhZGRpbjpvcGVu" not in out and "answer 42" in out and "/usr/bin" in out and "wayland" in out
          and sec[9:] not in out and base64.b64encode(sec.encode()[1:-1]).decode()[:8] not in out)
    # R5/Q3 structured control needles: a number equal to a credential-named value is untouched, a secret in a
    # string leaf, in a key or split across leaves is removed, and the result still parses to the same shape
    doc = {"tokens": 2000000000, "stderr": "key=needleSecretValue123", "ok": True, sec: 1,
           "parts": [sec[:7], sec[7:]]}
    try:
        back = json.loads(dumps_redacted(doc, env))
        sok = (back["tokens"] == 2000000000 and back["ok"] is True and sec not in back["stderr"]
               and 1 in back.values() and sec not in "".join(back["parts"]) and not any(sec in k for k in back))
    except (KeyError, ValueError, TypeError):
        sok = False
    return ok and sok, {"output": out, "structured_ok": sok}


# ---------------------------------------------------------------- paths / files
def assert_outside_repo(path, repo=REPO):
    """N3: os.path.realpath follows EVERY symlink component, dangling ones included (a dangling link into the
    repository resolves to its repository target and is refused). HOME / ~ are never expanded here."""
    real = pathlib.Path(os.path.realpath(str(path)))
    r = pathlib.Path(os.path.realpath(str(repo)))
    if real == r or r in real.parents:
        raise GuardRefused(f"{path} resolves inside the repository {r}: evidence/ledger must live outside the tree")
    return real


def sha256_file(path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------- the executed program (P1 / P5 primitive)
def pin_file(path) -> dict:
    """The identity of the file that WILL be executed: resolved ONCE to its realpath, opened with O_NOFOLLOW and
    hashed from that open descriptor, with its (dev, ino, size, mtime_ns, ctime_ns). The caller executes
    `realpath` (never the name it was given), so the bytes hashed are the bytes run (P5)."""
    real = os.path.realpath(path)
    fd = os.open(real, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        st = os.fstat(fd)
        h = hashlib.sha256()
        while True:
            b = os.read(fd, 1 << 20)
            if not b:
                break
            h.update(b)
    finally:
        os.close(fd)
    return {"realpath": real, "sha256": h.hexdigest(),
            "stat": [st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns, st.st_ctime_ns]}


def pin_unchanged(pin: dict) -> bool:
    """True when the pinned file is still the same inode with the same metadata and content (checked after the
    call: a file swapped or rewritten while it ran makes the run BLIND)."""
    try:
        return pin_file(pin["realpath"]) == pin
    except OSError:
        return False


def assert_trusted_tool(path, root_uid: int = 0) -> str:
    """P9: in live mode a system tool the guards rely on (timeout, git, curl, timedatectl) must be root-owned and
    not group- or other-writable, as must its realpath; else refused. `root_uid` exists for tests run inside a user
    namespace, where root shows as the overflow uid; live callers never pass it."""
    for q in {str(path), os.path.realpath(path)}:
        st = os.lstat(q)  # R5: the link itself AND its target; a symlink's own mode bits are meaningless (0777)
        bad_mode = (st.st_mode & 0o022) and not stat.S_ISLNK(st.st_mode)
        if st.st_uid != root_uid or bad_mode:
            raise GuardRefused(f"system tool {q} is not root-owned or is group/other-writable: refused")
    return str(path)


def settle_usage(ledger, prices, call_id: str, model: str, usage) -> dict:
    """P2: the ONE settle path of both tools. It never raises: an unpriceable usage report (beyond the finite
    ceiling, negative, malformed) settles the reservation at its projection and is returned as cost_error. A
    settle that cannot be written at all is returned with settled=False (the reservation stays charged in the
    ledger at its projection)."""
    out = {"actual_usd": None, "charged_usd": None, "basis": None, "cost_error": None, "settled": False}
    try:
        actual = prices.projected(model, usage[0], usage[1])[0] if usage else None
        out["basis"] = "usage_reported" if usage else "usage_missing_projection_charged"
        out["charged_usd"] = ledger.settle(call_id, actual, out["basis"])
        out["actual_usd"], out["settled"] = actual, True
        return out
    except GuardRefused as e:
        out["cost_error"] = str(e)
    except UnicodeError as e:  # R5/Q2: before ValueError (UnicodeDecodeError is one): a ledger fault, not the usage
        out["cost_error"] = f"ledger could not be decoded ({type(e).__name__})"
    except OSError as e:  # R5/Q2: lock, open, write or fsync of the ledger failed
        out["cost_error"] = f"ledger I/O failed ({type(e).__name__})"
    except (TypeError, ValueError, IndexError) as e:
        out["cost_error"] = f"usage report malformed ({type(e).__name__})"
    except Exception as e:  # noqa: BLE001 — round 6 (F-9): settle never raises, whatever the fault
        out["cost_error"] = f"settle fault ({type(e).__name__})"
    out["basis"] = "usage_unparseable_projection_charged"
    try:
        out["charged_usd"] = ledger.settle(call_id, None, out["basis"])
        out["settled"] = True
    except GuardRefused as e:
        out["cost_error"] += f"; settle failed: {e}"
    except (OSError, UnicodeError) as e:  # R5/Q2: never raises; the reservation stays charged at its projection
        out["cost_error"] += f"; settle failed ({type(e).__name__})"
    except Exception as e:  # noqa: BLE001 — round 6 (F-9)
        out["cost_error"] += f"; settle failed ({type(e).__name__})"
    return out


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
            pstat = (d / "stat").read_text()
            ppid = int(pstat[pstat.rindex(")") + 2:].split()[1])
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


def _cmdline(pid: int):
    try:
        raw = pathlib.Path(f"/proc/{pid}/cmdline").read_bytes()
    except OSError:
        return None
    return [x.decode("utf-8", "replace") for x in raw.split(b"\0") if x] or None


def _cwd(pid: int):
    try:
        return os.readlink(f"/proc/{pid}/cwd")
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
                                           "cmdline": _cmdline(pid), "cwd": _cwd(pid),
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
