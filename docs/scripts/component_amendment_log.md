# scripts/amendment_log — Status-summary archive component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/amendment_log/` holds one tool and its tests. The tool, `status_summary_archive.py`, keeps the
`Status summary` cell of a governance carrier (`CLAUDE.md`, `AGENTS.md`, `Constitution.md` and similar) a
one-line current-state hook, as §11.4.61(A) defines that cell. Amendment after amendment had appended to the
cell, so the part of each carrier before its first `## ` heading grew large. The tool moves the older entries
out of that always-loaded part into an on-demand Markdown archive, and leaves pointer text in the cell. The
move is meant to be lossless; the tests prove that claim (see Tests).

## Entry points

| File | Role |
| --- | --- |
| `status_summary_archive.py` | the tool; subcommands `archive` and `verify` ([guide](status_summary_archive.md)) |
| `tests/test_status_summary_archive.sh` | behaviour and paired-mutation test ([guide](test_status_summary_archive.md)) |
| `tests/independent_lossless_rebuild.py` | standalone proof helper that imports nothing from the tool ([guide](independent_lossless_rebuild.md)) |

## Usage

```bash
python3 scripts/amendment_log/status_summary_archive.py archive --carrier FILE --archive FILE [--bump-revision] [--dry-run]
python3 scripts/amendment_log/status_summary_archive.py verify  --carrier FILE --archive FILE
```

`archive` rewrites the carrier cell and the archive (both atomically, archive first). Exit 0 means done, exit
2 a usage or format error. `verify` exits 0 when the cell is compact, points at the archive and the archive's
header figures match its entries; it exits 1 and names each failed check otherwise.

## Inputs and outputs

- Inputs: a carrier Markdown file with exactly one `| Status summary | ... |` row before its first `## `
  heading, and the archive path. The newest entry is the text up to the first ` Prior: ` or ` Prior round: `
  marker; everything after it is moved.
- Outputs: the carrier with a compact cell (the archive path written relative to the carrier's directory),
  and the archive, newest entries first, with header figures (entry count, bytes of moved text, sha256 of
  moved text).

## Tests

`tests/test_status_summary_archive.sh` runs the real command line on a synthetic carrier and against
deliberately broken copies of the tool (paired mutants). Its header also describes a section that exercises
the real `QWEN.md` and `GEMINI.md` of the checkout, with `CARRIER_ROOT=<dir>` pointing it at another tree.
`tests/independent_lossless_rebuild.py` re-derives the lossless claim from bytes only, so a proof does not
share the tool's blind spots (§11.4.249). Run the shell test with `bash scripts/amendment_log/tests/test_status_summary_archive.sh`
(exit 0 all checks and mutant kills passed, 1 a check failed or a mutant survived, 2 environment error).

## Honest limits

- The tool recognises entries only by the ` Prior: ` and ` Prior round: ` markers; a cell written another way
  is not split into entries: a cell with no markers makes `archive` print "no older entries to archive" and exit 2.
  `archive` can also exit 1 through its final verify.
- `verify` checks the cell and the archive header against each other; the independent rebuild helper is the
  stronger lossless proof and needs the pre-change carrier.
- A rotated archive is named in the cell by relative path; moving the archive without re-running the tool
  leaves the pointer stale.

## Related guides

- [status_summary_archive](status_summary_archive.md), [test_status_summary_archive](test_status_summary_archive.md),
  [independent_lossless_rebuild](independent_lossless_rebuild.md)
- [Script guides index](README.md)
