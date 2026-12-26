# scripts/context/carrier_generate.py — generate the thin carrier form (WP5b)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Generates the four governance carriers in the form declared for them: `full` (the root file is the full text, kept at `carriers/full/<STEM>.full.md`, which is a link back to the root), `core` (header + L0 core + L1 index) or `cards` (core + every L2 card). The thin text is deterministic (no dates, no paths).

Modes (exactly one, each at most once, anything else is exit 64): `--write` switches the declaration and the root files of ALL selected carriers; `--check` verifies the tree already equals what `--write` would produce and writes nothing; `--emit DIR` writes the thin text to a directory and touches nothing else. `--accept-full-change` accepts a deliberate change of a full text (otherwise a full text that differs from the sha256 recorded by the last write is refused).

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
python3 scripts/context/carrier_generate.py --form cards --carrier all --check
python3 scripts/context/carrier_generate.py --form cards --carrier all --emit /path/to/dir
python3 scripts/context/carrier_generate.py --form full --carrier all --write   # roll back to full
```

## Data safety (--write)

1. Read-only preconditions: the declared form agrees with the files (a thin root declared `full` is refused, a thin root is never taken as full text), every full text is non-empty and equals its recorded sha256, enough free space.
2. A journal is written under the git directory (`helix-carrier-journal/`): a byte copy of every root carrier, real full-text file and the declaration, plus `journal.json` with sha256 and size. The copies are read back and verified before anything changes.
3. Order: the four full-text files are created and read back FIRST, then the root carriers, then the declaration, then the `carrier_body.sh --check` post-check and a read-back of everything; only then the sha256 record is updated and the journal dropped. All writes are exclusive temporary files (O_EXCL, random names) in the target directory, fsynced, replaced atomically; a symbolic-link target is refused.
4. Any failure, including SIGINT, SIGTERM, SIGHUP and any other exception, rolls back from the journal, verifying every copy before use and every restored file after.
5. After SIGKILL or power loss the journal remains; the next run finds it: `--write` rolls back and continues, `--check` and `--emit` report it (exit 2 for `--check`). A journal that cannot be verified is never used and never deleted.
6. A lock file (flock) refuses concurrent runs (exit 75). `--emit` refuses a directory that is, contains or resolves to the repository root or a carrier.

## Exit codes

`0` done or equal; `1` drift (`--check`) or a refusal (lockstep, size limit, free space, recorded-sha mismatch, a precondition above); `2` an unreadable or inconsistent input, an interrupted-run journal found by `--check`, or a write that failed and was undone; `64` usage; `75` busy. Errors print one line, never a traceback (`HELIX_CARRIER_GENERATE_DEBUG=1` for a traceback).

## Edge cases

A partly-full declaration is refused (§11.4.157 lockstep). Stale `progressive/` layers are refused unless `--skip-layer-check`. Test hooks: `HELIX_CARRIER_GENERATE_FAIL_AFTER=N`, `_FAIL_AFTER_FULL=1`, `_KILL_AFTER=N`, `_PAUSE_FILE=PATH` (never set in production). A rollback that cannot finish (for example no space) leaves the journal and says so. The real repository carriers are not flipped by WP5b.

## Related scripts

`scripts/context/context_mode.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/context/build_layers.py`, `tests/context/test_carrier_generate.sh`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).
