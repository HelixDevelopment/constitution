#!/usr/bin/env python3
"""live_guard.py — the guard library for operator-approved LIVE model calls (spend, window, tier, oracle, identity).

PURPOSE
  Every real, billable agent/model call made by scripts/testing/live_agent_harness.py (and by
  scripts/testing/live_model_matrix.py) passes through the guards in this module BEFORE it starts:
    * Ledger      — append-only JSONL spend ledger OUTSIDE the repository; a call is refused when the
                    projected cumulative total would exceed the cap (hard maximum USD 20.00, the operator's
                    total for the 2026-12-08 window) or the per-agent sub-cap. An unsettled reservation (a
                    crashed call) keeps counting its projection, so a crash can never reset the total.
    * Window      — refuses a call before the window start or when now + call timeout passes the window end.
                    Defaults: 2026-12-08 20:50 CET .. 2026-12-09 00:50 CET (= 19:50Z .. 23:50Z). Narrowing is
                    allowed; extending is refused.
    * require_cheap — classifies the model id with the ONE resolver scripts/lib/model_cost_policy.sh
                    (§11.4.301) and refuses everything that is not `cheap` (expensive AND unknown), refuses any
                    id containing `fable`, and refuses when HELIX_ALLOW_EXPENSIVE_MODELS=1 is set (cheap-only
                    window: the opt-in is itself a refusal, never an opening).
    * compare     — mechanical closed-form oracle (expected answer text), with a golden-good / golden-bad /
                    control-needle self-check that MUST pass before any verdict is trusted (§11.4.107(10)).
    * ConnSampler — /proc-only sampler of the TCP endpoints the call's process tree actually connected to
                    (§11.4.289(D) endpoint identity); listener_identity() names the local process behind a
                    loopback port (pid, exe, sha256).
    * redact      — removes credential VALUES (by variable name class) and token shapes before anything is
                    stored or printed (§11.4.10); self-checked.

INPUTS   none at import; functions take explicit arguments. Price data: scripts/testing/live_harness_prices.json.
OUTPUTS  the ledger file only (Ledger). No network. No model call.
SIDE EFFECTS  Ledger appends + fsync under an exclusive flock.
EXIT     library; raises GuardRefused / SpendRefused / WindowRefused / TierRefused.
Classification: universal (§11.4.17); window defaults, cap and prices are consumer DATA (§11.4.35).
"""
from __future__ import annotations

import datetime as dt
import fcntl
import hashlib
import json
import os
import pathlib
import re
import subprocess
import threading

REPO = pathlib.Path(__file__).resolve().parents[2]
POLICY_LIB = REPO / "scripts/lib/model_cost_policy.sh"
UTC = dt.UTC

HARD_MAX_CAP_USD = 20.00
DEFAULT_WINDOW_START = dt.datetime(2026, 12, 8, 19, 50, tzinfo=UTC)  # 20:50 CET
DEFAULT_WINDOW_END = dt.datetime(2026, 12, 8, 23, 50, tzinfo=UTC)    # 00:50 CET on 2026-12-09
SAFETY_FACTOR = 1.25  # every cost estimate is multiplied by this (cache-write premiums, rounding): conservative
CONSERVATIVE_IN_PER_MTOK = 5.00   # used when a model has no price row: UNCONFIRMED_CONSERVATIVE_DEFAULT
CONSERVATIVE_OUT_PER_MTOK = 25.00


class GuardRefused(Exception):
    """A guard refused or could not decide (fail closed)."""


class SpendRefused(GuardRefused):
    pass


class WindowRefused(GuardRefused):
    pass


class TierRefused(GuardRefused):
    pass


def utcnow() -> dt.datetime:
    return dt.datetime.now(UTC)


def iso(t: dt.datetime) -> str:
    return t.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%S.%fZ")


# ---------------------------------------------------------------- ledger
class Ledger:
    """Append-only JSONL ledger. Line kinds: header {cap_usd}, reserve {call_id, agent, model, projected_usd,
    price_status}, settle {call_id, actual_usd|null, basis}. cumulative() = sum over calls of (settled actual
    if settled with a number, else projected)."""

    def __init__(self, path, cap_usd: float, agent_caps: dict | None = None):
        cap_usd = float(cap_usd)
        if not (0 < cap_usd <= HARD_MAX_CAP_USD):
            raise GuardRefused(f"cap {cap_usd} outside (0, {HARD_MAX_CAP_USD}]")
        self.path = pathlib.Path(path)
        self.cap = cap_usd
        self.agent_caps = dict(agent_caps or {})
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with self._locked():
            rows = self._rows()
            hdr = [r for r in rows if r.get("kind") == "header"]
            if not hdr:
                self._append({"kind": "header", "cap_usd": cap_usd, "created_utc": iso(utcnow())})
            elif abs(float(hdr[0]["cap_usd"]) - cap_usd) > 1e-9:
                raise GuardRefused(f"ledger {self.path} was created with cap {hdr[0]['cap_usd']}; refusing cap {cap_usd}")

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
            try:
                r = json.loads(line)
            except ValueError as e:
                raise GuardRefused(f"ledger line {n} is not JSON: refusing (fail closed)") from e
            if not isinstance(r, dict):
                raise GuardRefused(f"ledger line {n} is not an object")
            rows.append(r)
        return rows

    def _append(self, row: dict):
        with open(self.path, "a") as f:
            f.write(json.dumps(row, sort_keys=True) + "\n")
            f.flush()
            os.fsync(f.fileno())

    @staticmethod
    def _totals(rows):
        calls = {}
        for r in rows:
            if r.get("kind") == "reserve":
                calls[r["call_id"]] = {"agent": r["agent"], "usd": float(r["projected_usd"])}
            elif r.get("kind") == "settle" and r.get("call_id") in calls and r.get("actual_usd") is not None:
                calls[r["call_id"]]["usd"] = float(r["actual_usd"])
        return calls

    def cumulative(self, agent: str | None = None) -> float:
        with self._locked():
            calls = self._totals(self._rows())
        return sum(c["usd"] for c in calls.values() if agent is None or c["agent"] == agent)

    def remaining(self, agent: str) -> float:
        tot = self.cap - self.cumulative()
        if agent in self.agent_caps:
            tot = min(tot, self.agent_caps[agent] - self.cumulative(agent))
        return tot

    def reserve(self, call_id: str, agent: str, model: str, projected_usd: float, price_status: str):
        with self._locked():
            calls = self._totals(self._rows())
            if call_id in calls:
                raise GuardRefused(f"duplicate call id {call_id}")
            total = sum(c["usd"] for c in calls.values())
            if total + projected_usd > self.cap + 1e-12:
                raise SpendRefused(f"projected total {total + projected_usd:.4f} USD would exceed cap {self.cap:.2f}")
            if agent in self.agent_caps:
                at = sum(c["usd"] for c in calls.values() if c["agent"] == agent)
                if at + projected_usd > self.agent_caps[agent] + 1e-12:
                    raise SpendRefused(f"{agent}: projected {at + projected_usd:.4f} USD would exceed sub-cap {self.agent_caps[agent]:.2f}")
            self._append({"kind": "reserve", "call_id": call_id, "agent": agent, "model": model,
                          "projected_usd": round(projected_usd, 6), "price_status": price_status, "utc": iso(utcnow())})

    def settle(self, call_id: str, actual_usd, basis: str):
        with self._locked():
            self._append({"kind": "settle", "call_id": call_id,
                          "actual_usd": None if actual_usd is None else round(max(0.0, float(actual_usd)), 6),
                          "basis": basis, "utc": iso(utcnow())})


# ---------------------------------------------------------------- window
class Window:
    def __init__(self, start: dt.datetime | None = None, end: dt.datetime | None = None):
        self.start = start or DEFAULT_WINDOW_START
        self.end = end or DEFAULT_WINDOW_END
        if self.start < DEFAULT_WINDOW_START or self.end > DEFAULT_WINDOW_END or self.start >= self.end:
            raise GuardRefused("the window may only be narrowed inside the operator window, never extended")

    def check(self, now: dt.datetime, reserve_s: float):
        if now < self.start:
            raise WindowRefused(f"now {iso(now)} is before the window start {iso(self.start)}")
        if now + dt.timedelta(seconds=reserve_s) > self.end:
            raise WindowRefused(f"now {iso(now)} + {reserve_s:.0f}s call budget passes the window end {iso(self.end)}")


# ---------------------------------------------------------------- tier (§11.4.301)
def model_tier(model: str, policy_lib=POLICY_LIB) -> str:
    lib = pathlib.Path(policy_lib)
    if not lib.is_file():
        raise GuardRefused(f"cost-policy library not found: {lib} (cannot classify: BLIND)")
    env = {k: v for k, v in os.environ.items() if k != "HELIX_ALLOW_EXPENSIVE_MODELS"}
    r = subprocess.run(["bash", "-c", '. "$1" && helix_model_tier "$2"', "_", str(lib), model],
                       capture_output=True, text=True, timeout=20, env=env, check=False)
    out = r.stdout.strip()
    if out not in ("cheap", "expensive", "unknown"):
        raise GuardRefused(f"cost-policy classifier gave no answer (rc={r.returncode}): BLIND")
    return out


def require_cheap(model: str, policy_lib=POLICY_LIB) -> str:
    if os.environ.get("HELIX_ALLOW_EXPENSIVE_MODELS") == "1":
        raise TierRefused("HELIX_ALLOW_EXPENSIVE_MODELS=1 is set; this window is cheap-tier only: unset it")
    if not model:
        raise TierRefused("empty model id")
    if "fable" in model.lower():
        raise TierRefused(f"model {model!r}: fable is never permitted (§11.4.209/§11.4.231/§11.4.301)")
    tier = model_tier(model, policy_lib)
    if tier != "cheap":
        raise TierRefused(f"model {model!r} classified {tier!r} by model_cost_policy.sh; only cheap is permitted")
    return tier


# ---------------------------------------------------------------- prices
class Prices:
    def __init__(self, table: dict):
        self.table = {k: v for k, v in table.items() if not k.startswith("_")}

    @classmethod
    def load(cls, path):
        return cls(json.loads(pathlib.Path(path).read_text()))

    def row(self, model: str):
        r = self.table.get(model)
        if r:
            return float(r["in_per_mtok"]), float(r["out_per_mtok"]), r.get("status", "UNCONFIRMED")
        return CONSERVATIVE_IN_PER_MTOK, CONSERVATIVE_OUT_PER_MTOK, "UNCONFIRMED_CONSERVATIVE_DEFAULT"

    def estimate(self, model: str, in_tokens: int, out_tokens: int):
        pi, po, st = self.row(model)
        return (in_tokens * pi + out_tokens * po) / 1_000_000, st

    def projected(self, model: str, in_tokens: int, out_tokens: int):
        usd, st = self.estimate(model, in_tokens, out_tokens)
        return usd * SAFETY_FACTOR, st


_IN_KEYS = ("input_tokens", "prompt_tokens", "input", "cache_read_input_tokens", "cache_creation_input_tokens",
            "cacheRead", "cacheWrite", "cache_read", "cache_write")
_OUT_KEYS = ("output_tokens", "completion_tokens", "output", "reasoning_tokens", "reasoning")


def usage_tokens(u):
    """(input_total, output_total) from a provider/agent usage object, or None when it carries no counts."""
    if not isinstance(u, dict):
        return None
    ins = [u[k] for k in _IN_KEYS if isinstance(u.get(k), (int, float))]
    outs = [u[k] for k in _OUT_KEYS if isinstance(u.get(k), (int, float))]
    if isinstance(u.get("cache"), dict):
        ins += [v for v in u["cache"].values() if isinstance(v, (int, float))]
    if not ins and not outs:
        return None
    return int(sum(ins)), int(sum(outs))


# ---------------------------------------------------------------- oracle
_WRAP = re.compile(r"^[\s*`_\"']*(.*?)[\s*`_\"'.]*$", re.DOTALL)


def compare(text, expected: str) -> str:
    """Closed-form oracle: PASS only when the answer, stripped of whitespace / markdown emphasis / a trailing
    period, IS the expected token. Containing it among other words is FAIL_FORMAT (the prompt asked for the
    number only), a different value is FAIL_WRONG_ANSWER, nothing is FAIL_EMPTY."""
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
    """Golden-good (control needle: a correct answer MUST pass) + golden-bad (a wrong one MUST fail)."""
    got = [(s, want, compare_fn(s, expected)) for s, want in GOLDEN]
    bad = [g for g in got if g[1] != g[2]]
    return (not bad), {"cases": len(got), "mismatches": [{"input": s, "want": w, "got": g} for s, w, g in bad]}


# ---------------------------------------------------------------- redaction (§11.4.10)
_CRED_NAME = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH|COOKIE|SESSION)", re.IGNORECASE)
_SHAPES = [re.compile(p) for p in (
    r"sk-[A-Za-z0-9_\-]{8,}", r"(?i)bearer\s+[A-Za-z0-9._\-]+", r"eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+",
    r"(?i)(authorization|x-api-key|api[_-]?key|password|secret|token)(\"?\s*[:=]\s*\"?)[^\s\",}]+")]


def redact(text: str, env=None) -> str:
    if not text:
        return text
    env = os.environ if env is None else env
    vals = sorted({v for k, v in env.items() if _CRED_NAME.search(k) and v and len(v) >= 6}, key=len, reverse=True)
    for v in vals:
        text = text.replace(v, "<REDACTED:value>")
    for rx in _SHAPES:
        if rx.groups >= 2:
            text = rx.sub(lambda m: m.group(1) + m.group(2) + "<REDACTED:shape>", text)
        else:
            text = rx.sub("<REDACTED:shape>", text)
    return text


def redaction_self_check():
    env = {"X_API_KEY": "needleSecretValue123", "PATH": "/usr/bin"}
    s = "a needleSecretValue123 b sk-ant-needle00000 c Bearer abc.def d answer 42 /usr/bin"
    out = redact(s, env)
    ok = ("needleSecretValue123" not in out and "sk-ant-needle00000" not in out and "abc.def" not in out
          and "answer 42" in out and "/usr/bin" in out)
    return ok, {"output": out}


# ---------------------------------------------------------------- paths / files
def assert_outside_repo(path, repo=REPO):
    p = pathlib.Path(path).expanduser()
    # resolve the longest existing prefix so a symlink into the repo is caught even for not-yet-created leaves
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


# ---------------------------------------------------------------- endpoint identity via /proc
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
    groups = [raw[i:i + 2].hex() for i in range(0, 16, 2)]
    return f"[{':'.join(groups)}]:{port}"


def _tcp_table():
    """inode -> (local, remote, state) for tcp and tcp6 of this network namespace."""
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
    """Polls the process tree of `root_pid` and records every ESTABLISHED TCP remote endpoint it holds, with
    the holding pid and its executable. Read-only /proc access; signals nothing."""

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
    """Who listens on local TCP `port`: {pid, exe, exe_sha256} (pid None when the owner is not readable by us),
    or None when nothing listens."""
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
