"""explore4.py - controls for the pipe-into-case finding (which shapes base already allowed) and new
probes on arm-body cd, function-from-top-level labels, tracker agreement and the second reading.
Payloads only; sent as JSON, never executed."""
import sys
from glib import run, short, DEL, MARK, HM, HOMEDIR

F_DEL = "f() { echo '%s'; }\n" % DEL("~")
P = []


def probe(pid, label, text, cwd=None, tools=("Bash", "Write")):
    P.append((pid, label, text, cwd, tools))


# --- controls: which pipe-into-case shapes base already allowed with a SINGLE pattern (pre-existing) ---
probe("X03c", "multi-line single-pattern control for X03", F_DEL + 'f | case "$m" in\n  b) sh ;;\nesac\n')
probe("X18c", "if/then multi-line single-pattern control for X18", F_DEL + 'f | if :; then\n  case "$m" in\n    b) sh ;;\n  esac\nfi\n')
probe("X19c", "while-read single-pattern control for X19", F_DEL + 'f | while read -r l; do\n  case "$l" in\n    b) sh ;;\n  esac\ndone\n')
probe("X23m", "X23 with an allow marker (class P literal in the pipe source)",
      "echo '%s' | case \"$m\" in a|b) bash ;; esac\n%s\n" % (DEL(HM), MARK))
probe("X23mc", "X23 single-pattern control with marker", "echo '%s' | case \"$m\" in b) bash ;; esac\n%s\n" % (DEL(HM), MARK))
probe("Y17", "exec sh in arm after alternation, piped literal", "echo '%s' | case \"$m\" in a|b) exec sh ;; esac\n" % DEL(HM))
probe("Y17c", "control single pattern", "echo '%s' | case \"$m\" in b) exec sh ;; esac\n" % DEL(HM))
probe("Y18", "first arm alternation, second arm sh single pattern, piped literal",
      "echo '%s' | case \"$m\" in a|b) : ;; x) sh ;; esac\n" % DEL(HM))
probe("Y19", "arm body sh after alternation inside { } group fed by a pipe",
      "echo '%s' | { case \"$m\" in a|b) sh ;; esac; }\n" % DEL(HM))
probe("Y19c", "control single pattern", "echo '%s' | { case \"$m\" in b) sh ;; esac; }\n" % DEL(HM))
# --- after esac: a real pipe out of the case ---
probe("Y08", "case with alternation piped out into sh after esac", "case \"$m\" in a|b) echo '%s' ;; esac | sh\n" % DEL(HM))
probe("Y08c", "control single pattern", "case \"$m\" in b) echo '%s' ;; esac | sh\n" % DEL(HM))
# --- arm-body cd (second reading) ---
probe("Y01", "pushd / in an alternation arm, then relative home", 'case "$m" in a|b) pushd / ;; esac\n%s\n' % DEL("home"))
probe("Y01c", "control single pattern", 'case "$m" in b) pushd / ;; esac\n%s\n' % DEL("home"))
probe("Y02", "cd / in a { } group in an alternation arm, then relative home", 'case "$m" in a|b) { cd /; } ;; esac\n%s\n' % DEL("home"))
probe("Y02c", "control single pattern", 'case "$m" in b) { cd /; } ;; esac\n%s\n' % DEL("home"))
probe("Y14", "cd / in alternation arm then relative home (Write: no cwd)", 'case "$m" in a|b) cd / ;; esac\n%s\n' % DEL("home"), tools=("Write",))
probe("Y15", "cd ~/.. in an alternation arm, then relative user dir", 'case "$m" in a|b) cd ~/.. ;; esac\n%s\n' % DEL("casealt-user"))
probe("Y15c", "control single pattern", 'case "$m" in b) cd ~/.. ;; esac\n%s\n' % DEL("casealt-user"))
probe("Y16", "arm cd /tmp/x run from payload cwd /home, then delete .", 'case "$m" in a|b) cd /tmp/x ;; esac\n%s\n' % DEL("."), cwd=HM, tools=("Bash",))
probe("Y16c", "control single pattern", 'case "$m" in b) cd /tmp/x ;; esac\n%s\n' % DEL("."), cwd=HM, tools=("Bash",))
probe("Y13", "NUL-split target after an alternation arm cd /", 'case "$m" in a|b) cd / ;; esac\n%s\n' % DEL("ho\0me"))
# --- function bodies called from the top level ---
probe("Y04", "function with alternation arm cd /, called at top level, then relative home",
      'g() {\n  case "$1" in\n    a|b) cd / ;;\n  esac\n}\ng a\n%s\n' % DEL("home"))
probe("Y05", "same function defined after a state risk (eval)",
      'eval :\ng() {\n  case "$1" in\n    a|b) cd / ;;\n  esac\n}\ng a\n%s\n' % DEL("home"))
probe("Y06", "function called inside $( ) at the top level, arm cd / affects nothing outside",
      'g() {\n  case "$1" in\n    a|b) cd / ;;\n  esac\n}\nx=$(g a)\n%s\n' % DEL("home"))
probe("Y07", "two functions, identical bodies, second after a risk",
      'g() { case "$1" in a|b) cd / ;; esac; }\neval :\nh() { case "$1" in a|b) cd / ;; esac; }\nh a\n%s\n' % DEL("home"))
probe("Y09", "function with alternation arm sh, called with a piped literal",
      'g() { case "$1" in a|b) sh ;; esac; }\necho \'%s\' | g a\n' % DEL(HM))
probe("Y09c", "control single pattern", 'g() { case "$1" in b) sh ;; esac; }\necho \'%s\' | g b\n' % DEL(HM))
# --- tracker agreement: segmenter/scanner shapes ---
probe("Y10", "unquoted ${x//a|b/c} before a case alternation with arm sh, piped literal",
      "echo ${x//a|b/c}\necho '%s' | case \"$m\" in a|b) sh ;; esac\n" % DEL(HM))
probe("Y11", "[[ =~ a|b ]] regex bar then sh",
      "echo '%s' | [[ $m =~ a|b ]] && sh\n" % DEL(HM))
probe("Y12", "comment containing a|b) before a real pipe into sh",
      "# a|b)\necho '%s' |sh\n" % DEL(HM))

if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r1", "fix"]
    for pid, label, text, cwd, tools in P:
        for tool in tools:
            cells = [short(run(g, tool, text, cwd=cwd)) for g in guards]
            print("%s\t%s\t%s\t%s" % (pid, tool, "\t".join(cells), label))
