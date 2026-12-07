# cm_badge_self_validated_mutation_test.sh — the §1.1 proof for `CM-BADGE-SELF-VALIDATED`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:21:00Z |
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

The paired mutation for `cm_badge_self_validated.sh` (§11.4.259 / §11.4.107(10)). The gate
asserts that the badge computer is *itself* a validated instrument: it exists, it is executable,
it names all three of its fixture classes (golden-good, golden-bad, negative-control), and its
own self-test exits `0`.

That last point is the whole reason this gate exists. A badge that reports `PASS` is worthless
unless the computer that produced it is proven to be able to produce `FAIL`. This gate refuses to
trust a badge computer whose self-test has never been able to fail.

The harness runs in a disposable `mktemp -d` tree (§11.4.84) and checks the reason code, not just
the exit status:

| Case | Fixture | Required verdict |
| --- | --- | --- |
| `T1` | golden-GOOD: executable, all three fixture classes named, self-test exits 0 | PASS |
| `T2` | the executable bit stripped | FAIL, citing `NOT_EXECUTABLE` |
| `T3` | restore | PASS |
| `T4` | the negative-control fixture-class marker stripped | FAIL, citing `NEGATIVE_CONTROL_FIXTURE_MISSING` |
| `T5` | restore | PASS |
| `T6` | the self-test now exits non-zero | FAIL, citing `SELFTEST_FAILED` |
| `T7` | restore | PASS |
| `T8` | the badge computer deleted entirely while the README still displays its badges | FAIL |

`T4` is the subtle one: with the negative-control class gone, the computer can still pass its
golden-good and golden-bad fixtures, so nothing else in the system notices that the instrument is
no longer capable of a false-positive refusal (§11.4.201(1)).

## Prerequisites

`bash`, the gate, a writable `${TMPDIR:-/tmp}`, `grep`, and `chmod` (for `T2`). The badge computer
the gate inspects is found by the gate; the harness only copies and mutates a scratch tree.

## Usage examples

```bash
bash scripts/gates/cm_badge_self_validated_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not — the gate is decoration |

**Finding — no environment/BLIND code.** Only `0` and `1` are defined; the prevailing convention
in `scripts/gates/` also provides `2` for environment error, so an unreadable tree is
indistinguishable here from a proven defect. Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`T6` passed** — a badge computer whose self-test fails is still accepted. This inverts the
   whole rule: the gate would then bless an instrument that has already demonstrated it cannot
   distinguish good from bad.
2. **`T4` passed** — the negative-control class is not required, so the self-test can only ever
   prove the happy path. That is the "an oracle that passes its golden-bad fixture is itself the
   bluff" case §11.4.107(10) names.
3. **`T8` passed** — the computer is gone and the badges are still displayed. Absence of the
   mechanism reading as health is the §11.4.201(6) false-null in its most literal form.

## Related scripts

- `scripts/gates/cm_badge_self_validated.sh` — the gate.
- `scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh`, `cm_badge_machine_derived_source_mutation_test.sh` — the sibling badge pairs.
- `scripts/badges/compute_badges.sh`, `scripts/badges/test_static_badges.sh` — the computer and its own test.
- `Constitution.md` §1.1, §11.4.259, §11.4.107(10), §11.4.201(1)(6).

## Last verified

2026-12-05T03:21:00Z — read directly from `scripts/gates/cm_badge_self_validated_mutation_test.sh`
(lines 1–145). Not executed here.
