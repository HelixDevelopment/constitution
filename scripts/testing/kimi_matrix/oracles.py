"""Pure oracles for the Kimi Code matrix K1..K10. No I/O, no clock, no environment reads.

Every function takes captured artifacts (exit codes, text, parsed JSON/TOML) and returns a verdict
record. Ground truth for every shape is a REAL capture kept under scripts/testing/tests/fixtures/kimi_matrix/
(kimi 2.9.0 and 2.9.1, captured in a network-less sandbox, plus a read-only census of real wire failures);
see that directory's README.md and docs/qa/kimi_live/STRUCTURAL_R2.md for the provenance. Which kimi version
each check's shapes were captured from is recorded PER CHECK in SHAPES_VALIDATED (finding F6), never per binary.
"""
from __future__ import annotations

import base64
import json
import re
import urllib.parse

# Closed verdict vocabulary. Only PASS counts as a pass. Exit codes: see exit_code().
VERDICTS = (
    "PASS", "FAIL", "BLIND",
    "BLOCKED_QUOTA_WEEKLY", "BLOCKED_QUOTA_5H", "BLOCKED_QUOTA_UNKNOWN", "BLOCKED_AUTH",
    "NOT_RUN_BUDGET_ZERO", "NEEDS_OPERATOR", "PROVISIONAL", "SKIP",
)
BLOCKED = ("BLOCKED_QUOTA_WEEKLY", "BLOCKED_QUOTA_5H", "BLOCKED_QUOTA_UNKNOWN", "BLOCKED_AUTH")

# Binaries whose text shapes the oracles were validated against (sha256 of the kimi binary).
VALIDATED_BINARIES = {
    "1ff0f4d4f4b335de88739e0c5e83ea139f4da813cc76e784f7d764dad350b39f": "2.9.0",
    "238682d3febac908feba6777c2fc393fdbba7d7df173c532d2acc8e4d6d87aee": "2.9.1",
}

MANAGED = "managed:kimi-code"


def V(verdict, reason="", **ev):
    if verdict not in VERDICTS:
        raise ValueError(f"verdict outside the closed set: {verdict!r}")
    return {"verdict": verdict, "reason": reason, "evidence": ev}


def exit_code(verdicts):
    """Precedence, highest first: 1 any FAIL > 2 any BLIND > 4 any BLOCKED_* > 0 every verdict PASS > 5 otherwise."""
    vs = set(verdicts)
    if not vs:
        return 2  # nothing measured is blindness, never a pass
    if "FAIL" in vs:
        return 1
    if "BLIND" in vs:
        return 2
    if vs & set(BLOCKED):
        return 4
    if vs == {"PASS"}:
        return 0
    return 5


# Per-check shape validation (F6): kimi versions whose REAL output each oracle's shapes were captured from.
# K4/K5 (turn.ended, completed turn, quota records) come from pre-2.9.1 captures only, so no version is listed.
SHAPES_VALIDATED = {
    "K1": ("2.9.1",), "K2": ("2.9.1",), "K8": ("2.9.1",),
    "K6": ("2.9.0", "2.9.1"), "K7": ("2.9.0", "2.9.1"),
    "K4": (), "K5": (),
}


def shape_gate(check, rec, version):
    """A PASS or a FAIL is only claimable for a kimi version this check's shapes were captured from; otherwise
    PROVISIONAL, carrying the unvalidated verdict (R2-09: an unvalidated shape proves neither direction)."""
    if rec["verdict"] not in ("PASS", "FAIL") or check not in SHAPES_VALIDATED or version in SHAPES_VALIDATED[check]:
        return rec
    return V("PROVISIONAL", f"{check} oracle shapes not validated for kimi {version or 'of unknown version'}: "
             f"the {rec['verdict']} is not claimable", unvalidated_verdict=rec["verdict"],
             unvalidated_reason=rec["reason"], **rec["evidence"])


def effective_verdict(rec):
    """The verdict an iteration actually measured: a shape-gated record's unvalidated verdict, else its verdict."""
    return _dict(rec.get("evidence")).get("unvalidated_verdict") or rec["verdict"]


UNRECOGNISED = "<unrecognised>"


def closed_version(text):
    """kimi-supplied version text is evidence only when it is one of the validated versions (exfiltration sink)."""
    v = (text or "").strip()
    return v if v in VALIDATED_BINARIES.values() else UNRECOGNISED


def binary_identity(sha256, version_text):
    """Ground-truth gate: the oracles are only valid for a binary whose sha256 they were validated against."""
    v = closed_version(version_text)
    known = VALIDATED_BINARIES.get(sha256)
    if known is None:
        return V("BLIND", "kimi binary not in the validated set: oracle shapes unproven for it", sha256=sha256, version=v)
    if known != v:
        return V("BLIND", "binary digest is validated for a different version than it reports", sha256=sha256, version=v, expected=known)
    return V("PASS", "", sha256=sha256, version=v)


# ------------------------------------------------------------------ closed values for kimi-chosen numbers (F-B)
RC_CLASSES = ("none", "zero", "nonzero", "signal")
BUCKETS = ("0", "1", "2+")


def rc_class(rc):
    """An exit status kimi chose reaches evidence only as one of RC_CLASSES (an open integer is a covert channel)."""
    if rc is None:
        return "none"
    if not isinstance(rc, int) or isinstance(rc, bool):
        return "nonzero"
    return "zero" if rc == 0 else "signal" if rc < 0 else "nonzero"


def bucket(n):
    """A count kimi can influence reaches evidence only as one of BUCKETS."""
    return "0" if n == 0 else "1" if n == 1 else "2+"


# ------------------------------------------------------------------ helpers over parsed inputs
def _dict(x):
    return x if isinstance(x, dict) else {}


def managed_provider(cfg):
    return _dict(_dict(_dict(cfg).get("providers")).get(MANAGED))


def jwt_exp(token):
    """exp claim of a JWT as a number, else None. Never raises."""
    if not isinstance(token, str) or token.count(".") < 2:
        return None
    try:
        p = token.split(".")[1]
        c = json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))
    except (ValueError, TypeError):
        return None
    e = c.get("exp") if isinstance(c, dict) else None
    return e if isinstance(e, (int, float)) and not isinstance(e, bool) and 0 < e < 10**11 else None


def to_seconds(v):
    """expires_at may be seconds or milliseconds. None when not a plausible epoch."""
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    v = v / 1000 if v > 10**11 else v
    return v if 0 < v < 10**11 else None


def stream_events(stdout):
    ev = []
    for line in (stdout or "").splitlines():
        try:
            j = json.loads(line)
        except (ValueError, RecursionError):  # O-1: a deeply nested line is unparseable, not fatal
            continue
        if isinstance(j, dict):
            ev.append(j)
    return ev


# ------------------------------------------------------------------ K1 doctor
_DOCTOR_CFG = re.compile(r"^(OK|FAIL|SKIP) config\.toml\s", re.M)


def k1_doctor(rc, out):
    if rc is None:
        return V("BLIND", "doctor did not run")
    m = _DOCTOR_CFG.search(out or "")
    if not m:  # control needle: doctor must name the file it checked
        return V("BLIND", "doctor output lacks the config.toml status line", rc=rc_class(rc))
    status = m.group(1)
    if rc != 0:
        return V("FAIL", f"doctor exited {rc_class(rc)}", rc=rc_class(rc), status=status)
    if status != "OK":
        return V("FAIL", f"doctor reports config.toml {status}", rc=rc_class(rc), status=status)
    return V("PASS", "", rc=rc_class(rc), status=status)


def doctor_ignored_keys(out):
    m = re.search(r"Unknown top-level keys? ignored by the v2 engine:\s*([^\n]+)", out or "")
    return [k.strip(" .") for k in re.split(r",\s*", m.group(1)) if k.strip(" .")] if m else []


# ------------------------------------------------------------------ K2 provider list
_PROV_LINE = re.compile(r"^" + re.escape(MANAGED) + r"\s+type=kimi\s", re.M)


def k2_providers(rc, out):
    if rc is None:
        return V("BLIND", "provider list did not run")
    if rc != 0:
        return V("FAIL", f"provider list exited {rc_class(rc)}", rc=rc_class(rc))
    if not _PROV_LINE.search(out or ""):
        return V("FAIL", f"no '{MANAGED}  type=kimi' row in provider list", rc=rc_class(rc))
    return V("PASS", "", rc=rc_class(rc))


# ------------------------------------------------------------------ K3 region
REGION_HOST = {"global": "kimi.ai", "mainland-cn": "kimi.com"}
OAUTH_REGION = {"https://auth.kimi.ai": "global", "https://auth.kimi.com": "mainland-cn"}
REGION_ENV = ("KIMI_CODE_OAUTH_HOST", "KIMI_OAUTH_HOST", "KIMI_CODE_REGION_MARKER", "KIMI_CODE_BASE_URL")
K3_SOURCES = ("region marker (logged out)", "configured oauth_host", "configured oauth key oauth/kimi-code",
              "region marker", "default")
BASE_URL_HOST_CLASSES = ("expected", "other_kimi_region", "not_kimi")


def _base_url_host(base):
    """F4-D: the lowercase host of an http(s) base_url, or None. urlsplit drops userinfo, port, path, query and
    fragment; nothing but this host is ever compared, and the host itself is never recorded (only its class)."""
    if not isinstance(base, str):
        return None
    try:
        u = urllib.parse.urlsplit(base.strip())
        host = u.hostname
    except ValueError:
        return None
    return host if u.scheme in ("http", "https") and host else None


def k3_region(cfg, marker_text, logged_in, ambient_env_names):
    """Region check. The precedence used (logged in: recognised configured oauth_host > oauth key 'oauth/kimi-code'
    (mainland-cn) > region marker > default mainland-cn; logged out: the region marker, BLIND without one) was READ
    FROM kimi SOURCE, not captured from a 2.9.1 run (finding F5). So every non-BLIND result is PROVISIONAL and
    carries the source-derived verdict and reason as evidence. Ambient env that changes the resolution gives BLIND."""
    r = _k3_source_derived(cfg, marker_text, logged_in, ambient_env_names)
    if r["verdict"] == "BLIND":
        return r
    return V("PROVISIONAL", "region precedence read from kimi source, not captured from a kimi 2.9.1 run",
             source_derived=r["verdict"], source_derived_reason=r["reason"], **r["evidence"])


def _k3_source_derived(cfg, marker_text, logged_in, ambient_env_names):
    if cfg is None:
        return V("BLIND", "config.toml unreadable or not TOML")
    env = sorted(set(ambient_env_names or ()) & set(REGION_ENV))
    if env:
        return V("BLIND", "ambient environment changes kimi's region resolution; not modelled", env_names=env)
    prov = managed_provider(cfg)
    host = _base_url_host(prov.get("base_url"))
    if host is None:
        return V("BLIND", f"no http(s) base_url host in [providers.\"{MANAGED}\"]")
    if logged_in is None:
        return V("BLIND", "login state unknown")
    marker = (marker_text or "").strip()
    marker = marker if marker in REGION_HOST else None
    oauth = _dict(prov.get("oauth"))
    host_cfg, key_cfg = oauth.get("oauth_host"), oauth.get("key")
    if not logged_in:
        if not marker:
            return V("BLIND", "logged out with no valid region marker: kimi uses its region cache / local signals (not modelled)")
        eff, src = marker, "region marker (logged out)"
    elif isinstance(host_cfg, str) and OAUTH_REGION.get(host_cfg.strip().rstrip("/")):
        eff, src = OAUTH_REGION[host_cfg.strip().rstrip("/")], "configured oauth_host"
    elif key_cfg == "oauth/kimi-code":
        eff, src = "mainland-cn", "configured oauth key oauth/kimi-code"
    elif marker:
        eff, src = marker, "region marker"
    else:
        eff, src = "mainland-cn", "default"
    want = REGION_HOST[eff]
    ev = {"effective_region": eff, "source": src, "base_url_host_class": "expected", "marker": marker or "absent-or-invalid"}
    if not (host == want or host.endswith("." + want)):
        other = any(host == h or host.endswith("." + h) for h in REGION_HOST.values() if h != want)
        ev["base_url_host_class"] = "other_kimi_region" if other else "not_kimi"
        return V("FAIL", f"effective region {eff} (via {src}) expects *.{want} but the base_url host is "
                 f"{ev['base_url_host_class']} (the host text is not recorded)", **ev)
    if marker and marker != eff:
        return V("FAIL", "region_marker_stale: the marker names a different region than the logged-in resolution; "
                 "kimi falls back to the marker when logged out", **ev)
    return V("PASS", "", **ev)


# ------------------------------------------------------------------ wire selection (identity)
def own_wires(relpaths_with_created, run_name, started_ms):
    """Only the run's own session: sessions/wd_<run_name>_<hex>/session_<id>/agents/main/wire.jsonl created at or
    after the run started. relpaths_with_created: [(relpath relative to KIMI_CODE_HOME, metadata created_at or None)]."""
    pat = re.compile(r"^sessions/wd_" + re.escape(run_name) + r"_[0-9a-f]+/session_[^/]+/agents/main/wire\.jsonl$")
    out = []
    for rel, created in relpaths_with_created:
        if pat.match(rel) and isinstance(created, (int, float)) and not isinstance(created, bool) and created >= started_ms:
            out.append(rel)
    return sorted(out)


def wire_events(text):
    ev = []
    for line in (text or "").splitlines():
        try:
            j = json.loads(line)
        except (ValueError, RecursionError):  # O-1: a deeply nested line is unparseable, not fatal
            continue
        if isinstance(j, dict) and isinstance(j.get("type"), str):
            ev.append(j)
    return ev


def wire_readable(events):
    return any(e.get("type") == "metadata" for e in events)


def discovered_servers(events):
    return sorted({e.get("serverName") for e in events if e.get("type") == "mcp.tools_discovered" and isinstance(e.get("serverName"), str)})


# ------------------------------------------------------------------ K6 hooks (zero-call)
def jev_gate_hooks(cfg):
    hooks = _dict(cfg).get("hooks")
    return [h for h in hooks if isinstance(h, dict) and h.get("event") == "PreToolUse"
            and isinstance(h.get("command"), str) and "jev-gate" in h["command"]] if isinstance(hooks, list) else []


def k6_hooks(cfg, wire_ok, canary_fired):
    if cfg is None:
        return V("BLIND", "config.toml unreadable or not TOML")
    if not wire_ok:
        return V("BLIND", "the run's own session wire is absent: cannot tell whether kimi started")
    if not canary_fired:
        return V("FAIL", "kimi started a session but did not execute the SessionStart canary hook from config.toml")
    gates = jev_gate_hooks(cfg)
    if not gates:
        return V("FAIL", "no PreToolUse [[hooks]] entry runs jev-gate", canary_fired=True)
    return V("PROVISIONAL", "hook engine executed this run's SessionStart canary (zero model calls); the jev-gate "
             "PreToolUse hook needs a model-issued tool call, so its execution is NOT_RUN_BUDGET_ZERO",
             canary_fired=True, jev_gate_hooks=bucket(len(gates)))


# ------------------------------------------------------------------ K7 MCP (zero-call)
CANARY_RESOLUTION = ["lit", "flag", "lit"]  # /usr/bin/python3 -I <canary script>: the resolver's control needle
RESOLUTION_CLASSES = ("lit", "flag", "bare", "exp", "no", "rel")  # must equal collect.RESOLUTION_CLASSES
# F-A: a bare argument (no '/') may name a module or a file kimi resolves later: never counted as resolved.
UNRESOLVED = ("no", "exp", "rel", "bare")


def k7_mcp(cfg, doctor_out, user_mcp, events, canary, server="jev", snapshot_status=None, resolution=None,
           canary_resolution=None):
    """MCP loading, zero model calls. snapshot_status: how the server's mcp.json entry reached the fixture
    ('complete' | 'reduced' | 'dropped' | None). resolution / canary_resolution: in-sandbox classes from
    collect.resolve_in_sandbox for the server's tokens and for the canary's (control needle).

    FAIL only for the two cases decidable from host-written config alone: the server registered only under the
    dead config.toml [mcp_servers] key (kimi doctor says the v2 engine ignores it), or registered nowhere kimi
    loads. A server that IS in mcp.json but was not listed is never a FAIL here (F4-A, review round 4): the sandbox
    need not start the process the host starts (payload-carrying flags such as -m<mod>, a different interpreter
    first on the host's PATH, runtime roots the sandbox hides, start-time environment or working directory), so the
    token resolution below only explains WHY it is BLIND; it never decides a FAIL. A differential probe that starts
    the copied command in the same sandbox before kimi is the owed way to a FAIL (STRUCTURAL_R5.md). Evidence is
    closed vocabulary only."""
    if cfg is None:
        return V("BLIND", "config.toml unreadable or not TOML")
    if not wire_readable(events):
        return V("BLIND", "the run's own session wire is absent or has no metadata record")
    found = discovered_servers(events)
    ev = {"discovered_known": [x for x in found if x in (canary, server)],
          "discovered_other_count": bucket(len([x for x in found if x not in (canary, server)]))}
    if canary not in found:  # control needle: the instrument must see a server it planted itself
        return V("BLIND", "canary MCP server not discovered: MCP loading is not observable in this run", **ev)
    if server in found:
        return V("PROVISIONAL", f"{server} MCP server loaded and listed its tools in this run (zero model calls); "
                 "a tool call needs a model", **ev)
    in_mcp_json = isinstance(_dict(user_mcp).get("mcpServers"), dict) and server in user_mcp["mcpServers"]
    in_dead_key = server in _dict(_dict(cfg).get("mcp_servers"))
    failed = [e for e in events if e.get("type") == "mcp.server_failed" and e.get("serverName") == server]
    ev.update(in_user_mcp_json=in_mcp_json, in_config_mcp_servers=in_dead_key, server_failed_count=bucket(len(failed)))
    if in_dead_key and not in_mcp_json and "mcp_servers" in doctor_ignored_keys(doctor_out):
        return V("FAIL", "dead_key_mcp_servers: registered only under config.toml [mcp_servers], which the v2 engine ignores "
                 "(kimi doctor says so); kimi reads mcpServers from mcp.json only", **ev)
    if not in_mcp_json:
        return V("FAIL", f"{server} MCP is not registered in any location kimi loads", **ev)
    ev["snapshot_status"] = snapshot_status if snapshot_status in ("complete", "reduced", "dropped") else "unknown"
    if snapshot_status != "complete":
        return V("BLIND", f"{server}'s mcp.json entry did not reach the sandbox unchanged ({ev['snapshot_status']}): "
                 "kimi saw a different server, so its failure to load says nothing about the host", **ev)
    if canary_resolution != CANARY_RESOLUTION:
        ev["canary_resolution"] = ([c if c in RESOLUTION_CLASSES else UNRECOGNISED for c in canary_resolution]
                                   if isinstance(canary_resolution, list) else None)
        return V("BLIND", "the in-sandbox resolver did not resolve the canary's own tokens: resolution not observable", **ev)
    if not isinstance(resolution, list) or not resolution:
        return V("BLIND", f"{server}'s tokens could not be resolved inside the sandbox (instrument failed)", **ev)
    ev["resolution"] = [c if c in RESOLUTION_CLASSES else UNRECOGNISED for c in resolution]
    if any(c not in RESOLUTION_CLASSES for c in resolution):
        return V("BLIND", f"{server}'s resolution holds a class outside the closed set: instrument failed", **ev)
    if any(c in UNRESOLVED for c in resolution):
        return V("BLIND", f"{server}'s command or a path argument does not resolve literally inside the sandbox "
                 "(absent there, only after ~/$HOME expansion, or relative): whether it loads on the host is not "
                 "observable here", **ev)
    return V("BLIND", f"{server} is in mcp.json, copied unchanged and its tokens resolve inside the sandbox, but kimi "
             "did not list it; the sandbox need not start the process the host starts (interpreter flags, PATH, "
             "hidden runtime roots, environment), so whether it loads on the host is not decidable here", **ev)


# ------------------------------------------------------------------ K8 ACP
ACP_PROTOCOL_VERSION = 1  # the version the harness's initialize request asks for
def k8_acp(rc, out, config_present=True):
    """config_present: whether the fixture held a copied config.toml. Without one kimi ran on built-in defaults,
    which says nothing about the operator's configuration (R2-07): BLIND."""
    if rc is None:
        return V("BLIND", "acp did not run")
    if not config_present:
        return V("BLIND", "no config.toml reached the sandbox: kimi ran on its built-in defaults", rc=rc_class(rc))
    for j in stream_events(out):
        if j.get("id") != 1:
            continue
        if "error" in j:
            return V("FAIL", "initialize returned an error", rc=rc_class(rc))
        r = _dict(j.get("result"))
        ai = _dict(r.get("agentInfo"))
        pv = r.get("protocolVersion")
        name = ai.get("name")
        if isinstance(pv, int) and not isinstance(pv, bool) and isinstance(name, str) and name.strip():
            ver = ai.get("version") if isinstance(ai.get("version"), str) else ""
            return V("PASS", "", rc=rc_class(rc), protocol_version_is_requested=pv == ACP_PROTOCOL_VERSION,
                     agent_name_present=True,
                     agent_version=closed_version(ver))
        return V("FAIL", "initialize result lacks protocolVersion or a non-empty agentInfo.name", rc=rc_class(rc))
    return V("FAIL", "no JSON-RPC reply with id 1", rc=rc_class(rc))


# ------------------------------------------------------------------ K9 token (read-only, no refresh)
def credential_basename(cfg):
    key = _dict(managed_provider(cfg).get("oauth")).get("key")
    if not isinstance(key, str) or not key.strip() or key.endswith("/"):
        return None
    return key.rsplit("/", 1)[-1] + ".json"


def k9_token(cred, now):
    """cred: parsed credential JSON (dict) or None. now: epoch seconds supplied by the caller."""
    if not isinstance(cred, dict):
        return V("BLIND", "credential unreadable or not a JSON object")
    exp = to_seconds(cred.get("expires_at"))
    if exp is None:
        return V("BLIND", "no plausible expires_at in the credential")
    rt = cred.get("refresh_token")
    ev = {"access_expired": exp < now, "refresh_token_present": bool(rt), "refresh_server_side_revocation": "UNKNOWN without a network call"}
    if not rt:
        if exp >= now:
            return V("PASS", "access token unexpired; no refresh token", **ev)
        return V("FAIL", "access token expired and no refresh token", **ev)
    rexp = jwt_exp(rt)
    if rexp is None:
        return V("BLIND", "refresh token is not a readable JWT with exp", **ev)
    ev["refresh_expired"] = rexp < now
    if rexp < now:
        return V("FAIL", "refresh token exp is in the past: the credential is dead (re-login needed)", **ev)
    if exp >= now:
        return V("PASS", "access and refresh tokens unexpired by exp (server-side revocation unknown)", **ev)
    return V("PROVISIONAL", "access token expired; refresh token unexpired by exp; a refresh was not exercised", **ev)


# ------------------------------------------------------------------ K10 second account
def k10_accounts(siblings):
    """siblings: directory NAMES of other kimi homes (their credentials are never read, finding F4)."""
    if not siblings:
        return V("SKIP", "no_second_account: no sibling kimi home found")
    return V("SKIP", "second-account rerun is operator-scheduled; sibling credentials are not read by the harness",
             sibling_count=bucket(len(siblings)))


# ------------------------------------------------------------------ K4 / K5 model turn
QUOTA_MSG = re.compile(r"usage limit|quota", re.I)


def quota_verdict(err):
    """BLOCKED_QUOTA_* verdict name for a wire turn.ended.error, else None."""
    e = _dict(err)
    d = _dict(e.get("details"))
    msg = e.get("message") if isinstance(e.get("message"), str) else ""
    sc = d.get("statusCode")
    is_quota = e.get("name") == "APIProviderQuotaExhaustedError" or (sc in (403, 429) and bool(QUOTA_MSG.search(msg)))
    if not is_quota:
        return None
    if re.search(r"weekly|7-day", msg, re.I):
        return "BLOCKED_QUOTA_WEEKLY"
    if re.search(r"5-hour", msg, re.I):
        return "BLOCKED_QUOTA_5H"
    return "BLOCKED_QUOTA_UNKNOWN"


def assistant_text(stdout):
    texts = [j.get("content") for j in stream_events(stdout) if j.get("role") == "assistant"]
    return [t for t in texts if isinstance(t, str)]


def stdout_session_id(stdout):
    for j in stream_events(stdout):
        if j.get("type") == "session.resume_hint" and isinstance(j.get("session_id"), str):
            return j["session_id"]
    return None


MODEL_SHAPE = r"[A-Za-z0-9][A-Za-z0-9_./:-]{0,95}"


def _shaped(v, pattern):
    """kimi-supplied text kept as evidence only when it fits a closed shape; else a fixed marker (exfiltration sink)."""
    if v is None:
        return None
    return v if isinstance(v, str) and re.fullmatch(pattern, v) else UNRECOGNISED


STATUS_CODES = {401: "unauthorized", 403: "forbidden", 429: "too_many_requests"}


def k4_turn(budget, rc, stdout, events, session_dir_name):
    if budget is None:
        return V("BLIND", "call budget is not a non-negative integer")
    if budget < 1:
        return V("NOT_RUN_BUDGET_ZERO", "the model turn needs a call; budget 0")
    ended = [e for e in events if e.get("type") == "turn.ended"]
    if not wire_readable(events) or not ended:
        return V("BLIND", "no turn.ended record in the run's own session wire", rc=rc)
    end = ended[-1]
    usage = [e for e in events if e.get("type") == "usage.record"]
    ev = {"rc": rc_class(rc), "reason_field": _shaped(end.get("reason"), r"[a-z_]{1,32}"),
          "request_id": _shaped(end.get("requestId"), r"[A-Za-z0-9_-]{1,96}"),
          "reply_model": _shaped(_dict(end.get("replyModel")).get("model"), MODEL_SHAPE),
          "usage_model": _shaped(usage[-1].get("model"), MODEL_SHAPE) if usage else None}
    if end.get("reason") == "completed":
        said = [t.strip().strip(".") for t in assistant_text(stdout)]
        sid = stdout_session_id(stdout)
        if said != ["OK"]:
            return V("FAIL", "turn completed but the assistant did not answer exactly OK", answers=bucket(len(said)), **ev)
        if not (ev["request_id"] and ev["usage_model"] and sid and sid == session_dir_name):
            return V("PROVISIONAL", "assistant said OK but provider identity (requestId, usage model, matching session id) "
                     "is incomplete: not proven live", stdout_session_matches=sid == session_dir_name, **ev)
        return V("PASS", "", **ev)
    err = end.get("error")
    q = quota_verdict(err)
    e = _dict(err)
    sc = _dict(e.get("details")).get("statusCode")
    ev["error"] = {"code": _shaped(e.get("code"), r"[a-z_.]{1,64}"), "name": _shaped(e.get("name"), r"[A-Za-z]{1,64}"),
                   "status_code": (STATUS_CODES.get(sc, "other") if isinstance(sc, int) and not isinstance(sc, bool)
                                   else None)}
    if q:
        return V(q, "provider quota refusal recorded in the run's own wire", **ev)
    if ev["error"]["status_code"] == "unauthorized" or e.get("code") == "provider.auth_error":
        return V("BLOCKED_AUTH", "provider refused the credential (not a quota message)", **ev)
    return V("FAIL", f"turn ended with reason {ev['reason_field']!r} and no quota or auth classification", **ev)


def k5_quota(k4):
    v = k4["verdict"]
    if v.startswith("BLOCKED_QUOTA"):
        return V(v, "derived from K4's quota record; no extra call")
    if v == "NOT_RUN_BUDGET_ZERO":
        return V("NOT_RUN_BUDGET_ZERO", "derived from K4: no call made")
    if v == "NEEDS_OPERATOR":
        return V("NEEDS_OPERATOR", "derived from K4: the live turn is blocked pending an operator decision")
    if v == "BLIND":
        return V("BLIND", "derived from K4: K4 was not observable, so no quota state was observed")
    if v in ("PASS", "PROVISIONAL"):
        return V("SKIP", "quota_not_observed: K4's turn completed without a quota refusal")
    return V("SKIP", "quota_not_observed: K4 ended without a quota classification")


# ------------------------------------------------------------------ evidence schema walker (F-B)
# Checks whose evidence carries values kimi could choose (each is fed by a Run.kimi() capture; a CLI test pins this).
KIMI_CHECKS = ("K0", "K1", "K2", "K6", "K7", "K8")
# Checks fed by host-written state (config, directory names) or not run by this harness (K4/K5/K9 are
# NEEDS_OPERATOR). The CLI walks these too, so a host secret can no more reach evidence than a kimi value (F4-D).
HOST_CHECKS = ("K3", "K4", "K5", "K9", "K10")
_VERSIONS = tuple(VALIDATED_BINARIES.values()) + (UNRECOGNISED,)
UNSAFE_CLASSES = ("symlink", "not_a_regular_file", "not_a_directory_or_file", "oversized", "too_many_entries",
                  "unreadable")
_CLOSED = {
    "rc": RC_CLASSES, "status": ("OK", "FAIL", "SKIP"), "version": _VERSIONS, "expected": _VERSIONS,
    "agent_version": _VERSIONS, "snapshot_status": ("complete", "reduced", "dropped", "unknown"),
    "discovered_other_count": BUCKETS, "server_failed_count": BUCKETS, "jev_gate_hooks": BUCKETS, "wires": BUCKETS,
    "refused": UNSAFE_CLASSES + ("refused",), "unvalidated_verdict": VERDICTS, "iterations": VERDICTS,
    "discovered_known": ("kmcanary", "jev"), "resolution": RESOLUTION_CLASSES + (UNRECOGNISED,),
    "canary_resolution": RESOLUTION_CLASSES + (UNRECOGNISED,),
    "effective_region": tuple(REGION_HOST), "marker": tuple(REGION_HOST) + ("absent-or-invalid",),
    "source": K3_SOURCES, "base_url_host_class": BASE_URL_HOST_CLASSES, "source_derived": VERDICTS,
    "sibling_count": BUCKETS,
}
_CLOSED_LISTS = {"env_names": REGION_ENV}  # non-empty lists whose every item is in the set
_HEX64 = ("sha256", "sealed_sha256")
_BOOLS = ("canary_fired", "agent_name_present", "protocol_version_is_requested", "in_user_mcp_json",
          "in_config_mcp_servers", "probe_ok", "closed_set_violation")
_TEXT = ("reason", "unvalidated_reason", "source_derived_reason")


def evidence_violations(rec):
    """Paths (never values) in a verdict record that hold anything outside the closed evidence schema: any number,
    an unknown key, a string outside its field's closed set, a reason with a run of 3+ digits."""
    out = []

    def leaf(path, key, v):
        if key in _BOOLS:
            if not isinstance(v, bool):
                out.append(path)
        elif key in _HEX64:
            if not (isinstance(v, str) and re.fullmatch(r"[0-9a-f]{64}", v)):
                out.append(path)
        elif key in _TEXT:
            if not isinstance(v, str) or re.search(r"[0-9]{3,}", v):
                out.append(path)
        elif key in _CLOSED_LISTS:
            if not (isinstance(v, list) and v and all(isinstance(x, str) and x in _CLOSED_LISTS[key] for x in v)):
                out.append(path)
        elif key in _CLOSED:
            items = v if isinstance(v, list) and key in ("iterations", "discovered_known", "resolution",
                                                         "canary_resolution") else [v]
            if key == "canary_resolution" and v is None:
                return
            if not all(isinstance(x, str) and not isinstance(x, bool) and x in _CLOSED[key] for x in items):
                out.append(path)
        else:
            out.append(path)

    if not isinstance(rec, dict):
        return ["<record>"]
    for k, v in rec.items():
        if k == "verdict":
            if v not in VERDICTS:
                out.append(k)
        elif k == "evidence":
            if not isinstance(v, dict):
                out.append(k)
                continue
            for ek, ev in v.items():
                leaf(f"evidence.{ek}", ek, ev)
        else:
            leaf(k, k, v)
    return out
