#!/usr/bin/env python3
"""§11.4.276(C) class-exhaustive path enumeration for §11.4.305 (round-3 finding A1(b) / A6 / earlier 12).

Enumerates every (lifecycle state x contribution state x contribution channel) cell of the §11.4.305
fork-register model and checks, for each cell, that every path reaches a terminal state, that the
clause (D) return is reachable without an operator decision whenever mainstream holds a fix, and that
a terminal state is reached only with the contribution branch retired (or owned by a tracked item).

The transition table below is the author's ENCODING of the clause text; the instrument checks that
encoding, not the prose itself. Two rule sets are encoded: 'r2' (the text at c5242a16) and 'r3'
(the round-3 text). Control needles: the closed vocabularies are parsed out of the canonical block
of the Constitution.md given on the command line and must equal the encoded sets (a known-present
state must be found, a fabricated one must not); a negative control removes one r3 rule and must
make the instrument report a failure.

Usage: enum_paths.py <Constitution.md> <ruleset r2|r3> [--drop-rule NAME] [--tsv OUT]
Exit: 0 every check holds · 1 a check fails · 2 the instrument is blind (vocabulary mismatch / unreadable).
"""
import re, sys, itertools, collections

args = sys.argv[1:]
if len(args) < 2:
    print(__doc__); sys.exit(2)
canon_path, RS = args[0], args[1]
drop = args[args.index("--drop-rule") + 1] if "--drop-rule" in args else None
tsv_out = args[args.index("--tsv") + 1] if "--tsv" in args else None

# ---------- control needle: parse the closed vocabularies from the canonical block ----------
try:
    text = open(canon_path, encoding="utf-8").read()
except OSError as e:
    print("BLIND: cannot read", canon_path, e); sys.exit(2)
m = re.search(r"^### §11\.4\.305 — .*?(?=^### §|\Z)", text, re.S | re.M)
if not m:
    print("BLIND: §11.4.305 canonical block not found"); sys.exit(2)
blk = m.group(0)
def vocab(lead, stop):
    mm = re.search(re.escape(lead) + r"(.*?)" + re.escape(stop), blk, re.S)
    if not mm:
        print("BLIND: vocabulary sentence not found:", lead); sys.exit(2)
    return set(re.findall(r"`([a-z][a-z-]*)`", mm.group(1)))
LIFE_T = vocab("Lifecycle state of a fork-register row:", "; every state")
CHAN_T = vocab("Contribution channel:", "Contribution state")
CST_T = vocab("Contribution state, as read back:", "(`unreadable` is never")
if "returned-to-mainstream" not in LIFE_T or "fork-teleported" in LIFE_T:
    print("BLIND: control needle failed on the lifecycle vocabulary"); sys.exit(2)

TERMINAL = {"returned-to-mainstream", "operator-retained-fork", "operator-replaced-dependency", "operator-workaround"}
LIFE = {"forked", "fork-pinned", "upstream-pr-prepared", "upstream-pr-open", "upstream-merged",
        "security-private", "blocked-cla"} | TERMINAL
if RS == "r2":
    LIFE = LIFE | {"fixed-upstream-differently"}
CHAN = {"fork-pull-request", "review-ref", "mailing-list-patch"}
CST = {"open", "review-open", "patch-posted", "changes-requested", "merged", "closed-unmerged",
       "superseded", "stale", "unreadable"}
for name, enc, parsed in (("lifecycle", LIFE, LIFE_T), ("channel", CHAN, CHAN_T), ("contribution", CST, CST_T)):
    if enc != parsed:
        print("BLIND: encoded %s vocabulary differs from the text: only-encoded=%s only-text=%s"
              % (name, sorted(enc - parsed), sorted(parsed - enc)))
        sys.exit(2)
print("NEEDLE: vocabularies parsed from %s match the %s encoding (%d lifecycle, %d contribution, %d channel); "
      "fabricated state absent" % (canon_path, RS, len(LIFE), len(CST), len(CHAN)))

OPENING = {"fork-pull-request": "open", "review-ref": "review-open", "mailing-list-patch": "patch-posted"}
OPENISH = {"open", "review-open", "patch-posted", "changes-requested"}
NONE = "none"   # no contribution opened yet (contribution state field empty)
CST_ALL = CST | {NONE}

def valid(life, cst, ch):
    """(True, '') or (False, reason): cells no rule can produce are scoped out with the clause that rules them out."""
    if cst in ("open", "review-open", "patch-posted") and OPENING[ch] != cst:
        return False, "opening state of another channel ((F) channel vocabulary)"
    if life in ("forked", "fork-pinned", "upstream-pr-prepared", "blocked-cla", "security-private") and cst != NONE:
        return False, "no contribution is opened before (B)(8); (I) keeps a security fix off every channel"
    if life == "upstream-pr-open" and cst in (NONE, "merged"):
        return False, "open row needs an opened contribution; a merged read-back moves the row to upstream-merged"
    if life == "upstream-merged" and cst != "merged":
        return False, "upstream-merged is entered only on a merged read-back"
    if life == "fixed-upstream-differently":
        return True, ""  # r2 only: listed state, no defined entry or exit (finding A6)
    if life == "returned-to-mainstream" and cst not in (NONE, "merged", "closed-unmerged", "superseded"):
        return False, "(D)(5) closes the row only after the contribution branch retired; an open/stale/unreadable contribution has not"
    return True, ""

# A state is (life, cst, ch, mfix, expired, decided). mfix: none | ours | different.
def retire_ok(life, cst, mfix, decided):
    """May the contribution branch retire? (§11.4.288 amendment note (3)(b))."""
    if life in ("forked", "fork-pinned", "security-private"):
        return True  # no contribution branch exists yet
    if RS == "r2":
        return cst in ("merged", "superseded") or (cst == "closed-unmerged" and decided)
    if cst in ("merged", "superseded"):
        return True
    if cst == "closed-unmerged" and (decided or mfix != "none"):
        return True
    if cst == "stale" and decided:
        return True
    if cst == NONE and (decided or mfix != "none") and "never-opened-retire" != drop:
        return True
    return False

def events(s):
    life, cst, ch, mfix, exp, dec = s
    out = []
    def add(name, ns): out.append((name, ns))
    if life in TERMINAL:
        return out
    if life == "forked":
        add("pin (B)(6)", ("fork-pinned", cst, ch, mfix, exp, dec))
        add("security fix (I)", ("security-private", cst, ch, mfix, exp, dec))
    if life == "security-private":
        add("disclosure point (I)(5)", ("fork-pinned", cst, ch, mfix, exp, dec))
    if life == "fork-pinned":
        add("no account (C)(2)", ("upstream-pr-prepared", NONE, ch, mfix, exp, dec))
        add("CLA missing (C)(3)", ("blocked-cla", NONE, ch, mfix, exp, dec))
    if life in ("fork-pinned", "upstream-pr-prepared", "blocked-cla") and (mfix == "none" or RS == "r2"):
        # r3: once mainstream holds a fix the project goes to (D); it never opens a contribution for a fixed defect
        add("contribute (B)(8)", ("upstream-pr-open", OPENING[ch], ch, mfix, exp, dec))
    if life == "upstream-pr-open":
        if cst in OPENISH:
            if cst != "changes-requested":
                add("read-back changes-requested", (life, "changes-requested", ch, mfix, exp, dec))
            else:
                add("new commits (C)(6)", (life, OPENING[ch], ch, mfix, exp, dec))
            add("read-back merged", ("upstream-merged", "merged", ch, "ours", exp, dec))
            add("read-back closed-unmerged", (life, "closed-unmerged", ch, mfix, exp, dec))
            add("read-back stale", (life, "stale", ch, mfix, exp, dec))
            add("rebase request -> superseded (C)(6)", (life, "superseded", ch, mfix, exp, dec))
            add("read-back unreadable", (life, "unreadable", ch, mfix, exp, dec))
        if cst == "superseded":
            add("new contribution opened (C)(6)", (life, OPENING[ch], ch, mfix, exp, dec))
        if cst == "unreadable":
            for c2 in (OPENING[ch], "changes-requested", "closed-unmerged", "stale"):
                add("re-read " + c2, (life, c2, ch, mfix, exp, dec))
            add("re-read merged", ("upstream-merged", "merged", ch, "ours", exp, dec))
        if RS == "r3" and cst in OPENISH | {"stale"} and (mfix != "none" or dec) and drop != "withdraw":
            add("withdraw, read back closed-unmerged ((D)(5)/(E))", (life, "closed-unmerged", ch, mfix, exp, dec))
    # world events
    if mfix == "none" and life != "security-private":
        add("upstream fixes it differently (world)", (life, cst, ch, "different", exp, dec))
    if not exp:
        add("expiry passes (world)", (life, cst, ch, mfix, True, dec))
    # (D) return: mainstream holds a fix and the (D)(3) re-run is GREEN
    if mfix != "none" and life in ("fork-pinned", "upstream-pr-prepared", "upstream-pr-open", "upstream-merged", "blocked-cla"):
        if retire_ok(life, cst, mfix, dec):
            add("(D) return, branch retired", ("returned-to-mainstream", cst, ch, mfix, exp, dec))
    # (E) escalation
    esc = exp or cst == "stale" or (cst == "closed-unmerged" and (mfix == "none" if RS == "r2" else mfix == "none"))
    if esc and not dec and life not in ("forked",):
        add("(E) operator decision recorded", (life, cst, ch, mfix, False, True))
    if dec:
        for t in ("operator-retained-fork", "operator-replaced-dependency", "operator-workaround"):
            vehicle_ok = retire_ok(life, cst, mfix, dec) or (RS == "r3" and cst in OPENISH | {"unreadable"} and drop != "tracked-item")
            if vehicle_ok:
                add("(E) -> " + t, (t, cst, ch, mfix, exp, dec))
    return out

def reach(start):
    seen, q = {start: None}, collections.deque([start])
    while q:
        s = q.popleft()
        for name, ns in events(s):
            if ns not in seen:
                seen[ns] = (s, name); q.append(ns)
    return seen

def path(seen, goal):
    p = []
    while seen[goal] is not None:
        prev, name = seen[goal]; p.append(name); goal = prev
    return list(reversed(p))

rows, fails = [], 0
for life, cst, ch in itertools.product(sorted(LIFE), sorted(CST_ALL), sorted(CHAN)):
    ok, why = valid(life, cst, ch)
    if not ok:
        rows.append((life, cst, ch, "scoped-out", why, "", "")); continue
    if life in TERMINAL:
        rows.append((life, cst, ch, "terminal", "terminal state (F)", "", "")); continue
    verdicts = []
    # check 1: no trap — every reachable state can still reach a terminal state
    start = (life, cst, ch, "none", False, False)
    seen = reach(start)
    trap = None
    for s in seen:
        if s[0] in TERMINAL: continue
        if not any(t[0] in TERMINAL for t in reach(s)):
            trap = s; break
    if trap: verdicts.append("TRAP at %s" % (trap,))
    # check 2: the expected case — mainstream holds a fix (ours or upstream's own), no expiry, no operator decision:
    # the (D) return must be reachable without passing through an (E) decision
    exp_ok, eg = True, ""
    for mfix in ("ours", "different"):
        if mfix == "ours" and life not in ("upstream-pr-open", "upstream-merged"):
            continue  # our fix can be in mainstream only after a contribution was opened
        if life == "security-private":
            continue  # resumes at (B)(6) after disclosure; covered from fork-pinned
        if life == "fixed-upstream-differently":
            exp_ok = False; eg = "r2 state with no defined exit"; break
        st = (life, cst, ch, mfix, False, False)
        sn = reach(st)
        hits = [s for s in sn if s[0] == "returned-to-mainstream" and not s[5]]
        if not hits:
            exp_ok = False; eg = "no return without an (E) decision when mainstream fix is %s" % mfix; break
        eg = " -> ".join(path(sn, hits[0]))
    if not exp_ok: verdicts.append("EXPECTED-PATH-BLOCKED: " + eg)
    status = "FAIL" if verdicts else "ok"
    if verdicts: fails += 1
    rows.append((life, cst, ch, status, "; ".join(verdicts) if verdicts else "terminal reachable; return w/o operator decision", eg if not verdicts else "", ""))

n_total = len(rows)
n_scoped = sum(1 for r in rows if r[3] == "scoped-out")
n_term = sum(1 for r in rows if r[3] == "terminal")
n_live = n_total - n_scoped - n_term
print("ruleset %s%s: %d cells = %d live + %d terminal + %d scoped-out; %d live cell(s) FAIL"
      % (RS, " (dropped rule: %s)" % drop if drop else "", n_total, n_live, n_term, n_scoped, fails))
for r in rows:
    if r[3] == "FAIL":
        print("  FAIL %-22s %-17s %-18s %s" % (r[0], r[1], r[2], r[4]))
if tsv_out:
    with open(tsv_out, "w", encoding="utf-8") as fh:
        fh.write("lifecycle\tcontribution\tchannel\tverdict\treason\texample_return_path\n")
        for r in rows:
            fh.write("\t".join(r[:6]) + "\n")
sys.exit(1 if fails else 0)
