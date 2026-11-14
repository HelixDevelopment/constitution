"""twin_timeouts.py - round-3 fixer: a control check of the round-2 twin oracle (../probes/twins.py) for the rows
the round-3 guard ALLOWS.

The twin runner counts a twin that runs into its 5-second timeout as harmless (its output is dropped). For a
blocked row that only means a possible over-block; for an ALLOWED row it would hide a dangerous twin. This
script re-runs, with the round-2 runner's own shell_run(), the twin of every row that twins_r3.json records as
allowed (guard exit 0), in bash and dash for every value, and reports each run that timed out, plus the rows
whose twin sends a shell's output somewhere the oracle cannot see (`$( )`, a backtick, `>( )`, `> file`).

Usage: python3 -I twin_timeouts.py TEST_FILE TWINS_PY TWINS_JSON SANDBOX_PARENT
Prints: one line per timed-out run, one line per allowed row with an output capture, and a summary line
`allowed_rows=N runs=M timeouts=T capture_rows=C`. Exit 0 when T == 0, 1 when a run timed out, 2 on a setup
error. A run of the guard is never made here; only harmless twins are run, in a fresh sandbox.
"""
import importlib.util
import json
import os
import re
import sys
import tempfile


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise SystemExit(2)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


CAPTURE = re.compile(r"\$\(|`|>\(|>\s*[^&\s|]")


def main():
    if len(sys.argv) != 5:
        print(__doc__)
        return 2
    test, twins_py, js, parent = sys.argv[1:]
    mod = load("casealt_tests", test)
    tw = load("twins_r2", twins_py)
    data = json.load(open(js, encoding="utf-8"))
    allowed = {(r["id"], r["tool"]) for r in data["probes"] if r["guard_rc"] == 0}
    os.makedirs(parent, exist_ok=True)
    root = tempfile.mkdtemp(prefix="twintimeouts.", dir=parent)
    box = os.path.join(root, "files")
    work = os.path.join(root, "w", "d1", "d2")
    os.makedirs(box)
    os.makedirs(work)
    home = mod.SCRATCH_HOME
    # control needles: an endless loop must be seen as a timeout, and a plain echo must not
    if tw.shell_run("bash", "while :; do :; done\n", work, "", box, home)[0] != "timeout" or \
            tw.shell_run("bash", "echo PIPE_RAN\n", work, "", box, home) != (0, ["PIPE_RAN"]):
        print("BLIND: the timeout needle or the echo needle failed")
        return 2
    print("needles ok: endless loop -> timeout, echo PIPE_RAN -> rc 0 with a hit")
    runs = timeouts = 0
    capture = []
    for pr in mod.PROBES:
        twin = pr["make"](mod.Build(twin=True))
        for tool in pr["tools"]:
            if (pr["id"], tool) not in allowed:
                continue
            cwd = (pr["cwd"] or work) if tool == "Bash" else work
            for sh in tw.SHELLS:
                for val in tw.VALUES:
                    rc, _hits = tw.shell_run(sh, twin, cwd, val, box, home)
                    runs += 1
                    if rc == "timeout":
                        timeouts += 1
                        print("TIMEOUT %s/%s %s m=%r" % (pr["id"], tool, sh, val))
            if CAPTURE.search(twin):
                capture.append("%s/%s" % (pr["id"], tool))
    for c in capture:
        print("CAPTURE %s: the twin sends output into a substitution, a process substitution or a file" % c)
    print("allowed_rows=%d runs=%d timeouts=%d capture_rows=%d" % (len(allowed), runs, timeouts, len(capture)))
    return 0 if timeouts == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
