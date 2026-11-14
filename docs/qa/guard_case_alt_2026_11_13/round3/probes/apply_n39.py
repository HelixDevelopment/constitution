#!/usr/bin/env python3
"""apply_n39.py - round-3 fixer: add the negative controls N39 to N44 (mutant R3M02) to the case test, once.

Why: R3M02 (stdin_of: a closer redirection no longer beats a pipe into the compound) survived the final mutant
run (`mut/out10`), because its only killing rows (N15 and its kin, `lit | { sh; } < file`) became fail-closed
F rows when PE-20 made a closer `< path` transparent. A non-path closer redirection (here-string, `<&-`,
`< <( )`, heredoc) still replaces the pipe in bash, and the statement right after the pipe opening the
compound is the case R3M02 changes (`out/closer_redir_probe.txt`: the final guard allows these rows, R3M02
blocks them as class P, bd0036bd and da3ac484 block the brace forms as class P too).
Usage: python3 -I apply_n39.py TEST_FILE   (edits in place; exits 1 if the anchor is missing or N39 exists)
"""
import sys

ANCHOR = ("probe(\"N38\", \"nothing piped: case, arm sh < /dev/stdin\", "
          "lambda b: 'case \"$m\" in a|b) sh < /dev/stdin ;; esac\\n', rc=0)\n")
NEW = '''# with R3M02: the statement right after the pipe opens a compound whose closer has its own input redirection
# that is not a path; that redirection, not the pipe, is the compound's input (a closer `< path` is transparent,
# PE-20, rows F01 to F10). bd0036bd and da3ac484 block the brace forms as class P (over-block)
probe("N39", "lit | { sh; } <<< harmless: the closer's here-string beats the pipe",
      lambda b: b.L(HM) + " | { sh; } <<< 'echo hi'\\n", rc=0)
probe("N40", "lit | { sh; } <&-: the closer closes the input", lambda b: b.L(HM) + " | { sh; } <&-\\n", rc=0)
probe("N41", "lit | { sh; } < <(harmless): the closer's process substitution beats the pipe",
      lambda b: b.L(HM) + " | { sh; } < <(echo 'echo hi')\\n", rc=0)
probe("N42", "lit | { sh; } <<'E' harmless: the closer's heredoc beats the pipe",
      lambda b: b.L(HM) + " | { sh; } <<'E'\\necho hi\\nE\\n", rc=0)
probe("N43", "lit | ( sh ) <<< harmless: a subshell's closer here-string beats the pipe",
      lambda b: b.L(HM) + " | ( sh ) <<< 'echo hi'\\n", rc=0)
probe("N44", "lit | while sh; do break; done <<< harmless: the loop's closer here-string beats the pipe",
      lambda b: b.L(HM) + " | while sh; do break; done <<< 'echo hi'\\n", rc=0)
'''


def main():
    path = sys.argv[1]
    s = open(path, encoding="utf-8").read()
    if ANCHOR not in s or 'probe("N39"' in s:
        print("anchor missing or N39 already there", file=sys.stderr)
        return 1
    open(path, "w", encoding="utf-8").write(s.replace(ANCHOR, ANCHOR + NEW, 1))
    print("added N39 to N44")
    return 0


if __name__ == "__main__":
    sys.exit(main())
