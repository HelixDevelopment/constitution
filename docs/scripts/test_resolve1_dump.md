# test_resolve1_dump — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:02:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why canonical sorting is not cosmetic](#why-canonical-sorting-is-not-cosmetic)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve1_dump.py` (19 lines).
Used by: [`test_resolve1`](test_resolve1.md).

## Overview

"Canonical sorted dump of resolution results. `usage: dump.py <db> <outprefix>`."

A 19-line tool whose entire value is that two runs are **comparable by hash**. It opens the database
read-only (`file:…?mode=ro`), reads the resolution rows, sorts them canonically, and writes them with a
hash.

## Usage

```sh
python3 test_resolve1_dump.py <db> <outprefix>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | dump written (prefix + its hash) |
| non-zero | the database could not be read — never an empty dump |

An empty dump for an unreadable database would compare equal to another empty dump, and the oracle
would report "results unchanged" for two failures.

## Why canonical sorting is not cosmetic

A SQL result set has no inherent order. Comparing two unsorted dumps produces differences that depend
on the query plan — the very thing the patch changes. The comparison would then always differ, and the
oracle would be "red for the wrong reason", which is an easy state to accept and a fatal one for a
proof.

## Edge cases

- Sort on a stable key covering every compared column; sorting on one column leaves ties in plan order.
- The dump must not depend on temp file names, timestamps or absolute paths (§11.4.50 determinism).
- Opened read-only, because the observer must not write to the state it measures.
- The hash is of the dump's content, not of the file metadata.

## Related scripts

- [`test_resolve1`](test_resolve1.md) — the oracle that consumes it.
- [`test_resolve1_fixture`](test_resolve1_fixture.md) — the fixture whose references are dumped.
- [`cg_fp`](cg_fp.md) — the same "logical, not bytes" principle for index fingerprints.

## Last verified date

2026-12-05 — the whole file (19 lines) read at this revision. Not executed.
