# cm_chain_integrity_detects_alteration.sh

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
Runs the **T301 attack corpus** through the **shipped** continuum chain verifier and asserts what the verifier
actually returns for each fixture:

| Id | Asserts |
| --- | --- |
| `CHAIN-A0` | the shipped verifier builds and the corpus generates (precondition) |
| `CHAIN-A1` | `MUTATION` is DETECTED |
| `CHAIN-A2` | `DELETION` is DETECTED |
| `CHAIN-A3` | `REORDER` is DETECTED |
| `CHAIN-A4` | a chain that cannot be **walked** returns REFUSE, never PASS (FR-030) |
| `CHAIN-A5` | an **absent store** returns REFUSE, never PASS |
| `CHAIN-A6` | a **healthy** chain still PASSes (false-positive guard) |
| `CHAIN-A7` | the two **documented-limit** attacks PASS chain-alone |

Anchor: **§11.4.268** (tamper-evident evidence chain). `A6` and `A7` are not padding: a verifier that refused
everything would satisfy `A1`–`A5` perfectly and be useless, and §11.4.201(1) rates a false refusal as seriously as
a false pass.

`A7` asserts that the two rows the chain alone genuinely **cannot** see — tail truncation, and deletion followed by
a full re-chain — **PASS**. Both leave an internally perfect chain: contiguous sequence numbers, every `prev_digest`
matching its predecessor. A chain can only ever prove *internal consistency*; it cannot know what it *should* have
contained. Only the anchor carries that, which is why the security lives in the anchor and the window of
forgeability equals the anchor interval. Asserting DETECTED here would assert a falsehood and push someone to "fix"
a documented structural limit; asserting nothing would let a refuse-everything verifier slip through. The
anchor-side detection of those two rows is `cm_anchor_detects_tail_truncation.sh`'s job.

## Prerequisites
- POSIX `sh`, `grep`, `awk`, `mktemp`, `head`, `tail`, `cut`, `wc`, and `go` (SKIPped with a reason when absent — an
  unexecuted verifier has demonstrated nothing).
- The **continuum** submodule at `--module` (default `<script>/../../submodules/continuum`).
- Read-only w.r.t. the repository: the verifier binary, the generated corpus and the torn fixture all live inside a
  `mktemp -d` removed on exit.

## Usage examples
```bash
# the release-gating check, default corpus size 12
sh scripts/gates/cm_chain_integrity_detects_alteration.sh

# a larger structural corpus
sh scripts/gates/cm_chain_integrity_detects_alteration.sh --n 40

# point at a different continuum checkout
sh scripts/gates/cm_chain_integrity_detects_alteration.sh --module /tmp/continuum-mutant
```
Flags are `--module <dir>` and `--n <N>` (default `12` — a structural fixture size, **not** a benchmark). There is no
`--quiet`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Nothing FAILed and nothing was BLIND. |
| `1` | At least one assertion FAILed **or** was BLIND. |

There is no distinct BLIND code: a BLIND folds into exit `1`, and the `CN-VERDICT`/`CN-SUMMARY` lines are the only
place the distinction is visible.

## Edge cases
- **Continuum submodule absent, or `go` missing** → the verifier and corpus cannot be produced, **every** check
  reports `BLIND ... so no verdict was observed`, and the exit is `1`. Measured 2026-12-04 in a fresh worktree where
  `submodules/continuum` is empty:
  ```text
  CN-VERDICT	CHAIN-A5-ABSENT-STORE-REFUSES	BLIND	the verifier or corpus could not be produced, so no verdict was observed
  CN-VERDICT	CHAIN-A7-DOCUMENTED-LIMITS-PASS-CHAIN-ALONE	BLIND	the verifier or corpus could not be produced, so no verdict was observed
  CN-SUMMARY	CM-CHAIN-INTEGRITY-DETECTS-ALTERATION	PASS=0 FAIL=0 BLIND=8 SKIP=0
  ```
  `PASS=0` is the honest reading of "nothing was measured" — this is exactly why the summary must be read and not
  just the exit code.
- **Verdicts are read STRUCTURALLY, by object.** The verifier's JSON `reason` string quotes verdict words
  ("chain_alone is DETECTED: ..."), so a substring search for `DETECTED` would match a **carrier** as readily as the
  field (§11.4.201(7)(a)). Verdicts are extracted as the verdict belonging to `chain_alone`; an unreadable
  extraction is reported BLIND, never as a verdict that failed to match.
- **`A4` / `A5` are the fail-closed assertions.** An unwalkable chain and an absent store must REFUSE — a REFUSE is
  not a PASS, and reporting either as intact would be the §11.4.201(6) quiet-zero bluff.

## Internal behaviour
1. Resolves `--module` and `--n`; builds the verifier binary into a `mktemp -d`.
2. Generates the T301 attack corpus and the torn fixture into that directory.
3. Runs the built verifier over each fixture and captures its JSON.
4. Extracts the `chain_alone` verdict **by object** per fixture; an unreadable extraction is BLIND.
5. Compares each observed verdict with its required verdict (`A1`–`A7`) and emits `CN-VERDICT` lines.
6. Emits `CN-SUMMARY` and exits; the tmp dir is removed.

## Paired mutation
`scripts/gates/cm_chain_integrity_detects_alteration_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It weakens the verifier so a deletion no longer changes the verdict, and separately makes it
REFUSE a healthy chain; the first must flip `A2` to FAIL and the second must flip `A6` to FAIL — proving the gate
holds detection and non-refusal at once.

## Related scripts
- `submodules/continuum` — the verifier under test.
- `scripts/gates/cm_anchor_detects_tail_truncation.sh` — the anchor layer that catches `A7`'s two rows.
- `scripts/gates/cm_anchor_record_complete.sh` — the anchor record's completeness contract.
- `scripts/gates/cm_chain_entry_union_rule.sh` — which entries a chain is required to contain in the first place.
- `Constitution.md` §11.4.268, §11.4.201, §11.4.108 — the anchors.

## Last verified
2026-12-04T19:11:00Z — `sh scripts/gates/cm_chain_integrity_detects_alteration.sh` → exit `1`,
`PASS=0 FAIL=0 BLIND=8 SKIP=0`, because `submodules/continuum` is not checked out in this worktree:

```text
CN-SUMMARY	CM-CHAIN-INTEGRITY-DETECTS-ALTERATION	PASS=0 FAIL=0 BLIND=8 SKIP=0
```

A deciding run (with the submodule initialised) is **UNCONFIRMED** here.
