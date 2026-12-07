# cm_anchor_detects_tail_truncation.sh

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
Asserts **task T328 / §11.4.268(C)**: on a **tail-truncated** chain fixture, *chain-alone* verification PASSes
**and** *chain-plus-anchor* verification is DETECTED — and, symmetrically, that a **lagging anchor** still PASSes so
the gate cannot false-refuse a healthy chain.

The **pair** of verdicts is the whole point. Tail truncation leaves behind a structurally **valid** chain —
contiguous sequence numbers, every `prev_digest` matching its predecessor — so chain-alone verification PASSes it,
and that PASS is a measured fact, not a defect to fix. Only the external record of the expected head and entry
count catches it. Asserting both halves together is the evidence that the **anchor**, and not the chain, carries
this property; a gate that asserted only "DETECTED somewhere" could not tell which layer did the work.

Anchor: **§11.4.268** (tamper-evident evidence chain + periodic anchor record).

## Prerequisites
- POSIX `sh`, `go`, `jq`. Any absent → REFUSE with the reason named.
- The **continuum** submodule at `--engine` (default `<script>/../../submodules/continuum`); with it uninitialised
  the seam and fixture generator cannot be built.
- Writes only under a private `mktemp -d`, removed on exit; the repository is never written.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_anchor_detects_tail_truncation.sh

# terse (suppresses per-check narration; verdicts always print)
bash scripts/gates/cm_anchor_detects_tail_truncation.sh --quiet

# point at a different continuum checkout
bash scripts/gates/cm_anchor_detects_tail_truncation.sh --engine /tmp/continuum-mutant --quiet
```
Flags are `--engine <dir>` and `--quiet` only.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every assertion held. |
| `1` | FAIL — an assertion did not hold. |
| `4` | REFUSE — could not decide (no `go`/`jq`, seam or fixtures could not be built, or a control needle was blind). **Never `0`** (§11.4.201(6)). |

As with its siblings, `3` appears only inside the *driven seam's* own exit contract (`B2` expects the seam to exit
`3` on a truncation), not as this gate's own code.

## Edge cases
- **Continuum submodule absent / `go` or `jq` missing** → REFUSE (`4`). Measured 2026-12-04 in a fresh worktree:
  the sibling chain gates reported all-BLIND summaries and exited `1` because `submodules/continuum` is empty.
- **A blind verdict reader** → `INSTRUMENT BLIND` (exit `4`), never "the healthy run carries no DETECTED". Needle
  N1 shows the reader reading `DETECTED` through the SAME `jq` path out of the truncation report first; needle N2
  shows the runner observing a non-zero exit before any "exit was 0" claim is trusted.
- **The lagging-anchor negative control is a hard assertion, not a comment.** A head-digest-**equality** check
  collapses a lagging anchor and a truncated chain into one verdict and condemns healthy work — a §11.4.201(1)
  FAIL-bluff exactly as serious as a false pass, because it teaches people to ignore the verifier. `B4` asserts
  both halves PASS on a lagging anchor; `B5` does the same for a golden-good anchor that equals the chain exactly.
- **A CARRIER cannot fool it.** `B7`: the seam's own usage text contains the literal `DETECTED`, yet a structural
  read of the negative-control run yields PASS. A gate that grepped the output stream for `DETECTED` would fire on
  a healthy chain (§11.4.201(7)(a)).
- **Corpus honesty.** `B6` cross-checks the observed verdicts against the fixture corpus's own declared intent
  (`chain_alone_detects` / `anchor_detects` in `intent.json`), so a corpus that silently stopped being a truncation
  cannot pass vacuously.
- **Output is `RESULT <id> <verdict>` lines** plus `CN-VERDICT`/`CN-SUMMARY`; there is no `PASS —` banner.

## Internal behaviour
1. Builds the continuum seam with `go build -o <tmp>` and its fixture generator from a throwaway module in the tmp
   dir that `replace`s the module path to `--engine`.
2. Generates the truncation fixture, the lagging-anchor control and the golden-good control; reads each fixture's
   `intent.json`.
3. Runs chain-alone verification and chain-plus-anchor verification on each, capturing exit codes.
4. Extracts verdicts **by object** (the verdict belonging to `chain_alone`), never by substring — the verifier's
   `reason` string quotes verdict words.
5. Runs needles N1/N2 before any absence claim; a blind needle is `INSTRUMENT BLIND` (exit `4`).
6. Emits `RESULT` lines, then the summary and exit code.

## Paired mutation
`scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It removes the anchor cross-check from the verifier so the truncated fixture reports
`chain_plus_anchor == PASS`, and it makes the anchor comparison a strict head-digest equality so the lagging anchor
is false-refused; both must flip this gate to FAIL — proving the gate needs BOTH halves rather than one.

## Related scripts
- `scripts/gates/cm_anchor_record_complete.sh` — the anchor's own completeness/equality-to-probe contract.
- `scripts/gates/cm_chain_integrity_detects_alteration.sh` — asserts that these two truncation/re-chain rows PASS
  chain-alone (the documented limit this gate's anchor half compensates for).
- `submodules/continuum` — the engine driven.
- `scripts/gates/lib/chain_control_needle.sh` — the shared needle helper these gates are owed a migration onto.
- `Constitution.md` §11.4.268, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:08:10Z — `bash -n` clean. A deciding run needs the continuum submodule; in this worktree
`submodules/continuum` is empty, so the deciding verdict is **UNCONFIRMED**. The sibling chain gate measured in the
same worktree refused with all checks BLIND:

```text
CN-VERDICT	CHAIN-A7-DOCUMENTED-LIMITS-PASS-CHAIN-ALONE	BLIND	the verifier or corpus could not be produced, so no verdict was observed
CN-SUMMARY	CM-CHAIN-INTEGRITY-DETECTS-ALTERATION	PASS=0 FAIL=0 BLIND=8 SKIP=0
```
