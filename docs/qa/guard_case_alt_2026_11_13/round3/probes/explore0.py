"""explore0.py - baseline semantics of input routes (payloads only, sent as JSON, never executed)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM

F = "f() { echo '%s'; }\n" % DEL("~")
L = "echo '%s'" % DEL(HM)
P = [
    ("d01", "f | sh", F + "f | sh\n"),
    ("d02", "lit | sh", L + " | sh\n"),
    ("d03", "sh <<< lit", "sh <<< '%s'\n" % DEL(HM)),
    ("d04", "sh < <(lit)", "sh < <(%s)\n" % L),
    ("d05", "sh < <(f)", F + "sh < <(f)\n"),
    ("d06", "sh < file", "sh < /tmp/x.sh\n"),
    ("d07", "f | { :; sh; }", F + "f | { :; sh; }\n"),
    ("d08", "f | ( :; sh )", F + "f | ( :; sh )\n"),
    ("d09", "f | if :; then sh; fi", F + "f | if :; then sh; fi\n"),
    ("d10", "f | while read l; do sh; done", F + "f | while read -r l; do sh; done\n"),
    ("d11", "f | for x in a; do sh; done", F + "f | for x in a; do sh; done\n"),
    ("d12", "f | until false; do sh; done", F + "f | until false; do sh; done\n"),
    ("d13", "f | select", F + "f | select x in a; do sh; done\n"),
    ("d14", "lit | g (g body sh)", "g() { sh; }\n" + L + " | g\n"),
    ("d15", "lit | eval sh", L + " | eval sh\n"),
    ("d16", "lit | eval ':; sh'", L + " | eval ':; sh'\n"),
    ("d17", "lit | bash -c sh", L + " | bash -c sh\n"),
    ("d18", "lit | echo $(sh)", L + ' | echo "$(sh)"\n'),
    ("d19", "lit | x=$(sh)", L + " | x=$(sh)\n"),
    ("d20", "{ :; sh; } <<< lit", "{ :; sh; } <<< '%s'\n" % DEL(HM)),
    ("d21", "{ :; sh; } < <(lit)", "{ :; sh; } < <(%s)\n" % L),
    ("d22", "heredoc | while", "cat <<'E' | while read -r l; do sh; done\n%s\nE\n" % DEL(HM)),
    ("d23", "f |& { :; sh; }", F + "f |& { :; sh; }\n"),
    ("d24", "lit | xargs rm", "echo %s | xargs %s %s\n" % (HM, "r" + "m", "-r" + "f")),
    ("d25", "lit | { :; xargs rm; }", "echo %s | { :; xargs %s %s; }\n" % (HM, "r" + "m", "-r" + "f")),
    ("d26", "lit | tee >(sh)", L + " | tee >(sh)\n"),
    ("d27", "nothing piped: { :; sh; }", "{ :; sh; }\n"),
    ("d28", "nothing piped: while read; do sh; done", "while read -r l; do sh; done\n"),
    ("d29", "sh <<< $x (unknown)", 'sh <<< "$x"\n'),
    ("d30", "{ :; sh; } <<< $x", '{ :; sh; } <<< "$x"\n'),
    ("d31", "f | ( sh )", F + "f | ( sh )\n"),
    ("d32", "lit | coproc sh", L + " | coproc sh\n"),
    ("d33", "sh 0<<< lit", "sh 0<<< '%s'\n" % DEL(HM)),
    ("d34", "lit | ! { :; sh; }", L + " | ! { :; sh; }\n"),
    ("d35", "lit | time { :; sh; }", L + " | time { :; sh; }\n"),
]
if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r2"]
    for pid, label, text in P:
        for tool in ("Bash",):
            cells = [short(run(g, tool, text)) for g in guards]
            print("%s\t%s\t%s\t%s" % (pid, tool, "\t".join(cells), label))
