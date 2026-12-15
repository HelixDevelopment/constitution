#!/usr/bin/env python3
"""HERMETIC FAKE curl for tests/testing/test_live_model_matrix_guarded.py — a TEST DOUBLE (§11.4.289(C)(2)).

It answers instead of a provider so the MATRIX LOGIC (guards, ledger, identity, secrets handling) can be tested.
It never opens a socket. It reads the curl config the matrix passes on stdin (`-K -`) and records, per request, the
model, the argv and the header lines it received, so a test can prove secrets travel on stdin and never in argv.
Env: FAKE_MARKER (jsonl file), FAKE_REPORT_MODEL, FAKE_PORT (printed as the remote port), FAKE_REMOTE_IP
(default 127.0.0.1), FAKE_SLEEP (seconds before answering), FAKE_NO_USAGE (1 = no usage object), FAKE_IN_TOK_COUNT,
FAKE_CLOCK_FILE + FAKE_ADVANCE_S (seconds appended to the matrix's deterministic fake clock per request, P10).
"""
import json
import os
import sys
import time

a = sys.argv[1:]
body = json.loads(a[a.index("-d") + 1])
cfg = sys.stdin.read() if "-K" in a and a[a.index("-K") + 1] == "-" else ""
with open(os.environ["FAKE_MARKER"], "a") as f:
    f.write(json.dumps({"model": body["model"], "argv": a, "config": cfg, "pid": os.getpid(),
                        "env_names": sorted(os.environ)}) + "\n")
time.sleep(float(os.environ.get("FAKE_SLEEP", "0")))
if os.environ.get("FAKE_ADVANCE_S") and os.environ.get("FAKE_CLOCK_FILE"):
    with open(os.environ["FAKE_CLOCK_FILE"], "a") as fh:
        fh.write(os.environ["FAKE_ADVANCE_S"] + "\n")
rm = os.environ.get("FAKE_REPORT_MODEL") or body["model"]
out = {"id": "msg_fake1", "model": rm, "content": [{"type": "text", "text": "OK"}]}
if os.environ.get("FAKE_NO_USAGE") != "1":
    out["usage"] = {"input_tokens": int(os.environ.get("FAKE_IN_TOK_COUNT", "10")), "output_tokens": 1}
print(json.dumps(out))
print(f"200 {os.environ.get('FAKE_REMOTE_IP', '127.0.0.1')} {os.environ.get('FAKE_PORT', '1')}", end="")
