"""explore3.py - stdin redirected into a case with an alternation; heredoc/here-string variants."""
import sys
from glib import run, short, DEL, MARK, HM

P = []


def probe(pid, label, text, cwd=None, tools=("Bash", "Write")):
    P.append((pid, label, text, cwd, tools))


probe("X25", "here-string into case, arm sh after alternation", 'case "$m" in a|b) sh ;; esac <<< "%s"\n' % DEL("~"))
probe("X25c", "control single pattern", 'case "$m" in b) sh ;; esac <<< "%s"\n' % DEL("~"))
probe("X26", "heredoc into case (esac owner), arm sh after alternation",
      "case \"$m\" in a|b) sh ;; esac <<'EOF'\n%s\nEOF\n" % DEL("~"))
probe("X26c", "control single pattern", "case \"$m\" in b) sh ;; esac <<'EOF'\n%s\nEOF\n" % DEL("~"))
probe("X27", "heredoc on the arm body itself", "case \"$m\" in a|b) sh <<'EOF'\n%s\nEOF\n;; esac\n" % DEL("~"))
probe("X28", "here-string on the arm body itself", 'case "$m" in a|b) sh <<< "%s" ;; esac\n' % DEL("~"))
probe("X29", "pipe from arm body output into sh inside arm", "case \"$m\" in a|b) echo '%s' | sh ;; esac\n" % DEL("~"))
probe("X30", "process substitution feeding case", 'case "$m" in a|b) sh ;; esac < <(echo "%s")\n' % DEL("~"))

if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r1", "fix"]
    for pid, label, text, cwd, tools in P:
        for tool in tools:
            cells = [short(run(g, tool, text, cwd=cwd)) for g in guards]
            print("%s\t%s\t%s\t%s" % (pid, tool, "\t".join(cells), label))
