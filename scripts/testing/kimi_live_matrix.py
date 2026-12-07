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
GROUND TRUTH (kimi 2.9.0, read with `strings` on the binary; every kimi-facing oracle cites its source):
  K1 doctor text "OK config.toml" / "Unknown top-level key(s) ignored by the v2 engine: <comma list>" (doctor output, captured).
  K3 resolveKimiRegionFromParts: env KIMI_CODE_OAUTH_HOST|KIMI_OAUTH_HOST (full URL, trim + strip trailing '/'; unrecognised =>
     mainland-cn) > configured oauth_host (recognised) > configuredOAuthKey=="oauth/kimi-code" => mainland-cn > region marker
     (mainland-cn|global) > default mainland-cn. The JWT region claim is NEVER consulted.
  K4 failure shapes (`kimi -p`): runV2Print throws a plain Error "<code>: <message>", so stderr is
     "error: failed to run prompt: provider.api_error: <msg>" + "See log: ..." (NO `message:` line; that form is only for a
     KimiError); rc 1, nothing structured on stdout, no resume hint. The structured record is wire.jsonl turn.ended
     {reason:"failed", error:{code,name,retryable,message,details.statusCode}} (real host records: APIProviderQuotaExhaustedError/429
     and provider.auth_error/403 "You've reached your 5-hour usage limit"). The wire is taken only from sessions/wd_<scratch cwd name>_*.
  K7 resolveMcpJsonPaths: <KIMI_CODE_HOME>/mcp.json, <git work tree of cwd, else cwd>/.mcp.json, <cwd>/.kimi-code/mcp.json.
  K8 ACP initialize result {protocolVersion, agentCapabilities, agentInfo{name,version}} (captured).
  K9 credentials/*.json {access_token, refresh_token (both JWTs with exp), expires_at(s)}.
  python3 kimi_live_matrix.py --provisional-k4 OLD_K4.json SESSION_ID   relabel an old K4 record PROVISIONAL from kimi's
                                                    own wire.jsonl (offline, NO model call)
EXIT (precedence, highest first): 1 any FAIL > 2 any BLIND > 4 any BLOCKED_QUOTA > 0 every check PASS > 5 only PASS/PROVISIONAL/SKIP;
     3 refused (any override, including every KIMI_* variable and HOME, without KM_EVID_DIR)
"""
from __future__ import annotations
import base64, datetime, hashlib, json, os, pathlib, pwd, re, subprocess, sys, tempfile, time

HOME = pathlib.Path.home()
ROOT = pathlib.Path(__file__).resolve().parents[2]
SELF = pathlib.Path(__file__).resolve()
BIN = os.environ.get("KM_KIMI_BIN", str(HOME / ".kimi-code/bin/kimi"))
KH = pathlib.Path(os.environ.get("KM_KIMI_HOME", str(HOME / ".kimi-code")))
PIAUTH = pathlib.Path(os.environ.get("KM_PI_AUTH", str(HOME / ".pi/agent/auth.json")))
PROJ = pathlib.Path(os.environ.get("KM_PROJECT_ROOT", str(ROOT)))
KM_OVERRIDE_NAMES = ("KM_KIMI_BIN", "KM_KIMI_HOME", "KM_PI_AUTH", "KM_PROJECT_ROOT")
# CLASS (R3-I2): every input that changes WHICH endpoint/model/home/session kimi talks to or reads. kimi 2.9.0 reads
# KIMI_CODE_BASE_URL, KIMI_CODE_OAUTH_HOST, KIMI_OAUTH_HOST, KIMI_CODE_REGION_MARKER, KIMI_CODE_HOME, KIMI_MODEL_NAME,
# KIMI_MODEL_API_KEY, KIMI_MODEL_BASE_URL, KIMI_MODEL_PROVIDER_TYPE, KIMI_PLUGIN_ROOT, KIMI_DISABLE_OAUTH_LOCK, ...
# (strings on the binary: 192 distinct KIMI_* tokens). The harness therefore treats EVERY KIMI_* variable as an override.
KIMI_ENV_ALLOWED = ("KIMI_CODE_NO_AUTO_UPDATE",)  # set by the harness itself


def account_home():
    try:
        return pwd.getpwuid(os.getuid()).pw_dir
    except KeyError:
        return None


def compute_overrides(environ, acct_home):
    """Names (never values) of every input that can change what answers or which session/home is read."""
    ov = [k for k in KM_OVERRIDE_NAMES if k in environ]
    ov += sorted(k for k in environ if k.startswith("KIMI_") and k not in KIMI_ENV_ALLOWED)
    h = environ.get("HOME")
    if h is not None and (acct_home is None or os.path.normpath(h) != os.path.normpath(acct_home)):
        ov.append("HOME")
    return ov


def refused(overrides, evid_env):
    """An override without an explicit KM_EVID_DIR is refused: doubles can never write into docs/qa."""
    return bool(overrides) and not evid_env


OVERRIDES = compute_overrides(os.environ, account_home())
NETWORK_ENV = sorted(k for k in os.environ if k.upper() in ("HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "SSL_CERT_FILE", "NODE_EXTRA_CA_CERTS", "NODE_TLS_REJECT_UNAUTHORIZED"))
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
        c = json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))
        return c if isinstance(c, dict) else {}
    except (IndexError, ValueError, AttributeError):
        return {}


def cred_files(home):
    """[(credential dict, path)] for every readable credential JSON object under <home>/credentials."""
    d = pathlib.Path(home) / "credentials"
    out = []
    for f in sorted(d.glob("*.json")) if d.is_dir() else []:
        try:
            c = json.loads(f.read_text())
        except (OSError, ValueError):
            continue
        if isinstance(c, dict):
            out.append((c, f))
    return out


def own_cred(home):
    """(credential dict, path) of the first readable credential, else (None, None). K9 refuses to pick among several."""
    fs = cred_files(home)
    return fs[0] if fs else (None, None)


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
OAUTH_REGION = {"https://auth.kimi.ai": "global", "https://auth.kimi.com": "mainland-cn"}  # KIMI_REGION_PROFILES[*].oauthHost


def toml_sections(cfg):
    """{header: [non-comment lines]} (comment lines dropped so a commented-out entry never counts)."""
    secs, cur = {}, None
    for line in cfg.splitlines():
        st = line.strip()
        if st.startswith("#") or not st:
            continue
        if st.startswith("["):
            cur = st
            secs.setdefault(cur, [])
        elif cur is not None:
            secs[cur].append(st)
    return secs


def kv(lines, key):
    for l in lines:
        m = re.match(rf'{key}\s*=\s*"([^"]*)"', l)
        if m:
            return m.group(1)
    return None


def region_for_oauth_host(v):
    return OAUTH_REGION.get(v.strip().rstrip("/"))  # normalizeHost: trim + strip trailing slashes; exact full-URL compare


def k3():
    cfg, reg = read(KH / "config.toml"), (read(KH / "region") or "").strip()
    if cfg is None:
        return V("BLIND", "config.toml unreadable")
    secs = toml_sections(cfg)
    prov = secs.get('[providers."managed:kimi-code"]')
    if prov is None:  # control needle
        return V("BLIND", "provider section needle absent")
    base = kv(prov, "base_url")
    m = re.match(r"https?://([^/]+)", base or "")
    if not m:
        return V("BLIND", "no base_url in the managed provider section")
    oauth = secs.get('[providers."managed:kimi-code".oauth]', [])
    cfg_host, cfg_key = kv(oauth, "oauth_host"), kv(oauth, "key")
    a = os.environ.get("KIMI_CODE_OAUTH_HOST")
    env_host = a if a is not None else os.environ.get("KIMI_OAUTH_HOST")  # kimi: A ?? B, used only when length > 0
    marker = reg if reg in REGION_HOST else None
    if os.environ.get("KIMI_CODE_REGION_MARKER") == "off":  # readMarker: KIMI_CODE_REGION_MARKER !== "off"
        marker = None
    if own_cred(KH)[0] is None:  # logged out: decideKimiRegion = valid marker, else region.json cache / local signals (not modelled)
        if not marker:
            return V("BLIND", "logged out with no valid region marker: kimi uses the region.json cache / local signals (not modelled)")
        env_host, cfg_host, cfg_key = None, None, None
    if env_host:
        eff, src = region_for_oauth_host(env_host) or "mainland-cn", "env"
    elif cfg_host and region_for_oauth_host(cfg_host):
        eff, src = region_for_oauth_host(cfg_host), "configured oauth_host"
    elif cfg_key == "oauth/kimi-code":
        eff, src = "mainland-cn", "configured oauth key oauth/kimi-code"
    elif marker:
        eff, src = marker, "region marker file"
    else:
        eff, src = "mainland-cn", "default"
    host, want = m.group(1), REGION_HOST[eff]
    ok = host == want or host.endswith("." + want)
    ev = {"effective_region": eff, "source": src, "base_url_host": host}
    if marker and marker != eff:
        ev["warn_stale_region_marker"] = (f"marker file says {marker} but kimi resolves {eff} via {src}; kimi falls back to the marker "
                                          "whenever no recognised oauth_host/key applies (e.g. logged out)")
    return V("PASS" if ok else "FAIL", "" if ok else f"effective region {eff} (via {src}) expects *.{want} but base_url host={host}", **ev)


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
    gated = [b for b in blocks if re.search(r"^\s*command\s*=.*jev-gate", b, re.M)]
    if not gated:
        return V("FAIL", "no [[hooks]] block whose command runs jev-gate", hook_blocks=len(blocks))
    return V("PROVISIONAL", "hook registered in config only; execution (a hook log entry) is UNPROVEN and needs a model call (needs_operator_approval)",
             hook_blocks=len(blocks), gated_blocks=len(gated))


def has_jev(obj):
    if isinstance(obj, dict):
        return isinstance(obj.get("mcpServers"), dict) and "jev" in obj["mcpServers"]  # kimi parseMcpJsonServers: mcpServers only
    return False


def k7(doctor):
    rc, dout, _ = doctor
    cfg = read(KH / "config.toml")
    if cfg is None or "OK config.toml" not in dout:  # needle: doctor parsed the config
        return V("BLIND", "config/doctor needle absent")
    found = []
    for p, loaded in ((KH / "mcp.json", True), (PROJ / ".mcp.json", False), (PROJ / ".kimi-code" / "mcp.json", False)):
        t = read(p)
        try:
            if t and has_jev(json.loads(t)):
                found.append({"file": p.name if p.parent == KH else str(p.relative_to(PROJ)) if PROJ in p.parents else p.name,
                              "loaded_from_harness_scratch_cwd": loaded})
        except ValueError:
            pass
    if found:
        any_loaded = any(f["loaded_from_harness_scratch_cwd"] for f in found)
        return V("PROVISIONAL", ("jev registered in a location kimi loads from the harness's scratch cwd" if any_loaded else
                                 "jev registered only in project-level mcp.json, which kimi loads only when run inside that project; NOT loaded from the harness's scratch cwd")
                 + "; MCP call not exercised (needs a model call)", locations=found)
    ign = re.search(r"ignored by the v2 engine:\s*([^\n]+)", dout)
    ignored_keys = [k.strip(" .") for k in re.split(r"[,\s]+", ign.group(1))] if ign else []
    in_cfg = '[mcp_servers.jev]' in toml_sections(cfg)
    if in_cfg and "mcp_servers" in ignored_keys:
        return V("FAIL", "jev MCP registered under mcp_servers, which kimi doctor reports as IGNORED by the v2 engine; not in any mcp.json location",
                 registered_in="config.toml mcp_servers", ignored_by_engine=True)
    if in_cfg:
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
        r = j.get("result") if isinstance(j, dict) else None
        ai = r.get("agentInfo") if isinstance(r, dict) else None
        if isinstance(r, dict) and j.get("id") == 1 and "error" not in j and "protocolVersion" in r and isinstance(ai, dict) and isinstance(ai.get("name"), str):
            return V("PASS", "", protocolVersion=r.get("protocolVersion"), agent=r["agentInfo"])
    return V("FAIL" if rc != -1 else "BLIND", "no valid initialize result (error reply, or no protocolVersion/agentInfo.name)", out=out[:300])


def k9():
    files = cred_files(KH)
    if not files:
        return V("BLIND", "Kimi Code's own credential unreadable")
    if len(files) > 1:
        return V("BLIND", f"{len(files)} credential files under credentials/: which one kimi uses is not modelled", files=[f.name for _, f in files])
    cred, path = files[0]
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
    now = time.time()
    rexp = jwt_claims(cred.get("refresh_token", "")).get("exp")
    ev = dict(info, access_expires_utc=iso(exp), access_expired=exp < now, refresh_token_present=bool(cred.get("refresh_token")),
              refresh_exp_utc=iso(rexp) if isinstance(rexp, (int, float)) else "UNREADABLE",
              credential_file_mtime_utc=iso(path.stat().st_mtime), refresh_server_side_revocation="UNKNOWN without a network call")
    if not cred.get("refresh_token"):
        return V("PASS" if exp >= now else "FAIL", "" if exp >= now else "access token expired and no refresh token", **ev)
    if not isinstance(rexp, (int, float)):
        return V("BLIND", "refresh token is not a readable JWT with exp", **ev)
    if rexp < now:
        return V("FAIL", "refresh token exp is in the past: credential is dead (re-login needed)", **ev)
    if exp >= now:
        return V("PASS", "access token unexpired and refresh token unexpired by exp (revocation unknown)", **ev)
    return V("PROVISIONAL", "access token expired; refresh token unexpired by exp, but a refresh was not exercised (needs a network call)", **ev)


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
        rexp = jwt_claims(c.get("refresh_token", "")).get("exp")
        rtxt = f"refresh exp {iso(rexp)} (server-side revocation unknown)" if isinstance(rexp, (int, float)) else "refresh exp unreadable"
        if uid and cl.get("user_id") == uid:
            notes.append(f"{s.name}: same user_id as main (not a second subscription)")
        else:
            notes.append(f"{s.name}: credential for a different user_id than main; access token expired/expires {exp}; {rtxt}")
    return V("SKIP", "second-account rerun is operator-scheduled; " + "; ".join(notes), siblings=[s.name for s in sibs])


def json_lines(out):
    """(list of dict events, saw_non_dict_json)"""
    ev, odd = [], False
    for line in out.splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if isinstance(j, dict):
            ev.append(j)
        else:
            odd = True
    return ev, odd


def assistant_said_ok(out):
    return any(j.get("role") == "assistant" and str(j.get("content", "")).strip().strip(".") == "OK" for j in json_lines(out)[0])


def wires():
    """Only wires of sessions whose work-dir slug is OUR scratch cwd (wd_<cwd basename>_<hash>): a concurrent desktop-app
    (wm_*) or other session in the same home can never be taken for the call the harness started."""
    return set(KH.glob(f"sessions/wd_{SCRATCH.name}_*/*/agents/main/wire.jsonl"))


def wire_fields(f):
    w = {}
    for line in (read(f) or "").splitlines():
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
                              "status_code": det.get("statusCode"), "message": redact(str(e.get("message", "")))[:160]}
    return w


QUOTA_MSG = re.compile(r"usage limit|quota", re.I)


def wire_quota(w):
    e = w.get("error")
    if not e:
        return None
    if e.get("name") == "APIProviderQuotaExhaustedError":
        return e["name"]
    if e.get("retryable") is False and (e.get("status_code") == 429 or (e.get("status_code") == 403 and QUOTA_MSG.search(e.get("message", "")))):
        return f"{e.get('name')}/{e.get('status_code')}"
    return None


def stderr_quota(err):
    """Real `kimi -p` turn failure (runV2Print throws a plain Error "<code>: <message>"; formatStartupError prints it):
    `error: failed to run prompt: provider.(api|auth)_error: <message>` then `See log: ...`. Anchored; no `message:` form."""
    m = re.search(r"^error: failed to run prompt: provider\.(?:api|auth)_error: (.+)$", err, re.M)
    return "stderr:provider_error" if m and QUOTA_MSG.search(m.group(1)) else None


def endpoint():
    secs = toml_sections(read(KH / "config.toml") or "")
    return kv(secs.get('[providers."managed:kimi-code"]', []), "base_url") or "UNKNOWN"


def in_git_worktree(d):
    return subprocess.run(["git", "-C", str(d), "rev-parse", "--is-inside-work-tree"], capture_output=True, check=False).returncode == 0


def k4(budget):
    if budget is None:
        return V("BLIND", "KM_CALL_BUDGET is not an integer")
    if budget < 1:
        return V("SKIP", "call_budget_zero")
    if in_git_worktree(SCRATCH):
        return V("BLIND", "scratch cwd is inside a git work tree: kimi would load repo context")
    before = wires()
    rc, out, err = sh([BIN, "-p", "Reply with the single word OK", "--output-format", "stream-json"], timeout=240)
    new = sorted(wires() - before)
    if len(new) > 1:
        return V("BLIND", f"{len(new)} new sessions for the harness's scratch cwd: which one answered is ambiguous", rc=rc, calls=1)
    wire = wire_fields(new[0]) if new else {}
    _, odd = json_lines(out)
    ev = {"rc": rc, "calls": 1, "captured": (out + err)[:800], "new_sessions": len(new), "endpoint": endpoint(),
          "session_id": new[0].parent.parent.parent.name if new else None, "wire_path": str(new[0]).replace(str(HOME), "~") if new else None,
          "kimi_bin": BIN.replace(str(HOME), "~"), "kimi_bin_sha256": sha_file(BIN), "wire": wire,
          "determinism": "single call under budget; N=1 for model path"}
    if rc == 0 and assistant_said_ok(out):  # success is decided FIRST; stderr noise cannot turn it into a quota block
        if wire.get("model") and wire.get("request_id"):
            return V("PASS", "", **ev)
        return V("PROVISIONAL", "assistant answered OK but provider identity (model id/request id from wire.jsonl) is absent: not proven live (§11.4.289(D)(iv))", **ev)
    q = wire_quota(wire) or stderr_quota(err)
    if q:
        return V("BLOCKED_QUOTA", "provider quota refusal captured from kimi's own failure record (wire.jsonl turn.ended.error / stderr), no assistant answer", error_type=q, **ev)
    if rc == -1 or odd:
        return V("BLIND", "kimi not runnable or stdout has an unexpected (non-object) JSON shape", **ev)
    return V("FAIL", "no assistant OK and no recognised quota failure record", **ev)


def k5(k4v):
    if k4v["verdict"] == "BLOCKED_QUOTA":
        return V("BLOCKED_QUOTA", "derived from K4's captured quota failure; no extra call", error_type=k4v["evidence"].get("error_type"))
    return V("SKIP", "call_budget_1_per_run")


def guarded(fn, *a):
    """A check that raises is BLIND with evidence (never an uncaught exit-1 with nothing written)."""
    try:
        return fn(*a)
    except Exception as e:  # noqa: BLE001 - deliberate: any malformed input must end as BLIND, not a crash
        return V("BLIND", f"check crashed on unexpected input: {type(e).__name__}")


def collect_static():
    doc = sh([BIN, "doctor"])
    g = guarded
    return {"K1": g(k1, doc), "K2": g(k2), "K3": g(k3), "K6": g(k6), "K7": g(k7, doc), "K8": g(k8), "K9": g(k9), "K10": g(k10)}


def provisional_k4(old_path, sid):
    old = json.loads(pathlib.Path(old_path).read_text())
    cap = (old.get("evidence") or {}).get("captured", "")
    f = next(iter(KH.glob(f"sessions/*/{sid}/agents/main/wire.jsonl")), None)
    return V("PROVISIONAL", "committed K4 PASS was produced by an earlier, looser harness with no producer identity; corroborated offline from kimi's own wire.jsonl; not VERIFIED until K4 is re-run with the fixed harness",
             original_verdict=old.get("verdict"), offline_rescore_assistant_ok=assistant_said_ok(cap),
             source={"git": "1ab7bb65:docs/qa/kimi_live/20261207T192306Z/K4.json", "sha256": sha_file(old_path)},
             wire=wire_fields(f) if f else {}, session_id=sid, model_calls_by_this_command=0,
             unintended_model_calls_earlier_in_round_3=("3 real `kimi -p` calls (model kimi-for-coding-highspeed) were made by the author's "
                                                         "mutation run, NOT by this command; see INCIDENT_R3C1.json"),
             kimi_bin_sha256_at_relabel_time=sha_file(BIN), harness_sha256=sha_file(SELF),
             verification_job="OWED: re-run K4 with the fixed harness (1 call, operator approval); tracked item: none found (no id invented)")


def main():
    global SCRATCH
    if len(sys.argv) >= 4 and sys.argv[1] == "--provisional-k4":
        print(json.dumps(provisional_k4(sys.argv[2], sys.argv[3]), indent=2, sort_keys=True))
        return 0
    evid_env = os.environ.get("KM_EVID_DIR")
    if refused(OVERRIDES, evid_env):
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
        checks["K4"] = guarded(k4, budget)
        checks["K5"] = k5(checks["K4"])
    order = sorted(checks, key=lambda x: int(x[1:]))
    for k in order:
        p = evid / f"{k}.json"
        p.write_text(json.dumps(checks[k], indent=2, sort_keys=True) + "\n")
        (evid / f"{k}.json.sha256").write_text(sha_file(p) + "\n")
    try:
        commit = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], capture_output=True, text=True, check=False).stdout.strip() or "UNKNOWN"
        if commit != "UNKNOWN" and subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain", "--", str(SELF)], capture_output=True, text=True, check=False).stdout.strip():
            commit += "-dirty"
    except OSError:
        commit = "UNKNOWN"
    summ = {"captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(), "harness_sha256": sha_file(SELF), "harness_commit": commit,
            "kimi_bin": BIN.replace(str(HOME), "~"), "kimi_bin_sha256": sha_file(BIN), "kimi_version": ver.strip(), "overrides": OVERRIDES, "network_env_present": NETWORK_ENV,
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
    for k in order:
        for w in (checks[k]["evidence"].get("warn_stale_region_marker"),):
            if w:
                print(f"  WARN {k}: {w}")
    vs = {c["verdict"] for c in checks.values()}
    return 1 if "FAIL" in vs else 2 if "BLIND" in vs else 4 if "BLOCKED_QUOTA" in vs else 0 if vs == {"PASS"} else 5


if __name__ == "__main__":
    sys.exit(main())
