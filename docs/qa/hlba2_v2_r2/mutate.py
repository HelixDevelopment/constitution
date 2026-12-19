#!/usr/bin/env python3
"""Mutation check of model.py: each mutation of one construct must make at least one fixture WRONG."""
import glob, json, subprocess, sys, re
src = open("model.py").read()
MUT = {
 "attempt contiguity": ('if ats != list(range(1, len(ats)+1)): return 1, f"attempt gap/dup {ats}"', 'pass'),
 "ancestor window": ('win = set([case["commit"]] + case.get("window_ancestors", []))', 'win = set([case["commit"]])'),
 "waiver scope": ('return f"{G2}:{sha}:{commit}" in case.get("valid_waiver_gates", [])', 'return False'),
 "waiver any": ('return f"{G2}:{sha}:{commit}" in case.get("valid_waiver_gates", [])', 'return bool(case.get("valid_waiver_gates"))'),
 "forbidden spelling": ('if FORBID.search(l): return 1, "forbidden spelling"', 'pass'),
 "fence handling": ('if l.startswith("```"): fence = not fence; continue', 'pass'),
 "line without record": ('if name not in names: return 1, f"line for unrecorded subject {name}"', 'pass'),
 "withdrawal history": ('if case.get("declared_history") or claim: return 1', 'if claim: return 1'),
 "undeclared claim": ('if case.get("declared_history") or claim: return 1', 'if case.get("declared_history"): return 1'),
 "attempts suffix": ('suffix = f" (attempts {n})" if n > 1 else ""', 'suffix = ""'),
 "mismatch over match": ('if any(r["result"] == "mismatch" for r in rs): return', 'if all(r["result"] == "mismatch" for r in rs): return'),
 "not-claimed digest null": ('if r["rebuild_digest"] is not None or r["reason_code"] not in CODES', 'if r["reason_code"] not in CODES'),
 "result implied by digests": ('if (res == "match") != (r["build_digest"] == r["rebuild_digest"]): return "result!=digests"', 'pass'),
 "exactly one line": ('if mine != [want]: return 1', 'if want not in mine: return 1'),
 "pattern selects records": ('if not f["name"].endswith(".hlba2.json"): continue', 'pass'),
 "zero records BLIND": ('return 2, "no record of release commit"', 'return 0, ""'),
}
fx = sorted(glob.glob("fixtures/*.json"))
def wrong(code):
    open("/dev/shm/_m.py","w").write(code)
    out = subprocess.run([sys.executable, "/dev/shm/_m.py"] + fx, capture_output=True, text=True).stdout
    return [l.split()[0] for l in out.splitlines() if "WRONG" in l] + (["CRASH"] if not out else [])
assert not wrong(src)
bad = 0
for name, (a, b) in MUT.items():
    assert a in src, name
    w = wrong(src.replace(a, b))
    print(f"{'KILLED  ' if w else 'SURVIVED'} {name:28s} {w[:3]}")
    bad += not w
sys.exit(1 if bad else 0)
