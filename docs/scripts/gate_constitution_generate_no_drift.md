# gate_constitution_generate_no_drift.sh — delegating shim for the constitution index freshness gate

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

A 13-line delegating shim. It `exec`s `scripts/gates/cm_constitution_index_fresh.sh`
with the repository root pre-resolved, so the "regenerate the constitution index
and diff" check and the "is the checked-in index fresh" gate can no longer drift
apart.

It ASSERTS, by delegation: **the index generated from `Constitution.md` matches
the index on disk** (see `cm_constitution_index_fresh.md` for the real semantics).

## Prerequisites

- `cm_constitution_index_fresh.sh` present and executable under
  `scripts/gates/`. If it is missing, the `exec` fails and you get the shell's
  own status, not a gate verdict — that is the one failure mode this shim cannot
  report cleanly.

## Usage examples

```bash
bash scripts/gates/gate_constitution_generate_no_drift.sh
bash scripts/gates/gate_constitution_generate_no_drift.sh --root /path/to/checkout
```

## Exit-code contract

The shim defines **no exit codes of its own**; `exec` replaces the process, so the
exact contract is the delegate's:

| Code | Meaning |
| --- | --- |
| `0` | index fresh |
| `1` | drift — regenerate and commit the index |
| `2` | BLIND (previously, and the reason the shim exists: the raw generator's `rc` under `set -e`) |

The history matters: before the shim, this path could return the generator's raw
non-zero status, which callers misread. `2` is the honest BLIND for "the generator
could not run".

## What a FAIL means, and the top three causes

1. **`Constitution.md` was edited without regenerating the index.** Fix: run the
   generator, commit the regenerated index in the same commit as the anchor change
   (§11.4.77 — a generated artifact needs a committed regeneration mechanism).
2. **The generator itself changed and the index was not rebuilt.** Same fix.
3. **`2`** — generator missing/unreadable, or the input path does not resolve.
   Fix the environment; do not treat `2` as a soft pass.

## How §1.1 proves it is not decoration

The delegate is paired with `cm_constitution_index_fresh_mutation_test.sh`, which
edits `Constitution.md` (or the index) and requires `1`. Because this shim only
delegates, the pair covers both entry points — but a shim that stopped delegating
would silently lose that coverage, which is why its own presence is worth a
one-line review on any change here.

## Control-needle aspect (§11.4.201(7)(b))

The shim does no scanning, so the blind-scan trap is the delegate's. The one
shim-specific trap: if `here` resolves wrong (for example when this file is copied
instead of inherited by reference, §11.4.177), the `exec` targets the wrong tree
and a fresh index in *that* tree reads as a pass for yours. Prefer the inherited
path; never vendor a copy.

## Internal behaviour

Resolves `here` as two directories above the script, then
`exec bash "$here/scripts/gates/cm_constitution_index_fresh.sh" --root "$here" "$@"`.
Every caller argument is forwarded unchanged, so flag support is the delegate's.

## Related scripts

- `cm_constitution_index_fresh.sh` — the real gate.
- `cm_constitution_index_fresh_mutation_test.sh` — its §1.1 pair.

## Last verified date

2026-12-04 (read against `scripts/gates/gate_constitution_generate_no_drift.sh`, 13 lines).
