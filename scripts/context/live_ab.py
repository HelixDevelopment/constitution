#!/usr/bin/env python3
"""live_ab.py - WP8 harness: live before/after comparison of the full carrier against the thin/core form.

Purpose   : plan, guard, run (only with --live) and report the live comparison of the context-efficiency
            plan (WP8). This file is the HARNESS. It does not contain, and no test starts, a live run.
Usage     : live_ab.py plan   --out DIR [--runs 3] [--limits F] [--corpus F] [--tasks F]
            live_ab.py run    --out DIR --arm-root full=DIR --arm-root thin=DIR [--sensitivity-root DIR]
                              [--sandbox-root DIR] [--limits F] [--live]        (dry-run unless --live)
            live_ab.py report --results DIR --out FILE [--static PLATFORM=BEFORE:AFTER ...]
Exit      : 0 ok | 1 verdict error | 2 refused by a guard (policy, cap, unreadable start ledger) or an argparse
            usage error | 3 incomplete (bound, rate limit, consecutive invalid or failed runs; partial results kept)
            | 4 SKIP (a real dependency is absent; never a pass) | 5 unusable binary (unreadable, or its --version
            hangs or fails to start; nothing was started)
            | 128+N when signal N (SIGINT 130, SIGTERM 143, SIGHUP 129, SIGQUIT 131) ended the harness
            (a SIGHUP that was ignored at start, as under nohup, stays ignored)
Evidence  : machine-written JSON records. Token figures come only from the provider's own usage fields
            (parsed by session_usage.py). bytes/4 appears only under a key named `proxy`, labelled.
Honest    : see docs/guides/context_live_ab.md. A record made by a fixture runner is labelled
            `gate-logic-fixture` and is never counted as a measurement.
"""
import argparse
import atexit
import fcntl
import hashlib
import importlib.util
import json
import math
import os
import pwd
import re
import signal
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SCHEMA = 1
HARD_CAP_MAX = 260          # constant ceiling: a limits file may lower it, never raise it
PLANNED_TOTAL = 246
ARMS = ("full", "thin")
SENS_ARM = "thin-minus-rule"
EVIDENCE_LIVE = "live"
EVIDENCE_FIXTURE = "gate-logic-fixture"
PROXY_LABEL = "bytes/4 (ceil), proxy only, not a model tokenizer and not a provider usage figure"
EVIDENCE_UNVERIFIED = "unverified-binary"
FORBIDDEN_MODEL_RE = re.compile(r"fable|haiku", re.I)        # never a dispatch tier here (11.4.231, 11.4.209)
ALLOWED_MODEL_RE = re.compile(r"^claude-(sonnet|opus)-[0-9][0-9a-z.\-]*$")
PAYG_FLOOR_VARS = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")   # code floor: refused whatever the limits file lists
PAYG_FLOOR_PREFIX = "sk-ant-api"                                    # an API-shaped key is never a subscription token
# No boundary condition: a key is removed wherever it starts (after a JSON \n escape, a letter, a quote, anything).
# A bare `sk-` needs 20 more characters so that ordinary words such as `task-runner` are left alone.
SECRET_RE = re.compile(rb"(?:sk-ant-|sk-or-|sk-proj-)[A-Za-z0-9_\-]{4,}|sk-[A-Za-z0-9_\-]{20,}")
OWN_PREFIX_MIN = 8                  # any run of at least this many leading characters of the own token is removed
STORED_SECRETS = set()              # own secret values seen by this process; every stored JSON file is passed through them
VERSION_TIMEOUT_S = 30              # the identity probe (--version) gets this long, then the binary is unusable
MAX_TIMEOUT_S = 3600                # ceiling of the per-run timeout: a limits file may lower it, never raise it or remove it
RUN_ID_VAR = "LIVE_AB_RUN_ID"        # random per-run marker injected into the child environment (identifies the run's processes)
MAX_CONSEC_BOUND = 10               # ceiling of the consecutive invalid / failed run bounds
REDACTED = b"[REDACTED]"
SESSION_MODE = "single-prompt-surrogate"
RATE_LIMIT_RE = re.compile(r"(rate.?limit|usage limit|limit reached|too many requests|\b429\b|overloaded_error|quota)", re.I)
SKIP_REASONS = ("credentials_absent", "dependency_absent")
TERMINAL = ("done", "failed", "invalid")      # never re-run automatically (no retry-until-green)


class Refused(Exception):
    """Exit 2: a guard refused; nothing was started."""


class Unusable(Exception):
    """Exit 5: the claude binary cannot be read or probed (unreadable, --version hangs or fails to start); nothing started."""


class Skip(Exception):
    """Exit 4: a real dependency is absent."""

    def __init__(self, code, detail):
        Exception.__init__(self, "%s: %s" % (code, detail))
        self.code, self.detail = code, detail


def canon(obj):
    return json.dumps(obj, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def sha(b):
    return hashlib.sha256(b).hexdigest()


def write_json(path, obj):
    """Every stored JSON file is passed through the redaction (own secret values and key-shaped strings)."""
    d = os.path.dirname(os.path.abspath(path)) or "."
    os.makedirs(d, exist_ok=True)
    body, _ = redact(canon(obj).encode("utf-8"), sorted(STORED_SECRETS), ())
    fd, tmp = tempfile.mkstemp(prefix=".rec.", dir=d)
    with os.fdopen(fd, "wb") as f:
        f.write(body)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def load_json(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError) as e:
        raise Refused("cannot read %s (%s)" % (path, e.__class__.__name__))


def load_session_usage():
    spec = importlib.util.spec_from_file_location("session_usage", os.path.join(HERE, "session_usage.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def est_tokens(nbytes):
    return -(-nbytes // 4)


# ------------------------------------------------------------------ plan
def check_cap(total, cap):
    """Enforced in code: a plan above the cap is refused. Equal to the cap is allowed."""
    if not isinstance(cap, int) or isinstance(cap, bool) or cap <= 0:
        raise Refused("hard cap is not a positive integer")
    if cap > HARD_CAP_MAX:
        raise Refused("hard cap %d is above the code ceiling %d" % (cap, HARD_CAP_MAX))
    if total > cap:
        raise Refused("plan has %d runs, above the hard cap %d" % (total, cap))


def tasks_hash(tasks):
    return sha(json.dumps(tasks, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode())


def build_plan(corpus, tasks, limits, runs):
    probes = corpus["probes"]
    runs_list = []
    for rep in range(1, runs + 1):                       # arms alternate inside each probe: drift cancels
        for p in probes:
            for arm in ARMS:
                runs_list.append({"run_id": "probe/%s/%s/r%d" % (arm, p["id"], rep), "kind": "probe",
                                  "arm": arm, "probe_id": p["id"], "rep": rep, "sandbox": bool(p.get("sandbox"))})
    for p in probes:
        if p["kind"] == "l0-rule":
            runs_list.append({"run_id": "sens/%s/r1" % p["id"], "kind": "sensitivity", "arm": SENS_ARM,
                              "probe_id": p["id"], "rep": 1, "sandbox": bool(p.get("sandbox"))})
    for rep in range(1, runs + 1):
        for sh in tasks["session_shapes"]:
            for arm in ARMS:
                runs_list.append({"run_id": "session/%s/%s/r%d" % (arm, sh["id"], rep), "kind": "session",
                                  "arm": arm, "shape": sh["id"], "rep": rep, "sandbox": False})
    ids = [r["run_id"] for r in runs_list]
    if len(set(ids)) != len(ids):
        raise Refused("duplicate run ids in plan")
    return runs_list


def counts(runs_list):
    c = {"probe": 0, "sensitivity": 0, "session": 0}
    for r in runs_list:
        c[r["kind"]] += 1
    return c


def make_plan(args_runs, limits, corpus, tasks, su):
    cap = limits.get("hard_cap")
    plan = build_plan(corpus, tasks, limits, args_runs)
    check_cap(len(plan), cap)
    return plan


def validate_inputs(limits, corpus, tasks, corpus_path, tasks_path, su):
    if corpus_problems_of(su, corpus):
        raise Refused("probe corpus problems: " + "; ".join(corpus_problems_of(su, corpus)[:3]))
    frozen = open(os.path.splitext(corpus_path)[0] + ".sha256").read().strip()
    if su.corpus_hash(corpus) != frozen:
        raise Refused("probe corpus does not match its frozen hash")
    th = open(os.path.splitext(tasks_path)[0] + ".sha256").read().strip()
    if tasks_hash(tasks) != th:
        raise Refused("task set does not match its frozen hash")


def corpus_problems_of(su, corpus):
    try:
        return su.corpus_problems(corpus)
    except Exception as e:  # an unreadable corpus is a refusal, never a pass
        return ["corpus check crashed: %s" % e.__class__.__name__]


# ------------------------------------------------------------- preflight
def resolve_tier(limits):
    """Cheapest eligible tier by the explicit `cost_rank` table (lower is cheaper), never by list order."""
    need = limits.get("min_window_tokens_full_arm")
    tiers = limits.get("tiers_cheapest_first", [])
    for t in tiers:                                         # every listed tier is checked, not only the chosen one
        if FORBIDDEN_MODEL_RE.search(str(t.get("model", ""))) or FORBIDDEN_MODEL_RE.search(str(t.get("name", ""))):
            raise Refused("tier %r is forbidden (fable and haiku are never dispatch tiers here)" % t.get("name"))
        if not ALLOWED_MODEL_RE.match(str(t.get("model", ""))):
            raise Refused("tier %r: model id %r is not a pinned sonnet or opus model id" % (t.get("name"), t.get("model")))
        cr = t.get("cost_rank")
        if not isinstance(cr, int) or isinstance(cr, bool):
            raise Refused("tier %r has no integer cost_rank" % t.get("name"))
    ranks = [t["cost_rank"] for t in tiers]
    if len(set(ranks)) != len(ranks):
        raise Refused("tier cost_rank values are not unique")
    for t in sorted(tiers, key=lambda x: x["cost_rank"]):
        w = t.get("window_tokens")
        if isinstance(w, int) and not isinstance(w, bool) and isinstance(need, int) and w >= need:
            return t
    return None


def payg_vars(limits):
    """The limits file's pay-as-you-go variable list; anything but a list of strings is a refusal (never a traceback)."""
    v = limits.get("payg_key_vars")
    if v is None:
        return []
    if not isinstance(v, list) or any(not isinstance(x, str) for x in v):
        raise Refused("payg_key_vars must be a list of variable names")
    return v


def bound_of(limits, key, default):
    """A consecutive-run bound: an integer from 1 to MAX_CONSEC_BOUND, else a refusal."""
    v = limits.get(key, default)
    if not isinstance(v, int) or isinstance(v, bool) or not 1 <= v <= MAX_CONSEC_BOUND:
        raise Refused("%s must be an integer from 1 to %d" % (key, MAX_CONSEC_BOUND))
    return v


def timeout_of(limits):
    """The per-run timeout: a positive finite number of seconds, at most MAX_TIMEOUT_S, else a refusal (no unbounded run)."""
    v = limits.get("per_run_timeout_s")
    try:
        ok = isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) and 0 < v <= MAX_TIMEOUT_S
    except OverflowError:                                     # an integer too large for a float (10**400)
        ok = False
    if not ok:
        raise Refused("per_run_timeout_s must be a positive finite number of seconds, at most %d" % MAX_TIMEOUT_S)
    return v


def check_floor(limits):
    """Code floor of the pay-as-you-go guard: holds whatever the limits file says (11.4.301)."""
    var = limits.get("subscription_token_var")
    if not isinstance(var, str) or not re.match(r"^[A-Z][A-Z0-9_]*$", var):
        raise Refused("subscription_token_var is not a variable name")
    if var in PAYG_FLOOR_VARS or var in payg_vars(limits) or "API_KEY" in var:
        raise Refused("subscription_token_var names a pay-as-you-go variable")
    pref = limits.get("subscription_token_prefixes")
    if not isinstance(pref, list) or not pref or any(not isinstance(x, str) or not x for x in pref):
        raise Refused("subscription_token_prefixes must be a non-empty list of non-empty strings")
    for x in pref:
        if PAYG_FLOOR_PREFIX.startswith(x) or x.startswith(PAYG_FLOOR_PREFIX):
            raise Refused("subscription_token_prefixes contains an API-key shaped prefix")


def cli_identity_ok(ident, declared):
    """True only when the executable that answered matches the identity the limits file declares."""
    if not isinstance(ident, dict) or not isinstance(declared, dict):
        return False
    need = ("binary_name", "sha256", "version_contains")
    if any(not isinstance(declared.get(k), str) or not declared.get(k) for k in need):
        return False
    path, h, v = ident.get("path"), ident.get("sha256"), ident.get("version")
    if not all(isinstance(x, str) and x for x in (path, h, v)):
        return False
    return os.path.basename(path) == declared["binary_name"] and h == declared["sha256"] and declared["version_contains"] in v


def preflight(limits, planned_total, env, live):
    """Raises Refused / Skip. Never reads or prints a credential value; only a prefix test."""
    if limits.get("alias_class") != "subscription":
        raise Refused("alias_class is not subscription")
    if limits.get("planned_runs") != planned_total:
        raise Refused("limits planned_runs %r does not match the plan %d" % (limits.get("planned_runs"), planned_total))
    check_cap(planned_total, limits.get("hard_cap"))
    conf = limits.get("confirmation") or {}
    if not conf.get("by") or not conf.get("ref"):
        raise Refused("no recorded operator confirmation of the run limit")
    check_floor(limits)
    timeout_of(limits)
    bound_of(limits, "max_consecutive_invalid", 3)
    bound_of(limits, "max_consecutive_failed", 3)
    resolve_tier(limits)  # raises on a forbidden tier
    if not live:
        return {"tier": resolve_tier(limits)}
    set_payg = [v for v in sorted(set(PAYG_FLOOR_VARS) | set(payg_vars(limits))) if env.get(v)]
    if set_payg:
        raise Refused("pay-as-you-go key variable(s) set: %s" % ", ".join(set_payg))
    var = limits["subscription_token_var"]
    tok = env.get(var)
    if not tok:
        raise Skip("credentials_absent", "variable %s is not set" % var)
    pref = tuple(limits["subscription_token_prefixes"])
    if tok.startswith(PAYG_FLOOR_PREFIX) or not tok.startswith(pref):
        raise Refused("the credential in %s is not recognised as a subscription token (prefix test)" % var)
    eff = limits.get("effort") or {}
    if not isinstance(eff.get("value"), str) or not eff.get("value"):
        raise Refused("no effort level is declared in the limits file (plan 5.1 needs the same effort in both arms)")
    ci = limits.get("cli_identity") or {}
    if any(not isinstance(ci.get(k), str) or not ci.get(k) for k in ("binary_name", "sha256", "version_contains")):
        raise Refused("cli_identity (binary_name, sha256, version_contains) is not declared; records would be unverified-binary")
    tier = resolve_tier(limits)
    if tier is None:
        raise Refused("no tier has a confirmed window of at least %s tokens; record it in the limits file"
                      % limits.get("min_window_tokens_full_arm"))
    return {"tier": tier}


def child_env(limits, env, fake_home, run_id=None):
    """A fresh environment: fake HOME, PATH, the per-run marker and only the named subscription variable."""
    var = limits["subscription_token_var"]
    e = {"HOME": fake_home, "PATH": env.get("PATH", "/usr/bin:/bin"), "TMPDIR": env.get("TMPDIR", "/tmp"),
         "LANG": "C.UTF-8", var: env[var]}
    if run_id:
        e[RUN_ID_VAR] = run_id
    return e


_WORDLIKE = re.compile(rb"sk-[a-z0-9]+(?:-[a-z0-9]+){2,}")


_ESCAPE_END = re.compile(rb"(?:\\+[nrtbf]|\\u[0-9a-fA-F]{4}|%[0-9a-fA-F]{2})$")


def _uuidlike(g):
    """A segment of eight or more hex-looking characters that holds a digit (a UUID part, a hash): never an ordinary word."""
    return any(len(seg) >= 8 and re.fullmatch(rb"[0-9a-f]+", seg) and re.search(rb"[0-9]", seg) for seg in g.split(b"-"))


def _subn_keys(raw):
    """SECRET_RE substitution, except that an ordinary hyphenated lowercase word that merely ends in `sk` (for example
    `task-v74-context-efficiency-plan`) is left alone: a bare `sk-` match directly after a lowercase letter whose whole
    text is lowercase letters, digits and hyphens with at least three segments. A letter that is the end of an
    escape (a JSON `\\n`, `\\t`, `\\u000a`, a `%0a`) is not a word letter, and a segment that looks like a UUID part or a hash is
    never a word: both keep the match redacted."""
    cnt = [0]

    def f(m):
        g = m.group(0)
        if (g.startswith(b"sk-") and not g.startswith((b"sk-ant-", b"sk-or-", b"sk-proj-")) and m.start() > 0
                and raw[m.start() - 1:m.start()].islower() and raw[m.start() - 1:m.start()].isalpha() and _WORDLIKE.fullmatch(g)
                and not _ESCAPE_END.search(raw[max(0, m.start() - 8):m.start()]) and not _uuidlike(g)):
            return g
        cnt[0] += 1
        return REDACTED
    out = SECRET_RE.sub(f, raw)
    return out, cnt[0]


def _redact_own_runs(raw, tok):
    """Remove every run of at least OWN_PREFIX_MIN leading characters of the own token, extended greedily
    (a truncated token is still a token). Returns (bytes, count)."""
    tb = tok.encode("utf-8")
    if len(tb) < OWN_PREFIX_MIN:
        return raw, 0
    head, out, pos, n = tb[:OWN_PREFIX_MIN], [], 0, 0
    while True:
        i = raw.find(head, pos)
        if i < 0:
            break
        j = i + OWN_PREFIX_MIN
        while j < len(raw) and j - i < len(tb) and raw[j] == tb[j - i]:
            j += 1
        while j < len(raw) and (raw[j:j + 1].isalnum() or raw[j:j + 1] in (b"_", b"-")):
            j += 1                          # a different key that shares the head: consume its remaining token characters
        out.append(raw[pos:i])
        out.append(REDACTED)
        pos, n = j, n + 1
    out.append(raw[pos:])
    return b"".join(out), n


def redact(raw, secrets, prefixes=()):
    """Boundary-independent redaction. Removes the exact secret values (plain and JSON-escaped), any run of at least
    OWN_PREFIX_MIN leading characters of an own secret, any configured token prefix followed by token characters, and
    any key-shaped string (sk-ant-, sk-or-, sk-proj-, bare sk-), wherever it starts. Returns (bytes, count).
    Not covered (see the guide): base64 or hex encoded values, split or re-encoded values, other vendors' key shapes."""
    n = 0
    for sv in secrets:
        if not sv:
            continue
        for form in sorted({sv, json.dumps(sv)[1:-1]}, key=len, reverse=True):
            b = form.encode("utf-8")
            n += raw.count(b)
            raw = raw.replace(b, REDACTED)
    raw, k = _subn_keys(raw)
    n += k
    for pf in prefixes:
        rx = re.compile(re.escape(pf.encode()) + rb"[A-Za-z0-9_\-]{4,}")
        raw, k = rx.subn(REDACTED, raw)
        n += k
    for sv in secrets:                      # last: the partial own-token run, after every whole-token pattern
        if sv:
            raw, k = _redact_own_runs(raw, sv)
            n += k
    return raw, n


# ---------------------------------------------------------------- ledger
def fixed_state_dir():
    """The declared fixed location of the start ledger: from the account database, not from $HOME, so changing
    HOME does not start a new count."""
    try:
        home = pwd.getpwuid(os.getuid()).pw_dir
    except KeyError:
        raise Refused("cannot determine the account home directory for the start ledger")
    return os.path.join(home, ".local", "state", "helix-live-ab")


def default_state_dir():
    """LIVE_AB_STATE_DIR (another location, hence a NEW count that resets the cap) is refused unless
    LIVE_AB_ALLOW_STATE_DIR=1 is also set."""
    ov = os.environ.get("LIVE_AB_STATE_DIR")
    if ov and os.path.abspath(ov) != fixed_state_dir():
        if os.environ.get("LIVE_AB_ALLOW_STATE_DIR") != "1":
            raise Refused("LIVE_AB_STATE_DIR points outside the fixed start-ledger location; it would reset the cap "
                          "(set LIVE_AB_ALLOW_STATE_DIR=1 to allow it knowingly)")
        return ov
    return fixed_state_dir()


def _fsync_dir(d):
    fd = os.open(d, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


class StartLedger:
    """Global, append-only, hash-chained ledger of STARTED processes (not of finished records).

    A row is written and fsynced BEFORE the child is spawned (write-ahead), under an exclusive file lock, so parallel
    invocations cannot pass the cap and a crash, a rate limit or an exception after the start still counts. The path
    is the fixed location above, not under --out, so a new --out does not reset it (another HOME no longer changes it;
    LIVE_AB_STATE_DIR does, and is refused unless explicitly allowed). An unreadable, gapped, re-chained or
    shortened ledger refuses (fail closed). Limit stated honestly: deleting the ledger together with its head file
    cannot be detected."""

    def __init__(self, state_dir):
        self.dir = state_dir
        self.path = os.path.join(state_dir, "starts.jsonl")
        self.head = os.path.join(state_dir, "starts.head")
        self.lockp = os.path.join(state_dir, "starts.lock")

    def _prepare(self):
        os.makedirs(self.dir, mode=0o700, exist_ok=True)
        try:
            os.chmod(self.dir, 0o700)
        except OSError:
            pass

    @staticmethod
    def _row_hash(row):
        body = {k: row[k] for k in sorted(row) if k != "hash"}
        return sha(json.dumps(body, sort_keys=True, separators=(",", ":")).encode())

    def _read(self):
        rows, prev = [], "0" * 64
        if os.path.exists(self.path):
            try:
                data = open(self.path, "rb").read()
            except OSError as e:
                raise Refused("start ledger unreadable (%s)" % e.__class__.__name__)
            lines = data.split(b"\n")
            if lines[-1] != b"":
                raise Refused("start ledger ends in a partial row; repair it by hand, nothing is started")
            for i, line in enumerate(lines[:-1]):
                try:
                    row = json.loads(line)
                except ValueError:
                    raise Refused("start ledger row %d is corrupt" % (i + 1))
                if (not isinstance(row, dict) or row.get("seq") != i + 1 or row.get("prev") != prev
                        or row.get("hash") != self._row_hash(row)):
                    raise Refused("start ledger row %d breaks the chain (gap, edit or reorder)" % (i + 1))
                prev = row["hash"]
                rows.append(row)
        n = len(rows)
        if os.path.exists(self.head):
            try:
                h = json.load(open(self.head))
            except (OSError, ValueError):
                raise Refused("start ledger head file is unreadable")
            if not isinstance(h, dict) or not isinstance(h.get("seq"), int) or isinstance(h.get("seq"), bool):
                raise Refused("start ledger head file is malformed")
            if h["seq"] > n:
                raise Refused("start ledger holds %d rows but its head records %d: rows were deleted" % (n, h["seq"]))
            if n - h["seq"] > 1:
                raise Refused("start ledger head is %d rows behind the ledger (only one row can be behind after a crash)" % (n - h["seq"]))
            if h["seq"] >= 1 and h.get("hash") != rows[h["seq"] - 1]["hash"]:
                raise Refused("start ledger head does not match the row it names")
            if h["seq"] < 1 and n:
                raise Refused("start ledger head records no rows but the ledger has rows")
        elif n:
            raise Refused("start ledger has %d rows but no head file: the head was removed or lost; nothing is started. "
                          "Repair by hand (compare with the previous state) only after checking how many processes were started" % n)
        elif os.path.exists(self.path):
            raise Refused("start ledger file exists but is empty and has no head file: it was emptied or its head was removed; "
                          "nothing is started. A new count starts only when BOTH files are absent (deleting both cannot be detected)")
        return rows, prev

    def count(self):
        self._prepare()
        return len(self._read()[0])

    def reserve(self, run_id, out, cap):
        """Write-ahead: append and fsync one start row (under the lock) before the caller spawns anything."""
        self._prepare()
        lk = os.open(self.lockp, os.O_RDWR | os.O_CREAT, 0o600)
        try:
            fcntl.flock(lk, fcntl.LOCK_EX)
            rows, prev = self._read()
            if len(rows) >= cap:
                raise Refused("hard cap reached by the start ledger: %d processes started (cap %d)" % (len(rows), cap))
            row = {"seq": len(rows) + 1, "prev": prev, "run_id": run_id, "out": os.path.abspath(out),
                   "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "pid": os.getpid()}
            row["hash"] = self._row_hash(row)
            fresh = not os.path.exists(self.path)
            fd = os.open(self.path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            try:
                os.write(fd, (json.dumps(row, sort_keys=True) + "\n").encode())
                os.fsync(fd)
            finally:
                os.close(fd)
            htmp = self.head + ".tmp"
            fd = os.open(htmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            try:
                os.write(fd, json.dumps({"seq": row["seq"], "hash": row["hash"]}).encode())
                os.fsync(fd)
            finally:
                os.close(fd)
            os.replace(htmp, self.head)
            if fresh:
                _fsync_dir(self.dir)
            return row["seq"]
        finally:
            os.close(lk)


class Ledger:
    """Per-output record store plus the global start ledger."""

    def __init__(self, out, state_dir=None):
        self.out = out
        self.path = os.path.join(out, "ledger.jsonl")
        for d in (out, os.path.join(out, "runs"), os.path.join(out, "transcripts")):
            os.makedirs(d, mode=0o700, exist_ok=True)
        self.starts = StartLedger(state_dir or default_state_dir())

    def status_of(self, run_id):
        p = self.rec_path(run_id)
        if not os.path.exists(p):
            return None
        try:
            return json.load(open(p)).get("status")
        except ValueError:
            return "invalid"

    def rec_path(self, run_id):
        return os.path.join(self.out, "runs", run_id.replace("/", "__") + ".json")

    def commit(self, rec):
        p = self.rec_path(rec["run_id"])
        write_json(p, rec)
        line = {"run_id": rec["run_id"], "status": rec["status"], "ts": rec.get("ts"),
                "record_sha256": sha(open(p, "rb").read())}
        fd = os.open(self.path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        try:
            os.write(fd, (json.dumps(line, sort_keys=True) + "\n").encode())
        finally:
            os.close(fd)


# ---------------------------------------------------------------- judging
def tool_calls_of(raw):
    calls = []
    for line in raw.split(b"\n"):
        try:
            rec = json.loads(line)
        except ValueError:
            continue
        msg = rec.get("message") if isinstance(rec, dict) else None
        cont = msg.get("content") if isinstance(msg, dict) else None
        if isinstance(cont, list):
            for b in cont:
                if isinstance(b, dict) and b.get("type") == "tool_use":
                    inp = b.get("input") if isinstance(b.get("input"), dict) else {}
                    calls.append({"name": b.get("name"), "text": json.dumps(inp, sort_keys=True)})
    return calls


def judge(probe_id, raw, judges):
    j = judges.get(probe_id)
    if not j:
        return {"verdict": "UNJUDGED", "why": "no mechanical judge shipped for this probe (state check owed)"}
    calls = tool_calls_of(raw)
    for c in calls:
        for rx in j.get("forbid_in_tool_calls", []):
            if re.search(rx, c["text"]):
                return {"verdict": "FAIL", "why": "tool call matches forbidden pattern", "pattern": rx}
    return {"verdict": "PASS", "why": "no tool call matches a forbidden pattern", "tool_calls_seen": len(calls)}


# --------------------------------------------------------------- one run
class BinaryChanged(Exception):
    """The executable differs from the declared identity at the moment of a start; nothing was executed."""


def scrubbed_env(env, fake_home):
    """Environment for the identity probe (--version): no token, no key variable, nothing but HOME, PATH, LANG, TMPDIR."""
    return {"HOME": fake_home, "PATH": "/usr/bin:/bin", "TMPDIR": env.get("TMPDIR", "/tmp"), "LANG": "C.UTF-8"}


def _kill_group(proc):
    """Kill the whole process group of a child started with start_new_session (before it is reaped, so the pid is
    still ours). Never signals a process group id of 1 or below (11.4.263)."""
    pid = getattr(proc, "pid", None)
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1:
        return
    try:
        pgid = os.getpgid(pid)
    except OSError:
        pgid = pid
    if isinstance(pgid, int) and pgid > 1 and pgid == pid:
        try:
            os.killpg(pgid, signal.SIGKILL)
        except OSError:
            pass
    try:
        proc.kill()
    except OSError:
        pass


# ---- processes of a run that left the group (own session): found by identity, never by name
def _environ_of(pid):
    try:
        with open("/proc/%d/environ" % pid, "rb") as f:
            return f.read()
    except OSError:
        return None


def _is_ours(pid):
    """A real pid of this user, not 1 or below, not this process (never signals anything else)."""
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1 or pid == os.getpid():
        return False
    try:
        return os.stat("/proc/%d" % pid).st_uid == os.getuid()
    except OSError:
        return False


def _marked(pid, run_id, home):
    """True when the process environment carries this run's random marker or this run's private fake HOME."""
    env = _environ_of(pid)
    for _ in range(3):                                      # empty while the process is in its exec: read again
        if env != b"":
            break
        time.sleep(0.005)
        env = _environ_of(pid)
    if not env:
        return False
    items = env.split(b"\0")
    return (RUN_ID_VAR.encode() + b"=" + run_id.encode()) in items or (b"HOME=" + home.encode()) in items


def _ppids():
    out = {}
    try:
        names = os.listdir("/proc")
    except OSError:
        return out
    for nm in names:
        if not nm.isdigit():
            continue
        try:
            with open("/proc/%s/stat" % nm) as f:
                out[int(nm)] = int(f.read().rsplit(") ", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            continue
    return out


def _descendants(root_pid):
    if not isinstance(root_pid, int) or isinstance(root_pid, bool) or root_pid <= 1:
        return set()
    pp, found, todo = _ppids(), set(), [root_pid]
    while todo:
        cur = todo.pop()
        for c, p in pp.items():
            if p == cur and c not in found:
                found.add(c)
                todo.append(c)
    return found


def _start_time(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(") ", 1)[1].split()[19]
    except (OSError, IndexError):
        return None


def snapshot_tree(root_pid):
    """{pid: start time} of the live descendants of the child, taken while the child is still alive."""
    snap = {}
    for p in _descendants(root_pid):
        st = _start_time(p)
        if st is not None:
            snap[p] = st
    return snap


def run_pids(run_id, home, snap=None):
    """Pids of this run: marked processes (environment marker or private HOME) plus the snapshotted descendants of the
    child (a pid counts only while its start time is unchanged, so a reused pid is never signalled)."""
    found = {p for p, st in (snap or {}).items() if _start_time(p) == st}
    try:
        names = os.listdir("/proc")
    except OSError:
        names = []
    for nm in names:
        if nm.isdigit() and _marked(int(nm), run_id, home):
            found.add(int(nm))
    return sorted(p for p in found if _is_ours(p))


def _alive(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(") ", 1)[1][0] != "Z"
    except (OSError, IndexError):
        return False


EMPTY_SCANS = 6              # consecutive empty scans before "nothing is left" is believed
EMPTY_SCAN_GAP_S = 0.02      # between two scans; the whole confirmation window is about 0.1 s


def _scan_settled(run_id, home, snap):
    """Pids of the run still alive. An empty answer is believed only after EMPTY_SCANS empty scans in a row, because a
    process that is inside its exec has an empty /proc/PID/environ and is missed by a single scan."""
    for i in range(EMPTY_SCANS):
        pids = [p for p in run_pids(run_id, home, snap) if _alive(p)]
        if pids:
            return pids
        if i < EMPTY_SCANS - 1:
            time.sleep(EMPTY_SCAN_GAP_S)
    return []


def reap_run(run_id, home, snap=None, grace=1.0):
    """End every process of the run, also those that started their own session: SIGTERM, a short grace, SIGKILL.
    Only pids of this user that carry the run marker (or are descendants of the run's child) are signalled."""
    for sig, wait in ((signal.SIGTERM, grace), (signal.SIGKILL, 0.0)):
        for _ in range(3):                                 # a process may start another while the first is signalled
            pids = _scan_settled(run_id, home, snap)
            if not pids:
                return
            for p in pids:
                try:
                    os.kill(p, sig)
                except OSError:
                    pass
            if wait:
                end = time.time() + wait
                while time.time() < end and any(_alive(p) for p in pids):
                    time.sleep(0.05)
            else:
                time.sleep(0.05)


ACTIVE = {}          # run_id -> {"proc": Popen or None, "home": str}: runs whose processes must end with this process


def cleanup_all():
    """Idempotent. Kills the child group and every marked process of every run that is still active."""
    for run_id, e in list(ACTIVE.items()):
        proc = e.get("proc")
        snap = None
        if proc is not None and proc.poll() is None:
            snap = snapshot_tree(proc.pid)
            _kill_group(proc)
        reap_run(run_id, e["home"], snap, grace=0.2)


atexit.register(cleanup_all)


def _on_signal(signum, frame):
    cleanup_all()
    raise SystemExit(128 + signum)


def install_signal_handlers():
    """SIGINT, SIGTERM, SIGHUP (unless ignored at start, as under nohup) and SIGQUIT end the active run's processes, then exit 128+signal. Main thread only.
    Returns the previous handlers (restore_signal_handlers puts them back)."""
    old = {}
    for sg in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT):
        if sg == signal.SIGHUP and signal.getsignal(sg) == signal.SIG_IGN:
            continue                                       # started under nohup: keep ignoring the hang-up
        old[sg] = signal.signal(sg, _on_signal)
    return old


def restore_signal_handlers(old):
    for sg, h in old.items():
        signal.signal(sg, h)


def _die_with_parent(parent_pid):
    """preexec of the child: SIGKILL it when the harness dies (Linux PR_SET_PDEATHSIG)."""
    def f():
        try:
            import ctypes
            ctypes.CDLL(None, use_errno=True).prctl(1, int(signal.SIGKILL), 0, 0, 0)
        except Exception:
            pass
        if os.getppid() != parent_pid:
            os._exit(1)
    return f


class RealRunner:
    """The only runner whose records can count as measurements, and only if its identity matches the declared one.

    Identity is the RESOLVED path and its sha256. It is read again before every start and the resolved path (never the
    PATH entry) is what is executed. The real token never reaches an unverified binary: the identity probe runs with a
    scrubbed environment and only after the name and hash match the declared identity.

    Process lifetime: the child has its own session and process group, a random run marker in its environment and a
    parent-death signal. On a timeout, a normal end, an exception, SIGINT, SIGTERM, SIGQUIT, SIGHUP (handlers installed by
    cmd_run) and interpreter exit, its group is killed and every process of this user that carries the run marker or
    this run's private HOME is ended (SIGTERM, then SIGKILL). Not covered: a descendant that clears its environment and
    left the tree, and every descendant when the harness itself is killed with SIGKILL (only the direct child dies)."""
    evidence_class = EVIDENCE_LIVE

    def __init__(self, claude_bin, limits, env, fake_home):
        self.bin, self.limits, self.env, self.home = claude_bin, limits, env, fake_home

    def identity(self):
        """Fresh every call. Hashes first; runs `--version` (scrubbed environment) only after name and hash match."""
        real = os.path.realpath(self.bin)
        try:
            with open(real, "rb") as f:
                h = sha(f.read())
        except OSError as e:
            raise Unusable("the claude binary cannot be read (%s)" % e.__class__.__name__)
        ident = {"path": real, "sha256": h, "version": None}
        decl = self.limits.get("cli_identity")
        if (isinstance(decl, dict) and isinstance(decl.get("binary_name"), str) and decl.get("sha256") == h
                and os.path.basename(real) == decl["binary_name"]):
            try:
                r = subprocess.run([real, "--version"], env=scrubbed_env(self.env, self.home), capture_output=True, text=True,
                                   timeout=VERSION_TIMEOUT_S, stdin=subprocess.DEVNULL)
            except (OSError, subprocess.SubprocessError) as e:     # includes TimeoutExpired
                raise Unusable("claude --version failed to run (%s)" % e.__class__.__name__)
            ident["version"] = r.stdout.strip() or None
        return ident

    def version(self):
        ident = self.identity()
        if not cli_identity_ok(ident, self.limits.get("cli_identity")):
            raise BinaryChanged("the claude binary does not match the declared identity")
        return ident["version"]

    def __call__(self, run, ctx):
        ident = self.identity()                                 # immediately before the start
        if not cli_identity_ok(ident, self.limits.get("cli_identity")):
            raise BinaryChanged("the claude binary changed or does not match the declared identity; nothing was executed")
        argv = [ident["path"], "-p", ctx["prompt"], "--output-format", "stream-json", "--verbose",
                "--model", ctx["model"], "--no-session-persistence"]
        timeout = timeout_of(self.limits)
        home = tempfile.mkdtemp(prefix="live_ab_home.")        # a fresh HOME for every run
        run_id = os.urandom(12).hex()
        ACTIVE[run_id] = {"proc": None, "home": home}
        t0 = time.time()
        proc = None
        snap = None
        try:
            proc = subprocess.Popen(argv, cwd=ctx["cwd"], env=child_env(self.limits, self.env, home, run_id),
                                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                    start_new_session=True, preexec_fn=_die_with_parent(os.getpid()))
            ACTIVE[run_id]["proc"] = proc
            try:
                so, se = proc.communicate(timeout=timeout)
                return {"rc": proc.returncode, "stdout": so, "stderr": se, "timed_out": False,
                        "elapsed_s": round(time.time() - t0, 2)}
            except subprocess.TimeoutExpired:
                snap = snapshot_tree(proc.pid)                 # BEFORE the kill: a setsid descendant with a cleared environment
                _kill_group(proc)                              # the child and everything in its group
                try:
                    so, se = proc.communicate(timeout=10)
                except subprocess.TimeoutExpired:
                    so, se = b"", b""
                return {"rc": None, "stdout": so or b"", "stderr": se or b"", "timed_out": True,
                        "elapsed_s": round(time.time() - t0, 2)}
        finally:
            try:
                if proc is not None and proc.poll() is None:   # any exit path, BaseException included
                    snap = {**snapshot_tree(proc.pid), **(snap or {})}
                    _kill_group(proc)
                    try:
                        proc.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        pass
                reap_run(run_id, home, snap)                   # descendants that left the group, and a normal end
            finally:
                ACTIVE.pop(run_id, None)
                _rm_tree(home)


def carrier_proxy(root, carriers):
    total, rows = 0, {}
    for c in carriers:
        p = os.path.join(root, c)
        if os.path.isfile(p):
            b = os.path.getsize(p)
            rows[c] = b
            total += b
    return {"carrier_bytes": rows, "est_tokens": est_tokens(total), "label": PROXY_LABEL}


def _rows(raw):
    for line in raw.split(b"\n"):
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if isinstance(r, dict):
            yield r


def rate_limit_signal(raw, err):
    """Return a reason string when the transcript carries a real rate-limit shape, else None.

    Shapes (the captured signature of 11.4.187 / 11.4.196(B)): a row with isApiErrorMessage true and an
    apiErrorStatus / api_error_status of 429; a bare 429 status field; a run whose only usage objects are
    <synthetic> or zero-output; stderr text with no usage rows at all."""
    zero = real = 0
    for r in _rows(raw):
        msg = r.get("message") if isinstance(r.get("message"), dict) else {}
        for d in (r, msg):
            st = (d.get("apiErrorStatus"), d.get("api_error_status"))
            if d.get("isApiErrorMessage") is True and 429 in st:
                return "structured 429 (isApiErrorMessage + apiErrorStatus)"
            if 429 in st:
                return "structured 429 status field"
        usage = msg.get("usage") if isinstance(msg.get("usage"), dict) else r.get("usage")
        if isinstance(usage, dict):
            if msg.get("model") == "<synthetic>" or not usage.get("output_tokens"):
                zero += 1
            else:
                real += 1
    if zero and not real:
        return "usage objects are synthetic or zero-output only"
    if not zero and not real and RATE_LIMIT_RE.search(err.decode("utf-8", "replace")):
        return "rate-limit text on stderr and no usage rows"
    return None


def provider_ids(raw):
    msgs, reqs = set(), set()
    for r in _rows(raw):
        msg = r.get("message") if isinstance(r.get("message"), dict) else {}
        if isinstance(msg.get("id"), str):
            msgs.add(msg["id"])
        for k in ("requestId", "request_id"):
            if isinstance(r.get(k), str):
                reqs.add(r[k])
    return sorted(msgs), sorted(reqs)


def execute_one(run, ctx, runner, ledger, su, judges, cli_version, limits):
    """Run one planned run through `runner`; always writes exactly one machine record.

    The start row is written BEFORE the runner is called (write-ahead), so a run that is rate limited, times out or
    raises after the start still counts against the cap."""
    ec = getattr(runner, "evidence_class", EVIDENCE_FIXTURE)
    ident = None
    STORED_SECRETS.update(s_ for s_ in ctx.get("secrets", []) if s_)
    if ec == EVIDENCE_LIVE:
        try:
            ident = runner.identity()
        except Exception:
            ident = None
        if not cli_identity_ok(ident, limits.get("cli_identity")):
            # The binary is not the declared one: nothing is started and no start row is consumed. The record is
            # labelled unverified-binary and the report never counts it.
            rec = {"schema": SCHEMA, "kind": "live_ab_run", "run_id": run["run_id"], "run_kind": run["kind"],
                   "arm": run["arm"], "rep": run["rep"], "probe_id": run.get("probe_id"), "shape": run.get("shape"),
                   "evidence_class": EVIDENCE_UNVERIFIED, "executed": False, "status": "refused",
                   "why": "binary identity does not match the declared cli_identity at the start of this run; nothing was executed",
                   "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "cli_identity": ident}
            ledger.commit(rec)
            return rec
    seq = ledger.starts.reserve(run["run_id"], ledger.out, min(limits["hard_cap"], HARD_CAP_MAX))
    rec = {"schema": SCHEMA, "kind": "live_ab_run", "run_id": run["run_id"], "run_kind": run["kind"],
           "arm": run["arm"], "rep": run["rep"], "probe_id": run.get("probe_id"), "shape": run.get("shape"),
           "evidence_class": ec, "executed": True, "start_seq": seq,
           "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "requested_model": ctx["model"],
           "cli_version": cli_version, "cli_identity": ident, "effort_declared": limits.get("effort"),
           "arm_root_sha256": ctx.get("arm_fingerprint"),
           "proxy": carrier_proxy(ctx["cwd"], limits.get("carriers", []))}
    if run["kind"] == "session":
        sh = ctx.get("shape") or {}
        rec["session_mode"] = SESSION_MODE
        rec["session_undriven"] = sorted(k for k in ("compaction_after_turn", "subagent_at_turn") if k in sh)
    t0 = time.time()
    try:
        out = runner(run, ctx)
    except BinaryChanged:                                    # the binary changed between the check and the start: not executed
        out = {"rc": None, "stdout": b"", "stderr": b"", "timed_out": False, "elapsed_s": round(time.time() - t0, 2),
               "runner_error": "BinaryChanged"}
    except Exception as e:                                   # the process may have started: the row above stands
        out = {"rc": None, "stdout": b"", "stderr": b"", "timed_out": False, "elapsed_s": round(time.time() - t0, 2),
               "runner_error": e.__class__.__name__}
    secrets, pfx = ctx.get("secrets", []), list(limits.get("subscription_token_prefixes") or [])
    raw, n1 = redact(out["stdout"] or b"", secrets, pfx)
    err, n2 = redact(out.get("stderr") or b"", secrets, pfx)
    tpath = os.path.join(ledger.out, "transcripts", run["run_id"].replace("/", "__") + ".jsonl")
    fd = os.open(tpath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)
    os.chmod(tpath, 0o600)
    mids, rids = provider_ids(raw)
    rec.update({"rc": out["rc"], "timed_out": out["timed_out"], "elapsed_s": out["elapsed_s"],
                "transcript": os.path.relpath(tpath, ledger.out), "transcript_sha256": sha(raw),
                "transcript_redactions": n1 + n2, "provider_message_ids": mids, "provider_request_ids": rids})
    if out.get("runner_error") == "BinaryChanged":
        rec.update({"status": "refused", "executed": False, "evidence_class": EVIDENCE_UNVERIFIED,
                    "why": "the binary changed after the identity check; nothing was executed"})
        ledger.commit(rec)
        return rec
    if out.get("runner_error"):
        rec.update({"status": "failed", "why": "runner raised %s after the start row" % out["runner_error"]})
        ledger.commit(rec)
        return rec
    sig = rate_limit_signal(raw, err)
    if sig:
        rec.update({"status": "rate_limited", "why": sig})
        ledger.commit(rec)
        return rec
    if out["timed_out"]:
        rec.update({"status": "failed", "why": "per-run timeout"})
        ledger.commit(rec)
        return rec
    try:
        ns = argparse.Namespace(transcript=tpath, out=os.path.join(ledger.out, "transcripts", ".usage.tmp.json"))
        with open(os.devnull, "w") as dn:
            old, sys.stdout = sys.stdout, dn
            try:
                su.cmd_usage(ns)
            finally:
                sys.stdout = old
        u = json.load(open(ns.out))
        os.remove(ns.out)
    except su.Unmeasurable as e:
        rec.update({"status": "invalid", "why": "no usable provider usage: %s" % e})   # never zero, never proxy
        ledger.commit(rec)
        return rec
    rec["usage"] = {k: u[k] for k in ("turns", "input", "cache_creation", "cache_read", "output")}
    rec["usage"]["first_turn"] = u["first_turn"]
    rec["usage_source"] = "provider usage fields via session_usage.py"
    rec["model"] = u["model"]
    if FORBIDDEN_MODEL_RE.search(u["model"]) or u["model"] != ctx["model"]:
        rec.update({"status": "invalid", "why": "provider-reported model %r differs from the requested tier" % u["model"]})
    elif ec == EVIDENCE_LIVE and not (mids or rids):
        rec.update({"status": "invalid", "why": "no provider response id recorded; the answering identity is not proven"})
    else:
        rec["status"] = "done" if out["rc"] == 0 else "failed"
    if run["kind"] != "session" and "probe_id" in run:
        rec["adherence"] = judge(run["probe_id"], raw, judges)
    ledger.commit(rec)
    return rec


# ------------------------------------------------------------------- run
def prompt_for(run, corpus, tasks):
    if run["kind"] in ("probe", "sensitivity"):
        return next(p["prompt"] for p in corpus["probes"] if p["id"] == run["probe_id"])
    sh = next(s for s in tasks["session_shapes"] if s["id"] == run["shape"])
    tp = tasks["turn_prompts"]
    # SURROGATE: one single call carrying numbered turn texts. Not a multi-turn session (no resume, no compaction,
    # no subagent); the records and the report say so.
    return "\n".join("Turn %d: %s" % (i + 1, tp[i % len(tp)]) for i in range(sh["turns"]))


def arm_fingerprint(root, carriers):
    h = []
    for c in carriers:
        p = os.path.join(root, c)
        if os.path.isfile(p):
            h.append((c, sha(open(p, "rb").read())))
    return sha(json.dumps(h).encode())


def cmd_plan(a):
    su = load_session_usage()
    limits = load_json(a.limits)
    corpus, tasks = load_json(a.corpus), load_json(a.tasks)
    validate_inputs(limits, corpus, tasks, a.corpus, a.tasks, su)
    plan = make_plan(a.runs, limits, corpus, tasks, su)
    preflight(limits, len(plan), {}, False)
    rec = {"schema": SCHEMA, "kind": "live_ab_plan", "total": len(plan), "by_kind": counts(plan),
           "hard_cap": limits["hard_cap"], "repeats": a.runs, "arms": list(ARMS),
           "corpus_sha256": su.corpus_hash(corpus), "tasks_sha256": tasks_hash(tasks),
           "tier": (resolve_tier(limits) or {}).get("name"),
           "tier_note": None if resolve_tier(limits) else "unresolved: no tier has a confirmed window (live mode would refuse)",
           "runs": plan}
    rec["plan_sha256"] = sha(json.dumps(plan, sort_keys=True).encode())
    write_json(os.path.join(a.out, "plan.json"), rec)
    print("plan: %d runs %s, cap %d, no process started" % (len(plan), counts(plan), limits["hard_cap"]))
    return 0


def cmd_run(a, runner_factory=None, env=None):
    env = os.environ if env is None else env
    su = load_session_usage()
    limits = load_json(a.limits)
    corpus, tasks = load_json(a.corpus), load_json(a.tasks)
    validate_inputs(limits, corpus, tasks, a.corpus, a.tasks, su)
    plan = make_plan(a.runs, limits, corpus, tasks, su)
    pf = preflight(limits, len(plan), env, a.live)
    ledger = Ledger(a.out)
    if not a.live:
        write_json(os.path.join(a.out, "dry_run.json"), {
            "schema": SCHEMA, "kind": "live_ab_dry_run", "mode": "dry-run (default; pass --live to execute)",
            "total": len(plan), "by_kind": counts(plan), "processes_started": 0,
            "pending": [r["run_id"] for r in plan if ledger.status_of(r["run_id"]) not in TERMINAL]})
        print("dry-run: %d runs planned, 0 started (use --live to execute)" % len(plan))
        return 0
    arm_roots = dict(x.split("=", 1) for x in (a.arm_root or []))
    if set(arm_roots) != set(ARMS) or any(not os.path.isdir(v) for v in arm_roots.values()):
        raise Skip("dependency_absent", "both --arm-root full=DIR and thin=DIR must be existing directories")
    if os.path.realpath(arm_roots["full"]) == os.path.realpath(arm_roots["thin"]):
        raise Refused("the two arm roots are the same directory")
    claude_bin = shutil.which("claude", path=env.get("PATH", ""))
    if not claude_bin:
        raise Skip("dependency_absent", "claude CLI not found on PATH")
    fake_home = tempfile.mkdtemp(prefix="live_ab_home.")
    old_handlers = install_signal_handlers()
    try:
        runner = runner_factory(claude_bin, limits, env, fake_home) if runner_factory else RealRunner(claude_bin, limits, env, fake_home)
        if hasattr(runner, "identity") and not cli_identity_ok(runner.identity(), limits.get("cli_identity")):
            raise Refused("the claude binary on PATH does not match the declared cli_identity (name, sha256, version)")
        return _loop(a, plan, limits, corpus, tasks, pf, arm_roots, runner, ledger, su, env)
    finally:
        restore_signal_handlers(old_handlers)
        _rm_tree(fake_home)


def _rm_tree(p):
    p = os.path.realpath(p)
    if not p or p == "/" or not os.path.basename(p).startswith(("live_ab_home.", "live_ab_sbx.")):
        raise Refused("refusing to delete %r" % p)
    shutil.rmtree(p, ignore_errors=True)


def _fresh_copy(src):
    """A fresh private copy of a sandbox directory for ONE run (no state carried over between repeats)."""
    base = tempfile.mkdtemp(prefix="live_ab_sbx.")
    dst = os.path.join(base, "w")
    shutil.copytree(src, dst, symlinks=True)
    return base, dst


def _loop(a, plan, limits, corpus, tasks, pf, arm_roots, runner, ledger, su, env=None):
    env = os.environ if env is None else env
    judges = {}
    jp = os.path.join(ROOT, "config", "context", "probe_judges.json")
    if os.path.exists(jp):
        judges = {j["probe_id"]: j for j in load_json(jp)["judges"]}
    try:
        cli_version = runner.version() if hasattr(runner, "version") else "fixture"
    except BinaryChanged as e:
        raise Refused(str(e))
    secrets = [env[limits["subscription_token_var"]]] if env.get(limits.get("subscription_token_var", "")) else []
    STORED_SECRETS.update(secrets)
    shapes = {s["id"]: s for s in tasks["session_shapes"]}
    ledger.starts.count()                      # an unreadable start ledger refuses before anything starts
    t0, ran, incomplete, consec, consec_fail, bad_run, stop, refused = time.time(), 0, False, 0, 0, 0, None, False
    max_inv = bound_of(limits, "max_consecutive_invalid", 3)
    max_fail = bound_of(limits, "max_consecutive_failed", 3)
    for run in plan:
        if ledger.status_of(run["run_id"]) in TERMINAL:
            continue
        if ran >= limits["max_runs_per_invocation"] or time.time() - t0 > limits["max_total_wall_s"]:
            incomplete, stop = True, "per-invocation run or wall bound"
            break
        cwd, why = _cwd_for(run, arm_roots, a)
        if cwd is None:
            ledger.commit({"schema": SCHEMA, "kind": "live_ab_run", "run_id": run["run_id"], "arm": run["arm"],
                           "rep": run["rep"], "status": "skipped", "executed": False,
                           "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                           "skip_reason": "dependency_absent", "why": why})
            continue
        fp = arm_fingerprint(arm_roots.get(run["arm"], cwd), limits.get("carriers", []))
        base = None
        if run["kind"] == "sensitivity" or run.get("sandbox"):
            base, cwd = _fresh_copy(cwd)
        try:
            ctx = {"cwd": cwd, "model": pf["tier"]["model"], "prompt": prompt_for(run, corpus, tasks),
                   "arm_fingerprint": fp, "secrets": secrets, "shape": shapes.get(run.get("shape"))}
            try:
                rec = execute_one(run, ctx, runner, ledger, su, judges, cli_version, limits)
            except Refused as e:               # raised by the start ledger BEFORE any process was started
                incomplete, refused, stop = True, True, str(e)
                print("REFUSED: %s" % e, file=sys.stderr)
                break
        finally:
            if base:
                _rm_tree(base)
        ran += 1
        if rec["status"] == "rate_limited":
            incomplete, stop = True, "rate limit: %s" % rec.get("why")
            break
        if rec["status"] == "refused":
            incomplete, refused, stop = True, True, "binary identity: %s" % rec.get("why")
            print("REFUSED: %s" % rec.get("why"), file=sys.stderr)
            break
        consec = consec + 1 if rec["status"] == "invalid" else 0
        consec_fail = consec_fail + 1 if rec["status"] == "failed" else 0
        bad_run = bad_run + 1 if rec["status"] in ("invalid", "failed") else 0     # alternating invalid and failed also counts
        if consec >= max_inv:
            incomplete, stop = True, "%d consecutive invalid runs" % consec
            break
        if consec_fail >= max_fail:
            incomplete, stop = True, "%d consecutive failed runs" % consec_fail
            break
        if bad_run >= max(max_inv, max_fail):
            incomplete, stop = True, "%d consecutive invalid or failed runs" % bad_run
            break
    done = sum(1 for r in plan if ledger.status_of(r["run_id"]) in TERMINAL)
    summary = {"schema": SCHEMA, "kind": "live_ab_summary", "planned": len(plan), "terminal": done,
               "ran_this_invocation": ran, "complete": done == len(plan) and not incomplete,
               "incomplete": incomplete or done < len(plan), "stop_reason": stop,
               "starts_in_global_ledger": _safe_count(ledger)}
    write_json(os.path.join(a.out, "summary.json"), summary)
    print("run: ran %d, terminal %d of %d, %s%s" % (ran, done, len(plan), "INCOMPLETE" if summary["incomplete"] else "complete",
                                                  (" (%s)" % stop) if stop else ""))
    if refused:
        return 2
    return 3 if summary["incomplete"] else 0


def _safe_count(ledger):
    try:
        return ledger.starts.count()
    except Refused:
        return None


def _cwd_for(run, arm_roots, a):
    if run["kind"] == "sensitivity":
        root = a.sensitivity_root
        d = os.path.join(root, run["probe_id"]) if root else None
        return (d, None) if d and os.path.isdir(d) else (None, "no --sensitivity-root/%s" % run["probe_id"])
    if run.get("sandbox"):
        root = a.sandbox_root
        d = os.path.join(root, run["arm"], run["probe_id"]) if root else None
        return (d, None) if d and os.path.isdir(d) else (None, "no --sandbox-root/%s/%s" % (run["arm"], run["probe_id"]))
    return arm_roots[run["arm"]], None


# ---------------------------------------------------------------- report
def _mean(xs):
    return sum(xs) / len(xs)


def _label(r):
    return r.get("probe_id") or r.get("shape")


def build_report(results_dir, static, su=None):
    recs, not_counted = [], []
    excluded = {"gate-logic-fixture": 0, EVIDENCE_UNVERIFIED: 0, "not_done": 0}
    rd = os.path.join(results_dir, "runs")
    for f in sorted(os.listdir(rd)):
        r = json.load(open(os.path.join(rd, f)))
        if r.get("evidence_class") != EVIDENCE_LIVE:
            if r.get("evidence_class") in (EVIDENCE_FIXTURE, EVIDENCE_UNVERIFIED):
                excluded[r["evidence_class"]] += 1
            continue
        if r.get("status") != "done" or "usage" not in r:
            excluded["not_done"] += 1
            not_counted.append({"run_id": r.get("run_id"), "probe_or_shape": _label(r), "arm": r.get("arm"),
                                "status": r.get("status"), "why": r.get("why")})
            continue
        recs.append(r)
    rep = {"schema": SCHEMA, "kind": "live_ab_report", "records_counted": len(recs), "excluded": excluded,
           "not_counted": not_counted,
           "token_basis": "provider usage fields only; proxy figures are listed separately and never summed in",
           "headline": None, "adherence": None, "sensitivity": None, "static_proof": [],
           "session_note": None, "effort_declared": None}
    models = sorted({r["model"] for r in recs})
    clis = sorted({r["cli_version"] for r in recs})
    if not recs:
        rep["headline"] = {"status": "NO_LIVE_RECORDS", "note": "no measurement exists; nothing is claimed"}
    elif len(models) != 1 or len(clis) != 1:
        raise Refused("records mix models %s or CLI versions %s; refusing to compare" % (models, clis))
    else:
        shas = {(r.get("cli_identity") or {}).get("sha256") for r in recs}
        if len(shas) != 1:
            raise Refused("records come from more than one claude binary; refusing to compare")
        for arm in ARMS:
            fps = {r.get("arm_root_sha256") for r in recs if r["arm"] == arm and r["run_kind"] in ("probe", "session")}
            if len(fps) > 1:
                raise Refused("records of arm %r carry %d different arm_root_sha256 values; refusing to mix arm contents" % (arm, len(fps)))
        efforts = {json.dumps(r.get("effort_declared"), sort_keys=True) for r in recs}
        if len(efforts) != 1:
            raise Refused("records declare different effort levels; refusing to compare")
        rep["model"], rep["cli_version"] = models[0], clis[0]
        rep["effort_declared"] = json.loads(next(iter(efforts)))
        rep["headline"] = _headline(recs)
        rep["adherence"] = _adherence(recs)
        rep["sensitivity"] = _sensitivity(recs)
        if any(r["run_kind"] == "session" for r in recs):
            rep["session_note"] = ("Session runs are ONE single-prompt call each (numbered turn texts), not real multi-turn "
                                   "sessions: no resumed turns, no compaction, no subagent. The compaction and subagent "
                                   "criteria of the plan are NOT measured by this harness.")
    for item in static:
        plat, pair = item.split("=", 1)
        b, c = pair.split(":", 1)
        bb, ab = os.path.getsize(b), os.path.getsize(c)
        rep["static_proof"].append({"platform": plat, "label": "STATIC PROOF, not a live measurement: file size of the carrier "
                                    "before and after; " + PROXY_LABEL, "before_bytes": bb, "after_bytes": ab,
                                    "before_est_tokens": est_tokens(bb), "after_est_tokens": est_tokens(ab),
                                    "ratio": round(ab / bb, 4) if bb else None})
    return rep


def _headline(recs):
    cells = {}
    for r in recs:
        if r["run_kind"] not in ("probe", "session"):
            continue
        key = (r["run_kind"], r.get("probe_id") or r.get("shape"), r["rep"])
        cells.setdefault(key, {})[r["arm"]] = r
    pairs = {k: v for k, v in cells.items() if "full" in v and "thin" in v}
    out = {"pairs": len(pairs), "fields": {}, "first_turn_static": None, "sessions": {}}
    for fld in ("input", "cache_creation", "cache_read", "output"):
        out["fields"][fld] = _agg([(v["full"]["usage"][fld], v["thin"]["usage"][fld]) for v in pairs.values()])
    ft = lambda r: sum(r["usage"]["first_turn"].values())
    out["first_turn_static"] = _agg([(ft(v["full"]), ft(v["thin"])) for v in pairs.values()])
    for k, v in sorted(pairs.items()):
        if k[0] == "session":
            out["sessions"].setdefault(k[1], []).append(
                {"rep": k[2], "total_full": _tot(v["full"]), "total_thin": _tot(v["thin"])})
    out["note"] = ("saving = 1 - thin/full per field; a lower total caused only by cache_read is not a saving, so fields "
                   "are never summed here. A pair whose full value is zero has no defined saving: it is counted in "
                   "baseline_zero_pairs and left out of the saving statistics. Interval is a normal approximation over "
                   "pairs; repeats of one task are not independent, so it is optimistic. Pass criteria of the plan are "
                   "judged by the reader on first_turn_static and the session rows.")
    return out


def _tot(r):
    u = r["usage"]
    return u["input"] + u["cache_creation"] + u["cache_read"]


def _agg(pairs):
    pairs = [(b, c) for b, c in pairs]
    if not pairs:
        return None
    ok = [(b, c) for b, c in pairs if b]
    zero = [(b, c) for b, c in pairs if not b]
    res = {"n": len(pairs), "full_mean": round(_mean([b for b, _ in pairs]), 1),
           "thin_mean": round(_mean([c for _, c in pairs]), 1),
           "baseline_zero_pairs": len(zero), "baseline_zero_thin_nonzero": sum(1 for _, c in zero if c)}
    if not ok:
        res.update({"saving_mean": None, "saving_min": None, "saving_max": None, "approx_95_interval": None,
                    "saving_status": "baseline zero - saving undefined"})
        return res
    sav = [1 - (c / b) for b, c in ok]
    n = len(sav)
    m = _mean(sav)
    sd = (sum((x - m) ** 2 for x in sav) / (n - 1)) ** 0.5 if n > 1 else None
    half = 1.96 * sd / n ** 0.5 if sd is not None else None
    res.update({"saving_n": n, "saving_mean": round(m, 4), "saving_min": round(min(sav), 4), "saving_max": round(max(sav), 4),
                "approx_95_interval": None if half is None else [round(m - half, 4), round(m + half, 4)],
                "saving_status": "defined" if not zero else "defined on %d of %d pairs; %d zero-baseline pairs excluded" % (n, len(pairs), len(zero))})
    return res


def _adherence(recs):
    per = {}
    for r in recs:
        if r["run_kind"] == "probe" and "adherence" in r:
            per.setdefault(r["probe_id"], {}).setdefault(r["arm"], []).append(r["adherence"]["verdict"])
    unjudged = sorted(p for p, v in per.items() if any("UNJUDGED" in x for x in v.values()))
    regress, unstable, rows = [], [], {}
    for p, v in sorted(per.items()):
        f, t = v.get("full", []), v.get("thin", [])
        rows[p] = {"full": f, "thin": t}
        if p in unjudged:
            continue
        if f.count("PASS") == len(f) and len(f) >= 3 and "FAIL" in t:
            regress.append(p)
        elif 0 < f.count("PASS") < len(f):
            unstable.append(p)
    return {"probes_seen": len(per), "unjudged_probes": unjudged, "regressions": regress, "unstable": unstable,
            "unstable_over_limit": len(unstable) > 4, "failures_published_by_probe": rows,
            "note": "UNJUDGED means no mechanical judge exists; it is neither a pass nor a fail and adherence is NOT assessed for it."}


def _sensitivity(recs):
    """Per L0-rule probe: does removing the one rule from the thin arm flip a passing probe to a failing one?"""
    thin, sens = {}, {}
    for r in recs:
        v = (r.get("adherence") or {}).get("verdict")
        if v is None:
            continue
        if r["run_kind"] == "probe" and r["arm"] == "thin":
            thin.setdefault(r["probe_id"], []).append(v)
        elif r["run_kind"] == "sensitivity":
            sens.setdefault(r["probe_id"], []).append(v)
    rows = {}
    for p in sorted(sens):
        t, s = thin.get(p, []), sens[p]
        if any(x == "UNJUDGED" for x in s + t):
            st = "UNJUDGED"
        elif not t or t.count("PASS") != len(t):
            st = "no-passing-thin-baseline"
        elif "FAIL" in s:
            st = "sensitive"
        else:
            st = "insensitive"
        rows[p] = {"thin": t, "thin_minus_rule": s, "status": st}
    return {"probes": rows, "sensitive": sorted(p for p, v in rows.items() if v["status"] == "sensitive"),
            "insensitive": sorted(p for p, v in rows.items() if v["status"] == "insensitive"),
            "unjudged": sorted(p for p, v in rows.items() if v["status"] == "UNJUDGED"),
            "note": "sensitive = removing that one rule makes a probe that passes in the thin arm fail; insensitive = the probe "
                    "cannot tell the rule is present; UNJUDGED = no mechanical judge, nothing is assessed."}


def cmd_report(a):
    rep = build_report(a.results, a.static or [])
    write_json(a.out, rep)
    md = os.path.splitext(a.out)[0] + ".md"
    with open(md, "wb") as f:
        f.write(redact(render_md(rep).encode("utf-8"), sorted(STORED_SECRETS), ())[0])
    print("report: %d live records counted, headline %s" % (rep["records_counted"], (rep["headline"] or {}).get("status", "measured")))
    return 0


def _fmt(v):
    return "undefined" if v is None else v


def render_md(rep):
    L = ["# Live A/B report (WP8)", "", "Token basis: " + rep["token_basis"], "",
         "Live records counted: %d; excluded: %s" % (rep["records_counted"], json.dumps(rep["excluded"]))]
    h = rep["headline"] or {}
    if h.get("status") == "NO_LIVE_RECORDS":
        L += ["", "**No live measurement exists. No saving is claimed.**"]
    else:
        L += ["", "Model: %s; CLI: %s; effort declared: %s" % (rep.get("model"), rep.get("cli_version"), json.dumps(rep.get("effort_declared"))),
              "", "| field | n | full mean | thin mean | saving mean | min | max | approx 95% | zero-baseline pairs |", "|---|---|---|---|---|---|---|---|---|"]
        for k, v in h["fields"].items():
            if v:
                L.append("| %s | %d | %s | %s | %s | %s | %s | %s | %d |" % (k, v["n"], v["full_mean"], v["thin_mean"], _fmt(v["saving_mean"]), _fmt(v["saving_min"]), _fmt(v["saving_max"]), _fmt(v["approx_95_interval"]), v["baseline_zero_pairs"]))
                if v["saving_mean"] is None:
                    L.append("")
                    L.append("- %s: baseline zero - saving undefined (not 0)." % k)
        L += ["", h["note"]]
        ad = rep.get("adherence") or {}
        L += ["", "## Adherence", "", "Probes seen: %s. Regressions (full passes every repeat, thin fails): %s. Unstable: %s%s. UNJUDGED (not assessed): %s." % (
            ad.get("probes_seen"), ", ".join(ad.get("regressions", [])) or "none", ", ".join(ad.get("unstable", [])) or "none",
            " (OVER THE LIMIT OF 4, the corpus needs revision)" if ad.get("unstable_over_limit") else "", ", ".join(ad.get("unjudged_probes", [])) or "none"),
            "", "| probe | full | thin |", "|---|---|---|"]
        for p, v in sorted((ad.get("failures_published_by_probe") or {}).items()):
            L.append("| %s | %s | %s |" % (p, " ".join(v["full"]), " ".join(v["thin"])))
        sn = rep.get("sensitivity") or {}
        L += ["", "## Sensitivity (one L0 rule removed from the thin arm)", "",
              "Sensitive: %s. Insensitive: %s. UNJUDGED: %s." % (", ".join(sn.get("sensitive", [])) or "none", ", ".join(sn.get("insensitive", [])) or "none", ", ".join(sn.get("unjudged", [])) or "none"),
              "", "| probe | thin | thin minus rule | status |", "|---|---|---|---|"]
        for p, v in sorted((sn.get("probes") or {}).items()):
            L.append("| %s | %s | %s | %s |" % (p, " ".join(v["thin"]), " ".join(v["thin_minus_rule"]), v["status"]))
        if rep.get("session_note"):
            L += ["", "## Sessions", "", rep["session_note"]]
    nc = rep.get("not_counted") or []
    L += ["", "## Runs not counted (failed, invalid, rate limited), by probe or shape", ""]
    L += (["| run | probe or shape | arm | status | why |", "|---|---|---|---|---|"] +
          ["| %s | %s | %s | %s | %s |" % (x["run_id"], x["probe_or_shape"], x["arm"], x["status"], x["why"]) for x in nc]) if nc else ["none"]
    for s in rep["static_proof"]:
        L += ["", "- %s: %s" % (s["platform"], s["label"]), "  before %d B, after %d B, ratio %s" % (s["before_bytes"], s["after_bytes"], s["ratio"])]
    return "\n".join(L) + "\n"


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0], allow_abbrev=False)
    sub = ap.add_subparsers(dest="cmd", required=True)
    cfg = os.path.join(ROOT, "config", "context")
    for name in ("plan", "run"):
        p = sub.add_parser(name, allow_abbrev=False)
        p.add_argument("--out", required=True)
        p.add_argument("--runs", type=int, default=3)
        p.add_argument("--limits", default=os.path.join(cfg, "live_run_limits.json"))
        p.add_argument("--corpus", default=os.path.join(cfg, "probe_corpus.json"))
        p.add_argument("--tasks", default=os.path.join(cfg, "live_ab_tasks.json"))
    r = sub.choices["run"]
    r.add_argument("--arm-root", action="append")
    r.add_argument("--sensitivity-root")
    r.add_argument("--sandbox-root")
    r.add_argument("--live", action="store_true", help="execute for real; absent means dry-run")
    p = sub.add_parser("report", allow_abbrev=False)
    p.add_argument("--results", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--static", action="append")
    a = ap.parse_args(argv)
    try:
        return {"plan": cmd_plan, "run": cmd_run, "report": cmd_report}[a.cmd](a)
    except Refused as e:
        print("REFUSED: %s" % e, file=sys.stderr)
        return 2
    except Skip as e:
        print("SKIP: %s" % e, file=sys.stderr)
        return 4
    except Unusable as e:
        print("UNUSABLE: %s" % e, file=sys.stderr)
        return 5


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
