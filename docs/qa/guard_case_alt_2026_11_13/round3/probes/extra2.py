"""extra2.py - >( ) writer routes and further compound-input shapes (payloads as JSON only)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM, MARK
L = "echo '%s'" % DEL(HM)
P = [
    ("W01", "lit | tee >(sh)", L + " | tee >(sh)\n"),
    ("W02", "lit | tee >(sh) + marker", L + " | tee >(sh)\n" + MARK + "\n"),
    ("W03", "echo lit > >(sh)", L + " > >(sh)\n"),
    ("W04", "echo lit > >(sh) + marker", L + " > >(sh)\n" + MARK + "\n"),
    ("W05", "echo hi > >(sh) (harmless)", "echo hi > >(sh)\n"),
    ("W06", "cat file > >(sh) (unknown)", "cat /tmp/x > >(sh)\n"),
    ("W07", "lit | cat > >(sh)", L + " | cat > >(sh)\n"),
    ("W08", "ls > >(sh) (unknown writer)", "ls > >(sh)\n"),
    ("W09", "printf lit > >(bash)", "printf '%%s\\n' '%s' > >(bash)\n" % DEL(HM)),
    ("W10", "lit | tee >(cat) (no shell)", L + " | tee >(cat)\n"),
    ("K01", "( sh ) <<< lit", "( sh ) <<< '%s'\n" % DEL(HM)),
    ("K02", "{ sh; } <<< lit", "{ sh; } <<< '%s'\n" % DEL(HM)),
    ("K03", "lit | sh <<< 'echo hi' < /tmp/x (last wins: file)", L + " | sh <<< 'echo hi' < /tmp/x\n"),
    ("K04", "lit | sh < /tmp/x <<< lit2 (last wins: here)", "echo hi | sh < /tmp/x <<< '%s'\n" % DEL(HM)),
    ("K05", "lit | { :; sh; } < /tmp/x (closer wins)", L + " | { :; sh; } < /tmp/x\n"),
    ("K06", "lit | g() { sh; } (definition only)", L + " | g() { sh; }\n"),
    ("K07", "g(){ sh; }; cat <<E | g (heredoc reaches g)", "g() { sh; }\ncat <<'E' | g\n%s\nE\n" % DEL(HM)),
    ("K08", "risk; case a|b) cd away; delete home (cwd /home)", "eval :\ncase \"$m\" in a|b) cd /tmp ;; esac\n%s\n" % DEL("casealt-user")),
    ("K09", "lit | ( :; sh ) <<< 'echo hi' (closer wins)", L + " | ( :; sh ) <<< 'echo hi'\n"),
    ("K10", "( :; sh ) <<< lit", "( :; sh ) <<< '%s'\n" % DEL(HM)),
]
if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r2", "fix"]
    for pid, label, text in P:
        cwd = HM if pid == "K08" else None
        cells = [short(run(g, "Bash", text, cwd=cwd)) for g in guards]
        print("%s\t%s\t%s" % (pid, "\t".join(cells), label))
