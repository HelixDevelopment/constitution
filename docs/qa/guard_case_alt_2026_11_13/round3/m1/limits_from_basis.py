#!/usr/bin/env python3
"""limits_from_basis.py - the M1 limit decision, computed from perf_cpu.py's measurements (round 3).

Purpose : M1 (review round 2) asks for CPU time or a calibrated limit, with a measured basis, never just a
          bigger number. This script reads perf_cpu.py's TSV and decides, per timed check, from the CPU time
          the FINAL guard used (the max over all rounds):
            keep    the check's existing limit, when that max is at most HEADROOM_SHARE of the limit (the
                    limit leaves at least 1 / HEADROOM_SHARE times headroom, default 2x);
            RAISE   otherwise; the proposed limit is the max times 1 / HEADROOM_SHARE, rounded up to a whole
                    second. A raise is reported, never applied by this script.
          It also reports, per check, the exit codes (every round must give the expected code, else the row
          is BAD and the exit status is 1), the ratio of the final guard's max CPU to the base guard's (a
          round-3 slowdown shows here), and the rows whose wall time exceeded the limit while the CPU time
          did not (the M1 class: what the old wall-clock checks would have failed on this host now).
Usage   : python3 -I limits_from_basis.py PERF_TSV BASE_NAME FINAL_NAME [HEADROOM_SHARE]
          BASE_NAME / FINAL_NAME are the guard file basenames in the TSV's guard column.
Output  : a Markdown table, then the totals and the load lines of the TSV.
Exit    : 0 when the final guard gave the expected exit code in every round of every check; 1 otherwise (BAD or
          missing rows); 2 usage error. A base-guard exit code that differs is noted, not counted.
Evidence: gate-logic class (§11.4.289(C)(2)); the load average stands next to the numbers (perf_cpu.py).
"""
import math
import sys


def main():
    if len(sys.argv) not in (4, 5):
        print(__doc__)
        return 2
    path, base, final = sys.argv[1:4]
    share = float(sys.argv[4]) if len(sys.argv) == 5 else 0.5
    rows, loads = {}, []
    for ln in open(path, encoding="utf-8").read().splitlines():
        if ln.startswith("load "):
            loads.append(ln)
            continue
        f = ln.split("\t")
        if len(f) != 9:
            continue
        name, limit, exp, guard, rcs, cpus, walls, cmax, wmax = f
        rows.setdefault(name, {})[guard] = dict(limit=float(limit), exp=exp, rcs=rcs.split(","),
                                                 cpu=float(cmax), wall=float(wmax))
    bad = 0
    keep = raise_ = wall_only = 0
    print("| Check | Limit (s) | final guard max CPU / wall (s) | base max CPU (s) | final / base CPU | Decision |")
    print("|---|---|---|---|---|---|")
    for name, g in rows.items():
        fr, br = g.get(final), g.get(base)
        if fr is None:
            print("| %s | - | MISSING for the final guard | - | - | BAD |" % name)
            bad += 1
            continue
        def rc_ok(r):
            return all(c == r["exp"] for c in r["rcs"]) if r["exp"] != "any" else all(c != "-1" for c in r["rcs"])
        lim = fr["limit"]
        note = "" if br is None or rc_ok(br) else "; base exit codes %s (not counted)" % ",".join(br["rcs"])
        if not rc_ok(fr):
            dec = "BAD (exit codes %s)" % ",".join(fr["rcs"])
            bad += 1
        elif fr["cpu"] <= lim * share:
            dec = "keep %g" % lim
            keep += 1
        else:
            dec = "RAISE to %d" % math.ceil(fr["cpu"] / share)
            raise_ += 1
        if fr["wall"] > lim >= fr["cpu"]:
            wall_only += 1
            dec += "; wall over the limit, CPU under it"
        dec += note
        ratio = ("%.2f" % (fr["cpu"] / br["cpu"])) if br and br["cpu"] > 0 else "-"
        print("| %s | %g | %.2f / %.2f | %s | %s | %s |" % (name.replace("|", "\\|"), lim, fr["cpu"], fr["wall"],
                                                      "%.2f" % br["cpu"] if br else "-", ratio, dec))
    print()
    print("Totals: %d checks, %d keep, %d raise, %d bad; %d rows where the wall time of the final guard was over "
          "the limit and its CPU time was not (headroom rule: max CPU <= %.2f x limit)."
          % (len(rows), keep, raise_, bad, wall_only, share))
    for ln in loads:
        print(ln)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
