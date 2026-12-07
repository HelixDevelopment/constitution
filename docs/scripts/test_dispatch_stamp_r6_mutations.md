# test_dispatch_stamp_r6_mutations.sh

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

`test_dispatch_stamp_r6_mutations.sh` is the **paired-mutation proof** for the token-attribution tools
(T048 restart, round-1 structural fixer round per §11.4.276(D) and §1.1). Every mutation re-creates a defect
an independent reviewer found (R3/R4, round 1 of the T048 restart) or one this round's fixer added, in a
**scratch copy** of the tools. For each mutant, the five suites that guard these tools are run against the
mutated copy, exactly as they run on the real tree.

A mutant is **KILLED** when at least one of those five suites exits non-zero. The harness fails if any mutant
survives, if a mutation's anchor text is not found **exactly once** (the mutation could not be applied), or
if a file is not restored **byte-identically** afterwards.

This file is genuinely the same mechanism as `test_dispatch_stamp_r7_matrix.sh`'s meta-check — both prove a
guard notices a planted defect — but they answer different questions: R6 proves *a named historical
regression is caught by some suite*; R7 proves *every failure branch is reached by some row*. Neither
subsumes the other.

## Prerequisites

- `bash`, `python3`, `git`, `sed`/`awk`.
- Write access to a scratch directory. The real tree is **never** written.
- The five guarding suites must be present: `tokens/test_dispatch_stamp.sh`,
  `tokens/test_dispatch_stamp_r4_regression.sh`, `tokens/test_dispatch_stamp_r5_regression.sh`,
  `tests/test_dispatch_stamp_red.sh`, `tests/test_token_attribution_red.sh`.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp_r6_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every mutant killed; every anchor found exactly once; every file restored byte-identically. |
| `1` | At least one mutant survived, or a structural precondition (exact-anchor, byte-identical restore) failed. |

The tail emits `exit 1` on failure and `exit 0` at line 431/434 — an internal `exit 1` also appears at line
427 for the failure path. Only `0` and `1` are emitted; the C-001 `2`/`3`/`4` rows do not apply to this
harness.

## Internal behaviour

- **Scratch layout mirrors a real consumer.** The current `scripts/` tree is committed into a scratch git
  repo and registered as the `constitution` **submodule** of a scratch parent, so the suites see the same
  submodule boundary as a real consumer rather than a flattened copy. The parent also receives a copy of the
  consuming project's `agent_registry_writer.sh` and `.claude/settings.json` (PART A of
  `test_token_attribution_red.sh` needs them), an empty `docs/requests/`, and a `.env` whose
  `HELIX_RELEASE_PREFIX` is a **fixture** value deriving the prefix `ATM` because the static transcript
  fixtures use ATM ids. No secret is involved.
- **Files mutated** (scratch copies only): `tokens/transcript_ingest.py`, `tokens/dispatch_stamp.sh`,
  `../release_prefix.sh` (its superproject tier and `.env` parsing are what the r5 suite guards), and the
  consumer's `.claude/settings.json` hook entry.
- **Exact-anchor discipline.** A mutation whose anchor text does not appear exactly once is reported as
  unapplied rather than silently skipped — the failure mode this closes is a catalogue that quietly stops
  testing anything after a refactor.
- **Byte-identical restore assertion** closes the "left a mutant in a shared file" hazard.
- **Named historical rows** include `Z1 duplicate keys accepted again (R3V1-M1)`, `A1 object depth limit off
  by one`, `A2 duplicate-key check keyed on depth not the object (false refusal)`, `R10-F8b array depth limit
  off by one`, and `R11-2c a failed re-execution allows the dispatch (fail open)` — that last one flips
  `exit 2 # FAIL CLOSED` to `exit 0`, the single most dangerous mutation in the catalogue.

## Edge cases

- **A mutation that survives is a real finding**, not a flaky result: it means no guarding suite notices that
  defect.
- **A mutant killed for the *wrong* suite** still counts as killed here (the contract is "at least one suite
  exits non-zero"), unlike `fc_timer_selftest_mutations.sh` which additionally requires a named `FAIL` line.
  That is a deliberate difference in strictness between the two harnesses.
- **An anchor appearing twice** aborts rather than picking one — ambiguous anchors are refused.
- **Not covered:** the harness does not measure whether the five suites are *jointly* sufficient; a defect no
  suite encodes at all can never enter the catalogue.

## Related scripts

- `test_dispatch_stamp_r7_matrix.sh` — the generated failure-path and jq/awk parity matrix; the structural
  successor to hand-picked mutant lists.
- `test_dispatch_stamp.sh`, `test_dispatch_stamp_class.sh`, `test_dispatch_stamp_r4_regression.sh`,
  `test_dispatch_stamp_r5_regression.sh` — the guards this harness drives.
- `scripts/fastcycle/tests/lib/triple_harness.sh` — the generic runner; not used here for the same reason as
  in `test_dispatch_stamp.sh`.
