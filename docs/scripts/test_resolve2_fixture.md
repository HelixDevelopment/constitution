# test_resolve2_fixture — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why "ONLY through the bridge" is the whole fixture](#why-only-through-the-bridge-is-the-whole-fixture)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_resolve2_fixture.py` (52 lines).
Used by: [`test_resolve2`](test_resolve2.md).

## Overview

"`test_resolve2_fixture.py <dir> <n_java_methods>` — Swift→ObjC bridge fixture for runner patch
resolve2."

The design property, from the docstring: "a tiny project in which Swift call sites can **ONLY** resolve
through the swift-objc-bridge framework resolver (no Swift definitions of the callee)".

## Prerequisites

- `python3`.

## Usage

```sh
python3 test_resolve2_fixture.py <dir> <n_java_methods>
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | fixture generated |
| non-zero | could not write — the dependent suite must fail, not skip |

## Why "ONLY through the bridge" is the whole fixture

The patch under test stops the resolver from materializing the bridge. If any call site could resolve
locally, that site would resolve without the bridge, the suite would observe no materialization, and it
would report a pass **before the patch was ever applied** — a RED test that is not red. The fixture's
only job is to make the bridge path unavoidable.

`n_java_methods` is the lever: it controls how many bridge-backed methods exist, so the case can show
that the effect scales with the bridge surface rather than being a single lucky hit.

## Edge cases

- Determinism: the same argument must produce byte-identical content (§11.4.50).
- Object and method names must be generated rather than random, or two runs cannot be compared.
- The fixture is small on purpose — it must build and resolve in seconds so the mutation harness can
  rebuild the runner per mutant.
- Generate under the caller's directory; never into a real project tree.

## Related scripts

- [`test_resolve2`](test_resolve2.md) — the oracle.
- [`test_resolve2_mutate`](test_resolve2_mutate.md) — the mutant table.
- [`test_resolve1_fixture`](test_resolve1_fixture.md) — the sibling fixture pattern.

## Last verified date

2026-12-05 — the whole file (52 lines) docstring read at this revision. Not executed.
