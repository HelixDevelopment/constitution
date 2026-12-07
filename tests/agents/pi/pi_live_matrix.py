#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix (v74 plan Task 2.1, P01-P13).

Drives the REAL pi CLI on the REAL host. Free / zero-cost checks only: no model call is made.
Tests that need a model call record SKIP(needs_operator_approval); they never stand in for it.
Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle proving the instrument can see.
Evidence: <out>/iter_<k>/<id>.json (+ sha256) and <out>/summary.json.
Never writes under ~/.pi (read-only; sha256 of its config files is compared before/after).
Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR.
"""
import argparse, hashlib, json, os, re, subprocess, sys, time, datetime, pathlib

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or os.path.expanduser("~/.pi/agent"))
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
    return res("SKIP(%s)" % reason, reason, **kw)


NEEDS_APPROVAL = "needs_operator_approval"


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
    for n in names:
        r = run([PI, "auth", "check", "--provider", n, "--no-refresh", "--json"], timeout=30)
        try:
            st = json.loads(r["out"])["status"]
        except Exception:
            st = None
        if st not in ("ready", "not_ready", "invalid"):
            bad.append(n)
        per[n] = st
    return res("FAIL" if bad else "PASS", "unparseable auth check for: %s" % ",".join(bad) if bad else "every provider reports a closed-set status (names and statuses only, no credentials)",
               {"providers": per, "ready": sorted(k for k, v in per.items() if v == "ready")})


def t_p04():
    # control needle: the counter must see a warning in a known sample and not in a clean one
    if count_skill_warnings("Warning: skill name collision x") != 1 or count_skill_warnings("all fine") != 0:
        return res("BLIND", "skill-warning counter failed its own needle")
    r = run([PI, "--list-models", "--offline"], timeout=120)
    if r["rc"] != 0 or not r["out"].strip():
        return res("BLIND", "pi --list-models gave no listing (rc=%s); startup not observed" % r["rc"])
    n = count_skill_warnings(r["err"] + "\n" + r["out"].split("\n", 3)[0])
    return res("FAIL" if n else "PASS", "%d skill warnings in startup stderr" % n,
               {"skill_warning_lines": n, "stderr_bytes": len(r["err"]), "models_listed_lines": len(r["out"].splitlines())})


def t_p05():
    f = REPO / "plugins/pi-constitution/detect.test.mjs"
    r = run(["node", "--test", str(f)], timeout=120, cwd=str(REPO))
    txt = r["out"] + r["err"]
    mp = re.search(r"(?:#|ℹ) pass (\d+)", txt); mf = re.search(r"(?:#|ℹ) fail (\d+)", txt)
    mi = re.search(r"(\d+)/(\d+) passed", txt)
    if not mp:
        return res("BLIND", "node test summary not found", {"rc": r["rc"]})
    p, fl = int(mp.group(1)), int(mf.group(1)) if mf else -1
    if p == 0:
        return res("BLIND", "zero tests executed")
    inner_ok = bool(mi) and mi.group(1) == mi.group(2) and int(mi.group(2)) > 0
    return res("PASS" if (r["rc"] == 0 and fl == 0 and inner_ok) else "FAIL", "constitution detection walk-up cases (real fs) %s; node pass=%d fail=%d" % (mi.group(0) if mi else "no inner summary", p, fl), {"pass": p, "fail": fl, "inner": mi.group(0) if mi else None})


def t_p06():
    return skip(NEEDS_APPROVAL, obs={"why": "Jev gate row in decisions.jsonl needs a live tool call from a model session"})


def t_p07():
    try:
        s = json.loads((AGENT / "settings.json").read_text())
    except Exception as e:
        return res("BLIND", "settings.json unreadable")
    prov, model = s.get("defaultProvider"), s.get("defaultModel")
    if not model:
        return res("FAIL", "no defaultModel set")
    ident = ("%s/%s" % (prov, model)).lower()
    fable = "fable" in ident
    sonnetclass = any(k in ident for k in ("sonnet", "opus"))
    obs = {"default": "%s/%s" % (prov, model), "sonnet_or_opus_class": sonnetclass, "fable": fable,
           "needle_fable_detector_ok": "fable" in "claude-fable-5"}
    return res("FAIL" if fable else "PASS",
               "default model is set and not the forbidden fable tier (§11.4.231); sonnet/opus-class=%s (narrow claim: PASS does NOT assert sonnet-class)" % sonnetclass, obs)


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


def t_p11():
    ext = AGENT / "extensions"
    want = {"pi-constitution.ts": "plugins/pi-constitution/pi-constitution.ts", "pi-jev-gate.ts": "plugins/pi-jev-gate/pi-jev-gate.ts"}
    obs, bad = {}, []
    for name, rel in want.items():
        p = ext / name
        ok = p.exists() and str(p.resolve()).endswith(rel)
        obs[name] = {"present": p.exists(), "resolves_to_repo_plugin": ok}
        if not ok:
            bad.append(name)
    r = run([PI, "--no-extensions", "-e", str(REPO / "plugins/pi-constitution/pi-constitution.ts"), "--list-models", "--offline"], timeout=120)
    load_ok = r["rc"] == 0 and bool(r["out"].strip()) and not re.search(r"error|failed to load", r["err"], re.I)
    obs["pi_loads_with_extension_rc"] = r["rc"]; obs["stderr_bytes"] = len(r["err"])
    if not r["out"].strip():
        return res("BLIND", "pi produced no model listing with -e", obs)
    return res("PASS" if (not bad and load_ok) else "FAIL", "extension links resolve to repo plugins; pi starts with -e" if not bad and load_ok else "extension link or load problem: %s" % bad, obs)


def t_p12():
    try:
        m = json.loads((AGENT / "mcp.json").read_text())["mcpServers"]
    except Exception:
        return res("BLIND", "mcp.json unreadable")
    names = sorted(m.keys())
    if "ory-lumen" not in names and not names:
        return res("BLIND", "no MCP servers readable")
    missing = [n for n in ("jev", "codegraph") if not any(n in k.lower() for k in names)]
    return res("FAIL" if missing else "PASS", "MCP servers missing: %s" % missing if missing else "jev and codegraph MCP registered",
               {"registered": names, "missing": missing})


def t_p13():
    try:
        s = json.loads((AGENT / "settings.json").read_text())
        pk = [p if isinstance(p, str) else p.get("source", "") for p in s.get("packages", [])]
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


TESTS = [("P01", t_p01), ("P02", t_p02), ("P03", t_p03), ("P04", t_p04), ("P05", t_p05), ("P06", t_p06),
         ("P07", t_p07), ("P08", t_p08), ("P09", t_p09), ("P10", t_p10), ("P11", t_p11), ("P12", t_p12), ("P13", t_p13)]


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
    before = cfg_hashes()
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
    after = cfg_hashes()
    last = per_iter[-1]
    summary = {"tests": [{"id": t, "verdict": last[t]["verdict"], "reason": last[t]["reason"], "evidence_sha256": sha((out / ("iter_%d" % a.iterations) / (t + ".json")).read_bytes())} for t in ids],
               "determinism": det, "iterations": a.iterations, "all_deterministic": all(v["identical"] for v in det.values()),
               "home_pi_config_unchanged": before == after, "pi_config_sha256_before": before}
    body = json.dumps(summary, indent=2, sort_keys=True).encode()
    (out / "summary.json").write_bytes(body)
    (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    for t in summary["tests"]:
        print("%s %s  %s" % (t["id"], t["verdict"], t["reason"][:110]))
    print("deterministic=%s config_unchanged=%s" % (summary["all_deterministic"], summary["home_pi_config_unchanged"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
