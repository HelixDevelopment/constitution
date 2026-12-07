# scanner_gate_false_positive_repairs_test.sh — the scanner gates still refuse defects and still accept clean trees

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A cross-gate behaviour suite (622 lines) that exercises a set of scanner-class
gates against crafted trees and requires both directions to hold:

- **golden-bad** — a planted defect must still produce a FAIL;
- **golden-good** — a clean tree must still PASS (no false-positive refusal);
- **determinism x3** — three runs over the same tree produce identical output;
- **read-only** — the scanned tree is byte-identical after six runs.

It ASSERTS §11.4.201's two-sided contract: **a false-positive refusal is a
FAIL-bluff exactly as a false-negative pass is a PASS-bluff**, and a scanner that
mutates what it scans is not an instrument.

## Prerequisites

- The scanner gates under test, present and executable.
- `bash`, `mktemp`, `sha256sum` (for the tree digest), `timeout`.

## Usage examples

```bash
bash scripts/gates/scanner_gate_false_positive_repairs_test.sh
```

Read the last two lines: `RESULT: <pass> ok, <fail> failed, <skip> skipped` and
the exit status.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every assertion passed (`fail=0`) |
| `1` | at least one assertion failed (the script ends `[ "$fail" -eq 0 ]`) |

There is **no explicit BLIND code**: an environment that cannot run the scanners
surfaces as ordinary failed assertions (`1`) rather than `2`. That is a real
deviation from the `2 = BLIND` convention and worth knowing when a run fails for
environmental reasons — read the `not ok` lines before hunting for a defect.

## What a FAIL means, and the top three causes

1. **A gate stopped refusing a planted defect.** The regression direction that
   matters most: a gate that no longer fails is decoration. Fix the gate.
2. **A gate refused a clean tree.** The false-positive direction: an operator
   learns to bypass guards. Fix the gate's predicate, and add the carrier shape to
   its golden-FALSE fixture set.
3. **Non-determinism or mutation.** Output differs across three identical runs, or
   the scanned tree's digest changed after six runs (reported explicitly as
   `idempotency/read-only: scanned tree byte-identical after 6 runs`). A scanner
   that writes cache files into the tree it audits will fail this, and should.

## How §1.1 proves it is not decoration

This suite *is* the §1.1 layer for the scanner family: each case is a mutation of
the condition a gate asserts, paired with its golden-FALSE control. The
determinism-x3 check additionally bounds §11.4.50 — a gate whose verdict varies
run to run cannot be a gate.

## Control-needle aspect (§11.4.201(7)(b))

The negative-control cases (a tree that *mentions* a forbidden token in a comment
or a commit message) are the needles: without them, "the gate refuses defects" is
indistinguishable from "the gate refuses everything". `skip` counts are printed
separately so a skipped case is never silently absorbed into `ok`.

## Internal behaviour

Builds a `mktemp` sandbox per case group, writes fixture trees, runs each scanner
with an explicit root, compares exit status and output, sums the tree digest
before and after, and tallies `pass` / `fail` / `skip`.

## Related scripts

- `cm_instrument_trap_scan.sh` — the instrument-trap scanner this family guards.
- `cm_guard_asserts_real_condition.sh` — the single-gate form of the same
  two-sided contract.
- `lib/control_needle.sh` — the shared needle helper.

## Last verified date

2026-12-04 (read against `scripts/gates/scanner_gate_false_positive_repairs_test.sh`, 622 lines).
