# cm_upstream_parity_mutation_test.sh — the §1.1 proof that BEHIND, DIVERGED, UNREACHABLE and EMPTY all stop being a pass

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:18:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Case families](#case-families)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for §11.4.299's tooling: `scripts/sync/verify_upstream_parity.sh` and
`push_all_upstreams.sh` (`CM-UPSTREAM-PARITY-AFTER-MERGE`). The parity verifier asks whether a landed tip
is on **every** declared upstream; a verifier that returned `0` on a `BEHIND`, `DIVERGED`, `UNREACHABLE` or
empty state would be the PASS-bluff the anchor forbids.

The fixture is throwaway local **bare repositories** standing in for the upstreams of a throwaway work
repository. The tool's own logic is what is under test here — the anchor's live proof is the per-upstream
`git ls-remote` read-back, which this test cannot perform.

### Case families

- `M1`..`M27` — parity states and refusals (the `RESULT:` line prints the real expectation count, so the
  number in this guide is not authoritative);
- `L1`..`L5` — the **local** leg (`verify_constitution_latest.sh --root`), e.g.
  `L3` after a fast-forward plus pin → `0`, `L4` a nested submodule uninitialised → `1`,
  `L5` the constitution upstream unreachable → `2`.

`L4`/`L5` are the shape that matters: an uninitialised nested submodule and an unreachable upstream are
both "cannot confirm", and both must be non-zero. `L5` distinguishes them with `2` (cannot determine)
rather than `1` (a confirmed fault) — the conservative-safe split.

**No case force-pushes.** "Behind" upstreams are **recreated** rather than rewritten, which is the same
§11.4.113 discipline the tool itself enforces.

## Prerequisites

`bash`, `git`, `mktemp -d`, and the two sync tools. Everything lives under `$TMPDIR`.

## Usage examples

```bash
bash scripts/gates/cm_upstream_parity_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all cases as expected — `RESULT: <n> pass, 0 fail` |
| `1` | a case differed (`RESULT: … <n> fail`) |
| `2` | environment fault |

Each case states its expected exit code (`expect "<label>" <want> <got>`), so a mismatch names the case
rather than a bare count.

## What a FAIL means, and the top three causes

1. **A `BEHIND` or `DIVERGED` case returned `0`** — "merged is not delivered until pushed" is unenforced,
   and a landing is reported complete while mirrors still lag (§11.4.299(A)).
2. **`L5` returned `1` instead of `2`** — an unreachable upstream is reported as a confirmed fault. That
    conflates "cannot determine" with "is wrong", which is exactly the distinction the anchor's
    `UNREACHABLE` verdict exists for.
3. **`L4` returned `0`** — an uninitialised nested submodule reads as parity. A fresh clone would then be
    unable to check out what the parent records (§11.4.233(G)).

## Related scripts

- `scripts/sync/verify_upstream_parity.sh`, `scripts/sync/push_all_upstreams.sh`, `scripts/sync/verify_constitution_latest.sh` — the tools under test.
- `scripts/gates/cm_gitlink_on_remote_mutation_test.sh` — the publishedness half of the same submodule surface.
- `Constitution.md` §1.1, §11.4.299, §11.4.113, §11.4.233(G).

## Last verified

2026-12-05T05:18:00Z — read directly from `scripts/gates/cm_upstream_parity_mutation_test.sh`
(lines 1–12 and the tail). Not executed here.
