# tests/context/fixtures/live_ab_signal_driver.py — child process of the signal cases of the WP8 harness suite

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Runs `RealRunner` of `scripts/context/live_ab.py` against a FIXTURE child script (never a real claude, kimi, pi or opencode, never the live flag), so that the cases of `live_ab_cases.py` can send SIGINT, SIGTERM, SIGHUP or SIGKILL to this process and then look at what is left of the child, its token-bearing environment and a setsid grandchild. Evidence class: gate-logic fixture.

## Prerequisites
`python3` (stdlib only); the work directory holds `limits.json` and `bin/claude`, both written by the case.

## Usage examples
```bash
python3 -I tests/context/fixtures/live_ab_signal_driver.py scripts/context/live_ab.py WORKDIR hang
```
Modes: `hang` (a child and a setsid grandchild sleep), `exc` (KeyboardInterrupt inside the communicate call), `atexit` (interpreter exit while a run is active), `bg` (the child ends normally and a setsid descendant stays).

## Output and exit codes
Prints `returned <rc>` or `interrupted`; the exit code is 128 plus the signal number when a handler ended the process.

## Edge cases
Not a test entry point (manifest class `fixture`). The fixture token is a canary string, not a credential.

## Related scripts
[live_ab_cases](live_ab_cases.md), [test_live_ab](test_live_ab.md).

## Last verified
2026-12-27: written with the round-4 fix of the WP8 harness (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made.
