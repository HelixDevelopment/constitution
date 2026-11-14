"""risk_names.py - round-3 fixer: reviewer mutant RV12 and the risky-name routes of the strict reader.

Usage: python3 -I risk_names.py RV12_COPY
  RV12_COPY  the round-3 guard with reviewer mutant RV12 applied (the risk-text check in _alt_root reads the
             text as written instead of in lower case)
Part 1 (rv12): texts where the round-3 guard ("fix") and the RV12 copy differ or agree; a difference means RV12
is not equivalent. Part 2 (pe19): one alternation case with nothing piped, after a statement that assigns PS4 by
each route bash has (PS4 is a name _alt_risky_name lists and the lower-cased text list does not), on bd0036bd,
da3ac484 and round 3: a route that round 3 allows is a route the strict reader does not mark as a state risk.
Rows: part <TAB> name <TAB> verdict per guard <TAB> text (repr). Nothing here is run by a shell; no row holds a
delete. Payloads go to the guards as JSON on stdin (h.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short

C = 'case "$m" in a|b) sh ;; esac\n'
RV12 = [
    ("upper-case name in a comment", C + "# BASH_ENV is documented elsewhere\n"),
    ("no risk at all (control)", C),
    ("upper-case word in an echo", "echo SHOPT\n" + C),
    ("risky assignment after the case", C + "BASH_ENV=/x\n"),
    ("risky assignment before the case", "BASH_ENV=/x\n" + C),
    ("for BASH_COMPAT before the case (the unit check)", "for BASH_COMPAT in 31; do :; done\n" + C),
    ("env BASH_ENV=/x true (a child's environment)", "env BASH_ENV=/x true\n" + C),
]
ROUTES = [
    ("plain assignment", "PS4=x\n"), ("prefix assignment", "PS4=x true\n"), ("for", "for PS4 in x; do :; done\n"),
    ("select", "select PS4 in x; do break; done\n"), ("arith (( ))", "(( PS4 = 1 ))\n"),
    ("arith $(( ))", ": $(( PS4 = 1 ))\n"), ("let", "let PS4=1\n"), ("read", "read PS4 <<< x\n"),
    ("getopts", "getopts a PS4\n"), ("mapfile", "mapfile PS4 <<< x\n"), ("printf -v", "printf -v PS4 x\n"),
    ("declare", "declare PS4=x\n"), ("export", "export PS4=x\n"), ("local in a function", "f() { local PS4=x; }\nf\n"),
    ("${:=}", ": ${PS4:=x}\n"), ("coproc", "coproc PS4 { :; }\n"), ("array element", "PS4[0]=x\n"),
    ("unset", "unset PS4\n"), ("nameref", "declare -n r=PS4; r=x\n"),
    ("[[ -v ]] (reads, no assignment)", "[[ -v PS4 ]]\n"), ("echo (reads, no assignment)", 'echo "$PS4"\n'),
]


def main():
    rv12 = sys.argv[1]
    print("part\tname\tfix\tRV12\ttext")
    for name, t in RV12:
        print("\t".join(["rv12", name, short(run("fix", "Bash", t)), short(run(rv12, "Bash", t)), repr(t)]), flush=True)
    print("part\tname\tbase\tr2\tfix\ttext")
    for name, pre in ROUTES:
        t = pre + C
        cells = [short(run(g, "Bash", t)) for g in ("base", "r2", "fix")]
        print("\t".join(["pe19", name] + cells + [repr(t)]), flush=True)


if __name__ == "__main__":
    main()
