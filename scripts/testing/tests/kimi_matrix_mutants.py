#!/usr/bin/env python3
"""Paired mutations for the structural Kimi matrix harness. Each mutant applies EXACTLY ONE textual replacement
(the old text must occur exactly once) to a scratch copy of scripts/testing, then runs test_kimi_live_matrix.sh
on that copy (tier A in the outer trap sandbox; tier B as well for mutants marked B). A mutant is KILLED when
the suite exits non-zero. An unmutated copy runs first as the control needle (it must pass). Every run must
leave the account-kimi trap untouched. Usage: kimi_matrix_mutants.py [--json OUT] [--only ID,ID]"""
import json
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
TT = HERE.parent
RUNNER = HERE / "test_kimi_live_matrix.sh"
O, C, L = "kimi_matrix/oracles.py", "kimi_matrix/collect.py", "kimi_matrix/cli.py"

# (id, old finding class/member it guards, file, old, new, tier)
MUTANTS = [
    ("O01", "exit precedence (FAIL first)", O, '    if "FAIL" in vs:\n        return 1', '    if "FAIL" in vs:\n        return 2', "A"),
    ("O02", "empty set is BLIND, never PASS", O, "return 2  # nothing measured", "return 0  # nothing measured", "A"),
    ("O03", "BLOCKED is not PASS", O, "if vs & set(BLOCKED):\n        return 4", "if vs & set(BLOCKED):\n        return 0", "A"),
    ("O04", "A: binary identity", O, "    if known != v:", "    if False:", "A"),
    ("O05", "E/V5: doctor rc", O, '    if rc != 0:\n        return V("FAIL", f"doctor exited', '    if False:\n        return V("FAIL", f"doctor exited', "A"),
    ("O06", "D: doctor control needle", O, "    if not m:  # control needle", "    if False and not m:  # control needle", "A"),
    ("O07", "R5-I3/V1: K2 row", O, '    if not _PROV_LINE.search(out or ""):', "    if False:", "A"),
    ("O08", "R5-I3/V1: K2 rc", O, '    if rc != 0:\n        return V("FAIL", f"provider list exited', '    if False:\n        return V("FAIL", f"provider list exited', "A"),
    ("O09", "B: ambient region env", O, "    if env:\n", "    if False:\n", "A"),
    ("O10", "NEW-4: stale region marker", O, "    if marker and marker != eff:", "    if False:", "A"),
    ("O11", "Q: base_url host mismatch", O, '    if not (host == want or host.endswith("." + want)):', "    if False:", "A"),
    ("O12", "Q: host suffix boundary", O, 'host.endswith("." + want)', "host.endswith(want)", "A"),
    ("O13", "R5-I4/V3: wire selector escaping", O, 'r"^sessions/wd_" + re.escape(run_name)', 'r"^sessions/wd_" + run_name', "A"),
    ("O14", "H: wire created after start", O, "and created >= started_ms", "", "A"),
    ("O15", "D: K7 canary needle", O, "    if canary not in found:", "    if False:", "A"),
    ("O16", "K7 dead key needs doctor proof", O, ' and "mcp_servers" in doctor_ignored_keys(doctor_out)', "", "A"),
    ("O17", "K6 hook canary", O, "    if not canary_fired:", "    if False:", "A"),
    ("O18", "V8: ACP reply id", O, '        if j.get("id") != 1:', "        if False:", "A"),
    ("O19", "V8: ACP agent name non-empty", O, "and isinstance(name, str) and name.strip()", "and isinstance(name, str)", "A"),
    ("O20", "V6: dead refresh token", O, "    if rexp < now:", "    if False:", "A"),
    ("O21", "K9 expired, no refresh", O, '        if exp >= now:\n            return V("PASS", "access token unexpired; no refresh token"',
     '        if True:\n            return V("PASS", "access token unexpired; no refresh token"', "A"),
    ("O22", "R5-I2/V2: weekly quota window", O, '    if re.search(r"weekly|7-day", msg, re.I):', "    if False:", "A"),
    ("O23", "R5-I2/V2: quota by error name", O, 'e.get("name") == "APIProviderQuotaExhaustedError" or ', "", "A"),
    ("O24", "V12: exact OK", O, '        if said != ["OK"]:', "        if not said:", "A"),
    ("O25", "H: stdout session id must match", O, "sid and sid == session_dir_name)", "sid)", "A"),
    ("O26", "auth refusal is not FAIL/quota", O, '    if ev["error"]["status_code"] == 401 or', '    if False and', "A"),
    ("O27", "V13: K5 derived from K4", O, '    if v.startswith("BLOCKED_QUOTA"):', "    if False:", "A"),
    ("O28", "P1: budget 0 means no turn", O, "    if budget < 1:", "    if budget < 0:", "A"),
    ("C01", "P1/S: --unshare-net", C, '    a.append("--unshare-net")', "    pass", "A"),
    ("C02", "P2/B: --clearenv", C, '"--new-session", "--clearenv"]', '"--new-session"]', "A"),
    ("C03", "P2/B: exact env allowlist", C, '"TERM": "dumb"}', '"TERM": "dumb", **os.environ}', "A"),
    ("C04", "C/S: account home replaced by fixture", C, '"--bind", plan.fixture_home, plan.account_home,', '"--bind", plan.fixture_home, plan.fixture_home,', "A"),
    ("C05", "C: fixture outside account home", C, '    if fh == ah or fh.startswith(ah + "/"):', "    if False:", "A"),
    ("C07", "P2: runner env", C, 'env={"PATH": HOST_PATH}, pass_fds=(fd,))', "env=None, pass_fds=(fd,))", "A"),
    ("C08", "F: timeout is a capture", C, '        return Captured(None, "", "timeout", True)', "        raise", "A"),
    ("C09", "D: sandbox probe sees the network", C, 'ifaces == ["lo"] and ', "", "B"),
    ("L06", "G/m: overrides never write docs/qa", L, "    if (a.kimi_home or a.bin) and (not a.evid_dir or _inside(a.evid_dir, docs_qa)):", "    if False:", "A"),
    ("L07", "determinism: N iterations agree", L, "        if len(set(vs)) != 1:", "        if False:", "A"),
    ("L08", "D: failed probe runs nothing", L, '        if not probe["ok"]:', "        if False:", "A"),
    ("L10", "S: real-state tripwire", L, '    if not summary["real_state_tripwire"]["all_unchanged"]:', "    if False:", "A"),
    ("L11", "S: scratch removed", L, "        r.cleanup()", "        pass", "A"),
    ("L12", "D: canaries planted", L, '    C.add_canaries(fh / ".kimi-code", home_view, home_view + "/.kmcanary.py")', "    pass", "B"),
    ("L13", "evidence dir must be new", L, "    if evid.exists():", "    if False:", "A"),
    ("L14", "K10 siblings of the target home only", L, 'r.kh.parent.glob(r.kh.name + "-*")', 'pathlib.Path(acct).glob(".kimi-code-*")', "B"),
    # ---- R2 guards (F1 seal, F2/F14 no live mode, F4 no credential read, F5/F6/F9/F10 oracle honesty, F7 probe, F8 redaction)
    ("O29", "F6: shape gate (PASS only for a captured version)", O, "or version in SHAPES_VALIDATED[check]:", "or True:", "A"),
    ("O30", "F5: K3 never PASS/FAIL without capture", O, '    if r["verdict"] == "BLIND":\n        return r\n    return V("PROVISIONAL"', '    if True:\n        return r\n    return V("PROVISIONAL"', "A"),
    ("O31", "F9: server under hidden home is BLIND", O, "    if in_mcp_json and any(_under(x, hidden_root)", "    if False and any(_under(x, hidden_root)", "A"),
    ("O32", "F9: dot boundary of the hidden root", O, 'path.startswith(root.rstrip("/") + "/"))', 'path.startswith(root.rstrip("/")))', "A"),
    ("O33", "F10: K5 BLIND when K4 BLIND", O, '    if v == "BLIND":\n        return V("BLIND", "derived from K4', '    if False:\n        return V("BLIND", "derived from K4', "A"),
    ("O34", "F10: K5 NEEDS_OPERATOR passthrough", O, '    if v == "NEEDS_OPERATOR":', "    if False:", "A"),
    ("C10", "F1: sha re-check before every use", C, "        if sha != plan.binary.sha256:", "        if False:", "A"),
    ("C11", "F1: binary passed as sealed fd", C, '"--perms", "0555", "--file", str(plan.binary.fd if bin_fd is None else bin_fd), BIN_VIEW]',
     '"--ro-bind", "/proc/self/exe", BIN_VIEW]', "A"),
    ("C12", "F1: memfd sealed against writes", C, "fcntl.F_SEAL_WRITE | fcntl.F_SEAL_GROW | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL", "fcntl.F_SEAL_SEAL", "B"),
    ("C13", "F7: probe socket needle exact", C, "    sockets_ok = socks == [needle_sock]", "    sockets_ok = needle_sock in socks", "A"),
    ("C14", "F7: probe mounts allowed", C, "    mounts_ok = bool(mounts) and all(_mount_allowed(m, acct) for m in mounts)", "    mounts_ok = True", "A"),
    ("C15", "F7: probe needles must be seen", C, "    needles_seen = needle_sock in socks and needle_cred in creds", "    needles_seen = True", "A"),
    ("C16", "F7: --unshare-pid (probe PIDS)", C, '    pid_ns_ok = kv.get("PIDS", "").isdigit() and int(kv["PIDS"]) <= 8', "    pid_ns_ok = True", "A"),
    ("C17", "F7: --new-session (probe SID)", C, 'kv.get("SID", "0").strip() != "0"', "True", "A"),
    ("C18", "F7: minimal root (no host /)", C, '    binds, links = ["/usr", "/etc"], []', '    binds, links = ["/", "/usr", "/etc"], []', "B"),
    ("C19", "F8: secret keys blanked by parser", C, "                if blank_all_children or (isinstance(k, str) and SECRET_KEY.search(k)):", "                if blank_all_children:", "A"),
    ("C20", "F8: mcp env/headers blanked", C, 'k.lower() in ("env", "headers")', 'k.lower() in ("headers",)', "A"),
    ("C21", "F8: secret-shaped values blanked", C, "        if isinstance(o, str) and SECRET_VALUE.search(o):", "        if False:", "A"),
    ("C22", "F8: leak check after writing", C, "    if any(v in blob for v in red.removed if len(v) >= 8):", "    if False:", "A"),
    ("L01", "F2/F14: no live mode (refuse every live flag)", L, "    if a.live or a.approval or a.pin_sha or a.budget > 0:", "    if a.live and a.budget > 0 and a.approval and a.pin_sha:", "A"),
    ("L02", "F14: an approval file alone is refused", L, "    if a.live or a.approval or a.pin_sha or a.budget > 0:", "    if a.live or a.budget > 0:", "A"),
    ("L03", "F2: K4 is NEEDS_OPERATOR, not a quiet budget-zero", L, '            checks["K4"] = O.V("NEEDS_OPERATOR", LIVE_BLOCKED)', '            checks["K4"] = O.V("NOT_RUN_BUDGET_ZERO", LIVE_BLOCKED)', "A"),
    ("L04", "F4: login state by stat, content never read", L, '    elif not (r.kh / "credentials" / base).is_file():', '    elif not (r.kh / "credentials" / base).read_text():', "A"),
    ("L05", "F6: static checks shape-gated", L, "    return {k: O.shape_gate(k, v, version) for k, v in raw.items()}, doc.out", "    return raw, doc.out", "A"),
    ("L09", "R05: credentials dir listed in the tripwire", L, '    out["credentials_dir"] = {n: C.stat_sig(d / n) for n in sorted(os.listdir(d))} if d.is_dir() else None', '    out["credentials_dir"] = None', "A"),
    ("L15", "F9: hidden root passed to K7", L, "C.CANARY_MCP, hidden_root=r.acct)", "C.CANARY_MCP)", "B"),
    ("L16", "F1: evidence names the sealed bytes' sha", L, '"kimi_bin_sha256": r.sealed.sha256,', '"kimi_bin_sha256": "0" * 64,', "A"),
    ("L17", "evidence never names the account (home masked)", L, "    checks, summary = mask_home(checks, acct), mask_home(summary, acct)\n", "", "A"),
]


def copy_tree(dst):
    root = pathlib.Path(dst, "tree")
    t = root / "scripts" / "testing"
    t.mkdir(parents=True)
    shutil.copytree(TT / "kimi_matrix", t / "kimi_matrix", ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copytree(TT / "tests", t / "tests", ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copy2(TT / "kimi_live_matrix.py", t / "kimi_live_matrix.py")
    return root


def run_suite(tree, tier, scratch):
    env = dict(os.environ, KM_TRAP_COUNT_FILE=str(pathlib.Path(scratch, "traps")))
    env.pop("KM_TIER_B", None)
    if tier == "A":
        env["KM_SKIP_TIER_B"] = "1"
    proc = subprocess.Popen(["bash", str(RUNNER), str(tree)], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            text=True, env=env, start_new_session=True)
    try:
        stdout, _ = proc.communicate(timeout=900)
        rc = proc.returncode
    except subprocess.TimeoutExpired:
        # A suite that never finishes is not a pass: the mutant is detected (KILLED, by timeout).
        # The runner was started in its own session, so its group id is its own pid; never signal a
        # group id <= 1 (§11.4.263).
        pgid = os.getpgid(proc.pid)
        if isinstance(pgid, int) and pgid > 1 and pgid == proc.pid:
            os.killpg(pgid, signal.SIGKILL)
        stdout, _ = proc.communicate()
        rc = "timeout"
    traps = pathlib.Path(scratch, "traps").read_text().strip() if pathlib.Path(scratch, "traps").exists() else "UNKNOWN"
    return rc, traps, (stdout or "")[-600:]


def main(argv):
    out = argv[argv.index("--json") + 1] if "--json" in argv else None
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    results, killed, survived, bad = [], 0, [], []
    with tempfile.TemporaryDirectory(prefix="kmmut_") as base:
        cdir = pathlib.Path(base, "control")
        tree = copy_tree(cdir)
        rc, traps, tail = run_suite(tree, "B", cdir)
        print(f"control (unmutated, tiers A+B): rc={rc} traps={traps}")
        if rc != 0 or traps != "0":
            print("BLIND: the unmutated copy does not pass; mutation results would mean nothing\n" + tail)
            return 2
        for mid, guards, rel, old, new, tier in MUTANTS:
            if only and mid not in only:
                continue
            d = pathlib.Path(base, mid)
            tree = copy_tree(d)
            f = tree / "scripts" / "testing" / rel
            src = f.read_text()
            n = src.count(old)
            if n != 1:
                bad.append(mid)
                results.append({"id": mid, "guards": guards, "status": f"INVALID (old text occurs {n} times)"})
                print(f"{mid} INVALID count={n}")
                continue
            f.write_text(src.replace(old, new))
            rc, traps, _ = run_suite(tree, tier, d)
            st = "KILLED" if rc != 0 else "SURVIVED"
            killed += st == "KILLED"
            if st == "SURVIVED":
                survived.append(mid)
            results.append({"id": mid, "guards": guards, "file": rel, "tier": tier, "status": st, "suite_rc": rc, "trap_invocations": traps})
            print(f"{mid} {st:8s} rc={rc} traps={traps} tier={tier}  {guards}")
            shutil.rmtree(d)
    total = sum(1 for r in results if r["status"] in ("KILLED", "SURVIVED"))
    summary = {"killed": killed, "total": total, "survived": survived, "invalid": bad,
               "trap_invocations_nonzero": [r["id"] for r in results if r.get("trap_invocations") not in ("0", None)],
               "results": results}
    print(f"KILLED {killed}/{total}; survived={survived}; invalid={bad}; nonzero traps={summary['trap_invocations_nonzero']}")
    if out:
        pathlib.Path(out).write_text(json.dumps(summary, indent=2) + "\n")
    return 0 if killed == total and not bad and not summary["trap_invocations_nonzero"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
