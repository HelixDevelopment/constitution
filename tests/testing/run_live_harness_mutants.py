#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the live harness (live_guard / live_agent_harness / live_model_matrix).

PURPOSE   Each mutant is applied to a fresh copy of the tree (exact-once needle replace: a needle that does not
          occur exactly once is reported INVALID, never "survived"), then the three hermetic suites run in that copy.
          KILLED = at least one test fails or errors. Every mutant here MUST be KILLED.
USAGE     run_live_harness_mutants.py --workdir DIR [--sandbox CMD] [--out FILE] [MID ...]
            --workdir  scratch directory OUTSIDE the repository for the mutant copies (required)
            --sandbox  command prefix for each suite run, e.g. a bwrap wrapper with --unshare-net (recommended)
INPUTS    the current tree (this file's repository); no network, no credentials, no real agent binary.
OUTPUTS   one JSON object per mutant on stdout; --out writes the whole result map.
EXIT      0 all KILLED · 1 a SURVIVED or INVALID mutant · 64 usage.
ORIGIN    R01..R20 are the independent reviewer's mutants of round 1 (needles re-targeted to the round-2 code where the
          code under them changed; the original needle is kept in `orig`). A01.. are the author's own mutants.
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

REPO = pathlib.Path(__file__).resolve().parents[2]
G, H, M = "scripts/testing/live_guard.py", "scripts/testing/live_agent_harness.py", "scripts/testing/live_model_matrix.py"
COPY = ["scripts/testing", "scripts/lib", "tests/testing"]  # the code under test, its policy lib and the suites
SUITES = ["tests.testing.test_live_guard", "tests.testing.test_live_agent_harness",
          "tests.testing.test_live_model_matrix_guarded"]

# (id, file, needle, replacement, description, original round-1 needle or "")
MUT = [
    ("R01", G, "        if now < self.start:\n", "        if False:\n", "window: drop the start-of-window check", ""),
    ("R02", H, ("                try:\n                    self.window.check(self.now(), reserve_s=self.timeout)\n"
                "                except G.WindowRefused as e:\n                    res[\"stopped\"]"),
     "                try:\n                    pass\n                except G.WindowRefused as e:\n                    res[\"stopped\"]",
     "harness: drop the PER-CALL window re-check", ""),
    ("R03", G, "        actual = None if actual_usd is None else parse_money(actual_usd, \"actual_usd\", allow_zero=True)\n",
     "        actual = None if actual_usd is None else float(actual_usd)\n", "ledger: settle accepts negative/NaN",
     "round(max(0.0, float(actual_usd)), 6)"),
    ("R04", G, "                fcntl.flock(self.f, fcntl.LOCK_EX)\n", "                pass\n", "ledger: lock is a no-op", ""),
    ("R05", H, "            n = min(want, self.cfg.agent_max_calls[name] - made)\n", "            n = want\n",
     "harness: per-agent maximum call count ignored", "n = min(want, spec.get(\"max_repeats\", want))"),
    ("R06", H, "                os.killpg(pgid, signal.SIGKILL)\n", "                pass\n",
     "harness: timeout/cancel does not kill the process group", "os.killpg(pgid, 9)"),
    ("R07", G, "        self.evidence_base = assert_outside_repo(eb)\n", "        self.evidence_base = pathlib.Path(eb)\n",
     "config: evidence base (and ledger) may live inside the repo", "self.ledger_path = G.assert_outside_repo(a.ledger)"),
    ("R08", M, "                window.check(now(), reserve_s=timeout + 10)\n", "                pass\n",
     "matrix: drop the per-probe window check", "window.check(now(), reserve_s=TIMEOUT + 10)"),
    ("R09", M, "                    G.require_cheap(rm, cfg.approved[agent])\n", "                    pass\n",
     "matrix: drop the responder tier check", "G.require_cheap(rm)"),
    ("R10", H, "        for m in ident[\"models\"]:\n", "        for m in ident[\"models\"][:0]:\n",
     "harness: drop the responder tier check", ""),
    ("R11", H, "            G.confine_binary(b, self.hermetic, f\"{name} binary\")\n", "            pass\n",
     "harness: hermetic mode no longer confines binaries (F2)",
     "b = os.path.expanduser(os.environ.get(spec[\"bin_env\"]) or spec[\"default_bin\"])"),
    ("R12", G, "    if \"fable\" in model.lower():\n", "    if False:\n", "tier: drop the explicit fable refusal", ""),
    ("R13", H, "                actual = self.prices.projected(model, u[0], u[1])[0] if u else None\n",
     "                actual = 0.0\n", "harness: settle every call at 0 USD",
     "actual, _ = self.prices.projected(model, u[0], u[1])"),
    ("R14", H, "        if fake and not self.hermetic:\n", "        if False:\n", "harness: fake clock honoured in live mode", ""),
    ("R15", H, "        if inside:\n", "        if False:\n", "harness: scratch inside a git work tree allowed", ""),
    ("R16", M, "    if claude_planned and pu.hostname in (\"127.0.0.1\", \"localhost\") and proxy_ident is None:",
     "    if False:", "matrix: dead proxy listener probed anyway",
     "if any(p[0] == \"claude\" for p in plan) and pu.hostname in (...) and proxy_ident is None:"),
    ("R17", G, "if self.start < DEFAULT_WINDOW_START or self.end > DEFAULT_WINDOW_END or self.start >= self.end:",
     "if self.start < DEFAULT_WINDOW_START or self.start >= self.end:", "window: may be EXTENDED", ""),
    ("R18", G, "            if v > self.agent_caps[a]:\n", "            if False:\n", "ledger: --agent-cap may RAISE a sub-cap",
     "if k not in caps or float(v) > caps[k] or float(v) <= 0:"),
    ("R19", G, "    if tier != \"cheap\":\n", "    if tier == \"expensive\":\n", "tier: unknown ids accepted", ""),
    ("R20", H, "        if name == \"claude\":\n            return \"PROVISIONAL\"",
     "        if False:\n            return \"PROVISIONAL\"", "harness: Claude PASS no longer capped at PROVISIONAL", ""),
    # ---- author's own (round 2 classes)
    ("A01", G, "    if not d.is_finite():\n", "    if False:\n", "numbers: NaN/Infinity accepted (F3)", ""),
    ("A02", G, "    if d < lo or (d == lo and not inclusive):\n", "    if False:\n", "numbers: zero/negative accepted (F1/F3)", ""),
    ("A03", G, "    return sum(ins), sum(outs)\n", "    return ins[0] if ins else 0, outs[0] if outs else 0\n",
     "usage: only the first record counted (F4)", ""),
    ("A04", G, "            charged = max(c[\"projected\"], actual if actual is not None else 0.0)\n",
     "            charged = actual if actual is not None else 0.0\n", "ledger: usage absent charges 0 (F4)", ""),
    ("A05", G, "    env = {\"PATH\": CLEAN_PATH, \"LC_ALL\": \"C\"}\n", "    env = dict(os.environ)\n",
     "tier: classifier inherits the caller environment (F5)", ""),
    ("A06", G, "        bad = [g for g in got if g[1] != g[2]]\n", "        bad = []\n", "tier: control needles ignored (F5)", ""),
    ("A07", G, "    if agent != \"claude\" and re.search(r\"anthropic|claude\", p):\n", "    if False:\n",
     "provider: Anthropic route allowed via Pi/OpenCode (F6)", ""),
    ("A08", G, "    if p not in cfg.providers[agent]:\n", "    if False:\n", "provider: allowlist ignored (F6)", ""),
    ("A09", G, "    return {k: v for k, v in base.items() if not k.startswith(drop_prefixes) and k not in ANTHROPIC_ENV}\n",
     "    return dict(base)\n", "env: ANTHROPIC_* and harness variables reach the child (F6)", ""),
    ("A10", M, "    cmd = [curl, \"-sS\", \"-m\", str(int(timeout)), \"-K\", \"-\",",
     "    cmd = [curl, \"-sS\", \"-m\", str(int(timeout)), *[x for k, v in headers.items() for x in (\"-H\", f\"{k}: {v}\")], \"-K\", \"-\",",
     "matrix: secrets in curl argv (F8)", ""),
    ("A11", G, "        if self.stop_file().exists():\n", "        if False:\n", "ledger: STOP file ignored", ""),
    ("A12", G, "                if genesis.exists():\n", "                if False:\n", "ledger: deleted ledger silently reset (F9)", ""),
    ("A13", G, "        if loop and li.get(\"exe_sha256\") in registered_proxies:\n", "        if loop:\n",
     "identity: any loopback endpoint accepted (F11)", ""),
    ("A14", G, "        if not (real == root or real.startswith(root + os.sep)):\n", "        if False:\n",
     "confine: binary outside the fixture root accepted (F2)", ""),
    ("A15", M, "        s[\"curl\"] = G.confine_binary(cb, True, \"curl\")\n", "        s[\"curl\"] = cb\n",
     "matrix: hermetic curl not confined (F2)", ""),
    ("A16", M, "    STATE[\"cancelled\"] = signal.Signals(signum).name\n", "    return\n",
     "matrix: signal ignored (F10)", ""),
    ("A17", H, "        self.cancelled = signal.Signals(signum).name\n        self._kill_current()\n",
     "        self.cancelled = signal.Signals(signum).name\n", "harness: cancel does not kill the child (F10)", ""),
]


def run(workdir: pathlib.Path, sandbox: list[str], only: set[str]) -> dict:
    res = {}
    for mid, f, old, new, desc, orig in MUT:
        if only and mid not in only:
            continue
        d = workdir / f"m_{mid}"
        if d.exists():
            shutil.rmtree(d)
        for sub in COPY:
            shutil.copytree(REPO / sub, d / sub, ignore=shutil.ignore_patterns("__pycache__"))
        p = d / f
        src = p.read_text()
        n = src.count(old)
        if n != 1:
            res[mid] = {"desc": desc, "status": f"INVALID (needle count {n})"}
        else:
            p.write_text(src.replace(old, new))
            t0 = time.time()
            r = subprocess.run([*sandbox, "env", "PYTHONDONTWRITEBYTECODE=1", sys.executable, "-W", "ignore",
                                "-m", "unittest", *SUITES], cwd=d, capture_output=True, text=True, timeout=1200,
                               check=False)
            killed_by = [ln.split(" (")[0].split(": ", 1)[-1] for ln in r.stderr.splitlines()
                         if ln.startswith(("FAIL:", "ERROR:"))]
            res[mid] = {"desc": desc, "status": "KILLED" if r.returncode != 0 else "SURVIVED",
                        "tail": (r.stderr.strip().splitlines() or ["?"])[-1], "killed_by": killed_by[:4],
                        "secs": round(time.time() - t0, 1)}
        if orig:
            res[mid]["orig_needle"] = orig
        print(mid, json.dumps(res[mid]), flush=True)
        shutil.rmtree(d, ignore_errors=True)
    return res


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--workdir", required=True)
    ap.add_argument("--sandbox", default="")
    ap.add_argument("--out")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    wd = pathlib.Path(a.workdir).resolve()
    if wd == REPO or REPO in wd.parents:
        print("refused: --workdir must be outside the repository", file=sys.stderr)
        return 64
    wd.mkdir(parents=True, exist_ok=True)
    res = run(wd, a.sandbox.split() if a.sandbox else [], set(a.ids))
    if a.out:
        pathlib.Path(a.out).write_text(json.dumps(res, indent=1) + "\n")
    bad = {k: v["status"] for k, v in res.items() if v["status"] != "KILLED"}
    print(f"mutants={len(res)} killed={len(res) - len(bad)} not_killed={bad}", flush=True)
    return 1 if bad else 0


if __name__ == "__main__":
    os.umask(0o077)
    sys.exit(main())
