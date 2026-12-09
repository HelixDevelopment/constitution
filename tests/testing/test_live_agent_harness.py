#!/usr/bin/env python3
"""Hermetic tests for scripts/testing/live_agent_harness.py, driven by a FAKE agent CLI.

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). Every agent here is the test double
tests/testing/fixtures/fake_agent_cli.py. These tests prove the harness guards, parsing, comparator wiring and
ledger accounting; they make NO model call, NO external network access, and prove NOTHING about any real agent.
Every run uses a PATH jail (live_testkit.PathJail): a real agent CLI or curl reached by name lands on a canary
that records the call, and every test asserts the canary stayed silent (F14). Configs, homes and the window
ledger are temp fixtures outside the repository; HOME is never set.
"""
from __future__ import annotations

import json
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import live_testkit as K  # noqa: E402

sys.path.insert(0, str(K.REPO / "scripts/testing"))
import live_guard as G  # noqa: E402

HARNESS = K.REPO / "scripts/testing/live_agent_harness.py"


class HarnessCase(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="lah_"))
        self.jail = K.PathJail(self.td)
        self.marker = self.td / "invocations.jsonl"
        self.kimi_home = self.td / "kimi_home"
        self.kimi_home.mkdir()
        (self.kimi_home / "config.toml").write_text('default_model = "kimi-for-coding-highspeed"\n')
        self.pi_settings = self.td / "pi_settings.json"
        self.pi_settings.write_text(json.dumps({"defaultProvider": "fakeprov", "defaultModel": "fake-model-flash"}))
        self.oc_cfg = self.td / "opencode.json"
        self.oc_cfg.write_text(json.dumps({"model": "fakeprov/fake-model-flash"}))
        self.lis = K.Listener()
        self.cfg = K.window_config(self.td)
        self.ev = self.td / "evidence"
        self.ledger = self.ev / "spend.jsonl"

    def tearDown(self):
        self.lis.close()
        calls = self.jail.calls()
        shutil.rmtree(self.td, ignore_errors=True)
        self.assertEqual(calls, "", "a REAL binary name was executed (PATH canary hit)")

    def env(self, **kw):
        e = K.base_env(self.jail.env())
        e.update({
            "LIVE_WINDOW_CONFIG": str(self.cfg), "LH_FAKE_NOW_UTC": K.IN_WINDOW,
            "LH_PI_BIN": str(K.FAKE_AGENT), "LH_OPENCODE_BIN": str(K.FAKE_AGENT), "LH_KIMI_BIN": str(K.FAKE_AGENT),
            "LH_CLAUDE_BIN": str(K.FAKE_AGENT),
            "LH_PI_SETTINGS": str(self.pi_settings), "LH_OPENCODE_CONFIG": str(self.oc_cfg),
            "LH_KIMI_HOME": str(self.kimi_home), "FAKE_KIMI_HOME": str(self.kimi_home),
            "FAKE_MARKER": str(self.marker), "FAKE_CONNECT_PORT": str(self.lis.port), "LH_CALL_TIMEOUT": "20",
            # P10: the deterministic fake clock; only the fixture's FAKE_ADVANCE_S / FAKE_HELP_ADVANCE_S move it
            "LH_FAKE_CLOCK_FILE": str(self.td / "fake_clock"), "FAKE_CLOCK_FILE": str(self.td / "fake_clock"),
        })
        e.update(kw)
        default_model = {"kimi": "kimi-for-coding-highspeed", "claude": "claude-haiku-4-5"}.get(e.get("FAKE_AGENT"))
        if default_model and "FAKE_MODEL" not in kw:
            e["FAKE_MODEL"] = default_model
        return {k: v for k, v in e.items() if v is not None}

    @staticmethod
    def args(agents, *extra, hermetic=True):
        a = [sys.executable, str(HARNESS), "--agents", agents, *extra]
        return a + (["--hermetic-test"] if hermetic else [])

    def run_h(self, agents, *extra, hermetic=True, **envkw):
        return subprocess.run(self.args(agents, *extra, hermetic=hermetic), capture_output=True, text=True,
                              env=self.env(**envkw), timeout=180, check=False)

    def marks(self):
        return [json.loads(x) for x in self.marker.read_text().splitlines()] if self.marker.exists() else []

    def model_calls(self):
        return sum(1 for m in self.marks() if "--help" not in m["argv"])

    def invocations(self):
        return len(self.marks())

    def summary(self):
        runs = sorted(self.ev.glob("agents/run_*/summary.json"))
        self.assertTrue(runs, "no summary.json written")
        return json.loads(runs[-1].read_text())

    def rows(self, kind=None):
        if not self.ledger.exists():
            return []
        rs = [json.loads(x) for x in self.ledger.read_text().splitlines()]
        return [r for r in rs if kind is None or r.get("kind") == kind]

    def call_json(self, name, i=1):
        return json.loads(next(self.ev.rglob(f"{name}_call_{i}.json")).read_text())

    def all_evidence_text(self):
        return "\n".join(p.read_text(errors="replace") for p in self.ev.rglob("*") if p.is_file())


class DryRunTests(HarnessCase):
    def test_dry_run_makes_zero_invocations_and_prints_plan(self):
        r = self.run_h("pi,opencode,kimi,claude", "--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0, "dry-run executed an agent binary")
        self.assertIn("DRY-RUN", r.stdout)
        self.assertIn("BLOCKED_BY_DESIGN", r.stdout)  # claude default
        self.assertEqual(self.rows("reserve"), [])
        s = self.summary()
        self.assertEqual(s["agents"]["kimi"]["repeats_planned"], 1)
        self.assertEqual(s["agents"]["pi"]["repeats_planned"], 3)
        self.assertEqual(s["ledger"], str(self.ledger))

    def test_dry_run_kimi_repeats_three_still_plans_one(self):  # M05
        r = self.run_h("kimi", "--dry-run", "--repeats", "3")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["kimi"]["repeats_planned"], 1)

    def test_agent_cap_cannot_raise_a_subcap(self):  # M18
        r = self.run_h("pi", "--dry-run", "--agent-cap", "pi=10")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LOWER", r.stderr)

    def test_agent_cap_nan_negative_zero_refused(self):  # F3
        for v in ("nan", "-1", "inf", "0"):
            r = self.run_h("pi", "--dry-run", "--agent-cap", f"pi={v}")
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")

    def test_agent_cap_lowering_reduces_plan(self):
        r = self.run_h("kimi", "--dry-run", "--agent-cap", "kimi=0.0001")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    def test_repeats_out_of_range_refused(self):
        for v in ("4", "-1", "nan", "1.5"):
            r = self.run_h("pi", "--dry-run", "--repeats", v)
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")


class NumericInputTests(HarnessCase):
    def test_negative_or_nonfinite_timeout_refused_before_any_call(self):  # F1
        for v in ("-7200", "nan", "inf", "0", "4", "601"):
            r = self.run_h("pi", LH_CALL_TIMEOUT=v, LH_FAKE_NOW_UTC="2026-12-09T01:00:00Z")
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")
            self.assertEqual(self.invocations(), 0, v)
            self.assertEqual(self.rows("reserve"), [], v)

    def test_bad_price_rows_refused(self):  # F3, through the shared parser
        for bad in ({"m": {"in_per_mtok": "NaN", "out_per_mtok": 1}}, {"m": {"in_per_mtok": 0, "out_per_mtok": 1}},
                    {"m": {"in_per_mtok": -1, "out_per_mtok": 1}}, {"m": {"in_per_mtok": 1, "out_per_mtok": 1e999}}):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Prices(bad)


class PassPathTests(HarnessCase):
    def test_pi_interpreter_held_pinned_script_is_provisional_not_pass(self):  # R5/Q1 option A (operator decision)
        # The fixture agent is a pinned SCRIPT whose socket is held by the attested Python interpreter: the
        # identity chain is complete, but the holder is not the agent's own pinned binary, so it is never PASS.
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        s = self.summary()
        self.assertEqual(s["agents"]["pi"]["verdict"], "PROVISIONAL")
        self.assertIn("not the agent's own pinned binary", s["agents"]["pi"]["reason"])
        self.assertIn("option A", s["agents"]["pi"]["reason"])
        call = self.call_json("pi")
        self.assertEqual(call["verdict"], "PROVISIONAL")
        self.assertTrue(call["identity_match"]["ok"])  # the interpreter + pinned script chain itself holds
        self.assertFalse(call["identity_match"]["native_holder"])
        self.assertIn("running pinned script", call["identity_match"]["reason"])

    def test_pi_three_repeats_identity_endpoint_and_ledger(self):
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        s = self.summary()
        self.assertEqual(s["agents"]["pi"]["repeats_done"], 3)
        self.assertTrue(s["evidence_class"].startswith("UNIT-HERMETIC"))
        call = self.call_json("pi")
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["models"], ["fake-model-flash"])
        self.assertTrue(call["identity_match"]["ok"])
        self.assertIn(f"127.0.0.1:{self.lis.port}", {e["remote"] for e in call["endpoints"]})
        self.assertIn("--no-tools", call["argv"])
        self.assertEqual(len(self.rows("settle")), 3)
        self.assertEqual(self.rows("settle")[0]["basis"], "usage_reported")

    def test_loopback_without_declared_endpoint_is_provisional(self):  # F11/R10
        self.cfg = K.window_config(self.td, provider_endpoints={"fakeprov": ["127.0.0.2"]})
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        call = self.call_json("pi")
        self.assertFalse(call["identity_match"]["ok"])
        self.assertEqual(call["verdict"], "PROVISIONAL")

    def test_opencode_without_provider_id_is_provisional(self):
        r = self.run_h("opencode", FAKE_AGENT="opencode")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["opencode"]["verdict"], "PROVISIONAL")


class ProviderTests(HarnessCase):
    def test_pi_routed_to_anthropic_refused_without_call(self):  # F6
        self.cfg = K.window_config(self.td, allowed_providers={"pi": ["fakeprov", "anthropic"]})
        self.pi_settings.write_text(json.dumps({"defaultProvider": "anthropic", "defaultModel": "fake-model-flash"}))
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_PROVIDER")

    def test_opencode_unlisted_provider_refused(self):
        self.oc_cfg.write_text(json.dumps({"model": "openai/fake-model-flash"}))
        r = self.run_h("opencode", FAKE_AGENT="opencode")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["opencode"]["verdict"], "REFUSED_PROVIDER")

    def test_anthropic_variables_never_reach_a_non_claude_child(self):  # F6
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", ANTHROPIC_API_KEY="x-must-not-pass",
                       ANTHROPIC_BASE_URL="http://127.0.0.1:1")
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        self.assertTrue(self.marks())
        self.assertFalse(any(m["anthropic_key"] for m in self.marks()))


class FailAndRefusalTests(HarnessCase):
    def test_wrong_answer_fails(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="wrong")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL")

    def test_unapproved_or_expensive_configured_model_refused_without_call(self):
        for m in ("deepseek-v4-pro", "fake-model-flash-2", "claude-fable-5"):
            self.pi_settings.write_text(json.dumps({"defaultProvider": "fakeprov", "defaultModel": m}))
            r = self.run_h("pi", FAKE_AGENT="pi")
            self.assertEqual(r.returncode, 3, m + r.stderr + r.stdout)
            self.assertEqual(self.invocations(), 0, m)

    def test_responder_reporting_expensive_model_stops_agent(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="expensive")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL_COST_TIER")

    def test_window_cap_refuses_before_any_call(self):
        self.cfg = K.window_config(self.td, cap_usd=0.01, agent_caps_usd={"pi": 0.01, "opencode": 0.01,
                                                                          "kimi": 0.01, "claude": 0.01})
        r = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    def test_config_cap_above_twenty_refused(self):
        self.cfg = K.window_config(self.td, cap_usd=25)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    def test_outside_window_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_FAKE_NOW_UTC="2026-12-08T23:55:00Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    def test_window_rechecked_before_every_call(self):  # M02/R02: call 1 moves the fake clock; call 2 would cross
        # budget per call = LH_CALL_TIMEOUT (5) + KILL_GRACE_S (15) = 20 s; 21.5 s remain before call 1, 18.5 after it
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_ADVANCE_S="3", LH_CALL_TIMEOUT="5",
                       LH_FAKE_NOW_UTC="2026-12-08T23:49:38.5Z")
        self.assertEqual(self.model_calls(), 1, r.stderr + r.stdout)
        self.assertEqual(len(self.rows("reserve")), 1)
        self.assertIn("window", json.dumps(self.summary()["agents"]["pi"]).lower())

    def test_fake_clock_in_live_mode_refused(self):
        r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LH_FAKE_NOW_UTC", r.stderr)
        self.assertEqual(self.invocations(), 0)

    def test_window_config_override_in_live_mode_refused(self):  # F9: one canonical window ledger
        r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi", LH_FAKE_NOW_UTC=None)
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LIVE_WINDOW_CONFIG", r.stderr)
        self.assertEqual(self.invocations(), 0)

    def test_expensive_opt_in_set_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", HELIX_ALLOW_EXPENSIVE_MODELS="1")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    def test_evidence_base_inside_repo_refused(self):  # M07
        target = K.REPO / "docs/qa/live_agent_harness_TEST_SHOULD_NOT_EXIST"
        self.cfg = K.window_config(self.td, evidence_base=str(target))
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertFalse(target.exists())
        self.assertEqual(self.invocations(), 0)

    def test_scratch_inside_git_tree_is_blind_before_reserving(self):  # M15, F18e
        gitbase = self.td / "gitbase"
        gitbase.mkdir()
        subprocess.run(["git", "init", "-q", str(gitbase)], check=True, env=K.base_env({"PATH": "/usr/bin:/bin"}))
        self.cfg = K.window_config(self.td, evidence_base=str(gitbase / "ev"))
        self.ev, self.ledger = gitbase / "ev", gitbase / "ev" / "spend.jsonl"
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.rows("reserve"), [])

    def test_help_preflight_missing_flag_is_blind_and_no_model_call(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="nohelp")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "BLIND")

    def test_timeout_kills_and_charges_projection(self):
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="5")
        self.assertIn(r.returncode, (1, 4), r.stderr + r.stdout)
        self.assertEqual(self.call_json("pi")["outcome"], "TIMEOUT")
        self.assertEqual(self.rows("settle")[0]["basis"], "usage_missing_projection_charged")

    def test_big_usage_charges_actual_above_projection(self):  # M13, F4
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="bigusage")
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        st, rv = self.rows("settle")[0], self.rows("reserve")[0]
        self.assertGreater(st["charged_usd"], rv["projected_usd"])
        self.assertEqual(st["basis"], "usage_reported")

    def test_stop_file_refuses_every_call(self):  # R9
        self.ev.mkdir(parents=True)
        pathlib.Path(str(self.ledger) + ".STOP").write_text("stop\n")
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_STOP")


class HermeticConfinementTests(HarnessCase):
    def test_missing_bin_variable_is_blind_never_path(self):  # F2, M11
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_BIN=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    def test_non_fixture_binary_refused(self):  # F2
        other = self.td / "notafixture.py"
        shutil.copy(K.FAKE_AGENT, other)
        other.chmod(0o755)
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_BIN=str(other))
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertIn("fixture root", self.summary()["agents"]["pi"]["reason"])

    def test_symlink_resolving_into_fixtures_is_accepted(self):
        link = self.td / "pi_link"
        link.symlink_to(K.FAKE_AGENT)
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", LH_PI_BIN=str(link))
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)

    def test_missing_config_variable_never_reads_real_config(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_SETTINGS=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    def test_hermetic_requires_test_window_config(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LIVE_WINDOW_CONFIG=None)
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)


class LedgerContinuityTests(HarnessCase):
    def test_second_run_shares_the_window_ledger_and_call_count(self):  # F9
        r1 = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r1.returncode, 4, r1.stderr + r1.stdout)
        r2 = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r2.returncode, 3, r2.stderr + r2.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    def test_deleted_ledger_with_genesis_refused(self):
        self.run_h("kimi", FAKE_AGENT="kimi")
        self.ledger.unlink()
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("anchored", r.stderr)  # the anchor outside evidence_base refuses the silent reset (N4)


class SignalTests(HarnessCase):
    def test_sigterm_kills_child_group_and_records_cancelled(self):  # F10
        p = subprocess.Popen(self.args("pi", "--repeats", "1"), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, env=self.env(FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="60"))
        deadline = time.time() + 30
        while time.time() < deadline and self.model_calls() < 1:
            time.sleep(0.1)
        self.assertEqual(self.model_calls(), 1)
        child = next(m["pid"] for m in self.marks() if "--help" not in m["argv"])
        time.sleep(0.3)
        p.send_signal(signal.SIGTERM)
        out, err = p.communicate(timeout=30)
        self.assertEqual(p.returncode, 3, err + out)
        time.sleep(0.3)
        self.assertFalse(pathlib.Path(f"/proc/{child}").exists(), "agent child survived the cancel")
        self.assertEqual(self.call_json("pi")["verdict"], "CANCELLED")
        self.assertEqual(len(self.rows("reserve")), 1)
        self.assertEqual(self.rows("settle")[0]["charged_usd"], self.rows("reserve")[0]["projected_usd"])


class KimiTests(HarnessCase):
    def test_kimi_single_call_and_quota_is_blocked(self):
        r = self.run_h("kimi", "--repeats", "3", FAKE_AGENT="kimi", FAKE_MODE="quota")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "BLOCKED_QUOTA")
        self.assertEqual(self.call_json("kimi")["identity"]["wire"]["error"]["status_code"], 429)

    def test_kimi_repeats_three_plans_and_makes_one(self):  # M05
        r = self.run_h("kimi", "--repeats", "3", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["kimi"]["repeats_planned"], 1)
        self.assertEqual(self.model_calls(), 1)

    def test_kimi_pass_is_provisional_because_n_is_one(self):
        r = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["kimi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")  # R5: option A caps the interpreter-held fixture first;
        self.assertIn("option A", a["reason"])           # the N=1 bar is unit-tested (test_live_round5 AggregateTests)
        call = self.call_json("kimi")
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["wire"]["request_id"], "req-k1")


class ClaudeTests(HarnessCase):
    def test_claude_blocked_by_default_no_invocation(self):
        r = self.run_h("claude", FAKE_AGENT="claude")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    def test_claude_alias_outside_scope_or_non_native_blocked(self):
        for alias, scope in (("claude3", "claude1,claude2"), ("claude", "claude")):
            self.run_h("claude", FAKE_AGENT="claude", LH_CLAUDE_ALIAS=alias, LH_CLAUDE_ALIAS_SCOPE=scope)
            self.assertEqual(self.invocations(), 0, alias)
            self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    def test_claude_enabled_runs_but_is_provisional_without_d20_go(self):  # M20
        r = self.run_h("claude", FAKE_AGENT="claude", FAKE_MODEL="claude-haiku-4-5", LH_CLAUDE_ALIAS="claude3",
                       LH_CLAUDE_ALIAS_SCOPE="claude3,claude4", ANTHROPIC_API_KEY="must-be-unset-in-child")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        a = self.summary()["agents"]["claude"]
        self.assertEqual(a["verdict"], "PROVISIONAL")  # option A caps the interpreter-held fixture; D20 is unit-tested
        self.assertEqual([c["verdict"] for c in a["calls"]], ["PROVISIONAL"] * 3, a)
        self.assertNotIn("must-be-unset-in-child", self.all_evidence_text())
        self.assertFalse(any(m["anthropic_key"] for m in self.marks()))
        self.assertIn("--max-turns", self.call_json("claude")["argv"])


class Round3Tests(HarnessCase):
    """Red-first tests for review round 2 findings N1, N5, N6 (V11, V13, V17, V18), N8, N11, N12."""

    def cfg_bins(self, **kw):
        bins = K.pinned_binaries(**kw)
        self.cfg = K.window_config(self.td, agent_binaries=bins)
        return bins

    def test_live_mode_refuses_every_redirect_variable_before_anything(self):  # N1 (whole class)
        base = {"LIVE_WINDOW_CONFIG": None, "LH_FAKE_NOW_UTC": None, "LH_PI_BIN": None, "LH_OPENCODE_BIN": None,
                "LH_KIMI_BIN": None, "LH_CLAUDE_BIN": None, "LH_PI_SETTINGS": None, "LH_OPENCODE_CONFIG": None,
                "LH_KIMI_HOME": None, "LH_CALL_TIMEOUT": None}
        for k, v in (("LH_PI_BIN", str(K.FAKE_AGENT)), ("LH_KIMI_HOME", str(self.kimi_home)),
                     ("LH_MODEL_KIMI", "kimi-for-coding-highspeed"), ("LH_PI_SETTINGS", str(self.pi_settings)),
                     ("LH_WINDOW_CONFIG", str(self.cfg)), ("LIVE_ANYTHING", "1")):
            r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi", **dict(base, **{k: v}))
            self.assertEqual(r.returncode, 3, f"{k}: {r.stderr}")
            self.assertIn(k, r.stderr)
            self.assertEqual(self.invocations(), 0, k)

    def test_pin_mismatch_is_blind_before_any_invocation(self):  # N1
        bins = K.pinned_binaries()
        bins["pi"]["sha256"] = "0" * 64
        self.cfg = K.window_config(self.td, agent_binaries=bins)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertIn("differs from the window config pin", self.summary()["agents"]["pi"]["reason"])

    def test_unpinned_binary_is_at_most_provisional(self):  # N1
        self.cfg_bins(pin_agent=False)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["pi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("binary sha256 pin", a["reason"])
        self.assertEqual(self.call_json("pi")["binary"]["pin_status"], "UNPINNED")
        # P1 / X2: an attested interpreter running an UNPINNED script is not an attested socket holder
        im = self.call_json("pi")["identity_match"]
        self.assertFalse(im["ok"], im)
        self.assertIn("not a pinned script", im["reason"])

    def test_pinned_script_through_attested_interpreter_is_identity_ok(self):  # P1 golden-TRUE for the above
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        im = self.call_json("pi")["identity_match"]
        self.assertTrue(im["ok"], (im, r.stderr))
        self.assertIn("running pinned script", im["reason"])
        self.assertEqual(self.call_json("pi")["binary"]["exec_path"], str(K.FAKE_AGENT.resolve()))

    def test_two_passing_calls_are_provisional_not_pass(self):  # X7: the §11.4.50 N=3 bar
        r = self.run_h("pi", "--repeats", "2", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["pi"]
        self.assertEqual(a["repeats_done"], 2, a)  # R5: the N=3 bar itself is unit-tested (Run.aggregate)
        self.assertEqual(a["verdict"], "PROVISIONAL")

    def test_unattested_socket_holder_is_provisional(self):  # N1: a test double holding the socket proves nothing
        self.cfg_bins(attest_python=False)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        call = self.call_json("pi")
        self.assertFalse(call["identity_match"]["ok"])
        self.assertIn("provider endpoint identity", self.summary()["agents"]["pi"]["reason"])

    def test_child_env_is_an_allowlist(self):  # N5
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", ANTHROPIC_API_KEY="x", OPENROUTER_API_KEY="y",
                       DEEPSEEK_API_KEY="z", LD_PRELOAD="", BASH_ENV="/dev/null", CURL_HOME=str(self.td))
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        names = set(self.marks()[-1]["env_names"])
        for bad in ("ANTHROPIC_API_KEY", "OPENROUTER_API_KEY", "DEEPSEEK_API_KEY", "LD_PRELOAD", "BASH_ENV",
                    "CURL_HOME", "LH_CALL_TIMEOUT", "LIVE_WINDOW_CONFIG", "LH_PI_BIN"):
            self.assertNotIn(bad, names, bad)
        self.assertTrue({"PATH", "HOME", "FAKE_AGENT"} <= names)  # positive control
        self.assertEqual(sorted(self.call_json("pi")["child_env_names"]),
                         sorted(n for n in self.marks()[-1]["env_names"] if n not in ("PWD", "SHLVL", "_")))

    def test_kernel_held_kill_bound_outlives_a_sigkilled_harness(self):  # N8
        p = subprocess.Popen(self.args("pi", "--repeats", "1"), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, env=self.env(FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="5"))
        deadline = time.time() + 30
        while time.time() < deadline and self.model_calls() < 1:
            time.sleep(0.1)
        self.assertEqual(self.model_calls(), 1)
        child = next(m["pid"] for m in self.marks() if "--help" not in m["argv"])
        p.kill()
        p.communicate(timeout=30)
        gone = time.time() + 25  # bound = ceil(5) + 2 = 7 s, then SIGKILL 10 s later at the latest
        while time.time() < gone and pathlib.Path(f"/proc/{child}").exists():
            time.sleep(0.2)
        self.assertFalse(pathlib.Path(f"/proc/{child}").exists(), "agent survived its SIGKILLed harness")

    def test_call_record_names_the_kill_bound(self):  # N8
        self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        kb = self.call_json("pi")["kill_bound"]
        self.assertEqual((kb["seconds"], kb["kill_after_s"]), ("22", 10))
        self.assertTrue(kb["wrapper"].startswith("/") and kb["wrapper"].endswith("/timeout"))

    def _inproc(self, env, body):
        """Runs body(H, run) against an in-process hermetic Run with `env` as the environment; restores everything."""
        sys.path.insert(0, str(K.REPO / "scripts/testing"))
        import live_agent_harness as H
        old = {s: signal.getsignal(s) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
        saved = dict(H.os.environ)
        popen = H.subprocess.Popen
        try:
            H.os.environ.clear()
            H.os.environ.update(env)
            run = H.Run(H.parse_args(["--agents", "pi", "--hermetic-test"]))
            return body(H, run)
        finally:
            H.subprocess.Popen = popen
            H.os.environ.clear()
            H.os.environ.update(saved)
            for s, h in old.items():
                signal.signal(s, h)

    @staticmethod
    def _prep(run):
        spec = run.specs["pi"]
        b = run.resolve_bin("pi", spec)
        argv = run.build_argv(spec, b, "fake-model-flash", "fakeprov",
                              {x["if_help"] for x in spec["argv"] if isinstance(x, dict)})
        return spec, b, argv

    def test_cancel_after_popen_kills_at_once(self):  # V11: a stop that lands while Popen runs is honoured
        seen = []

        def body(H, run):
            spec, b, argv = self._prep(run)
            sd = run.scratch_dir("pi", 1)  # before the patch: scratch_dir runs git through Popen
            real = H.subprocess.Popen

            def popen_then_signal(*a, **kw):  # the signal arrives after the pre-Popen check, as in a real race
                p = real(*a, **kw)
                seen.append(a[0])
                run.cancelled = "SIGTERM"
                return p
            H.subprocess.Popen = popen_then_signal
            t0 = time.time()
            rec = run.base_record("pi", spec, 1, argv, "fake-model-flash", sd)  # round 6 (F-1): record built first
            run.call("pi", spec, 1, b, argv, "fake-model-flash", sd, rec)
            return rec, time.time() - t0, run
        rec, elapsed, run = self._inproc(self.env(FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="30"), body)
        self.assertEqual(rec["outcome"], "CANCELLED")
        self.assertLess(elapsed, 10, "a cancel that arrived during Popen did not kill the child at once")
        # X9: the kernel-held bound is `timeout -k 10 <bound>` (SIGKILL 10 s after TERM even if the harness dies)
        self.assertEqual(seen[0][:4], [run.timeout_bin, "-k", "10", str(30 + 2)], seen)

    def test_cancel_before_popen_starts_nothing(self):  # P8: a stop after the reservation starts no process
        def body(H, run):
            spec, b, argv = self._prep(run)
            sd = run.scratch_dir("pi", 1)  # before the patch: scratch_dir runs git through Popen
            started = []
            H.subprocess.Popen = lambda *a, **kw: started.append(a) or (_ for _ in ()).throw(AssertionError("Popen"))
            run.cancelled = "SIGTERM"
            rec = run.base_record("pi", spec, 1, argv, "fake-model-flash", sd)  # round 6 (F-1): record built first
            run.call("pi", spec, 1, b, argv, "fake-model-flash", sd, rec)
            return rec, started
        rec, started = self._inproc(self.env(FAKE_AGENT="pi"), body)
        self.assertEqual(rec["outcome"], "CANCELLED")
        self.assertEqual(started, [], "a process was started although the stop arrived before Popen")

    def test_live_binary_inside_the_repository_is_blind(self):  # X1: live binaries must live outside the tree
        def body(H, run):
            run.hermetic = False  # exercise the LIVE branch of resolve_bin only; no process is started
            run.cfg.binaries["pi"]["path"] = str(K.FAKE_AGENT)
            run.cfg.binaries["pi"]["sha256"] = None
            with self.assertRaises(H._Verdict) as cm:
                run.resolve_bin("pi", run.specs["pi"])
            return cm.exception
        e = self._inproc(self.env(FAKE_AGENT="pi"), body)
        self.assertEqual(e.v, "BLIND", e.why)
        self.assertIn("inside the repository", e.why)
        self.assertEqual(self.invocations(), 0)

    def test_symlinked_binary_is_executed_by_its_hashed_realpath(self):  # P5: resolve once, exec the same path
        link = self.td / "pi_link"
        link.symlink_to(K.FAKE_AGENT)

        def body(H, run):
            b = run.resolve_bin("pi", run.specs["pi"])
            return b, run.file_pins["pi"]
        b, fpin = self._inproc(self.env(FAKE_AGENT="pi", LH_PI_BIN=str(link)), body)
        self.assertEqual(b, str(K.FAKE_AGENT.resolve()), "the declared link, not the hashed realpath, would run")
        self.assertEqual(b, fpin["realpath"])

    def test_binary_changed_during_the_call_is_blind(self):  # P5: the file run must still be the file hashed
        def body(H, run):
            spec, b, argv = self._prep(run)
            run.file_pins["pi"] = dict(run.file_pins["pi"], sha256="0" * 64)  # simulate a swap after hashing
            sd = run.scratch_dir("pi", 1)
            rec = run.base_record("pi", spec, 1, argv, "fake-model-flash", sd)  # round 6 (F-1)
            err = run.call("pi", spec, 1, b, argv, "fake-model-flash", sd, rec)
            return rec, run.evaluate("pi", rec, err, {"127.0.0.1"})
        rec, (v, why) = self._inproc(self.env(FAKE_AGENT="pi"), body)
        self.assertIn("changed", rec.get("binary_changed", ""))
        self.assertEqual(v, "BLIND", why)

    def test_reported_model_absent_is_provisional(self):  # V13
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="nomodel")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["pi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("model id", a["reason"])

    def test_planning_window_budget_includes_timeout_and_grace(self):  # V17: refused with ZERO invocations
        r = self.run_h("pi", FAKE_AGENT="pi", LH_CALL_TIMEOUT="5", LH_FAKE_NOW_UTC="2026-12-08T23:49:42Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0, "the help preflight ran although no call fits the window")
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_WINDOW")

    def test_per_call_window_budget_includes_timeout_and_grace(self):  # V18: help preflight eats the margin
        r = self.run_h("pi", FAKE_AGENT="pi", LH_CALL_TIMEOUT="5", FAKE_HELP_ADVANCE_S="3",
                       LH_FAKE_NOW_UTC="2026-12-08T23:49:38.5Z")
        self.assertEqual(self.model_calls(), 0, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 1)  # the help preflight only
        self.assertEqual(self.rows("reserve"), [])
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_WINDOW")

    def test_unpriceable_usage_fails_and_charges_projection_without_crashing(self):  # N8 / N11
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="hugeusage")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertNotIn("Traceback", r.stderr)
        self.assertEqual(self.model_calls(), 3)  # the run continued
        call = self.call_json("pi")
        self.assertEqual(call["verdict"], "FAIL")
        self.assertIn("cost_error", call)
        st, rv = self.rows("settle")[0], self.rows("reserve")[0]
        self.assertEqual(st["charged_usd"], rv["projected_usd"])
        self.assertEqual(st["basis"], "usage_unparseable_projection_charged")

    def test_dry_run_with_a_blind_row_exits_two(self):  # N12
        r = self.run_h("pi", "--dry-run", FAKE_AGENT="pi", LH_PI_BIN=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    def test_evidence_ledger_and_anchor_files_are_private(self):  # N4 / N12
        self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        paths = list(self.ev.rglob("*")) + list((self.td / "anchors").rglob("*")) + [self.td / "anchors"]
        self.assertTrue(any(p.name == "spend.jsonl" for p in paths))
        self.assertTrue(any(p.name.endswith(".jsonl") and "anchor" in p.name for p in paths))
        for p in paths:
            self.assertEqual(p.stat().st_mode & 0o077, 0, str(p))


class SecretTests(HarnessCase):
    def test_credential_values_never_in_evidence_or_stdout(self):
        secret = "lhSecretValue_0123456789abcdef"
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="leak", FAKE_LEAK_API_KEY=secret)
        self.assertNotIn(secret, r.stdout + r.stderr)
        self.assertNotIn(secret, self.all_evidence_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
