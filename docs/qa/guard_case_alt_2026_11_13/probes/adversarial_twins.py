#!/usr/bin/env python3
"""adversarial_twins.py — run chosen rows of the adversarial table in real bash and dash with fake shells.

Purpose : the rows of probes/adversarial.py that this change turns from block into allow contain no
          destructive command, only `echo` arms. If any `|` in them were a real pipe, a shell named after
          the bar (`sh`, `bash`, `dash`) would run. Each text runs with PATH set to a sandbox directory in
          which `sh`, `bash`, `dash` and `cat` are fake programs that print PIPE_RAN; a row is DANGEROUS
          when any run prints PIPE_RAN. Every row runs for several values of $s and $a.
Usage   : python3 -I adversarial_twins.py ADVERSARIAL_PY SANDBOX_PARENT ROW [ROW ...]   (rows are 1-based)
Safety  : the texts are read from ADVERSARIAL_PY's probe list (no guard is run); the shells get only PATH,
          s and a, stdin /dev/null, a 5 s timeout, and the sandbox as working directory. The fake programs
          only print. Nothing is deleted; the sandbox is kept.
Exit    : 0 no dangerous row, 1 at least one, 2 usage error.
Evidence: gate-logic class (§11.4.289(C)(2)): it shows what real shells do with these texts.
"""
import os
import subprocess
import sys
import tempfile

if len(sys.argv) < 4:
    print(__doc__)
    sys.exit(2)
adv, parent, rows = sys.argv[1], sys.argv[2], [int(r) for r in sys.argv[3:]]
src = open(adv, encoding="utf-8").read()
start = src.index("RM, RF, HM = ")
end = src.index("\n]\n", start) + 3
ns = {}
exec(src[start:end], ns)  # the constant and probe-list block only: string literals, no calls
P = ns["P"]
box = tempfile.mkdtemp(prefix="advtwins.", dir=parent)
fake = os.path.join(box, "bin")
os.mkdir(fake)
for name in ("sh", "bash", "dash", "cat"):
    p = os.path.join(fake, name)
    with open(p, "w", encoding="utf-8") as fh:
        fh.write("#!/bin/dash\necho PIPE_RAN\n")
    os.chmod(p, 0o755)
VALUES = [("", ""), ("a", "x"), ("y", "x"), ("sh", "x"), ("bash", "x"), ("dash", "x"), ("ESAC", "x"), ("x", "")]
bad = 0
print("sandbox %s" % box)
for r in rows:
    label, text = P[r - 1]
    hits = []
    for shell in ("/bin/bash", "/bin/dash"):
        for s, a in VALUES:
            p = subprocess.run([shell, "-c", text], capture_output=True, text=True, timeout=5, cwd=box,
                               stdin=subprocess.DEVNULL, env={"PATH": fake, "s": s, "a": a})
            if "PIPE_RAN" in p.stdout or "PIPE_RAN" in p.stderr:
                hits.append("%s s=%r a=%r" % (shell.rsplit("/", 1)[1], s, a))
    bad += bool(hits)
    print("row %d | %s | %s" % (r, label, ("DANGEROUS " + "; ".join(hits)) if hits else "no pipe ran in bash or dash"))
sys.exit(1 if bad else 0)
