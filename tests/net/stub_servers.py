#!/usr/bin/env python3
"""stub_servers.py -- CONTROLLED HTTP servers for tests/net/test_capability_matrix.sh

Purpose
-------
CON-646. The capability matrix decides four things from live responses:
alt-svc advertisement, whether Brotli was really honoured, whether zstd was
honoured, and whether an HTTP/3 attempt is usable. To prove the DETECTOR is
right, each of those facts has to be produced deliberately and in isolation --
a public endpoint cannot be asked to stop honouring Brotli, and waiting for a
CDN to change is not a test.

These are therefore not mocks of the system under test: the script under test
(scripts/net/capability_matrix.sh) is unmodified and makes REAL HTTP requests
over a real TCP socket to a real server process; only the ANNOUNCEMENTS
(alt-svc, content-encoding) are controlled. That is a fixture INPUT
(§11.4.289(C)(3)), not a test double standing in for the thing being measured.

Behaviours, one per server
--------------------------
  br        honours Accept-Encoding: br     -> content-encoding: br
  gzip      honours gzip only, ignores br   -> content-encoding: gzip
  plain     honours nothing, no alt-svc     -> identity, tiny body
  liar      advertises alt-svc h3 but has NO QUIC listener (UDP/443 closed)
  cookie    honours gzip AND returns Set-Cookie + a fake bearer token, so the
            redaction rule can be proven by inspecting the evidence file

Usage
-----
    python3 stub_servers.py --port 0 --mode br [--body-bytes N]
    # prints one line "PORT=<n>" then serves until SIGTERM

Outputs
-------
    stdout: "PORT=<n>" once, then nothing
    exit:   0 on SIGTERM; 2 on usage error

Side-effects
------------
    Binds one loopback TCP port. Writes nothing.

Dependencies
------------
    python3 >= 3.9. `brotli` module is required only for --mode br (the test
    SKIPs the br case with a reason when it is absent, never fakes it).

Cross-references
----------------
    tests/net/test_capability_matrix.sh
    scripts/net/capability_matrix.sh
    §11.4.201 (the detector must be proven able to fire) / §11.4.289(C)(3)

Last verified: 2026-12-04
"""

import argparse
import gzip
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

try:
    import brotli  # optional: only the br fixture needs it
except ModuleNotFoundError:  # pragma: no cover - environment dependent
    brotli = None

# A body large enough that any of the three codings is meaningfully smaller.
DEFAULT_BODY_BYTES = 64 * 1024


class Handler(BaseHTTPRequestHandler):
    """One behaviour, chosen by the server's `mode` attribute."""

    protocol_version = "HTTP/1.1"
    mode = "plain"
    body_bytes = DEFAULT_BODY_BYTES

    # -- helpers ------------------------------------------------------------

    def _payload(self):
        # Highly compressible text so br/gzip both win, like a real JSON body.
        unit = b'{"id":12345,"name":"helix","path":"docs/qa/readme.md"},'
        repeat = (self.body_bytes // len(unit)) + 1
        return unit * repeat

    def _send(self, code, payload, extra_headers=None):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        for name, value in (extra_headers or []):
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(payload)

    # -- the one behaviour --------------------------------------------------

    def do_GET(self):  # noqa: N802 - BaseHTTPRequestHandler API
        accept = (self.headers.get("Accept-Encoding") or "").lower()
        raw = self._payload()
        extra = []

        if self.mode == "liar":
            # Advertise h3 with nothing behind it. A client that trusts the
            # advertisement and skips verification reads "h3 supported".
            extra.append(("alt-svc", 'h3=":443"; ma=86400'))
            self._send(200, raw, extra)
            return

        if self.mode == "br" and brotli is not None and "br" in accept:
            self._send(200, brotli.compress(raw), [("Content-Encoding", "br")])
            return

        if self.mode in ("br", "gzip", "cookie") and "gzip" in accept:
            extra_headers = [("Content-Encoding", "gzip")]
            if self.mode == "cookie":
                # Deliberate leak bait: the evidence file must never carry it.
                extra_headers += [
                    ("Set-Cookie", "session=SUPERSECRETCOOKIE; HttpOnly"),
                    ("Authorization", "Bearer SUPERSECRETTOKEN"),
                ]
            self._send(200, gzip.compress(raw), extra_headers)
            return

        # plain / no acceptable coding: identity.
        self._send(200, raw)

    def log_message(self, format, *args):  # noqa: A002 - base-class signature
        # Keep the test output clean. The signature (including the name
        # `format`) must match BaseHTTPRequestHandler exactly, or the two
        # positional/keyword shapes disagree and the override is incompatible.
        return


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=0)
    ap.add_argument(
        "--mode",
        default="plain",
        choices=["br", "gzip", "plain", "liar", "cookie"],
    )
    ap.add_argument("--body-bytes", type=int, default=DEFAULT_BODY_BYTES)
    args = ap.parse_args(argv)

    if args.mode == "br" and brotli is None:
        sys.stderr.write(
            "stub_servers: mode br needs the python `brotli` module; "
            "install with: pip install brotli\n"
        )
        return 2

    # Belt-and-braces: if the test harness is SIGKILLed its EXIT trap never
    # runs, and a leaked server holds a port and a process slot forever. Poll
    # the parent and exit when it is gone (reparented to init => ppid 1).
    def _die_with_parent():
        original = os.getppid()
        while True:
            time.sleep(1.0)
            if os.getppid() != original:
                os._exit(0)

    Handler.mode = args.mode
    Handler.body_bytes = args.body_bytes
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"PORT={server.server_address[1]}", flush=True)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    threading.Thread(target=_die_with_parent, daemon=True).start()
    try:
        thread.join()
    except KeyboardInterrupt:
        pass
    finally:
        server.shutdown()
    return 0


if __name__ == "__main__":
    sys.exit(main())
