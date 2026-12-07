# cm_anchor_record_complete.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:08:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **task T327 / §11.4.268** contract at the anchor-record level: a written chain anchor carries **both**
`head_digest` and `entry_count`, and its `anchor_strength` **equals the value a live probe actually established** —
never a value someone typed.

It asserts **behaviour, not the presence of files**. Every check drives the shipped mechanism (the
`continuum-integrity` shell seam and the `pkg/anchor` package it adapts), and this gate is the **independent
oracle** over the result — §11.4.249: the producer is the engine, the oracle is here, and they are not the same
actor. A gate that grepped for a filename or for the literal string `mechanism` would be exactly the bluff
§11.4.227(A) forbids.

Two properties the gate must respect (§11.4.6):
1. **`policy` is the honest current state, not a failure.** `GitNonFastForwardProbe` has no path returning
   verified-true, because no read-only git operation reports a server's branch protection. A gate that FAILed on
   `policy` would be a §11.4.201(1) FAIL-bluff condemning the true record.
2. **A probe-verified `mechanism` must be accepted.** The rule is "record what was probed", never "never say
   mechanism". A validator that refused every `mechanism` would satisfy a naive test while being useless, so that
   false-positive guard is a first-class check (`A8`).

## Prerequisites
- `bash`, `go`, `jq`. An absent `go`/`jq` makes the dependent checks REFUSE rather than pass.
- The **continuum** submodule checked out at `submodules/continuum` (default `--engine`). With the submodule
  uninitialised the seam and fixture generator cannot be built and the gate cannot decide.
- Writes only under a private `mktemp -d`; the repository is never written (the Go module is reached read-only via a
  `replace` directive).

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_anchor_record_complete.sh

# point at a different continuum checkout (how the paired mutation test isolates itself)
bash scripts/gates/cm_anchor_record_complete.sh --engine /tmp/continuum-mutant

# terse
bash scripts/gates/cm_anchor_record_complete.sh --quiet
```
Flags are `--engine <dir>` and `--quiet`. There is no `--root` and no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — no FAIL and no BLIND. |
| `1` | FAIL — a golden-TRUE fixture did not make the gate FAIL, or the equality-to-probe clause did not hold. |
| `4` | REFUSE — the gate could not decide (no `go`, no `jq`, seam/fixtures could not be built, or a control needle came back BLIND). **Never `0`** (§11.4.201(6)). |

Note there is **no exit 2 and no exit 3 exit code for this gate**; `3`/`4` appear *inside* the driven seam's own
exit contract (`A4` expects the seam to exit `3`, `A5a/A5b` expect the seam to exit `4`) and are read from the seam,
not returned by this gate.

## Edge cases
- **Continuum submodule absent / `go` or `jq` missing** → REFUSE (`4`) with the reason named. Never PASS.
  Measured 2026-12-04 in a fresh worktree: `submodules/continuum` is empty, so the seam cannot be built.
- **Control needle blind** → `INSTRUMENT BLIND` (exit `4`), never "the record does not say mechanism". Three inline
  needles (N1 strength reader, N2 exit-code observer, N3 ORACLE-line parser) each certify absence through the SAME
  path before an absence may be reported. The header records that the shared helper
  `scripts/gates/lib/chain_control_needle.sh` was absent when this gate was written, so the needles are inline and
  are owed a migration (§11.4.251 forbids landing a second near-identical copy).
- **A CARRIER anchor passes.** `A7` is a golden-FALSE check: a record whose bytes *mention* the token `mechanism`
  in a non-load-bearing field while recording `policy` must still PASS — the token is not the thing
  (§11.4.201(7)(a)).
- **No remote configured** → the recorded strength must be `unknown`; the probe SKIPped, so neither value may be
  claimed (§11.4.6).
- **Output is `RESULT <id> <verdict>` lines**, not a `PASS —` banner. Parse those.

## Internal behaviour
1. Parses `--engine` (default `<script>/../../submodules/continuum`) and `--quiet`.
2. Builds the seam and the fixture generator with `go build` inside a `mktemp -d`, using a throwaway module that
   `replace`s the module path to `--engine` — the code under test is the real in-repo source.
3. Runs the three control needles (strength reader, exit-code observer, oracle parser) before any absence claim.
4. **golden-TRUE**: `A4` recorded `mechanism` vs a probe that established only `policy` must be DETECTED at the
   seam (seam exit `3`); `A5a`/`A5b` a record missing `entry_count` / `head_digest` must be REFUSED *for that
   reason*; `A9`/`A10` `mechanism` against a probe that never ran / established `policy` must be refused;
   `A12b`/`A12c` the shipped validator refuses a record missing either field.
5. **golden-FALSE**: `A6` honest `policy` PASSes, `A7` the carrier PASSes, `A8` probe-verified `mechanism` is
   accepted, `A11` probe-established `policy` recorded as `policy` is accepted, `A12a` a complete record is accepted.
6. **equality-to-probe**: `A1` the written record carries a 64-hex `head_digest` and an `entry_count` equal to the
   chain's real line count counted **here independently**; `A2` no-remote ⇒ `unknown`; `A3` reachable remote ⇒ the
   recorded strength equals what the probe's own result field established (never a hardcoded expectation).
7. Emits `RESULT` lines and the final verdict.

## Paired mutation
`scripts/gates/cm_anchor_record_complete_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It mutates the anchor writer so `anchor_strength` is recorded from a hardcoded value instead of the
probe result, and drops `entry_count` from the written record, requiring the equality-to-probe and refusal checks
to flip — the proof that the oracle is independent of the producer and not merely re-reading its output.

## Related scripts
- `submodules/continuum` — the engine whose `pkg/anchor` and `continuum-integrity` seam are driven.
- `scripts/gates/cm_anchor_detects_tail_truncation.sh` — the sibling that proves the anchor (not the chain) catches
  truncation.
- `scripts/gates/cm_chain_integrity_detects_alteration.sh` — chain-alone tamper/deletion/reorder detection.
- `scripts/gates/cm_control_needle_required.sh` — the general control-needle rule these needles instantiate.
- `Constitution.md` §11.4.268, §11.4.249, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:08:10Z — `bash -n` clean. A deciding run needs the continuum submodule and was therefore **not**
obtainable in this worktree; the sibling chain gates measured `BLIND` with `submodules/continuum` empty, so this
gate's recording of a decide-able verdict is **UNCONFIRMED** here:

```text
$ bash -n scripts/gates/cm_anchor_record_complete.sh ; echo rc=$?
rc=0
```
