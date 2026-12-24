# states_mutation_runner.py — paired-mutation runner for the §11.4.292 reproduction/investigation states

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T00:00:00Z |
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

Proves the reproduction-state and investigation-state invariants (§11.4.292 / §11.4.294) are actually
enforced, by breaking each one at the source layer and confirming the engine tests notice. Each
mutant is an exact, **unique** source replacement; the runner builds a private mirror of the
constitution tree, applies one mutant to the copy, and runs

```
go test -count=1 -run '^TestStates' ./cmd/workable-items/
```

The mutant is `KILLED` when that run fails. The unmutated mirror must `PASS` first (the control) —
without it, a green mutant run says nothing about the mutant.

## Prerequisites

`go` on `PATH`, Python 3 standard library, and a checked-out constitution tree with
`scripts/workable-items/cmd/workable-items/` present. Nothing outside a temporary directory is
written.

## Usage examples

```bash
python3 -I scripts/workable-items/mutation/states_mutation_runner.py
python3 -I scripts/workable-items/mutation/states_mutation_runner.py --only drop-validate-states
python3 -I scripts/workable-items/mutation/states_mutation_runner.py --keep   # inspect the mirror
```

Exit `0` only when the control passes and **every** mutant is killed.

Exit `77` (last line `SKIP reason=topology_unsupported`) when the control fails *only* because the Go module cache of the host lacks a dependency (`go-sqlite3`) while `GOPROXY=off` (`[setup failed]` + `module lookup disabled by GOPROXY=off`). A broken source (`[build failed]`, compiler diagnostics, or `cannot find module providing package`, which is what an import of a module that does not exist prints) stays exit `2`. Limit: the decision reads the Go output only; the ambient `GOFLAGS` is passed through, and a failure of a kind not listed here that prints only the two skip markers would be skipped (not observed). Regression: `scripts/workable-items/mutation/test_states_runner_skip.py`.

## Edge cases

**A stale mutant is a runner failure, never a silent skip.** When a mutant's anchor text is absent or
not unique, the mutant is reported `STALE` and the run fails. The alternative — skipping it quietly —
lets the mutation set silently decay to empty while still reporting success.

**The mirror, not the live checkout.** Everything is symlinked into the temporary mirror except
`scripts/workable-items`, which is *copied*, so the mutant edits a copy and the working tree is never
touched.

**Named mutants are the mutation set.** The mutants are a data table of
`(name, file, exact old text, new text, intent)` tuples; the intent text is what makes a surviving
mutant diagnosable rather than merely red.

**`--keep` is for diagnosis.** It leaves the mirror in place so the failing state can be inspected;
without it the mirror is removed on exit.

## Internal behaviour

`build_mirror()` constructs the symlink-farm mirror with a real copy of the engine module.
`apply()` performs the unique `old → new` replacement and refuses when the anchor is missing or
appears more than once. `run_tests()` runs the focused `go test` selection with `-count=1` so the
test cache cannot answer for a mutated source. `main()` runs the control, then each mutant, and prints
one `KILLED|SURVIVED|STALE <name> …` line per mutant on stdout as the evidence record.

## Related scripts

`created_at_mutation_runner.py` (the CON-339 runner that loads this file's mirror and replacement
helpers rather than duplicating them) · `created_at_r2_mutation_runner.py` (the round-2, worktree-
based runner) · the engine tests under `scripts/workable-items/cmd/workable-items/`.

## Last verified

2026-11-13.
