#!/usr/bin/env python3
"""Apply the R-01 heavy-rotation patch to scripts/full_suite/run_full_suite.py.

Written as a file, not a heredoc, so a failure is VISIBLE instead of being swallowed by a
shell `&&` chain that reports the next command's success.
"""

import pathlib
import sys

P = pathlib.Path("scripts/full_suite/run_full_suite.py")


def main() -> int:
    t = P.read_text()
    if "def apply_heavy_rotation" in t:
        print("ALREADY-APPLIED: apply_heavy_rotation present; nothing to do")
        return 0

    # ---- 1. flag ---------------------------------------------------------------
    # NOTE: measured with repr(), not guessed. Two earlier attempts guessed 12/16 then 10/14
    # and both failed the anchor. The file uses 8 spaces for `elif` and 12 for its body here.
    IND = " " * 8
    old_flag = (
        IND + 'elif x in ("--include-heavy", "--heavy"):\n' + IND + "    heavy = True"
    )
    new_flag = (
        old_flag
        + "\n"
        + IND
        + 'elif x == "--rotate-heavy":\n'
        + IND
        + "    try:\n"
        + IND
        + "        rotate_heavy = int(val())\n"
        + IND
        + "        if rotate_heavy < 0:\n"
        + IND
        + "            raise ValueError\n"
        + IND
        + "    except (TypeError, ValueError):\n"
        + IND
        + '        raise Fatal(2, "bad --rotate-heavy (non-negative integer)")'
    )
    if old_flag not in t:
        print("FAIL: flag anchor not found")
        return 2
    t = t.replace(old_flag, new_flag, 1)
    print("  [1/4] --rotate-heavy flag added")

    # ---- 2. helper + default --------------------------------------------------
    helper = '''rotate_heavy = 20  # default slice of heavy gate-mutation units; --rotate-heavy overrides
MUTATION_CURSOR = os.path.join(ROOT, "config", "full_suite_mutation_cursor.json")


def apply_heavy_rotation(units, n, cursor_path=None):
    """Enable the next `n` heavy gate-mutation units in a persistent rotation.

    WHY (R-01, measured 2026-12-07): 358 of 360 `*_mutation_test.sh` rows are tier `heavy`, and the
    default run skips every `heavy` row, so the 1.1 paired-mutation discipline -- the thing that stops
    a gate from being a bluff -- was exercised for roughly ONE gate per run out of 353. A discipline
    that runs 0.3% of the time is not a discipline.

    Running all 353 by default is not affordable (about 80 s each, about 8 h). So the default run takes
    a BOUNDED SLICE that ADVANCES every run; over ceil(353/n) runs every mutation proof is exercised.
    That is standing detection pressure (11.4.226(G)) made mechanical, not a permanent exemption.

    Returns (enabled_ids, cursor_after, pool_size).
    """
    import json as _json

    cand = sorted(
        u
        for u in units
        if not u["run"] and u["path"].endswith("_mutation_test.sh") and u["tier"] == "heavy"
    )
    pool = len(cand)
    if pool == 0 or n <= 0:
        return [], 0, pool
    path = cursor_path or MUTATION_CURSOR
    start = 0
    try:
        with open(path) as fh:
            start = int(_json.load(fh).get("cursor", 0)) % pool
    except (OSError, ValueError, _json.JSONDecodeError):
        start = 0
    picked = [cand[(start + i) % pool] for i in range(min(n, pool))]
    for u in picked:
        u["run"] = True
        u["why"] = "heavy-rotation"
    nxt = (start + len(picked)) % pool
    try:
        d = os.path.dirname(path)
        if d:
            os.makedirs(d, exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w") as fh:
            _json.dump({"cursor": nxt, "pool": pool}, fh, sort_keys=True)
            fh.write("\\n")
        os.replace(tmp, path)
    except OSError as exc:
        out("NOTE: heavy-rotation cursor not persisted ({}); rotation restarts at 0".format(exc))
    return [u["id"] for u in picked], nxt, pool


def plan(rows, heavy_mode, alone=()):'''
    anchor = "def plan(rows, heavy_mode, alone=()):"
    if anchor not in t:
        print("FAIL: plan() anchor not found")
        return 2
    t = t.replace(anchor, helper, 1)
    print("  [2/4] helper + default rotate_heavy=20 inserted")

    # ---- 3. apply after planning ---------------------------------------------
    old_apply = "    units = plan(rows, heavy, alone)"
    new_apply = """    units = plan(rows, heavy, alone)
    if not heavy and rotate_heavy:
        _rot, _cur, _pool = apply_heavy_rotation(units, rotate_heavy)
        if _rot:
            out(
                "HEAVY-ROTATION: enabling {} of {} heavy gate-mutation unit(s) "
                "(cursor -> {}); full coverage over ceil({}/{}) runs. The default set remains "
                "PARTIAL by construction -- this bounds the gap, it does not close it.".format(
                    len(_rot), _pool, _cur, _pool, rotate_heavy
                )
            )"""
    if old_apply not in t:
        print("FAIL: plan() call-site anchor not found")
        return 2
    t = t.replace(old_apply, new_apply, 1)
    print("  [3/4] rotation applied after plan()")

    # ---- 4. write -------------------------------------------------------------
    P.write_text(t)
    print("  [4/4] written")
    return 0


if __name__ == "__main__":
    # No blanket try/except: an uncaught exception already prints a full traceback, and a blind
    # `except Exception` would hide a real failure behind a tidy exit code -- the exact "loud
    # failure made silent" shape this codebase keeps finding.
    sys.exit(main())
