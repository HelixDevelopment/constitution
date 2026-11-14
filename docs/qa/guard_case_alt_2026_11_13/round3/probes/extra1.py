"""extra1.py - round-3 fixer probes for unlabelled alternations (labels off / brace-nested), with and without a marker."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM, MARK
L = "echo '%s'" % DEL(HM)
P = [
    ("E01", "pipe into { case a|b) sh }", L + ' | { case "$m" in a|b) sh ;; esac; }\n'),
    ("E02", "E01 + marker", L + ' | { case "$m" in a|b) sh ;; esac; }\n' + MARK + "\n"),
    ("E03", "nothing piped { case a|b) sh } (r2 fail-closed U)", '{ case "$m" in a|b) sh ;; esac; }\n'),
    ("E04", "after eval risk: pipe into case a|b) sh + marker", "eval :\n" + L + ' | case "$m" in a|b) sh ;; esac\n' + MARK + "\n"),
    ("E05", "after eval risk, g def after risk, called with pipe + marker", 'eval :\ng() { case "$1" in a|b) sh ;; esac; }\n' + L + " | g a\n" + MARK + "\n"),
    ("E06", "twin bodies before/after risk, h called with pipe + marker", 'g() { case "$1" in a|b) sh ;; esac; }\neval :\nh() { case "$1" in a|b) sh ;; esac; }\n' + L + " | h a\n" + MARK + "\n"),
    ("E07", "subshell array then closer redir (no input)", 'a=(x y) <<< "%s"\n' % DEL(HM)),
    ("E08", "subshell ( cat ) <<< lit | sh", "( cat ) <<< '%s' | sh\n" % DEL(HM)),
    ("E09", "P | sh <&0", L + " | sh <&0\n"),
    ("E10", "P | sh <&3", L + " | sh <&3\n"),
    ("E11", "P | sh <&-", L + " | sh <&-\n"),
    ("E12", "xargs own file after pipe", "echo %s | xargs %s %s < /tmp/r3_list\n" % (HM, "r" + "m", "-r" + "f")),
    ("E13", "case (a|b) leading paren alternation piped", L + ' | case "$m" in (a|b) sh ;; esac\n'),
    ("E14", "E13 + marker", L + ' | case "$m" in (a|b) sh ;; esac\n' + MARK + "\n"),
    ("E15", "while read; done <&3 with sh inside", "while read -r l; do sh; done <&3\n"),
    ("E16", "{ sh; } <&0 piped", L + " | { :; sh; } <&0\n"),
]
if __name__ == "__main__":
    guards = sys.argv[1:] or ["base", "r2", "fix"]
    for pid, label, text in P:
        cells = [short(run(g, "Bash", text)) for g in guards]
        print("%s\t%s\t%s" % (pid, "\t".join(cells), label))
