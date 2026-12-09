"""Kimi Code live matrix, structural re-scope R2 (wt-kimi-matrix2).

Structural round 3. Threat boundary: the kimi binary is UNTRUSTED code. There is NO live mode. Every kimi
invocation runs in collect.py's sandbox (network unshared, minimal read-only root, side channels closed, a fixture
home holding no credential, the binary passed as a SEALED memfd copy re-hashed before every use), and ONLY after
the control-needled sandbox probe passed: Run.kimi() raises otherwise, so a failed probe runs no kimi at all, not
even --version (R2-03). Every host-side read of a file the sandbox wrote goes through collect.read_beneath /
walk_wires (no symlink followed, R2-01); a refused path makes the check BLIND. kimi-supplied text reaches the
evidence only as closed-vocabulary values or counts. The harness never opens a file under any kimi home's
credentials/ directory: login state and the tripwire use stat() only.

  python3 kimi_live_matrix.py [--evid-dir DIR] [--kimi-home DIR --bin PATH --evid-dir DIR-outside-docs/qa]
  python3 kimi_live_matrix.py relabel-k4 --kimi-home DIR OLD_K4.json SESSION_ID   (offline; kimi's own wire)

--live, --budget > 0, --approval and --pin-sha are REFUSED (blocked by design, finding F2/F14): a real model turn
needs the real login inside the sandbox, and kimi may refresh (rewrite) that credential. Whether and how that may
ever happen is an operator decision; K4, K5 (quota) and K9 (credential expiry) are recorded NEEDS_OPERATOR.

Checks: K0 binary identity; K1 doctor; K2 provider list; K3 region (PROVISIONAL: precedence read from source);
K6 hook engine and K7 MCP loading proven with zero calls (SessionStart hook canary + MCP canary, control needles);
K8 ACP initialize; K10 sibling kimi homes (counted, never named). K7 FAILs only for host config it can decide (the
dead [mcp_servers] key, or a server registered nowhere kimi loads); a server in mcp.json that kimi did not list is
BLIND, its in-sandbox token resolution recorded only as the reason (F4-A). A PASS is only claimable for a kimi version the check's
shapes were captured from (oracles.SHAPES_VALIDATED), else PROVISIONAL. Static checks and K6/K7 run 3 times on a
fresh snapshot each time; any disagreement is FAIL. A failed sandbox probe makes everything BLIND.
EXIT: 1 any FAIL > 2 any BLIND > 4 any BLOCKED_* > 0 all PASS > 5 otherwise; 3 refused (nothing ran).
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import pathlib
import re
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
LIVE_BLOCKED = ("live model turns are blocked by design: running kimi against the real provider needs the real login "
                "inside the sandbox, and kimi may refresh (rewrite) that credential. An operator decision is required "
                "(see docs/qa/kimi_live/STRUCTURAL_R2.md, 'Operator decision owed'); no approval token or flag can "
                "substitute for it")


class IsolationNotProven(RuntimeError):
    """kimi was about to run without a passed sandbox probe."""


def sha_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def _int(s):
    try:
        return int(s)
    except ValueError:
        raise argparse.ArgumentTypeError("budget must be an integer")


def parse(argv):
    ap = argparse.ArgumentParser(prog="kimi_live_matrix.py")
    ap.add_argument("--evid-dir")
    ap.add_argument("--kimi-home")
    ap.add_argument("--bin")
    ap.add_argument("--budget", type=_int, default=0)
    ap.add_argument("--live", action="store_true", help="refused: blocked by design")
    ap.add_argument("--approval", help="refused: blocked by design")
    ap.add_argument("--pin-sha", help="refused: blocked by design")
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
    def __init__(self, a, runner, acct, scratch_base):
        self.a, self.runner, self.acct = a, runner, acct
        self.kh = pathlib.Path(a.kimi_home) if a.kimi_home else pathlib.Path(acct, ".kimi-code")
        self.bin = a.bin or str(pathlib.Path(acct, ".kimi-code", "bin", "kimi"))
        self.source_sha = C.sha_path_nofollow(self.bin)  # R2-11: hashed the way the seal reads it (O_NOFOLLOW)
        self.sealed = C.seal_binary(self.bin)  # F1: every invocation runs THESE bytes, never the path
        try:
            self.root = pathlib.Path(tempfile.mkdtemp(prefix="kmrun_", dir=scratch_base))
        except BaseException:
            os.close(self.sealed.fd)
            raise
        self.invocations = []
        self.snapshot_info = None
        self.infos = {}
        self.isolation_proven = False
        self.tainted = set()  # fixtures kimi has run in: never prepared or written by the host again

    def fixture(self, tag):
        fh = pathlib.Path(tempfile.mkdtemp(prefix=f"fh_{tag}_", dir=self.root))
        os.chmod(fh, 0o700)
        info = C.snapshot_kimi_home(self.kh, fh / ".kimi-code")
        self.infos[str(fh)] = info
        if self.snapshot_info is None:
            self.snapshot_info = {k: v for k, v in info.items() if k != "mcp_doc"}
        return fh

    def plan(self, fh):
        if str(fh) in self.tainted:
            raise IsolationNotProven("refusing to prepare a fixture kimi has already run in")
        name = "run_" + pathlib.Path(fh).name.replace("-", "_").rsplit("_", 1)[-1]
        name = "".join(ch if ch.isalnum() or ch == "_" else "_" for ch in name)
        p = C.Plan(binary=self.sealed, fixture_home=str(fh), account_home=self.acct, run_name=name)
        C.prepare_fixture(p)
        return p

    def kimi(self, p, args, purpose, stdin=None, timeout_s=60):
        if not self.isolation_proven:
            raise IsolationNotProven(f"kimi not run ({purpose}): the sandbox probe has not passed")
        self.tainted.add(p.fixture_home)
        self.invocations.append({"purpose": purpose, "network": "unshared"})
        return C.run(p, args, stdin=stdin, timeout_s=timeout_s, runner=self.runner)

    def cleanup(self):
        try:
            C.remove_tree(self.root, os.path.dirname(self.root))
        finally:
            os.close(self.sealed.fd)


def static_iteration(r, i, version):
    fh = r.fixture(f"s{i}")
    p = r.plan(fh)
    doc = r.kimi(p, ["doctor"], "K1/K7 doctor")
    prov = r.kimi(p, ["provider", "list"], "K2 provider list")
    acp = r.kimi(p, ["acp"], "K8 acp initialize", stdin=ACP_REQUEST, timeout_s=30)
    cfg_present = r.infos[str(fh)]["config_present"]
    raw = {"K1": O.k1_doctor(doc.rc, doc.out), "K2": O.k2_providers(prov.rc, prov.out),
           "K8": O.k8_acp(acp.rc, acp.out, config_present=cfg_present)}
    return {k: O.shape_gate(k, v, version) for k, v in raw.items()}, doc.out


UNSAFE_CLASSES = O.UNSAFE_CLASSES  # one closed set, owned by the oracles' evidence schema (F-D)


def unsafe_class(e):
    c = str(e).split(":", 1)[0]
    return c if c in UNSAFE_CLASSES else "refused"


def close_evidence(checks):
    """F-B / F4-D: a check whose record holds anything outside the closed evidence schema is not reported as
    measured: it becomes BLIND, carrying no value of the offending record. Every check K0..K10 is walked: the
    kimi-fed ones (O.KIMI_CHECKS) and the host-derived or not-run ones (O.HOST_CHECKS)."""
    out = dict(checks)
    for k in O.KIMI_CHECKS + O.HOST_CHECKS:
        if k in out and O.evidence_violations(out[k]):
            out[k] = O.V("BLIND", "the check's evidence held a value outside the closed schema: not reported",
                         closed_set_violation=True)
    return out


def server_tokens(info, server="jev"):
    spec = O._dict(O._dict(info.get("mcp_doc")).get("mcpServers")).get(server)
    if not isinstance(spec, dict) or not isinstance(spec.get("command"), str):
        return []
    return [spec["command"]] + [x for x in spec.get("args", []) if isinstance(x, str)]


def zero_call_iteration(r, i, doctor_out, version):
    fh = r.fixture(f"z{i}")
    p = r.plan(fh)
    home_view = r.acct
    (fh / ".kmcanary.py").write_text(CANARY_MCP_SCRIPT)
    C.add_canaries(fh / ".kimi-code", home_view, home_view + "/.kmcanary.py")
    info = r.infos[str(fh)]
    canary_res = C.resolve_in_sandbox(p, ["/usr/bin/python3", "-I", home_view + "/.kmcanary.py"], runner=r.runner)
    tokens = server_tokens(info)
    jev_res = C.resolve_in_sandbox(p, tokens, runner=r.runner) if tokens else None
    started = int(time.time() * 1000) - 1000
    r.kimi(p, ["-p", PROMPT, "--output-format", "stream-json"], "K6/K7 zero-call probe (no network, no credential)", timeout_s=60)
    cfg = _toml(r.kh / "config.toml")  # the REAL home (host-written), never the fixture
    user_mcp = _json(r.kh / "mcp.json")
    try:
        wires = O.own_wires(C.walk_wires(fh), p.run_name, started)
        events = O.wire_events(C.read_beneath(fh, ".kimi-code/" + wires[-1])) if len(wires) == 1 else []
        fired = "CANARY_SessionStart" in (C.read_beneath(fh, C.CANARY_HOOK_LOG) or "")
    except C.Unsafe as e:
        v = O.V("BLIND", "a sandbox-written path was refused (symlink, non-regular, oversized or unreadable): not read",
                refused=unsafe_class(e))
        return {"K6": v, "K7": v}
    k6 = O.k6_hooks(cfg, O.wire_readable(events), fired)
    k7 = O.k7_mcp(cfg, doctor_out, user_mcp, events, C.CANARY_MCP, snapshot_status=info["mcp_servers"].get("jev"),
                  resolution=jev_res, canary_resolution=canary_res)
    if len(wires) > 1:
        k6 = k7 = O.V("BLIND", "more than one own session wire for one probe: identity ambiguous", wires=O.bucket(len(wires)))
    return {"K6": O.shape_gate("K6", k6, version), "K7": O.shape_gate("K7", k7, version)}


def merge_iterations(runs):
    """Iterations must agree on what they MEASURED: a shape-gated record is compared by its unvalidated verdict."""
    out = {}
    for k in runs[0]:
        vs = [O.effective_verdict(x[k]) for x in runs]
        rec = dict(runs[0][k], iterations=vs)
        if len(set(vs)) != 1:
            rec = dict(O.V("FAIL", "non-deterministic across iterations: " + "/".join(vs)), iterations=vs)
        out[k] = rec
    return out


def k3_check(r):
    """Login state from stat() of the configured credential path; its content is never opened (F4)."""
    cfg = _toml(r.kh / "config.toml")
    base = O.credential_basename(cfg) if cfg else None
    if base is None:
        logged_in = None  # no oauth key configured: login state not derivable
    elif not (r.kh / "credentials" / base).is_file():
        logged_in = False  # credential file absent
    else:
        logged_in = True  # present (content not read; whether it still works is K9's question, operator-only)
    return O.k3_region(cfg, _read_text(r.kh / "region"), logged_in, list(os.environ))


def tripwire(kh):
    """stat() signatures only: no file under the credentials directory is ever opened."""
    kh = pathlib.Path(kh)
    out = {}
    for rel in ("config.toml", "region", "mcp.json"):
        p = kh / rel
        out[rel] = C.stat_sig(p) if p.exists() else None
    cfg = _toml(kh / "config.toml")
    base = O.credential_basename(cfg) if cfg else None
    p = kh / "credentials" / base if base else None
    out["credential"] = C.stat_sig(p) if p and p.exists() else None
    d = kh / "credentials"
    out["credentials_dir"] = {n: C.stat_sig(d / n) for n in sorted(os.listdir(d))} if d.is_dir() else None
    return out


def mask_home(o, acct):
    """Evidence never names the account: the account home path is written as <HOME> (whole path components only)."""
    pat = re.compile(re.escape(os.path.normpath(acct)) + r"(?![^/])")
    if isinstance(o, dict):
        return {mask_home(k, acct): mask_home(v, acct) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [mask_home(x, acct) for x in o]
    return pat.sub("<HOME>", o) if isinstance(o, str) else o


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


SESSION_ID = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}")


def relabel_k4(old_path, sid, kh):
    """Offline: rescore an older K4 record from kimi's own session wire under an EXPLICIT kimi home (F12). The wire
    is kimi-written, so it is read without following any symlink (R2-01)."""
    if not SESSION_ID.fullmatch(sid or "") or sid in (".", ".."):
        raise ValueError("session id is not a plain name")
    old = _json(old_path) or {}
    ev = old.get("evidence") if isinstance(old.get("evidence"), dict) else {}
    cap = ev.get("captured", "")
    files = []
    for wd in C._subdirs(str(kh), ["sessions"]):
        text = C.read_beneath(str(kh), f"sessions/{wd}/{sid}/agents/main/wire.jsonl")
        if text is not None:
            files.append(text)
    common = dict(original_verdict=old.get("verdict"), wires_found=O.bucket(len(files)),
                  source_sha256=sha_file(old_path), session_id=sid, model_calls_by_this_command=0)
    if len(files) != 1:  # F4-E: nothing read (or an ambiguous identity) relabels nothing
        what = "no wire was found for this session id" if not files else \
            "more than one wire was found for this session id: identity ambiguous"
        return O.V("BLIND", f"older K4 record NOT relabelled: {what}", offline_rescore="BLIND", **common)
    rescore = O.k4_turn(1, None, cap if isinstance(cap, str) else "", O.wire_events(files[0]), sid)
    common.update(offline_rescore=rescore["verdict"], offline_rescore_reason=rescore["reason"],
                  wire_fields=rescore["evidence"])
    if rescore["verdict"] not in ("PASS", "PROVISIONAL"):  # F4-E: never above the rescore (§11.4.290(D) contrary evidence)
        return O.V(rescore["verdict"], "older K4 record rescored offline from kimi's own wire; the rescore is the "
                   "verdict, whatever the older record said", **common)
    return O.V("PROVISIONAL", "older K4 record relabelled from kimi's own wire (offline, no model call); not VERIFIED "
               "until K4 is re-run on a harness the operator has approved for live turns", **common)


def main(argv=None, runner=subprocess.run, acct=None, repo_root=None, scratch_base=None):
    """F-E: every path, relabel-k4 included, ends in a closed exit code; an unexpected error is 2, never 1 (FAIL)."""
    try:
        return _main(argv, runner, acct, repo_root, scratch_base)
    except Exception as e:  # R2-08: an unexpected error is BLINDNESS (exit 2), never a traceback read as a result
        print(f"ERROR: harness failed: {type(e).__name__}; no verdict is claimed", file=sys.stderr)
        return 2


def _main(argv, runner, acct, repo_root, scratch_base):
    argv = list(sys.argv[1:] if argv is None else argv)
    acct = acct or C.account_home()
    repo_root = pathlib.Path(repo_root or SELF.parents[3])
    if argv[:1] == ["relabel-k4"]:
        if len(argv) != 5 or argv[1] != "--kimi-home":
            return refuse("usage: relabel-k4 --kimi-home DIR OLD_K4.json SESSION_ID")
        try:
            rec = relabel_k4(argv[3], argv[4], pathlib.Path(argv[2]))
        except (ValueError, C.Unsafe) as e:
            return refuse(f"relabel-k4: {type(e).__name__}: {unsafe_class(e) if isinstance(e, C.Unsafe) else e}")
        print(json.dumps(rec, indent=2, sort_keys=True))
        return 0
    a = parse(argv)
    if a.live or a.approval is not None or a.pin_sha is not None or a.budget > 0:  # R2-10: "" is refused too
        return refuse(LIVE_BLOCKED)
    if a.budget < 0:
        return refuse("budget must be 0 (the only supported value)")
    docs_qa = repo_root / "docs" / "qa"
    if (a.kimi_home or a.bin) and (not a.evid_dir or _inside(a.evid_dir, docs_qa)):
        return refuse("--kimi-home/--bin need --evid-dir outside docs/qa (doubles never write into docs/qa)")
    evid = pathlib.Path(a.evid_dir) if a.evid_dir else docs_qa / "kimi_live" / (
        datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "_structural")
    if evid.exists():
        return refuse(f"evidence dir already exists: {evid}")
    return _run_matrix(a, runner, acct, repo_root, scratch_base, docs_qa, evid)


def _run_matrix(a, runner, acct, repo_root, scratch_base, docs_qa, evid):
    try:
        r = Run(a, runner, acct, scratch_base)
    except (OSError, ValueError) as e:
        return refuse(f"kimi binary or scratch setup failed: {type(e).__name__}")
    trip_before = tripwire(r.kh)
    version = None
    try:
        probe_fh = r.fixture("probe")
        probe = C.sandbox_probe(r.plan(probe_fh), runner=runner)
        r.invocations.append({"purpose": "sandbox probe (/bin/sh + /usr/bin/python3, no kimi)", "network": "unshared"})
        r.tainted.add(str(probe_fh))
        r.isolation_proven = bool(probe["ok"])
        checks = {}
        if not r.isolation_proven:
            for k in ("K0", "K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10"):
                checks[k] = O.V("BLIND", "sandbox probe failed: isolation not proven; kimi was not run", probe_ok=False)
        else:
            ver = r.kimi(r.plan(r.fixture("k0")), ["--version"], "K0 version")
            checks["K0"] = O.binary_identity(r.sealed.sha256, ver.out)
            if r.source_sha != r.sealed.sha256:
                checks["K0"] = O.V("BLIND", "the binary changed between hashing and sealing: identity not stable",
                                   sealed_sha256=r.sealed.sha256)
            version = checks["K0"]["evidence"].get("version") if checks["K0"]["verdict"] == "PASS" else None
            stat_runs, docs = zip(*(static_iteration(r, i, version) for i in range(N)))
            checks.update(merge_iterations(list(stat_runs)))
            checks.update(merge_iterations([zero_call_iteration(r, i, docs[i], version) for i in range(N)]))
            checks["K3"] = k3_check(r)
            checks["K4"] = O.V("NEEDS_OPERATOR", LIVE_BLOCKED)
            checks["K5"] = O.k5_quota(checks["K4"])
            checks["K9"] = O.V("NEEDS_OPERATOR", "credential expiry needs the credential content, which the harness never "
                               "reads (F4); the oracle k9_token is ready for an operator-run reading")
            names = [d.name for d in sorted(r.kh.parent.glob(r.kh.name + "-*")) if d.is_dir()]
            checks["K10"] = O.k10_accounts(names)
    finally:
        r.cleanup()
    trip_after = tripwire(r.kh)
    checks = close_evidence({k: checks[k] for k in sorted(checks, key=lambda k: int(k[1:]))})
    summary = {
        "captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "harness_sha256": sha_file(SELF), "oracles_sha256": sha_file(SELF.parent / "oracles.py"),
        "collect_sha256": sha_file(SELF.parent / "collect.py"), "harness_commit": harness_commit(repo_root),
        "target": "override" if (a.kimi_home or a.bin) else "account kimi home",
        "kimi_bin_sha256": r.sealed.sha256, "kimi_bin_source_sha256_at_seal": r.source_sha,
        "kimi_bin_sealed": True, "kimi_version": version or O.UNRECOGNISED,
        "binary_identity_conditional": checks["K0"]["verdict"] != "PASS",
        "shapes_validated": {k: list(v) for k, v in O.SHAPES_VALIDATED.items()},
        "sandbox_probe": probe, "invocations": r.invocations,
        "network": "unshared for every kimi invocation",
        "credentials_in_sandbox": "never",
        "model_calls_attempted": 0, "model_calls_made": 0,
        "budget": a.budget, "n_iter": N, "snapshot": r.snapshot_info,
        "ambient_env_names_relevant": sorted(n for n in os.environ if n.startswith(("KIMI", "NODE_", "HTTP", "HTTPS", "ALL_PROXY", "NO_PROXY", "SSL_", "REQUESTS_"))),
        "real_state_tripwire": {"credential_unchanged": trip_before["credential"] == trip_after["credential"],
                                "credentials_dir_unchanged": trip_before["credentials_dir"] == trip_after["credentials_dir"],
                                "config_unchanged": trip_before["config.toml"] == trip_after["config.toml"],
                                "all_unchanged": trip_before == trip_after, "method": "stat only"},
        "checks": checks,
    }
    if not summary["real_state_tripwire"]["all_unchanged"]:
        checks["TRIP"] = O.V("FAIL", "real kimi home files changed during the run (stat signature)")
    checks, summary = mask_home(checks, acct), mask_home(summary, acct)
    dg = write_evidence(evid, checks, summary)
    for k, v in checks.items():
        print(f"  {k:4s} {v['verdict']:22s} {v['reason'][:100]}")
    print(f"  evidence: {evid}\n  sha256  : {dg}")
    return O.exit_code(v["verdict"] for v in checks.values())


if __name__ == "__main__":
    sys.exit(main())
