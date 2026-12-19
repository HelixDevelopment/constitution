#!/usr/bin/env python3
"""Mechanical mutation set over decision_table.tsv: for EVERY row, (a) the row never
fires and (b) the row always fires; plus the listed construct mutants (claim
normalisation, fence, section, record-file suffix, waiver matching, BLIND exit).
A mutant is KILLED when at least one fixture in fixtures/ gives a wrong result.
Nothing beyond this set is claimed to be proven by a mutation."""
import glob, json, os, sys
import model
HERE = os.path.dirname(os.path.abspath(__file__))
cases = [(p, json.load(open(p))) for p in sorted(glob.glob(os.path.join(HERE, "fixtures", "*.json")))]
def wrong(pred=None):
    w = []
    for p, c in cases:
        got, fired = model.evaluate(c, pred)
        if got != c["want"] or sorted({r for r, _ in fired}) != sorted(c["fires"]): w.append(os.path.basename(p))
    return w
assert not wrong(), "unmutated model must be right"
survived = 0; total = 0
def report(name, w):
    global survived, total
    total += 1; survived += not w
    print(f"{'KILLED  ' if w else 'SURVIVED'} {name:46s} {len(w):3d} fixtures wrong  e.g. {w[:2]}")
for r in model.table():
    rid = r["id"]
    p = dict(model.PRED); p[rid] = lambda c: []
    report(f"{rid} never fires", wrong(p))
    p = dict(model.PRED); p[rid] = lambda c: ["x"]
    report(f"{rid} always fires", wrong(p))
for name, key, val in [("claim rule: no list-marker strip", "marker", False), ("claim rule: no indent strip", "indent", False),
                       ("fence handling off", "fence", False), ("section by heading off (whole file)", "section", False),
                       ("record suffix `.json` only", "suffix", False), ("waiver: never honoured", "waiver", "never"),
                       ("waiver: always honoured", "waiver", "always"), ("waiver: any scope of the gate", "waiver", "anyscope"),
                       ("BLIND reported as FAIL", "blind", False)]:
    old = model.OPT[key]; model.OPT[key] = val
    report(name, wrong()); model.OPT[key] = old
print(f"{total} mutants, {total - survived} killed, {survived} survived")
sys.exit(1 if survived else 0)
