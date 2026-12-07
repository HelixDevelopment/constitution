# lib_badge_row.sh — locate the README badge row and parse its entries, once

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What each outcome means, and the top three causes](#what-each-outcome-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A library, not a gate. It provides the two primitives all four §11.4.259 badge
gates need:

1. **locate** the badge row — the block immediately below the `README.md` H1 and
   above the introduction, the reader's first visual signal;
2. **parse** the individual `![alt](url)` entries out of it.

It ASSERTS nothing itself. It answers "where is the row" (or proves it absent or
misplaced) and "what are its badges", so each gate composes rather than
re-implementing markdown parsing four times.

## Prerequisites

- A `README.md` at the project root.
- `bash`; no markdown library.

## Usage examples

```bash
. scripts/gates/lib_badge_row.sh
row="$(badge_row_path "$ROOT/README.md")"      # path-like position, or empty
badge_row_entries "$ROOT/README.md"            # one parsed entry per line
```

Consumers: `cm_readme_badge_row_at_top.sh`, `cm_badge_closed_color_vocabulary.sh`,
`cm_badge_machine_derived_source.sh`, `cm_badge_self_validated.sh`.

## Exit-code contract

None — it is sourced. Functions return `0` when they produced an answer and print
their result on stdout.

| Return | Meaning |
| --- | --- |
| `0` | answered — an empty stdout means "row absent", which is an ANSWER, not an error |
| non-zero | the file could not be read |

The distinction matters: a gate must treat "row absent" as a violation of
§11.4.259, not as a BLIND environment error. If you collapse those two, a README
with no badges can be reported either as a FAIL (correct) or a soft skip (wrong).

## What each outcome means, and the top three causes

1. **Row absent** — no badge block below the H1. Fix: add it immediately below the
   title, above the introduction. Placed in the footer, it is misplaced.
2. **Row present but entries unparsed** — the entries are not `![alt](url)` shape
   (an HTML `<img>` block, or a multi-line entry). Fix the README, or extend the
   parser deliberately; do not loosen the gates' assertions instead.
3. **Row present with zero entries** — a heading with no badges. Visually reads as
   "badges exist" while proving nothing; the gates must FAIL it.

## How §1.1 proves it is not decoration

Each of the four gates supplies fixtures: golden-good (a correct row),
golden-bad (missing/misplaced/wrong-colour), and a golden-FALSE carrier that must
not fire. Because the locating and parsing are shared, a regression here moves all
four at once — re-run all four pairs after touching this file.

## Control-needle aspect (§11.4.201(7)(b))

Parsing zero badges from a present row is the classic false-null: "no badges to
validate" reads as clean. The gates guard it by asserting a non-empty entry set
before validating colours, so a parse regression surfaces as a FAIL rather than a
vacuous pass. Keep a positive needle in any new consumer.

## Internal behaviour

Scans for the H1, then the contiguous non-blank block beneath it, and extracts
`![alt](url)` occurrences from that block only — never from the whole file, so a
badge pasted into a later section cannot satisfy the "at the top" requirement.

## Related scripts

- The four §11.4.259 gates listed above.
- `cm_readme_doc_entrypoint_complete.sh` — the §11.4.212 reachability sibling.
- `lib_claim_ledger.sh`, `lib_doc_manifest.sh` — the same one-parser-per-family pattern.

## Last verified date

2026-12-04 (read against `scripts/gates/lib_badge_row.sh`, 131 lines).
