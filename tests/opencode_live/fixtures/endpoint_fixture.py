# gate-logic fixture (§11.4.289(C)): a local HTTP endpoint in several modes so OC-02C's oracle can be driven; never evidence about a real endpoint.
# usage: endpoint_fixture.py PORT MODE [DELETE_LOG]   MODE in sse-ok | html | gone | mcp-ok | mcp-405 | mcp-empty | mcp-html |
#        mcp-sse-prime | mcp-sse-notify | mcp-sse-onlyprime | mcp-json-error-words | mcp-session   (DELETE_LOG: file a DELETE's session id is appended to)
import http.server, json, sys, time

PORT, MODE = int(sys.argv[1]), sys.argv[2]
DELETE_LOG = sys.argv[3] if len(sys.argv) > 3 else None
INIT = {"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": "2025-06-18", "capabilities": {}, "serverInfo": {"name": "fx", "version": "0"}}}


class H(http.server.BaseHTTPRequestHandler):
    def _send(self, code, ctype, body=b""):
        self.send_response(code); self.send_header("Content-Type", ctype); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

    def do_GET(self):
        if MODE in ("sse-ok", "html"):                       # stream stays open: a probe that reads the body would hang
            self.send_response(200); self.send_header("Content-Type", "text/event-stream" if MODE == "sse-ok" else "text/html"); self.end_headers()
            self.wfile.write(b"event: endpoint\ndata: /x\n\n"); self.wfile.flush(); time.sleep(40)
        elif MODE == "gone":
            self._send(410, "application/problem+json", b'{"title":"moved","status":410}')
        else:
            self._send(405, "application/json", b'{"error":"method not allowed"}')

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if MODE == "mcp-ok":
            self._send(200, "application/json", json.dumps(INIT).encode())
        elif MODE in ("mcp-sse-prime", "mcp-sse-notify", "mcp-sse-onlyprime"):   # spec: a priming event (id + empty data) and/or messages BEFORE the response
            self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
            first = b"id: 0\ndata:\n\n" if MODE != "mcp-sse-notify" else b'data: {"jsonrpc":"2.0","method":"notifications/message","params":{"level":"info"}}\n\n'
            self.wfile.write(first); self.wfile.flush(); time.sleep(0.4)        # separate reads: a single read sees only the first event
            if MODE != "mcp-sse-onlyprime":
                self.wfile.write(b"id: 1\nevent: message\ndata: " + json.dumps(INIT).encode() + b"\n\n"); self.wfile.flush()
            time.sleep(40)                                                     # stream stays open
        elif MODE == "mcp-json-error-words":
            self._send(200, "application/json", b'{"jsonrpc":"2.0","id":1,"error":{"code":-32600,"message":"no \\"result\\" and no \\"protocolVersion\\" for you"}}')
        elif MODE == "mcp-session":
            body = json.dumps(INIT).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Mcp-Session-Id", "fx-session-1")
            self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        elif MODE == "mcp-empty":
            self._send(200, "application/json", b"{}")
        elif MODE == "mcp-html":
            self._send(200, "text/html", b"<html>shell</html>")
        else:
            self._send(405, "application/json", b'{"error":"method not allowed"}')

    def do_DELETE(self):
        if DELETE_LOG:
            with open(DELETE_LOG, "a") as f:
                f.write((self.headers.get("Mcp-Session-Id") or "-") + "\n")
        self._send(200 if self.headers.get("Mcp-Session-Id") else 400, "application/json", b"{}")

    def log_message(self, *a):
        pass


http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
