#!/usr/bin/env python3
"""GATE-LOGIC FIXTURE (not evidence of live behaviour, §11.4.289(C)(2)).
Fault injector for chaos legs: modes  402 | stall | 500.
usage: fixture_server.py <mode> <portfile>
"""
import http.server
import socketserver
import sys
import time

mode, portfile = sys.argv[1], sys.argv[2]

class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):  # name must match the base signature
        pass
    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        if n:
            self.rfile.read(n)
        if mode == "stall":
            time.sleep(120)
            return
        code = 402 if mode == "402" else 500
        body = b'{"error":{"code":%d,"message":"fixture"}}' % code
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True

srv = S(("127.0.0.1", 0), H)
with open(portfile, "w") as _fh:
    _fh.write(str(srv.server_address[1]))
srv.serve_forever()
