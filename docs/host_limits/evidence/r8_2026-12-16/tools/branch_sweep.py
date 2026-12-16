#!/usr/bin/env python3
"""Branch sweep (review r7, round-2 fixer): one mutant per fallback / override / error SPOT on every branch line this
branch ADDED (rows marked `added` by branches_added.py), each run against the suite that is meant to pin it.

A spot is a concrete, mechanical change of the branch's observable result:
  shell : `return N` -> `return 0`; `|| return N` -> `|| :` (fall through); `exit N` -> `exit 0`;
          `|| VAR=VALUE` -> `|| VAR=7` (or "zz" for a string); `printf 'max max max max\n'` -> one field changed;
          `_hc_notice "` -> `: "` (notice dropped); a fallback value printed -> another value; manual override spots
  python: `return None, ` -> `return Counter(), None and ` (fail open); `return N` -> `return 0`; a lone guard
          return -> `pass` (fall through); `sys.exit(N)` -> `sys.exit(1)`; `except ...` -> `except ZeroDivisionError`;
          a VERDICT print -> suppressed
A line inside a docstring is PROSE, a line with no spot is NO-SPOT; both are listed, never silently dropped.

Outcomes: KILLED (the suite failed), SURVIVED (the suite passed: no test pins the branch), HUNG (timeout, NOT
counted as killed), BROKEN (the mutant does not parse, NOT counted as killed).

usage: branch_sweep.py --wt WT --status TSV --file REL --out TSV [--only L,L] [--bound S] [--list]
exit: 0 = every spot KILLED and the control passed; 1 = a SURVIVED/HUNG/BROKEN spot; 2 = control failed / setup error
"""
import argparse, io, os, re, shutil, subprocess, sys, tempfile, time, tokenize

HERE = os.path.dirname(os.path.abspath(__file__))
DEV = os.path.join(os.path.dirname(HERE), "dev")
GOLD = os.path.join(DEV, "gate_gold_only.sh")

# manual spots for override lines: (file, ANCHOR) -> [(old substring, replacement, why)]. The anchor is a substring
# that must occur on exactly ONE line of the file (else BLIND, exit 2), so a shifted file never puts a manual spot on
# the wrong line (v1 keyed these by line number; tools/branch_sweep_v1_line_keyed.py is kept as the r7 first-sweep tool).
HC = "scripts/lib/host_capacity.sh"
MANUAL_T = {
    (HC, "_hc_isnum() { case"): [('-le 18 ]', '-le 19 ]', "digit cap 18 -> 19"), ('-le 18 ]', '-le 17 ]', "digit cap 18 -> 17")],
    (HC, "_hc_notice() { printf"): [('"$*" >&2', '"$*" >/dev/null', "every notice dropped")],
    (HC, 'if _hc_isnum "${HELIX_TIMEOUT_SCALE-}"'): [('-ge 100 ]', '-ge 99 ]', "override floor 100 -> 99"),
                                                    ('-ge 100 ]', '-ge 101 ]', "override floor 100 -> 101")],
    (HC, '_hc_min "$(_hc_norm "$HELIX_TIMEOUT_SCALE")" 1000'): [
        ('" 1000; printf', '" 999; printf', "override ceiling 1000 -> 999"),
        ('" 1000; printf', '" 1001; printf', "override ceiling 1000 -> 1001"),
        ("return 0", "return 3", "override path rc 0 -> 3")],
    (HC, '_c=$(hc_measure_cores) || { _hc_notice "hc_timeout_scale_pct: core count'): [
        ("printf '100\\n'", "printf '101\\n'", "fallback scale 100 -> 101")],
    # v2: the load fallback spot is 0 -> 100000, not 0 -> 7: a load below 100 per core gives load factor 1 for EVERY
    # core count, so 0 -> 7 is an equivalent mutant (sweep 1 used it); 100000 moves the factor on every core count <= 1000
    (HC, '_l=$(hc_measure_load_x100) || { _hc_notice'): [("_l=0; }", "_l=100000; }", "fallback load 0 -> 100000")],
    (HC, '|| { _hc_notice "hc_jobs: capacity unmeasurable'): [
        ("printf '1\\n'; return 0", "printf '2\\n'; return 0", "fallback jobs 1 -> 2")],
    (HC, '[ "$_drc" -eq 0 ] || { printf'): [("printf '1\\n'; return", "printf '2\\n'; return", "refusal jobs 1 -> 2"),
                                           ('return "$_drc"', "return 0", "refusal rc -> 0")],
    (HC, 'if _hc_isnum "${HELIX_JOBS-}"'): [("-ge 1 ]", "-ge 0 ]", "override floor 1 -> 0"),
                                          ("-ge 1 ]", "-ge 2 ]", "override floor 1 -> 2")],
    (HC, '_o=$(_hc_norm "$HELIX_JOBS")'): [('_o=$(_hc_norm "$HELIX_JOBS")', '_o=$(( $(_hc_norm "$HELIX_JOBS") + 1 ))',
                                          "override value +1")],
    (HC, "printf '1\\n'; return 3   # even one job"): [("printf '1\\n'; return 3", "printf '2\\n'; return 3",
                                                     "refusal jobs 1 -> 2")],
    (HC, 'if [ "$_n" -gt "$_ce" ]; then'): [("printf '%s\\n' \"$_ce\"; return 3", "printf '%s\\n' \"$_n\"; return 3",
                                           "refusal prints the request, not the ceiling")],
    (HC, "|| _c=1000000000000000"): [("|| _c=1000000000000000", "|| _c=999999999999999", "saturation value -1")],
    (HC, "|| _b=1000000000000000"): [("|| _b=1000000000000000", "|| _b=999999999999999", "saturation value -1")],
    # r7 table additions (round-2 fixer): the success-path returns of the no-cgroup answers and the inactive_file fallback
    (HC, "[ -r \"$_pf\" ] || { printf 'max max max max"): [("return 0; }", "return 2; }", "no-cgroup answer rc 0 -> 2")],
    (HC, "[ -n \"$_rel\" ] && [ -d \"$_cr\" ] || { printf 'max max max max"): [("return 0; }", "return 2; }",
                                                                              "no-cgroup answer rc 0 -> 2")],
    (HC, "else _ina=0; fi"): [("_ina=0;", "_ina=7;", "inactive_file fallback 0 -> 7")],
}
MANUAL = {}   # (file, line) -> spots; filled by resolve_manual() for the file being swept


def resolve_manual(rel, lines):
    for (f, anchor), spots in MANUAL_T.items():
        if f != rel:
            continue
        hits = [i + 1 for i, ln in enumerate(lines) if anchor in ln]
        if len(hits) != 1:
            print(f"BLIND: manual anchor {anchor!r} matches {len(hits)} lines of {rel}", file=sys.stderr)
            return False
        MANUAL[(rel, hits[0])] = spots
    return True


SH_SPOTS = [
    (re.compile(r"\|\|\s*return [1-9][0-9]*"), lambda m: "|| :", "fall through (|| return N -> || :)"),
    (re.compile(r"(?<![\w-])return [1-9][0-9]*"), lambda m: "return 0", "rc N -> 0"),
    (re.compile(r"(?<![\w-])exit [1-9][0-9]*"), lambda m: "exit 0", "exit N -> 0"),
    (re.compile(r"\|\|\s*blind\b"), lambda m: "|| : blind", "blind dropped (|| blind -> || :)"),
    (re.compile(r"\|\|\s*(_?[A-Za-z_][A-Za-z0-9_]*)=(\$\([^()]*\)|\"[^\"]*\"|\$\?|[^\s;}]+)"), None,
     "fallback value changed"),
    (re.compile(r"printf 'max max max max\\n'"), lambda m: "printf 'max max max 7\\n'", "no-cgroup answer changed"),
    (re.compile(r"_hc_notice \""), lambda m: ': "', "notice dropped"),
]

PY_SPOTS = [
    (re.compile(r"return None, "), lambda m: 'return __import__("collections").Counter(), None and ', "fail open"),
    (re.compile(r"^(\s*)return [1-9][0-9]*\s*$"), lambda m: f"{m.group(1)}return 0", "rc N -> 0"),
    (re.compile(r"^(\s*)return None\s*$"), lambda m: f"{m.group(1)}pass", "guard falls through"),
    (re.compile(r"sys\.exit\(64\)"), lambda m: "sys.exit(1)", "usage 64 -> 1"),
    # round-2 fixer: a single-line raise (balanced parentheses, or a bare re-raise) is dropped; the error is swallowed
    (re.compile(r"^(\s*)raise\b(?:\s+\w+\(.*\))?\s*$"), lambda m: f"{m.group(1)}pass", "raise dropped (error swallowed)"),
    (re.compile(r"sys\.exit\(_safe_main\(\)\)"), lambda m: "sys.exit(_safe_main() and 1)", "every non-zero rc -> 1"),
    (re.compile(r"^(\s*)except\s+(\([^)]*\)|[A-Za-z_][\w.]*)(\s+as\s+\w+)?:"),
     lambda m: f"{m.group(1)}except ZeroDivisionError{m.group(3) or ''}:", "handler narrowed (exception escapes)"),
    (re.compile(r"^(\s*)print\(f?\"(?:VERDICT|STALE-BASELINE|BASELINE-GREW|NOT-PRE-EXISTING)"),
     lambda m: m.group(0).replace("print(", "(lambda *a, **k: None)(", 1), "report line suppressed"),
]


def docstring_lines(text):
    out = set()
    for tok in tokenize.generate_tokens(io.StringIO(text).readline):
        if tok.type == tokenize.STRING and tok.string.lstrip("rbfuRBFU").startswith(('"""', "'''")):
            out.update(range(tok.start[0], tok.end[0] + 1))
    return out


def spots_for(rel, lineno, line, is_py):
    res = []
    for old, new, why in MANUAL.get((rel, lineno), []):
        if line.count(old) >= 1:
            i = line.find(old)
            res.append((line[:i] + new + line[i + len(old):], why))
    table = PY_SPOTS if is_py else SH_SPOTS
    code = line
    if not is_py:   # never mutate inside a trailing comment
        h = re.search(r"\s#\s", line)
        code = line[:h.start()] if h else line
    for rx, fn, why in table:
        for m in rx.finditer(code):
            if fn is None:   # the `|| VAR=VALUE` fallback: a command substitution is dropped, a value is changed
                v = m.group(2)
                if v.startswith("$("):
                    rep, why = "|| :", "bound/fallback command not applied (|| VAR=$(..) -> || :)"
                elif v == '""':
                    rep = f"|| {m.group(1)}=" + ("4" if rel.endswith("host_capacity.sh") else "HEAD")
                    why = "empty fallback replaced by a plausible value"
                else:
                    rep = f"|| {m.group(1)}=" + ("zz" if v.startswith(chr(34)) else ("8" if v == "7" else "7"))
                    why = "fallback value changed"
                new = line[:m.start()] + rep + line[m.end():]
            else:
                new = line[:m.start()] + fn(m) + line[m.end():]
            if new != line and all(new != r[0] for r in res):
                res.append((new, why))
    return res


def run(cmd, env=None, bound=90):
    try:
        r = subprocess.run(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=bound)
        return r.returncode, r.stdout
    except subprocess.TimeoutExpired:
        return 124, "timeout"


def first_fail(out):
    """The first line naming what failed (the pinning test), else the last non-empty line."""
    for ln in out.splitlines():
        if re.match(r"\s*(FAIL|NEEDLE FAIL|GOLD|META|STUBS|BLIND|Traceback)", ln):
            return ln.strip()[:160]
    tail = [ln for ln in out.splitlines() if ln.strip()]
    return tail[-1].strip()[:160] if tail else "(no output)"


def suite(rel, wt, sbx, mutated_text, bound):
    """Write the (possibly mutated) file into a fresh copy, run the pinning suite; returns (rc, why) rc 0 = passed."""
    env = dict(os.environ)
    if rel == "scripts/lib/host_capacity.sh":
        lib = os.path.join(sbx, "lib.sh")
        with open(lib, "w") as fh:
            fh.write(mutated_text)
        env["HC_PROPERTY_SHELLS"] = "bash"
        rc, out = run(["timeout", "-k", "5", str(bound), "bash", os.path.join(wt, "scripts/lib/test_host_capacity.sh"),
                       "--lib", lib], env, bound + 15)
        return rc, ("all suites passed" if rc == 0 else f"test_host_capacity rc {rc}: {first_fail(out)}")
    tree = os.path.join(sbx, "tree")
    for sub in ("scripts/gates", "scripts/host_limits"):
        os.makedirs(os.path.join(tree, sub), exist_ok=True)
    for f in ("scripts/gates/cm_host_limits_derived.sh", "scripts/host_limits/scan_host_literals.py",
              "scripts/host_limits/test_scan_host_literals_base.py"):
        shutil.copy(os.path.join(wt, f), os.path.join(tree, f))
    with open(os.path.join(tree, rel), "w") as fh:
        fh.write(mutated_text)
    sc = os.path.join(tree, "scripts/host_limits/scan_host_literals.py")
    steps = [(["python3", sc, "--selftest", "--root", tree], "selftest"),
             (["python3", os.path.join(tree, "scripts/host_limits/test_scan_host_literals_base.py")], "base helpers"),
             (["bash", GOLD], "gate gold cases")]
    env["GOLD_SRC"] = tree
    for cmd, name in steps:
        rc, out = run(cmd, env, bound)
        if rc != 0:
            return rc, f"{name} rc {rc}: {first_fail(out)}"
    return 0, "all suites passed"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wt", required=True)
    ap.add_argument("--status", required=True)
    ap.add_argument("--file", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only")
    ap.add_argument("--bound", type=int, default=90)
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    rel, wt = a.file, a.wt
    src_path = os.path.join(wt, rel)
    text = open(src_path, encoding="utf-8").read()
    lines = text.split("\n")
    is_py = rel.endswith(".py")
    prose = docstring_lines(text) if is_py else set()
    if not resolve_manual(rel, lines):
        return 2
    rows = {}
    for ln in open(a.status, encoding="utf-8"):
        p = ln.rstrip("\n").split("\t")
        if len(p) >= 5 and p[0] == rel and p[-1] == "added":
            rows[int(p[1])] = p[2]
            # the status TSV must describe THIS text (a shifted file would put a spot on the wrong line)
            if lines[int(p[1]) - 1].replace("\t", " ").strip() != p[3].strip():
                print(f"BLIND: status row {rel}:{p[1]} does not match the file text", file=sys.stderr)
                return 2
    if not rows:
        print(f"no added rows for {rel}")
        return 2
    only = {int(x) for x in a.only.split(",")} if a.only else None
    plan = []
    for n in sorted(rows):
        if only and n not in only:
            continue
        line = lines[n - 1]
        if n in prose:
            plan.append((n, rows[n], None, "PROSE (docstring)"))
            continue
        sp = spots_for(rel, n, line, is_py)
        if not sp:
            plan.append((n, rows[n], None, "NO-SPOT"))
        for new, why in sp:
            plan.append((n, rows[n], new, why))
    if a.list:
        for n, mk, new, why in plan:
            print(f"{n}\t{mk}\t{why}\t{(new or '').strip()[:110]}")
        print(f"spots: {sum(1 for p in plan if p[2] is not None)}, rows: {len(rows)}")
        return 0
    os.makedirs(os.path.join(DEV, "tmp"), exist_ok=True)
    base = tempfile.mkdtemp(prefix="sweep_", dir=os.path.join(DEV, "tmp"))
    # every delete below is inside this fresh mkdtemp directory (the Python form of a ${VAR:?} guard)
    assert base and os.path.isabs(base) and base.startswith(os.path.join(DEV, "tmp") + os.sep), base
    res, bad = [], 0
    try:
        os.makedirs(os.path.join(base, "control"))
        c_rc, c_why = suite(rel, wt, os.path.join(base, "control"), text, a.bound)
        print(f"CONTROL {rel}: rc {c_rc} ({c_why})", flush=True)
        if c_rc != 0:
            return 2
        for i, (n, mk, new, why) in enumerate(plan):
            if new is None:
                res.append((n, mk, why, "", "-", ""))
                print(f"{why:9} {rel}:{n}", flush=True)
                continue
            mut = lines[:]
            mut[n - 1] = new
            mtext = "\n".join(mut)
            assert sum(1 for x, y in zip(lines, mut) if x != y) == 1
            if is_py:
                try:
                    compile(mtext, rel, "exec")
                except SyntaxError as e:
                    res.append((n, mk, why, new.strip(), "BROKEN", f"SyntaxError {e.msg}"))
                    bad += 1
                    print(f"BROKEN    {rel}:{n} {why}", flush=True)
                    continue
            else:
                r = subprocess.run(["bash", "-n", "/dev/stdin"], input=mtext, text=True, capture_output=True)
                if r.returncode != 0:
                    res.append((n, mk, why, new.strip(), "BROKEN", "bash -n failed"))
                    bad += 1
                    print(f"BROKEN    {rel}:{n} {why}", flush=True)
                    continue
            sbx = os.path.join(base, f"m{i}")
            os.makedirs(sbx)
            t0 = time.time()
            rc, why2 = suite(rel, wt, sbx, mtext, a.bound)
            dt = time.time() - t0
            state = "SURVIVED" if rc == 0 else ("HUNG" if rc in (124, 137) else "KILLED")
            bad += state != "KILLED"
            res.append((n, mk, why, new.strip(), state, f"{why2} {dt:.0f}s"))
            print(f"{state:9} {rel}:{n} {why} ({why2}, {dt:.0f}s)", flush=True)
            shutil.rmtree(sbx, ignore_errors=True)
    finally:
        shutil.rmtree(base, ignore_errors=True)
    with open(a.out, "w", encoding="utf-8") as fh:
        fh.write("line\tmarker\tspot\tmutant line\tresult\tdetail\n")
        for r in res:
            fh.write("\t".join(str(x).replace("\t", " ") for x in r) + "\n")
    k = sum(1 for r in res if r[4] == "KILLED")
    s = sum(1 for r in res if r[4] in ("SURVIVED", "HUNG", "BROKEN"))
    print(f"SWEEP {rel}: {k} killed, {s} not killed (survived/hung/broken), "
          f"{sum(1 for r in res if r[4] == '-')} rows without a spot (prose or no-spot)")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
