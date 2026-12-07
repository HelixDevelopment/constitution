# test_verdict_cache_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T051 RED test (SpecKit-004, Phase 5 / User Story 2; plan.md T-C01; FR-007, FR-014, FR-021, SC-002) for
`constitution/scripts/fastcycle/gates/verdict_cache.py`, landing at T068.

It proves three things before the tool exists:

- **(A)** the tool is genuinely absent today — measured, not assumed (§11.4.6) — **and** that its reuse target
  named in plan.md T-C01 (*"ATM-659 WS10 POC reused"*) genuinely exists but is genuinely **UNWIRED**
  (research.md RC-43: *"no reuse construct in the script"*), confirmed live in the suite rather than copied
  from the research document blind;
- **(B)** this file's own reference implementation of the DEC-07 cache-key formula is **non-vacuous** —
  flipping exactly one of the seven key components really does change the reference digest, and leaving every
  component byte-identical really does leave it unchanged, proven by REAL `hashlib` sha256 computation, never
  merely asserted (§11.4.273: "these two envelopes should collide/differ" is not evidence until computed);
- **(C)** once T068 lands, invoking the real tool over the SAME fixtures produces the `HIT`/`MISS` this file's
  reference formula independently predicts, for every one of the 9 scenarios under `fixtures/verdict_cache/`.

## Prerequisites

- `sh`, `python3`, `tests/fixtures/verdict_cache/` (its `README.md` holds the scenario table and the contract
  citations), and the `fc_consumer_exit` helper from `tests/lib/consumer_section.sh`.
- No live cache state is read or written; everything runs against the fixtures.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_verdict_cache_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every scenario matched the reference formula's prediction. |
| `1` | Any mismatch. |
| `2` | `fc_consumer_exit` refused a non-integer verdict rc (a caller bug). |
| `77` | Every section that ran passed, but at least one consumer-data section was SKIPPED. |

The suite ends with `if [ "$FAIL" -eq 0 ]; then fc_consumer_exit 0; else fc_consumer_exit 1; fi`, so it can
emit `77` even though its own documented contract is `0`/`1`. That extra code comes from the section-skip
helper, not from this file's logic.

## Internal behaviour

- The seven DEC-07 key components are held in a reference key builder; the non-vacuity proof mutates one
  component at a time and recomputes the digest, so a key function that ignored a component would be caught
  here rather than by the 9 scenarios.
- The 9 fixture scenarios are the RED set per C-005 (*"the fixtures listed in each contract are the RED set:
  they are written and observed to fail against an absent implementation"*).
- VC-001..VC-005 are the cited contract rows; **VC-005 (the backstop) is explicitly out of scope here** — the
  fixtures README says so, and `test_backstop_red.sh` covers it.
- The suite also asserts the ATM-659 POC's **unwired** state, which is a claim about a different file: it is
  checked live rather than trusted from RC-43.

## Edge cases

- The reference formula is a DERIVED oracle written from the contract; if T068 legitimately implements a
  different but equivalent key order, every scenario would mismatch for a naming reason. The contract cites
  DEC-07 field order, which is why the order is treated as fixed.
- Scenario (A) asserts a *negative* property (unwired), and negative properties rot silently once someone wires
  the POC — at which point this suite fails while nothing is actually wrong.
- The consumer-data section can skip, producing `77`; a runner that reads any non-zero as failure will treat a
  fully-covered run as broken.

## Related scripts

- `test_verdict_cache_mutation_reuse_r2_key_coverage_regression.sh` — the B-R2-1 gap fix proving `compute_key()`
  itself (not just the I1 integrity gate) differentiates by sha256.
- `test_flake_ledger_red.sh` — contract-binds the "never cached while FLAKY" half (T059).
- `fixtures/verdict_cache/README.md` — the scenario table and contract citations.
- `lib/consumer_section.sh` — `fc_consumer_exit`, the source of the `77`.
