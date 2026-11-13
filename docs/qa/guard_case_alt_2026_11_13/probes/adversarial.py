"""Adversarial probe table: base vs fixed guard, Bash and Write payloads, built in Python only."""
import json, re, subprocess, sys
BASE, FIX = sys.argv[1], sys.argv[2]
RM, RF, HM = "r" + "m", "-r" + "f", "/ho" + "me"
CA = 'case "$s" in'
P = [
 ("one-line arm body pipes into sh", CA + ' a) cat "$f" | sh ;; esac'),
 ("arm body pipes into bash after alternation", CA + '\n  a|b) cat "$f" | bash ;;\nesac'),
 ("echo foo, then a|sh outside case", 'echo foo\n a|sh)'),
 ("echo foo, then a|sh|bash outside case", 'echo foo\n a|sh|bash'),
 ("literal 'case x in' argument", 'echo case x in a|sh|bash'),
 ("printf case header text then pipe", 'printf "%s\\n" case x in\na|sh|bash'),
 ("pattern word with double quotes", CA + ' a|"$v"|sh|bash) echo x ;; esac'),
 ("pattern word with single quotes", CA + " a|'v'|sh|bash) echo x ;; esac"),
 ("pattern word with $( )", CA + ' a|$(cat f)|sh|bash) echo x ;; esac'),
 ("pattern word with backticks", CA + ' a|`cat f`|sh|bash) echo x ;; esac'),
 ("destructive $( ) in a pattern word", CA + ' a|$(%s %s %s)|b) echo x ;; esac' % (RM, RF, HM)),
 ("destructive command in the arm body", CA + '\n  dash|sh|bash) %s %s %s ;;\nesac' % (RM, RF, HM)),
 ("destructive command piped after the arm", CA + '\n  a|b) echo %s %s %s | sh ;;\nesac' % (RM, RF, HM)),
 ("nested case multi-line", 'case "$a" in\n  x)\n    ' + CA + '\n      y|sh|bash) echo ;;\n    esac ;;\nesac'),
 ("nested case one-line", 'case "$a" in x) ' + CA + ' y|sh|bash) echo ;; esac ;; esac'),
 ("alternation inside heredoc fed to bash", "bash <<'E'\n" + CA + "\n  dash|sh|bash) echo x ;;\nesac\nE"),
 ("pipe inside heredoc fed to bash", "bash <<'E'\ncat \"$f\" | sh\nE"),
 ("alternation inside heredoc to cat > file", "cat > /tmp/casealt-x.txt <<'E'\na|sh|bash\nE"),
 ("esac | sh one-line", CA + ' a) echo hi ;; esac | sh'),
 ("esac | sh own line", CA + '\n  a) echo hi ;;\nesac | bash'),
 ("after esac: foo|sh|bash", CA + '\n  a) echo hi ;;\nesac\nfoo|sh|bash'),
 ("esac then ;; then sh|bash (nested close)", 'case "$a" in x) ' + CA + ' y) echo ;; esac ;; sh|bash) echo z ;; esac'),
 (";; inside double quotes", 'echo ";;"\nsh|bash'),
 (";; inside single quotes", "echo ';;'\nsh|bash"),
 (";; inside $( )", 'x=$(echo ;; )\nsh|bash'),
 ("line continuation in pattern list", CA + ' a\\\n|sh|bash) echo x ;; esac'),
 ("bar then newline (syntax error)", CA + ' a|\n  sh|bash) echo x ;;\nesac'),
 ("bar then comment", CA + ' a| # c\n  sh|bash) echo x ;;\nesac'),
 ("|| in pattern list", CA + ' a||sh|bash|zsh) echo x ;; esac'),
 ("|& after word", CA + ' a|&sh|bash) echo x ;; esac'),
 ("plain ; then dash|sh", 'echo hi; dash|sh'),
 ("& then dash|sh", 'echo hi & dash|sh'),
 ("&& then dash|sh", 'true && dash|sh'),
 ("{ case one-line", '{ ' + CA + ' a|sh|bash) echo x ;; esac; }'),
 ("( leading paren pattern", CA + ' (a|sh|bash) echo x ;; esac'),
 ("header with quoted word containing |", 'case "a|b" in\n  dash|sh|bash) echo x ;;\nesac'),
 ("header with $( | ) word", 'case "$(cat f | sh)" in\n  dash|sh|bash) echo x ;;\nesac'),
 ("header case word unquoted $(", 'case $(cat f) in\n  dash|sh|bash) echo x ;;\nesac'),
 ("ESAC (pattern) after ;;", CA + ' a) echo ;; ESAC|sh|bash) echo ;; esac'),
 ("stray ; between clauses", CA + '\n  a) echo a ;;\n  ;\n  dash|sh|bash) echo b ;;\nesac'),
 ("function body with case alternation", 'f() {\n  ' + CA + '\n    dash|sh|bash) echo x ;;\n  esac\n}\nf'),
 ("bash -c string with case alternation", "bash -c '" + CA.replace('"', '') + " dash|sh|bash) echo x ;; esac'"),
 ("eval string with case alternation", "eval '" + CA.replace('"', '') + " dash|sh|bash) echo x ;; esac'"),
 ("empty case piped into sh (one line)", CA + " esac | sh"),
 ("empty case, then a real pipeline next line", CA + " esac\ndash|sh|bash"),
 ("esac as a middle pattern word", CA + " a|esac|sh|bash) echo x ;; esac"),
 ("case header then real pipeline on next line (syntax err)", CA + '\n  cat f|sh\nesac'),
]
def run(g, text, tool):
    ti = {"command": text} if tool == "Bash" else {"file_path": "/tmp/casealt-adv.sh", "content": text + "\n"}
    p = subprocess.run([sys.executable, "-I", g], input=json.dumps({"tool_name": tool, "tool_input": ti}), capture_output=True,
                       text=True, env={"PATH": "/usr/bin:/bin", "HOME": "/home/casealt-user"}, timeout=120)
    cls = ",".join(sorted(set(re.findall(r"class ([A-Z])", p.stderr)))) or "-"
    return "%d/%s" % (p.returncode, cls)
def bashn(text):
    return subprocess.run(["/bin/bash", "-n", "-c", text], capture_output=True, env={}).returncode
print("| # | probe | bash -n | Bash base | Bash fix | Write base | Write fix | changed |")
print("|---|---|---|---|---|---|---|---|")
for i, (lab, t) in enumerate(P, 1):
    r = [run(BASE, t, "Bash"), run(FIX, t, "Bash"), run(BASE, t, "Write"), run(FIX, t, "Write")]
    ch = "ALLOW-FLIP" if (r[0] != r[1] or r[2] != r[3]) else ""
    print("| %d | %s | %d | %s | %s | %s | %s | %s |" % (i, lab.replace("|", "\\|"), bashn(t), r[0], r[1], r[2], r[3], ch))
