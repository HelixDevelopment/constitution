# cm_no_byte_identical_fork_mutation_test.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:31:44Z |
| Status | active |
| Status summary | Paired §1.1 mutation test for the CM-NO-BYTE-IDENTICAL-FORK gate |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it exercises](#what-it-exercises)
- [Mutations (the asserted condition is what changes)](#mutations-the-asserted-condition-is-what-changes)
- [Control needles (the false-positive guards)](#control-needles-the-false-positive-guards)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

The paired §1.1 proof for `CM-NO-BYTE-IDENTICAL-FORK`: it demonstrates that the gate is genuinely
load-bearing, not decoration. A gate that cannot fail mints no verdict (§11.4.115(F)), so
this test mutates the CONDITION the gate asserts — never an artefact the gate merely reads
(D43) — and requires the gate to FAIL for the right reason each time.

It also carries CONTROL NEEDLES. A gate that rejects everything would otherwise score
full marks while being useless, so the same run asserts that legitimate, compliant states
are NOT rejected.

## Prerequisites

- bash 4+ and coreutils. `cm_mandatory_translation_review_mutation_test.sh` also needs
  `python3`; without it that test reports SKIP rather than a false PASS.
- No credentials and no network: every fixture is synthetic and lives in a disposable
  `mktemp -d` scratch tree, removed by an `EXIT` trap. The real working tree is never
  modified (§11.4.84).

## Usage

```
scripts/gates/cm_no_byte_identical_fork_mutation_test.sh
```

`10` cases. Exit `0` = every case behaved as designed; exit `1` = at least one case
behaved wrongly (the offending gate output is printed, indented, under the failing case).

## What it exercises

SKIP when the scan is disabled; golden-good on two distinct files; three control needles
(near-identical pair, `tests/fixtures` copies, allowlisted pair); condition mutations for
byte-identity, a withdrawn allowlist, a missing scan root and an empty corpus; and
restore-to-PASS.

## Mutations (the asserted condition is what changes)

condition mutations: a byte-identical copy created beside the original; the allowlist withdrawn so the same pair is a fork again; a declared scan root that does not exist; a scan root with zero candidate files (must be BLIND, not PASS)

## Control needles (the false-positive guards)

a near-identical pair differing only in one configuration line (the case this text instrument must NOT decide), byte-identical copies under `tests/fixtures/`, and an allowlisted pair with a stated reason

## Edge cases

- Each case prints `ok N — <label> (rc=<rc>)`, so a failure names the exact mutation.
- The gate is re-run against a restored golden-good fixture at the end, proving the gate
  re-evaluates live rather than latching a verdict.
- Config that disables the check outright is asserted to be SKIP (exit 3), never PASS.

## Related scripts

- `scripts/gates/cm_no_byte_identical_fork.sh` — the gate under test.
- `docs/scripts/cm_no_byte_identical_fork.md` — that gate's user guide.
- `§1.1` · `§11.4.115(F)` · `§11.4.201(1)` — the rules this pairing enforces.

## Last verified date

2026-12-06 — run against this tree; all 10 cases behaved.
