# Root cause — cm_gate_env_reads_allowlisted.sh was BLIND 2026-12-05 .. 2026-12-07

**Revision:** 2
**Last modified:** 2026-12-07T11:56:24Z

## The failure
`VERDICT: BLIND CM-GATE-ENV-READS-ALLOWLISTED: 1 source statement(s) cannot be resolved to a file`
`UNRESOLVED-SOURCE scripts/gates/cm_tracked_symlink_not_absolute.sh:372 "$ROOT/$LIB_REL"`

## Why
`_pieces()` splits that word into `[exp($ROOT), lit("/"), exp($LIB_REL)]`. `resolve_word()` had exactly
two variable branches — an all-literal tail, or a WHOLE-WORD single expansion guarded by
`len(pieces) == 1`. A `<dir>/<variable>` word matched neither, fell through to `return None`,
census exited 2, and the gate reported BLIND instead of PASS or FAIL.

## It was a genuine classifier gap, not an unresolvable statement
`LIB_REL="scripts/portable_symlink_lib.sh"` (line 88) and `ROOT` is the repo root (line 106), so the
statement really sources `<root>/scripts/portable_symlink_lib.sh`, which exists.

## What the blindness cost — measured
The closure regression suite read **9 passed / 23 failed** before the fix and **34 passed / 2 failed**
after. The BLIND had neutralised **21 regression cases**: every injected read was unreachable because
the gate returned 2, never 1.

## The part that matters more than the row count
The gate was blind from 2026-12-05. **Every gate landed in the following two days went unexamined.**
The uncovered backlog is not drift that appeared today; it is the accumulated cost of an instrument
that had stopped looking while continuing to report a verdict-shaped word.

## Two hypotheses tested and one falsified
- **FALSIFIED:** that `VAR="${X:-default}"` is "a default, not an ambient read" and can be exempted
  BY SHAPE. A fixture gate in exactly that shape, `DIR="${EVIL_SCOPE:-docs}"`, **steers the verdict**
  when `EVIL_SCOPE` is set. A default is not a guard. This is why no shape exemption was implemented.
- **CONFIRMED:** the `HELIX_TEST_MODE`-guarded shape is sound and is recorded BY NAME (16 rows over
  5 files), each citing its line — not exempted by pattern.
