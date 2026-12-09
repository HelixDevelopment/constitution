#!/usr/bin/env python3
"""upstream_fork_transitions_check.py — hold the §11.4.305 rule table to the canonical text, and the rule set to fixed
invariants. Added 2026-12-08 (second structural round of §11.4.305, review finding F4).

Why: the round-1 review of the structural re-scope found that the path model used as proof (pinset_model.py) was
transcribed by hand, so it diverged from the text (reviewer mutants RM1-RM3 survived) and its "RED on the base" came
from rules typed into the model, not from the text. This checker reads the rules from a table whose every row QUOTES
the canonical words it records (upstream_fork_transitions.tsv). A row is in force only while its quotation is in the
canonical block, ends at a clause terminator (BOUND) and holds the words of its consequence (CONSEQUENCE), so running
the checker on an older or edited text builds the model from the rules whose quoted trigger AND consequence that text
still states, and the fixed invariants below decide. The invariants and the consequence vocabulary are code, not data:
a table edit cannot relax them. The round-3 review of the third structural round (finding R3-1) showed that binding a
row only where its quotation ends left the start of a clause and the rest of a sentence free, and the round-4 review
(finding R4-1) showed that the round-4 answer, a SET of the sentences from the Terms through the Honest boundary, let
a moved, reordered or duplicated sentence and every sentence added outside that scope through (reviewer mutants RV1 to
RV4). Since round 5 the binding is an ORDERED SENTENCE RECORD of the whole block: the `sentence` rows, in file order,
must equal every sentence of the canonical block in order and with multiplicity, each under the key of its paragraph
(SENTENCES); each sentence row is classified `modelled` (a rule row quotes inside it) or `unmodelled`
(SENTENCE-CLASS), and every other row lies inside one sentence of the block (ANCHORED). What it still does not see
(§11.4.6): a co-edit of the canonical text AND the table (a new sentence with a new `unmodelled` row), whether an
`unmodelled` sentence really carries no rule, and a wrong `from` or `to` attached to correct words (TEXT-STATES narrows
that for lifecycle states only); those stay review territory. The round-2 review of the second structural round (finding R2-2) showed the gap BOUND and
CONSEQUENCE close: nine rows quoted their trigger only, and edits that dropped the escalation of clause (E), dropped the
resolution of the (D)(3) integrity rule, or broadened the JUSTIFIED definition passed (reviewer mutants MR2-1, MR2-2,
MR2-5).

Checks (exit 1 on any failure):
  TEXT        every row's quotation occurs byte for byte in the canonical §11.4.305 block;
  BOUND       every non-prose, non-vocabulary row's quotation ends at a clause terminator: its last character is
              `.`, `;` or `:`, or every occurrence in the block is followed by a line end, the block end, or `.`, `;`
              or `:` followed by a space or a line end (so a disjunct added after the quoted clause takes the row out
              of force; the `.` inside «§11.4.66» does not end a clause);
  CONSEQUENCE every non-prose, non-vocabulary row whose `to` is not a list of lifecycle states holds, in its quotation,
              one phrase of the fixed vocabulary for that `to` (CONSEQUENCES below); a `to` with no vocabulary fails;
              a `justify` row holds "is JUSTIFIED while";
  TEXT-STATES every lifecycle state a transition row names in its from or to field is named, in backticks, in the
              row's own quotation (so a row cannot attach a quotation to states the quotation does not mention);
  SENTENCES   the `sentence` rows, in table order, are exactly the sentences of the WHOLE canonical block (by the fixed
              sentence rule), in order and with multiplicity, each row's `from` holding its paragraph's clause key
              (`heading`, a clause letter, or the paragraph's first word; a one-letter first word is `word-<letter>`);
  SENTENCE-CLASS a `sentence` row is `modelled` exactly when a rule row (not prose, not sentence) quotes inside it;
  ANCHORED    every row that is not a `sentence` row quotes words inside one sentence of the block;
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
         "integrity", "justify", "pin", "prose", "sentence"}
SENTENCE_CLASSES = {"modelled", "unmodelled"}
STATEFUL = {"entry", "row", "return", "red", "green", "decide", "integrity"}
OPEN_TRIGGERS = ["expiry", "closed-unmerged", "rejected", "stale-N", "unreadable-U", "gone"]
BRANCH_TRIGGERS = ["stale-N", "unreadable-U", "gone"]
NUMBERS = {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
           "ten": 10, "eleven": 11, "twelve": 12}
RETAINED = "operator-retained-fork"
# The words a row's quotation must hold for its consequence (`to`), per kind of consequence. Code, not data (R2-2).
CONSEQUENCES = {
    "decide": ["is escalated to a recorded operator decision"],
    "branch-only": ["a decision about that contribution and its branch only"],
    "refuse": ["the return is refused"],
    "proceed": ["the return proceeds"],
    "ask-release": ["the operator is asked at once for a release decision"],
    "clause-D": ["it goes to clause (D)"],
    "return": ["returns to mainstream", "returns at once", "returns under clause (D)(6)"],
    "computed": ["carriage is computed from commits"],
    "uncarried": ["the replacement removes every pin of the dependency",
                  "every fork pin that carries the row moves to a fork commit that contains that revert"],
    "keep-open": ["with a new expiry"],
    "refuse-resolve:move-pin-to-revert": ["the item is resolved by moving the pin to a fork commit that contains a "
                                          "revert commit of the row"],
}
JUSTIFY_WORDS = "is JUSTIFIED while"
TERMINATORS = ".;:"


def blind(msg):
    print("BLIND: " + msg, file=sys.stderr)
    sys.exit(2)


def canonical_block(text):
    head = "### §" + ANCHOR + " — "
    lines = text.split("\n")
    starts = [i for i, line in enumerate(lines) if line.startswith(head)]
    if len(starts) != 1:
        blind("expected exactly one canonical block for §%s, found %d" % (ANCHOR, len(starts)))
    out = [lines[starts[0]]]
    for line in lines[starts[0] + 1:]:
        if line.startswith(("### §", "## ")):
            break
        out.append(line)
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


def clause_key(line):
    """The paragraph a line of the block belongs to, as the key a `sentence` row records in its `from` field: the
    letter of a lettered clause (`**(D) …` -> `D`), `heading` for the anchor heading, otherwise the paragraph's first
    word (`Terms`, `Honest`, `Composes`, `Propagation`, ...). A first word of ONE letter is keyed `word-<letter>`, so a
    derived key never equals a clause letter: without it, splitting clause (A) before its sentence "A defect whose fix
    closes a security vulnerability …" gave the new paragraph the key `A` of its parent, and the split was invisible
    to SENTENCES (round-5 review nit R5-5)."""
    if line.startswith("### "):
        return "heading"
    m = re.match(r"\*\*\(([A-Z])\) ", line)
    if m:
        return m.group(1)
    m = re.match(r"[*_`]*([A-Za-z][A-Za-z-]*)", line)
    if not m:
        return "untitled"
    return m.group(1) if len(m.group(1)) > 1 else "word-" + m.group(1)


def block_sentences(block):
    """Every sentence of the canonical block, in order and with multiplicity, each with the key of its paragraph."""
    return [(clause_key(para), s) for para in block.split("\n") if para.strip() for s in sentences(para)]


def sentence_diff(expected, recorded, srows):
    """Human-readable differences between the block's ordered sentences and the ordered sentence rows."""
    import difflib
    out = []
    sm = difflib.SequenceMatcher(a=expected, b=recorded, autojunk=False)
    for op, i1, i2, j1, j2 in sm.get_opcodes():
        if op == "equal":
            continue
        for k, s in expected[i1:i2]:
            out.append("the block has, at sentence %d, under clause %s, a sentence no sentence row records there "
                       "(added, moved, duplicated or changed): «%s…»" % (i1 + 1, k, s[:110]))
            i1 += 1
        for r in srows[j1:j2]:
            out.append("sentence row %s (clause %s) does not match the block at its place (removed, moved, reordered, "
                       "changed or recorded under another clause): «%s…»" % (r["id"], r["frm"], r["text"][:110]))
    return out


def load_table(path):
    rows, ids = [], set()
    try:
        data = open(path, encoding="utf-8").read().split("\n")
    except OSError as e:
        blind("table unreadable: %s" % e)
    for ln, row in enumerate(data, 1):
        if not row.strip() or row.startswith("#"):
            continue
        f = row.split("\t")
        if len(f) != 6 or not all(f) or f[1] not in KINDS or f[0] in ids:
            blind("%s:%d: malformed row (6 non-empty tab-separated fields, a known kind, a unique id)" % (path, ln))
        if f[1] == "sentence" and (not re.fullmatch(r"[A-Za-z][A-Za-z-]*", f[2]) or f[3] not in SENTENCE_CLASSES
                                   or f[4] != "-"):
            blind("%s:%d: malformed sentence row (from a clause key, event `modelled` or `unmodelled`, to `-`)"
                  % (path, ln))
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

    # BOUND and CONSEQUENCE (the rows that fail them leave the set in force)
    def ends_clause(j):
        """True when block[j:] starts with a clause end: `.`, `;` or `:` followed by a space, a line end or the
        block end (so the `.` inside «§11.4.66» is not one), or a line end, or the block end."""
        if j >= len(block) or block[j] == "\n":
            return True
        return block[j] in TERMINATORS and (j + 1 >= len(block) or block[j + 1] in " \n")

    def bounded(q):
        if q[-1] in TERMINATORS:
            return True
        i, ok = block.find(q), True
        while i >= 0:
            if not ends_clause(i + len(q)):
                ok = False
            i = block.find(q, i + 1)
        return ok

    def is_state_list(to, states_known):
        names = targets(to)
        return bool(names) and all(re.fullmatch(r"[a-z-]+", n) and n in states_known for n in names)

    voc_states = set()
    for r in live:
        if r["kind"] == "vocab":
            mm = re.search(r"Lifecycle state of a fork-register row: (.*?);", r["text"])
            if mm:
                voc_states |= set(re.findall(r"`([a-z-]+)`", mm.group(1)))
    kept = []
    for r in live:
        if r["kind"] in ("prose", "vocab", "terminal", "sentence"):
            kept.append(r)
            continue
        ok = True
        if not bounded(r["text"]):
            fail("BOUND", "row %s quotes a clause without its terminator (the block continues the clause after «…%s»)"
                 % (r["id"], r["text"][-60:]))
            ok = False
        if r["kind"] == "justify":
            if JUSTIFY_WORDS not in r["text"]:
                fail("CONSEQUENCE", "row %s (justify) does not quote «%s»" % (r["id"], JUSTIFY_WORDS))
                ok = False
        elif not r["to"].startswith("*") and not is_state_list(r["to"], voc_states):
            words = CONSEQUENCES.get(r["to"])
            if words is None:
                fail("CONSEQUENCE", "row %s has consequence «%s», which has no vocabulary in the checker" % (r["id"], r["to"]))
                ok = False
            elif not any(w in r["text"] for w in words):
                fail("CONSEQUENCE", "row %s (to %s) does not quote its consequence: none of %s"
                     % (r["id"], r["to"], " / ".join("«%s»" % w for w in words)))
                ok = False
        if ok:
            kept.append(r)
    live = kept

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

    # SENTENCES, SENTENCE-CLASS, ANCHORED: the ordered sentence record of the WHOLE block (fifth round, finding R4-1;
    # it replaces the round-4 set of the Terms-to-Honest-boundary scope, which let moves, duplicates, reorders and
    # every addition outside that scope through)
    expected = block_sentences(block)
    srows = [r for r in rows if r["kind"] == "sentence"]
    recorded = [(r["frm"], r["text"]) for r in srows]
    sset = {s for k, s in expected}
    if not expected:
        fail("SENTENCES", "no sentence was found in the canonical block")
    elif not srows:
        fail("SENTENCES", "the table records no sentence row")
    if recorded != expected:
        diffs = sentence_diff(expected, recorded, srows)
        for d in diffs[:15]:
            fail("SENTENCES", d)
        if len(diffs) > 15:
            fail("SENTENCES", "%d more differences between the block's sentences and the sentence rows" % (len(diffs) - 15))
    for r in srows:
        ruled = [q["id"] for q in rows if q["kind"] not in ("sentence", "prose") and q["text"] in r["text"]]
        if r["event"] == "modelled" and not ruled:
            fail("SENTENCE-CLASS", "sentence row %s is marked modelled but no rule row quotes inside it" % r["id"])
        if r["event"] == "unmodelled" and ruled:
            fail("SENTENCE-CLASS", "sentence row %s is marked unmodelled but rule row(s) %s quote inside it"
                 % (r["id"], ", ".join(ruled)))
    for q in rows:
        if q["kind"] != "sentence" and not any(q["text"] in s for s in sset):
            fail("ANCHORED", "row %s quotes words that lie in no single sentence of the block" % q["id"])

    # COVERAGE
    in_scope, scope_lines = False, []
    for para in block.split("\n"):
        if para.startswith("**Terms (named once).**"):
            in_scope = True
        if para.startswith("**Honest boundary"):
            in_scope = False
        if in_scope and para.strip():
            scope_lines.append(para)
    if not scope_lines:
        fail("COVERAGE", "no Terms paragraph found, so no sentence could be checked")
    quotes = [r["text"] for r in live if r["kind"] != "sentence"]   # a sentence row quotes everything; not a rule
    for para in scope_lines:
        for s in sentences(para):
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
