# derive_release_facts — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:56:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What it reads](#what-it-reads)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/derive_release_facts.sh` (381 lines).
Tests: `tests/release/`.

## Overview

Prints, **mechanically**, every number and id list a release CHANGELOG entry quotes from the
repository and its tracker (§11.4.274: the cut is a script, not an agent re-typing counts;
§11.4.294(H): states are quoted from the parent tracker, never paraphrased).

## Prerequisites

- `bash`, `git`, `sqlite3` (to open the committed DB read-only).
- Remote-tracking refs already fetched for each remote named in `--remotes` — **the script never
  fetches**, so a stale ref is the caller's to refresh.

## Usage

```sh
scripts/release/derive_release_facts.sh --base COMMIT --prev-tag TAG [--remotes "R1 R2 ..."] \
    [--today YYYY-MM-DD] [--retest-item ID [--require-retest-evidence]]
```

Output: one `KEY=VALUE` line per fact, id lists space-separated and sorted, in a fixed order.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | facts printed |
| non-zero | a required input is missing (e.g. the DB is not in `COMMIT`, `--require-retest-evidence` and no evidence) |

The contract that matters: **every line is a fact read from data; nothing is estimated.** A missing
input is an error, not a zero — a count that silently becomes 0 because the database was not in the
commit is the false-null that produces a "0 open defects" release note.

## What it reads

Only committed data:

- `git show COMMIT:docs/workable_items.db` — copied to a temp file, opened **read-only**;
- `git rev-list`, `git diff --shortstat`;
- the remote-tracking refs for each `--remotes` entry.

## Edge cases

- **`--require-retest-evidence` turns an unproven claim into a refusal.** Without it the tool
  prints the facts it can see; with it a retest-evidence gap aborts, which is what a release gate
  needs.
- The DB is read from the **commit**, not the working tree: a release note must describe the tagged
  tree, not whatever is uncommitted on the operator's disk.
- Counts are ids-joined, so a reviewer can check a number by following the ids rather than trusting a
  figure. A bare total with no ids is unreviewable.
- `--today` exists so a re-render of an old entry produces the same text; the default is the real
  date, which makes the output intentionally non-deterministic across days.

## Internal behaviour

Resolve `--base` / `--prev-tag` → export the DB from that commit to a temp file → query it for the
state counts and id lists → compute commit/ref facts → print `KEY=VALUE` lines in a fixed order.

## Related scripts

- [`render_release_entry`](render_release_entry.md) — fills a template from this output.
- [`release_all`](release_all.md) — the orchestrator.
- [`tag_and_release`](tag_and_release.md) — the tagger that consumes the promoted changelog.

## Last verified date

2026-12-05 — header purpose, the read-only committed-data rule and the flags read at this revision.
Not executed.
