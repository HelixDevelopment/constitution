# test_catchset_compare_seed_independence_r2_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Guard for three separate fixes to `gates/catchset_compare.py`'s per-defect seed handling, landed as
T085 US2 Round 2 item **I-R2-9** (IMPORTANT, 2026-09-30). It proves that a gate comparing two patch sets
cannot neutralise its own seed defects, cannot silently let `new` win a `defect_id` conflict, and cannot
fold an unresponsive gate into a clean `MISSED`.

The three claims it pins, in the order it checks them:

1. `--seed-manifest` is an **independent** seed source; when supplied, the `--old` / `--new` gate manifests'
   own self-declared `seed_defects` are ignored entirely.
2. In **legacy mode** (no `--seed-manifest`) a `defect_id` that both old and new declare with *different*
   patches is **excluded and reported as `seed_conflict`**, instead of the pre-fix "new wins" resolution.
3. A gate that times out, or errors, for a defect is **`BLIND`** — never silently folded into a clean
   `MISSED`.

The header's stated basis for treating this as evidence is §11.4.199: every check is a real invocation of
the real tool against a scratch corpus this file constructs. Nothing is asserted by reading source.

## Prerequisites

- `sh`, `python3`, `grep`, `mktemp`.
- The checkout's `gates/catchset_compare.py` reachable at `$FC/gates/catchset_compare.py`, resolved from the
  test file's own directory (`FC=$(cd "$HERE/.." && pwd)`) — not from the caller's `cwd`.
- No shared fixture directory: the corpus (base tree, gate scripts, patches, workdir) is built inside a
  `mktemp -d` scratch root and removed by an `EXIT INT TERM` trap.

## Usage examples

```bash
# run it directly
sh scripts/fastcycle/tests/test_catchset_compare_seed_independence_r2_regression.sh
```

```bash
# what a single-check failure looks like
# ... == Summary: ok 5 / NOT ok 1 ==   -> exit 1
```

There are no flags. The script takes no arguments and reads no environment variables of its own.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed: `== Summary: ok N / NOT ok 0 ==` and `N >= 1`. |
| `1` | At least one check failed (`FAIL -gt 0` at the tail), **or** an early `sys.exit(1)` from one of the embedded Python blocks. |

Notes that matter for a caller:

- There is **no** code for "the tool under test was BLIND", "the tool crashed", or "the corpus could not be
  built". An embedded Python helper that mutates a copy of the tool and fails to find its target text exits
  `"mutate: exclusion loop source did not match exactly once (count=%d)"` — a *message-and-exit* with no
  numeric status, which the shell harness sees as non-zero and counts as a failed check anyway.
- This is a **test suite, not an emitted verdict document**, so it never uses codes `2`, `3` or `4` and it
  writes no result JSON. That is a deliberate departure from the fastcycle C-001 table: the machine-readable
  artifact here is its own `PASS:` / `FAIL:` stdout lines, one per check.
- Any non-`PASS:` line is a finding, but the exit status collapses them all to `1`; a caller cannot tell
  "one check failed" from "six failed" without parsing stdout.

## Internal behaviour

- Builds `$SCRATCH/{gates,patches,base_tree,workdir}`, then writes a **base tree** whose `widget.sh` prints
  `MARKER OK` and exits `0`, plus two patches: `patch_removes_marker.sh` (a real *catching* patch — it drops
  the marker) and `patch_noop.sh` (it still prints `MARKER OK`).
- The first `patch_removes_marker.sh` heredoc in the file is written with a bogus `#!/pool/sh` shebang and is
  immediately **overwritten** by the correct `#!/bin/sh` version. The dead first write is harmless but a
  reader should not mistake it for a live fixture.
- Each check invokes `catchset_compare.py` as a real subprocess over the scratch corpus and inspects the
  emitted JSON (`superset`, `changed`, per-defect ids) — never the tool's internals.
- The last check (**R4**) is a **mutation-flip**: it copies the tool, strips the specific fix lines, re-runs
  the *exact same scenario*, and requires the pre-fix bug to reappear (`rc=0`, `superset=True`). If the
  mutated copy still reports `superset=False`, the check fails with "the test cannot distinguish fixed from
  broken" — i.e. the guard itself is validated, not just the fix.

## Edge cases

- **Mutation target drift.** The R4 mutation finds its text by exact-count match; if `catchset_compare.py`
  is refactored so the exclusion loop reads differently, the mutation exits with the "did not match exactly
  once" message and R4 fails even though the product is fine. That is fail-closed by design but it makes
  this guard coupled to the tool's source text.
- **A mutated invocation that fails to run at all** is reported as `R4: mutated tool invocation failed
  unexpectedly`, distinct from "the mutation ran and did not revert the bug".
- **`--seed-manifest` is not exercised against a malformed manifest** — only the case where its presence
  causes the per-manifest seeds to be ignored. Manifest-schema refusal is `test_catchset_compare_red.sh`'s
  territory, not this file's.
- **Time-out BLIND-ness is proven by construction of a slow/erroring gate**, so the check depends on the
  tool's own timeout budget rather than on an injected clock. The precise timeout value used is
  `UNCONFIRMED:` outside the tool's own header.
- The suite writes into a temporary directory only; it never touches the working tree.

## Related scripts

- `scripts/fastcycle/gates/catchset_compare.py` — the tool under guard.
- `test_catchset_compare_red.sh` — the surrounding end-to-end `compare` pipeline (71 checks), re-run
  unmodified by the Round 2 work that produced this file.
- `test_catchset_compare_sourced_hash_r2_regression.sh` — the sibling Round 2 guard (I-R2-1) for the same
  tool; same harness shape, different mechanism (content-hash coverage of sourced engines).
- `lib/fc_common.sh` — sourced by the `catchset_compare` family for the canonical `body_hash`.
