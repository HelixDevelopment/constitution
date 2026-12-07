# cm_ledger_row_typed_from_closed_vocabulary.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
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
`CM-LEDGER-ROW-TYPED-FROM-CLOSED-VOCABULARY` for **§11.4.266(B)** — every claim-vs-reality ledger row carries a
bluff type drawn from the **seven-member closed vocabulary**; an ad-hoc type FAILs.

§11.4.266(B) fixes the vocabulary verbatim and constitutionally:

```text
green-but-broken · coverage-theater · rubber-stamp-verified ·
stubbed-core · doc-vs-code-drift · config-present-but-unwired ·
byte-identical-fork
```

and states it is *"CLOSED for typing purposes and EXTENSIBLE only by an explicit, visible amendment; an
un-typeable finding is an honest tracked GAP (§11.4.6 / §11.4.197), never an invented type."*

§11.4.266(C) explains why the typing is mandatory rather than cosmetic: **the type is the routing key** to the
anchor that owns that bluff class's counter-gate. An untyped or ad-hoc row silently fails to reach any counter at
all — it is a finding that can never be routed to a fix.

The gate reads each row's **TYPE COLUMN structurally, by resolved header name — never by scanning the row for a
substring** (§11.4.201(7)(a): match the structure, not a carrier that mentions it), and asserts the cell is
exactly one closed-set member.

## Prerequisites
- `bash`, `grep`, `awk`.
- `scripts/gates/lib_claim_ledger.sh` — the shared ledger row engine. Absent → BLIND.
- A ledger in one of the supported tabular forms at `--ledger` (default per the gate).

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh

# explicit project root
bash scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh --root /path/to/project

# a non-default ledger path
bash scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh --root . --ledger docs/CLAIMS.tsv
```
Flags: `--root <dir>`, `--ledger <path>`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every present row's type cell is exactly one closed-set member. |
| `1` | At least one row carries a type outside the closed vocabulary. |
| `2` | **BLIND** — the root is absent, the shared ledger library is missing, the ledger exists but is unreadable, the ledger is in neither supported tabular form, or **the control needle failed**. |

The control needle is the load-bearing part of BLIND: before reporting that no rows are mistyped, the gate reads
a **known-good fixture through the same parser path**. If that fixture cannot be read, the gate reports

> `BLIND — control needle failed: the ledger parser could not read a known-good fixture through this same path; no absence reported from here would be evidence (§11.4.201(7)(b))`

That is exactly right: a broken parser and a fully-typed ledger both produce "zero violations", and only the
needle distinguishes them. **Exit 2 means the parser, not your ledger, is the problem.**

## Edge cases
- **Matching is strict.** The cell is trimmed and case-folded and **nothing else**: `Stubbed-Core` passes;
  `stubbed_core`, `stubbed core`, `stubbedcore` do **not**. §11.4.266(B) mandates a closed vocabulary precisely
  to prevent ad-hoc drift, and silently folding punctuation variants would re-open the drift it closes — the same
  strict-token reasoning `CM-BADGE-CLOSED-COLOR-VOCABULARY` applies to `brightgreen`.
- **This gate judges the TYPE of rows that are present.** It does **not** judge whether the ledger is
  *complete* (that is `CM-CLAIM-REALITY-LEDGER-COMPLETE`) nor whether each row's challenge passes (that is
  `CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`).
- **A ledger in neither supported tabular form is BLIND**, not a pass — an unrecognised shape must never be read
  as "no rows to check".
- **Header-name resolution, not column position.** A reordered table still works; a table whose type column is
  headed something else does not.
- **Honest scope (§11.4.6).** A PASS proves present rows are typed correctly. An empty or short ledger passes
  this gate and fails the completeness gate — which is why these gates are complements, not substitutes.

## Internal behaviour
Resolves `--root` / `--ledger`, guards `lib_claim_ledger.sh` and the root as BLIND (2), then runs the control
needle through the shared parser (BLIND 2 on failure). It resolves the ledger path, guards readability (BLIND 2),
detects the tabular form (BLIND 2 if neither), locates the type column by header name, and compares each cell
against the seven-member set after trim + case-fold. Violations print one line each naming the row; a clean run
exits 0.

## Related scripts
- `scripts/gates/lib_claim_ledger.sh` — the shared ledger parser/fixture engine.
- `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh` — the paired §1.1 mutation test; it
  injects an ad-hoc type and proves the gate flips to exit 1.
- `scripts/gates/cm_unchallenged_capability_blocks_release.sh` — the challenge-completeness sibling.

## Last verified
2026-12-04 — the closed vocabulary, strict-match rule, control-needle BLIND semantics, honest boundary, flags
and exit contract read from `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh` (203 lines) in this
worktree.
