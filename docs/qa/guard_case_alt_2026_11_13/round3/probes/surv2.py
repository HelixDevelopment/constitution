"""surv2.py - candidate killers for surviving mutants R3M14, R3M15, R3M26 (payloads only, JSON on stdin)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM
NX = "/nonexistent/casealt-r3-input"
L = "echo '%s'" % DEL(HM)
P = [
    ("t01", "R3M14: lit | case (b) sh, single paren pattern, one line", L + ' | case "$m" in (b) sh ;; esac\n'),
    ("t02", "R3M14: case (b) delete home, one line, nothing piped", 'case "$m" in (b) %s ;; esac\n' % DEL(HM)),
    ("t03", "R3M14: lit | case (b) bash -s", L + ' | case "$m" in (b) bash -s ;; esac\n'),
    ("t04", "R3M15: risk, case newline (a|b) sh <<< $x", 'eval :\ncase "$m" in\n(a|b) sh <<< "$x" ;;\nesac\n'),
    ("t05", "R3M15: lit | case newline (a|b) sh", L + ' | case "$m" in\n(a|b) sh ;;\nesac\n'),
    ("t06", "R3M15: risk, lit | case newline (a|b) sh", 'eval :\n' + L + ' | case "$m" in\n(a|b) sh ;;\nesac\n'),
    ("t07", "R3M15: lit | case newline (a|b) { sh; } < NX", L + ' | case "$m" in\n(a|b) { sh; } < %s ;;\nesac\n' % NX),
    ("t08", "R3M15: risk, lit | case newline (a|b) x < NX; sh", 'eval :\n' + L + ' | case "$m" in\n(a|b) sh <<< "$x" ;;\nesac\n'),
    ("t09", "R3M26: lit | case newline b) { sh; } < NX", L + ' | case "$m" in\nb) { sh; } < %s ;;\nesac\n' % NX),
    ("t10", "R3M26: lit | case newline b) ( sh ) < NX", L + ' | case "$m" in\nb) ( sh ) < %s ;;\nesac\n' % NX),
    ("t11", "R3M26: lit | case newline b) while sh; do :; done < NX", L + ' | case "$m" in\nb) while sh; do :; done < %s ;;\nesac\n' % NX),
    ("t12", "R3M26: case newline b) { sh; } <<< lit", 'case "$m" in\nb) { sh; } <<< \'%s\' ;;\nesac\n' % DEL(HM)),
    ("t13", "R3M26: case newline (b) { sh; } <<< lit", 'case "$m" in\n(b) { sh; } <<< \'%s\' ;;\nesac\n' % DEL(HM)),
]
if __name__ == "__main__":
    guards = sys.argv[1:]
    for pid, label, text in P:
        print("%s\t%s\t%s" % (pid, "\t".join(short(run(g, "Bash", text)) for g in guards), label))
