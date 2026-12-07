# `test_wiring_audit_us4.py` — the wiring-gap report tests

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What it pins](#what-it-pins)
- [Inputs](#inputs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_wiring_audit_us4.py` pins the wiring audit's own credibility. The audit's
question — "which named propagation gates does nobody implement?" — is only answerable if the instrument can
name a gap it already knows about.

## Caller contract

```
python3 scripts/anchors/tests/test_wiring_audit_us4.py      # no arguments, no options
```

## What it pins

- The POSITIVE control (`§11.4.230`) classifies as wired, so the search can find a gate that is present.
- The NEGATIVE control (`§11.4.108`) is reported missing, so the search can report an absence — the direction
  that a naive "find nothing, report success" instrument gets wrong.
- The report's shape: the bucket counts, the `## Gaps` section, the `## Implemented` section, and the
  `## Known Pre-Existing Drift` section that keeps a mirror gap from being re-reported as a wiring gap.

## Inputs

The real generator (for a throwaway index), the real audit, a temporary consumer-shaped root, PyYAML.

## Side-effects

Temporary directories only; the real report path is never written.

## Exit codes

`0` all cases passed, `1` a case failed.

## BLIND vs PASS

The two controls are the whole point: a report claiming zero gaps is only meaningful when the same instrument
demonstrably reports a known gap. That is the §11.4.201(6) rule this test enforces on the audit itself.

## Related documents

`docs/scripts/constitution_wiring_audit.md`, `docs/scripts/constitution_generate.md`,
`Constitution.md` §11.4.201(6).
