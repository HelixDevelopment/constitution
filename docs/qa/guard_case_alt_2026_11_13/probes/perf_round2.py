#!/usr/bin/env python3
"""perf_round2.py — wall-clock cost of the round-2 case-alternation rule, guard before the fix vs after it.

Purpose : the round-2 rule adds a strict whole-text reader, and a second analysis of the whole text when
          a labelled case-arm body moves the working directory. This script times both guards on texts
          that exercise those paths: many case statements whose arm bodies `cd` (second reading runs),
          the same without the `cd` (one reading), and the round-1 perf text (8000 chained functions).
          Each guard runs ROUNDS times per text, alternating, and the median wall time is reported with
          every exit code (a budget hit shows as a block, never as a silent allow).
Usage   : python3 -I perf_round2.py BASE_GUARD NEW_GUARD [ROUNDS]   (ROUNDS default 5)
Safety  : the texts contain no destructive command; they are sent to the guards as JSON on stdin only.
Exit    : 0 after printing the table; 2 usage error. It is a measurement, not a gate.
Evidence: gate-logic class (§11.4.289(C)(2)); the timings depend on host load (record it with them).
"""
import json
import subprocess
import sys
import time

TEXTS = {
    "1000 case statements, arm body cd (two readings)":
        "".join('case "$m%d" in a|b) cd /tmp/x%d ;; esac\necho ok\n' % (i, i) for i in range(1000)),
    "1000 case statements, arm body echo (one reading)":
        "".join('case "$m%d" in a|b) echo x%d ;; esac\necho ok\n' % (i, i) for i in range(1000)),
    "8000 chained functions (round-1 perf text)":
        "\n".join("f%d() { f%d; }" % (i, i + 1) for i in range(8000)),
}


def main():
    if len(sys.argv) not in (3, 4):
        print(__doc__)
        return 2
    base, new = sys.argv[1], sys.argv[2]
    rounds = int(sys.argv[3]) if len(sys.argv) == 4 else 5
    print("loadavg", open("/proc/loadavg").read().split()[:3])
    for name, text in TEXTS.items():
        js = json.dumps({"tool_name": "Bash", "tool_input": {"command": text}, "cwd": "/tmp"})
        res = {"base": [], "new": []}
        for _ in range(rounds):
            for key, guard in (("base", base), ("new", new)):
                t0 = time.monotonic()
                p = subprocess.run([sys.executable, "-I", guard], input=js, capture_output=True, text=True,
                                   env={"PATH": "/usr/bin:/bin", "HOME": "/ho" + "me/casealt-user"}, timeout=600)
                res[key].append((round(time.monotonic() - t0, 2), p.returncode))
        for key, runs in res.items():
            times = sorted(t for t, _ in runs)
            print("%-52s %-4s median %6.2fs  runs %s" % (name, key, times[len(times) // 2], runs))
    return 0


if __name__ == "__main__":
    sys.exit(main())
