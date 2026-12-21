#!/usr/bin/env python3
"""Release version-id grammar, ordering and arithmetic for scripts/release/release_all.sh.

Purpose:  ONE implementation of the version ids a release line may carry (§11.4.151, §11.4.230(F.1),
          §11.4.235(E.5)), so the engine never sorts tags with a tool that does not know the grammar.
          `git tag --sort=-v:refname` orders `v74-pre-1` AFTER `v74` (a longer string with the same
          prefix sorts higher), so after `v74` is released the engine would still read the pre-release
          as the newest tag. That is the defect this module exists to remove.

Grammar (every id is the part of a tag after the project's TAG_PREFIX):
    VER   := REL | REL "-dev-" GROUP | REL "-pre-" N
    REL   := LEFT ("." DIGIT)*         a release id, e.g. 74, 73.8, 1.0.0
    GROUP := LEFT ("." DIGIT)*         the owned pre-release group of §11.4.230(F.1), e.g. 0.0.4
    LEFT  := "0" | [1-9][0-9]*         the leftmost position: no leading zero, may grow (9 -> 10)
    DIGIT := [0-9]                     every other position is ONE digit: the §11.4.235(E.5) decimal carry form, so
                                       `73.10` and `-dev-0.0.10` are not ids (review r3, finding F2). Trailing zero
                                       components are ignored in release ids AND dev groups (`74` = `74.0`,
                                       `-dev-0.1` = `-dev-0.1.0`): such a pair is two spellings of one id and is refused
    N     := [1-9][0-9]*               the pre-release number: 1, 2, 3 ... (the id form is an operator decision of 2026-12-09; the rules around it are INTERPRETATION, UNCONFIRMED)
    This grammar is held, row by row, to the table tests/release/version_grammar_vectors.tsv that the tag gate
    scripts/gates/cm_release_tag_carry.sh is held to as well: an id this tool accepts never FAILs the gate, and an
    id the gate FAILs is never accepted here (tests/release/test_version_grammar_vectors.sh, also on a generated
    corpus). The tool grammar is a SUBSET of the carry grammar: it knows only the three shapes above.

Ordering (strict, total over ids that parse):
    within one release R:   R-pre-1 < R-pre-2 < ... < R           (a pre-release orders BEFORE its release)
                            R-dev-G1 < R-dev-G2 < ... < R         (§11.4.230(F.1), unchanged)
    across releases:        by the release components, numerically, trailing zeros ignored
    `74` and `74.0` are the SAME release id: a repository carrying both is ambiguous and is refused.
    A prefixed tag that is not in this grammar (`v74-rc1`, `v74.01`) is ignored and printed, never used.
    One release line carrying both a -dev- and a -pre- id is refused: their relative order was never
    decided (§11.4.6), so the engine does not guess one.

Next id (what the engine derives when no --tag is given):
    from R          -> carry(R)            (the §11.4.235(E.5) decimal carry, unchanged)
    from R-dev-G    -> R-dev-carry(G)      (unchanged)
    from R-pre-N    -> R                   (the pre-releases were candidates of R; the next id is R itself;
                                            awaiting operator confirmation: the alternative is R-pre-(N+1))
N restarts at 1 for each new release. Whether that is allowed is a PENDING operator decision (§11.4.66): the
§11.4.230(F.1) `-dev-` counter is forbidden to restart at a release boundary and §11.4.151 says "never reset",
and the release component ordering first does not distinguish the two cases. The tool restarts N today.
An explicit `R-pre-K` is accepted only when K is the next number for R (1 when R has none, max+1 otherwise),
R has not been released, and the id orders after the newest existing id: never skipped, never reset,
never equal to or before an existing id.

Version code (a derived integer, strictly monotone with the ordering above):
    release padded to 4 components (the leftmost 0..999, every other 0..9 by the grammar), phase dev=0 pre=1
    release=2, sub = N (pre, 1..999999) or the group padded to 3 components (the leftmost 0..99) (dev), 0 for a release.
    Trailing zero components are dropped first (two spellings of one id get one code), then
    an id outside that domain is REFUSED (exit 3), never wrapped or truncated (§11.4.235(E.5)).

Explicit ids (check-explicit): a tag that begins with PREFIX is inside the release line and MUST be a grammar
id; anything else after the prefix (`helixconstitution-vnext`, `helixconstitution-v-pre-1`) is REFUSED, because
the engine reads only `PREFIX[0-9]*` tags back and would never see such a tag again. A tag that does not begin
with PREFIX is foreign and is not checked here.

Usage:   version_grammar.py parse VER
         version_grammar.py next VER
         version_grammar.py code VER
         version_grammar.py newest PREFIX            (tag names on stdin, one per line)
         version_grammar.py check-explicit PREFIX TAG (existing tag names on stdin)
         version_grammar.py sort PREFIX              (tag names on stdin; prints them oldest first)
         version_grammar.py prev PREFIX TAG          (tag names on stdin; prints the grammar tag ordering
                                                     immediately before TAG, TAG itself excluded; nothing when TAG
                                                     is the oldest; TAG need not exist yet)
Exit:    0 ok (ignored tags are listed on stderr) · 1 refused (a rule says no; the reason is on stderr) · 2 usage · 3 outside the code domain
Cross-references: scripts/release/release_all.sh, tests/release/test_release_pre_grammar.sh,
          docs/scripts/release_all.md, §11.4.151, §11.4.230(F.1), §11.4.235(E.5), §11.4.6
"""
import re
import sys

LEFT = r"(?:0|[1-9][0-9]*)"
DOTTED = LEFT + r"(?:\.[0-9])*"     # the §11.4.235(E.5) carry form: every non-leftmost position is one digit
VER_RE = re.compile(r"^(" + DOTTED + r")(?:-(dev)-(" + DOTTED + r")|-(pre)-([1-9][0-9]*))?$")

PHASE_DEV, PHASE_PRE, PHASE_REL = 0, 1, 2


class Refused(Exception):
    pass


def parse(ver):
    m = VER_RE.fullmatch(ver)
    if not m:
        raise Refused("'%s' is not a version id (REL, REL-dev-GROUP or REL-pre-N)" % ver)
    rel = tuple(int(x) for x in m.group(1).split("."))
    if m.group(2):
        return rel, PHASE_DEV, tuple(int(x) for x in m.group(3).split("."))
    if m.group(4):
        return rel, PHASE_PRE, int(m.group(5))
    return rel, PHASE_REL, None


def _strip(t):
    t = list(t)
    while len(t) > 1 and t[-1] == 0:
        t.pop()
    return tuple(t)


def key(ver):
    rel, phase, sub = parse(ver)
    if phase == PHASE_DEV:
        s = _strip(sub)
    elif phase == PHASE_PRE:
        s = (sub,)
    else:
        s = ()
    return (_strip(rel), phase, s)


def carry(t):
    d = list(t)
    i = len(d) - 1
    d[i] += 1
    while i > 0 and d[i] >= 10:
        d[i] = 0
        i -= 1
        d[i] += 1
    return ".".join(str(x) for x in d)


def next_of(ver):
    rel, phase, sub = parse(ver)
    rels = ".".join(str(x) for x in rel)
    if phase == PHASE_DEV:
        return "%s-dev-%s" % (rels, carry(sub))
    if phase == PHASE_PRE:
        # INTERPRETATION awaiting operator confirmation (CON-PENDING-PRE-N-TO-FINAL): the id after REL-pre-N is the release REL;
        # the alternative reading is REL-pre-(N+1)
        return rels
    return carry(rel)


def code(ver):
    rel, phase, sub = parse(ver)
    rel = _strip(rel)                       # `74.0.0.0.0` is the id `74`: one id, one code
    if phase == PHASE_DEV:
        sub = _strip(sub)
    if len(rel) > 4 or any(c > 999 for c in rel):
        raise OverflowError("release '%s' is outside the code domain (at most 4 components, each 0..999)" % ver)
    r = list(rel) + [0] * (4 - len(rel))
    rel_num = ((r[0] * 1000 + r[1]) * 1000 + r[2]) * 1000 + r[3]
    if phase == PHASE_PRE:
        if sub > 999999:
            raise OverflowError("pre-release number of '%s' is outside the code domain (1..999999)" % ver)
        s = sub
    elif phase == PHASE_DEV:
        if len(sub) > 3 or any(c > 99 for c in sub):
            raise OverflowError("dev group of '%s' is outside the code domain (at most 3 components, each 0..99)" % ver)
        g = list(sub) + [0] * (3 - len(sub))
        s = (g[0] * 100 + g[1]) * 100 + g[2]
    else:
        s = 0
    return (rel_num * 3 + phase) * 1000000 + s


def versions_of(prefix, tags):
    """prefix-scoped tag names -> list of (tag, ver). A prefixed tag that does not parse is IGNORED and
    printed on stderr as `ignored (not the version grammar): <tag>` — never silently (review of the release
    tests, finding F-A, 2026-12-09: derive the current tag only from grammar tags, print every other)."""
    out = []
    for t in tags:
        t = t.strip()
        if not t or not t.startswith(prefix):
            continue
        ver = t[len(prefix):]
        if not ver[:1].isdigit():
            continue          # a different prefix that merely shares ours (e.g. `v` vs `vendor-`)
        if not VER_RE.fullmatch(ver):
            print("ignored (not the version grammar): %s" % t, file=sys.stderr)
            continue
        out.append((t, ver))
    seen = {}
    for t, ver in out:
        k = key(ver)
        if k in seen:
            raise Refused("tags '%s' and '%s' name the same version id; refusing to choose" % (seen[k], t))
        seen[k] = t
    lines = {}
    for t, ver in out:
        rel, phase, _ = parse(ver)
        if phase != PHASE_REL:
            lines.setdefault(_strip(rel), set()).add((phase, t))
    for rel, items in lines.items():
        phases = {p for p, _ in items}
        if PHASE_DEV in phases and PHASE_PRE in phases:
            names = sorted(t for _, t in items)
            raise Refused("release %s carries both -dev- and -pre- ids (%s); their order is undecided"
                          % (".".join(map(str, rel)), ", ".join(names)))
    out.sort(key=lambda tv: key(tv[1]))
    return out


def check_explicit(prefix, tag, tags):
    if not tag.startswith(prefix):
        return  # a foreign tag (another prefix): outside this grammar, the engine handles it as before
    ver = tag[len(prefix):]
    if not VER_RE.fullmatch(ver):
        # inside the prefix but not a version id: the engine lists only PREFIX[0-9]* tags, so a tag created
        # here would never be read back. Refused, never created (review round 2, R2-3).
        raise Refused("'%s' begins with the prefix '%s' but '%s' is not a version id (REL, REL-dev-GROUP or "
                      "REL-pre-N)" % (tag, prefix, ver))
    rel, phase, sub = parse(ver)
    existing = versions_of(prefix, tags)
    k = key(ver)
    for t, v in existing:
        if key(v) == k:
            raise Refused("'%s' names the same version id as the existing tag '%s'" % (tag, t))
    if existing:
        nt, nv = existing[-1]
        if not key(ver) > key(nv):
            raise Refused("'%s' does not order after the newest tag '%s'; ids are never reused or moved back"
                          % (tag, nt))
    if phase == PHASE_PRE:
        pres = [parse(v)[2] for _, v in existing
                if parse(v)[1] == PHASE_PRE and _strip(parse(v)[0]) == _strip(rel)]
        want = (max(pres) + 1) if pres else 1
        if sub != want:
            raise Refused("'%s' skips or reuses a pre-release number: the next for this release is -pre-%d"
                          % (tag, want))
    if phase != PHASE_REL:
        versions_of(prefix, [t for t, _ in existing] + [tag])  # the mixed-kind rule, with the new id


def previous(prefix, tag, tags):
    """The grammar tag ordering immediately before TAG (review r3, finding F5: the release-notes fallback took the
    newest OTHER tag, so with v75 present the notes of v74 were computed from v75). TAG is excluded and need not
    exist; a TAG outside this prefix's grammar is refused, never guessed."""
    if not tag.startswith(prefix) or not VER_RE.fullmatch(tag[len(prefix):]):
        raise Refused("'%s' is not a version tag of the prefix '%s'" % (tag, prefix))
    k = key(tag[len(prefix):])
    before = [t for t, v in versions_of(prefix, [t for t in tags if t.strip() != tag]) if key(v) < k]
    return before[-1] if before else None


def main(argv):
    if len(argv) < 2:
        print(__doc__.split("\nUsage:")[1].split("\nExit:")[0], file=sys.stderr)
        return 2
    cmd, args = argv[1], argv[2:]
    try:
        if cmd == "parse" and len(args) == 1:
            rel, phase, sub = parse(args[0])
            print({PHASE_DEV: "dev", PHASE_PRE: "pre", PHASE_REL: "release"}[phase])
        elif cmd == "next" and len(args) == 1:
            print(next_of(args[0]))
        elif cmd == "code" and len(args) == 1:
            print(code(args[0]))
        elif cmd == "newest" and len(args) == 1:
            vs = versions_of(args[0], sys.stdin.read().splitlines())
            if not vs:
                raise Refused("no tag matches prefix '%s<version>'" % args[0])
            print(vs[-1][0])
        elif cmd == "sort" and len(args) == 1:
            for t, _ in versions_of(args[0], sys.stdin.read().splitlines()):
                print(t)
        elif cmd == "prev" and len(args) == 2:
            p = previous(args[0], args[1], sys.stdin.read().splitlines())
            if p:
                print(p)
        elif cmd == "check-explicit" and len(args) == 2:
            check_explicit(args[0], args[1], sys.stdin.read().splitlines())
        else:
            print("usage: version_grammar.py parse|next|code VER | newest|sort PREFIX | prev|check-explicit PREFIX TAG",
                  file=sys.stderr)
            return 2
    except Refused as e:
        print("refused: %s" % e, file=sys.stderr)
        return 1
    except OverflowError as e:
        print("refused: %s" % e, file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
