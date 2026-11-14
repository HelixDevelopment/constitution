#!/usr/bin/env python3
"""failure_lines.py - the FAIL lines of the M1-changed timed checks, printed on purpose (round 3).

Purpose : M1 changed the failure messages of the bypass suite's timed checks (timed_check, r2). A message is
          only printed when a check fails, so a format error there would stay unseen in a green run and crash
          the suite on the first real failure. This script loads guard_cpu_run, timed_check, rc_of and r2 from
          the suite file (ast, these functions only; the suite is not run), points GUARD at a stand-in that
          reads stdin and exits 0, and makes each changed path fail once:
            timed_check  expected exit 2, the stand-in gives 0                (rc failure)
            timed_check  expected exit 0, limit 0 s                           (time failure)
            r2 untimed   expected exit 2                                      (must say "untimed")
            r2 timed     expected exit 0, limit 0 s                           (must say CPU, wall and the limit)
          Control: the same four calls with passing expectations print nothing and add to `passed`.
Usage   : python3 -I failure_lines.py SUITE_FILE
Output  : the captured FAIL lines and one PASS/FAIL line per expectation, then a summary.
Exit    : 0 when every expectation holds; 1 when one fails; 2 usage error or a function not found once.
Safety  : the stand-in only reads stdin; it is written into a mkdtemp directory that is removed with
          shutil.rmtree on the exact path created (never a computed parent).
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import ast
import contextlib
import io
import json
import os
import re
import resource
import shutil
import subprocess
import sys
import tempfile
import time

NAMES = ("guard_cpu_run", "timed_check", "rc_of", "r2")


def load(suite, guard):
    tree = ast.parse(open(suite, encoding="utf-8").read(), suite)
    fns = []
    for name in NAMES:
        found = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == name]
        if len(found) != 1:
            print("FAIL: %s() found %d times in %s" % (name, len(found), suite))
            return None
        fns += found
    ns = {"json": json, "os": os, "resource": resource, "subprocess": subprocess, "sys": sys, "time": time,
          "GUARD": guard, "passed": 0, "failed": 0, "r2_pass": 0, "r2_fail": 0}
    exec(compile(ast.Module(body=fns, type_ignores=[]), suite, "exec"), ns)
    return ns


def call(ns, fn, *args, **kw):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        ns[fn](*args, **kw)
    return buf.getvalue()


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    root = tempfile.mkdtemp(prefix="m1_failure_lines.")
    try:
        guard = os.path.join(root, "standin.py")
        with open(guard, "w", encoding="utf-8") as fh:
            fh.write("import sys\nsys.stdin.read()\n")
        ns = load(sys.argv[1], guard)
        if ns is None:
            return 2
        fails = 0
        rows = [
            ("timed_check rc failure", "timed_check", (2, "probe rc", "echo x", 30), {},
             r"^FAIL \[probe rc\] expected rc=2 within 30s CPU, got rc=0 in \d+\.\ds CPU \(\d+\.\ds wall\)$"),
            ("timed_check time failure", "timed_check", (0, "probe time", "echo x", 0), {},
             r"^FAIL \[probe time\] expected rc=0 within 0s CPU, got rc=0 in \d+\.\ds CPU \(\d+\.\ds wall\)$"),
            ("r2 untimed failure", "r2", (2, "probe untimed", "echo x"), {},
             r"^FAIL \[R2 probe untimed\] expected rc=2 got rc=0 \(untimed\)$"),
            ("r2 timed failure", "r2", (0, "probe timed", "echo x"), {"limit": 0},
             r"^FAIL \[R2 probe timed\] expected rc=0 got rc=0 \(\d+\.\d\ds CPU \(\d+\.\d\ds wall\), limit 0s\)$"),
        ]
        for label, fn, args, kw, pat in rows:
            before = ns["failed"]
            try:
                out = call(ns, fn, *args, **kw)
            except Exception as exc:  # a format error in the FAIL line raises here
                out = "EXCEPTION %s: %s" % (type(exc).__name__, exc)
            out = out.rstrip("\n")
            print("captured [%s]: %s" % (label, out))
            ok = re.match(pat, out) is not None and ns["failed"] == before + 1
            fails += not ok
            print("%s %s" % ("PASS" if ok else "FAIL", label))
        controls = [("timed_check pass", "timed_check", (0, "ctl", "echo x", 30), {}),
                    ("r2 untimed pass", "r2", (0, "ctl", "echo x"), {}),
                    ("r2 timed pass", "r2", (0, "ctl", "echo x"), {"limit": 30})]
        for label, fn, args, kw in controls:
            before = ns["passed"]
            out = call(ns, fn, *args, **kw)
            ok = out == "" and ns["passed"] == before + 1
            fails += not ok
            print("%s control %s (printed %r)" % ("PASS" if ok else "FAIL", label, out))
        print("failure_lines: expectations=%d failed=%d" % (len(rows) + len(controls), fails))
        return 1 if fails else 0
    finally:
        if os.path.basename(root).startswith("m1_failure_lines.") and os.path.isdir(root):
            shutil.rmtree(root)


if __name__ == "__main__":
    sys.exit(main())
