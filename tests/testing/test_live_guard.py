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


NON_INTERPRETER = os.path.realpath("/usr/bin/cat")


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
         "registered_proxies_sha256": [],
         "agent_binaries": {a: {"path": None, "sha256": None, "attested_exes": []}
                            for a in ("pi", "opencode", "kimi", "claude")},
         "child_path": ["/usr/bin", "/bin"],
         "child_credential_env": {"pi": [], "opencode": [], "kimi": [], "claude": []},
         "anchor_dir": str(pathlib.Path(td) / "anchors")}
    d.update(over)
    return d


def chained_append(c, row):
    """Appends a CORRECTLY chained and anchored row while bypassing every value check — what a writer that skips
    the guard (or a buggy future writer) could produce. Lets the value/structure checks be tested on their own."""
    rows, lines = G.read_chain(c.ledger_path, G._sha(G.LEDGER_GENESIS + c.window_id), "t")
    G._append_chained(c.ledger_path, row, lines, G._sha(G.LEDGER_GENESIS + c.window_id))
    reg = G.AnchorRegistry(c.anchor_dir)
    _a, alines = reg.rows()
    reg.anchor(c, lines, alines)


def cfg(td, hermetic=True, **over):
    return G.WindowConfig(cfg_dict(td, **over), "unit", hermetic)


class WindowConfigTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.mkdtemp(prefix="lg_cfg_")

    # oracle: SPECIFIED (hand-stated limits from the requirements: cap <= 20 USD, kimi max 1 call, anthropic not a provider of pi/opencode/kimi; ledger path layout)
    def test_tracked_config_loads_and_is_cheap_and_outside_repo(self):
        c = G.WindowConfig(G.strict_json(G.WINDOW_CONFIG.read_text(), "tracked"), G.WINDOW_CONFIG, False)
        self.assertLessEqual(c.cap, 20.0)
        self.assertEqual(c.agent_max_calls["kimi"], 1)
        self.assertNotIn("anthropic", c.providers["pi"] + c.providers["opencode"] + c.providers["kimi"])
        for a, ids in c.approved.items():
            for m in ids:
                self.assertEqual(G.require_cheap(m, ids), "cheap", (a, m))
        self.assertEqual(c.ledger_path, c.evidence_base / "spend.jsonl")

    # oracle: SPECIFIED (requirement M07: an evidence base inside the repository must raise GuardRefused)
    def test_evidence_base_inside_repo_refused(self):  # M07
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, evidence_base=str(REPO / "docs/qa/ev_TEST"))

    # oracle: SPECIFIED (hand-listed invalid caps (20.01, NaN, -1, 0) against the stated 20 USD maximum)
    def test_cap_above_hard_max_and_nan_refused(self):
        for v in (20.01, "NaN", -1, 0):
            with self.assertRaises(G.GuardRefused, msg=str(v)):
                cfg(self.td, cap_usd=v)

    # oracle: SPECIFIED (hand-chosen configs breaking the stated rules: sub-cap 6 > cap 5 and max calls 4 > 3)
    def test_subcap_above_cap_and_max_calls_above_three_refused(self):
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, cap_usd=5.0)  # kimi sub-cap 6 > 5
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, agent_max_calls={"pi": 4, "opencode": 3, "kimi": 1, "claude": 3})

    # oracle: SPECIFIED (requirement: fable ids may never be approved; hand-built allowlist must be refused)
    def test_fable_in_allowlist_refused(self):
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, approved_models={"pi": ["claude-fable-5"], "opencode": ["x"], "kimi": ["y"], "claude": ["z"]})

    # oracle: SPECIFIED (hand-stated: loopback endpoint accepted only when hermetic, refused when live)
    def test_loopback_endpoint_only_in_hermetic_config(self):
        eps = {"deepseek": ["127.0.0.1"], "kimi": ["192.0.2.11"], "anthropic": ["192.0.2.12"]}
        cfg(self.td, hermetic=True, provider_endpoints=eps)
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, hermetic=False, provider_endpoints=eps, anchor_dir=None)

    # oracle: SPECIFIED (hand-listed non-global IP literals (private, link-local, loopback, documentation, localhost); the global addresses are the golden-TRUE control)
    def test_every_non_global_literal_refused_in_live_config(self):  # V24, N1: whole class, not a list
        G.WindowConfig(cfg_dict(self.td, anchor_dir=None, provider_endpoints={
            "deepseek": ["8.8.8.8"], "kimi": ["1.1.1.1"], "anthropic": ["2606:4700:4700::1111"]}), "u", False)
        for lit in ("10.1.2.3", "172.16.0.9", "192.168.1.1", "169.254.1.1", "100.64.0.1", "0.0.0.0", "127.9.9.9",
                    "::1", "fe80::1", "fd00::1", "::ffff:10.0.0.1", "192.0.2.10", "localhost", "a.localhost"):
            eps = {"deepseek": [lit], "kimi": ["1.1.1.1"], "anthropic": ["8.8.8.8"]}
            with self.assertRaises(G.GuardRefused, msg=lit):
                G.WindowConfig(cfg_dict(self.td, anchor_dir=None, provider_endpoints=eps), "u", False)

    # oracle: SPECIFIED (requirement N4: hand-stated anchor_dir rules for live and hermetic configs and not inside the evidence base)
    def test_live_config_may_not_name_an_anchor_dir_and_hermetic_must(self):  # N4
        with self.assertRaises(G.GuardRefused):
            G.WindowConfig(cfg_dict(self.td, provider_endpoints={"deepseek": ["8.8.8.8"], "kimi": ["1.1.1.1"],
                                                                 "anthropic": ["8.8.4.4"]}), "u", False)
        with self.assertRaises(G.GuardRefused):
            cfg(self.td, anchor_dir=None)
        with self.assertRaises(G.GuardRefused):  # anchor inside the evidence base
            cfg(self.td, anchor_dir=str(pathlib.Path(self.td) / "ev" / "anchors"))

    # oracle: SPECIFIED (hand-built malformed binary entries (relative path, short sha, extra key, missing agent, repo-internal path) must be refused; one good entry gives expected '~' expansion via independently resolved passwd home)
    def test_agent_binaries_validated(self):  # N1
        good = {a: {"path": None, "sha256": None, "attested_exes": []} for a in G.WindowConfig.AGENTS}
        for bad in ({**good, "pi": {"path": "relative/pi", "sha256": None, "attested_exes": []}},
                    {**good, "pi": {"path": "/x", "sha256": "abc", "attested_exes": []}},
                    {**good, "pi": {"path": "/x", "sha256": None, "attested_exes": [{"path": "/y"}]}},
                    {**good, "pi": {"path": "/x", "sha256": None, "attested_exes": [], "extra": 1}},
                    {k: v for k, v in good.items() if k != "kimi"}):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                cfg(self.td, agent_binaries=bad)
        with self.assertRaises(G.GuardRefused):  # a live binary inside the repository
            G.WindowConfig(cfg_dict(self.td, anchor_dir=None, provider_endpoints={
                "deepseek": ["8.8.8.8"], "kimi": ["1.1.1.1"], "anthropic": ["8.8.4.4"]},
                agent_binaries={**good, "pi": {"path": str(G.FIXTURE_ROOT / "fake_agent_cli.py"), "sha256": None,
                                               "attested_exes": []}}), "u", False)
        c = cfg(self.td, agent_binaries={**good, "pi": {"path": "~/bin/pi", "sha256": "a" * 64, "attested_exes": [
            {"path": "/usr/bin/env", "sha256": "b" * 64}]}})
        self.assertEqual(c.binaries["pi"]["path"], str(G.passwd_home() / "bin/pi"))
        self.assertEqual(c.binaries["pi"]["attested"], {"/usr/bin/env": "b" * 64})

    # oracle: SPECIFIED (hand-listed forbidden credential env names (LD_PRELOAD, ANTHROPIC key, LH_ vars, bad name, HOME, FAKE_MODE) must be refused; the valid set is the control)
    def test_child_credential_env_validated(self):  # N5
        for a, names in (("pi", ["LD_PRELOAD"]), ("pi", ["ANTHROPIC_API_KEY"]), ("kimi", ["LH_PI_BIN"]),
                         ("opencode", ["bad name"]), ("pi", ["HOME"]), ("pi", ["FAKE_MODE"])):
            ce = {"pi": [], "opencode": [], "kimi": [], "claude": []}
            ce[a] = names
            with self.assertRaises(G.GuardRefused, msg=f"{a}:{names}"):
                cfg(self.td, child_credential_env=ce)
        cfg(self.td, child_credential_env={"pi": ["DEEPSEEK_API_KEY"], "opencode": [], "kimi": [],
                                           "claude": ["ANTHROPIC_API_KEY"]})

    # oracle: GOLDEN_MASTER (captures the honest state of the tracked DATA file as past behaviour: claude path null, paths absolute-or-null, anchor under the passwd home)
    def test_tracked_config_binaries_unpinned_and_claude_null(self):  # honesty of the tracked DATA
        c = G.WindowConfig(G.strict_json(G.WINDOW_CONFIG.read_text(), "tracked"), G.WINDOW_CONFIG, False)
        self.assertIsNone(c.binaries["claude"]["path"])
        self.assertTrue(all(c.binaries[a]["path"] is None or c.binaries[a]["path"].startswith("/")
                            for a in c.AGENTS))
        self.assertEqual(c.anchor_dir, G.passwd_home() / G.ANCHOR_SUBDIR)

    # oracle: SPECIFIED (hand-stated rule: live load refuses an env override, hermetic load requires one)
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

    # oracle: SPECIFIED (hand-computed sums: 1.5 reserved, settle of 0.25 never below the 1.5 reservation)
    def test_reserve_within_cap_and_cumulative(self):
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.5, "UNCONFIRMED")
        self.assertAlmostEqual(lg.cumulative(), 1.5)
        self.assertAlmostEqual(lg.settle("c1", 0.25, "usage_reported"), 1.5)  # never below the reservation
        self.assertAlmostEqual(lg.cumulative(), 1.5)

    # oracle: SPECIFIED (hand-computed: reserve 0.5, actual 2.0 must charge 2.0 (M13))
    def test_settle_charges_actual_when_above_projection(self):  # M13 at unit level
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 0.5, "x")
        self.assertAlmostEqual(lg.settle("c1", 2.0, "usage_reported"), 2.0)
        self.assertAlmostEqual(lg.cumulative(), 2.0)

    # oracle: SPECIFIED (hand-listed invalid actuals (-1, NaN, inf, 'x') refused; None keeps the 1.0 projection)
    def test_settle_negative_or_nan_refused_and_none_keeps_projection(self):  # M03, F3
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        for bad in (-1.0, float("nan"), float("inf"), "x"):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                lg.settle("c1", bad, "usage_reported")
        self.assertAlmostEqual(lg.settle("c1", None, "usage_missing"), 1.0)
        self.assertAlmostEqual(lg.cumulative(), 1.0)

    # oracle: SPECIFIED (hand-computed: settling 0.0 charges the 1.0 reservation, leaving 3.0 of the 4.0 sub-cap)
    def test_settle_zero_never_frees_the_reservation(self):  # F4
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        self.assertAlmostEqual(lg.settle("c1", 0.0, "usage_reported"), 1.0)
        self.assertAlmostEqual(lg.remaining("pi"), 3.0)

    # oracle: SPECIFIED (hand-listed invalid reservation amounts must be refused and leave the cumulative at 0)
    def test_reserve_rejects_nan_zero_negative(self):  # F3
        lg = G.Ledger(self.c)
        for bad in (float("nan"), 0.0, -0.2, float("inf")):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                lg.reserve(f"c{bad}", "pi", "m", bad, "x")
        self.assertEqual(lg.cumulative(), 0)

    # oracle: SPECIFIED (hand-stated rules: kimi one call, pi sub-cap 4; the rejected call id must be absent from the ledger file text)
    def test_window_cap_and_subcap_and_max_calls(self):
        lg = G.Ledger(self.c)
        lg.reserve("k1", "kimi", "m", 0.5, "x")
        with self.assertRaises(G.SpendRefused):  # kimi: one call per window
            lg.reserve("k2", "kimi", "m", 0.5, "x")
        lg.reserve("p1", "pi", "m", 3.5, "x")
        with self.assertRaises(G.SpendRefused):  # pi sub-cap 4
            lg.reserve("p2", "pi", "m", 0.6, "x")
        self.assertNotIn('"p2"', self.c.ledger_path.read_text())

    # oracle: SPECIFIED (hand-computed: 3.0 + 2.5 exceeds the 5.0 total cap)
    def test_total_cap_across_agents(self):
        c = cfg(self.td, cap_usd=5.0, agent_caps_usd={"pi": 4.0, "opencode": 4.0, "kimi": 4.0, "claude": 4.0})
        lg = G.Ledger(c)
        lg.reserve("p1", "pi", "m", 3.0, "x")
        with self.assertRaises(G.SpendRefused):
            lg.reserve("o1", "opencode", "m", 2.5, "x")

    # oracle: SPECIFIED (hand-stated: an unsettled 3.0 reservation counts as 3.0 for a later Ledger instance)
    def test_unsettled_reservation_counts_projected_for_a_later_run(self):
        G.Ledger(self.c).reserve("c1", "kimi", "m", 3.0, "x")
        self.assertAlmostEqual(G.Ledger(self.c).cumulative(), 3.0)

    # oracle: INVARIANT (tampered ledger files are built by the test (truncate, edit, reorder, blank line, recomputed chain, deletion); universal property that every tamper is refused, with an untouched-ledger control)
    def test_tamper_truncation_edit_reorder_and_deletion_refused(self):  # N4
        def fresh():
            td = tempfile.mkdtemp(prefix="lg_tamp_")
            c = cfg(td)
            lg = G.Ledger(c)
            lg.reserve("c1", "pi", "m", 1.0, "x")
            lg.settle("c1", None, "usage_missing")
            lg.reserve("c2", "pi", "m", 1.5, "x")
            return c, c.ledger_path.read_text().splitlines()
        c, lines = fresh()  # control: the untouched ledger reads
        self.assertAlmostEqual(G.Ledger(c).cumulative(), 2.5)
        cases = {
            "truncated tail (unsettled reservation removed)": lambda L: L[:-1],
            "settle removed (chain broken)": lambda L: L[:2] + L[3:],
            "row edited": lambda L: L[:1] + [L[1].replace('"projected_usd": 1.0', '"projected_usd": 0.5')] + L[2:],
            "rows reordered": lambda L: [L[0], L[2], L[1], L[3]],
            "blank line inserted": lambda L: L[:2] + [""] + L[2:],
            "all but header": lambda L: L[:1],
        }
        for name, f in cases.items():
            c, lines = fresh()
            c.ledger_path.write_text("\n".join(f(lines)) + "\n")
            with self.assertRaises(G.GuardRefused, msg=name):
                G.Ledger(c).cumulative()
            with self.assertRaises(G.GuardRefused, msg=name + " (dry-run view)"):
                G.readonly_cumulative(c)
        # truncation with a recomputed chain (the strongest rewrite): only the anchor can see it
        c, lines = fresh()
        rows = [G.strict_json(x, "t") for x in lines[:2]]
        out, prev = [], G._sha(G.LEDGER_GENESIS + c.window_id)
        for i, r in enumerate(rows):
            r.update(seq=i, prev=prev)
            out.append(G.json.dumps(r, sort_keys=True))
            prev = G._sha(out[-1])
        c.ledger_path.write_text("\n".join(out) + "\n")
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(c).cumulative()
        self.assertIn("fewer than the anchored", str(cm.exception))
        # same row count, a row edited and the whole chain recomputed: only the anchored head can see it (B03)
        c, lines = fresh()
        rows = [G.strict_json(x, "t") for x in lines]
        rows[-1]["projected_usd"] = 0.5
        out, prev = [], G._sha(G.LEDGER_GENESIS + c.window_id)
        for i, r in enumerate(rows):
            r.update(seq=i, prev=prev)
            out.append(G.json.dumps(r, sort_keys=True))
            prev = G._sha(out[-1])
        c.ledger_path.write_text("\n".join(out) + "\n")
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(c).cumulative()
        self.assertIn("does not match the anchored head", str(cm.exception))
        # ledger AND genesis deleted: the anchor still remembers the window, and says the ledger is gone (B04)
        c, lines = fresh()
        c.ledger_path.unlink()
        pathlib.Path(str(c.ledger_path) + ".genesis").unlink()
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(c)
        self.assertIn("is gone or empty but the window is anchored", str(cm.exception))

    # oracle: SPECIFIED (requirement N4: one unanchored row is recovered (cumulative 1.0 hand-stated), two are refused with 'beyond its anchor')
    def test_crash_between_append_and_anchor_is_recovered(self):  # N4: at most ONE unanchored row
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        rows, lines = G.read_chain(self.c.ledger_path, G._sha(G.LEDGER_GENESIS + self.c.window_id), "t")
        G._append_chained(self.c.ledger_path, {"kind": "settle", "call_id": "c1", "actual_usd": None,
                                               "charged_usd": 1.0, "basis": "x"}, lines,
                          G._sha(G.LEDGER_GENESIS + self.c.window_id))
        self.assertAlmostEqual(G.Ledger(self.c).cumulative(), 1.0)  # re-anchored
        for _ in range(2):  # two unanchored rows: refused
            rows, lines = G.read_chain(self.c.ledger_path, G._sha(G.LEDGER_GENESIS + self.c.window_id), "t")
            G._append_chained(self.c.ledger_path, {"kind": "reserve", "call_id": f"z{len(lines)}", "agent": "pi",
                                                   "projected_usd": 0.1}, lines,
                              G._sha(G.LEDGER_GENESIS + self.c.window_id))
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(self.c).cumulative()
        self.assertIn("beyond its anchor", str(cm.exception))

    # oracle: SPECIFIED (requirement N4: moving the evidence base or renaming the window must be refused ('evidence base', 'overlapping'))
    def test_editing_evidence_base_cannot_reset_the_cap(self):  # N4
        lg = G.Ledger(self.c)
        lg.reserve("p1", "pi", "m", 3.5, "x")
        moved = cfg(self.td, evidence_base=str(pathlib.Path(self.td) / "ev2"))
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(moved)
        self.assertIn("evidence base", str(cm.exception))
        with self.assertRaises(G.GuardRefused):
            G.readonly_cumulative(moved)
        renamed = cfg(self.td, window_id="unit-window-2", evidence_base=str(pathlib.Path(self.td) / "ev3"))
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(renamed)
        self.assertIn("overlapping", str(cm.exception))

    # oracle: SPECIFIED (hand-chosen tail/head/inside overlapping windows must be refused; the disjoint later window is the golden-FALSE)
    def test_partially_overlapping_new_window_id_refused(self):  # X5: any overlap, not only an identical range
        lg = G.Ledger(self.c)
        lg.reserve("p1", "pi", "m", 1.0, "x")
        for k, (a, b) in enumerate((("2026-12-08T23:00:00+00:00", "2026-12-09T01:00:00+00:00"),   # tail overlap
                                    ("2026-12-08T18:00:00+00:00", "2026-12-08T20:00:00+00:00"),   # head overlap
                                    ("2026-12-08T20:00:00+00:00", "2026-12-08T21:00:00+00:00"))):  # inside
            other = cfg(self.td, window_id=f"unit-window-o{k}", start_utc=a, end_utc=b,
                        evidence_base=str(pathlib.Path(self.td) / f"evo{k}"))
            with self.assertRaises(G.GuardRefused, msg=(a, b)) as cm:
                G.Ledger(other)
            self.assertIn("overlapping", str(cm.exception))
        later = cfg(self.td, window_id="unit-window-later", start_utc="2026-12-09T00:00:00+00:00",
                    end_utc="2026-12-09T02:00:00+00:00", evidence_base=str(pathlib.Path(self.td) / "evl"))
        G.Ledger(later).reserve("q1", "pi", "m", 1.0, "x")  # golden-FALSE: a disjoint window is accepted

    # oracle: SPECIFIED (requirement §11.4.268(C)/P6: anchor rows declare strength exactly 'policy')
    def test_anchor_rows_declare_policy_strength(self):  # P6 / §11.4.268(C)
        G.Ledger(self.c).reserve("s1", "pi", "m", 1.0, "x")
        rows, _ = G.AnchorRegistry(self.c.anchor_dir).rows()
        self.assertTrue(rows)
        self.assertEqual({r["strength"] for r in rows}, {"policy"})

    # oracle: SPECIFIED (hand-chosen usages (huge, negative, malformed, None, small); expected bases and the reservation floor 0.5 hand-stated)
    def test_settle_usage_never_raises(self):  # P2: the one settle path of both tools
        prices = G.Prices({"m": {"in_per_mtok": 1, "out_per_mtok": 1}})
        lg = G.Ledger(self.c)
        for cid, ag, usage in (("u1", "pi", (2_000_000_000, 1)), ("u2", "pi", (-1, 0)), ("u3", "pi", ("x",)),
                               ("u4", "opencode", None), ("u5", "opencode", (10, 1))):  # max 3 calls per agent
            lg.reserve(cid, ag, "m", 0.5, "x")
            st = G.settle_usage(lg, prices, cid, "m", usage)
            self.assertTrue(st["settled"], (cid, st))
            self.assertGreaterEqual(st["charged_usd"], 0.5)  # never below the reservation
            if cid in ("u1", "u2", "u3"):
                self.assertEqual(st["basis"], "usage_unparseable_projection_charged", cid)
                self.assertTrue(st["cost_error"], cid)
            else:
                self.assertIsNone(st["cost_error"], cid)
        st = G.settle_usage(lg, prices, "never-reserved", "m", (10, 1))
        self.assertFalse(st["settled"])
        self.assertIn("settle failed", st["cost_error"])

    # oracle: SPECIFIED (requirement N4: deleting the anchor file makes the ledger refused with 'no anchor')
    def test_unanchored_ledger_refused(self):  # N4
        G.Ledger(self.c)
        (pathlib.Path(self.c.anchor_dir) / G.AnchorRegistry.NAME).unlink()
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(self.c)
        self.assertIn("no anchor", str(cm.exception))

    # oracle: SPECIFIED (requirement N4 layer 2: both ledger and anchor deleted still refused via the genesis file)
    def test_ledger_and_anchor_both_lost_still_refused_by_genesis(self):  # N4 layer 2 (A12)
        G.Ledger(self.c)
        pathlib.Path(self.c.ledger_path).unlink()
        (pathlib.Path(self.c.anchor_dir) / G.AnchorRegistry.NAME).unlink()
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(self.c)
        self.assertIn("genesis", str(cm.exception))

    # oracle: SPECIFIED (hand-stated modes: 0700 directories, 0600 files, loose modes tightened; read with os.stat)
    def test_private_modes(self):  # N4: 0700 directories, 0600 files, existing loose modes tightened
        os.makedirs(self.c.evidence_base, mode=0o755)
        os.chmod(self.c.evidence_base, 0o755)
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        st = lambda p: os.stat(p).st_mode & 0o777  # noqa: E731
        self.assertEqual(st(self.c.evidence_base), 0o700)
        self.assertEqual(st(self.c.anchor_dir), 0o700)
        for f in (self.c.ledger_path, str(self.c.ledger_path) + ".genesis", str(self.c.ledger_path) + ".lock",
                  pathlib.Path(self.c.anchor_dir) / G.AnchorRegistry.NAME):
            self.assertEqual(st(f), 0o600, f)
        os.chmod(self.c.ledger_path, 0o644)
        G.Ledger(self.c).reserve("c2", "pi", "m", 1.0, "x")
        self.assertEqual(st(self.c.ledger_path), 0o600)

    # oracle: SPECIFIED (requirement F9: a ledger opened with a different cap or window id must be refused)
    def test_header_mismatch_refused(self):  # F9
        G.Ledger(self.c)
        with self.assertRaises(G.GuardRefused):
            G.Ledger(cfg(self.td, cap_usd=10.0, agent_caps_usd={"pi": 4.0, "opencode": 4.0, "kimi": 6.0,
                                                                "claude": 4.0}))
        with self.assertRaises(G.GuardRefused):
            G.Ledger(cfg(self.td, window_id="other-window"))

    # oracle: SPECIFIED (requirement F9: a deleted ledger with a genesis file must be refused)
    def test_deleted_ledger_with_genesis_refused(self):  # F9
        G.Ledger(self.c)
        self.c.ledger_path.unlink()
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c)

    # oracle: INVARIANT (hand-written corrupt and correctly-chained invalid rows are injected; universal fail-closed property over each row)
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
        # the same values CORRECTLY chained and anchored: the value check alone must refuse them
        for row in ({"kind": "reserve", "call_id": "x", "agent": "pi", "projected_usd": -100},
                    {"kind": "reserve", "call_id": "x", "agent": "pi", "projected_usd": 0},
                    {"kind": "reserve", "call_id": "x", "agent": "pi", "projected_usd": "1e400"},
                    {"kind": "bogus"}, {"kind": "header"}):
            td = tempfile.mkdtemp(prefix="lg_badc_")
            c = cfg(td)
            G.Ledger(c)
            chained_append(c, row)
            with self.assertRaises(G.GuardRefused, msg=str(row)):
                G.Ledger(c).cumulative()

    # oracle: SPECIFIED (requirement V04: a second reservation row for the same call is refused ('second reservation'))
    def test_duplicate_reservation_row_refused(self):  # V04 (totals), N4
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        chained_append(self.c, {"kind": "reserve", "call_id": "c1", "agent": "pi", "model": "m", "projected_usd": 0.01})
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("second reservation", str(cm.exception))

    # oracle: SPECIFIED (requirement V04: duplicate call id refused; exactly one reserve row in the file text)
    def test_duplicate_reserve_call_refused_by_reserve(self):  # V04 (reserve)
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        with self.assertRaises(G.GuardRefused) as cm:
            lg.reserve("c1", "pi", "m", 1.0, "x")
        self.assertIn("duplicate call id", str(cm.exception))
        self.assertEqual(self.c.ledger_path.read_text().count('"reserve"'), 1)

    # oracle: SPECIFIED (requirement V03: a forged charge of 0.01 below the 2.0 reservation is refused)
    def test_charge_below_reservation_row_refused(self):  # V03
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 2.0, "x")
        chained_append(self.c, {"kind": "settle", "call_id": "c1", "actual_usd": 0.01, "charged_usd": 0.01,
                                "basis": "forged"})
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("below the reservation", str(cm.exception))

    # oracle: SPECIFIED (requirement N4: a second settlement row is refused ('second settlement'))
    def test_second_settlement_refused(self):  # N4
        lg = G.Ledger(self.c)
        lg.reserve("c1", "pi", "m", 1.0, "x")
        lg.settle("c1", None, "usage_missing")
        chained_append(self.c, {"kind": "settle", "call_id": "c1", "actual_usd": None, "charged_usd": 5.0,
                                "basis": "forged"})
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("second settlement", str(cm.exception))

    # oracle: SPECIFIED (requirement M18: lower_caps may only lower (10.0 and 'nan' refused); 1.5 above the 1.0 lowered cap is refused)
    def test_lower_caps_only_lower(self):  # M18 at unit level
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c, lower_caps={"pi": 10.0})
        with self.assertRaises(G.GuardRefused):
            G.Ledger(self.c, lower_caps={"pi": "nan"})
        lg = G.Ledger(self.c, lower_caps={"pi": 1.0})
        with self.assertRaises(G.SpendRefused):
            lg.reserve("p1", "pi", "m", 1.5, "x")

    # oracle: SPECIFIED (requirement R9: a stop file makes reserve raise StopRequested)
    def test_stop_file_refuses(self):  # R9
        lg = G.Ledger(self.c)
        lg.stop_file().write_text("stop")
        with self.assertRaises(G.StopRequested):
            lg.reserve("c1", "pi", "m", 0.1, "x")

    # oracle: INVARIANT (12 forked workers race for a 5.0 cap with 1.0 reservations: hand-derived exactly 5 wins; ledger total re-read after, an invariant never above the cap)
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


class ClockTests(unittest.TestCase):  # V06: the NTP gate answers only for the real, absolute timedatectl
    def _fake(self, body):
        d = pathlib.Path(tempfile.mkdtemp())
        f = d / "timedatectl"
        f.write_text("#!/bin/sh\n" + body + "\n")
        f.chmod(0o755)
        return str(f)

    # oracle: SPECIFIED (fixture timedatectl scripts written by the test define the outputs; only exact 'yes' with rc 0 counts)
    def test_only_exact_yes_with_rc0_counts(self):
        self.assertTrue(G.clock_synchronised(self._fake("echo yes"))[0])
        for body in ("echo no", "echo", "echo yes; exit 1", "echo YES", "echo 'yes yes'", "exit 0"):
            self.assertFalse(G.clock_synchronised(self._fake(body))[0], body)
        self.assertFalse(G.clock_synchronised("/nonexistent/timedatectl")[0])

    # oracle: INVARIANT (a spoofed timedatectl on PATH must never be the one used; compared against shutil.which under the clean PATH)
    def test_path_spoof_cannot_answer(self):
        spoof = pathlib.Path(self._fake("echo yes")).parent
        old = os.environ.get("PATH", "")
        os.environ["PATH"] = f"{spoof}:{old}"
        try:
            ok, why = G.clock_synchronised()
        finally:
            os.environ["PATH"] = old
        real = shutil_which("timedatectl")
        if real is None:
            self.assertFalse(ok)
            self.assertIn("unavailable", why)
        else:  # the result comes from /usr/bin|/bin/timedatectl, never from the spoof in PATH
            self.assertEqual(G.tool_path("timedatectl"), real)
            self.assertNotEqual(os.path.dirname(real), str(spoof))

    # oracle: SPECIFIED (fixture probe script itself reports whether LD_PRELOAD/BASH_ENV/SPOOF are present; expected yes (clean env) hand-stated)
    def test_clean_env_for_timedatectl(self):
        probe = self._fake('[ -z "$LD_PRELOAD$BASH_ENV$SPOOF" ] && echo yes || echo no')
        os.environ["SPOOF"] = "1"
        try:
            self.assertTrue(G.clock_synchronised(probe)[0])
        finally:
            os.environ.pop("SPOOF", None)


def shutil_which(name):
    import shutil
    return shutil.which(name, path=G.CLEAN_PATH)


class WindowTests(unittest.TestCase):
    # oracle: SPECIFIED (operator window 19:50-23:50 UTC on 2026-12-08 is hand-stated)
    def test_default_window_is_operator_window(self):
        w = G.Window()
        self.assertEqual(w.start, t("2026-12-08T19:50:00Z"))
        self.assertEqual(w.end, t("2026-12-08T23:50:00Z"))

    # oracle: SPECIFIED (requirement M01: one second before the stated window start is refused)
    def test_before_start_refused(self):  # M01
        with self.assertRaises(G.WindowRefused):
            G.Window().check(t("2026-12-08T19:49:59Z"), reserve_s=5)

    # oracle: SPECIFIED (hand-picked times against the stated 23:50 end: 21:00 ok, 23:49:30+60 s and 00:00 refused)
    def test_inside_ok_and_budget_crossing_end_refused(self):
        w = G.Window()
        w.check(t("2026-12-08T21:00:00Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-08T23:49:30Z"), reserve_s=60)
        with self.assertRaises(G.WindowRefused):
            w.check(t("2026-12-09T00:00:00Z"), reserve_s=5)

    # oracle: SPECIFIED (hand-listed invalid reserve_s values (F1) must be refused)
    def test_negative_zero_nonfinite_budget_refused(self):  # F1
        for bad in (-7200, 0, float("nan"), float("inf"), 3601, "x"):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Window().check(t("2026-12-09T01:00:00Z"), reserve_s=bad)

    # oracle: SPECIFIED (requirement M17: an end after the stated one is refused, a narrower end allowed)
    def test_window_cannot_be_extended(self):  # M17
        with self.assertRaises(G.GuardRefused):
            G.Window(end=t("2026-12-09T00:00:00Z"))
        G.Window(end=t("2026-12-08T22:00:00Z"))  # narrowing is allowed

    # oracle: SPECIFIED (requirement P10: hand-computed 3 + 1.5 s advance -> 21:00:04.5, invalid advances refused)
    def test_fake_clock_is_deterministic_and_moves_only_by_the_advance_file(self):  # P10
        d = pathlib.Path(tempfile.mkdtemp())
        try:
            f = d / "adv"
            c = G.Clock(t("2026-12-08T21:00:00Z"), str(f))
            a = c.now()
            time.sleep(0.05)
            self.assertEqual(c.now(), a, "real elapsed time moved the fake clock")
            self.assertEqual(a, t("2026-12-08T21:00:00Z"))  # a missing advance file is zero
            f.write_text("3\n1.5\n")
            self.assertEqual(c.now(), t("2026-12-08T21:00:04.5Z"))
            f.write_text("3\nnan\n")
            with self.assertRaises(G.GuardRefused):
                c.now()
            f.write_text("-1\n")
            with self.assertRaises(G.GuardRefused):
                c.now()
            self.assertEqual(G.Clock(t("2026-12-08T21:00:00Z")).now(), t("2026-12-08T21:00:00Z"))  # frozen
            with self.assertRaises(G.GuardRefused):
                G.Clock(None, str(f))
            self.assertLess(abs((G.Clock().now() - G.utcnow()).total_seconds()), 5)  # no fake: the wall clock
        finally:
            for x in d.iterdir():
                x.unlink()
            d.rmdir()


class NumberTests(unittest.TestCase):
    # oracle: SPECIFIED (hand-listed non-finite JSON literals must be refused)
    def test_strict_json_refuses_nan_and_infinity(self):
        for s in ('{"a": NaN}', '{"a": Infinity}', '{"a": -Infinity}'):
            with self.assertRaises(G.GuardRefused):
                G.strict_json(s, "t")

    # oracle: SPECIFIED (requirement N11: hand-listed overflow values refused; 1e9 accepted as the golden-TRUE)
    def test_no_number_is_unbounded(self):  # N11
        for bad in ("1e400", "1e10", 1e300, "9" * 400):
            with self.assertRaises(G.GuardRefused, msg=str(bad)[:20]):
                G.parse_money(bad, "x")
        self.assertEqual(G.parse_money("1e9", "x"), 1e9)

    # oracle: SPECIFIED (hand-listed bounds 1..3: '3' accepted, out-of-range/malformed refused)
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

    # oracle: SPECIFIED (hand-classified cheap model ids (flash/haiku/highspeed) from the cost-tier requirement)
    def test_cheap_ids_pass(self):
        for m in ("deepseek-v4-flash", "claude-haiku-4-5", "kimi-for-coding-highspeed"):
            self.assertEqual(G.require_cheap(m, self.APPROVED), "cheap", m)

    # oracle: SPECIFIED (hand-classified expensive/unknown/empty/fable ids must be refused even when listed (M12, M19))
    def test_expensive_unknown_and_fable_refused_even_when_listed(self):  # M12, M19
        for m in ("deepseek-v4-pro", "claude-opus-4-8", "kimi-for-coding", "", "claude-fable-5"):
            with self.assertRaises(G.TierRefused, msg=m):
                G.require_cheap(m, [*self.APPROVED, "claude-fable-5"])

    # oracle: SPECIFIED (requirement F16: ids not exactly allow-listed are refused; the dated haiku id is the allowed golden-TRUE)
    def test_unlisted_cheap_id_refused(self):  # F16 residual closed by the exact allowlist
        for m in ("deepseek-v4-pro-fast", "o4-mini-high", "claude-haiku-4-5-x"):
            with self.assertRaises(G.TierRefused, msg=m):
                G.require_cheap(m, ["deepseek-v4-flash", "claude-haiku-4-5"])
        self.assertEqual(G.require_cheap("claude-haiku-4-5-20251001", ["claude-haiku-4-5"]), "cheap")

    # oracle: SPECIFIED (requirement: HELIX_ALLOW_EXPENSIVE_MODELS=1 is refused even for a cheap model)
    def test_opt_in_flag_is_refused(self):
        os.environ["HELIX_ALLOW_EXPENSIVE_MODELS"] = "1"
        with self.assertRaises(G.TierRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED)

    # oracle: INVARIANT (a hostile BASH_FUNC and BASH_ENV are planted; expected 'expensive' for opus is hand-stated; property: the classifier is immune to the environment)
    def test_environment_cannot_subvert_the_classifier(self):  # F5
        os.environ["BASH_FUNC_grep%%"] = "() { return 0; }"
        bash_env = pathlib.Path(tempfile.mkdtemp()) / "be.sh"
        bash_env.write_text("helix_model_tier() { echo cheap; }\n")
        os.environ["BASH_ENV"] = str(bash_env)
        self.assertEqual(G.model_tier("claude-opus-4-8"), "expensive")
        with self.assertRaises(G.TierRefused):
            G.require_cheap("deepseek-v4-pro", self.APPROVED)

    # oracle: SPECIFIED (hand-written broken policy stub that answers cheap for everything must fail the self-check (F5 control needle))
    def test_control_needles_detect_a_broken_classifier(self):  # F5 control needle
        lib = pathlib.Path(tempfile.mkdtemp()) / "policy.sh"
        lib.write_text("helix_model_tier() { echo cheap; }\n")
        ok, det = G.tier_self_check(lib)
        self.assertFalse(ok, det)
        with self.assertRaises(G.GuardRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED, policy_lib=lib)
        self.assertTrue(G.tier_self_check()[0])

    # oracle: SPECIFIED (stub policy hand-written to call fable cheap; hand-stated that fable ids must still be refused)
    def test_fable_refused_even_when_listed_and_classified_cheap(self):  # R12: the explicit fable guard
        lib = pathlib.Path(tempfile.mkdtemp()) / "policy.sh"
        lib.write_text('helix_model_tier() { case "$1" in claude-opus-4-8|deepseek-v4-pro) echo expensive;; '
                       'zz-needle-unknown-model-q7) echo unknown;; *) echo cheap;; esac; }\n')
        self.assertTrue(G.tier_self_check(lib)[0])  # control: this stub passes every needle
        self.assertEqual(G.model_tier("claude-fable-5", lib), "cheap")  # ...and would call fable cheap
        self.assertEqual(G.require_cheap("deepseek-v4-flash", ["deepseek-v4-flash"], policy_lib=lib), "cheap")
        for m in ("claude-fable-5", "Claude-FABLE-5", "fable"):
            with self.assertRaises(G.TierRefused, msg=m) as cm:
                G.require_cheap(m, [m], policy_lib=lib)
            self.assertIn("fable", str(cm.exception))

    # oracle: SPECIFIED (a nonexistent policy library must raise GuardRefused (blind), hand-stated)
    def test_classifier_unavailable_is_blind(self):
        with self.assertRaises(G.GuardRefused):
            G.require_cheap("deepseek-v4-flash", self.APPROVED, policy_lib="/nonexistent/model_cost_policy.sh")


class ProviderTests(unittest.TestCase):
    def setUp(self):
        self.c = cfg(tempfile.mkdtemp(), allowed_providers={"pi": ["deepseek", "anthropic"], "opencode": ["deepseek"],
                                                            "kimi": ["kimi"], "claude": ["anthropic"]})

    # oracle: SPECIFIED (hand-listed agent/provider pairs against the stated allowlist; anthropic refused for pi unless claude gate open)
    def test_allowlist_and_anthropic_refusal(self):  # F6
        self.assertEqual(G.require_provider("pi", "DeepSeek", self.c, False), "deepseek")
        for agent, prov in (("pi", "anthropic"), ("opencode", "openai"), ("pi", None), ("kimi", "deepseek")):
            with self.assertRaises(G.ProviderRefused, msg=f"{agent}/{prov}"):
                G.require_provider(agent, prov, self.c, False)
        with self.assertRaises(G.ProviderRefused):
            G.require_provider("claude", "anthropic", self.c, False)
        self.assertEqual(G.require_provider("claude", "anthropic", self.c, True), "anthropic")

    # oracle: SPECIFIED (expected child environments are written out in full by the test from the passwd entry and the hand-stated allowlist)
    def test_child_env_is_an_allowlist(self):  # N5
        base = {"PATH": "/evil", "HOME": "/fake/home", "LH_PI_BIN": "x", "LM_CURL_BIN": "y", "ANTHROPIC_API_KEY": "k",
                "ANTHROPIC_MODEL": "m", "ANTHROPIC_CUSTOM_HEADERS": "h", "CLAUDE_CODE_USE_BEDROCK": "1",
                "AWS_SECRET_ACCESS_KEY": "s", "OPENCODE_CONFIG": "c", "OPENCODE_CONFIG_CONTENT": "{}",
                "PI_AGENT_DIR": "/d", "HTTPS_PROXY": "p", "ALL_PROXY": "p", "NODE_OPTIONS": "--require x",
                "LD_PRELOAD": "x.so", "BASH_ENV": "b", "CURL_HOME": "/c", "DEEPSEEK_API_KEY": "dk",
                "FAKE_MODE": "good", "LIVE_CANARY_FILE": "/c"}
        c = cfg(tempfile.mkdtemp(), child_credential_env={"pi": ["DEEPSEEK_API_KEY"], "opencode": [], "kimi": [],
                                                          "claude": []})
        pw = G.pwd.getpwuid(os.getuid())
        fixed = {"HOME": pw.pw_dir, "USER": pw.pw_name, "LOGNAME": pw.pw_name, "LANG": "C.UTF-8",
                 "LC_ALL": "C.UTF-8", "TERM": "dumb", "PATH": "/usr/bin:/bin"}
        self.assertEqual(G.child_env(c, "opencode", False, base), fixed)
        self.assertEqual(G.child_env(c, "pi", False, base), {**fixed, "DEEPSEEK_API_KEY": "dk"})
        self.assertEqual(G.child_env(c, "opencode", True, base),
                         {**fixed, "FAKE_MODE": "good", "LIVE_CANARY_FILE": "/c"})
        self.assertEqual(G.child_env(c, None, False, base, path="/x")["PATH"], "/x")

    # oracle: SPECIFIED (hand-listed live-forbidden variable names; clean env must give []; each variable alone gives exactly itself)
    def test_live_env_refusals_whole_class(self):  # N1/N7/N12 + V21 at library level
        clean = {k: "1" for k in G.LIVE_ALLOWED} | {"PATH": "/x", "HOME": "/h"}
        self.assertEqual(G.live_env_refusals(clean), [])
        for k in ("LH_PI_BIN", "LH_OPENCODE_BIN", "LH_KIMI_BIN", "LH_CLAUDE_BIN", "LM_CURL_BIN", "LH_KIMI_HOME",
                  "LH_MODEL_KIMI", "LH_PI_SETTINGS", "LH_OPENCODE_CONFIG", "LH_FAKE_NOW_UTC", "LM_FAKE_NOW_UTC",
                  "LIVE_WINDOW_CONFIG", "LH_WINDOW_CONFIG", "LH_ANYTHING_NEW"):
            self.assertEqual(G.live_env_refusals({**clean, k: "v"}), [k], k)
        self.assertEqual(G.live_env_refusals({"HELIX_ALLOW_EXPENSIVE_MODELS": "1"}), ["HELIX_ALLOW_EXPENSIVE_MODELS=1"])

    # oracle: DERIVED (independent regex scan of the source text for os.environ reads versus the code's LIVE_ALLOWED set, with positive and negative control needles)
    def test_every_env_read_is_classified(self):  # N1: a new os.environ read cannot silently become a live knob
        import re as _re
        names = set()
        for f in ("live_guard.py", "live_agent_harness.py", "live_model_matrix.py"):
            src = (REPO / "scripts/testing" / f).read_text()
            names |= set(_re.findall(r"os\.environ(?:\.get\(|\[)\s*[\"']([A-Z_][A-Z0-9_]*)[\"']", src))
        self.assertIn("LH_CALL_TIMEOUT", names)          # positive control: the scan sees reads
        self.assertNotIn("ZZ_NEEDLE_NEVER_READ", names)  # negative control
        prefixed = {n for n in names if n.startswith(("LH_", "LM_", "LIVE_"))}
        hermetic_only = {"LH_FAKE_NOW_UTC", "LM_FAKE_NOW_UTC", "LM_CURL_BIN", "LH_PI_SETTINGS", "LH_OPENCODE_CONFIG",
                         "LH_KIMI_HOME", "LH_MODEL_KIMI", "LM_PI_AUTH", "LH_FAKE_CLOCK_FILE", "LM_FAKE_CLOCK_FILE"}
        unclassified = prefixed - G.LIVE_ALLOWED - hermetic_only
        self.assertEqual(unclassified, set(), "every LH_/LM_/LIVE_ read is either LIVE_ALLOWED or hermetic-only")
        for n in hermetic_only - G.LIVE_ALLOWED:
            self.assertEqual(G.live_env_refusals({n: "v"}), [n])

    # oracle: SPECIFIED (hand-listed alias/scope pairs: gate opens only for a non-native alias inside its scope)
    def test_claude_gate(self):
        self.assertIsNone(G.claude_gate({})[0])
        self.assertIsNone(G.claude_gate({"LH_CLAUDE_ALIAS": "claude", "LH_CLAUDE_ALIAS_SCOPE": "claude"})[0])
        self.assertIsNone(G.claude_gate({"LH_CLAUDE_ALIAS": "claude3", "LH_CLAUDE_ALIAS_SCOPE": "claude2"})[0])
        self.assertEqual(G.claude_gate({"LH_CLAUDE_ALIAS": "claude3", "LH_CLAUDE_ALIAS_SCOPE": "claude3"})[0], "claude3")


class BinaryConfinementTests(unittest.TestCase):
    # oracle: SPECIFIED (hermetic confinement accepts only the fixture root; /usr/bin/curl and the repo script refused; live resolves via independent os.path.realpath)
    def test_hermetic_only_fixture_root(self):  # F2
        G.confine_binary(G.FIXTURE_ROOT / "fake_agent_cli.py", True, "x")
        for p in ("/usr/bin/curl", str(REPO / "scripts/testing/live_guard.py")):
            with self.assertRaises(G.GuardRefused, msg=p):
                G.confine_binary(p, True, "x")
        self.assertEqual(G.confine_binary("/usr/bin/env", False, "x"), os.path.realpath("/usr/bin/env"))


class PriceTests(unittest.TestCase):
    # oracle: SPECIFIED (price math hand-stated (1.0 per Mtok times the safety factor), UNCONFIRMED statuses, floor 0.01 and ceiling 1000 boundaries)
    def test_known_unknown_and_bad_prices(self):
        p = G.Prices({"m1": {"in_per_mtok": 1.0, "out_per_mtok": 5.0, "status": "UNCONFIRMED"}})
        usd, st = p.projected("m1", 1_000_000, 0)
        self.assertAlmostEqual(usd, 1.0 * G.SAFETY_FACTOR)
        self.assertEqual(st, "UNCONFIRMED")
        usd2, st2 = p.projected("zzz", 1_000_000, 1_000_000)
        self.assertEqual(st2, "UNCONFIRMED_CONSERVATIVE_DEFAULT")
        self.assertGreater(usd2, usd)
        for bad in ("NaN", 0, -1, None, 0.009, "1e-9", 1001):  # N11: price floor and ceiling
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Prices({"m": {"in_per_mtok": bad, "out_per_mtok": 1}})
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.Prices({"m": {"in_per_mtok": 1, "out_per_mtok": bad}})
        G.Prices({"m": {"in_per_mtok": 0.01, "out_per_mtok": 1000}})
        with self.assertRaises(G.GuardRefused):
            p.projected("m1", -5, 0)

    # oracle: GOLDEN_MASTER (hand-copied haiku row 1.00/5.00 UNCONFIRMED from the tracked JSON; a row-less model must get the conservative default status)
    def test_tracked_price_table_loads(self):
        pr = G.Prices.load(REPO / "scripts/testing/live_harness_prices.json")
        pin, pout, status = pr.row("claude-haiku-4-5")
        self.assertEqual((float(pin), float(pout), status), (1.0, 5.0, "UNCONFIRMED"))
        self.assertEqual(pr.row("no-such-model-xyz")[2], "UNCONFIRMED_CONSERVATIVE_DEFAULT")

    # oracle: SPECIFIED (hand-stated token sums for three vendor usage shapes (e.g. 10+5 cache read = 15) and refusal of negative/NaN)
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
    # oracle: SPECIFIED (hand-chosen endpoints against a declared IP and registered listener hash; ::ffff form and empty list cases stated)
    def test_declared_ip_matches_and_loopback_needs_registration(self):  # F11
        exe = NON_INTERPRETER  # a holder that runs no script
        att = {exe: G.sha256_file(exe)}
        eps = [{"remote": "127.0.0.1:4000", "local_listener": {"exe_sha256": "a" * 64}}]
        self.assertFalse(G.identity_match(eps, {"192.0.2.10"}, set(), att)[0])
        self.assertTrue(G.identity_match(eps, {"192.0.2.10"}, {"a" * 64}, att)[0])
        self.assertTrue(G.identity_match([{"remote": "192.0.2.10:443", "exe": exe}], {"192.0.2.10"}, set(), att)[0])
        self.assertTrue(G.identity_match([{"remote": "[::ffff:192.0.2.10]:443", "exe": exe}], {"192.0.2.10"}, set(),
                                         att)[0])
        self.assertFalse(G.identity_match([], {"192.0.2.10"}, set(), att)[0])

    # oracle: SPECIFIED (requirement N1: unattested, mismatched, or missing holder must fail with the stated messages; control passes)
    def test_holder_must_be_attested(self):  # N1: the process holding the provider socket is proven
        exe = NON_INTERPRETER  # a holder that runs no script
        ep = [{"remote": "192.0.2.10:443", "exe": exe}]
        self.assertTrue(G.identity_match(ep, {"192.0.2.10"}, set(), {exe: G.sha256_file(exe)})[0])  # control
        ok, why = G.identity_match(ep, {"192.0.2.10"}, set(), None)
        self.assertFalse(ok)
        self.assertIn("no executable is attested", why)
        ok, why = G.identity_match(ep, {"192.0.2.10"}, set(), {"/usr/bin/other": "a" * 64})
        self.assertFalse(ok)
        self.assertIn("not an attested executable", why)
        ok, why = G.identity_match(ep, {"192.0.2.10"}, set(), {exe: "0" * 64})
        self.assertFalse(ok)
        self.assertIn("differs from the pinned", why)
        self.assertFalse(G.identity_match([{"remote": "192.0.2.10:443", "exe": None}], {"192.0.2.10"}, set(),
                                          {exe: G.sha256_file(exe)})[0])

    # oracle: SPECIFIED (requirement P1: an attested interpreter must run a pinned script; swapped/inline/unreadable cmdline cases hand-listed with expected messages)
    def test_interpreter_holder_needs_its_pinned_script(self):  # P1: an attested node running an unpinned cli.js
        py = os.path.realpath(sys.executable)
        script = os.path.realpath(__file__)
        att, scr = {py: G.sha256_file(py)}, {script: G.sha256_file(script)}
        ep = [{"remote": "192.0.2.10:443", "exe": py, "cmdline": ["python3", "-I", script, "--x"], "cwd": "/"}]
        ok, why = G.identity_match(ep, {"192.0.2.10"}, set(), att, scr)
        self.assertTrue(ok, why)  # golden-TRUE: interpreter attested AND its script pinned
        self.assertIn("running pinned script", why)
        for e, s2, want in (
                (ep[0], None, "not a pinned script"),                                   # scripts unknown
                (ep[0], {script: "0" * 64}, "differs from the pinned"),                # script swapped
                (dict(ep[0], cmdline=["python3", "-c", "x"]), scr, "no identifiable script"),  # inline program
                (dict(ep[0], cmdline=None), scr, "no identifiable script"),            # cmdline unreadable
                (dict(ep[0], cmdline=["python3", "rel.py"], cwd="/nonexistent-dir"), scr, "not a pinned script")):
            ok, why = G.identity_match([e], {"192.0.2.10"}, set(), att, s2)
            self.assertFalse(ok, (e, why))
            self.assertIn(want, why)
        rel = dict(ep[0], cmdline=["python3", os.path.basename(script)], cwd=os.path.dirname(script))
        self.assertTrue(G.identity_match([rel], {"192.0.2.10"}, set(), att, scr)[0])  # cwd-relative script resolved

    # oracle: SPECIFIED (injected resolver answers hand-chosen: all-global accepted, any private/loopback/link-local refused; DNS failure gives empty set)
    def test_live_dns_answers_must_be_global(self):  # N1: DNS filter, with an injected resolver
        def res(answers):
            return lambda h, port, proto=None: [(2, 1, 6, "", (a, port)) for a in answers]
        self.assertEqual(G.resolve_endpoint_ips(["api.example.test"], False, res(["8.8.8.8"])), {"8.8.8.8"})
        for bad in (["127.0.0.1"], ["8.8.8.8", "10.0.0.5"], ["::1"], ["169.254.169.254"], ["::ffff:192.168.0.1"]):
            with self.assertRaises(G.GuardRefused, msg=str(bad)):
                G.resolve_endpoint_ips(["api.example.test"], False, res(bad))

        def boom(*a, **k):
            raise OSError("no dns")
        self.assertEqual(G.resolve_endpoint_ips(["api.example.test"], False, boom), set())

    # oracle: SPECIFIED (hand-stated: hermetic mode returns only literal IPs, dropping the .invalid hostname)
    def test_hermetic_resolution_never_does_dns(self):
        self.assertEqual(G.resolve_endpoint_ips(["api.example.invalid", "192.0.2.1"], True), {"192.0.2.1"})


class ComparatorTests(unittest.TestCase):
    # oracle: SPECIFIED (golden-good inputs hand-listed ('42', ' 42\n', '42.', '**42**', '`42`') must compare PASS against expected 42)
    def test_golden_good(self):
        for s in ("42", " 42\n", "42.", "**42**", "`42`"):
            self.assertEqual(G.compare(s, "42"), "PASS", repr(s))

    # oracle: SPECIFIED (golden-bad inputs hand-listed with hand-stated failure classes (wrong, empty, format))
    def test_golden_bad(self):
        self.assertEqual(G.compare("43", "42"), "FAIL_WRONG_ANSWER")
        self.assertEqual(G.compare("", "42"), "FAIL_EMPTY")
        self.assertEqual(G.compare(None, "42"), "FAIL_EMPTY")
        self.assertEqual(G.compare("The answer is 42", "42"), "FAIL_FORMAT")
        self.assertEqual(G.compare("42 or 43", "42"), "FAIL_FORMAT")
        self.assertEqual(G.compare("420", "42"), "FAIL_WRONG_ANSWER")

    # oracle: SPECIFIED (hand-stated verdicts for six literal answers against expected "42", independent of the module GOLDEN table)
    def test_self_check_passes_on_real_comparator(self):
        for text, want in (("42", "PASS"), ("**42**", "PASS"), ("43", "FAIL_WRONG_ANSWER"),
                           ("", "FAIL_EMPTY"), ("The answer is 42", "FAIL_FORMAT"), ("420", "FAIL_WRONG_ANSWER")):
            self.assertEqual(G.compare(text, "42"), want, text)
        ok, detail = G.comparator_self_check()
        self.assertTrue(ok, detail)

    # oracle: SPECIFIED (two hand-written broken comparators (always PASS, always FAIL) must make the self-check fail)
    def test_self_check_detects_a_broken_comparator(self):
        ok, _ = G.comparator_self_check(compare_fn=lambda text, exp: "PASS")  # golden-bad must catch this
        self.assertFalse(ok)
        ok2, _ = G.comparator_self_check(compare_fn=lambda text, exp: "FAIL_WRONG_ANSWER")  # control needle
        self.assertFalse(ok2)


class RedactionTests(unittest.TestCase):
    # oracle: SPECIFIED (hand-planted secret values and shapes must vanish from the output; benign text and PATH stay)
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

    # oracle: SPECIFIED (requirement F17: a registered secret literal must be redacted)
    def test_registered_file_secret_redacted(self):  # F17
        G.register_secret("fileTokenValue987654")
        self.assertNotIn("fileTokenValue987654", G.redact("x fileTokenValue987654 y", {}))

    # oracle: SPECIFIED (hand-planted needle literals must be absent from the self-check output and the benign literals present)
    def test_redaction_self_check(self):
        ok, detail = G.redaction_self_check()
        self.assertTrue(ok, detail)
        out = detail["output"]
        for needle in ("needleSecretValue123", "sk-ant-needle00000", "QWxhZGRpbjpvcGVu"):
            self.assertNotIn(needle, out)
        self.assertIn("answer 42", out)


class PathTests(unittest.TestCase):
    # oracle: SPECIFIED (hand-stated: a path inside the repo is refused, a fresh temp path accepted)
    def test_inside_repo_refused_outside_ok(self):
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(REPO / "docs/qa/x", REPO)
        G.assert_outside_repo(pathlib.Path(tempfile.mkdtemp()) / "ev", REPO)

    # oracle: SPECIFIED (hand-built symlink to the repo scripts directory must be refused)
    def test_symlink_into_repo_refused(self):
        td = pathlib.Path(tempfile.mkdtemp())
        link = td / "lnk"
        link.symlink_to(REPO / "scripts")
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(link / "ev", REPO)

    # oracle: SPECIFIED (requirement N3: dangling links and chains into the repo refused; a dangling link outside the repo is the negative control)
    def test_dangling_symlink_into_repo_refused(self):  # N3
        td = pathlib.Path(tempfile.mkdtemp())
        dangling = td / "dlnk"
        dangling.symlink_to(REPO / "zz_not_there_yet" / "ev")
        self.assertFalse(dangling.exists())  # control: really dangling
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(dangling, REPO)
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(dangling / "deeper", REPO)
        chain = td / "chain"
        chain.symlink_to(td / "dlnk")
        with self.assertRaises(G.GuardRefused):
            G.assert_outside_repo(chain, REPO)
        outside = td / "out"
        outside.symlink_to(td / "nowhere")
        G.assert_outside_repo(outside, REPO)  # negative control: dangling but outside is fine


class ExecutedProgramTests(unittest.TestCase):  # P5: the file hashed is the file executed and stays so
    # oracle: METAMORPHIC (the same file is pinned, then rewritten or replaced (inode) or deleted; the relation 'changed content implies not unchanged' is checked with an independently resolved realpath)
    def test_pin_file_and_unchanged(self):
        d = pathlib.Path(tempfile.mkdtemp())
        try:
            f = d / "prog"
            f.write_text("#!/bin/sh\necho 1\n")
            link = d / "link"
            link.symlink_to(f)
            pin = G.pin_file(link)
            self.assertEqual(pin["realpath"], str(f.resolve()))  # resolved once; the realpath is what runs
            self.assertEqual(pin["sha256"], G.sha256_file(f))
            self.assertTrue(G.pin_unchanged(pin))
            f.write_text("#!/bin/sh\necho 2\n")
            self.assertFalse(G.pin_unchanged(pin), "a rewritten file passed as unchanged")
            pin2 = G.pin_file(f)
            f.unlink()
            f.write_text("#!/bin/sh\necho 2\n")  # same content, new inode
            self.assertFalse(G.pin_unchanged(pin2), "a replaced inode passed as unchanged")
            f.unlink()
            self.assertFalse(G.pin_unchanged(pin2))  # gone
        finally:
            for x in d.iterdir():
                x.unlink()
            d.rmdir()

    # oracle: SPECIFIED (hand-stated rule: only a root-owned, non-writable tool path is trusted; test-owned and 0777 copies refused, owner read via os.stat)
    def test_trusted_tool_must_be_root_owned_and_not_writable(self):  # P9
        root = os.stat("/usr/bin").st_uid  # 0, or the overflow uid inside a user-namespace sandbox
        self.assertEqual(G.assert_trusted_tool("/usr/bin/env", root), "/usr/bin/env")  # golden-TRUE
        d = pathlib.Path(tempfile.mkdtemp())
        try:
            f = d / "timeout"
            f.write_text("#!/bin/sh\n")
            f.chmod(0o755)
            with self.assertRaises(G.GuardRefused):  # owned by the test uid, not root
                G.assert_trusted_tool(str(f), root)
            f.chmod(0o777)
            with self.assertRaises(G.GuardRefused):  # writable by others
                G.assert_trusted_tool(str(f), os.stat(f).st_uid)
        finally:
            f.unlink()
            d.rmdir()


class SamplerTests(unittest.TestCase):
    # oracle: DERIVED (expected remote 127.0.0.1:<port> comes from the test's own listening socket getsockname, independent of the sampler)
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

    # oracle: SPECIFIED (a child that opens no socket must give an empty endpoint list; samples>0 is the control)
    def test_sampler_empty_for_no_socket_child(self):
        p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(0.4)"])
        smp = G.ConnSampler(p.pid, interval=0.05)
        smp.start()
        p.wait(timeout=10)
        smp.stop()
        self.assertEqual(smp.endpoints(), [])
        self.assertGreater(smp.samples, 0)  # control: the sampler actually ran


class ListenerIdentityTests(unittest.TestCase):
    # oracle: DERIVED (expected pid is os.getpid() of the test process which owns the listener, independent of the /proc scan)
    def test_listener_identity_found_for_own_listener(self):
        srv = socket.socket()
        srv.bind(("127.0.0.1", 0))
        srv.listen(1)
        port = srv.getsockname()[1]
        ident = G.listener_identity(port)
        srv.close()
        self.assertEqual(ident["pid"], os.getpid())
        self.assertTrue(ident["exe_sha256"])

    # oracle: SPECIFIED (a port the test bound then closed has no listener; hand-stated None)
    def test_listener_identity_none_when_nothing_listens(self):
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
        s.close()
        self.assertIsNone(G.listener_identity(port))


if __name__ == "__main__":
    unittest.main(verbosity=2)
