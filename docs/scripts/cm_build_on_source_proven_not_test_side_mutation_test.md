# cm_build_on_source_proven_not_test_side_mutation_test.sh — the §1.1 proof of a genuine DUAL-assertion guard

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:10:00Z |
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

The paired mutation for `cm_build_on_source_proven_not_test_side.sh` (§11.4.235(A)). The gate asserts
that **source-correctness alone triggers the build**: test-instrumentation hardening may run in
parallel but must not hold the build behind it.

This is the clearest **dual-assertion** guard in the directory, and the reason it needs one is worth
stating: a gate that only ever refuses could be satisfied by any non-zero exit, while a gate that
only ever passes would be no gate at all. So the mutation set covers both polarities plus the two
honest-SKIP paths.

| Fixture | Markers | Required |
| --- | --- | --- |
| `BAD-A` (FAIL-A) | `source_review_go` PRESENT, `build_launched` ABSENT, `test_instrumentation_blocking` PRESENT | FAIL — the build is held behind test-side work while source already has its GO |
| `BAD-B` (FAIL-B) | `build_launched` PRESENT, `source_review_go` ABSENT | FAIL — the build launched with no source-review GO |
| `GOOD` | `source_review_go` PRESENT, `build_launched` PRESENT, blocking ABSENT | PASS |
| `NEG-CTRL` | `source_review_go` PRESENT, `build_launched` ABSENT, blocking ABSENT | PASS — a **normal in-flight** state (GO in hand, build not yet launched, nothing blocking) must NOT fire FAIL-A |
| `SKIP-CYCLE` | neither `go` nor `build` | exit `0` — honest SKIP |
| `SKIP-NOCONF` | no `--config` supplied at all | exit `0` — honest SKIP |

`NEG-CTRL` is the load-bearing one. Without it, a gate that refuses every not-yet-built cycle would
satisfy `BAD-A` and block all healthy work (§11.4.201(1)). `BAD-B` closes the opposite direction: the
anchor's whole point is that the build's GO-signal **is** source-correctness, so a build without that
GO is the violation, not the complement of it.

## Prerequisites

`bash` and the sibling gate. Fixtures are disposable marker files plus config files under a temp dir,
trap-cleaned. No network, no commit, no build. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_build_on_source_proven_not_test_side_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the gate FAILs on both violations AND PASSes on clean + negative-control + both SKIP paths |
| `1` | a discriminator case did not behave as required |
| `2` | environment error — the gate script is missing |

House convention including `2`.

## What a FAIL means, and the top three causes

1. **`NEG-CTRL` failed** — the gate refuses a legitimate in-flight cycle. Every team that has source
   reviewed and not yet built is now blocked, and the rule will be bypassed rather than fixed.
2. **`BAD-B` passed** — a build launched with no source-review GO is accepted. That is the §11.4.235(A)
   violation in its purest form: unproven source reaching an artifact.
3. **A SKIP path returned non-zero** — "nothing to assert yet" is being read as a violation. Absence
   of a cycle is not a failed cycle (§11.4.3).

## Related scripts

- `scripts/gates/cm_build_on_source_proven_not_test_side.sh` — the gate.
- `scripts/gates/cm_version_increment_on_deploy_mutation_test.sh` — its §11.4.235(B) sibling.
- `Constitution.md` §1.1, §11.4.235(A), §11.4.201(1), §11.4.107(10), §11.4.3.

## Last verified

2026-12-05T04:10:00Z — read directly from
`scripts/gates/cm_build_on_source_proven_not_test_side_mutation_test.sh` (lines 1–44 and the tail). Not executed here.
