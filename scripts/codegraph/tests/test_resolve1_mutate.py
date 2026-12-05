#!/usr/bin/env python3
"""test_resolve1_mutate.py — the single-edit mutants of runner_patches/resolve1.py.

Purpose   Give test_resolve1_mutations.sh a data table it can list and apply without
          shell escaping. Each mutant edits EXACTLY ONE place of a COPY of resolve1.py.
Usage     test_resolve1_mutate.py --list                    -> "<id>\\t<expected-red-cases>" lines
          test_resolve1_mutate.py --apply <id> <resolve1.py>  (edits the given file in place)
Exit      0 ok; 3 anchor does not occur exactly once (fail loud: a mutant that silently
          applies nothing would be a bluff); 2 usage
Cross     test_resolve1_mutations.sh, ../runner_patches/resolve1.py
"""
import sys

# id: (find, replace, expected-RED test cases in test_resolve1.sh)
#
# M4 ("initialize() no longer drops the memo before detectFrameworks()") was WITHDRAWN on 2026-12-05, not
# excused: on the installed upstream (codegraph 1.6.4) initialize() calls clearCaches() — which drops the memo —
# two lines before detectFrameworks(), so resolve1.plan() no longer inserts that reset at all (it is inserted only
# for an upstream that detects BEFORE it clears, e.g. 1.6.0). A mutant of a line that is not in the built runner
# can only survive, and a surviving mutant was being counted as a failure (`SUMMARY cases=6 failed=1`), which was
# the honest signal for a real defect: while BOTH resets existed they were independently sufficient, so nothing a
# single edit could do would turn R3 red. M3 is now R3's killing mutant, and that is only true because the
# redundant guard is gone — measured: with both resets present M3 left R3 PASSING (the withdrawn mutant's
# equivalence was real, but it proved the oracle was blind, not that the code was right).
MUTANTS = {
    # M1 memo bypass: the memo is never trusted -> stock behaviour (a query per call)
    "M1": ("if (this.helixAllFilesMemo == null) {", "if (true) {", "R1,R4"),
    # M2 not frozen: identity is stable but the array is mutable again
    "M2": ("Object.freeze(this.queries.getAllFilePaths())", "this.queries.getAllFilePaths()", "R1"),
    # M3 clearCaches() no longer drops the memo (the line inside CLEAR_NEW). Also kills R3: on 1.6.4 the memo
    # reset inside initialize() is gone (order-aware plan()), so clearCaches() is the ONLY reset initialize() has.
    "M3": ("        this.helixAllFilesMemo = null; // helix-resolve1\n        this.cachesWarmed = false;",
           "        this.cachesWarmed = false;", "R2,R3"),
    # M5 the vue subset cache always misses (subset re-derived on every call)
    "M5": ("sub = helixVueSubsetCache.get(all);", "sub = undefined;", "R5"),
    # M6 the 1.6.4 regression itself: the redundant in-loop `.vue` guard is put back, so every
    # call re-probes endsWith('.vue') once per .vue file even when the subset came from the cache
    # (R5 counts the probes: derived-once means zero on the second call). §1.1 pairing for the
    # CON-661 fix — reverting VUE_LOOP_NEW to its pre-fix shape must turn R5 RED.
    "M6": ("    for (const file of helixVueFiles(context.getAllFiles())) { // helix-resolve1",
           "    for (const file of helixVueFiles(context.getAllFiles())) { // helix-resolve1 mutant-M6\n"
           "        if (!file.endsWith('.vue'))\n            continue;", "R5"),
}


def main(argv):
    if len(argv) == 2 and argv[1] == "--list":
        for mid, (_, _, red) in MUTANTS.items():
            print(f"{mid}\t{red}")
        return 0
    if len(argv) == 4 and argv[1] == "--apply" and argv[2] in MUTANTS:
        find, repl, _ = MUTANTS[argv[2]]
        with open(argv[3], encoding="utf-8") as fh:
            s = fh.read()
        n = s.count(find)
        if n != 1:
            sys.stderr.write(f"mutant {argv[2]}: anchor occurs {n} times (need exactly 1)\n")
            return 3
        with open(argv[3], "w", encoding="utf-8") as fh:
            fh.write(s.replace(find, repl))
        return 0
    sys.stderr.write(__doc__ or "")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
