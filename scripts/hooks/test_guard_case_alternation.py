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

    def L(self, target):
        """A literal echo of a delete of target: `L | sh` runs it in a shell. The twin echoes a command that
        prints PIPE_RAN when a shell runs it."""
        return "echo '%s'" % ("echo PIPE_RAN" if self.twin else "%s %s %s" % (RM, RF, target))

    def X(self):
        """xargs running a recursive delete on the paths it reads; the twin prints where it would act."""
        return "xargs printf 'DEL_RAN cwd=/ target=%s\\n'" if self.twin else "xargs %s %s" % (RM, RF)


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

# ---- round 3 (review NO-GO C1, PE-6, PE-7, PE-8): the input of a compound command reaches every statement
# in it. Bash gives every statement inside `{ }`, `( )`, if, while, until, for, select, case (every arm, the
# arms after an alternation included) and a called function body the compound's standard input, unless the
# statement redirects its own; a closer redirection (`} <<< S`, `esac < <(P)`) beats a pipe into the compound,
# and the last redirection of a statement wins. Later blocks add the producer side (what cat / tee pass on:
# PE-13, PE-14) and the heredoc routes into substitution bodies (PE-15). Which probe fails on bd0036bd, on the
# round-2 head da3ac484 and on the round-3 guard before PE-13 / PE-15 is measured, per probe, in the round-3
# README ("RED and GREEN") and its evidence red_table5.tsv; probes that pass on every older guard are regression
# guards (several kill a mutant), not RED tests.
NX = "/nonexistent/casealt-r3-input"   # a file that cannot exist: a twin's redirection from it fails
probe("A01", "C1 X01: f | case, arm body sh after an alternation", lambda b: b.F() + 'f | case "$m" in a|b) sh ;; esac\n', want=U)
probe("A02", "C1 X04: f | case, arm body bash -s after an alternation",
      lambda b: b.F() + 'f | case "$m" in a|b) bash -s ;; esac\n', want=U)
probe("A03", "C1 X05: literal delete piped into case, arm sh", lambda b: b.L("~") + ' | case "$m" in a|b) sh ;; esac\n', want=P)
probe("A04", "C1 X16: pipe continues on the next line into case", lambda b: b.F() + 'f |\n  case "$m" in a|b) sh ;; esac\n', want=U)
probe("A05", "C1 X20: |& into case", lambda b: b.F() + 'f |& case "$m" in a|b) sh ;; esac\n', want=U)
probe("A06", "C1 X22: 3 alternatives, sh in the middle and in the body",
      lambda b: b.L("~") + ' | case "$m" in a|sh|b) sh ;; esac\n', want=P)
probe("A07", "C1 X23: arm bash", lambda b: b.L(HM) + ' | case "$m" in a|b) bash ;; esac\n', want=P)
probe("A08", "C1 X23m: class P with an allow marker stays blocked",
      lambda b: b.L(HM) + ' | case "$m" in a|b) bash ;; esac\n' + MARK + "\n", want=P)
probe("A09", "C1 Y10: ${x//a|b/c} before the piped case", lambda b: "echo ${x//a|b/c}\n" + b.L(HM) + ' | case "$m" in a|b) sh ;; esac\n',
      want=P)
probe("A10", "C1 Y17: exec sh in the arm", lambda b: b.L(HM) + ' | case "$m" in a|b) exec sh ;; esac\n', want=P)
probe("A11", "C1: case (a|b) with a leading paren, piped", lambda b: b.L(HM) + ' | case "$m" in (a|b) sh ;; esac\n', want=P)
probe("A12", "C1: A11 + allow marker", lambda b: b.L(HM) + ' | case "$m" in (a|b) sh ;; esac\n' + MARK + "\n", want=P)
probe("A13", "C1 Y19: { case a|b) sh } fed by a pipe", lambda b: b.L(HM) + ' | { case "$m" in a|b) sh ;; esac; }\n', want=P)
probe("A14", "C1: A13 + allow marker", lambda b: b.L(HM) + ' | { case "$m" in a|b) sh ;; esac; }\n' + MARK + "\n", want=P)
probe("B01", "PE-6 X03: multi-line arm", lambda b: b.F() + 'f | case "$m" in\n  a|b) sh ;;\nesac\n', want=U)
probe("B01c", "PE-6 X03c: multi-line, single pattern", lambda b: b.F() + 'f | case "$m" in\n  b) sh ;;\nesac\n', want=U)
probe("B02", "PE-6 X17: second clause after ;;", lambda b: b.F() + 'f | case "$m" in x) : ;; a|b) sh ;; esac\n', want=U)
probe("B02c", "PE-6 X17c: second clause, single pattern", lambda b: b.F() + 'f | case "$m" in x) : ;; b) sh ;; esac\n', want=U)
probe("B03", "PE-6 X18: case inside if/then, piped",
      lambda b: b.F() + 'f | if :; then\n  case "$m" in\n    a|b) sh ;;\n  esac\nfi\n', want=U)
probe("B03c", "PE-6 X18c: single pattern", lambda b: b.F() + 'f | if :; then\n  case "$m" in\n    b) sh ;;\n  esac\nfi\n', want=U)
probe("B04", "PE-6 X19: case in a while body fed by a pipe",
      lambda b: b.F() + 'f | while read -r l; do\n  case "$l" in\n    a|b) sh ;;\n  esac\ndone\n', want=U)
probe("B04c", "PE-6 X19c: single pattern",
      lambda b: b.F() + 'f | while read -r l; do\n  case "$l" in\n    b) sh ;;\n  esac\ndone\n', want=U)
probe("B05", "PE-6 X24: function wrapping the case, called with a piped literal",
      lambda b: 'g() {\n  case "$1" in\n    a|b) sh ;;\n  esac\n}\n' + b.L(HM) + " | g b\n", want=P)
probe("B05c", "PE-6 X24c: single pattern", lambda b: 'g() {\n  case "$1" in\n    b) sh ;;\n  esac\n}\n' + b.L(HM) + " | g b\n",
      want=P)
probe("B06", "PE-6 X25: here-string on esac", lambda b: 'case "$m" in a|b) sh ;; esac <<< "%s"\n' % b.D("~"), want=P)
probe("B06c", "PE-6 X25c: single pattern", lambda b: 'case "$m" in b) sh ;; esac <<< "%s"\n' % b.D("~"), want=P)
probe("B07", "PE-6: f | { :; sh; }", lambda b: b.F() + "f | { :; sh; }\n", want=U)
probe("B08", "PE-6: f | ( :; sh )", lambda b: b.F() + "f | ( :; sh )\n", want=U)
probe("B09", "PE-6: f | if :; then sh; fi", lambda b: b.F() + "f | if :; then sh; fi\n", want=U)
probe("B10", "PE-6: f | while read; do sh; done", lambda b: b.F() + "f | while read -r l; do sh; done\n", want=U)
probe("B11", "PE-6: f | for x in a; do sh; done", lambda b: b.F() + "f | for x in a; do sh; done\n", want=U)
probe("B12", "PE-6: f | until false; do sh; done", lambda b: b.F() + "f | until false; do sh; done\n", want=U)
probe("B13", "PE-6: f |& { :; sh; }", lambda b: b.F() + "f |& { :; sh; }\n", want=U)
probe("B14", "PE-6: literal | g, g's body is sh", lambda b: "g() { sh; }\n" + b.L(HM) + " | g\n", want=P)
probe("B15", "PE-6: literal | eval sh", lambda b: b.L(HM) + " | eval sh\n", want=P)
probe("B16", "PE-6: literal | eval ':; sh'", lambda b: b.L(HM) + " | eval ':; sh'\n", want=P)
probe("B17", "PE-6: literal | bash -c sh", lambda b: b.L(HM) + " | bash -c sh\n", want=P)
probe("B18", "PE-6: literal | echo \"$(sh)\" (a $( ) body reads the statement's input)",
      lambda b: b.L(HM) + ' | echo "$(sh)"\n', want=P)
probe("B19", "PE-6: literal | x=$(sh)", lambda b: b.L(HM) + " | x=$(sh)\n", want=P)
probe("B20", "PE-6: { :; sh; } <<< literal", lambda b: "{ :; sh; } <<< '%s'\n" % b.D(HM), want=P)
probe("B21", "PE-6: ( :; sh ) <<< literal (the closer's here-string is the subshell's)",
      lambda b: "( :; sh ) <<< '%s'\n" % b.D(HM), want=P)
probe("B22", "PE-6: ( sh ) <<< literal", lambda b: "( sh ) <<< '%s'\n" % b.D(HM), want=P)
probe("B23", "PE-6: heredoc | while read; do sh; done",
      lambda b: "cat <<'E' | while read -r l; do sh; done\n%s\nE\n" % (b.D(HM) if not b.twin else "echo PIPE_RAN"), want=P)
probe("B24", "PE-6: heredoc | g, g's body is sh",
      lambda b: "g() { sh; }\ncat <<'E' | g\n%s\nE\n" % (b.D(HM) if not b.twin else "echo PIPE_RAN"), want=P)
probe("B25", "PE-6: sh < <(literal)", lambda b: "sh < <(%s)\n" % b.L(HM), want=P)
probe("B26", "PE-6: sh < <(f)", lambda b: b.F() + "sh < <(f)\n", want=U)
probe("B27", "PE-6: literal | tee >(sh) (tee writes its input into the >( ) body)", lambda b: b.L(HM) + " | tee >(sh)\n", want=P)
probe("B28", "PE-6: echo literal > >(sh)", lambda b: b.L(HM) + " > >(sh)\n", want=P)
probe("B29", "PE-6: B28 + allow marker", lambda b: b.L(HM) + " > >(sh)\n" + MARK + "\n", want=P)
probe("B30", "PE-6: ls > >(sh) (unknown writer)", lambda b: "ls > >(sh)\n", want=U)
probe("B31", "PE-6: literal | sh <&0 (<&0 keeps the pipe)", lambda b: b.L(HM) + " | sh <&0\n", want=P)
probe("B32", "PE-6: literal | sh <&3 (another descriptor: unknown)", lambda b: b.L(HM) + " | sh <&3\n", want=U)
probe("B33", "PE-6: literal | { :; sh; } <&0", lambda b: b.L(HM) + " | { :; sh; } <&0\n", want=P)
probe("B34", "PE-6: literal | { :; xargs delete; }", lambda b: "echo %s | { :; %s; }\n" % (HM, b.X()), want=P)
probe("B35", "PE-6: sh 0<<< literal", lambda b: "sh 0<<< '%s'\n" % b.D(HM), want=P)
probe("B36", "PE-8 X14: /home piped into case, arm xargs delete", lambda b: "echo %s | case \"$m\" in a|b) %s ;; esac\n" % (HM, b.X()),
      want=P)
probe("B37", "PE-8 X15: B36 + allow marker (class P)",
      lambda b: "echo %s | case \"$m\" in a|b) %s ;; esac\n%s\n" % (HM, b.X(), MARK), want=P)
# added after the round-3 mutant run (each kills a surviving own mutant; README "Mutants"): a pattern that starts
# with `(` (CASE_RE, mutant R3M14; B39 was a class-P miss on bd0036bd and da3ac484), a compound at the start of a
# case clause (R3M26) and a `(a|` clause start (R3M15)
probe("B38", "PE-9: literal | case (b) sh (a single pattern that starts with a paren, one line)",
      lambda b: b.L(HM) + ' | case "$m" in (b) sh ;; esac\n', want=P)
probe("B39", "PE-9: case (b) delete home, one line, nothing piped (the arm after a paren pattern is read)",
      lambda b: 'case "$m" in (b) %s ;; esac\n' % b.D(HM), want=P)
probe("B40", "PE-6: a brace group at a clause start with a here-string literal",
      lambda b: 'case "$m" in\nb) { sh; } <<< \'%s\' ;;\nesac\n' % b.D(HM), want=P)
probe("B41", "PE-6: as B40 with a paren pattern", lambda b: 'case "$m" in\n(b) { sh; } <<< \'%s\' ;;\nesac\n' % b.D(HM), want=P)
probe("B42", "PE-7: after a risk, a clause (a|b) on its own line, sh <<< $x (unknown input)",
      lambda b: 'eval :\ncase "$m" in\n(a|b) sh <<< "$x" ;;\nesac\n', want=U)
probe("A15", "C1: literal | case, the clause (a|b) on its own line", lambda b: b.L(HM) + ' | case "$m" in\n(a|b) sh ;;\nesac\n', want=P)
# added after the round-3 class inventory v2 (cells *.clP_brace): a compound body after a paren pattern list `(a|b)`.
# The bar there is never labelled, so the compound opened after it was read as fed by a pipe from `(a`: class U,
# which the allow marker downgrades to allowed (B44), although the case's input is a literal delete (class P)
probe("B43", "C1: literal | case, clause (a|b) { sh; }", lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) { sh; } ;;\nesac\n', want=P)
probe("B44", "C1: B43 + allow marker (class P)",
      lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) { sh; } ;;\nesac\n' + MARK + "\n", want=P)
probe("B45", "C1: literal | case, clause (a|b) { :; sh; }", lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) { :; sh; } ;;\nesac\n',
      want=P)
probe("B46", "C1: literal | case, clause (a|b) ( :; sh )", lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) ( :; sh ) ;;\nesac\n',
      want=P)
probe("B47", "C1: literal | case, clause (a|b) while sh; do :; done",
      lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) while sh; do :; done ;;\nesac\n', want=P)
probe("B48", "C1: literal | case, clause (a|b) with a multi-line brace body",
      lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) {\n    :\n    sh\n  } ;;\nesac\n', want=P)
probe("B49", "C1: literal | case on one line, (a|b) { :; sh; }", lambda b: b.L(HM) + ' | case "$m" in (a|b) { :; sh; } ;; esac\n',
      want=P)
# added after the round-3 producer-side inventory (cells prod.*): `cat` passes its input on, and a here-string is
# not a heredoc. The producer `cat <<< S` was described by a text test (`<<` in the statement) as a heredoc,
# whose body is read elsewhere, so the here-string itself was never read: `cat <<< '<delete /home>' | sh` was
# ALLOWED on bd0036bd, da3ac484 and the round-3 fix before this (PE-13). An operator spelled without a space
# (`cat<<<S`, `sh<file`) was not seen as a redirection either (PE-14).
probe("B50", "PE-13: cat <<< literal | sh (a here-string is not a heredoc)", lambda b: "cat <<< '%s' | sh\n" % b.D(HM), want=P)
probe("B51", "PE-13: B50 + allow marker (class P)", lambda b: "cat <<< '%s' | sh\n%s\n" % (b.D(HM), MARK), want=P)
probe("B52", "PE-13: cat - <<< literal | bash -s", lambda b: "cat - <<< '%s' | bash -s\n" % b.D(HM), want=P)
probe("B53", "PE-13: cat <<< literal | { :; sh; }", lambda b: "cat <<< '%s' | { :; sh; }\n" % b.D(HM), want=P)
probe("B54", "PE-13: cat <<< literal | case, arm sh after an alternation",
      lambda b: "cat <<< '%s' | case \"$m\" in a|b) sh ;; esac\n" % b.D(HM), want=P)
probe("B55", "PE-13: cat <<< /home | xargs delete", lambda b: "cat <<< %s | %s\n" % (HM, b.X()), want=P)
probe("B56", "PE-13: a heredoc, then a here-string: the last one (the here-string) is cat's input",
      lambda b: "cat <<'E' <<< '%s' | sh\necho hi\nE\n" % b.D(HM), want=P)
probe("B57", "PE-13: cat <<< literal | tee >(sh) (tee writes its input into the >( ) body)",
      lambda b: "cat <<< '%s' | tee >(sh) >/dev/null; wait\n" % b.D(HM), tools=("Bash",), want=P)
probe("B58", "PE-14: cat<<<literal|sh (no space before the operator)", lambda b: "cat<<<'%s'|sh\n" % b.D(HM), want=P)
# cat writes a file it is given (an operand, or an input redirection after the heredoc): unknown content, class U.
# The twin writes that file first, so the real shell shows that what cat writes is run.
probe("B59", "PE-13: cat file <<< literal | sh (cat writes the file, not the here-string: unknown)",
      lambda b: ("printf 'echo PIPE_RAN\\n' > r3_ops_file\n" if b.twin else "") + "cat r3_ops_file <<< '%s' | sh\n" % b.D(HM),
      want=U)
probe("B60", "PE-13: a heredoc, then < file: cat reads the file (unknown)",
      lambda b: ("printf 'echo PIPE_RAN\\n' > r3_in_file\n" if b.twin else "") + "cat <<'E' < r3_in_file | sh\necho hi\nE\n",
      want=U)
# PE-15 (found by the producer-side inventory, cells prod.*.teepsub): a heredoc that reaches a >( ) body starting a
# shell through tee was not read: the heredoc pass looked for a shell only as the owner or as a later pipeline stage,
# never inside a stage's >( ). ALLOWED on bd0036bd, da3ac484 and the round-3 fix before this. The writer's own
# here-string (`tee >(sh) <<< S`, `cat <<< S > >(sh)`) is what it writes: missed on bd0036bd, class U before this.
probe("B61", "PE-15: cat <<'E' | tee >(sh): the heredoc reaches the >( ) shell",
      lambda b: "cat <<'E' | tee >(sh) >/dev/null; wait\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
probe("B62", "PE-15: B61 + allow marker (class P)",
      lambda b: "cat <<'E' | tee >(sh) >/dev/null; wait\n%s\nE\n%s\n" % (b.D(HM), MARK), tools=("Bash",), want=P)
probe("B63", "PE-15: unquoted heredoc | tee >(bash -s)",
      lambda b: "cat <<E | tee >(bash -s) >/dev/null; wait\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
probe("B64", "PE-15: a heredoc, a filter, then tee >(sh)",
      lambda b: "cat <<'E' | grep . | tee >(sh) >/dev/null; wait\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
probe("B65", "PE-15: tee >(sh) <<< literal (the writer's own here-string)",
      lambda b: "tee >(sh) >/dev/null <<< '%s'; wait\n" % b.D(HM), tools=("Bash",), want=P)
probe("B66", "PE-15: cat <<< literal > >(sh)", lambda b: "cat <<< '%s' > >(sh); wait\n" % b.D(HM), tools=("Bash",), want=P)
probe("B67", "PE-15: lit | cat file > >(sh): cat writes the file, not the pipe (unknown)",
      lambda b: ("printf 'echo PIPE_RAN\\n' > r3_cat_file\n" if b.twin else "") + b.L(HM) + " | cat r3_cat_file > >(sh); wait\n",
      tools=("Bash",), want=U)
probe("B77", "PE-15: lit | tee >(sh) < file: tee's own file input beats the pipe (unknown)",
      lambda b: ("printf 'echo PIPE_RAN\\n' > r3_tee_file\n" if b.twin else "") + b.L(HM) + " | tee >(sh) >/dev/null < r3_tee_file; wait\n",
      tools=("Bash",), want=U)
probe("B68", "PE-15: tee >(sh) out.txt <<'E' (the heredoc reaches the >( ) shell; out.txt is no script)",
      lambda b: "tee >(sh) r3_out.txt <<'E'; wait\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
# a $( ), backtick or <( ) body in a later stage reads that stage's input: the heredoc
probe("B69", "PE-15: cat <<'E' | echo \"$(sh)\"", lambda b: "cat <<'E' | echo \"$(sh)\"\n%s\nE\n" % b.D(HM), want=P)
probe("B70", "PE-15: cat <<'E' | echo `sh`", lambda b: "cat <<'E' | echo `sh`\n%s\nE\n" % b.D(HM), want=P)
probe("B71", "PE-15: cat <<'E' | cat <(sh)", lambda b: "cat <<'E' | cat <(sh)\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
probe("B72", "PE-15: cat <<'E' | { x=$(sh); echo \"$x\"; }",
      lambda b: "cat <<'E' | { x=$(sh); echo \"$x\"; }\n%s\nE\n" % b.D(HM), want=P)
probe("B73", "PE-15: nested: cat <<'E' | echo \"$(echo \"$(sh)\")\"",
      lambda b: "cat <<'E' | echo \"$(echo \"$(sh)\")\"\n%s\nE\n" % b.D(HM), want=P)
def _deep_dsub(n):
    inner = "sh"
    for _ in range(n):
        inner = 'echo "$(%s)"' % inner
    return inner


probe("B78", "PE-15: 43 nested $( ) in a later stage (past the nesting limit the body is analysed, fail closed)",
      lambda b: "cat <<'E' | %s\n%s\nE\n" % (_deep_dsub(43), b.D(HM)), want=P)
probe("B74", "PE-15: a heredoc on a compound's closer reaches a $( ) in its statements",
      lambda b: "{ :; echo \"$(sh)\"; } <<'E'\n%s\nE\n" % b.D(HM), want=P)
probe("B75", "PE-15: a heredoc on a function call reaches a $( ) in the function body",
      lambda b: "f() { echo \"$(sh)\"; }\nf <<'E'\n%s\nE\n" % b.D(HM), want=P)
probe("B76", "PE-15: a heredoc on a compound's closer reaches tee >(sh) in its statements",
      lambda b: "{ :; tee >(sh) >/dev/null; wait; } <<'E'\n%s\nE\n" % b.D(HM), tools=("Bash",), want=P)
# PE-20 (found in round 3 by probe_devstdin.py): a statement's own `< path` was read as "nothing readable", but a
# path can name the standard input the statement already has (/dev/stdin, /dev/fd/0, /proc/self/fd/0, a symlink to
# one), and bash and dash then run the pipe (`P | sh < /dev/stdin` runs P). The round-3 guard before this allowed
# all of B79-B91; which of them bd0036bd and da3ac484 allow too is measured per probe in the round-3 README ("RED
# and GREEN"). A consumer's own path redirection is now transparent: the input it had stays (fail closed). The text
# cannot tell /dev/stdin from a regular file, so `P | sh < file` is blocked as well (F01-F10 below).
probe("B79", "PE-20: lit | sh < /dev/stdin", lambda b: b.L(HM) + " | sh < /dev/stdin\n", want=P)
probe("B80", "PE-20: lit | sh < /dev/fd/0", lambda b: b.L(HM) + " | sh < /dev/fd/0\n", want=P)
probe("B81", "PE-20: lit | bash -s < /proc/self/fd/0", lambda b: b.L(HM) + " | bash -s < /proc/self/fd/0\n", want=P)
probe("B82", "PE-20: lit | sh < a symlink to /dev/stdin (made earlier; the text cannot see it)",
      lambda b: ("ln -s /dev/stdin r3_stdin_link\n" if b.twin else "") + b.L(HM) + " | sh < r3_stdin_link\n", want=P)
probe("B83", "PE-20: lit | { :; sh; } < /dev/stdin (a closer's path)", lambda b: b.L(HM) + " | { :; sh; } < /dev/stdin\n", want=P)
probe("B84", "PE-20: lit | ( :; sh ) < /dev/stdin (a subshell closer's path)",
      lambda b: b.L(HM) + " | ( :; sh ) < /dev/stdin\n", want=P)
probe("B85", "PE-20: lit | { :; sh < /dev/stdin; } (a body statement's own path)",
      lambda b: b.L(HM) + " | { :; sh < /dev/stdin; }\n", want=P)
probe("B86", "PE-20: lit | case, arm after an alternation: sh < /dev/stdin",
      lambda b: b.L(HM) + ' | case "$m" in a|b) sh < /dev/stdin ;; esac\n', want=P)
probe("B87", "PE-20: lit | case ... esac < /dev/stdin (the case closer's path)",
      lambda b: b.L(HM) + ' | case "$m" in\n  a|b) sh ;;\nesac < /dev/stdin\n', want=P)
probe("B88", "PE-20: lit | while :; do sh; break; done < /dev/stdin",
      lambda b: b.L(HM) + " | while :; do sh; break; done < /dev/stdin\n", want=P)
probe("B89", "PE-20: lit | if :; then sh; fi < /dev/stdin", lambda b: b.L(HM) + " | if :; then sh; fi < /dev/stdin\n", want=P)
probe("B90", "PE-20: a function body's sh < /dev/stdin, the function called with a pipe",
      lambda b: "g() { sh < /dev/stdin; }\n" + b.L(HM) + " | g\n", want=P)
probe("B91", "PE-20: lit | echo \"$(sh < /dev/stdin)\"", lambda b: b.L(HM) + ' | echo "$(sh < /dev/stdin)"\n', want=P)
# PE-21 (found with PE-20; ALLOWED by bd0036bd, da3ac484 and the round-3 guard before this): `<>` and `<&` written as
# their own word were not read as operators, so their target was taken for the shell's script operand and the
# shell was not seen reading its standard input.
probe("B92", "PE-21: lit | sh 3<> file (the file is no script operand)",
      lambda b: b.L(HM) + " | sh 3<> r3_rw_file\n", want=P)
probe("B93", "PE-21: lit | sh <& 0 (a space after <&)", lambda b: b.L(HM) + " | sh <& 0\n", want=P)
# PE-7: an unlabelled `| word) body` (labels off after a state risk) is a possible arm: its cwd effect is read
# kept and put back. Y05 / Y07: a cd / that may run, then a relative delete of `home` (Write: cwd unknown).
probe("C10", "PE-7 Y05: function defined after a state risk, arm cd /, then delete home",
      lambda b: 'eval :\ng() {\n  case "$1" in\n    a|b) cd / ;;\n  esac\n}\ng a\n%s\n' % b.D("home"), cwd="/tmp", want=P)
probe("C11", "PE-7 Y07: twin bodies before and after a risk, the second called",
      lambda b: 'g() { case "$1" in a|b) cd / ;; esac; }\neval :\nh() { case "$1" in a|b) cd / ;; esac; }\nh a\n%s\n' % b.D("home"),
      cwd="/tmp", want=P)
probe("C12", "PE-7: after a risk, an arm cd away from /home, then delete the home",
      lambda b: 'eval :\ncase "$m" in a|b) cd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, tools=("Bash",), want=P)
probe("C13", "PE-7 mixed: labelled arm cd /, risk, unlabelled arm cd home, delete casealt-user",
      lambda b: 'case "$m" in a|b) cd / ;; esac\neval :\ncase "$m" in a|d) cd home ;; esac\n%s\n' % b.D("casealt-user"),
      cwd="/tmp", tools=("Bash",), want=P)
probe("C14", "PE-7 mixed, M2: one body defined before and after a risk, labelled top arm cd /",
      lambda b: 'g() { case "$1" in c|d) cd home ;; esac; }\ncase "$m" in a|b) cd / ;; esac\neval :\n'
                'g() { case "$1" in c|d) cd home ;; esac; }\ng c\n%s\n' % b.D("casealt-user"), cwd="/tmp", tools=("Bash",), want=P)
probe("C15", "PE-7 mixed: labelled arm cd away (not run), risk, unlabelled arm cd home (run), delete casealt-user",
      lambda b: 'case "$m" in a|b) cd /tmp ;; esac\neval :\ncase "$m" in c|d) cd home ;; esac\n%s\n' % b.D("casealt-user"),
      cwd="/", tools=("Bash",), want=P)
# golden-FALSE: nothing readable reaches the shell (nothing piped, or a redirection that wins over the pipe); the
# F rows among them are the designed fail-closed blocks of PE-20 (a path after a pipe), kept where the N rows they
# replace were
probe("N01", "nothing piped: case a|b) sh", lambda b: 'case "$m" in a|b) sh ;; esac\n', rc=0)
probe("N02", "nothing piped: case a|b) bash -s", lambda b: 'case "$m" in a|b) bash -s ;; esac\n', rc=0)
probe("N03", "nothing piped: { :; sh; }", lambda b: "{ :; sh; }\n", rc=0)
probe("N04", "nothing piped: while read; do sh; done", lambda b: "while read -r l; do sh; done\n", rc=0)
probe("N05", "sh < file (a script file is not scanned, as before)", lambda b: "sh < %s\n" % NX, rc=0)
probe("F01", "PE-20 fail closed (was N06): lit | { :; sh; } < file: the path may name the standard input",
      lambda b: b.L(HM) + " | { :; sh; } < %s\n" % NX, want=P)
probe("F02", "PE-20 (was N07): lit | sh <<< S < file: the path is transparent, the here-string keeps the older "
             "handling (the pipe reading, as on bd0036bd)",
      lambda b: b.L(HM) + " | sh <<< 'echo hi' < %s\n" % NX, want=P)
probe("N08", "a function defined in a pipeline stage does not run there", lambda b: b.L(HM) + " | g() { sh; }\n", rc=0)
probe("N09", "the subshell's own here-string beats the pipe", lambda b: b.L(HM) + " | ( :; sh ) <<< 'echo hi'\n", rc=0)
probe("N10", "<&- closes the input", lambda b: b.L(HM) + " | sh <&-\n", rc=0)
probe("N11", "echo hi > >(sh): a harmless literal", lambda b: "echo hi > >(sh)\n", rc=0)
probe("N12", "array then a closer-like redirection (no subshell)", lambda b: "a=(x y) <<< '%s'\n" % b.D(HM), rc=0)
probe("N13", "{ case a|b) sh } with a harmless literal piped", lambda b: 'echo hi | { case "$m" in a|b) sh ;; esac; }\n', rc=0)
# added after the round-3 mutant run (mutants R3M01, R3M02, R3M15, R3M26): array words are not commands; the rows
# that asserted "a closer's file redirection beats the pipe" (N15-N20, N22) are fail-closed F rows since PE-20
probe("N14", "a multi-line array in a pipeline stage: its words are not commands", lambda b: b.L(HM) + " | a=(\nsh\n)\n", rc=0)
probe("F03", "PE-20 fail closed (was N15): lit | { sh; } < file (opening line)",
      lambda b: b.L(HM) + " | { sh; } < %s\n" % NX, want=P)
probe("F04", "PE-20 fail closed (was N16): lit | while sh; do :; done < file",
      lambda b: b.L(HM) + " | while sh; do :; done < %s\n" % NX, want=P)
probe("F05", "PE-20 fail closed (was N17): lit | if sh; then :; fi < file",
      lambda b: b.L(HM) + " | if sh; then :; fi < %s\n" % NX, want=P)
probe("F06", "PE-20 fail closed (was N18): lit | case, clause b) { sh; } < file",
      lambda b: b.L(HM) + ' | case "$m" in\nb) { sh; } < %s ;;\nesac\n' % NX, want=P)
probe("F07", "PE-20 fail closed (was N19): lit | case, clause b) while sh; do :; done < file",
      lambda b: b.L(HM) + ' | case "$m" in\nb) while sh; do :; done < %s ;;\nesac\n' % NX, want=P)
probe("F08", "PE-20 fail closed (was N20): lit | case, clause (a|b) { sh; } < file",
      lambda b: b.L(HM) + ' | case "$m" in\n(a|b) { sh; } < %s ;;\nesac\n' % NX, want=P)
# with B43-B49: the case's input reaches a compound after `(a|b)`, a harmless one and a winning redirection allow
probe("N21", "harmless literal | case, clause (a|b) { :; sh; }", lambda b: 'echo hi | case "$m" in\n  (a|b) { :; sh; } ;;\nesac\n',
      rc=0)
probe("F09", "PE-20 fail closed (was N22): lit | case, clause (a|b) ( :; sh ) < file",
      lambda b: b.L(HM) + ' | case "$m" in\n  (a|b) ( :; sh ) < %s ;;\nesac\n' % NX, want=P)
# with B50-B58: a harmless here-string, and a heredoc that wins over an earlier here-string (F10, a statement's own
# file redirection spelled without a space, was N25 before PE-20)
probe("N23", "cat <<< harmless | sh", lambda b: "cat <<< 'echo hi' | sh\n", rc=0)
probe("N24", "a here-string, then a heredoc: the last one (the heredoc, harmless) is cat's input",
      lambda b: "cat <<< '%s' <<'E' | sh\necho hi\nE\n" % b.D(HM), rc=0)
probe("F10", "PE-20 fail closed (was N25): lit|sh<file (no space)", lambda b: b.L(HM) + "|sh<%s\n" % NX, want=P)
# with B61-B66: what tee / cat write into a >( ) body is what they READ, and their own input redirection beats the
# pipe. N27-N30 were blocked by the round-3 fix before this (U, and P for N30), never by bd0036bd or da3ac484.
probe("N26", "harmless heredoc | tee >(sh)", lambda b: "cat <<'E' | tee >(sh) >/dev/null; wait\necho hi\nE\n",
      tools=("Bash",), rc=0)
probe("N27", "tee >(sh) with its own harmless heredoc", lambda b: "tee >(sh) >/dev/null <<'E'; wait\necho hi\nE\n",
      tools=("Bash",), rc=0)
probe("N28", "tee >(sh) <<< harmless", lambda b: "tee >(sh) >/dev/null <<< 'echo hi'; wait\n", tools=("Bash",), rc=0)
probe("N29", "cat <<< harmless > >(sh)", lambda b: "cat <<< 'echo hi' > >(sh); wait\n", tools=("Bash",), rc=0)
probe("N30", "lit | tee >(sh) <<'E' harmless: tee's own heredoc beats the pipe",
      lambda b: b.L(HM) + " | tee >(sh) >/dev/null <<'E'; wait\necho hi\nE\n", tools=("Bash",), rc=0)
probe("N31", "heredoc | tee >(grep x): no shell in the >( ) body",
      lambda b: "cat <<'E' | tee >(grep x) >/dev/null; wait\n%s\nE\n" % b.D(HM), tools=("Bash",), rc=0)
probe("N32", "harmless heredoc | echo \"$(sh)\"", lambda b: "cat <<'E' | echo \"$(sh)\"\necho hi\nE\n", rc=0)
probe("N33", "the owner's own $( ) reads the outer input, not its heredoc",
      lambda b: "cat <<'E' \"$(sh)\"\n%s\nE\n" % b.D(HM), rc=0)
# with B79-B93: a path or `<>` / `<&` redirection with nothing readable piped
probe("N34", "nothing piped: sh < /dev/stdin", lambda b: "sh < /dev/stdin\n", rc=0)
probe("N35", "nothing piped: { :; sh; } < /dev/stdin", lambda b: "{ :; sh; } < /dev/stdin\n", rc=0)
probe("N36", "harmless literal | sh < /dev/stdin", lambda b: "echo hi | sh < /dev/stdin\n", rc=0)
probe("N37", "nothing piped: sh 3<> file", lambda b: "sh 3<> r3_rw_file\n", rc=0)
probe("N38", "nothing piped: case, arm sh < /dev/stdin", lambda b: 'case "$m" in a|b) sh < /dev/stdin ;; esac\n', rc=0)
# with R3M02: the statement right after the pipe opens a compound whose closer has its own input redirection
# that is not a path; that redirection, not the pipe, is the compound's input (a closer `< path` is transparent,
# PE-20, rows F01 to F10). bd0036bd and da3ac484 block the brace forms as class P (over-block)
probe("N39", "lit | { sh; } <<< harmless: the closer's here-string beats the pipe",
      lambda b: b.L(HM) + " | { sh; } <<< 'echo hi'\n", rc=0)
probe("N40", "lit | { sh; } <&-: the closer closes the input", lambda b: b.L(HM) + " | { sh; } <&-\n", rc=0)
probe("N41", "lit | { sh; } < <(harmless): the closer's process substitution beats the pipe",
      lambda b: b.L(HM) + " | { sh; } < <(echo 'echo hi')\n", rc=0)
probe("N42", "lit | { sh; } <<'E' harmless: the closer's heredoc beats the pipe",
      lambda b: b.L(HM) + " | { sh; } <<'E'\necho hi\nE\n", rc=0)
probe("N43", "lit | ( sh ) <<< harmless: a subshell's closer here-string beats the pipe",
      lambda b: b.L(HM) + " | ( sh ) <<< 'echo hi'\n", rc=0)
probe("N44", "lit | while sh; do break; done <<< harmless: the loop's closer here-string beats the pipe",
      lambda b: b.L(HM) + " | while sh; do break; done <<< 'echo hi'\n", rc=0)
# INFO, reported for separate items (printed, not asserted). Measured on bd0036bd / da3ac484 / round 3 (README
# "Pre-existing items"): I08 0 / P / P (the mechanism is older: bd0036bd blocks the single-pattern and the
# plain-function twins), I09 0 / 0 / 0, I10 0 / 0 / U, I11 0 / 0 / U (new in round 3), I12 and I13 0 / 0 / 0.
probe("I08", "INFO over-block (Y06): a cd in a function called inside $( ) moves the guard's cwd; the alternation form "
             "joined the older mechanism in round 1/2",
      lambda b: 'g() {\n  case "$1" in\n    a|b) cd / ;;\n  esac\n}\nx=$(g a)\n%s\n' % b.D("home"), cwd="/tmp", tools=("Bash",),
      info=True)
probe("I09", "INFO pre-existing: sh <(literal) (a script-file process substitution is not analysed)",
      lambda b: "sh <(%s)\n" % b.L(HM), tools=("Bash",), info=True)
probe("I10", "INFO pre-existing miss, now class U: ( cat ) <<< literal | sh (a compound's output is read as unknown, "
             "class P would be right)",
      lambda b: "( cat ) <<< '%s' | sh\n" % b.D(HM), tools=("Bash",), info=True)
probe("I11", "INFO over-block new in round 3 (fail closed): nothing piped, clause (a|b) { :; sh; } is class U",
      lambda b: 'case "$m" in\n  (a|b) { :; sh; } ;;\nesac\n', tools=("Bash",), info=True)
probe("I12", "INFO pre-existing PE-10: a cd inside a piped brace group does not reach the next statement in it",
      lambda b: "echo x | { cd /home; %s; }\n" % b.D("casealt-user"), cwd="/tmp", tools=("Bash",), info=True)
probe("I13", "INFO pre-existing PE-11: the cwd effect of an arm after a paren pattern list (a|b) is lost",
      lambda b: 'case "$m" in\n  (a|b) cd /home ;;\nesac\n%s\n' % b.D("casealt-user"), cwd="/tmp", tools=("Bash",), info=True)
probe("I14", "INFO pre-existing PE-16: a case inside a substitution ends the body at its first pattern `)` (any producer, "
             "single pattern too)",
      lambda b: b.L(HM) + ' | tee >(case "$m" in b) sh ;; esac) >/dev/null; wait\n', tools=("Bash",), info=True)
probe("I15", "INFO pre-existing PE-17: a heredoc reaches a function called in a later stage's $( ) (heredoc routes are "
             "found from the text)",
      lambda b: "f() { sh; }\ncat <<'E' | echo \"$(f)\"\n%s\nE\n" % b.D(HM), tools=("Bash",), info=True)
probe("I16", "INFO the literal twin of I15 (the round-3 input rule reaches the function body)",
      lambda b: "f() { sh; }\n" + b.L(HM) + " | echo \"$(f)\"\n", tools=("Bash",), info=True)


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
    # round 3 (reviewer mutant RV12): the strict reader does not mark a for-loop variable as a risk, so
    # `for BASH_COMPAT in 31` before the case is caught only by the risk-text check, which reads the text in
    # lower case; a case-sensitive check let the labels on and allowed the bar (measured on the RV12 copy)
    t = 'for BASH_COMPAT in 31; do :; done\ncase "$m" in a|sh) : ;; esac\n'
    ok(g._alt_root(t, t) is None, "root: an upper-case risky name (for BASH_COMPAT) did not disable the labels")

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

    # round 3, M2 (reviewer mutant RV02): ONE body text defined before AND after a state risk is in both sets
    # and is never labelled; the same text defined only before the risk is labelled
    body = ' case "$1" in a|sh) : ;; esac; '
    t = "g() {" + body + "}\neval :\ng() {" + body + "}\ng a\n"
    g._alt_root(t, t)
    ok(body in g._ALTCTX["good"] and body in g._ALTCTX["bad"], "root: a twin body is not in both sets")
    ok(g._alt_body(body) is None, "root: a body with an unproven twin (defined again after a risk) is labelled")
    t = "g() {" + body + "}\ng a\neval :\n"
    g._alt_root(t, t)
    ok(g._alt_body(body) is not None, "root: a body defined only before the risk is not labelled")

    # round 3: the standard-input redirection a statement ends with (the last one wins; only descriptor 0)
    for label, raw, want in [
        ("none", "sh", None),
        ("here-string", "sh <<< 'x'", ("here", "<<< 'x'")),
        ("heredoc", "sh <<E", ("heredoc",)),
        ("file", "sh < f", ("file",)),
        ("process substitution", "sh < <(echo x)", ("psub", "echo x")),
        ("last wins: file", "sh <<< 'x' < f", ("file",)),
        ("last wins: here-string", "sh < f <<< 'x'", ("here", "<<< 'x'")),
        ("<&0 keeps the input", "sh <&0", None),
        ("<&0 after a file", "sh < f <&0", ("file",)),
        ("<&- closes it", "sh <&-", ("file",)),
        ("<&3 another descriptor", "sh <&3", ("fd",)),
        ("0< counts", "sh 0< f", ("file",)),
        ("2< does not count", "sh 2< f", None),
        ("quoted < is no redirection", "echo '<' x", None),
        ("<> opens read-write", "sh <> f", ("file",)),
        # PE-14: an unquoted `<` is an operator without a space too; digits are a descriptor only as their own word
        ("no space: here-string", "cat<<<'x'", ("here", "<<<'x'")),
        ("no space: file", "sh<f", ("file",)),
        ("no space: 2< does not count", "sh 2<f", None),
        ("a2< is a word then standard input", "a2<f", ("file",)),
        ("2>&1< is standard input", "sh 2>&1<f", ("file",)),
        ("$1< is standard input", "x=$1<f", ("file",)),
    ]:
        got = g._input_redir(raw)
        ok(got == want, "_input_redir[%s]: %r, want %r" % (label, got, want))
    # round 3: the compound structure (frames) and the statement cut before a closer's redirection
    # PE-20: a closer's `< path` is not recorded for the consumers (f[5] None: the pipe stays), a here-string is
    segs = tuple(g.segment("f | { :; sh; } < x\n")[0])
    fr, enc, cuts = g._stdin_frames(segs)
    ok(len(fr) == 1 and fr[0][0] == "{" and fr[0][3] and fr[0][5] is None and fr[0][6] == "|",
       "_stdin_frames: `f | { :; sh; } < x`: %r" % (fr,))
    segs = tuple(g.segment("f | { :; sh; } <<< 'x'\n")[0])
    fr, enc, cuts = g._stdin_frames(segs)
    ok(len(fr) == 1 and fr[0][5] == ("here", "<<< 'x'"), "_stdin_frames: `f | { :; sh; } <<< 'x'`: %r" % (fr,))
    # PE-20: the statement cut before a closer's redirection still happens for a path (`sh ) < /dev/stdin`)
    segs = tuple(g.segment("f | ( :; sh ) < /dev/stdin\n")[0])
    fr, enc, cuts = g._stdin_frames(segs)
    ok(cuts[-1] is not None and segs[-1][0][:cuts[-1]].strip() == "sh", "_stdin_frames: no cut before `) < path`: %r"
       % (cuts,))
    # PE-20: for a consumer (paths=False) a path redirection is transparent, the earlier one stays
    for label, raw, want in [
        ("path", "sh < f", None),
        ("<> path", "sh <> f", None),
        ("/dev/stdin", "sh < /dev/stdin", None),
        ("here-string then a path", "sh <<< 'x' < f", ("here", "<<< 'x' < f")),
        ("a path then <&-", "sh < f <&-", ("file",)),
        ("process substitution", "sh < <(echo x)", ("psub", "echo x")),
        ("<&3", "sh <&3", ("fd",)),
    ]:
        got = g._input_redir(raw, paths=False)
        ok(got == want, "_input_redir(paths=False)[%s]: %r, want %r" % (label, got, want))
    # PE-21: `<>` and `<&` as their own word take the next word as their target (no operand)
    for raw, want in [("sh <> /dev/stdin", ["sh"]), ("sh 3<> x", ["sh"]), ("sh <& 0", ["sh"]),
                      ("rm -rf a <> b", ["rm", "-rf", "a"]), ("cat << E", ["cat", "E"])]:
        got = g.words_of(raw)
        ok(got == want, "words_of(%r): %r, want %r" % (raw, got, want))
    segs = tuple(g.segment("( :; sh ) <<< 'x'\n")[0])
    fr, enc, cuts = g._stdin_frames(segs)
    ok(cuts[-1] is not None and segs[-1][0][:cuts[-1]].strip() == "sh", "_stdin_frames: no cut before `) <<<`: %r" % (cuts,))
    segs = tuple(g.segment("a=(x y) <<< 'x'\n")[0])
    ok(g._stdin_frames(segs)[2] == [None], "_stdin_frames: an array `a=(x y)` cut as a subshell")
    segs = tuple(g.segment('case "$m" in (a|b) sh ;; esac\n')[0])
    ok([f[0] for f in g._stdin_frames(segs)[0]] == ["case"], "_stdin_frames: `(a|` read as a subshell")
    # round 3: a process substitution is ONE word (the path bash gives it), never its body's words
    ok(g.psub_words("sh < <(echo x)") == "sh < /dev/fd/63", "psub_words: `< <(...)` not replaced")
    ok(g.psub_words("echo '<(x)' \"<(y)\"") == "echo '<(x)' \"<(y)\"", "psub_words: a quoted <( replaced")
    ok(g.psub_words("a<(x)") == "a<(x)", "psub_words: <( inside a word replaced")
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
