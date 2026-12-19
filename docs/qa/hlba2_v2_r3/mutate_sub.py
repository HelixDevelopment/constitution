#!/usr/bin/env python3
"""NOT part of the proven set. Hand-picked mutants of sub-conditions INSIDE rows, run to see
honestly which are killed by the row fixtures. A survivor is reported, not hidden."""
import glob, json, os, re, sys
import model
HERE = os.path.dirname(os.path.abspath(__file__))
cases = [json.load(open(p)) for p in sorted(glob.glob(os.path.join(HERE, "fixtures", "*.json")))]
def wrong():
    return sum(1 for c in cases if (lambda r: r[0] != c["want"] or sorted({x for x, _ in r[1]}) != sorted(c["fires"]))(model.evaluate(c)))
M = [("H64 accepts upper case", "H64", re.compile(r"^[0-9a-fA-F]{64}$")), ("commit id 40 only", "HC", re.compile(r"^[0-9a-f]{40}$")),
     ("commit id any case", "HC", re.compile(r"^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$")),
     ("name charset without dot", "NAME", re.compile(r"^[A-Za-z0-9_/-]{1,128}$")),
     ("name charset any non-space", "NAME", re.compile(r"^\S{1,128}$")),
     ("forbidden spelling without Level", "FORBID", re.compile(r"slsa[ -]?(?:build[ -]?)?l[ -]?2")),
     ("forbidden spelling without Build", "FORBID", re.compile(r"slsa[ -]?(?:l|level)[ -]?2")),
     ("forbidden spelling case-sensitive upper", "FORBID", re.compile(r"SLSA[ -]?(?:Build[ -]?)?(?:L|Level)[ -]?2"))]
for name, attr, val in M:
    old = getattr(model, attr); setattr(model, attr, val)
    n = wrong(); setattr(model, attr, old)
    print(f"{'KILLED  ' if n else 'SURVIVED'} {name:44s} {n} fixtures wrong")
