#!/usr/bin/env python3
"""survey_compare.py - round-3 fixer: compare survey outputs (survey_round3.py / the round-2 survey.py) file by file.

Usage : python3 -I survey_compare.py NAME=SURVEY_TSV [NAME=SURVEY_TSV ...]   (the first one is the reference)
Input : rows `exit code <TAB> path <TAB> guard stderr (first 600 characters)`.
Output: per survey, the number of files, allowed (exit 0), blocked (exit 2), other exit codes; then, for every
        later survey against the reference, the files that flip allow -> block, block -> allow, and the files
        blocked by both whose class set (`class X` in the stderr) differs, each with its classes.
Exit  : 0 when every survey has the same file set and every exit code is 0 or 2; 1 otherwise (a file missing
        from one survey, or another exit code, is reported, never counted as allowed).
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import re
import sys


def load(path):
    rows = {}
    for ln in open(path, encoding="utf-8", errors="surrogateescape").read().splitlines():
        f = ln.split("\t", 2)
        if len(f) < 2:
            continue
        rows[f[1]] = (int(f[0]), ",".join(sorted(set(re.findall(r"class ([A-Z])", f[2] if len(f) > 2 else "")))))
    return rows


def main():
    surveys = [a.split("=", 1) for a in sys.argv[1:]]
    if len(surveys) < 2 or any(len(s) != 2 for s in surveys):
        print(__doc__)
        return 2
    data = [(n, load(p)) for n, p in surveys]
    bad = 0
    for n, d in data:
        rcs = [v[0] for v in d.values()]
        other = sum(1 for r in rcs if r not in (0, 2))
        bad += other > 0
        print("%s: %d files, %d allowed, %d blocked, %d other exit codes"
              % (n, len(d), rcs.count(0), rcs.count(2), other))
    ref_n, ref = data[0]
    for n, d in data[1:]:
        if set(d) != set(ref):
            print("FILE SET DIFFERS between %s and %s: %d only in %s, %d only in %s"
                  % (ref_n, n, len(set(ref) - set(d)), ref_n, len(set(d) - set(ref)), n))
            bad += 1
        common = sorted(set(d) & set(ref))
        up = [f for f in common if ref[f][0] == 0 and d[f][0] == 2]
        down = [f for f in common if ref[f][0] == 2 and d[f][0] == 0]
        cls = [f for f in common if ref[f][0] == 2 and d[f][0] == 2 and ref[f][1] != d[f][1]]
        print("%s against %s: allow -> block %d, block -> allow %d, class changed %d"
              % (n, ref_n, len(up), len(down), len(cls)))
        for tag, lst in (("allow -> block", up), ("block -> allow", down), ("class changed", cls)):
            for f in lst:
                print("  %s\t%s\t%s: %s -> %s" % (tag, f, n, ref[f][1] or "-", d[f][1] or "-"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
