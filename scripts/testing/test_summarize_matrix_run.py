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

chk("SELFTEST line parsed", S.parse_suite("x\nSELFTEST: pass=131 fail=0\n") == {"pass": 131, "fail": 0, "anchor_drift": 0})
chk("RESULT line parsed", S.parse_suite("RESULT: pass=39 fail=2\n") == {"pass": 39, "fail": 2, "anchor_drift": 0})
chk("last summary wins", S.parse_suite("RESULT: pass=1 fail=0\nRESULT: pass=5 fail=0\n") == {"pass": 5, "fail": 0, "anchor_drift": 0})
chk("no summary line => None (never 0)", S.parse_suite("PASS a\nPASS b\n") is None)
good = "MUTANTS: total=60 not_applicable=2 KILLED=58 KILLED-BY-CRASH=2\nMUTANTS-KILLED: 60/60 (by assertion 58, by crash 2, by timeout 0)\n"
chk("mutation counts parsed", S.parse_mutations(good) == {"killed": 60, "total": 60, "by_assertion": 58, "by_crash": 2, "by_timeout": 0, "not_applicable": 2, "survived": 0})
chk("survivors computed", S.parse_mutations(good.replace("60/60", "58/60"))["survived"] == 2)
chk("partial mutation output => None", S.parse_mutations("MUTANTS-KILLED: 1/1 (by assertion 1, by crash 0, by timeout 0)\n") is None)
chk("render marks MISSING", "MISSING" in S.render({"a": None}, None))
# structural round 2: the jail suite prints "RESULT: pass=N fail=M anchor_drift=K mode=jail" (trailing fields were
# reported MISSING before: a measured gap of the parser), and an anchor drift is a failure, never a pass
chk("RESULT with trailing fields parsed", S.parse_suite("RESULT: pass=148 fail=0 anchor_drift=0 mode=jail\n")
    == {"pass": 148, "fail": 0, "anchor_drift": 0})
chk("anchor_drift parsed", S.parse_suite("RESULT: pass=290 fail=0 anchor_drift=2\n") == {"pass": 290, "fail": 0, "anchor_drift": 2})
chk("a line without anchor_drift reads it as 0", S.parse_suite("RESULT: pass=3 fail=0\n")["anchor_drift"] == 0)
chk("an anchor drift makes the suite bad", S.suite_bad({"pass": 9, "fail": 0, "anchor_drift": 1}))
chk("control: a clean suite is not bad", not S.suite_bad({"pass": 9, "fail": 0, "anchor_drift": 0}))
chk("a missing suite is bad", S.suite_bad(None))
chk("render shows anchor_drift", "anchor_drift=1" in S.render({"a": {"pass": 1, "fail": 0, "anchor_drift": 1}}, None))
chk("a failing jail line (failed_cases=J1,J30) is parsed", S.parse_suite("RESULT: pass=5 fail=2 failed_cases=J1,J30\n") == {"pass": 5, "fail": 2, "anchor_drift": 0})
chk("garbage after the counts is not a summary line", S.parse_suite("RESULT: pass=1 fail=0 junk\n") is None)
# structural round 3 (F-G): main() honours each suite's EXIT STATUS.  A suite that prints a clean summary line but exits
# non-zero (a crash after the summary, a refused precondition) is bad; the rendered line shows the status.  Driven
# through the real main() with subprocess.run replaced by a recorder (no suite runs).
import io, contextlib, subprocess as _sp


def _drive(rc_of):
    real = S.subprocess.run
    S.subprocess.run = lambda cmd, **k: _sp.CompletedProcess(cmd, rc_of(pathlib.Path(cmd[-1]).name),
                                                              "RESULT: pass=3 fail=0\n", "")
    buf = io.StringIO()
    try:
        with contextlib.redirect_stdout(buf):
            ret = S.main([])
    finally:
        S.subprocess.run = real
    return ret, buf.getvalue()
ret, out = _drive(lambda name: 1 if name == "test_d20_jail.py" else 0)
chk(f"a suite exiting 1 after a clean summary line makes the run bad (got {ret})", ret == 1)
chk("the rendered line shows the non-zero exit status", "test_d20_jail.py: pass=3 fail=0 anchor_drift=0 rc=1" in out)
ret, out = _drive(lambda name: 0)
chk(f"control: every suite clean and exiting 0 => 0 (got {ret})", ret == 0 and "rc=0" in out)
ret, out = _drive(lambda name: 2)
chk(f"a suite exiting 2 (BLIND / refused) is bad (got {ret})", ret == 1)
print(f"RESULT: pass={n - f} fail={f}")
sys.exit(1 if f else 0)
