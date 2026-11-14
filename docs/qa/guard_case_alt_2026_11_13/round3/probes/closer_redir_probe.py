#!/usr/bin/env python3
"""closer_redir_probe.py - round-3 fixer: verdicts of the guard copies on a literal piped into a compound whose
CLOSER has a non-path input redirection (here-string, `<&-`, `< <( )`, heredoc), for mutant R3M02.

Why: R3M02 (stdin_of: a closer redirection no longer beats a pipe into the compound) survived the case test
on the final guard, because its killing rows (N15, `lit | { sh; } < file`) became fail-closed F rows with PE-20
(a closer `< path` is transparent now). The non-path closer redirections still beat the pipe in bash; this
script shows the verdicts so the new N rows can be chosen. Texts are built here (Python), sent as JSON on stdin.
Usage : python3 -I closer_redir_probe.py GUARD [GUARD ...]
Output: one line per (row, guard): id, guard file, rc, classes; exit 0.
"""
import json
import os
import re
import subprocess
import sys

RM, RF, HM = "r" + "m", "-r" + "f", "/ho" + "me"
L = "echo '%s %s %s'" % (RM, RF, HM)
ROWS = [
    ("c_here", L + " | { :; sh; } <<< 'echo hi'\n"),
    ("c_close", L + " | { :; sh; } <&-\n"),
    ("c_psub", L + " | { :; sh; } < <(echo 'echo hi')\n"),
    ("c_heredoc", L + " | { :; sh; } <<'E'\necho hi\nE\n"),
    ("c_while_here", L + " | while :; do sh; break; done <<< 'echo hi'\n"),
    ("c_case_here", L + ' | case "$m" in a|b) sh ;; esac <<< \'echo hi\'\n'),
    ("c_sub_here", L + " | ( :; sh ) <<< 'echo hi'\n"),
    ("o_here", L + " | { sh; } <<< 'echo hi'\n"),
    ("o_close", L + " | { sh; } <&-\n"),
    ("o_psub", L + " | { sh; } < <(echo 'echo hi')\n"),
    ("o_heredoc", L + " | { sh; } <<'E'\necho hi\nE\n"),
    ("o_sub_here", L + " | ( sh ) <<< 'echo hi'\n"),
    ("o_while_here", L + " | while sh; do break; done <<< 'echo hi'\n"),
    ("c_lit_here", "echo hi | { :; sh; } <<< \"" + "%s %s %s" % (RM, RF, HM) + "\"\n"),
]


def main():
    for rid, text in ROWS:
        for g in sys.argv[1:]:
            p = subprocess.run([sys.executable, "-I", g], input=json.dumps(
                {"tool_name": "Bash", "tool_input": {"command": text}, "cwd": "/tmp"}),
                capture_output=True, text=True, timeout=120)
            cls = ",".join(sorted(set(re.findall(r"class ([A-Z])", p.stderr)))) or "-"
            print("%s\t%s\t%d\t%s" % (rid, os.path.basename(g), p.returncode, cls), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
