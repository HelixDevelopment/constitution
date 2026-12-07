# meta_mutation.sh — §1.1 paired meta-test mutation for scheduled-work-engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:08:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Proves the scheduled-work-engine's test suite is not a bluff, in the narrowest possible way: it breaks
the **mark-done handler at the source layer**, asserts the tests then FAIL, restores the file, and
asserts they PASS again.

A suite that stays green under a broken handler is a §11.4 PASS-bluff — it is measuring something, but
not the behaviour it claims to measure. This script is the smallest experiment that distinguishes the
two.

## Prerequisites

`go`, and a checked-out engine at `scripts/scheduled-work-engine/` with
`internal/store/store.go` present. The script derives the engine directory from its own location.

## Usage examples

```bash
bash scripts/scheduled-work-engine/test/meta_mutation.sh
```

Exit `0` on PASS, `1` on FAIL (printed to stdout).

## Edge cases

**The mutation is in-place and the restore is on a trap.** `internal/store/store.go` is edited directly
and copied to a `.meta_backup` sibling first; a `trap` on `EXIT` restores it on **every** exit path,
including an interrupt. An in-place mutation runner that can leave the tree modified would corrupt
every subsequent run.

**A mutation that does not fail the suite is the finding.** The failure message says the suite stayed
green under a broken handler, which points at the tests rather than at the handler.

**The restore leg is asserted, not assumed.** The script re-runs the suite after restoring, so a restore
that silently half-worked is caught in the same run rather than at the next build.

**It mutates the source, not a copy.** That is deliberate here and safe only because the backup and the
trap make the window bounded: the point is to watch the *real* suite fail on the *real* tree.

## Internal behaviour

`cleanup()` restores from `$BACKUP` if the backup still exists and is invoked from the `EXIT` trap. The
script writes the broken handler, runs `go test` in the engine directory, requires a non-zero result,
restores, and runs the suite again requiring zero. Each step prints its verdict, and the script exits
`1` at the first violated expectation with the specific reason.

## Related scripts

`live_smoke.sh` (the sibling live-evidence run) · the engine's Go tests under
`scripts/scheduled-work-engine/` · `scripts/extensions/validate_bridge_mutation_test.sh` (the same
paired-mutation discipline applied to a shell validator).

## Last verified

2026-07-02.
