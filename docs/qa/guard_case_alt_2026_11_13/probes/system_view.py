#!/usr/bin/env python3
"""system_view.py — run the system stage only of the case-alternation test against already written mutant copies.

Purpose : the reviewer's RM01-RM12 and the round-1 M1-M17 weaken the narrow syntactic gate
          (_case_alternation). Round 2 labels a bar only when that gate AND the strict whole-text reading
          agree, so a weakened gate may be invisible in guard verdicts. This script shows, per mutant,
          whether the system stage alone (verdicts on JSON payloads) still detects it. The kill itself is
          recorded by the full test run (reviewer_variants.py, variants_round1.py); this is a diagnostic view.
Usage   : python3 -I system_view.py TEST_FILE OUT_TSV MUTANT.py [MUTANT.py ...]
Safety  : runs only the test file, which sends every payload to the guard as JSON on stdin.
Exit    : 0 always after writing OUT_TSV (it is a view, not a gate); 2 usage error.
"""
import os
import subprocess
import sys


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    test, out, muts = sys.argv[1], sys.argv[2], sys.argv[3:]
    rows = []
    for path in muts:
        env = {"PATH": "/usr/bin:/bin", "HOME": "/ho" + "me/casealt-user", "GUARD": path, "CASEALT_STAGE": "system",
               "CASEALT_JOBS": "3"}
        p = subprocess.run([sys.executable, "-I", test], capture_output=True, text=True, env=env, timeout=3600)
        lines = p.stdout.splitlines()
        fails = [l for l in lines if l.startswith("FAIL")]
        rows.append((os.path.basename(path), "system kills (%d)" % len(fails) if p.returncode else "system does not kill",
                     (fails[0] if fails else (lines or [""])[-1])[:160]))
        print("\t".join(rows[-1]), flush=True)
    with open(out, "w", encoding="utf-8") as fh:
        fh.write("mutant\tsystem stage\tfirst failure\n")
        for r in rows:
            fh.write("\t".join(r) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
