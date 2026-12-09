#!/usr/bin/env python3
"""Round-6 tests of the live harness: the STRUCTURAL replacement after the round-5 NO-GO at R_max
(UNIT-HERMETIC, §11.4.289(C)(2): they prove the harness logic only, never a real agent). Written RED-first against
tip f22ce7d3; each names the finding or reviewer mutant it covers:

  F-1  ONE post-call envelope: any exception after a call (or probe) is started maps to BLIND; the settle and the
       call record are written whatever happens; redaction never raises (a key holding a secret is replaced).
  F-2  redaction covers base64 (every alignment, standard and URL-safe), URL-encoded, hex, \\x, HTML-entity,
       \\u-escaped, case-folded and JSON-escaped spellings, secrets split across lines, JSON leaves and NDJSON
       events; reviewer mutants RW02 (non-ASCII JSON form), RW03 (list lines), RW07 / RW08 (truncation order).
  F-3  the child credential environment is an allow-list of credential-suffixed names; behaviour-changing
       variables (NODE_TLS_REJECT_UNAUTHORIZED, SSLKEYLOGFILE, SSH_AUTH_SOCK, ...) are refused.
  F-5  the trust check reads the LINK itself (lstat): a user-owned symlink to a root tool is refused (RW05).
  F-4  fail-closed holder branches: an unreadable native holder (RW09), attested holder (RW13) or pinned script
       (RW14) is never accepted.
  F-6  interpreter options are checked per interpreter family (bash -s, perl -S, ruby -S fail closed).
  F-7  an interpreter is never the agent's native binary, even when it is the pinned binary.
  F-8  ordinary desktop-session values (XDG_SESSION_TYPE=wayland, ...) are not treated as secrets.
  F-9  settle_usage never raises, whatever the ledger raises.

Run: python3 -m unittest tests.testing.test_live_round6 (from the repository root, inside the hermetic sandbox).
"""
from __future__ import annotations

import base64
import html
import copy
import json
import os
import pathlib
import shutil
import sys
import tempfile
import types
import unittest
import urllib.parse
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts/testing"))
sys.path.insert(0, str(REPO / "tests/testing"))
import live_guard as G  # noqa: E402
import live_testkit as K  # noqa: E402
from test_live_agent_harness import HarnessCase  # noqa: E402
from test_live_model_matrix_guarded import LMCase  # noqa: E402

SECRET = "Zq9xNeedleSecret_7Kp2Wm4Rt8"  # a credential VALUE in a test env (fake, never real)
ENV = {"PROBE_API_KEY": SECRET, "PATH": "/usr/bin"}


def _no_traceback(t, r):
    t.assertNotIn("Traceback", r.stderr, r.stderr[-1500:])


# ------------------------------------------------------------------ F-1: the post-call envelope, end to end
class EnvelopeHarnessTests(HarnessCase):
    def _ledger_kinds(self):
        return [r.get("kind") for r in self.rows()]

    def test_credential_value_equal_to_an_output_key_is_recorded_and_settled(self):
        # reviewer e2e (out/e2e_crash.txt), structural form: a credential-named variable whose value is a JSON key
        # of the agent's stdout. Round 5 raised after the call: no settle, no record, no summary, rc 1.
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_PROBE_API_KEY="message")
        _no_traceback(self, r)
        self.assertEqual(r.returncode, 4, r.stderr[-800:])
        self.assertEqual(self.model_calls(), 1)
        self.assertIn("settle", self._ledger_kinds())
        rec = self.call_json("pi", 1)
        self.assertEqual(rec["verdict"], "PROVISIONAL")
        self.assertTrue(self.summary()["agents"]["pi"]["calls"])
        out = next(self.ev.rglob("pi_call_1.stdout.txt")).read_text()
        self.assertNotIn('"message"', out, "the key holding the credential value was kept")
        self.assertIn("<REDACTED:key", out)

    def test_reviewer_session_variable_case(self):  # the exact reviewer trigger (XDG_SESSION_DESKTOP=message)
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", XDG_SESSION_DESKTOP="message")
        _no_traceback(self, r)
        self.assertEqual(r.returncode, 4, r.stderr[-800:])
        self.assertIn("settle", self._ledger_kinds())
        out = next(self.ev.rglob("pi_call_1.stdout.txt")).read_text()
        self.assertIn('"message"', out, "F-8: a desktop-session value is not a credential (over-redaction)")

    def test_invalid_utf8_stdout_is_recorded_and_settled(self):  # agent-controlled decode fault after the call
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="badutf8")
        _no_traceback(self, r)
        self.assertIn("settle", self._ledger_kinds())
        rec = self.call_json("pi", 1)
        self.assertIn("verdict", rec)
        self.assertNotIn("post_call_error", rec, "agent bytes are decoded with replacement, never a fault")
        self.assertTrue(self.summary()["agents"]["pi"]["calls"])

    def test_post_call_read_fault_is_blind_with_settle_record_and_next_agent(self):
        # kimi's wire log is a directory: a real read fault after the call (IsADirectoryError in round 5)
        r = self.run_h("kimi,pi", "--repeats", "1", FAKE_AGENT="kimi", FAKE_MODE="wiredir")
        _no_traceback(self, r)
        self.assertEqual(r.returncode, 2, r.stderr[-800:])
        self.assertIn("settle", self._ledger_kinds())
        rec = self.call_json("kimi", 1)
        self.assertEqual(rec["verdict"], "BLIND")
        self.assertIn("post_call_error", rec)
        self.assertTrue(rec["cost"]["settled"])
        s = self.summary()
        self.assertEqual(s["agents"]["kimi"]["verdict"], "BLIND")
        self.assertIn("pi", s["agents"], "the remaining agents were not run")
        self.assertNotEqual(s["agents"]["pi"].get("verdict"), None)


class EnvelopeMatrixTests(LMCase):
    def test_non_string_reported_model_is_blind_with_document(self):
        # a provider answer whose model is an object: round 5 raised AttributeError after the settle, no matrix.json
        r = self.run_lm(LM_PROXY_KEY="proxyKeyValue_abcdef", FAKE_REPORT_MODEL_JSON='{"x": 1}')
        _no_traceback(self, r)
        self.assertEqual(r.returncode, 2, r.stderr[-800:])
        self.assertEqual(len(self.rows("settle")), 1)
        rec = self.doc()["records"][0]
        self.assertEqual(rec["verdict"], "BLIND")
        self.assertIn("post_call_error", rec["iterations"][0])

    def test_matrix_tsv_redacts_before_truncating(self):  # RW07: a secret straddling character 24
        r = self.run_lm(LM_PROXY_KEY="proxyKeyValue_abcdef", FAKE_TEXT="x" * 20 + TOKEN_LIKE)
        _no_traceback(self, r)
        tsv = next(self.ev.rglob("matrix.tsv")).read_text()
        self.assertNotIn(TOKEN_LIKE[:4], tsv)


TOKEN_LIKE = "fakeKimiAccessValue123456"  # the auth-file secret of LMCase (registered by the matrix)


class StderrStraddleTests(HarnessCase):
    def test_stderr_excerpt_redacts_before_cutting(self):  # RW08: the secret straddles the 600-char tail cut
        key = "LeakNeedle_9fQ2xZ7wP4"
        r = self.run_h("pi", "--repeats", "1", FAKE_AGENT="pi", FAKE_MODE="leak", FAKE_LEAK_API_KEY=key,
                       FAKE_STDERR_PAD="590")
        _no_traceback(self, r)
        exc = self.call_json("pi", 1)["stderr_excerpt"]
        self.assertNotIn(key[-6:], exc)
        self.assertNotIn(key, self.all_evidence_text())


# ------------------------------------------------------------------ F-2: every spelling of a secret
def _b64_embedded(secret, k, alt=False):
    blob = b"P" * k + secret.encode() + b"Q" * 5
    e = base64.b64encode(blob).decode()
    return e.translate(str.maketrans("+/", "-_")) if alt else e


class RedactionFormsTests(unittest.TestCase):
    def assertGone(self, text, needle):
        out = G.redact(text, ENV)
        self.assertNotIn(needle, out, f"form survived redaction: {out!r}")
        return out

    def test_base64_every_alignment_standard_and_urlsafe(self):
        for k in range(3):
            for alt in (False, True):
                blob = _b64_embedded(SECRET, k, alt)
                out = G.redact("data:" + blob + " end", ENV)
                self.assertNotEqual(out, "data:" + blob + " end", f"k={k} alt={alt}")
                self.assertNotIn(blob[6:-6], out)

    def test_base64_line_wrapped(self):
        blob = base64.encodebytes(b"R" * 40 + SECRET.encode() + b"S" * 40).decode()  # 76-column wrapped
        out = G.redact(blob, ENV)
        self.assertNotEqual(out, blob)

    def test_url_hex_entity_unicode_and_case_forms(self):
        forms = [urllib.parse.quote(SECRET, safe=""), urllib.parse.quote_plus(SECRET),
                 "".join(f"%{b:02X}" for b in SECRET.encode()), SECRET.encode().hex(), SECRET.encode().hex().upper(),
                 "".join(f"\\x{b:02x}" for b in SECRET.encode()), html.escape(SECRET),
                 "".join(f"&#{ord(c)};" for c in SECRET), "".join(f"&#x{ord(c):x};" for c in SECRET),
                 "".join(f"\\u{ord(c):04x}" for c in SECRET), "".join(f"\\u{ord(c):04X}" for c in SECRET),
                 SECRET.upper(), SECRET.lower(), SECRET.swapcase()]
        for f in forms:
            self.assertGone("before " + f + " after", f)

    def test_non_ascii_json_escaped_form_rw02(self):
        sec = 'Pw"9é_needleQuoteX'
        env = {"Q_API_KEY": sec}
        for f in (json.dumps(sec, ensure_ascii=False)[1:-1], json.dumps(sec)[1:-1],
                  json.dumps(json.dumps(sec))[1:-1]):
            out = G.redact("x " + f + " y", env)
            self.assertNotIn(f, out)
            self.assertNotIn("needleQuote", out)

    def test_split_across_lines(self):
        for sep in ("\n", "\r\n", "\\n"):
            t = SECRET[:11] + sep + SECRET[11:]
            self.assertGone("a " + t + " b", SECRET[:11] + sep + SECRET[11:])

    def test_split_across_json_leaves(self):
        doc = {"a": [{"delta": SECRET[:9]}, {"delta": SECRET[9:]}], "n": 3}
        back = json.loads(G.dumps_redacted(doc, ENV))
        joined = "".join(d["delta"] for d in back["a"])
        self.assertNotIn(SECRET, joined)
        self.assertNotIn(SECRET[:9], joined)
        self.assertEqual(back["n"], 3)

    def test_split_across_ndjson_events(self):
        lines = "\n".join(json.dumps({"type": "delta", "text": p}) for p in (SECRET[:10], SECRET[10:]))
        out = G.redact_ndjson(lines, ENV)
        joined = "".join(json.loads(x)["text"] for x in out.split("\n"))
        self.assertNotIn(SECRET, joined)

    def test_secret_split_between_text_line_and_json_line(self):
        out = G.redact_ndjson(SECRET[:12] + "\n" + json.dumps({"t": SECRET[12:]}), ENV)
        self.assertNotIn(SECRET[:12], out)

    def test_list_lines_are_redacted_as_structures_rw03(self):
        env = {"NUM_API_KEY": "2000000000"}
        out = G.redact_ndjson("[2000000000]\n{\"n\": 2000000000}", env)
        self.assertEqual([json.loads(x) for x in out.split("\n")], [[2000000000], {"n": 2000000000}])

    def test_short_ordinary_session_values_are_not_secrets_f8(self):
        env = {"XDG_SESSION_TYPE": "wayland", "XDG_SESSION_DESKTOP": "ubuntu", "DESKTOP_SESSION": "ubuntu",
               "SSH_AUTH_SOCK": "/run/user/1000/keyring/ssh", "REAL_API_KEY": SECRET}
        out = G.redact("session wayland on ubuntu, secret " + SECRET, env)
        self.assertIn("wayland", out)
        self.assertIn("ubuntu", out)
        self.assertNotIn(SECRET, out)

    def test_benign_text_is_untouched(self):
        t = "the answer is 42; model deepseek-v4-flash; /usr/bin/timeout"
        self.assertEqual(G.redact(t, ENV), t)


class RedactionNeverRaisesTests(unittest.TestCase):
    def test_key_holding_a_secret_is_replaced_not_refused(self):
        back = json.loads(G.dumps_redacted({SECRET: 1, "x" + SECRET: 2, "ok": 3}, ENV))
        self.assertEqual(back["ok"], 3)
        self.assertEqual(sorted(v for k, v in back.items() if k != "ok"), [1, 2], "a value was dropped")
        self.assertFalse(any(SECRET in k for k in back))

    def test_awkward_values_never_raise(self):
        odd = {"nan": float("nan"), "inf": float("inf"), "surr": "a\udcff b", "path": pathlib.Path("/x"),
               "tuple": (1, 2), 7: "int key", "set": {1}, "bytes": b"\xff"}
        txt = G.dumps_redacted(odd, ENV)
        back = json.loads(txt)  # always valid JSON
        self.assertNotIn("_redaction_failed", back, "an awkward but harmless value must not lose the document")
        self.assertEqual((back["nan"], back["inf"], back["tuple"], back["7"]), ("nan", "inf", [1, 2], "int key"))
        self.assertIsInstance(G.redact_ndjson("\udcff\n{\"a\": 1}", ENV), str)
        self.assertIsInstance(G.redact(b"bytes" + SECRET.encode(), ENV), str)

    def test_unprovable_document_is_replaced_not_raised(self):
        # a document whose redacted form still leaks (redaction disabled) is never written: it is replaced
        orig = G.redact
        try:
            G.redact = lambda t, env=None: t
            txt = G.dumps_redacted({"v": SECRET}, ENV)
        finally:
            G.redact = orig
        self.assertNotIn(SECRET, txt)
        self.assertIn("_redaction_failed", json.loads(txt))

    def test_non_string_model_is_a_tier_refusal(self):
        for bad in ({"x": 1}, 7, ["m"]):
            with self.assertRaises(G.TierRefused, msg=repr(bad)):
                G.require_cheap(bad, ["m"])

    def test_settle_usage_never_raises_f9(self):
        class Boom:
            def __init__(self, exc):
                self.exc = exc

            def settle(self, *_a):
                raise self.exc
        prices = G.Prices({})
        for exc in (KeyError("k"), RuntimeError("r"), ArithmeticError("a"), MemoryError()):
            st = G.settle_usage(Boom(exc), prices, "c1", "m", (10, 1))
            self.assertFalse(st["settled"])
            self.assertIn(type(exc).__name__, st["cost_error"])


# ------------------------------------------------------------------ F-3: child credential environment allow-list
class ChildEnvAllowListTests(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="r6_"))

    def tearDown(self):
        shutil.rmtree(self.td, ignore_errors=True)

    def load(self, names):
        p = K.window_config(self.td, child_credential_env={"pi": names})
        return G.WindowConfig(json.loads(p.read_text()), p, True)

    def test_behaviour_changing_names_are_refused(self):
        for n in ("NODE_TLS_REJECT_UNAUTHORIZED", "SSLKEYLOGFILE", "SSH_AUTH_SOCK", "DBUS_SESSION_BUS_ADDRESS",
                  "XAUTHORITY", "NODE_OPTIONS", "GIT_ASKPASS", "HTTPS_PROXY", "PYTHONPATH", "SESSION_MANAGER",
                  "KRB5CCNAME", "NODE_AUTH_TOKEN", "LD_AUDIT", "GNUPGHOME", "SSL_CERT_FILE", "AUTH", "COOKIE_JAR"):
            with self.assertRaises(G.GuardRefused, msg=n):
                self.load([n])

    def test_credential_suffixed_names_are_accepted_and_passed(self):
        cfg = self.load(["DEEPSEEK_API_KEY", "XAI_API_KEY", "MOONSHOT_TOKEN"])
        env = G.child_env(cfg, "pi", False, base={"DEEPSEEK_API_KEY": "v1", "XAI_API_KEY": "v2",
                                                  "NODE_TLS_REJECT_UNAUTHORIZED": "0", "SSLKEYLOGFILE": "/tmp/k"})
        self.assertEqual(env["DEEPSEEK_API_KEY"], "v1")
        self.assertEqual(env["XAI_API_KEY"], "v2")
        self.assertNotIn("NODE_TLS_REJECT_UNAUTHORIZED", env)
        self.assertNotIn("SSLKEYLOGFILE", env)
        self.assertNotIn("MOONSHOT_TOKEN", env, "an absent variable is never invented")


# ------------------------------------------------------------------ F-5: the trust check reads the link itself
class TrustLinkTests(unittest.TestCase):
    def test_user_owned_symlink_to_a_root_tool_is_refused_rw05(self):
        tool = os.path.realpath("/usr/bin/env")
        root = os.stat(tool).st_uid
        if os.getuid() == root:
            self.skipTest("running as the tool owner: a user-owned link cannot be told apart")
        td = pathlib.Path(tempfile.mkdtemp(prefix="r6l_"))
        try:
            link = td / "env"
            link.symlink_to(tool)
            self.assertEqual(G.assert_trusted_tool(tool, root_uid=root), tool)  # positive control
            with self.assertRaises(G.GuardRefused):
                G.assert_trusted_tool(str(link), root_uid=root)
        finally:
            shutil.rmtree(td, ignore_errors=True)


# ------------------------------------------------------------------ F-4 / F-6 / F-7: holder attestation
class _Files(unittest.TestCase):
    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="r6h_"))

    def tearDown(self):
        for p in self.td.rglob("*"):
            try:
                p.chmod(0o700)
            except OSError:
                pass
        shutil.rmtree(self.td, ignore_errors=True)

    def file(self, name, text="#!/bin/sh\necho 1\n"):
        p = self.td / name
        p.write_text(text)
        p.chmod(0o755)
        return str(p)

    def unreadable(self, path):
        os.chmod(path, 0)
        try:
            open(path, "rb").close()
        except OSError:
            return
        self.skipTest("file stays readable (privileged uid): the unreadable branch cannot be exercised here")


class HolderUnreadableTests(_Files):
    def test_unreadable_native_holder_is_not_native_rw09(self):
        exe = self.file("agentbin")
        native = {exe: G.sha256_file(exe)}
        ep = {"remote": "192.0.2.10:443", "exe": exe}
        self.assertTrue(G.native_holder([ep], {"192.0.2.10"}, native)[0])  # positive control
        self.unreadable(exe)
        self.assertFalse(G.native_holder([ep], {"192.0.2.10"}, native)[0])

    def test_unreadable_attested_holder_is_refused_rw13(self):
        exe = self.file("agentbin")
        att = {exe: G.sha256_file(exe)}
        ep = {"remote": "192.0.2.10:443", "exe": exe}
        self.assertTrue(G.attest_holder(ep, att, {}, dict(att))[0])  # positive control
        self.unreadable(exe)
        ok, why = G.attest_holder(ep, att, {}, dict(att))
        self.assertFalse(ok)
        self.assertIn("unreadable", why)

    def test_unreadable_pinned_script_is_refused_rw14(self):
        node = self.file("node")
        script = self.file("cli.js", "console.log(1)\n")
        att, scr = {node: G.sha256_file(node)}, {script: G.sha256_file(script)}
        ep = {"remote": "192.0.2.10:443", "exe": node, "cmdline": ["node", script], "cwd": str(self.td)}
        self.assertTrue(G.attest_holder(ep, att, scr)[0])  # positive control
        self.unreadable(script)
        ok, why = G.attest_holder(ep, att, scr)
        self.assertFalse(ok)
        self.assertIn("unreadable", why)


class InterpreterFlagFamilyTests(_Files):
    def _ep(self, interp, *args):
        return {"remote": "192.0.2.10:443", "exe": interp, "cmdline": [os.path.basename(interp), *args],
                "cwd": str(self.td)}

    def test_flags_that_change_what_runs_fail_closed_f6(self):
        script = self.file("s.pl")
        for name, flag in (("bash", "-s"), ("perl", "-S"), ("ruby", "-S"), ("sh", "-s"), ("node", "-s"),
                           ("perl", "-s"), ("node", "-S")):
            interp = self.file(name)
            got, why = G.holder_script_detail(self._ep(interp, flag, script))
            self.assertIsNone(got, f"{name} {flag}: {why}")

    def test_python_no_argument_flags_still_skip(self):
        script = self.file("s.py")
        got, _ = G.holder_script_detail(self._ep(self.file("python3"), "-I", "-s", "-S", "-u", script))
        self.assertEqual(got, os.path.realpath(script))
        got, _ = G.holder_script_detail(self._ep(self.file("node"), "--no-warnings", script))
        self.assertEqual(got, os.path.realpath(script))


class InterpreterNeverNativeTests(_Files):
    def test_pinned_interpreter_running_inline_code_is_not_native_f7(self):
        node = self.file("node")
        pin = {node: G.sha256_file(node)}
        ep = {"remote": "192.0.2.10:443", "exe": node, "cmdline": ["node", "-e", "fetch(x)"], "cwd": str(self.td)}
        self.assertFalse(G.attest_holder(ep, dict(pin), {}, dict(pin))[0])
        self.assertFalse(G.native_holder([ep], {"192.0.2.10"}, dict(pin))[0])



# ------------------------------------------------------------------ F-4: every window-config refusal is executed
def _set(path, value):
    def f(d):
        cur = d
        for k in path[:-1]:
            cur = cur[k]
        if value is _DEL:
            del cur[path[-1]]
        else:
            cur[path[-1]] = value
        return d
    return f


_DEL = object()
_SHA = "0" * 64
# (case id, mutation of a valid hermetic config, hermetic, message fragment that names THIS guard)
SCHEMA_CASES = [
    ("not_object", lambda d: [d], True, "not an object"),
    ("window_id", _set(["window_id"], "x"), True, "window_id missing or malformed"),
    ("start_not_iso", _set(["start_utc"], "yesterday"), True, "start_utc: 'yesterday' is not an ISO timestamp"),
    ("start_naive", _set(["start_utc"], "2026-12-08T19:50:00"), True, "start_utc: '2026-12-08T19:50:00' has no time zone"),
    ("cap_nan", _set(["cap_usd"], "NaN"), True, "cap_usd: 'NaN' is not finite"),
    ("cap_bool", _set(["cap_usd"], True), True, "cap_usd: True is not a number"),
    ("cap_text", _set(["cap_usd"], "lots"), True, "cap_usd: 'lots' is not a decimal number"),
    ("cap_zero", _set(["cap_usd"], 0), True, "cap_usd: 0 must be > 0.0"),
    ("max_calls_frac", _set(["agent_max_calls", "pi"], 1.5), True, "agent_max_calls.pi: 1.5 is not an integer"),
    ("agent_caps_names", _set(["agent_caps_usd", "pi"], _DEL), True, "agent_caps_usd must name exactly"),
    ("max_calls_names", _set(["agent_max_calls", "x"], 1), True, "agent_max_calls must name exactly"),
    ("approved_names", _set(["approved_models"], []), True, "approved_models must name exactly"),
    ("providers_names", _set(["allowed_providers", "kimi"], _DEL), True, "allowed_providers must name exactly"),
    ("approved_type", _set(["approved_models", "pi"], "m"), True, "approved_models.pi must be a list of ids"),
    ("approved_fable", _set(["approved_models", "pi"], ["claude-fable-5"]), True, "approved_models.pi contains a fable id"),
    ("providers_type", _set(["allowed_providers", "pi"], "fakeprov"), True, "allowed_providers.pi must be a list"),
    ("endpoints_type", _set(["provider_endpoints"], ["127.0.0.1"]), True, "provider_endpoints must be an object"),
    ("endpoints_empty", _set(["provider_endpoints", "fakeprov"], []), True, "provider_endpoints.fakeprov must be a non-empty list"),
    ("endpoints_local_live", lambda d: d, False, "provider_endpoints.fakeprov names a loopback/private host"),
    ("provider_unmapped", _set(["allowed_providers", "pi"], ["nowhere"]), True, "provider nowhere of pi has no provider_endpoints entry"),
    ("proxies", _set(["registered_proxies_sha256"], ["xyz"]), True, "registered_proxies_sha256 must be a list"),
    ("evidence_relative", _set(["evidence_base"], "evidence"), True, "evidence_base must be an absolute path"),
    ("binaries_names", _set(["agent_binaries", "pi"], _DEL), True, "agent_binaries must name exactly"),
    ("binaries_keys", _set(["agent_binaries", "pi", "extra"], 1), True, "agent_binaries.pi has unknown or missing keys"),
    ("binaries_path", _set(["agent_binaries", "pi", "path"], 7), True, "agent_binaries.pi.path must be a string or null"),
    ("binaries_sha", _set(["agent_binaries", "pi", "sha256"], "abc"), True, "agent_binaries.pi.sha256 must be a sha256"),
    ("attested_type", _set(["agent_binaries", "pi", "attested_exes"], {}), True, "agent_binaries.pi.attested_exes must be a list"),
    ("attested_entry", _set(["agent_binaries", "pi", "attested_exes"], [{"path": "/x"}]), True,
     "agent_binaries.pi.attested_exes entries are"),
    ("scripts_type", _set(["agent_binaries", "pi", "attested_scripts"], {}), True,
     "agent_binaries.pi.attested_scripts must be a list"),
    ("scripts_entry", _set(["agent_binaries", "pi", "attested_scripts"], [{"path": "/x", "sha256": "no"}]), True,
     "agent_binaries.pi.attested_scripts entries are"),
    ("child_path", _set(["child_path"], ["relative"]), True, "child_path must be a non-empty list"),
    ("cred_names", _set(["child_credential_env", "pi"], _DEL), True, "child_credential_env must name exactly"),
    ("cred_syntax", _set(["child_credential_env", "pi"], ["lower_api_key"]), True,
     "child_credential_env.pi must be a list of variable names"),
    ("cred_reserved", _set(["child_credential_env", "pi"], ["LH_X_TOKEN"]), True,
     "child_credential_env.pi may not pass LH_X_TOKEN"),
    ("cred_claude_route", _set(["child_credential_env", "pi"], ["ANTHROPIC_API_KEY"]), True, "(Claude route)"),
    ("anchor_required", _set(["anchor_dir"], _DEL), True, "anchor_dir (absolute, outside the repo) is required"),
    ("anchor_in_evidence", None, True, "the anchor directory must be outside the evidence base"),
]


class WindowConfigSchemaTests(unittest.TestCase):
    """Every refusal of WindowConfig is executed once, on a config that differs from a valid one in ONE field, and
    the refusal message must name that field (a refusal raised by an EARLIER guard does not count)."""

    def setUp(self):
        self.td = pathlib.Path(tempfile.mkdtemp(prefix="r6s_"))
        self.base = json.loads(K.window_config(self.td).read_text())

    def tearDown(self):
        shutil.rmtree(self.td, ignore_errors=True)

    def test_positive_control_loads(self):
        self.assertEqual(G.WindowConfig(copy.deepcopy(self.base), "w", True).window_id, "hermetic-test-window")

    def test_every_schema_refusal_names_its_field(self):
        for cid, mut, hermetic, frag in SCHEMA_CASES:
            d = copy.deepcopy(self.base)
            if cid == "anchor_in_evidence":
                d["anchor_dir"] = d["evidence_base"] + "/anchors"
            else:
                d = mut(d)
            with self.subTest(cid):
                with self.assertRaises(G.GuardRefused) as cm:
                    G.WindowConfig(d, "w", hermetic)
                self.assertIn(frag, str(cm.exception))

    def test_live_anchor_dir_may_not_be_named(self):
        d = copy.deepcopy(self.base)
        d["provider_endpoints"] = {"fakeprov": ["8.8.8.8"], "kimi": ["8.8.8.8"], "anthropic": ["8.8.8.8"]}
        with self.assertRaises(G.GuardRefused) as cm:
            G.WindowConfig(d, "w", False)
        self.assertIn("anchor_dir is fixed in live mode", str(cm.exception))



# ------------------------------------------------------------------ F-4: the 21 guard sites the round-6 census left unreached
import datetime as _dt  # noqa: E402
import live_agent_harness as H  # noqa: E402
import live_model_matrix as M  # noqa: E402
import test_live_round5 as R5  # noqa: E402  (helpers only; its TestCase classes are NOT re-exported here)
from test_live_agent_harness import Round3Tests as _R3  # noqa: E402  (helpers only, deleted below)

_INPROC, _PREP = _R3._inproc, _R3._prep
del _R3  # a TestCase class left in this namespace would be collected and run a second time


class CensusGuardUnitTests(R5._TD):
    """One test per unreached guard site that needs no Run (live_guard.py and the model resolution)."""

    def test_fake_clock_advance_file_unreadable(self):  # live_guard: advance file is a directory
        d = self.td / "adv"
        d.mkdir()
        c = G.Clock(_dt.datetime(2026, 1, 1, tzinfo=_dt.timezone.utc), d)
        with self.assertRaises(G.GuardRefused) as cm:
            c.advanced()
        self.assertIn("fake-clock advance file unreadable", str(cm.exception))

    def test_fake_clock_missing_advance_file_is_zero(self):  # positive control of the test above
        c = G.Clock(_dt.datetime(2026, 1, 1, tzinfo=_dt.timezone.utc), self.td / "absent")
        self.assertEqual(c.advanced(), 0.0)

    def test_tool_not_on_clean_path_refused(self):
        with self.assertRaises(G.GuardRefused) as cm:
            G.tool_path("no-such-tool-lh6")
        self.assertIn("not found on", str(cm.exception))
        self.assertTrue(G.tool_path("sh").startswith("/"))  # positive control

    def test_window_config_unreadable_refused(self):
        d = self.td / "cfgdir"
        d.mkdir()
        with mock.patch.dict(os.environ, {"LH6_CFG": str(d)}):
            with self.assertRaises(G.GuardRefused) as cm:
                G.WindowConfig.load(True, "LH6_CFG")
        self.assertIn("cannot read window config", str(cm.exception))

    def test_secure_mkdir_over_a_file_refused(self):
        f = self.file("plain", "x")
        with self.assertRaises(G.GuardRefused) as cm:
            G.secure_mkdir(f)
        self.assertIn("is not a directory", str(cm.exception))
        self.assertTrue(G.secure_mkdir(self.td / "a" / "b").is_dir())  # positive control

    def test_price_table_not_an_object(self):
        with self.assertRaises(G.GuardRefused) as cm:
            G.Prices([])
        self.assertIn("price table is not an object", str(cm.exception))

    def test_price_row_not_an_object(self):
        with self.assertRaises(G.GuardRefused) as cm:
            G.Prices({"m": 1})
        self.assertIn("price row m is not an object", str(cm.exception))

    def _clean_env(self):
        e = mock.patch.dict(os.environ, {}, clear=False)
        e.start()
        self.addCleanup(e.stop)
        for k in [k for k in os.environ if k.startswith(("LH_", "LM_"))]:
            del os.environ[k]

    def test_kimi_config_unreadable_refused(self):
        self._clean_env()
        os.environ["LH_KIMI_HOME"] = str(self.td / "no_kimi_home")
        with self.assertRaises(G.GuardRefused) as cm:
            H.resolve_model("kimi", {"model_source": "kimi_config", "implied_provider": "kimi"}, True)
        self.assertIn("set LH_MODEL_KIMI", str(cm.exception))

    def test_unknown_model_source_refused(self):
        self._clean_env()
        with self.assertRaises(G.GuardRefused) as cm:
            H.resolve_model("pi", {"model_source": "bogus", "implied_provider": "x"}, True)
        self.assertIn("unknown model_source bogus", str(cm.exception))

    def test_model_json_unreadable_refused(self):
        with self.assertRaises(G.GuardRefused) as cm:
            H._read_json(self.td / "absent.json")
        self.assertIn("cannot read model from", str(cm.exception))

    def test_model_json_not_an_object_refused(self):
        with self.assertRaises(G.GuardRefused) as cm:
            H._read_json(self.file("list.json", "[1, 2]"))
        self.assertIn("is not a JSON object", str(cm.exception))
        self.assertEqual(H._read_json(self.file("ok.json", '{"a": 1}')), {"a": 1})  # positive control


class CensusLiveInitTests(R5._TD):
    """Live-mode refusals reached without any live effect (every later step is patched to a sentinel)."""

    def setUp(self):
        super().setUp()
        self.cfg = G.WindowConfig(R5.TG.cfg_dict(self.td), "unit", True)
        e = mock.patch.dict(os.environ, {}, clear=False)
        e.start()
        self.addCleanup(e.stop)
        for k in [k for k in os.environ if k.startswith(("LH_", "LM_", "LIVE_", "HELIX_ALLOW"))]:
            del os.environ[k]

    def test_harness_live_refuses_a_fake_clock(self):
        os.environ["LH_FAKE_NOW_UTC"] = "2026-01-01T00:00:00Z"
        with mock.patch.object(G, "live_env_refusals", return_value=[]), \
                mock.patch.object(G.WindowConfig, "load", side_effect=R5._Sentinel("reached the config")), \
                mock.patch("sys.stderr") as err, self.assertRaises(SystemExit) as cm:
            H.Run(R5._args())
        self.assertEqual(cm.exception.code, 3)
        self.assertIn("LH_FAKE_NOW_UTC is set in live mode", "".join(c.args[0] for c in err.write.call_args_list))

    def test_matrix_live_refuses_a_fake_clock(self):
        os.environ["LM_FAKE_NOW_UTC"] = "2026-01-01T00:00:00Z"
        with mock.patch.object(G, "live_env_refusals", return_value=[]), \
                mock.patch.object(G.WindowConfig, "load", side_effect=R5._Sentinel("reached the config")), \
                self.assertRaises(G.GuardRefused) as cm:
            M.setup()
        self.assertIn("LM_FAKE_NOW_UTC set outside", str(cm.exception))


class CensusRunTests(HarnessCase):
    """In-process hermetic Run: the per-agent BLIND/SKIP sites and the run-level refusals."""

    def _in(self, body, **kw):
        return _INPROC(self, self.env(FAKE_AGENT="pi", **kw), body)

    def test_run_directory_collision_refused(self):  # the fake clock is fixed, so a second Run collides
        def body(H, run):
            with mock.patch("sys.stderr") as err, self.assertRaises(SystemExit) as cm:
                H.Run(H.parse_args(["--agents", "pi", "--hermetic-test"]))
            return cm.exception.code, "".join(c.args[0] for c in err.write.call_args_list)
        code, msg = self._in(body)
        self.assertEqual(code, 3)
        self.assertIn("already exists", msg)

    def test_live_binary_not_declared_is_skip(self):
        def body(H, run):
            run.hermetic = False
            run.cfg.binaries["pi"]["path"] = None
            with self.assertRaises(H._Verdict) as cm:
                run.resolve_bin("pi", run.specs["pi"])
            return cm.exception
        e = self._in(body)
        self.assertEqual(e.v, "SKIP", e.why)
        self.assertIn("binary_not_declared", e.why)

    def test_binary_absent_is_skip(self):
        def body(H, run):
            with self.assertRaises(H._Verdict) as cm:
                run.resolve_bin("pi", run.specs["pi"])
            return cm.exception
        e = self._in(body, LH_PI_BIN=str(self.td / "no_such_agent"))
        self.assertEqual(e.v, "SKIP", e.why)
        self.assertIn("binary_absent", e.why)

    def test_binary_unpinnable_is_blind(self):
        def body(H, run):
            with mock.patch.object(G, "pin_file", side_effect=PermissionError("x")), \
                    self.assertRaises(H._Verdict) as cm:
                run.resolve_bin("pi", run.specs["pi"])
            return cm.exception
        e = self._in(body)
        self.assertEqual(e.v, "BLIND", e.why)
        self.assertIn("cannot be opened for pinning", e.why)

    def test_help_preflight_that_cannot_start_is_blind(self):
        def body(H, run):
            b = run.resolve_bin("pi", run.specs["pi"])
            with mock.patch.object(H.subprocess, "run", side_effect=OSError("x")), \
                    self.assertRaises(H._Verdict) as cm:
                run.help_tokens(b, run.specs["pi"])
            return cm.exception
        e = self._in(body)
        self.assertEqual(e.v, "BLIND", e.why)
        self.assertIn("help preflight could not run", e.why)

    def test_scratch_collision_is_blind(self):
        def body(H, run):
            run.scratch_dir("pi", 1)
            with self.assertRaises(H._Verdict) as cm:
                run.scratch_dir("pi", 1)
            return cm.exception
        e = self._in(body)
        self.assertEqual(e.v, "BLIND", e.why)
        self.assertIn("already exists", e.why)

    def test_authentication_refusal_is_blocked_auth(self):
        def body(H, run):
            spec, b, argv = _PREP(run)
            sd = run.scratch_dir("pi", 1)
            rec = run.base_record("pi", spec, 1, argv, "fake-model-flash", sd)
            run.call("pi", spec, 1, b, argv, "fake-model-flash", sd, rec)
            return run.evaluate("pi", rec, "HTTP 401 Unauthorized: token expired", {"127.0.0.1"})
        v, why = self._in(body, FAKE_PI_TEXT="no answer")
        self.assertEqual(v, "BLOCKED_AUTH", why)

    def test_wrong_answer_without_auth_text_is_fail(self):  # negative control of the test above
        def body(H, run):
            spec, b, argv = _PREP(run)
            sd = run.scratch_dir("pi", 1)
            rec = run.base_record("pi", spec, 1, argv, "fake-model-flash", sd)
            run.call("pi", spec, 1, b, argv, "fake-model-flash", sd, rec)
            return run.evaluate("pi", rec, "plain failure text", {"127.0.0.1"})
        v, why = self._in(body, FAKE_PI_TEXT="no answer")
        self.assertEqual(v, "FAIL", why)

    def test_empty_model_id_is_blind(self):
        def body(H, run):
            with mock.patch.object(H, "resolve_model", return_value=("fakeprov", "", "unit")):
                return run.agent("pi")
        res = self._in(body)
        self.assertEqual(res.get("verdict"), "BLIND", res)
        self.assertIn("no model id found", json.dumps(res))

    def test_unknown_agent_refused(self):
        def body(H, run):
            run.a.agents = "pi,bogus"
            with mock.patch("sys.stderr") as err, self.assertRaises(SystemExit) as cm:
                run.main()
            return cm.exception.code, "".join(c.args[0] for c in err.write.call_args_list)
        code, msg = self._in(body)
        self.assertEqual(code, 3)
        self.assertIn("unknown agent 'bogus'", msg)
        self.assertEqual(self.invocations(), 0)  # refused before any agent ran

    def test_unexpected_fault_outside_a_call_is_blind_and_next_agent_runs(self):  # F-1, kills E04
        seen = []

        def body(H, run):
            def fake_agent(name):
                seen.append(name)
                if name == "pi":
                    raise RuntimeError("unexpected fault outside a call")
                return {"agent": name, "verdict": "SKIP", "reason": "unit", "calls": [], "repeats_done": 0}
            run.agent = fake_agent
            run.a.agents = "pi,kimi"
            with mock.patch("sys.stdout"):
                run.main()
            return json.loads((run.run_dir / "summary.json").read_text())
        s = self._in(body)
        self.assertEqual(seen, ["pi", "kimi"], "the fault of the first agent stopped the next one")
        self.assertEqual(s["agents"]["pi"]["verdict"], "BLIND")
        self.assertIn("RuntimeError", s["agents"]["pi"]["reason"])
        self.assertEqual(s["agents"]["kimi"]["verdict"], "SKIP")

if __name__ == "__main__":
    unittest.main()


# ------------------------------------------------------------------ F-1 (class completion): envelope gaps found by the
# author while finishing the structural replacement (not reviewer findings). Invariant: every ledger reservation has
# exactly one settle, and every provider-controlled fault after a sent call is BLIND with its record and document.
class EnvelopeGapHarnessTests(HarnessCase):
    def _main(self, patch):
        def body(H, run):
            patch(run)
            return run.main()
        return _INPROC(self, self.env(FAKE_AGENT="pi"), body)

    def _assert_every_reserve_settled(self):
        res, st = len(self.rows("reserve")), len(self.rows("settle"))
        self.assertEqual(res, st, f"{res} reservations but {st} settles: a reserved call was left unsettled")

    def test_non_dict_identity_still_settles_and_records(self):
        # a fault in the settle preamble itself (identity is not a mapping): round 6 raised before settle_usage
        def patch(run):
            orig = run.call

            def call(*a):
                err = orig(*a)
                a[-1]["identity"] = ["not", "a", "mapping"]
                return err
            run.call = call
        code = self._main(patch)
        self.assertEqual(code, 2)
        self.assertGreaterEqual(len(self.rows("reserve")), 1)
        self._assert_every_reserve_settled()
        rec = self.call_json("pi", 1)
        self.assertEqual(rec["verdict"], "BLIND")
        self.assertTrue(rec["cost"]["settled"])

    def test_record_construction_fault_leaves_no_unsettled_reservation(self):
        # the record is built BEFORE the reservation: a fault there reserves nothing (round 6 reserved first)
        def patch(run):
            def boom(*a):
                raise RuntimeError("record construction fault")
            run.base_record = boom
        code = self._main(patch)
        self.assertEqual(code, 2)
        self._assert_every_reserve_settled()
        self.assertEqual(self.summary()["agents"]["pi"]["verdict"], "BLIND")


class EnvelopeGapMatrixTests(LMCase):
    def _blind_with_document(self, patch):
        r = self.run_lm(LM_PROXY_KEY="proxyKeyValue_abcdef", FAKE_BODY_PATCH_JSON=json.dumps(patch))
        _no_traceback(self, r)
        self.assertEqual(r.returncode, 2, r.stderr[-800:])
        self.assertEqual(len(self.rows("settle")), 1)
        rec = self.doc()["records"][0]
        self.assertEqual(rec["verdict"], "BLIND")
        self.assertIn("post_call_error", rec["iterations"][0])

    def test_object_error_type_is_blind_with_document(self):  # round 6: set(errs) raised TypeError after settle
        self._blind_with_document({"error": {"type": {"nested": 1}}})

    def test_object_response_id_is_blind(self):  # a non-string id is never response-id evidence
        self._blind_with_document({"id": {"x": 1}})

    def test_string_fields_positive_control(self):
        r = self.run_lm(LM_PROXY_KEY="proxyKeyValue_abcdef", FAKE_BODY_PATCH_JSON=json.dumps({"id": "msg_ok"}))
        _no_traceback(self, r)
        rec = self.doc()["records"][0]
        self.assertNotIn("post_call_error", rec["iterations"][0])
        self.assertNotEqual(rec["verdict"], "BLIND")
