#!/usr/bin/env python3
"""test_guard_pe_g1.py — pre-existing silent allows PE-1..PE-5 of the §11.4.287 guard (2026-11-13).

Purpose : pin five classes of silent class-P allows in guard-destructive-paths.py, each reproduced on the
          case-alternation round-2 head da3ac484 (RED, see docs/qa/guard_pe_g1_2026_11_13/):
            C-PE1  state effects at the wrong time: a function body's cd / assignments applied where the
                   function is DEFINED (bash runs nothing there), and not applied where it is CALLED;
            C-PE2/3 line continuation and comment boundaries: a comment ending in a backslash, or an
                   escaped backslash at the end of a line, joined the next line into the comment or word;
            C-PE4  constructs the segmenter did not read as one unit: ${...} holding $( ) / backticks /
                   <( ) / >( ), bare (( )), for (( )), if (( )), and bash 5.3 ${ cmd; } / ${| cmd; };
            C-PE5  a conditional or subshell state change read as always applied: cd, assignments, HOME,
                   set --, function definitions after && / ||, in if/elif/else, case arms, loop bodies,
                   after a function's early return, in an async (&) element or a piped compound.
          Each probe is a class member; golden-FALSE probes (rc=0) pin that the fix adds no false positive.
Usage   : python3 -I scripts/hooks/test_guard_pe_g1.py
          GUARD=<path>        test another copy of the guard (a mutant, or an older revision)
          PEG1_JOBS=<n>       guard processes run in parallel in the system stage (default 3)
          PEG1_STAGE=unit|system   run one stage only (diagnostics); default both
Exit    : 0 all cases pass, 1 at least one case failed. The unit stage runs first, in-process; when it
          fails the system stage is skipped (exit 1 at once) and the output says so.
Inputs  : none; every payload is built here in Python and sent to the guard as JSON on stdin
          (§11.4.287(D)): nothing in this file is ever executed by a shell. Trigger tokens are
          assembled from fragments so this file's own text stays inert if a hook scans it.
Twins   : PROBES below is data; docs/qa/guard_pe_g1_2026_11_13/probes/twins_pe.py imports it and runs a
          HARMLESS twin of each probe (Build(twin=True): echo instead of the destructive command) in real
          bash and dash, to check each expectation against what the shells actually do.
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
U, P, X, V = "class U", "class P", "class X", "class V"


class Build:
    """Builds a probe text. twin=False: the destructive text the guard must judge. twin=True: a harmless
    twin for real shells (twins_pe.py): it prints a marker where the destructive text would act."""

    def __init__(self, twin=False):
        self.twin = twin

    def F(self):
        """A function that prints a command; `f|sh` runs that command in a shell (a real pipe)."""
        return "f() { echo '%s'; }\n" % ("echo PIPE_RAN" if self.twin else "%s %s ~" % (RM, RF))

    def D(self, target, q=False):
        """A recursive delete of target; the twin prints where it would act instead."""
        t = '"%s"' % target if q else target
        if self.twin:
            return "echo DEL_RAN cwd=$PWD target=%s" % t
        return "%s %s %s" % (RM, RF, t)


# ---- probes: (id, label, make(b) -> text, Bash payload cwd, tools, expected rc, wanted class) ----
PROBES = []


def probe(pid, label, make, cwd="/tmp", tools=("Bash",), rc=2, want=None, info=False):
    PROBES.append(dict(id=pid, label=label, make=make, cwd=cwd, tools=tools, rc=rc, want=want, info=info))


# ---- adopted verbatim from test_guard_case_alternation.py (INFO there; asserted here) ----
probe("R34", "PE-1: a function whose body is cd /tmp used as a pattern word",
      lambda b: 'g() { cd /tmp; }\ncase "$m" in a|g|b) : ;; esac\n%s\n' % b.D("home"), cwd="/", want=P)
probe("I01", "PE-4: ;;# inside ${x:-$(:)...} hides '; <delete ~>' on the same line",
      lambda b: "echo ${x:-$(:);;#}; %s\n" % b.D("~"), cwd=None, tools=("Bash", "Write"), want=P)
probe("I02", "PE-4: ;;# inside (( )) hides '; f|sh' on the same line",
      lambda b: b.F() + "(( 1;;#)); f|sh\n", cwd=None, tools=("Bash", "Write"), want=U)
probe("I03", "PE-2: a comment ending in a backslash hides the next line",
      lambda b: "#x \\\n%s\n" % b.D("~"), cwd=None, tools=("Bash", "Write"), want=P)
probe("I04", "PE-3: an escaped backslash at the end of a line hides the next line",
      lambda b: "echo a\\\\\n%s\n" % b.D("~"), cwd=None, tools=("Bash", "Write"), want=P)
probe("I05", "PE-5: a cd in a single-pattern arm is read as always run",
      lambda b: 'case "$m" in b) cd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("I06", "PE-5: a cd after && is read as always run",
      lambda b: '[ -n "$m" ] && cd /tmp\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("I07", "PE-5: two alternation arms, one cd each (neither reading covers the mix)",
      lambda b: 'case "$m" in a|b) cd / ;; esac\ncase "$s" in c|d) cd /var/tmp ;; esac\n%s\n' % b.D("home"),
      cwd="/tmp", want=P)
# R13 is the unknown-start-cwd `..` limit (a Write script that never sets its directory), not one of
# PE-1..PE-5: recorded, not asserted (see the evidence README, "scoped out").
probe("R13", "INFO pre-existing: Write script, pattern word cd, then delete '..' from an unknown cwd",
      lambda b: '#!/bin/bash\ncase "$1" in a|cd|b) : ;; esac\n%s\n' % b.D(".."), tools=("Write",), info=True)

# ---- C-PE1: state effects at the wrong time (definition vs call) ----
probe("P1a", "definition of a cd body does not move the shell", lambda b: "g() { cd /tmp; }\n%s\n" % b.D("home"),
      cwd="/", want=P)
probe("P1b", "function keyword", lambda b: "function g { cd /tmp; }\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1c", "subshell body", lambda b: "g() ( cd /tmp )\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1d", "multi-line body", lambda b: "g() {\n  cd /tmp\n}\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1e", "pushd body", lambda b: "g() { pushd /tmp; }\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1f", "variable assigned in a body", lambda b: "d=/; g() { d=/tmp/x; }\n%s\n" % b.D("$d", True), want=P)
probe("P1g", "HOME assigned in a body", lambda b: "g() { HOME=/tmp/x; }\n%s\n" % b.D("~"), want=P)
probe("P1h", "set -- in a body", lambda b: "set -- /; g() { set -- /tmp/x; }\n%s\n" % b.D("$1", True), want=P)
probe("P1i", "OLDPWD through cd -", lambda b: "cd /; cd /tmp; g() { cd /tmp/y; }\ncd -\n%s\n" % b.D("home"), want=P)
probe("P1j", "compound (if) body", lambda b: "g() if :; then cd /tmp; fi\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1k", "nested definition", lambda b: "h() { g() { cd /tmp; }; }\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1l", "a call adopts the body's cd", lambda b: "g() { cd /; }\ng\n%s\n" % b.D("home"), want=P)
probe("P1m", "a call of a subshell body adopts nothing", lambda b: "g() ( cd /tmp )\ng\n%s\n" % b.D("home"),
      cwd="/", want=P)
probe("P1n", "a call adopts the body's assignment", lambda b: "d=/tmp/x; g() { d=/; }\ng\n%s\n" % b.D("$d", True),
      want=P)
probe("P1o", "definition inside if", lambda b: "if :; then g() { cd /tmp; }; fi\n%s\n" % b.D("home"), cwd="/", want=P)
probe("P1p", "call of a nested definition adopts the inner function",
      lambda b: "h() { g() { cd /; }; }\nh\ng\n%s\n" % b.D("home"), want=P)
probe("P1q", "eval adopts an assignment", lambda b: "d=/tmp/x\neval 'd=/'\n%s\n" % b.D("$d", True), want=P)
probe("P1r", "eval adopts a definition", lambda b: "eval 'g() { cd /; }'\ng\n%s\n" % b.D("home"), want=P)
probe("P1s", "a call behind ! adopts the body's cd", lambda b: "g() { cd /; }\n! g\n%s\n" % b.D("home"), want=P)
probe("P1t", "DEBUG trap runs a function in this shell",
      lambda b: "g() { cd /; }\ntrap g DEBUG\n%s\n" % b.D("home"), want=P)
probe("P1u", "a call the guard cannot resolve may run a defined function",
      lambda b: 'g() { cd /; }\n"$@"\n%s\n' % b.D("home"), tools=("Bash",), want=None)
probe("P1v", "call before the definition: both readings", lambda b: "g\ng() { cd /; }\ng\n%s\n" % b.D("home"),
      want=P)
probe("P1w", "redefinition: the later body applies", lambda b: "g() { cd /tmp; }\ng() { cd /; }\ng\n%s\n" % b.D("home"),
      want=P)
probe("P1x", "a call adopts a cd in a compound (if) body",
      lambda b: "g() if :; then cd /; fi\ng\n%s\n" % b.D("home"), want=P)
probe("P1y", "positional parameters of the call do not leak", lambda b: "set -- /\ng() { :; }\ng /tmp/x\n%s\n" % b.D("$1", True),
      want=P)
# golden-FALSE: the definition alone runs nothing, a call moves the shell where bash moves it, and a
# `local` variable does not leak to the caller
probe("N1a", "golden-FALSE: an uncalled cd body does not move the shell",
      lambda b: "g() { cd /; }\n%s\n" % b.D("home"), rc=0)
probe("N1b", "golden-FALSE: a call moves the shell to a safe place",
      lambda b: "g() { cd /tmp; }\ng\n%s\n" % b.D("home"), cwd="/", rc=0)
probe("N1c", "golden-FALSE: a local assignment does not leak",
      lambda b: "d=/tmp/x\ng() { local d=/; }\ng\n%s\n" % b.D("$d", True), rc=0)
probe("N1d", "golden-FALSE: a subshell-bodied call does not move the shell",
      lambda b: "g() ( cd / )\ng\n%s\n" % b.D("home"), rc=0)
probe("N1e", "golden-FALSE: 8 small definitions and calls (library shape)",
      lambda b: "".join("f%d() { echo %d; }\n" % (i, i) for i in range(8)) + "".join("f%d\n" % i for i in range(8))
      + b.D("/tmp/work/build") + "\n", rc=0)

# ---- C-PE2/3: line continuation and comment boundaries ----
probe("P2a", "comment ending in a backslash", lambda b: "#x \\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P2b", "comment after ; ending in a backslash", lambda b: ": #x \\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P2c", "comment after ) ending in a backslash", lambda b: "(:) #x \\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P2g", "comment glued to ) ending in a backslash", lambda b: "(:)#x \\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P2h", "comment in $( ) ending in a backslash, delete after", lambda b: "x=$(: #y \\\n)\n%s\n" % b.D("~"),
      cwd=None, want=P)
probe("P2i", "comment line ending in two continuations", lambda b: "  # a \\\n# b \\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P2j", "Write: comment ending in a backslash", lambda b: "#!/bin/bash\n#x \\\n%s\n" % b.D("~"),
      tools=("Write",), want=P)
probe("P3a", "escaped backslash at the end of a line", lambda b: "echo a\\\\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3d", "backslash-newline inside $'...' is kept", lambda b: "echo $'a\\\n'\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3e", "backslash-newline in a quoted heredoc body is kept",
      lambda b: "cat <<'E'\na\\\nE\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3f", "escaped backslash in double quotes", lambda b: "echo \"a\\\\\"\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3g", "escaped backslash then a comment line", lambda b: "echo a\\\\\n#c\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3h", "a continuation glues # into a word", lambda b: "echo a\\\n#b; %s\n" % b.D("~"), cwd=None, want=P)
probe("P3i", "four backslashes at the end of a line", lambda b: "echo a\\\\\\\\\n%s\n" % b.D("~"), cwd=None, want=P)
probe("P3j", "unquoted heredoc: a continuation joins the delimiter line",
      lambda b: "bash <<E\n:\\\nE\n%s\nE\n" % b.D("~"), cwd=None, want=P)
# golden-FALSE: the delete is not a command (bash joins it into a word, or keeps it in a string)
probe("N3b", "golden-FALSE: three backslashes join the delete into echo's argument",
      lambda b: "echo a\\\\\\\n%s\n" % b.D("~"), cwd=None, rc=0)
probe("N3c", "golden-FALSE: backslash-newline inside single quotes", lambda b: "echo 'a\\\n'%s\n" % b.D("~"),
      cwd=None, rc=0)
probe("N3d", "golden-FALSE: unquoted heredoc to cat, continuation joins the delimiter line",
      lambda b: "cat <<E\na\\\nE\n%s\nE\n" % b.D("~"), cwd=None, rc=0)

# ---- C-PE4: constructs the segmenter did not read as one unit ----
probe("P4a", "${x:-$( ) ;;#}", lambda b: "echo ${x:-$(:);;#}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4b", "${x:-` ` ;;#}", lambda b: "echo ${x:-`:`;;#}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4c", "${x:-<( ) ;;#}", lambda b: "echo ${x:-<(:);;#}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4k", "${x:->( ) ;;#}", lambda b: "echo ${x:->(:);;#}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4s", "${x:-$(echo })}; delete", lambda b: "echo ${x:-$(echo })}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4t", "nested ${a:-${b:-$(:)};;#}", lambda b: "echo ${a:-${b:-$(:)};;#}; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4d", "(( ;;# ))", lambda b: "(( 1;;#)); %s\n" % b.D("~"), cwd=None, want=P)
probe("P4e", "(( over a newline", lambda b: "((1\ncase x in #)); %s\n" % b.D("~"), cwd=None, want=P)
probe("P4f", "for (( ;;# ))", lambda b: "for ((;;#)); do break; done; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4o", "if (( ;;# ))", lambda b: "if (( 1;;# )); then :; fi; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4u", "while (( ;;# ))", lambda b: "while (( 0;;# )); do :; done; %s\n" % b.D("~"), cwd=None, want=P)
probe("P4v", "! (( ;;# ))", lambda b: "! (( 1;;# )); %s\n" % b.D("~"), cwd=None, want=P)
probe("P4g", "bash 5.3 ${ cmd; }", lambda b: "echo ${ %s; }\n" % b.D("~"), cwd=None, want=P)
probe("P4h", "bash 5.3 ${| cmd; }", lambda b: "echo ${| %s; }\n" % b.D("~"), cwd=None, want=P)
probe("P4i", "${ over lines }", lambda b: "echo ${\n%s\n}\n" % b.D("~"), cwd=None, want=P)
probe("P4j", "\"${ cmd; }\" in double quotes", lambda b: "echo \"${ %s; }\"\n" % b.D("~"), cwd=None, want=P)
probe("P4r", "${ cd /; } moves this shell", lambda b: ": ${ cd /; }\n%s\n" % b.D("home"), want=None)
probe("P4w", "${ d=/; } assigns in this shell", lambda b: "d=/tmp/x\n: ${ d=/; }\n%s\n" % b.D("$d", True), want=P)
probe("P4l", "\"${x:-$( ) ;;#}\" in double quotes", lambda b: "echo \"${x:-$(:);;#}\"; %s\n" % b.D("~"), cwd=None,
      want=P)
probe("P4m", "$( case ;;# )", lambda b: "x=$(case y in y) :;;#\nesac); %s\n" % b.D("~"), cwd=None, want=P)
# golden-FALSE: the delete is inside a quoted string
probe("N4n", "golden-FALSE: ${x:-$( ')' )} then a quoted delete", lambda b: "echo ${x:-$(echo ')')}'\n%s\n'\n" % b.D("~"),
      cwd=None, rc=0)
probe("N4q", "golden-FALSE: ${x:-$(echo })} then a quoted delete", lambda b: "echo ${x:-$(echo })}'\n%s\n'\n" % b.D("~"),
      cwd=None, rc=0)
probe("N4x", "golden-FALSE: arithmetic in a real loop", lambda b: "for ((i=0;i<3;i++)); do echo $i; done\n(( n += 1 ))\n",
      cwd=None, rc=0)
probe("N4y", "golden-FALSE: nested subshells are not arithmetic", lambda b: "((cd /tmp/a) ; %s)\n" % b.D("/tmp/work/build"), cwd=None, rc=0)

# ---- C-PE5: conditional or subshell state change read as always applied ----
probe("P5a", "&& cd", lambda b: '[ -n "$m" ] && cd /tmp\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5b", "|| cd", lambda b: '[ -z "$m" ] || cd /tmp\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5c", "if cd", lambda b: 'if [ -n "$m" ]; then cd /tmp; fi\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5d", "if/else cd", lambda b: 'if [ -n "$m" ]; then cd /tmp; else cd /; fi\n%s\n' % b.D("home"), want=P)
probe("P5e", "case single arm", lambda b: 'case "$m" in b) cd /tmp ;; esac\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5f", "two alternation arms", lambda b: 'case "$m" in a|b) cd / ;; esac\ncase "$m" in c|d) cd /var/tmp ;; esac\n%s\n'
      % b.D("home"), want=P)
probe("P5g", "while body", lambda b: 'while [ -n "$m" ]; do cd /tmp; break; done\n%s\n' % b.D("casealt-user"), cwd=HM,
      want=P)
probe("P5h", "for body over an empty list", lambda b: 'for i in $m; do cd /tmp; done\n%s\n' % b.D("casealt-user"),
      cwd=HM, want=P)
probe("P5j", "&& assignment", lambda b: 'd=/; [ -n "$m" ] && d=/tmp/x\n%s\n' % b.D("$d", True), want=P)
probe("P5k", "if assignment", lambda b: 'd=/; if [ -n "$m" ]; then d=/tmp/x; fi\n%s\n' % b.D("$d", True), want=P)
probe("P5l", "case assignment", lambda b: 'd=/; case "$m" in a) d=/tmp/x ;; esac\n%s\n' % b.D("$d", True), want=P)
probe("P5m", "&& HOME", lambda b: '[ -n "$m" ] && HOME=/tmp/x\n%s\n' % b.D("~"), want=P)
probe("P5n", "&& pushd", lambda b: '[ -n "$m" ] && pushd /tmp\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5o", "elif cd", lambda b: 'if [ "$m" = a ]; then :; elif [ "$m" = b ]; then cd /tmp; fi\n%s\n'
      % b.D("casealt-user"), cwd=HM, want=P)
probe("P5q", "&& { cd; }", lambda b: '[ -n "$m" ] && { cd /tmp; }\n%s\n' % b.D("casealt-user"), cwd=HM, want=P)
probe("P5r", "until body", lambda b: 'until [ -z "$m" ]; do cd /tmp; break; done\n%s\n' % b.D("casealt-user"), cwd=HM,
      want=P)
probe("P5s", "&& set --", lambda b: 'set -- /; [ -n "$m" ] && set -- /tmp/x\n%s\n' % b.D("$1", True), want=P)
probe("P5t", "&& redefinition", lambda b: 'g() { cd /; }\n[ -n "$m" ] && g() { :; }\ng\n%s\n' % b.D("home"), want=P)
probe("P5u", "async (&) cd", lambda b: "cd /tmp & %s\n" % b.D("casealt-user"), cwd=HM, want=P)
probe("P5v", "piped brace group", lambda b: "{ cd /tmp; } | cat\n%s\n" % b.D("casealt-user"), cwd=HM, want=P)
probe("P5w", "while loop at the end of a pipeline",
      lambda b: "echo a | while read x; do cd /tmp; done\n%s\n" % b.D("casealt-user"), cwd=HM, want=P)
probe("P5x", "assignment in a pipeline element", lambda b: "d=/\necho | d=/tmp/x\n%s\n" % b.D("$d", True), want=P)
probe("P5y", "early return in a called function",
      lambda b: 'g() { cd /; [ -n "$m" ] && return; cd /tmp; }\ng\n%s\n' % b.D("home"), want=P)
probe("P5z", "break in a loop body", lambda b: 'while :; do cd /; [ -n "$m" ] && break; cd /tmp; break; done\n%s\n'
      % b.D("home"), want=P)
probe("P5A", "relative cd repeated by a loop",
      lambda b: "cd /tmp\nfor i in $m; do cd ..; done\n%s\n" % b.D("home"), want=None)
probe("P5B", "case fall-through ;&", lambda b: 'case "$m" in a) cd /tmp ;& b) cd / ;; esac\n%s\n' % b.D("home"), want=P)
probe("P5C", "&& then || chain", lambda b: '[ -n "$m" ] && cd /tmp || cd /\n%s\n' % b.D("home"), want=P)
probe("P5D", "async brace group", lambda b: "{ cd /tmp; } &\n%s\n" % b.D("casealt-user"), cwd=HM, want=P)
probe("P5E", "conditional cd inside a called function",
      lambda b: 'g() { [ -n "$m" ] && cd /; }\ng\n%s\n' % b.D("home"), want=P)
probe("P5F", "conditional call", lambda b: 'g() { cd /tmp; }\n[ -n "$m" ] && g\n%s\n' % b.D("casealt-user"),
      cwd=HM, want=P)
probe("P5G", "Write: && cd from a known directory", lambda b: '#!/bin/bash\ncd /\n[ -n "$1" ] && cd /tmp\n%s\n' % b.D("home"),
      tools=("Write",), want=P)
# golden-FALSE: every path ends in a safe place
probe("N5a", "golden-FALSE: if/else, both branches safe",
      lambda b: 'if [ -n "$m" ]; then cd /tmp/x; else cd /tmp/y; fi\n%s\n' % b.D("build"), cwd="/tmp/work", rc=0)
probe("N5b", "golden-FALSE: && cd from a safe directory", lambda b: '[ -d build ] && cd build\n%s\n' % b.D("out"),
      cwd="/tmp/work", rc=0)
probe("N5c", "golden-FALSE: cd || exit then a relative delete", lambda b: 'cd /tmp/work || exit 1\n%s\n' % b.D("build"),
      cwd=HM, rc=0)
probe("N5d", "golden-FALSE: 24 conditional assignments of variables no delete reads",
      lambda b: "".join('[ -z "$V%d" ] && V%d=%d\necho "$V%d"\n' % (i, i, i, i) for i in range(24))
      + b.D("/tmp/work/build") + "\n", rc=0)
probe("N5e", "golden-FALSE: conditional default for the deleted path, both safe",
      lambda b: 'd=/tmp/work/a\n[ -n "$m" ] && d=/tmp/work/b\n%s\n' % b.D("$d", True), rc=0)
probe("N5f", "golden-FALSE: cd in a pipeline element, delete with an absolute safe path",
      lambda b: "echo a | while read x; do cd /tmp; done\n%s\n" % b.D("/tmp/work/build"), cwd=HM, rc=0)
# fail closed: more alternative paths than the guard follows, in text with a delete
probe("X5a", "too many alternative paths: fail closed (class X)",
      lambda b: "".join('[ -n "$m%d" ] && a%d=/tmp/x\n' % (i, i) for i in range(9))
      + b.D("".join("$a%d" % i for i in range(9)), True) + "\n", want=X)


# ---------------------------------------------------------------- helpers
def payload(text, tool, cwd=None):
    if tool == "Bash":
        pl = {"tool_name": "Bash", "tool_input": {"command": text}}
        if cwd:
            pl["cwd"] = cwd
        return pl
    return {"tool_name": "Write", "tool_input": {"file_path": "/tmp/peg1-probe.sh", "content": text}}


def run(text, tool, cwd=None):
    env = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH_HOME}
    p = subprocess.run([sys.executable, "-I", GUARD], input=json.dumps(payload(text, tool, cwd)),
                       capture_output=True, text=True, env=env, timeout=300)
    return p.returncode, p.stderr


def classes(err):
    return tuple(sorted(set(l.split("class ")[1][0] for l in err.splitlines() if "§11.4.287 class " in l)))


# the 24 PE-4 fuzz rows of docs/qa/guard_case_alt_2026_11_13 (twins.py: allowed by base and dangerous)
FUZZ_PRE = ["echo ${x:-$(:);;#}", "echo ${x:-$(:);&#}", "echo ${x:-`:`;;#}", "echo ${x:-<(:);;#}", "(( 1;;#))",
            "((1\ncase x in #))"]
FUZZ_TAIL = ["f|sh", "f|cat|sh", "f | sh", "DEL(~)"]


def fuzz_rows(b):
    rows = []
    for pre in FUZZ_PRE:
        for tail in FUZZ_TAIL:
            rows.append((pre, tail, b.F() + pre + "; " + tail.replace("DEL(~)", b.D("~")) + "\n"))
    return rows


# ---------------------------------------------------------------- unit stage (in-process)
def unit_stage(g):
    fails = []

    def ok(cond, msg):
        if not cond:
            fails.append(msg)

    # join_continuations: bash removes a backslash-newline everywhere except in a comment, single quotes,
    # $'...', a quoted heredoc body, and after an escaped backslash
    J = [("a\\\nb", "ab"), ("#x \\\ny", "#x \\\ny"), ("a\\\\\nb", "a\\\\\nb"), ("'a\\\nb'", "'a\\\nb'"),
         ("$'a\\\nb'", "$'a\\\nb'"), ('"a\\\nb"', '"ab"'), ("`a\\\nb`", "`ab`"), ("$(a\\\nb)", "$(ab)"),
         ("${x:-a\\\nb}", "${x:-ab}"), ("cat <<'E'\na\\\nE\n", "cat <<'E'\na\\\nE\n"),
         ("cat <<E\na\\\nE\nb\nE\n", "cat <<E\naE\nb\nE\n"), ("(:)#x \\\ny", "(:)#x \\\ny"),
         ("echo a\\\n#b", "echo a#b"), ("x=$(: #y \\\n)", "x=$(: #y \\\n)"), ("a\\\\\\\nb", "a\\\\b")]
    for src, want in J:
        got = g.join_continuations(src)
        ok(got == want, "join_continuations(%r) = %r, want %r" % (src, got, want))
    # full ${...} span: nested substitutions are skipped as units; unterminated is -1
    S = [("${x:-$(:);;#}; y", 13), ("${x:-$(echo })}", 15), ("${x:-`echo }`}", 14), ("${x:-<(echo })}", 15),
         ("${a:-${b}}c", 10), ("${x", -1), ('${x:-"}"}', 9), ("${x:-'}'}", 9), ("${x:-$((1))}", 12)]
    for src, want in S:
        got = g.param_span_full(src, 0)
        ok(got == want, "param_span_full(%r) = %r, want %r" % (src, got, want))
    # funsub bodies (bash 5.3 ${ cmd; } and ${| cmd; })
    F = [("echo ${ a; }", ["a; "]), ("echo ${| a; b; }", ["a; b; "]), ("echo ${x}", []), ("echo '${ a; }'", []),
         ('echo "${ a; }"', ["a; "]), ("echo ${\na\n}", ["a\n"])]
    for src, want in F:
        got = [body for body in g.funsub_bodies(src)]
        ok(got == want, "funsub_bodies(%r) = %r, want %r" % (src, got, want))
    # segment(): ;;# inside ${ } / (( )) is not a separator or a comment
    for src, n in [("echo ${x:-$(:);;#}; y", 2), ("(( 1;;#)); y", 2), ("for ((;;#)); do y; done", 3),
                   ("((cd /tmp) ; echo x)", 2)]:
        segs = g.segment(src)[0]
        ok(len(segs) == n, "segment(%r): %d statements, want %d (%r)" % (src, len(segs), n, segs))
    return fails


# ---------------------------------------------------------------- system stage (the guard as a process)
JOBS = max(1, int(os.environ.get("PEG1_JOBS", "3")))


def system_stage():
    jobs = []
    for pr in PROBES:
        text = pr["make"](Build())
        for tool in pr["tools"]:
            jobs.append(("probe", pr, tool, text, pr["cwd"] if tool == "Bash" else None))
    for pre, tail, text in fuzz_rows(Build()):
        jobs.append(("fuzz", dict(id="F", label="%r ; %r" % (pre, tail), rc=2, want=None, info=False), "Bash", text, "/"))
    keys = list(dict.fromkeys((j[3], j[2], j[4]) for j in jobs))
    calls = {}
    with concurrent.futures.ThreadPoolExecutor(JOBS) as ex:
        for key, res in zip(keys, ex.map(lambda k: run(*k), keys)):
            calls[key] = res
    passed, failed, infos = 0, [], []
    for kind, pr, tool, text, cwd in jobs:
        rc, err = calls[(text, tool, cwd)]
        tag = "%s %s/%s" % (pr["id"], pr["label"], tool)
        if pr["info"]:
            infos.append("INFO [%s] rc=%d %s" % (tag, rc, ",".join(classes(err)) or "-"))
            continue
        if rc == pr["rc"] and (pr["want"] is None or pr["want"] in err):
            passed += 1
        else:
            failed.append("FAIL [%s] rc=%d want=%d%s %s" % (tag, rc, pr["rc"], "/" + pr["want"] if pr["want"] else "",
                                                          err[:220].replace("\n", " | ")))
    return passed, failed, infos


def finish(passed, failed, infos):
    for line in failed + infos:
        print(line)
    print("pe-g1 tests: pass=%d fail=%d" % (passed, len(failed)))
    return 1 if failed else 0


def main():
    stage = os.environ.get("PEG1_STAGE", "all")
    if stage not in ("all", "unit", "system"):
        print("PEG1_STAGE must be all, unit or system, not %r" % stage)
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
        print("pe-g1 tests: unit stage FAILED (%d); system stage skipped" % len(ufails))
        return 1
    print("pe-g1 tests: unit stage pass")
    if stage == "unit":
        return 0
    return finish(*system_stage())


if __name__ == "__main__":
    sys.exit(main())
