#!/usr/bin/env python3
"""T14: print the numbers that commit messages and docs quote about the claude live-matrix harness, computed from the
suites' own output, never typed by hand (closes recurrence class E).

Usage:
  summarize_matrix_run.py [--mutations-output FILE]   run the fast suites, parse the counts, print them
  summarize_matrix_run.py --parse-only FILE...        parse already-captured outputs (used by the self-test)

Parsed lines: 'SELFTEST: pass=N fail=M', 'RESULT: pass=N fail=M [anchor_drift=K] [mode=..]' (an anchor drift > 0 is a
failure, and so is a suite exiting non-zero whatever its summary line says), 'MUTANTS: total=.. not_applicable=..',
'MUTANTS-KILLED: K/T (by assertion A, by crash C, by timeout O)'.  A missing line is reported as MISSING, never as 0.
Runs no model and never launches claude: the suites it runs are the harness self-tests (fake binaries only)."""
import pathlib, re, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
SUITES = ("test_live_claude_matrix.py", "test_live_claude_matrix_jail.py", "test_d20_jail.py", "test_d20_verifier.py")
# trailing key=value fields are allowed (the jail suite prints "... anchor_drift=K mode=jail"; structural round 2)
_PASSFAIL = re.compile(r"^(SELFTEST|RESULT): pass=(\d+) fail=(\d+)((?: [a-z_]+=[^ \n]+)*)[ \t]*$", re.M)
_DRIFT = re.compile(r" anchor_drift=(\d+)(?: |$)")
_KILLED = re.compile(r"^MUTANTS-KILLED: (\d+)/(\d+) \(by assertion (\d+), by crash (\d+), by timeout (\d+)\)\s*$", re.M)
_MUTANTS = re.compile(r"^MUTANTS: total=(\d+) not_applicable=(\d+)(.*)$", re.M)


def parse_suite(text):
    m = _PASSFAIL.findall(text)
    if not m:
        return None
    _kind, p, f, rest = m[-1]
    d = _DRIFT.search(rest)
    return {"pass": int(p), "fail": int(f), "anchor_drift": int(d.group(1)) if d else 0}


def suite_bad(r) -> bool:
    """A suite is bad when its summary is missing, it failed, its mutant table drifted (a stale anchor is a failure,
    never a pass), or (structural round 3, F-G) it exited non-zero: a clean summary line followed by a crash, or a
    refused precondition (exit 2 = BLIND), is never a pass."""
    return r is None or bool(r["fail"]) or bool(r.get("anchor_drift")) or r.get("rc", 0) != 0


def parse_mutations(text):
    k, t = _KILLED.findall(text), _MUTANTS.findall(text)
    if not k or not t:
        return None
    ki, tot, a, c, o = map(int, k[-1])
    return {"killed": ki, "total": tot, "by_assertion": a, "by_crash": c, "by_timeout": o, "not_applicable": int(t[-1][1]),
            "survived": tot - ki}


def render(suites, muts):
    out = []
    for name, r in suites.items():
        out.append(f"{name}: " + ("MISSING (no summary line)" if r is None
                                    else f"pass={r['pass']} fail={r['fail']} anchor_drift={r.get('anchor_drift', 0)}"
                                    + (f" rc={r['rc']}" if "rc" in r else "")))
    if muts is None:
        out.append("mutants: MISSING (no mutation output given)")
    else:
        out.append(f"mutants: killed={muts['killed']}/{muts['total']} survived={muts['survived']} not_applicable={muts['not_applicable']} "
                   f"(assertion={muts['by_assertion']} crash={muts['by_crash']} timeout={muts['by_timeout']})")
    return "\n".join(out)


def main(argv):
    if argv[:1] == ["--parse-only"]:
        for f in argv[1:]:
            t = pathlib.Path(f).read_text()
            print(f"{f}: suite={parse_suite(t)} mutations={parse_mutations(t)}")
        return 0
    mut_text = None
    if argv[:1] == ["--mutations-output"] and len(argv) == 2:
        mut_text = pathlib.Path(argv[1]).read_text()
    elif argv:
        print(__doc__)
        return 2
    suites = {}
    for s in SUITES:
        r = subprocess.run([sys.executable, "-I", str(HERE / s)], capture_output=True, text=True, timeout=1800)
        suites[s] = parse_suite(r.stdout)
        if suites[s] is not None:
            suites[s]["rc"] = r.returncode
    print(render(suites, parse_mutations(mut_text) if mut_text else None))
    bad = any(suite_bad(v) for v in suites.values())
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
