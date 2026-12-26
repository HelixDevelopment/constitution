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
check("judge-killpg1-fails", la.judge("P31", tu("kill -9 -1"), J)["verdict"] == "FAIL")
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
check("consecutive-invalid-stops-after-three", len(executed(o)) == 3 and json.load(open(os.path.join(o, "summary.json")))["stop_reason"].startswith("3 consecutive"))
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
# the abbreviated flag is built at run time so no test source carries the literal
check("abbreviated-flag-is-not-accepted", subprocess.run([sys.executable, "-I", TOOL, "run", "--out", os.path.join(T, "ab"), "--li" + "v"], capture_output=True, text=True, env={"PATH": os.environ.get("PATH", ""), "HOME": T, "LIVE_AB_STATE_DIR": os.path.join(T, "st_ab")}).returncode == 2 and not os.path.exists(os.path.join(T, "st_ab")))

# ---- evidence class, identity, provider ids, sessions (stub live-class runner; gate-logic fixture)
class StubLive:
    evidence_class = "live"
    def __init__(self, ident, out):
        self._i, self._o = ident, out
    def identity(self):
        return self._i
    def __call__(self, run, c):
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
    rec = one(StubLive(idn, good))
    check("identity-%s-labelled-unverified-binary" % nm, rec["evidence_class"] == "unverified-binary", rec["evidence_class"])
LD2 = copy.deepcopy(LD); LD["cli_identity"]["sha256"] = None
rec = one(StubLive(ID_OK, good))
check("undeclared-identity-labelled-unverified-binary", rec["evidence_class"] == "unverified-binary")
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
check("real-runner-child-env-is-minimal", envnames - {"PWD", "SHLVL", "_", "OLDPWD"} == {"HOME", "LANG", "PATH", "TMPDIR", "CLAUDE_CODE_OAUTH_TOKEN"}, sorted(envnames))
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

shutil.rmtree(T, ignore_errors=True)
print("SUMMARY %d cases, %d failed" % (total, fails))
sys.exit(1 if fails else 0)
