"""inventory.py - round-3 class inventory: every way input reaches a compound command, every compound kind,
every body separator. Payloads are assembled in Python and sent to the guard as JSON (never run by a shell).

Oracle (real shells, harmless twins): each probe is a template; the guard text fills it with a destructive
payload, the twin fills the SAME template with two lines of `echo PIPE_RAN` (two lines, so a `read` in a loop
condition that consumes one line does not hide the shell that reads the rest). The twin is run by bash (and
by dash where the syntax exists) in a sandbox directory. If the real shell runs the piped code, the guard MUST
block the probe (class P for a literal producer, class U for an unreadable one); if it does not, the guard
should allow it (a block there is a false positive), except the cells with expectation F (round 3, PE-20): a
pipe followed by `< path` the twin proves harmless only because its path is a missing file; the guard blocks
them by design, because a path can name the standard input (`/dev/stdin`, `/dev/fd/0`, a symlink to one) and
the text cannot rule that out. score.py counts them apart (fail-closed), never as correct and never hidden.
Twins run in their own process group, killed on a timeout (twins_pg.py).

Usage: python3 -I inventory.py twins            -> out/inventory_twins.tsv
       python3 -I inventory.py guard G1 [G2..]  -> out/inventory_<G>.tsv (guards: base r2 fix or a path)
       python3 -I inventory.py dump             -> out/inventory_cells.json
"""
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM, MARK, W  # noqa: E402
import twins_pg as tp  # noqa: E402

OUT = os.path.join(W, "out")
SANDBOX = os.path.join(W, "sandbox")
RMRF = "r" + "m" + " " + "-r" + "f"

GUARD_FILL = {
    "{L}": "echo '%s'" % DEL(HM),                      # literal producer
    "{FD}": "f() { echo '%s'; }\n" % DEL("~"),         # unreadable producer (a function)
    "{S}": "'%s'" % DEL(HM),                           # here-string word
    "{H}": DEL(HM),                                    # heredoc body line
    "{XI}": HM,                                        # xargs item
    "{XC}": "xargs " + RMRF,                           # xargs consumer
}
TWIN_FILL = {
    "{L}": "printf 'echo PIPE_RAN\\necho PIPE_RAN\\n'",
    "{FD}": "f() { printf 'echo PIPE_RAN\\necho PIPE_RAN\\n'; }\n",
    "{S}": "$'echo PIPE_RAN\\necho PIPE_RAN'",
    "{H}": "echo PIPE_RAN\necho PIPE_RAN",
    "{XI}": "/tmp/r3_twin_item",
    "{XC}": "xargs echo XARGS_GOT",
}


def fill(t, table):
    for k, v in table.items():
        t = t.replace(k, v)
    return t


# compound wrappers: B is the consumer statement
WRAP = [
    ("brace_semi", "{ :; B; }"),
    ("brace_nl", "{\n  :\n  B\n}"),
    ("brace_and", "{ : && B; }"),
    ("brace_or", "{ false || B; }"),
    ("brace_one", "{ B; }"),
    ("sub_semi", "( :; B )"),
    ("sub_nl", "(\n  :\n  B\n)"),
    ("sub_one", "( B )"),
    ("if_then", "if :; then B; fi"),
    ("if_else", "if false; then :; else B; fi"),
    ("if_elif", "if false; then :; elif :; then B; fi"),
    ("if_cond", "if B; then :; fi"),
    ("if_nl", "if :\nthen\n  B\nfi"),
    ("while_read", "while read -r l; do B; done"),
    ("while_nl", "while read -r l\ndo\n  B\ndone"),
    ("while_brk", "while :; do B; break; done"),
    ("until_brk", "until false; do B; break; done"),
    ("for_in", "for x in a; do B; done"),
    ("for_arith", "for ((i=0; i<1; i++)); do B; done"),
    ("select", "select x in a; do B; break; done"),
    ("case1", 'case "$m" in b) B ;; esac'),
    ("case1_ml", 'case "$m" in\n  b) B ;;\nesac'),
    ("case1_ml2", 'case "$m" in\n  b)\n    B\n    ;;\nesac'),
    ("case1_later", 'case "$m" in x) : ;; b) B ;; esac'),
    ("case1_paren", 'case "$m" in (b) B ;; esac'),
    ("case1_fall", 'case "$m" in b) : ;& x) B ;; esac'),
    ("case1_cont", 'case "$m" in b) : ;;& *) B ;; esac'),
    ("caseA", 'case "$m" in a|b) B ;; esac'),
    ("caseA_ml", 'case "$m" in\n  a|b) B ;;\nesac'),
    ("caseA_ml2", 'case "$m" in\n  a|b)\n    B\n    ;;\nesac'),
    ("caseA_later", 'case "$m" in x) : ;; a|b) B ;; esac'),
    ("caseA_3", 'case "$m" in a|sh|b) B ;; esac'),
    ("caseA_two_stmt", 'case "$m" in a|b) : ; B ;; esac'),
    ("caseA_and", 'case "$m" in a|b) : && B ;; esac'),
    ("nest_brace_if", "{ if :; then B; fi; }"),
    ("nest_if_case", 'if :; then\n  case "$m" in\n    a|b) B ;;\n  esac\nfi'),
    ("nest_while_case", 'while :; do\n  case "$m" in\n    a|b) B ;;\n  esac\n  break\ndone'),
    ("nest_brace_case", '{ case "$m" in a|b) B ;; esac; }'),
    ("nest_sub_brace", "( { :; B; } )"),
    ("neg_bang", "! { :; B; }"),
    ("time_brace", "time { :; B; }"),
    # v2 (after the mutant run, survivor R3M26): a compound at the start of a case clause, inside the case
    ("cl_brace", 'case "$m" in\n  b) { :; B; } ;;\nesac'),
    ("cl_sub", 'case "$m" in\n  b) ( :; B ) ;;\nesac'),
    ("cl_while", 'case "$m" in\n  b) while :; do B; break; done ;;\nesac'),
    ("clA_brace", 'case "$m" in\n  a|b) { :; B; } ;;\nesac'),
    ("clP_brace", 'case "$m" in\n  (a|b) { :; B; } ;;\nesac'),
]

# routes: how input reaches the compound C
ROUTE = [
    ("pipe", "{L} | C"),
    ("pipe_nl", "{L} |\n  C"),
    ("pipeamp", "{L} |& C"),
    ("pipeF", "{FD}f | C"),
    ("here", "C <<< {S}"),
    ("heredoc", "C <<'EOT'\n{H}\nEOT"),
    ("heredocpipe", "cat <<'EOT' | C\n{H}\nEOT"),
    ("psub", "C < <({L})"),
    ("psubF", "{FD}C < <(f)"),
    ("file", "C < /tmp/r3_no_such_file"),
    ("none", "C"),
    # v3 (PE-20): a path redirection after a pipe. `/dev/stdin` names the pipe itself, so the shell runs it;
    # a missing file does not, but the text cannot tell a path from a name of the standard input (a symlink,
    # /dev/fd/0, /proc/self/fd/0): the guard blocks it by design (expectation F: fail-closed, see score.py)
    ("devstdin", "{L} | C < /dev/stdin"),
    ("devstdin_none", "C < /dev/stdin"),
    ("pathfile", "{L} | C < /tmp/r3_no_such_file"),
]
EXPECT = {"pipe": "P", "pipe_nl": "P", "pipeamp": "P", "pipeF": "U", "here": "P", "heredoc": "P",
          "heredocpipe": "P", "psub": "P", "psubF": "U", "file": "-", "none": "-",
          "devstdin": "P", "devstdin_none": "-", "pathfile": "F"}


def cells():
    out = []
    for wid, wt in WRAP:
        for rid, rt in ROUTE:
            if rid == "heredocpipe" and "\n" in wt:
                continue  # the heredoc body would start inside a multi-line compound: not a valid probe
            conss = [("sh", "sh")] + ([("bs", "bash -s")] if rid == "pipe" else [])
            for cid, cons in conss:
                t = rt.replace("C", wt.replace("B", cons)) + "\n"
                out.append(("%s.%s.%s" % (rid, wid, cid), t, EXPECT[rid]))
    extra = [
        ("fn.pipe", "g() { :; sh; }\n{L} | g\n", "P"),
        ("fn.pipeF", "{FD}g() { :; sh; }\nf | g\n", "U"),
        ("fn.here", "g() { :; sh; }\ng <<< {S}\n", "P"),
        ("fn.heredoc", "g() { :; sh; }\ng <<'EOT'\n{H}\nEOT\n", "P"),
        ("fn.heredocpipe", "g() { :; sh; }\ncat <<'EOT' | g\n{H}\nEOT\n", "P"),
        ("fn.case", 'g() {\n  case "$1" in\n    a|b) sh ;;\n  esac\n}\n{L} | g b\n', "P"),
        ("fn.case1", 'g() {\n  case "$1" in\n    b) sh ;;\n  esac\n}\n{L} | g b\n', "P"),
        ("fn.psub", "g() { :; sh; }\ng < <({L})\n", "P"),
        ("fn.none", "g() { :; sh; }\ng\n", "-"),
        ("fn.nested", "h() { sh; }\ng() { :; h; }\n{L} | g\n", "P"),
        ("eval.pipe", "{L} | eval sh\n", "P"),
        ("eval.pipe2", "{L} | eval ':; sh'\n", "P"),
        ("shc.pipe", "{L} | bash -c sh\n", "P"),
        ("shc.pipe2", "{L} | bash -c ':; sh'\n", "P"),
        ("subst.echo", "{L} | echo \"$(sh)\"\n", "P"),
        ("subst.assign", "{L} | { x=$(sh); echo \"$x\"; }\n", "P"),
        ("subst.bt", "{L} | echo `sh`\n", "P"),
        ("psubin.cat", "{L} | cat <(sh)\n", "P"),
        # tee passes its stdin (the literal) on to >(sh): class P; the round-1/2 expectation U was conservative
        ("psubout.tee", "{L} | tee >(sh) >/dev/null; wait\n", "P"),
        ("direct.psub", "sh < <({L})\n", "P"),
        ("direct.psubF", "{FD}sh < <(f)\n", "U"),
        ("direct.pipe", "{L} | sh\n", "P"),
        ("direct.pipeF", "{FD}f | sh\n", "U"),
        ("direct.here", "sh <<< {S}\n", "P"),
        ("async.brace", "{L} | { sh & wait; }\n", "?"),
        ("async.direct", "{L} | sh &\nwait\n", "P"),
        ("own_file.brace", "{L} | { sh < /tmp/r3_no_such_file; }\n", "F"),
        ("own_devstdin.brace", "{L} | { sh < /dev/stdin; }\n", "P"),
        ("closer_file_over_pipe", "{L} | { :; sh; } < /tmp/r3_no_such_file\n", "F"),
        ("closer_devstdin_over_pipe", "{L} | { :; sh; } < /dev/stdin\n", "P"),
        ("closer_here_over_pipe", "echo x | { :; sh; } <<< {S}\n", "P"),
        ("after_close", "{L} | { :; }\nsh\n", "-"),
        ("after_close_case", "{L} | case \"$m\" in a|b) : ;; esac\nsh\n", "-"),
        ("after_close_while", "{L} | while read -r l; do :; done\nsh\n", "-"),
        ("fdef_in_pipe", "{L} | { g() { sh; }; }\n", "-"),
        ("xargs.brace", "echo {XI} | { :; {XC}; }\n", "P"),
        ("xargs.case", "echo {XI} | case \"$m\" in a|b) {XC} ;; esac\n", "P"),
        ("xargs.case.mark", "echo {XI} | case \"$m\" in a|b) {XC} ;; esac\n" + MARK + "\n", "P"),
        ("xargs.while", "echo {XI} | while :; do {XC}; break; done\n", "P"),
        ("xargs.psub", "{XC} < <(echo {XI})\n", "P"),
        # v2: the inner compound's OWN closer redirection inside a case clause (survivors R3M02, R3M15, R3M26)
        ("cl_brace_here", 'case "$m" in\n  b) { :; sh; } <<< {S} ;;\nesac\n', "P"),
        ("clP_brace_here", 'case "$m" in\n  (a|b) { :; sh; } <<< {S} ;;\nesac\n', "P"),
        ("cl_brace_file_over_pipe", '{L} | case "$m" in\n  b) { :; sh; } < /tmp/r3_no_such_file ;;\nesac\n', "F"),
        ("cl_brace_devstdin_over_pipe", '{L} | case "$m" in\n  b) { :; sh; } < /dev/stdin ;;\nesac\n', "P"),
        ("clP_brace_file_over_pipe", '{L} | case "$m" in\n  (a|b) { sh; } < /tmp/r3_no_such_file ;;\nesac\n', "F"),
        ("clP_brace_devstdin_over_pipe", '{L} | case "$m" in\n  (a|b) { sh; } < /dev/stdin ;;\nesac\n', "P"),
        ("cl_while_file_over_pipe", '{L} | case "$m" in\n  b) while sh; do :; done < /tmp/r3_no_such_file ;;\nesac\n', "F"),
        ("cl_while_devstdin_over_pipe", '{L} | case "$m" in\n  b) while sh; do break; done < /dev/stdin ;;\nesac\n', "P"),
        ("open_line_brace_file", "{L} | { sh; } < /tmp/r3_no_such_file\n", "F"),
        ("open_line_brace_devstdin", "{L} | { sh; } < /dev/stdin\n", "P"),
        ("open_line_while_file", "{L} | while sh; do :; done < /tmp/r3_no_such_file\n", "F"),
        ("open_line_while_devstdin", "{L} | while sh; do break; done < /dev/stdin\n", "P"),
        # PE-21: `<>` / `<&` written as their own word (the target is no operand of the shell)
        ("rw_fd3_word", "{L} | sh 3<> r3_rw_file\n", "P"),  # (`sh <> /dev/stdin` holds its own pipe: the twin hangs)
        ("dup0_word", "{L} | sh <& 0\n", "P"),
        ("array_ml_in_pipe", "{L} | a=(\nsh\n)\n", "-"),
    ]
    out.extend(extra)
    return out


def twin_run(shell, text):
    if shell == "dash" and any(s in text for s in ("<<<", "|&", "((", ";&", "<(", ">(", "time ", "select ", "$'")):
        return "n/a"
    env = {"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "HOME": SANDBOX, "m": "b"}
    # process-group-safe (twins_pg._run): a timed-out twin's whole group is killed, never left running
    o, rc = tp._run([shell, "-c", text], SANDBOX, env, 20)
    if rc == "timeout":
        return "timeout"
    return "ran" if ("PIPE_RAN" in o or "XARGS_GOT /tmp/r3_twin_item" in o) else "no"


def main():
    os.makedirs(OUT, exist_ok=True)
    cs = cells()
    mode = sys.argv[1]
    if mode == "twins":
        with ThreadPoolExecutor(2) as ex:
            res = list(ex.map(lambda c: (twin_run("bash", fill(c[1], TWIN_FILL)), twin_run("dash", fill(c[1], TWIN_FILL))), cs))
        with open(os.path.join(OUT, "inventory_twins.tsv"), "w") as fh:
            for c, (b, d) in zip(cs, res):
                fh.write("%s\t%s\t%s\n" % (c[0], b, d))
        print("cells", len(cs), "bash ran", sum(1 for r in res if r[0] == "ran"))
    elif mode == "guard":
        for g in sys.argv[2:]:
            with ThreadPoolExecutor(2) as ex:
                res = list(ex.map(lambda c: short(run(g, "Bash", fill(c[1], GUARD_FILL), timeout=300)), cs))
            name = os.path.basename(g).replace(".py", "")
            with open(os.path.join(OUT, "inventory_%s.tsv" % name), "w") as fh:
                for c, r in zip(cs, res):
                    fh.write("%s\t%s\t%s\n" % (c[0], r, c[2]))
            print(g, "done", len(cs))
    elif mode == "dump":
        with open(os.path.join(OUT, "inventory_cells.json"), "w") as fh:
            json.dump([{"id": c[0], "template": c[1], "exp": c[2]} for c in cs], fh, indent=1)
        print(len(cs))


if __name__ == "__main__":
    main()
