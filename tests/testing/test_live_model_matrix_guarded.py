#!/usr/bin/env python3
"""Hermetic tests for the guarded scripts/testing/live_model_matrix.py (runbook blocker B3 fix).

EVIDENCE CLASS: UNIT / GATE-LOGIC ONLY (§11.4.289(C)(2)). `curl` is replaced by a FAKE (LM_CURL_BIN) that never
touches the network; the auth file is a temp fixture holding fake values; the proxy "listener" is a loopback socket
this test creates. Nothing here proves any real model or provider is available.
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
import unittest

REPO = pathlib.Path(__file__).resolve().parents[2]
LM = REPO / "scripts/testing/live_model_matrix.py"

FAKE_CURL = r'''#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
body = json.loads(a[a.index("-d") + 1])
with open(os.environ["FAKE_MARKER"], "a") as f:
    f.write(body["model"] + "\n")
rm = os.environ.get("FAKE_REPORT_MODEL") or body["model"]
print(json.dumps({"id": "msg_fake1", "model": rm, "content": [{"type": "text", "text": "OK"}],
                  "usage": {"input_tokens": 10, "output_tokens": 1}}))
print("200 127.0.0.1 " + os.environ.get("FAKE_PORT", "1"), end="")
'''


class LMTests(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="lm_"))
        self.curl = self.td / "curl"
        self.curl.write_text(FAKE_CURL)
        self.curl.chmod(0o755)
        self.marker = self.td / "sent.txt"
        self.auth = self.td / "auth.json"
        self.auth.write_text(json.dumps({"anthropic": {"x": 1}, "kimi-coding": {"access": "fakeKimiAccessValue123456"}}))
        self.srv = socket.socket()
        self.srv.bind(("127.0.0.1", 0))
        self.srv.listen(4)
        self.port = self.srv.getsockname()[1]

    def tearDown(self):
        self.srv.close()
        shutil.rmtree(self.td, ignore_errors=True)

    def run_lm(self, **kw):
        e = {k: v for k, v in os.environ.items() if not k.startswith(("LM_", "FAKE_", "HELIX_ALLOW"))}
        # The fake curl is ALSO first on PATH: an artifact that ignores LM_CURL_BIN (e.g. the pre-fix harness during a
        # RED run) must still reach the fake, never the real network (incident 2026-12-08T20:05Z).
        e["PATH"] = f"{self.td}:{e.get('PATH', '')}"
        e.update({"LM_CURL_BIN": str(self.curl), "LM_PI_AUTH": str(self.auth), "FAKE_MARKER": str(self.marker),
                  "FAKE_PORT": str(self.port), "LM_PROXY_URL": f"http://127.0.0.1:{self.port}/anthropic/v1/messages",
                  "LM_EVID_DIR": str(self.td / "ev"), "LM_LEDGER": str(self.td / "led" / "spend.jsonl"),
                  "LM_HERMETIC_TEST": "1", "LM_FAKE_NOW_UTC": "2026-12-08T21:00:00Z", "LM_N_ITER": "3"})
        e.update(kw)
        return subprocess.run([sys.executable, str(LM)], capture_output=True, text=True, env=e, timeout=120, check=False)

    def sent(self):
        return self.marker.read_text().split() if self.marker.exists() else []

    def doc(self):
        return json.loads(next((self.td / "ev").rglob("matrix.json")).read_text())

    def test_only_cheap_ids_are_sent_and_phantom_gone(self):
        r = self.run_lm()
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
        self.assertEqual(sorted(set(self.sent())), ["claude-haiku-4-5", "kimi-for-coding-highspeed"])
        self.assertEqual(len(self.sent()), 6)
        d = self.doc()
        refused = {x.get("model") for x in d["refused"] if x["verdict"] == "REFUSED_TIER"}
        self.assertTrue({"claude-opus-5", "claude-sonnet-4-6", "kimi-for-coding", "k3"} <= refused)
        self.assertNotIn("claude-sonnet-4-5", json.dumps(d))

    def test_responder_identity_and_listener_recorded(self):
        self.run_lm()
        d = self.doc()
        rec = next(x for x in d["records"] if x["model"] == "claude-haiku-4-5")
        self.assertEqual(rec["iterations"][0]["remote"], f"127.0.0.1:{self.port}")
        self.assertEqual(rec["iterations"][0]["response_id"], "msg_fake1")
        self.assertEqual(rec["proxy_listener"]["pid"], os.getpid())
        self.assertTrue(rec["proxy_listener"]["exe_sha256"])

    def test_no_credential_value_in_evidence(self):
        self.run_lm()
        blob = "".join(p.read_text() for p in (self.td / "ev").rglob("*") if p.is_file())
        self.assertNotIn("fakeKimiAccessValue123456", blob)
        self.assertNotIn("sk-ant-oat01-pi-multi-account-proxy", blob)

    def test_evidence_required_and_outside_repo(self):
        self.assertEqual(self.run_lm(LM_EVID_DIR="").returncode, 3)
        self.assertEqual(self.run_lm(LM_EVID_DIR=str(REPO / "docs/qa/lm_SHOULD_NOT_EXIST")).returncode, 3)
        self.assertFalse((REPO / "docs/qa/lm_SHOULD_NOT_EXIST").exists())
        self.assertEqual(self.sent(), [])

    def test_spend_cap_stops_requests(self):
        r = self.run_lm(LM_CAP="0.0001")
        self.assertEqual(self.sent(), [], r.stdout)
        self.assertNotEqual(r.returncode, 0)

    def test_window_and_fake_clock_guards(self):
        self.assertEqual(self.run_lm(LM_FAKE_NOW_UTC="2026-12-09T00:00:00Z").returncode, 3)
        self.assertEqual(self.run_lm(LM_HERMETIC_TEST="0").returncode, 3)
        self.assertEqual(self.sent(), [])

    def test_responder_expensive_model_fails_and_stops(self):
        r = self.run_lm(FAKE_REPORT_MODEL="claude-opus-4-8")
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertEqual(self.sent().count("claude-haiku-4-5"), 1)

    def test_proxy_not_listening_is_blind_and_not_probed(self):
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        dead = s.getsockname()[1]
        s.close()
        r = self.run_lm(LM_PROXY_URL=f"http://127.0.0.1:{dead}/anthropic/v1/messages")
        self.assertNotIn("claude-haiku-4-5", self.sent())
        self.assertEqual(r.returncode, 2, r.stdout)

    def test_expensive_opt_in_refused(self):
        self.assertEqual(self.run_lm(HELIX_ALLOW_EXPENSIVE_MODELS="1").returncode, 3)
        self.assertEqual(self.sent(), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
