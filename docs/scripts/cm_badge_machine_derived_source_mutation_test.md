# cm_badge_machine_derived_source_mutation_test.sh — the §1.1 proof for `CM-BADGE-MACHINE-DERIVED-SOURCE`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:20:00Z |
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

The paired mutation for `cm_badge_machine_derived_source.sh` (§11.4.259). The gate asserts that
every README badge has a matching **provenance entry** in `docs/BADGES.md` carrying a non-empty
`Source:` — i.e. the colour is machine-derived and traceable, never hand-typed. The defect it
closes is §11.4.6 fabrication in the one place a reader is most likely to trust an unsourced
number.

The harness runs the gate as `--root <scratch> --readme README.md --provenance docs/BADGES.md`
against a disposable `mktemp -d` tree, so the real README and the real `docs/BADGES.md` are never
touched (§11.4.84). Each FAIL case must cite `NO_PROVENANCE_ENTRY`.

| Case | Fixture | Required verdict |
| --- | --- | --- |
| `T1` | golden-GOOD: two badges, both with provenance entries | PASS |
| `T2` | the whole `Security` section removed from `docs/BADGES.md` | FAIL, citing `NO_PROVENANCE_ENTRY` |
| `T3` | restore | PASS |
| `T4` | the section present but its `Source:` value emptied | FAIL, citing `NO_PROVENANCE_ENTRY` |
| `T5` | restore again | PASS |
| `T6` | **false-positive guard**: no badge row at all | PASS (vacuous) |

`T4` is the interesting one: the *heading* is still there, so a naive presence check passes. Only
checking that `Source:` has content catches it — which is the difference between "the section
exists" and "the badge is sourced".

## Prerequisites

`bash`, the gate, a writable `${TMPDIR:-/tmp}`, and `grep`. The harness greps the gate output for
the expected reason code, so a refusal for any *other* reason does not count as a pass.

## Usage examples

```bash
bash scripts/gates/cm_badge_machine_derived_source_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not — the gate is decoration |

**Finding — no environment/BLIND code.** Only `0` and `1` are defined; the prevailing convention
in `scripts/gates/` also provides `2` for environment error. An unwritable temp dir or a missing
gate is therefore indistinguishable from a genuine failure. Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`T2` or `T4` passed** — the gate is checking that a provenance *heading* exists rather than
   that the entry has a usable `Source:`. Tighten the gate to require non-empty content.
2. **`T3`/`T5` restore failed** — a stale read or a cached verdict; the gate must re-evaluate on
   every run or a FAIL can never be cleared by fixing the source.
3. **`T6` failed** — no badge row is being treated as a violation. Absence of the subject is not
   a violation of the subject's rule (§11.4.201(1)).

## Related scripts

- `scripts/gates/cm_badge_machine_derived_source.sh` — the gate.
- `scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh`, `cm_badge_self_validated_mutation_test.sh` — the sibling badge pairs.
- `scripts/badges/compute_badges.sh` — writes the provenance file the gate reads.
- `Constitution.md` §1.1, §11.4.259, §11.4.86, §11.4.201(1).

## Last verified

2026-12-05T03:20:00Z — read directly from
`scripts/gates/cm_badge_machine_derived_source_mutation_test.sh` (lines 1–120). Not executed here.
