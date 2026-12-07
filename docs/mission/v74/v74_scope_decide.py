#!/usr/bin/env python3
"""Compute the v74 release scope from docs/workable_items.db. READ-ONLY.

Purpose
    Derive the v74 release scope (and its per-class deferrals) from the
    workable-items single source of truth, so the scope is a re-runnable
    computation and not an opinion. Emits the companion TSV next to this
    script and prints the class counts quoted by SCOPE_DECISION.md.

Usage
    python3 docs/mission/v74/v74_scope_decide.py
    python3 docs/mission/v74/v74_scope_decide.py --tsv /tmp/x.tsv

Inputs
    docs/workable_items.db (opened read-only: mode=ro, no write path).
    Nothing else. No network, no host state.

Outputs
    docs/mission/v74/v74_scope.tsv (or --tsv PATH): one row per open item,
    columns atm_id, type, status, severity, reopens, rule, faithful, bar,
    tag_bar, defer_class, defer_reason, title.
    stdout: the class counts quoted by SCOPE_DECISION.md.

Side-effects
    Writes only the TSV path given. Never updates an item, never touches
    Issues.md / Fixed.md, never runs the workable-items engine.

Dependencies
    python3 >= 3.8, stdlib only.

Cross-references
    Constitution.md §11.4.44 (revision header), §11.4.189 (most-fragile),
    §11.4.54 (ticket ids), §11.4.214 (reopen-count is an undercount),
    §11.4.235(D) (finding-layer classification), §11.4.261 (closed-or-tracked),
    §11.4.262 (machine-created evidence), §11.4.273 (decision-bearing census),
    §11.4.276(G) (minor-class findings do not gate a build),
    §11.4.290(G) (provisional-eligible release classes).
    docs/mission/v74/SCOPE_DECISION.md (the decision that cites these counts).
"""

import argparse
import re
import sqlite3
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
DB = REPO / "docs" / "workable_items.db"
DEFAULT_TSV = Path(__file__).resolve().parent / "v74_scope.tsv"

# --- Rule patterns -------------------------------------------------------
# R2 subject: a gate / test / build / release / install / setup surface.
# Boundaries treat `_` as a separator: `run_scan.sh` and `test_all.sh` must
# match, because `\b` would refuse at the underscore and drop the item.
SUBJ = re.compile(
    r"(?<![A-Za-z])(gates?|tests?|suites?|builds?|releases?|installs?|setup|bootstraps?|"
    r"runners?|hooks?|wrappers?|preflights?|prechecks?|verif(?:y|iers?|ication)|"
    r"guards?|full-suite|retests?|census|scans?|scanners?|classifiers?|oracles?|"
    r"ratchets?|baselines?|checks?|unit|integration)(?![A-Za-z])",
    re.IGNORECASE,
)
# R2 predicate: the surface is FAILING / missing / silently wrong.
PRED = re.compile(
    r"(fail|broken|crash|refus|silent|hang|missing|skips?|skipped|does not|doesn't|"
    r"never|no longer|loses|lost|drops|dropped|wrong|false|survive|surviving|unpinned|"
    r"unregistered|ignored|forged|exit 0|exit 2|rc=0|leak|stale|drift|not PASS|\bRED\b|"
    r"false PASS|has no|have no|without a|without an|no digest|no pin|no trap|"
    r"no timeout|no assertion|unbuilt|not wired|is absent|are absent)",
    re.IGNORECASE,
)
# Instrumentation / process-doc debt markers (§11.4.235(D) non-source-defect).
DEBT = re.compile(
    r"(\bFU-\d|\bmutants?\b|\bnit\b|process-doc|wording|typo|cross-reference|"
    r"inaccurate guide|under-claim|over-claim|reword)",
    re.IGNORECASE,
)

SEV_HI = {"high", "critical"}
SEV_DEFECT = {"medium", "high", "critical", "null"}

# Items whose own title records a DEFERRAL to a later release. The record
# decides (§11.4.6); this script does not re-take the decision.
RECORDED_RESCOPE = re.compile(r"re-?scoped[^.]*\((v7[5-9]|v8\d)\)", re.IGNORECASE)

# Medium-severity items whose title asserts main's own gate suite, or the
# §11.4.40 retest, is RED / unproducible. Named individually in
# SCOPE_DECISION.md and re-verified there by quoted title.
TAG_FALSIFYING_MEDIUM = {
    "CON-517",  # tag_and_release.sh --dry-run skips every auth check
    "CON-642",  # no §11.4.40 retest evidence for the current tree
    "CON-654",  # cm_oracle_strategy_named_and_independent.sh permanently RED
}


def load():
    con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
    con.row_factory = sqlite3.Row
    reopens = {
        r["atm_id"]: r["c"]
        for r in con.execute(
            "SELECT atm_id, COUNT(*) c FROM item_history "
            "WHERE event_type='Reopened' GROUP BY 1"
        )
    }
    rows = []
    for r in con.execute(
        "SELECT atm_id, type, status, severity, title "
        "FROM items WHERE current_location='Issues'"
    ):
        d = dict(r)
        d["sev"] = (d["severity"] or "").strip().lower() or "null"
        d["reopens"] = reopens.get(d["atm_id"], 0)
        rows.append(d)
    con.close()
    return rows, reopens


def classify(r):
    t = r["title"]
    r2_title = bool(SUBJ.search(t) and PRED.search(t))
    debt = bool(DEBT.search(t))
    # R1 - unfixed defect with a user-visible or gate-blocking effect.
    r1 = r["type"] == "Bug" and (r["sev"] in SEV_DEFECT or r2_title)
    # R5 - recorded high impact, any non-Bug type the operator typed as work.
    r5 = r["type"] == "Task" and r["sev"] in SEV_HI
    # R3 - a fix that already failed to hold.
    r3 = r["status"] == "Reopened" or r["reopens"] > 1
    # R2 residual - names a failing gate/test/build/release/install/setup
    # surface, is not instrumentation debt, and is not already in R1/R5.
    r2x = r2_title and not debt and not r1 and not r5

    bar = r1 or r3 or r5
    faithful = bar or r2x

    tag = (
        (
            r["sev"] in SEV_HI
            and r["type"] != "Feature"
            and not RECORDED_RESCOPE.search(t)
        )
        or r3
        or r["atm_id"] in TAG_FALSIFYING_MEDIUM
    )

    rules = [n for n, v in (("R1", r1), ("R2", r2x), ("R3", r3)) if v]
    if r["sev"] in SEV_HI and r["type"] == "Task":
        rules.insert(1, "R4")

    if tag:
        cls, why = "V74-TAG-BAR", "in the v74 tag bar (see SCOPE_DECISION.md rules)"
    elif RECORDED_RESCOPE.search(t):
        cls, why = (
            "DEFER-RECORDED-RESCOPE",
            "own title records a re-scope to a later release; the record decides (§11.4.6)",
        )
    elif r["type"] == "Feature":
        cls, why = (
            "DEFER-V75-NEW-CAPABILITY",
            "Type=Feature is new capability (§11.4.16), not a defect; a release gate does not owe it",
        )
    elif bar:
        cls, why = (
            "DEFER-V75-BACKLOG",
            "in the v74 committed backlog (N_BAR) and scheduled into v75's first waves; below the tag bar because it is a medium or low severity item that does not assert main's own gate suite, the §11.4.40 retest, or the release machinery is RED or unproducible",
        )
    elif faithful:
        cls, why = (
            "DEFER-V75-SURFACE-NIT",
            "names a failing gate/test/build/release/install/setup surface but is an instrumentation or process-doc nit, minor-class per §11.4.276(G)",
        )
    elif debt:
        cls, why = (
            "DEFER-V75-INSTRUMENTATION",
            "test-instrumentation / process-doc class (§11.4.235(D)); §11.4.276(G) does not gate on it",
        )
    elif r["type"] == "Bug":
        cls, why = (
            "DEFER-V75-LOW-DEFECT",
            "Bug at low severity naming no failing gate/test/build/release/install/setup surface",
        )
    else:
        cls, why = (
            "DEFER-V75-TASK",
            "Task at low or medium severity naming no failing surface",
        )
    return rules, faithful, bar, tag, cls, why


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--tsv", default=str(DEFAULT_TSV))
    args = ap.parse_args()

    rows, reopens = load()
    out = []
    for r in rows:
        rules, faithful, bar, tag, cls, why = classify(r)
        out.append(
            (
                r["atm_id"],
                r["type"],
                r["status"],
                r["sev"],
                r["reopens"],
                "+".join(rules) or "-",
                int(faithful),
                int(bar),
                int(tag),
                cls,
                why,
                r["title"].replace("\t", " "),
            )
        )

    with open(args.tsv, "w", encoding="utf-8") as f:
        f.write(
            "atm_id\ttype\tstatus\tseverity\treopens\trule\tfaithful\tbar\ttag_bar"
            "\tdefer_class\tdefer_reason\ttitle\n"
        )
        f.writelines("\t".join(str(x) for x in row) + "\n" for row in out)

    total = len(out)
    n_tag = sum(1 for x in out if x[8])
    n_bar = sum(1 for x in out if x[7])
    n_faith = sum(1 for x in out if x[6])

    def rule_count(name):
        return sum(1 for x in out if name in x[5].split("+"))

    print(f"db: {DB}")
    print(f"open items: {total}")
    print(
        f"reopen events: {reopens}  (items with reopens>1: "
        f"{sum(1 for r in rows if r['reopens'] > 1)})"
    )
    print()
    print(f"R1 defect (Bug, user-visible|gate-blocking)      : {rule_count('R1')}")
    print(f"R2 gate/test/build/release/install/setup failing : {rule_count('R2')}")
    print(f"R3 Reopened                                      : {rule_count('R3')}")
    print(f"R4 recorded high impact (Task high|critical)      : {rule_count('R4')}")
    print()
    print(f"N_FLOOR(FAITHFUL R1..R4 union)                   : {n_faith}")
    print(f"N_BAR(R1+R3+R4)                                  : {n_bar}")
    print(f"N_TAG(v74 tag bar)                               : {n_tag}")
    print()
    print("--- deferral classes (all 536) ---")
    for k, v in Counter(x[9] for x in out).most_common():
        print(f"{k:34s} {v}")
    print()
    print(f"tsv written: {args.tsv}")
    print()
    print("--- tag-bar ids ---")
    print(" ".join(sorted(x[0] for x in out if x[8])))


if __name__ == "__main__":
    sys.exit(main())
