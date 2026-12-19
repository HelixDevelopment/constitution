#!/usr/bin/env python3
"""Paired mutation proof (section 1.1) for scripts/workable-items/id_allocator_places.py.

Each mutant is (name, find, replace): the find text must occur exactly once in the module; the module and its exclusion file are
copied into a TemporaryDirectory (removed by Python on exit), ONE textual change is applied, and test_id_allocator_places.py is run
against the copy (ID_ALLOCATOR_PLACES). A mutant is KILLED only when that run printed 'Ran N tests' with N > 0 and ended in FAIL/ERROR.
The unmutated module must pass first. Exit 0: baseline green and every mutant killed; 1: a survivor or a no-run; 2: setup error.
Run: python3 scripts/workable-items/tests/id_allocator_places_mutation.py
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
WI = os.path.dirname(HERE)
SRC = os.path.join(WI, "id_allocator_places.py")
TEST = os.path.join(HERE, "test_id_allocator_places.py")
MUTANTS = [
    ("reason-place-limit-off", "if want and want != pid:", "if False:"),
    ("census-check-off", "if require_census and c.status", "if False and c.status"),
    ("census-proof-optional", "and not (census_proof or {}).get((pid, kind)):", "and False:"),
    ("census-flag-flipped", "CENSUS_PENDING = True ", "CENSUS_PENDING = False "),
    ("row-length-unchecked", "if len(rows[pid]) != len(KINDS):", "if False:"),
    ("row-set-unchecked", "if set(rows) != set(ids):", "if False:"),
    ("duplicate-place-id-allowed", "if len(set(ids)) != len(ids):", "if False:"),
    ("ambiguity-tie-allowed", "if [g.id for g in got] != [p.id]:", "if p.id not in [g.id for g in got]:"),
    ("sample-check-off", "if [g.id for g in got] != [p.id]:", "if False:"),
    ("blind-advice-unchecked", 'if st == "B" and (pid, arg) in BLIND_ADVICE:', 'if st == "B":'),
    ("reader-lists-merged", 'if st == "S" and arg in S_READERS:', 'if st == "S" and arg in S_READERS + G_READERS:'),
    ("git-reader-lists-merged", 'if st == "G" and arg in G_READERS:', 'if st == "G" and arg in G_READERS + S_READERS:'),
    ("reason-list-widened", 'if st == "O" and arg in O_REASONS:', 'if st == "O":'),
    ("strict-list-drops-one", '"BISECT_HEAD", "MERGE_AUTOSTASH"', '"MERGE_AUTOSTASH"'),
    ("p2t-read-strict", '"P2t": _R(_T,', '"P2t": _R("S:R_STRICT_REF",'),
    ("p2t-pattern-narrowed", r'r"[A-Z][A-Z0-9_]*(\.lock)?", 10', r'r"(BISECT_START)(\.lock)?", 10'),
    ("p7b-config-worktree-not-text", '"P7b": _R("-", "-", "-", "-", _T,', '"P7b": _R("-", "-", "-", "-", "-",'),
    ("p14b-not-text", '"P14b": _R("-", "-", "-", "-", _T,', '"P14b": _R("-", "-", "-", "-", "-",'),
    ("p7a-gitdir-text", '"P7a": _R(*["n"] * 12)', '"P7a": _R(*["S:R_TEXT"] * 12)'),
    ("modules-always-p8", "if parts[0] == \"modules\" and is_git_dir is not None:", "if parts[0] == \"modules\":"),
    ("modules-test-ignored", 'if is_git_dir("/".join(parts[:i])):', "if True:"),
    ("search-not-fullmatch", "re.fullmatch(p.regex, rel)", "re.search(p.regex, rel)"),
    ("worktree-recursion-off", 'if not got and parts[0] == "worktrees" and len(parts) > 2:', "if False:"),
    ("format-ignored", "p.fmt in (fmt, \"both\") and", ""),
    ("lock-priority-raised", r'r".+\.lock", 5,', r'r".+\.lock", 99,'),
    ("cache-dir-renamed", 'CACHE_DIR = "workable-items-scan-cache"', 'CACHE_DIR = "workable-items-scan-cache2"'),
    ("lfs-not-pruned-claim-broken", 'r"hooks/[^/]+\\.sample", 50', 'r"(hooks/[^/]+\\.sample|lfs/.+)", 50'),
    ("pending-exclusion-excluded", 'if e.status == "decided")', "if True)"),
    ("decided-without-decision", "if (status == \"decided\") != bool(decision):", "if False:"),
    ("exclusion-field-count-off", "if len(f) != 4:", "if False:"),
    ("exclusion-duplicate-allowed", "or path in seen or", "or"),
    ("exclusion-status-open", "or status not in EXCLUSION_STATUS or", "or"),
    ("render-drops-pending-note", '"PENDING (slice 2)."', '"required and present."'),
    ("render-nondeterministic-order", "for p in table.places:\n        L.append", "for p in reversed(table.places):\n        L.append"),
    ("p9-not-blind", '"P9": _R(*["B:in-progress"] * 12)', '"P9": _R(*["-"] * 12)'),
    ("p12-read", '"P12": _R(*["g"] * 12)', '"P12": _R(*["S:R_TEXT"] * 12)'),
    ("p13-index-dropped", '"G:R_INDEX", "-", "G:R_INDEX", "-")', '"-", "-", "-", "-")'),
    ("reftable-p6-file-reader", '"P6": _R("G:R_GIT_REFS", "G:R_GIT_REFS", "G:R_GIT_REFLOG", "G:R_GIT_REFLOG"', '"P6": _R("-", "-", "-", "-"'),
    ("ref-format-unchecked", 'if ref_format not in ("files", "reftable"):', "if False:"),
    ("path-normalisation-off", 'if not rel or rel.startswith("/") or any(s in ("", ".", "..") for s in parts):', "if False:"),
]


def run(module_path: str):
    env = dict(os.environ, ID_ALLOCATOR_PLACES=module_path, PYTHONDONTWRITEBYTECODE="1")  # no stale .pyc between same-size mutants
    p = subprocess.run([sys.executable, TEST], env=env, capture_output=True, text=True)
    out = p.stdout + p.stderr
    m = re.search(r"Ran (\d+) tests?", out)
    return p.returncode, int(m.group(1)) if m else 0, out


def main() -> int:
    src = open(SRC, encoding="utf-8").read()
    names = [m[0] for m in MUTANTS]
    if len(set(names)) != len(names):
        print("duplicate mutant names"); return 2
    with tempfile.TemporaryDirectory(prefix="idalloc-places-mut.") as box:
        shutil.copy(os.path.join(WI, "id_allocator_exclusions.tsv"), box)
        path = os.path.join(box, "id_allocator_places.py")
        shutil.copy(SRC, path)
        rc, n, out = run(path)
        if rc != 0 or n == 0:
            print("baseline not green:\n" + out[-800:]); return 1
        print(f"baseline OK ({n} tests)")
        bad = 0
        for name, find, repl in MUTANTS:
            if src.count(find) != 1:
                print(f"SETUP-ERROR {name}: find text occurs {src.count(find)} times"); return 2
            open(path, "w", encoding="utf-8").write(src.replace(find, repl))
            rc, n, out = run(path)
            at_load = n == 0 and rc != 0 and "TableError" in out   # the module itself refused to load: the loader is the check
            killed = at_load or (n > 0 and rc != 0 and ("FAIL:" in out or "ERROR:" in out))
            print(("KILLED   " if killed else "SURVIVED ") + name + ("  (load refusal)" if at_load else "") + ("  (NO-RUN)" if n == 0 and not at_load else ""))
            bad += 0 if killed else 1
    print(f"{len(MUTANTS) - bad}/{len(MUTANTS)} killed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
