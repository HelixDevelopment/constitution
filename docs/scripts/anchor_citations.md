# anchor_citations.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`anchor_citations.py` collects, **per work item**, the constitution section-anchor ids (`11.4.NNN`-shaped
tokens) that the item's own artefacts actually cite — commit messages, its diary, review-verdict records and
closure evidence — and emits `{item_id, anchor_id, source, evidence}` rows.

Its output is the numerator of a distribution compared against the **live** anchor-opener count read from
`--anchor-index` at run time. The whole point is that neither side is a literal: a hardcoded anchor count
would silently make "this item cites 12 of 297 anchors" wrong the moment an anchor lands, and a hardcoded
anchor list would miss every anchor added after the tool was written (C-004; plan T-A07).

Plan task T-A07; FR-013, SC-005.

## Prerequisites

- `python3`.
- A **consuming project's** working tree at `--repo` — always supplied, never guessed.
- `--anchor-index` pointing at `constitution_index.yaml`, and (usually) the `Constitution.md` it was
  generated from.
- Optionally `--review-records` for the review source.

## Usage examples

```bash
python3 scripts/fastcycle/context/anchor_citations.py \
  --item-id ATM-277 --repo /path/to/consuming/project \
  --anchor-index constitution_index.yaml --out citations.json
```

```bash
# only two sources, bounded in time, with a determinism check
python3 scripts/fastcycle/context/anchor_citations.py --item-id atm-277 \
  --repo . --anchor-index constitution_index.yaml \
  --sources commit,closure --as-of 2026-12-04 \
  --out citations.json --determinism-check
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Citations collected and written. |
| `1` | `--determinism-check` mismatch — a unified diff on stderr, **nothing written**. |
| `2` | Usage error: missing/short `--item-id`, whitespace in the id, unreadable inputs, bad `--sources`. |
| `3` | The live-anchor cross-check self-test failed; see below. |
| `4` | `BLIND` — the anchor index resolves to **no id at all** (control needle), recorded in `index_check`. |

Exit `4` is the one that protects the denominator: if the index cannot yield even one known anchor id, then
"this item cites 0 of N anchors" would be a statement about a broken index rather than about the item, so
the run refuses to produce a distribution at all.

## Internal behaviour

- **`--item-id` is normalised once, to upper case**, and every source then matches case-insensitively:
  `atm-277` and `ATM-277` read the same commits, diary directory, `Fixed.md` sections, DB rows and review
  records. The emitted `item_id` is the normalised form — so two invocations differing only in case produce
  the same document, which is what makes the determinism check meaningful.
- **`--repo` is never inferred.** This constitution submodule's git history is a *different* repository from
  the consuming project's tracked-item history (§11.4.6 / §11.4.28), so a wrong `--repo` would gather
  plausible-looking citations from the wrong project. A `--repo` naming a subdirectory is normalised to the
  work-tree top (`git rev-parse --show-toplevel`), and the argument as given is preserved in
  `run_meta.repo_arg` so the discrepancy is auditable.
- **The index is cross-checked against the `Constitution.md` it claims to come from.** When `--constitution`
  is omitted it is taken from the index's own `generated_from.source`, resolved against the work-tree top.
  A stale index — one whose anchors no longer match the file — is caught here rather than turning into a
  silently wrong denominator.
- An id in the index but with **no anchor opener matching** is a `UNCONFIRMED`-class condition the tool
  reports, not a silent skip.

## Edge cases

- **An id containing whitespace** is a usage error (`2`): an empty or whitespace-y id would match every
  commit in the repository.
- **An item with no artefacts at all** yields zero rows and exit `0` — that is a real answer, distinct from
  exit `4`.
- **`--sources` naming an unknown source** is a usage error, so a typo cannot silently narrow the scan.
- **`--as-of` omitted** means the whole history is scanned; it is not a freshness guard.
- **`--determinism-check` with a differing body** exits `1` and writes nothing — the diff on stderr is the
  only artifact, deliberately, so no half-trusted document survives.

## Related scripts

- `governance_subset.py` — the other consumer of `constitution_index.yaml`; also treats an unresolvable
  index as `BLIND`.
- `dispatch_prefix.py`, `tier_route.py` — the remaining context-layer tools that are `--as-of`-aware.
- `lib/fc_common.py` — `body_hash` / `run_meta` exclusion and the canonical emit path.
