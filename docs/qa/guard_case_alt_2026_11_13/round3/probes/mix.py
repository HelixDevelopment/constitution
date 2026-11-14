"""mix.py - mixed-arm cwd combinations (labelled top-level arm + unlabelled function arm); JSON payloads only."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL
BODY = 'g() { case "$1" in c|d) cd home ;; esac; }\n'
P = [
    ("MX1", "good+bad twin body, labelled top arm cd /, call g, delete casealt-user (cwd /tmp)",
     BODY + 'case "$m" in a|b) cd / ;; esac\neval :\n' + BODY + "g c\n" + DEL("casealt-user") + "\n", "/tmp"),
    ("MX2", "labelled top arm cd /, risk, unlabelled top arm cd home, delete casealt-user (cwd /tmp)",
     'case "$m" in a|b) cd / ;; esac\neval :\ncase "$s" in c|d) cd home ;; esac\n' + DEL("casealt-user") + "\n", "/tmp"),
    ("MX3", "two labelled arms (I07 shape, PE-5)",
     'case "$m" in a|b) cd / ;; esac\ncase "$s" in c|d) cd home ;; esac\n' + DEL("casealt-user") + "\n", "/tmp"),
    ("MX4", "single-pattern arms (base reading: always run)",
     'case "$m" in b) cd / ;; esac\neval :\ncase "$s" in d) cd home ;; esac\n' + DEL("casealt-user") + "\n", "/tmp"),
]
if __name__ == "__main__":
    guards = sys.argv[1:]
    for pid, label, text, cwd in P:
        print("%s\t%s\t%s" % (pid, "\t".join(short(run(g, "Bash", text, cwd=cwd)) for g in guards), label))
