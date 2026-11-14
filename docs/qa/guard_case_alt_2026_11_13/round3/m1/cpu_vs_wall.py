#!/usr/bin/env python3
"""cpu_vs_wall.py - control needles for the M1 instrument: does the suite's guard_cpu_run() tell CPU time from
wall time (round 3).

Purpose : M1 replaces the bypass suite's wall-clock measure with the guard's CPU time. That is only right if
          the new measure (a) still sees a guard that really works longer and (b) no longer counts time the
          guard spends waiting. This script loads guard_cpu_run() from the suite file itself (ast, the function
          only; the suite is not run) and points it at three stand-in guards in a fresh temporary directory:
            idle   reads stdin and exits 0 at once                     (control: small CPU, small wall)
            burn   reads stdin, spins the CPU for SECONDS, exits 0      (CPU: must be about SECONDS)
            sleep  reads stdin, sleeps SECONDS, exits 0                 (wall only: CPU must stay small)
            hang   reads stdin, sleeps far past the hang net (2 s here) (must give exit status -1)
          and checks: sleep CPU < 0.5 s and wall >= SECONDS; burn CPU >= 0.8 * SECONDS; idle CPU < 0.5 s;
          hang rc == -1. The stand-ins run in this order, so a measure that is not a per-child delta
          carries the burn into the sleep row. A failed check prints FAIL and the exit status is 1.
Usage   : python3 -I cpu_vs_wall.py SUITE_FILE [SECONDS]   (SECONDS default 3)
Output  : one line per stand-in (name, rc, CPU s, wall s), then PASS/FAIL lines and a summary.
Exit    : 0 when every check holds; 1 when one fails; 2 usage error.
Safety  : the stand-ins only read stdin, sleep or spin; they are written into a mkdtemp directory that this
          script removes with shutil.rmtree on the exact path it created (never a computed parent).
Evidence: gate-logic class (§11.4.289(C)(2)). Boundary: RUSAGE_CHILDREN counts only children that were waited
          for; CPU time of a grandchild the guard does not wait for would not be counted (the guard starts no
          processes; this is measured nowhere here).
"""
import ast
import json
import os
import resource
import shutil
import subprocess
import sys
import tempfile
import time

# Order matters: `burn` runs before `sleep`, so a measure that is not a per-child delta (for example a
# before value read from RUSAGE_SELF) carries the burn's CPU into the sleep row and fails the sleep check.
STANDINS = {
    "idle": "import sys\nsys.stdin.read()\n",
    "burn": "import sys, time\nsys.stdin.read()\nt = time.process_time()\nwhile time.process_time() - t < %(s)s:\n    pass\n",
    "sleep": "import sys, time\nsys.stdin.read()\ntime.sleep(%(s)s)\n",
    "hang": "import sys, time\nsys.stdin.read()\ntime.sleep(60)\n",
}


def load_guard_cpu_run(suite):
    tree = ast.parse(open(suite, encoding="utf-8").read(), suite)
    fns = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "guard_cpu_run"]
    if len(fns) != 1:
        print("FAIL: guard_cpu_run() found %d times in %s" % (len(fns), suite))
        return None
    ns = {"json": json, "os": os, "resource": resource, "subprocess": subprocess, "sys": sys, "time": time}
    exec(compile(ast.Module(body=fns, type_ignores=[]), suite, "exec"), ns)
    return ns


def main():
    if len(sys.argv) not in (2, 3):
        print(__doc__)
        return 2
    secs = float(sys.argv[2]) if len(sys.argv) == 3 else 3.0
    ns = load_guard_cpu_run(sys.argv[1])
    if ns is None:
        return 1
    root = tempfile.mkdtemp(prefix="cpu_vs_wall.")
    res = {}
    try:
        for name, src in STANDINS.items():
            path = os.path.join(root, name + ".py")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src % {"s": secs})
            ns["GUARD"] = path
            res[name] = ns["guard_cpu_run"]("{}", None, timeout=2 if name == "hang" else 60)
            print("%s\trc=%d\tcpu=%.2f\twall=%.2f" % ((name,) + res[name]), flush=True)
    finally:
        if root and os.path.basename(root).startswith("cpu_vs_wall.") and os.path.isdir(root):
            shutil.rmtree(root)
    checks = [
        ("idle: CPU < 0.5 s", res["idle"][0] == 0 and res["idle"][1] < 0.5),
        ("sleep: CPU < 0.5 s while wall >= %.1f s" % secs, res["sleep"][1] < 0.5 and res["sleep"][2] >= secs),
        ("burn: CPU >= %.1f s" % (0.8 * secs), res["burn"][1] >= 0.8 * secs),
        ("hang: exit status -1 at the hang net", res["hang"][0] == -1),
    ]
    bad = 0
    for label, ok in checks:
        print("%s %s" % ("PASS" if ok else "FAIL", label))
        bad += not ok
    print("cpu_vs_wall: checks=%d failed=%d" % (len(checks), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
