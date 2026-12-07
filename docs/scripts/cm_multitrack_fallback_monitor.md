# cm_multitrack_fallback_monitor.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:31:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it checks (4 tokens in `multitrack_fallback_monitor.sh`)](#what-it-checks-4-tokens-in-multitrack_fallback_monitorsh)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-FALLBACK-MONITOR` for **§11.4.187(2)** / **§11.4.196(B)**.

A captured rate-limit signature must be recognised, the affected track REBOUND onto the next healthy
alias, and — when every alias is cooled — the track bounded-parked (§11.4.101) instead of hanging.
The signature has TWO real shapes: the interactive camelCase `"apiErrorStatus":429` and the headless
snake_case `"api_error_status":429`. A camelCase-only matcher matched NO real headless line (measured
2026-07-12) and the engine default never fired; `:429` is the substring common to both.

## Prerequisites
bash, POSIX `grep`. Read-only; no network, no tokens.

## Usage
```
scripts/gates/cm_multitrack_fallback_monitor.sh [--engine-dir <dir>] [--quiet]
```

## What it checks (4 tokens in `multitrack_fallback_monitor.sh`)
`:429` (shape-common signature), `weekly` and `session` (the distinct reason classes with their
different operational-again windows), `rebind` (the recovery path is code, not prose). A control needle
(the file's shebang, found through the same read path) must be visible before any PASS.

## Edge cases
- Engine or monitor missing / empty → **BLIND (exit 2)**, never PASS.
- A benign comment edit still PASSes (control case in the mutation test).
- The `subscription` class is **not** asserted: the monitor does not express it in words today, and
  asserting it would be a false FAIL (§11.4.201(1)). This is a recorded honest gap, not a hidden one.

## Internal behaviour
Four fixed-string checks + needle, then a `VERDICT:` line callers parse. Read-only, no temp files.

## Honest boundary
Static over the engine file: it proves detection + class split + rebind are EXPRESSED, not that they fire
on a live 429 (that needs live tokens). The behavioural proof is
`scripts/multitrack/test_multitrack_native_first_fallback.sh` (RED mode reproduces the defect; exit 0 only
when the reproduction holds) — this gate does not replace it.

## Related scripts
- `scripts/gates/cm_multitrack_fallback_monitor_mutation_test.sh` — §1.1 pair (8 cases: 4 mutants caught).
- `scripts/multitrack/multitrack_fallback_monitor.sh` — the monitor under test.

## Last verified
2026-12-06T21:31:49Z — gate PASS, mutation test 8/8 PASS.
