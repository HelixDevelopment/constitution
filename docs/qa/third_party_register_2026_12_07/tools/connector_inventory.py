#!/usr/bin/env python3
"""connector_inventory.py -- class inventory of the list connectors a section claim's clause runs and section lists use.

Purpose
  The clause-list reading of scripts/upstream_forks/check_upstream_fork_register.py takes ONE connector set
  (LIST_CONNECTORS). This instrument enumerates, independently of that set, every gap the given texts write
  (1) between two clause groups that follow a section number (§11.4.293(B) to (F)), (2) between two labels
  inside one clause group (§11.4.66(B, C)) and (3) between two section numbers of one list (§11.4.66 and
  11.4.67). A gap is any run of at most 16 characters holding no line end, no bracket and at most one word.
  A gap holding '§' or an abbreviated number ('/.112') starts a new claim and is not a gap of the run. Each distinct gap (blanks collapsed) is
  printed with its count, an example and a status: IN-SET when the checker's connector pattern reads it whole
  (an empty gap, '', is a directly attached group); WORD when it holds a word that is not a connector (by
  design such a word ends the run: '§11.4.288(C.7) decision (4)'; listed, never a failure); OUT-OF-CHARSET
  when it holds a character outside printable ASCII (the en dash of '§11.4.201(6)–(12)': the register's
  character-set rule refuses it before any claim is read; listed, never a failure); NOT-IN-SET when it is
  punctuation only and the pattern does not read it (a connector missing from the set).
  Control needles (section 11.4.201(7)(b), 11.4.273), run through the same path before the counts are trusted:
    positive  a planted text holding '§1.2(B) to (C)', '§1.2(B ; C)' and '§1.2 and 3.4' must yield the gaps
              'to', ';' and 'and' (classes 1, 2, 3), each IN-SET;
    negative  a planted text holding '§1.2(B) ~ (C)' and '§1.2(B) zzqq (C)' must yield '~' NOT-IN-SET and
              'zzqq' WORD;
    needle    the first file must contain the known gap the caller names with --needle (counted > 0).
  A failed control prints CONTROL FAIL and exits 2: the counts are then not evidence.
Usage
  connector_inventory.py [--needle GAP] FILE [FILE...]
Exit
  0 no gap found is NOT-IN-SET; 1 a gap is NOT-IN-SET (each is listed); 2 a control failed or a file is unreadable.
Side-effects
  none: reads the files and imports the checker module (no I/O at import).
Evidence class
  gate-logic (section 11.4.289(C)(2)): a census of the text, never a proof that the checker reads every gap.
"""
import collections
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CHK = os.environ.get("CHECKER_UNDER_TEST") or os.path.normpath(
    os.path.join(HERE, "..", "..", "..", "..", "scripts", "upstream_forks", "check_upstream_fork_register.py"))

NUM = r"[0-9]+(?:\.[0-9]+)*"
GROUP = r"[(\[](?P<c>[^()\[\]\n]{1,24})[)\]]"
GAP = r"(?P<g>[^()\[\]\n]{0,16}?)"


def gaps(text):
    """Yield (class, gap, example) for every gap of the three classes in text."""
    for m in re.finditer(r"§(?:§[ \t]*)?(?P<n>%s)" % NUM, text):
        pos = m.end()
        # class 3: section list
        k = pos
        while True:
            s = re.match(r"(?P<g>[^()\[\]\n0-9§]{1,16}?)(?P<n>[0-9]+\.[0-9]+(?:\.[0-9]+)*)(?![0-9])", text[k:k + 40])
            if s is None or len(s.group("g").split()) > 1 or re.search(r"[.!?]\s", s.group("g")):
                break
            yield 3, s.group("g"), text[m.start():k + s.end()]
            k += s.end()
        # classes 1 and 2: the clause groups after the number
        g = re.match(GROUP, text[pos:pos + 40])
        while g is not None:
            for sep in re.findall(r"[A-Za-z0-9.]+([^A-Za-z0-9.]+|\.\.+)(?=[A-Za-z0-9])", g.group("c")):
                yield 2, sep, text[m.start():pos + g.end()]
            pos += g.end()
            nxt = re.match(GAP + GROUP, text[pos:pos + 60])
            if nxt is None or re.search(r"§|\.[0-9]", nxt.group("g")) or not label_like(nxt.group("c")) or len(re.findall(r"[A-Za-z]+", nxt.group("g"))) > 1 or \
                    re.search(r"[.!?]\s|[.!?]$", nxt.group("g")) and ".." not in nxt.group("g"):
                break
            yield 1, nxt.group("g"), text[m.start():pos + nxt.end()]
            g = re.match(GROUP, text[pos + len(nxt.group("g")):pos + len(nxt.group("g")) + 40])
            pos += len(nxt.group("g"))


def label_like(content):
    """A group whose every token is short (at most 4 characters) or holds a digit: a clause list, not a title."""
    toks = re.findall(r"[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*", content)
    return bool(toks) and all(len(t) <= 4 or re.search(r"[0-9]", t) for t in toks)


def norm(g):
    return re.sub(r"[ \t]+", " ", g).strip()


def main(argv):
    needle = None
    if argv[:1] == ["--needle"]:
        needle, argv = argv[1], argv[2:]
    if not argv:
        print(__doc__.split("Usage")[1].split("Exit")[0].strip())
        return 2
    spec = importlib.util.spec_from_file_location("chk", CHK)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    conn = re.compile(mod.CONN)

    def inset(g):
        if g.strip() == "" or conn.fullmatch(g) is not None:
            return "IN-SET"
        if re.search(r"[^\x20-\x7e]", g):
            return "OUT-OF-CHARSET"
        return "WORD" if re.search(r"[A-Za-z]", g) else "NOT-IN-SET"

    print("checker %s; connector set: %s" % (os.path.basename(CHK), " ".join(k for k, _ in mod.LIST_CONNECTORS)))
    pos = {(c, norm(g)): inset(g) for c, g, _ in gaps("x §1.2(B) to (C) y §1.2(B ; C) z §1.2 and 3.4 w")}
    ok_pos = pos.get((1, "to")) == pos.get((2, ";")) == pos.get((3, "and")) == "IN-SET"
    neg = {(c, norm(g)): inset(g) for c, g, _ in gaps("x §1.2(B) ~ (C) y §1.2(B) zzqq (C) z")}
    ok_neg = neg.get((1, "~")) == "NOT-IN-SET" and neg.get((1, "zzqq")) == "WORD"
    print("control positive (to / ; / and read, IN-SET): %s %r" % ("PASS" if ok_pos else "CONTROL FAIL", pos))
    print("control negative (~ NOT-IN-SET, zzqq WORD): %s %r" % ("PASS" if ok_neg else "CONTROL FAIL", neg))
    if not (ok_pos and ok_neg):
        return 2
    rc = 0
    for i, path in enumerate(argv):
        try:
            text = open(path, encoding="utf-8").read()
        except OSError as exc:
            print("UNREADABLE %s (%s)" % (path, exc.strerror))
            return 2
        found = collections.OrderedDict()
        for c, g, ex in gaps(text):
            key = (c, norm(g))
            n, e, s = found.get(key, (0, ex, inset(g)))
            found[key] = (n + 1, e, s)
        print("== %s (%d bytes)" % (os.path.basename(path), len(text)))
        if i == 0 and needle is not None:
            hit = sum(n for (c, g), (n, _, _) in found.items() if g == needle)
            print("control needle %r: %d %s" % (needle, hit, "PASS" if hit else "CONTROL FAIL"))
            if not hit:
                return 2
        names = {1: "between groups", 2: "inside a group", 3: "between section numbers"}
        for (c, g), (n, ex, s) in sorted(found.items(), key=lambda x: (x[0][0], -x[1][0], x[0][1])):
            print("class %d %-24s gap %-10r count %5d %-10s e.g. %s" % (c, names[c], g, n, s, ex[:70]))
            if s == "NOT-IN-SET":
                rc = 1
    print("RESULT: %s" % ("no gap is NOT-IN-SET" if rc == 0 else "a gap is NOT-IN-SET"))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
