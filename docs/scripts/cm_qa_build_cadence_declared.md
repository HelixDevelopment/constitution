# cm_qa_build_cadence_declared.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`CM-QA-BUILD-CADENCE-DECLARED` — §11.4.230(D.3). Every project declares its QA-build trigger as DATA (`per-increment`, `periodic`, `whichever-first`); a project declaring nothing resolves to `per-increment`, NEVER to "no cadence". A `periodic` or `whichever-first` interval must carry a written justification so an interval long enough to defeat clause (D) is visible rather than silent.

## Prerequisites

`bash` 4+, `python3`.

## Usage examples

```bash
bash scripts/gates/cm_qa_build_cadence_declared.sh [--root DIR] [--declaration FILE] [--quiet]
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Edge cases

- No declaration file ⇒ PASS on the anchor's own default, printed as DEFAULT, never as "no cadence".
- `none` / `never` / `manual` are outside the closed vocabulary and are a FAIL, not a default.
- This gate never emits SKIP: an absent declaration is a resolvable answer, not a missing subject.
- Declaration format: TAB-separated `field<TAB>value`; fields trigger, interval, justification, owner.

## Internal behaviour

A needle calibrates the parser in three directions (valid default accepted, unjustified periodic refused, `none` refused) before the live declaration is read.

## Honest boundary

proves a trigger RESOLVES and a bounded cadence is answerable; it does not prove a build was cut on that cadence (the deploy ledger gates do) and sets no numeric maximum — any cap is a §11.4.66 operator decision.

## Related

cm_qa_build_cadence_declared_mutation_test.sh, CM-INCREMENT-DELIVERED-NOT-SPEC-WITHHELD, CM-QA-HANDOFF-TRACKER-IN-SYNC

## Last verified

2026-12-06T00:00:00Z — the gate and its paired mutation test both run green on this tree.
