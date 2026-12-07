# cm_llmctl_submodule_nonrecursive_mutation_test.sh — the §1.1 proof that the RECORDED pin governs, and that re-entry via `containers` is caught

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:42:00Z |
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

The paired mutation for `cm_llmctl_submodule_nonrecursive.sh`
(`CM-LLMCTL-SUBMODULE-NONRECURSIVE`, §11.4.277(B)). The gate asserts the vendored `llmctl` submodule is
declared non-recursive — it must not re-enter this constitution (or `containers`), which would create a
nested canon copy and a mutual reference.

Throwaway git fixtures built with plumbing; the real repo is never touched.

| Expected | Fixtures |
| --- | --- |
| PASS | `CLEAN` (marker present, finite constitution + containers pins) · `UNINIT` (submodule not checked out) · `RECORDED-CLEAN-HEAD-DIRTY` — the **recorded** llmctl commit is clean while the checked-out HEAD would re-enter |
| FAIL | `NO-MARKER` · `NO-ENTRY` · `REENTRY-PATH` (the pinned tree has `submodules/llmctl`) · `REENTRY-DEEP` (an entry named `llmctl` at a nested path) · `REENTRY-GITMODULES` (the pin's `.gitmodules` url names this constitution) · `VIA-CONTAINERS` (the containers pin re-enters) · `RECORDED-DIRTY-HEAD-CLEAN` |
| BLIND (`2`) | `UNRESOLVABLE constitution pin` · `UNRESOLVABLE containers pin` |

`RECORDED-CLEAN-HEAD-DIRTY` / `RECORDED-DIRTY-HEAD-CLEAN` are the pair that matters: the gate judges the
**recorded** gitlink, not the checkout. A developer's working-tree state must not decide a governance
verdict, and the two fixtures pin both polarities so a gate reading HEAD cannot pass by luck.

`VIA-CONTAINERS` closes the indirect route — the `containers` submodule re-entering this constitution is
the same defect one hop away.

## Prerequisites

`bash`, `git`, `mktemp -d`. Fixtures are built with git plumbing. Clears the caller's
repository-locating git variables first (`CL_GIT_SCRUB_VARS`).

## Usage examples

```bash
bash scripts/gates/cm_llmctl_submodule_nonrecursive_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `✅ META PASS: CM-LLMCTL-SUBMODULE-NONRECURSIVE is a genuine (non-bluff) gate` |
| `1` | `❌ META FAIL: a fixture was misclassified` |
| `2` | environment error |

A `LARGE-ENTRY without the marker must FAIL` case is also present — a big `.gitmodules` without the
non-recursive marker is still a violation, so size never substitutes for the marker.

## What a FAIL means, and the top three causes

1. **`VIA-CONTAINERS` passed** — the re-entry through the containers pin is unseen, and the engine now
   inherits a second canon copy indirectly.
2. **`RECORDED-DIRTY-HEAD-CLEAN` passed** — the gate reads the checkout rather than the recorded commit,
   so a clean local HEAD hides a dirty recorded pin (or the reverse).
3. **An `UNRESOLVABLE` pin classified PASS or FAIL instead of `2`** — an unreadable pin is being judged.
   BLIND is the only honest answer.

## Related scripts

- `scripts/gates/cm_llmctl_submodule_nonrecursive.sh` — the gate.
- `scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh` — the general §11.4.28(C) nesting proof this narrows.
- `submodules/llmctl/helix-deps.yaml` — the pinned tree the fixtures model.
- `Constitution.md` §1.1, §11.4.277(B), §11.4.28(C).

## Last verified

2026-12-05T04:42:00Z — read directly from
`scripts/gates/cm_llmctl_submodule_nonrecursive_mutation_test.sh` (lines 1–18 and the tail). Not executed here.
