# cm_release_tag_carry_mutation_test.sh — the §1.1 proof of the decimal-carry tag rule, including SKIP `4` and the operator's own wrong tag

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:58:00Z |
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

The paired mutation for `cm_release_tag_carry.sh` (`CM-RELEASE-TAG-CARRY`, §11.4.151 decimal-carry
clause and §11.4.235(E.5)). The gate asserts a release tag's dotted numeric group increments by **decimal
carry** (`-0.0.9 → -0.1.0`), never by widening a position (`-0.0.10`) and never by resetting.

The test runs in **both modes** — a tag list file and a real throwaway git repository — which is the part
to notice: a rule about tag names must be proven against the tag machinery itself, not only against a text
file. `HELIX_RELEASE_PREFIX=p` runs additionally prove the environment prefix is honoured.

| Required | Fixtures |
| --- | --- |
| FAIL (`1`, `VERDICT: FAIL`) | `p-1.0.0-dev-0.0.10` (**the operator's own wrong tag**), a 2-digit middle position, a 2-digit release-id position (`p-1.0.10`), a leftmost leading zero, a dash-joined numeric pair, and a bad tag hidden among good ones (in both modes) |
| PASS (`0`, `VERDICT: PASS`) | the carried successor `-0.1.0`, the full ladder `0.0.8` / `0.0.9` / `0.1.0`, `-0.9.9 → -1.0.0`, a growing **leftmost** position (`p-10.0.0`), a non-numeric suffix (`-rc1`), and a **foreign-prefix** tag with a no-carry shape — not this project's tag, so ignored (§11.4.201(1)) |
| SKIP (`4`) | no prefixed tag at all; a declared exemption with a decision ref |
| ERROR (`2`) | no prefix, missing input, both inputs supplied, an unknown flag |

`p-1.0.0-dev-0.0.10` is listed first on purpose: it is the shape the operator actually produced, and the
gate exists because that tag is wrong — a position can carry, it cannot widen.

`p-10.0.0` is the counter-case that stops an over-strict gate: the **leftmost** position may grow (there
is nothing to its left to carry into), so refusing it would be a false positive. The `-rc1` case covers
the "suffix, not a position" reading.

## Prerequisites

`bash`, `git`, and the sibling gate. Creates and removes a temp fixture dir (trap-cleaned); the only git
writes are inside the throwaway repository. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_release_tag_carry_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved exactly as required |
| `1` | a case misbehaved |
| `2` | environment error |

**Finding — the gate uses `4` for SKIP, not the house `2`.** `cm_release_tag_carry.sh` reserves `2` for
ERROR (bad invocation) and `4` for SKIP (no prefixed tag, or a declared exemption). That is coherent — a
SKIP genuinely differs from a usage error — but it is a **third** convention in this directory (after the
`0/1/2` and `0/1/4` families), and a consumer that treats any non-zero as FAIL will misread a legitimate
SKIP. Reported to the conductor; the test's own contract is the plain `0/1/2`.

The final line is `META: <n> cases, ALL PASS|FAILURES`, and the process exits with the failure count.

## What a FAIL means, and the top three causes

1. **The `-0.0.10` case passed** — a widened position is accepted, so the next tag after `-0.0.9` can be
   `-0.0.10` and the §11.4.151 monotonic order breaks for every consumer that sorts lexically.
2. **`p-10.0.0` failed** — a growing leftmost position is refused. That over-refusal blocks a legitimate
   successor and will be worked around by hand-editing tags.
3. **The foreign-prefix case failed** — another project's tag is being judged. In a shared tag namespace
   that turns the gate red for reasons the project cannot fix.

## Related scripts

- `scripts/gates/cm_release_tag_carry.sh` — the gate.
- `scripts/gates/cm_version_increment_on_deploy_mutation_test.sh` — the deploy-time increment pair, which also implements the carry check.
- `Constitution.md` §1.1, §11.4.151, §11.4.235(E.5), §11.4.201(1).

## Last verified

2026-12-05T04:58:00Z — read directly from `scripts/gates/cm_release_tag_carry_mutation_test.sh`
(lines 1–34 and the tail). Not executed here.
