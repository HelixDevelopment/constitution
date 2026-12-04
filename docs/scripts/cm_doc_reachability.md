# cm_doc_reachability.sh — CM-DOC-REACHABILITY gate guide

**Revision:** 1
**Last modified:** 2026-12-04T19:40:00Z

## Overview

Enforces §11.4.212: every in-scope document must be reachable from `README.md`, directly or through a
chain of links. A document that no path reaches is an orphan — it exists, it may be correct, and nobody
will find it.

The gate exists because its absence was **measured**: 172 script guides were written in one session and
93 of them landed unreachable, with nothing failing. Reachability had been a voluntary command that ran
only when someone remembered it.

## Prerequisites

`python3` (standard library only) and `scripts/testing/doc_reachability_report.py`. The gate consumes
that tool by reference and never re-implements the link walk — two implementations would disagree, and
neither would be trustworthy.

## Usage examples

```bash
# normal use (default root = this tree, default permitted orphans = 0)
bash scripts/gates/cm_doc_reachability.sh

# a different project
bash scripts/gates/cm_doc_reachability.sh --root /path/to/project

# a project mid-cleanup that declares its current debt
bash scripts/gates/cm_doc_reachability.sh --max-orphans 5
```

Exit codes: `0` PASS · `1` FAIL (orphans exceed the permitted count) · `2` BLIND/UNVERIFIED · `3` USAGE
(root missing, instrument missing, or `python3` absent).

## Edge cases

**A zero is not evidence until the instrument proves it can see.** Two states would otherwise produce a
false green, and both are reported as BLIND (exit 2), never PASS:

- `documents_in_scope == 0` — an empty corpus and a fully-reachable corpus both print `orphans=0`.
- `documents_reached == 0` — the start document could not be read, so reachability was never computed.

An unparseable instrument output is also BLIND. A caller that treats exit 2 as success has rebuilt the
silent green this gate removes.

**A directory link counts.** `README.md` linking `docs/scripts/` resolves to `docs/scripts/README.md`,
so an index document makes everything it lists reachable. That is why adding an index is cheaper than
adding 93 individual links.

## Internal behaviour

1. Runs `doc_reachability_report.py --check --json --root <root>`.
2. Extracts `documents_in_scope`, `documents_reached`, `edges_resolved`, `orphans` from the JSON — never
   by parsing prose.
3. Applies the control needle (both zeros above), then compares `orphans` against `--max-orphans`.
4. On FAIL prints the per-directory breakdown and the first 15 orphan paths, so the remedy is obvious.

## Related scripts

- `scripts/testing/doc_reachability_report.py` — the instrument.
- `scripts/gates/cm_doc_reachability_mutation_test.sh` — paired §1.1 mutation test.
- `scripts/gates/cm_docs_composite_sync.sh` — the sibling documentation gate (§11.4.60).

## Last verified

2026-12-04 — the gate reported `PASS` on this repository (808 documents in scope, 808 reached, 0 orphans,
2526 edges); the paired mutation test reported 7 passed / 0 failed.
