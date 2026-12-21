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
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import json
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "fixtures"))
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
    # oracle: INVARIANT (zero agent invocations is counted by the fake CLI's own marker file, an observer independent of the harness; plan values are hand-stated)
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

    # oracle: SPECIFIED (kimi single-call rule (M05) is a hand-stated requirement: planned repeats == 1)
    def test_dry_run_kimi_repeats_three_still_plans_one(self):  # M05
        r = self.run_h("kimi", "--dry-run", "--repeats", "3")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["kimi"]["repeats_planned"], 1)

    # oracle: SPECIFIED (requirement M18: an agent cap may only lower; hand-stated exit 3 and 'LOWER' message)
    def test_agent_cap_cannot_raise_a_subcap(self):  # M18
        r = self.run_h("pi", "--dry-run", "--agent-cap", "pi=10")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LOWER", r.stderr)

    # oracle: SPECIFIED (hand-chosen malformed cap values (F3) must exit 3; the list is stated by the test)
    def test_agent_cap_nan_negative_zero_refused(self):  # F3
        for v in ("nan", "-1", "inf", "0"):
            r = self.run_h("pi", "--dry-run", "--agent-cap", f"pi={v}")
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")

    # oracle: SPECIFIED (hand-stated: a 0.0001 cap forces verdict REFUSED_SPEND)
    def test_agent_cap_lowering_reduces_plan(self):
        r = self.run_h("kimi", "--dry-run", "--agent-cap", "kimi=0.0001")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    # oracle: SPECIFIED (hand-stated range 1..3 (F-spec): 4,-1,nan,1.5 must exit 3)
    def test_repeats_out_of_range_refused(self):
        for v in ("4", "-1", "nan", "1.5"):
            r = self.run_h("pi", "--dry-run", "--repeats", v)
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")


class NumericInputTests(HarnessCase):
    # oracle: INVARIANT (never-calls property: invocation count read from the fake CLI marker file and ledger rows, independent of the harness; refused values hand-listed (F1))
    def test_negative_or_nonfinite_timeout_refused_before_any_call(self):  # F1
        for v in ("-7200", "nan", "inf", "0", "4", "601"):
            r = self.run_h("pi", LH_CALL_TIMEOUT=v, LH_FAKE_NOW_UTC="2026-12-09T01:00:00Z")
            self.assertEqual(r.returncode, 3, f"{v}: {r.stderr}")
            self.assertEqual(self.invocations(), 0, v)
            self.assertEqual(self.rows("reserve"), [], v)

    # oracle: SPECIFIED (hand-listed invalid price rows (F3) that the shared parser must reject with GuardRefused)
    def test_bad_price_rows_refused(self):  # F3, through the shared parser
        for bad in ({"m": {"in_per_mtok": "NaN", "out_per_mtok": 1}}, {"m": {"in_per_mtok": 0, "out_per_mtok": 1}},
                    {"m": {"in_per_mtok": -1, "out_per_mtok": 1}}, {"m": {"in_per_mtok": 1, "out_per_mtok": 1e999}}):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Prices(bad)


class PassPathTests(HarnessCase):
    # oracle: SPECIFIED (expected verdict PASS, 3 calls, model id fake-model-flash and listener port come from the fixture/test setup, not the harness; call count from the fake CLI marker)
    def test_pi_three_repeats_pass_with_identity_endpoint_and_ledger(self):
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        s = self.summary()
        self.assertEqual(s["agents"]["pi"]["verdict"], "PASS")
        self.assertTrue(s["evidence_class"].startswith("UNIT-HERMETIC"))
        call = self.call_json("pi")
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["models"], ["fake-model-flash"])
        self.assertTrue(call["identity_match"]["ok"])
        self.assertIn(f"127.0.0.1:{self.lis.port}", {e["remote"] for e in call["endpoints"]})
        self.assertIn("--no-tools", call["argv"])
        self.assertEqual(len(self.rows("settle")), 3)
        self.assertEqual(self.rows("settle")[0]["basis"], "usage_reported")

    # oracle: SPECIFIED (requirement F11/R10: an undeclared loopback endpoint cannot attest identity; hand-stated exit 4 / PROVISIONAL)
    def test_loopback_without_declared_endpoint_is_provisional(self):  # F11/R10
        self.cfg = K.window_config(self.td, provider_endpoints={"fakeprov": ["127.0.0.2"]})
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        call = self.call_json("pi")
        self.assertFalse(call["identity_match"]["ok"])
        self.assertEqual(call["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (hand-stated: a missing provider id downgrades to PROVISIONAL (exit 4))
    def test_opencode_without_provider_id_is_provisional(self):
        r = self.run_h("opencode", FAKE_AGENT="opencode")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["opencode"]["verdict"], "PROVISIONAL")


class ProviderTests(HarnessCase):
    # oracle: SPECIFIED (requirement F6: anthropic routing refused (exit 3, REFUSED_PROVIDER); zero calls counted by the fake CLI marker)
    def test_pi_routed_to_anthropic_refused_without_call(self):  # F6
        self.cfg = K.window_config(self.td, allowed_providers={"pi": ["fakeprov", "anthropic"]})
        self.pi_settings.write_text(json.dumps({"defaultProvider": "anthropic", "defaultModel": "fake-model-flash"}))
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_PROVIDER")

    # oracle: SPECIFIED (hand-stated: an unlisted provider (openai) is REFUSED_PROVIDER with exit 3 and no invocation)
    def test_opencode_unlisted_provider_refused(self):
        self.oc_cfg.write_text(json.dumps({"model": "openai/fake-model-flash"}))
        r = self.run_h("opencode", FAKE_AGENT="opencode")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["opencode"]["verdict"], "REFUSED_PROVIDER")

    # oracle: INVARIANT (the fake child records its own env (marker anthropic_key); universal property that no ANTHROPIC var reaches it, observed by the child not the harness)
    def test_anthropic_variables_never_reach_a_non_claude_child(self):  # F6
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", ANTHROPIC_API_KEY="x-must-not-pass",
                       ANTHROPIC_BASE_URL="http://127.0.0.1:1")
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        self.assertTrue(self.marks())
        self.assertFalse(any(m["anthropic_key"] for m in self.marks()))


class FailAndRefusalTests(HarnessCase):
    # oracle: SPECIFIED (fake CLI in wrong mode returns a known-wrong answer; hand-stated exit 1 / FAIL)
    def test_wrong_answer_fails(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="wrong")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL")

    # oracle: SPECIFIED (hand-listed unapproved/expensive model ids (incl. fable) must exit 3 with zero invocations (fake CLI marker))
    def test_unapproved_or_expensive_configured_model_refused_without_call(self):
        for m in ("deepseek-v4-pro", "fake-model-flash-2", "claude-fable-5"):
            self.pi_settings.write_text(json.dumps({"defaultProvider": "fakeprov", "defaultModel": m}))
            r = self.run_h("pi", FAKE_AGENT="pi")
            self.assertEqual(r.returncode, 3, m + r.stderr + r.stdout)
            self.assertEqual(self.invocations(), 0, m)

    # oracle: SPECIFIED (fake CLI reports an expensive model; hand-stated FAIL_COST_TIER, stop after exactly 1 call counted by the marker)
    def test_responder_reporting_expensive_model_stops_agent(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="expensive")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "FAIL_COST_TIER")

    # oracle: SPECIFIED (hand-set 0.01 USD cap must yield REFUSED_SPEND with zero model calls counted by the fake CLI)
    def test_window_cap_refuses_before_any_call(self):
        self.cfg = K.window_config(self.td, cap_usd=0.01, agent_caps_usd={"pi": 0.01, "opencode": 0.01,
                                                                          "kimi": 0.01, "claude": 0.01})
        r = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    # oracle: SPECIFIED (hand-stated 20 USD hard maximum: cap 25 must exit 3 with no invocation)
    def test_config_cap_above_twenty_refused(self):
        self.cfg = K.window_config(self.td, cap_usd=25)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (hand-chosen timestamp 23:55 is after the stated 23:50 window end; exit 3, no invocation)
    def test_outside_window_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_FAKE_NOW_UTC="2026-12-08T23:55:00Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (timings hand-computed in the comment (20 s budget, 21.5 s before call 1, 18.5 after): exactly 1 call and 1 reserve expected)
    def test_window_rechecked_before_every_call(self):  # M02/R02: call 1 moves the fake clock; call 2 would cross
        # budget per call = LH_CALL_TIMEOUT (5) + KILL_GRACE_S (15) = 20 s; 21.5 s remain before call 1, 18.5 after it
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_ADVANCE_S="3", LH_CALL_TIMEOUT="5",
                       LH_FAKE_NOW_UTC="2026-12-08T23:49:38.5Z")
        self.assertEqual(self.model_calls(), 1, r.stderr + r.stdout)
        self.assertEqual(len(self.rows("reserve")), 1)
        self.assertIn("window", json.dumps(self.summary()["agents"]["pi"]).lower())

    # oracle: SPECIFIED (requirement: LH_FAKE_NOW_UTC is hermetic-only; hand-stated exit 3 and the variable named in stderr)
    def test_fake_clock_in_live_mode_refused(self):
        r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LH_FAKE_NOW_UTC", r.stderr)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (requirement F9: live mode refuses a window-config override; exit 3 naming LIVE_WINDOW_CONFIG)
    def test_window_config_override_in_live_mode_refused(self):  # F9: one canonical window ledger
        r = self.run_h("pi", hermetic=False, FAKE_AGENT="pi", LH_FAKE_NOW_UTC=None)
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("LIVE_WINDOW_CONFIG", r.stderr)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (requirement: HELIX_ALLOW_EXPENSIVE_MODELS=1 is refused in this harness; exit 3, zero invocations)
    def test_expensive_opt_in_set_refused(self):
        r = self.run_h("pi", FAKE_AGENT="pi", HELIX_ALLOW_EXPENSIVE_MODELS="1")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (requirement M07: evidence may not live inside the repository; exit 3 and the target path must not exist (filesystem check))
    def test_evidence_base_inside_repo_refused(self):  # M07
        target = K.REPO / "docs/qa/live_agent_harness_TEST_SHOULD_NOT_EXIST"
        self.cfg = K.window_config(self.td, evidence_base=str(target))
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertFalse(target.exists())
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (hand-stated: scratch inside a git tree is BLIND (exit 2) before any reservation; real git init makes the tree)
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

    # oracle: SPECIFIED (fake CLI in nohelp mode; hand-stated BLIND / exit 2 and zero model calls (marker))
    def test_help_preflight_missing_flag_is_blind_and_no_model_call(self):
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="nohelp")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "BLIND")

    # oracle: SPECIFIED (fake CLI sleeps past a 5 s timeout; hand-stated outcome TIMEOUT and settle basis usage_missing_projection_charged)
    def test_timeout_kills_and_charges_projection(self):
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="5")
        self.assertIn(r.returncode, (1, 4), r.stderr + r.stdout)
        self.assertEqual(self.call_json("pi")["outcome"], "TIMEOUT")
        self.assertEqual(self.rows("settle")[0]["basis"], "usage_missing_projection_charged")

    # oracle: INVARIANT (ledger rows are re-read from the file; invariant M13/F4: charged > projected when actual usage is larger, basis usage_reported)
    def test_big_usage_charges_actual_above_projection(self):  # M13, F4
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="bigusage")
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        st, rv = self.rows("settle")[0], self.rows("reserve")[0]
        self.assertGreater(st["charged_usd"], rv["projected_usd"])
        self.assertEqual(st["basis"], "usage_reported")

    # oracle: SPECIFIED (requirement R9: a .STOP file refuses; hand-stated exit 3, REFUSED_STOP, zero calls)
    def test_stop_file_refuses_every_call(self):  # R9
        self.ev.mkdir(parents=True)
        pathlib.Path(str(self.ledger) + ".STOP").write_text("stop\n")
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 0)
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_STOP")


class HermeticConfinementTests(HarnessCase):
    # oracle: SPECIFIED (requirement F2/M11: an unset binary variable is BLIND (exit 2), never a PATH lookup; jail canary stays silent)
    def test_missing_bin_variable_is_blind_never_path(self):  # F2, M11
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_BIN=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (requirement F2: a copy outside the fixture root is refused (exit 2, message 'fixture root'), no invocation)
    def test_non_fixture_binary_refused(self):  # F2
        other = self.td / "notafixture.py"
        shutil.copy(K.FAKE_AGENT, other)
        other.chmod(0o755)
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_BIN=str(other))
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertIn("fixture root", self.summary()["agents"]["pi"]["reason"])

    # oracle: SPECIFIED (golden-TRUE counterpart: a symlink whose realpath is the fixture is accepted; exactly 1 call by the marker)
    def test_symlink_resolving_into_fixtures_is_accepted(self):
        link = self.td / "pi_link"
        link.symlink_to(K.FAKE_AGENT)
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", LH_PI_BIN=str(link))
        self.assertIn(r.returncode, (0, 4), r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)

    # oracle: SPECIFIED (hand-stated: unset settings variable is BLIND (exit 2), no invocation)
    def test_missing_config_variable_never_reads_real_config(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LH_PI_SETTINGS=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (hand-stated: hermetic mode without LIVE_WINDOW_CONFIG exits 3 with no invocation)
    def test_hermetic_requires_test_window_config(self):
        r = self.run_h("pi", FAKE_AGENT="pi", LIVE_WINDOW_CONFIG=None)
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)


class LedgerContinuityTests(HarnessCase):
    # oracle: SPECIFIED (requirement F9: kimi allows one call per window; run 2 hand-stated REFUSED_SPEND, total calls 1 (marker))
    def test_second_run_shares_the_window_ledger_and_call_count(self):  # F9
        r1 = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r1.returncode, 4, r1.stderr + r1.stdout)
        r2 = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r2.returncode, 3, r2.stderr + r2.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "REFUSED_SPEND")

    # oracle: SPECIFIED (requirement N4: a deleted ledger is refused as unanchored (exit 3, message 'anchored'); the file is deleted by the test)
    def test_deleted_ledger_with_genesis_refused(self):
        self.run_h("kimi", FAKE_AGENT="kimi")
        self.ledger.unlink()
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertIn("anchored", r.stderr)  # the anchor outside evidence_base refuses the silent reset (N4)


class SignalTests(HarnessCase):
    # oracle: INVARIANT (child liveness read from /proc/<pid> and pid from the fake CLI marker, independent of the harness; hand-stated exit 3, CANCELLED, settle==reserve)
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
    # oracle: SPECIFIED (fake CLI quota mode emits HTTP 429; hand-stated BLOCKED_QUOTA, exit 4, one call)
    def test_kimi_single_call_and_quota_is_blocked(self):
        r = self.run_h("kimi", "--repeats", "3", FAKE_AGENT="kimi", FAKE_MODE="quota")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 1)
        self.assertEqual(self.summary()["agents"]["kimi"]["verdict"], "BLOCKED_QUOTA")
        self.assertEqual(self.call_json("kimi")["identity"]["wire"]["error"]["status_code"], 429)

    # oracle: SPECIFIED (requirement M05: kimi capped to 1 call regardless of --repeats 3; plan and marker count hand-stated as 1)
    def test_kimi_repeats_three_plans_and_makes_one(self):  # M05
        r = self.run_h("kimi", "--repeats", "3", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.summary()["agents"]["kimi"]["repeats_planned"], 1)
        self.assertEqual(self.model_calls(), 1)

    # oracle: SPECIFIED (requirement §11.4.50 N>=3: a single passing call is PROVISIONAL ('N=1'); request id req-k1 is the fixture's constant)
    def test_kimi_pass_is_provisional_because_n_is_one(self):
        r = self.run_h("kimi", FAKE_AGENT="kimi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["kimi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("N=1", a["reason"])
        call = self.call_json("kimi")
        self.assertEqual(call["comparator"]["verdict"], "PASS")
        self.assertEqual(call["identity"]["wire"]["request_id"], "req-k1")


class ClaudeTests(HarnessCase):
    # oracle: SPECIFIED (hand-stated: claude is BLOCKED_BY_DESIGN by default, exit 4, zero invocations)
    def test_claude_blocked_by_default_no_invocation(self):
        r = self.run_h("claude", FAKE_AGENT="claude")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    # oracle: SPECIFIED (hand-listed alias/scope pairs that must stay BLOCKED_BY_DESIGN with zero invocations)
    def test_claude_alias_outside_scope_or_non_native_blocked(self):
        for alias, scope in (("claude3", "claude1,claude2"), ("claude", "claude")):
            self.run_h("claude", FAKE_AGENT="claude", LH_CLAUDE_ALIAS=alias, LH_CLAUDE_ALIAS_SCOPE=scope)
            self.assertEqual(self.invocations(), 0, alias)
            self.assertEqual(self.summary()["agents"]["claude"]["verdict"], "BLOCKED_BY_DESIGN")

    # oracle: SPECIFIED (requirement M20/D20: gate open yields 3 calls but PROVISIONAL; the planted API key must be absent from evidence and child (fake CLI marker))
    def test_claude_enabled_runs_but_is_provisional_without_d20_go(self):  # M20
        r = self.run_h("claude", FAKE_AGENT="claude", FAKE_MODEL="claude-haiku-4-5", LH_CLAUDE_ALIAS="claude3",
                       LH_CLAUDE_ALIAS_SCOPE="claude3,claude4", ANTHROPIC_API_KEY="must-be-unset-in-child")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        self.assertEqual(self.model_calls(), 3)
        a = self.summary()["agents"]["claude"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("D20", a["reason"])
        self.assertNotIn("must-be-unset-in-child", self.all_evidence_text())
        self.assertFalse(any(m["anthropic_key"] for m in self.marks()))
        self.assertIn("--max-turns", self.call_json("claude")["argv"])


class Round3Tests(HarnessCase):
    """Red-first tests for review round 2 findings N1, N5, N6 (V11, V13, V17, V18), N8, N11, N12."""

    def cfg_bins(self, **kw):
        bins = K.pinned_binaries(**kw)
        self.cfg = K.window_config(self.td, agent_binaries=bins)
        return bins

    # oracle: SPECIFIED (hand-listed redirect variables (N1 class), each must exit 3 naming the variable with zero invocations)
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

    # oracle: SPECIFIED (hand-made all-zero sha256 pin differs from the real file; hand-stated BLIND, exit 2, no invocation)
    def test_pin_mismatch_is_blind_before_any_invocation(self):  # N1
        bins = K.pinned_binaries()
        bins["pi"]["sha256"] = "0" * 64
        self.cfg = K.window_config(self.td, agent_binaries=bins)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)
        self.assertIn("differs from the window config pin", self.summary()["agents"]["pi"]["reason"])

    # oracle: SPECIFIED (requirement N1: no sha pin caps the verdict at PROVISIONAL (exit 4, pin_status UNPINNED, identity not ok))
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

    # oracle: SPECIFIED (golden-TRUE for the unpinned case: pinned script via attested interpreter must be identity ok; exec_path compared to the independently resolved fixture path)
    def test_pinned_script_through_attested_interpreter_is_identity_ok(self):  # P1 golden-TRUE for the above
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        im = self.call_json("pi")["identity_match"]
        self.assertTrue(im["ok"], (im, r.stderr))
        self.assertIn("running pinned script", im["reason"])
        self.assertEqual(self.call_json("pi")["binary"]["exec_path"], str(K.FAKE_AGENT.resolve()))

    # oracle: SPECIFIED (requirement §11.4.50 N=3 bar: two PASS calls are hand-stated PROVISIONAL, exit 4)
    def test_two_passing_calls_are_provisional_not_pass(self):  # X7: the §11.4.50 N=3 bar
        r = self.run_h("pi", "--repeats", "2", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["pi"]
        self.assertEqual([c["verdict"] for c in a["calls"]], ["PASS", "PASS"], a)
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("N=2", a["reason"])

    # oracle: SPECIFIED (requirement N1: a socket holder that is not attested proves nothing; hand-stated PROVISIONAL/exit 4)
    def test_unattested_socket_holder_is_provisional(self):  # N1: a test double holding the socket proves nothing
        self.cfg_bins(attest_python=False)
        r = self.run_h("pi", FAKE_AGENT="pi")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        call = self.call_json("pi")
        self.assertFalse(call["identity_match"]["ok"])
        self.assertIn("provider endpoint identity", self.summary()["agents"]["pi"]["reason"])

    # oracle: INVARIANT (the child itself records its env names (marker); property: no secret/redirect name reaches it, with a positive control of required names; the call-record names are compared with the child-observed names)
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

    # oracle: INVARIANT (child pid from the marker and /proc liveness; property: a SIGKILLed harness never leaves the agent running past the hand-computed 7 s + 10 s bound)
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

    # oracle: SPECIFIED (hand-computed kill bound (timeout 20 + 2 = 22 s, SIGKILL after 10 s) and absolute path of the timeout wrapper)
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

    # oracle: SPECIFIED (requirement V11: a cancel landing during Popen kills at once (outcome CANCELLED, <10 s); expected timeout argv [-k 10 32] hand-derived from 30 + 2)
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
            rec, _ = run.call("pi", spec, 1, b, argv, "fake-model-flash", sd)
            return rec, time.time() - t0, run
        rec, elapsed, run = self._inproc(self.env(FAKE_AGENT="pi", FAKE_MODE="sleep", LH_CALL_TIMEOUT="30"), body)
        self.assertEqual(rec["outcome"], "CANCELLED")
        self.assertLess(elapsed, 10, "a cancel that arrived during Popen did not kill the child at once")
        # X9: the kernel-held bound is `timeout -k 10 <bound>` (SIGKILL 10 s after TERM even if the harness dies)
        self.assertEqual(seen[0][:4], [run.timeout_bin, "-k", "10", str(30 + 2)], seen)

    # oracle: INVARIANT (Popen is replaced by an independent recorder; property: after a cancel no process is ever started)
    def test_cancel_before_popen_starts_nothing(self):  # P8: a stop after the reservation starts no process
        def body(H, run):
            spec, b, argv = self._prep(run)
            sd = run.scratch_dir("pi", 1)  # before the patch: scratch_dir runs git through Popen
            started = []
            H.subprocess.Popen = lambda *a, **kw: started.append(a) or (_ for _ in ()).throw(AssertionError("Popen"))
            run.cancelled = "SIGTERM"
            rec, _ = run.call("pi", spec, 1, b, argv, "fake-model-flash", sd)
            return rec, started
        rec, started = self._inproc(self.env(FAKE_AGENT="pi"), body)
        self.assertEqual(rec["outcome"], "CANCELLED")
        self.assertEqual(started, [], "a process was started although the stop arrived before Popen")

    # oracle: SPECIFIED (requirement X1: a live binary inside the repository is BLIND; verdict and message hand-stated, zero invocations by marker)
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

    # oracle: DERIVED (expected path is computed independently with pathlib resolve() of the fixture, compared with the harness's resolved and pinned path)
    def test_symlinked_binary_is_executed_by_its_hashed_realpath(self):  # P5: resolve once, exec the same path
        link = self.td / "pi_link"
        link.symlink_to(K.FAKE_AGENT)

        def body(H, run):
            b = run.resolve_bin("pi", run.specs["pi"])
            return b, run.file_pins["pi"]
        b, fpin = self._inproc(self.env(FAKE_AGENT="pi", LH_PI_BIN=str(link)), body)
        self.assertEqual(b, str(K.FAKE_AGENT.resolve()), "the declared link, not the hashed realpath, would run")
        self.assertEqual(b, fpin["realpath"])

    # oracle: SPECIFIED (test swaps the pin hash for a hand-made zero hash to simulate a swap; hand-stated BLIND and 'changed' record)
    def test_binary_changed_during_the_call_is_blind(self):  # P5: the file run must still be the file hashed
        def body(H, run):
            spec, b, argv = self._prep(run)
            run.file_pins["pi"] = dict(run.file_pins["pi"], sha256="0" * 64)  # simulate a swap after hashing
            rec, err = run.call("pi", spec, 1, b, argv, "fake-model-flash", run.scratch_dir("pi", 1))
            return rec, run.evaluate("pi", rec, err, {"127.0.0.1"})
        rec, (v, why) = self._inproc(self.env(FAKE_AGENT="pi"), body)
        self.assertIn("changed", rec.get("binary_changed", ""))
        self.assertEqual(v, "BLIND", why)

    # oracle: SPECIFIED (fake CLI nomodel mode; hand-stated PROVISIONAL (exit 4) with 'model id' in reason)
    def test_reported_model_absent_is_provisional(self):  # V13
        r = self.run_h("pi", FAKE_AGENT="pi", FAKE_MODE="nomodel")
        self.assertEqual(r.returncode, 4, r.stderr + r.stdout)
        a = self.summary()["agents"]["pi"]
        self.assertEqual(a["verdict"], "PROVISIONAL")
        self.assertIn("model id", a["reason"])

    # oracle: SPECIFIED (hand-computed 5+15 s budget against a 23:49:42 start leaves less than the window; REFUSED_WINDOW with zero invocations)
    def test_planning_window_budget_includes_timeout_and_grace(self):  # V17: refused with ZERO invocations
        r = self.run_h("pi", FAKE_AGENT="pi", LH_CALL_TIMEOUT="5", LH_FAKE_NOW_UTC="2026-12-08T23:49:42Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0, "the help preflight ran although no call fits the window")
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_WINDOW")

    # oracle: SPECIFIED (hand-computed clock advance by the help preflight leaves no budget; exactly 1 invocation (the help) and REFUSED_WINDOW)
    def test_per_call_window_budget_includes_timeout_and_grace(self):  # V18: help preflight eats the margin
        r = self.run_h("pi", FAKE_AGENT="pi", LH_CALL_TIMEOUT="5", FAKE_HELP_ADVANCE_S="3",
                       LH_FAKE_NOW_UTC="2026-12-08T23:49:38.5Z")
        self.assertEqual(self.model_calls(), 0, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 1)  # the help preflight only
        self.assertEqual(self.rows("reserve"), [])
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "REFUSED_WINDOW")

    # oracle: SPECIFIED (fake CLI hugeusage mode; hand-stated FAIL, no Traceback, 3 calls, settle basis usage_unparseable_projection_charged equal to the reserve)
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

    # oracle: SPECIFIED (requirement N12: a dry run with a BLIND agent row exits 2 with no invocation)
    def test_dry_run_with_a_blind_row_exits_two(self):  # N12
        r = self.run_h("pi", "--dry-run", FAKE_AGENT="pi", LH_PI_BIN=None)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertEqual(self.invocations(), 0)

    # oracle: SPECIFIED (hand-stated mode rule: no group/other permission bits on any evidence or anchor path (os stat))
    def test_evidence_ledger_and_anchor_files_are_private(self):  # N4 / N12
        self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi")
        paths = list(self.ev.rglob("*")) + list((self.td / "anchors").rglob("*")) + [self.td / "anchors"]
        self.assertTrue(any(p.name == "spend.jsonl" for p in paths))
        self.assertTrue(any(p.name.endswith(".jsonl") and "anchor" in p.name for p in paths))
        for p in paths:
            self.assertEqual(p.stat().st_mode & 0o077, 0, str(p))


class SecretTests(HarnessCase):
    # oracle: INVARIANT (the secret is a literal planted by the test; universal never-leaks property searched across all evidence files and output)
    def test_credential_values_never_in_evidence_or_stdout(self):
        secret = "lhSecretValue_0123456789abcdef"
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="leak", FAKE_LEAK_API_KEY=secret)
        self.assertNotIn(secret, r.stdout + r.stderr)
        self.assertNotIn(secret, self.all_evidence_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
