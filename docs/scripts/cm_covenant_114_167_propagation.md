# cm_covenant_114_167_propagation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Gate **CM-COVENANT-114-167-PROPAGATION**.

§11.4.167 (big-work-item feature work-stream lifecycle) requires the anchor literal `11.4.167` to be
present in every owned governance context-carrier, so the rule reaches every submodule that consumes
the constitution rather than living only in the canonical file. This gate asserts that propagation.

**Under §11.4.288 the anchor is amended, not withdrawn.** Work lands on `main` at its source-correctness
GO; a feature branch, worktree or clone is a *vehicle* used only when strictly necessary, landed
fast-forward-only and retired before the item counts done. The propagation requirement is unchanged —
carriers must still cite the anchor, and the anchor's own text carries the amendment — which is why this
gate's literal check is still the right assertion even though the rule it protects moved.

## Prerequisites

- `bash` >= 4
- the governance files present at the repo root: `Constitution.md`, `CLAUDE.md`, `AGENTS.md`,
  `QWEN.md`, `GEMINI.md` (the set that exists is what is checked)
- no network access required

## Usage examples

```bash
# run the gate
bash scripts/gates/cm_covenant_114_167_propagation.sh

# prove the gate is not decoration (paired §1.1 mutation)
bash scripts/gates/cm_covenant_114_167_propagation_mutation_test.sh
```

## Edge cases

- **A mentioned-but-not-carried anchor fails.** The literal must appear as a block-start carrier, not as
  a passing citation in prose or in a changelog line — a rule the corpus merely *mentions* has not been
  propagated to it.
- **A missing governance file is skipped, not failed**, because not every consumer ships all five. What
  fails is a file that EXISTS and does not carry the anchor.
- **Deleting the anchor from a carrier is the mutation**, and the paired test asserts the gate flips to
  FAIL. If removing the literal leaves the gate green, the gate is reading something other than the
  carriers.
- **This gate checks presence, not semantic agreement.** Whether a carrier's *summary* of §11.4.167 is
  accurate is a review question (§11.4.142 / §11.4.194), not a grep question — do not treat a PASS here
  as evidence the carrier's wording is right.

## Internal behaviour

The gate enumerates the governance carriers that exist, scans each for the anchor literal in a
carrier-block shape, and reports per-file presence. It emits one machine-readable verdict line and uses
the house exit convention (0 PASS / 1 FAIL / 2 BLIND / 64 usage). A run in which no carrier file is
readable at all reports **BLIND**, never PASS — the control-needle rule of §11.4.201(7): a scan that
cannot see must not read as clean.

## Related scripts

- [`cm_covenant_114_167_propagation_mutation_test`](cm_covenant_114_167_propagation_mutation_test.md) — the paired §1.1 proof
- the sibling `cm_covenant_114_<N>_propagation` gates — same shape, one anchor each
- `scripts/gates/cm_docs_composite_sync.sh` — the other half of the documentation-sync invariant

## Last verified date

2026-12-05
