#!/usr/bin/env python3
"""Inventory census instrument for the scanner class inventory (design rev 3, T2, 7.2.10).

Reads docs/design/scanner_class_inventory.tsv (one row per class member: id, member, disposition,
test_ids) and docs/design/scanner_test_ids.tsv (one row per test id: test_id, kind, location).
Fails (exit 1) when a row names no test id, a row names a test id that is not registered, or a
registered test id (kind other than `support`) is named by no row. A test id whose location file does
not exist yet is reported as OWED, never as a missing row. `--selftest` proves the instrument itself
with planted defects (section 11.4.107(10): golden-good PASS, golden-bad FAIL).

Usage: python3 -I tests/security/test_scan_engine_inventory_census.py [--inv F] [--ids F] [--no-selftest]
Exit: 0 consistent; 1 inconsistent or a file missing; 2 usage error.
"""
import os
import sys
import tempfile
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
INV = os.path.join(ROOT, "docs", "design", "scanner_class_inventory.tsv")
IDS = os.path.join(ROOT, "docs", "design", "scanner_test_ids.tsv")
KINDS = {"matrix", "mutant", "needle", "static", "doc", "support", "unit"}


def read_tsv(path, ncols):
    rows = []
    with open(path, encoding="utf-8") as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) != ncols:
                raise ValueError("%s:%d: expected %d columns, got %d" % (path, n, ncols, len(cols)))
            rows.append(cols)
    return rows


def check(inv_path, ids_path, root=ROOT):
    """Return (problems, owed). A missing file is a problem, never an empty pass."""
    problems, owed = [], []
    for p in (inv_path, ids_path):
        if not os.path.isfile(p):
            problems.append("missing file: %s" % os.path.relpath(p, root))
    if problems:
        return problems, owed
    try:
        inv = read_tsv(inv_path, 4)
        ids = read_tsv(ids_path, 3)
    except ValueError as exc:
        return [str(exc)], owed
    if not inv:
        problems.append("inventory holds no rows (an empty inventory is not a pass)")
    registry = {}
    for tid, kind, loc in ids:
        if tid in registry:
            problems.append("test id registered twice: %s" % tid)
        if kind not in KINDS:
            problems.append("test id %s has unknown kind %s" % (tid, kind))
        registry[tid] = (kind, loc)
    seen_rows, named = set(), set()
    for rid, member, disp, tests in inv:
        if rid in seen_rows:
            problems.append("row id repeated: %s" % rid)
        seen_rows.add(rid)
        if not member.strip() or not disp.strip():
            problems.append("row %s: empty member or disposition" % rid)
        tl = [t for t in tests.split(";") if t.strip()]
        if not tl:
            problems.append("row %s names no test id" % rid)
        for t in tl:
            named.add(t)
            if t not in registry:
                problems.append("row %s names unregistered test id %s" % (rid, t))
    for tid, (kind, loc) in registry.items():
        if kind != "support" and tid not in named:
            problems.append("test id %s (kind %s) is named by no row" % (tid, kind))
        if loc != "-" and not os.path.exists(os.path.join(root, loc)):
            owed.append("%s -> %s" % (tid, loc))
    return problems, owed


def selftest():
    """Golden-good passes; each planted defect fails; a negative control keeps the checker honest."""
    tmp = tempfile.mkdtemp(prefix="inv_census_")
    try:
        def w(name, text):
            p = os.path.join(tmp, name)
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(text)
            return p
        good_inv = "1\tm1\td1\tT-A;T-B\n2\tm2\td2\tT-B\n"
        good_ids = "T-A\tmatrix\t-\nT-B\tmutant\t-\nT-S\tsupport\t-\n"
        cases = [
            ("golden-good", good_inv, good_ids, False),
            ("row-without-test-id", "1\tm1\td1\t\n2\tm2\td2\tT-A;T-B\n", good_ids, True),
            ("test-id-without-row", "1\tm1\td1\tT-A\n", good_ids, True),
            ("unregistered-id", good_inv.replace("T-A;T-B", "T-A;T-X"), good_ids, True),
            ("empty-inventory", "", good_ids, True),
            ("support-id-needs-no-row", good_inv, good_ids, False),
        ]
        for name, inv_text, ids_text, want_fail in cases:
            probs, _ = check(w("inv.tsv", inv_text), w("ids.tsv", ids_text), tmp)
            if bool(probs) != want_fail:
                print("SELFTEST FAIL %s: problems=%r want_fail=%s" % (name, probs, want_fail))
                return False
        probs, _ = check(os.path.join(tmp, "absent1"), os.path.join(tmp, "absent2"), tmp)
        if not probs:
            print("SELFTEST FAIL missing-file")
            return False
        return True
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv):
    inv, ids, run_self = INV, IDS, True
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--inv" and i + 1 < len(argv):
            inv = argv[i + 1]; i += 2
        elif a == "--ids" and i + 1 < len(argv):
            ids = argv[i + 1]; i += 2
        elif a == "--no-selftest":
            run_self = False; i += 1
        else:
            print("usage: see module docstring", file=sys.stderr)
            return 2
    if run_self and not selftest():
        return 1
    problems, owed = check(inv, ids)
    for p in problems:
        print("FAIL: " + p)
    for o in owed:
        print("OWED: " + o)
    if problems:
        return 1
    print("PASS: inventory census consistent (%d owed test locations)" % len(owed))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
