#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix (v74 plan Task 2.1, P01-P13).

Drives the REAL pi CLI on the REAL host. Free / zero-cost checks only: no model call is made.
Tests that need a model call record SKIP(needs_operator_approval); they never stand in for it.
Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle proving the instrument can see.
Evidence: <out>/iter_<k>/<id>.json (+ sha256) and <out>/summary.json.
Never writes under ~/.pi (read-only; sha256 of its config files is compared before/after).
Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR (also exported to pi as
PI_CODING_AGENT_DIR), PI_MATRIX_CWD (project cwd for skill/MCP resolution; default = this repo),
PI_MATRIX_POLICY_FILE (recorded default-model policy), PI_MATRIX_SKILLDIAG_HELPER (override, mutation tests only).
Exit codes: 0 no FAIL/BLIND (SKIPs allowed) | 1 any FAIL | 2 any BLIND (wins over 1) | 4 BLOCKED_QUOTA | 3 selection executed nothing.
Write boundary: this harness never writes under ~/.pi. Every pi invocation itself appends to
~/.pi/agent/provider-failover-debug.log; that is checked as append-only (prefix hash), not as config.
SKIP reasons use the §11.4.69 closed set; model-call tests use `operator_attended` (detail: needs_operator_approval).
"""
import argparse, hashlib, json, os, re, subprocess, sys, time, datetime, pathlib

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or os.path.expanduser("~/.pi/agent"))
os.environ["PI_CODING_AGENT_DIR"] = str(AGENT)
CWD = os.environ.get("PI_MATRIX_CWD") or str(REPO)
HELPERS = pathlib.Path(__file__).resolve().parent / "helpers"
SKIP_CODES = {"operator_attended", "hardware_not_present", "topology_unsupported", "feature_disabled_by_config", "artifact_not_yet_built"}
EXPECT_VERSION = os.environ.get("PI_EXPECT_VERSION", "1.8.0")
VERDICTS = {"PASS", "FAIL", "BLOCKED_QUOTA", "BLIND"}


def sha(b):
    return hashlib.sha256(b).hexdigest()


def run(args, timeout=90, cwd=None):
    t = time.time()
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, cwd=cwd)
        return {"cmd": " ".join(a if "KEY" not in a else "<redacted>" for a in args), "rc": p.returncode,
                "out": p.stdout, "err": p.stderr, "secs": round(time.time() - t, 2)}
    except FileNotFoundError:
        return {"cmd": " ".join(args), "rc": 127, "out": "", "err": "not found", "secs": 0}
    except subprocess.TimeoutExpired:
        return {"cmd": " ".join(args), "rc": 124, "out": "", "err": "timeout", "secs": timeout}


def res(verdict, reason="", obs=None, **kw):
    d = {"verdict": verdict, "reason": reason, "observed": obs if obs is not None else {}}
    d.update(kw)
    return d


def skip(reason, **kw):
    assert reason in SKIP_CODES, reason
    kw.setdefault("obs", {})["detail"] = "needs_operator_approval (model call)"
    return res("SKIP(%s)" % reason, reason, **kw)


NEEDS_APPROVAL = "operator_attended"


def pi_list_packages(out):
    # package source lines are the 2-space indented, non-path lines of `pi list`
    return [l.strip() for l in out.splitlines() if l.startswith("  ") and not l.startswith("    ")]


def count_skill_warnings(text):
    return len([l for l in text.splitlines() if re.search(r"skill", l, re.I) and re.search(r"warn|collision|conflict|invalid|duplicate", l, re.I)])


def required_rows():
    rows = []
    f = REPO / "scripts/agent_extensions/pi_required_packages.tsv"
    for l in f.read_text().splitlines():
        if not l.strip() or l.lstrip().startswith("#"):
            continue
        c = l.split("\t")
        if len(c) >= 3:
            rows.append({"pkg": c[0], "level": c[1], "group": c[2]})
    return rows


def t_p01():
    r = run([PI, "--version"])
    v = r["out"].strip() or r["err"].strip()
    if not v:
        return res("BLIND", "pi --version produced no output; instrument cannot see", {"rc": r["rc"]})
    m = re.search(r"\d+\.\d+\.\d+", v)
    if not m:
        return res("FAIL", "no semver in output", {"version_text": v[:80]})
    return res("PASS" if m.group(0) == EXPECT_VERSION else "FAIL",
               "version %s expected %s" % (m.group(0), EXPECT_VERSION), {"version": m.group(0), "expected": EXPECT_VERSION},
               command=r["cmd"])


def t_p02():
    r = run([PI, "list"])
    pk = pi_list_packages(r["out"])
    if not pk:
        return res("BLIND", "pi list yielded zero packages; needle (any package) not found, instrument blind", {"rc": r["rc"]})
    fabricated = "npm:__no_such_pkg_needle__"
    needle_neg = fabricated not in pk
    rows = [x for x in required_rows() if x["level"] == "required"]
    if not rows:
        return res("BLIND", "required rows not parsed from tsv")
    missing = [x["pkg"] for x in rows if x["pkg"] not in pk]
    obs = {"installed_count": len(pk), "required": [x["pkg"] for x in rows], "missing": missing, "negative_control_ok": needle_neg}
    if not needle_neg:
        return res("BLIND", "negative control matched", obs)
    return res("FAIL" if missing else "PASS", "missing required packages" if missing else "all required present", obs)


def t_p03():
    p = AGENT / "auth.json"
    try:
        names = sorted(json.loads(p.read_text()).keys())
    except Exception as e:
        return res("BLIND", "auth.json unreadable: %s" % type(e).__name__)
    if not names:
        return res("BLIND", "no provider names in auth.json")
    per, bad = {}, []
    exit_map = {"ready": 0, "not_ready": 1, "invalid": 2}
    for n in names:
        r = run([PI, "auth", "check", "--provider", n, "--no-refresh", "--json"], timeout=30)
        try:
            st = json.loads(r["out"])["status"]
        except Exception:
            st = None
        if st not in exit_map or r["rc"] != exit_map[st]:
            bad.append(n); st = "unparseable_or_exit_mismatch(rc=%s)" % r["rc"]
        per[n] = st
    ready = sorted(k for k, v in per.items() if v == "ready")
    invalid = sorted(k for k, v in per.items() if v == "invalid")
    notready = sorted(k for k, v in per.items() if v == "not_ready")
    obs = {"providers": per, "ready": ready, "not_ready": notready, "invalid": invalid,
           "note": "ready = credentials present (--no-refresh), NOT verified to work"}
    if bad or invalid or not ready:
        return res("FAIL", "auth problems: bad=%s invalid=%s ready_count=%d" % (bad, invalid, len(ready)), obs)
    return res("PASS", "%d ready, %d not_ready, 0 invalid; exit codes match statuses (names/statuses only)" % (len(ready), len(notready)), obs)


def pi_package_dir():
    if os.environ.get("PI_PACKAGE_DIR"):
        return os.environ["PI_PACKAGE_DIR"]
    r = run([PI, "--version"])
    m = re.search(r"\d+\.\d+\.\d+", r["out"] + r["err"])
    if not m:
        return None
    d = pathlib.Path(os.path.expanduser("~/.pi/agent/install/releases")) / m.group(0) / "node_modules/@earendil-works/pi-coding-agent"
    return str(d) if d.exists() else None


def skill_diag(cwd, defaults, extra=()):
    h = os.environ.get("PI_MATRIX_SKILLDIAG_HELPER") or str(HELPERS / "skill_diag.mjs")
    pk = pi_package_dir()
    if not pk:
        return None
    r = run(["node", h, pk, cwd, str(AGENT), "1" if defaults else "0", *extra], timeout=120)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


def t_p04():
    # Real path: pi's own loadSkills (what pi renders as "[Skill warnings]"). `pi --list-models` never emits them.
    import tempfile
    with tempfile.TemporaryDirectory(prefix="pi_p04_needle_") as nd:
        for name, fm in (("bad name!", "---\nname: bad name!\ndescription: x\n---\n"), ("nodesc", "---\nname: nodesc\n---\n")):
            sd = pathlib.Path(nd) / name.replace(" ", "_").replace("!", ""); sd.mkdir()
            (sd / "SKILL.md").write_text(fm + "body\n")
        nd_res = skill_diag(CWD, False, (nd,))
        if nd_res is None or len(nd_res["diagnostics"]) < 2:
            return res("BLIND", "needle: two skills pi's own validator rejects were not both reported on the same loadSkills path (saw %s)" % (None if nd_res is None else len(nd_res["diagnostics"])),
                       {"needle_diagnostics": None if nd_res is None else len(nd_res["diagnostics"])})
    r = skill_diag(CWD, True)
    if r is None:
        return res("BLIND", "loadSkills produced no result for cwd")
    d = r["diagnostics"]
    coll = sorted({x["collision"]["name"] for x in d if x.get("collision")} | {re.sub(r".*\"(.+)\".*", r"\1", x["message"]) for x in d if x["type"] == "collision" and not x.get("collision")})
    warn = [x for x in d]
    obs = {"cwd": CWD, "skills_loaded": r["skills"], "diagnostic_count": len(d), "collision_names": coll,
           "collision_count": len(coll), "needle_diagnostics": len(nd_res["diagnostics"]),
           "diagnostic_kinds": sorted({x["type"] for x in d})}
    if d:
        return res("FAIL", "%d skill diagnostics from pi's loadSkills (collisions: %s)" % (len(d), ", ".join(coll) or "none"), obs)
    return res("PASS", "0 skill diagnostics from pi's loadSkills; needle saw 2 invalid skills", obs)


EXPECTED_CASES = 11


def t_p05():
    return skip(NEEDS_APPROVAL, obs={"why": "the pi-constitution doctor audit (tool pi-constitution-doctor) runs inside a model session; see P05D for the unit-class detection-predicate test"})


def t_p05d():
    f = REPO / "plugins/pi-constitution/detect.test.mjs"
    r = run(["node", "--test", str(f)], timeout=120, cwd=str(REPO))
    if r["rc"] == 127:
        return res("BLIND", "node not found")
    txt = r["out"] + r["err"]
    cases = len(re.findall(r"^PASS ", txt, re.M))
    mf = re.search(r"(?:#|ℹ) fail (\d+)", txt)
    fl = int(mf.group(1)) if mf else None
    obs = {"unit_class": True, "pass_lines": cases, "expected_cases": EXPECTED_CASES, "node_fail": fl, "rc": r["rc"]}
    if r["rc"] != 0 or (fl or 0) > 0 or fl is None:
        return res("FAIL", "detect.test.mjs failed or crashed (rc=%s fail=%s)" % (r["rc"], fl), obs)
    if cases != EXPECTED_CASES:
        return res("FAIL", "expected %d PASS case lines, saw %d (gutted or changed test)" % (EXPECTED_CASES, cases), obs)
    return res("PASS", "UNIT-CLASS (not the doctor audit, not pi): detection walk-up predicate, %d real-fs cases pass" % cases, obs)


def t_p06():
    return skip(NEEDS_APPROVAL, obs={"why": "Jev gate row in decisions.jsonl needs a live tool call from a model session"})


def t_p07():
    try:
        s = json.loads((AGENT / "settings.json").read_text())
    except Exception:
        return res("BLIND", "settings.json unreadable")
    prov, model = s.get("defaultProvider"), s.get("defaultModel")
    if not model:
        return res("FAIL", "no defaultModel set")
    ident = ("%s/%s" % (prov, model)).lower()
    obs = {"default": "%s/%s" % (prov, model)}
    if "fable" in ident:
        return res("FAIL", "default is the forbidden fable tier (§11.4.231)", obs)
    if any(k in ident for k in ("sonnet", "opus")):
        return res("PASS", "default is sonnet/opus-class", obs)
    # plan Task 1.4: not a free/nemotron default; otherwise only with an explicit recorded policy (reason + existing evidence)
    free = ":free" in ident or "nemotron" in ident
    pf = os.environ.get("PI_MATRIX_POLICY_FILE") or str(REPO / "tests/agents/pi/default_model_policy.json")
    pol = None
    try:
        pol = json.loads(pathlib.Path(pf).read_text())
    except Exception:
        pass
    obs.update(free_or_nemotron=free, policy_file=pf, policy_present=pol is not None)
    if free:
        return res("FAIL", "default is a free/nemotron model; plan Task 1.4 requires a Sonnet default or a strongest-validated model with recorded reason, and a free model is never that", obs)
    if pol and pol.get("model") == "%s/%s" % (prov, model) and str(pol.get("reason", "")).strip():
        return res("PASS", "default is covered by an explicit recorded policy: %s" % pol["reason"][:80], obs)
    return res("FAIL", "default is not sonnet/opus-class and has no explicit recorded policy (model+reason)", obs)


def t_p08():
    try:
        c = json.loads((AGENT / "provider-failover.json").read_text())
        obs = {"enabled": c.get("enabled"), "order": c.get("order") or c.get("providers")}
    except Exception:
        obs = {"config": "unreadable"}
    return skip(NEEDS_APPROVAL, obs=dict(obs, why="live failover (kill provider -> state switch) needs a model call"))


def t_p09():
    return skip(NEEDS_APPROVAL, obs={"why": "spinner CPU sample needs a streaming model session"})


def t_p10():
    return skip(NEEDS_APPROVAL, obs={"why": "3x identical-prompt hash needs a model call"})


def git_common(path):
    r = run(["git", "-C", str(path), "rev-parse", "--git-common-dir"])
    return str((pathlib.Path(path) / r["out"].strip()).resolve()) if r["rc"] == 0 and r["out"].strip() else None


def load_ext(path):
    r = run([PI, "--no-extensions", "-e", str(path), "--list-models", "--offline"], timeout=120)
    return r, (r["rc"] == 0 and bool(r["out"].strip()) and not re.search(r"Failed to load|error", r["err"], re.I))


def t_p11():
    import tempfile
    # control needle on the SAME load path: a broken extension must be reported
    with tempfile.TemporaryDirectory(prefix="pi_p11_needle_") as nd:
        bad = pathlib.Path(nd) / "broken.ts"; bad.write_text("this is not valid typescript ((( ;\n")
        rn, ok = load_ext(bad)
    if ok or not re.search(r"Failed to load", rn["err"]):
        return res("BLIND", "needle: a broken extension was not reported on the load path", {"needle_rc": rn["rc"], "needle_stderr_bytes": len(rn["err"])})
    want = {"pi-constitution.ts": "plugins/pi-constitution/pi-constitution.ts", "pi-jev-gate.ts": "plugins/pi-jev-gate/pi-jev-gate.ts"}
    my_common, obs, bad_list = git_common(REPO), {}, []
    for name, rel in want.items():
        p = AGENT / "extensions" / name
        real = p.resolve() if p.exists() else None
        repo_file = REPO / rel
        same_repo = bool(real) and git_common(real.parent) == my_common
        same_content = bool(real) and real.is_file() and sha(real.read_bytes()) == sha(repo_file.read_bytes())
        okpath = bool(real) and str(real).endswith(rel) and same_repo and same_content
        loaded = False
        if real:
            _, loaded = load_ext(real)
        obs[name] = {"present": p.exists(), "same_repo_checkout": same_repo, "content_equals_repo_file": same_content, "loads": loaded}
        if not (okpath and loaded):
            bad_list.append(name)
    return res("FAIL" if bad_list else "PASS", "extension problem: %s" % bad_list if bad_list else "both extension links resolve into a checkout of this repo with identical content and each loads in pi", obs)


def mcp_resolve(cwd):
    ad = os.environ.get("PI_MCP_ADAPTER_DIR") or str(pathlib.Path(os.path.expanduser("~/.pi/agent/npm/node_modules/pi-mcp-adapter")))
    r = run(["node", str(HELPERS / "mcp_resolve.mjs"), ad, cwd], timeout=60)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])["servers"]
    except Exception:
        return None


def t_p12():
    import tempfile
    # needle on the same resolver: a project-scope server must be returned for a fixture cwd
    with tempfile.TemporaryDirectory(prefix="pi_p12_needle_") as nd:
        (pathlib.Path(nd) / ".pi").mkdir()
        (pathlib.Path(nd) / ".pi/mcp.json").write_text(json.dumps({"mcpServers": {"needle-srv": {"command": "/bin/false"}}}))
        n = mcp_resolve(nd)
    if n is None or "needle-srv" not in n:
        return res("BLIND", "needle: pi-mcp-adapter resolver did not return a known project-scope server", {"needle_seen": None if n is None else sorted(n)})
    s = mcp_resolve(CWD)
    if s is None:
        return res("BLIND", "adapter resolver failed for cwd")
    home = mcp_resolve(os.path.expanduser("~"))
    obs = {"cwd": CWD, "resolved": {k: v for k, v in s.items()}, "resolved_at_home": sorted(home or [])}
    if not s:
        return res("FAIL", "resolver returned zero servers", obs)
    missing = [n_ for n_ in ("jev", "codegraph") if n_ not in s or s[n_]["disabled"]]
    obs["missing_or_disabled"] = missing
    return res("FAIL" if missing else "PASS", "jev/codegraph missing or disabled at cwd: %s" % missing if missing else "jev and codegraph resolved enabled via pi-mcp-adapter for cwd", obs)


def t_p13():
    try:
        s = json.loads((AGENT / "settings.json").read_text())
        pk = [p if isinstance(p, str) else p.get("source", "") for p in s.get("packages", []) if isinstance(p, str) or p.get("extensions", None) != []]
    except Exception:
        return res("BLIND", "settings.json unreadable")
    r = run([PI, "list"])
    listed = pi_list_packages(r["out"])
    if not listed:
        return res("BLIND", "pi list empty")
    grp = [x["pkg"] for x in required_rows() if x["group"] == "working-indicator"]
    if not grp:
        return res("BLIND", "working-indicator group not parsed")
    inset = [g for g in grp if g in pk and g in listed]
    return res("PASS" if inset else "FAIL", "spinner remedy (§11.4.304) present on both settings.json and pi list: %s" % inset,
               {"group": grp, "satisfied_by": inset})


TESTS = [("P01", t_p01), ("P02", t_p02), ("P03", t_p03), ("P04", t_p04), ("P05", t_p05), ("P05D", t_p05d), ("P06", t_p06),
         ("P07", t_p07), ("P08", t_p08), ("P09", t_p09), ("P10", t_p10), ("P11", t_p11), ("P12", t_p12), ("P13", t_p13)]


def log_state():
    p = AGENT / "provider-failover-debug.log"
    if not p.exists():
        return None
    b = p.read_bytes(); return {"size": len(b), "sha": sha(b), "bytes": b}


def cfg_hashes():
    out = {}
    for n in ("settings.json", "auth.json", "models.json", "mcp.json"):
        p = AGENT / n
        out[n] = sha(p.read_bytes()) if p.exists() else None
    return out


def stable(r):
    return {"verdict": r["verdict"], "observed": r["observed"]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--only", action="append")
    a = ap.parse_args()
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    before = cfg_hashes(); lb = log_state()
    unknown = [x for x in (a.only or []) if x not in [i for i, _ in TESTS]]
    if unknown:
        print('unknown test ids: %s' % unknown); return 3
    ids = [i for i, _ in TESTS if not a.only or i in a.only]
    per_iter = []
    for k in range(1, a.iterations + 1):
        d = out / ("iter_%d" % k); d.mkdir(exist_ok=True)
        rows = {}
        for tid, fn in TESTS:
            if tid not in ids:
                continue
            try:
                r = fn()
            except Exception as e:
                r = res("BLIND", "harness exception %s" % type(e).__name__)
            v = r["verdict"]
            assert v in VERDICTS or v.startswith("SKIP("), v
            r.update(id=tid, iteration=k, utc=datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
                     pi_bin=PI, repo=str(REPO))
            body = json.dumps(r, indent=2, sort_keys=True).encode()
            (d / (tid + ".json")).write_bytes(body)
            (d / (tid + ".json.sha256")).write_text(sha(body) + "  " + tid + ".json\n")
            rows[tid] = r
        per_iter.append(rows)
    det = {}
    for tid in ids:
        hs = [sha(json.dumps(stable(it[tid]), sort_keys=True).encode()) for it in per_iter]
        det[tid] = {"identical": len(set(hs)) == 1, "hash": hs[0]}
    after = cfg_hashes(); la = log_state()
    log_ok = True if lb is None else (la is not None and sha(la['bytes'][:lb['size']]) == lb['sha'])
    last = per_iter[-1]
    summary = {"tests": [{"id": t, "verdict": last[t]["verdict"], "reason": last[t]["reason"], "evidence_sha256": sha((out / ("iter_%d" % a.iterations) / (t + ".json")).read_bytes())} for t in ids],
               "determinism": det, "iterations": a.iterations, "all_deterministic": all(v["identical"] for k, v in det.items() if not last[k]["verdict"].startswith("SKIP(")),
               "non_skip_tests_determinism_checked": sum(1 for k in det if not last[k]["verdict"].startswith("SKIP(")),
               "failover_debug_log_append_only": log_ok,
               "home_pi_config_unchanged": before == after, "pi_config_sha256_before": before}
    body = json.dumps(summary, indent=2, sort_keys=True).encode()
    (out / "summary.json").write_bytes(body)
    (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    for t in summary["tests"]:
        print("%s %s  %s" % (t["id"], t["verdict"], t["reason"][:110]))
    print("deterministic=%s config_unchanged=%s" % (summary["all_deterministic"], summary["home_pi_config_unchanged"]))
    vs = [t["verdict"] for t in summary["tests"]]
    if not ids:
        return 3
    if "BLIND" in vs: return 2
    if "FAIL" in vs: return 1
    if "BLOCKED_QUOTA" in vs: return 4
    return 0


if __name__ == "__main__":
    sys.exit(main())
