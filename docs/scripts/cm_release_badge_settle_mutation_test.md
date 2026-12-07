# cm_release_badge_settle_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The §1.1 paired mutation for `scripts/gates/cm_release_badge_settle.sh`. It builds disposable fixture trees holding
a **copy of the real release engine** with exactly one invariant planted as violated, then asserts the gate's verdict.
A gate that cannot be made to FAIL is unvalidated instrumentation (§11.4.115(F)); this script is the observation that
it can.

| Case | Planted condition | Expected verdict |
| --- | --- | --- |
| `GOOD` | the real engine, verbatim | `0` PASS |
| `BAD-A1` | the governance-twins producer is never invoked | `1` FAIL |
| `BAD-A2` | the producer exists but is not executable (the measured mode-`100644` case) | `1` FAIL |
| `BAD-B1` | the post-commit badge settle is removed entirely | `1` FAIL |
| `BAD-B2` | the refreshed row is written but never folded in (`--amend` removed) | `1` FAIL |
| `BAD-B3` | the push is moved **before** the settle, so the settle would rewrite published history (§11.4.113) | `1` FAIL |
| `NEG-CTRL` | a project with **no** release engine at all | `3` SKIP |

`NEG-CTRL` is the §11.4.201(1) false-positive guard: a project that does not ship the engine is not bound by its
order, so the gate MUST NOT refuse it. `BAD-B3` is the *ordering* discriminator — without it, a fix that simply
renamed the settle symbol would look correct while still allowing an amendment after publication.

## Prerequisites
- `bash`, `grep`, `sed`, `python3` (only for the ordering case, which must move a line, not rename it).
- The sibling gate and the repository's `scripts/release/release_all.sh`.
- No network, no commit, no tag, no push. Fixtures live in one trap-cleaned temp directory.

## Usage examples
```bash
bash scripts/gates/cm_release_badge_settle_mutation_test.sh
```
No flags.

## Exit-code contract
| Code | Meaning |
| --- | --- |
| `0` | every case behaved as specified — the gate discriminates |
| `1` | at least one case diverged, or a precondition (gate/engine absent) failed |

Each case prints `ok <CASE> exit=<got> (want <want>)` or `FAIL <CASE> …` with the gate's last line.

## What a FAIL means, and the top three causes
A `FAIL` line means the **gate** is no longer discriminating, not that a release is broken. In order of likelihood:
1. the engine's real text changed so a `sed`/`python3` plant no longer matches (re-anchor the mutation);
2. the gate was weakened to match the engine instead of the invariant (the defect this pair exists to catch);
3. a fixture precondition broke — e.g. `BAD-B3` asserts the push already follows the settle before moving it.

## Related scripts
- `scripts/gates/cm_release_badge_settle.sh` — the gate under test.
- `scripts/release/release_all.sh` — the engine copied into every fixture.
- `docs/scripts/cm_release_badge_settle.md` — the gate's guide.
- `docs/scripts/cm_release_badge_settle_mutation_test.md` — this guide.

## Last verified
2026-12-05 — `RESULT: PASS`, all seven cases (`GOOD`, `BAD-A1`, `BAD-A2`, `BAD-B1`, `BAD-B2`, `BAD-B3`, `NEG-CTRL`).
