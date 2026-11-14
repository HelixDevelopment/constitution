"""surv1.py - candidate killers for surviving mutants R3M01/R3M02 (payloads only, JSON on stdin)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM
NX = "/nonexistent/casealt-r3-input"
L = "echo '%s'" % DEL(HM)
P = [
    ("s01", "lit | a=( newline sh newline )", L + " | a=(\nsh\n)\n"),
    ("s02", "lit | { sh; } < NX", L + " | { sh; } < %s\n" % NX),
    ("s03", "lit | ( sh ) < NX", L + " | ( sh ) < %s\n" % NX),
    ("s04", "lit | while sh; do :; done < NX", L + " | while sh; do :; done < %s\n" % NX),
    ("s05", "lit | { { :; sh; }; }", L + " | { { :; sh; }; }\n"),
    ("s06", "lit | if sh; then :; fi < NX", L + " | if sh; then :; fi < %s\n" % NX),
    ("s07", "lit | a=(x\nsh) (array closes on the sh line)", L + " | a=(x\nsh)\n"),
]
if __name__ == "__main__":
    guards = sys.argv[1:]
    for pid, label, text in P:
        print("%s\t%s\t%s" % (pid, "\t".join(short(run(g, "Bash", text)) for g in guards), label))
