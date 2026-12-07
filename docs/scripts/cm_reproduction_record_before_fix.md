# cm_reproduction_record_before_fix.sh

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

`CM-REPRODUCTION-RECORD-BEFORE-FIX` — §11.4.292(C) / §11.4.294(A)(C)(E). A defect item carries a reproduction record and two closed-vocabulary state columns. This gate detects the INCOHERENT record: a state outside the vocabulary, a state whose evidence is missing, a GREEN with no RED — the shapes that make "reproduced live" unfalsifiable.

## Prerequisites

`bash` 4+, `sqlite3`.

## Usage examples

```bash
bash scripts/gates/cm_reproduction_record_before_fix.sh [--root DIR] [--db FILE] [--quiet]
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Edge cases

- No store ⇒ exit 3 SKIP; an unreadable store or a store without the two state columns ⇒ SKIP with the reason stated (never a PASS).
- The live store is opened READ-ONLY; the control needles run on a PRIVATE COPY.
- Two needles: an evidence-less state planted in the copy must be SEEN, and an out-of-vocabulary state planted in a synthetic store must be REPORTED — a consumer schema may or may not carry a DB CHECK, so the vocabulary needle does not assume one.
- Items at UNSET are reported as reproduction DEBT, never counted as evidence.

## Internal behaviour

Closed-set scan of both state columns, an evidence requirement per state above the defaults, and a RED-before-GREEN pairing rule.

## Honest boundary

proves the RECORD is coherent and complete; it does not prove the reproduction ran (the §11.4.115(F) verdict pair does), does not check the recorded command against the evidence, and does not enforce the engine's write-time transition rules (a read-only gate cannot).

## Related

cm_reproduction_record_before_fix_mutation_test.sh, CM-STATE-PROPAGATION, §11.4.294

## Last verified

2026-12-06T00:00:00Z — the gate and its paired mutation test both run green on this tree.
