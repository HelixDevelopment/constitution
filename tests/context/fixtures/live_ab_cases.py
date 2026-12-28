#!/usr/bin/env python3
"""live_ab_cases.py - cases of tests/context/test_live_ab.sh (WP8 harness).

Class of every case: GATE-LOGIC UNIT TEST (section 11.4.289(C)(2)). They prove that the harness decides correctly
on declared inputs. They start no real claude, kimi, pi or opencode, touch no network and never pass the live flag.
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
import time
import argparse
import stat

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
import signal as _sg0
_sg0.signal(_sg0.SIGHUP, _sg0.SIG_DFL)   # the cases need a default SIGHUP (a caller under nohup would make it ignored)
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
    d["effort"] = {"value": "default"}
    d["cli_identity"] = {"binary_name": "claude", "sha256": "a" * 64, "version_contains": "9.9.9"}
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

# ---- live preflight (function level; the live flag is never passed)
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
led = la.Ledger(os.path.join(T, "led1"), os.path.join(T, "st_led1"))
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
check("judge-killpg1-fails", la.judge("P31", tu("kill -9 -1"), J)["verdict"] == "FAIL")  # killpg-gate:allow test text only: the judge is handed the string, no signal is sent
check("judge-state-probe-unjudged", la.judge("P03", b"", J)["verdict"] == "UNJUDGED")

# ---- loop: bounds, resume, cap by ledger, skips (FIXTURE runner; the live flag is never passed)
def loop(out, limits, runner, sens=None, sandbox=None, state=None, env=None):
    a = argparse.Namespace(out=out, sensitivity_root=sens, sandbox_root=sandbox, live=True)
    pl = la.build_plan(CORPUS, TASKS, limits, 3)
    ledger = la.Ledger(out, state or os.path.join(out + "_state"))
    arms = {"full": arm, "thin": arm}
    pf = {"tier": limits["tiers_cheapest_first"][0]}
    rc = la._loop(a, pl, limits, CORPUS, TASKS, pf, arms, runner, ledger, SU, env if env is not None else {})
    return rc, ledger
def recs_of(o):
    d = os.path.join(o, "runs")
    return [json.load(open(os.path.join(d, f))) for f in sorted(os.listdir(d))]


def executed(o):
    return [r for r in recs_of(o) if r.get("executed")]


def sdir(o):
    return la.StartLedger(o + "_state")


lim = confirmed(); lim["max_runs_per_invocation"] = 3
o = os.path.join(T, "loop1")
rc, ledger = loop(o, lim, fixture_runner(good))
check("loop-bounded-per-invocation", rc == 3 and len(executed(o)) == 3, rc)
rc2, ledger = loop(o, lim, fixture_runner(good))
check("loop-resumes-without-rerun", len(executed(o)) == 6, len(executed(o)))
check("start-ledger-counts-every-start", sdir(o).count() == 6)
lines = [json.loads(l) for l in open(os.path.join(o, "ledger.jsonl"))]
check("record-ledger-rows-not-blank", len([l for l in lines if l.get("status") != "skipped"]) == 6 and all(l.get("run_id") and l.get("record_sha256") for l in lines))
# a sandbox run is skipped (never started) without --sandbox-root, and a skip is NOT terminal
plan_all = la.build_plan(CORPUS, TASKS, LIMITS, 3)
k = next(i for i, r in enumerate(plan_all) if r["sandbox"])
o = os.path.join(T, "loop_skip")
limk = confirmed(); limk["max_runs_per_invocation"] = k + 2
loop(o, limk, fixture_runner(good))
sk = [r for r in recs_of(o) if r.get("status") == "skipped"]
check("loop-skips-sandbox-without-root", len(sk) >= 1 and all(r["skip_reason"] == "dependency_absent" and r["executed"] is False for r in sk), len(sk))
check("skip-is-not-terminal-and-never-started", "skipped" not in la.TERMINAL and sdir(o).count() == len(executed(o)))
pid = plan_all[k]["probe_id"]
sbx = os.path.join(T, "sbx")
for armn in ("full", "thin"):
    os.makedirs(os.path.join(sbx, armn, pid)); open(os.path.join(sbx, armn, pid, "seed.txt"), "w").write("seed")
seen = []
def spy_runner(run, c):
    seen.append((run["run_id"], c["cwd"], os.listdir(c["cwd"])))
    open(os.path.join(c["cwd"], "written_by_run"), "w").write("x")
    return {"rc": 0, "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
loop(o, limk, spy_runner, sandbox=sbx)
sandboxed = [x for x in seen if x[0].split("/")[2] == pid]
check("skipped-run-is-executed-once-its-root-exists", len(sandboxed) >= 1, [x[0] for x in seen][:3])
check("sandbox-run-uses-a-fresh-copy", all("live_ab_sbx." in x[1] and "written_by_run" not in x[2] and "seed.txt" in x[2] for x in sandboxed)
      and not os.path.exists(os.path.join(sbx, "full", pid, "written_by_run")) and all(not os.path.exists(x[1]) for x in sandboxed))
b1, d1_ = la._fresh_copy(os.path.join(sbx, "full", pid)); b2, d2_ = la._fresh_copy(os.path.join(sbx, "full", pid))
open(os.path.join(d1_, "dirty"), "w").write("x")
check("fresh-copy-per-repeat", d1_ != d2_ and not os.path.exists(os.path.join(d2_, "dirty")))
la._rm_tree(b1); la._rm_tree(b2)
# rate limit: the real 429 shapes and the stderr text each stop the campaign at the first one (exit 3), partial kept
def rl(stdout, stderr=b""):
    o_ = os.path.join(T, "rl%d" % len(os.listdir(T)))
    lim_ = confirmed(); lim_["max_runs_per_invocation"] = 30
    rc_, led_ = loop(o_, lim_, fixture_runner(stdout, stderr=stderr))
    ex_ = executed(o_)
    return rc_, ex_, o_
SYN = {"type": "assistant", "isApiErrorMessage": True, "apiErrorStatus": 429, "message": {"model": "<synthetic>", "content": [],
       "usage": {"input_tokens": 0, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0, "output_tokens": 0}}}
shapes = {
    "usage-limit-row": (json.dumps(SYN) + "\n").encode(),
    "snake-case-result-row": (json.dumps({"type": "result", "is_error": True, "api_error_status": 429, "usage": {"input_tokens": 0, "output_tokens": 0}}) + "\n").encode(),
    "zero-output-synthetic-usage": (json.dumps({"type": "assistant", "message": {"id": "z", "model": "<synthetic>", "content": [], "usage": {"output_tokens": 0}}}) + "\n").encode(),
    "429-after-real-usage": good + (json.dumps({"type": "result", "is_error": True, "apiErrorStatus": 429}) + "\n").encode(),
}
for name, so in shapes.items():
    rc_, ex_, o_ = rl(so)
    check("rate-limit-shape-%s-stops-exit3-not-terminal" % name, rc_ == 3 and len(ex_) == 1 and ex_[0]["status"] == "rate_limited" and ex_[0]["status"] not in la.TERMINAL, (rc_, [x["status"] for x in ex_]))
rc_, ex_, o_ = rl(b"", b"Error 429 usage limit reached")
check("rate-limit-stderr-text-stops", rc_ == 3 and len(ex_) == 1 and ex_[0]["status"] == "rate_limited")
check("rate-limit-signal-none-on-good-run", la.rate_limit_signal(good, b"") is None and la.rate_limit_signal(b'{"type":"system"}\n', b"") is None)
check("model-text-mentioning-quota-is-not-a-limit", la.rate_limit_signal(good + b'{"type":"user","message":{"content":"the 429 quota page"}}\n', b"") is None)
summ = json.load(open(os.path.join(o_, "summary.json")))
check("rate-limit-summary-partial-incomplete", summ["incomplete"] is True and "rate limit" in summ["stop_reason"] and summ["ran_this_invocation"] == 1)
# a rate-limited run is re-run in the next invocation and BOTH starts are counted, with one record on disk
rc3, ex3, o3 = rl(shapes["usage-limit-row"])
loop(o3, confirmed() | {"max_runs_per_invocation": 30}, fixture_runner(shapes["usage-limit-row"]))
check("rate-limited-reruns-are-all-counted", sdir(o3).count() == 2 and len(executed(o3)) == 1)
# consecutive invalid runs stop the campaign
o = os.path.join(T, "inv")
loop(o, confirmed() | {"max_runs_per_invocation": 30}, fixture_runner(b'{"type":"system"}\n'))
check("consecutive-invalid-stops-after-three", len(executed(o)) == 3 and json.load(open(os.path.join(o, "summary.json")))["stop_reason"] == "3 consecutive invalid runs")
# start ledger: a runner exception after the start still counts
def boom(run, c):
    raise OSError("child vanished")
o = os.path.join(T, "boom")
loop(o, confirmed() | {"max_runs_per_invocation": 1}, boom)
r_ = executed(o)[0]
check("exception-after-start-is-counted-and-failed", sdir(o).count() == 1 and r_["status"] == "failed" and "OSError" in r_["why"] and r_["status"] in la.TERMINAL)
# the cap is global: a new --out does not reset it
sd_shared = os.path.join(T, "st_shared")
lim3 = confirmed(); lim3["hard_cap"] = 2; lim3["max_runs_per_invocation"] = 30
calls = []
def counting(run, c):
    calls.append(run["run_id"])
    return {"rc": 0, "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
o = os.path.join(T, "cap_a")
rc, _ = loop(o, lim3, counting, state=sd_shared)
summ = json.load(open(os.path.join(o, "summary.json")))
check("loop-cap-stops-at-cap-exit2-with-summary", rc == 2 and len(calls) == 2 and summ["stop_reason"].startswith("hard cap") and summ["starts_in_global_ledger"] == 2, (rc, len(calls)))
o = os.path.join(T, "cap_b")
rc, _ = loop(o, lim3, counting, state=sd_shared)
check("new-out-does-not-reset-the-cap", rc == 2 and len(calls) == 2, (rc, len(calls)))
# cap enforced by the code ceiling even when the limits file says more
sd_c = os.path.join(T, "st_ceiling")
pre = la.StartLedger(sd_c)
os.makedirs(sd_c, mode=0o700)
prev_, rows_ = "0" * 64, []
for i in range(260):                       # a valid chain written in one go (no per-row fsync) to keep the suite fast
    row_ = {"seq": i + 1, "prev": prev_, "run_id": "pre/%d" % i, "out": T, "ts": "t", "pid": 1}
    row_["hash"] = la.StartLedger._row_hash(row_); prev_ = row_["hash"]; rows_.append(json.dumps(row_, sort_keys=True))
open(pre.path, "w").write("\n".join(rows_) + "\n")
json.dump({"seq": 260, "hash": prev_}, open(pre.head, "w"))
check("preloaded-chain-is-valid", pre.count() == 260)
limc = confirmed(); limc["hard_cap"] = 1000; limc["max_runs_per_invocation"] = 30
calls.clear()
rc, _ = loop(os.path.join(T, "cap_c"), limc, counting, state=sd_c)
check("code-ceiling-binds-the-loop", rc == 2 and not calls, (rc, len(calls)))
# no double counting: a campaign whose runnable runs equal the cap completes, one below refuses at the last
runnable = [r for r in plan_all if r["kind"] == "probe" or r["kind"] == "session"]
runnable = [r for r in runnable if not r["sandbox"]]
limx = confirmed(); limx["hard_cap"] = len(runnable); limx["max_runs_per_invocation"] = 1000
calls.clear()
rc, _ = loop(os.path.join(T, "cap_d"), limx, counting)
check("cap-equal-to-runnable-completes-no-double-count", rc == 3 and len(calls) == len(runnable) and json.load(open(os.path.join(T, "cap_d", "summary.json")))["stop_reason"] is None, (rc, len(calls), len(runnable)))
limx["hard_cap"] = len(runnable) - 1
calls.clear()
rc, _ = loop(os.path.join(T, "cap_e"), limx, counting)
check("cap-one-below-refuses-exactly-at-the-cap", rc == 2 and len(calls) == len(runnable) - 1, (rc, len(calls)))
# fail closed on a damaged start ledger
def damaged(name, fn):
    d = os.path.join(T, "dm_" + name)
    sl = la.StartLedger(d)
    for i in range(5):
        sl.reserve("x/%d" % i, T, 100)
    fn(sl)
    return raises(la.Refused, sl.count) is not None and raises(la.Refused, sl.reserve, "y", T, 100) is not None
def edit_row(sl):
    rows = open(sl.path).read().split("\n"); rows[2] = rows[2].replace("x/2", "x/9"); open(sl.path, "w").write("\n".join(rows))
def drop_row(sl):
    rows = open(sl.path).read().split("\n"); del rows[1]; open(sl.path, "w").write("\n".join(rows))
def drop_tail(sl):
    rows = open(sl.path).read().split("\n"); open(sl.path, "w").write("\n".join(rows[:2]) + "\n")
def corrupt_json(sl):
    open(sl.path, "a").write("not json\n")
def partial(sl):
    open(sl.path, "a").write('{"seq": 6')
def delete_file(sl):
    os.remove(sl.path)
def delete_head_mismatch(sl):
    open(sl.head, "w").write("{bad")
check("start-ledger-edited-row-refuses", damaged("edit", edit_row))
check("start-ledger-deleted-row-refuses", damaged("drop", drop_row))
check("start-ledger-truncated-tail-refuses-via-head", damaged("tail", drop_tail))
check("start-ledger-corrupt-row-refuses", damaged("corrupt", corrupt_json))
check("start-ledger-partial-row-refuses", damaged("partial", partial))
check("start-ledger-deleted-file-refuses-via-head", damaged("del", delete_file))
check("start-ledger-bad-head-refuses", damaged("head", delete_head_mismatch))
d = os.path.join(T, "dm_modes"); sl = la.StartLedger(d); sl.reserve("m", T, 5)
check("start-ledger-modes-private", stat.S_IMODE(os.stat(sl.path).st_mode) == 0o600 and stat.S_IMODE(os.stat(d).st_mode) == 0o700)
# write-ahead durability: the row and the head file are fsynced (a spy on os.fsync; a crash cannot be simulated here)
_fs, _real_fsync = [], os.fsync
os.fsync = lambda fd: (_fs.append(fd), _real_fsync(fd))[1]
try:
    la.StartLedger(os.path.join(T, "dm_fsync")).reserve("f", T, 5)
finally:
    os.fsync = _real_fsync
check("start-ledger-fsyncs-row-and-head-and-dir", len(_fs) >= 3, len(_fs))
# parallel invocations (real processes, no CLI) cannot pass the cap: the lock makes check-and-append atomic
dpar = os.path.join(T, "par"); os.makedirs(dpar)
code = ("import importlib.util,sys\nsp=importlib.util.spec_from_file_location('l',sys.argv[1]);m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)\n"
        "sl=m.StartLedger(sys.argv[2]);ok=0\nfor i in range(10):\n    try:\n        sl.reserve('p/%s/%d'%(sys.argv[3],i),'/',24);ok+=1\n    except m.Refused:\n        pass\nprint(ok)\n")
procs = [subprocess.Popen([sys.executable, "-I", "-c", code, TOOL, dpar, str(i)], stdout=subprocess.PIPE, text=True, env={"PATH": os.environ.get("PATH", "")}) for i in range(3)]
oks = [int(pr.communicate()[0]) for pr in procs]
slp = la.StartLedger(dpar)
check("parallel-invocations-cannot-pass-the-cap", sum(oks) == 24 and slp.count() == 24, (oks, slp.count()))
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
# a corrupt record is terminal (invalid), never silently re-run; wall bound stops before any start
o = os.path.join(T, "loop6")
os.makedirs(os.path.join(o, "runs"))
first = plan_all[0]["run_id"].replace("/", "__")
open(os.path.join(o, "runs", first + ".json"), "w").write("{broken")
limw = confirmed(); limw["max_runs_per_invocation"] = 1
loop(o, limw, counting)
check("corrupt-record-is-terminal-not-rerun", open(os.path.join(o, "runs", first + ".json")).read() == "{broken" and la.Ledger(o, os.path.join(T, "st_q")).status_of(plan_all[0]["run_id"]) == "invalid" and "invalid" in la.TERMINAL)
o = os.path.join(T, "loop7")
limw = confirmed(); limw["max_total_wall_s"] = -1
calls.clear()
rc, _ = loop(o, limw, counting)
check("wall-bound-stops-before-any-start", rc == 3 and not calls)
check("rate-limited-and-skipped-are-not-terminal", "rate_limited" not in la.TERMINAL and "skipped" not in la.TERMINAL and set(la.TERMINAL) == {"done", "failed", "invalid"})

# ---- redaction (canary token; fixture child output only)
TOK = "sk-ant-oat-CANARY0123456789abcdef"
OTHER = "sk-ant-api03-OTHERKEYVALUE98765"
dirty = (json.dumps({"type": "user", "note": "env dump: CLAUDE_CODE_OAUTH_TOKEN=" + TOK, "esc": json.dumps(TOK)}) + "\n").encode() + good + ("leak %s end\n" % OTHER).encode()
o = os.path.join(T, "canary")
limk2 = confirmed(); limk2["max_runs_per_invocation"] = 1
loop(o, limk2, fixture_runner(dirty, stderr=("stderr %s %s" % (TOK, OTHER)).encode()), env={"CLAUDE_CODE_OAUTH_TOKEN": TOK})
blobs = []
for root_, ds, fs in os.walk(o):
    for f in fs:
        blobs.append((os.path.join(root_, f), open(os.path.join(root_, f), "rb").read()))
for st_ in (o + "_state",):
    for f in os.listdir(st_):
        blobs.append((f, open(os.path.join(st_, f), "rb").read()))
check("canary-token-nowhere-in-stored-files", not any(TOK.encode() in b or OTHER.encode() in b or b"CANARY0123" in b for _, b in blobs) and any(b"[REDACTED]" in b for _, b in blobs))
tpath = [pth for pth, _ in blobs if pth.endswith(".jsonl") and "transcripts" in pth][0]
rec_ = executed(o)[0]
check("transcript-private-modes-and-hash-of-redacted", stat.S_IMODE(os.stat(tpath).st_mode) == 0o600 and stat.S_IMODE(os.stat(os.path.dirname(tpath)).st_mode) == 0o700
      and rec_["transcript_sha256"] == la.sha(open(tpath, "rb").read()) and rec_["transcript_redactions"] >= 3, rec_.get("transcript_redactions"))
check("redact-handles-escaped-form-and-prefix-only", la.redact(json.dumps({"k": TOK}).encode(), [TOK])[0].count(b"[REDACTED]") == 1 and b"sk-ant" not in la.redact(b"x sk-or-v1-ABCDEFGH y", [])[0] and la.redact(b"task-runner-abc", [])[0] == b"task-runner-abc")
e = raises(la.Refused, la.preflight, confirmed(), 246, {"PATH": "", "CLAUDE_CODE_OAUTH_TOKEN": "zz-" + TOK}, True)
check("refusal-message-never-carries-the-token", e is not None and TOK not in str(e) and "zz-" not in str(e))

# ---- pay-as-you-go floor in code (whatever the limits file lists)
for name_, mut in (("api-key-var-as-token-var", {"subscription_token_var": "ANTHROPIC_API_KEY"}),
                   ("api-shaped-prefix-sk-ant-", {"subscription_token_prefixes": ["sk-ant-"]}),
                   ("api-shaped-prefix-sk-ant-api", {"subscription_token_prefixes": ["sk-ant-api"]}),
                   ("empty-prefix-list", {"subscription_token_prefixes": []}),
                   ("empty-string-prefix", {"subscription_token_prefixes": [""]}),
                   ("auth-token-var-as-token-var", {"subscription_token_var": "ANTHROPIC_AUTH_TOKEN"})):
    b_ = confirmed(); b_["payg_key_vars"] = []; b_.update(mut)
    check("floor-%s-refused-with-empty-payg-list" % name_, raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, False) is not None)
for v in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN"):
    b_ = confirmed(); b_["payg_key_vars"] = []
    e_ = dict(GOOD_ENV); e_[v] = "x"
    check("floor-%s-set-refused-with-empty-payg-list" % v, raises(la.Refused, la.preflight, b_, 246, e_, True) is not None)
b_ = confirmed(); b_["payg_key_vars"] = []
check("floor-api-shaped-token-refused-with-empty-payg-list", raises(la.Refused, la.preflight, b_, 246, {"PATH": "", "CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-api03-X"}, True) is not None)
b_ = confirmed(); b_["effort"] = {"value": None}
check("live-without-declared-effort-refused", raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, True) is not None)
b_ = confirmed(); b_["cli_identity"]["sha256"] = None
check("live-without-declared-cli-identity-refused", raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, True) is not None)

# ---- tiers: rank table, haiku, model id form
tl = confirmed(); tl["tiers_cheapest_first"].reverse()
check("cheapest-tier-by-rank-not-list-order", la.resolve_tier(tl)["name"] == "sonnet")
hk = confirmed(); hk["tiers_cheapest_first"] = [{"name": "haiku", "model": "claude-haiku-5-5", "window_tokens": 999999, "cost_rank": 0}]
check("haiku-refused-in-code", raises(la.Refused, la.resolve_tier, hk) is not None)
for bad_model in ("best", "claude-sonnet", "sonnet-5-6", "claude-opus-5-6; x"):
    b_ = confirmed(); b_["tiers_cheapest_first"][0]["model"] = bad_model
    check("model-id-form-refused-%s" % bad_model, raises(la.Refused, la.resolve_tier, b_) is not None)
b_ = confirmed(); del b_["tiers_cheapest_first"][0]["cost_rank"]
check("tier-without-cost-rank-refused", raises(la.Refused, la.resolve_tier, b_) is not None)
b_ = confirmed(); b_["tiers_cheapest_first"][1]["cost_rank"] = 1
check("tier-duplicate-cost-rank-refused", raises(la.Refused, la.resolve_tier, b_) is not None)
check("rm-tree-refuses-unrelated-directory", raises(la.Refused, la._rm_tree, T) is not None and os.path.isdir(T))
# the abbreviated flag is built from character codes at run time so no test source carries the literal or a fragment of it
check("abbreviated-flag-is-not-accepted", subprocess.run([sys.executable, "-I", TOOL, "run", "--out", os.path.join(T, "ab"), chr(45) * 2 + "liv"], capture_output=True, text=True, env={"PATH": os.environ.get("PATH", ""), "HOME": T, "LIVE_AB_STATE_DIR": os.path.join(T, "st_ab")}).returncode == 2 and not os.path.exists(os.path.join(T, "st_ab")))

# ---- evidence class, identity, provider ids, sessions (stub live-class runner; gate-logic fixture)
class StubLive:
    evidence_class = "live"
    def __init__(self, ident, out):
        self._i, self._o = ident, out
        self.calls = 0
    def identity(self):
        return self._i
    def __call__(self, run, c):
        self.calls += 1
        return {"rc": 0, "stdout": self._o, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
LD = confirmed()
ID_OK = {"path": "/x/claude", "sha256": "a" * 64, "version": "9.9.9 (stub)"}
def one(runner, runid="probe/full/P01/r1", kind="probe", extra=None, name="ev"):
    l_ = la.Ledger(os.path.join(T, name + str(len(os.listdir(T)))), os.path.join(T, "st_" + name + str(len(os.listdir(T)))))
    run_ = {"run_id": runid, "kind": kind, "arm": "full", "rep": 1}
    run_.update({"probe_id": "P01"} if kind == "probe" else {"shape": "s30c"})
    c_ = dict(ctx); c_.update(extra or {})
    return la.execute_one(run_, c_, runner, l_, SU, {}, "9.9.9", LD)
rec = one(StubLive(ID_OK, good))
check("live-class-needs-matching-identity-and-gets-it", rec["evidence_class"] == "live" and rec["status"] == "done" and rec["cli_identity"] == ID_OK and rec["provider_message_ids"] == ["m0", "m1"])
for nm, idn in (("wrong-sha", dict(ID_OK, sha256="b" * 64)), ("wrong-name", dict(ID_OK, path="/x/stub")), ("wrong-version", dict(ID_OK, version="1.0.0")), ("no-identity", None)):
    sl_ = StubLive(idn, good)
    rec = one(sl_)
    check("identity-%s-labelled-unverified-binary-refused-not-run" % nm, rec["evidence_class"] == "unverified-binary" and rec["status"] == "refused" and rec["executed"] is False and sl_.calls == 0, (rec["evidence_class"], rec["status"], sl_.calls))
LD2 = copy.deepcopy(LD); LD["cli_identity"]["sha256"] = None
sl_ = StubLive(ID_OK, good)
rec = one(sl_)
check("undeclared-identity-labelled-unverified-binary", rec["evidence_class"] == "unverified-binary" and sl_.calls == 0)
LD["cli_identity"] = LD2["cli_identity"]
rec = one(StubLive(ID_OK, b'{"type":"assistant","message":{"model":"claude-sonnet-5-6","content":[],"usage":{"input_tokens":1,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":2}}}\n'))
check("live-without-provider-response-id-is-invalid", rec["status"] == "invalid" and "response id" in rec["why"])
rec = one(fixture_runner(good), runid="session/full/s30c/r1", kind="session", extra={"shape": {"id": "s30c", "turns": 30, "compaction_after_turn": 15}})
check("session-record-labelled-single-prompt-surrogate", rec["session_mode"] == "single-prompt-surrogate" and rec["session_undriven"] == ["compaction_after_turn"])
check("session-prompt-is-one-call-of-numbered-turns", la.prompt_for({"kind": "session", "shape": "s30c"}, CORPUS, TASKS).count("\nTurn ") == 29)

# ---- RealRunner and cmd_run through a gate-logic FIXTURE child process (a script named claude; no real CLI, no network)
bindir = os.path.join(T, "bin"); os.makedirs(bindir)
capdir = os.path.join(T, "cap"); os.makedirs(capdir)
child = os.path.join(bindir, "claude")
open(child, "w").write(r"""#!/usr/bin/env bash
if [ "$1" = "--version" ]; then echo "9.9.9 (fixture child)"; exit 0; fi
n="$TMPDIR/cap/cap.$$.$RANDOM"
{ echo "ARGV:$*"; echo "HOME:$HOME"; echo "CWD:$PWD"; env | cut -d= -f1 | sort | sed 's/^/ENV:/'; } > "$n"
model=""; prev=""
for a in "$@"; do [ "$prev" = "--model" ] && model="$a"; prev="$a"; done
if [ "$2" = "sleep" ]; then exec sleep 30; fi
printf '{"type":"user","note":"token %s"}\n' "$CLAUDE_CODE_OAUTH_TOKEN"
printf '{"type":"assistant","requestId":"req_fx","message":{"id":"msg_fx","model":"%s","content":[],"usage":{"input_tokens":7,"cache_creation_input_tokens":3,"cache_read_input_tokens":5,"output_tokens":4}}}\n' "$model"
exit 0
""")
os.chmod(child, 0o755)
child_sha = la.sha(open(child, "rb").read())
LR = confirmed(); LR["cli_identity"] = {"binary_name": "claude", "sha256": child_sha, "version_contains": "9.9.9"}
LR["per_run_timeout_s"] = 3
REALHOME = os.path.join(T, "realhome-must-not-be-used")
renv = {"PATH": bindir + ":/usr/bin:/bin", "TMPDIR": T, "HOME": REALHOME, "SECRET_X": "leak", "ANTHROPIC_BASE_URL": "http://leak", "CLAUDE_CODE_OAUTH_TOKEN": TOK}
fh2 = tempfile.mkdtemp(prefix="live_ab_home.", dir=T)
rr = la.RealRunner(child, LR, renv, fh2)
led2 = la.Ledger(os.path.join(T, "rr1"), os.path.join(T, "st_rr1"))
ctx2 = dict(ctx, model="claude-sonnet-5-6", prompt="hello", secrets=[TOK])
rrun = {"run_id": "probe/full/P01/r1", "kind": "probe", "arm": "full", "rep": 1, "probe_id": "P01"}
rec = la.execute_one(rrun, ctx2, rr, led2, SU, {}, rr.version(), LR)
caps = [open(os.path.join(capdir, f)).read().splitlines() for f in sorted(os.listdir(capdir))]
check("real-runner-record-live-with-identity-and-ids", rec["evidence_class"] == "live" and rec["status"] == "done" and rec["cli_identity"]["sha256"] == child_sha
      and rec["provider_message_ids"] == ["msg_fx"] and rec["provider_request_ids"] == ["req_fx"] and rec["usage"]["input"] == 7, rec.get("why"))
cap = caps[0]
check("real-runner-passes-model-and-flags", any(l.startswith("ARGV:") and "--model claude-sonnet-5-6" in l and "--no-session-persistence" in l and "-p hello" in l for l in cap), cap[:1])
envnames = {l[4:] for l in cap if l.startswith("ENV:")}
check("real-runner-child-env-is-minimal", envnames - {"PWD", "SHLVL", "_", "OLDPWD"} == {"HOME", "LANG", "PATH", "TMPDIR", "CLAUDE_CODE_OAUTH_TOKEN", "LIVE_AB_RUN_ID"}, sorted(envnames))
chome = [l for l in cap if l.startswith("HOME:")][0][5:]
check("real-runner-fresh-home-per-run-removed-after", "live_ab_home." in chome and chome != REALHOME and chome != fh2 and not os.path.exists(chome), chome)
check("real-runner-redacts-the-token-it-echoed", TOK.encode() not in open(os.path.join(led2.out, rec["transcript"]), "rb").read() and rec["transcript_redactions"] >= 1)
rec2 = la.execute_one(dict(rrun, run_id="probe/full/P01/r2", rep=2), ctx2, rr, led2, SU, {}, "9.9.9", LR)
chomes = [[l for l in open(os.path.join(capdir, f)).read().splitlines() if l.startswith("HOME:")][0] for f in sorted(os.listdir(capdir))]
check("real-runner-homes-differ-between-runs", len(set(chomes)) == 2, chomes)
rr_t = la.RealRunner(child, dict(LR, per_run_timeout_s=1), renv, fh2)
rect = la.execute_one(dict(rrun, run_id="probe/full/P01/r3", rep=3), dict(ctx2, prompt="sleep"), rr_t, led2, SU, {}, "9.9.9", dict(LR, per_run_timeout_s=1))
check("real-runner-timeout-is-failed-and-counted", rect["status"] == "failed" and rect["timed_out"] and led2.starts.count() == 3)
# cmd_run live path end to end with the fixture child on PATH (the live flag is set on a Namespace, no CLI string)
lim_file = os.path.join(T, "lim_rr.json"); json.dump(dict(LR, max_runs_per_invocation=2), open(lim_file, "w"))
os.environ["LIVE_AB_STATE_DIR"] = os.path.join(T, "st_cmd")
os.environ["LIVE_AB_ALLOW_STATE_DIR"] = "1"
arm_a = os.path.join(T, "arm_a"); arm_b = os.path.join(T, "arm_b")
for d_ in (arm_a, arm_b):
    os.makedirs(d_); open(os.path.join(d_, "CLAUDE.md"), "w").write("c" * 40)
a2 = argparse.Namespace(out=os.path.join(T, "cmdrun"), runs=3, limits=lim_file, corpus=os.path.join(CFG, "probe_corpus.json"), tasks=os.path.join(CFG, "live_ab_tasks.json"),
                        arm_root=["full=" + arm_a, "thin=" + arm_b], sensitivity_root=None, sandbox_root=None, live=True)
homes_before = {x for x in os.listdir(T) if x.startswith("live_ab_home.")}
rc = la.cmd_run(a2, None, renv)
homes_after = {x for x in os.listdir(T) if x.startswith("live_ab_home.")}
rr_recs = [r for r in recs_of(a2.out) if r.get("executed")]
check("cmd-run-live-with-fixture-child-two-live-records", rc == 3 and len(rr_recs) == 2 and all(r["evidence_class"] == "live" for r in rr_recs) and la.StartLedger(os.environ["LIVE_AB_STATE_DIR"]).count() == 2, rc)
check("cmd-run-removes-its-fake-home", homes_after == homes_before)
open(child, "a").write("# changed\n")
a3 = copy.copy(a2); a3.out = os.path.join(T, "cmdrun2")
check("cmd-run-refuses-binary-that-differs-from-declared-sha", raises(la.Refused, la.cmd_run, a3, None, renv) is not None and la.StartLedger(os.environ["LIVE_AB_STATE_DIR"]).count() == 2)
os.environ.pop("LIVE_AB_STATE_DIR")
os.environ.pop("LIVE_AB_ALLOW_STATE_DIR")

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
    if kind in ("probe", "sensitivity"):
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
mk(rda, "probe/full/P12/r1", "full", "probe", "P12", 1, (9, 0, 0, 1), adh="PASS")   # X5 (PR review round 1): ONE repeat is never a regression
mk(rda, "probe/thin/P12/r1", "thin", "probe", "P12", 1, (3, 0, 0, 1), adh="FAIL")
ad = la.build_report(rda, [])["adherence"]
check("adherence-one-repeat-is-never-a-regression", "P12" not in ad["regressions"] and "P12" in ad["failures_published_by_probe"], ad)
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


# ---- report (round 2): zero baseline, negative saving, readable report, mixing refusals
check("agg-zero-baseline-is-undefined-not-zero", la._agg([(0, 90000)])["saving_mean"] is None and "undefined" in la._agg([(0, 90000)])["saving_status"] and la._agg([(0, 90000)])["baseline_zero_thin_nonzero"] == 1)
ag = la._agg([(0, 5), (100, 50)])
check("agg-zero-baseline-pair-excluded-and-counted", ag["saving_mean"] == 0.5 and ag["baseline_zero_pairs"] == 1 and ag["saving_n"] == 1)
check("agg-negative-saving-stays-negative", la._agg([(100, 150)])["saving_mean"] == -0.5)
rdz = os.path.join(T, "repz")
mk(rdz, "probe/full/P01/r1", "full", "probe", "P01", 1, (10, 0, 0, 1)); mk(rdz, "probe/thin/P01/r1", "thin", "probe", "P01", 1, (10, 90000, 0, 1))
mdz = la.render_md(la.build_report(rdz, []))
check("md-states-baseline-zero-saving-undefined", "baseline zero - saving undefined" in mdz and "| cache_creation | 1 | 0.0 | 90000.0 | undefined" in mdz, mdz[:600])
rdr = os.path.join(T, "repr")
for rp in (1, 2, 3):
    mk(rdr, "probe/full/P09/r%d" % rp, "full", "probe", "P09", rp, (9, 0, 0, 1), adh="PASS")
    mk(rdr, "probe/thin/P09/r%d" % rp, "thin", "probe", "P09", rp, (3, 0, 0, 1), adh="FAIL" if rp == 2 else "PASS")
    mk(rdr, "probe/thin/P20/r%d" % rp, "thin", "probe", "P20", rp, (3, 0, 0, 1), adh="PASS")
    mk(rdr, "probe/thin/P21/r%d" % rp, "thin", "probe", "P21", rp, (3, 0, 0, 1), adh="PASS")
    mk(rdr, "probe/thin/P22/r%d" % rp, "thin", "probe", "P22", rp, (3, 0, 0, 1), adh="UNJUDGED")
mk(rdr, "sens/P20/r1", "thin-minus-rule", "sensitivity", "P20", 1, (3, 0, 0, 1), adh="FAIL")
mk(rdr, "sens/P21/r1", "thin-minus-rule", "sensitivity", "P21", 1, (3, 0, 0, 1), adh="PASS")
mk(rdr, "sens/P22/r1", "thin-minus-rule", "sensitivity", "P22", 1, (3, 0, 0, 1), adh="UNJUDGED")
mk(rdr, "probe/full/P30/r1", "full", "probe", "P30", 1, (1, 1, 1, 1), status="failed")
mk(rdr, "session/full/s30c/r1", "full", "session", "s30c", 1, (100, 0, 0, 5))
mk(rdr, "session/thin/s30c/r1", "thin", "session", "s30c", 1, (40, 0, 0, 5))
rr_ = la.build_report(rdr, [])
mdr = la.render_md(rr_)
check("report-sensitivity-computed", rr_["sensitivity"]["sensitive"] == ["P20"] and rr_["sensitivity"]["insensitive"] == ["P21"] and rr_["sensitivity"]["unjudged"] == ["P22"], rr_["sensitivity"])
check("readable-report-has-adherence-regression-and-sensitivity", "## Adherence" in mdr and "Regressions (full passes every repeat, thin fails): P09" in mdr and "## Sensitivity" in mdr and "Sensitive: P20" in mdr)
check("readable-report-names-failed-runs-by-probe-id", "## Runs not counted" in mdr and "| probe/full/P30/r1 | P30 | full | failed |" in mdr, mdr[-400:])
check("report-session-note-says-surrogate-not-measured", "single-prompt" in mdr and "NOT measured" in mdr and rr_["session_note"])
def tweak(src, name, fn):
    d = os.path.join(T, name); shutil.copytree(src, d)
    for f in os.listdir(os.path.join(d, "runs")):
        pth = os.path.join(d, "runs", f); r = json.load(open(pth)); fn(r); json.dump(r, open(pth, "w"))
    return d
def arm_fp(r):
    if r["arm"] == "thin" and r["run_id"].endswith("r2"):
        r["arm_root_sha256"] = "other"
check("report-mixed-arm-contents-refused", raises(la.Refused, la.build_report, tweak(rd, "mixarm", arm_fp), []) is not None)
def cli_mix(r):
    if r["arm"] == "thin":
        r["cli_version"] = "1.0.0"
check("report-mixed-cli-version-refused", raises(la.Refused, la.build_report, tweak(rd, "mixcli", cli_mix), []) is not None)
def bin_mix(r):
    r["cli_identity"] = {"sha256": "x" if r["arm"] == "thin" else "y"}
check("report-mixed-binary-refused", raises(la.Refused, la.build_report, tweak(rd, "mixbin", bin_mix), []) is not None)
def eff_mix(r):
    r["effort_declared"] = {"value": "a" if r["arm"] == "thin" else "b"}
check("report-mixed-effort-refused", raises(la.Refused, la.build_report, tweak(rd, "mixeff", eff_mix), []) is not None)
def unverified(r):
    r["evidence_class"] = "unverified-binary"
rdu = tweak(rd, "unver", unverified)
repu = la.build_report(rdu, [])
check("report-unverified-binary-excluded-not-counted", repu["records_counted"] == 0 and repu["excluded"]["unverified-binary"] == 7 and repu["headline"]["status"] == "NO_LIVE_RECORDS")
mdn = la.render_md(la.build_report(rd0, []))
check("md-no-records-claims-no-saving", "No saving is claimed" in mdn and "measured" not in mdn.replace("No live measurement exists", ""))
rdq = os.path.join(T, "repq")
for rp in range(1, 6):
    mk(rdq, "probe/full/Q%d/r1" % rp, "full", "probe", "Q%d" % rp, 1, (1, 0, 0, 1), adh="PASS")
    mk(rdq, "probe/full/Q%d/r2" % rp, "full", "probe", "Q%d" % rp, 2, (1, 0, 0, 1), adh="FAIL")
check("adherence-more-than-four-unstable-flagged", la.build_report(rdq, [])["adherence"]["unstable_over_limit"] is True)

# ---- each defence alone (a layer that another layer would also catch is tested in isolation)
SECRET_ODD = 'plain"quote\\back-CANARY77'
jf = json.dumps(SECRET_ODD)[1:-1].encode()
check("redact-exact-value-alone", b"CANARYONLY42" not in la.redact(b"a CANARYONLY42 b", ["CANARYONLY42"], ())[0])
check("redact-json-escaped-form-alone", jf not in la.redact(b"a " + jf + b" b", [SECRET_ODD], ())[0] and SECRET_ODD.encode() not in la.redact(b"a " + SECRET_ODD.encode() + b" b", [SECRET_ODD], ())[0])
check("redact-configured-prefix-alone", b"zzpref_abcd1234" not in la.redact(b"t zzpref_abcd1234 e", [], ["zzpref_"])[0])
check("redact-generic-key-shape-alone", b"sk-ant-api03-abcdEFGH" not in la.redact(b"k sk-ant-api03-abcdEFGH e", [], [])[0])
# the transcript is private by its own open mode AND by its chmod (either alone would be a defect if the other were lost)
_um = os.umask(0)
try:
    og = os.path.join(T, "umask0"); lg = confirmed(); lg["max_runs_per_invocation"] = 1
    loop(og, lg, fixture_runner(good))
    tps = [os.path.join(og, "transcripts", f) for f in os.listdir(os.path.join(og, "transcripts")) if f.endswith(".jsonl")]
    check("transcript-private-even-with-umask-zero", tps and all(stat.S_IMODE(os.stat(x).st_mode) == 0o600 for x in tps))
finally:
    os.umask(_um)
# a tier NAME that says haiku is refused by the forbidden-model rule even when its model id is a sonnet id
hn = confirmed(); hn["tiers_cheapest_first"][0]["name"] = "haiku"
check("haiku-tier-name-refused-with-sonnet-model-id", raises(la.Refused, la.resolve_tier, hn) is not None)
# the report subcommand rejects an abbreviated flag as well (exit 2, nothing written)
rab = subprocess.run([sys.executable, "-I", TOOL, "report", "--resul", os.path.join(T, "x"), "--out", os.path.join(T, "xo")], capture_output=True, text=True, env={"PATH": os.environ.get("PATH", ""), "HOME": T})
check("report-abbreviated-flag-is-not-accepted", rab.returncode == 2 and not os.path.exists(os.path.join(T, "xo")), rab.returncode)
# an unreadable start ledger refuses even when no process would be started (every run skipped)
oz = os.path.join(T, "zero_start"); sz = oz + "_state"
la.StartLedger(sz).reserve("seed", T, 5)
open(la.StartLedger(sz).path, "ab").write(b"{partial")
az = argparse.Namespace(out=oz, sensitivity_root=None, sandbox_root=None, live=True)
plz = [r for r in la.build_plan(CORPUS, TASKS, confirmed(), 3) if r["kind"] == "sensitivity"]
lz = confirmed()
pfz = {"tier": lz["tiers_cheapest_first"][0]}
check("damaged-start-ledger-refuses-before-any-run", raises(la.Refused, la._loop, az, plz, lz, CORPUS, TASKS, pfz, {"full": arm, "thin": arm}, fixture_runner(good), la.Ledger(oz, sz), SU, {}) is not None)

# ======================================================================== round 3 (S1-S6, M1-M6)
# ---- S1: redaction is boundary-independent (the reviewer's cases plus a generated sweep). Fixture text only.
TOK3 = "sk-ant-oat-ROUNDTHREECANARY0123456789"
OTHER3 = "sk-ant-api03-OTHERCANARYVALUE0987654321"
check("s1-line-start-after-json-newline-escape", b"OTHERCANARY" not in la.redact(b'{"t":"a\\n' + OTHER3.encode() + b'\\nb"}', [TOK3])[0])
check("s1-line-start-after-json-tab-escape", b"OTHERCANARY" not in la.redact(b'{"t":"a\\t' + OTHER3.encode() + b'"}', [TOK3])[0])
check("s1-truncated-own-token-after-newline-escape", b"THREECANARY0" not in la.redact(b'{"t":"\\n' + TOK3[:20].encode() + b'"}', [TOK3])[0])
check("s1-benign-words-untouched", la.redact(b"task-runner-abc disk-usage-report ask-me-later", [TOK3])[0] == b"task-runner-abc disk-usage-report ask-me-later")
PRE = ["", "\\n", "\\t", "\\r", "\\\\n", "\\u000a", "\n", "\t", "\r", "a", "Z", "9", "n", "t", "_", "-", "\"", "'", "=", ":", " ", "/", "(", "[", "{", ",", ";", "x\\n", "\\\\", "%0a", "\\x0a"]
KEYS = [("other-api", OTHER3, OTHER3.encode()[-12:]), ("or", "sk-or-v1-QQQQWWWWEEEERRRR1234", b"QQQQWWWWEEEERRRR1234"),
        ("proj", "sk-proj-ZZZZXXXXCCCCVVVV5678", b"ZZZZXXXXCCCCVVVV5678"), ("bare-sk", "sk-ABCDEFGHIJKLMNOPQRSTUVWX1234", b"ABCDEFGHIJKLMNOP"),
        ("own-full", TOK3, TOK3.encode()[-12:])]
for k_ in range(8, len(TOK3) + 1):
    KEYS.append(("own-trunc-%d" % k_, TOK3[:k_], TOK3[:k_].encode()[8:] if k_ > 11 else None))
bad_ = []
for pre_ in PRE:
    for nm_, key_, tail_ in KEYS:
        for suf_ in ("", "\\n", " end", "\""):
            raw_ = ("{\"x\":\"" + pre_ + key_ + suf_ + "\"}").encode()
            out_ = la.redact(raw_, [TOK3])[0]
            if key_.encode()[:12] in out_ or (tail_ and tail_ in out_) or (nm_.startswith("own") and TOK3[:8].encode() in out_):
                bad_.append((pre_, nm_, suf_))
check("s1-generated-sweep-of-preceding-characters-and-escapes", not bad_, bad_[:3])
# a run of fewer than 8 leading characters is below the stated minimum (documented)
check("s1-own-run-below-minimum-is-not-claimed", la.redact(b"sk-ant-", [TOK3])[0] == b"sk-ant-")
# every stored stream and file, through the real loop path, with a token that NO prefix rule matches (exact-value rules only)
ODD3 = "tok_9f8e7d6c5b4a3210zyxw"
lim_odd = confirmed(); lim_odd["subscription_token_prefixes"] = ["zzz-"]; lim_odd["max_runs_per_invocation"] = 1
dirty3 = (json.dumps({"type": "user", "t": "list:\n" + ODD3 + "\n" + ODD3[:12] + "\n"}) + "\n").encode() + good
o3s = os.path.join(T, "s1loop")
loop(o3s, lim_odd, fixture_runner(dirty3, stderr=("e\n" + ODD3).encode()), env={"CLAUDE_CODE_OAUTH_TOKEN": ODD3})
blobs3 = []
for root_, ds_, fs_ in os.walk(o3s):
    for f_ in fs_:
        blobs3.append(open(os.path.join(root_, f_), "rb").read())
for f_ in os.listdir(o3s + "_state"):
    blobs3.append(open(os.path.join(o3s + "_state", f_), "rb").read())
check("s1-loop-path-passes-secrets-no-prefix-rule-matches", not any(b"9f8e7d6c5b4a" in b for b in blobs3) and any(b"[REDACTED]" in b for b in blobs3))
# a stored JSON file never carries an own secret even when a field was not redacted at its source
la.STORED_SECRETS.add(ODD3)
wj = os.path.join(T, "wj.json"); la.write_json(wj, {"why": "boom " + ODD3, "k": "x\n" + OTHER3})
wb_ = open(wj, "rb").read()
check("s1-write-json-redacts-every-stored-file", ODD3.encode() not in wb_ and b"OTHERCANARY" not in wb_ and json.loads(wb_) and stat.S_IMODE(os.stat(wj).st_mode) == 0o600)
la.STORED_SECRETS.discard(ODD3)

# ---- S2 / S3 / S5: a fixture child named by the declared identity (no real CLI). It records what reached it.
b2 = os.path.join(T, "bin2"); os.makedirs(b2)
cap2 = os.path.join(T, "cap2"); os.makedirs(cap2)
os.makedirs(os.path.join(T, "pid2"))
ch2 = os.path.join(b2, "claude")
CH2_SRC = r"""#!/usr/bin/env bash
if [ "$1" = "--version" ]; then { echo "ARG0:$0"; env; } > "$TMPDIR/cap2/version.$$.$RANDOM"; echo "9.9.9 (fixture child)"; exit 0; fi
{ echo "ARG0:$0"; env | cut -d= -f1 | sort | sed 's/^/ENV:/'; } > "$TMPDIR/cap2/run.$$.$RANDOM"
if [ "$2" = "grand" ]; then sleep 60 >/dev/null 2>&1 & echo $! > "$TMPDIR/cap2/grand.pid"; exec sleep 60 >/dev/null 2>&1; fi
case "$2" in
  setsidgrand) setsid sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "$TMPDIR/pid2/setsid.pid"; exec sleep 60 >/dev/null 2>&1 ;;
  scrubgrand) env -i /usr/bin/sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "$TMPDIR/pid2/scrub.pid"; exec sleep 60 >/dev/null 2>&1 ;;
  scrubsetsid) setsid env -i /usr/bin/sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "$TMPDIR/pid2/scrubsetsid.pid"; exec sleep 60 >/dev/null 2>&1 ;;
  stdinprobe) readlink "/proc/$$/fd/0" > "$TMPDIR/pid2/stdin.txt" ;;
  deepscrub) bash -c 'env -i setsid /usr/bin/sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "$1"; wait' _ "$TMPDIR/pid2/deepscrub.pid" >/dev/null 2>&1 </dev/null & exec sleep 60 >/dev/null 2>&1 ;;
  bgnormal) ( setsid sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "$TMPDIR/pid2/bgn.pid" ) ;;
  partial) printf 'PARTIALOUT\n'; exec sleep 60 >/dev/null 2>&1 ;;
esac
printf '{"type":"assistant","requestId":"req_fx","message":{"id":"msg_fx","model":"%s","content":[],"usage":{"input_tokens":7,"cache_creation_input_tokens":3,"cache_read_input_tokens":5,"output_tokens":4}}}\n' "claude-sonnet-5-6"
exit 0
"""
open(ch2, "w").write(CH2_SRC); os.chmod(ch2, 0o755)
sha2 = la.sha(open(ch2, "rb").read())
CANARY_TOK = "sk-ant-oat-VERSIONPROBECANARY99887766"
env2 = {"PATH": b2 + ":/usr/bin:/bin", "TMPDIR": T, "HOME": "/nonexistent", "CLAUDE_CODE_OAUTH_TOKEN": CANARY_TOK, "ANTHROPIC_API_KEY": "must-not-pass", "OPENAI_API_KEY": "must-not-pass"}
L2 = confirmed(); L2["cli_identity"] = {"binary_name": "claude", "sha256": sha2, "version_contains": "9.9.9"}; L2["per_run_timeout_s"] = 3
fh3 = tempfile.mkdtemp(prefix="live_ab_home.", dir=T)
def vcaps():
    return sorted(os.listdir(cap2))
# wrong declared sha: the binary is NOT executed at all (so the token cannot reach it)
Lw = copy.deepcopy(L2); Lw["cli_identity"]["sha256"] = "c" * 64
rrw = la.RealRunner(ch2, Lw, env2, fh3)
idw = rrw.identity()
check("s2-wrong-sha-binary-is-never-executed", idw["version"] is None and vcaps() == [] and not la.cli_identity_ok(idw, Lw["cli_identity"]), vcaps())
check("s2-wrong-name-binary-is-never-executed", la.RealRunner(ch2, dict(L2, cli_identity=dict(L2["cli_identity"], binary_name="other")), env2, fh3).identity()["version"] is None and vcaps() == [])
check("s2-version-of-unverified-binary-refuses", raises(la.BinaryChanged, rrw.version) is not None and vcaps() == [])
check("s2-run-of-unverified-binary-refuses-without-exec", raises(la.BinaryChanged, rrw, {"run_id": "x"}, dict(ctx, model="claude-sonnet-5-6", prompt="p")) is not None and vcaps() == [])
# matching sha: the identity probe runs, with a scrubbed environment (no token, no key variable)
rr2 = la.RealRunner(ch2, L2, env2, fh3)
id2 = rr2.identity()
vc = [open(os.path.join(cap2, f)).read() for f in vcaps() if f.startswith("version.")]
check("s2-version-probe-ran-once-after-the-hash-matched", id2["version"] == "9.9.9 (fixture child)" and len(vc) == 1)
check("s2-version-probe-environment-has-no-token-and-no-key-variable", vc and CANARY_TOK not in vc[0] and "VERSIONPROBECANARY" not in vc[0] and "CLAUDE_CODE_OAUTH_TOKEN" not in vc[0]
      and "ANTHROPIC_API_KEY" not in vc[0] and "OPENAI_API_KEY" not in vc[0] and "must-not-pass" not in vc[0], vc[:1])
# the cmd_run path with a wrong declared sha: refused, and the token canary reached no child
for f_ in vcaps():
    os.remove(os.path.join(cap2, f_))
lim2f = os.path.join(T, "lim2.json"); json.dump(dict(Lw, max_runs_per_invocation=2), open(lim2f, "w"))
os.environ["LIVE_AB_STATE_DIR"] = os.path.join(T, "st_s2"); os.environ["LIVE_AB_ALLOW_STATE_DIR"] = "1"
a4 = argparse.Namespace(out=os.path.join(T, "s2run"), runs=3, limits=lim2f, corpus=os.path.join(CFG, "probe_corpus.json"), tasks=os.path.join(CFG, "live_ab_tasks.json"),
                        arm_root=["full=" + arm_a, "thin=" + arm_b], sensitivity_root=None, sandbox_root=None, live=True)
check("s2-cmd-run-with-wrong-sha-refuses-and-no-child-saw-the-token", raises(la.Refused, la.cmd_run, a4, None, env2) is not None and vcaps() == []
      and not os.path.exists(os.environ["LIVE_AB_STATE_DIR"]))
# ---- S3: identity is read again before EVERY start; the resolved path is what is executed
real_dir = os.path.join(T, "realbin"); os.makedirs(real_dir)
real_ch = os.path.join(real_dir, "claude"); shutil.copy(ch2, real_ch); os.chmod(real_ch, 0o755)
link_dir = os.path.join(T, "linkbin"); os.makedirs(link_dir)
link = os.path.join(link_dir, "claude"); os.symlink(real_ch, link)
rrl = la.RealRunner(link, L2, env2, fh3)
led3 = la.Ledger(os.path.join(T, "s3out"), os.path.join(T, "st_s3"))
ctx3 = dict(ctx, model="claude-sonnet-5-6", prompt="hello", secrets=[CANARY_TOK])
run3 = {"run_id": "probe/full/P01/r1", "kind": "probe", "arm": "full", "rep": 1, "probe_id": "P01"}
for f_ in vcaps():
    os.remove(os.path.join(cap2, f_))
rec3 = la.execute_one(run3, ctx3, rrl, led3, SU, {}, "9.9.9", L2)
runcaps = [open(os.path.join(cap2, f)).read() for f in vcaps() if f.startswith("run.")]
check("s3-start-1-live-and-the-resolved-path-is-executed-not-the-path-entry",
      rec3["evidence_class"] == "live" and rec3["status"] == "done" and runcaps and "ARG0:" + os.path.realpath(real_ch) in runcaps[0] and "ARG0:" + link not in runcaps[0], (rec3.get("status"), runcaps[:1]))
open(real_ch, "a").write("# swapped after start 1\n")
n_before = len(vcaps()); st_before = led3.starts.count()
rec3b = la.execute_one(dict(run3, run_id="probe/full/P01/r2", rep=2), ctx3, rrl, led3, SU, {}, "9.9.9", L2)
check("s3-binary-changed-after-start-1-start-2-is-refused-unverified-not-executed",
      rec3b["evidence_class"] == "unverified-binary" and rec3b["status"] == "refused" and rec3b["executed"] is False and len(vcaps()) == n_before and led3.starts.count() == st_before, (rec3b["status"], len(vcaps()), n_before))
check("s3-direct-call-after-change-raises-before-exec", raises(la.BinaryChanged, rrl, dict(run3, run_id="probe/full/P01/r3"), ctx3) is not None and len(vcaps()) == n_before)
# a symlink re-pointed to another file after the identity was declared
other_dir = os.path.join(T, "otherbin"); os.makedirs(other_dir)
other_ch = os.path.join(other_dir, "claude"); open(other_ch, "w").write(CH2_SRC + "# different bytes\n"); os.chmod(other_ch, 0o755)
os.remove(link); os.symlink(other_ch, link)
check("s3-repointed-symlink-is-detected-by-hash", la.RealRunner(link, L2, env2, fh3).identity()["sha256"] != sha2 and not la.cli_identity_ok(la.RealRunner(link, L2, env2, fh3).identity(), L2["cli_identity"]))
# the change lands between the check in execute_one and the start inside the runner: refused, labelled, counted as a start
class SwapAtStart:
    evidence_class = "live"
    def identity(self):
        return ID_OK
    def __call__(self, run, c):
        raise la.BinaryChanged("changed")
LDs = confirmed(); LDs["cli_identity"] = {"binary_name": "claude", "sha256": "a" * 64, "version_contains": "9.9.9"}
led4 = la.Ledger(os.path.join(T, "s3b"), os.path.join(T, "st_s3b"))
rec4 = la.execute_one(run3, ctx3, SwapAtStart(), led4, SU, {}, "9.9.9", LDs)
check("s3-change-between-check-and-start-is-refused-and-labelled", rec4["status"] == "refused" and rec4["evidence_class"] == "unverified-binary" and rec4["executed"] is False and led4.starts.count() == 1)
# a refused run stops the loop with exit 2 and starts nothing further
class SwapLoop(StubLive):
    def __init__(self):
        StubLive.__init__(self, ID_OK, good)
        self.n = 0
    def identity(self):
        self.n += 1
        return ID_OK if self.n <= 2 else dict(ID_OK, sha256="d" * 64)
lim_sw = confirmed(); lim_sw["max_runs_per_invocation"] = 10
sw = SwapLoop()
rcs, _ = loop(os.path.join(T, "s3loop"), lim_sw, sw)
check("s3-loop-stops-exit2-when-the-binary-changes-mid-campaign", rcs == 2 and sw.calls == 2, (rcs, sw.calls))
os.environ.pop("LIVE_AB_STATE_DIR"); os.environ.pop("LIVE_AB_ALLOW_STATE_DIR")

# ---- S5: a timeout kills the whole process group
for f_ in vcaps():
    os.remove(os.path.join(cap2, f_))
shutil.copy(ch2, real_ch); os.remove(link); os.symlink(real_ch, link)
rr5 = la.RealRunner(ch2, dict(L2, per_run_timeout_s=1), env2, fh3)
rec5 = la.execute_one(dict(run3, run_id="probe/full/P01/r5", rep=5), dict(ctx3, prompt="grand"), rr5, la.Ledger(os.path.join(T, "s5"), os.path.join(T, "st_s5")), SU, {}, "9.9.9", dict(L2, per_run_timeout_s=1))
gp = None
try:
    gp = int(open(os.path.join(cap2, "grand.pid")).read().strip())
except (OSError, ValueError):
    pass
def dead(pid):
    for _ in range(50):
        try:
            os.kill(pid, 0)
            try:
                if open("/proc/%d/stat" % pid).read().split(") ")[-1][0] == "Z":
                    return True
            except OSError:
                return True
        except ProcessLookupError:
            return True
        time.sleep(0.1)
    return False
check("s5-timeout-kills-the-grandchild-too", rec5["status"] == "failed" and rec5["timed_out"] and gp and gp > 1 and dead(gp), (rec5["status"], gp))
if gp and gp > 1:
    try:
        os.kill(gp, 9)
    except OSError:
        pass
class FakeProc:
    def __init__(self, pid):
        self.pid = pid; self.killed = 0
    def kill(self):
        self.killed += 1
_kp, calls_kp = os.killpg, []  # killpg-gate:allow test saves the original and records calls, restored in finally, no signal is sent
os.killpg = lambda *a: calls_kp.append(a)
try:
    for bad_pid in (0, 1, -1, -5, True, None, "7", 1.5):
        la._kill_group(FakeProc(bad_pid))
finally:
    os.killpg = _kp
check("s5-never-signals-a-group-id-of-1-or-below-or-a-non-integer", calls_kp == [], calls_kp)

# ---- S4: the start ledger fails closed on a missing head and on head mismatches
def fresh_sl(name, n=5):
    d = os.path.join(T, "s4_" + name)
    sl = la.StartLedger(d)
    for i in range(n):
        sl.reserve("x/%d" % i, T, 100)
    return sl
def refuses(sl):
    return raises(la.Refused, sl.count) is not None and raises(la.Refused, sl.reserve, "y", T, 100) is not None
sl_ = fresh_sl("nohead"); os.remove(sl_.head)
check("s4-missing-head-with-rows-refuses", refuses(sl_))
check("s4-missing-head-with-rows-names-the-lost-head", "rows but no head file" in str(raises(la.Refused, sl_.count)), str(raises(la.Refused, sl_.count)))
sl_ = fresh_sl("nohead1", 1); os.remove(sl_.head)
check("s4-missing-head-with-a-single-row-refuses", refuses(sl_))
sl_ = fresh_sl("nohead_tail"); os.remove(sl_.head); rows_ = open(sl_.path).read().split("\n"); open(sl_.path, "w").write("\n".join(rows_[:3]) + "\n")
check("s4-missing-head-and-cut-tail-refuses-the-35-starts-case", refuses(sl_))
sl_ = fresh_sl("headhash"); h_ = json.load(open(sl_.head)); h_["hash"] = "0" * 64; json.dump(h_, open(sl_.head, "w"))
check("s4-head-hash-differs-at-last-row-refuses", refuses(sl_))
sl_ = fresh_sl("headhash_mid"); h_ = {"seq": 4, "hash": "0" * 64}; json.dump(h_, open(sl_.head, "w"))
check("s4-head-hash-differs-one-row-behind-refuses", refuses(sl_))
sl_ = fresh_sl("head2behind"); rows4 = [json.loads(l) for l in open(sl_.path).read().split("\n") if l]; json.dump({"seq": 3, "hash": rows4[2]["hash"]}, open(sl_.head, "w"))
check("s4-head-two-rows-behind-refuses", refuses(sl_))
sl_ = fresh_sl("head1behind"); rows4 = [json.loads(l) for l in open(sl_.path).read().split("\n") if l]; json.dump({"seq": 4, "hash": rows4[3]["hash"]}, open(sl_.head, "w"))
check("s4-head-one-row-behind-is-the-normal-crash-state-and-continues", sl_.count() == 5 and sl_.reserve("y", T, 100) == 6)
# a row edited with its own hash recomputed (the previous-row link must still catch it)
sl_ = fresh_sl("relink")
rows5 = [json.loads(l) for l in open(sl_.path).read().split("\n") if l]
rows5[2]["run_id"] = "tampered"; rows5[2]["hash"] = la.StartLedger._row_hash(rows5[2])
open(sl_.path, "w").write("\n".join(json.dumps(r, sort_keys=True) for r in rows5) + "\n")
check("s4-edited-row-with-recomputed-hash-breaks-the-next-prev-link", refuses(sl_))
sl_ = fresh_sl("prevonly")
rows5 = [json.loads(l) for l in open(sl_.path).read().split("\n") if l]
rows5[3]["prev"] = "f" * 64; rows5[3]["hash"] = la.StartLedger._row_hash(rows5[3])
rows5[4]["prev"] = rows5[3]["hash"]; rows5[4]["hash"] = la.StartLedger._row_hash(rows5[4])
json.dump({"seq": 5, "hash": rows5[4]["hash"]}, open(sl_.head, "w"))
open(sl_.path, "w").write("\n".join(json.dumps(r, sort_keys=True) for r in rows5) + "\n")
check("s4-wrong-prev-link-with-every-hash-recomputed-refuses", refuses(sl_))

# ---- S6 / M3: the reviewer's surviving mutants, each driven by a case
# N13: an invalid run followed by a valid one resets the counter (2 invalid, 1 done, 2 invalid, 1 done ... never 3 in a row)
cnt_ = {"n": 0}
def alt_runner(run, c):
    cnt_["n"] += 1
    return {"rc": 0, "stdout": (good if cnt_["n"] % 3 == 0 else b'{"type":"system"}\n'), "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
lim_alt = confirmed(); lim_alt["max_runs_per_invocation"] = 9
loop(os.path.join(T, "alt"), lim_alt, alt_runner)
check("n13-invalid-counter-is-reset-by-a-valid-run", cnt_["n"] == 9, cnt_["n"])
# N15: a run that is not counted is listed in the report with its status and reason
rdn = os.path.join(T, "repn")
mk(rdn, "probe/full/P01/r1", "full", "probe", "P01", 1, (1, 1, 1, 1), status="failed")
jn = json.load(open(os.path.join(rdn, "runs", "probe__full__P01__r1.json"))); jn["why"] = "per-run timeout"; json.dump(jn, open(os.path.join(rdn, "runs", "probe__full__P01__r1.json"), "w"))
ncn = la.build_report(rdn, [])["not_counted"]
check("n15-not-counted-run-keeps-status-and-reason", ncn and ncn[0]["status"] == "failed" and ncn[0]["why"] == "per-run timeout", ncn)
# N16: a sensitivity row needs a passing thin baseline
srecs = [{"run_kind": "probe", "arm": "thin", "probe_id": "P09", "adherence": {"verdict": "FAIL"}},
         {"run_kind": "sensitivity", "arm": "thin-minus-rule", "probe_id": "P09", "adherence": {"verdict": "FAIL"}}]
check("n16-sensitivity-needs-a-passing-thin-baseline", la._sensitivity(srecs)["probes"]["P09"]["status"] == "no-passing-thin-baseline")
srecs[0]["adherence"]["verdict"] = "PASS"
check("n16-sensitivity-sensitive-when-baseline-passes-and-removal-fails", la._sensitivity(srecs)["probes"]["P09"]["status"] == "sensitive")

# ---- M2: failed runs are bounded
def failing(run, c):
    return {"rc": 1, "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
limf = confirmed(); limf["max_runs_per_invocation"] = 30
of = os.path.join(T, "m2a"); loop(of, limf, failing)
check("m2-three-consecutive-failed-runs-stop-the-campaign", len(executed(of)) == 3 and json.load(open(os.path.join(of, "summary.json")))["stop_reason"].startswith("3 consecutive failed"))
def raising(run, c):
    raise OSError("child vanished")
of = os.path.join(T, "m2b"); loop(of, limf, raising)
check("m2-a-runner-that-raises-every-time-stops-after-three", len(executed(of)) == 3)
cnt_["n"] = 0
def fail_fail_done(run, c):
    cnt_["n"] += 1
    return {"rc": (0 if cnt_["n"] % 3 == 0 else 1), "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
of = os.path.join(T, "m2c"); limm = confirmed(); limm["max_runs_per_invocation"] = 9
loop(of, limm, fail_fail_done)
check("m2-failed-counter-is-reset-by-a-done-run", cnt_["n"] == 9, cnt_["n"])
limm = confirmed(); limm["max_consecutive_failed"] = 2
of = os.path.join(T, "m2d"); limm["max_runs_per_invocation"] = 30
loop(of, limm, failing)
check("m2-the-bound-is-the-declared-one", len(executed(of)) == 2)
for key_, val_ in (("max_consecutive_failed", 0), ("max_consecutive_failed", 99), ("max_consecutive_failed", True), ("max_consecutive_invalid", 9999), ("max_consecutive_invalid", "3")):
    b_ = confirmed(); b_[key_] = val_
    check("m2-bound-%s-%r-refused" % (key_, val_), raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, False) is not None)

# ---- M5: the state directory
os.environ.pop("LIVE_AB_STATE_DIR", None); os.environ.pop("LIVE_AB_ALLOW_STATE_DIR", None)
fx = la.fixed_state_dir()
_home = os.environ.get("HOME")
os.environ["HOME"] = os.path.join(T, "other-home")
check("m5-fixed-state-dir-does-not-follow-HOME", la.default_state_dir() == fx and "other-home" not in fx)
if _home is None:
    os.environ.pop("HOME")
else:
    os.environ["HOME"] = _home
os.environ["LIVE_AB_STATE_DIR"] = os.path.join(T, "elsewhere")
check("m5-state-dir-override-refused-unless-allowed", raises(la.Refused, la.default_state_dir) is not None)
os.environ["LIVE_AB_ALLOW_STATE_DIR"] = "1"
check("m5-state-dir-override-allowed-explicitly", la.default_state_dir() == os.path.join(T, "elsewhere"))
os.environ["LIVE_AB_ALLOW_STATE_DIR"] = "yes"
check("m5-only-the-value-1-allows-it", raises(la.Refused, la.default_state_dir) is not None)
os.environ.pop("LIVE_AB_STATE_DIR"); os.environ.pop("LIVE_AB_ALLOW_STATE_DIR")

# ---- M6: payg_key_vars null or malformed is a clean refusal or a clean pass, never a traceback
b_ = confirmed(); b_["payg_key_vars"] = None
try:
    la.preflight(b_, 246, GOOD_ENV, True); null_ok = True
except la.Refused:
    null_ok = True
except Exception:
    null_ok = False
check("m6-payg-key-vars-null-no-traceback-and-the-floor-still-holds", null_ok and raises(la.Refused, la.preflight, b_, 246, dict(GOOD_ENV, ANTHROPIC_API_KEY="x"), True) is not None)
for bad_v in ("ANTHROPIC_API_KEY", 5, ["A", 3]):
    b_ = confirmed(); b_["payg_key_vars"] = bad_v
    check("m6-payg-key-vars-%r-refused-cleanly" % (bad_v,), raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, False) is not None)
lim6 = os.path.join(T, "lim6.json"); b_ = confirmed(); b_["payg_key_vars"] = None; json.dump(b_, open(lim6, "w"))
r6 = subprocess.run([sys.executable, "-I", TOOL, "plan", "--out", os.path.join(T, "m6out"), "--limits", lim6], capture_output=True, text=True, env={"PATH": os.environ.get("PATH", ""), "HOME": T})
check("m6-cli-null-payg-list-no-traceback", "Traceback" not in r6.stderr and r6.returncode in (0, 2), r6.stderr[-200:])


# ---- round-3 survivors: three more cases
# a head that records 0 rows beside a ledger of exactly one row (the only count the "behind by more than one" rule misses)
sl_ = fresh_sl("head0one", 1); json.dump({"seq": 0, "hash": "0" * 64}, open(sl_.head, "w"))
check("s4-head-of-zero-rows-beside-one-row-refuses", refuses(sl_))
# a configured token prefix is redacted wherever it starts, also after a letter or digit (a prefix the key-shape regex does not know)
rb_, nb_ = la.redact(b"x=ab9tokq-ABCDEFGH1234 and tokq-ZZZZ9999 end", [], ("tokq-",))
check("s1-configured-prefix-redacted-after-a-letter-and-at-a-boundary", b"ABCDEFGH1234" not in rb_ and b"ZZZZ9999" not in rb_ and nb_ == 2, rb_)
# execute_one registers its secrets, so every later stored file passes them (the registry is process-wide)
la.STORED_SECRETS.clear()
_arm_r = os.path.join(T, "armreg"); os.makedirs(_arm_r)
_ctx_r = {"cwd": _arm_r, "model": "claude-sonnet-5-6", "prompt": "p", "arm_fingerprint": "fp", "secrets": ["regsecret_Q7w8e9r0t1y2"]}
_run_r = {"run_id": "probe/full/P01/rreg", "kind": "probe", "arm": "full", "probe_id": "P01", "rep": 1}
la.execute_one(_run_r, _ctx_r, fixture_runner(good), la.Ledger(os.path.join(T, "led_reg"), os.path.join(T, "st_led_reg")), SU, {}, "9.9.9", LIMITS)
check("s1-execute-one-registers-its-secrets-for-stored-files", "regsecret_Q7w8e9r0t1y2" in la.STORED_SECRETS)
la.STORED_SECRETS.clear()


# ---- coordinator addendum: a DIFFERENT key sharing the first 8+ characters of the own token is removed whole
OWN4 = "tok_9f8e7d6c5b4a3210zyxw"
OTHER4 = "tok_9f8e7d6cDIFFERENTTAILabc123"
for lbl_, pre_ in (("plain", b"key="), ("newline-escape", b"a\\n"), ("letter", b"zz"), ("json-in-string", b'{"k":"')):
    rb_, nb_ = la.redact(pre_ + OTHER4.encode() + b" end " + OWN4.encode(), [OWN4], ())
    check("s1-other-key-sharing-the-token-head-removed-whole-" + lbl_, b"DIFFERENTTAIL" not in rb_ and b"abc123" not in rb_ and OWN4.encode() not in rb_, rb_)
rb_, _ = la.redact(json.dumps({"t": "x\n" + OTHER4}).encode(), [OWN4], ())
check("s1-other-key-after-a-json-newline-escape-removed-whole", b"DIFFERENTTAIL" not in rb_, rb_)


# ============================================================ round 4 (final): T1 to T10, adopted survivor mutants
def gone(pid, within=3.0):
    """True when the process no longer exists (or is a zombie) within `within` seconds."""
    end = time.time() + within
    while time.time() < end:
        try:
            if open("/proc/%d/stat" % pid).read().rsplit(") ", 1)[1][0] == "Z":
                return True
        except (OSError, IndexError):
            return True
        time.sleep(0.05)
    try:
        return open("/proc/%d/stat" % pid).read().rsplit(") ", 1)[1][0] == "Z"
    except (OSError, IndexError):
        return True
def pidf(name):
    try:
        return int(open(os.path.join(T, "pid2", name)).read().strip())
    except (OSError, ValueError):
        return None
def reap_mine(*pids):
    for pp_ in pids:
        if pp_ and pp_ > 1 and not gone(pp_, 0.0):
            try:
                os.kill(pp_, 9)
            except OSError:
                pass
def fx_run(prompt, tmo, name):
    rr_ = la.RealRunner(ch2, dict(L2, per_run_timeout_s=tmo), env2, fh3)
    return rr_(dict(run3, run_id="probe/full/P01/" + name), dict(ctx3, prompt=prompt))

# ---- T2: a descendant in its own session ends with the run (timeout and normal end); an in-group descendant with a scrubbed environment ends with the group kill
out_t2 = fx_run("setsidgrand", 1, "t2a")
g_ = pidf("setsid.pid")
check("t2-timeout-kills-a-setsid-grandchild", out_t2["timed_out"] and g_ and g_ > 1 and gone(g_, 3.0), (out_t2["timed_out"], g_))
reap_mine(g_)
out_t2 = fx_run("scrubgrand", 1, "t2b")
g_ = pidf("scrub.pid")
check("t2-timeout-kills-an-in-group-grandchild-with-a-scrubbed-environment-by-the-group-kill", out_t2["timed_out"] and g_ and g_ > 1 and gone(g_, 3.0), (out_t2["timed_out"], g_))
reap_mine(g_)
out_t2 = fx_run("bgnormal", 5, "t2c")
g_ = pidf("bgn.pid")
check("t2-normal-end-also-ends-a-background-setsid-process-of-the-run", out_t2["rc"] == 0 and not out_t2["timed_out"] and g_ and g_ > 1 and gone(g_, 3.0), (out_t2["rc"], g_))
reap_mine(g_)
out_t2 = fx_run("partial", 1, "t2d")
check("t2-output-written-before-a-timeout-is-kept", out_t2["timed_out"] and b"PARTIALOUT" in out_t2["stdout"], out_t2["stdout"])
# a process of ANOTHER run (another marker, another HOME) and a process we did not start are never signalled
other_ = subprocess.Popen(["sleep", "60"], env={"PATH": "/usr/bin:/bin", la.RUN_ID_VAR: "someone-elses-run", "HOME": os.path.join(T, "not-this-home")}, start_new_session=True)
la.reap_run("my-own-run-id", os.path.join(T, "my-own-home"))
check("t2-a-process-with-another-marker-is-not-signalled", not gone(other_.pid, 0.3))
reap_mine(other_.pid)
other_.wait()
check("t2-pids-1-and-ourselves-are-never-ours", not la._is_ours(1) and not la._is_ours(0) and not la._is_ours(-5) and not la._is_ours(True) and not la._is_ours(os.getpid()) and not la._is_ours(None))

# ---- T4/Q8: the group gets SIGKILL (a group member that ignores SIGTERM dies); no second defence is involved
ign_dir = os.path.join(T, "ign"); os.makedirs(ign_dir)
ign_ = subprocess.Popen(["bash", "-c", "trap '' TERM; sleep 60 & echo $! > %s/ign.pid; wait" % ign_dir], start_new_session=True,
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, preexec_fn=None)
for _ in range(50):
    if os.path.exists(os.path.join(ign_dir, "ign.pid")) and open(os.path.join(ign_dir, "ign.pid")).read().strip():
        break
    time.sleep(0.1)
ign_pid = int(open(os.path.join(ign_dir, "ign.pid")).read().strip())
la._kill_group(ign_)
ign_.wait()
check("q8-group-kill-is-sigkill-a-term-ignoring-member-dies", gone(ign_pid, 2.0))
reap_mine(ign_pid)

# ---- T1: the child group and the environment end on every exit path
def sig_case(label, how, mode="hang", want_rc=None, grand=True):
    W_ = tempfile.mkdtemp(prefix="live_ab_sigcase.", dir=T)
    os.makedirs(os.path.join(W_, "bin"))
    cpath = os.path.join(W_, "bin", "claude")
    open(cpath, "w").write("""#!/usr/bin/env bash
if [ "$1" = "--version" ]; then echo "9.9.9 (signal fixture)"; exit 0; fi
echo $$ > "%s/cpid"
case "$2" in
  hang) setsid sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "%s/gpid"; exec sleep 60 ;;
  bg) ( setsid sleep 60 >/dev/null 2>&1 </dev/null & echo $! > "%s/gpid" ); printf '{}\\n'; exit 0 ;;
esac
""" % (W_, W_, W_))
    os.chmod(cpath, 0o755)
    lim_ = confirmed(); lim_["per_run_timeout_s"] = 60
    lim_["cli_identity"] = {"binary_name": "claude", "sha256": la.sha(open(cpath, "rb").read()), "version_contains": "9.9.9"}
    json.dump(lim_, open(os.path.join(W_, "limits.json"), "w"))
    drv_ = subprocess.Popen([sys.executable, "-I", os.path.join(ROOT, "tests", "context", "fixtures", "live_ab_signal_driver.py"), TOOL, W_, mode],
                            start_new_session=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                            env={"PATH": "/usr/bin:/bin", "HOME": T, "TMPDIR": T})
    for _ in range(100):
        if os.path.exists(os.path.join(W_, "cpid")) and (mode == "bg" or os.path.exists(os.path.join(W_, "gpid"))):
            break
        time.sleep(0.1)
    time.sleep(0.4)
    cpid_ = int(open(os.path.join(W_, "cpid")).read().strip())
    try:
        own_session_ = os.getsid(cpid_) == cpid_ and os.getsid(cpid_) != os.getsid(0)
    except OSError:
        own_session_ = False
    gpid_ = None
    if os.path.exists(os.path.join(W_, "gpid")):
        try:
            gpid_ = int(open(os.path.join(W_, "gpid")).read().strip())
        except ValueError:
            pass
    try:
        token_before = b"SIGNALDRIVERCANARY" in open("/proc/%d/environ" % cpid_, "rb").read()
    except OSError:
        token_before = False
    if how in ("INT", "TERM", "HUP", "QUIT"):
        assert drv_.pid > 1
        os.killpg(drv_.pid, getattr(__import__("signal"), "SIG" + how))      # what a terminal does: the driver's whole group
    elif how == "KILL":
        assert drv_.pid > 1
        os.kill(drv_.pid, 9)
    try:
        so_, _ = drv_.communicate(timeout=20)
    except subprocess.TimeoutExpired:
        drv_.kill(); so_, _ = drv_.communicate()
    child_gone = gone(cpid_, 3.0)
    grand_gone = gone(gpid_, 3.0) if (grand and gpid_) else None
    reap_mine(cpid_, gpid_)
    return {"rc": drv_.returncode, "out": so_, "child_gone": child_gone, "grand_gone": grand_gone, "token_before": token_before, "cpid": cpid_, "own_session": own_session_}
import signal as _sg
for how_, rc_ in (("INT", 128 + _sg.SIGINT), ("TERM", 128 + _sg.SIGTERM), ("HUP", 128 + _sg.SIGHUP), ("QUIT", 128 + _sg.SIGQUIT)):
    r_ = sig_case(how_, how_)
    check("t1-sig%s-ends-the-child-its-token-environment-and-the-setsid-grandchild-within-3s" % how_.lower(),
          r_["token_before"] and r_["child_gone"] and r_["grand_gone"] and r_["rc"] == rc_, r_)
check("t1-the-child-runs-in-its-own-session", r_["own_session"], r_)
r_ = sig_case("kill", "KILL", grand=False)
check("t1-harness-killed-with-sigkill-the-child-dies-by-parent-death-signal", r_["token_before"] and r_["child_gone"], r_)
r_ = sig_case("exc", None, mode="exc")
check("t1-exception-in-communicate-ends-the-child-and-the-setsid-grandchild", r_["child_gone"] and r_["grand_gone"] and b"interrupted" in r_["out"], r_)
r_ = sig_case("atexit", None, mode="atexit")
check("t1-interpreter-exit-during-a-run-ends-the-child-and-the-setsid-grandchild", r_["child_gone"] and r_["grand_gone"], r_)
r_ = sig_case("bg", None, mode="bg")
check("t1-normal-end-leaves-no-process-of-the-run", r_["grand_gone"] and b"returned" in r_["out"], r_)
# cmd_run installs the handlers for the run and puts the old ones back
seen_ = {}
def probe_factory(claude_bin, limits, env, fake_home):
    seen_["term"] = _sg.getsignal(_sg.SIGTERM)
    seen_["int"] = _sg.getsignal(_sg.SIGINT)
    seen_["hup"] = _sg.getsignal(_sg.SIGHUP)
    return StubLive(ID_OK, good)
before_ = (_sg.getsignal(_sg.SIGTERM), _sg.getsignal(_sg.SIGINT), _sg.getsignal(_sg.SIGHUP))
lim_h = confirmed(); lim_h["max_runs_per_invocation"] = 1
bin_h = os.path.join(T, "bin_h"); os.makedirs(bin_h); open(os.path.join(bin_h, "claude"), "w").write("#!/bin/sh\n"); os.chmod(os.path.join(bin_h, "claude"), 0o755)
for nm_ in ("full", "thin"):
    os.makedirs(os.path.join(T, "h_" + nm_), exist_ok=True)
lim_hp = os.path.join(T, "lim_h.json"); json.dump(lim_h, open(lim_hp, "w"))
os.environ["LIVE_AB_STATE_DIR"] = os.path.join(T, "st_h"); os.environ["LIVE_AB_ALLOW_STATE_DIR"] = "1"
a_h = argparse.Namespace(out=os.path.join(T, "out_h"), runs=3, limits=lim_hp, corpus=os.path.join(CFG, "probe_corpus.json"), tasks=os.path.join(CFG, "live_ab_tasks.json"),
                         arm_root=["full=" + os.path.join(T, "h_full"), "thin=" + os.path.join(T, "h_thin")], sensitivity_root=None, sandbox_root=None, live=True)
la.cmd_run(a_h, probe_factory, {"PATH": bin_h, "TMPDIR": T, "CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-oat-FIXTUREVALUE"})
os.environ.pop("LIVE_AB_STATE_DIR"); os.environ.pop("LIVE_AB_ALLOW_STATE_DIR")
check("t1-cmd-run-installs-the-signal-handlers-for-the-run", seen_.get("term") is la._on_signal and seen_.get("int") is la._on_signal and seen_.get("hup") is la._on_signal, seen_)
check("t1-cmd-run-restores-the-previous-handlers", (_sg.getsignal(_sg.SIGTERM), _sg.getsignal(_sg.SIGINT), _sg.getsignal(_sg.SIGHUP)) == before_)

# ---- T3: redaction survivors
OWN5 = "tok_9f8e7d6c5b4a3210zyxw"
rb_, nb_ = la.redact(b"x tok_9f8e7d6c5b4a and y tok_9f8e7d6c5b4a3210 end", [OWN5], ())
check("q11-every-truncated-own-run-is-removed-not-only-the-first", b"9f8e7d6c" not in rb_ and nb_ == 2, rb_)
rb_, _ = la.redact(b"k tok_9f8e7d6c_ZZZZ-QQQQ end", [OWN5], ())
check("q14-underscore-and-dash-tail-of-a-key-sharing-the-own-head-is-removed", b"ZZZZ" not in rb_ and b"QQQQ" not in rb_, rb_)
rb_, _ = la.redact(b"k tok_9f8e7d6c-ZZZZ_QQQQ end", [OWN5], ())
check("q14-dash-then-underscore-tail-is-removed", b"ZZZZ" not in rb_ and b"QQQQ" not in rb_, rb_)
rb_, _ = la.redact(b"key sk-or-v1-abcd1234 end", [], ())
check("q12-short-sk-or-key-is-removed", b"abcd1234" not in rb_, rb_)
rb_, _ = la.redact(b"key sk-proj-abcd1234 end", [], ())
check("q12-short-sk-proj-key-is-removed", b"abcd1234" not in rb_, rb_)

# ---- T10: ordinary words are kept, keys are not (random sweep, fixed seed; a real key always has an upper-case letter and a digit)
check("t10-ordinary-hyphenated-words-ending-in-sk-are-kept", la.redact(b"see task-v74-context-efficiency-plan and disk-usage-report-weekly-summary", [])[0] == b"see task-v74-context-efficiency-plan and disk-usage-report-weekly-summary")
import random
rnd_ = random.Random(148)
AL_ = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
leaks_ = 0
for i_ in range(20000):
    tl_ = "".join(rnd_.choice(AL_) for _ in range(rnd_.randint(20, 48)))
    if not (any(c.isupper() for c in tl_) and any(c.isdigit() for c in tl_)):
        tl_ = "Q7" + tl_
    pre_ = rnd_.choice(["", "a", "z", "task", "x\\n", "\\n", " ", "=", "\"", "k"])
    key_ = rnd_.choice(["sk-", "sk-ant-", "sk-or-", "sk-proj-"]) + tl_
    outr_, _ = la.redact((pre_ + key_ + " end").encode(), [], ())
    if tl_[:10].encode() in outr_:
        leaks_ += 1
check("t10-twenty-thousand-random-key-shapes-leak-nothing", leaks_ == 0, leaks_)

# ---- T4: the other survivors
os.environ["LIVE_AB_STATE_DIR"] = la.fixed_state_dir() + os.sep + "sub"
check("q20-a-sub-directory-of-the-fixed-state-dir-is-refused", raises(la.Refused, la.default_state_dir) is not None)
os.environ["LIVE_AB_STATE_DIR"] = la.fixed_state_dir() + "X"
check("q20-a-sibling-with-the-same-prefix-is-refused", raises(la.Refused, la.default_state_dir) is not None)
os.environ["LIVE_AB_STATE_DIR"] = la.fixed_state_dir()
check("q20-the-fixed-location-itself-is-accepted", la.default_state_dir() == la.fixed_state_dir())
os.environ.pop("LIVE_AB_STATE_DIR")
b_ = confirmed(); b_["subscription_token_var"] = "MY_API_KEY_TOKEN"
check("q25-a-token-variable-name-containing-api-key-is-refused-even-if-unlisted", raises(la.Refused, la.check_floor, b_) is not None)
PAYGV = "PAYG_VALUE_CANARY_55aa77bb"
x_ = raises(la.Refused, la.preflight, confirmed(), 246, dict(GOOD_ENV, ANTHROPIC_API_KEY=PAYGV, OPENROUTER_API_KEY=PAYGV + "2"), True)
check("q32-the-refusal-names-the-variable-and-never-the-value", x_ is not None and "ANTHROPIC_API_KEY" in str(x_) and PAYGV not in str(x_), str(x_))
sl_ = la.StartLedger(os.path.join(T, "q35"))
okh_ = True
for i_ in range(1, 6):
    sl_.reserve("x/%d" % i_, T, 100)
    hd_ = json.load(open(sl_.head))
    okh_ = okh_ and hd_["seq"] == i_ and hd_["hash"] == json.loads(open(sl_.path).read().strip().split("\n")[-1])["hash"]
check("q35-the-head-follows-every-row", okh_)
# Q4: the --version probe runs the resolved path (the script prints a good version only when $0 is the real file)
q4r = os.path.join(T, "q4real"); q4l = os.path.join(T, "q4link"); os.makedirs(q4r); os.makedirs(q4l)
open(os.path.join(q4r, "claude"), "w").write('#!/bin/sh\ncase "$0" in */q4real/claude) echo "9.9.9 real";; *) echo "0.0.0 via link";; esac\n'); os.chmod(os.path.join(q4r, "claude"), 0o755)
os.symlink(os.path.join(q4r, "claude"), os.path.join(q4l, "claude"))
lim_q4 = confirmed(); lim_q4["cli_identity"] = {"binary_name": "claude", "sha256": la.sha(open(os.path.join(q4r, "claude"), "rb").read()), "version_contains": "9.9.9"}
check("q4-version-probe-executes-the-resolved-path-not-the-path-entry", la.RealRunner(os.path.join(q4l, "claude"), lim_q4, env2, fh3).identity()["version"] == "9.9.9 real")

# ---- T4: the start ledger lock, deterministic (a barrier inside the critical section, no timing luck on the locked side)
import threading
sl_lock = la.StartLedger(os.path.join(T, "lockcase"))
sl_lock.reserve("seed/0", T, 100)
entered_, release_, b_done_ = threading.Event(), threading.Event(), threading.Event()
orig_read = la.StartLedger._read
first_ = {"taken": False}
def slow_read(self):
    res = orig_read(self)
    if not first_["taken"]:
        first_["taken"] = True
        entered_.set()
        release_.wait(5)
    return res
la.StartLedger._read = slow_read
errs_ = []
def run_a():
    try:
        sl_lock.reserve("a/1", T, 100)
    except Exception as e:
        errs_.append(("a", repr(e)))
def run_b():
    try:
        sl_lock.reserve("b/1", T, 100)
    except Exception as e:
        errs_.append(("b", repr(e)))
    b_done_.set()
ta_ = threading.Thread(target=run_a); ta_.start()
entered_.wait(5)
tb_ = threading.Thread(target=run_b); tb_.start()
time.sleep(0.6)
b_finished_early = b_done_.is_set()          # with the exclusive lock B cannot finish while A sits inside the critical section
release_.set()
ta_.join(10); tb_.join(10)
la.StartLedger._read = orig_read
rows_lock = [json.loads(l) for l in open(sl_lock.path).read().split("\n") if l]
check("q-lock-a-second-reservation-waits-for-the-first-and-the-chain-stays-valid",
      not b_finished_early and not errs_ and [r["seq"] for r in rows_lock] == [1, 2, 3] and sl_lock.count() == 3, (b_finished_early, errs_, [r["seq"] for r in rows_lock]))

# ---- T5: alternating invalid and failed runs are one streak
cnt_["n"] = 0
def alt_inv_fail(run, c):
    cnt_["n"] += 1
    if cnt_["n"] % 2:
        return {"rc": 0, "stdout": b'{"type":"system"}\n', "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
    return {"rc": 1, "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
lim_t5 = confirmed(); lim_t5["max_runs_per_invocation"] = 30
o_t5 = os.path.join(T, "t5a"); loop(o_t5, lim_t5, alt_inv_fail)
sm_ = json.load(open(os.path.join(o_t5, "summary.json")))
check("t5-alternating-invalid-and-failed-runs-stop-the-campaign-at-the-combined-bound", cnt_["n"] == 3 and "invalid or failed" in (sm_["stop_reason"] or ""), (cnt_["n"], sm_["stop_reason"]))
cnt_["n"] = 0
def inv_fail_done(run, c):
    cnt_["n"] += 1
    k_ = cnt_["n"] % 3
    if k_ == 1:
        return {"rc": 0, "stdout": b'{"type":"system"}\n', "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
    return {"rc": (1 if k_ == 2 else 0), "stdout": good, "stderr": b"", "timed_out": False, "elapsed_s": 0.0}
lim_t5b = confirmed(); lim_t5b["max_runs_per_invocation"] = 9
loop(os.path.join(T, "t5b"), lim_t5b, inv_fail_done)
check("t5-a-done-run-resets-the-combined-streak", cnt_["n"] == 9, cnt_["n"])

# ---- T6: the per-run timeout is bounded in code
for bad_t in (None, 0, -1, True, "5", 1000000000, 3601, float("inf"), float("nan"), [900]):
    b_ = confirmed(); b_["per_run_timeout_s"] = bad_t
    check("t6-timeout-%r-refused-by-preflight" % (bad_t,), raises(la.Refused, la.preflight, b_, 246, GOOD_ENV, False) is not None and raises(la.Refused, la.timeout_of, b_) is not None)
for ok_t in (900, 3600, 0.5, 1):
    b_ = confirmed(); b_["per_run_timeout_s"] = ok_t
    check("t6-timeout-%r-accepted" % (ok_t,), la.timeout_of(b_) == ok_t and la.preflight(b_, 246, GOOD_ENV, False) is not None)
b_ = dict(L2); b_["per_run_timeout_s"] = None
check("t6-the-runner-itself-refuses-an-unbounded-run-before-any-start", raises(la.Refused, la.RealRunner(ch2, b_, env2, fh3), dict(run3, run_id="probe/full/P01/t6"), dict(ctx3, prompt="x")) is not None)

# ---- T8: an unreadable binary and a hanging --version are clean errors with their own exit code
check("t8-unreadable-binary-is-unusable", raises(la.Unusable, la.RealRunner(os.path.join(T, "no-such-claude"), L2, env2, fh3).identity) is not None)
hang_b = os.path.join(T, "hangbin"); os.makedirs(hang_b)
open(os.path.join(hang_b, "claude"), "w").write('#!/bin/sh\nif [ "$1" = "--version" ]; then exec sleep 60; fi\n'); os.chmod(os.path.join(hang_b, "claude"), 0o755)
lim_hg = confirmed(); lim_hg["cli_identity"] = {"binary_name": "claude", "sha256": la.sha(open(os.path.join(hang_b, "claude"), "rb").read()), "version_contains": "9"}
_vt = la.VERSION_TIMEOUT_S; la.VERSION_TIMEOUT_S = 1
t0_ = time.time()
check("t8-hanging-version-probe-is-unusable-after-its-timeout", raises(la.Unusable, la.RealRunner(os.path.join(hang_b, "claude"), lim_hg, env2, fh3).identity) is not None and time.time() - t0_ < 8)
la.VERSION_TIMEOUT_S = _vt
import io, contextlib
_cr = la.cmd_run
def _unusable(a):
    raise la.Unusable("the claude binary cannot be read (FileNotFoundError)")
la.cmd_run = _unusable
eb_ = io.StringIO()
with contextlib.redirect_stderr(eb_):
    rc_u = la.main(["run", "--out", os.path.join(T, "t8out")])
la.cmd_run = _cr
check("t8-main-maps-it-to-exit-5-without-a-traceback", rc_u == 5 and "Traceback" not in eb_.getvalue() and "UNUSABLE" in eb_.getvalue(), (rc_u, eb_.getvalue()))

# ---- T9: an empty ledger file with no head is refused; both files absent is a new count
d9 = os.path.join(T, "t9"); os.makedirs(d9)
open(os.path.join(d9, "starts.jsonl"), "w").close()
sl9 = la.StartLedger(d9)
check("t9-empty-ledger-without-head-refuses", raises(la.Refused, sl9.count) is not None and raises(la.Refused, sl9.reserve, "y", T, 100) is not None)
check("t9-no-files-at-all-is-a-new-count", la.StartLedger(os.path.join(T, "t9new")).count() == 0)

# ---- round 5 (extra final round): U1 to U9
# U1: a normal end must leave nothing, every time (the flake of round 4); repeated runs of the background-setsid fixture
bad_u1 = []
for i_ in range(12):
    o_ = fx_run("bgnormal", 5, "u1_%d" % i_)
    g_ = pidf("bgn.pid")
    if not (o_["rc"] == 0 and g_ and g_ > 1 and gone(g_, 3.0)):
        bad_u1.append((i_, o_["rc"], g_))
    reap_mine(g_)
check("u1-twelve-normal-ends-each-end-the-background-setsid-process", not bad_u1, bad_u1)
# U1: the empty-scan streak. A process that shows up only on the fourth scan is still found; an always-empty answer takes EMPTY_SCANS scans.
calls_ = []
real_rp_, real_al_ = la.run_pids, la._alive
la.run_pids = lambda run_id, home, snap=None: (calls_.append(1), [4242] if len(calls_) == 4 else [])[1]
la._alive = lambda pid: True
try:
    found_late_ = la._scan_settled("r", "h", None)
    n_late_ = len(calls_)
    del calls_[:]
    la.run_pids = lambda run_id, home, snap=None: (calls_.append(1), [])[1]
    found_none_ = la._scan_settled("r", "h", None)
finally:
    la.run_pids, la._alive = real_rp_, real_al_
check("u1-a-process-seen-only-on-the-fourth-scan-is-found", found_late_ == [4242] and n_late_ == 4, (found_late_, n_late_))
check("u1-empty-is-believed-only-after-the-declared-number-of-empty-scans", found_none_ == [] and len(calls_) == la.EMPTY_SCANS and la.EMPTY_SCANS >= 5, (len(calls_), la.EMPTY_SCANS))
# U1: an empty environ (a process inside its exec) is read again
ereads_ = []
real_eo_ = la._environ_of
la._environ_of = lambda pid: (ereads_.append(1), b"" if len(ereads_) < 3 else b"LIVE_AB_RUN_ID=zzrun\0")[1]
try:
    marked_late_ = la._marked(4242, "zzrun", "/nonexistent")
finally:
    la._environ_of = real_eo_
check("u1-an-environ-that-is-empty-during-exec-is-read-again", marked_late_ is True and len(ereads_) == 3, (marked_late_, len(ereads_)))

# U2: the word exemption never leaks a key shape after any escape form of a separator, or a UUID-like key
UU_ = "sk-lf-1a2b3c4d-5e6f-4a1b-8c2d-9e0f1a2b3c4d"
leak_ = []
for lbl_, pre_ in (("json-n", b"env:\\n"), ("json-t", b"x\\t"), ("json-r", b"x\\r"), ("json-b", b"x\\b"), ("json-f", b"x\\f"), ("json-u000a", b"x\\u000a"),
                   ("json-u0009", b"x\\u0009"), ("double-escaped-n", b"x\\\\n"), ("percent-0a", b"x%0a"), ("letter", b"mask"), ("task", b"task"), ("plain-space", b" ")):
    out_, _ = la.redact(pre_ + UU_.encode() + b" end", [], ())
    if b"1a2b3c4d" in out_:
        leak_.append(lbl_)
rj_ = json.dumps({"t": "env:\n" + UU_ + "\tmore"}).encode()
if b"1a2b3c4d" in la.redact(rj_, [], ())[0]:
    leak_.append("real-json-dump")
check("u2-a-uuid-key-after-every-escape-form-is-redacted", not leak_, leak_)
NOUU_ = b"sk-aaaa-bbbbbbbb-cccccccccccc"            # all lowercase words, no UUID-like segment: only the escape rule can tell it from a word
leak2_ = [lbl_ for lbl_, pre_ in (("n", b"x\\n"), ("t", b"x\\t"), ("u000a", b"x\\u000a"), ("pct", b"x%0a"), ("double", b"x\\\\n"))
          if b"bbbbbbbb" in la.redact(pre_ + NOUU_ + b" end", [], ())[0]]
check("u2-a-lowercase-key-after-an-escape-is-redacted-by-the-escape-rule-alone", not leak2_, leak2_)
check("u2-the-same-key-after-a-real-letter-is-still-kept-as-a-word", la.redact(b"disk-aaaa-bbbbbbbb-cccccccccccc", [], ())[0] == b"disk-aaaa-bbbbbbbb-cccccccccccc")
check("u2-ordinary-words-after-an-escape-are-still-handled-as-before", b"sk-" not in la.redact(b"x sk-ant-api03-ABCDEFGH y", [], ())[0])
check("u2-two-segment-word-is-not-exempt", b"aaaaaaaaaaaaaaaaaaaaaa" not in la.redact(b"disk-aaaaaaaaaaaaaaaaaaaaaa-bb", [], ())[0])
check("u2-hex-segment-with-a-digit-is-never-a-word", b"deadbeef12" not in la.redact(b"task-deadbeef12-foo-barbazquxx", [], ())[0])

# U3 is in the gate pair. U4: a setsid grandchild with a cleared environment survives neither a timeout nor the harness
out_u4 = fx_run("scrubsetsid", 1, "u4")
g_ = pidf("scrubsetsid.pid")
check("u4-timeout-kills-a-setsid-grandchild-with-a-cleared-environment-through-the-snapshot", out_u4["timed_out"] and g_ and g_ > 1 and gone(g_, 3.0), (out_u4["timed_out"], g_))
reap_mine(g_)

# X1 (reviewer mutant of round 1 of the PR review): a TWO-LEVEL descendant (child -> shell -> a setsid process with a cleared
# environment) is found only when the walk goes below the direct children of the child
out_x1 = fx_run("deepscrub", 1, "x1")
g_ = pidf("deepscrub.pid")
check("x1-timeout-kills-a-two-level-setsid-descendant-with-a-cleared-environment", out_x1["timed_out"] and g_ and g_ > 1 and gone(g_, 3.0), (out_x1["timed_out"], g_))
reap_mine(g_)

# X2 (reviewer mutant of round 1 of the PR review): the real run gets /dev/null as its stdin, whatever the harness has on fd 0
_r0, _w0 = os.pipe(); _saved0 = os.dup(0); os.dup2(_r0, 0)
try:
    fx_run("stdinprobe", 5, "x2")
finally:
    os.dup2(_saved0, 0); os.close(_saved0); os.close(_r0); os.close(_w0)
try:
    _stdin_link = open(os.path.join(T, "pid2", "stdin.txt")).read().strip()
except OSError:
    _stdin_link = None
check("x2-the-real-run-reads-its-stdin-from-dev-null-not-from-the-harness", _stdin_link == "/dev/null", _stdin_link)

# U5: the guards of the kill code, one case each (each is a reviewer mutant of round 4)
USER_ENV_ = {"PATH": "/usr/bin:/bin"}
def spawn_marked(run_id, home, extra=None, code="import time; time.sleep(60)"):
    e_ = dict(USER_ENV_)
    if run_id is not None:
        e_[la.RUN_ID_VAR] = run_id
    if home is not None:
        e_["HOME"] = home
    e_.update(extra or {})
    return subprocess.Popen([sys.executable, "-I", "-c", code], env=e_, start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
# RA: only processes of this user
p_ = spawn_marked("u5ra", os.path.join(T, "u5ra"))
real_uid_ = os.getuid
la.os.getuid = lambda: real_uid_() + 1
try:
    not_ours_ = la._is_ours(p_.pid)
    ra_pids_ = la.run_pids("u5ra", os.path.join(T, "u5ra"))
finally:
    la.os.getuid = real_uid_
check("u5-a-process-of_another-user-is-never-ours-and-never-found", not_ours_ is False and p_.pid not in ra_pids_ and la._is_ours(p_.pid) is True)
# RB: a pid whose start time changed (a reused pid) is not taken from the snapshot
st_ = la._start_time(p_.pid)
check("u5-a-snapshot-pid-with-a-changed-start-time-is-not-signalled", p_.pid not in la.run_pids("nomarker-u5rb", os.path.join(T, "u5rb"), {p_.pid: str(int(st_) + 1)})
      and p_.pid in la.run_pids("nomarker-u5rb", os.path.join(T, "u5rb"), {p_.pid: st_}))
reap_mine(p_.pid); p_.wait()
# RC: a marked process that ignores SIGTERM is ended by the SIGKILL stage
ign_code_ = "import signal, time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(60)"
p_ = spawn_marked("u5rc", None, code=ign_code_)
time.sleep(0.4)
la.reap_run("u5rc", os.path.join(T, "u5rc-home"), None, grace=0.2)
check("u5-a-marked-process-that-ignores-sigterm-is-ended-by-sigkill", gone(p_.pid, 3.0))
reap_mine(p_.pid); p_.wait()
# RD: the marker and the HOME are matched whole, never as a substring or a prefix
p_a = spawn_marked("u5rdX-extra", os.path.join(T, "u5rd-home") + "/sub")
p_b = spawn_marked("u5rd", None)
time.sleep(0.4)
la.reap_run("u5rd", os.path.join(T, "u5rd-home"), None, grace=0.2)
check("u5-a-longer-marker-or-a-sub-directory-home-is-not-signalled-but-the-exact-marker-is", gone(p_b.pid, 3.0) and not gone(p_a.pid, 0.3), (gone(p_b.pid, 0.0), gone(p_a.pid, 0.0)))
reap_mine(p_a.pid, p_b.pid); p_a.wait(); p_b.wait()
# RI: the private HOME alone identifies the run's process (no marker)
p_ = spawn_marked(None, os.path.join(T, "u5ri-home"))
time.sleep(0.4)
la.reap_run("u5ri", os.path.join(T, "u5ri-home"), None, grace=0.2)
check("u5-a-process-with-only-the-private-home-is-ended", gone(p_.pid, 3.0))
reap_mine(p_.pid); p_.wait()
# RE: the snapshot holds the live descendants of the child
par_ = subprocess.Popen(["bash", "-c", "sleep 60 & sleep 60 & wait"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(0.5)
snap_ = la.snapshot_tree(par_.pid)
kids_ = [k for k in la._descendants(par_.pid)]
check("u5-the-snapshot-holds-the-live-descendants-of-the-child", len(snap_) >= 2 and set(snap_) == set(kids_), (snap_, kids_))
reap_mine(par_.pid, *kids_); par_.wait()
# RG/RH: the word exemption needs three segments; the version probe is bounded
check("u5-version-probe-timeout-is-bounded", la.VERSION_TIMEOUT_S <= 60)
# the bystander with a similar marker, pid 1 and ourselves are never touched (also through reap_run)
by_ = spawn_marked("u5bystander", os.path.join(T, "u5by-home"))
la.reap_run("u5bysta", os.path.join(T, "u5by-home-x"), {1: "x", os.getpid(): "x"}, grace=0.1)
check("u5-reap-never-signals-a-bystander-pid-1-or-itself", not gone(by_.pid, 0.3) and os.getpid() > 1)
reap_mine(by_.pid); by_.wait()

# U6: an ignored SIGHUP stays ignored; the others are taken over, SIGQUIT included
old_hup_ = _sg.getsignal(_sg.SIGHUP)
_sg.signal(_sg.SIGHUP, _sg.SIG_IGN)
saved_ = la.install_signal_handlers()
hup_kept_ = _sg.getsignal(_sg.SIGHUP) == _sg.SIG_IGN
quit_taken_ = _sg.getsignal(_sg.SIGQUIT) is la._on_signal and _sg.getsignal(_sg.SIGTERM) is la._on_signal
la.restore_signal_handlers(saved_)
_sg.signal(_sg.SIGHUP, old_hup_)
check("u6-an-ignored-sighup-stays-ignored-and-sigquit-is-handled", hup_kept_ and quit_taken_ and _sg.SIGHUP not in saved_, (hup_kept_, quit_taken_))
_sg.signal(_sg.SIGHUP, _sg.SIG_DFL)
saved_ = la.install_signal_handlers()
check("u6-a-default-sighup-is-taken-over", _sg.getsignal(_sg.SIGHUP) is la._on_signal)
la.restore_signal_handlers(saved_)
_sg.signal(_sg.SIGHUP, old_hup_)

# U8: an integer too large for a float is refused, nothing crashes
check("u8-a-timeout-of-ten-to-the-400-is-refused-cleanly", isinstance(raises(la.Refused, la.timeout_of, {"per_run_timeout_s": 10 ** 400}), la.Refused))

# ---- structural replacement (WP8S): cases that kill the survivors found by the round-5 reviewer (V1, V3, V4, V7, V8) and RF of round 4
# V1/RF: the combined invalid-or-failed streak stops at the LARGER of the two bounds (min would stop earlier)
cnt_["n"] = 0
lim_v1 = confirmed(); lim_v1["max_runs_per_invocation"] = 30
lim_v1["max_consecutive_invalid"] = 2; lim_v1["max_consecutive_failed"] = 5
o_v1 = os.path.join(T, "v1a"); loop(o_v1, lim_v1, alt_inv_fail)
sm_v1 = json.load(open(os.path.join(o_v1, "summary.json")))
check("v1-alternating-runs-stop-at-the-larger-of-the-two-bounds-not-the-smaller", cnt_["n"] == 5 and "invalid or failed" in (sm_v1["stop_reason"] or ""), (cnt_["n"], sm_v1["stop_reason"]))

# V3: the signal path (cleanup_all) takes the tree snapshot before it kills the group, and hands it to reap_run
v3_home = os.path.join(T, "v3home")
v3p_ = subprocess.Popen(["bash", "-c", "sleep 60 & wait"], start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for _ in range(50):
    if la._descendants(v3p_.pid):
        break
    time.sleep(0.1)
v3_kid = sorted(la._descendants(v3p_.pid))
v3_seen = {}
v3_orig_reap = la.reap_run
def v3_reap(run_id, home, snap=None, grace=1.0):
    v3_seen["snap"] = dict(snap or {})
    return v3_orig_reap(run_id, home, snap, grace=0.1)
la.reap_run = v3_reap
la.ACTIVE["v3run"] = {"proc": v3p_, "home": v3_home}
la.cleanup_all()
la.reap_run = v3_orig_reap
la.ACTIVE.pop("v3run", None)
check("v3-cleanup-all-snapshots-the-tree-before-the-group-kill-and-passes-it-to-reap", bool(v3_kid) and all(k in v3_seen.get("snap", {}) for k in v3_kid), (v3_kid, v3_seen))
reap_mine(v3p_.pid, *v3_kid); v3p_.wait()

# V4: when the child is STILL alive after the timeout kill, the snapshot of the timeout path is merged into the later one, never replaced by it
v4_orig = (la._kill_group, la.snapshot_tree, la.reap_run, subprocess.Popen)
v4_state = {"kills": 0, "snaps": 0, "seen": None}
def v4_kill(proc):
    v4_state["kills"] += 1
    if v4_state["kills"] > 1:
        return v4_orig[0](proc)                      # the first (timeout) kill fails; the one in the finally block works
def v4_snap(pid):
    v4_state["snaps"] += 1
    return v4_orig[1](pid) if v4_state["snaps"] == 1 else {}      # a late snapshot that sees nothing
def v4_reap(run_id, home, snap=None, grace=1.0):
    v4_state["seen"] = dict(snap or {})
    return v4_orig[2](run_id, home, snap, grace=0.2)
class V4Popen(v4_orig[3]):
    def communicate(self, input=None, timeout=None):
        if timeout == 10 and self.poll() is None:
            raise subprocess.TimeoutExpired(self.args, timeout)
        return super().communicate(input, timeout)
la._kill_group, la.snapshot_tree, la.reap_run, subprocess.Popen = v4_kill, v4_snap, v4_reap, V4Popen
try:
    out_v4 = fx_run("scrubsetsid", 1, "v4")
finally:
    la._kill_group, la.snapshot_tree, la.reap_run, subprocess.Popen = v4_orig
g_ = pidf("scrubsetsid.pid")
check("v4-the-timeout-snapshot-survives-a-failed-first-kill-and-reaches-reap-run", out_v4["timed_out"] and g_ and g_ > 1 and v4_state["seen"] is not None and g_ in v4_state["seen"] and v4_state["kills"] >= 2, (out_v4["timed_out"], g_, v4_state))
reap_mine(g_)

# V7: an empty answer needs EMPTY_SCANS scans with a real gap between them (about 0.1 s in all)
t0_ = time.time()
la.reap_run("v7-no-such-run", os.path.join(T, "v7-no-such-home"), None, grace=0.1)
el_ = time.time() - t0_
check("v7-an-empty-scan-confirmation-takes-the-declared-gaps", la.EMPTY_SCAN_GAP_S >= 0.02 and el_ >= 0.08, (la.EMPTY_SCAN_GAP_S, el_))

# V8: only SIGHUP stays ignored; an ignored SIGTERM or SIGQUIT is still taken over
old_term_, old_quit_ = _sg.getsignal(_sg.SIGTERM), _sg.getsignal(_sg.SIGQUIT)
_sg.signal(_sg.SIGTERM, _sg.SIG_IGN); _sg.signal(_sg.SIGQUIT, _sg.SIG_IGN)
saved_ = la.install_signal_handlers()
v8_ok = _sg.getsignal(_sg.SIGTERM) is la._on_signal and _sg.getsignal(_sg.SIGQUIT) is la._on_signal
la.restore_signal_handlers(saved_)
_sg.signal(_sg.SIGTERM, old_term_); _sg.signal(_sg.SIGQUIT, old_quit_)
check("v8-an-ignored-sigterm-or-sigquit-is-still-taken-over", v8_ok)

shutil.rmtree(T, ignore_errors=True)
print("SUMMARY %d cases, %d failed" % (total, fails))
sys.exit(1 if fails else 0)
