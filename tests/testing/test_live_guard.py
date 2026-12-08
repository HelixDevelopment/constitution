#!/usr/bin/env python3
"""Hermetic unit tests for scripts/testing/live_guard.py (spend ledger, window, tier, comparator, sampler, redaction).

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). These tests prove the guard logic decides correctly on
declared inputs. They make NO model call, NO external network access, and prove NOTHING about any real agent,
provider or model. The only socket used is a loopback listener created by the test itself.
"""
from __future__ import annotations

import datetime as dt
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts/testing"))
import live_guard as G  # noqa: E402

UTC = dt.UTC


def t(s: str) -> dt.datetime:
    return dt.datetime.fromisoformat(s)


class LedgerTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.mkdtemp(prefix="lg_ledger_")
        self.path = pathlib.Path(self.td) / "spend.jsonl"

    def test_cap_above_hard_max_refused(self):
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.path, cap_usd=20.01)

    def test_reserve_within_cap_and_cumulative(self):
        lg = G.Ledger(self.path, cap_usd=20.0)
        lg.reserve("c1", "pi", "m-flash", 1.5, "UNCONFIRMED")
        self.assertAlmostEqual(lg.cumulative(), 1.5)
        lg.settle("c1", 0.25, "usage_reported")
        self.assertAlmostEqual(lg.cumulative(), 0.25)

    def test_reserve_over_cap_refused_and_not_written(self):
        lg = G.Ledger(self.path, cap_usd=2.0)
        lg.reserve("c1", "pi", "m", 1.5, "x")
        with self.assertRaises(G.SpendRefused):
            lg.reserve("c2", "pi", "m", 0.6, "x")
        self.assertAlmostEqual(lg.cumulative(), 1.5)
        self.assertNotIn('"c2"', self.path.read_text())

    def test_unsettled_reservation_counts_projected(self):
        lg = G.Ledger(self.path, cap_usd=20.0)
        lg.reserve("c1", "kimi", "m", 3.0, "x")  # crashed call: never settled
        lg2 = G.Ledger(self.path, cap_usd=20.0)  # a later run re-reads the file
        self.assertAlmostEqual(lg2.cumulative(), 3.0)

    def test_settle_never_below_zero_and_missing_usage_keeps_projection(self):
        lg = G.Ledger(self.path, cap_usd=20.0)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        lg.settle("c1", None, "usage_missing")
        self.assertAlmostEqual(lg.cumulative(), 1.0)

    def test_cap_mismatch_with_existing_header_refused(self):
        G.Ledger(self.path, cap_usd=10.0)
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.path, cap_usd=20.0)

    def test_corrupt_ledger_fails_closed(self):
        G.Ledger(self.path, cap_usd=20.0)
        with self.path.open("a") as f:
            f.write("{not json\n")
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.path, cap_usd=20.0).cumulative()

    def test_per_agent_subcap(self):
        lg = G.Ledger(self.path, cap_usd=20.0, agent_caps={"kimi": 1.0})
        lg.reserve("c1", "kimi", "m", 0.8, "x")
        with self.assertRaises(G.SpendRefused):
            lg.reserve("c2", "kimi", "m", 0.3, "x")
        lg.reserve("c3", "pi", "m", 0.3, "x")  # another agent is unaffected


class WindowTests(unittest.TestCase):
    def test_default_window_is_operator_window(self):
        w = G.Window()
        self.assertEqual(w.start, t("2026-12-08T19:50:00Z"))
        self.assertEqual(w.end, t("2026-12-08T23:50:00Z"))

    def test_before_start_refused(self):
        with self.assertRaises(G.WindowRefused):
            G.Window().check(t("2026-12-08T19:49:59Z"), reserve_s=0)

    def test_inside_ok_and_reserve_crossing_end_refused(self):
        w = G.Window()
        w.check(t("2026-12-08T21:00:00Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-08T23:49:30Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-09T00:00:00Z"), reserve_s=0)

    def test_window_cannot_be_extended(self):
        with self.assertRaises(G.GuardRefused):
            G.Window(end=t("2026-12-09T00:00:00Z"))
        G.Window(end=t("2026-12-08T22:00:00Z"))  # narrowing is allowed


class TierTests(unittest.TestCase):
    def setUp(self):
        self._saved = os.environ.pop("HELIX_ALLOW_EXPENSIVE_MODELS", None)

    def tearDown(self):
        if self._saved is not None:
            os.environ["HELIX_ALLOW_EXPENSIVE_MODELS"] = self._saved

    def test_cheap_ids_pass(self):
        for m in ("deepseek-v4-flash", "claude-haiku-4-5", "kimi-for-coding-highspeed"):
            self.assertEqual(G.require_cheap(m), "cheap", m)

    def test_expensive_unknown_and_fable_refused(self):
        for m in ("deepseek-v4-pro", "claude-opus-4-8", "claude-sonnet-4-6", "kimi-for-coding", "k3", "",
                  "claude-fable-5", "fable-flash"):
            with self.assertRaises(G.TierRefused, msg=m):
                G.require_cheap(m)

    def test_opt_in_flag_does_not_open_expensive_and_is_refused(self):
        os.environ["HELIX_ALLOW_EXPENSIVE_MODELS"] = "1"
        with self.assertRaises(G.TierRefused):
            G.require_cheap("deepseek-v4-pro")
        with self.assertRaises(G.TierRefused):  # cheap-only window: the opt-in itself is a refusal
            G.require_cheap("deepseek-v4-flash")

    def test_classifier_unavailable_is_blind(self):
        with self.assertRaises(G.GuardRefused):
            G.require_cheap("deepseek-v4-flash", policy_lib="/nonexistent/model_cost_policy.sh")


class PriceTests(unittest.TestCase):
    def test_known_and_unknown_prices(self):
        p = G.Prices({"m1": {"in_per_mtok": 1.0, "out_per_mtok": 5.0, "status": "UNCONFIRMED", "source": "s"}})
        usd, st = p.estimate("m1", 1_000_000, 0)
        self.assertAlmostEqual(usd, 1.0)
        self.assertEqual(st, "UNCONFIRMED")
        usd2, st2 = p.estimate("zzz", 1_000_000, 1_000_000)
        self.assertEqual(st2, "UNCONFIRMED_CONSERVATIVE_DEFAULT")
        self.assertGreaterEqual(usd2, usd)

    def test_usage_extraction_variants(self):
        self.assertEqual(G.usage_tokens({"input_tokens": 10, "output_tokens": 2, "cache_read_input_tokens": 5}), (15, 2))
        self.assertEqual(G.usage_tokens({"prompt_tokens": 7, "completion_tokens": 3}), (7, 3))
        self.assertEqual(G.usage_tokens({"input": 4, "output": 1, "cacheRead": 6}), (10, 1))
        self.assertIsNone(G.usage_tokens({}))
        self.assertIsNone(G.usage_tokens("x"))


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
        s = "key=abcdefghijklmnop1234 Bearer xyz.abc.def sk-ant-zzzzzzzzzzzz path=/usr/bin answer 42"
        out = G.redact(s, env)
        self.assertNotIn("abcdefghijklmnop1234", out)
        self.assertNotIn("sk-ant-zzzzzzzzzzzz", out)
        self.assertNotIn("xyz.abc.def", out)
        self.assertIn("answer 42", out)
        self.assertIn("/usr/bin", out)  # PATH is not a credential variable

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
