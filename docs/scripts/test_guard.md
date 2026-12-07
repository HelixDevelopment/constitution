# test_guard — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:06:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Case classes](#case-classes)
- [Why the carrier cases are load-bearing here](#why-the-carrier-cases-are-load-bearing-here)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_guard.sh` (92 lines).
Tests under test: [`codegraph_guard`](../codegraph_guard.md) — the future gate
`CM-CODEGRAPH-SAFE-INDEX-PATH`.

## Overview

Golden-true / golden-false-with-carrier fixtures (§11.4.201) for the mechanical gate that forbids
direct stock `codegraph init|index|sync` invocations — the ones that bypass the single writer entry.

The `-with-carrier` half is the point: a command that merely **mentions** `codegraph` (a grep, an echo,
a comment, a documentation line, a `--help`) must be allowed. A gate that matches the substring would
refuse the project's own documentation and every search for the tool's name.

## Prerequisites

- `bash`, `jq`; the guard as a sibling.

## Usage

```sh
bash scripts/codegraph/tests/test_guard.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every fixture matched |
| `1` | at least one disagreed |

## Case classes

| Class | Expected |
| --- | --- |
| `codegraph index` / `init` / `sync` invoked directly | BLOCK |
| the same through the sanctioned wrapper | ALLOW |
| a carrier (grep/echo/comment/`--help`/docs mention) | ALLOW |
| a non-`codegraph` command | ALLOW |

## Why the carrier cases are load-bearing here

The forbidden shape (`codegraph index`) is a substring of legitimate text in this very repository: the
guides, the CHANGELOG, the guard's own tests, and any `grep codegraph`. Without explicit carrier
cases, tightening the pattern to catch one more invocation form silently starts refusing the
repository's own content — and the usual fix, an allowlist, then hides a real violation.

## Edge cases

- The guard is a **future** gate per its header; the tests exist first (TDD, §11.4.224) so the gate
  cannot be shaped to whatever the code happened to do.
- Any script that can write the index must be visible to this gate. When a new entry point is added,
  a case here is how it stays visible.
- Fixtures never invoke a real index: they assert the decision, not the write.

## Internal behaviour

Per case: build a payload/command, run the guard, compare the verdict against the expectation, report.

## Related scripts

- [`codegraph_guard`](../codegraph_guard.md) — the gate.
- [`codegraph_safe`](../codegraph_safe.md) — the sanctioned entry the gate routes to.
- [`test_unit_safe`](test_unit_safe.md) — the launcher's own branch tests.

## Last verified date

2026-12-05 — the whole file (92 lines) header and case classes read at this revision. Not executed.
