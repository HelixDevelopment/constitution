#!/usr/bin/env python3
"""tests/sync/test_exit0_s2a_mutations.py -- paired mutations of CON-537 exit-0 slice S2a (decision table, checker).

Part 1 (derived mechanically from the table, in process): for every row, every other verdict; every row dropped; every
adjacent pair swapped; every allowed value dropped from a condition; every condition key dropped. A mutant is KILLED
when the whole-space comparison against the independent oracle of tests/sync/test_exit0_s2a.py differs. Survivors must be
listed in EQUIVALENT with the proof, else this file exits 1.
Part 2 (textual, one change of the engine each, run against the S2a suite via SYNC_ENGINE_PY): the checker/aggregate/
mapping mutants. Usage: python3 -I tests/sync/test_exit0_s2a_mutations.py [--part1|--part2]   Classification: universal (section 11.4.17).
"""
import importlib.util
import itertools
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
SUITE = os.path.join(HERE, "test_exit0_s2a.py")


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# Survivors proven equivalent: name -> proof. A mutant whose result is identical on all 128000 states under the oracle's own semantics.
EQUIVALENT = {
    "drop-row:R3c": "R3c (H=unknown -> unsettled) falls to R6/R8, both unsettled for every state (R6 is unsettled for every sub-reason)",
    "drop-key:R3c:T": "R3c without T: the extra states (T absent/g, W=absent, H=unknown) are placed earlier or fall to R8/R6, unsettled",
    "drop-key:R3c:H": "R3c without H: H=normal and skip-worktree are placed by R3a/R3b above it; assume-unchanged falls to R8, unsettled",
    "drop-val:R3c:T:f": "R3c for T=f is R8 (unsettled) in every state", "drop-val:R3c:T:x": "same as T:f", "drop-val:R3c:T:l": "same as T:f",
    "drop-row:R8": "exit0_path_verdict maps 'no row matched' to unsettled, the same verdict as R8; the suite test_total_and_every_row_live pins R8 as the catch-all last row",
    "verdict:R0b:r6": "no state R0b matches has a racy sub-reason with conv False, so r6 resolves to unsettled there (S2b: only that combination becomes compare-pre), the same verdict as R0b",
    "verdict:R3c:r6": "no state R3c matches has a racy sub-reason with conv False and W in f/x, so r6 resolves to unsettled there, the same verdict as R3c",
}


OUTSIDE_LEGACY = ("R5h",)  # rows whose condition reads a dimension that is constant on the legacy sub-space (T9a covers them)


def part1():
    T = load(SUITE, "s2a_suite")
    E = T.E
    base = E.EXIT0_TABLE
    # Part 1 runs on the LEGACY sub-space (the four real Q values, G fail, K none: 128000 states, where the structural replacement
    # changes nothing); the full 960000-state space is covered by the whole-space tests and extended here by task T9a. Rows that
    # only act outside the legacy sub-space (R5h reads K) cannot be killed here: they are skipped by name, not hidden.
    legacy = {k: v for k, v in T.DOM.items() if k not in ("G", "K")}
    legacy["Q"] = tuple(q for q in legacy["Q"] if q != "missing")
    states = [dict(zip(legacy, st), G="fail", K="none") for st in itertools.product(*legacy.values())]
    want = [T.oracle(**s) for s in states]
    want_r = [T.oracle(**s, racy_noconv=True) for s in states]  # the same space with R6 resolved as racy, no conversion

    def killed(tab):
        for s, w, wr in zip(states, want, want_r):
            if E.exit0_path_verdict(s, table=tab) != w or E.exit0_path_verdict(dict(s, sub="racy", conv=False), table=tab) != wr:
                return True
        return False

    def disjoint_or_same(a, b):
        """Proof that swapping adjacent rows a, b is equivalent: no state matches both with different verdicts."""
        for s in states:
            if E.exit0_first_row(s, table=(a,)) == 0 and E.exit0_first_row(s, table=(b,)) == 0 and a[2] != b[2]:
                return False
        return True

    muts = []
    rows = list(base)
    for i, (n, c, v) in enumerate(rows):
        if n in OUTSIDE_LEGACY:
            continue
        for nv in ("done", "failed", "unsettled", "compare", "r6"):
            if nv != v:
                muts.append((f"verdict:{n}:{nv}", tuple(rows[:i] + [(n, c, nv)] + rows[i + 1:])))
        muts.append((f"drop-row:{n}", tuple(rows[:i] + rows[i + 1:])))
        if i + 1 < len(rows) and rows[i + 1][0] not in OUTSIDE_LEGACY:
            r2 = list(rows)
            r2[i], r2[i + 1] = r2[i + 1], r2[i]
            muts.append((f"swap:{n}:{rows[i + 1][0]}", tuple(r2)))
        for k, want_v in c.items():
            c2 = {kk: vv for kk, vv in c.items() if kk != k}
            muts.append((f"drop-key:{n}:{k}", tuple(rows[:i] + [(n, c2, v)] + rows[i + 1:])))
            if not isinstance(want_v, str):
                for x in want_v:
                    c3 = dict(c)
                    c3[k] = tuple(y for y in want_v if y != x)
                    if c3[k]:
                        muts.append((f"drop-val:{n}:{k}:{x}", tuple(rows[:i] + [(n, c3, v)] + rows[i + 1:])))
    surv, ok, eq_swap, stale = [], 0, 0, []
    # RM-DN1-02 (S2a review F5): R1 before R4a is equivalent by construction; proven here over the whole space.
    names = [r[0] for r in base]
    moved = list(base)
    moved.insert(names.index("R4a"), moved.pop(names.index("R1")))
    diff = sum(1 for s_ in states if E.exit0_path_verdict(s_, table=tuple(moved)) != E.exit0_path_verdict(s_))
    print(f"RM-DN1-02: R1 moved above R4a changes {diff} of {len(states)} verdicts (equivalent iff 0)")
    if diff:
        return False
    for name, tab in muts:
        if killed(tab):
            ok += 1
            if name in EQUIVALENT:
                print(f"  STALE EQUIVALENT entry (its mutant is killed): {name}")
                stale.append(name)
        elif name.startswith("swap:") and disjoint_or_same(*[base[[r[0] for r in base].index(n)] for n in name.split(":")[1:]]):
            eq_swap += 1  # proven equivalent mechanically
        else:
            surv.append(name)
    bad = [s for s in surv if s not in EQUIVALENT]
    print(f"part 1: {len(muts)} mutants, {ok} killed, {eq_swap} adjacent swaps proven equivalent (no state matches both rows with different verdicts), {len(surv)} other survivors, {len(surv) - len(bad)} of them proven equivalent by hand")
    for s in surv:
        print(("  EQUIVALENT " if s in EQUIVALENT else "  SURVIVOR   ") + s)
    return not bad and not stale


MUTANTS = [
    ("T01", "unknown value is not fail-closed", "    if any(o.get(k) not in vals for k, vals in EXIT0_DIMS.items()):\n        return \"unsettled\", \"DOMAIN\"\n", "    pass\n"),
    ("T02", "in_a=False is not done", 'return ("done", "NOT-AFFECTED") if o["in_a"] is False else ("unsettled", "IN-A-INVALID")', 'return "unsettled", "IN-A-INVALID"'),
    ("T03", "R6 racy/no conversion resolved by the R5/R7 target-blob compare (S2a review F1)",
     '        return "compare-pre", prefix + "R6"\n    return "unsettled", prefix + "R6"',
     '        return "compare", prefix + "R6"\n    return "unsettled", prefix + "R6"'),
    ("T20", "missing X read as none (F4/RV01)", "o.get(k) not in vals for k, vals in EXIT0_DIMS.items()", "o.get(k, vals[0]) not in vals for k, vals in EXIT0_DIMS.items()"),
    ("T21", "in_a other than False is done (F3)", 'return ("done", "NOT-AFFECTED") if o["in_a"] is False else ("unsettled", "IN-A-INVALID")', 'return "done", "NOT-AFFECTED"'),
    ("T22", "unsettled verdict resolved by the outcome (F4/RV04)", 'layer2_verdict(outcome) if verdict == "compare" else verdict', 'layer2_verdict(outcome) if verdict != "done" else verdict'),
    ("T05", "racy-first sub-reason (F-B2 reversed)", 'return "over" if over else "nots" if not usable else "racy" if racy else None',
     'return "over" if over else "racy" if racy else "nots" if not usable else None'),
    ("T06", "bound not first", 'return "over" if over else "nots" if not usable else "racy" if racy else None',
     'return "nots" if not usable else "over" if over else "racy" if racy else None'),
    ("T07", "layer 2: prefix is done", 'return {"equal": "done", "prefix": "failed", "other": "done", "undecidable": "unsettled"}.get(outcome, "unsettled")', 'return {"equal": "done", "prefix": "done", "other": "done", "undecidable": "unsettled"}.get(outcome, "unsettled")'),
    ("T08", "layer 2: undecidable is done", '"undecidable": "unsettled"', '"undecidable": "done"'),
    ("T09", "layer 2: unknown outcome is done", 'return {"equal": "done", "prefix": "failed", "other": "done", "undecidable": "unsettled"}.get(outcome, "unsettled")', 'return {"equal": "done", "prefix": "failed", "other": "done", "undecidable": "unsettled"}.get(outcome, "done")'),
    ("T10", "layer 2: other is failed", 'return {"equal": "done", "prefix": "failed", "other": "done", "undecidable": "unsettled"}.get(outcome, "unsettled")', 'return {"equal": "done", "prefix": "failed", "other": "failed", "undecidable": "unsettled"}.get(outcome, "unsettled")'),
    ("T11", "aggregate: unsettled does not block", 'if v != "done" and first_bad is None:', 'if v == "never" and first_bad is None:'),
    ("T12", "aggregate: names the last failed", '        if v == "failed":\n            return {"verdict": "failed", "path": path}\n', '        if v == "failed":\n            first_bad = path\n            continue\n'),
    ("T13", "aggregate: an earlier unsettled hides a later failed", '        if v == "failed":\n            return {"verdict": "failed", "path": path}\n',
     '        if v == "failed" and first_bad is None:\n            return {"verdict": "failed", "path": path}\n'),
    ("T14", "class map: fileMode ignored", '        return "x" if cmap[0] else "f"', '        return "x"'),
    ("T15", "class map: symlinks ignored", '    return "l" if cmap[1] else "f"', '    return "l"'),
    ("T16", "class map: unknown M defaults permissive", "    if cmap is None:\n        return None\n    if cls == \"x\":", "    if cmap is None:\n        return cls\n    if cls == \"x\":"),
    ("T17", "map applied to P only", 'for k in "PTW" if', 'for k in "P" if'),
    ("T18", "compare resolved by the wrong function", "layer2_verdict(outcome) if verdict == \"compare\" else verdict", "verdict"),
    ("T19", "first-row matching: equality sentinel compares to T always", "(o[k] == o[want[1]]) if isinstance(want, str)", "(o[k] == o[\"T\"]) if isinstance(want, str)"),
]


def part2():
    if not os.path.isfile(SUITE):
        return False
    src = open(ENGINE).read()
    only = None
    scratch = tempfile.mkdtemp(prefix="s2amut.")
    surv = []
    try:
        for mid, desc, a, b in MUTANTS:
            if src.count(a) != 1:
                print(f"  {mid}: ANCHOR MISSING OR DUPLICATED ({src.count(a)})")
                surv.append(mid)
                continue
            if a == b:
                print(f"  {mid}: {desc}: NOT A MUTATION (anchor equals replacement)")
                surv.append(mid)
                continue
            mp = os.path.join(scratch, mid + ".py")
            with open(mp, "w") as f:
                f.write(src.replace(a, b))
            p = subprocess.run(["python3", "-I", SUITE], env=dict(os.environ, SYNC_ENGINE_PY=mp), capture_output=True, text=True)
            print(f"  {mid}: {desc}: {'KILLED' if p.returncode else 'SURVIVED'}")
            if not p.returncode:
                surv.append(mid)
    finally:
        real, base_tmp = os.path.realpath(scratch), os.path.realpath(tempfile.gettempdir())
        if os.path.isdir(real) and os.path.dirname(real) == base_tmp and os.path.basename(real).startswith("s2amut."):
            shutil.rmtree(real)
    print(f"part 2: {len(MUTANTS)} mutants, {len(surv)} survivors {surv}")
    return not surv


if __name__ == "__main__":
    a = sys.argv[1:]
    ok = True
    if "--part2" not in a:
        ok = part1() and ok
    if "--part1" not in a:
        ok = part2() and ok
    sys.exit(0 if ok else 1)
