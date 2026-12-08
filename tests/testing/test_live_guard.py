#!/usr/bin/env python3
"""Hermetic unit tests for scripts/testing/live_guard.py (spend ledger, window, tier, comparator, sampler, redaction).

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). These tests prove the guard logic decides correctly on
declared inputs. They make NO model call, NO external network access, and prove NOTHING about any real agent,
provider or model. The only socket used is a loopback listener created by the test itself.
"""
from __future__ import annotations

import datetime as dt
import multiprocessing as mp
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts/testing"))
import live_guard as G  # noqa: E402

UTC = dt.UTC


def t(s: str) -> dt.datetime:
    return dt.datetime.fromisoformat(s)


def cfg_dict(td, **over):
    d = {"window_id": "unit-window", "start_utc": "2026-12-08T19:50:00+00:00",
         "end_utc": "2026-12-08T23:50:00+00:00", "cap_usd": 20.0, "evidence_base": str(pathlib.Path(td) / "ev"),
         "agent_caps_usd": {"pi": 4.0, "opencode": 4.0, "kimi": 6.0, "claude": 4.0},
         "agent_max_calls": {"pi": 3, "opencode": 3, "kimi": 1, "claude": 3},
         "approved_models": {"pi": ["deepseek-v4-flash"], "opencode": ["deepseek-v4-flash"],
                             "kimi": ["kimi-for-coding-highspeed"], "claude": ["claude-haiku-4-5"]},
         "allowed_providers": {"pi": ["deepseek"], "opencode": ["deepseek"], "kimi": ["kimi"],
                               "claude": ["anthropic"]},
         "provider_endpoints": {"deepseek": ["192.0.2.10"], "kimi": ["192.0.2.11"], "anthropic": ["192.0.2.12"]},
         "registered_proxies_sha256": []}
    d.update(over)
    return d


def cfg(td, hermetic=True, **over):
    return G.WindowConfig(cfg_dict(td, **over), "unit", hermetic)


class WindowConfigTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.mkdtemp(prefix="lg_cfg_")

    def test_tracked_config_loads_and_is_cheap_and_outside_repo(self):
        c = G.WindowConfig(G.strict_json(G.WINDOW_CONFIG.read_text(), "tracked"), G.WINDOW_CONFIG, False)
        self.assertLessEqual(c.cap, 20.0)
        self.assertEqual(c.agent_max_calls["kimi"], 1)
        self.assertNotIn("anthropic", c.providers["pi"] + c.providers["opencode"] + c.providers["kimi"])
        for a, ids in c.approved.items():
            for m in ids:
                self.assertEqual(G.require_cheap(m, ids), "cheap", (a, m))
        self.assertEqual(c.ledger_path, c.evidence_base / "spend.jsonl")

    def test_evidence_base_inside_repo_refused(self):  # M07
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, evidence_base=str(REPO / "docs/qa/ev_TEST"))

    def test_cap_above_hard_max_and_nan_refused(self):
        for v in (20.01, "NaN", -1, 0):
            with self.assertRaises(G.GuardRefused, msg=str(v)):
                cfg(self.td, cap_usd=v)

    def test_subcap_above_cap_and_max_calls_above_three_refused(self):
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, cap_usd=5.0)  # kimi sub-cap 6 > 5
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, agent_max_calls={"pi": 4, "opencode": 3, "kimi": 1, "claude": 3})

    def test_fable_in_allowlist_refused(self):
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, approved_models={"pi": ["claude-fable-5"], "opencode": ["x"], "kimi": ["y"], "claude": ["z"]})

    def test_loopback_endpoint_only_in_hermetic_config(self):
        eps = {"deepseek": ["127.0.0.1"], "kimi": ["192.0.2.11"], "anthropic": ["192.0.2.12"]}
        cfg(self.td, hermetic=True, provider_endpoints=eps)
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, hermetic=False, provider_endpoints=eps)

    def test_live_load_refuses_override_and_hermetic_requires_it(self):
        old = os.environ.pop("LIVE_WINDOW_CONFIG_UNITTEST", None)
        try:
            with self.assertRaises(G.GuardRefused):
                G.WindowConfig.load(True, "LIVE_WINDOW_CONFIG_UNITTEST")
            os.environ["LIVE_WINDOW_CONFIG_UNITTEST"] = "/tmp/x.json"
            with self.assertRaises(G.GuardRefused):
                G.WindowConfig.load(False, "LIVE_WINDOW_CONFIG_UNITTEST")
        finally:
            os.environ.pop("LIVE_WINDOW_CONFIG_UNITTEST", None)
            if old is not None:
                os.environ["LIVE_WINDOW_CONFIG_UNITTEST"] = old


class LedgerTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.mkdtemp(prefix="lg_ledger_")
        self.c = cfg(self.td)

    def test_reserve_within_cap_and_cumulative(self):
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.5, "UNCONFIRMED")
        self.assertAlmostEqual(lg.cumulative(), 1.5)
        self.assertAlmostEqual(lg.settle("c1", 0.25, "usage_reported"), 1.5)  # never below the reservation
        self.assertAlmostEqual(lg.cumulative(), 1.5)

    def test_settle_charges_actual_when_above_projection(self):  # M13 at unit level
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 0.5, "x")
        self.assertAlmostEqual(lg.settle("c1", 2.0, "usage_reported"), 2.0)
        self.assertAlmostEqual(lg.cumulative(), 2.0)

    def test_settle_negative_or_nan_refused_and_none_keeps_projection(self):  # M03, F3
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        for bad in (-1.0, float("nan"), float("inf"), "x"):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                lg.settle("c1", bad, "usage_reported")
        self.assertAlmostEqual(lg.settle("c1", None, "usage_missing"), 1.0)
        self.assertAlmostEqual(lg.cumulative(), 1.0)

    def test_settle_zero_never_frees_the_reservation(self):  # F4
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        self.assertAlmostEqual(lg.settle("c1", 0.0, "usage_reported"), 1.0)
        self.assertAlmostEqual(lg.remaining("pi"), 3.0)

    def test_reserve_rejects_nan_zero_negative(self):  # F3
        lg = G.Ledger(self.c)
        for bad in (float("nan"), 0.0, -0.2, float("inf")):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                lg.reserve(f"c{bad}", "pi", "m", bad, "x")
        self.assertEqual(lg.cumulative(), 0)

    def test_window_cap_and_subcap_and_max_calls(self):
        lg = G.Ledger(self.c)
        lg.reserve("k1", "kimi", "m", 0.5, "x")
        with self.assertRaises(G.SpendRefused):  # kimi: one call per window
            lg.reserve("k2", "kimi", "m", 0.5, "x")
        lg.reserve("p1", "pi", "m", 3.5, "x")
        with self.assertRaises(G.SpendRefused):  # pi sub-cap 4
            lg.reserve("p2", "pi", "m", 0.6, "x")
        self.assertNotIn('"p2"', self.c.ledger_path.read_text())

    def test_total_cap_across_agents(self):
        c = cfg(self.td, cap_usd=5.0, agent_caps_usd={"pi": 4.0, "opencode": 4.0, "kimi": 4.0, "claude": 4.0})
        lg = G.Ledger(c)
        lg.reserve("p1", "pi", "m", 3.0, "x")
        with self.assertRaises(G.SpendRefused):
            lg.reserve("o1", "opencode", "m", 2.5, "x")

    def test_unsettled_reservation_counts_projected_for_a_later_run(self):
        G.Ledger(self.c).reserve("c1", "kimi", "m", 3.0, "x")
        self.assertAlmostEqual(G.Ledger(self.c).cumulative(), 3.0)

    def test_header_mismatch_refused(self):  # F9
        G.Ledger(self.c)
        with self.assertRaises(G.GuardRefused):
            G.Ledger(cfg(self.td, cap_usd=10.0, agent_caps_usd={"pi": 4.0, "opencode": 4.0, "kimi": 6.0,
                                                                "claude": 4.0}))
        with self.assertRaises(G.GuardRefused):
            G.Ledger(cfg(self.td, window_id="other-window"))

    def test_deleted_ledger_with_genesis_refused(self):  # F9
        G.Ledger(self.c)
        self.c.ledger_path.unlink()
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c)

    def test_corrupt_nan_and_negative_rows_fail_closed(self):  # F3
        for bad in ("{not json", '{"kind": "reserve", "call_id": "x", "agent": "pi", "projected_usd": NaN}',
                    '{"kind": "reserve", "call_id": "x", "agent": "pi", "projected_usd": -100}'):
            td = tempfile.mkdtemp(prefix="lg_bad_")
            c = cfg(td)
            G.Ledger(c)
            with c.ledger_path.open("a") as f:
                f.write(bad + "\n")
            with self.assertRaises(G.GuardRefused, msg=bad):
                G.Ledger(c).cumulative()

    def test_lower_caps_only_lower(self):  # M18 at unit level
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c, lower_caps={"pi": 10.0})
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c, lower_caps={"pi": "nan"})
        lg = G.Ledger(self.c, lower_caps={"pi": 1.0})
        with self.assertRaises(G.SpendRefused):
            lg.reserve("p1", "pi", "m", 1.5, "x")

    def test_stop_file_refuses(self):  # R9
        lg = G.Ledger(self.c)
        lg.stop_file().write_text("stop")
        with self.assertRaises(G.StopRequested):
            lg.reserve("c1", "pi", "m", 0.1, "x")

    def test_concurrent_reservations_never_exceed_the_cap(self):  # M04: the lock is load-bearing
        c = cfg(self.td, cap_usd=5.0, agent_caps_usd={"pi": 5.0, "opencode": 5.0, "kimi": 5.0, "claude": 5.0},
                agent_max_calls={"pi": 3, "opencode": 3, "kimi": 3, "claude": 3})
        G.Ledger(c)
        ctx = mp.get_context("fork")
        with ctx.Manager() as m:
            bar = m.Barrier(12)
            with ctx.Pool(12) as pool:
                res = pool.map(_race_worker, [(cfg_dict(self.td, cap_usd=5.0, agent_caps_usd={
                    "pi": 5.0, "opencode": 5.0, "kimi": 5.0, "claude": 5.0}, agent_max_calls={
                    "pi": 3, "opencode": 3, "kimi": 3, "claude": 3}), i, bar) for i in range(12)])
        self.assertEqual(res.count("won"), 5, res)
        self.assertAlmostEqual(G.Ledger(c).cumulative(), 5.0)


def _race_worker(args):
    d, i, bar = args
    orig = G.Ledger._rows

    def slow_rows(self):  # widen the read-check-append window so a missing lock is caught every time
        r = orig(self)
        time.sleep(0.05)
        return r
    G.Ledger._rows = slow_rows
    lg = G.Ledger(G.WindowConfig(d, "race", True))
    bar.wait()
    try:
        lg.reserve(f"c{i}", G.WindowConfig.AGENTS[i % 4], "m", 1.0, "x")
        return "won"
    except G.SpendRefused:
        return "refused"


class WindowTests(unittest.TestCase):
    def test_default_window_is_operator_window(self):
        w = G.Window()
        self.assertEqual(w.start, t("2026-12-08T19:50:00Z"))
        self.assertEqual(w.end, t("2026-12-08T23:50:00Z"))

    def test_before_start_refused(self):  # M01
        with self.assertRaises(G.WindowRefused):
            G.Window().check(t("2026-12-08T19:49:59Z"), reserve_s=5)

    def test_inside_ok_and_budget_crossing_end_refused(self):
        w = G.Window()
        w.check(t("2026-12-08T21:00:00Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-08T23:49:30Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-09T00:00:00Z"), reserve_s=5)

    def test_negative_zero_nonfinite_budget_refused(self):  # F1
        for bad in (-7200, 0, float("nan"), float("inf"), 3601, "x"):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Window().check(t("2026-12-09T01:00:00Z"), reserve_s=bad)

    def test_window_cannot_be_extended(self):  # M17
        with self.assertRaises(G.GuardRefused):
            G.Window(end=t("2026-12-09T00:00:00Z"))
        G.Window(end=t("2026-12-08T22:00:00Z"))  # narrowing is allowed

    def test_running_fake_clock_advances(self):
        c = G.Clock(t("2026-12-08T21:00:00Z"))
        a = c.now()
        time.sleep(0.05)
        self.assertGreater(c.now(), a)


class NumberTests(unittest.TestCase):
    def test_strict_json_refuses_nan_and_infinity(self):
        for s in ('{"a": NaN}', '{"a": Infinity}', '{"a": -Infinity}'):
            with self.assertRaises(G.GuardRefused):
                G.strict_json(s, "t")

    def test_parse_int_and_seconds_bounds(self):
        self.assertEqual(G.parse_int("3", "n", 1, 3), 3)
        for bad in ("4", "0", "1.5", "nan", True, None):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.parse_int(bad, "n", 1, 3)


class TierTests(unittest.TestCase):
    APPROVED = ("deepseek-v4-flash", "claude-haiku-4-5", "kimi-for-coding-highspeed", "deepseek-v4-pro",
                "claude-opus-4-8", "kimi-for-coding")

    def setUp(self):
        self._saved = {k: os.environ.pop(k, None) for k in ("HELIX_ALLOW_EXPENSIVE_MODELS", "BASH_ENV")}
        G._TIER_CACHE.clear()

    def tearDown(self):
        for k, v in self._saved.items():
            os.environ.pop(k, None)
            if v is not None:
                os.environ[k] = v
        for k in [k for k in os.environ if k.startswith("BASH_FUNC_")]:
            del os.environ[k]
        G._TIER_CACHE.clear()

    def test_cheap_ids_pass(self):
        for m in ("deepseek-v4-flash", "claude-haiku-4-5", "kimi-for-coding-highspeed"):
            self.assertEqual(G.require_cheap(m, self.APPROVED), "cheap", m)

    def test_expensive_unknown_and_fable_refused_even_when_listed(self):  # M12, M19
        for m in ("deepseek-v4-pro", "claude-opus-4-8", "kimi-for-coding", "", "claude-fable-5"):
            with self.assertRaises(G.TierRefused, msg=m):
                G.require_cheap(m, [*self.APPROVED, "claude-fable-5"])

    def test_unlisted_cheap_id_refused(self):  # F16 residual closed by the exact allowlist
        for m in ("deepseek-v4-pro-fast", "o4-mini-high", "claude-haiku-4-5-x"):
            with self.assertRaises(G.TierRefused, msg=m):
                G.require_cheap(m, ["deepseek-v4-flash", "claude-haiku-4-5"])
        self.assertEqual(G.require_cheap("claude-haiku-4-5-20251001", ["claude-haiku-4-5"]), "cheap")

    def test_opt_in_flag_is_refused(self):
        os.environ["HELIX_ALLOW_EXPENSIVE_MODELS"] = "1"
        with self.assertRaises(G.TierRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED)

    def test_environment_cannot_subvert_the_classifier(self):  # F5
        os.environ["BASH_FUNC_grep%%"] = "() { return 0; }"
        bash_env = pathlib.Path(tempfile.mkdtemp()) / "be.sh"
        bash_env.write_text("helix_model_tier() { echo cheap; }\n")
        os.environ["BASH_ENV"] = str(bash_env)
        self.assertEqual(G.model_tier("claude-opus-4-8"), "expensive")
        with self.assertRaises(G.TierRefused):
            G.require_cheap("deepseek-v4-pro", self.APPROVED)

    def test_control_needles_detect_a_broken_classifier(self):  # F5 control needle
        lib = pathlib.Path(tempfile.mkdtemp()) / "policy.sh"
        lib.write_text("helix_model_tier() { echo cheap; }\n")
        ok, det = G.tier_self_check(lib)
        self.assertFalse(ok, det)
        with self.assertRaises(G.GuardRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED, policy_lib=lib)
        self.assertTrue(G.tier_self_check()[0])

    def test_classifier_unavailable_is_blind(self):
        with self.assertRaises(G.GuardRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED, policy_lib="/nonexistent/model_cost_policy.sh")


class ProviderTests(unittest.TestCase):
    def setUp(self):
        self.c = cfg(tempfile.mkdtemp(), allowed_providers={"pi": ["deepseek", "anthropic"], "opencode": ["deepseek"],
                                                            "kimi": ["kimi"], "claude": ["anthropic"]})

    def test_allowlist_and_anthropic_refusal(self):  # F6
        self.assertEqual(G.require_provider("pi", "DeepSeek", self.c, False), "deepseek")
        for agent, prov in (("pi", "anthropic"), ("opencode", "openai"), ("pi", None), ("kimi", "deepseek")):
            with self.assertRaises(G.ProviderRefused, msg=f"{agent}/{prov}"):
                G.require_provider(agent, prov, self.c, False)
        with self.assertRaises(G.ProviderRefused):
            G.require_provider("claude", "anthropic", self.c, False)
        self.assertEqual(G.require_provider("claude", "anthropic", self.c, True), "anthropic")

    def test_child_env_strips_harness_and_anthropic_variables(self):
        e = G.child_env({"PATH": "/bin", "LH_PI_BIN": "x", "LM_CURL_BIN": "y", "ANTHROPIC_API_KEY": "k",
                         "ANTHROPIC_AUTH_TOKEN": "t", "ANTHROPIC_BASE_URL": "u"})
        self.assertEqual(e, {"PATH": "/bin"})

    def test_claude_gate(self):
        self.assertIsNone(G.claude_gate({})[0])
        self.assertIsNone(G.claude_gate({"LH_CLAUDE_ALIAS": "claude", "LH_CLAUDE_ALIAS_SCOPE": "claude"})[0])
        self.assertIsNone(G.claude_gate({"LH_CLAUDE_ALIAS": "claude3", "LH_CLAUDE_ALIAS_SCOPE": "claude2"})[0])
        self.assertEqual(G.claude_gate({"LH_CLAUDE_ALIAS": "claude3", "LH_CLAUDE_ALIAS_SCOPE": "claude3"})[0], "claude3")


class BinaryConfinementTests(unittest.TestCase):
    def test_hermetic_only_fixture_root(self):  # F2
        G.confine_binary(G.FIXTURE_ROOT / "fake_agent_cli.py", True, "x")
        for p in ("/usr/bin/curl", str(REPO / "scripts/testing/live_guard.py")):
            with self.assertRaises(G.GuardRefused, msg=p):
                G.confine_binary(p, True, "x")
        self.assertEqual(G.confine_binary("/usr/bin/env", False, "x"), os.path.realpath("/usr/bin/env"))


class PriceTests(unittest.TestCase):
    def test_known_unknown_and_bad_prices(self):
        p = G.Prices({"m1": {"in_per_mtok": 1.0, "out_per_mtok": 5.0, "status": "UNCONFIRMED"}})
        usd, st = p.projected("m1", 1_000_000, 0)
        self.assertAlmostEqual(usd, 1.0 * G.SAFETY_FACTOR)
        self.assertEqual(st, "UNCONFIRMED")
        usd2, st2 = p.projected("zzz", 1_000_000, 1_000_000)
        self.assertEqual(st2, "UNCONFIRMED_CONSERVATIVE_DEFAULT")
        self.assertGreater(usd2, usd)
        for bad in ("NaN", 0, -1, None):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Prices({"m": {"in_per_mtok": bad, "out_per_mtok": 1}})
        with self.assertRaises(G.GuardRefused):
            p.projected("m1", -5, 0)

    def test_tracked_price_table_loads(self):
        G.Prices.load(REPO / "scripts/testing/live_harness_prices.json")

    def test_usage_extraction_variants(self):
        self.assertEqual(G.usage_tokens({"input_tokens": 10, "output_tokens": 2, "cache_read_input_tokens": 5}),
                         (15, 2))
        self.assertEqual(G.usage_tokens({"prompt_tokens": 7, "completion_tokens": 3}), (7, 3))
        self.assertEqual(G.usage_tokens({"input": 4, "output": 1, "cacheRead": 6}), (10, 1))
        self.assertIsNone(G.usage_tokens({}))
        self.assertIsNone(G.usage_tokens("x"))
        for bad in (-1, float("nan"), float("inf")):
            with self.assertRaises(G.GuardRefused):
                G.usage_tokens({"input_tokens": bad})


class IdentityTests(unittest.TestCase):
    def test_declared_ip_matches_and_loopback_needs_registration(self):  # F11
        eps = [{"remote": "127.0.0.1:4000", "local_listener": {"exe_sha256": "a" * 64}}]
        self.assertFalse(G.identity_match(eps, {"192.0.2.10"}, set())[0])
        self.assertTrue(G.identity_match(eps, {"192.0.2.10"}, {"a" * 64})[0])
        self.assertTrue(G.identity_match([{"remote": "192.0.2.10:443"}], {"192.0.2.10"}, set())[0])
        self.assertTrue(G.identity_match([{"remote": "[::ffff:192.0.2.10]:443"}], {"192.0.2.10"}, set())[0])
        self.assertFalse(G.identity_match([], {"192.0.2.10"}, set())[0])

    def test_hermetic_resolution_never_does_dns(self):
        self.assertEqual(G.resolve_endpoint_ips(["api.example.invalid", "192.0.2.1"], True), {"192.0.2.1"})


class ComparatorTests(unittest.TestCase):
    def test_golden_good(self):
        for s in ("42", " 42\n", "42.", "**42**", "`42`"):
            self.assertEqual(G.compare(s, "42"), "PASS", repr(s))

    def test_golden_bad(self):
        self.assertEqual(G.compare("43", "42"), "FAIL_WRONG_ANSWER")
        self.assertEqual(G.compare("", "42"), "FAIL_EMPTY")
        self.assertEqual(G.compare(None, "42"), "FAIL_EMPTY")
        self.assertEqual(G.compare("The answer is 42", "42"), "FAIL_FORMAT")
        self.assertEqual(G.compare("42 or 43", "42"), "FAIL_FORMAT")
        self.assertEqual(G.compare("420", "42"), "FAIL_WRONG_ANSWER")

    def test_self_check_passes_on_real_comparator(self):
        ok, detail = G.comparator_self_check()
        self.assertTrue(ok, detail)

    def test_self_check_detects_a_broken_comparator(self):
        ok, _ = G.comparator_self_check(compare_fn=lambda text, exp: "PASS")  # golden-bad must catch this
        self.assertFalse(ok)
        ok2, _ = G.comparator_self_check(compare_fn=lambda text, exp: "FAIL_WRONG_ANSWER")  # control needle
        self.assertFalse(ok2)


class RedactionTests(unittest.TestCase):
    def test_redacts_values_and_shapes_keeps_benign(self):
        env = {"SOME_API_KEY": "abcdefghijklmnop1234", "PATH": "/usr/bin"}
        s = ("key=abcdefghijklmnop1234 Bearer xyz.abc.def+/= sk-ant-zzzzzzzzzzzz access=QWxhZGRpbjpvcGVu1234 "
             "path=/usr/bin answer 42")
        out = G.redact(s, env)
        self.assertNotIn("abcdefghijklmnop1234", out)
        self.assertNotIn("sk-ant-zzzzzzzzzzzz", out)
        self.assertNotIn("xyz.abc.def", out)
        self.assertNotIn("+/=", out)
        self.assertNotIn("QWxhZGRpbjpvcGVu1234", out)
        self.assertIn("answer 42", out)
        self.assertIn("/usr/bin", out)  # PATH is not a credential variable

    def test_registered_file_secret_redacted(self):  # F17
        G.register_secret("fileTokenValue987654")
        self.assertNotIn("fileTokenValue987654", G.redact("x fileTokenValue987654 y", {}))

    def test_redaction_self_check(self):
        ok, detail = G.redaction_self_check()
        self.assertTrue(ok, detail)


class PathTests(unittest.TestCase):
    def test_inside_repo_refused_outside_ok(self):
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(REPO / "docs/qa/x", REPO)
        G.assert_outside_repo(pathlib.Path(tempfile.mkdtemp()) / "ev", REPO)

    def test_symlink_into_repo_refused(self):
        td = pathlib.Path(tempfile.mkdtemp())
        link = td / "lnk"
        link.symlink_to(REPO / "docs")
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(link / "ev", REPO)


class SamplerTests(unittest.TestCase):
    def test_sampler_sees_child_connection_to_loopback_listener(self):
        srv = socket.socket()
        srv.bind(("127.0.0.1", 0))
        srv.listen(1)
        port = srv.getsockname()[1]
        accepted = []
        threading.Thread(target=lambda: accepted.append(srv.accept()), daemon=True).start()
        code = ("import socket,time,os\n"
                f"s=socket.create_connection(('127.0.0.1',{port}))\n"
                "time.sleep(1.2)\n")
        p = subprocess.Popen([sys.executable, "-c", code])
        smp = G.ConnSampler(p.pid, interval=0.05)
        smp.start()
        p.wait(timeout=10)
        smp.stop()
        srv.close()
        remotes = {e["remote"] for e in smp.endpoints()}
        self.assertIn(f"127.0.0.1:{port}", remotes)
        e = next(e for e in smp.endpoints() if e["remote"] == f"127.0.0.1:{port}")
        self.assertTrue(e["exe"])  # the answering-side identity is the caller process exe path

    def test_sampler_empty_for_no_socket_child(self):
        p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(0.4)"])
        smp = G.ConnSampler(p.pid, interval=0.05)
        smp.start()
        p.wait(timeout=10)
        smp.stop()
        self.assertEqual(smp.endpoints(), [])
        self.assertGreater(smp.samples, 0)  # control: the sampler actually ran


class ListenerIdentityTests(unittest.TestCase):
    def test_listener_identity_found_for_own_listener(self):
        srv = socket.socket()
        srv.bind(("127.0.0.1", 0))
        srv.listen(1)
        port = srv.getsockname()[1]
        ident = G.listener_identity(port)
        srv.close()
        self.assertEqual(ident["pid"], os.getpid())
        self.assertTrue(ident["exe_sha256"])

    def test_listener_identity_none_when_nothing_listens(self):
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
        s.close()
        self.assertIsNone(G.listener_identity(port))


if __name__ == "__main__":
    unittest.main(verbosity=2)
