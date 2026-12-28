#!/usr/bin/env python3
"""live_ab_signal_driver.py - child process of the signal cases in live_ab_cases.py (GATE-LOGIC fixture).

Purpose : runs RealRunner against a FIXTURE child script (no real claude, kimi, pi or opencode, never the live flag), so that
          the cases can send a signal to this process and look at what happens to the child and its descendants.
Usage   : python3 -I live_ab_signal_driver.py TOOL WORKDIR MODE
          MODE: hang (a child and a setsid grandchild sleep) | exc (KeyboardInterrupt inside communicate) |
                atexit (interpreter exit while the run is active) | bg (child ends normally, a setsid descendant stays)
Needs   : WORKDIR/limits.json and WORKDIR/bin/claude, written by the case.
Output  : prints `returned` or `interrupted` and exits; the case reads the pid files in WORKDIR.
"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import threading
import time

tool, W, mode = sys.argv[1:4]
spec = importlib.util.spec_from_file_location("live_ab", tool)
la = importlib.util.module_from_spec(spec)
spec.loader.exec_module(la)
limits = json.load(open(os.path.join(W, "limits.json")))
home = tempfile.mkdtemp(prefix="live_ab_home.")
env = {"PATH": "/usr/bin:/bin", "TMPDIR": os.environ.get("TMPDIR", "/tmp"), "CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-oat-SIGNALDRIVERCANARY1234"}
la.install_signal_handlers()
rr = la.RealRunner(os.path.join(W, "bin", "claude"), limits, env, home)
run = {"run_id": "probe/full/P01/r1"}
ctx = {"cwd": W, "prompt": "hang" if mode in ("hang", "exc", "atexit") else mode, "model": "claude-sonnet-5-6"}
if mode == "exc":
    orig_comm = subprocess.Popen.communicate
    def boom(self, *a, **k):
        if "--version" in (self.args if isinstance(self.args, (list, tuple)) else []):
            return orig_comm(self, *a, **k)
        time.sleep(1.5)
        raise KeyboardInterrupt
    subprocess.Popen.communicate = boom
if mode == "atexit":
    t = threading.Thread(target=lambda: rr(run, ctx), daemon=True)
    t.start()
    for _ in range(100):
        if os.path.exists(os.path.join(W, "cpid")):
            break
        time.sleep(0.1)
    time.sleep(0.5)
    sys.exit(0)                     # the daemon thread is still inside the run: only atexit can end its processes
try:
    out = rr(run, ctx)
    print("returned", out["rc"], flush=True)
except KeyboardInterrupt:
    print("interrupted", flush=True)
