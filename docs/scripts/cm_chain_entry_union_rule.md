# cm_chain_entry_union_rule.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:11:00Z |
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
Asserts the **chain-entry union rule** (FR-026 / FR-027 / FR-028, task T325): a chain entry is **required** for
every state-changing call (write, exec, deploy) and for every read **cited as evidence**, and is **not required**
for an uncited read.

Anchor: **§11.4.268(A)** — every state-change entry within the declared covered-call set, no cited-read volume
creep. The `cited`-vs-`uncited` distinction is the whole subtlety: it guards against both volume creep and a gate
that refuses correct behaviour.

Eight assertions:

| Id | Class | Asserts |
| --- | --- | --- |
| `UNION-A0` | structural | the classifier source is present |
| `UNION-A1` | RUNTIME | write / exec / deploy REQUIRE an entry |
| `UNION-A2` | RUNTIME | a **cited** read REQUIRES an entry |
| `UNION-A3` | RUNTIME | an **uncited** read does NOT |
| `UNION-A4` | RUNTIME | `VerifyComplete` PASSes a chain whose only missing entries are uncited reads — FR-027 where it actually bites |
| `UNION-A5` | RUNTIME | `VerifyComplete` still DETECTs a genuine shortfall |
| `UNION-A6` | structural | the classifier is WIRED at the recording path |
| `UNION-A7` | RUNTIME | that wiring is EXERCISED: the consumer is BUILT and RUN on rows the **real producer** emitted, and both verdicts are reachable |

`A3` and `A4` are the FR-027 **false-positive half** and are hard assertions, not comments: a gate that demanded an
entry for every read would not be stricter, it would be **wrong**, and §11.4.201(1) rates a false refusal as
seriously as a false pass — it condemns correct behaviour and teaches people to route around the verifier. `A5` is
the guard in the other direction, so the rule cannot be "satisfied" by a classifier that demands nothing of anybody.

## Prerequisites
- POSIX `sh`, `grep`, `awk`, `mktemp`, and `go` for `A1`–`A5` (SKIPped with a reason when `go` is absent).
- `--module` — the continuum module root (default `<script>/../../submodules/continuum`).
- Read-only w.r.t. the repository: the Go probe is built and run entirely inside a `mktemp -d` that `replace`s the
  module path read-only.

## Usage examples
```bash
# the release-gating check with the default module
sh scripts/gates/cm_chain_entry_union_rule.sh

# point at a different continuum checkout
sh scripts/gates/cm_chain_entry_union_rule.sh --module /tmp/continuum-mutant
```
The only flag is `--module <dir>`. There is no `--quiet`, no `--root` and no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every assertion PASSed or honestly SKIPped — nothing FAILed and nothing was BLIND. |
| `1` | At least one assertion FAILed **or** was BLIND. |

There is no separate `2`/`4`: as with all `CN-VERDICT`-family gates, a BLIND folds into exit `1`, so the numeric
code alone cannot distinguish "wrong" from "undecided". Read the `CN-VERDICT` lines.

## Edge cases
- **`go` absent** → `A1`–`A5`, `A7` are SKIPped with a reason and `A0`/`A6` still decide. A SKIP is not a PASS
  claim about the classifier's behaviour.
- **`--module` absent or unbuildable** → the probe cannot be produced; the runtime assertions cannot decide and the
  gate does not report a vacuous PASS.
- **`A6` may FAIL honestly.** §11.4.108: source-present is not runtime-active. A classifier called from nothing but
  its own unit test classifies nothing that happens; if `A6` FAILs the honest reading is that the recording path is
  not yet wired, not that the gate is broken.
- **Absence discipline:** every absence is certified by a class-matched control needle through the SAME tool, flags
  and targets (§11.4.201(7)(b), T324). An uncertified zero is reported BLIND and fails the gate — undecided
  reported as intact is the bluff §11.4.201(6) forbids.
- **Assertions are RUN, not grepped.** `A1`–`A5` execute the shipped classifier through a throwaway Go probe that
  imports the real package and assert on what it actually returns (§11.4.227(A): a prose carrier never counts as an
  implementation).
- **Output shape:** `CN-VERDICT<TAB><ID><TAB><PASS|FAIL|BLIND|SKIP><TAB><message>` per assertion, then `CN-SUMMARY`.

## Internal behaviour
1. Resolves `--module` (default `<script>/../../submodules/continuum`) and checks `A0` presence.
2. Builds and runs a Go probe inside a `mktemp -d` against the real package: `A1` write/exec/deploy require an
   entry, `A2` a cited read requires one, `A3` an uncited read does not.
3. Drives `VerifyComplete` over a chain whose only missing entries are uncited reads (`A4` must PASS) and over a
   chain with a genuine shortfall (`A5` must DETECT).
4. Runs the control needle, then checks the recording path for the wiring (`A6`) and exercises that wiring on rows
   the real producer emitted (`A7`).
5. Emits `CN-VERDICT` lines and `CN-SUMMARY`; exits `0` only if nothing FAILed and nothing was BLIND.

## Paired mutation
`scripts/gates/cm_chain_entry_union_rule_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It makes the classifier demand an entry for **uncited** reads (which must flip `A3`/`A4` to FAIL) and
separately makes it demand nothing at all (which must flip `A5` to FAIL) — proving the gate holds the rule in both
directions and is not a one-sided refusal engine.

## Related scripts
- `submodules/continuum` — the module under test.
- `scripts/gates/cm_chain_integrity_detects_alteration.sh` — chain tamper/deletion/reorder detection.
- `scripts/gates/cm_control_needle_required.sh` — the control-needle rule `A7`'s certification instantiates.
- `scripts/gates/cm_anchor_detects_tail_truncation.sh` — the anchor layer that catches what a chain cannot.
- `Constitution.md` §11.4.268, §11.4.201, §11.4.108 — the anchors.

## Last verified
2026-12-04T19:11:00Z — `bash -n` clean. A deciding run needs the continuum submodule; in this worktree
`submodules/continuum` is empty, so the deciding summary is **UNCONFIRMED**. The sibling chain gate measured in the
same worktree:

```text
CN-SUMMARY	CM-CHAIN-INTEGRITY-DETECTS-ALTERATION	PASS=0 FAIL=0 BLIND=8 SKIP=0
```
