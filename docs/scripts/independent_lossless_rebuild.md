# independent_lossless_rebuild.py — prove a Status-summary move lossless without importing the tool that did it

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:26:00Z |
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

`status_summary_archive.py` moves the older entries of the `Status summary` cell of a governance carrier
into an archive, and its own `verify` re-checks the archive it wrote. A proof produced by the tool that
made the change inherits that tool's blind spots — producer and verifier must be different parties.

So this script re-derives the claim **from bytes only**: it imports nothing from the tool, parses the
carrier and the archive with its own few lines, and compares them against the carrier as it stood
**before** the move.

## Prerequisites

Python 3 standard library. Three inputs in full mode: the pre-change carrier, the post-change carrier and
the archive. No dependency on, and no import from, the archiver.

## Usage examples

```bash
python3 -I scripts/amendment_log/tests/independent_lossless_rebuild.py BEFORE.md AFTER.md ARCHIVE.md
python3 -I scripts/amendment_log/tests/independent_lossless_rebuild.py --figures-only AFTER.md ARCHIVE.md
```

Exit `0` when the rebuild is lossless, `1` when it is not.

## Edge cases

**Check 1 is the actual claim, stated as a reconstruction.** The pre-change
`| Status summary | … |` row must equal `| Status summary | ` + kept text + ` ` + the archive entries
joined with **one** space + ` |`, byte for byte. The comparison target is the pre-change row, so the
proof is a reconstruction rather than an inspection.

**Check 2 is a body-is-untouched assertion.** Every other line of the carrier must be byte-identical
before and after, except `| Revision |` (which may be exactly `+1`) and `| Last modified |`, with the
line count unchanged. A move that quietly reflowed a paragraph elsewhere would otherwise pass check 1.

**Check 3 re-computes the archive's own header figures** — Entries, bytes of moved text, and the sha256
of the moved text — from its entry block. A header that disagrees with the body it heads is caught here.

**Check 4 is the negative control, and it is what makes the other three meaningful.** One byte of the
middle entry is changed **in memory**, and the same functions that decide checks 1 and 3
(`is_lossless`, `figures_match`) must then **reject** it. A check mutated to always say "lossless"
therefore fails this script on its own good input.

**`--figures-only` runs checks 3 and 4 plus the compact-hook shape check.** It is the mode used where the
pre-change carrier is not available (a `main`-branch carrier, for instance), and it states which checks
did not run.

## Internal behaviour

The script reads the three documents as text, extracts the metadata rows with its own minimal parser,
reconstructs the summary row, and compares byte-exactly while printing the bytes and sha256 of both
sides. The archive figures are recomputed from the entry block. The negative control deep-copies the
entry text, flips one byte in the middle entry, and requires the shared predicates to return false
before the script reports success.

## Related scripts

`scripts/amendment_log/status_summary_archive.py` (the archiver whose claim this verifies) ·
`test_status_summary_archive.sh` (the suite that runs both, including this script's own mutants).

## Last verified

2026-10-27.
