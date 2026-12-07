# lib_claim_ledger.sh — the one structural parser behind the §11.4.266 claim-vs-reality gates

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
- [What a failure means, and the top three causes](#what-a-failure-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A library, not a gate. It gives every §11.4.266 claim-vs-reality gate one tabular
parser, so the ledger's structural contract is defined ONCE and the sibling gates
cannot drift apart — the same shape `lib_badge_row.sh` gives the §11.4.259 badge
family.

It ASSERTS nothing. It resolves the ledger's columns **by header name** and hands
the gates row-by-row values.

The structural point is the non-obvious one: a column is matched by its resolved
header, never by substring (§11.4.201(7)(a)). Renaming a column therefore FAILs
loudly instead of silently unmatching every row — which is exactly how a
"0 unchallenged capabilities" verdict used to be manufacturable.

## Prerequisites

- A ledger TSV with a header row (`docs/claim_reality_ledger.tsv` by default in
  the consumers).
- `bash`; no external parser.

## Usage examples

```bash
. scripts/gates/lib_claim_ledger.sh
claim_ledger_open "$LEDGER" || exit 2          # BLIND if unreadable
claim_ledger_column "$LEDGER" "Challenge"      # -> resolved column index/name
```

Consumers: `cm_claim_reality_ledger_complete.sh`,
`cm_unchallenged_capability_blocks_release.sh`,
`cm_ledger_row_typed_from_closed_vocabulary.sh`.

## Exit-code contract

None — it is sourced. Functions return `0` when they produced an answer and print
on stdout.

| Return | Meaning |
| --- | --- |
| `0` | parsed; a missing optional column is reported as absent, not as an error |
| non-zero | the ledger is unreadable or has no recognisable header |

A **required** column that cannot be resolved must be escalated by the *consumer*
to BLIND (`2`), not softened to "zero rows". That split is deliberate: the
library reports, the gate decides severity.

## What a failure means, and the top three causes

1. **Header not recognisable.** The ledger's header row was rewritten (different
   capitalisation, extra spaces, a BOM). Fix the data, not the parser — the strict
   resolution is the guard.
2. **Required column absent.** A consumer cannot evaluate its invariant. This must
   surface as exit 2 (BLIND), never as a pass over zero rows.
3. **Rows of inconsistent width.** Ragged rows mean the ledger was hand-edited in
   a spreadsheet; the parser reports the offending line rather than guessing
   padding.

## How §1.1 proves it is not decoration

Each consumer ships a mutation that renames or removes a column and requires a
FAIL/BLIND rather than a green run. Because the parser is shared, a regression
moves all three consumers at once — re-run all three pairs after any change here.

## Control-needle aspect (§11.4.201(7)(b))

The false-null to watch: a ledger that parses to zero data rows satisfies "every
row has a passing challenge" vacuously. Consumers print per-row lines for exactly
this reason. When adding a consumer, assert a non-zero row count before the
per-row assertions.

## Internal behaviour

Reads the header, normalises it, resolves requested columns by exact name, and
emits field values per row with tabs preserved inside quoted cells. Deliberately
does not interpret `Bluff type` or `Severity` semantics — those belong to the
gates that own each closed vocabulary.

## Related scripts

- `cm_unchallenged_capability_blocks_release.sh` — the release-blocking consumer.
- `cm_claim_reality_ledger_complete.sh`, `cm_ledger_row_typed_from_closed_vocabulary.sh`.
- `lib_badge_row.sh`, `lib_doc_manifest.sh` — the same family-parser pattern.

## Last verified date

2026-12-04 (read against `scripts/gates/lib_claim_ledger.sh`, 190 lines).
