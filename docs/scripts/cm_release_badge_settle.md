# cm_release_badge_settle.sh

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
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts two **order** invariants that make the release engine leave the README badge row AGREEING with the tree it
just committed (§11.4.259, §11.4.60). Both were violated, and the second one made the release **unable to fire**.

| Id | Condition asserted | What its violation costs |
| --- | --- | --- |
| `FAIL-A` | the engine invokes `scripts/testing/sync_governance_twins.sh` in PREPARE, **and** that producer is executable | `compute_badges.sh` judges a twin from its **git commit time**, and the §11.4.60 exporter class set stops at the class instances, so the six root governance documents need that dedicated producer. Measured 2026-12-05 on this tree: `TWIN_DOCS_STALE=6` → Twins badge RED → Readiness `blocked`, for a reason the release could have fixed and never did. Latent second half: the producer was committed mode `100644`, so every `-x`-gated caller silently skipped it. |
| `FAIL-B` | the badge row is **settled against the release commit** (rewritten, folded in with `--amend --no-edit`, re-checked with `compute_badges.sh --check`) **before** the push | The row written in PREPARE cannot equal the row computed once the release commit exists, whenever that commit changes a twin's freshness — which is the normal case, because PREPARE regenerates the twins. Measured in a scratch clone, no tag created: `compute_badges.sh --check` exited **0 before** the commit and **1 after** it. Phase 6's tagger refuses on exactly that check, so this is a **RELEASE-CORRUPTOR**, not cosmetic drift. The push-ordering clause keeps the fix from rewriting already-published history (§11.4.113). |

## Prerequisites
- `bash`, `grep`.
- A target tree containing `scripts/release/release_all.sh`. A tree without it is skipped, not failed.
- Read-only: no network, no commit, no tag, no git write.

## Usage examples
```bash
# the whole repository (default --root is this script's repository)
bash scripts/gates/cm_release_badge_settle.sh

# a consuming project
bash scripts/gates/cm_release_badge_settle.sh --root /path/to/project

# documentation
bash scripts/gates/cm_release_badge_settle.sh --help
```
Flags: `--root <dir>`, `-h|--help`. There is no `--quiet`, no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — both invariants hold |
| `1` | FAIL — one or more invariants violated; each is printed with the reason it matters |
| `2` | usage error (unknown argument) |
| `3` | SKIP — the project ships no release engine, so its order does not apply (§11.4.96) |

## Edge cases
- **No release engine** → `3` SKIP. Refusing here would be a false-positive refusal (§11.4.201(1)): a project that
  does not ship this engine is not bound by its order.
- **No governance-twins producer** → the `FAIL-A` producer clause is skipped with a note, because a tree without the
  producer has no twins to refresh; the executability clause is moot with it.
- **An engine that does not use `compute_badges.sh`** → the `FAIL-B` clauses are skipped with a note.
- **A reordered engine** → the settle marker matching at a line number *after* the first push marker FAILs on order,
  so renaming a symbol cannot satisfy the gate.
- **Only the first match counts.** The gate reads the first line matching either settle marker; a decorative second
  mention later in the file cannot mask a missing or misordered real one.

## Internal behaviour
1. Resolve `--root`; bail `3` when `scripts/release/release_all.sh` is absent.
2. `FAIL-A`: `grep` the engine for `sync_governance_twins.sh`, then test `-x` on the producer.
3. `FAIL-B`: `grep` for the settle marker, for `--amend --no-edit`, then compare the line numbers of the first
   settle marker against the first push marker (`push_all_upstreams.sh … --apply` or `git push --all`).
4. Print every failure, then `PASS`/`FAIL` with a count.

## Honest boundary
This gate is **structural**: it proves the engine cannot hand the tagger a badge row it never reconciled. It does not
prove the badge **values** are right — `compute_badges.sh` owns that, and its own `--selftest` is that guard. A
structural pass must never be quoted as evidence that a badge is correct.

## Paired mutation
`scripts/gates/cm_release_badge_settle_mutation_test.sh` (§1.1) plants each violation in a disposable copy of the
real engine and asserts the verdict: `GOOD`, `BAD-A1` (producer call removed), `BAD-A2` (producer not executable),
`BAD-B1` (settle removed), `BAD-B2` (`--amend` fold removed), `BAD-B3` (settle moved after the push), and the
`NEG-CTRL` false-positive guard (no engine → `3`).

## Related scripts
- `scripts/release/release_all.sh` — the engine this gate reads.
- `scripts/testing/sync_governance_twins.sh` — the root governance twins producer.
- `scripts/testing/update_readme_badges.sh` — the badge-row writer.
- `scripts/badges/compute_badges.sh` — the badge computer and `--check` comparator.
- `scripts/gates/cm_release_badge_settle_mutation_test.sh` — the §1.1 pair.

## Last verified
2026-12-05 — `PASS` on this repository; the paired mutation test `RESULT: PASS` on all seven cases. The
release-corruptor was reproduced first in a scratch clone (no tag created): `--check` exit `0` pre-commit, `1`
post-commit.
