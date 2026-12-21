#!/usr/bin/env python3
"""Self-test of scan_fixtures.py (T8): every builder yields a self-checked fixture; a tampered fixture fails its check.
Usage: python3 -I fixtures_selftest.py <repo root> <scratch>"""
import importlib.util
import os
import sys

ROOT, SCRATCH = sys.argv[1], sys.argv[2]
path = os.path.join(ROOT, "tests", "security", "lib", "scan_fixtures.py")
ok = True


def case(name, good, why=""):
    global ok
    ok = ok and good
    print(("PASS %s" % name) if good else ("FAIL %s: %s" % (name, why)))


if not os.path.exists(path):
    print("FAIL F0 scan_fixtures.py exists")
    sys.exit(1)
spec = importlib.util.spec_from_file_location("scan_fixtures", path)
fx = importlib.util.module_from_spec(spec)
sys.modules["scan_fixtures"] = fx
spec.loader.exec_module(fx)
built = {}
for n, fn in fx.BUILDERS.items():
    d = os.path.join(SCRATCH, "b_" + n)
    os.makedirs(d)
    try:
        built[n] = fn(d)
        case("F1 builder %s self-checks" % n, True)
    except Exception as e:
        case("F1 builder %s self-checks" % n, False, repr(e)[:200])
case("F2 at least 18 builders", len(fx.BUILDERS) >= 18, str(len(fx.BUILDERS)))
case("F3 every 'find' fixture carries a token, every 'clean' one none",
     all((f.expect == "find") == bool(f.tokens) or f.name == "fifo_logs" for f in built.values()))
vals = [v for f in built.values() for v in f.tokens.values()]
case("F4 values are random per fixture (all distinct)", len(vals) == len(set(vals)))
# tamper: a fixture whose planted value is not in the repository must fail its check
t = built["workfile"]
bad = fx.Fixture("tamper", t.path, "find", {"ghp": fx.rand_ghp()})
try:
    fx.self_check(bad)
    case("F5 self_check rejects a value that was never planted", False, "accepted")
except AssertionError:
    case("F5 self_check rejects a value that was never planted", True)
# a "clean" claim over a repository that holds a token must fail
bad2 = fx.Fixture("tamper2", t.path, "clean", {})
try:
    fx.self_check(bad2)
    case("F6 self_check rejects a clean claim over a repository holding a token", False, "accepted")
except AssertionError:
    case("F6 self_check rejects a clean claim over a repository holding a token", True)
sys.exit(0 if ok else 1)
