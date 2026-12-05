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
# M4 ("initialize() no longer drops the memo before detectFrameworks()") was WITHDRAWN, not excused. CON-667
# measured why it can never be anything but a survivor, rather than resting on the argument that produced the first
# withdrawal:
#   * the installed stock 1.6.4 `initialize()` calls `this.clearCaches()` (lib/dist/resolution/index.js:416) BEFORE
#     detectFrameworks() (:419), so `init_reset_needed(stock)` is False and plan() does not insert the entry reset at
#     all — measured on the real package, and the built patched runner contains the reset line 0 times;
#   * R3's own driver already IS the scenario the CON-661 report proposed (arm the memo, insert a .vue row AFTER
#     indexing, then re-initialize), and it is satisfied by the clearCaches() reset that initialize() reaches first —
#     so the entry reset has no observable effect to remove. A "surviving" M4 said nothing about R3's eyesight.
# The anchor is now defended where it actually exists: M3 kills R2+R3 through the SINGLE load-bearing reset (it only
# became the sole reset once the dead entry reset stopped being emitted), R3o pins the order-aware predicate, and M7
# pins the INSERTION that R3o could not see. Nothing was weakened to make a mutant pass: the mutant that could not
# name an effect was retired, and the two real effects it was standing in for are killed by M3 and M7.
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
           ("    for (const file of helixVueFiles(context.getAllFiles())) { // helix-resolve1 mutant-M6\n"
            "        if (!file.endsWith('.vue'))\n            continue;"), "R5"),
    # M7 (CON-667/D7) plan() stops ACTING on the order-aware predicate: init_reset_needed() still answers
    # correctly, but the insertion is deleted, so the 1.6.0 guarantee evaporates silently. R3o (the
    # predicate's golden pair) stays GREEN under M7 — that was the hole: nothing observed the INSERTION.
    # R3i drives the real plan() and asserts the emitted text, so it turns RED here and stays GREEN
    # unmutated (both directions, §11.4.201(1)).
    "M7": (("    need_init = init_reset_needed(text)\n"
            "    if need_init:\n"
            "        p.replace_once(view, RES, INIT_ANCHOR, INIT_NEW, \"initialize() detectFrameworks entry\")\n"),
           "    need_init = init_reset_needed(text)\n", "R3i"),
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
