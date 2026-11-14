"""probe_extra.py - round-3 fixer: the last shapes named in the README's boundaries, on base, r2 and fix.

Usage: python3 -I probe_extra.py [GUARD ...]   (default: base r2 fix)
Rows: id <TAB> guard verdict per guard <TAB> label. Payloads are assembled in Python (h.py) and sent to the guard
as JSON on stdin; nothing here is run by a shell. Harmless rows use `echo hi` as the piped code.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM, MARK, RM, RF

L = "echo '%s'" % DEL(HM)
ROWS = [
    ("bt_while", L + " | while [[ a < b ]]; do sh; break; done\n", "[[ a<b ]] opens a while fed by the pipe"),
    ("bt_if", L + " | if [[ a < b ]]; then sh; fi\n", "[[ a<b ]] as an if condition, sh in the body"),
    ("bt_brace", L + " | { [[ a < b ]]; sh; }\n", "[[ a<b ]] first in a piped brace group"),
    ("bt_and", L + " | { [[ a < b ]] && sh; }\n", "[[ a<b ]] && sh in a piped brace group"),
    ("bt_harmless", "echo 'echo hi' | while [[ a < b ]]; do sh; break; done\n", "harmless control"),
    ("bt_alone", "[[ a < b ]] && echo ok\n", "nothing piped, nothing to block"),
    ("stage_sh_c", "cat <<'EOT' | sh -c 'echo x'\n%s\nEOT\n" % DEL(HM),
     "heredoc into a stage sh -c (the shell does not read the heredoc)"),
    ("dsub_sh_c", "cat <<'EOT' | grep -c \"$(sh -c 'echo x')\"\n%s\nEOT\n" % DEL(HM),
     "heredoc, sh -c inside a later stage's $( )"),
    ("tee_owner_file", "tee >(sh) >/dev/null < /tmp/r3_no_such_file; wait\n", "a writer whose own input is a file"),
    ("sh_file_alone", "sh < /tmp/r3_no_such_file\n", "a shell reading a script file, nothing piped (file content unknown)"),
    ("lit_sh_file", L + " | sh < /tmp/r3_no_such_file\n", "a literal piped, the shell's own file redirection wins"),
    ("xargs_file_alone", "xargs %s %s < /tmp/r3_no_such_file\n" % (RM, RF), "xargs delete reading a file, nothing piped"),
    ("pe18_pipe_cat", L + " | cat | sh\n", "PE-18: a literal through a second reader (cat) into sh"),
    ("pe18_pipe_cat_mark", L + " | cat | sh\n" + MARK + "\n", "PE-18 with an allow marker"),
    ("pe18_tee_here", "tee <<< '%s' | sh\n" % DEL(HM), "PE-18: tee <<< literal into sh"),
    ("pe18_tee_here_mark", "tee <<< '%s' | sh\n" % DEL(HM) + MARK + "\n", "PE-18 tee with an allow marker"),
]


def main():
    guards = sys.argv[1:] or ["base", "r2", "fix"]
    print("\t".join(["id"] + guards + ["label"]))
    for rid, text, label in ROWS:
        cells = [short(run(g, "Bash", text)) for g in guards]
        print("\t".join([rid] + cells + [label]), flush=True)


if __name__ == "__main__":
    main()
