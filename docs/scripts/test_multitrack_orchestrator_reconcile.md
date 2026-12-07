# test_multitrack_orchestrator_reconcile.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [How the RED avoids the "redpin" trap](#how-the-red-avoids-the-redpin-trap)
- [What GREEN asserts](#what-green-asserts)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.292(E) / §11.4.50 / §11.4.135
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_orchestrator_reconcile.sh`

## Overview

Permanent regression guard for a **gawk built-in name collision**. The
`cmd_reconcile` awk program used the scalar `exp` (built from the JSON key
`expires`); `exp` is a gawk built-in function, and gawk 5.1.0 fatal-errors the
moment a built-in name is assigned as a scalar. `reconcile` was therefore silently
broken: the awk program never completed, the snapshot was never rebuilt, yet the
command printed "reconcile: bindings snapshot rebuilt" and exited 0.

The fix renames the scalar to `xp`. (`index`/`length`/`substr`/`match` appear only
as function CALLS, which is fine — only a variable name colliding with a built-in
is the defect class.)

## Prerequisites

- POSIX `sh`, `bash`, an `awk` on PATH, `git`, `date`, `mktemp`, `diff`, `wc`,
  `grep`.
- A git checkout with the pinned pre-fix commit reachable (see below).

## How to run

```text
sh test_multitrack_orchestrator_reconcile.sh              # RED then GREEN
RED_MODE=1 sh test_multitrack_orchestrator_reconcile.sh   # RED only
RED_MODE=0 sh test_multitrack_orchestrator_reconcile.sh   # GREEN only
```

Default `RED_MODE=both`.

## How the RED avoids the "redpin" trap

RED extracts the **pinned pre-fix commit** (`RED_PIN`, the parent of `55998fb`) —
never `git show HEAD:`. Once the fix is committed, HEAD holds the fixed copy, so a
HEAD-built RED can never go red on a committed tree. An unreachable pin (shallow
clone) FAILs closed rather than skipping quietly.

RED asserts the pinned copy (a) emits a gawk `syntax error` on stderr and (b)
leaves `bindings.snapshot` empty — proving the defect is genuinely present on the
broken artifact.

## What GREEN asserts

Against a non-trivial 8-event fixture exercising every reconcile semantic (BIND,
second BIND, FALLBACK overriding a BIND, HEARTBEAT refreshing an unrelated track,
a third BIND by an alias that already holds another track, UNBIND, a fourth BIND,
REAP):

- no `syntax error` on stderr;
- the snapshot is **byte-identical** to the hand-computed 2-row expectation
  (replay in order, keyed by TRACK);
- a sibling battery (bind/heartbeat/fallback/unbind/status/reap) still exits 0.

Both modes run three times and require byte-identical normalised results.

## Edge cases and failure modes

- **This suite does not fix the rc-swallowing half** — the pinned copy still exits
  0 on a genuine failure. That is
  [`test_multitrack_orchestrator_reconcile_rc.sh`](test_multitrack_orchestrator_reconcile_rc.md)'s
  job. Do not merge the two concerns.
- Only gawk is installed on the reference host, so a mawk/busybox portability
  SKIP-with-reason is emitted rather than a fabricated cross-interpreter PASS.
- Evidence under `$EV/results.log` (override `MT_RECONCILE_TEST_EVIDENCE_DIR`).

## Related scripts

- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) —
  `cmd_reconcile`.
- [`test_multitrack_orchestrator_reconcile_rc.sh`](test_multitrack_orchestrator_reconcile_rc.md)
  — the exit-status sibling.
- [`test_multitrack_redpin_mutations.sh`](test_multitrack_redpin_mutations.md) —
  the paired mutations for the redpin guards.

## Last verified

2026-12-04 — the `exp`→`xp` defect description, the RED_PIN discipline and the
8-event fixture re-read from the working tree.
