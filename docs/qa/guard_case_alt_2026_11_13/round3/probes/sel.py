"""sel.py - run selected probes of the case test against one guard (fast RED/GREEN check of new probes).

Usage: GUARD=<guard.py> python3 -I sel.py TEST_FILE ID [ID ...]
Same pass rule as the test's system stage; the invariant part is not run (the full test runs it).
"""
import concurrent.futures
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("casealt_test", sys.argv[1])
t = importlib.util.module_from_spec(spec)
spec.loader.exec_module(t)
ids = set(sys.argv[2:])
jobs = []
for pr in t.PROBES:
    if pr["id"] in ids:
        text = pr["make"](t.Build())
        for tool in pr["tools"]:
            jobs.append((pr, tool, text, pr["cwd"] if tool == "Bash" else None))
with concurrent.futures.ThreadPoolExecutor(2) as ex:
    res = list(ex.map(lambda j: t.run(j[2], j[1], j[3]), jobs))
bad = 0
for (pr, tool, _text, _cwd), (rc, err) in zip(jobs, res):
    ok = rc == pr["rc"] and (pr["want"] is None or pr["want"] in err) and (pr["rc"] != 0 or t.U not in err)
    bad += 0 if ok else 1
    print("%s %s/%s rc=%d %s" % ("PASS" if ok else "FAIL", pr["id"], tool, rc, ",".join(t.classes(err)) or "-"))
print("selected", len(jobs), "failed", bad)
