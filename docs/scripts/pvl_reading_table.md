# pvl_reading_table — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:21:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The digest contract](#the-digest-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/pvl_reading_table.py` (248 lines).
Consumer: [`check_provisional_verification_lines`](check_provisional_verification_lines.md).

## Overview

The **reading table** of the verification-line checker (CON-423 r8): how a person reads a character,
derived from **ICU** (Unicode UTS #39 confusable skeletons, NFKD, case folding, and the
`Default_Ignorable_Code_Point` property) instead of a hand-kept list.

The problem it solves: the verification line is written by a human and parsed by a machine, so a
look-alike character (Cyrillic `а` for Latin `a`, a zero-width joiner, a full-width bracket) can make a
forged line read correct to a person and wrong to the parser — or the reverse. A hand-kept table of
"characters that look the same" is always incomplete; ICU's data is not.

## Prerequisites

- `python3` with ICU data available for `--write` / `--print` (a fresh build needs the Unicode data).
- The checker carries the *result* as a string, so the **checker itself needs no ICU at run time**.

## Usage

```sh
python3 -I scripts/validation/pvl_reading_table.py --check   # exit 0 when the embedded table equals a fresh build
python3 -I scripts/validation/pvl_reading_table.py --print   # print what a fresh build gives
python3 -I scripts/validation/pvl_reading_table.py --write   # rewrite the table embedded in the checker
```

## Exit codes / failure contract

| Mode | `0` | non-zero |
| --- | --- | --- |
| `--check` | embedded == fresh build | the table drifted (a Unicode upgrade, or an edit) |
| `--print` / `--write` | printed / written | could not build |

`--check` is the gate: a silent divergence between the embedded table and ICU's current answer means
the checker accepts what a person cannot read, or refuses what a person can. Neither is acceptable
silently.

## The digest contract

The checker stores the table between `# BEGIN READING TABLE` and `# END READING TABLE` with
`READING_TABLE_SHA256`, and **refuses to run** when the embedded table does not match the digest. That
refusal is the important behaviour: a table edited in place by hand would otherwise be accepted and
used, and the "ICU-derived" claim would become false without anything detecting it.

## Edge cases

- A Unicode data upgrade changes the answer. `--check` fails, `--write` regenerates, and the digest
  updates — a deliberate, reviewable change rather than a silent one.
- A host without ICU data cannot rebuild the table; it can still **check** against the embedded digest
  and run the checker. That asymmetry is deliberate: verification must not require the network or a
  particular ICU build.
- Do not extend the table by hand. Every hand-added entry is a claim that ICU is wrong, and the file's
  own design treats that as a divergence to explain, not a patch to apply.

## Internal behaviour

Build the skeleton map from ICU (UTS #39 + NFKD + case folding + Default_Ignorable) → serialise
deterministically → `--print` emits it, `--write` replaces the marked region and recomputes the digest,
`--check` compares.

## Related scripts

- [`check_provisional_verification_lines`](check_provisional_verification_lines.md) — the consumer.
- §11.4.273 — the control-needle discipline that makes a "no drift" result meaningful.

## Last verified date

2026-12-05 — docstring, the three modes and the digest contract read at this revision. Not executed.
