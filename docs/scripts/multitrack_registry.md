# multitrack_registry.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.167(K) / §11.4.116 / §9.2 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_registry.sh`

## Overview

A small, dependency-light accessor for the multi-track stream registry
`.ws_state/streams.tsv` — the §11.4.167(K) single source of truth for "is this
track owed / what state is it in". It reads and writes **individual columns**
under an `flock` so concurrent tracks cannot corrupt the file.

It never mounts, unmounts or formats a drive and never touches a physical NVMe
device: it edits a plain-text row.

## Prerequisites

- `bash` (POSIX-clean body), `awk`, `mv`, `mkdir`, `wc`, `tr`.
- `flock` is **optional**: without it the script degrades to unlocked
  single-process operation and says so on stderr. That warning is the thing to
  watch on a host without util-linux.

## Usage

```text
multitrack_registry.sh get      <track> <column>
multitrack_registry.sh set      <track> <column> <value>
multitrack_registry.sh row      <track>
multitrack_registry.sh tracks
multitrack_registry.sh columns
multitrack_registry.sh help
```

Columns: `track role branch drive_serial mount prep_state mount_state ws_state
last_main_merge merge_approved notes`.

**SET-able columns are only** `mount_state`, `ws_state`, `last_main_merge`,
`merge_approved`. This is a deliberate fail-safe (§11.4.133): a caller can never
clobber a track's identity columns (`track`, `role`, `branch`, `drive_serial`,
`mount`) by accident.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok |
| `2` | usage error |
| `3` | track not found |
| `4` | unknown, or known-but-forbidden, column (i.e. a SET on an identity column) |
| `5` | malformed value (tab, newline or empty) |
| `1` | internal error |

## Edge cases and failure modes

- **Exit 4 is the interesting refusal**: `set track1 branch main` is rejected
  even though `branch` exists as a readable column. Read it, never write it.
- `SET` rewrites the TSV **atomically** (temp + `mv`) and preserves comments,
  column order and every non-target row byte-for-byte. A diff after a set should
  show exactly one line changed.
- The default lock file is on runtime tmpfs, so the tracked working tree stays
  clean. If you point `MT_REGISTRY_LOCK` into the repo you will create a
  tracked-tree artefact — that is a caller choice, not the default.
- Environment overrides: `MT_STREAMS_TSV`, `MT_REPO_ROOT`, `MT_REGISTRY_LOCK`,
  `MT_LOCK_WAIT` (default 10 s).

## Related scripts

- [`multitrack.sh`](multitrack.md) — the entry point that consumes this.
- [`multitrack_claim.sh`](multitrack_claim.md) — the work-ITEM claim registry
  (a different registry, same house shape).
- [`multitrack_build.sh`](multitrack_build.md) — the build FIFO queue (third
  registry of the same shape).

## Last verified

2026-12-04 — subcommand dispatch, the four SET-able columns and the exit-code
table re-read from the working tree.
