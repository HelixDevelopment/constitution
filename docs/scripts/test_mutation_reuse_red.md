# test_mutation_reuse_red.sh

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

T057 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C07; **FR-006, FR-007,
SC-002**) for `gates/mutation_reuse.py`, the DEC-23 mutation-result cache.

It proves, *before* the tool exists:

- **(A)** the tool is genuinely absent today — a control needle, **measured, not assumed** (§11.4.6);
- **(B)** this file's own reference implementation of the DEC-23 cache-key formula
  `hash(patch || gate script || observed inputs || tool versions)` is **non-vacuous**: changing exactly one
  of the four key components really does change the reference digest, and leaving every component
  byte-identical really does leave it unchanged — proven by **real `sha256` computation** via
  `python3 hashlib`, never merely asserted (§11.4.273);
- **(C)** this file's own reference implementation of DEC-23's comment/whitespace normalisation rule (the
  trivial-equivalence mutant-dedup half) genuinely collapses two differently-formatted but
  semantically-identical scripts to the same digest, **and does not collapse two genuinely different
  scripts**.

Point (C)'s second half is the one that matters most: a normaliser that collapses everything trivially
satisfies "identical scripts collapse" while destroying the cache's correctness.

## Prerequisites

- `sh`, `python3` (`hashlib`).
- `fixtures/mutation_reuse/` — its `README.md` carries the contract, including a **"What this RED test does
  NOT cover"** section.
- `tests/lib/dec23_key_ref.py` — the reference key implementation used by the oracle.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_mutation_reuse_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held and **no** consumer-data section was skipped. |
| `1` | Any check failed. |
| `77` | **Every check held, but at least one consumer-data section was skipped** — "not a full PASS", `reason=topology_unsupported`. |

The verdict is emitted through the shared `fc_consumer_exit` helper (`tests/lib/consumer_section.sh`), which
is why the shape differs from the plain `[ "$FAIL" -eq 0 ]` suites:

```text
[ "$FAIL" -eq 0 ]  →  fc_consumer_exit 0  →  exit 0, or exit 77 when FC_CONSUMER_SECTIONS_SKIPPED > 0
[ "$FAIL" -ne 0 ]  →  fc_consumer_exit 1  →  exit 1
```

`fc_consumer_exit` also rejects a non-numeric argument with its own `exit 2` (the helper's usage guard, not
this suite's).

**Exit `77` is a house-wide convention outside C-001.** C-001's closed set is `0..4`; `77` is the shared
"partial PASS" status used by `fc_consumer_exit` and by `test_io_trace_build_map_r6_regression.sh`. A CI
caller that treats only `1` as failure will silently accept a run in which a whole section never executed.

## Internal behaviour

- **Reference implementations, not the tool.** Both the key formula and the normalisation rule are
  re-implemented in this file (and in `tests/lib/dec23_key_ref.py`) from DEC-23's wording, so the oracle does
  not depend on the not-yet-written `mutation_reuse.py` (§11.4.245).
- **Component-by-component non-vacuity.** Each of the four key components is varied in isolation; a formula
  that ignored one of them would produce an unchanged digest and fail.
- **Normalisation tested in both directions** — collapse for trivial differences, no-collapse for genuine
  differences.
- The file states the exact CLI surface the implementer must satisfy, including the store/lookup contract:
  put is `exit 0` with `PUT key=<hex64> verdict=<v>`; lookup by `--gate-script <path> --inputs
  <envelope.json>` is `exit 0` with `HIT` on a stored verdict, `exit 1` with `MISS key=<hex64>` otherwise, and
  **no other** code for those two paths.

## Edge cases

- **A vacuous reference formula.** If `hash()` ignored, say, the tool versions, the "change one component"
  checks would still pass for the other three — which is why all four are varied.
- **Over-eager normalisation.** Collapsing two genuinely different scripts is the failure the second half of
  (C) exists to catch; a normaliser that strips all comments *and* all identifiers would pass half of it.
- **Explicitly out of scope** (per the fixture README's own "What this RED test does NOT cover"): cache
  PURGE/eviction and the flake-ledger interaction (T-C09) are **not exercised** by these fixtures. Do not
  read a green run as covering them.
- **The tool does not exist yet.** A green run means the key formula and normalisation rule are sound, not
  that the cache works.

## Related scripts

- `docs/scripts/mutation_reuse.md` — the tool this baseline predicates.
- `docs/scripts/dec23_key_ref.md`, `docs/scripts/fc_common.md` — the reference-key helper and the shared
  emit/verdict layer.
- `docs/scripts/flake_ledger.md` — the flaky-gate ledger whose interaction is explicitly not covered here.
- `docs/scripts/consumer_section.md` — `fc_consumer_exit` and the `77` partial-PASS convention.
