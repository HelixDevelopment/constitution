#!/usr/bin/env python3
"""Round-5 tests of the live harness (UNIT-HERMETIC, §11.4.289(C)(2): they prove the harness logic only, never a
real agent). Written RED-first against tip 8f533277; each names the finding or mutant it covers:

  Q1  option A (operator decision): PASS only when the socket holder is the agent's OWN pinned binary; an
      interpreter-held agent (pinned entry script) is PROVISIONAL. Class hardening: unknown interpreter options and
      non-interpreter non-native attested executables fail closed; credential-env names must be credential-shaped.
  Q2  settle_usage never raises: OSError and UnicodeError are caught with their real reason; the chained reader
      turns a decode or read fault into a guard refusal.
  Q3  structured redaction: the object is redacted, then serialised, then the result is re-checked.
  Q4  V06b: the NTP gate never runs a timedatectl that fails the P9 ownership check.
  Q5  RV01..RV11 kill tests, the Run.aggregate N=3 and D20 bars, and the guards no test reached before.

Run: python3 -m unittest tests.testing.test_live_round5 (from the repository root, inside the hermetic sandbox).
"""
from __future__ import annotations

import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import types
import unittest
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts/testing"))
sys.path.insert(0, str(REPO / "tests/testing"))
import live_guard as G  # noqa: E402
import live_agent_harness as H  # noqa: E402
import live_model_matrix as M  # noqa: E402
import live_testkit as K  # noqa: E402
import test_live_guard as TG  # noqa: E402  (helpers only: cfg / chained_append)

NATIVE = os.path.realpath("/usr/bin/cat")  # stands in for an agent's own native (ELF) binary
PY = os.path.realpath(sys.executable)
IP = "192.0.2.10"


class _Sentinel(Exception):
    """Raised by a patched step that the guard under test must stop the run before."""


class _TD(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="r5_"))

    def tearDown(self):
        shutil.rmtree(self.td, ignore_errors=True)

    def file(self, name, text="#!/bin/sh\necho 1\n", mode=0o755):
        p = self.td / name
        p.write_text(text)
        p.chmod(mode)
        return p


# ------------------------------------------------------------------ Q1: option A in Run.evaluate
def _bare_run(pins, attested=None, scripts=None, proxies=()):
    run = object.__new__(H.Run)
    run.self_checks = {"comparator_ok": True}
    run.cancelled = None
    run.timeout = 180.0
    run.pins = pins
    run.cfg = types.SimpleNamespace(
        approved={"pi": ["deepseek-v4-flash"]}, registered_proxies=set(proxies),
        binaries={"pi": {"attested": dict(attested or {}), "attested_scripts": dict(scripts or {})}})
    return run


def _rec(endpoints, **over):
    ident = {"answer": H.EXPECTED, "models": ["deepseek-v4-flash"], "ids": ["msg_1"], "errors": [],
             "is_error": False}
    ident.update(over.pop("identity", {}))
    rec = {"identity": ident, "outcome": "EXITED", "rc": 0, "endpoints": endpoints}
    rec.update(over)
    return rec


class OptionAEvaluateTests(unittest.TestCase):
    def setUp(self):
        self.sha = G.sha256_file(NATIVE)
        self.pins = {"pi": {"realpath": NATIVE, "sha256": self.sha, "pin_status": "MATCH"}}
        self.ep = [{"remote": f"{IP}:443", "exe": NATIVE, "cmdline": [NATIVE], "cwd": "/"}]

    def ev(self, rec, run=None):
        return (run or _bare_run(self.pins)).evaluate("pi", rec, "", {IP})

    def test_native_pinned_holder_is_pass(self):  # golden-TRUE of option A
        v, why = self.ev(_rec(self.ep))
        self.assertEqual((v, why), ("PASS", ""))

    def test_interpreter_held_pinned_entry_script_is_not_pass(self):  # Q1 RED-first: pi under node
        script = os.path.realpath(K.FAKE_AGENT)
        ssha = G.sha256_file(script)
        pins = {"pi": {"realpath": script, "sha256": ssha, "pin_status": "MATCH"}}
        run = _bare_run(pins, attested={PY: G.sha256_file(PY)})
        ep = [{"remote": f"{IP}:443", "exe": PY, "cmdline": ["python3", "-I", script], "cwd": "/"}]
        rec = _rec(ep)
        v, why = self.ev(rec, run)
        self.assertEqual(v, "PROVISIONAL", why)
        self.assertIn("not the agent's own pinned binary", why)
        self.assertTrue(rec["identity_match"]["ok"])  # the interpreter + pinned script chain itself is attested
        self.assertFalse(rec["identity_match"]["native_holder"])

    def test_registered_loopback_proxy_is_not_native(self):  # option A: a proxy holds the socket, not the agent
        ep = [{"remote": "127.0.0.1:4000", "exe": None, "local_listener": {"exe_sha256": "a" * 64}}]
        rec = _rec(ep)
        v, why = self.ev(rec, _bare_run(self.pins, proxies={"a" * 64}))
        self.assertEqual(v, "PROVISIONAL", why)
        self.assertTrue(rec["identity_match"]["ok"])
        self.assertIn("option A", why)

    def test_each_missing_item_is_named(self):  # the per-item bar under a native holder (golden-TRUE above)
        cases = (
            (_rec(self.ep, identity={"models": []}), None, "PROVISIONAL", "model id"),
            (_rec(self.ep, identity={"ids": []}), None, "PROVISIONAL", "provider response/request id"),
            (_rec([{"remote": "192.0.2.99:443", "exe": NATIVE}]), None, "PROVISIONAL", "provider endpoint identity"),
            (_rec(self.ep), {"pi": dict(self.pins["pi"], pin_status="UNPINNED")}, "PROVISIONAL",
             "binary sha256 pin"),
            (_rec(self.ep, cost_error="ledger I/O failed (PermissionError)"), None, "FAIL", "could not be priced"),
            (_rec(self.ep, rc=1), None, "FAIL", "agent reported an error"),
            (_rec(self.ep, identity={"is_error": True}), None, "FAIL", "agent reported an error"),
            (_rec(self.ep, binary_changed="x changed"), None, "BLIND", "x changed"),
            (_rec(self.ep, identity={"answer": "41"}), None, "FAIL", "comparator"),
            (_rec(self.ep, outcome="TIMEOUT"), None, "FAIL", "no answer within"),
        )
        for rec, pins, want, frag in cases:
            v, why = self.ev(rec, _bare_run(pins or self.pins))
            self.assertEqual(v, want, (rec, why))
            self.assertIn(frag, why)

    def test_attested_returns_native_only_for_a_matching_pin(self):  # X2 / option A source of `native`
        run = _bare_run({"pi": {"realpath": NATIVE, "sha256": self.sha, "pin_status": "MATCH"}})
        att, scr, native = run.attested("pi")
        self.assertEqual(native, {NATIVE: self.sha})
        self.assertEqual(scr, {NATIVE: self.sha})
        for st in ("UNPINNED", "MISMATCH"):
            run = _bare_run({"pi": {"realpath": NATIVE, "sha256": self.sha, "pin_status": st}})
            self.assertEqual(run.attested("pi"), ({}, {}, {}))


class AggregateTests(unittest.TestCase):  # R20 / X7 moved in-process: no hermetic fixture is native-held
    def agg(self, name, vs):
        res = {"calls": [{"call": i, "verdict": v, "reason": f"r{i}"} for i, v in enumerate(vs, 1)]}
        return H.Run.aggregate(name, vs, res)

    def test_three_native_passes_are_pass(self):
        self.assertEqual(self.agg("pi", ["PASS"] * 3), ("PASS", "3/3 calls PASS"))

    def test_two_passes_are_provisional(self):  # X7: the §11.4.50 N=3 bar
        v, why = self.agg("pi", ["PASS"] * 2)
        self.assertEqual(v, "PROVISIONAL")
        self.assertIn("N=2", why)

    def test_one_pass_is_provisional(self):  # the N=1 kimi case, moved in-process by option A
        v, why = self.agg("kimi", ["PASS"])
        self.assertEqual(v, "PROVISIONAL")
        self.assertIn("N=1", why)

    def test_claude_passes_are_provisional_without_d20(self):  # R20
        v, why = self.agg("claude", ["PASS"] * 3)
        self.assertEqual(v, "PROVISIONAL")
        self.assertIn("D20", why)

    def test_one_provisional_call_caps_the_agent(self):
        self.assertEqual(self.agg("pi", ["PASS", "PROVISIONAL", "PASS"])[0], "PROVISIONAL")


# ------------------------------------------------------------------ Q1: holder attestation class (RV09 / RV10)
class HolderClassTests(_TD):
    def ep(self, exe, argv, cwd="/"):
        return {"remote": f"{IP}:443", "exe": exe, "cmdline": argv, "cwd": cwd}

    def test_inline_programs_are_named(self):  # RV09: each inline option is recognised as an inline program
        script = self.file("cli.js")
        att = {PY: G.sha256_file(PY)}
        scr = {str(script): G.sha256_file(script)}
        for x in ("-c", "-e", "-m", "--eval", "-p", "--print", "-E"):
            ok, why = G.attest_holder(self.ep(PY, ["python3", x, "code", str(script)]), att, scr)
            self.assertFalse(ok, x)
            self.assertIn(f"inline program ({x})", why)

    def test_unknown_option_before_the_script_fails_closed(self):  # R5 class: -r/--require/-W take an argument
        script = self.file("cli.js")
        att, scr = {PY: G.sha256_file(PY)}, {str(script): G.sha256_file(script)}
        for opt in ("-r", "--require", "-W", "-X", "--import"):
            ok, why = G.attest_holder(self.ep(PY, ["python3", opt, str(script), "/evil.js"]), att, scr)
            self.assertFalse(ok, opt)
            self.assertIn(f"unrecognised interpreter option {opt}", why)

    def test_safe_flags_before_the_script_are_skipped(self):  # golden-TRUE of the above (C14 re-expressed)
        script = self.file("cli.js")
        att, scr = {PY: G.sha256_file(PY)}, {str(script): G.sha256_file(script)}
        ok, why = G.attest_holder(self.ep(PY, ["python3", "-I", "-B", "-u", str(script)]), att, scr)
        self.assertTrue(ok, why)
        self.assertIn("running pinned script", why)

    def test_every_interpreter_name_needs_its_pinned_script(self):  # RV10: node, bash, sh... are interpreters
        script = self.file("cli.js")
        for name in ("node", "nodejs", "bash", "sh", "dash", "zsh", "perl", "ruby", "deno", "bun", "python3.12"):
            exe = self.file(name, "binary " + name)
            att = {str(exe): G.sha256_file(exe)}
            ok, why = G.attest_holder(self.ep(str(exe), [name, str(script)]), att, {})
            self.assertFalse(ok, name)
            self.assertIn("not a pinned script", why)  # the interpreter path, not the generic refusal
            ok, why = G.attest_holder(self.ep(str(exe), [name, str(script)]), att,
                                      {str(script): G.sha256_file(script)})
            self.assertTrue(ok, (name, why))

    def test_attested_non_interpreter_non_native_fails_closed(self):  # R5 class: an unknown runtime runs anything
        exe = self.file("bundled-runtime-v22", "elf?")
        att = {str(exe): G.sha256_file(exe)}
        ok, why = G.attest_holder(self.ep(str(exe), ["bundled-runtime-v22", "/evil.js"]), att, {})
        self.assertFalse(ok)
        self.assertIn("neither the agent's pinned binary nor a recognised interpreter", why)
        ok, why = G.attest_holder(self.ep(str(exe), ["x"]), att, {}, native=dict(att))  # golden-TRUE: it IS native
        self.assertTrue(ok, why)
        self.assertIn("agent's own pinned binary", why)

    def test_native_pin_mismatch_is_refused(self):
        exe = self.file("agent", "v1")
        att = {str(exe): G.sha256_file(exe)}
        ok, why = G.attest_holder(self.ep(str(exe), ["agent"]), att, {}, native={str(exe): "0" * 64})
        self.assertFalse(ok)
        self.assertIn("differs from the agent pin", why)

    def test_native_holder_function(self):
        exe = self.file("agent", "v1")
        nat = {str(exe): G.sha256_file(exe)}
        e = self.ep(str(exe), ["agent"])
        self.assertTrue(G.native_holder([e], {IP}, nat)[0])  # golden-TRUE
        self.assertFalse(G.native_holder([e], {"192.0.2.99"}, nat)[0])  # outside the provider set
        self.assertFalse(G.native_holder([e], {IP}, {})[0])  # nothing pinned
        self.assertFalse(G.native_holder([e], {IP}, None)[0])
        self.assertFalse(G.native_holder([self.ep(PY, ["python3", str(exe)])], {IP}, nat)[0])  # interpreter-held
        self.assertFalse(G.native_holder([dict(e, exe=None)], {IP}, nat)[0])
        exe.write_text("v2")  # swapped after the pin
        ok, why = G.native_holder([e], {IP}, nat)
        self.assertFalse(ok)
        self.assertEqual(why, G.NATIVE_HOLDER_REASON)


class CredentialEnvNameTests(_TD):  # R5/Q1(e): child_credential_env is an allowlist of CREDENTIAL names only
    def test_non_credential_name_refused(self):
        for bad in ("EDITOR", "NODE_OPTIONS", "PYTHONPATH", "HTTPS_PROXY"):
            with self.assertRaises(G.GuardRefused, msg=bad):
                TG.cfg(self.td, child_credential_env={"pi": [bad], "opencode": [], "kimi": [], "claude": []})

    def test_credential_names_accepted(self):  # golden-TRUE
        for good in ("DEEPSEEK_API_KEY", "KIMI_TOKEN", "SVC_SECRET", "X_PASSWORD"):
            c = TG.cfg(self.td, child_credential_env={"pi": [good], "opencode": [], "kimi": [], "claude": []})
            self.assertEqual(c.child_credential_env["pi"], [good])


# ------------------------------------------------------------------ Q2: settle_usage never raises
class _RaisingLedger:
    def __init__(self, *excs):
        self.excs, self.calls = list(excs), []

    def settle(self, cid, actual, basis):
        self.calls.append((cid, actual, basis))
        e = self.excs.pop(0) if self.excs else None
        if e is not None:
            raise e
        return 0.5


class SettleNeverRaisesTests(_TD):
    PRICES = G.Prices({"m": {"in_per_mtok": 1, "out_per_mtok": 1}})

    def st(self, ledger, usage=(10, 1)):
        return G.settle_usage(ledger, self.PRICES, "c1", "m", usage)

    def test_oserror_in_both_attempts(self):
        st = self.st(_RaisingLedger(PermissionError("x"), OSError("y")))
        self.assertFalse(st["settled"])
        self.assertIn("ledger I/O failed (PermissionError)", st["cost_error"])
        self.assertIn("settle failed (OSError)", st["cost_error"])

    def test_unicode_error_is_a_ledger_fault_not_a_usage_fault(self):  # UnicodeDecodeError is a ValueError
        bad = UnicodeDecodeError("utf-8", b"\xff", 0, 1, "invalid start byte")
        st = self.st(_RaisingLedger(bad, bad))
        self.assertFalse(st["settled"])
        self.assertIn("ledger could not be decoded (UnicodeDecodeError)", st["cost_error"])
        self.assertNotIn("usage report malformed", st["cost_error"])
        self.assertIn("settle failed (UnicodeDecodeError)", st["cost_error"])

    def test_first_attempt_fails_second_settles_projection(self):
        lg = _RaisingLedger(OSError("disk"), None)
        st = self.st(lg)
        self.assertTrue(st["settled"])
        self.assertEqual(st["basis"], "usage_unparseable_projection_charged")
        self.assertEqual(lg.calls[1][1], None)  # the second attempt charges the projection

    def test_real_ledger_made_read_only(self):  # a write that cannot happen is returned, never raised
        c = TG.cfg(self.td)
        lg = G.Ledger(c)
        lg.reserve("c1", "pi", "m", 0.5, "x")
        c.ledger_path.chmod(0o400)
        try:
            st = self.st(lg)
        finally:
            c.ledger_path.chmod(0o600)
        self.assertFalse(st["settled"], st)
        self.assertTrue(st["cost_error"])

    def test_real_ledger_with_a_non_utf8_byte(self):  # the chained reader refuses; settle_usage reports it
        c = TG.cfg(self.td)
        lg = G.Ledger(c)
        lg.reserve("c1", "pi", "m", 0.5, "x")
        raw = c.ledger_path.read_bytes()
        c.ledger_path.write_bytes(raw.replace(b'"pi"', b'"p\xff"', 1))
        st = self.st(lg)
        self.assertFalse(st["settled"], st)
        self.assertIn("not valid UTF-8", st["cost_error"])
        with self.assertRaises(G.GuardRefused):
            G.read_chain(c.ledger_path, G._sha(G.LEDGER_GENESIS + c.window_id), "t")

    def test_unreadable_chain_is_a_refusal(self):
        d = self.td / "adir"
        d.mkdir()
        with self.assertRaises(G.GuardRefused) as cm:
            G.read_chain(d, "g", "t")  # a directory: read_text raises IsADirectoryError
        self.assertIn("unreadable", str(cm.exception))


# ------------------------------------------------------------------ Q3: structured redaction
class RedactionClassTests(unittest.TestCase):
    def dump(self, doc, env):
        return G.dumps_redacted(doc, env, indent=2)

    def test_number_equal_to_a_credential_named_value_survives(self):  # the round-4 incident
        doc = {"projected_in_tokens": 2000000000, "verdict": "PASS"}
        self.assertEqual(json.loads(self.dump(doc, {"FAKE_IN_TOKENS": "2000000000"})), doc)

    def test_value_substring_of_a_number(self):
        doc = {"usage": 92000000000123}
        self.assertEqual(json.loads(self.dump(doc, {"AUTH_FIXTURE": "2000000000"})), doc)

    def test_key_holding_a_secret_is_replaced_never_refused(self):  # round 6 (F-1): the contract changed
        doc = {"verdict": "FAIL", "verdict_x": 1}
        out = json.loads(self.dump(doc, {"SESSION_FIELD": "verdict"}))
        self.assertNotIn("_redaction_failed", out)
        self.assertFalse(any("verdict" in k for k in out), out)  # no key spells the secret
        self.assertEqual(sorted(out.values(), key=str), sorted(["FAIL", 1], key=str))  # values kept, keys distinct

    def test_shape_rule_never_touches_non_strings(self):
        for doc in ({"max_token": 4096}, {"access": True, "secret": None}, {"refresh": [1, 2]}):
            self.assertEqual(json.loads(self.dump(doc, {})), doc)

    def test_escaped_secret_does_not_survive(self):
        s = 'pa"ss\\word123'
        out = json.loads(self.dump({"stderr": f"auth failed for {s}"}, {"MY_API_KEY": s}))
        self.assertNotIn(s, out["stderr"])

    def test_non_ascii_secret_does_not_survive(self):
        s = "pässwörd-9876"
        out = json.loads(self.dump({"stderr": f"login refused: {s}"}, {"SVC_TOKEN": s}))
        self.assertNotIn(s, out["stderr"])

    def test_free_text_escaped_form_redacted(self):
        s = "pässwörd-9876"
        txt = json.dumps({"m": s})  # agent stdout that embeds JSON (escaped form)
        self.assertNotIn(json.dumps(s)[1:-1], G.redact(txt, {"SVC_TOKEN": s}))

    def test_ndjson_stays_parseable(self):
        lines = '{"usage": 2000000000}\n{"type": "msg", "text": "key needleSecretValue123"}\nplain line'
        out = G.redact_ndjson(lines, {"FAKE_IN_TOKENS": "2000000000", "X_API_KEY": "needleSecretValue123"})
        a, b, c = out.split("\n")
        self.assertEqual(json.loads(a), {"usage": 2000000000})
        self.assertNotIn("needleSecretValue123", json.loads(b)["text"])
        self.assertEqual(c, "plain line")

    def test_negative_control_clean_doc_unchanged(self):
        doc = {"verdict": "PASS", "n": 3, "ok": True, "x": None}
        self.assertEqual(json.loads(self.dump(doc, {"PATH": "/usr/bin"})), doc)

    def test_positive_control_secret_in_string_removed(self):
        out = json.loads(self.dump({"stderr": "key=needleSecretValue123"}, {"X_API_KEY": "needleSecretValue123"}))
        self.assertNotIn("needleSecretValue123", out["stderr"])

    def test_a_secret_surviving_serialisation_fails_closed(self):  # the post-serialisation re-check is load-bearing
        with mock.patch.object(G, "redact_obj", lambda o, env=None: o):  # round 6: fail closed WITHOUT raising
            out = self.dump({"stderr": "key needleSecretValue123"}, {"X_API_KEY": "needleSecretValue123"})
        self.assertNotIn("needleSecretValue123", out)
        self.assertIn("_redaction_failed", json.loads(out))

    def test_every_credential_name_class_is_redacted(self):  # RV08: not only *KEY*
        for name in ("A_KEY", "A_TOKEN", "A_SECRET", "A_PASSWORD", "A_PASSWD", "A_CREDENTIAL", "A_AUTH",
                     "A_COOKIE", "A_SESSION"):
            out = G.redact("value needleSecretValue123 end", {name: "needleSecretValue123"})
            self.assertNotIn("needleSecretValue123", out, name)
        self.assertIn("needleSecretValue123", G.redact("needleSecretValue123", {"EDITOR": "needleSecretValue123"}))

    def test_self_check_covers_the_structured_path(self):
        ok, det = G.redaction_self_check()
        self.assertTrue(ok, det)
        self.assertTrue(det["structured_ok"])
        with mock.patch.object(G, "dumps_redacted", lambda o, env=None, **k: json.dumps({"tokens": 1})):
            self.assertFalse(G.redaction_self_check()[0])

    def test_harness_write_redacts_the_object(self):  # integration: Run.write
        run = object.__new__(H.Run)
        with tempfile.TemporaryDirectory() as d:
            run.run_dir = pathlib.Path(d)
            with mock.patch.dict(os.environ, {"FAKE_IN_TOKENS": "2000000000", "X_API_KEY": "needleSecretValue123"}):
                p = run.write("x.json", {"n": 2000000000, "s": "key needleSecretValue123", "p": pathlib.Path("/a")})
            back = json.loads(p.read_text())
        self.assertEqual(back["n"], 2000000000)
        self.assertEqual(back["p"], "/a")
        self.assertNotIn("needleSecretValue123", back["s"])

    def test_wire_error_is_redacted_before_truncation(self):  # integration: errors[] of the stream parser
        secret = "needleSecretValue123"
        obj = {"error": {"message": "x" * 380 + secret}}  # the secret STRADDLES the 400-char cut (D18)
        self.assertLess(json.dumps(obj["error"]).index(secret), 400)  # control: its prefix is inside the cut
        self.assertGreater(json.dumps(obj["error"]).index(secret) + len(secret), 400)
        with mock.patch.dict(os.environ, {"X_API_KEY": secret}):
            got = H.extract(H.json_events(json.dumps(obj) + "\n"), [])["errors"][0]
        self.assertNotIn(secret[:5], got.replace("<REDACTED", ""))


# ------------------------------------------------------------------ Q4: V06b
class ClockTrustTests(_TD):
    def test_untrusted_timedatectl_is_never_run(self):  # V06b: assert_trusted_tool runs BEFORE subprocess.run
        fake = self.file("timedatectl", "#!/bin/sh\necho yes\n")  # owned by the test uid, not root
        calls = []

        def rec_run(argv, **kw):
            calls.append(argv)
            return subprocess.CompletedProcess(argv, 0, "yes\n", "")
        with mock.patch.object(G, "tool_path", return_value=str(fake)), \
                mock.patch.object(G.subprocess, "run", side_effect=rec_run):
            got = G.clock_synchronised()
        self.assertEqual(got, (False, "timedatectl unavailable (GuardRefused)"))
        self.assertEqual(calls, [])

    def test_trusted_timedatectl_is_run(self):  # golden-TRUE: a trusted tool answers
        calls = []

        def rec_run(argv, **kw):
            calls.append(argv)
            return subprocess.CompletedProcess(argv, 0, "yes\n", "")
        with mock.patch.object(G, "tool_path", return_value="/usr/bin/env"), \
                mock.patch.object(G, "assert_trusted_tool", side_effect=lambda p, *a: p), \
                mock.patch.object(G.subprocess, "run", side_effect=rec_run):
            self.assertTrue(G.clock_synchronised()[0])
        self.assertEqual(calls[0][0], "/usr/bin/env")


# ------------------------------------------------------------------ Q5: RV01..RV03 (executed program / P9)
class PinAndTrustTests(_TD):
    def test_mtime_change_alone_is_detected(self):  # RV01: an in-place swap-and-restore keeps size and content
        f = self.file("prog")
        pin = G.pin_file(f)
        st = os.stat(f)
        os.utime(f, ns=(st.st_atime_ns, st.st_mtime_ns + 5_000_000_000))
        self.assertFalse(G.pin_unchanged(pin))
        self.assertEqual(G.sha256_file(f), pin["sha256"])  # control: the content did not change

    def test_ctime_change_alone_is_detected(self):
        f = self.file("prog")
        pin = G.pin_file(f)
        st = os.stat(f)
        os.utime(f, ns=(st.st_atime_ns, st.st_mtime_ns + 1))
        os.utime(f, ns=(st.st_atime_ns, st.st_mtime_ns))  # mtime restored, ctime moved
        self.assertFalse(G.pin_unchanged(pin))

    def test_the_realpath_is_what_is_hashed(self):  # RV02: hashing the declared name could hash another file
        a = self.file("a", "AAA")
        b = self.file("b", "BBB")
        link = self.td / "link"
        link.symlink_to(a)
        real = os.path.realpath

        def fake_realpath(p, *args, **kw):
            return str(b) if str(p) == str(link) else real(p, *args, **kw)
        with mock.patch.object(G.os.path, "realpath", side_effect=fake_realpath):
            pin = G.pin_file(link)
        self.assertEqual(pin["realpath"], str(b))
        self.assertEqual(pin["sha256"], G.sha256_file(b))  # the bytes hashed are the bytes of the realpath

    def test_symlink_to_a_writable_tool_is_refused(self):  # RV03: the link's owner AND the target are checked
        uid = os.getuid()
        tgt = self.file("tool", mode=0o777)
        link = self.td / "linked_tool"
        link.symlink_to(tgt)
        with self.assertRaises(G.GuardRefused):
            G.assert_trusted_tool(str(link), uid)
        tgt.chmod(0o755)
        self.assertEqual(G.assert_trusted_tool(str(link), uid), str(link))  # golden-TRUE: a link to a safe tool

    def test_dangling_or_foreign_link_refused(self):
        uid = os.getuid()
        link = self.td / "dangling"
        link.symlink_to(self.td / "nope")
        with self.assertRaises(OSError):
            G.assert_trusted_tool(str(link), uid)


# ------------------------------------------------------------------ Q5: RV04 / RV06 (harness live init), RV05
def _args(**over):
    a = H.parse_args(["--agents", "pi"])
    for k, v in over.items():
        setattr(a, k, v)
    return a


class LiveInitTests(_TD):
    def setUp(self):
        super().setUp()
        self.cfg = G.WindowConfig(TG.cfg_dict(self.td), "unit", True)
        self.env = mock.patch.dict(os.environ, {}, clear=False)
        self.env.start()
        for k in [k for k in os.environ if k.startswith(("LH_", "LM_", "LIVE_", "HELIX_ALLOW"))]:
            del os.environ[k]

    def tearDown(self):
        self.env.stop()
        super().tearDown()

    def common(self):
        return [mock.patch.object(G, "live_env_refusals", return_value=[]),
                mock.patch.object(G.WindowConfig, "load", return_value=self.cfg)]

    def run_init(self, patches):
        for p in patches:
            p.start()
        try:
            with self.assertRaises(SystemExit) as cm, mock.patch("sys.stderr") as err:
                H.Run(_args())
            return cm.exception.code, "".join(c.args[0] for c in err.write.call_args_list)
        finally:
            for p in reversed(patches):
                p.stop()

    def test_harness_live_refuses_an_untrusted_timeout(self):  # RV04
        fake = self.file("timeout")
        code, msg = self.run_init(self.common() + [
            mock.patch.object(G, "tool_path", return_value=str(fake)),
            mock.patch.object(G, "clock_synchronised", side_effect=_Sentinel("reached the clock"))])
        self.assertEqual(code, 3)
        self.assertIn("not root-owned", msg)

    def test_harness_live_refuses_an_unsynchronised_clock(self):  # RV06
        code, msg = self.run_init(self.common() + [
            mock.patch.object(G, "assert_trusted_tool", side_effect=lambda p, *a: p),
            mock.patch.object(G, "clock_synchronised", return_value=(False, "NTPSynchronized=no rc=0")),
            mock.patch.object(G, "comparator_self_check", side_effect=_Sentinel("reached the self-checks"))])
        self.assertEqual(code, 3)
        self.assertIn("clock not proven synchronised", msg)

    def test_harness_self_check_failure_refuses_with_code_2(self):
        code, msg = self.run_init(self.common() + [
            mock.patch.object(G, "assert_trusted_tool", side_effect=lambda p, *a: p),
            mock.patch.object(G, "clock_synchronised", return_value=(True, "ok")),
            mock.patch.object(G, "redaction_self_check", return_value=(False, {}))])
        self.assertEqual(code, 2)
        self.assertIn("self-check failed", msg)

    def matrix_setup(self, patches):
        for p in patches:
            p.start()
        try:
            return M.setup()
        finally:
            for p in reversed(patches):
                p.stop()

    def test_matrix_live_refuses_an_untrusted_curl(self):  # RV05
        fake = self.file("curl")
        with self.assertRaises(G.GuardRefused) as cm:
            self.matrix_setup(self.common() + [
                mock.patch.object(G, "tool_path", return_value=str(fake)),
                mock.patch.object(G, "clock_synchronised", side_effect=_Sentinel("reached the clock"))])
        self.assertIn("not root-owned", str(cm.exception))

    def test_matrix_live_refuses_an_unsynchronised_clock(self):
        with self.assertRaises(G.GuardRefused) as cm:
            self.matrix_setup(self.common() + [
                mock.patch.object(G, "assert_trusted_tool", side_effect=lambda p, *a: p),
                mock.patch.object(G, "clock_synchronised", return_value=(False, "x")),
                mock.patch.object(G, "tier_self_check", side_effect=_Sentinel("reached the tier check"))])
        self.assertIn("clock not proven synchronised", str(cm.exception))

    def test_matrix_tier_self_check_failure_refused(self):  # a never-reached guard of round 4
        os.environ.update({"LM_HERMETIC_TEST": "1", "LM_CURL_BIN": str(K.FAKE_CURL),
                           "LM_PI_AUTH": str(self.file("auth.json", "{}"))})
        with self.assertRaises(G.GuardRefused) as cm:
            self.matrix_setup(self.common() + [
                mock.patch.object(G, "tier_self_check", return_value=(False, {"mismatches": ["x"]})),
                mock.patch.object(G, "pin_file", side_effect=_Sentinel("reached the curl pin"))])
        self.assertIn("control needles", str(cm.exception))


# ------------------------------------------------------------------ Q5: RV11 and the guards no test reached
class LedgerGuardTests(_TD):
    def test_adjacent_windows_are_accepted(self):  # RV11: touching is not overlapping (false-positive direction)
        c = TG.cfg(self.td)
        G.Ledger(c).reserve("a1", "pi", "m", 1.0, "x")
        nxt = TG.cfg(self.td, window_id="unit-window-2", start_utc="2026-12-08T23:50:00+00:00",
                     end_utc="2026-12-09T01:00:00+00:00", evidence_base=str(self.td / "ev2"))
        G.Ledger(nxt).reserve("b1", "pi", "m", 1.0, "x")
        prev = TG.cfg(self.td, window_id="unit-window-0", start_utc="2026-12-08T18:00:00+00:00",
                      end_utc="2026-12-08T19:50:00+00:00", evidence_base=str(self.td / "ev0"))
        G.Ledger(prev).reserve("c1", "pi", "m", 1.0, "x")
        over = TG.cfg(self.td, window_id="unit-window-3", start_utc="2026-12-08T23:49:00+00:00",
                      end_utc="2026-12-09T00:30:00+00:00", evidence_base=str(self.td / "ev3"))
        with self.assertRaises(G.GuardRefused):  # control: one minute of overlap is refused
            G.Ledger(over)

    def test_torn_last_line_refused(self):
        p = self.file("chain.jsonl", '{"seq": 0, "prev": "g"}', 0o600)
        with self.assertRaises(G.GuardRefused) as cm:
            G.read_chain(p, "g", "t")
        self.assertIn("last line is incomplete", str(cm.exception))

    def test_non_object_line_refused(self):
        p = self.file("chain.jsonl", "[1, 2]\n", 0o600)
        with self.assertRaises(G.GuardRefused) as cm:
            G.read_chain(p, "g", "t")
        self.assertIn("is not an object", str(cm.exception))

    def test_malformed_anchor_row_refused(self):
        c = TG.cfg(self.td)
        with self.assertRaises(G.GuardRefused) as cm:
            G.check_anchors("reg", c, [{"window_id": "x", "start_utc": "not-a-time", "end_utc": "x"}])
        self.assertIn("malformed row", str(cm.exception))

    def test_unknown_agent_refused(self):
        c = TG.cfg(self.td)
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(c, lower_caps={"nobody": "1"})
        self.assertIn("unknown agent", str(cm.exception))
        with self.assertRaises(G.GuardRefused) as cm:
            G.Ledger(c).reserve("u1", "nobody", "m", 0.1, "x")
        self.assertIn("unknown agent", str(cm.exception))

    def test_no_anchor_and_no_rows_refused(self):
        c = TG.cfg(self.td)
        lg = G.Ledger(c)
        for f in (c.ledger_path, pathlib.Path(str(c.ledger_path) + ".genesis"),
                  pathlib.Path(c.anchor_dir) / G.AnchorRegistry.NAME):
            f.unlink()
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("no anchor and no rows", str(cm.exception))

    def test_reserve_without_call_id_refused(self):
        c = TG.cfg(self.td)
        lg = G.Ledger(c)
        TG.chained_append(c, {"kind": "reserve", "call_id": "", "agent": "pi", "projected_usd": 0.1})
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("reserve without a call id", str(cm.exception))

    def test_settle_for_unknown_call_refused(self):
        c = TG.cfg(self.td)
        lg = G.Ledger(c)
        TG.chained_append(c, {"kind": "settle", "call_id": "ghost", "charged_usd": 0.1})
        with self.assertRaises(G.GuardRefused) as cm:
            lg.cumulative()
        self.assertIn("settle for an unknown call", str(cm.exception))

    def test_readonly_view_refuses_a_header_mismatch(self):
        c = TG.cfg(self.td)
        G.Ledger(c).reserve("h1", "pi", "m", 0.1, "x")
        self.assertIn("h1", G.readonly_cumulative(c))  # control
        other = TG.cfg(self.td, cap_usd=19.0)
        with self.assertRaises(G.GuardRefused) as cm:
            G.readonly_cumulative(other)
        self.assertIn("header does not match", str(cm.exception))

    def test_classifier_without_an_answer_is_blind(self):
        lib = self.file("policy.sh", "helix_model_tier() { echo maybe; }\n", 0o644)
        with self.assertRaises(G.GuardRefused) as cm:
            G.model_tier("x", lib)
        self.assertIn("gave no answer", str(cm.exception))
        lib.write_text("helix_model_tier() { echo cheap; }\n")
        self.assertEqual(G.model_tier("x", lib), "cheap")  # control


if __name__ == "__main__":
    unittest.main()
