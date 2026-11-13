#!/usr/bin/env python3
"""test_guard_case_alternation.py — case-pattern alternation is not a pipe (§11.4.287, 2026-11-13).

Purpose : pin the narrowed class-U false positive of guard-destructive-paths.py. In a `case`
          pattern list such as `dash|sh|bash)` the `|` separates alternative PATTERNS; it is not a
          pipe, so the bare middle word `sh` is not "code piped into a shell". The guard used to
          report class U there (RED, reproduced on bd0036bd). The fix changes only the separator
          type of a `|` that bash grammar makes a case alternation; every segment is analysed as
          before. Everything the fix cannot prove to be an alternation keeps today's verdict.
Usage   : python3 -I scripts/hooks/test_guard_case_alternation.py   (GUARD=<path> to test another copy)
Exit    : 0 all cases pass, 1 at least one case failed.
Inputs  : none; every payload is built here in Python and sent to the guard as JSON on stdin
          (§11.4.287(D)): nothing in this file is ever executed by a shell. Trigger tokens are
          assembled from fragments so this file's own text stays inert if a hook scans it.
Evidence: gate-logic class only (§11.4.289(C)(2)): it proves the guard's decision on given text.
"""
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

passed = failed = 0


def run(text, tool="Bash"):
    if tool == "Bash":
        ti = {"command": text}
    else:
        ti = {"file_path": "/tmp/casealt-probe.sh", "content": text}
    env = {"PATH": "/usr/bin:/bin", "HOME": SCRATCH_HOME}
    p = subprocess.run([sys.executable, "-I", GUARD], input=json.dumps({"tool_name": tool, "tool_input": ti}),
                       capture_output=True, text=True, env=env, timeout=120)
    return p.returncode, p.stderr


def check(exp, label, text, want=None, unwanted=None, tools=("Bash", "Write")):
    global passed, failed
    for tool in tools:
        rc, err = run(text, tool)
        ok = rc == exp and (want is None or want in err) and (unwanted is None or unwanted not in err)
        if ok:
            passed += 1
        else:
            failed += 1
            print("FAIL [%s/%s] rc=%d want=%d %s" % (label, tool, rc, exp, err[:220].replace("\n", " | ")))


U = "class U"
CA = "case \"$s\" in"

# ---- golden-FALSE (must be ALLOWED): bash grammar makes every `|` here a case alternation ----
check(0, "multi-line header, 3 alternatives", CA + "\n  dash|sh|bash) echo x ;;\nesac\n", unwanted=U)
check(0, "one-line header, 3 alternatives", CA + " dash|sh|bash) echo x ;; esac\n", unwanted=U)
check(0, "one-line header, 2 alternatives (allowed before too)", CA + " dash|sh) echo x ;; esac\n", unwanted=U)
check(0, "real media-validator.sh:143 shape",
      'case "$ext" in\n    txt|log|md|json|yaml|yml|xml|csv|sh|bash)\n        x="$(cat "$f")"\n        ;;\n'
      '    png|jpg|jpeg)\n        x=img ;;\nesac\n', unwanted=U)
check(0, "after ;; on the same line", CA + " a) echo a ;; dash|sh|bash) echo b ;; esac\n", unwanted=U)
check(0, "after ;; on its own line, comment and blank lines between",
      CA + "\n  a) echo a\n  ;;\n  # shells\n\n  dash|sh|bash)\n    echo b ;;\nesac\n", unwanted=U)
check(0, "after ;& (fall-through)", CA + "\n  a) echo a ;&\n  dash|sh|bash) echo b ;;\nesac\n", unwanted=U)
check(0, "after ;;& (continue matching)", CA + "\n  a) echo a ;;&\n  dash|sh|bash) echo b ;;\nesac\n", unwanted=U)
check(0, "spaces around the bars", CA + " dash | sh | bash ) echo x ;; esac\n", unwanted=U)
check(0, "glob and bracket pattern words", CA + "\n  *.sh|sh|bash|[kz]sh) echo x ;;\nesac\n", unwanted=U)
check(0, "quoted case word in the header", 'case "$a b" in\n  dash|sh|bash) echo x ;;\nesac\n', unwanted=U)
check(0, "nested case, multi-line", "case \"$a\" in\n  x)\n    case \"$b\" in\n      y|sh|bash) echo y ;;\n"
      "    esac ;;\nesac\n", unwanted=U)
# bash removes backslash-newline before it reads tokens (and so does the guard): still one pattern list
check(0, "line continuation inside the pattern list", CA + " a\\\n|sh|bash) echo x ;; esac\n", unwanted=U)
check(0, "carrier: pipe text quoted inside the arm", CA + "\n  dash|sh|bash) echo 'a | sh' ;;\nesac\n", unwanted=U)
check(0, "carrier: alternation inside a heredoc fed to bash", "bash <<'E'\n" + CA + "\n  dash|sh|bash) echo x ;;\nesac\nE\n",
      unwanted=U)
check(0, "carrier: alternation inside $( )", 'v=$(' + CA + ' dash|sh|bash) echo x ;; esac)\necho "$v"\n', unwanted=U)

# ---- golden-TRUE (must stay BLOCKED): real pipes into a shell, and everything not provably a pattern ----
check(2, "real pipe inside an arm body", CA + " a) cat \"$f\" | sh ;; esac\n", want=U)
check(2, "real pipe inside a multi-line arm body", CA + "\n  a|b)\n    cat \"$f\" | bash ;;\nesac\n", want=U)
check(2, "word|sh outside any case", "echo foo\n  a|sh|bash\n", want=U)
check(2, "plain ; is not a case terminator", "echo hi; dash|sh\n", want=U)
check(2, "assignment then word|sh", "x=1\ndash|sh\n", want=U)
check(2, "literal 'case ... in' as an argument", "echo case x in a|sh|bash\n", want=U)
check(2, "esac piped into a shell (one line)", CA + " a) echo hi ;; esac | sh\n", want=U)
check(2, "esac piped into a shell (own line)", CA + "\n  a) echo hi ;;\nesac | bash\n", want=U)
check(2, "empty case piped into a shell (one line)", CA + " esac | sh\n", want=U)
check(2, "empty case, then a real pipeline on the next line", CA + " esac\ndash|sh|bash\n", want=U)
check(2, "after esac the next line is not a pattern", CA + "\n  a) echo hi ;;\nesac\nfoo|sh|bash\n", want=U)
check(2, "arm without ;; : next line is not a pattern", CA + "\n  a) echo hi\n  b|sh|bash) echo y ;;\nesac\n", want=U)
check(2, ";; inside quotes is not a terminator", 'echo ";;"\nsh|bash\n', want=U)
check(2, "bar at end of line stays a pipe (fail closed)", CA + " a|\n  sh|bash) echo x ;;\nesac\n", want=U)
check(2, "quoted pattern word stays a pipe (fail closed)", CA + ' a|"$v"|sh|bash) echo x ;; esac\n', want=U)
check(2, "expansion pattern word stays a pipe (fail closed)", CA + " a|$v|sh|bash) echo x ;; esac\n", want=U)
check(2, "( leading paren pattern stays a pipe (fail closed)", CA + " (a|sh|bash) echo x ;; esac\n", want=U)
check(2, "{ case on one line stays a pipe (fail closed)", "{ " + CA + " a|sh|bash) echo x ;; esac; }\n", want=U)
check(2, "nested one-line case stays a pipe (fail closed)",
      'case "$a" in x) ' + CA + ' y|sh|bash) echo y ;; esac ;; esac\n', want=U)
check(2, "stray ; between clauses (a syntax error) keeps the pipe reading",
      CA + "\n  a) echo a ;;\n  ;\n  dash|sh|bash) echo b ;;\nesac\n", want=U)
check(2, "|| between words is not an alternation", CA + " a||sh|bash|zsh) echo x ;; esac\n", want=U)
check(2, "heredoc body piped into a shell", "bash <<'E'\ncat \"$f\" | sh\nE\n", want=U)

# ---- destructive commands near alternations stay blocked as before (class P) ----
check(2, "protected delete in the arm body", CA + "\n  dash|sh|bash) %s %s %s ;;\nesac\n" % (RM, RF, HM), want="class P")
check(2, "protected delete in a $( ) pattern word",
      CA + " a|$(%s %s %s)|b) echo x ;; esac\n" % (RM, RF, HM), want="class P")
check(2, "protected delete after the case", CA + "\n  dash|sh|bash) echo x ;;\nesac\n%s %s %s\n" % (RM, RF, HM),
      want="class P")
check(2, "protected delete piped after a pattern list", CA + "\n  a|b) echo %s %s %s | sh ;;\nesac\n" % (RM, RF, HM))

# ---- the real repository file that motivated the fix (Write payload, whole file) ----
_root = os.path.dirname(os.path.dirname(HERE))
_mv = os.path.join(_root, "skills", "media-validator", "media-validator.sh")
if os.path.isfile(_mv):
    with open(_mv, encoding="utf-8") as fh:
        check(0, "skills/media-validator/media-validator.sh (whole file)", fh.read(), unwanted=U, tools=("Write",))
else:
    failed += 1
    print("FAIL [media-validator.sh not found at %s]" % _mv)

print("case-alternation tests: pass=%d fail=%d" % (passed, failed))
sys.exit(1 if failed else 0)
