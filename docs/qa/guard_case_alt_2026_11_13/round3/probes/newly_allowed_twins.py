#!/usr/bin/env python3
"""newly_allowed_twins.py - round-3 fixer: harmless shell twins of the two rows round 3 allows and bd0036bd blocked.

Purpose : the verdict-change list (out/changes.tsv) has two `newly-allowed` rows: E11 `P | sh <&-` and K06
          `lit | g() { sh; }` (a definition only). A newly allowed row is safe only if a real shell does not run
          the piped text. This script runs the harmless twin of each (the piped text is `echo PIPE_RAN`), next to
          a positive control that must run it (the same pipe into a plain `sh` / `{ sh; }`), and the class-change
          row E10 `P | sh <&3` for information, in bash and dash, through twins_pg (own process group, killed on a
          timeout, swept at exit).
Usage   : CASEALT_TWINS_PY=<round-2 twins.py> python3 -I newly_allowed_twins.py SANDBOX_PARENT
Output  : one line per (row, shell): id, shell, rc, ran (PIPE_RAN seen), expected; then a verdict line.
Exit    : 0 when every row matches its expectation and every positive control ran; 1 otherwise (a control that did
          not run means the twin cannot see, BLIND).
Safety  : no destructive text: every twin only echoes a marker.
Evidence: gate-logic class (§11.4.289(C)(2)); bash and dash of this host only.
"""
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import twins_pg  # noqa: E402

LIT = "echo 'echo PIPE_RAN'"
ROWS = [  # id, text, expected: "no" (must not run), "yes" (control, must run), "info"
    ("E11", LIT + " | sh <&-\n", "no"),
    ("E11c", LIT + " | sh\n", "yes"),
    ("K06", LIT + " | g() { sh; }\n", "no"),
    ("K06b", LIT + " | g() { sh; }\ng\n", "no"),
    ("K06c", LIT + " | { sh; }\n", "yes"),
    ("E10", LIT + " | sh <&3\n", "info"),
]


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    box = tempfile.mkdtemp(prefix="newly_allowed_", dir=sys.argv[1])
    home = tempfile.mkdtemp(prefix="home_", dir=box)
    bad = 0
    for rid, text, exp in ROWS:
        for sh in twins_pg.SHELLS:
            path = os.path.join(box, rid + ".sh")
            with open(path, "w") as fh:
                fh.write(text)
            out, rc = twins_pg._run([sh, path], box, {"PATH": "/usr/bin:/bin", "HOME": home}, 5)
            ran = "PIPE_RAN" in out
            ok = exp == "info" or (exp == "yes") == ran
            bad += not ok
            print("%s\t%s\trc=%s\tran=%s\texpected=%s\t%s" % (rid, os.path.basename(sh), rc, ran, exp,
                                                               "ok" if ok else "MISMATCH"))
    print("verdict: %s (%d mismatches)" % ("PASS" if not bad else "FAIL", bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
