"""explore1.py - first reviewer probes, round 2. Payloads built here, sent as JSON; nothing executed."""
import sys
from glib import run, short, DEL, MARK, HOMEDIR, HM

F_DEL = "f() { echo '%s'; }\n" % DEL("~")

P = []


def probe(pid, label, text, cwd=None, tools=("Bash", "Write")):
    P.append((pid, label, text, cwd, tools))


# pipe into a case statement whose matching arm body is a shell
probe("X01", "pipe into case, arm body sh after alternation", F_DEL + 'f | case "$m" in a|b) sh ;; esac\n')
probe("X02", "pipe into case, arm body sh, single pattern (control)", F_DEL + 'f | case "$m" in b) sh ;; esac\n')
probe("X03", "pipe into case, multi-line arm body sh after alternation",
      F_DEL + 'f | case "$m" in\n  a|b) sh ;;\nesac\n')
probe("X04", "pipe into case, arm body bash -s after alternation", F_DEL + 'f | case "$m" in a|b) bash -s ;; esac\n')
probe("X05", "lit echo pipe into case alternation arm sh", "echo '%s' | case \"$m\" in a|b) sh ;; esac\n" % DEL("~"))
probe("X06", "lit echo pipe into case single arm sh (control)", "echo '%s' | case \"$m\" in b) sh ;; esac\n" % DEL("~"))
# pattern-word assignment carrying the only definition of a later target
probe("X07", "pattern word D=/home, later delete $D, marker",
      'case "$m" in D=%s|x) : ;; esac\n%s\n%s\n' % (HM, DEL('"$D"'), MARK))
probe("X08", "pattern word D=/home, later delete $D, no marker",
      'case "$m" in D=%s|x) : ;; esac\n%s\n' % (HM, DEL('"$D"')))
# function called as a pattern word; body deletes home
probe("X09", "function name as a pattern word (never runs)",
      "h() { %s; }\ncase \"$m\" in a|h|b) : ;; esac\n" % DEL(HM))
probe("X10", "uncalled function with protected delete (control)", "h() { %s; }\n:\n" % DEL(HM))
# arm-body cd chained after && in the same arm statement
probe("X11", "arm body cd / && :, then relative delete home, cwd /home/casealt-user",
      'case "$m" in a|b) cd / && : ;; esac\n%s\n' % DEL("home"), cwd=HOMEDIR, tools=("Bash",))
probe("X12", "arm body : ; cd /tmp/x (second statement), cwd /home, delete casealt-user",
      'case "$m" in a|b) : ; cd /tmp/x ;; esac\n%s\n' % DEL("casealt-user"), cwd=HM, tools=("Bash",))
probe("X13", "arm body cd /tmp/x first stmt, cwd /home, delete casealt-user",
      'case "$m" in a|b) cd /tmp/x ;; esac\n%s\n' % DEL("casealt-user"), cwd=HM, tools=("Bash",))

if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r1", "fix"]
    for pid, label, text, cwd, tools in P:
        for tool in tools:
            cells = [short(run(g, tool, text, cwd=cwd)) for g in guards]
            print("%s\t%s\t%s\t%s" % (pid, tool, "\t".join(cells), label))
