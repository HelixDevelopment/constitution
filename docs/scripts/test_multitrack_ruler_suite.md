# test_multitrack_ruler_suite.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.116 / §11.4.5 / §11.4.69 / §11.4.107
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_ruler_suite.sh`

## Overview

The **test-suite aggregator** for the ruler bridge. It auto-enumerates every
`test_multitrack_*.sh` under `constitution/scripts/multitrack/` and under
`device/rockchip/rk3588/tests/`, runs each at `RED_MODE=0` (the GREEN-guard
polarity), and emits a real-time append-only JSONL verdict stream — one line per
test: name, verdict, evidence path, exit code — plus a plain-text summary.

That stream is the single source of truth for "is the ruler-bridge roster green
right now". It is also the §11.4.116 runtime-signature dependency of the
`CM-MULTITRACK-HELIXQA-COVERAGE` gate, which asserts this script exists, is
executable, parses clean and emits JSONL — it does **not** run it (too heavy for a
pre-build sweep).

## Prerequisites

- POSIX `sh` and whatever the discovered tests need.
- No hardcoded roster: whatever exists on disk at run time is what gets tested, so
  a newly added `test_multitrack_*.sh` is picked up with no registration step.
- The device roster directory is silently skipped when a consumer has no
  `device/` tree, so a bare constitution consumer runs cleanly with roster (1)
  alone.

## Usage

```text
sh test_multitrack_ruler_suite.sh [--json <path>] [--timeout <secs>]
```

Environment overrides (no flag needed): `MTRS_EVIDENCE_DIR` (default
`<repo>/qa-results/multitrack/rb11_suite_<ts>-<pid>/`) and `MTRS_TIMEOUT` (per-test
timeout, default 200 s).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | no discovered test FAILed and at least one PASSed |
| `1` | at least one test FAILed |
| `77` | every discovered test SKIPped |
| `2` | self-locate failure, evidence-dir creation failure, or ZERO tests discovered |

`2` on "zero tests discovered" is deliberate: an aggregator that finds nothing
must not report success.

## Edge cases and failure modes

- **A member's exit 77 counts as SKIP, never as FAIL** — so an all-SKIP run is
  77, not 0. A CI lane that treats 77 as success is misreading it.
- **Every verdict line cites a real, non-empty on-disk evidence path** (that
  invocation's captured stdout+stderr). A PASS with no evidence path, or one
  pointing at a 0-byte file, is a §11.4 bluff this script refuses to emit.
- The aggregator does not pass `--`-style flags through to members; members are
  run with their own defaults, i.e. `RED_MODE=0`.

## Related scripts

- [`test_ruler_suite_discovery.sh`](test_ruler_suite_discovery.md) — the
  aggregator's own meta-test (deliberately NOT named `test_multitrack_*` so the
  aggregator never re-runs it).
- The members: [`test_multitrack_bootstrap.sh`](test_multitrack_bootstrap.md),
  [`test_multitrack_monday_dryrun.sh`](test_multitrack_monday_dryrun.md),
  [`test_multitrack_supervisor.sh`](test_multitrack_supervisor.md), and their
  siblings.

## Last verified

2026-12-04 — the enumeration roots, the four exit codes and the evidence-path rule
re-read from the working tree.
