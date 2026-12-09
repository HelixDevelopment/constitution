#!/usr/bin/env python3
"""HERMETIC FAKE curl for tests/testing/test_live_model_matrix_guarded.py — a TEST DOUBLE (§11.4.289(C)(2)).

It answers instead of a provider so the MATRIX LOGIC (guards, ledger, identity, secrets handling) can be tested.
It never opens a socket. It reads the curl config the matrix passes on stdin (`-K -`) and records, per request, the
model, the argv and the header lines it received, so a test can prove secrets travel on stdin and never in argv.
Env: FAKE_MARKER (jsonl file), FAKE_REPORT_MODEL, FAKE_PORT (printed as the remote port), FAKE_REMOTE_IP
(default 127.0.0.1), FAKE_SLEEP (seconds before answering), FAKE_NO_USAGE (1 = no usage object), FAKE_IN_TOK_COUNT,
FAKE_CLOCK_FILE + FAKE_ADVANCE_S (seconds appended to the matrix's deterministic fake clock per request, P10),
FAKE_TOUCH_SELF=1 (R5/RV07: change this file's metadata during the request and restore its mtime, so only the
inode change time differs: the matrix must see the executed curl as changed). Round 6: FAKE_TEXT replaces the
answer text; FAKE_REPORT_MODEL_JSON (a JSON value) replaces the reported model with a non-string value;
FAKE_BODY_PATCH_JSON (a JSON object) is merged over the answer body (provider-controlled field types).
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
if os.environ.get("FAKE_TOUCH_SELF") == "1":
    _st = os.stat(__file__)
    os.utime(__file__, ns=(_st.st_atime_ns, _st.st_mtime_ns + 1_000_000_000))
    os.utime(__file__, ns=(_st.st_atime_ns, _st.st_mtime_ns))  # content and mtime as before; ctime moved
rm = os.environ.get("FAKE_REPORT_MODEL") or body["model"]
if os.environ.get("FAKE_REPORT_MODEL_JSON"):
    rm = json.loads(os.environ["FAKE_REPORT_MODEL_JSON"])
out = {"id": "msg_fake1", "model": rm, "content": [{"type": "text", "text": os.environ.get("FAKE_TEXT", "OK")}]}
if os.environ.get("FAKE_BODY_PATCH_JSON"):
    out.update(json.loads(os.environ["FAKE_BODY_PATCH_JSON"]))
if os.environ.get("FAKE_NO_USAGE") != "1":
    out["usage"] = {"input_tokens": int(os.environ.get("FAKE_IN_TOK_COUNT", "10")), "output_tokens": 1}
print(json.dumps(out))
print(f"200 {os.environ.get('FAKE_REMOTE_IP', '127.0.0.1')} {os.environ.get('FAKE_PORT', '1')}", end="")
