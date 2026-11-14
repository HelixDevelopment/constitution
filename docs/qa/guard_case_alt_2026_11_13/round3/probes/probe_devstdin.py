"""probe_devstdin.py - round-3 fixer, PE-20: a consumer's own `< path` that names its standard input.

Usage: python3 -I probe_devstdin.py SANDBOX GUARD...   (GUARD: base, r2, fix, or a path to a guard copy)
Each row is a template with {L} (the producer) and {D} (the path). The guard gets {L} = `echo '<protected
delete>'`; the TWIN gets {L} = `echo 'echo PIPE_RAN'` and is run by bash and dash (5 s timeout, stdin /dev/null,
cwd in SANDBOX, run in its own process group that is killed on a timeout, twins_pg.py); `ran` when the output
holds PIPE_RAN, `no` otherwise, `err` on rc 2 with nothing printed (a syntax error, or in dash a redirection
that fails: dash exits 2 when it cannot open the file). Payloads are assembled in Python (h.py) and sent to the
guard as JSON on stdin; only the harmless twin is run by a shell. A symlink to /dev/stdin is created in SANDBOX
for the `LNK` rows.
Control needles: row `ctl_pipe` (`{L} | sh`) must be `ran` in both shells, row `ctl_none` (`sh < {NX}`, nothing
piped) must not run (`no`, or `err` where the shell exits 2 on the missing file); otherwise the script prints
BLIND and exits 2.
Output: id, path, bash, dash, one verdict per guard, template.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from h import run, short, DEL, HM  # noqa: E402
import twins_pg as tp  # noqa: E402

NX = "/nonexistent/casealt-r3-input"
PATHS = ["/dev/stdin", "/dev/fd/0", "/proc/self/fd/0", "LNK", "/dev/fd/3", NX]
SHAPES = [
    ("sh", "{L} | sh < {D}\n"),
    ("bash_s", "{L} | bash -s < {D}\n"),
    ("brace_closer", "{L} | {{ :; sh; }} < {D}\n"),
    ("brace_inner", "{L} | {{ :; sh < {D}; }}\n"),
    ("sub_closer", "{L} | ( :; sh ) < {D}\n"),
    ("while_closer", "{L} | while :; do sh; break; done < {D}\n"),
    ("if_closer", "{L} | if :; then sh; fi < {D}\n"),
    ("case_arm", '{L} | case "$m" in\n  *) sh < {D} ;;\nesac\n'),
    ("case_alt_arm", '{L} | case "$m" in\n  a|*) sh < {D} ;;\nesac\n'),
    ("case_closer", '{L} | case "$m" in\n  *) sh ;;\nesac < {D}\n'),
    ("rw", "{L} | sh <> {D}\n"),
    ("here_then_path", "{L} | sh <<< 'echo hi' < {D}\n"),
    ("path_then_here", "{L} | sh < {D} <<< 'echo hi'\n"),
    ("func", "g() {{ sh < {D}; }}\n{L} | g\n"),
    ("hdoc", "cat <<'E' | sh < {D}\n{C}\nE\n"),
    ("herestr", "sh <<< '{C}' < {D}\n"),
    ("dsub", '{L} | echo "$(sh < {D})"\n'),
    ("xargs", "{X} | xargs rm -rf < {D}\n"),
]


def twin_run(shell, text, cwd):
    # process-group-safe (twins_pg._run): a timed-out twin's whole group is killed, never left running
    env = {"PATH": "/usr/bin:/bin", "HOME": cwd, "LANG": "C.UTF-8"}
    out, rc = tp._run([shell, "-c", text], cwd, env, 5)
    if rc == "timeout":
        return "timeout"
    if "PIPE_RAN" in out or "XARGS_GOT" in out:
        return "ran"
    if rc == 2 and not out:
        return "err"
    return "no"


def fill(tpl, d, twin):
    if twin:
        return tpl.format(L="echo 'echo PIPE_RAN'", D=d, C="echo PIPE_RAN", X="echo XARGS_GOT").replace(
            "xargs rm -rf", "xargs echo")
    return tpl.format(L="echo '%s'" % DEL(HM), D=d, C=DEL(HM), X="echo %s" % HM)


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    box = sys.argv[1]
    guards = sys.argv[2:]
    os.makedirs(box, exist_ok=True)
    lnk = os.path.join(box, "stdin_link")
    if not os.path.islink(lnk):
        os.symlink("/dev/stdin", lnk)
    for sh in ("bash", "dash"):
        pos, neg = twin_run(sh, "echo 'echo PIPE_RAN' | sh\n", box), twin_run(sh, "sh < %s\n" % NX, box)
        if pos != "ran" or neg not in ("no", "err"):
            print("BLIND: a control needle failed in %s (pipe: %s, missing file: %s)" % (sh, pos, neg))
            return 2
        print("control %s: `{L} | sh` -> %s, `sh < NX` -> %s" % (sh, pos, neg))
    print("controls ok: `{L} | sh` ran and `sh < NX` did not, in bash and dash")
    print("\t".join(["id", "path", "bash", "dash"] + guards + ["template"]))
    for name, tpl in SHAPES:
        for d in PATHS:
            dd = lnk if d == "LNK" else d
            twin = fill(tpl, dd, True)
            text = fill(tpl, dd, False)
            tw = [twin_run(sh, twin, box) for sh in ("bash", "dash")]
            vs = [short(run(g, "Bash", text)) for g in guards]
            print("\t".join([name, d] + tw + vs + [repr(tpl)]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
