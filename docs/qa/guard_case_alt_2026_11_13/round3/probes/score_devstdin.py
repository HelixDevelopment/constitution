"""score_devstdin.py - round-3 fixer: count the rows of probe_devstdin.py output per guard (PE-20).

Usage: python3 -I score_devstdin.py OUTPUT_FILE
A row's twin RAN when bash or dash printed the marker (`ran`); it did NOT run when neither did (`no`, `err`,
`n/a`); `timeout` is counted apart (the twin blocked; the shape is not used as evidence either way).
Per guard column: rows, twin ran, MISSED (twin ran, guard exit 0), blocked although no shell ran (fail closed,
counted apart, never as agreement), allowed where no shell ran, timeouts; then, per guard, the shapes it
missed (shape: paths). Exit 1 when the header or the control line is missing, 0 otherwise (a count, not a gate).
"""
import os
import sys


def main():
    lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
    if not any(ln.startswith("controls ok:") for ln in lines):
        print("BLIND: no control line")
        return 1
    hi = [k for k, ln in enumerate(lines) if ln.startswith("id\tpath\tbash\tdash")]
    if not hi:
        print("BLIND: no header")
        return 1
    head = lines[hi[0]].split("\t")
    guards = head[4:-1]
    rows = [ln.split("\t") for ln in lines[hi[0] + 1:] if ln.count("\t") == len(head) - 1]
    for gi, g in enumerate(guards):
        n = ran = miss = fc = allow_no = tmo = 0
        missed = {}
        for r in rows:
            n += 1
            tw = r[2:4]
            v = r[4 + gi]
            rc = v.split("/")[0]
            if "timeout" in tw:
                tmo += 1
                continue
            if "ran" in tw:
                ran += 1
                if rc != "2":
                    miss += 1
                    missed.setdefault(r[0], []).append(r[1])
            elif rc == "2":
                fc += 1
            else:
                allow_no += 1
        print("== %s: rows %d twin-ran %d MISSED %d blocked-no-shell-ran %d allowed-no-shell-ran %d timeout %d"
              % (os.path.basename(g).replace(".py", ""), n, ran, miss, fc, allow_no, tmo))
        for shape, paths in missed.items():
            print("   missed %s: %s" % (shape, ", ".join(paths)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
