#!/usr/bin/env python3
"""Generate ONE mutant per guard site of the live harness (review round 5, finding F-4/F-5).

PURPOSE   A guard site is a statement that refuses or downgrades: `raise GuardRefused/WindowRefused/SpendRefused/
          StopRequested/TierRefused/ProviderRefused/_Verdict(...)`, `refuse(...)`, `return False, ...`,
          `return None, ...` or `return "FAIL"/"BLIND"/...` (the reviewer's census pattern of round 5, plus the two
          refusal classes that pattern missed). For each site the mutant disables the guard:
            raise / refuse / return None, ...  ->  prefixed with `if False: ` (the refusal never happens)
            return False, ...                  ->  return True, ...   (the check passes)
            return "<VERDICT>"                 ->  return "PASS"      (the downgrade never happens)
          The needle is the site's line plus as many preceding lines as make it occur exactly once.
USAGE     gen_guard_site_mutants.py [--root DIR] [--only FILE:LINE,...] > sites_mutants.json
INPUTS    scripts/testing/live_guard.py, live_agent_harness.py, live_model_matrix.py under --root (default: repo).
OUTPUTS   a JSON list [id, file, needle, replacement, description, ""] for run_live_harness_mutants.py --extra;
          ids are S<file letter><line> (G = guard, H = harness, M = matrix), stable for a given tree.
EXIT      0; 64 usage.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
FILES = {"G": "scripts/testing/live_guard.py", "H": "scripts/testing/live_agent_harness.py",
         "M": "scripts/testing/live_model_matrix.py"}
VERDICTS = "FAIL|BLIND|PROVISIONAL|FAIL_COST_TIER|BLOCKED_QUOTA|BLOCKED_AUTH|CANCELLED"
SITE = re.compile(r"^(\s*)(raise (G\.)?(GuardRefused|WindowRefused|SpendRefused|StopRequested|TierRefused|"
                  r"ProviderRefused|_Verdict)\b|refuse\(|return (False|None), |return \"(" + VERDICTS + r")\")")


def sites(root: pathlib.Path):
    for letter, f in FILES.items():
        lines = (root / f).read_text().split("\n")
        for n, line in enumerate(lines, 1):
            m = SITE.match(line)
            if m:
                yield letter, f, n, lines, m


def mutant(letter, f, n, lines, m):
    ind, stmt = m.group(1), lines[n - 1][len(m.group(1)):]
    if stmt.startswith("return False, "):
        new = ind + "return True, " + stmt[len("return False, "):]
    elif m.group(6):
        new = ind + "return \"PASS\"" + stmt[len(f"return \"{m.group(6)}\""):]
    else:
        new = ind + "if False: " + stmt
    text = "\n".join(lines)
    k = 0
    while True:
        needle = "\n".join(lines[n - 1 - k:n]) + "\n"
        if text.count(needle) == 1 or k >= n - 1:
            break
        k += 1
    repl = "\n".join(lines[n - 1 - k:n - 1] + [new]) + "\n"
    return [f"S{letter}{n}", f, needle, repl, f"guard site {f.rsplit('/', 1)[-1]}:{n} disabled ({stmt.strip()[:70]})", ""]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=str(REPO))
    ap.add_argument("--only", default="", help="comma list of file-basename:line")
    a = ap.parse_args()
    only = {x for x in a.only.split(",") if x}
    out = []
    for letter, f, n, lines, m in sites(pathlib.Path(a.root)):
        if only and f"{f.rsplit('/', 1)[-1]}:{n}" not in only:
            continue
        out.append(mutant(letter, f, n, lines, m))
    json.dump(out, sys.stdout, indent=1)
    print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
