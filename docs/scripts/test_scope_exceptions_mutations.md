# test_scope_exceptions_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:21:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The guarantees a mutant must attack](#the-guarantees-a-mutant-must-attack)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_scope_exceptions_mutations.sh` (56 lines).
Tests under test: the `load_exceptions` / `cmd_scope` mechanism in `codegraph_safe_helper.py`, via
[`test_scope_exceptions`](test_scope_exceptions.md).

## Overview

The paired §1.1 mutation harness for the scope-exceptions mechanism: "prove every safety guarantee of
the scope-exceptions mechanism is [load-bearing]".

## Prerequisites

- `bash`, `python3`; the helper and its suite.

## Usage

```sh
bash scripts/codegraph/tests/test_scope_exceptions_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| non-zero | a survivor |

## The guarantees a mutant must attack

An exceptions mechanism has four, and each is a distinct hole:

1. **exact-path scoping** — a mutant that widens the match to a directory or a glob class;
2. **the exception does not disable the class** — a mutant that skips the secret check entirely when any
   exception exists;
3. **the exceptions file is required to opt in** — a mutant that treats a missing file as "exempt all";
4. **a genuine credential file still fails** — the case that catches all three of the above.

Guarantee 4 is the one without which the mechanism is a security regression, and it is why the oracle
contains a golden-bad fixture alongside the golden-good one.

## Edge cases

- The helper is a large file; anchors must be unique or the mutation lands in the wrong branch.
- A mutant that makes the module unimportable is a false kill.
- Mutations run against a copy; the tracked helper is what the project indexes through.

## Related scripts

- [`test_scope_exceptions`](test_scope_exceptions.md) — the oracle.
- [`test_scope_mutations`](t_scope_mutations.md) — the broader scope-tooling proof.
- `codegraph_safe_helper.py` — the implementation.

## Last verified date

2026-12-05 — the whole file (56 lines) header read at this revision. Not executed.
