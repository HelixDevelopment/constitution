#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the live harness (live_guard / live_agent_harness / live_model_matrix).

PURPOSE   Each mutant is applied to a fresh copy of the tree (exact-once needle replace: a needle that does not
          occur exactly once is reported INVALID, never "survived"), then the three hermetic suites run in that copy.
          KILLED = at least one test fails or errors. Every mutant here MUST be KILLED.
USAGE     run_live_harness_mutants.py --workdir DIR [--sandbox CMD] [--out FILE] [--jobs N] [--extra FILE]
                                        [--suites M1,M2] [--failfast] [MID ...]
            --workdir  scratch directory OUTSIDE the repository for the mutant copies (required)
            --sandbox  command prefix for each suite run (REQUIRED, P3): tests/testing/hermetic_sandbox.sh ... --
            --extra    a JSON list of further mutants [id, file, needle, replacement, description, orig] (round 6:
                       the generated one-per-guard-site mutants, tests/testing/gen_guard_site_mutants.py)
            --failfast stop each mutant run at its first failure (a kill needs only one); baselines always run in full
            --suites   run only these test modules (baselines and mutants alike; a kill then means "killed by
                       these modules" and is reported with the module list)
INPUTS    the current tree (this file's repository); no network, no credentials, no real agent binary.
OUTPUTS   one JSON object per mutant on stdout; --out writes the whole result map.
          A baseline run of the UNMUTATED copy is made before and after the mutants; a kill counts only between two
          GREEN baselines (N2), otherwise the runner refuses to report.
EXIT      0 all KILLED · 1 a SURVIVED, INCONCLUSIVE or INVALID mutant · 2 a baseline RED · 64 usage.
          Round 6b: KILLED needs a non-timeout test failure (classify()); a run that only timed out, never ran
          or exceeded SUITE_WALL_S is INCONCLUSIVE and must be re-run on a quieter host, never counted.
ORIGIN    R01..R20 are the independent reviewer's mutants of round 1 (needles re-targeted to the round-2 code where the
          code under them changed; the original needle is kept in `orig`). A01.. are the author's own mutants of round
          2; V.. are the reviewer's round-2 survivors (N6); B.. are the author's mutants of the round-3 guards; X.. are
          the round-3 reviewer's mutants (verbatim); C.. are the author's mutants of the round-4 structural guards;
          RV.. are the round-4 reviewer's mutants (verbatim, RV12..RV14 controls); D.. are the author's round-5 mutants;
          RW.. are the round-5 reviewer's mutants (verbatim where the code under them is unchanged, else re-targeted
          with the reviewer's needle kept in `orig`); E.. are the author's round-6 (structural) mutants.
"""
from __future__ import annotations

import argparse
import concurrent.futures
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
COPY_FILES = ["docs/scripts/live_agent_harness.md"]  # N2: the docs the suites may read
SUITES = ["tests.testing.test_live_guard", "tests.testing.test_live_agent_harness",
          "tests.testing.test_live_model_matrix_guarded", "tests.testing.test_live_round5",
          "tests.testing.test_live_round6"]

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
    ("B10", G, "            ok, why = attest_holder(e, attested, scripts, native)\n", "            ok, why = True, \"mutant\"\n",
     "identity: socket holder not attested (N1)", "            ok, why = attest_holder(e, attested, scripts)\n"),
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
    ("B22", H, ("            return 2 if (not summary_ok or any(r[\"verdict\"] == \"BLIND\" for r in results.values()))"
                " else 0\n"),
     "            return 0\n", "harness: dry-run with a BLIND row exits 0 (N12)",
     "            return 2 if any(r[\"verdict\"] == \"BLIND\" for r in results.values()) else 0\n"),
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
    ("C01", G, "    if not INTERPRETER_RX.match(os.path.basename(real)):\n        return False, (",
     "    if True:\n        return True, (", "P1: an interpreter holder needs no pinned script",
     "    if not INTERPRETER_RX.match(os.path.basename(real)):\n        return True"),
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
    ("C11", G, "        if st.st_uid != root_uid or bad_mode:\n", "        if bad_mode:\n",
     "P9: a non-root-owned system tool is trusted", "        if st.st_uid != root_uid or st.st_mode & 0o022:\n"),
    ("C12", G, "\"strength\": ANCHOR_STRENGTH},", "\"strength_absent\": 1},", "P6: anchor strength not declared", ""),
    ("C13", H, "            scr[pin[\"realpath\"]] = pin[\"sha256\"]\n", "            pass\n",
     "P1: the pinned binary is not accepted as the script it is", ""),
    ("C14", G, "            if x in safe:\n                continue\n",
     "            if False:\n                continue\n",
     "P1: an interpreter option before the script hides the script",
     "            return None\n        if x.startswith(\"-\"):\n            continue\n"),
    # ---- round 4: the independent reviewer's mutants RV01..RV14, adopted VERBATIM (review_harness_r4.md section 5;
    # RV12..RV14 are its controls). Each needle is the reviewer's own and still occurs exactly once.
    ("RV01", G, '"stat": [st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns, st.st_ctime_ns]}',
     '"stat": [st.st_dev, st.st_ino, st.st_size]}', "P5: pin ignores mtime/ctime (in-place swap-and-restore)", ""),
    ("RV02", G, "    fd = os.open(real, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)\n",
     "    fd = os.open(path, os.O_RDONLY | os.O_CLOEXEC)\n", "P5: pin hashes the declared name, follows symlinks", ""),
    ("RV03", G, "    for q in {str(path), os.path.realpath(path)}:\n", "    for q in {str(path)}:\n",
     "P9: a root-owned symlink to a user-writable tool is trusted", ""),
    ("RV04", H, "            if not self.hermetic:  # P9\n", "            if False:  # P9\n",
     "P9: harness live mode never checks timeout/git ownership", ""),
    ("RV05", M, 's["curl"] = os.path.realpath(G.assert_trusted_tool(G.tool_path("curl")))  # P9',
     's["curl"] = os.path.realpath(G.tool_path("curl"))  # P9', "P9: matrix live curl not checked", ""),
    ("RV06", H, "        if not self.hermetic:\n            ok, why = G.clock_synchronised()\n",
     "        if False:\n            ok, why = G.clock_synchronised()\n", "harness live mode skips the NTP gate", ""),
    ("RV07", M, '            if ip is None or it.get("curl_changed"):\n', "            if ip is None:\n",
     "P5: matrix ignores a curl changed during the probe", ""),
    ("RV08", G, '_CRED_NAME = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL|AUTH|COOKIE|SESSION)", re.IGNORECASE)',
     '_CRED_NAME = re.compile(r"(KEY)", re.IGNORECASE)', "redaction: only *KEY* env names redacted", ""),
    ("RV09", G, '        if x in ("-c", "-e", "-m", "--eval", "-p", "--print", "-E"):\n', '        if x in ("-c",):\n',
     "P1: only -c recognised as an inline program", ""),
    ("RV10", G, 'INTERPRETER_RX = re.compile(r"^(node|nodejs|python[0-9.]*|bash|sh|dash|zsh|perl|ruby|deno|bun)$")',
     'INTERPRETER_RX = re.compile(r"^(python[0-9.]*)$")', "P1: node/bash/sh... not treated as interpreters", ""),
    ("RV11", G, "overlap = rs < cfg.end and cfg.start < re_", "overlap = rs <= cfg.end and cfg.start <= re_",
     "X5 boundary: touching windows refused (false-positive direction)", ""),
    ("RV12", H, "        if fpin is not None and not G.pin_unchanged(fpin):", "        if fpin is None:",
     "control: pin_unchanged never consulted after the call", ""),
    ("RV13", G, '    bad = sorted(k for k in env if k.startswith(("LH_", "LM_", "LIVE_")) and k not in LIVE_ALLOWED)',
     '    bad = sorted(k for k in env if k.startswith(("LH_", "LIVE_")) and k not in LIVE_ALLOWED)',
     "control: LM_* no longer refused in live mode", ""),
    ("RV14", G, "    except OSError:\n        return False\n\n\ndef assert_trusted_tool",
     "    except OSError:\n        return True\n\n\ndef assert_trusted_tool", "control: a vanished pinned file is unchanged", ""),
    # ---- round 5: the author's mutants of the round-5 structural guards (D01..)
    ("D01", H, "        elif not nat:  # option A", "        elif False:  # option A",
     "Q1 option A: an interpreter-held agent reaches PASS", ""),
    ("D02", G, "            if sha256_file(real) == native[real]:\n", "            if True:\n",
     "Q1: a native holder swapped after the pin counts as native", ""),
    ("D03", G, "        if native[real] != got:\n", "        if False:\n", "Q1: a native-pin mismatch accepted", ""),
    ("D04", G, '            return None, f"has the unrecognised interpreter option {x} before its script (fail closed)"\n',
     "            continue\n", "Q1(b): an unknown interpreter option before the script fails open", ""),
    ("D05", G, "    if not INTERPRETER_RX.match(os.path.basename(real)):\n        return False, (",
     "    if not INTERPRETER_RX.match(os.path.basename(real)):\n        return True, (",
     "Q1(c): an attested non-interpreter non-native exe accepted on its hash alone", ""),
    ("D06", G, "                if not CHILD_CRED_NAME.fullmatch(x) or x.startswith(CHILD_CRED_DENY):\n",
     "                if False:\n",
     "Q1(e): a non-credential name (NODE_OPTIONS) passes as a credential", "                if not _CRED_NAME.search(x):  # R5"),
    ("D07", H, '            native[pin["realpath"]] = pin["sha256"]\n', "            pass\n",
     "Q1: the pinned binary is never native (option A never PASS)", ""),
    ("D08", G, ('    except OSError as e:  # R5/Q2: lock, open, write or fsync of the ledger failed\n'
                '        out["cost_error"] = f"ledger I/O failed ({type(e).__name__})"\n'), "",
     "Q2: OSError in the first settle attempt raises", ""),
    ("D09", G, "    except (OSError, UnicodeError) as e:  # R5/Q2: never raises",
     "    except (KeyError,) as e:  # R5/Q2: never raises", "Q2: OSError/UnicodeError in the second attempt raises", ""),
    ("D10", G, ('    except UnicodeError as e:  # R5/Q2: before ValueError (UnicodeDecodeError is one): a ledger fault, not the usage\n'
                '        out["cost_error"] = f"ledger could not be decoded ({type(e).__name__})"\n'), "",
     "Q2: a ledger decode fault reported as a malformed usage", ""),
    ("D11", G, "    except UnicodeError as e:\n        raise GuardRefused(f\"{what}: not valid UTF-8",
     "    except KeyError as e:\n        raise GuardRefused(f\"{what}: not valid UTF-8",
     "Q2: the chained reader lets a decode fault escape", ""),
    ("D12", G, "        if rx is not None and (any(rx.search(leaf) for leaf in _string_leaves(back))\n",
     "        if False and (any(rx.search(leaf) for leaf in _string_leaves(back))\n",
     "Q3: the post-serialisation re-check is skipped",
     "    if any(v in leaf for leaf in _string_leaves(back) for v in vals):\n"),
    ("D13", G, "            if isinstance(o, str):\n                return redact(o, env)\n",
     "            if isinstance(o, str):\n                return o\n", "Q3: string leaves not redacted",
     "        if isinstance(o, str):\n            return redact(o, env)\n"),
    ("D14", H, '            G.write_private(p, G.dumps_redacted(safe, indent=2, sort_keys=True) + "\\n")\n',
     '            G.write_private(p, G.redact(json.dumps(safe, indent=2, sort_keys=True)) + "\\n")\n',
     "Q3: harness evidence redacted as serialised text", ""),
    ("D15", M, 'G.write_private(evid / "matrix.json", G.dumps_redacted(doc, indent=2) + "\\n")',
     'G.write_private(evid / "matrix.json", G.redact(json.dumps(doc, indent=2)) + "\\n")',
     "Q3: matrix.json redacted as serialised text", ""),
    ("D16", G, "        forms.add(json.dumps(v)[1:-1])\n", "", "Q3: the JSON-escaped spelling of a secret not redacted", ""),
    ("D17", G, "    return ok and sok, {", "    return ok, {", "Q3: self-check ignores the structured path", ""),
    ("D18", H, '                errors.append(G.dumps_redacted(o["error"])[:400])', '                errors.append(json.dumps(o["error"])[:400])',
     "Q3: wire error truncated before redaction", ""),
    ("D19", G, "            out.append(dumps_redacted(obj, env))\n", "            out.append(redact(json.dumps(obj), env))\n",
     "Q3: NDJSON stdout redacted as text", ""),
    ("D20", G, "        bad_mode = (st.st_mode & 0o022) and not stat.S_ISLNK(st.st_mode)\n",
     "        bad_mode = st.st_mode & 0o022\n", "RV03 fix: a symlink's own 0777 mode refuses a safe tool (false refusal)", ""),
    # ---- round 5: the independent reviewer's mutants (rw_mutants.py), adopted; RW03 and RW07 re-targeted (orig kept)
    ("RW02", G, "        forms.add(json.dumps(v, ensure_ascii=False)[1:-1])\n", "",
     "Q3: the ensure_ascii=False escaped spelling of a secret is not redacted", ""),
    ("RW03", G, "            if isinstance(obj, (dict, list)):\n                out.append(dumps_redacted(obj, env))\n",
     "            if isinstance(obj, dict):\n                out.append(dumps_redacted(obj, env))\n",
     "Q3: an NDJSON line that is a JSON list is redacted as text",
     "        if isinstance(obj, (dict, list)):\n            out.append(dumps_redacted(obj, env))\n"),
    ("RW05", G, "        st = os.lstat(q)  # R5", "        st = os.stat(q)  # R5",
     "P9: the link itself is not checked (stat follows it): a user-owned symlink to a root tool is trusted", ""),
    ("RW07", M, '                     G.redact(str(iters[0].get("text") or ""))[:24]))',
     '                     G.redact(str(iters[0].get("text") or "")[:24])))',
     "Q3 (matrix): matrix.tsv text cell truncated BEFORE redaction",
     '                     G.redact(iters[0]["text"] or "")[:24]))'),
    ("RW08", H, '        rec["stderr_excerpt"] = G.redact(err or "")[-600:]\n',
     '        rec["stderr_excerpt"] = G.redact((err or "")[-600:])\n',
     "Q3 (harness): stderr excerpt cut BEFORE redaction", ""),
    ("RW09", G, "        except OSError:\n            continue\n    return False, NATIVE_HOLDER_REASON",
     "        except OSError:\n            return True, 'unreadable'\n    return False, NATIVE_HOLDER_REASON",
     "option A: an unreadable native holder counts as native", ""),
    ("RW13", G, '        return False, f"socket holder {real} unreadable"\n',
     '        return True, f"socket holder {real} unreadable"\n',
     "an unreadable attested socket holder is accepted (fail-open)", ""),
    ("RW14", G, '        return False, f"script {script} of socket holder {real} unreadable"\n',
     '        return True, f"script {script} of socket holder {real} unreadable"\n',
     "an unreadable pinned interpreter script is accepted (fail-open)", ""),
    # ---- round 6: the author's mutants of the structural replacement (F-1 envelope, F-2 matcher, F-3, F-6..F-9)
    ("E01", H, "            st = G.settle_usage(self.ledger, self.prices, cid, model, u)  # P2: the one never-raising path\n",
     '            st = {"actual_usd": None, "charged_usd": None, "basis": None, "cost_error": None, "settled": False}\n',
     "F-1 harness: the envelope never settles", ""),
    ("E02", H, "        except Exception as e:  # noqa: BLE001 — every post-call fault is BLIND, never a crash\n",
     "        except G.GuardRefused as e:  # noqa: BLE001 — every post-call fault is BLIND, never a crash\n",
     "F-1 harness: a non-guard post-call fault escapes the envelope", ""),
    ("E03", H, '                if rec.get("post_call_error"):\n                    v, why = "BLIND"',
     '                if False:\n                    v, why = "BLIND"',
     "F-1 harness: a post-call fault is evaluated as if the call completed", ""),
    ("E04", H, "            except Exception as e:  # noqa: BLE001 — F-1: one agent's fault never stops the next agent\n",
     "            except G.GuardRefused as e:  # noqa: BLE001 — F-1: one agent's fault never stops the next agent\n",
     "F-1 harness: a fault outside a call stops the remaining agents", ""),
    ("E05", H, 'errors="replace", env=env, start_new_session=True)  # F-1: agent bytes never raise',
     'env=env, start_new_session=True)  # F-1: agent bytes never raise',
     "F-1 harness: invalid UTF-8 from the agent is a decode fault", ""),
    ("E06", M, "                st = G.settle_usage(ledger, prices, cid, model, u)  # P2: the one never-raising settle path\n",
     '                st = {"charged_usd": None, "basis": None, "settled": False, "cost_error": None}\n',
     "F-1 matrix: the envelope never settles", ""),
    ("E07", M, "                if rm is not None and not isinstance(rm, str):\n", "                if False:\n",
     "F-1 matrix: a non-string reported model is not a post-call fault", ""),
    ("E08", M, '        if any(i.get("post_call_error") for i in iters):\n', "        if False:\n",
     "F-1 matrix: a post-call fault is not BLIND", ""),
    ("E09", G, "                    if rk != k:\n", "                    if False:\n",
     "F-1 redaction: a key holding a secret is not replaced by a unique marker (keys merge, values drop)", ""),
    ("E10", G, "        return _redact_split(red, rx) if rx is not None else red\n", "        return red\n",
     "F-2 redaction: a secret split across JSON leaves is not found", ""),
    ("E11", G, "        forms |= _base64_fragments(v)\n", "",
     "F-2 redaction: base64 spellings of a secret are not matched", ""),
    ("E12", G, '_BREAK = r"(?:\\r?\\n|\\\\r?\\\\n|\\\\n)?"', '_BREAK = r""',
     "F-2 redaction: a secret wrapped across lines is not matched", ""),
    ("E13", G, '        _MATCHER_CACHE[key] = re.compile("|".join(sorted(parts, key=len, reverse=True)), re.IGNORECASE)\n',
     '        _MATCHER_CACHE[key] = re.compile("|".join(sorted(parts, key=len, reverse=True)))\n',
     "F-2 redaction: case-folded spellings are not matched", ""),
    ("E14", G, " and k not in NON_SECRET_ENV and v and len(v) >= 6}", " and v and len(v) >= 6}",
     "F-8 redaction: desktop-session values are treated as credentials", ""),
    ("E15", G, '            return _unproven(kw, "a credential value survived redaction; the document was not written")\n',
     "            return txt\n", "F-1/F-2: a document that still leaks is written", ""),
    ("E16", G, "    except Exception as e:  # noqa: BLE001 — round 6 (F-9): settle never raises, whatever the fault\n",
     "    except ArithmeticError as e:  # noqa: BLE001 — round 6 (F-9): settle never raises, whatever the fault\n",
     "F-9: settle_usage lets an unexpected fault escape", ""),
    ("E17", G, "    safe = SAFE_INTERPRETER_FLAGS.get(interpreter_family(e.get(\"exe\") or (argv[0] if argv else \"\")), frozenset())\n",
     "    safe = SAFE_INTERPRETER_FLAGS[\"python\"] | SAFE_INTERPRETER_FLAGS[\"node\"]\n",
     "F-6: one safe-flag set for every interpreter family (bash -s / perl -S skipped)", ""),
    ("E18", G, "    if native and real in native and not INTERPRETER_RX.match(os.path.basename(real)):  # F-7: never an interpreter\n",
     "    if native and real in native:  # F-7: never an interpreter\n",
     "F-7: attest_holder accepts a pinned interpreter as native", ""),
    ("E19", G, "        if real not in native or INTERPRETER_RX.match(os.path.basename(real)):  # F-7: an interpreter is never native\n",
     "        if real not in native:  # F-7: an interpreter is never native\n",
     "F-7: native_holder accepts a pinned interpreter as native", ""),
    ("E20", G, " or x.startswith(CHILD_CRED_DENY):\n", ":\n",
     "F-3: a credential-suffixed but behaviour-changing name (NODE_AUTH_TOKEN) passes to the child", ""),
    ("E21", G, "    if not isinstance(model, str):  # round 6: a non-string reported model is refused, never an AttributeError\n",
     "    if False:  # round 6: a non-string reported model is refused, never an AttributeError\n",
     "tier: a non-string model id is not refused", ""),
    ("E22", G, "        return o if math.isfinite(o) else repr(o)\n", "        return o\n",
     "F-1: a non-finite number makes the whole document unwritable", ""),
    ("E23", G, "        if len(paths) >= 2:\n            o = _redact_split_once(o, rx, set(paths))\n",
     "        if len(paths) >= 2:\n            pass\n",
     "F-2: a split between same-key leaves with other fields interleaved (NDJSON deltas) is not found", ""),
    # ---- round 6b: the author's envelope-gap guards (record before reservation, settle preamble, provider types)
    ("E24", H, "                rec = self.base_record(name, spec, i, argv, model, scratch)\n                try:\n"
               "                    self.ledger.reserve(cid, name, model, proj, pst)\n",
     "                try:\n                    self.ledger.reserve(cid, name, model, proj, pst)\n"
     "                    rec = self.base_record(name, spec, i, argv, model, scratch)\n",
     "F-1: the call record is built after the reservation (a fault there leaves it unsettled)", ""),
    ("E25", H, "            except Exception as e:  # noqa: BLE001\n                u = None\n",
     "            except ValueError as e:  # noqa: BLE001\n                u = None\n",
     "F-1: the settle preamble raises on a malformed identity (settle never runs)", ""),
    ("E26", M, "                    if fv is not None and not isinstance(fv, str):\n                        raise TypeError(",
     "                    if False:\n                        raise TypeError(",
     "F-1: a non-string provider field (error type, response id, text) is accepted", ""),
    ("E27", M, "                        it[fk] = f\"<non-string {type(fv).__name__}>\"\n",
     "                        pass\n",
     "F-1: a poisoned provider field is left in the iteration after the fault is recorded", ""),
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


FAILFAST = False  # round 6: --failfast stops a MUTANT run at its first failure (baselines always run in full)


SUITE_WALL_S = 7200  # round 6b: one suite run may take > 1800 s on a loaded host; a wall timeout is INCONCLUSIVE
_BLOCK_SEP = "=" * 70 + "\n"


def classify(rc, stderr: str) -> tuple[str, str]:
    """Round 6b (§11.4.273): what a mutant's suite run proves. KILLED needs at least one FAIL/ERROR block whose
    traceback is not a timeout (a test's own subprocess limit firing under host load proves nothing about the
    mutant). A run that never reached "Ran N tests" (sandbox refusal, import crash, wall timeout), a non-zero exit
    with no failure block, or rc 0 with a failure block is INCONCLUSIVE, never KILLED and never SURVIVED."""
    if rc is None:
        return "INCONCLUSIVE", f"suite wall timeout ({SUITE_WALL_S} s)"
    ran = any(ln.startswith("Ran ") for ln in stderr.splitlines())
    if not ran:
        return "INCONCLUSIVE", f"suite did not run (rc {rc}, no 'Ran N tests' line)"
    blocks = [b for b in stderr.split(_BLOCK_SEP) if b.startswith(("FAIL: ", "ERROR: "))]
    real = [b for b in blocks if "TimeoutExpired" not in b]
    if rc == 0:
        return ("SURVIVED", "suite green") if not blocks else ("INCONCLUSIVE", "rc 0 with a failure block")
    if real:
        return "KILLED", f"{len(real)} non-timeout failure(s)"
    if blocks:
        return "INCONCLUSIVE", f"only timeout failures ({len(blocks)}): host load, not the mutant"
    return "INCONCLUSIVE", f"rc {rc} with no failure block"


def run_outcome(o: dict) -> str:
    """One suite result as KILLED / TIMEOUT / SURVIVED / NORUN for the timeout confirmation (round 6b)."""
    if o["class"] in ("KILLED", "SURVIVED"):
        return o["class"]
    return "TIMEOUT" if o["class_why"].startswith("only timeout failures") else "NORUN"


def confirm_decision(mutant: list, control: list) -> tuple[str, str]:
    """Round 6b: a hang-type mutant is observable only as a timeout. Re-running just the timed-out tests,
    interleaved control, mutant, control, mutant: KILLED only if the mutant failed (KILLED or TIMEOUT) both times
    AND the unmutated control was GREEN both times; a mutant that passes once is SURVIVED; anything else
    (a control hit by load, a run that never ran) stays INCONCLUSIVE."""
    if len(mutant) != 2 or len(control) != 2:
        return "INCONCLUSIVE", f"confirmation needs 2 mutant and 2 control runs, got {len(mutant)}/{len(control)}"
    if "SURVIVED" in mutant:
        return "SURVIVED", "the mutant passed the timed-out tests on a confirmation run"
    if "NORUN" in mutant:
        return "INCONCLUSIVE", "a confirmation run of the mutant never ran"
    if control != ["GREEN", "GREEN"]:
        return "INCONCLUSIVE", f"unmutated control not green in the same window: {control}"
    return "KILLED", f"timeout kill confirmed: mutant {mutant}, unmutated control {control}"


def baseline_status(rc, stderr: str) -> str:
    """GREEN only when the suite ran to its end and printed OK (round 6b)."""
    lines = [ln.strip() for ln in stderr.splitlines()]
    ok = any(ln == "OK" or ln.startswith("OK (") for ln in lines)
    return "GREEN" if rc == 0 and any(ln.startswith("Ran ") for ln in lines) and ok else "RED"


def _suite(d: pathlib.Path, sandbox: list[str], select=()) -> dict:
    t0 = time.time()
    sel = [x for t in select for x in ("-k", t)]  # round 6b: confirmation re-runs only the named tests
    # N2/N12: umask 022 so a mode mutant (0o777 / 0o644) is observable; the code under test must set modes itself
    try:
        r = subprocess.run([*sandbox, "env", "PYTHONDONTWRITEBYTECODE=1", sys.executable, "-W", "ignore",
                            "-m", "unittest", *(["-f"] if FAILFAST and not select else []), *sel, *SUITES], cwd=d, capture_output=True,
                           text=True, timeout=SUITE_WALL_S, check=False, umask=0o022)
        rc, err = r.returncode, r.stderr
    except subprocess.TimeoutExpired as e:  # round 6b: never abort the whole run; this run is INCONCLUSIVE
        rc, err = None, (e.stderr or b"").decode(errors="replace") if isinstance(e.stderr, bytes) else (e.stderr or "")
    failed = [ln.split(" (")[0].split(": ", 1)[-1] for ln in err.splitlines() if ln.startswith(("FAIL:", "ERROR:"))]
    ran = next((ln for ln in err.splitlines() if ln.startswith("Ran ")), "Ran ?")
    status, why = classify(rc, err)
    return {"rc": rc, "failed": failed, "ran": ran, "tail": (err.strip().splitlines() or ["?"])[-1],
            "secs": round(time.time() - t0, 1), "class": status, "class_why": why,
            "green": baseline_status(rc, err) == "GREEN"}


def baseline(workdir: pathlib.Path, sandbox: list[str], tag: str) -> dict:
    global FAILFAST
    d = workdir / f"baseline_{tag}"
    _copy_tree(d)
    ff, FAILFAST = FAILFAST, False  # a baseline is never cut short: GREEN means every test ran and passed
    try:
        out = _suite(d, sandbox)
    finally:
        FAILFAST = ff
    out["status"] = "GREEN" if out["green"] else "RED"
    shutil.rmtree(d, ignore_errors=True)
    print(f"BASELINE_{tag}", json.dumps(out), flush=True)
    return out


# Mutants argued EQUIVALENT (the mutated program behaves the same for every input the tools accept). A survivor
# listed here is reported "EQUIVALENT", never counted as killed and never hidden; a listed mutant that dies is KILLED.
EQUIVALENT = {
    "RW02": ("json.dumps(v, ensure_ascii=False) escapes only the quote, the backslash and the control characters "
             "(U+0000..U+001F, as \\b \\f \\n \\r \\t or \\u00XX) and leaves every other character as is; each of those "
             "spellings is already a per-character alternative of the matcher (_JSON_ESC, \\uXXXX, the raw character; "
             "IGNORECASE), so the whole-string form is matched without the removed line. Round 6 check: 3000 random "
             "secrets over control characters, quote, backslash, slash, non-ASCII, astral and U+2028 characters, "
             "0 misses with the line removed; control needle: with the per-character alternatives cut to the raw "
             "character the same check misses (the instrument can see a miss)"),
    "R14": ("live_env_refusals() refuses LH_FAKE_NOW_UTC in live mode before the `fake and not hermetic` branch "
            "can be reached, so the inner check is unreachable in live mode; the outer layer is mutant B11 (killed)"),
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
        res = {"desc": desc, "status": o["class"], "why": o["class_why"], "tail": o["tail"],
               "killed_by": o["failed"][:6], "secs": o["secs"]}
        if res["status"] == "SURVIVED" and mid in EQUIVALENT:
            res["status"] = "EQUIVALENT"
            res["equivalence"] = EQUIVALENT[mid]
    if orig:
        res["orig_needle"] = orig
    shutil.rmtree(d, ignore_errors=True)
    print(mid, json.dumps(res), flush=True)
    return mid, res


def confirm_one(workdir: pathlib.Path, sandbox: list[str], m, tests) -> tuple[str, dict]:
    """Round 6b: interleaved control, mutant, control, mutant runs of only `tests`; see confirm_decision()."""
    mid, f, old, new, desc, _orig = m
    ctl, mut = workdir / f"c_{mid}_control", workdir / f"c_{mid}_mutant"
    _copy_tree(ctl)
    _copy_tree(mut)
    p = mut / f
    src = p.read_text()
    if src.count(old) != 1:
        return mid, {"desc": desc, "status": f"INVALID (needle count {src.count(old)})"}
    p.write_text(src.replace(old, new))
    runs = []
    for d in (ctl, mut, ctl, mut):
        runs.append(_suite(d, sandbox, select=tests))
    control = ["GREEN" if r["green"] else "RED" for r in runs[0::2]]  # a selection matching 0 tests is RED (rc 5)
    mutant = [run_outcome(r) for r in runs[1::2]]
    st, why = confirm_decision(mutant, control)
    for d in (ctl, mut):
        shutil.rmtree(d, ignore_errors=True)
    res = {"desc": desc, "status": st, "why": why, "confirm_tests": list(tests),
           "confirm_runs": [{k: r[k] for k in ("class", "class_why", "ran", "secs", "failed")} for r in runs]}
    print(mid, json.dumps(res), flush=True)
    return mid, res


def run(workdir: pathlib.Path, sandbox: list[str], only: set[str], jobs: int, extra=()) -> dict:
    todo = [m for m in [*MUT, *extra] if not only or m[0] in only]
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, jobs)) as ex:
        return dict(ex.map(lambda m: one(workdir, sandbox, m), todo))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--workdir", required=True)
    ap.add_argument("--sandbox", default="")
    ap.add_argument("--out")
    ap.add_argument("--jobs", type=int, default=1, help="mutants run in parallel (each in its own copy)")
    ap.add_argument("--extra", help="JSON list of further mutants")
    ap.add_argument("--suites", help="comma list of test modules (default: all live-harness suites)")
    ap.add_argument("--failfast", action="store_true",
                    help="stop each MUTANT run at its first failure (a kill needs one failure; baselines run in full)")
    ap.add_argument("--confirm", help="round 6b: results JSON of an earlier run; re-run only its timeout-only "
                                      "INCONCLUSIVE mutants against an interleaved unmutated control")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    extra = [tuple(m) for m in json.loads(pathlib.Path(a.extra).read_text())] if a.extra else []
    ids = [m[0] for m in [*MUT, *extra]]
    if len(set(ids)) != len(ids):
        print("refused: duplicate mutant ids", file=sys.stderr)
        return 64
    global FAILFAST
    FAILFAST = a.failfast
    if a.suites:
        SUITES[:] = [x for x in a.suites.split(",") if x]
    wd = pathlib.Path(a.workdir).resolve()
    if wd == REPO or REPO in wd.parents:
        print("refused: --workdir must be outside the repository", file=sys.stderr)
        return 64
    if not a.sandbox:  # P3: a mutant that disables a live refusal must never reach the real window state
        print("refused: --sandbox is required (e.g. tests/testing/hermetic_sandbox.sh --tmpdir D --hits F --)",
              file=sys.stderr)
        return 64
    wd.mkdir(parents=True, exist_ok=True)
    sb = a.sandbox.split()
    # N2: a kill counts only between two GREEN baselines of the unmutated tree (same copy procedure, same sandbox)
    before = baseline(wd, sb, "before")
    if before["status"] != "GREEN":
        print("refused: the baseline before the mutants is RED; no mutant result is meaningful", file=sys.stderr)
        return 2
    if a.confirm:
        prev = json.loads(pathlib.Path(a.confirm).read_text())["mutants"]
        defs = {m[0]: m for m in [*MUT, *extra]}
        todo = [(defs[k], v["killed_by"]) for k, v in prev.items()
                if v.get("status") == "INCONCLUSIVE" and str(v.get("why", "")).startswith("only timeout failures")
                and k in defs and (not a.ids or k in a.ids)]
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.jobs)) as ex:
            res = dict(ex.map(lambda mt: confirm_one(wd, sb, *mt), todo))
    else:
        res = run(wd, sb, set(a.ids), a.jobs, extra)
    after = baseline(wd, sb, "after")
    out = {"suites": list(SUITES), "failfast": FAILFAST, "baseline_before": before, "baseline_after": after, "mutants": res}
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
