# test_flake_ledger_red.sh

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

T059 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C09; `research.md` DEC-15;
FR-007, FR-022) for `constitution/scripts/fastcycle/gates/flake_ledger.py`.

Task line (`tasks.md` T059, verbatim): *"RED test
constitution/scripts/fastcycle/tests/test_flake_ledger_red.sh (a planted 50/50 gate is flagged within 10 runs and
never cached; negative control: a deterministic gate is never flagged) (plan T-C09; FR-007, FR-022)"*.

It is written in **`#!/bin/sh`** (not bash), on purpose: the full-suite runner executes a `#!/bin/sh` test with
`sh`, and the sibling `consumer_required.sh` helper carries the scar from the first attempt (an empty `BASH_SOURCE`
under `dash` resolved the root to `/` and produced a **false** SKIP).

It proves four things **before** the implementation exists:

- **(A)** the tool is genuinely absent today — **control needle: measured, not assumed** (§11.4.6);
- **(B)** this file's own reference implementation of DEC-15's rule (a verdict differs across **≥ 2 of the last 10
  runs on an unchanged key**) is **non-vacuous**, proven against 3 fixture histories with a **real** computation
  (`python3`), including the exact **minority = 1 vs 2 boundary** the decision text's "≥ 2" turns on;
- **(C)** the two toy gate scripts under `fixtures/flake_ledger/_shared/` really are non-deterministic /
  deterministic when **actually executed 10 times each** — not merely claimed in a JSON fixture — so the premise
  about "a planted 50/50 gate" is proven real (§11.4.273);
- **(D)** once T-C09 lands, invoking the real tool through the **same** fixtures produces the STABLE/FLAKY
  classification, the cache-eligibility verdict and a quarantine entry that this file's reference computation
  **independently predicts**.

## Prerequisites

- A POSIX `sh` (the file runs under `bash` and `dash`), `python3`, `git`.
- `tests/fixtures/flake_ledger/` with the `_shared/` toy gates, and 3 fixture histories.
- **No** dedicated `specs/004-fast-dev-cycles/contracts/*.md` exists for T-C09 — confirmed by a real `find` of that
  directory inside Section A, not assumed. `plan.md`'s T-C09 section and `research.md`'s DEC-15 are the
  authoritative sources.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_flake_ledger_red.sh
```

No flags. The file takes no arguments and reads no environment configuration other than what the consumer-SKIP
helper uses.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every section held; `SUMMARY pass=N fail=0`. |
| `1` | At least one section failed; `SUMMARY pass=N fail=M`. |
| `77` | **SKIP** — a consumer-data section was skipped (`reason=topology_unsupported`); the run is **not a full PASS**. |
| `2` | `fc_consumer_exit` refused a non-numeric verdict argument (a bug in the test itself). |

`77` is emitted by `fc_consumer_exit`, which exits `rc` when the test failed (a FAIL is **never** turned into a
SKIP), exits `77` when the test passed *and* at least one consumer-data section was skipped, and exits `0` only on a
clean full pass. `77` is **outside the C-001 code set** — it is this repo's `topology_unsupported` convention,
deliberately chosen so a SKIP cannot be mistaken for a PASS or for a finding. There is **no `3`/`4`**: this file
cannot self-report an unsound measurement.

## Internal behaviour

- **Section A** measures the tool's absence and prints the `find` result — the needle. Without it, "the tool is not
  there" would be an assumption that quietly becomes false the moment T-C09 lands, turning the whole RED test into
  a false PASS.
- **Section B** runs a **real `python3` computation** over 3 fixture histories, not a restatement of the rule. The
  boundary case is the point: a history where the minority verdict appears exactly **once** in the last 10 must be
  STABLE, and exactly **twice** must be FLAKY. A test that only asserted "the 50/50 gate is flagged" would pass a
  reference implementation that used `≥ 1`.
- **Section C** **executes** `gate_deterministic.sh` 10 times on the same unchanged input and requires all 10 to
  exit 0, and executes the 50/50 gate 10 times expecting a genuine split. The recorded failure message is explicit
  about what a violation means: *"the negative-control fixture's premise is false"* — the fixture, not the tool,
  would be broken.
- **Section D** drives the real tool through the same fixtures and compares its STABLE/FLAKY classification, its
  cache-eligibility verdict and its quarantine entry against the reference computation from Section B. The
  reference implementation is **independent** of the tool (it lives in this file), so agreement is evidence rather
  than tautology.
- The header reproduces the tool's **wire contract** as data: `record` exits `0` with `RECORDED gate=<id>
  key=<key> verdict=<v> history_len=<n>`; `classify` exits `0` with a first line `STABLE gate=<id>` or exits `1`
  with a first line `FLAKY gate=<id> quarantined=true`; the cache check exits `0` when cache-eligible and `1` with
  `EXCLUDED gate=<id> reason=flaky`; the list subcommand exits `0` with one id per line, possibly empty.

## Edge cases

- **`cached`'s polarity is inverted relative to intuition**: exit `0` means *cache-eligible*, exit `1` means
  *excluded*. A caller that reads `0` as "blocked" inverts the mechanism, and one that reads `1` as a tool error
  reports quarantined gates as instrument failures.
- The header states honestly what the test does **not** cover, and the file's final line points the reader at that
  section (`'What this RED test does NOT cover'`) — so the limitation is referenced from the code path, not left in
  a comment nobody reads.
- Section C's 10 live executions are the §11.4.273 discipline: a JSON fixture claiming "50/50" is a claim; ten real
  runs are a measurement. A gate that happens to come out 10/0 in one run would fail Section C even though nothing
  is wrong with the tool under test — the practical risk is a gate with a very low flip probability.
- The `≥ 2` boundary is the decision text's threshold, not this file's invention; changing DEC-15 changes the
  fixtures, and the boundary row is where the two must be kept in step.

## Related scripts

- `scripts/fastcycle/gates/flake_ledger.py` — the tool this RED test targets (absent when it was written).
- `scripts/fastcycle/tests/fixtures/flake_ledger/` — the 3 fixture histories and the `_shared/` toy gates.
- `scripts/fastcycle/tests/lib/consumer_section.sh` — supplies `fc_consumer_section` / `fc_consumer_exit` and the
  `exit 77` SKIP.
- `scripts/fastcycle/gates/flake_ledger.py` — its `cached` subcommand is the polarity risk above.
- `scripts/fastcycle/gates/verdict_cache.py` — the cache the eligibility verdict gates.
