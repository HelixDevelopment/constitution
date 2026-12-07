# cm_agent_extension_surface_complete_mutation_test.sh — proves the surface gate is load-bearing

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [The mutants](#the-mutants)
- [Edge cases / anti-tautology checks](#edge-cases-anti-tautology-checks)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh` is the paired
§1.1 mutation test for
[`cm_agent_extension_surface_complete.sh`](cm_agent_extension_surface_complete.md).
It disables ONE invariant of the gate at a time in a temp copy and requires the
functional suite to FAIL: a guard never observed failing on the genuinely-broken
artifact is unvalidated instrumentation (§11.4.115(F)).

## Prerequisites

`bash`, `python3` (the exact-string mutation edit), `cmp`, `mktemp`. The subject
gate and `tests/extensions/test_agent_extension_surface.sh` must both exist.

## Usage

```bash
bash scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh
bash scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh --quiet
```

Exit `0` = every mutant killed · `1` = at least one survived, was byte-identical
(a no-op), or did not parse.

## The mutants

| Id | Invariant disabled | Suite case that must fail |
| --- | --- | --- |
| M1 | A1 every extension-directory entry is classified | C2 (unexplained entry) |
| M2 | A2 a managed entry is a symlink to its canonical source | C4 (copy drift) |
| M3 | A3 an external entry is not a symlink | C7 (mis-classification) |
| M4 | A4 every registered package is declared | C8 (undeclared package) |
| M5 | A5 one capability, one live implementation | C9 / C10 (duplicate) |
| M6 | A6 a REACHABLE capability cell resolves | C12 (over-claim) |
| M7 | no Pi surface is BLIND, not PASS | C15 (BLIND) |

## Edge cases / anti-tautology checks

Each mutant is refused as evidence unless it (1) differs byte-for-byte from the
gate (a no-op edit cannot masquerade as a kill) and (2) still parses under
`bash -n` (a syntax break cannot masquerade as a kill). A mutation anchor that is
not unique in the gate is reported BROKEN rather than silently mutating the wrong
site.

## Internal behaviour

For each mutant: copy → exact-string replacement → `cmp` → `bash -n` → run the
suite with `GATE_UNDER_TEST=<mutant>` → classify KILLED / SURVIVED. Everything
happens inside one `mktemp -d` sandbox removed by the EXIT trap; the real tree is
never mutated (§11.4.84).

## Related

- Gate: `scripts/gates/cm_agent_extension_surface_complete.sh`
- Suite: `tests/extensions/test_agent_extension_surface.sh`
- §1.1, §11.4.115(F), §11.4.201, §11.4.224, §11.4.84

## Last verified

2026-12-05 — 7 mutants, 7 killed, 0 survived, 0 broken.
