# execution_record.sh — the flight recorder for executed commands, and its reconciler

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:38:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The field set (FR-045)](#the-field-set-fr-045)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) implementing the execution **recorder** and its **reconciler** (T336a,
spec 002; FR-045/FR-046/FR-047).

**Why a recorder exists at all**, in the header's own words: a `command` field on an evidence row is a
*claim* about something that happened. Nothing about the claim is checkable unless something **independent
of the claimant** wrote down what actually ran. This file is that something — the §11.4.249 flight recorder
for executed commands. The gate then **reconciles** the claim against the record automatically, at the seam;
a claim naming a command the recorder never saw is refused with `command_NOT_IN_RECORDER`.

## The field set (FR-045)

All required **together** once *any* of them is present:

| Field | Meaning |
| --- | --- |
| `ts` | ISO-8601 UTC of the invocation |
| `cwd` | working directory the command ran in |
| `argv` | canonically serialised argument vector |
| `exit_status` | the real integer status — **never defaulted** (T119/FR-003) |
| `duration_ms` | wall-clock milliseconds |
| `stdout_digest` / `stderr_digest` | `sha256` of the **full** stream, **before** truncation |
| `stdout_bytes` / `stderr_bytes` | full byte count before truncation |
| `stream_ref` | directory holding the captured streams, **outside version control** |
| `stream_truncated` | `true`/`false` — **stated**, never inferred from a size |
| `stream_redacted` | `true`/`false` — **stated**, never inferred from content |

Two of these carry the design:

- **Digest before truncation.** A digest computed *after* truncation certifies the truncated copy, so a
  reader comparing it to the file on disk is comparing the wrong thing. This is the same class as
  `chain_control_needle.sh`'s "the path is part of the instrument".
- **`exit_status` never defaulted.** An absent status must not become `0`; that is the T119 defect and the
  repository's single most expensive failure shape.

## Consumed by

- the §11.4.262 evidence gates that reconcile a claimed command against the recorder;
- `cm_gate_env_reads_allowlisted_mutation_test.sh` mutant `F1`, which makes this library re-trust the ambient
  `XR_SELF_PATH` and requires the `tests/gates/` dash test to fail.

## What a wrong result means

1. **A defaulted `exit_status`** — a failed command is recorded as successful, and every reconciliation
   downstream agrees with the falsehood.
2. **A post-truncation digest** — the record certifies a truncated stream. A reader comparing it to the real
   capture sees a mismatch and concludes the evidence was tampered with, when the record was simply computed
   in the wrong order.
3. **`stream_ref` inside version control** — captured streams get committed, which is both a §11.4.30
   build-artifact violation and, when the stream contains a credential, a §11.4.10 leak.

## Related scripts

- `scripts/gates/lib/gate_mutation_harness.sh` — the sibling shared harness; both assert an untouched tracked
  file via `sha256`.
- `scripts/gates/lib/chain_control_needle.sh` — the same "path is part of the instrument" discipline applied
  to absence rather than to execution.
- `Constitution.md` §11.4.249, §11.4.262, §11.4.30, §11.4.10, §11.4.6.

## Last verified

2026-12-05T05:38:00Z — read directly from `scripts/gates/lib/execution_record.sh` (lines 1–32). Not executed here.
