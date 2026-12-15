#!/usr/bin/env python3
"""HERMETIC FAKE agent CLI for tests/testing/test_live_agent_harness.py — a TEST DOUBLE (§11.4.289(C)(2)).

It answers instead of a real agent so the HARNESS LOGIC (guards, parsing, comparator, ledger) can be tested.
Nothing produced by it is evidence that any real agent, provider or model works. It never contacts the network;
the only socket it opens is to a loopback listener the test itself created (FAKE_CONNECT_PORT).

Env: FAKE_AGENT (pi|opencode|kimi|claude), FAKE_MODE (good|wrong|quota|expensive|noident|nomodel|sleep|leak|nohelp|
bigusage|hugeusage), FAKE_MODEL, FAKE_MARKER (file appended one line per invocation, with the NAMES of the environment
variables it received), FAKE_CONNECT_PORT, FAKE_KIMI_HOME, FAKE_HELP_SLEEP, FAKE_LEAK_API_KEY, FAKE_CLOCK_FILE with
FAKE_ADVANCE_S / FAKE_HELP_ADVANCE_S (seconds appended to the harness's deterministic fake clock by a call / by the
help preflight; P10: no test depends on real elapsed time).
"""
import json
import os
import pathlib
import socket
import sys
import time


def advance_clock(var):
    """P10: move the tool's deterministic fake clock by the seconds in env `var` (appended to FAKE_CLOCK_FILE)."""
    sec, f = os.environ.get(var), os.environ.get("FAKE_CLOCK_FILE")
    if sec and f:
        with open(f, "a") as fh:
            fh.write(sec + "\n")

agent = os.environ.get("FAKE_AGENT", "pi")
mode = os.environ.get("FAKE_MODE", "good")
model = os.environ.get("FAKE_MODEL", "fake-model-flash")
marker = os.environ.get("FAKE_MARKER")
if marker:
    with open(marker, "a") as f:
        f.write(json.dumps({"argv": sys.argv[1:], "pid": os.getpid(), "anthropic_key": "ANTHROPIC_API_KEY" in os.environ,
                            "env_names": sorted(os.environ)}) + "\n")

if "--help" in sys.argv:
    time.sleep(float(os.environ.get("FAKE_HELP_SLEEP", "0")))
    advance_clock("FAKE_HELP_ADVANCE_S")
    if mode == "nohelp":
        print("usage: fake [nothing useful]")
    else:
        print("usage: fake -p --print --mode --model --provider --output-format --format --verbose --max-turns --no-tools run json stream-json")
    sys.exit(0)

port = os.environ.get("FAKE_CONNECT_PORT")
sock = socket.create_connection(("127.0.0.1", int(port))) if port else None
if mode == "sleep":
    time.sleep(30)
time.sleep(0.4 + float(os.environ.get("FAKE_SLEEP", "0")))  # keep the socket open for the sampler
advance_clock("FAKE_ADVANCE_S")

answer = "43" if mode == "wrong" else "42"
rmodel = "deepseek-v4-pro" if mode == "expensive" else model
big = {"bigusage": 9000000, "hugeusage": 2000000000}.get(mode)
usage = {"input_tokens": big or 1200, "output_tokens": 3}
ident = mode != "noident"
if mode == "leak":
    print("debug token " + os.environ.get("FAKE_LEAK_API_KEY", ""), file=sys.stderr)


def out(o):
    print(json.dumps(o), flush=True)


if agent == "kimi":
    cwd = pathlib.Path.cwd().name
    home = pathlib.Path(os.environ["FAKE_KIMI_HOME"])
    wd = home / "sessions" / f"wd_{cwd}_abc" / "sess1" / "agents" / "main"
    wd.mkdir(parents=True, exist_ok=True)
    lines = [{"type": "usage.record", "model": rmodel, "usage": usage}]
    if mode == "quota":
        lines.append({"type": "turn.ended", "requestId": "req-k1", "reason": "error",
                      "error": {"code": "provider.api_error", "name": "APIProviderQuotaExhaustedError", "retryable": False,
                                "details": {"statusCode": 429}, "message": "You've reached your weekly usage limit"}})
        (wd / "wire.jsonl").write_text("\n".join(json.dumps(x) for x in lines) + "\n")
        print("error: failed to run prompt: provider.api_error: You've reached your weekly usage limit", file=sys.stderr)
        sys.exit(1)
    lines.append({"type": "turn.ended", "requestId": "req-k1" if ident else None, "reason": "end_turn"})
    if not ident:
        lines = [{"type": "turn.ended", "reason": "end_turn"}]
    (wd / "wire.jsonl").write_text("\n".join(json.dumps(x) for x in lines) + "\n")
    out({"role": "assistant", "content": answer})
elif agent == "claude":
    out({"type": "system", "subtype": "init", "session_id": "s1", "model": rmodel,
         "anthropic_key_present": "ANTHROPIC_API_KEY" in os.environ})
    out({"type": "assistant", "message": {"id": "msg_1" if ident else None, "model": rmodel if ident else None, "role": "assistant",
                                          "content": [{"type": "text", "text": answer}], "usage": usage}})
    out({"type": "result", "is_error": False, "result": answer, "usage": usage})
elif agent == "opencode":
    out({"type": "step_start", "part": {"type": "step-start"}})
    out({"type": "text", "part": {"type": "text", "text": answer}})
    out({"type": "step_finish", "part": {"type": "step-finish", "tokens": {"input": 900, "output": 2},
                                         "modelID": rmodel if ident else None, "id": "prt_1" if ident else None}})
else:  # pi
    msg = {"role": "assistant", "content": [{"type": "text", "text": answer}],
           "usage": {"input": big or 1000, "output": 2}}
    if ident:
        msg.update({"model": rmodel, "provider": "fakeprov", "responseId": "resp_1"})
    if mode == "nomodel":
        msg.update({"provider": "fakeprov", "responseId": "resp_1"})
        msg.pop("model", None)
    out({"type": "message_end", "message": msg})
    out({"type": "agent_end"})
if sock:
    sock.close()
sys.exit(0)
