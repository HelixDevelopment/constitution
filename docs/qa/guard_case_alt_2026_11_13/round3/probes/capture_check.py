"""capture_check.py - round-3 fixer: a second oracle for the allowed rows whose twin sends a shell's output where
the round-2 twin runner cannot see it (`$( )`, a backtick, `>( )`, `> file`; listed by twin_timeouts.py).

The runner judges a twin by what it PRINTS (`PIPE_RAN`, `DEL_RAN ...`). When the shell's output is captured, a
printed needle is lost. Here every needle COMMAND in the twin (`echo PIPE_RAN`, `echo DEL_RAN ...` up to the end
of its line) is replaced by `: > MARK` (MARK is an absolute path in a fresh sandbox), and the twin is run with
the round-2 runner's own shell_run() in bash and dash for every value; a run "reached" the needle when MARK
exists afterwards, whatever happened to the output. Rows whose twin holds no needle command carry no dangerous
code at all (their guard text was checked to be harmless as well, see the README).

Usage: python3 -I capture_check.py TEST_FILE TWINS_PY SANDBOX_PARENT ID/TOOL...
Control needles (run first): a plain pipe into sh and the same pipe captured by `x=$( )` and by `tee >(sh)` must
create MARK; the literal printed without a shell must not. A failed control prints BLIND and exits 2.
Prints one line per row: id/tool, needles replaced, and the shells/values whose run created MARK. Exit 0 when the
controls pass (the rows are reported, not judged here).
"""
import importlib.util
import os
import re
import sys
import tempfile


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise SystemExit(2)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


NEEDLE = re.compile(r"echo PIPE_RAN|echo DEL_RAN[^\n']*")


def main():
    if len(sys.argv) < 5:
        print(__doc__)
        return 2
    test, twins_py, parent = sys.argv[1:4]
    want = sys.argv[4:]
    mod = load("casealt_tests", test)
    tw = load("twins_r2", twins_py)
    os.makedirs(parent, exist_ok=True)
    root = tempfile.mkdtemp(prefix="capturecheck.", dir=parent)
    box = os.path.join(root, "files")
    work = os.path.join(root, "w", "d1", "d2")
    os.makedirs(box)
    os.makedirs(work)
    mark = os.path.join(box, "MARK_RAN")
    if not re.fullmatch(r"[A-Za-z0-9_./-]+", mark):
        print("BLIND: the sandbox path has characters the marker command cannot carry: %r" % mark)
        return 2
    home = mod.SCRATCH_HOME

    def reached(text, sh, cwd, val):
        if os.path.exists(mark):
            os.remove(mark)
        tw.shell_run(sh, text, cwd, val, box, home)
        hit = os.path.exists(mark)
        if hit:
            os.remove(mark)
        return hit

    def marked(text):
        return NEEDLE.subn(": > " + mark, text)

    controls = [
        ("pipe into sh", "echo 'echo PIPE_RAN' | sh\n", True),
        ("captured by $( )", "x=$(echo 'echo PIPE_RAN' | sh)\n", True),
        ("into tee >(sh)", "echo 'echo PIPE_RAN' | tee >(sh) >/dev/null; wait\n", True),
        ("printed, no shell", "echo 'echo PIPE_RAN'\n", False),
    ]
    for name, text, expect in controls:
        t, n = marked(text)
        shells = ["bash"] if ">(" in text else tw.SHELLS
        got = [reached(t, sh, work, "") for sh in shells]
        if n != 1 or any(g != expect for g in got):
            print("BLIND: control %r gave %r (needles %d, expected %r)" % (name, got, n, expect))
            return 2
    print("controls ok: pipe, $( ) capture and tee >(sh) create the marker; a printed literal does not")
    probes = {pr["id"]: pr for pr in mod.PROBES}
    for item in want:
        pid, tool = item.split("/")
        pr = probes[pid]
        twin = pr["make"](mod.Build(twin=True))
        t, n = marked(twin)
        cwd = (pr["cwd"] or work) if tool == "Bash" else work
        hits = []
        if n:
            for sh in tw.SHELLS:
                for val in tw.VALUES:
                    if reached(t, sh, cwd, val):
                        hits.append("%s:%s" % (sh, val if val else "''"))
        print("%s\tneedles=%d\treached=%s" % (item, n, ",".join(hits) if hits else ("none" if n else "n/a")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
