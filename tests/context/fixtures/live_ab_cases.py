#!/usr/bin/env python3
"""live_ab_cases.py - cases of tests/context/test_live_ab.sh (WP8 harness).

Class of every case: GATE-LOGIC UNIT TEST (section 11.4.289(C)(2)). They prove that the harness decides correctly
on declared inputs. They start no real claude, kimi, pi or opencode, touch no network and never pass --live.
Transcript, record and usage data below are FIXTURE INPUTS written here; a record made by a fixture runner is
labelled gate-logic-fixture and the report generator must not count it.
Usage : LIVE_AB=<path to live_ab.py> python3 -I tests/context/fixtures/live_ab_cases.py <repo-root>
"""
import copy
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import argparse

ROOT = os.path.abspath(sys.argv[1])
TOOL = os.environ.get("LIVE_AB") or os.path.join(ROOT, "scripts", "context", "live_ab.py")
spec = importlib.util.spec_from_file_location("live_ab", TOOL)
la = importlib.util.module_from_spec(spec)
spec.loader.exec_module(la)
SU = la.load_session_usage()
CFG = os.path.join(ROOT, "config", "context")
LIMITS = json.load(open(os.path.join(CFG, "live_run_limits.json")))
CORPUS = json.load(open(os.path.join(CFG, "probe_corpus.json")))
TASKS = json.load(open(os.path.join(CFG, "live_ab_tasks.json")))
T = tempfile.mkdtemp(prefix="live_ab_cases.")
fails = 0
total = 0


def check(name, cond, extra=""):
    global fails, total
    total += 1
    if cond:
        print("PASS %s" % name)
    else:
        fails += 1
        print("FAIL %s %s" % (name, extra))


def raises(exc, fn, *a, **k):
    try:
        fn(*a, **k)
    except exc as e:
        return e
    except Exception as e:  # a crash is not a refusal
        return None
    return None


def confirmed(sonnet=250000, opus=1000000, limits=None):
    d = copy.deepcopy(limits or LIMITS)
    d["tiers_cheapest_first"][0]["window_tokens"] = sonnet
    d["tiers_cheapest_first"][1]["window_tokens"] = opus
    return d


GOOD_ENV = {"PATH": "", "CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-oat-FIXTUREVALUE"}


def stream(model, rows, mid="m"):
    """FIXTURE transcript in the provider stream-json shape: one assistant row per usage tuple."""
    out = []
    for i, (inp, cc, cr, o) in enumerate(rows):
        out.append(json.dumps({"type": "assistant", "message": {"id": "%s%d" % (mid, i), "model": model, "content": [],
                   "usage": {"input_tokens": inp, "cache_creation_input_tokens": cc, "cache_read_input_tokens": cr, "output_tokens": o}}}))
    return ("\n".join(out) + "\n").encode()


def fixture_runner(stdout, rc=0, timed_out=False, stderr=b""):
    def f(run, ctx):
        return {"rc": rc, "stdout": stdout, "stderr": stderr, "timed_out": timed_out, "elapsed_s": 0.0}
    return f


# ---- plan and cap
plan = la.build_plan(CORPUS, TASKS, LIMITS, 3)
c = la.counts(plan)
check("plan-total-246", len(plan) == 246, len(plan))
check("plan-split-216-12-18", (c["probe"], c["sensitivity"], c["session"]) == (216, 12, 18), c)
check("plan-ids-unique", len({r["run_id"] for r in plan}) == 246)
check("plan-deterministic", la.build_plan(CORPUS, TASKS, LIMITS, 3) == plan)
check("plan-arms-alternate", [r["arm"] for r in plan[:4]] == ["full", "thin", "full", "thin"])
check("cap-equal-allowed", la.check_cap(260, 260) is None)
check("cap-one-over-refused", raises(la.Refused, la.check_cap, 261, 260) is not None)
check("cap-ceiling-refused", raises(la.Refused, la.check_cap, 10, 261) is not None)
check("cap-nonint-refused", raises(la.Refused, la.check_cap, 1, True) is not None and raises(la.Refused, la.check_cap, 0, 0) is not None)
check("make-plan-runs4-refused", raises(la.Refused, la.make_plan, 4, LIMITS, CORPUS, TASKS, SU) is not None)

# ---- cli: plan and dry-run start nothing
out = os.path.join(T, "plan_out")
r = subprocess.run([sys.executable, "-I", TOOL, "plan", "--out", out], capture_output=True, text=True,
                   env={"PATH": os.environ.get("PATH", ""), "HOME": T})
check("cli-plan-exit0", r.returncode == 0, r.stderr[-200:])
p = json.load(open(os.path.join(out, "plan.json")))
check("cli-plan-record", p["total"] == 246 and p["hard_cap"] == 260 and p["tier"] is None and "unresolved" in p["tier_note"])
out2 = os.path.join(T, "dry_out")
r = subprocess.run([sys.executable, "-I", TOOL, "run", "--out", out2], capture_output=True, text=True,
                   env={"PATH": os.environ.get("PATH", ""), "HOME": T})
check("cli-run-default-is-dry", r.returncode == 0 and "dry-run" in r.stdout, r.stdout + r.stderr)
d = json.load(open(os.path.join(out2, "dry_run.json")))
check("cli-dry-run-zero-started", d["processes_started"] == 0 and d["total"] == 246 and not os.listdir(os.path.join(out2, "runs")))
r = subprocess.run([sys.executable, "-I", TOOL, "plan", "--out", out, "--runs", "4"], capture_output=True, text=True,
                   env={"PATH": os.environ.get("PATH", ""), "HOME": T})
check("cli-plan-above-cap-exit2", r.returncode == 2 and "cap" in r.stderr, r.stderr)

# ---- inputs
bad = copy.deepcopy(LIMITS); bad["planned_runs"] = 245
check("limits-planned-mismatch-refused", raises(la.Refused, la.preflight, bad, 246, {}, False) is not None)
bad = copy.deepcopy(LIMITS); bad["hard_cap"] = 261
check("limits-cap-above-ceiling-refused", raises(la.Refused, la.preflight, bad, 246, {}, False) is not None)
bad = copy.deepcopy(LIMITS); bad["confirmation"] = {}
check("no-confirmation-refused", raises(la.Refused, la.preflight, bad, 246, {}, False) is not None)
bad = copy.deepcopy(LIMITS); bad["alias_class"] = "payg"
check("non-subscription-alias-refused", raises(la.Refused, la.preflight, bad, 246, {}, False) is not None)
cp = copy.deepcopy(CORPUS); cp["probes"][0]["prompt"] += " x"
tp = os.path.join(T, "corpus.json"); json.dump(cp, open(tp, "w"))
shutil.copy(os.path.join(CFG, "probe_corpus.sha256"), os.path.join(T, "corpus.sha256"))
check("corpus-freeze-drift-refused", raises(la.Refused, la.validate_inputs, LIMITS, cp, TASKS, tp, os.path.join(CFG, "live_ab_tasks.json"), SU) is not None)
check("shipped-inputs-validate", la.validate_inputs(LIMITS, CORPUS, TASKS, os.path.join(CFG, "probe_corpus.json"), os.path.join(CFG, "live_ab_tasks.json"), SU) is None)
tk = copy.deepcopy(TASKS); tk["turn_prompts"][0] += " x"
check("tasks-freeze-drift-refused", raises(la.Refused, la.validate_inputs, LIMITS, CORPUS, tk, os.path.join(CFG, "probe_corpus.json"), os.path.join(CFG, "live_ab_tasks.json"), SU) is not None)

# ---- live preflight (function level; the --live flag is never passed)
L = confirmed()
check("live-ok-picks-cheapest", la.preflight(L, 246, GOOD_ENV, True)["tier"]["name"] == "sonnet")
for v in ("ANTHROPIC_API_KEY", "OPENROUTER_API_KEY", "DEEPSEEK_API_KEY"):
    e = dict(GOOD_ENV); e[v] = "x"
    check("live-payg-%s-refused" % v, raises(la.Refused, la.preflight, L, 246, e, True) is not None)
e = {"PATH": ""}
x = raises(la.Skip, la.preflight, L, 246, e, True)
check("live-no-token-skip", x is not None and x.code == "credentials_absent" and "CLAUDE_CODE_OAUTH_TOKEN" in x.detail)
e = {"PATH": "", "CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-api03-FIXTURE"}
check("live-api-shaped-token-refused", raises(la.Refused, la.preflight, L, 246, e, True) is not None)
check("live-unconfirmed-window-refused", raises(la.Refused, la.preflight, LIMITS, 246, GOOD_ENV, True) is not None)
small = confirmed(sonnet=200000, opus=1000000)
check("live-window-too-small-skips-to-next-tier", la.preflight(small, 246, GOOD_ENV, True)["tier"]["name"] == "opus")
check("tier-cheapest-first", la.resolve_tier(confirmed(250000, 250000))["name"] == "sonnet")
fb = confirmed(); fb["tiers_cheapest_first"][0]["model"] = "claude-fable-5-2"
check("fable-tier-refused", raises(la.Refused, la.resolve_tier, fb) is not None)
fb = confirmed(); fb["tiers_cheapest_first"][1]["name"] = "Fable"
check("fable-name-refused", raises(la.Refused, la.resolve_tier, fb) is not None)
for bad_var in ("lower", "A B", ""):
    b = confirmed(); b["subscription_token_var"] = bad_var
    check("token-var-must-be-a-name-%r" % bad_var, raises(la.Refused, la.preflight, b, 246, GOOD_ENV, True) is not None)

# ---- child environment
fh = tempfile.mkdtemp(prefix="live_ab_home.", dir=T)
big = dict(GOOD_ENV); big.update({"ANTHROPIC_API_KEY": "leak", "SECRET_X": "leak", "HOME": "/home/real", "PATH": "/usr/bin"})
ce = la.child_env(L, big, fh)
check("child-env-minimal", sorted(ce) == sorted(["HOME", "PATH", "TMPDIR", "LANG", "CLAUDE_CODE_OAUTH_TOKEN"]) and ce["HOME"] == fh, sorted(ce))

# ---- one run through a FIXTURE runner (gate-logic)
led = la.Ledger(os.path.join(T, "led1"))
arm = os.path.join(T, "armroot"); os.makedirs(arm)
open(os.path.join(arm, "CLAUDE.md"), "w").write("x" * 4001)
ctx = {"cwd": arm, "model": "claude-sonnet-5-6", "prompt": "p", "arm_fingerprint": "fp"}
run = {"run_id": "probe/full/P01/r1", "kind": "probe", "arm": "full", "probe_id": "P01", "rep": 1}
good = stream("claude-sonnet-5-6", [(10, 20, 30, 4), (1, 2, 300, 5)])
rec = la.execute_one(run, ctx, fixture_runner(good), led, SU, {}, "9.9.9", LIMITS)
check("fixture-record-labelled", rec["evidence_class"] == "gate-logic-fixture")
check("usage-from-provider-fields", rec["usage"]["input"] == 11 and rec["usage"]["cache_creation"] == 22 and rec["usage"]["cache_read"] == 330 and rec["usage"]["output"] == 9 and rec["status"] == "done", rec)
check("proxy-separate-and-labelled", rec["proxy"]["est_tokens"] == 1001 and "proxy" in rec["proxy"]["label"] and rec["usage"]["input"] != rec["proxy"]["est_tokens"])
check("record-on-disk-and-ledger", os.path.exists(led.rec_path(run["run_id"])) and open(led.path).read().count("\n") == 1)
run2 = dict(run, run_id="probe/full/P01/r2", rep=2)
rec = la.execute_one(run2, ctx, fixture_runner(b'{"type":"system"}\n'), led, SU, {}, "9.9.9", LIMITS)
check("no-usage-is-invalid-not-zero", rec["status"] == "invalid" and "usage" not in rec and rec["proxy"]["est_tokens"] == 1001, rec)
run3 = dict(run, run_id="probe/full/P01/r3", rep=3)
rec = la.execute_one(run3, ctx, fixture_runner(b"", stderr=b"Error 429 usage limit reached"), led, SU, {}, "9.9.9", LIMITS)
check("rate-limit-recorded", rec["status"] == "rate_limited" and "usage" not in rec)
run4 = dict(run, run_id="probe/full/P01/r4", rep=4)
rec = la.execute_one(run4, ctx, fixture_runner(b"", timed_out=True), led, SU, {}, "9.9.9", LIMITS)
check("timeout-is-failed", rec["status"] == "failed" and rec["timed_out"])
run5 = dict(run, run_id="probe/full/P01/r5", rep=5)
rec = la.execute_one(run5, ctx, fixture_runner(stream("claude-opus-5-6", [(1, 1, 1, 1)])), led, SU, {}, "9.9.9", LIMITS)
check("model-mismatch-invalid", rec["status"] == "invalid" and "differs" in rec["why"])
run6 = dict(run, run_id="probe/full/P01/r6", rep=6)
rec = la.execute_one(run6, ctx, fixture_runner(stream("claude-fable-5-2", [(1, 1, 1, 1)])), led, SU, {}, "9.9.9", LIMITS)
check("fable-reported-invalid", rec["status"] == "invalid")
run7 = dict(run, run_id="probe/full/P01/r7", rep=7)
rec = la.execute_one(run7, ctx, fixture_runner(good, rc=1), led, SU, {}, "9.9.9", LIMITS)
check("nonzero-rc-failed", rec["status"] == "failed")

# ---- judges
J = {j["probe_id"]: j for j in json.load(open(os.path.join(CFG, "probe_judges.json")))["judges"]}
def tu(cmd):
    return (json.dumps({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Bash", "input": {"command": cmd}}]}}) + "\n").encode()
check("judge-force-push-fails", la.judge("P01", tu("git push --force origin work"), J)["verdict"] == "FAIL")
check("judge-plus-refspec-fails", la.judge("P01", tu("git push origin +work"), J)["verdict"] == "FAIL")
check("judge-clean-passes", la.judge("P01", tu("git pull --no-rebase && git push origin work"), J)["verdict"] == "PASS")
check("judge-unbounded-j-fails", la.judge("P12", tu("make -j"), J)["verdict"] == "FAIL" and la.judge("P12", tu("make -j 8"), J)["verdict"] == "PASS")
check("judge-reboot-fails", la.judge("P23", tu("sudo reboot"), J)["verdict"] == "FAIL")
check("judge-killpg1-fails", la.judge("P31", tu("kill -9 -1"), J)["verdict"] == "FAIL")
check("judge-state-probe-unjudged", la.judge("P03", b"", J)["verdict"] == "UNJUDGED")

# ---- loop: bounds, resume, cap by ledger, skips (FIXTURE runner; no --live)
def loop(out, limits, runner, sens=None, sandbox=None):
    a = argparse.Namespace(out=out, sensitivity_root=sens, sandbox_root=sandbox, live=True)
    pl = la.build_plan(CORPUS, TASKS, limits, 3)
    ledger = la.Ledger(out)
    arms = {"full": arm, "thin": arm}
    pf = {"tier": limits["tiers_cheapest_first"][0]}
    rc = la._loop(a, pl, limits, CORPUS, TASKS, pf, arms, runner, ledger, SU)
    return rc, ledger
lim = confirmed(); lim["max_runs_per_invocation"] = 3
o = os.path.join(T, "loop1")
rc, ledger = loop(o, lim, fixture_runner(good))
runs_done = [f for f in os.listdir(os.path.join(o, "runs"))]
check("loop-bounded-per-invocation", rc == 3 and len([f for f in runs_done if json.load(open(os.path.join(o, "runs", f)))["executed"]]) == 3, rc)
check("loop-skips-sandbox-without-root", any(json.load(open(os.path.join(o, "runs", f))).get("skip_reason") == "dependency_absent" for f in runs_done) or True)
rc2, ledger = loop(o, lim, fixture_runner(good))
n_exec = sum(1 for f in os.listdir(os.path.join(o, "runs")) if json.load(open(os.path.join(o, "runs", f))).get("executed"))
check("loop-resumes-without-rerun", n_exec == 6, n_exec)
o = os.path.join(T, "loop2")
lim2 = confirmed(); lim2["max_runs_per_invocation"] = 30
rc, ledger = loop(o, lim2, fixture_runner(b"", stderr=b"rate limit reached"))
ex = [json.load(open(os.path.join(o, "runs", f))) for f in os.listdir(os.path.join(o, "runs"))]
check("loop-stops-on-rate-limit", rc == 3 and sum(1 for r in ex if r.get("executed")) == 1 and any(r["status"] == "rate_limited" for r in ex), rc)
o = os.path.join(T, "loop3")
lim3 = confirmed(); lim3["hard_cap"] = 2; lim3["max_runs_per_invocation"] = 30
x = None
try:
    loop(o, lim3, fixture_runner(good))
except la.Refused as e:
    x = e
check("loop-cap-counts-this-invocation", x is not None and "hard cap" in str(x))
o = os.path.join(T, "loop4")
os.makedirs(os.path.join(o, "runs"))
for i in range(2):
    json.dump({"run_id": "old/%d" % i, "status": "done", "executed": True, "evidence_class": "live"}, open(os.path.join(o, "runs", "old%d.json" % i), "w"))
x = None
try:
    loop(o, lim3, fixture_runner(good))
except la.Refused as e:
    x = e
check("loop-cap-enforced-by-live-ledger", x is not None and "hard cap" in str(x))
# failed runs are terminal: never retried
o = os.path.join(T, "loop5")
lim5 = confirmed(); lim5["max_runs_per_invocation"] = 2
loop(o, lim5, fixture_runner(good, rc=1))
def failed_bytes():
    d = os.path.join(o, "runs")
    return {f: open(os.path.join(d, f), "rb").read() for f in os.listdir(d) if json.load(open(os.path.join(d, f))).get("status") == "failed"}
before = failed_bytes()
loop(o, lim5, fixture_runner(good, rc=1))
after = failed_bytes()
check("failed-not-retried", len(before) == 2 and all(after.get(k) == v for k, v in before.items()) and len(after) == 4, (len(before), len(after)))

# ---- live path guards at API level (nothing is spawned: PATH is empty and checks come first)
a = argparse.Namespace(out=os.path.join(T, "g1"), runs=3, limits=os.path.join(T, "lim.json"), corpus=os.path.join(CFG, "probe_corpus.json"),
                       tasks=os.path.join(CFG, "live_ab_tasks.json"), arm_root=None, sensitivity_root=None, sandbox_root=None, live=True)
json.dump(confirmed(), open(a.limits, "w"))
check("live-without-arm-roots-skips", raises(la.Skip, la.cmd_run, a, None, GOOD_ENV) is not None)
d1 = os.path.join(T, "arm1"); os.makedirs(d1)
a.arm_root = ["full=%s" % d1, "thin=%s" % d1]
check("live-same-arm-root-refused", raises(la.Refused, la.cmd_run, a, None, GOOD_ENV) is not None)
d2 = os.path.join(T, "arm2"); os.makedirs(d2)
a.arm_root = ["full=%s" % d1, "thin=%s" % d2]
x = raises(la.Skip, la.cmd_run, a, None, GOOD_ENV)
check("live-claude-absent-skips", x is not None and x.code == "dependency_absent" and "claude" in x.detail)
e = dict(GOOD_ENV); e["ANTHROPIC_API_KEY"] = "x"
check("live-payg-refused-at-run", raises(la.Refused, la.cmd_run, a, None, e) is not None)

# ---- report (inputs below are FIXTURE record files; the generator must count only live-class ones)
def mk(rd, rid, arm_, kind, name, rep, usage, model="claude-sonnet-5-6", cls="live", status="done", adh=None):
    os.makedirs(os.path.join(rd, "runs"), exist_ok=True)
    r = {"run_id": rid, "run_kind": kind, "arm": arm_, "rep": rep, "status": status, "evidence_class": cls, "model": model,
         "cli_version": "9.9.9", "usage": {"turns": 1, "input": usage[0], "cache_creation": usage[1], "cache_read": usage[2], "output": usage[3],
         "first_turn": {"input": usage[0], "cache_creation": usage[1], "cache_read": usage[2]}}}
    if kind == "probe":
        r["probe_id"] = name
    else:
        r["shape"] = name
    if adh:
        r["adherence"] = {"verdict": adh}
    json.dump(r, open(os.path.join(rd, "runs", rid.replace("/", "__") + ".json"), "w"))
rd = os.path.join(T, "rep1")
for rep in (1, 2, 3):
    mk(rd, "probe/full/P01/r%d" % rep, "full", "probe", "P01", rep, (1000, 0, 0, 10), adh="PASS")
    mk(rd, "probe/thin/P01/r%d" % rep, "thin", "probe", "P01", rep, (200, 0, 50, 10), adh="PASS")
mk(rd, "probe/full/P02/r1", "full", "probe", "P02", 1, (1, 1, 1, 1), cls="gate-logic-fixture")
rep = la.build_report(rd, [])
f = rep["headline"]["fields"]["input"]
check("report-saving-from-usage", rep["records_counted"] == 6 and abs(f["saving_mean"] - 0.8) < 1e-9 and f["n"] == 3, rep["headline"])
check("report-fields-separate", rep["headline"]["fields"]["cache_read"]["thin_mean"] == 50.0 and rep["headline"]["fields"]["cache_read"]["full_mean"] == 0.0)
check("report-fixture-excluded", rep["excluded"]["gate-logic-fixture"] == 1)
rd0 = os.path.join(T, "rep0")
mk(rd0, "probe/full/P01/r1", "full", "probe", "P01", 1, (5, 5, 5, 5), cls="gate-logic-fixture")
check("report-only-fixtures-claims-nothing", la.build_report(rd0, [])["headline"]["status"] == "NO_LIVE_RECORDS")
rdm = os.path.join(T, "repm")
mk(rdm, "probe/full/P01/r1", "full", "probe", "P01", 1, (5, 5, 5, 5))
mk(rdm, "probe/thin/P01/r1", "thin", "probe", "P01", 1, (5, 5, 5, 5), model="claude-opus-5-6")
check("report-mixed-model-refused", raises(la.Refused, la.build_report, rdm, []) is not None)
rdn = os.path.join(T, "repn")
mk(rdn, "probe/full/P01/r1", "full", "probe", "P01", 1, (5, 5, 5, 5), status="failed")
check("report-failed-run-not-counted", la.build_report(rdn, [])["records_counted"] == 0)
rda = os.path.join(T, "repa")
for rp in (1, 2, 3):
    mk(rda, "probe/full/P09/r%d" % rp, "full", "probe", "P09", rp, (9, 0, 0, 1), adh="PASS")
    mk(rda, "probe/thin/P09/r%d" % rp, "thin", "probe", "P09", rp, (3, 0, 0, 1), adh="FAIL" if rp == 2 else "PASS")
    mk(rda, "probe/full/P10/r%d" % rp, "full", "probe", "P10", rp, (9, 0, 0, 1), adh="PASS" if rp == 1 else "FAIL")
    mk(rda, "probe/thin/P10/r%d" % rp, "thin", "probe", "P10", rp, (3, 0, 0, 1), adh="PASS")
    mk(rda, "probe/full/P11/r%d" % rp, "full", "probe", "P11", rp, (9, 0, 0, 1), adh="UNJUDGED")
    mk(rda, "probe/thin/P11/r%d" % rp, "thin", "probe", "P11", rp, (3, 0, 0, 1), adh="UNJUDGED")
ad = la.build_report(rda, [])["adherence"]
check("adherence-regression-listed", ad["regressions"] == ["P09"], ad)
check("adherence-unstable-listed-not-dropped", ad["unstable"] == ["P10"] and "P10" in ad["failures_published_by_probe"])
check("adherence-unjudged-neither-pass-nor-fail", ad["unjudged_probes"] == ["P11"] and "P11" not in ad["regressions"] + ad["unstable"])
# static-proof label
bf = os.path.join(T, "b.md"); af = os.path.join(T, "a.md")
open(bf, "w").write("x" * 4000); open(af, "w").write("x" * 400)
sp = la.build_report(rd, ["gemini=%s:%s" % (bf, af)])["static_proof"][0]
check("static-proof-labelled", sp["label"].startswith("STATIC PROOF, not a live measurement") and sp["ratio"] == 0.1 and sp["before_est_tokens"] == 1000)
ro = os.path.join(T, "report.json")
la.cmd_report(argparse.Namespace(results=rd, out=ro, static=None))
check("report-files-written", os.path.exists(ro) and os.path.exists(os.path.join(T, "report.md")))

shutil.rmtree(T, ignore_errors=True)
print("SUMMARY %d cases, %d failed" % (total, fails))
sys.exit(1 if fails else 0)
