#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the live harness (live_guard / live_agent_harness / live_model_matrix).

PURPOSE   Each mutant is applied to a fresh copy of the tree (exact-once needle replace: a needle that does not
          occur exactly once is reported INVALID, never "survived"), then the three hermetic suites run in that copy.
          KILLED = at least one test fails or errors. Every mutant here MUST be KILLED.
USAGE     run_live_harness_mutants.py [--workdir DIR] [--sandbox CMD] [--out FILE] [--jobs N] [MID ...]
          Without --workdir a temp directory outside the repository is made and removed again; without --sandbox the
          mutants run in tests/testing/fixtures/hermetic_sandbox.sh (work files under the work directory). An explicitly empty
          --sandbox is refused.
            --workdir  scratch directory OUTSIDE the repository for the mutant copies (optional)
            --sandbox  command prefix for each suite run (optional; default tests/testing/fixtures/hermetic_sandbox.sh ... --; an empty value is refused, P3)
INPUTS    the current tree (this file's repository); no network, no credentials, no real agent binary.
OUTPUTS   one JSON object per mutant on stdout; --out writes the whole result map.
          A baseline run of the UNMUTATED copy is made before and after the mutants; a kill counts only between two
          GREEN baselines (N2), otherwise the runner refuses to report.
EXIT      0 all KILLED · 1 a SURVIVED or INVALID mutant · 2 a baseline RED · 64 usage.
ORIGIN    R01..R20 are the independent reviewer's mutants of round 1 (needles re-targeted to the round-2 code where the
          code under them changed; the original needle is kept in `orig`). A01.. are the author's own mutants of round
          2; V.. are the reviewer's round-2 survivors (N6); B.. are the author's mutants of the round-3 guards; X.. are
          the round-3 reviewer's mutants (verbatim); C.. are the author's mutants of the round-4 structural guards.
"""
from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import concurrent.futures
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time

REPO = pathlib.Path(__file__).resolve().parents[2]
G, H, M = "scripts/testing/live_guard.py", "scripts/testing/live_agent_harness.py", "scripts/testing/live_model_matrix.py"
COPY = ["scripts/testing", "scripts/lib", "tests/testing"]  # the code under test, its policy lib and the suites
COPY_FILES = ["docs/scripts/live_agent_harness.md"]  # N2: the docs the suites may read
SUITES = ["tests.testing.test_live_guard", "tests.testing.test_live_agent_harness",
          "tests.testing.test_live_model_matrix_guarded"]

# (id, file, needle, replacement, description, original round-1 needle or "")
MUT = [
    ("R01", G, "        if now < self.start:\n", "        if False:\n", "window: drop the start-of-window check", ""),
    ("R02", H, ("                try:\n                    self.window.check(self.now(), reserve_s=self.budget_s)\n"
                "                except G.WindowRefused as e:\n                    res[\"stopped\"]"),
     "                try:\n                    pass\n                except G.WindowRefused as e:\n                    res[\"stopped\"]",
     "harness: drop the PER-CALL window re-check", ""),
    ("R03", G, "        actual = None if actual_usd is None else parse_money(actual_usd, \"actual_usd\", allow_zero=True)\n",
     "        actual = None if actual_usd is None else float(actual_usd)\n", "ledger: settle accepts negative/NaN",
     "round(max(0.0, float(actual_usd)), 6)"),
    ("R04", G, "        fcntl.flock(self.f, fcntl.LOCK_EX)\n", "        pass\n", "ledger: lock is a no-op", ""),
    ("R05", H, "            n = min(want, self.cfg.agent_max_calls[name] - made)\n", "            n = want\n",
     "harness: per-agent maximum call count ignored", "n = min(want, spec.get(\"max_repeats\", want))"),
    ("R06", H, "                os.killpg(pgid, signal.SIGKILL)\n", "                pass\n",  # killpg-gate:allow mutation anchor text for the harness call, not a call
     "harness: timeout/cancel does not kill the process group", "os.killpg(pgid, 9)"),  # killpg-gate:allow mutation anchor text for the harness call, not a call
    ("R07", G, "        self.evidence_base = assert_outside_repo(eb)\n", "        self.evidence_base = pathlib.Path(eb)\n",
     "config: evidence base (and ledger) may live inside the repo", "self.ledger_path = G.assert_outside_repo(a.ledger)"),
    ("R08", M, "                window.check(now(), reserve_s=timeout + 10)\n", "                pass\n",
     "matrix: drop the per-probe window check", "window.check(now(), reserve_s=TIMEOUT + 10)"),
    ("R09", M, "                    G.require_cheap(rm, cfg.approved[agent])\n", "                    pass\n",
     "matrix: drop the responder tier check", "G.require_cheap(rm)"),
    ("R10", H, "        for m in ident[\"models\"]:\n", "        for m in ident[\"models\"][:0]:\n",
     "harness: drop the responder tier check", ""),
    ("R11", H, "            real = G.confine_binary(b, self.hermetic, f\"{name} binary\")\n",
     "            real = os.path.realpath(b)\n",
     "harness: hermetic mode no longer confines binaries (F2)",
     "b = os.path.expanduser(os.environ.get(spec[\"bin_env\"]) or spec[\"default_bin\"])"),
    ("R12", G, "    if \"fable\" in model.lower():\n", "    if False:\n", "tier: drop the explicit fable refusal", ""),
    ("R13", G, "        actual = prices.projected(model, usage[0], usage[1])[0] if usage else None\n",
     "        actual = 0.0\n", "settle: every call settled at 0 USD (round 4: the one settle_usage path)",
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
    ("A09", G, "    return env\n\n\n# ---------------------------------------------------------------- binaries (F2)",
     "    return dict(base, **env)\n\n\n# ---------------------------------------------------------------- binaries (F2)",
     "env: the caller's environment reaches the child (F6/N5: allowlist replaced by pass-through)",
     "return {k: v for k, v in base.items() if not k.startswith(drop_prefixes) and k not in ANTHROPIC_ENV}"),
    ("A10", M, "    cmd = [curl, \"-q\", \"-sS\", \"-m\", str(int(timeout)), \"-K\", \"-\",",
     "    cmd = [curl, \"-q\", \"-sS\", \"-m\", str(int(timeout)), *[x for k, v in headers.items() for x in (\"-H\", f\"{k}: {v}\")], \"-K\", \"-\",",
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
    # ---- round 3: the reviewer's surviving V-mutants of round 2 (N6), re-expressed on the round-3 code
    ("V03", G, "                if ch < c[\"projected\"]:\n", "                if False:\n",
     "ledger load: a settle below its reservation accepted", ""),
    ("V04a", G, "                if cid in calls:\n", "                if False:\n",
     "ledger load: a second reservation row for one call id accepted", ""),
    ("V04b", G, "            if call_id in calls:\n", "            if False:\n", "ledger reserve: duplicate call id accepted", ""),
    ("V06a", G, "    return v == \"yes\" and r.returncode == 0,", "    return True,", "clock: NTP check always passes", ""),
    ("V06b", G, "        b = binary or assert_trusted_tool(tool_path(\"timedatectl\"))  # P9\n",
     "        b = binary or \"timedatectl\"\n", "clock: timedatectl found on the caller's PATH",
     "        b = binary or tool_path(\"timedatectl\")\n"),
    ("V06c", G, "text=True, timeout=10, check=False, env={\"PATH\": CLEAN_PATH, \"LC_ALL\": \"C\"})",
     "text=True, timeout=10, check=False)", "clock: timedatectl inherits the caller environment", ""),
    ("V11", H, "            if self.cancelled:\n                self._kill_current()\n            out, err = p.communicate",
     "            out, err = p.communicate", "harness: no cancel re-check after Popen (signal race)", ""),
    ("V13", H, "        if not ident[\"models\"]:\n            missing.append(\"model id\")",
     "        if False:\n            missing.append(\"model id\")", "harness: PASS without a reported model id", ""),
    ("V17", H, ("            try:\n                self.window.check(self.now(), reserve_s=self.budget_s)\n"
                "            except G.WindowRefused as e:\n                raise _Verdict"),
     ("            try:\n                self.window.check(self.now(), reserve_s=5)\n"
      "            except G.WindowRefused as e:\n                raise _Verdict"),
     "harness planning: window budget 5 s instead of timeout + kill grace", ""),
    ("V18", H, ("                try:\n                    self.window.check(self.now(), reserve_s=self.budget_s)\n"
                "                except G.WindowRefused as e:\n                    res[\"stopped\"] = f\"window"),
     ("                try:\n                    self.window.check(self.now(), reserve_s=5)\n"
      "                except G.WindowRefused as e:\n                    res[\"stopped\"] = f\"window"),
     "harness per call: window budget 5 s instead of timeout + kill grace", ""),
    ("V21", M, "        bad = G.live_env_refusals()\n", "        bad = []\n", "matrix: LM_CURL_BIN etc. honoured in live mode", ""),
    ("V24", G, "    return not ip.is_global\n", "    return ip.is_loopback\n",
     "config: a private / link-local endpoint literal accepted", ""),
    # ---- round 3: author's mutants for every new guard
    ("B01", G, "        if r.get(\"seq\") != n or r.get(\"prev\") != prev:\n", "        if False:\n",
     "chain: seq/prev not verified (N4)", ""),
    ("B02", G, "    if n < want:\n", "    if False:\n", "anchor: truncation below the anchor accepted (N4)", ""),
    ("B03", G, "    if _sha(ledger_lines[want - 1]) != head:\n", "    if False:\n",
     "anchor: rewritten anchored head accepted (N4)", ""),
    ("B04", G, "    if n == 0:\n        raise GuardRefused(f\"ledger {cfg.ledger_path} is gone", "    if False:\n        raise GuardRefused(f\"ledger {cfg.ledger_path} is gone",
     "anchor: deleted ledger silently reset (N4)", ""),
    ("B05", G, "    if n > want + 1:\n", "    if False:\n", "anchor: rows appended outside the guard accepted (N4)", ""),
    ("B06", G, "        if n:\n            raise GuardRefused(f\"ledger {cfg.ledger_path} exists but has no anchor",
     "        if False:\n            raise GuardRefused(f\"ledger {cfg.ledger_path} exists but has no anchor",
     "anchor: unanchored ledger accepted (N4)", ""),
    ("B07", G, "            if r.get(\"evidence_base\") != str(cfg.evidence_base) or r.get(\"ledger\") != str(cfg.ledger_path):\n",
     "            if False:\n", "anchor: evidence_base edit resets the cap (N4)", ""),
    ("B08", G, "        elif overlap:\n", "        elif False:\n", "anchor: new window id over the same range restarts spend (N4)", ""),
    ("B09", G, "            if _is_local_literal(a):\n                raise GuardRefused(f\"DNS answer",
     "            if False:\n                raise GuardRefused(f\"DNS answer", "dns: non-global answers accepted (N1)", ""),
    ("B10", G, "            ok, why = attest_holder(e, attested, scripts)\n", "            ok, why = True, \"mutant\"\n",
     "identity: socket holder not attested (N1)", "            ok, why = attest_holder(e, attested)\n"),
    ("B11", G, "    bad = sorted(k for k in env if k.startswith((\"LH_\", \"LM_\", \"LIVE_\")) and k not in LIVE_ALLOWED)\n",
     "    bad = []\n", "live env: redirect variables honoured (N1)", ""),
    ("B12", G, "    real = pathlib.Path(os.path.realpath(str(path)))\n", "    real = pathlib.Path(os.path.abspath(str(path)))\n",
     "repo check: dangling symlink into the repo accepted (N3)", ""),
    ("B13", M, "    cmd = [curl, \"-q\", \"-sS\",", "    cmd = [curl, \"-sS\",", "matrix: curl reads ~/.curlrc (N9)", ""),
    ("B14", M, "            verdict = (\"PASS\" if identity and len(iters) >= 3", "            verdict = (\"PASS\" if identity and len(iters) >= 1",
     "matrix: PASS on N < 3 (N10)", ""),
    ("B15", G, "PRICE_FLOOR_PER_MTOK = 0.01 ", "PRICE_FLOOR_PER_MTOK = 0.0 ", "prices: zero price accepted (N11)", ""),
    ("B16", G, "        maximum = FINITE_CEILING\n", "        maximum = math.inf\n", "numbers: no finite ceiling (N11)", ""),
    ("B17", H, "        if pin is not None and pin != got:\n", "        if False:\n", "binary: sha256 pin mismatch runs (N1)", ""),
    ("B18", H, "        if (self.pins.get(name) or {}).get(\"pin_status\") != \"MATCH\":\n", "        if False:\n",
     "binary: unpinned binary may PASS (N1)", ""),
    ("B19", H, "        p = subprocess.Popen([self.timeout_bin, \"-k\", \"10\", bound, *argv],",
     "        p = subprocess.Popen([*argv],", "harness: no kernel-held kill bound (N8)", ""),
    ("B20", H, "            self.budget_s = self.timeout + G.KILL_GRACE_S\n", "            self.budget_s = self.timeout\n",
     "harness: window budget ignores the kill grace (N8)", ""),
    ("B21", G, "    except GuardRefused as e:\n        out[\"cost_error\"] = str(e)\n",
     "    except ZeroDivisionError as e:\n        out[\"cost_error\"] = str(e)\n",
     "settle: an unpriceable usage raises out of settle_usage (N8 / P2)",
     "                except G.GuardRefused as e:  # N8: an unpriceable"),
    ("B22", H, "            return 2 if any(r[\"verdict\"] == \"BLIND\" for r in results.values()) else 0\n",
     "            return 0\n", "harness: dry-run with a BLIND row exits 0 (N12)", ""),
    ("B23", G, "            os.mkdir(d, 0o700)\n", "            os.mkdir(d, 0o777)\n", "files: evidence directories world-readable (N12)", ""),
    ("B24", G, "    fd = os.open(path, flags | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)\n",
     "    fd = os.open(path, flags | os.O_CLOEXEC | os.O_NOFOLLOW, 0o644)\n", "files: evidence files world-readable (N12)", ""),
    ("B25", G, "    for k in cfg.child_credential_env.get(agent, []):\n", "    for k in [x for x in os.environ if x.endswith(\"_API_KEY\")]:\n",
     "env: every *_API_KEY reaches the child (N5)", ""),
    # ---- round 3 independent reviewer's mutants, adopted verbatim (X1, X2, X5, X7, X9 survived round 3)
    ("X1", H, "            if not self.hermetic:\n                G.assert_outside_repo(real)\n",
     "            if False:\n                G.assert_outside_repo(real)\n", "live binary inside the repository accepted", ""),
    ("X2", H, "        if pin.get(\"pin_status\") == \"MATCH\":\n",
     "        if pin.get(\"pin_status\") in (\"MATCH\", \"UNPINNED\"):\n", "unpinned binary attested", ""),
    ("X3", G, "                if a != \"claude\" and (x.startswith(\"ANTHROPIC_\") or x.startswith(\"CLAUDE\")):\n",
     "                if False:\n", "Claude credential passed to a non-Claude agent", ""),
    ("X5", G, "        overlap = rs < cfg.end and cfg.start < re_\n",
     "        overlap = rs == cfg.start and re_ == cfg.end\n", "only an identical range counts as overlap", ""),
    ("X6", G, "    if n > want + 1:\n", "    if n > want + 2:\n", "two unanchored rows accepted", ""),
    ("X7", H, "        if len(vs) < 3:\n", "        if len(vs) < 2:\n", "N=2 reaches PASS", ""),
    ("X9", H, "        p = subprocess.Popen([self.timeout_bin, \"-k\", \"10\", bound, *argv]",
     "        p = subprocess.Popen([self.timeout_bin, bound, *argv]", "no kernel-held SIGKILL bound", ""),
    ("X10", G, "    if got != attested[real]:\n", "    if False:\n", "socket holder hash mismatch accepted", ""),
    ("X11", G, "            if r.get(\"evidence_base\") != str(cfg.evidence_base) or r.get(\"ledger\") != str(cfg.ledger_path):\n",
     "            if False:\n", "evidence-base change under the same window id accepted", ""),
    ("X15", G, "        os.fchmod(fd, 0o600)\n", "        pass\n", "pre-existing loose file never tightened", ""),
    ("X21", G, "        if an_s == eb_s or an_s.startswith(eb_s + os.sep) or eb_s.startswith(an_s + os.sep):\n",
     "        if an_s == eb_s:\n", "anchor dir nested in the evidence base accepted", ""),
    # ---- round 4: the author's mutants of the structural guards (C01..)
    ("C01", G, "    if not INTERPRETER_RX.match(os.path.basename(real)):\n        return True",
     "    if True:\n        return True", "P1: an interpreter holder needs no pinned script", ""),
    ("C02", G, "    if sgot != scripts[script]:\n", "    if False:\n", "P1: swapped script accepted", ""),
    ("C03", G, "        if x in (\"-c\", \"-e\", \"-m\", \"--eval\", \"-p\", \"--print\", \"-E\"):\n",
     "        if False:\n", "P1: an inline program's argument taken as a script", ""),
    ("C04", G, "        return pin_file(pin[\"realpath\"]) == pin\n", "        return True\n",
     "P5: a file changed during the call passes as unchanged", ""),
    ("C05", H, "        if rec.get(\"binary_changed\"):\n", "        if False:\n",
     "P5: a changed binary is not BLIND", ""),
    ("C06", H, "                                    f\"{pin[:16]}: refused before any run\")\n        return real\n",
     "                                    f\"{pin[:16]}: refused before any run\")\n        return b\n",
     "P5: the declared name is executed instead of the hashed realpath", ""),
    ("C07", H, "        if self.cancelled:  # P8", "        if False:  # P8", "P8: a stop before Popen still starts", ""),
    ("C08", G, "        return sum(parse_seconds(x, \"fake-clock advance\", 0, 86400) for x in text.split())\n",
     "        return 0.0\n", "P10: the fake clock ignores its advance file", ""),
    ("C09", G, "        out[\"charged_usd\"] = ledger.settle(call_id, None, out[\"basis\"])\n        out[\"settled\"] = True\n",
     "        out[\"settled\"] = False\n", "P2: an unpriceable usage leaves the call unsettled", ""),
    ("C10", M, "        elif any(i.get(\"cost_error\") for i in iters):\n", "        elif False:\n",
     "P2: an unpriceable usage is not a FAIL in the matrix", ""),
    ("C11", G, "        if st.st_uid != root_uid or st.st_mode & 0o022:\n", "        if st.st_mode & 0o022:\n",
     "P9: a non-root-owned system tool is trusted", ""),
    ("C12", G, "\"strength\": ANCHOR_STRENGTH},", "\"strength_absent\": 1},", "P6: anchor strength not declared", ""),
    ("C13", H, "            scr[pin[\"realpath\"]] = pin[\"sha256\"]\n", "            pass\n",
     "P1: the pinned binary is not accepted as the script it is", ""),
    ("C14", G, "            return None\n        if x.startswith(\"-\"):\n            continue\n",
     "            return None\n        if x.startswith(\"-\"):\n            return None\n",
     "P1: an interpreter option before the script hides the script", ""),
]

def _copy_tree(d: pathlib.Path) -> None:
    if d.exists():
        shutil.rmtree(d)
    for sub in COPY:
        shutil.copytree(REPO / sub, d / sub, ignore=shutil.ignore_patterns("__pycache__"))
    for f in COPY_FILES:
        if (REPO / f).exists():
            (d / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(REPO / f, d / f)
    (d / "docs/qa").mkdir(parents=True, exist_ok=True)  # the evidence-inside-repo tests target docs/qa


def _suite(d: pathlib.Path, sandbox: list[str]) -> dict:
    t0 = time.time()
    # N2/N12: umask 022 so a mode mutant (0o777 / 0o644) is observable; the code under test must set modes itself
    r = subprocess.run([*sandbox, "env", "PYTHONDONTWRITEBYTECODE=1", sys.executable, "-W", "ignore",
                        "-m", "unittest", *SUITES], cwd=d, capture_output=True, text=True, timeout=1800,
                       check=False, umask=0o022)
    failed = [ln.split(" (")[0].split(": ", 1)[-1] for ln in r.stderr.splitlines() if ln.startswith(("FAIL:", "ERROR:"))]
    ran = next((ln for ln in r.stderr.splitlines() if ln.startswith("Ran ")), "Ran ?")
    return {"rc": r.returncode, "failed": failed, "ran": ran, "tail": (r.stderr.strip().splitlines() or ["?"])[-1],
            "secs": round(time.time() - t0, 1)}


def baseline(workdir: pathlib.Path, sandbox: list[str], tag: str) -> dict:
    d = workdir / f"baseline_{tag}"
    _copy_tree(d)
    out = _suite(d, sandbox)
    out["status"] = "GREEN" if out["rc"] == 0 else "RED"
    shutil.rmtree(d, ignore_errors=True)
    print(f"BASELINE_{tag}", json.dumps(out), flush=True)
    return out


# Mutants argued EQUIVALENT (the mutated program behaves the same for every input the tools accept). A survivor
# listed here is reported "EQUIVALENT", never counted as killed and never hidden; a listed mutant that dies is KILLED.
EQUIVALENT = {
    "R14": ("live_env_refusals() refuses LH_FAKE_NOW_UTC in live mode before the `fake and not hermetic` branch "
            "can be reached, so the inner check is unreachable in live mode; the outer layer is mutant B11 (killed)"),
    "V06b": ("subprocess.run resolves a bare executable name against the PATH of the env it is given "
             "(os.get_exec_path(env)), and that env is {'PATH': CLEAN_PATH}; the caller's PATH cannot answer; "
             "removing that env is mutant V06c"),
    "B24": ("_private_fd() fchmods any group/other bits away right after os.open and before anything is written, so "
            "the creation mode never reaches a file holding data; for an existing file the mode argument is ignored "
            "by open(2); the observable mode after every write is 0600 either way. PREMISE (P7): every evidence, "
            "ledger and anchor file is created through _private_fd(); no other open()/os.open() of such a file exists "
            "(checked by grep at round 4: write_private, _append_chained and _Lock all call _private_fd)"),
}


def one(workdir: pathlib.Path, sandbox: list[str], m) -> tuple[str, dict]:
    mid, f, old, new, desc, orig = m
    d = workdir / f"m_{mid}"
    _copy_tree(d)
    p = d / f
    src = p.read_text()
    n = src.count(old)
    if n != 1:
        res = {"desc": desc, "status": f"INVALID (needle count {n})"}
    else:
        p.write_text(src.replace(old, new))
        o = _suite(d, sandbox)
        res = {"desc": desc, "status": "KILLED" if o["rc"] != 0 else "SURVIVED", "tail": o["tail"],
               "killed_by": o["failed"][:6], "secs": o["secs"]}
        if res["status"] == "SURVIVED" and mid in EQUIVALENT:
            res["status"] = "EQUIVALENT"
            res["equivalence"] = EQUIVALENT[mid]
    if orig:
        res["orig_needle"] = orig
    shutil.rmtree(d, ignore_errors=True)
    print(mid, json.dumps(res), flush=True)
    return mid, res


def run(workdir: pathlib.Path, sandbox: list[str], only: set[str], jobs: int) -> dict:
    todo = [m for m in MUT if not only or m[0] in only]
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, jobs)) as ex:
        return dict(ex.map(lambda m: one(workdir, sandbox, m), todo))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--workdir")
    ap.add_argument("--sandbox")
    ap.add_argument("--out")
    ap.add_argument("--jobs", type=int, default=1, help="mutants run in parallel (each in its own copy)")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    if a.workdir:
        return mutate(a, pathlib.Path(a.workdir).resolve())
    # our own directory, chosen and removed by scripts/lib/scratch_root.py (passwd-home predicate, free-space floor, byte budget, 12.9)
    sys.path.insert(0, str(REPO / "scripts" / "lib"))
    sys.dont_write_bytecode = True
    import scratch_root
    made = scratch_root.make_or_exit("lhm_", 1 << 29, skip_undeclared=True)
    try:
        return mutate(a, pathlib.Path(made).resolve())
    finally:
        scratch_root.remove(made)


def mutate(a: argparse.Namespace, wd: pathlib.Path) -> int:
    if wd == REPO or REPO in wd.parents:
        print("refused: --workdir must be outside the repository", file=sys.stderr)
        return 64
    wd.mkdir(parents=True, exist_ok=True)
    if a.sandbox is None:
        sb = ["bash", str(REPO / "tests/testing/fixtures/hermetic_sandbox.sh"), "--tmpdir", str(wd / "tmp"),
              "--hits", str(wd / "hits/hits.log"), "--"]
    else:
        sb = a.sandbox.split()
    if not sb:  # P3: a mutant that disables a live refusal must never reach the real window state
        print("refused: --sandbox is required (e.g. tests/testing/fixtures/hermetic_sandbox.sh --tmpdir D --hits F --)",
              file=sys.stderr)
        return 64
    # N2: a kill counts only between two GREEN baselines of the unmutated tree (same copy procedure, same sandbox)
    before = baseline(wd, sb, "before")
    if before["status"] != "GREEN":
        print("refused: the baseline before the mutants is RED; no mutant result is meaningful", file=sys.stderr)
        return 2
    res = run(wd, sb, set(a.ids), a.jobs)
    after = baseline(wd, sb, "after")
    out = {"baseline_before": before, "baseline_after": after, "mutants": res}
    if a.out:
        pathlib.Path(a.out).write_text(json.dumps(out, indent=1) + "\n")
    if after["status"] != "GREEN":
        print("refused: the baseline after the mutants is RED; the kills cannot be attributed", file=sys.stderr)
        return 2
    eq = sorted(k for k, v in res.items() if v["status"] == "EQUIVALENT")
    bad = {k: v["status"] for k, v in res.items() if v["status"] not in ("KILLED", "EQUIVALENT")}
    print(f"baselines=GREEN,GREEN mutants={len(res)} killed={len(res) - len(bad) - len(eq)} "
          f"equivalent={eq} not_killed={bad}", flush=True)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
