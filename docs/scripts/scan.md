# catalog-engine/lib/scan.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Walks the **injected** test roots, dispatches each file to its per-type parser, annotates dates and version via
`lib/gitmeta.py`, and derives cluster/component via the **injected** taxonomy. It is the pipeline stage that turns a
list of root specs into fully-derived catalog records.

It is a **library**, not a CLI: it exposes `scan_roots(...)` and has no entry point of its own.

§11.4.28 is the load-bearing constraint: roots and taxonomy are **injected**, never hardcoded, so the same engine
serves any project.

## Prerequisites
- `python3` (stdlib only).
- Sibling modules `lib/parse_shell.py`, `lib/derive.py`, `lib/gitmeta.py`, plus the other per-type parsers
  (`parse_gate`, `parse_mutation`, `parse_helixqa`) for the type tags it dispatches.
- A repository path for date derivation, and a fully-loaded `Taxonomy` and `DateIndex`.

## Usage examples
```python
from lib.scan import scan_roots

roots = [
    {"root": "scripts/tests",   "type": "shell-test",      "glob": "*.sh"},
    {"root": "tests",           "type": "meta-test-mutation", "glob": "*.sh"},
]
records = scan_roots(roots, repo=".", taxonomy=tx, date_index=idx)
```

## Exit codes
None — it returns a list of records. Failures surface as honest `UNCONFIRMED` fields on the affected records
(for example a date that could not be derived), not as exceptions that would abort the whole catalog.

## Edge cases
- **Side effects are limited to a read-only filesystem walk.** No writes, so it is safe to run against a tree under
  independent review.
- **A root that does not exist yields no records, not an error.** That is the honest behaviour, but it also means a
  typo in a roots spec silently produces an empty section of the catalog. Check the emitted record count against the
  expected root inventory — an empty catalog and a clean catalog look identical (§11.4.201(6)).
- **Dispatch is by `type` tag, so an unknown type is not parsed rather than mis-parsed.** A new test type must be added
  to the roots spec **and** given a parser; a type the dispatcher does not know contributes nothing, silently.
- **Dates come from one shared `DateIndex`, not one `git log` per file.** That is the iteration-speedup decision: build
  the index once, then every record's lookup is in-memory.
- **Cluster/component come from the taxonomy, and an unmatched record becomes `uncategorised`** rather than being
  guessed into a bucket.
- **It derives; it does not decide.** Whether the resulting inventory is *complete* is a coverage question, not
  something this stage can answer.

## Internal behaviour
1. For each root spec, glob the declared files.
2. Map each file to its per-type parser by the spec's `type` tag and call it with `(path, type_root)`.
3. Attach `created`/`updated` from the shared `DateIndex`.
4. Attach `cluster`/`component` from the injected `Taxonomy`.
5. Return the accumulated record list.

## Related scripts
- `scripts/catalog-engine/generate_catalog.py` — the entry point that builds the roots spec, taxonomy and date index
  and calls this.
- `scripts/catalog-engine/lib/parse_shell.py`, `parse_gate.py`, `parse_mutation.py`, `parse_helixqa.py` — the
  dispatched parsers.
- `scripts/catalog-engine/lib/derive.py`, `lib/gitmeta.py` — the annotation stages.
- `Constitution.md` §11.4.28, §11.4.82, §11.4.201(6).

## Last verified
2026-12-05T09:00:00Z — not executed directly in this pass (it requires a project roots spec and taxonomy);
**UNCONFIRMED** for a direct `scan_roots` call. Its consumers' guarantees were verified live in the same pass:
`validators/validate_catalog.py` → `VERDICT: GREEN`, and both catalog-engine test suites → `0 failed`.
