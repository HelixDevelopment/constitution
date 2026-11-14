"""explore5.py - remaining single-pattern controls. Payloads only; sent as JSON, never executed."""
import sys
from glib import run, short, DEL, HM

F_DEL = "f() { echo '%s'; }\n" % DEL("~")
P = [
    ("X04c", "control single pattern for X04", F_DEL + 'f | case "$m" in b) bash -s ;; esac\n', None),
    ("X20c", "control single pattern for X20", F_DEL + 'f |& case "$m" in b) sh ;; esac\n', None),
    ("X22c", "control single pattern for X22", "echo '%s' | case \"$m\" in b) sh ;; esac\n" % DEL("~"), None),
    ("Y05c", "control single pattern for Y05", 'eval :\ng() {\n  case "$1" in\n    b) cd / ;;\n  esac\n}\ng b\n%s\n' % DEL("home"), None),
    ("Y06c", "control single pattern for Y06", 'g() {\n  case "$1" in\n    b) cd / ;;\n  esac\n}\nx=$(g b)\n%s\n' % DEL("home"), None),
    ("Y06n", "Y06 shape without any case (cd / in g, called in $( ))", 'g() {\n  cd /\n}\nx=$(g b)\n%s\n' % DEL("home"), None),
    ("Y10c", "control single pattern for Y10", "echo ${x//a|b/c}\necho '%s' | case \"$m\" in b) sh ;; esac\n" % DEL(HM), None),
]
if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r1", "fix"]
    for pid, label, text, cwd in P:
        for tool in ("Bash", "Write"):
            cells = [short(run(g, tool, text, cwd=cwd)) for g in guards]
            print("%s\t%s\t%s\t%s" % (pid, tool, "\t".join(cells), label))
