# cm blocked unblock choices — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T23:30:00Z |
| Status | active |
| Anchor | §11.4.21 |
| Script | `scripts/gates/cm_blocked_unblock_choices.sh` |

## Table of contents

- [Overview](#overview)
- [Checks](#checks)
- [Edge cases](#edge-cases)
- [Honest boundary](#honest-boundary)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts every `**Status:** Operator-blocked` item in `docs/Issues.md` hands the operator a DECIDABLE question rather than a dead end: the four sub-facts WHAT / WHY / UNBLOCK / WHO must be present on the item's `**Operator-Block-Details:**` line within 8 non-blank lines of the status, and the UNBLOCK field must name at least TWO enumerated choices.

## Checks

- the details line exists within the 8-line window;
- it carries `WHAT:`, `WHY:`, `UNBLOCK:` and `WHO:`;
- the UNBLOCK field enumerates at least two distinct `[A]`-style choices;
- `WHO:` is non-empty.

## Edge cases

- A single choice is FAIL: the operator is being asked to invent the alternatives.
- An empty `WHO:` is FAIL: the block has no owner to ask.
- A tracker with no `Operator-blocked` item → SKIP (3); a tracker that cannot be read, or whose control needle (a `**Status:**` line) is not seen → BLIND (2).

## Honest boundary

Checks the SHAPE of the offer, not its quality: whether option [A] is the right recommendation is a review judgement (§11.4.142), and whether the alternatives were genuinely exhausted is the anchor's own self-resolution audit, which no text scan can decide.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_blocked_unblock_choices.sh [--root <project-root>]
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
