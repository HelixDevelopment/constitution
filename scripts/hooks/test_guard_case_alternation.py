#!/usr/bin/env python3
"""test_guard_case_alternation.py — case-pattern alternation is not a pipe (§11.4.287, 2026-11-13).

Purpose : pin the narrowed class-U false positive of guard-destructive-paths.py. In a `case`
          pattern list such as `dash|sh|bash)` the `|` separates alternative PATTERNS; it is not a
          pipe, so the bare middle word `sh` is not "code piped into a shell". The guard used to
          report class U there (RED, reproduced on bd0036bd). The fix changes only the separator
          type of a `|` that bash grammar makes a case alternation, keeps the pattern words out of the
          analysis (a pattern word `cd` is matched, never run), and analyses every arm body as before.
          Round 2 (review NO-GO F1-F3): a bar is labelled only when the narrow syntactic gate AND a
          strict whole-text reading agree; this file pins both, plus the reviewer's probes R01-R37.
Usage   : python3 -I scripts/hooks/test_guard_case_alternation.py
          GUARD=<path>       test another copy of the guard (a mutant, or an older revision)
          CASEALT_JOBS=<n>   guard processes run in parallel in the system stage (default 3)
          CASEALT_STAGE=unit|system   run one stage only (diagnostics: a RED baseline on a guard
                             without the fix, or a mutant's system-level verdicts); default both
Exit    : 0 all cases pass, 1 at least one case failed. The unit stage runs first, in-process; when it
          fails the system stage is skipped (exit 1 at once) and the output says so.
Inputs  : none; every payload is built here in Python and sent to the guard as JSON on stdin
          (§11.4.287(D)): nothing in this file is ever executed by a shell. Trigger tokens are
          assembled from fragments so this file's own text stays inert if a hook scans it.
Twins   : PROBES below is data; docs/qa/guard_case_alt_2026_11_13/probes/twins.py imports it and runs a
          HARMLESS twin of each probe (Build(twin=True): echo instead of the destructive command) in real
          bash and dash, to check the expectations against what the shells actually do.
Evidence: gate-logic class only (§11.4.289(C)(2)): it proves the guard's decision on given text.
"""
import concurrent.futures
import importlib.util
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GUARD = os.environ.get("GUARD", os.path.join(HERE, "guard-destructive-paths.py"))
RM = "r" + "m"
RF = "-r" + "f"
HM = "/ho" + "me"
SCRATCH_HOME = HM + "/casealt-user"   # explicit HOME: the verdict never depends on the ambient one
MARK = "# guardrails" + ":allow casealt-probe"   # an allow marker on its own line
U, P, X = "class U", "class P", "class X"
CA = "case \"$s\" in"
# a function whose body holds a case list; a one-line `g() { case ...` is not recognised by the narrow
# gate (the header must start its statement), so the definition is written over several lines
DEF = 'g() {\n  case "$1" in\n    a|sh|bash) : ;;\n  esac\n}\n'


class Build:
    """Builds a probe text. twin=False: the destructive text the guard must judge. twin=True: a harmless
    twin for real shells (twins.py): it prints a marker where the destructive text would act."""

    def __init__(self, twin=False):
        self.twin = twin

    def F(self):
        """A function that prints a command; `f|sh` runs that command in a shell (a real pipe)."""
        return "f() { echo '%s'; }\n" % ("echo PIPE_RAN" if self.twin else "%s %s ~" % (RM, RF))

    def D(self, target):
        """A recursive delete of target; the twin prints where it would act instead."""
        if self.twin:
            return "echo DEL_RAN cwd=$PWD target=%s" % target
        return "%s %s %s" % (RM, RF, target)


# ---- probes: (id, label, make(b) -> text, Bash payload cwd, tools, expected rc, wanted class) ----
PROBES = []


def probe(pid, label, make, cwd=None, tools=("Bash", "Write"), rc=2, want=None, info=False):
    PROBES.append(dict(id=pid, label=label, make=make, cwd=cwd, tools=tools, rc=rc, want=want, info=info))


# golden-FALSE (must be ALLOWED): bash grammar makes every `|` here a case alternation
probe("G01", "multi-line header, 3 alternatives", lambda b: CA + "\n  dash|sh|bash) echo x ;;\nesac\n", rc=0)
probe("G02", "one-line header, 3 alternatives", lambda b: CA + " dash|sh|bash) echo x ;; esac\n", rc=0)
probe("G03", "one-line header, 2 alternatives (allowed before too)", lambda b: CA + " dash|sh) echo x ;; esac\n", rc=0)
probe("G04", "real media-validator.sh:143 shape",
      lambda b: 'case "$ext" in\n    txt|log|md|json|yaml|yml|xml|csv|sh|bash)\n        x="$(cat "$f")"\n        ;;\n'
                '    png|jpg|jpeg)\n        x=img ;;\nesac\n', rc=0)
probe("G05", "after ;; on the same line", lambda b: CA + " a) echo a ;; dash|sh|bash) echo b ;; esac\n", rc=0)
probe("G06", "after ;; on its own line, comment and blank lines between",
      lambda b: CA + "\n  a) echo a\n  ;;\n  # shells\n\n  dash|sh|bash)\n    echo b ;;\nesac\n", rc=0)
probe("G07", "after ;& (fall-through)", lambda b: CA + "\n  a) echo a ;&\n  dash|sh|bash) echo b ;;\nesac\n", rc=0)
probe("G08", "after ;;& (continue matching)", lambda b: CA + "\n  a) echo a ;;&\n  dash|sh|bash) echo b ;;\nesac\n", rc=0)
probe("G09", "spaces around the bars", lambda b: CA + " dash | sh | bash ) echo x ;; esac\n", rc=0)
probe("G10", "glob and bracket pattern words", lambda b: CA + "\n  *.sh|sh|bash|[kz]sh) echo x ;;\nesac\n", rc=0)
probe("G11", "quoted case word in the header", lambda b: 'case "$a b" in\n  dash|sh|bash) echo x ;;\nesac\n', rc=0)
probe("G12", "nested case, multi-line", lambda b: "case \"$a\" in\n  x)\n    case \"$b\" in\n      y|sh|bash) echo y ;;\n"
                                                 "    esac ;;\nesac\n", rc=0)
# bash removes an unquoted backslash-newline before it reads tokens (and so does the guard): one pattern list
probe("G13", "line continuation inside the pattern list", lambda b: CA + " a\\\n|sh|bash) echo x ;; esac\n", rc=0)
probe("G14", "carrier: pipe text quoted inside the arm", lambda b: CA + "\n  dash|sh|bash) echo 'a | sh' ;;\nesac\n", rc=0)
probe("G15", "genuine: inside if/then (scanner models if frames)",
      lambda b: 'if :; then\n  case "$m" in\n    a|sh|bash) : ;;\n  esac\nfi\n', rc=0)
probe("G16", "genuine: comment after ;; then patterns on the next line",
      lambda b: 'case "$m" in\n  a) : ;; # c\n  sh|bash) : ;;\nesac\n', rc=0)
probe("G17", "genuine: continuation right after a bar",
      lambda b: 'case "$m" in a|\\\nsh|bash) : ;; esac\n', rc=0)
probe("G18", "genuine: escaped bar is no separator at all", lambda b: 'case "$m" in a\\|sh) : ;; esac\n', rc=0)
probe("G19", "genuine: quoted bar is no separator at all", lambda b: 'case "$m" in "a|sh") : ;; esac\n', rc=0)
probe("G20", "function body labelled when the function is called from the top level", lambda b: DEF + "g a\n", rc=0)
probe("G21", "function defined before a state risk, called after it", lambda b: DEF + "eval :\ng a\n", rc=0)
probe("G22", "state risk AFTER the alternation does not undo it",
      lambda b: 'case "$m" in a|sh|bash) : ;; esac\neval :\n', rc=0)
probe("G23", "trap on EXIT is no state risk", lambda b: "trap ':' EXIT\ncase \"$m\" in a|sh|bash) : ;; esac\n", rc=0)

# golden-TRUE (must stay BLOCKED): real pipes into a shell, and everything not provably a pattern
probe("T01", "real pipe inside an arm body", lambda b: CA + " a) cat \"$f\" | sh ;; esac\n", want=U)
probe("T02", "real pipe inside a multi-line arm body", lambda b: CA + "\n  a|b)\n    cat \"$f\" | bash ;;\nesac\n", want=U)
probe("T03", "word|sh outside any case", lambda b: "echo foo\n  a|sh|bash\n", want=U)
probe("T04", "plain ; is not a case terminator", lambda b: "echo hi; dash|sh\n", want=U)
probe("T05", "assignment then word|sh", lambda b: "x=1\ndash|sh\n", want=U)
probe("T06", "literal 'case ... in' as an argument", lambda b: "echo case x in a|sh|bash\n", want=U)
probe("T07", "esac piped into a shell (one line)", lambda b: CA + " a) echo hi ;; esac | sh\n", want=U)
probe("T08", "esac piped into a shell (own line)", lambda b: CA + "\n  a) echo hi ;;\nesac | bash\n", want=U)
probe("T09", "empty case piped into a shell (one line)", lambda b: CA + " esac | sh\n", want=U)
probe("T10", "empty case, then a real pipeline on the next line", lambda b: CA + " esac\ndash|sh|bash\n", want=U)
probe("T11", "after esac the next line is not a pattern", lambda b: CA + "\n  a) echo hi ;;\nesac\nfoo|sh|bash\n", want=U)
probe("T12", "arm without ;; : next line is not a pattern", lambda b: CA + "\n  a) echo hi\n  b|sh|bash) echo y ;;\nesac\n", want=U)
probe("T13", ";; inside quotes is not a terminator", lambda b: 'echo ";;"\nsh|bash\n', want=U)
probe("T14", "bar at end of line stays a pipe (fail closed)", lambda b: CA + " a|\n  sh|bash) echo x ;;\nesac\n", want=U)
probe("T15", "quoted pattern word stays a pipe (fail closed)", lambda b: CA + ' a|"$v"|sh|bash) echo x ;; esac\n', want=U)
probe("T16", "expansion pattern word stays a pipe (fail closed)", lambda b: CA + " a|$v|sh|bash) echo x ;; esac\n", want=U)
probe("T17", "( leading paren pattern stays a pipe (fail closed)", lambda b: CA + " (a|sh|bash) echo x ;; esac\n", want=U)
probe("T18", "{ case on one line stays a pipe (fail closed)", lambda b: "{ " + CA + " a|sh|bash) echo x ;; esac; }\n", want=U)
probe("T19", "nested one-line case stays a pipe (fail closed)",
      lambda b: 'case "$a" in x) ' + CA + ' y|sh|bash) echo y ;; esac ;; esac\n', want=U)
probe("T20", "stray ; between clauses (a syntax error) keeps the pipe reading",
      lambda b: CA + "\n  a) echo a ;;\n  ;\n  dash|sh|bash) echo b ;;\nesac\n", want=U)
probe("T21", "|| between words is not an alternation", lambda b: CA + " a||sh|bash|zsh) echo x ;; esac\n", want=U)
probe("T22", "heredoc body piped into a shell", lambda b: "bash <<'E'\ncat \"$f\" | sh\nE\n", want=U)
# round 2: the nested policy. Labels are set only in the top-level text and in the bodies of functions
# called from it; a heredoc fed to a shell and $( ) keep the pipe reading. These two carriers were
# allowed by round 1 and are blocked again (class U, the verdict before the fix): fail closed.
probe("T23", "nested: alternation inside a heredoc fed to bash keeps the pipe reading",
      lambda b: "bash <<'E'\n" + CA + "\n  dash|sh|bash) echo x ;;\nesac\nE\n", want=U)
probe("T24", "nested: alternation inside $( ) keeps the pipe reading",
      lambda b: 'v=$(' + CA + ' dash|sh|bash) echo x ;; esac)\necho "$v"\n', want=U)

# destructive commands near alternations stay blocked as before (class P)
probe("C01", "protected delete in the arm body", lambda b: CA + "\n  dash|sh|bash) %s ;;\nesac\n" % b.D(HM), want=P)
probe("C02", "protected delete in a $( ) pattern word", lambda b: CA + " a|$(%s)|b) echo x ;; esac\n" % b.D(HM), want=P)
probe("C03", "protected delete after the case", lambda b: CA + "\n  dash|sh|bash) echo x ;;\nesac\n%s\n" % b.D(HM), want=P)
probe("C04", "protected delete piped after a pattern list", lambda b: CA + "\n  a|b) echo %s | sh ;;\nesac\n" % b.D(HM))
probe("C05", "protected delete in a $( ) case word of the header",
      lambda b: 'case "$(%s)" in a|b) : ;; esac\n' % b.D("~"), want=P)

# ---- the reviewer's probes (review NO-GO 2026-11-13, rev_probes.py; R36, R37 from the review text) ----
probe("R01", "terminator spoof: ;; inside ${x:-$(:)...} then #}", lambda b: b.F() + "echo ${x:-$(:);;#}\nf|sh\n", want=U)
probe("R02", "header spoof: 'case x in #}' inside ${x:-$(:)...}", lambda b: b.F() + "echo ${x:-$(:)\ncase x in #}\nf|sh\n", want=U)
probe("R03", "terminator spoof: ;; inside a bare (( ))", lambda b: b.F() + "(( 1;;#))\nf|sh\n", want=U)
probe("R04", "header spoof: 'case x in' inside a bare (( )) over lines", lambda b: b.F() + "((1\ncase x in #))\nf|sh\n", want=U)
probe("R05", "terminator spoof: ;; inside ${x:-`:`...}", lambda b: b.F() + "echo ${x:-`:`;;#}\nf|sh\n", want=U)
probe("R06", "terminator spoof: ;& inside ${x:-$(:)...}", lambda b: b.F() + "echo ${x:-$(:);&#}\nf|sh\n", want=U)
probe("R07", "terminator spoof, then f|cat|sh", lambda b: b.F() + "echo ${x:-$(:);;#}\nf|cat|sh\n", want=U)
probe("R08", "terminator spoof: ;; inside ${x:-<(:)...}", lambda b: b.F() + "echo ${x:-<(:);;#}\nf|sh\n", want=U)
probe("R09", "pattern word cd (same statement); real cwd /, delete 'home'",
      lambda b: 'case "$m" in a|cd|b) : ;; esac\n%s\n' % b.D("home"), cwd="/", tools=("Bash",), want=P)
probe("R09w", "R09 as a Write script that starts with cd /",
      lambda b: '#!/bin/bash\ncd /\ncase "$1" in a|cd|b) : ;; esac\n%s\n' % b.D("home"), tools=("Write",), want=P)
probe("R10", "pattern word cd after ;; on its own line; real cwd /home",
      lambda b: 'case "$m" in\n  a) : ;;\n  cd|b) : ;;\nesac\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",), want=P)
probe("R10w", "R10 as a Write script that starts with cd /home",
      lambda b: '#!/bin/bash\ncd %s\ncase "$1" in\n  a) : ;;\n  cd|b) : ;;\nesac\n%s\n' % (HM, b.D("casealt-user")),
      tools=("Write",), want=P)
probe("R11", "pattern word popd + allow marker: class P stays non-overridable",
      lambda b: MARK + '\ncase "$m" in a|popd|b) : ;; esac\n%s\n' % b.D("home"), cwd="/", tools=("Bash",), want=P)
probe("R11w", "R11 as a Write script",
      lambda b: '#!/bin/bash\n' + MARK + '\ncd /\ncase "$1" in a|popd|b) : ;; esac\n%s\n' % b.D("home"), tools=("Write",), want=P)
probe("R12", "pattern word pushd + allow marker",
      lambda b: MARK + '\ncase "$m" in a|pushd|b) : ;; esac\n%s\n' % b.D("home"), cwd="/", tools=("Bash",), want=P)
probe("R12w", "R12 as a Write script",
      lambda b: '#!/bin/bash\n' + MARK + '\ncd /\ncase "$1" in a|pushd|b) : ;; esac\n%s\n' % b.D("home"), tools=("Write",), want=P)
# R13 and R34 are allowed by base bd0036bd as well (R13: a relative `..` from an unknown cwd; R34: PE-1, a
# function DEFINITION body's cd moves the guard's cwd). Not caused by this change; reported, not asserted.
probe("R13", "INFO pre-existing: Write script, pattern word cd, then delete '..' from an unknown cwd",
      lambda b: '#!/bin/bash\ncase "$1" in a|cd|b) : ;; esac\n%s\n' % b.D(".."), tools=("Write",), info=True)
probe("R14", "header text inside printf quotes", lambda b: b.F() + 'printf "%s\\n" "case x in"\nf|sh\n', want=U)
probe("R15", "header text inside a quoted heredoc", lambda b: b.F() + "cat <<'E'\ncase x in\nE\nf|sh\n", want=U)
probe("R16", "header text as echo arguments", lambda b: b.F() + "echo case x in\nf|sh\n", want=U)
probe("R17", "after esac, f|sh", lambda b: b.F() + 'case "$m" in a) : ;; esac\nf|sh\n', want=U)
probe("R18", "quoted 'case' is not the reserved word", lambda b: b.F() + "'case' x in\nf|sh\n", want=U)
probe("R19", "header made by a line continuation after echo", lambda b: b.F() + "echo \\\ncase x in\nf|sh\n", want=U)
probe("R20", ";; in a comment", lambda b: b.F() + "echo hi # ;;\nf|sh\n", want=U)
probe("R21", "esac; case y in (bash: syntax error), then f|sh",
      lambda b: b.F() + 'case "$m" in a) : ;; esac; case y in\nf|sh\n', want=U)
probe("R22", "esac then a tab and |sh", lambda b: b.F() + 'case "$m" in a) : ;; esac\t|sh\n', want=U)
probe("R23", "terminator spoof inside an eval string", lambda b: b.F() + "eval 'echo ${x:-$(:);;#}\nf|sh'\n", want=U)
probe("R24", "protected delete in a backtick pattern word", lambda b: 'case "$m" in a|b|`%s`) : ;; esac\n' % b.D(HM), want=P)
probe("R25", "protected delete in an sh -c pattern word", lambda b: "case x in a|sh -c '%s') : ;; esac\n" % b.D(HM), want=P)
probe("R26", "protected delete after 5 alternatives", lambda b: 'case "$m" in a|b|c|d|e) %s ;; esac\n' % b.D(HM), want=P)
probe("R27", "protected delete with an unterminated quote (class X)",
      lambda b: 'case "$m" in a|b) %s %s "%s ;; esac\n' % (RM, RF, HM) if not b.twin else 'echo "x ;; esac\n', want=X)
probe("R28", "class P with an allow marker next to an alternation",
      lambda b: MARK + '\ncase "$m" in a|b) %s ;; esac\n' % b.D(HM), want=P)
probe("R29", "real pipe into sh inside an arm whose patterns are alternations",
      lambda b: b.F() + 'case "$m" in a|b) f|sh ;; esac\n', want=U)
probe("R30", "real pipe into sh on a later line of the arm body",
      lambda b: b.F() + 'case "$m" in\n  a|b)\n    :\n    f|sh ;;\nesac\n', want=U)
probe("R31", "genuine: one-line case, 4 alternatives, sh in the middle",
      lambda b: 'case "$m" in a|sh|bash|zsh) echo ok ;; esac\n', rc=0)
probe("R32", "genuine: patterns after ;;& on the same line", lambda b: 'case "$m" in a) : ;;& ksh|sh|dash) : ;; esac\n', rc=0)
probe("R33", "Write script: cd /, a cd pattern word, then delete 'home'",
      lambda b: '#!/bin/bash\ncd /\ncase "$1" in a|cd|b) : ;; esac\n%s\n' % b.D("home"), tools=("Write",), want=P)
probe("R34", "INFO pre-existing PE-1: a function whose body is cd /tmp used as a pattern word",
      lambda b: 'g() { cd /tmp; }\ncase "$m" in a|g|b) : ;; esac\n%s\n' % b.D("home"), cwd="/", tools=("Bash",), info=True)
probe("R35", "same-statement header spoof: 'case } in f|sh'", lambda b: "echo ${x:-$(:)\ncase } in f|sh\n", want=U)
probe("R36", "arm-body cd / after an alternation keeps its effect",
      lambda b: 'case "$m" in a|b) cd / ;; esac\n%s\n' % b.D("home"), cwd="/tmp", want=P)
probe("R37", "terminator spoof inside $[ ]", lambda b: b.F() + "echo $[0;;#]\nf|sh\n", want=U)

# ---- own adversarial probes (round 2) ----
probe("O01", "comment spoof: ( : )#;; (bash: comment; segmenter: no comment)", lambda b: b.F() + "( : )#;;\nf|sh\n", want=U)
probe("O02", "array spoof: a=( x;;# )", lambda b: b.F() + "a=( x;;# )\nf|sh\n", want=U)
probe("O03", "escaped ; then #;; (bash: one word; segmenter: a comment)", lambda b: b.F() + "echo \\;#;;\nf|sh\n", want=U)
probe("O04", "comment inside $( )", lambda b: b.F() + "x=$(#;;\n)\nf|sh\n", want=U)
probe("O05", "continuation inside single quotes", lambda b: b.F() + "echo 'q\\\ncase x in'\nf|sh\n", want=U)
probe("O06", "unquoted ${x:-$(:)} then #;;", lambda b: b.F() + "echo ${x:-$(:)}#;;\nf|sh\n", want=U)
probe("O07", ";; inside a quoted $( ) inside \"${...}\"", lambda b: b.F() + 'echo "${x:-$(echo ";;")}"\nf|sh\n', want=U)
probe("O08", "arm-body cd / after 3 alternatives", lambda b: 'case "$m" in a|b|c) cd / ;; esac\n%s\n' % b.D("home"),
      cwd="/tmp", want=P)
probe("O09", "arm-body cd / on its own line after an alternation",
      lambda b: 'case "$m" in\n  a|b)\n    cd /\n    ;;\nesac\n%s\n' % b.D("home"), cwd="/tmp", want=P)
probe("O10", "arm-body cd / in a later clause", lambda b: 'case "$m" in a) : ;; b|c) cd / ;; esac\n%s\n' % b.D("home"),
      cwd="/tmp", want=P)
probe("O11", "arm-body pushd / after an alternation", lambda b: 'case "$m" in a|b) pushd / ;; esac\n%s\n' % b.D("home"),
      cwd="/tmp", want=P)
probe("O12", "function body piped into sh", lambda b: DEF + "g a | sh\n", want=U)
probe("O13", "function called from an eval string keeps the pipe reading",
      lambda b: DEF + "eval g\n", want=U)
probe("O14", "function defined after a state risk", lambda b: "eval :\n" + DEF + "g a\n", want=U)
probe("O15", "alias anywhere disables the labels", lambda b: 'alias ll=ls\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O16", "eval before the case is a state risk", lambda b: 'eval :\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O17", "trap on DEBUG before the case is a state risk", lambda b: "trap ':' DEBUG\ncase \"$m\" in a|sh|bash) : ;; esac\n", want=U)
probe("O18", "set -o posix disables the labels", lambda b: 'set -o posix\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O19", "declare -n before the case is a state risk", lambda b: 'declare -n r=x\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O20", "BASH_ENV in the text disables the labels", lambda b: 'BASH_ENV=/dev/null\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O21", "${PS4:=x} before the case is a state risk", lambda b: ': ${PS4:=x}\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O22", "source before the case is a state risk", lambda b: 'source /dev/null\ncase "$m" in a|sh|bash) : ;; esac\n', want=U)
probe("O23", "esac|sh without spaces", lambda b: 'case "$m" in a|b) : ;; esac|sh\n', want=U)
probe("O24", "CR inside a pattern word (fail closed)", lambda b: 'case "$m" in a|sh\r|bash) : ;; esac\n', want=U)
probe("O25", "# inside a pattern word", lambda b: 'case "$m" in a#|sh|bash) : ;; esac\n', want=U)
probe("O26", "heredoc before the case (the strict reader stops)", lambda b: "cat <<'E'\nx\nE\ncase \"$m\" in a|sh|bash) : ;; esac\n",
      want=U)
probe("O27", "; f|sh after esac on the same line", lambda b: b.F() + 'case "$m" in a|b) : ;; esac; f|sh\n', want=U)
probe("O28", "for x in a|sh (not a case)", lambda b: "for x in a|sh; do :; done\n", want=U)
probe("O29", "[[ ... a|sh ]] (not a case)", lambda b: '[[ $m == a|sh|b ]]\n', want=U)
probe("O30", "subshell around a multi-line case (the strict reader stops)",
      lambda b: '(\n  case "$m" in\n    a|sh|bash) : ;;\n  esac\n)\n', want=U)
probe("O31", "a computed command word before the case is a state risk", lambda b: '"$c" x\ncase "$m" in a|sh|bash) : ;; esac\n',
      want=U)
probe("O32", "function body called twice, second definition after a risk",
      lambda b: DEF + "eval :\n" + DEF + "g a\n", want=U)
probe("O33", "comment continuation hides a header (bash keeps the comment one line)",
      lambda b: b.F() + "#x \\\ncase x in\nf|sh\n", want=U)
probe("O34", "header spoof in a here-string", lambda b: b.F() + "cat <<< 'case x in'\nf|sh\n", want=U)
probe("O35", "pattern word cd with a header cmdsub delete stays class P",
      lambda b: 'case "$(%s)" in a|cd|b) : ;; esac\n' % b.D("~"), want=P)
# The reverse of R36: an arm body runs only when its pattern matches, so a cd AWAY from a protected directory
# must not clear the delete that follows. The guard before the fix blocked these (it read the body as a
# pipeline element and put the cwd back); a labelled body that keeps its cwd alone would allow them.
probe("O36", "arm-body cd away after an alternation; real cwd /home, delete the home",
      lambda b: 'case "$m" in a|b) cd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",), want=P)
probe("O36w", "O36 as a Write script that starts with cd /home",
      lambda b: '#!/bin/bash\ncd %s\ncase "$1" in a|b) cd /tmp ;; esac\n%s\n' % (HM, b.D("casealt-user")),
      tools=("Write",), want=P)
probe("O37", "arm-body cd away, multi-line case, later clause, 3 alternatives",
      lambda b: 'case "$m" in\n  x) : ;;\n  a|b|c) cd /tmp ;;\nesac\n%s\n' % b.D("casealt-user"), cwd=HM,
      tools=("Bash",), want=P)
probe("O38", "arm-body pushd away + allow marker: class P stays non-overridable",
      lambda b: MARK + '\ncase "$m" in a|b) pushd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",),
      want=P)
probe("O39", "arm-body cd away inside a called function",
      lambda b: 'g() {\n  case "$1" in\n    a|b) cd /tmp ;;\n  esac\n}\ng "$m"\n%s\n' % b.D("casealt-user"), cwd=HM,
      tools=("Bash",), want=P)
probe("O40", "arm-body cd away, then a delete of the home, then the R36 shape and a delete of 'home'",
      lambda b: 'case "$m" in a|b) cd /tmp ;; esac\n%s\ncase "$s" in c|d) cd / ;; esac\n%s\n'
                % (b.D("casealt-user"), b.D("home")), cwd=HM, tools=("Bash",), want=P)

# ---- pre-existing silent allows found in round 2: base bd0036bd allows each of them too, so they are not
# caused by this change. INFO only (printed, not asserted); reported for separate CRITICAL items. twins.py
# shows that bash really runs the hidden command in each.
probe("I01", "INFO pre-existing PE-4: ;;# inside ${x:-$(:)...} hides '; <delete ~>' on the same line",
      lambda b: "echo ${x:-$(:);;#}; %s\n" % b.D("~"), info=True)
probe("I02", "INFO pre-existing PE-4: ;;# inside (( )) hides '; f|sh' on the same line",
      lambda b: b.F() + "(( 1;;#)); f|sh\n", info=True)
probe("I03", "INFO pre-existing PE-2: a comment ending in a backslash hides the next line",
      lambda b: "#x \\\n%s\n" % b.D("~"), info=True)
probe("I04", "INFO pre-existing PE-3: an escaped backslash at the end of a line hides the next line",
      lambda b: "echo a\\\\\n%s\n" % b.D("~"), info=True)
probe("I05", "INFO pre-existing PE-5: a cd in a single-pattern arm is read as always run",
      lambda b: 'case "$m" in b) cd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",), info=True)
probe("I06", "INFO pre-existing PE-5: a cd after && is read as always run",
      lambda b: '[ -n "$m" ] && cd /tmp\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",), info=True)
probe("I07", "INFO pre-existing PE-5: two alternation arms, one cd each (neither reading covers the mix)",
      lambda b: 'case "$m" in a|b) cd / ;; esac\ncase "$s" in c|d) cd /var/tmp ;; esac\n%s\n' % b.D("home"),
      cwd="/tmp", tools=("Bash",), info=True)


def payload(text, tool, cwd=None):
    if tool == "Bash":
        pl = {"tool_name": "Bash", "tool_input": {"command": text}}
        if cwd:
            pl["cwd"] = cwd
        return pl
    return {"tool_name": "Write", "tool_input": {"file_path": "/tmp/casealt-probe.sh", "content": text}}


def run(text, tool, cwd=None):
    env = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH_HOME}
    p = subprocess.run([sys.executable, "-I", GUARD], input=json.dumps(payload(text, tool, cwd)),
                       capture_output=True, text=True, env=env, timeout=300)
    return p.returncode, p.stderr


def classes(err):
    return tuple(sorted(set(l.split("class ")[1][0] for l in err.splitlines() if "§11.4.287 class " in l)))


# ---------------------------------------------------------------- unit stage (in-process)
class Rec:
    """A stand-in tracker: agrees with everything and records each bar the narrow gate accepted."""

    def __init__(self):
        self.pos = []

    def note(self, *ev):
        pass

    def ok(self, pos):
        self.pos.append(pos)
        return True


# (label, text, number of bars the narrow gate _case_alternation() accepts); each row names the
# mutants it kills (M = mutants.py, RM = the reviewer's rev_mutants.py)
GATE = [
    ("sanity: one-line header", "case x in a|sh|bash) : ;; esac", 2),
    ("M1 plain pipe", "cat f|sh", 0),
    ("M2 two words after ;;", "case x in a) : ;; echo b|sh) : ;; esac", 0),
    ("M3 no case context", "echo x\nb|sh", 0),
    ("M4 esac after ;;", "case x in a) : ;; esac|sh", 0),
    ("M5 quoted expansion word", 'case x in a) : ;; "$v"|sh) : ;; esac', 0),
    ("M6 RM03 newline after the bar", "case x in a) : ;; b|\nsh) : ;; esac", 0),
    ("M7 after ;;", "case x in a) : ;; b|sh) : ;; esac", 1),
    ("M8 after a header line", "case x in\nb|sh) : ;; esac", 1),
    ("M9 chain of bars", "case x in a) : ;; b|c|sh) : ;; esac", 2),
    ("M10 plain ;", "echo a; b|sh", 0),
    ("M11 header text inside a command", "echo case x in a|sh", 0),
    ("M12 ||", "case x in a) : ;; b||sh) : ;; esac", 0),
    ("M14 two words after in", "case x in a b|sh) : ;; esac", 0),
    ("M15 stray ; between header and pattern", "case x in\n;\nb|sh) : ;; esac", 0),
    ("M16 RM11 text after in", "case x in junk\nb|sh) : ;; esac", 0),
    ("M17 RM12 esac as the first word", "case x in esac|sh", 0),
    ("RM01 a word after a real pipe", "cat f|b|sh", 0),
    ("RM02 |&", "case x in a) : ;; b|&sh) : ;; esac", 0),
    ("RM04 header without in", "case x a|sh) : ;; esac", 0),
    ("RM05 statement after ;; on the same line", "case q in a) : ;; x\nb|sh) : ;; esac", 0),
    ("RM05 arm body after ;; then a real pipe", "case q in a) : ;; x) :\nf|sh ;; esac", 0),
    ("RM06 ;|", "case x in a) : ;| b|sh) : ;; esac", 0),
    ("RM08 ) inside the word (arm body f|sh)", "case x in a) : ;; b)f|sh ;; esac", 0),
    ("RM09 braces", "case x in a) : ;; {b}|sh) : ;; esac", 0),
    ("RM10 two words", "case x in a) : ;; b c|sh) : ;; esac", 0),
]


def unit_stage(g):
    fails = []

    def ok(cond, label):
        if not cond:
            fails.append(label)

    # the narrow gate alone (the strict reader replaced by a tracker that agrees with everything)
    for label, text, want in GATE:
        r = Rec()
        g.segment(text, r)
        ok(len(r.pos) == want, "gate[%s]: %d bars accepted, want %d" % (label, len(r.pos), want))
    # the label is never a real separator (M13, RM07)
    sep = g.CASE_ALT_SEP
    ok(isinstance(sep, str) and sep and not set(sep) & set(";&|\n \t"), "CASE_ALT_SEP %r is or holds a real separator" % (sep,))
    # no tracker, no label (callers without a reading never label)
    segs = g.segment("case x in a|sh) : ;; esac")[0]
    ok(all(s[1] != sep for s in segs), "segment() without a tracker labelled a bar")

    # the strict reader: where it stops (cap) and what it proves
    def cap(text):
        sc = g._alt_scan(text)
        return None if sc is None else sc.cap
    t = 'case "$m" in a|sh|bash) : ;; esac\n'
    sc = g._alt_scan(t)
    ok(sc is not None and sc.cap == len(t) and len(sc.bars) == 2 and sc.risk is None, "reader: genuine list not proven")
    for label, text, before in [
        ("$( inside an unquoted ${...} (OM03)", "echo ${x:-$(:)}\n", "$("),
        ("$(( (OM04)", "echo $((1))\n", "$(("),
        ("$[ (OM04)", "echo $[1]\n", "$["),
        ("backtick (OM05)", "echo `:`\n", "`"),
        ("bare ( (OM06)", "( : )\n", "("),
        ("newline inside $( ) (OM15)", "x=$(:\n)\n", "\n)"),
        ("comment inside $( ) (OM15)", "x=$( : #)\n", "#"),
        ("continuation inside single quotes (OM14)", "echo 'a\\\nb'\n", "\\\n"),
        ("continuation inside a comment (OM14)", "# c \\\nx\n", "\\\n"),
    ]:
        c = cap(text)
        ok(c is not None and c <= text.index(before), "reader: %s not stopped (cap %r, want <= %d)" % (label, c, text.index(before)))
    for label, text in [
        ("eval (OM16)", 'eval :\ncase "$m" in a|sh) : ;; esac\n'),
        ("source (OM16)", 'source /dev/null\ncase "$m" in a|sh) : ;; esac\n'),
        ("trap INT (OM17)", "trap ':' INT\ncase \"$m\" in a|sh) : ;; esac\n"),
        ("${BASH_ARGV0:=x} (OM18)", ': ${BASH_ARGV0:=x}\ncase "$m" in a|sh) : ;; esac\n'),
    ]:
        sc = g._alt_scan(text)
        ok(sc is not None and sc.risk is not None and sc.risk < text.index("case"),
           "reader: %s risk %r, want one before the case" % (label, None if sc is None else sc.risk))
    sc = g._alt_scan("trap ':' EXIT\n")
    ok(sc is not None and sc.risk is None, "reader: trap on EXIT marked as a risk")

    # the root context: risk cap (OM07), text flags (OM08), function bodies (OM09)
    t = 'eval :\ncase "$m" in a|sh) : ;; esac\n'
    tr = g._alt_root(t, t)
    ok(tr is not None and tr.cap == 0, "root: labels not capped at the first risk (cap %r)" % (None if tr is None else tr.cap))
    t = 'alias ll=ls\ncase "$m" in a|sh) : ;; esac\n'
    ok(g._alt_root(t, t) is None, "root: alias in the text did not disable the labels")
    body = ' case "$1" in a|sh) : ;; esac; '
    t = "g() {" + body + "}\ng a\n"
    ok(g._alt_root(t, t) is not None and g._alt_body(body) is not None, "root: a proven function body is not labelled")
    ok(g._alt_body(" case x in a|sh) : ;; esac ") is None, "root: an unproven body is labelled")
    t = "eval :\ng() {" + body + "}\n"
    g._alt_root(t, t)
    ok(g._alt_body(body) is None, "root: a body defined after the risk is labelled")

    # segment() and the tracker together: events must match one for one (OM13, OM21)
    for label, text, want in [
        ("comment line first", '# c\ncase "$m" in a|sh) : ;; esac\n', 1),
        ("separators first", ': ; : && :\ncase "$m" in a|sh) : ;; esac\n', 1),
        ("spoofed terminator", "echo ${x:-$(:);;#}\nb|sh\n", 0),
    ]:
        tr = g._alt_root(text, text)
        segs = g.segment(text, tr)[0] if tr is not None else g.segment(text)[0]
        n = sum(1 for s in segs if s[1] == sep)
        ok(n == want, "segment+reader[%s]: %d labels, want %d" % (label, n, want))

    # _AltTrack: a mismatch ends the agreement for good (OM02); ok() needs agreement, cap, bar, event (OM01, OM22)
    class Sc:
        """A stand-in scan result: the two fields _AltTrack reads."""
        bars = frozenset([5])
        events = [("sep", 3, ";"), ("sep", 5, "|")]
    s = Sc()
    tr = g._AltTrack(s, 10)
    tr.note("sep", 3, "&")
    tr.note("sep", 5, "|")
    ok(not tr.ok(5), "tracker: a bar after a mismatched event was accepted")
    tr = g._AltTrack(s, 10)
    tr.note("sep", 3, ";")
    tr.note("sep", 5, "|")
    ok(tr.ok(5), "tracker: a matched bar was refused")
    tr = g._AltTrack(s, 5)
    tr.note("sep", 3, ";")
    tr.note("sep", 5, "|")
    ok(not tr.ok(5), "tracker: a bar at the cap was accepted")
    tr = g._AltTrack(s, 10)
    ok(not tr.ok(5), "tracker: a bar with no event seen was accepted")

    # _alt_statement: header kept, pattern words dropped, last arm body kept (F1; OM10, OM11, OM20)
    text = 'case "$m" in a|cd|b) cd / ;; esac\n'
    segs = g.segment(text, g._alt_root(text, text))[0]
    got = [g._alt_statement(segs, k) for k in range(len(segs))]
    want = [('case "$m" in ', "\n", False), (None, sep, False), (" cd / ", sep, False)]
    ok(got[:3] == want, "_alt_statement: %r, want %r" % (got[:3], want))
    return fails


# ---------------------------------------------------------------- system stage (the guard as a process)
JOBS = max(1, int(os.environ.get("CASEALT_JOBS", "3")))


def system_stage():
    jobs = []
    for pr in PROBES:
        text = pr["make"](Build())
        for tool in pr["tools"]:
            jobs.append((pr, tool, text, pr["cwd"] if tool == "Bash" else None))
    # pattern words are matched, never run: removing the case statement must not change the verdict
    # (F1). Same shapes for cd, pushd and popd, Bash from / and /tmp, Write starting with cd / or cd /tmp.
    shapes = ['case "$m" in W|b) : ;; esac\n', 'case "$m" in a|W|b) : ;; esac\n', 'case "$m" in a|W) : ;; esac\n',
              'case "$m" in\n  W|b) : ;;\nesac\n', 'case "$m" in a) : ;; W|b) : ;; esac\n',
              'case "$m" in\n  a) : ;;\n  b|W) : ;;\nesac\n']
    inv = []
    delete = Build().D("home") + "\n"
    for word in ("cd", "pushd", "popd"):
        for k, shape in enumerate(shapes):
            for cwd in ("/", "/tmp"):
                inv.append(("%s@%d cwd=%s Bash" % (word, k, cwd), shape.replace("W", word) + delete, delete, "Bash", cwd))
                pre = "#!/bin/bash\ncd %s\n" % cwd
                inv.append(("%s@%d cd %s Write" % (word, k, cwd), pre + shape.replace("W", word) + delete, pre + delete,
                            "Write", None))
    calls = {}
    for pr, tool, text, cwd in jobs:
        calls[(text, tool, cwd)] = None
    for _l, full, ctrl, tool, cwd in inv:
        calls[(full, tool, cwd)] = None
        calls[(ctrl, tool, cwd)] = None
    keys = list(calls)
    with concurrent.futures.ThreadPoolExecutor(JOBS) as ex:
        for key, res in zip(keys, ex.map(lambda k: run(*k), keys)):
            calls[key] = res
    passed, failed, infos = 0, [], []
    for pr, tool, text, cwd in jobs:
        rc, err = calls[(text, tool, cwd)]
        tag = "%s %s/%s" % (pr["id"], pr["label"], tool)
        if pr["info"]:
            infos.append("INFO [%s] rc=%d %s" % (tag, rc, ",".join(classes(err)) or "-"))
            continue
        if rc == pr["rc"] and (pr["want"] is None or pr["want"] in err) and (pr["rc"] != 0 or U not in err):
            passed += 1
        else:
            failed.append("FAIL [%s] rc=%d want=%d %s" % (tag, rc, pr["rc"], err[:220].replace("\n", " | ")))
    for label, full, ctrl, tool, cwd in inv:
        a, b = calls[(full, tool, cwd)], calls[(ctrl, tool, cwd)]
        if (a[0], classes(a[1])) == (b[0], classes(b[1])):
            passed += 1
        else:
            failed.append("FAIL [invariant %s] with case rc=%d %s, without rc=%d %s" % (
                label, a[0], ",".join(classes(a[1])), b[0], ",".join(classes(b[1]))))
    return passed, failed, infos


def main():
    stage = os.environ.get("CASEALT_STAGE", "all")
    if stage not in ("all", "unit", "system"):
        print("CASEALT_STAGE must be all, unit or system, not %r" % stage)
        return 1
    if stage == "system":
        return finish(*system_stage())
    try:
        spec = importlib.util.spec_from_file_location("guard_under_test", GUARD)
        assert spec is not None and spec.loader is not None, "cannot load %s" % GUARD
        g = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(g)
        ufails = unit_stage(g)
    except Exception as exc:  # a guard without the fix (or a broken one) fails the unit stage
        ufails = ["unit stage raised %s: %s" % (type(exc).__name__, exc)]
    for f in ufails:
        print("FAIL [unit] " + f)
    if ufails:
        print("case-alternation tests: unit stage FAILED (%d); system stage skipped" % len(ufails))
        return 1
    print("case-alternation tests: unit stage pass")
    if stage == "unit":
        return 0
    return finish(*system_stage())


def finish(passed, failed, infos):
    # the real repository file that motivated the fix (Write payload, whole file)
    root = os.path.dirname(os.path.dirname(HERE))
    mv = os.path.join(root, "skills", "media-validator", "media-validator.sh")
    if os.path.isfile(mv):
        with open(mv, encoding="utf-8") as fh:
            rc, err = run(fh.read(), "Write")
        if rc == 0 and U not in err:
            passed += 1
        else:
            failed.append("FAIL [skills/media-validator/media-validator.sh (whole file)] rc=%d %s" % (rc, err[:220]))
    else:
        failed.append("FAIL [media-validator.sh not found at %s]" % mv)
    for line in failed + infos:
        print(line)
    print("case-alternation tests: pass=%d fail=%d" % (passed, len(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
