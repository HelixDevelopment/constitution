# test_triple_harness_red.sh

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

T009 RED test (spec 004-fast-dev-cycles, C-005, FR-022, SC-003) for `tests/lib/triple_harness.sh` — the shared
self-validation harness that several suites in this directory drive their fixtures through. It was written
while the harness was absent (it lands at T010) and is designed to flip GREEN unedited.

**UNCONFIRMED by contract:** the contracts leave the harness CLI unspecified, so the literal shape is chosen
here and is therefore binding on T010 unless an evidenced deviation is recorded:

```text
triple_harness.sh --tool <exe> --fixtures <dir>
```

`<dir>` holds `golden-good/`, `golden-bad/` and `negative-control/`, each with an `input` file; the harness runs
`<exe> <input>` per fixture with expected rc `0`, non-zero, and `0`; stdout is one JSON object per fixture
(`{"fixture","class","expected","actual","ok"}`); exit `0` only if all three are as expected, else `1` (`2` if
the harness cannot run).

## Prerequisites

- `sh`, `bash` (some fixtures use bash-only syntax), `timeout` and `sed`.
- `fixtures/triple_harness/stub_tool.sh` and the fixture class directories.
- `FC_TEST_FAILFAST`, when set, stops at the first failure.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_triple_harness_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held (`exit "$fail"` with 0). |
| `1` | Any case failed (`RED: T009 failing`). |

The harness's statuses, which this suite asserts and which every other consumer depends on:

| Harness status | Meaning |
| --- | --- |
| `0` | all three classes behaved as expected |
| `1` | a scored mismatch (e.g. golden-bad exited 0) |
| `2` | the harness cannot run: bad `--tool`, missing `timeout`, unusable `TMPDIR`, or a **tool error** on golden-good/negative-control |

## Internal behaviour

- `run <class>` invokes the harness with `--tool` and `--fixtures`, wrapped in `timeout -k 1 20`.
- The RED path prints `RED: harness absent: …` and sets the failure flag, so the file is useful before T010
  exists.
- **R3-F1:** a dangling flag (a flag with no value) must exit `2` promptly and never loop — the `timeout` bound
  exists to catch a hang, and `124` is explicitly the hang signal.
- **R4-F5 (MYM):** a tool ERROR on golden-good or negative-control is exit `2`, never a scored mismatch (`1`).
  That distinction is the whole anti-misfire design: a broken tool must not be recorded as "the assertion
  failed".
- **R4-F2:** the tool call is bounded by `FASTCYCLE_TOOL_TIMEOUT`; a hang yields exit `2` promptly with no
  orphaned child.
- A tool that exits `124` or `137` **by itself** is still a tool error (exit `2`), reported as timed out/killed —
  the harness does not accept a tool's own timeout status as a scored result.
- The stub tool used by the fixtures honours a `say=` / `rc=` pair read from its `input` file, so each class's
  behaviour is data-driven rather than hardcoded.

## Edge cases

- `timeout(1)` absence is detected and named (exit `2`), but only shell builtins run before that check — so an
  earlier failure in a `timeout`-less environment can mask the specific message.
- The harness's stdout contract (one JSON object per fixture) is asserted only loosely by this suite; a consumer
  parsing those objects should not assume stable key order.
- Because the CLI shape is DEFINED here rather than contracted, a T010 implementation with a different flag name
  would fail this suite for a naming reason alone.

## Related scripts

- `lib/triple_harness.sh` — the harness under test.
- `test_sibling_search_check_red.sh` — a consumer that drives its five fixtures through this harness.
- `run_all.sh` — executes this suite.
