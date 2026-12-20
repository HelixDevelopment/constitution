#!/usr/bin/env python3
"""tests/sync/test_exit0_s2b1_mutations.py -- mutants of CON-537 S2b step 1 (the H source, the sparse guard).
M1 (H from the PRE-write tag) is killed by tests/sync/test_exit0_s2b1.py test_T_R3_1 (it asserts the post-write source
and shows what the pre-write one would have said); M2..M7 are textual: one change of the engine, the s2b1 suite runs
against it (SYNC_ENGINE_PY). A survivor exits 1.  Usage: python3 -I tests/sync/test_exit0_s2b1_mutations.py   Classification: universal (section 11.4.17).
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
SUITE = os.path.join(HERE, "test_exit0_s2b1.py")
MUTANTS = [
    ("M2", "drop the sparse-in-force guard (S always skip-worktree)", 'return "skip-worktree" if forced is True else "unknown"', 'return "skip-worktree"'),
    ("M2b", "guard: core.sparseCheckout value not read", 'if c.rc == 1 or c.out.strip() != "true":', "if c.rc == 1:"),
    ("M3", "guard reads the main .git directory directly", "    path = g.out.strip()\n", '    path = os.path.join(repo.abspath, ".git", "info", "sparse-checkout")\n'),
    ("M4", "an empty patterns file is not in force", '    if status == "ok":\n        return True\n    return None if status == "too-large"',
     '    if status == "ok" and _data:\n        return True\n    return None if status == "too-large"'),
    ("M5", "a missing patterns file is in force", '    return None if status == "too-large" else False', '    return None if status == "too-large" else True'),
    ("M6", "a lower-case tag is skip-worktree", '    return "assume-unchanged"\n\n\ndef ignorecase_folds', '    return "skip-worktree"\n\n\ndef ignorecase_folds'),
    ("M7", "an unanswered hidden read is normal", '    if hidden is None:\n        return "unknown"\n    tag = hidden.get(p)', '    if hidden is None:\n        return "normal"\n    tag = hidden.get(p)'),
    ("M8", "an unanswered config read is off", "    if not c.answered:\n        return None\n    if c.rc == 1", "    if not c.answered:\n        return False\n    if c.rc == 1"),
]


def main():
    only = sys.argv[2].split(",") if len(sys.argv) > 2 and sys.argv[1] == "--only" else None
    src = open(ENGINE).read()
    scratch = tempfile.mkdtemp(prefix="s2b1mut.")
    surv = []
    try:
        for mid, desc, a, b in MUTANTS:
            if only and mid not in only:
                continue
            if src.count(a) != 1:
                print(f"  {mid}: ANCHOR MISSING OR DUPLICATED ({src.count(a)})")
                surv.append(mid)
                continue
            mp = os.path.join(scratch, mid + ".py")
            with open(mp, "w") as f:
                f.write(src.replace(a, b))
            p = subprocess.run(["python3", "-I", SUITE], env=dict(os.environ, SYNC_ENGINE_PY=mp), capture_output=True, text=True)
            print(f"  {mid}: {desc}: {'KILLED' if p.returncode else 'SURVIVED'}")
            if not p.returncode:
                surv.append(mid)
    finally:
        real, base_tmp = os.path.realpath(scratch), os.path.realpath(tempfile.gettempdir())
        if os.path.isdir(real) and os.path.dirname(real) == base_tmp and os.path.basename(real).startswith("s2b1mut."):
            shutil.rmtree(real)
    print(f"s2b1 mutants: {len(MUTANTS)}, survivors {surv}")
    return 0 if not surv else 1


sys.exit(main())
