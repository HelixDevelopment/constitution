#!/usr/bin/env python3
"""upstream_fork_transitions_check.py — hold the §11.4.305 rule table to the canonical text, and the rule set to fixed
invariants. Added 2026-12-08 (second structural round of §11.4.305, review finding F4).

Why: the round-1 review of the structural re-scope found that the path model used as proof (pinset_model.py) was
transcribed by hand, so it diverged from the text (reviewer mutants RM1-RM3 survived) and its "RED on the base" came
from rules typed into the model, not from the text. This checker reads the rules from a table whose every row QUOTES
the canonical words it records (upstream_fork_transitions.tsv). A row whose quotation is not in the canonical block is
not in force, so running the checker on an older text (for example the base of a review) builds the model from what
that text says, and the fixed invariants below decide. The invariants are code, not data: a table edit cannot relax
them.

Checks (exit 1 on any failure):
  TEXT        every row's quotation occurs byte for byte in the canonical §11.4.305 block;
  TEXT-STATES every lifecycle state a transition row names in its from or to field is named, in backticks, in the
              row's own quotation (so a row cannot attach a quotation to states the quotation does not mention);
  COVERAGE    every sentence of the Terms and of clauses (A) to (I) that names a lifecycle state in backticks contains
              the quotation of at least one row (a `prose` row records a sentence that carries no rule);
  then, over the rows in force only:
  VOCAB       the lifecycle states and the terminal states are read from the quoted (F) sentence, and the number of
              open states it states ("the other seven") matches;
  REACHABLE   every state is entered from an entry state;
  PROGRESS    every open state reaches `upstream-merged` through lifecycle rows alone (no return, no decision);
  RED-ANY     a RED re-run of a row in ANY state refuses the return;
  RE-OPEN     a RED re-run of a carried terminal row that does not keep a pin justified reopens it in an open state;
  GREEN       GREEN for every row proceeds, except that an `operator-retained-fork` row asks for a release decision;
  ESCALATE    each clause (E) trigger escalates an open row to a decision; a fix made upstream differently goes to (D);
  BRANCH      a stale, long-unreadable or gone contribution of a terminal row escalates its branch only;
  DECISIONS   decisions (1) to (4) exist; (2) to (4) end in terminal states;
  CARRIED-OUT carriage is computed from commits with revert exclusion, and the end state of decisions (3) and (4)
              leaves carriage by a rule of that decision and has an integrity rule with a resolution;
  JUSTIFY     when a rule returns an unjustified pin, "justified" means exactly: holds an open row or an
              `operator-retained-fork` row;
  NO-SILENT   every pin set over the carriable states (empty included) has an expiry (an open row), a recorded operator
              decision (an `operator-retained-fork` row), or is unjustified and returned by a pin rule.

Usage: upstream_fork_transitions_check.py [--canon FILE] [--table FILE] [--quiet]
  --canon  a file holding the canonical text (default: Constitution.md of this repository); the §11.4.305 block is
           taken from it
  --table  the rule table (default: upstream_fork_transitions.tsv next to this script)
Exit: 0 PASS · 1 FAIL (each failure printed) · 2 BLIND (unreadable input, no or two canonical blocks, malformed table,
or the control needles of the sentence splitter failed). Reads only its two inputs; writes only to stdout/stderr.
"""
import itertools
import os
import re
import sys

ANCHOR = "11.4.305"
HERE = os.path.dirname(os.path.abspath(__file__))
KINDS = {"vocab", "terminal", "entry", "row", "return", "red", "green", "escalate", "decide", "carriage",
         "integrity", "justify", "pin", "prose"}
STATEFUL = {"entry", "row", "return", "red", "green", "decide", "integrity"}
OPEN_TRIGGERS = ["expiry", "closed-unmerged", "rejected", "stale-N", "unreadable-U", "gone"]
BRANCH_TRIGGERS = ["stale-N", "unreadable-U", "gone"]
NUMBERS = {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
           "ten": 10, "eleven": 11, "twelve": 12}
RETAINED = "operator-retained-fork"


def blind(msg):
    print("BLIND: " + msg, file=sys.stderr)
    sys.exit(2)


def canonical_block(text):
    head = "### §" + ANCHOR + " — "
    lines = text.split("\n")
    starts = [i for i, l in enumerate(lines) if l.startswith(head)]
    if len(starts) != 1:
        blind("expected exactly one canonical block for §%s, found %d" % (ANCHOR, len(starts)))
    out = [lines[starts[0]]]
    for l in lines[starts[0] + 1:]:
        if l.startswith("### §") or l.startswith("## "):
            break
        out.append(l)
    return "\n".join(out)


def sentences(para):
    """The sentence rule of the §11.4.305 gate paragraph (the same rule as lib/compact_excerpts.awk)."""
    out, s, i, n = [], 0, 0, len(para)
    while i < n:
        if para[i] in ".?!":
            k = i + 1
            if para[k:k + 2] == "**":
                k += 2
            elif para[k:k + 1] in ('"', ")"):
                k += 1
            if para[k:k + 1] == " " and k + 1 < n and (re.match(r'[A-Z0-9(*`"]', para[k + 1]) or para[k + 1] == "§"):
                out.append(para[s:k])
                s = i = k + 1
                continue
        i += 1
    if s < n:
        out.append(para[s:])
    return out


def load_table(path):
    rows, ids = [], set()
    try:
        data = open(path, encoding="utf-8").read().split("\n")
    except OSError as e:
        blind("table unreadable: %s" % e)
    for ln, l in enumerate(data, 1):
        if not l.strip() or l.startswith("#"):
            continue
        f = l.split("\t")
        if len(f) != 6 or not all(f) or f[1] not in KINDS or f[0] in ids:
            blind("%s:%d: malformed row (6 non-empty tab-separated fields, a known kind, a unique id)" % (path, ln))
        ids.add(f[0])
        rows.append(dict(id=f[0], kind=f[1], frm=f[2], event=f[3], to=f[4], text=f[5]))
    if not rows:
        blind("table has no rows")
    return rows


def targets(to):
    """The names a `to` field lists (after a refuse+ prefix)."""
    return [t for t in to.replace("refuse+", "").split(",") if t]


def main(argv):
    canon_path = os.path.join(HERE, "..", "..", "Constitution.md")
    table_path = os.path.join(HERE, "upstream_fork_transitions.tsv")
    quiet = False
    a = list(argv)
    while a:
        x = a.pop(0)
        if x == "--canon" and a:
            canon_path = a.pop(0)
        elif x == "--table" and a:
            table_path = a.pop(0)
        elif x == "--quiet":
            quiet = True
        else:
            blind("usage: upstream_fork_transitions_check.py [--canon FILE] [--table FILE] [--quiet]")
    try:
        block = canonical_block(open(canon_path, encoding="utf-8").read())
    except OSError as e:
        blind("canonical text unreadable: %s" % e)
    rows = load_table(table_path)
    fails = []

    def fail(code, msg):
        fails.append("%s: %s" % (code, msg))

    # Control needles for the splitter (§11.4.201(7)(b)): known splits and a known non-split.
    if sentences("First one. Second one.") != ["First one.", "Second one."] \
            or sentences("Uses §11.4.6 here. (B) Next.") != ["Uses §11.4.6 here.", "(B) Next."] \
            or len(sentences("A `x.y` b. c")) != 1:
        blind("sentence splitter control needles failed")

    # TEXT
    live = []
    for r in rows:
        if r["text"] in block:
            live.append(r)
        else:
            fail("TEXT", "row %s quotes words that are not in the canonical block: «%s»" % (r["id"], r["text"][:100]))

    def rows_of(kind):
        return [r for r in live if r["kind"] == kind]

    # VOCAB
    voc = rows_of("vocab")
    m = re.search(r"Lifecycle state of a fork-register row: (.*?);", voc[0]["text"]) if voc else None
    states = re.findall(r"`([a-z-]+)`", m.group(1)) if m else []
    if len(states) < 2:
        fail("VOCAB", "no lifecycle vocabulary in force (no `vocab` row quoting the (F) sentence)")
        return report(fails, quiet, len(live), len(rows))
    stateset = set(states)
    terminal = set()
    for r in rows_of("terminal"):
        terminal |= {s for s in re.findall(r"`([a-z-]+)`", r["text"]) if s in stateset}
        if "`operator-*`" in r["text"]:
            terminal |= {s for s in states if s.startswith("operator-")}
    if not terminal:
        fail("VOCAB", "no terminal states in force")
    for r in rows_of("terminal"):
        n = re.search(r"the other (\w+) are the open lifecycle states", r["text"])
        if n and NUMBERS.get(n.group(1)) != len(states) - len(terminal):
            fail("VOCAB", "the text says the other %s states are open, but %d states are not terminal"
                 % (n.group(1), len(states) - len(terminal)))
    opens = [s for s in states if s not in terminal]

    def expand(frm, rid):
        out = []
        for x in frm.split(","):
            if x == "*open":
                out += opens
            elif x == "*terminal":
                out += sorted(terminal)
            elif x == "*":
                out += states
            elif x in stateset:
                out.append(x)
            else:
                fail("VOCAB", "row %s names «%s», which is not a lifecycle state of the text" % (rid, x))
        return out

    # TEXT-STATES
    for r in live:
        if r["kind"] not in STATEFUL:
            continue
        named = set(re.findall(r"`([a-z-]+)`", r["text"]))
        for x in [y for y in r["frm"].split(",") if y in stateset] + [t for t in targets(r["to"]) if t in stateset]:
            if x not in named:
                fail("TEXT-STATES", "row %s records state `%s`, which its quotation does not name" % (r["id"], x))

    # COVERAGE
    in_scope, scope_lines = False, []
    for l in block.split("\n"):
        if l.startswith("**Terms (named once).**"):
            in_scope = True
        if l.startswith("**Honest boundary"):
            in_scope = False
        if in_scope and l.strip():
            scope_lines.append(l)
    if not scope_lines:
        fail("COVERAGE", "no Terms paragraph found, so no sentence could be checked")
    quotes = [r["text"] for r in live]
    for l in scope_lines:
        for s in sentences(l):
            named = sorted({x for x in re.findall(r"`([a-z-]+)`", s) if x in stateset})
            if named and not any(q in s for q in quotes):
                fail("COVERAGE", "a sentence names %s but no row quotes it: «%s…»"
                     % (", ".join("`%s`" % x for x in named), s[:110]))

    # transition graph
    edges = []
    for r in live:
        if r["kind"] not in ("entry", "row", "return", "decide", "red"):
            continue
        tos = [t for t in targets(r["to"]) if t in stateset]
        if r["kind"] == "entry":
            edges += [(None, t, r["kind"]) for t in tos]
        else:
            edges += [(f, t, r["kind"]) for f in expand(r["frm"], r["id"]) for t in tos if t != f]
    entries = {t for f, t, k in edges if f is None}
    if not entries:
        fail("REACHABLE", "no entry state in force")
    seen, todo = set(entries), list(entries)
    while todo:
        x = todo.pop()
        for f, t, k in edges:
            if f == x and t not in seen:
                seen.add(t)
                todo.append(t)
    for s in states:
        if s not in seen:
            fail("REACHABLE", "state `%s` is never entered" % s)
    # PROGRESS
    life = [(f, t) for f, t, k in edges if k == "row"]
    for s in opens:
        seen2, todo2 = {s}, [s]
        while todo2:
            x = todo2.pop()
            for f, t in life:
                if f == x and t not in seen2:
                    seen2.add(t)
                    todo2.append(t)
        if "upstream-merged" not in seen2:
            fail("PROGRESS", "open state `%s` cannot reach `upstream-merged` through the lifecycle alone" % s)

    # RED outcomes: a rule naming the state wins over the general rule
    red = {}
    general = [r["to"] for r in rows_of("red") if r["frm"] == "*"]
    for s in states:
        spec = [r["to"] for r in rows_of("red") if r["frm"] != "*" and s in expand(r["frm"], r["id"])]
        red[s] = spec if spec else general
    for s in states:
        if not red[s]:
            fail("RED-ANY", "a RED re-run of a `%s` row has no outcome in force" % s)
        for o in red[s]:
            if not o.startswith("refuse"):
                fail("RED-ANY", "a RED re-run of a `%s` row does not refuse the return (outcome «%s»)" % (s, o))
    # GREEN
    green = {}
    for r in rows_of("green"):
        green[r["frm"]] = r["to"]
    if green.get("*") != "proceed":
        fail("GREEN", "GREEN for every row does not proceed to the return")
    if green.get(RETAINED) != "ask-release":
        fail("GREEN", "GREEN with an `%s` row does not ask for a release decision" % RETAINED)
    # ESCALATE / BRANCH
    esc = {}
    for r in rows_of("escalate"):
        for s in expand(r["frm"], r["id"]):
            esc[(s, r["event"])] = r["to"]
    for s in opens:
        for t in OPEN_TRIGGERS:
            if esc.get((s, t)) != "decide":
                fail("ESCALATE", "trigger «%s» does not escalate an open `%s` row to a clause (E) decision" % (t, s))
        if esc.get((s, "fixed-differently")) != "clause-D":
            fail("ESCALATE", "a contribution closed because upstream fixed the defect differently does not send "
                 "an open `%s` row to clause (D)" % s)
    for s in sorted(terminal):
        for t in BRANCH_TRIGGERS:
            if esc.get((s, t)) != "branch-only":
                fail("BRANCH", "trigger «%s» on the contribution of a terminal `%s` row does not escalate its branch only" % (t, s))
    # DECISIONS
    dec = {}
    for r in rows_of("decide"):
        dec.setdefault(r["event"], r)
    for d in ("decision-1", "decision-2", "decision-3", "decision-4"):
        if d not in dec:
            fail("DECISIONS", "clause (E) %s is not in force" % d)
        elif d != "decision-1" and dec[d]["to"] not in terminal:
            fail("DECISIONS", "%s does not end in a terminal state" % d)
    # CARRIED-OUT
    if not any(r["event"] == "definition" and r["to"] == "computed" for r in rows_of("carriage")):
        fail("CARRIED-OUT", "carriage is not defined from commits with a revert exclusion")
    carried_out = set()
    for d in ("decision-3", "decision-4"):
        if d not in dec:
            continue
        st = dec[d]["to"]
        rev = any(r["frm"] == d and r["to"] == "uncarried" for r in rows_of("carriage"))
        res = any(st in expand(r["frm"], r["id"]) and r["to"].startswith("refuse-resolve:") for r in rows_of("integrity"))
        if not rev:
            fail("CARRIED-OUT", "%s takes the fix out of the component but no rule of it stops a pin carrying a `%s` row" % (d, st))
        if not res:
            fail("CARRIED-OUT", "a pin that still carries a `%s` row has no integrity rule with a resolution" % st)
        if rev and res:
            carried_out.add(st)
    # JUSTIFY / RE-OPEN / NO-SILENT
    pin_rule = any(r["frm"] == "unjustified" and r["to"] == "return" for r in rows_of("pin"))
    just = set()
    for r in rows_of("justify"):
        just |= set(expand(r["to"], r["id"]))
    if pin_rule and just != set(opens) | {RETAINED}:
        fail("JUSTIFY", "a pin rule returns unjustified pins, but \"justified\" is %s instead of every open state and `%s`"
             % ("{" + ", ".join(sorted(just)) + "}", RETAINED))
    carriable = [s for s in states if s not in carried_out]
    for s in carriable:
        if s in terminal and s not in just:
            if not any(o.startswith("refuse+") and any(t in opens for t in targets(o)) for o in red[s]):
                fail("RE-OPEN", "a RED re-run of a carried `%s` row does not reopen it, so a pin holding it is never "
                     "justified again" % s)
    expiring = {s for s in opens if esc.get((s, "expiry")) == "decide"}
    retained_decided = "decision-2" in dec and dec["decision-2"]["to"] == RETAINED
    silent = []
    for k in (0, 1, 2, 3):
        for combo in itertools.combinations_with_replacement(carriable, k):
            ok = any(s in expiring for s in combo) \
                or (RETAINED in combo and retained_decided) \
                or (pin_rule and not any(s in just for s in combo))
            if not ok:
                silent.append(combo)
    for combo in silent[:12]:
        fail("NO-SILENT", "a fork pin whose pin set is {%s} has no expiry, no recorded operator decision and no rule "
             "that returns it" % ", ".join(combo))
    if len(silent) > 12:
        fail("NO-SILENT", "%d more such pin sets" % (len(silent) - 12))
    return report(fails, quiet, len(live), len(rows))


def report(fails, quiet, nlive, nrows):
    for f in fails:
        print("❌ " + f)
    if fails:
        print("❌ UPSTREAM-FORK-TRANSITIONS: %d failure(s); %d of %d table rows in force" % (len(fails), nlive, nrows))
        return 1
    if not quiet:
        print("✅ UPSTREAM-FORK-TRANSITIONS: %d table rows, each quoting the canonical text; every invariant holds" % nlive)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
