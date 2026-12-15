# gate-logic fixture (§11.4.289(C)(2)): stands in for `opencode serve` so OC-08 and OC-02 cleanup can be driven WITHOUT the real binary;
# never evidence about opencode. usage: serve_stub.py --hostname H --port P [--detach MARKER]
#   /health -> 200 JSON; /api/* -> 401 JSON {"_tag":"UnauthorizedError"}; anything else -> 200 HTML shell (like the real web UI).
#   --detach MARKER: before serving, double-fork a detached `sleep` whose argv carries MARKER (escapes the process group).
import http.server, json, os, sys, time
a = sys.argv[1:]
port = int(a[a.index("--port") + 1])
if "--detach" in a:
    marker = a[a.index("--detach") + 1]
    if os.fork() == 0:
        os.setsid()
        if os.fork() == 0:
            os.execvp("python3", ["python3", "-I", "-c", "import time; time.sleep(120)", marker])
        os._exit(0)
    os.wait()


class H(http.server.BaseHTTPRequestHandler):
    def _s(self, code, ct, body):
        self.send_response(code); self.send_header("Content-Type", ct); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._s(200, "application/json", b'{"healthy":true}')
        elif self.path.startswith("/api/"):
            self._s(401, "application/json", json.dumps({"_tag": "UnauthorizedError"}).encode())
        else:
            self._s(200, "text/html; charset=utf-8", b"<html>shell</html>")

    def log_message(self, *x):
        pass


http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
