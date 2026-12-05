#!/usr/bin/env python3
"""Fixture: stdlib-only STUB for the jev-token-proof.sh harness (tests only; never evidence).

Serves the two wire formats the harness speaks, so the harness can be exercised end-to-end on loopback with a fake key:

  POST /v1/systemone   {model, state, questions{name:{type,instructions,criteria}}}
      -> {model, answers{name:{...}}, usage:{input_tokens, output_tokens}}
  POST /chat           OpenAI-compatible chat completions
      -> {model, choices:[{message:{content}}], usage:{prompt_tokens, completion_tokens}}
  GET  /__count        -> {"systemone":n,"chat":m}   (how many requests this process actually received)
  GET  /healthz        -> {"ok":true}

Modes (argv[2], default `ok`) let a test drive every branch the harness must handle honestly:
  ok            small usage on both arms (the decision layer is MORE expensive than the chat arm)
  after-cheap   systemone usage below the chat arm's (a POSITIVE measured reduction)
  http500       every POST answers 500 (an unavailable endpoint)
  slow          every POST sleeps 10 s before answering (a timeout)
  vary          the systemone answer alternates per request (a determinism violation)

LANGUAGE JUSTIFICATION (§11.4.18 style): python3 is unavoidable for an HTTP fixture server; an implementation in bash
would re-implement HTTP for zero gain. Precedent: tests/jev/fixtures/jev_server.py. No network access beyond its own
listen socket, which binds 127.0.0.1 only. Port 0 picks a free port and prints it on stdout line 1 as `PORT <n>`.
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

MODE = sys.argv[2] if len(sys.argv) > 2 else "ok"
COUNT = {"systemone": 0, "chat": 0}
VARY = {"n": 0}


def first_label(q):
    criteria = q.get("criteria") or {}
    if isinstance(criteria, dict) and criteria:
        return next(iter(criteria))
    return "true"


def systemone_answer(name, q, mode):
    qtype = q.get("type", "choice")
    label = first_label(q)
    if mode == "vary":
        VARY["n"] += 1
        label = list((q.get("criteria") or {"true": "true"}).keys())[VARY["n"] % 2]
    if qtype == "noul":
        # noul is P(criteria.true): a positive value selects the "true" label.
        return {"type": "noul", "noul": 0.9 if label == "true" else 0.1}
    return {"type": "choice", "choice": label, "confidence": 0.99}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):  # noqa: A002 - stdlib signature; keep test output clean
        return

    def _send(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/__count":
            self._send(200, COUNT)
        elif self.path == "/healthz":
            self._send(200, {"ok": True})
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        try:
            req = json.loads(self.rfile.read(n) or b"{}")
        except (ValueError, TypeError):
            # a malformed body is answered 400 (JSONDecodeError subclasses ValueError); nothing is swallowed
            self._send(400, {"error": "bad json"})
            return
        if MODE == "slow":
            time.sleep(10)
        if MODE == "http500":
            self._send(500, {"error": "stub failure"})
            return
        if self.path == "/v1/systemone":
            COUNT["systemone"] += 1
            answers = {name: systemone_answer(name, q, MODE) for name, q in (req.get("questions") or {}).items()}
            usage = ({"input_tokens": 20, "output_tokens": 3} if MODE == "after-cheap"
                     else {"input_tokens": 400, "output_tokens": 20})
            self._send(200, {"model": "jev-stub", "answers": answers, "usage": usage})
            return
        if self.path == "/chat":
            COUNT["chat"] += 1
            label = "allow"
            msgs = req.get("messages") or []
            for m in reversed(msgs):
                if m.get("role") == "system":
                    txt = m.get("content") or ""
                    if "Allowed answers:" in txt:
                        label = txt.split("Allowed answers:", 1)[1].strip().splitlines()[0].split(",")[0].strip()
                    break
            self._send(200, {"model": "chat-stub",
                             "choices": [{"message": {"role": "assistant", "content": label}}],
                             "usage": {"prompt_tokens": 120, "completion_tokens": 2}})
            return
        self._send(404, {"error": "not found"})


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    srv = HTTPServer(("127.0.0.1", port), Handler)
    print(f"PORT {srv.server_address[1]}", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
