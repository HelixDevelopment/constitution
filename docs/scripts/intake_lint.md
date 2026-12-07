# intake_lint.py — read-only content lint for a set of workable items (an intake batch)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`workable-items validate` and `diff` prove the closed sets, the description floor and the DB-to-
Markdown sync. They do **not** read what a description *says*, and they do not compare the `body_md`
header lines against their source columns. The independent reviews of the 2026-11-12 tracker-intake
vehicle found wrong tracker facts that passed both `validate` and `diff`. This lint checks those
classes for a **selected** set of items, deterministically, and never writes.

Selection is explicit: `--origin TEXT` (repeatable) selects every item whose description contains the
text, and `--ids LIST` selects ids. There is no "lint everything" mode — the tool is aimed at a batch
under review.

## Prerequisites

Python 3 standard library, plus the sibling `secret_canon.py` for the credential class. A readable
`workable_items.db`. `--repo-root` is needed for the `PATH-MISSING` and evidence-file checks; the
rendered-document scan needs `--repo-root` or `--rendered DIR`.

## Usage examples

```bash
python3 -I scripts/workable-items/intake_lint.py --db wi.db --origin 'tracker intake' --repo-root .
python3 -I scripts/workable-items/intake_lint.py --db wi.db --ids CON-661,CON-669 --render
python3 -I scripts/workable-items/intake_lint.py --db wi.db --ids CON-661 --embeddings
python3 -I scripts/workable-items/intake_lint.py --db wi.db --ids CON-661 --skip-check SECRET
```

`--embeddings` prints every id embedded in the selected items' text (own / foreign / main / unknown)
as TSV and exits 0. `--no-rendered` skips the published-sink scan and the `RESULT` line says
`rendered=none`. `--no-selfcheck` disables the built-in control needles — **tests only; never in a
gate.**

## Edge cases

**The self-check is the point, not a nicety.** One control needle per surface runs by default, so a
clean result is a result the instrument certified it could see. Running with `--no-selfcheck` in a
gate produces a zero nobody can trust.

**A selected item that appears in no rendered document is `BLIND`, not clean.** With `--rendered`
(or a `--repo-root` that supplies the default), the lint scans `Issues.md`, `Fixed.md`,
`Issues_Summary.md` and `Fixed_Summary.md` for each selected item; missing from all of them is a
blind spot in the sink, reported as such.

**A prefix no item carries is `BLIND`.** The `--prefix` default is the most common prefix in the DB;
an explicit prefix that matches nothing means the id checks could not see, which is reported rather
than passing.

**A skipped check must be stated wherever the result is cited.** `--skip-check` accepts a comma list
of finding codes and rejects an unknown code as a usage error; the obligation to disclose the skip
travels with the result, not with the flag.

**New columns are read without a code change.** The surfaces list is enumerated from the row, so a
column added to `items` is picked up automatically — the alternative silently narrows the lint every
time the schema grows.

## Internal behaviour

Selection resolves to a row set; then each class runs over every text surface of each selected item —
title, description, `body_md` (every line, header lines included), every other column of `items`, the
item's `obsolete_details`/`operator_block_details`/`item_history` rows, and the rendered lines. One
finding per `(code, item, pattern)` names every surface the pattern was found on. The credential class
delegates to `secret_canon.hits()` rather than re-implementing decoding.

## Related scripts

`secret_canon.py` (the shared credential rule set) · `remint_ids.py` (the landing planner that shares
the intake vocabulary) · `docs/guides/intake_lint_guide.md` (user guide and manual).

## Last verified

2026-11-16.
