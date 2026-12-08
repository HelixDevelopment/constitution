#!/usr/bin/env python3
"""Hermetic tests for scripts/testing/live_agent_harness.py, driven by a FAKE agent CLI.

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). Every agent here is the test double
tests/testing/fixtures/fake_agent_cli.py. These tests prove the harness guards, parsing, comparator wiring and
ledger accounting; they make NO model call, NO external network access, and prove NOTHING about any real agent.
They never run claude/claude1..5, never read ~/.pi, ~/.config, ~/.kimi-code or any ~/.claude* path (every config
and home path is redirected to a temp fixture), and never set HOME.
"""
from __future__ import annotations

import json
import os
import pathlib
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

REPO = pathlib.Path(__file__).resolve().parents[2]
HARNESS = REPO / "scripts/testing/live_agent_harness.py"
FAKE = REPO / "tests/testing/fixtures/fake_agent_cli.py"
IN_WINDOW = "2026-12-08T21:00:00Z"


class Listener:
    """Loopback listener the fake CLI connects to, so the connection sampler has something real to see."""

    def __init__(self):
        self.s = socket.socket()
        self.s.bind(("127.0.0.1", 0))
        self.s.listen(16)
        self.port = self.s.getsockname()[1]
        self.conns = []
        threading.Thread(target=self._loop, daemon=True).start()

    def _loop(self):
        while True:
            try:
                self.conns.append(self.s.accept()[0])
            except OSError:
                return

    def close(self):
        self.s.close()


class HarnessCase(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="lah_"))
        self.ev = self.td / "evidence"
        self.ledger = self.td / "ledger" / "spend.jsonl"
        self.marker = self.td / "invocations.jsonl"
        self.kimi_home = self.td / "kimi_home"
        self.kimi_home.mkdir()
        (self.kimi_home / "config.toml").write_text('default_model = "kimi-for-coding-highspeed"\n')
        self.pi_settings = self.td / "pi_settings.json"
        self.pi_settings.write_text(json.dumps({"defaultProvider": "fakeprov", "defaultModel": "fake-model-flash"}))
        self.oc_cfg = self.td / "opencode.json"
        self.oc_cfg.write_text(json.dumps({"model": "fakeprov/fake-model-flash"}))
        self.bindir = self.td / "bin"
        self.bindir.mkdir()
        self.lis = Listener()

    def tearDown(self):
        self.lis.close()
        shutil.rmtree(self.td, ignore_errors=True)

    def env(self, **kw):
        e = {k: v for k, v in os.environ.items() if not k.startswith(("LH_", "FAKE_", "HELIX_ALLOW"))}
        e.update({
            "LH_FAKE_NOW_UTC": IN_WINDOW,
            "LH_PI_BIN": str(FAKE), "LH_OPENCODE_BIN": str(FAKE), "LH_KIMI_BIN": str(FAKE),
            "LH_PI_SETTINGS": str(self.pi_settings), "LH_OPENCODE_CONFIG": str(self.oc_cfg),
            "LH_KIMI_HOME": str(self.kimi_home), "FAKE_KIMI_HOME": str(self.kimi_home),
            "FAKE_MARKER": str(self.marker), "FAKE_CONNECT_PORT": str(self.lis.port),
            "LH_CALL_TIMEOUT": "20",
        })
        e.update(kw)
        return e

    def run_h(self, agents, *extra, hermetic=True, **envkw):
        args = [sys.executable, str(HARNESS), "--agents", agents, "--ledger", str(self.ledger),
                "--evidence-dir", str(self.ev), *extra]
        if hermetic:
            args.append("--hermetic-test")
        r = subprocess.run(args, capture_output=True, text=True, env=self.env(**envkw), timeout=180, check=False)
        return r

    def model_calls(self):
        if not self.marker.exists():
            return 0
        return sum(1 for ln in self.marker.read_text().splitlines() if "--help" not in ln)

    def invocations(self):
        return len(self.marker.read_text().splitlines()) if self.marker.exists() else 0

    def summary(self):
        runs = sorted(self.ev.glob("run_*/summary.json"))
        self.assertTrue(runs, "no summary.json written")
        return json.loads(runs[-1].read_text())

    def all_evidence_text(self):
        return "\n".join(p.read_text(errors="replace") for p in self.ev.rglob("*") if p.is_file())


class DryRunTests(HarnessCase):
    def test_dry_run_makes_zero_invocations_and_prints_plan(self):
        r = self.run_h("pi,opencode,kimi,claude", "--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0, "dry-run executed a binary")
        self.assertIn("DRY-RUN", r.stdout)
        self.assertIn("projected_usd", r.stdout)
        self.assertIn("BLOCKED_BY_DESIGN", r.stdout)  # claude default
        self.assertFalse(self.ledger.exists() and "reserve" in self.ledger.read_text())


class PassPathTests(HarnessCase):
    def test_pi_three_repeats_pass_with_identity_endpoint_and_ledger(self):
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        s = self.summary()
        a = s["agents"]["pi"]
        self.assertEqual(a["verdict"], "PASS")
        self.assertEqual(a["repeats_done"], 3)
        self.assertTrue(s["evidence_class"].startswith("UNIT-HERMETIC"))
        call = json.loads(next(self.ev.rglob("pi_call_1.json")).read_text())
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["models"], ["fake-model-flash"])
        self.assertIn("resp_1", json.dumps(call["identity"]["ids"]))
        self.assertTrue(call["binary"]["sha256"])
        self.assertIn(f"127.0.0.1:{self.lis.port}", {e["remote"] for e in call["endpoints"]})
        self.assertTrue(call["started_utc"] and call["ended_utc"])
        sums = next(self.ev.rglob("SHA256SUMS")).read_text()
        self.assertIn("pi_call_1.json", sums)
        led = [json.loads(x) for x in self.ledger.read_text().splitlines()]
        settles = [x for x in led if x.get("kind") == "settle"]
        self.assertEqual(len(settles), 3)
        self.assertEqual(settles[0]["basis"], "usage_reported")

    def test_opencode_without_provider_id_is_provisional(self):
        r = self.run_h("opencode", FAKE_AGENT="opencode")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["opencode"]["verdict"], "PROVISIONAL")


class FailAndRefusalTests(HarnessCase):
    def test_wrong_answer_fails(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="wrong")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL")

    def test_expensive_configured_model_refused_without_call(self):
        self.pi_settings.write_text(json.dumps({"defaultProvider": "fakeprov", "defaultModel": "deepseek-v4-pro"}))
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_TIER")

    def test_fable_override_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_MODEL_PI="claude-fable-5")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.model_calls(), 0)

    def test_responder_reporting_expensive_model_stops_agent(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="expensive")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL_COST_TIER")

    def test_spend_cap_refuses_before_any_call(self):
        r = self.run_h("kimi", "--cap", "0.01", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    def test_cap_above_twenty_refused(self):
        r = self.run_h("pi", "--cap", "25", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    def test_outside_window_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_FAKE_NOW_UTC="2026-12-08T23:55:00Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    def test_fake_clock_in_live_mode_refused(self):
        r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LH_FAKE_NOW_UTC", r.stderr)
        self.assertEqual(self.invocations(), 0)

    def test_expensive_opt_in_set_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", HELIX_ALLOW_EXPENSIVE_MODELS="1")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    def test_evidence_dir_inside_repo_refused(self):
        args = [sys.executable, str(HARNESS), "--agents", "pi", "--ledger", str(self.ledger),
                "--evidence-dir", str(REPO / "docs/qa/live_agent_harness_TEST_SHOULD_NOT_EXIST"), "--hermetic-test"]
        r = subprocess.run(args, capture_output=True, text=True, env=self.env(FAKE_AGENT="pi"), timeout=60, check=False)
        self.assertEqual(r.returncode, 3)
        self.assertFalse((REPO / "docs/qa/live_agent_harness_TEST_SHOULD_NOT_EXIST").exists())

    def test_help_preflight_missing_flag_is_blind_and_no_model_call(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="nohelp")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "BLIND")

    def test_timeout_kills_and_charges_projection(self):
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="2")
        self.assertIn(r.returncode, (1, 4), r.stderr + r.stdout)
        call = json.loads(next(self.ev.rglob("pi_call_1.json")).read_text())
        self.assertEqual(call["outcome"], "TIMEOUT")
        led = [json.loads(x) for x in self.ledger.read_text().splitlines()]
        self.assertEqual(next(x for x in led if x.get("kind") == "settle")["basis"], "usage_missing_projection_charged")


class KimiTests(HarnessCase):
    def test_kimi_single_call_by_default_and_quota_is_blocked(self):
        r = self.run_h("kimi", "--repeats", "3", FAKE_AGENT="kimi", FAKE_MODE="quota")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        a = self.summary()["agents"]["kimi"]
        self.assertEqual(a["verdict"], "BLOCKED_QUOTA")
        call = json.loads(next(self.ev.rglob("kimi_call_1.json")).read_text())
        self.assertEqual(call["identity"]["wire"]["error"]["status_code"], 429)

    def test_kimi_pass_is_provisional_because_n_is_one(self):
        r = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["kimi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("N=1", a["reason"])
        call = json.loads(next(self.ev.rglob("kimi_call_1.json")).read_text())
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["wire"]["request_id"], "req-k1")
        self.assertEqual(call["model"], "kimi-for-coding-highspeed")


class ClaudeTests(HarnessCase):
    def _fake_alias(self, name):
        p = self.bindir / name
        p.write_text(f"#!/bin/sh\nexec {sys.executable} {FAKE} \"$@\"\n")
        p.chmod(0o755)

    def test_claude_blocked_by_default_no_invocation(self):
        self._fake_alias("claude3")
        r = self.run_h("claude", FAKE_AGENT="claude", PATH=f"{self.bindir}:{os.environ['PATH']}")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    def test_claude_alias_outside_scope_blocked(self):
        self._fake_alias("claude3")
        self.run_h("claude", FAKE_AGENT="claude", PATH=f"{self.bindir}:{os.environ['PATH']}",
                   LH_CLAUDE_ALIAS="claude3", LH_CLAUDE_ALIAS_SCOPE="claude1,claude2")
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    def test_claude_non_native_alias_name_blocked(self):
        self._fake_alias("claude")  # a broken gate must reach this fake, never the real `claude` on PATH
        self.run_h("claude", FAKE_AGENT="claude", PATH=f"{self.bindir}:{os.environ['PATH']}",
                   LH_CLAUDE_ALIAS="claude", LH_CLAUDE_ALIAS_SCOPE="claude")
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    def test_claude_enabled_runs_but_is_provisional_without_d20_go(self):
        self._fake_alias("claude3")
        r = self.run_h("claude", FAKE_AGENT="claude", FAKE_MODEL="claude-haiku-4-5",
                       PATH=f"{self.bindir}:{os.environ['PATH']}",
                       LH_CLAUDE_ALIAS="claude3", LH_CLAUDE_ALIAS_SCOPE="claude3,claude4",
                       ANTHROPIC_API_KEY="must-be-unset-in-child")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        a = self.summary()["agents"]["claude"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("D20", a["reason"])
        self.assertNotIn("must-be-unset-in-child", self.all_evidence_text())
        out1 = next(self.ev.rglob("claude_call_1.stdout.txt")).read_text()
        self.assertIn('"anthropic_key_present": false', out1)  # §11.4.187: removed from the child env


class SecretTests(HarnessCase):
    def test_credential_values_never_in_evidence_or_stdout(self):
        secret = "lhSecretValue_0123456789abcdef"
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="leak", TEST_LEAK_API_KEY=secret)
        self.assertNotIn(secret, r.stdout + r.stderr)
        self.assertNotIn(secret, self.all_evidence_text())
        self.assertNotIn(secret, self.ledger.read_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
