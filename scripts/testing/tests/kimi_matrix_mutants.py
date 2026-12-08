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
    ("C01", "P1/S: --unshare-net", C, '        a.append("--unshare-net")', "        pass", "A"),
    ("C02", "P2/B: --clearenv", C, '"--new-session", "--clearenv"]', '"--new-session"]', "A"),
    ("C03", "P2/B: exact env allowlist", C, '"TERM": "dumb"}', '"TERM": "dumb", **os.environ}', "A"),
    ("C04", "C/S: account home replaced by fixture", C, '"--bind", plan.fixture_home, plan.account_home,', '"--bind", plan.fixture_home, plan.fixture_home,', "A"),
    ("C05", "C: fixture outside account home", C, '    if fh == ah or fh.startswith(ah + "/"):', "    if False:", "A"),
    ("C06", "S: snapshot blanks api_key", C, "r'\\1\"\"'", "r'\\g<0>'", "A"),
    ("C07", "P2: runner env", C, 'env={"PATH": HOST_PATH})', "env=None)", "A"),
    ("C08", "F: timeout is a capture", C, '        return Captured(None, "", "timeout", True)', "        raise", "A"),
    ("C09", "D: sandbox probe sees the network", C, 'ifaces == ["lo"] and ', "", "B"),
    ("C10", "C: extra binds never from account home", C, "        if h == ah or h.startswith(ah + \"/\") or not os.path.isabs(view)", "        if not os.path.isabs(view)", "A"),
    ("L01", "R5-I1/V11: every planned run offline", L, "    p = r.plan(fh)\n    home_view", "    p = r.plan(fh, net=True)\n    home_view", "A"),
    ("L02", "P1: budget needs --live", L, "    if a.budget > 0 and not a.live:", "    if False:", "A"),
    ("L03", "P1: pinned sha", L, "        if a.pin_sha != bin_sha:", "        if False:", "A"),
    ("L04", "P1: approval token text", L, "        if (_read_text(a.approval) or \"\").strip() != approval_text(bin_sha, a.budget):", "        if False:", "A"),
    ("L05", "P1: token is one-shot", L, "        os.unlink(tok_path)", "        pass", "A"),
    ("L06", "G/m: overrides never write docs/qa", L, "    if (a.kimi_home or a.bin) and (not a.evid_dir or _inside(a.evid_dir, docs_qa)):", "    if False:", "A"),
    ("L07", "determinism: N iterations agree", L, "        if len(set(vs)) != 1:", "        if False:", "A"),
    ("L08", "D: failed probe runs nothing", L, '        if not probe["ok"]:', "        if False:", "A"),
    ("L09", "S: live fixture removed", L, "        C.remove_tree(fh, r.live_base)", "        pass", "A"),
    ("L10", "S: real-state tripwire", L, '    if not summary["real_state_tripwire"]["all_unchanged"]:', "    if False:", "A"),
    ("L11", "S: scratch removed", L, "        r.cleanup()", "        pass", "A"),
    ("L12", "D: canaries planted", L, '    C.add_canaries(fh / ".kimi-code", home_view, home_view + "/.kmcanary.py")', "    pass", "B"),
    ("L13", "evidence dir must be new", L, "    if evid.exists():", "    if False:", "A"),
    ("L14", "K10 siblings of the target home only", L, 'r.kh.parent.glob(r.kh.name + "-*")', 'pathlib.Path(acct).glob(".kimi-code-*")', "B"),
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
    r = subprocess.run(["bash", str(RUNNER), str(tree)], capture_output=True, text=True, env=env, timeout=900)
    traps = pathlib.Path(scratch, "traps").read_text().strip() if pathlib.Path(scratch, "traps").exists() else "UNKNOWN"
    return r.returncode, traps, r.stdout[-600:]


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
