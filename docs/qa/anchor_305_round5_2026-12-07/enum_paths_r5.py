#!/usr/bin/env python3
"""§11.4.276(C) class-exhaustive path enumeration for §11.4.305, round 5 (review findings B1, B2 and B4).

Extends the round-3 instrument (docs/qa/anchor_305_round3_2026-12-07/enum_paths.py) and the round-4 reviewer's
variant (which added the 'permanent-unreadable' and 'branch-must-end' cases) with:

  * the contribution branch as part of the state: a row can be terminal while a tracked item still owns its
    contribution branch ('owned'); with the variant 'branch-must-end' a path succeeds only when the row is
    terminal AND the branch has ended (retired, or never cut);
  * the round-5 text: the contribution state `abandoned-unreadable`, recorded by a clause (E) decision once a
    contribution has stayed `unreadable` for the declared unreadable window or its upstream was read back as
    gone; an expiry and (E) escalation for every register row, `forked` included (B4);
  * a multi-fix check (B2): a fork pin carrying two fixes, X and Y; a return is SAFE only when the mainstream
    candidate holds every fix the pin carries.

The transition table is the author's ENCODING of the clause text; the instrument checks that encoding, not the
prose. Rule sets: 'r3' = the text of commit 4403d5b2 (the text the round-4 review judged), 'r5' = the round-5
text. Control needles: the closed vocabularies are parsed from the canonical block of the Constitution.md given
on the command line and must equal the encoded sets of the chosen rule set; a known-present state must be found
and a fabricated one must not.

Variants (--variant, '+'-joined): permanent-unreadable (an `unreadable` contribution is never readable again),
branch-must-end (success needs the branch ended), fix-abandoned-before-pin (a `forked` row's fix never lands, so
no pin is ever made).
Negative controls (--drop-rule, r5 only): abandoned-unreadable, forked-expiry, rerun-every-fix. Each removes one
round-5 rule; the matching variant must then FAIL.

Usage: enum_paths_r5.py <Constitution.md> <r3|r5> [--variant V[+V]] [--drop-rule NAME] [--tsv OUT]
Exit: 0 every check holds · 1 a check fails · 2 the instrument is blind (vocabulary mismatch / unreadable).
"""
import re, sys, itertools, collections

args = sys.argv[1:]
if len(args) < 2 or args[1] not in ("r3", "r5"):
    print(__doc__); sys.exit(2)
canon_path, RS = args[0], args[1]
def opt(name):
    return args[args.index(name) + 1] if name in args else ""
VAR = set(filter(None, opt("--variant").split("+")))
DROP = opt("--drop-rule")
TSV = opt("--tsv")
KNOWN_VAR = {"permanent-unreadable", "branch-must-end", "fix-abandoned-before-pin"}
KNOWN_DROP = {"", "abandoned-unreadable", "forked-expiry", "rerun-every-fix"}
if not VAR <= KNOWN_VAR or DROP not in KNOWN_DROP or (DROP and RS != "r5"):
    print("usage error: unknown variant/drop rule, or a drop rule on r3"); sys.exit(2)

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
if "returned-to-mainstream" not in LIFE_T or "fork-teleported" in LIFE_T or "unreadable" not in CST_T:
    print("BLIND: control needle failed on a vocabulary"); sys.exit(2)

TERMINAL = {"returned-to-mainstream", "operator-retained-fork", "operator-replaced-dependency", "operator-workaround"}
LIFE = {"forked", "fork-pinned", "upstream-pr-prepared", "upstream-pr-open", "upstream-merged",
        "security-private", "blocked-cla"} | TERMINAL
CHAN = {"fork-pull-request", "review-ref", "mailing-list-patch"}
CST = {"open", "review-open", "patch-posted", "changes-requested", "merged", "closed-unmerged",
       "superseded", "stale", "unreadable"}
if RS == "r5":
    CST = CST | {"abandoned-unreadable"}
for name, enc, parsed in (("lifecycle", LIFE, LIFE_T), ("channel", CHAN, CHAN_T), ("contribution", CST, CST_T)):
    if enc != parsed:
        print("BLIND: encoded %s vocabulary differs from the text: only-encoded=%s only-text=%s"
              % (name, sorted(enc - parsed), sorted(parsed - enc)))
        sys.exit(2)
print("NEEDLE: vocabularies parsed from %s match the %s encoding (%d lifecycle, %d contribution, %d channel); "
      "fabricated state absent" % (canon_path, RS, len(LIFE), len(CST), len(CHAN)))

OPENING = {"fork-pull-request": "open", "review-ref": "review-open", "mailing-list-patch": "patch-posted"}
OPENISH = {"open", "review-open", "patch-posted", "changes-requested"}
NONE = "none"
CST_ALL = CST | {NONE}
R5 = RS == "r5"

def valid(life, cst, ch):
    if cst in ("open", "review-open", "patch-posted") and OPENING[ch] != cst:
        return False, "opening state of another channel ((F) channel vocabulary)"
    if life in ("forked", "fork-pinned", "upstream-pr-prepared", "blocked-cla", "security-private") and cst != NONE:
        return False, "no contribution is opened before (B)(8); (I) keeps a security fix off every channel"
    if life == "upstream-pr-open" and cst in (NONE, "merged", "abandoned-unreadable"):
        return False, ("open row needs an opened contribution; a merged read-back moves the row to upstream-merged; "
                       "abandoned-unreadable is recorded only by an (E) decision that ends or re-prepares the row")
    if life == "upstream-merged" and cst != "merged":
        return False, "upstream-merged is entered only on a merged read-back"
    return True, ""

def ended(cst, dec):
    """Has the contribution reached an end of the §11.4.288 note (3)(b), so the branch may retire?"""
    if cst in ("merged", "superseded"):
        return True
    if cst == "abandoned-unreadable":
        return True
    if cst in ("closed-unmerged", "stale") and dec:
        return True
    return False

def retire_ok(life, cst, mfix, dec):
    if life in ("forked", "fork-pinned", "security-private"):
        return True  # no contribution branch exists yet
    if ended(cst, dec):
        return True
    if cst == "closed-unmerged" and mfix != "none":
        return True  # GREEN (D)(3) re-run recorded
    if cst == NONE and (dec or mfix != "none"):
        return True  # never opened, with a GREEN re-run or a decision
    return False

def forked_escalates():
    return R5 and DROP != "forked-expiry"

# state: (life, cst, ch, mfix, exp, dec, uw, owned)
#   uw    = the contribution has been `unreadable` for the declared window, or its upstream was read back as gone
#   owned = the row is terminal but a tracked item still owns the contribution branch (the branch has not ended)
def contribution_events(s, add, life_keep):
    life, cst, ch, mfix, exp, dec, uw, owned = s
    if cst in OPENISH:
        if cst != "changes-requested":
            add("read-back changes-requested", (life_keep, "changes-requested", ch, mfix, exp, dec, uw, owned))
        else:
            add("new commits (C)(6)", (life_keep, OPENING[ch], ch, mfix, exp, dec, uw, owned))
        add("read-back closed-unmerged", (life_keep, "closed-unmerged", ch, mfix, exp, dec, uw, owned))
        add("read-back stale", (life_keep, "stale", ch, mfix, exp, dec, uw, owned))
        add("rebase request -> superseded (C)(6)", (life_keep, "superseded", ch, mfix, exp, dec, uw, owned))
        add("read-back unreadable", (life_keep, "unreadable", ch, mfix, exp, dec, False, owned))
    if cst == "unreadable" and "permanent-unreadable" not in VAR:
        for c2 in (OPENING[ch], "changes-requested", "closed-unmerged", "stale"):
            add("re-read " + c2, (life_keep, c2, ch, mfix, exp, dec, False, owned))
    if cst == "unreadable" and not uw and R5:
        add("unreadable for the declared window, or upstream read back gone (world)",
            (life, cst, ch, mfix, exp, dec, True, owned))
    if cst in OPENISH | {"stale"} and (mfix != "none" or dec):
        add("withdraw, read back closed-unmerged ((D)(5)/(E))", (life_keep, "closed-unmerged", ch, mfix, exp, dec, uw, owned))

def events(s):
    life, cst, ch, mfix, exp, dec, uw, owned = s
    out = []
    def add(name, ns): out.append((name, ns))
    if life in TERMINAL:
        if owned:
            # the tracked item that owns the contribution branch keeps reading it back
            contribution_events(s, add, life)
            if cst in OPENISH and "permanent-unreadable" not in VAR:
                add("read-back merged", (life, "merged", ch, mfix, exp, dec, uw, owned))
            if (R5 and DROP != "abandoned-unreadable" and cst == "unreadable" and uw):
                add("(E) decision records abandoned-unreadable", (life, "abandoned-unreadable", ch, mfix, exp, dec, uw, owned))
            if ended(cst, True):
                add("branch retires, tracked item closes (§11.4.288 note (3))", (life, cst, ch, mfix, exp, dec, uw, False))
        return out
    if life == "forked":
        if "fix-abandoned-before-pin" not in VAR:
            add("pin (B)(6)", ("fork-pinned", cst, ch, mfix, exp, dec, uw, owned))
            add("security fix (I)", ("security-private", cst, ch, mfix, exp, dec, uw, owned))
    if life == "security-private":
        add("disclosure point (I)(5)", ("fork-pinned", cst, ch, mfix, exp, dec, uw, owned))
    if life == "fork-pinned":
        add("no account (C)(2)", ("upstream-pr-prepared", NONE, ch, mfix, exp, dec, uw, owned))
        add("CLA missing (C)(3)", ("blocked-cla", NONE, ch, mfix, exp, dec, uw, owned))
    if life in ("fork-pinned", "upstream-pr-prepared", "blocked-cla") and mfix == "none":
        add("contribute (B)(8)", ("upstream-pr-open", OPENING[ch], ch, mfix, exp, dec, uw, owned))
    if life == "upstream-pr-open":
        contribution_events(s, add, life)
        if cst in OPENISH:
            add("read-back merged", ("upstream-merged", "merged", ch, "ours", exp, dec, uw, owned))
        if cst == "superseded":
            add("new contribution opened (C)(6)", (life, OPENING[ch], ch, mfix, exp, dec, uw, owned))
        if cst == "unreadable" and "permanent-unreadable" not in VAR:
            add("re-read merged", ("upstream-merged", "merged", ch, "ours", exp, dec, False, owned))
    # world events
    if mfix == "none" and life != "security-private":
        add("upstream fixes it differently (world)", (life, cst, ch, "different", exp, dec, uw, owned))
    if not exp and (life != "forked" or forked_escalates() or "fix-abandoned-before-pin" not in VAR):
        add("expiry passes (world)", (life, cst, ch, mfix, True, dec, uw, owned))
    # (D) return: mainstream holds a fix and the (D)(3) re-run is GREEN
    if mfix != "none" and life in ("fork-pinned", "upstream-pr-prepared", "upstream-pr-open", "upstream-merged", "blocked-cla"):
        if retire_ok(life, cst, mfix, dec):
            add("(D) return, branch retired", ("returned-to-mainstream", cst, ch, mfix, exp, dec, uw, False))
        elif R5 and cst == "unreadable":
            # (D)(5) r5: an unreadable contribution cannot be withdrawn with a read-back and does not hold the
            # return; a tracked item owns its branch until the contribution reaches an end
            add("(D) return, branch owned by a tracked item", ("returned-to-mainstream", cst, ch, mfix, exp, dec, uw, True))
    # (E) escalation
    esc = exp or cst == "stale" or (cst == "closed-unmerged" and mfix == "none") or (R5 and cst == "unreadable" and uw)
    can_escalate = life != "forked" or forked_escalates()
    if esc and not dec and can_escalate:
        add("(E) operator decision recorded", (life, cst, ch, mfix, False, True, uw, owned))
    if dec:
        if R5 and DROP != "abandoned-unreadable" and cst == "unreadable" and uw:
            add("(E) decision records abandoned-unreadable", (life, "abandoned-unreadable", ch, mfix, exp, dec, uw, owned))
        for t in ("operator-retained-fork", "operator-replaced-dependency", "operator-workaround"):
            if retire_ok(life, cst, mfix, dec):
                add("(E) -> " + t, (t, cst, ch, mfix, exp, dec, uw, False))
            elif cst in OPENISH | {"unreadable"}:
                add("(E) -> " + t + ", branch owned by a tracked item", (t, cst, ch, mfix, exp, dec, uw, True))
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

def success(s):
    return s[0] in TERMINAL and (not s[7] or "branch-must-end" not in VAR)

rows, fails = [], 0
for life, cst, ch in itertools.product(sorted(LIFE), sorted(CST_ALL), sorted(CHAN)):
    ok, why = valid(life, cst, ch)
    if not ok:
        rows.append((life, cst, ch, "scoped-out", why, "")); continue
    if life in TERMINAL:
        rows.append((life, cst, ch, "terminal", "terminal state (F)", "")); continue
    verdicts = []
    start = (life, cst, ch, "none", False, False, False, False)
    seen = reach(start)
    trap = None
    for s in seen:
        if success(s):
            continue
        if not any(success(t) for t in reach(s)):
            trap = s; break
    if trap:
        verdicts.append("TRAP at %s" % (trap,))
    exp_ok, eg = True, ""
    for mfix in ("ours", "different"):
        if mfix == "ours" and life not in ("upstream-pr-open", "upstream-merged"):
            continue
        if life == "security-private":
            continue
        if life == "forked" and "fix-abandoned-before-pin" in VAR:
            continue  # nothing to return: the fix never landed
        st = (life, cst, ch, mfix, False, False, False, False)
        sn = reach(st)
        hits = [x for x in sn if x[0] == "returned-to-mainstream" and not x[5]]
        if not hits:
            exp_ok = False; eg = "no return without an (E) decision when the mainstream fix is %s" % mfix; break
        eg = " -> ".join(path(sn, hits[0]))
    if not exp_ok:
        verdicts.append("EXPECTED-PATH-BLOCKED: " + eg)
    status = "FAIL" if verdicts else "ok"
    if verdicts:
        fails += 1
    rows.append((life, cst, ch, status, "; ".join(verdicts) if verdicts else "terminal reachable; return w/o operator decision", eg if not verdicts else ""))

# ---------- multi-fix check (B2) ----------
# One fork pin carries fixes X and Y; each fix's status in the mainstream candidate is none | ours | different.
# r3: the return re-runs the reproduction of the fix being returned only, so a return triggered by X is allowed
#     whenever X is in mainstream. r5: the return re-runs the reproduction and guard of every fix in the pin set.
# SAFE = no allowed return leaves a carried fix behind (a fix not in mainstream after the pin moves off the fork).
mf_unsafe = []
for mx in ("none", "ours", "different"):
    for my in ("none", "ours", "different"):
        for trig in ("X", "Y"):
            own = mx if trig == "X" else my
            if own == "none":
                continue  # nothing triggers a return
            if R5 and DROP != "rerun-every-fix":
                allowed = mx != "none" and my != "none"
            else:
                allowed = True  # only the triggering fix is re-run, and it is GREEN
            if allowed and (mx == "none" or my == "none"):
                mf_unsafe.append("return triggered by %s with X=%s, Y=%s drops the fix still missing from mainstream" % (trig, mx, my))

n_total = len(rows)
n_scoped = sum(1 for r in rows if r[3] == "scoped-out")
n_term = sum(1 for r in rows if r[3] == "terminal")
n_live = n_total - n_scoped - n_term
tag = RS + ("" if not VAR else " variant " + "+".join(sorted(VAR))) + ("" if not DROP else " (dropped rule: %s)" % DROP)
print("ruleset %s: %d cells = %d live + %d terminal + %d scoped-out; %d live cell(s) FAIL"
      % (tag, n_total, n_live, n_term, n_scoped, fails))
for r in rows:
    if r[3] == "FAIL":
        print("  FAIL %-22s %-20s %-18s %s" % (r[0], r[1], r[2], r[4]))
print("multi-fix (pin carries X and Y): %d unsafe return(s)" % len(mf_unsafe))
for u in mf_unsafe:
    print("  MULTIFIX-UNSAFE " + u)
if TSV:
    with open(TSV, "w", encoding="utf-8") as fh:
        fh.write("lifecycle\tcontribution\tchannel\tverdict\treason\texample_return_path\n")
        for r in rows:
            fh.write("\t".join(r[:6]) + "\n")
sys.exit(1 if (fails or mf_unsafe) else 0)
