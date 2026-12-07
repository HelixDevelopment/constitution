# update_readme_badges.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:36:44Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Writes `README.md`'s quality-badge row from the **computed** badge values, so the row is refreshed mechanically
instead of maintained by hand (§11.4.259). Every value and colour comes from `scripts/badges/compute_badges.sh`;
nothing is typed in.

It exists because the release engine must refresh the row on every release — the version badge changes — and before
this script there was **no writer**: `compute_badges.sh` could only print, check and self-test. A release that left a
stale version badge was a §11.4.259 violation the moment it was published.

## Prerequisites

- `bash`, `python3`.
- `scripts/badges/compute_badges.sh` must be able to compute facts: `Constitution.md`, `CHANGELOG.md`,
  `constitution_index.yaml`, `progressive/catalog.json` and `.gitmodules` must exist and be readable (it exits
  BLIND otherwise).
- `config/static_badges.list` is appended verbatim after the derived badges; a malformed or duplicate-alt line there
  is a configuration error in `compute_badges.sh`, not silently dropped here.

## Usage examples

```bash
bash scripts/testing/update_readme_badges.sh              # rewrite the row in README.md
bash scripts/testing/update_readme_badges.sh --check      # exit 0 iff README already matches
bash scripts/testing/update_readme_badges.sh --root /path/to/repo --quiet
```

## Exit codes

| code | meaning |
| --- | --- |
| 0 | row written (default mode), or row already matched (`--check`) |
| 1 | `--check` found drift: README does not match the computed row |
| 2 | usage error, or `compute_badges.sh` could not compute (BLIND) |

## Edge cases

- `--check` writes nothing; it is the mode a gate uses.
- If `compute_badges.sh` reports BLIND, this script must NOT write a guessed row — verify by running it against a tree
  with `Constitution.md` removed: it exits non-zero rather than stamping a partial row.
- A static badge whose alt duplicates a derived badge's alt is refused by `compute_badges.sh`, so the row cannot end
  up with two badges claiming the same thing.

## Internal behaviour

1. Resolves the repository root (`--root`, else this script's own repository).
2. Runs `scripts/badges/compute_badges.sh` and takes its computed row.
3. In `--check` mode, delegates to `compute_badges.sh --check` and propagates its status.
4. In write mode, replaces the existing row in `README.md` in place.
5. Prints nothing on success under `--quiet`.

## Related scripts

- `scripts/badges/compute_badges.sh` — computes the facts, colours and row; owns the static-badge grammar.
- `scripts/badges/test_static_badges.sh` — the static-badge tests.
- `scripts/testing/verify_readme_badge_images.sh` — a different question: whether each badge IMAGE renders.
- `scripts/testing/sync_readme_export.sh` — regenerates `README.html`/`.pdf` after the row changes.

## Last verified

2026-12-04 — `bash scripts/testing/update_readme_badges.sh --check` → `BADGES: README badge row matches the computed
row` (exit 0) on this repository.
