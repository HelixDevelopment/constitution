"""red_table5.py - per round-3 probe: FAIL or ok on each guard's run of the case test (RED/GREEN table).

Usage: python3 -I red_table5.py TEST_FILE NAME=RUN_OUTPUT [NAME=RUN_OUTPUT ...]
Prints TSV: id tool want <one column per NAME> label, then one count line per NAME. A probe/tool pair with no
FAIL line in a run passed in that run (the test prints only FAIL and INFO lines). Round-3 probes: A, B, C1x, N, F (PE-20 fail-closed rows), I.
Control needle: a run whose output has neither a FAIL line nor the final "case-alternation tests" line is
reported BLIND (it cannot be read as a pass).
"""
import importlib.util
import re
import sys


def fails(path):
    out, seen = set(), False
    for line in open(path, encoding="utf-8"):
        if line.startswith("case-alternation tests"):
            seen = True
        m = re.match(r"FAIL \[(\S+) .*/(\w+)\]", line)
        if m:
            out.add((m.group(1), m.group(2)))
    return out, seen


def main():
    spec = importlib.util.spec_from_file_location("t", sys.argv[1])
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)  # defining PROBES only; the module runs tests under __main__
    runs = []
    for arg in sys.argv[2:]:
        name, path = arg.split("=", 1)
        f, seen = fails(path)
        runs.append((name, f, seen or bool(f)))
    new = re.compile(r"^(A\d\d|B\d\dc?|C1[0-9]|N\d\d|F\d\d|I\d\d)$")
    count = {name: 0 for name, _f, _s in runs}
    print("\t".join(["id", "tool", "want"] + [n for n, _f, _s in runs] + ["label"]))
    for p in mod.PROBES:
        if not new.match(p["id"]):
            continue
        for tool in p["tools"]:
            k = (p["id"], tool)
            cells = []
            for name, f, ok in runs:
                if not ok:
                    cells.append("BLIND")
                elif k in f:
                    cells.append("FAIL")
                    count[name] += 1
                else:
                    cells.append("ok")
            want = "info" if p["info"] else (p["want"] or "") + "/rc" + str(p["rc"])
            print("\t".join([p["id"], tool, want] + cells + [p["label"]]))
    for name, _f, ok in runs:
        print("# %s: %s round-3 probe/tool FAIL lines" % (name, count[name] if ok else "BLIND"))


if __name__ == "__main__":
    main()
