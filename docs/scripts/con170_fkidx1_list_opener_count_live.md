# con170_fkidx1_list_opener_count_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:33:28Z |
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

The LIVE regression guard for CON-170. `fkidx1.parse_lists` must refuse a
`db/index.js` whose `static BULK_*_NAMES = [...]` anchor does not occur exactly
once as a declaration. The pre-fix parser counted only full matches, and with
`re.DOTALL` plus a lazy body a COMMENTED-OUT opener that has no closer merges
with the real declaration into one match — so the anchor check stayed silent
while two declarations existed and the edit landed inside the merged span.

Both revisions load cleanly and neither prints anything on import, so the defect
is only visible in the parser's DECISION on a real input. The honest observation
is to run the DEPLOYED patch module as a `python3` process and read whether its
own `parse_lists` refuses that input.

## Prerequisites

- `python3` (3.9+) on `PATH`.
- `--artifact` points at the `fkidx1.py` under test. The module imports its
  sibling `common` package-relative, so `scripts/codegraph` must travel with a
  deployed copy (the row's `mirrors` column) and carry `__init__.py`.

## Usage examples

```bash
bash scripts/custody/guards/con170_fkidx1_list_opener_count_live.sh

bash scripts/custody/guards/con170_fkidx1_list_opener_count_live.sh \
  --artifact /tmp/constitution-custody-live/CON-170/scripts/codegraph/runner_patches/fkidx1.py

bash scripts/custody/record_custody_pairs.sh --item CON-170 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-170 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The sibling package is absent beside the artifact** — exit 2, because the
  module cannot be imported and a PASS would be a bluff.
- **The refusal wording changes** — `L1` matches the stable fragment
  `do not occur exactly once`, and `L3` matches `not found/empty`; a rewording
  beyond those fragments is a FAIL to be updated, never a silent pass.
- **A clean input is refused** — `L2` FAILs and invalidates `L1`: a parser that
  refuses everything cannot attribute a refusal to the opener count.

## Internal behaviour

1. Derives the package root from the artifact's own location and imports it
   package-relative, so the DEPLOYED bytes are what run.
2. Feeds three real `db/index.js` texts: one carrying a commented opener above
   the real declaration, one clean, and one whose declaration genuinely
   disappeared.
3. `L1` — the defect: the commented-opener input is REFUSED as a
   doubly-declared anchor.
4. `L2` — positive control: the clean input is still ACCEPTED, so `L1` is an
   anchor check and not a blanket refusal.
5. `L3` — the missing-declaration refusal is a DISTINCT reason, so `L1` cannot
   be produced by the shape check alone.
6. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line carrying the
   artifact sha256.

## Related scripts

- `scripts/codegraph/runner_patches/fkidx1.py` — the artifact (`parse_lists`,
  `Refuse`); `scripts/codegraph/runner_patches/common.py` — its exceptions.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and the
  CON-170 DATA row.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`ff5f6e16^`, deployed with its
`scripts/codegraph` mirror): the commented-opener input is ACCEPTED, `L1` FAILs,
`L2` and `L3` PASS, guard rc 1. GREEN on the current artifact: all three PASS,
guard rc 0. Recorded as a runtime-class pair in `docs/qa/custody/CON-170/`
(red fp `runtime:ab3e7f45…`, green fp `runtime:1def4290…`).
