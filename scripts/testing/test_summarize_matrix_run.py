#!/usr/bin/env python3
"""Self-test of summarize_matrix_run.py: golden-good, golden-bad (missing lines are MISSING, not 0), control."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import summarize_matrix_run as S

n = f = 0
def chk(name, cond):
    global n, f
    n += 1
    if not cond:
        f += 1
    print(("PASS " if cond else "FAIL ") + name)

chk("SELFTEST line parsed", S.parse_suite("x\nSELFTEST: pass=131 fail=0\n") == {"pass": 131, "fail": 0})
chk("RESULT line parsed", S.parse_suite("RESULT: pass=39 fail=2\n") == {"pass": 39, "fail": 2})
chk("last summary wins", S.parse_suite("RESULT: pass=1 fail=0\nRESULT: pass=5 fail=0\n") == {"pass": 5, "fail": 0})
chk("no summary line => None (never 0)", S.parse_suite("PASS a\nPASS b\n") is None)
good = "MUTANTS: total=60 not_applicable=2 KILLED=58 KILLED-BY-CRASH=2\nMUTANTS-KILLED: 60/60 (by assertion 58, by crash 2, by timeout 0)\n"
chk("mutation counts parsed", S.parse_mutations(good) == {"killed": 60, "total": 60, "by_assertion": 58, "by_crash": 2, "by_timeout": 0, "not_applicable": 2, "survived": 0})
chk("survivors computed", S.parse_mutations(good.replace("60/60", "58/60"))["survived"] == 2)
chk("partial mutation output => None", S.parse_mutations("MUTANTS-KILLED: 1/1 (by assertion 1, by crash 0, by timeout 0)\n") is None)
chk("render marks MISSING", "MISSING" in S.render({"a": None}, None))
print(f"RESULT: pass={n - f} fail={f}")
sys.exit(1 if f else 0)
