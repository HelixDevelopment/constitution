# testing / sync_issues_docs.sh

| Field | Value |
| --- | --- |
| Revision | 13 |
| Created | 2026-12-03 |
| Last modified | 2026-12-08T00:00:00Z |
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

`scripts/testing/sync_issues_docs.sh` is the single doc-sync entry point for the
workable-items document set. §11.4.22 / §11.4.60 require one command that brings
the whole set back into sync from the SQLite single source of truth so no human
has to remember stage order — and until 2026-12-03 no such `scripts/` entry point
existed (a `sync_issues_docs.sh` was expected but absent), which is how the
committed summaries drifted 581/12 against a database holding 569/24
open/closed items.

Five stages, in this exact order; any stage failure stops the run:

| Stage | Command | Writes |
| --- | --- | --- |
| 1. badges | `scripts/testing/update_readme_badges.sh` then `--check` | `README.md`'s badge row |
| 2. doc links | `scripts/testing/update_readme_doc_links.sh` | `README.md`'s `Tracked-Items + Status Documents` table |
| 3. trackers | `workable-items sync db-to-md` | `docs/Issues.md`, `docs/Fixed.md` |
| 4. summaries | `scripts/testing/generate_summaries.sh` | `docs/Issues_Summary.md`, `docs/Fixed_Summary.md` |
| 5. formats | `workable-items export --formats` (**gated**) | `.html` / `.pdf` / `.docx` siblings |

The stage numbers moved `0..3` → `1..5` when stage 2 was added (2026-12-08). A
label that keeps saying `/3` while the wrapper runs five stages is the same class
of claim the wrapper exists to prevent, so the labels moved with the code. The one
quoted historical literal deliberately NOT rewritten is the `stage 3/3 formats:
SKIPPED` line in `docs/notes/export-toolchain.md`: that is a captured fault report
of what the tool printed at the time, not a description of current behaviour
(§11.4.6 — captured evidence is not retro-edited).

Stage 1 exists because the badge row is *derived* and nothing forced it to stay
derived. Measured 2026-12-05 (CON-707): every derived badge in `README.md` was
green — including `readiness: ready` — while `scripts/badges/compute_badges.sh`
computed five of them otherwise, because the source digests in
`constitution_index.yaml` and `progressive/catalog.json` had gone stale. Stage 1
refreshes the row from the computer and then **proves the refresh converged**;
under `--check` it verifies without writing. It runs before stage 5 so the
exported README twins carry the same row. A tree without `scripts/badges/`
reports `SKIPPED`, never a silent pass.

Stage 2 is `README.md`'s *second* derived section (§11.4.57). §11.4.57 requires
the generator to be invoked from THIS wrapper; measured 2026-12-08 it was invoked
only from `scripts/release/release_all.sh`, so the table had a writer path outside
the doc-sync wrapper — the "generated artefact committed outside the sync wrapper"
churn class of efficiency audit v77 acceptance condition 3. Both of `README.md`'s
generated sections now have exactly one writer path: this wrapper. Under `--check`
it verifies without writing (exit `1` when stale); outside `--check` a document
with no §11.4.44 header makes the generator exit `3`, which fails the stage as
exit `9` rather than filling a cell with a guess.

Stage 5 never fakes an export. It resolves the one formats-export switch
(`scripts/formats_export_lib.sh`) and probes for `pandoc` / `weasyprint`; when
the switch is OFF or a tool is missing it prints an explicit honest line, leaves
the Markdown as canonical, and the run still exits `0` (§11.4.6).

## Prerequisites

- `bash`, `python3`, the `workable-items` engine binary (resolution order as in
  `generate_summaries.sh`: `$WORKABLE_ITEMS_BIN` →
  `scripts/workable-items/bin/workable-items` → `PATH`).
- `docs/workable_items.db`.
- Stage 5 only: the formats switch ON **and** `pandoc` (and `weasyprint` for
  PDF) on `PATH`.

## Usage examples

```bash
# full sync: trackers -> summaries -> gated formats
scripts/testing/sync_issues_docs.sh

# staleness gate (implies --skip-trackers; writes nothing, but DOES verify
# the HTML/PDF siblings read-only: exit 1 when stale, exit 7 when unverifiable)
scripts/testing/sync_issues_docs.sh --check

# regenerate the summaries only, leaving docs/Issues.md and docs/Fixed.md alone
scripts/testing/sync_issues_docs.sh --skip-trackers --skip-formats

# one-run switch override for the formats stage
DOCS_EXPORT=1 scripts/testing/sync_issues_docs.sh
```

Exit codes: `0` success (including an honest formats skip) · `1` stale
(`--check` only: a summary OR an HTML/PDF sibling) · `2` usage / missing binary ·
`3` stage 1 failed · `4` stage 2 failed · `5` missing input · `6` stage 3 failed ·
`7` formats UNVERIFIED (`--check` only: the switch is OFF or the exporter's
 toolchain is absent, so the `.html`/`.pdf` legs were NOT verified — deliberately
not `0`, because a run that could not verify must not inherit the compliance the
skipped stage implied) · `8` badge stage failed (stage 1 could not bring
`README.md`'s badge row into agreement with `compute_badges.sh`, or `--check`
found it stale) · `9` doc-link stage failed (stage 2: the table is stale, could not
be verified, or a document carries no §11.4.44 header to read a row from).

## Edge cases

- **`--check` mutates nothing but verifies everything it can.** It forces
  `--skip-trackers` (no tracker rewrite) and passes `--check` to the exporter,
  which compares mtimes and writes nothing. It exits `1` when a sibling is
  missing or older than its `.md`, and `7` when the format legs cannot be
  verified at all (switch OFF, toolchain absent). Earlier revisions exited `0`
  unconditionally here — a green `--check` that had checked no format artefact
  was the silent-green defect this stage now refuses.
- **Trackers mid-write elsewhere.** `--skip-trackers` protects `Issues.md` /
  `docs/Fixed.md` when another owner is writing them; the summaries are still
  regenerated from the database, which is the source of truth either way.
- **Formats switch OFF.** Operator order 2026-10-26 sets
  `config/formats_export.conf` to `formats_export=false`. A normal run reports
  `stage 5/5 formats: SKIPPED (UNVERIFIED)` naming the source and exits `0` (the
  `.md` files are complete and nothing is faked); `--check` exits `7` instead,
  because a check must not report compliance it could not verify. This repository
  opts in through `docs/context/doc_export.policy` (`enabled=1`), so the exports
  are produced here.
- **Switch ON but tools absent.** Reports `SKIPPED (UNVERIFIED)` naming the
  missing tools (exporter exit `4`); nothing is written. `--check` exits `7`.
- **Stage 5 never lies about what it did.** It prints `EXPORTED` (with the
  exporter's own count line) when it wrote siblings, `CHECK PASS` for a
  read-only verification, and `SKIPPED` with a reason ONLY when it produced and
  checked nothing.
- **Engine absent.** Exit `2` with the resolution instructions; nothing is
  written.
- **Database absent.** Exit `5`; the Markdown is never parsed to compensate.

## Internal behaviour

1. Parse flags; validate DB + docs dir; resolve the engine.
2. Stage 3 (unless skipped): `sync db-to-md --db <db> --out-dir <docs>`; non-zero
   is a hard stop (`3`).
3. Stage 4: `generate_summaries.sh --write` (or `--check`), forwarding `--db`,
   `--docs-dir`, `--quiet`; staleness exits `1`, other failures `4`.
4. Stage 5 (unless skipped): delegate to `scripts/testing/export_docs_formats.sh`,
   which owns the switch, the class set and the pandoc/weasyprint legs for ALL
   eight §11.4.60 classes (the engine's `export --formats` covers only the four
   tracker docs). Its exit code is mapped explicitly: `0` → `EXPORTED`/
   `CHECK PASS`; `1` → exit `1` (stale siblings); `3` (switch OFF) and `4`
   (toolchain absent) → `SKIPPED (UNVERIFIED)`, and under `--check` exit `7`;
   other → stage failure (`6`).

The switch is read from exactly one place — this script does not re-implement
the precedence (env `DOCS_EXPORT` > `docs/context/doc_export.policy` >
`config/formats_export.conf` > false); `export_docs_formats.sh` asks
`scripts/formats_export_lib.sh`.

## Related scripts

- `scripts/testing/generate_summaries.sh` — stage 2 (the summaries).
- `scripts/testing/generate_summaries.py` — §11.4.44 header reconciler.
- `scripts/formats_export_lib.sh` — the single formats-switch reader.
- `scripts/testing/export_docs_formats.sh` — stage 3's exporter (all eight
  §11.4.60 classes) + its guide `docs/scripts/export_docs_formats.md`.
- `scripts/gates/cm_docs_composite_sync.sh` — the §11.4.60 parity gate (+ paired
  mutation test) and `docs/scripts/cm_docs_composite_sync.md`.
- `docs/notes/export-toolchain.md` — measured toolchain, before/after evidence.
- `scripts/workable-items/cmd/workable-items/export.go` — `export` /
  `sync db-to-md` implementations.
- `docs/scripts/generate_summaries.md` — the stage-2 companion guide.

## Last verified

2026-12-04 — stage 3 re-pointed at `export_docs_formats.sh`: a full run reports
`stage 5/5 formats: EXPORTED` with the exporter's count, `--check` reports
`CHECK PASS` on a fresh tree (exit `0`), exits `1` with a backdated sibling, and
exits `7` with `DOCS_EXPORT=0` (UNVERIFIED). All eight class instances have
`.html` + `.pdf` siblings that validate clean.

2026-12-03 — `--check` on the real tree: exit `0` after regeneration, exit `1`
before it. `--skip-trackers --skip-formats` regenerated both summaries and stage
3 printed `EXPORT STEP SKIPPED -- formats switch is OFF (source:
constitution-default)` with exit `0`. The full pipeline (stage 1 rewriting
`docs/Issues.md` + `docs/Fixed.md`) was deliberately NOT executed in this
session because those two files are outside the task's write scope.
