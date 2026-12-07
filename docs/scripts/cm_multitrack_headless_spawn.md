# cm_multitrack_headless_spawn.sh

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
- [What it checks (six required tokens in `multitrack_sessions.sh`)](#what-it-checks-six-required-tokens-in-multitrack_sessionssh)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-HEADLESS-SPAWN` for **§11.4.187(1)(2)** (automatic multi-track ruler orchestration).

§11.4.187(1) mandates that per-track workers launch through native headless
`claude -p --output-format stream-json --verbose`, that the worker's `session_id` is captured from the
FIRST `init` event (never invented), and that success/failure is read from the terminal event's
`result.is_error` field — **never** from the process exit code, because "a CLI can exit non-zero on a
successful `result`, or zero on a failed one — exit-code-as-success-signal is a §11.4.6 guess".
§11.4.187(2) adds the auth-precedence half: every spawn `unset`s any ambient `ANTHROPIC_API_KEY` so a
"subscription" worker cannot silently land on pay-per-token billing.

## Prerequisites
bash, POSIX `grep`. No network, no tokens, no device. Parses clean under `bash -n`.

## Usage
```
scripts/gates/cm_multitrack_headless_spawn.sh [--engine-dir <dir>] [--quiet]
```
`--engine-dir` defaults to `$MULTITRACK_ENGINE_DIR`, else the sibling `../multitrack` resolved from the
gate's own location — so the gate is project-agnostic (§11.4.28) and needs no consumer path.

## What it checks (six required tokens in `multitrack_sessions.sh`)
1. `stream-json` — the headless invocation shape that makes an `init` event observable at all.
2. `--verbose` — the flag the stream-json contract requires.
3. `session_id` — the captured id (the resume key the ruler re-binds a track to).
4. `is_error` — the ONLY success signal the anchor permits.
5. `--resume` — continuation by captured id, from the same cwd/env.
6. `unset ANTHROPIC_API_KEY` — the §11.4.196 precedence trap.

Before any PASS the gate proves it can SEE, through the same `grep -F` path, a token known present
(the file's own shebang). An instrument that cannot see reports `VERDICT: BLIND` (exit 2), never PASS.

## Edge cases
- Engine directory missing, launcher unreadable, or an empty/needle-less launcher → **BLIND (exit 2)**.
  Never PASS: "could not verify" and "verified" are different states (§11.4.201).
- A launcher that keeps every token but also reads `$?` as success is **not** caught — see the boundary.
- A benign edit (a comment) still PASSes; the gate is not a reject-everything instrument.

## Internal behaviour
Six fixed-string checks plus the needle, then one summary line and a machine-parseable
`VERDICT: PASS|FAIL|BLIND` line. Read-only; no temporary files; no side-effects.

## Honest boundary
The gate asserts the CONTRACT IS EXPRESSED in the launcher. It does **not** spawn a real headless worker
(that needs live tokens — the operator-scheduled live acceptance window §11.4.187 names), and it does not
prove the launcher's control flow computes success correctly. The behavioural proof is the launcher's own
polarity test in `scripts/multitrack/`; this gate does not replace it. What it does catch is the
regression that matters: a launcher edited back to exit-code success loses its `is_error` read and FAILs.

## Related scripts
- `scripts/gates/cm_multitrack_headless_spawn_mutation_test.sh` — §1.1 pair (7 cases: 4 mutants caught).
- `scripts/gates/cm_multitrack_engine_in_constitution.sh` — the sibling engine-presence/decoupling gate.
- `scripts/multitrack/multitrack_sessions.sh` — the launcher under test.

## Last verified
2026-12-06T21:31:49Z — gate PASS on this tree, mutation test 7/7 PASS.
