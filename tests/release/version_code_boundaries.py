#!/usr/bin/env python3
"""Table-driven boundary test of the derived version code (scripts/release/version_grammar.py `code`).

Purpose:  Close the whole version-code domain and ordering class at once (review round 2, finding R2-1),
          instead of one test per reported instance. The table is GENERATED from the documented domain
          below, which this file states on its own (an oracle independent of the tool, §11.4.245):

              release: 1..4 components, leftmost 0..999, every other 0..9 (the §11.4.235(E.5) carry form)
              dev group: 1..3 components, leftmost 0..99, every other 0..9
              pre-release number: 1..999999              trailing zero components never change an id
              order: by release (numeric, zero-padded), then dev < pre < release, then the dev group
                     (numeric, zero-padded) or the pre number

          For every generated in-domain id the code must exist; sorted by the reference order, the codes must
          increase strictly between different ids and be equal for two spellings of one id (so: no collision,
          no inversion, top of the dev domain below pre-1, top of the pre domain below the release, every
          position weight). Every generated out-of-domain id (a 5th release component, a 4th dev component,
          a leftmost component one above its maximum, pre 1000000) must be REFUSED as outside the code domain,
          and a non-leftmost component of 10 (the no-carry form) must be REFUSED as not a version id
          (review r3, F2: the tool is held to the carry grammar of the tag gate).

Usage:    python3 -I tests/release/version_code_boundaries.py <path to version_grammar.py>
Outputs:  `PASS <case>` / `FAIL <case> ...` lines, then `boundaries: PASS=<n> FAIL=<n>`; exit 0 iff no FAIL
Side-effects: none (imports the tool in-process; no files written)
Cross-references: tests/release/test_release_pre_grammar.sh (section E), §11.4.235(E.5), §11.4.276(C), §1.1
"""
import importlib.util
import itertools
import sys

REL_LEN, REL_MAX = 4, 999
DEV_LEN, DEV_MAX = 3, 99
POS_MAX = 9          # every non-leftmost position (the decimal carry)
PRE_MAX = 999999
PHASE_RANK = {"dev": 0, "pre": 1, "rel": 2}

if len(sys.argv) != 2:
    print("usage: version_code_boundaries.py <version_grammar.py>", file=sys.stderr)
    sys.exit(2)
spec = importlib.util.spec_from_file_location("version_grammar_under_test", sys.argv[1])
vg = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vg)

PASS = FAIL = 0


def ok(name):
    global PASS
    PASS += 1
    print("PASS " + name)


def bad(name):
    global FAIL
    FAIL += 1
    print("FAIL " + name)


def pad(t, n):
    """trailing zeros dropped (they never change an id), then zero-padded to n positions"""
    t = list(t)
    while len(t) > 1 and t[-1] == 0:
        t.pop()
    return tuple(t) + (0,) * (n - len(t))


def ref_key(rel, kind, sub):
    """The documented order, computed without the tool."""
    if kind == "dev":
        s = pad(sub, DEV_LEN)
    elif kind == "pre":
        s = (sub,)
    else:
        s = ()
    return (pad(rel, REL_LEN), PHASE_RANK[kind], s)


def spell(rel, kind, sub):
    r = ".".join(map(str, rel))
    if kind == "dev":
        return "%s-dev-%s" % (r, ".".join(map(str, sub)))
    if kind == "pre":
        return "%s-pre-%d" % (r, sub)
    return r


# ---- the generated in-domain table ------------------------------------------------------------------------
REL_LEFT = (0, 1, REL_MAX - 1, REL_MAX)
DEV_LEFT = (0, 1, DEV_MAX - 1, DEV_MAX)
POS_VALUES = (0, 1, POS_MAX - 1, POS_MAX)
PRE_VALUES = (1, 2, 9, 10, 99, 100, PRE_MAX - 1, PRE_MAX)
ids = []
for n in range(1, REL_LEN + 1):
    for rel in itertools.product(REL_LEFT, *([POS_VALUES] * (n - 1))):
        ids.append((rel, "rel", None))
# every phase and every dev/pre boundary, on releases that sit next to the release-position carries
PHASE_RELS = [(0,), (1,), (74,), (74, 0, 0, POS_MAX), (74, 0, 1), (REL_MAX, POS_MAX, POS_MAX, POS_MAX)]
for rel in PHASE_RELS:
    ids.append((rel, "rel", None))
    for n in PRE_VALUES:
        ids.append((rel, "pre", n))
    for m in range(1, DEV_LEN + 1):
        for g in itertools.product(DEV_LEFT, *([POS_VALUES] * (m - 1))):
            ids.append((rel, "dev", g))
# spellings: a trailing zero component never changes the id (within and beyond the documented length)
ids.append(((74, 0, 0, 0, 0), "rel", None))
ids.append(((1, 2, 3, 4, 0), "rel", None))
ids.append(((74,), "dev", (0, 1, 0, 0)))

rows = []
refused_in_domain = []
for rel, kind, sub in ids:
    s = spell(rel, kind, sub)
    try:
        rows.append((ref_key(rel, kind, sub), vg.code(s), s))
    except OverflowError as e:
        refused_in_domain.append("%s (%s)" % (s, e))
if refused_in_domain:
    bad("E1 every generated in-domain id has a code (%d refused, first: %s)"
        % (len(refused_in_domain), refused_in_domain[0]))
else:
    ok("E1 every generated in-domain id has a code (%d ids)" % len(ids))

rows.sort(key=lambda r: r[0])
inversions = []
collisions = []
split_spellings = []
for (ka, ca, sa), (kb, cb, sb) in zip(rows, rows[1:]):
    if ka == kb:
        if ca != cb:
            split_spellings.append("%s=%d / %s=%d" % (sa, ca, sb, cb))
    elif ca == cb:
        collisions.append("%s and %s both %d" % (sa, sb, ca))
    elif ca > cb:
        inversions.append("%s (%d) orders before %s (%d)" % (sa, ca, sb, cb))
(bad if inversions else ok)("E2 codes increase strictly along the documented order%s"
                            % ((": %d inversions, first: %s" % (len(inversions), inversions[0])) if inversions else ""))
(bad if collisions else ok)("E3 no two different ids share a code%s"
                            % ((": %d collisions, first: %s" % (len(collisions), collisions[0])) if collisions else ""))
(bad if split_spellings else ok)("E4 two spellings of one id have one code%s"
                                 % ((": first: %s" % split_spellings[0]) if split_spellings else ""))

# named boundaries, read from the same sorted table (each is an instance the table must contain)
def code_of(s):
    return vg.code(s)


checks = [
    ("E5 top of the dev domain stays below pre-1", "74-dev-99.9.9", "74-pre-1"),
    ("E6 top of the pre domain stays below the release", "74-pre-999999", "74"),
    ("E7 4th release position carries into the 3rd", "74.0.0.9", "74.0.1"),
    ("E8 3rd release position carries into the 2nd", "74.0.9.9", "74.1"),
    ("E9 2nd release position carries into the 1st", "74.9.9.9", "75"),
    ("E10 3rd dev position carries into the 2nd", "74-dev-0.0.9", "74-dev-0.1"),
    ("E11 2nd dev position carries into the 1st", "74-dev-0.9.9", "74-dev-1"),
    ("E12 the top release of one line stays below the next release's first dev id", "74", "74.0.0.1-dev-0"),
]
for name, lo, hi in checks:
    try:
        good = code_of(lo) < code_of(hi)
    except OverflowError as e:
        good = False
        name += " (refused: %s)" % e
    (ok if good else bad)(name)

# ---- the generated out-of-domain table: every one is REFUSED ------------------------------------------------
out = ["%d" % (REL_MAX + 1), "%d.1.1.1" % (REL_MAX + 1)]   # the leftmost release position one above its maximum
out += ["1.2.3.4.5", "0.0.0.0.1", "74.0.0.0.0.1"]           # a 5th (or 6th) non-zero release component
out += ["74-dev-%d" % (DEV_MAX + 1), "74-dev-%d.1.1" % (DEV_MAX + 1)]   # the leftmost dev position too large
out += ["74-dev-0.0.1.5", "74-dev-0.0.0.1"]                 # a 4th non-zero dev component
out += ["74-pre-%d" % (PRE_MAX + 1)]
for s in out:
    try:
        c = vg.code(s)
        bad("E13 out of domain refused: %s (got code %d)" % (s, c))
    except OverflowError:
        ok("E13 out of domain refused: %s" % s)
    except vg.Refused as e:
        bad("E13 out of domain refused as outside the CODE domain: %s (refused by the grammar instead: %s)" % (s, e))
# every non-leftmost position one above the carry maximum: the no-carry form, refused by the grammar (exit 1)
nocarry = []
for i in range(1, REL_LEN):
    r = [1] * REL_LEN
    r[i] = POS_MAX + 1
    nocarry.append(".".join(map(str, r)))
for i in range(1, DEV_LEN):
    g = [1] * DEV_LEN
    g[i] = POS_MAX + 1
    nocarry.append("74-dev-" + ".".join(map(str, g)))
for s in nocarry:
    try:
        c = vg.code(s)
        bad("E14 no-carry id refused: %s (got code %d)" % (s, c))
    except vg.Refused:
        ok("E14 no-carry id refused as not a version id: %s" % s)
    except OverflowError as e:
        bad("E14 no-carry id refused by the grammar: %s (refused as out of the code domain instead: %s)" % (s, e))

print("boundaries: PASS=%d FAIL=%d" % (PASS, FAIL))
sys.exit(0 if FAIL == 0 else 1)
