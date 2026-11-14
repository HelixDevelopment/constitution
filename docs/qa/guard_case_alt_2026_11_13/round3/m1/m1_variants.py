#!/usr/bin/env python3
"""m1_variants.py - variants of the M1 measuring function, each run through cpu_vs_wall.py (round 3).

Purpose : shows that the control needles of cpu_vs_wall.py are load-bearing: each variant breaks one property of
          guard_cpu_run() in a copy of the suite, and cpu_vs_wall.py must FAIL on it.
            M1A  returns the wall time as the CPU time        (cpu_vs_wall: the sleep check must fail)
            M1B  reads the before value from RUSAGE_SELF      (not a per-child delta: the sleep check must fail)
            M1C  counts no user time                          (the burn check must fail)
            M1D  passes no timeout (no hang net)              (the hang check must fail; takes about 60 s)
          Every anchor must match exactly once in the suite, else the variant is not written and the exit
          status is 1. The copies go into a fresh mkdtemp directory that is removed afterwards (the exact path
          created, never a computed parent).
Usage   : python3 -I m1_variants.py SUITE_FILE CPU_VS_WALL_FILE [SECONDS]
Output  : per variant, cpu_vs_wall.py's FAIL lines and exit status; then `variants=N killed=K`.
Exit    : 0 when every variant is killed (cpu_vs_wall.py exits 1 with a FAIL line); 1 otherwise; 2 usage error.
Safety  : runs only cpu_vs_wall.py (stand-in guards that read stdin, sleep or spin).
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import os
import shutil
import subprocess
import sys
import tempfile

VARIANTS = [
    ("M1A", "returns the wall time as the CPU time",
     "return rc, (c1.ru_utime - c0.ru_utime) + (c1.ru_stime - c0.ru_stime), time.monotonic() - t0",
     "return rc, time.monotonic() - t0, time.monotonic() - t0"),
    ("M1B", "reads the before value from RUSAGE_SELF",
     "c0 = resource.getrusage(resource.RUSAGE_CHILDREN)", "c0 = resource.getrusage(resource.RUSAGE_SELF)"),
    ("M1C", "counts no user time",
     "(c1.ru_utime - c0.ru_utime) + (c1.ru_stime - c0.ru_stime)", "(c1.ru_utime - c0.ru_utime) * 0"),
    ("M1D", "passes no timeout (no hang net)",
     "timeout=timeout, env=dict(os.environ, **(env or {}))).returncode",
     "timeout=None, env=dict(os.environ, **(env or {}))).returncode"),
]


def main():
    if len(sys.argv) not in (3, 4):
        print(__doc__)
        return 2
    suite, cvw = sys.argv[1], sys.argv[2]
    secs = sys.argv[3] if len(sys.argv) == 4 else "3"
    src = open(suite, encoding="utf-8").read()
    root = tempfile.mkdtemp(prefix="m1_variants.")
    killed = bad = 0
    try:
        for vid, desc, old, new in VARIANTS:
            if src.count(old) != 1:
                print("%s\tanchor found %d times, not written" % (vid, src.count(old)))
                bad += 1
                continue
            path = os.path.join(root, vid + ".py")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            p = subprocess.run([sys.executable, "-I", cvw, path, secs], capture_output=True, text=True, timeout=300)
            fails = [ln for ln in p.stdout.splitlines() if ln.startswith("FAIL")]
            ok = p.returncode == 1 and bool(fails)
            killed += ok
            print("%s\t%s\trc=%d\t%s\t%s" % (vid, desc, p.returncode, "killed" if ok else "SURVIVED",
                                             "; ".join(fails) or "-"), flush=True)
    finally:
        if root and os.path.basename(root).startswith("m1_variants.") and os.path.isdir(root):
            shutil.rmtree(root)
    print("variants=%d killed=%d" % (len(VARIANTS), killed))
    return 0 if killed == len(VARIANTS) and not bad else 1


if __name__ == "__main__":
    sys.exit(main())
