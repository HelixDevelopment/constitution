"""frag_red.py - round-3 fixer: the RED/GREEN family table of the round-3 README, counted from red_table5.py output.

Usage: python3 -I frag_red.py RED_TABLE_TSV REDS GREEN
  RED_TABLE_TSV  out/red_table6.tsv (red_table5.py output: id tool want <one column per guard> label)
  REDS           comma-separated guard columns that count as "before" (base,r2)
  GREEN          the guard column of the final guard (fix10)
Prints Markdown: one row per family (A, B, C10 to C15, N, F, I): cells, RED on any REDS column, RED on none,
ok in GREEN; then the number of non-INFO cells, how many FAIL in each REDS column and in all of them, and the
ids that are RED on none (regression guards, listed so nothing is hidden).
Exit 1 when a column is BLIND or missing, or when a non-INFO cell is not ok in GREEN.
"""
import sys


def family(i):
    if i.startswith("C1"):
        return "C"
    return i[0]


NAMES = {"A": "A (set A, C1)", "B": "B (input routes, PE-6, PE-8, PE-9, PE-13 to PE-15, PE-20, PE-21)",
         "C": "C10 to C15 (PE-7)", "N": "N (negative controls, rc 0 wanted)",
         "F": "F (fail-closed by design, PE-20: blocked, class P wanted)", "I": "I (INFO)"}


def main():
    path, reds, green = sys.argv[1], sys.argv[2].split(","), sys.argv[3]
    rows = [ln.rstrip("\n").split("\t") for ln in open(path, encoding="utf-8") if not ln.startswith("#")]
    head, body = rows[0], rows[1:]
    col = {n: k for k, n in enumerate(head)}
    for n in reds + [green]:
        if n not in col:
            print("BLIND: no column %s" % n, file=sys.stderr)
            return 1
    fam = {}
    bad = 0
    notred = []
    nred = {n: 0 for n in reds}
    nall = 0
    nonfo = 0
    for r in body:
        if any(r[col[n]] == "BLIND" for n in reds + [green]):
            print("BLIND row %s %s" % (r[0], r[1]), file=sys.stderr)
            return 1
        f = family(r[0])
        d = fam.setdefault(f, [0, 0, 0, 0])
        d[0] += 1
        if r[2] == "info":
            continue
        nonfo += 1
        red = [n for n in reds if r[col[n]] == "FAIL"]
        for n in red:
            nred[n] += 1
        if len(red) == len(reds):
            nall += 1
        if red:
            d[1] += 1
        else:
            d[2] += 1
            notred.append("%s/%s" % (r[0], r[1]))
        if r[col[green]] == "ok":
            d[3] += 1
        else:
            bad += 1
            print("NOT GREEN %s %s" % (r[0], r[1]), file=sys.stderr)
    print("| Family | Cells | RED on %s | not RED on either | GREEN now |" % " or ".join(reds))
    print("|---|---|---|---|---|")
    for f in ("A", "B", "C", "N", "F", "I"):
        if f not in fam:
            continue
        d = fam[f]
        if f == "I":
            print("| %s | %d | n/a | n/a | n/a (printed) |" % (NAMES[f], d[0]))
        else:
            print("| %s | %d | %d | %d | %d |" % (NAMES[f], d[0], d[1], d[2], d[3]))
    print()
    print("Of the %d non-INFO cells, %s; %d FAIL on all of %s." % (
        nonfo, ", ".join("%d FAIL on %s" % (nred[n], n) for n in reds), nall, ", ".join(reds)))
    print()
    print("RED on none of %s (%d): %s." % (", ".join(reds), len(notred), ", ".join(notred)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
