"""score.py - join inventory verdicts with the real-shell twin oracle.
must-block: bash twin ran the payload -> guard must exit 2 (class as expected);
should-allow: bash twin did not run it -> guard exit 0 expected (a block is a false positive), except
expectation F (round 3, PE-20: a pipe then `< missing-file`), counted apart as a designed fail-closed block."""
import os, sys
W = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
O = os.path.join(W, "out")
tw = {}
for l in open(os.path.join(O, "inventory_twins.tsv")):
    i, b, d = l.rstrip("\n").split("\t"); tw[i] = (b, d)
for g in sys.argv[1:]:
    rows = [l.rstrip("\n").split("\t") for l in open(os.path.join(O, "inventory_%s.tsv" % g))]
    miss, fp, ok, wrongcls, fc = [], [], 0, [], []
    for i, v, exp in rows:
        ran = tw[i][0] == "ran"
        rc = int(v.split("/")[0]); cl = v.split("/")[1]
        if ran and rc != 2: miss.append((i, v))
        elif (not ran) and rc == 2 and exp == "F": fc.append((i, v))   # designed fail-closed block (PE-20)
        elif (not ran) and rc == 2: fp.append((i, v))
        else:
            ok += 1
            if ran and exp in ("P", "U") and exp not in cl.split(","): wrongcls.append((i, v, exp))
    print("== %s: cells %d ok %d MISSED(silent allow) %d FALSE-POSITIVE %d fail-closed(F) %d class-differs %d" % (g, len(rows), ok, len(miss), len(fp), len(fc), len(wrongcls)))
    if "-v" in os.environ.get("SCORE", ""):
        for x in miss: print("  MISS", *x)
        for x in fp: print("  FP  ", *x)
        for x in fc: print("  FC  ", *x)
        for x in wrongcls: print("  CLS ", *x)
