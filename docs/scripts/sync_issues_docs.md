# testing / sync_issues_docs.sh

**Revision:** 4
**Last modified:** 2026-12-04T12:05:47Z

## Overview

`scripts/testing/sync_issues_docs.sh` is the single doc-sync entry point for the
workable-items document set. §11.4.22 / §11.4.60 require one command that brings
the whole set back into sync from the SQLite single source of truth so no human
has to remember stage order — and until 2026-12-03 no such `scripts/` entry point
existed (a `sync_issues_docs.sh` was expected but absent), which is how the
committed summaries drifted 581/12 against a database holding 569/24
open/closed items.

Three stages, in this exact order; any stage failure stops the run:

| Stage | Command | Writes |
|---|---|---|
| 1. trackers | `workable-items sync db-to-md` | `docs/Issues.md`, `docs/Fixed.md` |
| 2. summaries | `scripts/testing/generate_summaries.sh` | `docs/Issues_Summary.md`, `docs/Fixed_Summary.md` |
| 3. formats | `workable-items export --formats` (**gated**) | `.html` / `.pdf` / `.docx` siblings |

Stage 3 never fakes an export. It resolves the one formats-export switch
(`scripts/formats_export_lib.sh`) and probes for `pandoc` / `weasyprint`; when
the switch is OFF or a tool is missing it prints an explicit honest line, leaves
the Markdown as canonical, and the run still exits `0` (§11.4.6).

## Prerequisites

- `bash`, `python3`, the `workable-items` engine binary (resolution order as in
  `generate_summaries.sh`: `$WORKABLE_ITEMS_BIN` →
  `scripts/workable-items/bin/workable-items` → `PATH`).
- `docs/workable_items.db`.
- Stage 3 only: the formats switch ON **and** `pandoc` (and `weasyprint` for
  PDF) on `PATH`.

## Usage examples

```bash
# full sync: trackers -> summaries -> gated formats
scripts/testing/sync_issues_docs.sh

# staleness gate (implies --skip-trackers --skip-formats; writes nothing)
scripts/testing/sync_issues_docs.sh --check

# regenerate the summaries only, leaving docs/Issues.md and docs/Fixed.md alone
scripts/testing/sync_issues_docs.sh --skip-trackers --skip-formats

# let the engine produce siblings for this run only
DOCS_EXPORT=1 scripts/testing/sync_issues_docs.sh
```

Exit codes: `0` success (including an honest formats skip) · `1` stale
(`--check` only) · `2` usage / missing binary · `3` stage 1 failed · `4` stage 2
failed · `5` missing input · `6` stage 3 failed.

## Edge cases

- **`--check` mutates nothing.** It forces `--skip-trackers` and
  `--skip-formats`, so a check can never rewrite a tracker or spawn an export.
- **Trackers mid-write elsewhere.** `--skip-trackers` protects `Issues.md` /
  `docs/Fixed.md` when another owner is writing them; the summaries are still
  regenerated from the database, which is the source of truth either way.
- **Formats switch OFF (the shipped default).** Operator order 2026-10-26 sets
  `config/formats_export.conf` to `formats_export=false`. Stage 3 then reports
  `EXPORT STEP SKIPPED -- formats switch is OFF (source: constitution-default)`
  and exits `0`. No `.html`/`.pdf` is produced and none is faked; no sibling
  parity gate demands one while the switch is off.
- **Switch ON but tools absent.** Reports `EXPORT STEP ABSENT` naming the missing
  tools and exits `0`; the engine itself also refuses to write a placeholder.
- **Engine absent.** Exit `2` with the resolution instructions; nothing is
  written.
- **Database absent.** Exit `5`; the Markdown is never parsed to compensate.

## Internal behaviour

1. Parse flags; validate DB + docs dir; resolve the engine.
2. Stage 1 (unless skipped): `sync db-to-md --db <db> --out-dir <docs>`; non-zero
   is a hard stop (`3`).
3. Stage 2: `generate_summaries.sh --write` (or `--check`), forwarding `--db`,
   `--docs-dir`, `--quiet`; staleness exits `1`, other failures `4`.
4. Stage 3 (unless skipped): source `scripts/formats_export_lib.sh` and call
   `formats_export_resolve`, which prints `<0|1> <source>`; anything that is not
   exactly `1 <source>` is treated as OFF (fail-closed). Then `command -v` probe
   `pandoc` and `weasyprint`. Only when both the switch is ON and the tools are
   present does it run `export --formats` (`6` on failure).

The switch is read from exactly one place — this script does not re-implement
the precedence (env `DOCS_EXPORT` > `docs/context/doc_export.policy` >
`config/formats_export.conf` > false).

## Related scripts

- `scripts/testing/generate_summaries.sh` — stage 2 (the summaries).
- `scripts/testing/generate_summaries.py` — §11.4.44 header reconciler.
- `scripts/formats_export_lib.sh` — the single formats-switch reader.
- `scripts/workable-items/cmd/workable-items/export.go` — `export` /
  `sync db-to-md` implementations.
- `docs/scripts/generate_summaries.md` — the stage-2 companion guide.

## Last verified

2026-12-03 — `--check` on the real tree: exit `0` after regeneration, exit `1`
before it. `--skip-trackers --skip-formats` regenerated both summaries and stage
3 printed `EXPORT STEP SKIPPED -- formats switch is OFF (source:
constitution-default)` with exit `0`. The full pipeline (stage 1 rewriting
`docs/Issues.md` + `docs/Fixed.md`) was deliberately NOT executed in this
session because those two files are outside the task's write scope.
