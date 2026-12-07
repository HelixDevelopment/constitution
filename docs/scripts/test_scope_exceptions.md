# test_scope_exceptions — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:19:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The two-directional requirement](#the-two-directional-requirement)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_scope_exceptions.py` (269 lines).
Tests under test: the scope-exceptions mechanism in `codegraph_safe_helper.py`'s `cmd_scope`.

## Overview

Executing tests for the **scope-exceptions** mechanism. The RED case, from the docstring:

> absent an exceptions file, a known-legitimate file whose basename merely **CONTAINS** the substring
> "secret" (e.g. a secret-SCANNING tool, an AOSP crypto-HAL source file) still FAILs the
> `secret_named`/`secrets_dir` scope classes exactly as the baseline

That is the defect class in one sentence: a **carrier** match. A tool that *scans* for secrets, or a
HAL source file whose name contains `secret`, is refused from the index because its name looks like a
credential file. The index then silently lacks the very code most likely to need searching.

## Prerequisites

- `python3`; the helper and a fixture tree with the offending basenames.

## Usage

```sh
python3 test_scope_exceptions.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| non-zero | at least one disagreed |

## The two-directional requirement

1. **RED**: without an exceptions file, the legitimate file still fails — so the mechanism is not
   silently always-on.
2. **GREEN**: with the exceptions file, that specific file passes while a **genuine** credential file
   still fails.

Direction 2 is the one that matters in production. An exceptions mechanism that exempts by directory,
by glob, or by a broadened pattern turns the secret gate off; the case must show a real credential file
still refused after the exception is applied.

## Edge cases

- An exception must be **scoped to the exact path**, not to the class: "exempt everything named
  `*secret*`" is how the gate dies.
- The exceptions file is **consumer data** — a project supplies it; the tool must not ship a default
  that exempts anything.
- The zero-result cases are control-needled (§11.4.273): the suite proves the enumeration can see a
  known file before asserting a class is empty.
- Fixtures only; a real project's scope is checked by the guard, not here.

## Related scripts

- [`test_scope_exceptions_mutations`](test_scope_exceptions_mutations.md) — the paired mutation proof.
- [`test_scope_cases`](t_scope_cases.md) — the broader scope behaviour suite.
- `codegraph_safe_helper.py` — the implementation (`load_exceptions`, `cmd_scope`).

## Last verified date

2026-12-05 — the whole file's docstring and the RED case read at this revision. Not executed.
