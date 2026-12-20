#!/usr/bin/env python3
"""Reviewer-authored mutants for precheck_pack_run.py (dynlim_r1 review).

Runs the author's test (scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py) unchanged on disk: this
wrapper reads its source, adds the reviewer's entries to its _SRC_MUTS table, and execs it with __file__ set to the
real path, so HERE/LIB/SRC_PATH resolve exactly as in a normal run. Each mutant runs in its own child process with
HC_MUT=<id>; the test's own anchor check (count == 1, else exit 2) applies. rc 1 = KILLED, 0 = SURVIVED, 2 = BROKEN.
Usage: rev_mutants_py.py <repo> <outdir> <home>          (driver)
       rev_mutants_py.py --child <repo>                  (one run; HC_MUT from env)
"""
import os, subprocess, sys, time

REV = {
 "RV-P4": ("SRC_PATH", '            if v != "max":\n', '            if v not in ("max", ""):\n'),
 "RV-P14": ("SRC_PATH", "            if cg is not None:\n", "            if cg:\n"),

 "D-P20": ("SRC_PATH", 'if any(seg in (".", "..") for seg in rel.split("/")):', 'if False:'),
 "D-P21": ("SRC_PATH", 'if any(seg in (".", "..") for seg in rel.split("/")):', 'if any(seg == ".." for seg in rel.split("/")):'),
 "D-P22": ("SRC_PATH", '    except FileNotFoundError as exc:\n        raise FileNotFoundError(f"{d}: own cgroup level', '    except FileNotFoundError as exc:\n        return None\n        raise FileNotFoundError(f"{d}: own cgroup level'),
 "D-P23": ("SRC_PATH", '    if not stat.S_ISDIR(own.st_mode):\n', '    if False:\n'),
 "D-P24": ("SRC_PATH", "lim = int(v) // 1024 if lim is None else min(lim, int(v) // 1024)", "lim = int(v) // 1024 if not lim else min(lim, int(v) // 1024)"),
 "D-P25": ("SRC_PATH", "lim = int(v) // 1024 if lim is None else min(lim, int(v) // 1024)", "lim = int(v) // 1024 if lim is None else max(lim, int(v) // 1024)"),
 "D-P26": ("SRC_PATH", "v = fh.read().strip()", "v = fh.read()"),
 "D-P27": ("SRC_PATH", 'if not v.isdigit() or len(v) > 18:', 'if not v.lstrip("-").isdigit() or len(v) > 18:'),
 "D-P28": ("SRC_PATH", "            if cg is not None:\n", "            if cg is not None and cg > 0:\n"),
 "D-P29": ("SRC_PATH", "                mem_total_kb = min(mem_total_kb, cg)\n", "                mem_total_kb = max(mem_total_kb, cg)\n"),
 "D-P30": ("SRC_PATH", '            if v != "max":\n', '            if v != "max" and v != "0":\n'),
 "D-P31": ("SRC_PATH", 'for f in ("memory.max", "memory.high"):', 'for f in ("memory.high", "memory.max"):\n            if False:\n                pass\n        for f in ("memory.max",):'),
}


def child(repo):
    test = os.path.join(repo, "scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py")
    src = open(test, encoding="utf-8").read()
    anchor = "_SRC_MUTS = {\n"
    assert src.count(anchor) == 1, "anchor"
    extra = "".join(f"    {k!r}: ({p}, {a!r}, {b!r}),\n" for k, (p, a, b) in REV.items())
    src = src.replace(anchor, anchor + extra)
    sys.argv = [test]
    g = {"__name__": "__main__", "__file__": test}
    exec(compile(src, test, "exec"), g)


def driver(repo, out, home):
    os.makedirs(out, exist_ok=True)
    env = dict(os.environ, HOME=home, TMPDIR=home)
    res = open(os.path.join(out, "results.tsv"), "w")
    res.write("id\tverdict\trc\tseconds\n")
    for mid in ["CONTROL"] + list(REV):
        e = dict(env)
        if mid != "CONTROL":
            e["HC_MUT"] = mid
        else:
            e.pop("HC_MUT", None)
        t0 = time.time()
        with open(os.path.join(out, mid + ".log"), "wb") as fh:
            p = subprocess.run(["nice", "-n", "10", "timeout", "-k", "5", "300", sys.executable, "-I",
                                os.path.abspath(__file__), "--child", repo], stdout=fh, stderr=subprocess.STDOUT,
                               env=e, cwd=repo)
        if mid == "CONTROL":
            v = "PASS" if p.returncode == 0 else "CONTROL-FAIL"
        else:
            v = {0: "SURVIVED", 1: "KILLED"}.get(p.returncode, "BROKEN")
        res.write(f"{mid}\t{v}\t{p.returncode}\t{time.time() - t0:.1f}\n"); res.flush()


if __name__ == "__main__":
    if sys.argv[1] == "--child":
        child(sys.argv[2])
    else:
        driver(sys.argv[1], sys.argv[2], sys.argv[3])
