#!/usr/bin/env python3
"""Hermetic tests for the guarded scripts/testing/live_model_matrix.py.

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). `curl` is the fixture tests/testing/fixtures/fake_curl.py
(LM_CURL_BIN, confined to the fixture root); it never touches the network. The auth file is a temp fixture holding
fake values. Every run uses a PATH jail whose `curl`, `claude*`, `pi`, `opencode`, `kimi` are canaries: a code path
that reaches a real binary by name is recorded and fails the test (F14). Nothing here proves any real model or
provider is available.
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
import typing
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "fixtures"))
import live_testkit as K  # noqa: E402

LM = K.REPO / "scripts/testing/live_model_matrix.py"
TOKEN = "fakeKimiAccessValue123456"


class LMCase(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="lm_"))
        self.jail = K.PathJail(self.td)
        self.marker = self.td / "sent.jsonl"
        self.auth = self.td / "auth.json"
        self.auth.write_text(json.dumps({"anthropic": {"x": 1}, "kimi-coding": {"access": TOKEN}}))
        self.cfg = K.window_config(self.td)
        self.ev = self.td / "evidence"
        self.lis = K.Listener()

    def tearDown(self):
        self.lis.close()
        calls = self.jail.calls()
        shutil.rmtree(self.td, ignore_errors=True)
        self.assertEqual(calls, "", "a REAL binary name was executed (PATH canary hit)")

    def env(self, **kw):
        e = K.base_env(self.jail.env())
        e.update({"LM_HERMETIC_TEST": "1", "LIVE_WINDOW_CONFIG": str(self.cfg), "LM_CURL_BIN": str(K.FAKE_CURL),
                  "LM_PI_AUTH": str(self.auth), "FAKE_MARKER": str(self.marker), "FAKE_PORT": str(self.lis.port),
                  "LM_PROXY_URL": f"http://127.0.0.1:{self.lis.port}/anthropic/v1/messages",
                  "LM_FAKE_NOW_UTC": K.IN_WINDOW, "LM_N_ITER": "3", "LM_TIMEOUT": "20",
                  # P10: deterministic fake clock moved only by the fixture's FAKE_ADVANCE_S
                  "LM_FAKE_CLOCK_FILE": str(self.td / "fake_clock"), "FAKE_CLOCK_FILE": str(self.td / "fake_clock")})
        e.update(kw)
        return {k: v for k, v in e.items() if v is not None}

    def run_lm(self, **kw):
        return subprocess.run([sys.executable, str(LM)], capture_output=True, text=True, env=self.env(**kw),
                              timeout=180, check=False)

    def sent(self):
        return [json.loads(x) for x in self.marker.read_text().splitlines()] if self.marker.exists() else []

    def models_sent(self):
        return [s["model"] for s in self.sent()]

    def doc(self):
        return json.loads(max(self.ev.rglob("matrix.json")).read_text())

    def rows(self, kind):
        p = self.ev / "spend.jsonl"
        return [r for r in (json.loads(x) for x in p.read_text().splitlines())
                if r.get("kind") == kind] if p.exists() else []


class DefaultsTests(LMCase):
    # oracle: SPECIFIED (hand-stated defaults: exactly one kimi highspeed call, N=1 PROVISIONAL, claude BLOCKED_BY_DESIGN, listed expensive kimi ids REFUSED_TIER; calls counted by the fake curl marker)
    def test_defaults_send_one_kimi_call_and_no_claude(self):  # F7; N10: N=1 is never PASS
        r = self.run_lm(LM_PROXY_KEY="proxyKeyValue_abcdef")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.models_sent(), ["kimi-for-coding-highspeed"])
        d = self.doc()
        rec = d["records"][0]
        self.assertEqual((rec["verdict"], rec["planned_n"], rec["n"]), ("PROVISIONAL", 1, 1))
        self.assertTrue(rec["identity_ok"])
        claude = [x for x in d["refused"] if x["provider"] == "claude"]
        self.assertEqual(claude[0]["verdict"], "BLOCKED_BY_DESIGN")
        tiers = {x["model"] for x in d["refused"] if x.get("verdict") == "REFUSED_TIER"}
        self.assertTrue({"kimi-for-coding", "k3", "k3-256k"} <= tiers)

    # oracle: INVARIANT (the token is a literal planted by the test; argv and all evidence files (observed by the fake curl and the filesystem) must never contain it; Bearer line only in the stdin config)
    def test_secrets_never_in_argv_or_evidence(self):  # F8, F17
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)  # Kimi N=1 -> PROVISIONAL (N10)
        s = self.sent()[0]
        self.assertNotIn(TOKEN, json.dumps(s["argv"]))
        self.assertIn(f"Bearer {TOKEN}", s["config"])
        self.assertEqual(s["argv"][s["argv"].index("-K") + 1], "-")
        text = "\n".join(p.read_text() for p in self.ev.rglob("*") if p.is_file())
        self.assertNotIn(TOKEN, text + r.stdout + r.stderr)

    # oracle: SPECIFIED (requirement: absent token means no request; hand-stated exit 3 and empty sent list)
    def test_kimi_token_absent_is_skip_without_request(self):
        self.auth.write_text(json.dumps({"anthropic": {"x": 1}}))
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.sent(), [])


class NumericTests(LMCase):
    # oracle: SPECIFIED (hand-listed iteration (1..3) and timeout (<=120) violations must exit 3 with nothing sent)
    def test_bad_iteration_count_and_timeout_refused(self):  # F1, F12
        for kw in ({"LM_N_ITER": "4"}, {"LM_N_ITER": "0"}, {"LM_N_ITER": "nan"}, {"LM_N_ITER": "40"},
                   {"LM_TIMEOUT": "-1"}, {"LM_TIMEOUT": "nan"}, {"LM_TIMEOUT": "121"}):
            r = self.run_lm(**kw)
            self.assertEqual(r.returncode, 3, f"{kw}: {r.stderr}")
            self.assertEqual(self.sent(), [], kw)


class ClaudeTests(LMCase):
    GATE: typing.ClassVar[dict] = {"LH_CLAUDE_ALIAS": "claude3", "LH_CLAUDE_ALIAS_SCOPE": "claude3", "LM_PROXY_KEY": "proxyKeyValue_abcdef"}

    # oracle: SPECIFIED (requirement M16: a free port with no listener is BLIND (exit 2), claude never probed)
    def test_proxy_not_listening_is_blind_and_not_probed(self):  # M16
        r = self.run_lm(LM_PROXY_URL=f"http://127.0.0.1:{K.free_port()}/anthropic/v1/messages", **self.GATE)
        self.assertEqual(r.returncode, 2, r.stderr + r.stdout)
        self.assertNotIn("claude-haiku-4-5", self.models_sent())
        self.assertIn("BLIND", [x["verdict"] for x in self.doc()["refused"] if x["provider"] == "claude"])

    # oracle: SPECIFIED (hand-stated: open gate without a proxy key sends no claude request)
    def test_gate_open_without_proxy_key_skips(self):
        kw = dict(self.GATE, LM_PROXY_KEY=None)
        self.run_lm(**kw)
        self.assertNotIn("claude-haiku-4-5", self.models_sent())

    # oracle: SPECIFIED (hand-stated: 3 haiku calls only, unregistered loopback proxy yields PROVISIONAL with identity not ok; key absent from argv)
    def test_gate_open_probes_only_approved_claude_and_unregistered_proxy_is_provisional(self):
        self.cfg = K.window_config(self.td, provider_endpoints={"anthropic": ["127.0.0.2"]})
        r = self.run_lm(**self.GATE)
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        sent = self.models_sent()
        self.assertEqual(sent.count("claude-haiku-4-5"), 3)
        self.assertEqual(set(sent), {"claude-haiku-4-5", "kimi-for-coding-highspeed"})
        self.assertNotIn("proxyKeyValue_abcdef", json.dumps([s["argv"] for s in self.sent()]))
        rec = next(x for x in self.doc()["records"] if x["provider"] == "claude")
        self.assertEqual(rec["verdict"], "PROVISIONAL")  # loopback proxy, exe not in registered_proxies
        self.assertFalse(rec["identity_ok"])


class GuardTests(LMCase):
    # oracle: SPECIFIED (requirement P2: usage of 2e9 tokens above the stated 1e9 ceiling must FAIL with the settle basis usage_unparseable_projection_charged, no Traceback)
    def test_unpriceable_usage_is_fail_with_matrix_json_not_a_traceback(self):  # P2: usage above the 1e9 ceiling
        self.cfg = K.window_config(self.td, agent_max_calls={"kimi": 1})
        r = self.run_lm(FAKE_IN_TOK_COUNT="2000000000", LM_N_ITER="1")
        self.assertNotIn("Traceback", r.stderr)
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        doc = self.doc()
        self.assertTrue(doc["records"], doc)
        for rec in doc["records"]:
            self.assertEqual(rec["verdict"], "FAIL", rec)
            it = rec["iterations"][0]
            self.assertIn("in_tokens", it["cost_error"])
            self.assertTrue(it["settled"])
            self.assertEqual(it["settle_basis"], "usage_unparseable_projection_charged")

    # oracle: SPECIFIED (timings hand-computed in the comment (17 s left, 15 s reserve, 3 s advance): exactly 1 probe sent, verdict REFUSED n=1 planned 3)
    def test_window_rechecked_before_every_probe(self):  # M08: the fake clock runs
        self.cfg = K.window_config(self.td, agent_max_calls={"kimi": 3})
        # 17 s remain; each probe reserves LM_TIMEOUT + 10 = 15 s and moves the fake clock 3 s: 14 s < 15 after one
        r = self.run_lm(FAKE_ADVANCE_S="3", LM_TIMEOUT="5", LM_FAKE_NOW_UTC="2026-12-08T23:49:43Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(len(self.sent()), 1)
        rec = self.doc()["records"][0]
        self.assertEqual((rec["verdict"], rec["n"], rec["planned_n"]), ("REFUSED", 1, 3))

    # oracle: SPECIFIED (hand-chosen 23:55 is after the stated window end; exit 3, nothing sent)
    def test_outside_window_sends_nothing(self):
        r = self.run_lm(LM_FAKE_NOW_UTC="2026-12-08T23:55:00Z")
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.sent(), [])

    # oracle: SPECIFIED (requirement M09: responder reports deepseek-v4-pro; hand-stated FAIL_COST_TIER and stop after 1 send)
    def test_responder_expensive_model_fails_and_stops(self):  # M09
        self.cfg = K.window_config(self.td, agent_max_calls={"kimi": 3})
        r = self.run_lm(FAKE_REPORT_MODEL="deepseek-v4-pro")
        self.assertEqual(r.returncode, 1, r.stderr + r.stdout)
        self.assertEqual(len(self.sent()), 1)
        self.assertEqual(self.doc()["records"][0]["verdict"], "FAIL_COST_TIER")

    # oracle: SPECIFIED (hand-set 0.0001 cap: nothing sent, exit 3, no FAIL-FLAKY label)
    def test_spend_cap_stops_requests_and_is_labelled_refused(self):  # F13
        self.cfg = K.window_config(self.td, cap_usd=0.0001, agent_caps_usd={"pi": 0.0001, "opencode": 0.0001,
                                                                            "kimi": 0.0001, "claude": 0.0001})
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.sent(), [])
        self.assertNotIn("FAIL-FLAKY", r.stdout)

    # oracle: SPECIFIED (requirement F9: kimi one call per window shared across runs; second run sends nothing, exactly one reserve row)
    def test_shared_window_ledger_single_kimi_call(self):  # F9
        self.assertEqual(self.run_lm().returncode, 3)  # PROVISIONAL (N=1)
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(len(self.sent()), 1)
        self.assertEqual(len(self.rows("reserve")), 1)

    # oracle: SPECIFIED (requirement F11: undeclared loopback endpoint yields PROVISIONAL, exit 3)
    def test_loopback_not_declared_is_provisional(self):  # F11
        self.cfg = K.window_config(self.td, provider_endpoints={"kimi": ["127.0.0.2"]})
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.doc()["records"][0]["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (requirement F4: absent usage charges the projection; basis usage_missing_projection_charged)
    def test_usage_absent_charges_projection(self):  # F4
        r = self.run_lm(FAKE_NO_USAGE="1")
        self.assertIn(r.returncode, (0, 3), r.stderr + r.stdout)
        st, rv = self.rows("settle")[0], self.rows("reserve")[0]
        self.assertEqual(st["charged_usd"], rv["projected_usd"])
        self.assertEqual(st["basis"], "usage_missing_projection_charged")

    # oracle: SPECIFIED (hand-listed live-mode forbidden configurations must each exit 3 with nothing sent)
    def test_live_mode_refusals(self):
        for kw in ({"LM_HERMETIC_TEST": None},  # fake clock outside hermetic
                   {"LM_HERMETIC_TEST": None, "LM_FAKE_NOW_UTC": None},  # LIVE_WINDOW_CONFIG / LM_CURL_BIN live
                   {"HELIX_ALLOW_EXPENSIVE_MODELS": "1"}):
            r = self.run_lm(**kw)
            self.assertEqual(r.returncode, 3, f"{kw}: {r.stderr}")
            self.assertEqual(self.sent(), [], kw)

    # oracle: SPECIFIED (requirement F2: a curl copy outside the fixture root, or unset curl/auth variables, must exit 3 with nothing sent)
    def test_hermetic_curl_outside_fixtures_refused(self):  # F2
        other = self.td / "curl_copy.py"
        shutil.copy(K.FAKE_CURL, other)
        other.chmod(0o755)
        for kw in ({"LM_CURL_BIN": str(other)}, {"LM_CURL_BIN": None}, {"LM_PI_AUTH": None}):
            r = self.run_lm(**kw)
            self.assertEqual(r.returncode, 3, f"{kw}: {r.stderr}")
            self.assertEqual(self.sent(), [], kw)


class Round3Tests(LMCase):
    # oracle: SPECIFIED (requirement N10 golden-good: three identical iterations with identity give PASS n=3, exit 0)
    def test_three_identical_iterations_pass(self):  # N10 golden-good: N=3 with identity is PASS
        self.cfg = K.window_config(self.td, agent_max_calls={"kimi": 3})
        r = self.run_lm()
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        rec = self.doc()["records"][0]
        self.assertEqual((rec["verdict"], rec["n"]), ("PASS", 3))

    # oracle: SPECIFIED (requirement N10: PASS needs N>=3; two iterations give PROVISIONAL, exit 3)
    def test_two_iterations_are_provisional(self):  # N10: PASS needs N >= 3
        self.cfg = K.window_config(self.td, agent_max_calls={"kimi": 2})
        r = self.run_lm()
        self.assertEqual(r.returncode, 3, r.stderr + r.stdout)
        self.assertEqual(self.doc()["records"][0]["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (requirement N9: curl -q must be argv[0]; the argv is recorded by the fake curl itself)
    def test_curl_q_is_the_first_argument(self):  # N9
        self.run_lm()
        self.assertEqual(self.sent()[0]["argv"][0], "-q")

    # oracle: INVARIANT (the fake curl records its own env names; property: no secret/redirect names reach it, PATH present as positive control)
    def test_curl_child_env_is_an_allowlist(self):  # N5
        self.run_lm(ANTHROPIC_API_KEY="must-not-pass", OPENROUTER_API_KEY="must-not-pass2", LD_PRELOAD="",
                    CURL_HOME=str(self.td), LH_CALL_TIMEOUT="20")
        names = set(self.sent()[0]["env_names"])
        for bad in ("ANTHROPIC_API_KEY", "OPENROUTER_API_KEY", "LD_PRELOAD", "CURL_HOME", "LH_CALL_TIMEOUT",
                    "LM_PROXY_URL", "LIVE_WINDOW_CONFIG"):
            self.assertNotIn(bad, names)
        self.assertIn("PATH", names)  # positive control: the allowlist is not empty

    # oracle: SPECIFIED (hand-listed live override variables each exit 3 naming the variable with nothing sent)
    def test_live_mode_refuses_curl_override_before_anything(self):  # V21 / N1
        for k, v in (("LM_CURL_BIN", str(K.FAKE_CURL)), ("LIVE_WINDOW_CONFIG", str(self.cfg)),
                     ("LM_FAKE_NOW_UTC", K.IN_WINDOW)):
            env = {"LM_HERMETIC_TEST": None, "LM_CURL_BIN": None, "LIVE_WINDOW_CONFIG": None, "LM_FAKE_NOW_UTC": None,
                   "LM_PI_AUTH": None}
            env[k] = v
            r = self.run_lm(**env)
            self.assertEqual(r.returncode, 3, f"{k}: {r.stderr}")
            self.assertIn(k, r.stderr)
            self.assertEqual(self.sent(), [], k)

    # oracle: SPECIFIED (hand-stated rule: no group/other permission bits on evidence files and directories (os stat))
    def test_evidence_files_are_private(self):  # N12
        self.run_lm()
        files = [p for p in self.ev.rglob("*") if p.is_file()]
        self.assertTrue(files)
        for p in files:
            self.assertEqual(p.stat().st_mode & 0o077, 0, str(p))
        for d in [p for p in self.ev.rglob("*") if p.is_dir()]:
            self.assertEqual(d.stat().st_mode & 0o077, 0, str(d))


class SignalTests(LMCase):
    # oracle: INVARIANT (curl child pid from the fake curl marker and /proc liveness; hand-stated exit 3, CANCELLED, settle equals reserve)
    def test_sigterm_kills_curl_and_records_cancelled(self):  # F10
        p = subprocess.Popen([sys.executable, str(LM)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                             env=self.env(FAKE_SLEEP="30", LM_TIMEOUT="60"))
        deadline = time.time() + 30
        while time.time() < deadline and not self.sent():
            time.sleep(0.1)
        self.assertEqual(len(self.sent()), 1)
        child = self.sent()[0]["pid"]
        time.sleep(0.3)
        p.send_signal(signal.SIGTERM)
        out, err = p.communicate(timeout=30)
        self.assertEqual(p.returncode, 3, err + out)
        time.sleep(0.3)
        self.assertFalse(pathlib.Path(f"/proc/{child}").exists(), "curl child survived the cancel")
        self.assertEqual(self.doc()["records"][0]["verdict"], "CANCELLED")
        self.assertEqual(self.rows("settle")[0]["charged_usd"], self.rows("reserve")[0]["projected_usd"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
