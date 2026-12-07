# cm_hub_engine_no_ownorg_nesting_mutation_test.sh — the §1.1 proof that a hub engine nests no own-org repository, with SKIP distinguished from PASS

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Part 1 — fixture classification with the real gate](#part-1-fixture-classification-with-the-real-gate)
  - [Part 2 — gate mutants](#part-2-gate-mutants)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_hub_engine_no_ownorg_nesting.sh`
(`CM-HUB-ENGINE-NO-OWNORG-NESTING`, the §11.4.28(C) EXTENSION). The gate asserts a hub engine nests
no own-org or hub repository — the canonical forbidden case being a nested `constitution` inside an
engine, which is both a mutual reference and a second drifting canon copy.

### Part 1 — fixture classification with the real gate

| Expected | Fixtures |
| --- | --- |
| PASS | `CLEAN` (third-party nested only) · `NONE` (engine has no `.gitmodules`) · `RECORDED-CLEAN-HEAD-DIRTY` (the **recorded** commit governs) · `STAGED-CLEAN-HEADREC-DIRTY` (a staged gitlink that differs from HEAD governs) · `NAME-PREFIX-NOT-HUB` (`someone/constitution-tools.git` — a name that merely *starts with* "constitution" is not the hub) · `RELATIVE-THIRDPARTY` (`../../ggml-org/llama.cpp.git`) |
| FAIL | `VASIC` · `HELIXDEV` · `HUB` (nested constitution) · `HELIXQA` (HelixDevelopment but not a hub name) · `FOREIGN-HUB-NAME` (`someone/constitution.git`) · `FOREIGN-HELIXCONSTITUTION` (`someone/HelixConstitution.git`) · `RELATIVE-OWNORG` (`../Containers.git` resolving to the engine's own organisation) · `RECORDED-DIRTY-HEAD-CLEAN` · `STAGED-DIRTY-HEADREC-CLEAN` |
| BLIND | `RELATIVE-UNRESOLVABLE` (too many `../` to resolve) |
| **SKIP** | `UNINIT` (no engine checked out) and `UNINIT-EMPTY-DIR` (the engine path is an **empty directory**, as `git submodule` leaves an uninitialised submodule) — exit `3`, never PASS |

`UNINIT-EMPTY-DIR` is the subtle one: git would happily find the **hub's** repository at that path, so
without a `--show-toplevel` check the gate inspects the parent and reports clean. Several fixtures
exist purely to kill a specific mutant: `HELIXQA` kills one that drops `helixdevelopment` from the
own-org set, `FOREIGN-HUB-NAME` and `FOREIGN-HELIXCONSTITUTION` kill ones that drop the hub-name
match, and `NAME-PREFIX-NOT-HUB` kills one that drops the regex end-anchor.

### Part 2 — gate mutants

The gate is copied to a scratch dir, one defect injected per mutant (`G4` drops `helixdevelopment`,
`G5` makes relative URLs unresolved, `G6` ignores the recorded commit, `G7` turns the SKIP `exit 3`
into `exit 0`), and every fixture is re-classified. Each mutant MUST change at least one verdict.

`G7` is the one to watch: a SKIP that reads as PASS is the "nothing inspected = clean" defect.

## Prerequisites

`bash`, `git`, `sed`, `cmp`, `mktemp -d`. Clears the caller's repository-locating git variables first
(`CL_GIT_SCRUB_VARS`). Throwaway fixtures only; the real repo is never touched.

## Usage examples

```bash
bash scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS` — every fixture classified as expected and every mutant killed |
| `1` | `META FAIL` — a misclassification or `mutant … SURVIVED` |
| `2` | environment error — the gate is missing |

House convention including `2`. The **gate's** own codes are `0` PASS / `1` FAIL / `2` BLIND /
`3` SKIP, so the SKIP fixtures expect `3` inside an overall `0`.

## What a FAIL means, and the top three causes

1. **`UNINIT-EMPTY-DIR` classified PASS** — an empty engine directory is read as a valid checkout, so
   the gate is auditing the hub's own repository and reporting clean (§11.4.201(6) false-null).
2. **`FOREIGN-HUB-NAME` passed** — someone else's `constitution.git` nested in an engine is permitted.
   The hub-name match is name-based by design (§11.4.28(C)) and dropping it reopens the drift risk.
3. **`RECORDED-DIRTY-HEAD-CLEAN` or `STAGED-…` misclassified** — the gate judges the wrong gitlink
   (working tree instead of the recorded or staged commit), so a dirty nested engine looks clean.

## Related scripts

- `scripts/gates/cm_hub_engine_no_ownorg_nesting.sh` — the gate.
- `scripts/gates/cm_helix_deps_manifest_present_mutation_test.sh` — the sibling §11.4.31 manifest sweep.
- `scripts/lib/resolve_deps.sh` — the single resolver a hub engine uses instead of nesting.
- `Constitution.md` §1.1, §11.4.28(C), §11.4.31, §11.4.201(6).

## Last verified

2026-12-05T04:20:00Z — read directly from
`scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh` (lines 1–30 and the mutant tail). Not executed here.
