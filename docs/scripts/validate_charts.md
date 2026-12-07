# validate_charts.py — golden-good / golden-bad self-validation for the charts engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:40:00Z |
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

The self-validation that keeps the chart generator honest. It runs the generator twice against
controlled inputs and asserts that the two outcomes differ:

- **golden-GOOD** — against a **real** database, the run must produce non-empty PNGs of the expected
  pixel dimensions.
- **golden-BAD** — against an empty or deliberately corrupt database, the run must **fail (raise)**,
  never quietly emit a chart.

An analyzer that passes its own golden-bad fixture is the bluff it was written to forbid, so the bad
case is part of the assertion, not a smoke test.

## Prerequisites

Python 3; `Pillow` if present (exact pixel-dimension check), otherwise the script parses the PNG IHDR
header itself — so a host without Pillow still validates geometry instead of skipping it. It imports
`generate_charts` and `wi_query` from the engine directory, which it locates relative to itself.

## Usage examples

```bash
python3 scripts/charts-engine/validators/validate_charts.py --db workable_items.db
python3 scripts/charts-engine/validators/validate_charts.py --db wi.db --workdir /tmp/chartcheck
```

Exit `0` when the good case passes and the bad case fails; `1` when either expectation is violated.

## Edge cases

**The corrupt fixture is created by the validator itself.** `golden_bad()` writes a deliberately broken
database in the temporary workdir, so the bad case does not depend on a checked-in artefact that could
drift into being valid.

**A zero-byte or zero-pixel PNG is a failure, not a pass with a smaller number.** The dimension check
asserts the expected geometry, so a renderer that "succeeds" while producing nothing is caught.

**The workdir is temporary and cleaned up.** Charts produced during validation never land in the
documentation tree, which is what keeps a validation run from becoming a publish step.

**The exit code alone is not the report.** The verdict and the per-check evidence go to stdout, so a
failing dimension names the file and the dimensions found versus expected.

## Internal behaviour

`_png_dimensions()` reads either through Pillow or by parsing the IHDR chunk directly — one function,
two backends, one answer. `golden_good()` calls the real generator against the supplied database and
checks each produced file. `golden_bad()` builds the corrupt database and asserts the generator raises.
`main()` creates the temporary workdir, runs both cases, prints the verdicts and returns the combined
status.

## Related scripts

`generate_charts.py` (the generator under validation) · `lib/render.py` (the drawing layer whose output
is measured) · `lib/wi_query.py` (the query layer the corrupt fixture exercises).

## Last verified

2026-10-30.
