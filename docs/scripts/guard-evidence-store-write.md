# guard-evidence-store-write — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:22:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Sharp edges](#sharp-edges)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/guard-evidence-store-write.sh` (144 lines).
Tests: `constitution/scripts/hooks/test_guard_evidence_store_write.sh`.

## Overview

A `PreToolUse` guard implementing layer 1 of §11.4.240 (producer ≠ verifier) for the evidence /
verdict store: a **producer** may not write the store directly (spec 002, FR-031 / FR-008).

The script opens by stating what it is *not*, and that statement is the most valuable thing in the
file (lines 10-31). It is best-effort prevention, layered **under** the reader-side detection in
`scripts/lib/critical_blocker_gate.sh`. The measured bypass is named rather than implied away: a
`Write`/`Edit` matcher sees `Write` and `Edit` tool calls, and **one level of indirection defeats it
entirely** — a Bash append (`printf … >> store`), a helper script, a symlink, or an editor invoked
through a shell present as none of those. Research D-3 measured a forged satisfy row written with a
single plain `>>` and accepted with `rc=0`.

That is why the guarantee lives in the **reader**: the reader checks authorship on every read, so a
forged row is caught no matter how it was written. The test suite **asserts the bypass still
succeeds**, so the coverage claim is a measured fact rather than a hope.

## Prerequisites

- `bash`, `jq`.
- A session-id → role registry the hook can read. Without it the hook cannot tell a producer from a
  verifier — see the fail-closed rule below.
- Registered as a `PreToolUse` hook **in addition to** the reader-side gate, never instead of it.

## Usage

The harness invokes it. PreToolUse JSON on stdin.

## Exit codes / failure contract

| Status | Condition |
| --- | --- |
| `2` | BLOCK — a `Write`/`Edit`/`MultiEdit`/`NotebookEdit` whose target is in the evidence-store path class **and** whose harness-supplied session id is recorded as a producer |
| `0` | ALLOW — a non-producer session, a path outside the class, or a non-matching tool |
| `2` | **FAIL CLOSED** when the registry cannot be read: with no way to establish the session's role the hook refuses (lines 41-46) |

The fail-closed branch is the load-bearing one. A guard that cannot resolve the input and defaults
to allow is the "guard that cannot fail" defect: it reports protection it cannot provide.

## Edge cases

- A session id the registry does not know is not the same as a producer session; the hook's rule is
  applied to what it can prove, and the unresolvable case is refused rather than assumed either way.
- A target path outside the evidence-store class short-circuits to `exit 0` (line 126) before any
  registry read, so a normal file edit never depends on registry availability.
- An empty target exits 0 (line 116).

## Internal behaviour

Parse the payload → take the target path and session id → classify the path against the store class
→ look the session up in the registry → allow or block. The last statement is the block path
(line 131); every allow path returns earlier.

## Sharp edges

- Do not read this hook as the enforcement boundary. Deleting the reader-side check because "the
  hook blocks writes" would re-open the measured `>>` bypass while leaving a green test suite.
- The hook's own documented bypass is a **stated limit**, not a defect to be "fixed" by adding more
  text matching — the class of bypass (indirection) is unbounded in a text scan.

## Related scripts

- [`test_guard_evidence_store_write`](test_guard_evidence_store_write.md) — pins the block, the
  allows, and the still-succeeding bypass.
- `scripts/lib/critical_blocker_gate.sh` — the reader-side authorship check (the real guarantee).
- [`guard-forbidden-commands`](guard-forbidden-commands.md), [`guard-destructive-paths`](guard-destructive-paths.md)
  — the sibling PreToolUse guards.

## Last verified date

2026-12-05 — the honest-limits block, the block/allow conditions and the fail-closed rule read at
this revision. Not executed.
