# cm_readme_badge_row_at_top.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:48:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts the **§11.4.259 placement contract**: the project README carries its badge row at the **TOP** — the reader's
first visual signal, immediately below the H1 and **above** the introduction. Precisely: the **first non-blank line
strictly after the document's H1 heading** must consist entirely of one or more Markdown image links (badges), with
nothing else on that line. Never buried mid-document, never after the introduction.

It uses the shared `lib_badge_row.sh` parser — the same engine consumed by `cm_badge_closed_color_vocabulary.sh`,
`cm_badge_machine_derived_source.sh` and `cm_badge_self_validated.sh`, so the four gates cannot drift apart on what a
badge row is.

## Prerequisites
- `bash`, plus `scripts/gates/lib_badge_row.sh`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`).
- `--readme` — README entry point, relative to `--root` unless absolute (default `README.md`).
- `--min-badges <N>` — minimum badge count the row must carry (default `1`).
- Read-only.

## Usage examples
```bash
# the release-gating check with the default README and floor of 1
bash scripts/gates/cm_readme_badge_row_at_top.sh

# a consumer with its own declared minimum badge class floor
bash scripts/gates/cm_readme_badge_row_at_top.sh --root /path/to/project --min-badges 8

# a non-default README entry point
bash scripts/gates/cm_readme_badge_row_at_top.sh --readme docs/README.md
```
Flags: `--root`, `--readme`, `--min-badges`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — a badge row sits at the contracted position and carries at least `--min-badges` badges. |
| `1` | FAIL — no badge row at the top, or fewer badges than the floor. |
| `2` | Environment error — root or README unreadable, so no verdict is possible. |

## Edge cases
- **`--min-badges` defaults to `1`, deliberately.** §11.4.259's own "comprehensive class floor" enumeration is
  consumer-owned DATA per §11.4.35, so this project-agnostic gate enforces the mechanical floor only; a consumer tunes
  the flag to its declared minimum. Do not read a PASS at `--min-badges 1` as evidence that the *comprehensive* floor
  is met.
- **A badge row one line lower** (after a blank line, or below the introduction) FAILs — the contract is the **first
  non-blank line after the H1**, not "somewhere near the top".
- **Extra content on the badge line** FAILs: the line must consist entirely of image links.
- **README unreadable** → exit `2`, never a vacuous PASS.
- **Measured 2026-12-04:** the repository README carried 10 badges and passed the default floor.

## Internal behaviour
1. Resolves `--root`, `--readme`, `--min-badges`; an unreadable README is exit `2`.
2. Parses the README with `lib_badge_row.sh` to locate the H1 and the first non-blank line after it.
3. Asserts that line consists only of Markdown image links.
4. Counts the badges and compares with `--min-badges`.
5. Prints the badge count and the verdict.

## Paired mutation
`scripts/gates/cm_readme_badge_row_at_top_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It moves the badge row below the introduction (must FAIL), appends prose to the badge line (must FAIL), and
raises `--min-badges` above the row's count (must FAIL) — proving the placement and count checks bind.

## Related scripts
- `scripts/gates/lib_badge_row.sh` — the shared badge-row parser.
- `cm_badge_closed_color_vocabulary.sh`, `cm_badge_machine_derived_source.sh`, `cm_badge_self_validated.sh` — the
  sibling §11.4.259 gates.
- `scripts/badges/compute_badges.sh` — the computer whose values the row displays.
- `Constitution.md` §11.4.259, §11.4.57, §11.4.35 — the anchors.

## Last verified
2026-12-04T19:48:00Z — `bash scripts/gates/cm_readme_badge_row_at_top.sh` → exit `0`:

```text
CM-README-BADGE-ROW-AT-TOP: badge row found with 10 badge(s)
CM-README-BADGE-ROW-AT-TOP: PASS — README badge row present at the top with 10 badge(s) (>= 1 required) (§11.4.259)
```
