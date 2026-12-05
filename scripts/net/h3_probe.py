#!/usr/bin/env python3
"""h3_probe.py -- measure whether an endpoint REALLY serves HTTP/3, not whether
it advertises it.

Purpose
-------
CON-646. `alt-svc: h3=":443"` is an ADVERTISEMENT; it is not proof that a QUIC
handshake succeeds from this host (UDP/443 is blocked, rate-limited or dropped
by many networks, and a Cloudflare edge advertises h3 even when the client's
ISP blackholes UDP). This probe performs a real QUIC handshake with ALPN h3 and
a real HTTP/3 request, so the "h3 usable" cell of the capability matrix is a
measured fact rather than a header we read and believed (§11.4.226 evidence
class, §11.4.289 live targets only).

The probe needs a QUIC-capable client. The system curl on this fleet is built
with OpenSSL only and has NO HTTP3 in its Features line (measured 2026-12-04),
so curl cannot answer the question at all. The available QUIC stack here is
`aioquic` (pip install aioquic). When it is absent this probe exits 3
UNMEASURED and says which package is missing -- it never reports a failure to
connect as "no HTTP/3 support" (§11.4.201: a blind instrument returns the same
silence as a clean result, so the two are reported differently).

Usage
-----
    PYTHONPATH=/path/to/aioquic python3 scripts/net/h3_probe.py HOST[:PORT] [PATH]
    python3 scripts/net/h3_probe.py --runs 5 --json api.typesafe.ai /v1/systemone

Inputs
------
    host[:port]   target (port defaults to 443; QUIC is UDP)
    path          request path (default "/")
    --runs N      handshake+request repetitions (default 1; use >=5 for a median)
    --timeout S   per-attempt timeout in seconds (default 15)
    --json        emit one JSON object per line (machine-readable)
    --insecure    skip certificate verification (self-signed local gateways only)

Outputs
-------
    stdout: one result object per run; last line is a MEDIAN summary
    exit:   0 h3 usable (handshake + response); 1 h3 unusable;
            2 usage error; 3 UNMEASURED (aioquic absent)

Side-effects
------------
    One UDP/443 flow per run to the named host. No files written.

Dependencies
------------
    python3 >= 3.9 and `aioquic` (pip install aioquic). Nothing else.

Cross-references
----------------
    scripts/net/capability_matrix.sh   (drives this probe)
    scripts/net/lib_encoding.sh        (client coding/transport selection)
    docs/scripts/h3_probe.md           (user guide)
    docs/qa/http3_brotli_<date>/       (measured evidence, CON-646)
    §11.4.6 / §11.4.226 / §11.4.289 / §11.4.201

Last verified: 2026-12-04
"""

import argparse
import asyncio
import json
import ssl
import statistics
import sys
import time

try:
    # aioquic is an OPTIONAL runtime dependency, deliberately not vendored: the
    # probe exists to answer a question the fleet's curl cannot, and it must be
    # able to say UNMEASURED (exit 3) on a host without the package rather than
    # refuse to load. Static analysers therefore report these six imports as
    # unresolved; that is the intended state, not a defect (§11.4.6: the
    # capability is measured, and its absence is reported, never assumed away).
    from aioquic.asyncio.client import connect  # type: ignore[import-not-found]
    from aioquic.asyncio.protocol import QuicConnectionProtocol  # type: ignore[import-not-found]
    from aioquic.h3.connection import H3_ALPN, H3Connection  # type: ignore[import-not-found]
    from aioquic.h3.events import DataReceived, HeadersReceived  # type: ignore[import-not-found]
    from aioquic.quic.configuration import QuicConfiguration  # type: ignore[import-not-found]
    from aioquic.quic.events import ProtocolNegotiated  # type: ignore[import-not-found]
except ModuleNotFoundError as exc:  # pragma: no cover - environment dependent
    # UNMEASURED, never "unsupported": we cannot see, so we say so.
    sys.stderr.write(
        f"h3_probe: UNMEASURED -- QUIC client library missing ({exc.name})\n"
        "h3_probe: install it with:  pip install aioquic\n"
        "h3_probe: the system curl has no HTTP3 feature either, so no other\n"
        "h3_probe: client on this host can answer the question.\n"
    )
    sys.exit(3)


class H3Client(QuicConnectionProtocol):
    """One HTTP/3 exchange: capture status, headers, byte count, completion."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._h3 = None
        self.headers = {}
        self.status = None
        self.body = b""
        self.alpn = None
        self.done = asyncio.get_event_loop().create_future()

    def quic_event_received(self, event):
        if isinstance(event, ProtocolNegotiated):
            self.alpn = event.alpn_protocol
            self._h3 = H3Connection(self._quic)
        if self._h3 is None:
            return
        for ev in self._h3.handle_event(event):
            if isinstance(ev, HeadersReceived):
                for key, value in ev.headers:
                    name = key.decode("latin-1").lower()
                    if name == ":status":
                        self.status = int(value)
                    else:
                        self.headers[name] = value.decode("latin-1", "replace")
            elif isinstance(ev, DataReceived):
                self.body += ev.data
                if ev.stream_ended and not self.done.done():
                    self.done.set_result(True)


async def one_run(host, port, path, timeout, insecure):
    """One QUIC handshake + one HTTP/3 GET. Returns a result dict."""
    cfg = QuicConfiguration(is_client=True, alpn_protocols=H3_ALPN)
    if insecure:
        cfg.verify_mode = ssl.CERT_NONE
    started = time.monotonic()
    result = {"host": host, "port": port, "path": path}

    async def exchange():
        """Handshake + one HTTP/3 GET, unbounded; the caller bounds it.

        Bounding MUST wrap this whole coroutine: `connect()` is an async context
        manager (aioquic decorates it with @asynccontextmanager), so it is NOT
        awaitable and `await asyncio.wait_for(connect(...), t)` raises
        TypeError instead of timing out. That mistake was made once here and it
        turned every endpoint into a FALSE "h3 unusable" -- the failure mode
        §11.4.201(6) names: a broken instrument's silence reads exactly like a
        clean negative. Wrapping the full exchange bounds the HANDSHAKE too, so
        a UDP-blackholed host costs `timeout`, not the library's internal
        retransmit budget (~60 s per run as measured).
        """
        async with connect(
            host, port, configuration=cfg, create_protocol=H3Client
        ) as client:
            stream_id = client._quic.get_next_available_stream_id()
            client._h3.send_headers(
                stream_id,
                [
                    (b":method", b"GET"),
                    (b":scheme", b"https"),
                    (b":authority", f"{host}:{port}".encode()),
                    (b":path", path.encode()),
                    (b"user-agent", b"helix-h3-probe/1 (CON-646)"),
                ],
                end_stream=True,
            )
            client.transmit()
            await client.done
            return client

    try:
        client = await asyncio.wait_for(exchange(), timeout)
        result.update(
            ok=True,
            reason="",
            http3_status=client.status,
            alpn=client.alpn,
            bytes=len(client.body),
            server=client.headers.get("server", ""),
            alt_svc=client.headers.get("alt-svc", ""),
            ms=round((time.monotonic() - started) * 1000, 1),
        )
    except Exception as exc:  # noqa: BLE001 - any failure here IS the finding
        result.update(
            ok=False,
            reason=f"{type(exc).__name__}: {exc}",
            http3_status=None,
            alpn=None,
            bytes=0,
            ms=round((time.monotonic() - started) * 1000, 1),
        )
    return result


def main(argv=None):
    ap = argparse.ArgumentParser(
        prog="h3_probe.py",
        description="Measure real HTTP/3 usability (not alt-svc advertisement).",
    )
    ap.add_argument("target", help="host[:port]")
    ap.add_argument("path", nargs="?", default="/")
    ap.add_argument("--runs", type=int, default=1)
    ap.add_argument("--timeout", type=float, default=15.0)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--insecure", action="store_true")
    args = ap.parse_args(argv)

    host, _, port_s = args.target.partition(":")
    if not host:
        sys.stderr.write("h3_probe: usage error -- target host is empty\n")
        return 2
    port = int(port_s) if port_s else 443
    if args.runs < 1:
        sys.stderr.write("h3_probe: usage error -- --runs must be >= 1\n")
        return 2
    if not args.path.startswith("/"):
        args.path = "/" + args.path

    results = []
    for index in range(args.runs):
        run = asyncio.run(
            one_run(host, port, args.path, args.timeout, args.insecure)
        )
        run["run"] = index + 1
        results.append(run)
        if args.json:
            print(json.dumps(run, sort_keys=True))
        else:
            if run["ok"]:
                print(
                    f"run {run['run']}: h3 OK status={run['http3_status']} "
                    f"alpn={run['alpn']} bytes={run['bytes']} "
                    f"{run['ms']:.1f}ms server={run['server']}"
                )
            else:
                print(f"run {run['run']}: h3 FAILED {run['reason']}")
        sys.stdout.flush()

    usable = [r for r in results if r["ok"]]
    summary = {
        "host": host,
        "port": port,
        "path": args.path,
        "runs": len(results),
        "usable_runs": len(usable),
        "h3_usable": len(usable) > 0,
        "median_ms": (
            round(statistics.median([r["ms"] for r in usable]), 1)
            if usable
            else None
        ),
        "alpn": usable[0]["alpn"] if usable else None,
        "status": usable[0]["http3_status"] if usable else None,
        "server": usable[0].get("server", "") if usable else "",
        "alt_svc": usable[0].get("alt_svc", "") if usable else "",
        "reason": "" if usable else (results[0]["reason"] if results else ""),
    }
    if args.json:
        print(json.dumps({"summary": summary}, sort_keys=True))
    else:
        verdict = "yes" if summary["h3_usable"] else "no"
        print(
            f"SUMMARY host={host} h3_usable={verdict} "
            f"{summary['usable_runs']}/{summary['runs']} usable "
            f"median={summary['median_ms'] or 0.0:.1f}ms "
            f"alpn={summary['alpn'] or '-'}"
        )
    return 0 if summary["h3_usable"] else 1


if __name__ == "__main__":
    sys.exit(main())
