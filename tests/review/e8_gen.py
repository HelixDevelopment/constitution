#!/usr/bin/env python3
"""Generator of the e8 boundary table for tests/test_pre_review_checklist.sh (test-side only).

  e8_gen.py gen OUTDIR NAME [--ext NAME2]   write OUTDIR/run_A.nul and OUTDIR/run_B.nul (NUL-separated raw byte paths)
  e8_gen.py mk  ROOT LIST CREATED           create the files of LIST under ROOT, write the created paths to CREATED

The table is built from byte CLASSES with ALL representatives (first, middle and last member of every range, so a range
shifted by one is hit), PAIRWISE: the left side is exhaustive (every representative at prefix length 1, 2, 3, and none)
against three fixed references of the right side, and the right side is exhaustive (suffix length 1, 2, and none) against
three fixed references of the left side. A filler byte beside a representative has the OPPOSITE alphanumeric-ness, so a
mutant that reads the wrong offset sees the wrong verdict. Occurrence cells (the name twice with a separator) and case
cells are added. --ext builds the extension table: control and invalid bytes as neighbours, and a second name with an
interior non-alphanumeric and a self-overlap (border "ab").
Two runs: run A holds the cells whose name is not at the path end, run B the cells whose name IS at the path end (a file
L<name> collides with a directory L<name>/x). Cells are NEVER made unique by changing a neighbour byte; the generator
asserts instead. GEN_AVOID (newline-separated names, normally the real account name) must not occur in any cell.
Expected verdicts are NOT produced here: the oracle (e8_oracle.py) computes them from the rule text.
"""
import os
import sys

REPS = {
    "lower": [b"a", b"m", b"z"],
    "upper": [b"A", b"M", b"Z"],
    "digit": [b"0", b"5", b"9"],
    "slash": [b"/"],
    "dot": [b"."],
    "dash": [b"-"],
    "under": [b"_"],
    "other": [b":", b"@", b"[", b"`", b"{"],
    "nonascii": ["\u00e9".encode(), "\u20ac".encode()],
}
ALNUM = {"lower", "upper", "digit"}


def filler(cls):
    return b"-" if cls in ALNUM else b"q"


def left_variants():
    out = [b""]
    for cls, reps in REPS.items():
        for rep in reps:
            for ln in (1, 2, 3):
                if rep == b"/" and ln == 1:
                    continue  # a git path cannot start with '/'
                out.append(filler(cls) * (ln - 1) + rep)
    return out


def right_variants():
    out = [b""]
    for cls, reps in REPS.items():
        for rep in reps:
            for ln in (1, 2):
                if rep == b"/" and ln == 1:
                    continue  # a git path cannot end with '/'
                out.append(rep + filler(cls) * (ln - 1))
    return out


def main_cells(name, deep=True):
    cells = []
    for lb in left_variants():
        for rb in (b"", b".", b"b"):
            cells.append(lb + name + rb)
    for rb in right_variants():
        for lb in (b"", b"-", b"b"):
            cells.append(lb + name + rb)
    seps = [b"/", b".", b"-", b"a", b"1"]
    keep = ("lower", "upper", "digit", "dot", "slash")
    l1 = [b""] + [(b"q" if r[0] == b"/" else b"") + r[0] for c, r in REPS.items() if c in keep]
    r1 = [b""] + [r[0] + (b"q" if r[0] == b"/" else b"") for c, r in REPS.items() if c in keep]
    for lb in l1:
        for rb in r1:
            for s in seps:
                cells.append(b"o/" + lb + name + s + name + rb)
    up = name.upper()
    cap = name[:1].upper() + name[1:]
    low = name.lower()
    for v in (up, cap, low):
        if v != name:
            for p in (b"c/" + v + b"/q", b"c/x/" + v, b"c/" + v + b".txt", b"c/q-" + v + b"-q"):
                cells.append(p)
    if deep:  # position, length and count dimensions; the mixed-case name run (--base) needs only the case dimension
        cells += position_cells(name) + length_cells(name) + count_cells(name)
    return list(dict.fromkeys(cells))  # the same cell reached twice is ONE cell (no neighbour is ever altered)


def pre(length):
    """Directory prefix of exactly `length` bytes, ending in '/', no empty component. Components are at most 9 bytes up to
    a length of 300 and at most 200 bytes beyond, so a 4000 byte prefix is 20 directories, not 440 (every mutant replay
    creates and removes the whole tree)."""
    out = b""
    cmax = 9 if length <= 300 else 200
    while len(out) < length:
        rem = length - len(out)
        k = min(cmax, rem)
        if rem - k == 1:
            k -= 1
        out += b"d" * (k - 1) + b"/"
    assert len(out) == length and out.endswith(b"/") and b"//" not in out
    return out


def position_cells(name):
    """POSITION dimension (R6-01): the same bad and good contexts behind prefixes of 32, 64 and 250 bytes, two occurrences far
    apart in both good/bad orders, and components near the 255 byte NAME_MAX. A search window or an early stop shorter than
    the longest path is thereby hit."""
    cells = []
    for ln in (32, 64, 250):
        p = pre(ln)
        cells += [p + name + b"/x.txt", p + b"-" + name + b"-x", p + b"a" + name + b"b.txt", p + name + b"b", p + name]
        cells += [b"g/a" + name + b"b/" + p + name + b"/x.txt",   # early good, far bad
                  b"g/" + name + b"/" + p + b"a" + name + b"b.txt",  # early bad, far good
                  b"g/a" + name + b"b/" + p + b"a" + name + b"b.txt"]  # both good
    n = len(name)
    cells += [b"d" * (255 - n - 1) + b"-" + name + b"/x.txt", b"d" * (251 - n) + name + b".txt",
              b"z/" + name + b"e" * (255 - n), b"z/" + name + b"-" * (255 - n)]
    return cells


def maxlen():
    """Longest relative path the table may use: GEN_MAXLEN (the test passes 4060: PATH_MAX 4096 minus a margin; `mk` creates the
    files relative to the table root, so the host's TMPDIR length does not matter). A cell that does not fit is skipped by `mk`
    and the test then FAILS (R6-06)."""
    return int(os.environ.get("GEN_MAXLEN", "3000"))


def length_cells(name):
    """LENGTH dimension (R7-01): the deepest occurrence of the name at total path lengths 255, 256, 300, 1000, 2000 and the
    run-time maximum, in the bad tail, the good tail, a deep third occurrence behind two early good ones, and at path end."""
    cells, n = [], len(name)
    for tot in sorted({255, 256, 300, 1000, 2000, maxlen()}):
        bad, good, end = name + b"/x.txt", b"a" + name + b"b.txt", name
        cells.append(pre(tot - len(bad)) + bad)
        cells.append(pre(tot - len(good)) + good)
        cells.append(pre(tot - len(end)) + end)
        head = b"g/a" + name + b"b/a" + name + b"b/"
        cells.append(head + pre(tot - len(head) - len(bad)) + bad)  # good, good, deep bad
        head2 = b"g/" + name + b"/"
        cells.append(head2 + pre(tot - len(head2) - len(good)) + good)  # early bad, deep good
    return cells


def count_cells(name):
    """COUNT dimension (R7-02): 3, 4 and 5 occurrences in EVERY good/bad ordering (G = a<name>b, B = bare <name>), the
    occurrences close together and far apart (a 70 byte directory prefix between them)."""
    import itertools
    cells, far = [], pre(70)
    for k in (3, 4, 5):
        for combo in itertools.product((b"G", b"B"), repeat=k):
            segs = [(b"a" + name + b"b") if c == b"G" else name for c in combo]
            cells.append(b"o/" + b"/".join(segs) + b"/x.txt")
            cells.append(b"o/" + (b"/" + far).join(segs) + b"/x.txt")
    return cells


def ext_cells(n1, n2):
    cells = []
    pats = (lambda r: r + n1 + b".q", lambda r: b"q" + r + n1 + r + b"q", lambda r: b"x" + n1 + r,
            lambda r: b"e/" + r + n1 + b"-q", lambda r: b"e/q" + n1 + r + b"q")
    # TAB, LF, CR and '?' print as the same '?': each gets ONE distinct pattern, so no two cells collide after sanitizing
    shared = {b"\t": 0, b"\n": 3, b"\r": 1, b"?": 2}
    for r in (b"\t", b"\n", b"\r", b"\x01", b"\x7f", b"\x80", b"\xff", b" ", b"\\", b"*", b"?", b"'", b'"'):
        for k, f in enumerate(pats):
            if r in shared and shared[r] != k:
                continue
            cells.append(f(r))
    far = pre(70)
    for m in (2, 3, 4, 5):  # self-overlapping chain: m occurrences of n2 sharing their border (R7-02)
        chain = n2 + (b"-" + n2[3:]) * (m - 1) if n2.startswith(b"ab-") else n2 * m
        for lb in (b"x/", b"xa", b""):
            for rb in (b"/y", b"b"):
                cells.append(lb + chain + rb)
                cells.append(b"w/" + far + lb + chain + rb)
    for p in (b"v/q" + n2 + b"-ab", b"v/q" + n2 + b"-ab.q", b"v/" + n2 + b"q", b"v/q" + n2 + b"-abq", b"v/qq" + n2 + b"-ab/x"):
        cells.append(p)
    return cells


def split_runs(cells, names):
    a, b = [], []
    for p in cells:
        (b if any(p.endswith(n) or p.endswith(n.upper()) or p.endswith(n[:1].upper() + n[1:]) or p.endswith(n.lower()) for n in names) else a).append(p)
    return a, b


def redact(p, names):
    s = bytes(63 if c in (9, 10, 13) else c for c in p)
    for n in names:
        s = s.replace(n, b"<U>")
    return s


def check(run, label, names, avoid):
    assert len(set(run)) == len(run), f"duplicate cell in run {label}"
    red = [redact(p, names) for p in run]
    assert len(set(red)) == len(red), f"cells collide after sanitizing and redaction in run {label}"
    s = set(run)
    for p in run:
        parts = p.split(b"/")
        assert all(parts) and b"." not in parts and b".." not in parts, f"bad path {p!r}"
        for i in range(1, len(parts)):
            assert b"/".join(parts[:i]) not in s, f"file/dir conflict in run {label}: {p!r}"
        for a in avoid:
            assert a not in p, f"a cell contains the real account name (host-dependent test): {p!r}"


def cmd_gen(argv):
    outdir, name = argv[0], argv[1].encode()
    n2 = argv[argv.index("--ext") + 1].encode() if "--ext" in argv else None
    avoid = [x for x in os.environb.get(b"GEN_AVOID", b"").split(b"\n") if x]
    if n2 is None:
        cells, names = main_cells(name, deep="--base" not in argv), [name]
    else:
        cells, names = ext_cells(name, n2), [name, n2]
    a, b = split_runs(cells, names)
    for lab, run in (("A", a), ("B", b)):
        check(run, lab, names, avoid)
        with open(os.path.join(outdir, f"run_{lab}.nul"), "wb") as fh:
            fh.write(b"".join(p + b"\0" for p in run))
    print(f"runA={len(a)} runB={len(b)} total={len(a) + len(b)}")


def cmd_mk(argv):
    root, lst, created = os.fsencode(argv[0]), os.path.abspath(argv[1]), os.path.abspath(argv[2])
    ok, skipped = [], 0
    os.chdir(root)  # paths are created RELATIVE to the table root: only the relative length counts against PATH_MAX, so
    #                 the deepest cell does not depend on how long the host's TMPDIR is (R7-01, host independence)
    for p in open(lst, "rb").read().split(b"\0"):
        if not p:
            continue
        full = p
        try:
            if os.path.dirname(full):
                os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "wb") as fh:
                fh.write(b"ok\n")
            ok.append(p)
        except OSError:
            skipped += 1  # unrepresentable on this filesystem: left out of the expected set; the test FAILS on skipped>0 (R6-06)
    with open(created, "wb") as fh:
        fh.write(b"".join(p + b"\0" for p in ok))
    print(f"created={len(ok)} skipped={skipped}")


if __name__ == "__main__":
    {"gen": cmd_gen, "mk": cmd_mk}[sys.argv[1]](sys.argv[2:])
