"""Chaos proof of the HTTPS transport's error identity -- every branch the contract claims, positive and NEGATIVE.

Purpose:
  Proves the behaviours `scripts/issue_sync/adapters/base.py` claims, against a REAL loopback TLS stub
  server and the REAL `urllib` stack (no fake opener, no mocked socket), so a branch cannot pass because
  the stub always answers the happy path (anchor 11.4.289, 11.4.201(1)). Proved here: `non_https_refused`
  with no request at all, `redirect_refused` with the redirect NEVER followed, retry on 429 always and on
  403 ONLY when `Retry-After` allows it, `network_ambiguous_write` on a POST whose send state is unknown
  with NO retry, `malformed_body` on a 2xx that is not JSON with NO retry, a bounded retry budget that
  ends in the distinct `rate_limited` identity, and 5xx returned as a status rather than retried.
  Chaos injected: connection refused, timeout mid-request, connection closed mid-request, truncated
  body, a garbage status line, 3xx (including a loop), 429 with and without `Retry-After`, 403 with and
  without it, and 5xx.

Usage:
  `python3 scripts/issue_sync/tests/test_transport_chaos.py` (or through `scripts/run_full_suite.sh`).
  No arguments, no options. Skips (reported as SKIP, never PASS) when `openssl` is absent, because the
  stub's TLS leg is part of the proof.

Inputs:
  Nothing external: a self-signed certificate is generated into a temporary directory and trusted only
  for the lifetime of this process (`SSL_CERT_FILE`); the token is a fixture literal, never a real one.

Outputs:
  `unittest`'s report; exit 0 only when every case passes. Each case asserts an EXACT error identity
  (`AdapterError.code`) or an exact returned `(status, headers, json)` triple.

Side-effects:
  Two loopback listeners on ephemeral ports inside this process, plus one temporary directory holding
  the key and certificate (removed at exit). No outbound network, no host state, no real credential.

Dependencies:
  Python standard library plus the `openssl` binary (certificate generation only).

Cross-references:
  docs/scripts/test_transport_chaos.md; docs/scripts/base.md; Constitution.md 11.4.289, 11.4.201,
  11.4.10, 11.4.50 and 11.4.300(G).
"""
import contextlib
import hashlib
import http.server
import os
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from typing import Any, cast

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync.adapters import base

TOKEN = "fixture-" + "token-chaos-0123456789"
_STATE: dict[str, Any] = {"dir": None, "cert": None, "key": None}


def _make_cert(d: str) -> tuple[str, str] | tuple[None, None]:
    """One self-signed certificate for 127.0.0.1 written into `d`; (None, None) when openssl cannot make one."""
    cert, key = os.path.join(d, "cert.pem"), os.path.join(d, "key.pem")
    try:
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", cert,
                        "-days", "1", "-subj", "/CN=127.0.0.1",
                        "-addext", "subjectAltName=IP:127.0.0.1"], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None, None
    return cert, key


def setUpModule():
    if not shutil.which("openssl"):
        raise unittest.SkipTest("openssl absent: the loopback TLS stub cannot be created (SKIP, never PASS)")
    d = tempfile.mkdtemp(prefix="jev-chaos-")
    cert, key = _make_cert(d)
    if cert is None or key is None:
        shutil.rmtree(d, ignore_errors=True)
        raise unittest.SkipTest("openssl could not generate a certificate: SKIP, never PASS")
    _STATE.update({"dir": d, "cert": cert, "key": key})
    # The REAL urllib default context reads SSL_CERT_FILE at connect time, so the stub is trusted for this
    # process only and certificate verification stays ON (CERT_NONE anywhere would make the TLS leg prove nothing).
    os.environ["SSL_CERT_FILE"] = cert


def tearDownModule():
    if _STATE["dir"]:
        shutil.rmtree(_STATE["dir"], ignore_errors=True)


class _Handler(http.server.BaseHTTPRequestHandler):
    """Answers the step the test declared for THIS hit, so a retry is visible as a second hit."""
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        pass

    def _serve(self):
        srv = cast("_Stub", self.server)
        with srv.lock:
            srv.hits.append({"method": self.command, "path": self.path,
                             "headers": {k.lower(): v for k, v in self.headers.items()}})
            i = len(srv.hits) - 1
            if i < len(srv.plan):
                step = srv.plan[i]
            elif srv.plan and srv.repeat_last:
                step = srv.plan[-1]
            else:
                step = srv.default
        if step.get("stall"):
            time.sleep(step["stall"])
        if step.get("close"):   # the connection dies with no response at all
            self.close_connection = True
            with contextlib.suppress(OSError):
                self.connection.close()
            return
        if "raw" in step:       # a garbage status line: not HTTP at all
            with contextlib.suppress(OSError):
                self.wfile.write(step["raw"])
                self.wfile.flush()
            self.close_connection = True
            with contextlib.suppress(OSError):
                self.connection.close()
            return
        body = step.get("body", b"")
        self.send_response(step.get("status", 200))
        for k, v in (step.get("headers") or {}).items():
            self.send_header(k, v)
        if step.get("truncate"):
            # A declared Content-Length far beyond the bytes actually written: the client's read() must raise.
            self.send_header("Content-Length", str(step.get("declared", 1000)))
            self.end_headers()
            with contextlib.suppress(OSError):
                self.wfile.write(body)
                self.wfile.flush()
            self.close_connection = True
            with contextlib.suppress(OSError):
                self.connection.close()
            return
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            with contextlib.suppress(OSError):
                self.wfile.write(body)

    do_GET = _serve
    do_POST = _serve
    do_PUT = _serve
    do_DELETE = _serve


class _Stub(http.server.ThreadingHTTPServer):
    daemon_threads = True
    plan: list[dict[str, Any]]
    hits: list[dict[str, Any]]
    default: dict[str, Any]
    repeat_last: bool
    lock: threading.Lock

    def __init__(self, tls: bool):
        super().__init__(("127.0.0.1", 0), _Handler)
        self.plan, self.hits, self.default, self.repeat_last = [], [], {"status": 200, "body": b"{}"}, False
        self.lock = threading.Lock()
        if tls:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(_STATE["cert"], _STATE["key"])
            self.socket = ctx.wrap_socket(self.socket, server_side=True)

    def start(self) -> "_Stub":
        threading.Thread(target=self.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        return self

    def url(self, path: str = "/") -> str:
        return f"https://127.0.0.1:{self.server_address[1]}{path}"

    def stop(self):
        self.shutdown()
        self.server_close()


class TransportChaos(unittest.TestCase):
    srv: _Stub
    evil: _Stub

    @classmethod
    def setUpClass(cls):
        cls.srv = _Stub(tls=True).start()      # the endpoint under test
        cls.evil = _Stub(tls=True).start()     # the redirect destination: it must NEVER be reached

    @classmethod
    def tearDownClass(cls):
        cls.srv.stop()
        cls.evil.stop()

    def setUp(self):
        self.reset()

    def reset(self):
        for s in (self.srv, self.evil):
            with s.lock:
                s.plan, s.hits, s.repeat_last = [], [], False
        self.sleeps: list[float] = []

    def transport(self, **kw: Any) -> base.HttpTransport:
        opts: dict[str, Any] = {"min_interval": 0, "max_retries": 4, "timeout": 2, "sleep": self.sleeps.append}
        opts.update(kw)
        return base.HttpTransport(TOKEN, **opts)

    def plan(self, *steps: dict[str, Any], repeat_last: bool = False):
        self.srv.plan = list(steps)
        self.srv.repeat_last = repeat_last

    def hits(self) -> list[dict[str, Any]]:
        with self.srv.lock:
            return list(self.srv.hits)

    # ---- 1. non_https_refused: refused BEFORE any token exists on the wire -----------------------------------
    # oracle: SPECIFIED (code non_https_refused, zero stub hits and zero sleeps are hand-stated from the https-only rule; the stub server records real socket hits independently of the transport)
    def test_non_https_refused_with_no_request_at_all(self):
        t = self.transport()
        with self.assertRaises(base.AdapterError) as c:
            t("GET", self.srv.url().replace("https://", "http://"), {}, None)
        self.assertEqual(c.exception.code, "non_https_refused")
        self.assertEqual(self.hits(), [], "a plain-http URL must not reach the socket at all")
        self.assertEqual(self.sleeps, [], "a refused URL is not a retryable condition")

    # oracle: SPECIFIED (control needle: the stub-observed Authorization header must equal "Bearer " + the fixture token, hand-stated literal)
    def test_token_needle_is_live_on_the_https_path(self):
        # CONTROL NEEDLE (11.4.273): the header assertion below is only meaningful if the same instrument can SEE
        # the token on a request that does go out. Without this, "the token was not observed" proves nothing.
        self.plan({"status": 200, "body": b"{}"})
        self.assertEqual(self.transport()("GET", self.srv.url(), {}, None)[0], 200)
        self.assertEqual(self.hits()[0]["headers"].get("authorization"), "Bearer " + TOKEN)

    # ---- 2. redirect_refused: a 3xx is never followed, so the token cannot travel to the target -----------------
    # oracle: SPECIFIED (code redirect_refused, status 302, exactly one hit and no hit on the second server are hand-stated; both servers count hits themselves)
    def test_redirect_refused_and_never_followed(self):
        self.plan({"status": 302, "headers": {"Location": self.evil.url("/steal")}})
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual(c.exception.code, "redirect_refused")
        self.assertEqual(c.exception.status, 302)
        self.assertEqual(len(self.hits()), 1, "a redirect is refused, never retried")
        self.assertEqual(self.hits()[0]["headers"].get("authorization"), "Bearer " + TOKEN,
                         "the refused request DID carry the token: the destination must never see it")
        self.assertEqual(self.evil.hits, [], "the redirect destination must receive nothing")

    # oracle: SPECIFIED (redirect_refused and one hit for a self-redirecting 307 are hand-stated; the stub counts hits)
    def test_redirect_loop_is_refused_on_the_first_hop(self):
        self.plan({"status": 307, "headers": {"Location": self.srv.url("/loop")}, "body": b""}, repeat_last=True)
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("GET", self.srv.url("/loop"), {}, None)
        self.assertEqual(c.exception.code, "redirect_refused")
        self.assertEqual(len(self.hits()), 1, "a 3xx loop must terminate at the first hop, not spin")

    # ---- 3. retry on 429 (always) and on 403 ONLY when Retry-After allows it -----------------------------------
    # oracle: SPECIFIED ((200, {"ok":1}), two hits and a single sleep of 0.0 are hand-stated from the Retry-After: 0 the stub sends)
    def test_429_retried_honouring_retry_after(self):
        self.plan({"status": 429, "headers": {"Retry-After": "0"}}, {"status": 200, "body": b'{"ok":1}'})
        st, _h, js = self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual((st, js), (200, {"ok": 1}))
        self.assertEqual(len(self.hits()), 2, "429 is retried")
        self.assertEqual(self.sleeps, [0.0], "the server's Retry-After: 0 is honoured, not replaced by a backoff")

    # oracle: SPECIFIED (two hits and a 1.0s backoff (2**0) are hand-stated from the documented backoff rule)
    def test_429_without_retry_after_still_retried_with_backoff(self):
        self.plan({"status": 429}, {"status": 200, "body": b"{}"})
        self.assertEqual(self.transport()("GET", self.srv.url(), {}, None)[0], 200)
        self.assertEqual(len(self.hits()), 2)
        self.assertEqual(self.sleeps, [1.0], "no Retry-After falls back to 2**0")

    # oracle: SPECIFIED (two hits and sleep [0.0] for a 403 carrying Retry-After are hand-stated)
    def test_403_with_retry_after_is_retried(self):
        self.plan({"status": 403, "headers": {"Retry-After": "0"}}, {"status": 200, "body": b"{}"})
        self.assertEqual(self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})[0], 200)
        self.assertEqual(len(self.hits()), 2)
        self.assertEqual(self.sleeps, [0.0])

    # oracle: SPECIFIED (status 403 with the stub JSON body, exactly one hit and no sleeps are hand-stated)
    def test_403_without_retry_after_is_NOT_retried(self):
        self.plan({"status": 403, "body": b'{"message":"secondary rate limit"}'})
        st, _h, js = self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual((st, js), (403, {"message": "secondary rate limit"}))
        self.assertEqual(len(self.hits()), 1, "a 403 with no Retry-After is a decision, not a retryable transient")
        self.assertEqual(self.sleeps, [])

    # ---- 4. bounded retries, then the DISTINCT terminal identity ----------------------------------------------
    # oracle: SPECIFIED (code rate_limited (from docs/scripts/base.md), status 429 and max_retries+1=3 hits are hand-stated)
    def test_bounded_retries_end_in_rate_limited(self):
        self.plan({"status": 429, "headers": {"Retry-After": "0"}}, repeat_last=True)
        with self.assertRaises(base.AdapterError) as c:
            self.transport(max_retries=2)("GET", self.srv.url(), {}, None)
        self.assertEqual(c.exception.code, "rate_limited",
                         "docs/scripts/base.md: after the retries are spent the error is rate_limited")
        self.assertEqual(c.exception.status, 429)
        self.assertEqual(len(self.hits()), 3, "exactly max_retries+1 attempts, no more")

    # ---- 5. network_ambiguous_write: a POST that may have landed is NEVER blindly retried ---------------------
    # oracle: SPECIFIED (network_ambiguous_write and exactly one hit for a stalled POST are hand-stated; the stub counts hits)
    def test_post_is_not_retried_when_the_response_dies_mid_request(self):
        self.plan({"stall": 0.8}, {"status": 200, "body": b"{}"})
        with self.assertRaises(base.AdapterError) as c:
            self.transport(timeout=0.3)("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual(c.exception.code, "network_ambiguous_write")
        self.assertEqual(len(self.hits()), 1, "an ambiguous create must not be re-sent")

    # oracle: SPECIFIED (network_ambiguous_write and one hit for a connection closed with no reply are hand-stated)
    def test_post_is_not_retried_when_the_connection_closes_without_a_response(self):
        self.plan({"close": True}, {"status": 200, "body": b"{}"})
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual(c.exception.code, "network_ambiguous_write")
        self.assertEqual(len(self.hits()), 1)

    # oracle: SPECIFIED (a network_* code other than ambiguous-write and at least two stub hits for a stalled GET are hand-stated)
    def test_get_is_retried_after_a_timeout_then_reported_as_a_transport_failure(self):
        self.plan({"stall": 0.8}, repeat_last=True)
        with self.assertRaises(base.AdapterError) as c:
            self.transport(timeout=0.3, max_retries=1)("GET", self.srv.url(), {}, None)
        self.assertTrue(c.exception.code.startswith("network_"), c.exception.code)
        self.assertNotEqual(c.exception.code, "network_ambiguous_write", "only a write is ambiguous")
        self.assertGreaterEqual(len(self.hits()), 2, "a GET is retried inside the budget")

    # oracle: SPECIFIED (a network_* non-ambiguous code and exactly one backoff sleep for a really refused connection are hand-stated)
    def test_post_connection_refused_is_presend_and_may_be_retried(self):
        # The complement of the ambiguity rule: refused BEFORE any byte left is provably not a landed write, so the
        # retry budget applies to a POST too. Closing the listener is the only honest way to produce a refused connect.
        s = _Stub(tls=False)
        port = s.server_address[1]
        s.server_close()
        with self.assertRaises(base.AdapterError) as c:
            self.transport(max_retries=1)("POST", f"https://127.0.0.1:{port}/x", {}, {"t": 1})
        self.assertTrue(c.exception.code.startswith("network_"), c.exception.code)
        self.assertNotEqual(c.exception.code, "network_ambiguous_write",
                            "a pre-send refusal cannot have created the issue, so it is not ambiguous")
        self.assertEqual(len(self.sleeps), 1, "one backoff sleep: the budget was used")

    # ---- 6. malformed / truncated / non-HTTP bodies: a possible write, never success, never retried -----------
    # oracle: SPECIFIED (malformed_body, status 201 and one hit are hand-stated for a non-JSON 201)
    def test_malformed_body_on_2xx_is_never_success_and_never_retried(self):
        self.plan({"status": 201, "body": b"not json at all"})
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual(c.exception.code, "malformed_body")
        self.assertEqual(c.exception.status, 201)
        self.assertEqual(len(self.hits()), 1, "the create may have landed: retrying would duplicate it")

    # oracle: INVARIANT (never-raw-exception property: a truncated create body must surface only an AdapterError from the documented vocabulary and never be re-sent (one hit))
    def test_truncated_2xx_body_is_a_transport_class_error_never_a_success(self):
        # A declared Content-Length the server never satisfies: the read() raises http.client.IncompleteRead. The write
        # may have landed, so the identity must stay inside the transport's documented vocabulary -- never a RAW
        # http.client exception escaping to the caller, never a silent success, never a retry.
        self.plan({"status": 201, "truncate": True, "declared": 900, "body": b'{"number":'})
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertIn(c.exception.code, ("malformed_body", "network_ambiguous_write"))
        self.assertEqual(len(self.hits()), 1, "a truncated create is never re-sent")

    # oracle: SPECIFIED (network_ambiguous_write and one hit for a non-HTTP reply to a POST are hand-stated)
    def test_garbage_status_line_on_a_post_is_not_retried(self):
        self.plan({"raw": b"NOT-HTTP/9.9 garbage\r\n\r\n"}, {"status": 200, "body": b"{}"})
        with self.assertRaises(base.AdapterError) as c:
            self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual(c.exception.code, "network_ambiguous_write",
                         "bytes were sent and the reply is unusable: the create may have landed")
        self.assertEqual(len(self.hits()), 1)

    # oracle: SPECIFIED (a network_* code and two hits for a non-HTTP reply to a GET are hand-stated)
    def test_garbage_status_line_on_a_get_is_retried_then_terminal(self):
        self.plan({"raw": b"NOT-HTTP/9.9 garbage\r\n\r\n"}, repeat_last=True)
        with self.assertRaises(base.AdapterError) as c:
            self.transport(max_retries=1)("GET", self.srv.url(), {}, None)
        self.assertTrue(c.exception.code.startswith("network_"), c.exception.code)
        self.assertEqual(len(self.hits()), 2, "a read is safe to retry")

    # ---- 7. 5xx is a status, not a retry --------------------------------------------------------------------
    # oracle: SPECIFIED ((502, None) and one hit are hand-stated: 5xx is not in the retry set)
    def test_5xx_is_returned_as_a_status_and_not_retried(self):
        self.plan({"status": 502, "body": b"<html>bad gateway</html>"})
        st, _h, js = self.transport()("POST", self.srv.url("/issues"), {}, {"title": "t"})
        self.assertEqual((st, js), (502, None), "a non-JSON error body is carried as None, not raised")
        self.assertEqual(len(self.hits()), 1, "5xx is not in the retry set")

    # ---- 8. determinism: the same chaos matrix over 3 independent runs (§11.4.50) ----------------------------
    # oracle: INVARIANT (determinism invariant (11.4.50): the sha256 of the observed outcomes of the same chaos matrix must be identical over three independent runs)
    def test_chaos_matrix_is_deterministic_across_three_runs(self):
        matrix = [
            ("post-ambiguous", "POST", {"stall": 0.8}, 0.3, 4),
            ("post-malformed", "POST", {"status": 201, "body": b"oops"}, 2, 4),
            ("get-429-then-ok", "GET", {"status": 429, "headers": {"Retry-After": "0"}}, 2, 1),
            ("post-403-no-header", "POST", {"status": 403, "body": b"{}"}, 2, 4),
            ("get-502", "GET", {"status": 502}, 2, 4),
        ]
        runs = []
        for _run in range(3):
            seen = []
            for name, method, step, timeout, retries in matrix:
                self.reset()
                self.plan(step, {"status": 200, "body": b"{}"})
                try:
                    st, _h, _j = self.transport(timeout=timeout, max_retries=retries)(
                        method, self.srv.url("/x"), {}, {"t": 1} if method == "POST" else None)
                    out = f"status={st}"
                except base.AdapterError as e:
                    out = f"error={e.code}/{e.status}"
                seen.append(f"{name}:{out}:hits={len(self.hits())}:sleeps={len(self.sleeps)}")
            runs.append((hashlib.sha256("\n".join(seen).encode()).hexdigest(), seen))
        self.assertEqual(len({d for d, _s in runs}), 1,
                         f"the chaos matrix must produce one identical result every run; runs={[s for _d, s in runs]!r}")


if __name__ == "__main__":
    unittest.main()
