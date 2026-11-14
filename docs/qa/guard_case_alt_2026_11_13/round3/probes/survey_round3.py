#!/usr/bin/env python3
"""survey_round3.py - send every tracked *.sh / *.bash file of a tree, whole, to a guard as a Write payload.

Purpose : the round-2 survey (../../probes/survey.py) with the worker count taken from SURVEY_JOBS (default 2,
          the round-3 host-load limit) instead of a fixed 3; the payload, environment and output format are
          the round-2 ones, so the two runs are comparable file by file.
Usage   : SURVEY_JOBS=<n> python3 -I survey_round3.py TREE OUT_TSV GUARD
Output  : OUT_TSV, one row per file: guard exit code <TAB> path <TAB> guard stderr (first 600 characters).
Safety  : file contents go to the guard as JSON on stdin only; nothing is executed by a shell.
Exit    : 0 after writing; a measurement, not a gate.
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import concurrent.futures as cf
import json
import os
import subprocess
import sys

root, out, guard = sys.argv[1], sys.argv[2], sys.argv[3]
files = subprocess.run(["git", "-C", root, "ls-files", "*.sh", "*.bash"], capture_output=True, text=True).stdout.split()


def one(f):
    p = os.path.join(root, f)
    try:
        txt = open(p, encoding="utf-8", errors="surrogateescape").read()
    except Exception as e:  # noqa: BLE001 - recorded in the row
        return f, -1, str(e)
    try:
        js = json.dumps({"tool_name": "Write", "tool_input": {"file_path": p, "content": txt}, "cwd": root})
    except Exception as e:  # noqa: BLE001 - recorded in the row
        return f, -2, str(e)
    r = subprocess.run([sys.executable, "-I", guard], input=js, capture_output=True, text=True,
                       env={"PATH": "/usr/bin:/bin", "HOME": "/home/milosvasic"}, timeout=300)
    return f, r.returncode, " | ".join(r.stderr.strip().split("\n"))[:600]


with cf.ThreadPoolExecutor(max(1, int(os.environ.get("SURVEY_JOBS", "2")))) as ex, open(out, "w") as o:
    for f, rc, msg in ex.map(one, files):
        o.write("%d\t%s\t%s\n" % (rc, f, msg))
