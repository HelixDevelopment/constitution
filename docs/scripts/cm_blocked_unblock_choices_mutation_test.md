# cm blocked unblock choices mutation test — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T23:30:00Z |
| Status | active |
| Anchor | §11.4.21 |
| Script | `scripts/gates/cm_blocked_unblock_choices_mutation_test.sh` |

## Table of contents

- [Overview](#overview)
- [Sub-cases](#sub-cases)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts every `**Status:** Operator-blocked` item in `docs/Issues.md` hands the operator a DECIDABLE question rather than a dead end: the four sub-facts WHAT / WHY / UNBLOCK / WHO must be present on the item's `**Operator-Block-Details:**` line within 8 non-blank lines of the status, and the UNBLOCK field must name at least TWO enumerated choices.

Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION in a
disposable scratch tree (§11.4.84). D43: the mutation changes the DATA the gate reads
— a registry row, a disposition, a sub-fact, a choice, a reconciler's git call —
never decoration, and never the ledger the gate consults.
## Sub-cases

The mutation list is in the script header and prints one `MUTATION-TEST:` line
per case plus a `MUTATION-TEST-SUMMARY: pass=N fail=M` line. A golden-GOOD case
precedes every mutation so a gate that fails everything cannot pass the harness.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_blocked_unblock_choices_mutation_test.sh [--root <project-root>]
```

`--root` exists so the §1.1 paired mutation test can point the gate at a scratch
tree; the default is the repository this file lives in.

## Prerequisites

`bash` 4+ with `grep`, `sed`, `awk`. Read-only: the gate writes nothing, runs no
`git` command and mutates no state.

## Related

- §11.4.21 — the clause (last-resort status + self-resolution exhaustion + the four sub-facts);
- §11.4.15 — status vocabulary;
- §11.4.34 — the sibling `Reopened-Details` attribution rule;
- §11.4.66 — asking the operator a decidable question;
- §11.4.101 — autonomous decision when asking is impossible.
- `scripts/gates/cm_blocked_unblock_choices_mutation_test.sh` — the §1.1 paired test.
