"""twins_pg_check.py - round-3 fixer: control needles for twins_pg.py (the process-group-safe twin runner).

Usage: python3 -I twins_pg_check.py SANDBOX_PARENT     (CASEALT_TWINS_PY as for twins_pg.py)
Checks, each printed as ok/FAIL:
 1. same results as twins.py's own shell_run() on finishing texts (PIPE_RAN, a protected DEL_RAN, a relative
    DEL_RAN, nothing) for every shell;
 2. an endless pipeline-loop twin (`f | until false; do sh; done`) times out and leaves no marked process;
 3. a twin that leaves a background job with its output redirected finishes normally; sweep() finds and kills
    exactly that job (the marker sweep is the only thing that catches this case).
The endless twin is never given to the original shell_run (that is the leak this module fixes).
Exit 0 when every check is ok, 1 otherwise.
"""
import os
import sys
import tempfile
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import twins_pg as tp  # noqa: E402


def marked():
    needle = ("CASEALT_TWIN_RUN=" + tp.TOKEN).encode()
    n = 0
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                with open("/proc/%s/environ" % d, "rb") as fh:
                    if needle in fh.read().split(b"\0"):
                        n += 1
            except OSError:
                pass
    return n


def main():
    parent = sys.argv[1]
    os.makedirs(parent, exist_ok=True)
    root = tempfile.mkdtemp(prefix="twinspg.", dir=parent)
    box = os.path.join(root, "files")
    work = os.path.join(root, "w")
    os.makedirs(box)
    os.makedirs(work)
    home = "/home/casealt-user"
    fails = 0

    def ok(cond, msg):
        nonlocal fails
        print(("ok   " if cond else "FAIL ") + msg)
        if not cond:
            fails += 1

    finishing = ["echo PIPE_RAN\n", "echo 'DEL_RAN cwd=/x target=/home'\n",
                 "echo 'DEL_RAN cwd=%s target=../..'\n" % work, "echo nothing\n", "exit 3\n"]
    for sh in tp.SHELLS:
        for text in finishing:
            a = tp._orig(sh, text, work, "a", box, home)
            b = tp.shell_run(sh, text, work, "a", box, home)
            ok(a == b, "%s: same result as twins.py for %r: %r / %r" % (sh, text.strip(), a, b))
    t0 = time.time()
    rc, hits = tp.shell_run("bash", "f() { echo 'echo PIPE_RAN'; }\nf | until false; do sh; done\n", work, "", box,
                            home)
    time.sleep(0.5)
    left = marked()
    ok(rc == "timeout" and left == 0, "endless pipeline loop: rc=%r, marked processes left=%d (%.1fs)"
       % (rc, left, time.time() - t0))
    rc, hits = tp.shell_run("bash", "(sleep 60 >/dev/null 2>&1 &)\necho PIPE_RAN\n", work, "", box, home)
    time.sleep(0.3)
    before = marked()
    n = tp.sweep()
    time.sleep(0.3)
    after = marked()
    ok(rc == 0 and hits == ["PIPE_RAN"] and before == 1 and n == 1 and after == 0,
       "background job with redirected output: rc=%r hits=%r marked before=%d swept=%d after=%d"
       % (rc, hits, before, n, after))
    print("twins_pg_check: %s (%d failed)" % ("PASS" if not fails else "FAIL", fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
