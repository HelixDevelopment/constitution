# covenant_propagation_wrappers_generate.sh — generate / drift-check the propagation wrapper family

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
- [How §1.1 proves the generator's `--check` is not decoration](#how-11-proves-the-generators---check-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Writes (or, with `--check`, verifies) every `cm_covenant_114_<N>_propagation.sh`
wrapper and its paired `*_mutation_test.sh` from the data pack
`covenant_propagation_anchors.tsv`.

It ASSERTS, in `--check` mode: **every wrapper on disk is byte-identical to what
the data pack would generate**. That is the anti-drift invariant for a generated
artifact (§11.4.77): a hand-edited wrapper is a near-identical fork (§11.4.251)
and a fork is a defect surface nobody owns.

This script is why the 110 wrappers are safe to keep: they carry only their own
gate name (required so the §11.4.227(A) gate ledger's structural
`grep --include='*.sh'` instrument can see a real executable gate site); all
behaviour lives once in `lib/covenant_propagation_engine.sh`.

## Prerequisites

- `bash`, `awk`, `sed`, `cmp`.
- The data pack readable and non-empty beside the script. Empty or missing is
  exit 2 — never "nothing to generate, all fine".

## Usage examples

```bash
# rewrite every wrapper from the data pack (after adding a row)
bash scripts/gates/covenant_propagation_wrappers_generate.sh

# the gate: no drift between data pack and wrappers on disk
bash scripts/gates/covenant_propagation_wrappers_generate.sh --check
```

Run `--check` before every commit that touches the data pack, the engine, or any
`cm_covenant_114_*_propagation.sh`.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | wrappers written (default mode) / no drift (`--check`) |
| `1` | drift detected (`--check` only) — nothing was written |
| `2` | environment error — data pack missing or empty |

`--check` is read-only: it writes to a `mktemp` scratch directory and compares
there, so a `1` never leaves a half-updated tree.

## What a FAIL means, and the top three causes

`1` from `--check` means the tree and the data pack disagree.

1. **Someone hand-edited a wrapper.** The wrapper's header says "edit the engine
   or the data pack, never this file by hand" — this is exactly that. Fix:
   `bash scripts/gates/covenant_propagation_wrappers_generate.sh` and re-review
   the *engine* change instead.
2. **A data-pack row was added without regenerating.** Fix: run the generator,
   then commit the new wrapper + its mutation test.
3. **The engine's wrapper template changed but the wrappers were not
   regenerated.** Same fix — regenerate; do not patch individual files.

## How §1.1 proves the generator's `--check` is not decoration

Each generated wrapper ships its own `cm_covenant_114_<N>_propagation_mutation_test.sh`
(the generator emits both). Those mutations prove the *check* refuses a mutated
tree; to prove the *drift gate* itself bites, hand-edit one character in any
wrapper and re-run `--check` — it must exit 1. A `--check` that still exits 0
after a deliberate edit is blind instrumentation: report it, do not work around it.

## Control-needle aspect (§11.4.201(7)(b))

The generator is a writer, not a scanner, so the classic "blind scan reads clean"
trap applies in the inverse direction: a data pack that parses to *zero* rows
would make `--check` vacuously green. Exit 2 on an empty pack is the guard. If
you ever see `--check` claim "no drift" while `covenant_propagation_suite.sh
gates` reports a carrier-set size of zero, the instrument is blind, not clean.

## Internal behaviour

Reads the TSV (`#`-comments and blank lines inert), and for each
`<gate-name>\t<anchor-number>` row emits a wrapper that resolves its anchor by
*gate name* at run time. It never derives an anchor number from the wrapper's
filename (§11.4.6 — a mis-derived anchor would silently check the wrong rule).
Wrappers are `chmod +x`'d.

## Related scripts

- `covenant_propagation_suite.sh` — runs the family.
- `lib/covenant_propagation_engine.sh` — the shared check.
- `lib/covenant_propagation_mutation_engine.sh` — the shared mutation logic.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_wrappers_generate.sh`, 233 lines).
