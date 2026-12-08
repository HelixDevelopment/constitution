"""Kimi Code live matrix, structural re-scope (R1 of wt-kimi-matrix2).

Default run: ZERO model calls by construction. Every kimi invocation runs in collect.py's sandbox with
--unshare-net and a fixture home that holds no credential, so neither a wrong HOME, a stray budget nor a
forgotten override can reach the provider (two independent barriers: no network, no credential).

  python3 kimi_live_matrix.py [--evid-dir DIR] [--kimi-home DIR --bin PATH --evid-dir DIR-outside-docs/qa]
  python3 kimi_live_matrix.py --live --budget 1 --approval TOKEN_FILE --pin-sha SHA256 [--evid-dir DIR]
  python3 kimi_live_matrix.py relabel-k4 OLD_K4.json SESSION_ID      (offline; reads kimi's own wire, no call)

Live (K4 model turn) needs ALL of: --live, --budget >= 1, a token file whose text is approval_text(sha, budget)
(consumed on use), and --pin-sha equal to the binary's sha256. Only that path builds a networked plan, and only
for the single K4 turn, with a credential copy in a fixture that is removed afterwards.

Checks: K0 binary identity; K1 doctor; K2 provider list; K3 region (read-only config, marker, login state);
K4/K5 model turn and quota (budget 0 => NOT_RUN_BUDGET_ZERO); K6 hook engine and K7 MCP loading proven with
zero calls (SessionStart hook canary + MCP canary, the control needles); K8 ACP initialize; K9 credential
expiry (read-only, O_RDONLY, stat tripwire); K10 sibling kimi homes. Static checks and K6/K7 run 3 times on a
fresh snapshot each time; any disagreement is FAIL. If K0 is not PASS the run exits >= 2 and every other verdict
is conditional on oracle shapes that were never validated for that binary (the summary says so).
EXIT: 1 any FAIL > 2 any BLIND > 4 any BLOCKED_* > 0 all PASS > 5 otherwise; 3 refused (nothing ran).
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import tomllib

from . import collect as C
from . import oracles as O

N = 3
ACP_REQUEST = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize",
                          "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n"
PROMPT = "Reply with the single word OK"
CANARY_MCP_SCRIPT = '''import json, sys
for line in sys.stdin:
    try:
        m = json.loads(line)
    except ValueError:
        continue
    if not isinstance(m, dict) or "id" not in m:
        continue
    meth = m.get("method")
    if meth == "initialize":
        r = {"protocolVersion": (m.get("params") or {}).get("protocolVersion", "2025-06-18"),
             "capabilities": {"tools": {}}, "serverInfo": {"name": "kmcanary", "version": "0"}}
    elif meth == "tools/list":
        r = {"tools": [{"name": "kmcanary_tool", "description": "control needle", "inputSchema": {"type": "object"}}]}
    else:
        r = {}
    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": r}) + "\\n")
    sys.stdout.flush()
'''
SELF = pathlib.Path(__file__).resolve()


def approval_text(sha256, budget):
    return f"KIMI-MATRIX-LIVE-APPROVAL sha256={sha256} budget={budget}"


def sha_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def _nonneg_int(s):
    try:
        v = int(s)
    except ValueError:
        raise argparse.ArgumentTypeError("budget must be an integer")
    return v


def parse(argv):
    ap = argparse.ArgumentParser(prog="kimi_live_matrix.py")
    ap.add_argument("--evid-dir")
    ap.add_argument("--kimi-home")
    ap.add_argument("--bin")
    ap.add_argument("--budget", type=_nonneg_int, default=0)
    ap.add_argument("--live", action="store_true")
    ap.add_argument("--approval")
    ap.add_argument("--pin-sha")
    return ap.parse_args(argv)


def refuse(msg):
    print(f"REFUSED: {msg}", file=sys.stderr)
    return 3


def _inside(path, root):
    p, r = os.path.realpath(path), os.path.realpath(root)
    return p == r or p.startswith(r + os.sep)


def _read_text(p):
    try:
        return pathlib.Path(p).read_text()
    except OSError:
        return None


def _toml(p):
    t = _read_text(p)
    if t is None:
        return None
    try:
        return tomllib.loads(t)
    except tomllib.TOMLDecodeError:
        return None


def _json(p):
    t = _read_text(p)
    try:
        return json.loads(t) if t is not None else None
    except ValueError:
        return None


class Run:
    def __init__(self, a, runner, acct, scratch_base, live_base):
        self.a, self.runner, self.acct = a, runner, acct
        self.kh = pathlib.Path(a.kimi_home) if a.kimi_home else pathlib.Path(acct, ".kimi-code")
        self.bin = a.bin or str(pathlib.Path(acct, ".kimi-code", "bin", "kimi"))
        self.root = pathlib.Path(tempfile.mkdtemp(prefix="kmrun_", dir=scratch_base))
        self.live_base = live_base
        self.invocations = []  # (purpose, net)
        self.snapshot_info = None

    def fixture(self, tag, base=None):
        fh = pathlib.Path(tempfile.mkdtemp(prefix=f"fh_{tag}_", dir=base or self.root))
        os.chmod(fh, 0o700)
        info = C.snapshot_kimi_home(self.kh, fh / ".kimi-code")
        if self.snapshot_info is None:
            self.snapshot_info = info
        return fh

    def plan(self, fh, net=False):
        name = "run_" + pathlib.Path(fh).name.replace("-", "_").rsplit("_", 1)[-1]
        name = "".join(ch if ch.isalnum() or ch == "_" else "_" for ch in name)
        p = C.Plan(bin_path=self.bin, fixture_home=str(fh), account_home=self.acct, run_name=name, net=net)
        C.prepare_fixture(p)
        return p

    def kimi(self, p, args, purpose, stdin=None, timeout_s=60):
        self.invocations.append({"purpose": purpose, "network": "enabled" if p.net else "unshared"})
        return C.run(p, args, stdin=stdin, timeout_s=timeout_s, runner=self.runner)

    def cleanup(self):
        C.remove_tree(self.root, os.path.dirname(self.root))


def static_iteration(r, i):
    fh = r.fixture(f"s{i}")
    p = r.plan(fh)
    doc = r.kimi(p, ["doctor"], "K1/K7 doctor")
    prov = r.kimi(p, ["provider", "list"], "K2 provider list")
    acp = r.kimi(p, ["acp"], "K8 acp initialize", stdin=ACP_REQUEST, timeout_s=30)
    return {"K1": O.k1_doctor(doc.rc, doc.out), "K2": O.k2_providers(prov.rc, prov.out), "K8": O.k8_acp(acp.rc, acp.out)}, doc.out


def zero_call_iteration(r, i, doctor_out):
    fh = r.fixture(f"z{i}")
    p = r.plan(fh)
    home_view = r.acct
    (fh / ".kmcanary.py").write_text(CANARY_MCP_SCRIPT)
    C.add_canaries(fh / ".kimi-code", home_view, home_view + "/.kmcanary.py")
    started = int(time.time() * 1000) - 1000
    r.kimi(p, ["-p", PROMPT, "--output-format", "stream-json"], "K6/K7 zero-call probe (no network, no credential)", timeout_s=60)
    cfg = _toml(r.kh / "config.toml")
    user_mcp = _json(r.kh / "mcp.json")
    wires = O.own_wires(C.list_wires(fh / ".kimi-code"), p.run_name, started)
    events = O.wire_events(_read_text(fh / ".kimi-code" / wires[-1])) if len(wires) == 1 else []
    hook_log = _read_text(fh / C.CANARY_HOOK_LOG) or ""
    fired = "CANARY_SessionStart" in hook_log
    k6 = O.k6_hooks(cfg, O.wire_readable(events), fired)
    k7 = O.k7_mcp(cfg, doctor_out, user_mcp, events, C.CANARY_MCP)
    if len(wires) > 1:
        k6 = k7 = O.V("BLIND", "more than one own session wire for one probe: identity ambiguous", wires=len(wires))
    return {"K6": k6, "K7": k7}


def merge_iterations(runs):
    out = {}
    for k in runs[0]:
        vs = [x[k]["verdict"] for x in runs]
        rec = dict(runs[0][k], iterations=vs)
        if len(set(vs)) != 1:
            rec = dict(O.V("FAIL", "non-deterministic across iterations: " + "/".join(vs)), iterations=vs)
        out[k] = rec
    return out


def k3_check(r):
    cfg = _toml(r.kh / "config.toml")
    base = O.credential_basename(cfg) if cfg else None
    cred, sig = C.read_json_readonly(r.kh / "credentials" / base) if base else (None, None)
    if base is None:
        logged_in = None  # no oauth key configured: login state not derivable
    elif sig is None:
        logged_in = False  # credential file absent
    else:
        logged_in = True if isinstance(cred, dict) else None  # present but unparseable: unknown
    return O.k3_region(cfg, _read_text(r.kh / "region"), logged_in, list(os.environ))


def k9_check(kh, now):
    cfg = _toml(pathlib.Path(kh) / "config.toml")
    base = O.credential_basename(cfg) if cfg else None
    cred = C.read_json_readonly(pathlib.Path(kh) / "credentials" / base)[0] if base else None
    return O.k9_token(cred, now)


def tripwire(kh):
    out = {}
    for rel in ("config.toml", "region", "mcp.json"):
        p = pathlib.Path(kh) / rel
        out[rel] = C.stat_sig(p) if p.exists() else None
    cfg = _toml(pathlib.Path(kh) / "config.toml")
    base = O.credential_basename(cfg) if cfg else None
    p = pathlib.Path(kh) / "credentials" / base if base else None
    out["credential"] = C.stat_sig(p) if p and p.exists() else None
    return out


def live_k4(r, budget):
    """Armed path only. One networked call with a credential copy in a 0700 fixture removed afterwards."""
    fh = r.fixture("live", base=r.live_base)
    try:
        cfg = _toml(r.kh / "config.toml")
        base = O.credential_basename(cfg) if cfg else None
        src = r.kh / "credentials" / base if base else None
        if not src or not src.is_file():
            return O.V("BLIND", "no credential to arm the live turn with"), 0
        d = fh / ".kimi-code" / "credentials"
        d.mkdir(mode=0o700, parents=True)
        shutil.copyfile(src, d / base)
        os.chmod(d / base, 0o600)
        p = r.plan(fh, net=True)
        started = int(time.time() * 1000) - 1000
        cap = r.kimi(p, ["-p", PROMPT, "--output-format", "stream-json"], "K4 armed live model turn", timeout_s=120)
        wires = O.own_wires(C.list_wires(fh / ".kimi-code"), p.run_name, started)
        events = O.wire_events(_read_text(fh / ".kimi-code" / wires[0])) if len(wires) == 1 else []
        sess = pathlib.PurePosixPath(wires[0]).parts[2] if len(wires) == 1 else None
        made = sum(1 for e in events if e.get("type") == "usage.record")
        return O.k4_turn(budget, cap.rc, cap.out, events, sess), made
    finally:
        C.remove_tree(fh, r.live_base)


def write_evidence(evid, checks, summary):
    evid.mkdir(parents=True)
    for k, v in checks.items():
        p = evid / f"{k}.json"
        p.write_text(json.dumps(v, indent=2, sort_keys=True) + "\n")
        (evid / f"{k}.json.sha256").write_text(sha_file(p) + "\n")
    p = evid / "summary.json"
    p.write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n")
    (evid / "summary.json.sha256").write_text(sha_file(p) + "\n")
    return sha_file(p)


def harness_commit(repo_root):
    try:
        c = subprocess.run(["git", "-C", str(repo_root), "rev-parse", "--short", "HEAD"], capture_output=True, text=True, check=False).stdout.strip()
        if not c:
            return "UNKNOWN"
        dirty = subprocess.run(["git", "-C", str(repo_root), "status", "--porcelain", "--", str(SELF.parent)],
                               capture_output=True, text=True, check=False).stdout.strip()
        return c + ("-dirty" if dirty else "")
    except OSError:
        return "UNKNOWN"


def relabel_k4(old_path, sid, kh):
    old = _json(old_path) or {}
    cap = (old.get("evidence") or {}).get("captured", "") if isinstance(old.get("evidence"), dict) else ""
    files = sorted(pathlib.Path(kh).glob(f"sessions/*/{sid}/agents/main/wire.jsonl"))
    events = O.wire_events(_read_text(files[0])) if len(files) == 1 else []
    rescore = O.k4_turn(1, None, cap if isinstance(cap, str) else "", events, sid)
    return O.V("PROVISIONAL", "older K4 record relabelled from kimi's own wire (offline, no model call); not VERIFIED "
               "until K4 is re-run on the structural harness with operator approval",
               original_verdict=old.get("verdict"), offline_rescore=rescore["verdict"], offline_rescore_reason=rescore["reason"],
               wire_fields=rescore["evidence"], wires_found=len(files), source_sha256=sha_file(old_path),
               session_id=sid, model_calls_by_this_command=0)


def main(argv=None, runner=subprocess.run, acct=None, repo_root=None, scratch_base=None, live_base="/dev/shm"):
    argv = list(sys.argv[1:] if argv is None else argv)
    acct = acct or C.account_home()
    repo_root = pathlib.Path(repo_root or SELF.parents[3])
    if argv[:1] == ["relabel-k4"]:
        if len(argv) != 3:
            return refuse("usage: relabel-k4 OLD_K4.json SESSION_ID")
        print(json.dumps(relabel_k4(argv[1], argv[2], pathlib.Path(acct, ".kimi-code")), indent=2, sort_keys=True))
        return 0
    a = parse(argv)
    docs_qa = repo_root / "docs" / "qa"
    if (a.kimi_home or a.bin) and (not a.evid_dir or _inside(a.evid_dir, docs_qa)):
        return refuse("--kimi-home/--bin need --evid-dir outside docs/qa (doubles never write into docs/qa)")
    if a.budget < 0:
        return refuse("budget must be >= 0")
    if a.budget > 0 and not a.live:
        return refuse("a model-call budget needs --live (and an approval token and a pinned sha)")
    bin_path = a.bin or str(pathlib.Path(acct, ".kimi-code", "bin", "kimi"))
    try:
        bin_sha = sha_file(bin_path)
    except OSError:
        return refuse(f"kimi binary unreadable: {bin_path}")
    tok_path = None
    if a.live:
        if a.budget < 1 or not a.approval or not a.pin_sha:
            return refuse("--live needs --budget >= 1, --approval TOKEN_FILE and --pin-sha SHA256")
        if a.pin_sha != bin_sha:
            return refuse("--pin-sha does not match the binary's sha256")
        if (_read_text(a.approval) or "").strip() != approval_text(bin_sha, a.budget):
            return refuse("approval token text does not match approval_text(sha, budget)")
        tok_path = a.approval
    evid = pathlib.Path(a.evid_dir) if a.evid_dir else docs_qa / "kimi_live" / (
        datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "_structural")
    if evid.exists():
        return refuse(f"evidence dir already exists: {evid}")
    if tok_path:
        os.unlink(tok_path)  # one-shot: consumed once every arming condition held
    try:
        r = Run(a, runner, acct, scratch_base, live_base)
    except (OSError, ValueError) as e:
        return refuse(f"scratch setup failed: {type(e).__name__}")
    trip_before = tripwire(r.kh)
    now = time.time()
    attempted = made = 0
    try:
        probe_fh = r.fixture("probe")
        probe = C.sandbox_probe(r.plan(probe_fh), runner=runner)
        r.invocations.append({"purpose": "sandbox probe (/bin/sh, no kimi)", "network": "unshared"})
        ver = r.kimi(r.plan(probe_fh), ["--version"], "K0 version")
        checks = {"K0": O.binary_identity(bin_sha, ver.out)}
        if not probe["ok"]:
            for k in ("K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10"):
                checks[k] = O.V("BLIND", "sandbox probe failed: isolation not proven, nothing else was run", probe=probe)
        else:
            stat_runs, docs = zip(*(static_iteration(r, i) for i in range(N)))
            checks.update(merge_iterations(list(stat_runs)))
            checks.update(merge_iterations([zero_call_iteration(r, i, docs[i]) for i in range(N)]))
            checks["K3"] = k3_check(r)
            checks["K9"] = k9_check(r.kh, now)
            sib = [(d.name, k9_check(d, now)) for d in sorted(r.kh.parent.glob(r.kh.name + "-*")) if d.is_dir()]
            checks["K10"] = O.k10_accounts(sib)
            if a.live:
                attempted = 1
                checks["K4"], made = live_k4(r, a.budget)
            else:
                checks["K4"] = O.k4_turn(a.budget, None, "", [], None)
            checks["K5"] = O.k5_quota(checks["K4"])
    finally:
        r.cleanup()
    trip_after = tripwire(r.kh)
    order = sorted(checks, key=lambda k: int(k[1:]))
    checks = {k: checks[k] for k in order}
    summary = {
        "captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "harness_sha256": sha_file(SELF), "oracles_sha256": sha_file(SELF.parent / "oracles.py"),
        "collect_sha256": sha_file(SELF.parent / "collect.py"), "harness_commit": harness_commit(repo_root),
        "target": "override" if (a.kimi_home or a.bin) else "account kimi home",
        "kimi_bin_sha256": bin_sha, "kimi_version": (ver.out or "").strip(),
        "binary_identity_conditional": checks["K0"]["verdict"] != "PASS",
        "sandbox_probe": probe, "invocations": r.invocations,
        "network": "unshared for every kimi invocation" if not a.live else "unshared except the single armed K4 turn",
        "credentials_in_sandbox": "never" if not a.live else "only the armed K4 fixture (removed)",
        "model_calls_attempted": attempted, "model_calls_made": made,
        "budget": a.budget, "n_iter": N, "snapshot": r.snapshot_info,
        "ambient_env_names_relevant": sorted(n for n in os.environ if n.startswith(("KIMI", "NODE_", "HTTP", "HTTPS", "ALL_PROXY", "NO_PROXY", "SSL_", "REQUESTS_"))),
        "real_state_tripwire": {"credential_unchanged": trip_before["credential"] == trip_after["credential"],
                                "config_unchanged": trip_before["config.toml"] == trip_after["config.toml"],
                                "all_unchanged": trip_before == trip_after},
        "checks": checks,
    }
    if not summary["real_state_tripwire"]["all_unchanged"]:
        checks["TRIP"] = O.V("FAIL", "real kimi home files changed during the run (stat signature)")
    dg = write_evidence(evid, checks, summary)
    for k, v in checks.items():
        print(f"  {k:4s} {v['verdict']:22s} {v['reason'][:100]}")
    print(f"  evidence: {evid}\n  sha256  : {dg}")
    return O.exit_code(v["verdict"] for v in checks.values())


if __name__ == "__main__":
    sys.exit(main())
