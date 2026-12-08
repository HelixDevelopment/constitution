#!/usr/bin/env python3
"""pinset_model.py — exhaustive state model for the §11.4.305 structural re-scope of 2026-12-08 (vehicle anchor2).

Purpose: the round-1..5 reviews of §11.4.305 kept finding one class (C4 in the dossier): the row model mixed the
FIX facts (which commits a pin carries), the ROW lifecycle and the CONTRIBUTION lifecycle. This model checks the
rewritten rules of clauses (D) and (E) over every combination, and shows that the round-5 rules (4a941797) fail.

Model A — return over a shared fork pin (clause (D)): 3 rows share one pin; per row: lifecycle state (all states of
clause (F), parsed from Constitution.md), carried-by-pin (a FACT from the fix commits, independent of the state),
re-run result on the candidate mainstream pin (RED / GREEN). Trigger: any open, carried row with a GREEN re-run.
Invariants: I1 no carried row whose fix still needs the fork is left behind by a return; I1b a return never ends an
operator-retained-fork row silently; I2 a return never rewrites a row that was terminal; I3 when every carried row
is GREEN and none is retained or replaced, the return proceeds (no false refusal, §11.4.201(1)); I4 a carried
operator-replaced-dependency row is reported as an integrity error; I5 a RED re-run of a returned-to-mainstream row
opens a recurrence item.
Model B — expiry and escalation (clause (E)): per row: lifecycle state, contribution state (parsed from (F), plus
`none`), expiry passed or not. Invariants: E1 (E) never changes the state of a terminal row; E2 an open row past its
expiry, or whose contribution is stale or unreadable, is escalated with decisions (1)-(4); E3 a terminal row whose
contribution is stale or unreadable gets a branch-only escalation (no orphan branch, no row change); E4 a terminal
row is never asked for an expiry decision (no false demand).
Usage: python3 -I pinset_model.py <constitution-root>   Exit: 0 as expected · 1 not as expected · 2 environment.
Classification: universal (§11.4.17); hermetic, no network, no model calls.
"""
import itertools, re, sys

def vocab(root):
    s = open(root + "/Constitution.md", encoding="utf-8").read()
    c = s[s.index("### §11.4.305 — "):]
    f = c[c.index("**(F) CLOSED VOCABULARIES.**"):]
    life = re.search(r"Lifecycle state of a fork-register row: ((?:`[a-z-]+`(?: / )?)+);", f)
    states = re.findall(r"`([a-z-]+)`", life.group(1))
    if "the terminal states are `returned-to-mainstream` and the three `operator-*` states, and the other seven are the open lifecycle states" not in f:
        raise SystemExit("ENV: terminal/open sentence of (F) not found (control needle)")
    term = [x for x in states if x == "returned-to-mainstream" or x.startswith("operator-")]
    opn = [x for x in states if x not in term]
    cs = re.search(r"Contribution state, as read back: ((?:`[a-z-]+`(?: / )?)+);", f)
    contrib = re.findall(r"`([a-z-]+)`", cs.group(1)) + ["superseded", "abandoned-unreadable"]
    if len(states) != 11 or len(term) != 4 or len(opn) != 7 or "stale" not in contrib or "unreadable" not in contrib:
        raise SystemExit("ENV: vocabulary parse is not the expected shape: %d/%d/%d" % (len(states), len(term), len(opn)))
    return opn, term, contrib

OPEN, TERM, CONTRIB = vocab(sys.argv[1] if len(sys.argv) > 1 else ".")

# ── Model A ──────────────────────────────────────────────────────────────────────────────────────────────────
def a_old_canon(rows, trig):   # 4a941797 Terms: pin set = non-terminal carried rows; close the pin set
    S = [r for r in rows if rows[r]["c"] and rows[r]["s"] not in TERM]
    if any(rows[r]["m"] == "RED" for r in S): return ("refuse", {})
    return ("return", {r: "returned-to-mainstream" for r in S})
def a_old_compact(rows, trig): # 4a941797 compact: every fix the pin carries re-run; close them all
    S = [r for r in rows if rows[r]["c"]]
    if any(rows[r]["m"] == "RED" for r in S): return ("refuse", {})
    return ("return", {r: "returned-to-mainstream" for r in S})
def a_new(rows, trig, *, release=True, open_only=True, integrity=True, rerun_all=True, regress=True):
    S = [r for r in rows if rows[r]["c"]]                                   # PIN SET: every carried row, any state
    if integrity and any(rows[r]["s"] == "operator-replaced-dependency" for r in S): return ("integrity-error", {})
    reg = {r for r in S if rows[r]["s"] == "returned-to-mainstream" and rows[r]["m"] == "RED"} if regress else set()
    if any(rows[r]["m"] == "RED" for r in S if rerun_all or rows[r]["s"] in OPEN): return ("refuse", {"_recurrence": reg})
    if release and any(rows[r]["s"] == "operator-retained-fork" for r in S): return ("ask-release", {})
    return ("return", {r: "returned-to-mainstream" for r in S if rows[r]["s"] in OPEN or not open_only})
A_RULES = {
    "OLD-CANON(4a941797)": a_old_canon, "OLD-COMPACT(4a941797)": a_old_compact, "NEW": a_new,
    "P1-no-release": lambda r, t: a_new(r, t, release=False), "P2-close-terminal-too": lambda r, t: a_new(r, t, open_only=False),
    "P3-no-integrity": lambda r, t: a_new(r, t, integrity=False), "P4-rerun-open-only": lambda r, t: a_new(r, t, rerun_all=False),
    "P5-no-recurrence-item": lambda r, t: a_new(r, t, regress=False),
    "CTL-trigger-only": lambda r, t: ("return", {t: "returned-to-mainstream"}), "CTL-refuse-always": lambda r, t: ("refuse", {}),
}
def model_a():
    viol = {k: dict.fromkeys(["I1", "I1b", "I2", "I3", "I4", "I5"], 0) for k in A_RULES}; cases = 0
    per_row = [(s, c, m) for s in OPEN + TERM for c in (True, False) for m in ("RED", "GREEN")]
    for combo in itertools.product(per_row, repeat=3):
        rows = {k: {"s": v[0], "c": v[1], "m": v[2]} for k, v in zip("XYZ", combo)}
        for trig in "XYZ":
            t = rows[trig]
            if not (t["c"] and t["s"] in OPEN and t["m"] == "GREEN"): continue
            cases += 1
            car = [r for r in rows if rows[r]["c"]]
            contradiction = any(rows[r]["s"] == "operator-replaced-dependency" for r in car)
            clean = all(rows[r]["m"] == "GREEN" for r in car) and not any(rows[r]["s"] in ("operator-retained-fork", "operator-replaced-dependency") for r in car)
            regression = any(rows[r]["s"] == "returned-to-mainstream" and rows[r]["m"] == "RED" for r in car)
            for name, fn in A_RULES.items():
                verdict, ch = fn(rows, trig); v = viol[name]
                if verdict == "return":
                    if any(rows[r]["m"] == "RED" and rows[r]["s"] in OPEN + ["operator-retained-fork", "returned-to-mainstream"] for r in car): v["I1"] += 1
                    if any(rows[r]["s"] == "operator-retained-fork" for r in car): v["I1b"] += 1
                    if any(rows[r]["s"] in TERM and r in ch for r in rows): v["I2"] += 1
                elif clean: v["I3"] += 1
                if contradiction and verdict != "integrity-error": v["I4"] += 1
                if regression and not contradiction and not ch.get("_recurrence"): v["I5"] += 1
    return cases, viol

# ── Model B ──────────────────────────────────────────────────────────────────────────────────────────────────
LIVE = ("open", "review-open", "patch-posted", "changes-requested", "stale", "unreadable")
def b_old(st, cst, expired):   # 4a941797 (E): every row carries an expiry; expiry or stale/unreadable -> (1)-(4), (2)-(4) close the row
    if expired or cst in ("stale", "unreadable"): return ("decide-1-4", "operator-retained-fork")
    return ("none", st)
def b_new(st, cst, expired, *, expiry_all=False, branch_changes_row=False, stale_needs_expiry=False):
    if st in OPEN:
        trig = expired or (cst in ("stale", "unreadable") and not stale_needs_expiry) or (stale_needs_expiry and expired)
        return ("decide-1-4", "operator-retained-fork") if trig else ("none", st)
    if expiry_all and expired: return ("decide-1-4", "operator-retained-fork")
    if cst in ("stale", "unreadable"): return ("branch-only", "operator-retained-fork" if branch_changes_row else st)
    return ("none", st)
B_RULES = {"OLD(4a941797)": b_old, "NEW": b_new,
           "Q1-expiry-on-terminal": lambda s, c, e: b_new(s, c, e, expiry_all=True),
           "Q2-branch-escalation-changes-row": lambda s, c, e: b_new(s, c, e, branch_changes_row=True),
           "Q3-stale-only-with-expiry": lambda s, c, e: b_new(s, c, e, stale_needs_expiry=True),
           "CTL-never-escalate": lambda s, c, e: ("none", s)}
def model_b():
    viol = {k: dict.fromkeys(["E1", "E2", "E3", "E4"], 0) for k in B_RULES}; cases = 0
    for st in OPEN + TERM:
        for cst in CONTRIB + ["none"]:
            for expired in ((True, False) if st in OPEN else (False, True)):
                cases += 1
                for name, fn in B_RULES.items():
                    act, new_st = fn(st, cst, expired); v = viol[name]
                    if st in TERM and new_st != st: v["E1"] += 1
                    if st in OPEN and (expired or cst in ("stale", "unreadable")) and act != "decide-1-4": v["E2"] += 1
                    if st in TERM and cst in ("stale", "unreadable") and act != "branch-only": v["E3"] += 1
                    if st in TERM and act == "decide-1-4": v["E4"] += 1
    return cases, viol

def main():
    ok = True
    ca, va = model_a(); cb, vb = model_b()
    print("vocabulary from (F): open=%d %s terminal=%d %s" % (len(OPEN), OPEN, len(TERM), TERM))
    print("model A cases:", ca)
    for k, v in va.items(): print("  %-24s %s" % (k, " ".join("%s=%d" % kv for kv in v.items())))
    print("model B cases:", cb)
    for k, v in vb.items(): print("  %-34s %s" % (k, " ".join("%s=%d" % kv for kv in v.items())))
    want_zero = ["NEW"]
    for k in want_zero:
        if any(va[k].values()) or any(vb[k].values()): ok = False; print("NOT AS EXPECTED:", k, "has violations")
    for k in [x for x in va if x != "NEW"]:
        if not any(va[k].values()): ok = False; print("NOT AS EXPECTED: A rule survived (no violation):", k)
    for k in [x for x in vb if x != "NEW"]:
        if not any(vb[k].values()): ok = False; print("NOT AS EXPECTED: B rule survived (no violation):", k)
    if va["CTL-trigger-only"]["I1"] == 0 or va["CTL-refuse-always"]["I3"] == 0: ok = False; print("NOT AS EXPECTED: control needle")
    print("RESULT:", "as expected (NEW 0 violations; every old rule, mutant and control killed)" if ok else "NOT as expected")
    return 0 if ok else 1
sys.exit(main())
