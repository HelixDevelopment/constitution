# testing / generate_summaries.sh

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T14:04:06Z |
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

`scripts/testing/generate_summaries.sh` regenerates the two short-form summary
documents — `docs/Issues_Summary.md` (open items) and `docs/Fixed_Summary.md`
(closed items) — from the workable-items SQLite single source of truth, and
adds the §11.4.44 `**Revision:**` / `**Last modified:**` header that the
renderer does not emit for them.

§11.4.12 / §11.4.53 / §11.4.60 require these summaries to be **regenerated**
from the database whenever the trackers change, never hand-maintained. Before
this script there was no `scripts/` entry point for that pipeline at all
(`scripts/testing/` did not exist), which is exactly how the committed files
drifted: on 2026-12-03 the database held **569 open / 24 closed** items while the
committed summaries claimed **581 / 12**.

It deliberately contains **no renderer**. The one canonical renderer is the
engine (`scripts/workable-items/cmd/workable-items/export.go`, invoked as
`workable-items export`). A second renderer here would be a byte-identical fork
that silently drifts (§11.4.251), so this script DRIVES the engine and adds only
what the engine does not do:

| Stage | Owner | Note |
| --- | --- | --- |
| render the summary bodies from the DB | `workable-items export` (engine) | the single renderer; the column contract lives there |
| keep the committed trackers untouched | this script | the engine writes all four docs into a temp dir; only the two summaries are copied out |
| §11.4.44 revision header | `scripts/testing/generate_summaries.py` | the engine reconciles headers only for `Issues.md` / `Fixed.md` |
| staleness verdict (`--check`) | this script + the helper | renders to temp and compares; writes nothing |

## Prerequisites

- `bash`, `python3`, `sqlite3` (used through the engine).
- The **engine binary**, resolved in this order:
  1. `$WORKABLE_ITEMS_BIN`
  2. `<root>/scripts/workable-items/bin/workable-items`
  3. `workable-items` on `PATH`
  If none is executable the script exits `2` and says so — it never invents output.
- `TMPDIR` must be **absolute and at least three path components deep**
  (e.g. `/mnt/DATA7TB/helix-work/tmp`). A shallow or relative `TMPDIR` is
  refused (§11.4.287).
- `docs/workable_items.db` present (or `--db <path>`).

## Usage examples

```bash
# regenerate both summaries in place (default mode)
scripts/testing/generate_summaries.sh

# staleness gate: write nothing, exit 1 when either summary is stale
scripts/testing/generate_summaries.sh --check

# explicit paths (used by the test harness against a fixture DB)
scripts/testing/generate_summaries.sh --write \
    --db /tmp/fixture/items.db --docs-dir /tmp/fixture/docs

# quiet in CI, exit status only
scripts/testing/generate_summaries.sh --check --quiet
```

Exit codes: `0` success / up to date · `1` stale (`--check` only) · `2` usage or
missing binary · `3` engine export failed · `4` header reconciliation failed ·
`5` missing input.

## Edge cases

- **Unchanged database.** A second run on an unchanged database is
  **byte-identical**: the helper compares the rendered body with the committed
  body and, when they match, preserves the committed `Revision` and
  `Last modified` verbatim. This is what makes `--check` meaningful, `--write`
  idempotent, and a regeneration in a commit diff empty of noise.
- **Real change.** The `Revision` bumps by exactly one (`max(committed,0)+1`) and
  `Last modified` is re-stamped. A bump is earned by a content change, never
  invented — the same rule `export_revision.go` applies to the trackers.
- **Target file absent.** Treated as stale by `--check` (exit `1`); `--write`
  creates it at `Revision 1`. An absent file is never read as "up to date".
- **No revision header yet.** A file generated before this script existed (the
  2026-12-03 state) has no header; it is read as `Revision 0` and the first
  write emits `Revision 1`.
- **Committed trackers are never touched.** The engine writes `Issues.md` and
  `Fixed.md` into the temp dir only. `docs/Issues.md` and `docs/Fixed.md` are the
  business of `sync db-to-md` (stage 1 of `sync_issues_docs.sh`).
- **Column contract is inherited, not re-declared.** If the engine's columns
  change, so do the summaries — there is no second copy to fall out of sync. The
  test pins the expected header lines so an accidental engine layout change is
  caught.
- **§11.4.55 `Reopens` column is absent, honestly.** Neither summary carries it.
  The database has **no `reopens_count` column** and `item_history` contains
  **no `Reopened` event type** on this host (measured 2026-12-03: only
  `Opened`/`Updated`/`Completed`/`Fixed`/`Obsolete`), so the column could not be
  populated truthfully today. Adding it is a renderer change in `export.go`,
  outside this script's scope; that gap is recorded rather than faked.
- **§11.4.54 leftmost `ATM ID` on Fixed_Summary.** The closed archive keeps the
  engine's `| # | Level | Status | Type | Fixed-In Tag(s) | One-line description
  | …` layout with the ATM id carried inside the description cell. That layout is
  documented in `renderFixedItemRows` as the one the `CM-FIXED-COLUMN-ALIGNMENT`
  gate expects; restructuring it here would break the gate and fork the contract.

## Internal behaviour

1. Resolve `ROOT_DIR` from the script location; parse flags; validate the DB and
   docs directory; resolve the engine binary; require `python3`.
2. `mktemp -d` a guarded directory under `TMPDIR`, with a `trap` that removes it
   via `scripts/lib/safe_rm.sh` when available (§11.4.287), else a guarded `rm -rf`.
3. Run `<engine> export --db <db> --out-dir <temp> --no-formats`. `--no-formats`
   is correct here: HTML/PDF belongs to the gated stage 3 of
   `sync_issues_docs.sh`, not to summary generation.
4. For each of `Issues_Summary.md` and `Fixed_Summary.md`: pass the temp render
   and the committed target to `generate_summaries.py` with `--write` or
   `--check`.
5. Aggregate: any `--check` staleness makes the whole run exit `1`.

Determinism comes from three properties: the engine's rows are sorted (`ATM ID`
for the open summary; the engine's own key for the closed archive), the counts
table is sorted by Type then Status, and the helper's header rule is a pure
function of `(committed body, rendered body)`. `SOURCE_DATE_EPOCH` overrides
"now" for fully reproducible runs.

## Related scripts

- `scripts/testing/generate_summaries.py` — the §11.4.44 header reconciler +
  write/compare helper.
- `scripts/testing/sync_issues_docs.sh` — the three-stage doc-sync entry point
  that calls this script.
- `scripts/testing/tests/test_generate_summaries.sh` — the behavioural test
  (13 assertions, including the paired mutation).
- `scripts/workable-items/cmd/workable-items/export.go` — the canonical renderer.
- `scripts/workable-items/cmd/workable-items/export_revision.go` — the
  tracker-side twin of the revision rule.
- `scripts/formats_export_lib.sh` — the one formats-export switch reader.

## Last verified

2026-12-03 — `scripts/testing/tests/test_generate_summaries.sh`: **13 passed,
0 failed**. Real-repository run: `docs/Issues_Summary.md` 581 → **569** open
items, `docs/Fixed_Summary.md` 12 → **24** closed items; `--check` exited `1`
before the regeneration and `0` after; two consecutive `--write` runs produced
identical sha256 (`e417dfb1…`). Section headings and both table header lines
were byte-identical to `HEAD` before and after.
