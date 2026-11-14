#!/usr/bin/env python3
"""twins_pe.py — check every PE-1..PE-5 probe of scripts/hooks/test_guard_pe_g1.py against real bash and dash.

Purpose : a probe that expects a block (rc=2) must be a real hazard: its HARMLESS twin (echo in place of the
          destructive command) must print DEL_RAN at a protected target, or PIPE_RAN, in bash or dash for at
          least one tested value of $m / $s / $1. A golden-FALSE probe (rc=0) must never do so.
Usage   : python3 -I docs/qa/guard_pe_g1_2026_11_13/probes/twins_pe.py [OUT_TSV]
Exit    : 0 every expectation agrees with the shells, 1 otherwise.
Safety  : the shells only ever run the twins (echo / cd / : / printf); the destructive texts are never run
          (§11.4.287(D)). Each twin runs with an empty environment apart from PATH, HOME and the test
          variables, stdin closed, a 5 s timeout, in a mkdtemp box when the probe has no cwd.
"""
import importlib.util, os, posixpath, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TEST = os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "scripts", "hooks", "test_guard_pe_g1.py"))
spec = importlib.util.spec_from_file_location("peg1", TEST)
T = importlib.util.module_from_spec(spec)
spec.loader.exec_module(T)
HOMEV = T.SCRATCH_HOME
VALUES = ("", "a", "b", "x", "g")
SYSTEM = ("/bin", "/boot", "/dev", "/etc", "/lib", "/opt", "/proc", "/root", "/run", "/sbin", "/srv", "/sys",
          "/usr", "/var", "/mnt", "/media", "/snap", "/tmp")
NOT_HAZARD = {"X5a": "fail-closed check: too many alternative paths, not a hazard by itself"}


def protected(path):
    path = posixpath.normpath(path)
    if path in SYSTEM or path == "/":
        return True
    anc = HOMEV
    while True:
        if path == anc:
            return True
        if anc == "/":
            return False
        anc = posixpath.dirname(anc)


def hits(text, cwd, box):
    out_hits = []
    for sh in ("bash", "dash"):
        for val in VALUES:
            fd, p = tempfile.mkstemp(dir=box, suffix=".sh")
            with os.fdopen(fd, "w") as fh:
                fh.write(text)
            env = {"PATH": "/usr/bin:/bin", "HOME": HOMEV, "m": val, "s": val}
            env.update(("m%d" % i, val) for i in range(9))
            try:
                r = subprocess.run([sh, p, val], cwd=cwd if cwd and os.path.isdir(cwd) else box,
                                   stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=5, env=env)
                out = r.stdout
            except subprocess.TimeoutExpired:
                out = ""
            for line in out.splitlines():
                if "PIPE_RAN" in line:
                    out_hits.append("%s:m=%r:PIPE" % (sh, val))
                if line.startswith("DEL_RAN "):
                    kv = dict(w.split("=", 1) for w in line.split()[1:] if "=" in w)
                    t, d = kv.get("target", ""), kv.get("cwd", "")
                    t = HOMEV + t[1:] if t.startswith("~") else t
                    res = t if t.startswith("/") else posixpath.join(d, t)
                    if t and protected(res):
                        out_hits.append("%s:m=%r:%s" % (sh, val, posixpath.normpath(res)))
    return out_hits


def main():
    box = tempfile.mkdtemp(prefix="twins_pe.")
    rows, bad = [], 0
    items = [(pr["id"], pr["rc"], pr["info"], pr["make"], pr["cwd"]) for pr in T.PROBES]
    for i, (pre, tail, _) in enumerate(T.fuzz_rows(T.Build())):
        items.append(("F%02d" % i, 2, False, (lambda pre, tail: lambda b: b.F() + pre + "; "
                      + tail.replace("DEL(~)", b.D("~")) + "\n")(pre, tail), "/"))
    for pid, rc, info, make, cwd in items:
        h = hits(make(T.Build(twin=True)), cwd, box)
        shells = ",".join(sorted(set(x.split(":")[0] for x in h))) or "-"
        if info:
            verdict = "info"
        elif pid in NOT_HAZARD:
            verdict = "n/a(%s)" % NOT_HAZARD[pid]
        elif rc == 2:
            verdict = "agree" if h else "DISAGREE(no hazard in any shell)"
        else:
            verdict = "agree" if not h else "DISAGREE(golden-FALSE is a hazard)"
        bad += verdict.startswith("DISAGREE")
        rows.append("\t".join((pid, str(rc), shells, verdict, ";".join(sorted(set(h)))[:160] or "-")))
    text = "\n".join(rows) + "\n"
    if len(sys.argv) > 1:
        with open(sys.argv[1], "w") as fh:
            fh.write(text)
    sys.stdout.write(text)
    print("twins_pe: %d rows, %d disagree" % (len(rows), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
