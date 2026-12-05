#!/usr/bin/env python3
"""CON-650 cache probe: is the provider prefix cache preserved across turns?

Purpose   : the decisive measurement. A proxy that rewrites earlier bytes can
            invalidate the provider's prefix cache, making cost rise while token
            counts fall. This probe records the EXACT bytes each proxy forwards
            on turn 1 and turn 2 of one conversation and compares the prefix.
            It also measures the block-cache-loss case (llmslim restarted with a
            fresh store), which is where the real trap lives.
Usage     : PYTHONPATH=<dir with tokan+llmslim> python3 cache_probe.py
Inputs    : inputs/P3_gotest_verdicts.txt (used as the tool output in the turn)
Outputs   : evidence/cache/cache_verdicts.json , evidence/cache/*_bodies.json
Side-eff  : binds two ephemeral loopback ports; no external network, no provider
Deps      : tiktoken; tokan==0.3.1; llmslim==0.12.0 (optional, loaded dynamically)
Cross-ref : README.md section 3 (the cache trap), INTEGRATION.md rule 3
"""
from __future__ import annotations

import asyncio
import importlib
import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from types import ModuleType

import tiktoken

HERE = Path(__file__).resolve().parent.parent
INPUTS = HERE / "inputs"
CACHE_DIR = HERE / "evidence" / "cache"
ENC = tiktoken.get_encoding("cl100k_base")

EVAL_INSTALL_HINT = (
    "the proxy packages are an OPTIONAL evaluation dependency and are not installed\n"
    "  python3 -m pip install --target /tmp/pxeval tiktoken 'llmslim[proxy]' tokan\n"
    "  PYTHONPATH=/tmp/pxeval python3 cache_probe.py\n"
)
HEADERS = {"x-api-key": "stub-not-a-credential", "anthropic-version": "2023-06-01"}
STUB_REPLY = {"id": "msg_stub", "type": "message", "role": "assistant",
              "model": "claude-sonnet-4-5",
              "content": [{"type": "text", "text": "stub reply"}],
              "usage": {"input_tokens": 1, "output_tokens": 1}}


def load_optional(module_name: str) -> ModuleType:
    """Import an optional evaluation dependency, or exit with actionable text."""
    try:
        return importlib.import_module(module_name)
    except ImportError:
        import sys
        sys.exit(f"cannot import {module_name}: {EVAL_INSTALL_HINT}")


def _load_httpx() -> ModuleType:
    """httpx ships with the llmslim[proxy] extra; load it like the other optional deps."""
    return load_optional("httpx")


httpx = _load_httpx()


def count_tokens(text: str) -> int:
    """Token count with the cl100k_base BPE."""
    return len(ENC.encode(text, disallowed_special=()))


def conversation(tool_log: str, turn: int) -> dict:
    """One realistic agent conversation; turn 2 extends turn 1."""
    messages = [
        {"role": "user", "content": "Run the go test suite and report failures."},
        {"role": "assistant", "content": [
            {"type": "text", "text": "Running the suite now."},
            {"type": "tool_use", "id": "tu_1", "name": "Bash",
             "input": {"command": "go test ./... -v"}},
        ]},
        {"role": "user", "content": [
            {"type": "tool_result", "tool_use_id": "tu_1", "content": tool_log},
        ]},
    ]
    if turn >= 2:
        messages += [
            {"role": "assistant", "content": [
                {"type": "text", "text": "Failures are in the engine tests. Fixing them."},
            ]},
            {"role": "user", "content": [{"type": "text", "text": "Go ahead."}]},
        ]
    return {"model": "claude-sonnet-4-5", "max_tokens": 64, "messages": messages}


class Recorder:
    """Stub upstream that records every forwarded body it receives."""

    def __init__(self) -> None:
        self.bodies: list[str] = []
        recorder = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, format, *args) -> None:  # noqa: A002 - matches base signature
                return None

            def do_POST(self) -> None:
                length = int(self.headers.get("content-length") or 0)
                recorder.bodies.append(self.rfile.read(length).decode("utf-8", "replace"))
                payload = json.dumps(STUB_REPLY).encode()
                self.send_response(200)
                self.send_header("content-type", "application/json")
                self.send_header("content-length", str(len(payload)))
                self.end_headers()
                self.wfile.write(payload)

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    @property
    def url(self) -> str:
        return f"http://127.0.0.1:{self.server.server_address[1]}"

    def stop(self) -> None:
        self.server.shutdown()
        self.server.server_close()


def verdict(label: str, bodies: list[str]) -> dict:
    """Compare turn 2's prefix against turn 1 byte for byte."""
    if len(bodies) < 2:
        return {"label": label, "verdict": "INCONCLUSIVE",
                "note": f"only {len(bodies)} upstream request(s) seen"}
    first = json.loads(bodies[0])["messages"]
    second = json.loads(bodies[1])["messages"][: len(first)]
    a = json.dumps(first, sort_keys=True, separators=(",", ":"))
    b = json.dumps(second, sort_keys=True, separators=(",", ":"))
    differing = next((i for i in range(len(first))
                      if json.dumps(first[i], sort_keys=True) != json.dumps(second[i], sort_keys=True)),
                     None)
    return {"label": label,
            "verdict": "PREFIX-STABLE" if a == b else "PREFIX-BROKEN",
            "messages_compared": len(first),
            "turn1_prefix_tokens": count_tokens(a),
            "turn2_prefix_tokens": count_tokens(b),
            "first_differing_message_index": differing,
            "note": "byte-identical prefix" if a == b else "prefix bytes CHANGED between turns"}


def probe_relay(tool_log: str) -> dict:
    """Control: no proxy at all, so the prefix must be stable."""
    recorder = Recorder()
    try:
        for turn in (1, 2):
            httpx.post(recorder.url + "/v1/messages", json=conversation(tool_log, turn),
                       headers=HEADERS, timeout=60)
    finally:
        bodies = list(recorder.bodies)
        recorder.stop()
    (CACHE_DIR / "relay_bodies.json").write_text(json.dumps(bodies, indent=1))
    return verdict("CONTROL: no proxy (relay)", bodies)


def probe_tokan(tool_log: str) -> dict:
    """The real Tokan proxy, driven in-process with its Anthropic upstream stubbed.

    tokan's CLI hardcodes anthropic_upstream to https://api.anthropic.com with no
    flag and no env override (proxy/interceptor.py:135), so the ONLY way to
    measure its Anthropic-wire behaviour without egress is to set the config.
    """
    interceptor = load_optional("tokan.proxy.interceptor")
    recorder = Recorder()
    try:
        config = interceptor.ProxyConfig(port=0, anthropic_upstream=recorder.url)
        with interceptor.TokenOptimizerProxy(config) as proxy:
            for turn in (1, 2):
                httpx.post(proxy.origin + "/v1/messages",
                           json=conversation(tool_log, turn), headers=HEADERS, timeout=60)
    finally:
        bodies = list(recorder.bodies)
        recorder.stop()
    (CACHE_DIR / "tokan_bodies.json").write_text(json.dumps(bodies, indent=1))
    return verdict("TOKAN proxy", bodies)


def probe_llmslim(tool_log: str, fresh_store: bool) -> dict:
    """The real llmslim proxy. `fresh_store` simulates a restart / wiped --db."""
    app_module = load_optional("llmslim.proxy.app")
    store_module = load_optional("llmslim.proxy.store")
    recorder = Recorder()
    prefix = "llmslim_fresh" if fresh_store else "llmslim_persist"
    paths = [CACHE_DIR / f"{prefix}_t1.db", CACHE_DIR / f"{prefix}_t2.db"]
    for path in paths:
        path.unlink(missing_ok=True)

    async def drive() -> None:
        for index, turn in enumerate((1, 2)):
            db = paths[1] if fresh_store else paths[0]
            store = store_module.ProxyStore(str(db))
            app = app_module.create_proxy_app(store=store, upstream=recorder.url)
            transport = httpx.ASGITransport(app=app)
            async with httpx.AsyncClient(transport=transport,
                                        base_url="http://llmslim.local",
                                        timeout=60) as client:
                await client.post("/v1/messages", json=conversation(tool_log, turn),
                                  headers=HEADERS)
            store.close()
            del index

    try:
        asyncio.run(drive())
    finally:
        bodies = list(recorder.bodies)
        recorder.stop()
    (CACHE_DIR / f"{prefix}_bodies.json").write_text(json.dumps(bodies, indent=1))
    label = ("LLMSLIM (FRESH store on turn 2 = restart/wipe)" if fresh_store
             else "LLMSLIM (same persistent store)")
    return verdict(label, bodies)


def main() -> int:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    tool_log = (INPUTS / "P3_gotest_verdicts.txt").read_text(errors="replace")
    results = {
        "relay_control": probe_relay(tool_log),
        "tokan": probe_tokan(tool_log),
        "llmslim_persistent": probe_llmslim(tool_log, fresh_store=False),
        "llmslim_fresh_store": probe_llmslim(tool_log, fresh_store=True),
    }
    (CACHE_DIR / "cache_verdicts.json").write_text(json.dumps(results, indent=2) + "\n")
    for key, value in results.items():
        print(f"{key:22} {value['verdict']:14} {value.get('note', '')} "
              f"(msgs={value.get('messages_compared')}, "
              f"first_diff={value.get('first_differing_message_index')})")
    stable = results["relay_control"]["verdict"] == "PREFIX-STABLE"
    print(f"\ncontrol needle (relay must be PREFIX-STABLE): {'OK' if stable else 'BROKEN'}")
    return 0 if stable else 1


if __name__ == "__main__":
    import sys
    sys.exit(main())
