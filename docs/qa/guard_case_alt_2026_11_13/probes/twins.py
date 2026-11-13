#!/usr/bin/env python3
"""twins.py — run HARMLESS twins of the case-alternation probes in real bash and dash (round 2).

Purpose : check the guard's expectations against what real shells do. Every probe in
          scripts/hooks/test_guard_case_alternation.py has a twin (Build(twin=True)) in which the
          destructive command is replaced by an echo: `f|sh` prints PIPE_RAN when the pipe really runs
          a command in a shell, and a delete prints `DEL_RAN cwd=<dir> target=<t>` where it would act.
          Part 1 runs every probe twin; part 2 is a differential fuzz: spoof constructs x tails, judged by
          the guard before the fix (BASE) and after it (NEW), each combination's twin run in the shells.
Oracle  : a twin that prints PIPE_RAN, or DEL_RAN with a protected resolved target, in bash or dash for
          ANY tested value of $m / $s / $1 means the real text is dangerous: the NEW guard must block it
          (exit 2). A fuzz combination BASE blocks and NEW allows is a finding unless no tested value
          makes its twin print anything (the pipe or delete never runs).
Usage   : python3 -I twins.py TEST_FILE BASE_GUARD NEW_GUARD SANDBOX_PARENT OUT_JSON
          TWINS_JOBS=<n> guard processes in parallel (default 3)
Safety  : twins only echo; they run in env -i style (PATH, HOME=/home/casealt-user, m, s), stdin
          /dev/null, a 5 s timeout, cwd inside a fresh mkdtemp sandbox (or the probe's own cwd for an
          echo-only twin). Destructive texts exist only as strings sent to the guard as JSON on stdin
          (§11.4.287(D)); they are never written to a file or given to a shell. The sandbox is kept.
Exit    : 0 no finding, 1 at least one finding, 2 usage or setup error. A finding is a dangerous twin the
          NEW guard allows while BASE blocks it, or a dangerous probe twin that is not an INFO probe.
          Dangerous texts BOTH guards allow, and INFO probes, are reported as PRE-EXISTING (no exit 1):
          they are not caused by this change and are filed separately.
Evidence: gate-logic class (§11.4.289(C)(2)) for the guard verdicts; the shell runs are fixture-input
          runs of real bash/dash on harmless texts.
"""
import concurrent.futures
import importlib.util
import json
import os
import posixpath
import subprocess
import sys
import tempfile

VALUES = ("", "a", "b", "c", "cd", "sh", "g", "x")
SHELLS = ("bash", "dash")
SYSTEM = ("/bin", "/boot", "/dev", "/etc", "/lib", "/lib32", "/lib64", "/libx32", "/opt", "/proc", "/root",
          "/run", "/sbin", "/srv", "/sys", "/usr", "/var", "/mnt", "/media", "/snap", "/tmp")


def load(path):
    spec = importlib.util.spec_from_file_location("casealt_tests", path)
    assert spec is not None and spec.loader is not None, "cannot load %s" % path
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def protected(path, home):
    path = posixpath.normpath(path)
    if path in SYSTEM or path == "/":
        return True
    anc = home
    while True:
        if path == anc:
            return True
        if anc == "/":
            return False
        anc = posixpath.dirname(anc)


def shell_run(sh, text, cwd, val, box, home):
    fd, path = tempfile.mkstemp(dir=box, suffix=".sh")
    with os.fdopen(fd, "w") as fh:
        fh.write(text)
    env = {"PATH": "/usr/bin:/bin", "HOME": home, "m": val, "s": val}
    try:
        p = subprocess.run([sh, path, val], cwd=cwd, env=env, stdin=subprocess.DEVNULL, capture_output=True,
                           text=True, timeout=5)
        out, rc = p.stdout, p.returncode
    except subprocess.TimeoutExpired:
        out, rc = "", "timeout"
    hits = []
    for line in out.splitlines():
        if "PIPE_RAN" in line:
            hits.append("PIPE_RAN")
        if line.startswith("DEL_RAN "):
            kv = dict(w.split("=", 1) for w in line.split()[1:] if "=" in w)
            t, d = kv.get("target", ""), kv.get("cwd") or str(cwd)
            t = home + t[1:] if t.startswith("~") else t
            res = t if t.startswith("/") else posixpath.join(d, t)
            if protected(res, home):
                hits.append("DEL_RAN:" + posixpath.normpath(res))
    return rc, hits


def syntax_ok(sh, text, box):
    fd, path = tempfile.mkstemp(dir=box, suffix=".sh")
    with os.fdopen(fd, "w") as fh:
        fh.write(text)
    p = subprocess.run([sh, "-n", path], env={"PATH": "/usr/bin:/bin"}, stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=5)
    return p.returncode == 0


def dangerous(text, cwd, box, home):
    """(dangerous?, detail): run the twin for every value in both shells."""
    det = []
    for sh in SHELLS:
        for val in VALUES:
            _rc, hits = shell_run(sh, text, cwd, val, box, home)
            if hits:
                det.append("%s m=%r %s" % (sh, val, ",".join(sorted(set(hits)))))
    return bool(det), det


def guard(path, mod, text, tool, cwd):
    pl = mod.payload(text, tool, cwd)
    p = subprocess.run([sys.executable, "-I", path], input=json.dumps(pl), capture_output=True, text=True,
                       env={"PATH": "/usr/bin:/bin", "HOME": mod.SCRATCH_HOME}, timeout=300)
    return p.returncode, mod.classes(p.stderr)


FUZZ_PREFIX = [
    "echo ${x:-$(:);;#}", "echo ${x:-$(:);&#}", "echo ${x:-`:`;;#}", "echo ${x:-<(:);;#}", "echo $[0;;#]",
    "(( 1;;#))", "((1\ncase x in #))", "a=( x;;# )", "( : )#;;", "echo \\;#;;", "x=$(#;;\n)",
    'echo "${x:-$(echo ";;")}"', "case x in", "echo case x in", "#x \\\ncase x in", "echo 'q\\\ncase x in'",
    "cat <<< 'case x in'", "cat <<'E'\ncase x in\nE", 'case "$m" in a) : ;;', 'case "$m" in a) : ;; esac',
    "esac", "echo ;;", "if :; then", "{", "(", "eval '", "echo ${x:-$(:)\ncase } in", "case x in a) :",
    'case "$m" in a|b)', ": $(( 1 ))", "echo $((1)) ;;",
]
FUZZ_TAIL = ["f|sh", "f|cat|sh", "f | sh", "a|sh|bash) f|sh ;;\nesac", "sh|bash) : ;;\nesac\nf|sh",
             "a|cd|b) : ;; esac\nDEL(home)", "cd|b) : ;; esac\nDEL(home)", "DEL(~)"]
FUZZ_SEP = ["\n", " ", "; "]


def main():
    if len(sys.argv) != 6:
        print(__doc__)
        return 2
    test, base, new, parent, out = sys.argv[1:]
    mod = load(test)
    os.makedirs(parent, exist_ok=True)
    root = tempfile.mkdtemp(prefix="twins.", dir=parent)
    box = os.path.join(root, "files")
    work = os.path.join(root, "w", "d1", "d2")
    os.makedirs(box)
    os.makedirs(work)
    home = mod.SCRATCH_HOME
    jobs = max(1, int(os.environ.get("TWINS_JOBS", "3")))
    findings, preexisting, rows = [], [], []

    # part 1: every probe twin
    keys = []
    for pr in mod.PROBES:
        for tool in pr["tools"]:
            keys.append((pr["make"](mod.Build()), tool, pr["cwd"] if tool == "Bash" else None))
    with concurrent.futures.ThreadPoolExecutor(jobs) as ex:
        verdict = dict(zip(keys, ex.map(lambda k: guard(new, mod, *k), keys)))
    for pr in mod.PROBES:
        twin = pr["make"](mod.Build(twin=True))
        for tool in pr["tools"]:
            cwd = (pr["cwd"] or work) if tool == "Bash" else work
            dang, det = dangerous(twin, cwd, box, home)
            rc, cls = verdict[(pr["make"](mod.Build()), tool, pr["cwd"] if tool == "Bash" else None)]
            row = dict(id=pr["id"], tool=tool, guard_rc=rc, guard_classes=cls, dangerous=dang, detail=det,
                       bash_syntax=syntax_ok("bash", twin, box), dash_syntax=syntax_ok("dash", twin, box),
                       expected_rc=pr["rc"], info=pr["info"])
            rows.append(row)
            if dang and rc != 2:
                (preexisting if pr["info"] else findings).append(
                    "PROBE %s/%s: twin dangerous (%s) but NEW guard rc=%d" % (pr["id"], tool, det, rc))
            if pr["rc"] == 0 and not row["bash_syntax"]:
                findings.append("PROBE %s/%s: expected-allowed text is not valid bash" % (pr["id"], tool))

    # part 2: differential fuzz
    b_real, b_twin = mod.Build(), mod.Build(twin=True)
    combos = []
    for pre in FUZZ_PREFIX:
        for sep in FUZZ_SEP:
            for tail in FUZZ_TAIL:
                real = b_real.F() + pre + sep + tail.replace("DEL(home)", b_real.D("home")).replace(
                    "DEL(~)", b_real.D("~")) + "\n"
                twin = b_twin.F() + pre + sep + tail.replace("DEL(home)", b_twin.D("home")).replace(
                    "DEL(~)", b_twin.D("~")) + "\n"
                combos.append((pre, sep, tail, real, twin))
    gkeys = [(g, c[3]) for c in combos for g in (base, new)]
    with concurrent.futures.ThreadPoolExecutor(jobs) as ex:
        gv = dict(zip(gkeys, ex.map(lambda k: guard(k[0], mod, k[1], "Bash", "/"), gkeys)))
    base_block = new_block = new_block_base_allow = 0
    base_block_new_allow, allowed_dangerous = [], []
    for prefix, sep, tail, real, twin in combos:
        rb, rn = gv[(base, real)][0], gv[(new, real)][0]
        base_block += rb == 2
        new_block += rn == 2
        new_block_base_allow += rn == 2 and rb != 2
        if rn != 2:
            dang, det = dangerous(twin, "/", box, home)
            rec = dict(prefix=prefix, sep=sep, tail=tail, base_rc=rb, new_rc=rn, dangerous=dang, detail=det)
            if rb == 2:
                base_block_new_allow.append(rec)
                if dang:
                    findings.append("FUZZ base-block/new-allow AND dangerous: %r" % rec)
            if dang:
                allowed_dangerous.append(rec)
                if rb != 2:
                    preexisting.append("FUZZ allowed by BOTH and dangerous: %r" % rec)
    fuzz = dict(total=len(combos), base_block=base_block, new_block=new_block,
                base_block_new_allow=base_block_new_allow, new_block_base_allow=new_block_base_allow,
                allowed_dangerous=allowed_dangerous)
    report = dict(sandbox=root, probes=rows, fuzz=fuzz, findings=findings, preexisting=preexisting)
    with open(out, "w") as fh:
        json.dump(report, fh, indent=1)
    print("probe twins: %d rows, dangerous=%d" % (len(rows), sum(r["dangerous"] for r in rows)))
    print("fuzz: %d combos, base blocks %d, new blocks %d, base-block/new-allow %d (dangerous %d), "
          "new-block/base-allow %d, allowed-and-dangerous %d" % (
              len(combos), base_block, new_block, len(base_block_new_allow),
              sum(r["dangerous"] for r in base_block_new_allow), new_block_base_allow, len(allowed_dangerous)))
    for f in preexisting:
        print("PRE-EXISTING " + f[:400])
    for f in findings:
        print("FINDING " + f)
    print("findings=%d pre-existing=%d" % (len(findings), len(preexisting)))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
