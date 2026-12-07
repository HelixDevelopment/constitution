# test_io_trace_red.sh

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

T052 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C02; **FR-005, FR-007**)
for `gates/io_trace.sh`.

This is a two-sided RED test, which is what makes it worth reading. It asserts three things:

- **(A) The tool is genuinely absent today** — a control needle, *measured, not assumed* (§11.4.6):
  `constitution/scripts/fastcycle/gates/` is confirmed to hold nothing but `.gitkeep`. A RED test that
  passes because the tool is missing, without proving it is missing, would be indistinguishable from a RED
  test whose fixture is mis-pointed.
- **(B) The mechanism the real tool will rely on works** — `strace -f -e trace=openat,stat,execve` is
  genuinely available on this host and genuinely produces parseable per-syscall path output, proven by a
  **real** `strace` invocation against a real toy script in Section B. The header quotes §11.4.273 at itself
  here: *"the path is part of the instrument"* — availability is never assumed.
- **(C) Once T-C02 lands**, the real tool driven through the **same three fixtures** under
  `fixtures/io_trace/` must produce the outcome each scenario's `expected.json` predicts.

## Prerequisites

- `sh`, `python3`, `strace` with `-f`.
- `fixtures/io_trace/` — its `README.md` is the authoritative CLI contract, following the house precedent
  of `fixtures/verdict_cache/README.md` and `fixtures/dispatch_stamp/`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_red.sh
```

```bash
# Section A's control needle, standalone
ls -A scripts/fastcycle/gates/
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All sections held — `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Any FAIL. |

No `2`/`3`/`4`. Note a subtlety that matters for reading a RED run: section (A) *expects the tool to be
absent*, so before T-C02 lands the suite can pass section (A) and still run sections (B) and (C) against
fixtures. A green run pre-implementation means "the mechanism is sound and the fixtures are shaped
correctly", not "the tool works".

## Internal behaviour

The three fixtures are the named oracle set from the task line, verbatim:

| Fixture | Role |
| --- | --- |
| `control needle` | A gate known to read `CLAUDE.md` lists it. |
| `golden-bad` | A read through a **dynamically built path** must record the **resolved** path. |
| `negative control` (the CT-5 addition) | A gate reading only its own script directory yields exactly that read set and **PASSes**. |

The CT-5 negative control is the addition that stops the suite from being satisfiable by a tool that
over-reports: a gate that reads nothing outside its own directory must produce exactly one directory's worth
of reads, so "record everything you can see" fails as surely as "record nothing".

Each scenario compares the tool's outcome against its `expected.json`, so the oracle is a file the implementer
cannot silently reinterpret.

The header records the assumed CLI contract as **`UNCONFIRMED` by the plan itself and DEFINED here**,
binding-if-adopted on the implementer — the same pattern as `test_host_guard_red.sh`. Both files are
therefore specification as well as test.

## Edge cases

- **`strace` present but unable to attach** (e.g. a container without `CAP_SYS_PTRACE` / `ptrace_scope`).
  Section (B) is a genuine invocation, so this fails honestly instead of skipping — the mechanism claim is
  the whole point of the section.
- **A gate reading a dynamically built path.** The assertion is on the *resolved* path, so a tool that
  records the source-text expression rather than the runtime path fails — that is the golden-bad case.
- **Fixtures run before and after implementation.** The same fixtures are used in both states; there is no
  separate "post-implementation" fixture set to drift out of sync.
- **UNCONFIRMED:** whether the plan will adopt the CLI contract this file defines. The file states the risk
  itself rather than pretending the contract is settled.

## Related scripts

- `docs/scripts/io_trace.md` — the tool this test predicates.
- `docs/scripts/io_trace_parse.md` — the parser whose syscall set this suite's Section B pins.
- `docs/scripts/test_io_trace_fork_cwd_and_faccessat_r2_regression.md` — Round 2 follow-up where the fork
  cwd and `faccessat` gaps were found.
- `docs/scripts/io_trace_build_map.md` — the consumer of the recorded read set.
