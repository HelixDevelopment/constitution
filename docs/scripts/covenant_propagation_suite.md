# covenant_propagation_suite.sh — run the whole `CM-COVENANT-114-<N>-PROPAGATION` family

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
- [How §1.1 proves the family is not decoration](#how-11-proves-the-family-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Runs every gate in the propagation family — either the gates themselves or their
paired §1.1 mutation tests — and reduces them to a single verdict.

It ASSERTS one thing: **the family as a whole is green**, where "the family" is
read from the data pack (`covenant_propagation_anchors.tsv`), never from a
hand-maintained list. Adding a row to the data pack and regenerating the wrappers
adds a member to this suite with no edit here (§11.4.251).

This is the entry point you want for "are the propagation gates passing?" — do
not loop over `cm_covenant_114_*_propagation.sh` yourself and read `$?` from the
loop; the loop's last exit status is the *last gate's*, which is exactly the
instrument error that made a previous suite read `PASS 0 / FAIL 5` as exit 0.

## Prerequisites

- `bash`, `awk`.
- Sibling wrappers present (`covenant_propagation_wrappers_generate.sh --check`
  proves that) and the data pack `scripts/gates/covenant_propagation_anchors.tsv`
  readable. A missing or empty data pack is exit 2, never a vacuous PASS.
- For `mutations`, each member's `*_mutation_test.sh` present. They build and
  remove their own `mktemp` fixtures; the real tree is never mutated.

## Usage examples

```bash
# every propagation gate, against the canonical repo root
bash scripts/gates/covenant_propagation_suite.sh gates

# against a consumer fleet rooted elsewhere
bash scripts/gates/covenant_propagation_suite.sh gates --root /path/to/consumer

# prove none of the gates is decoration (§1.1)
bash scripts/gates/covenant_propagation_suite.sh mutations
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every entry exited 0 |
| `1` | at least one entry exited non-zero |
| `2` | environment error — bad mode, or the data pack is missing/empty |

There is **no SKIP code**. A per-carrier `SKIP` (a §11.4.35 pointer-inheritance
carrier) is a *line* inside a gate's output, not an exit status of the suite. If
you are looking for a "skipped, so assume fine" code, it does not exist here by
design: an unrun check must never be readable as a pass.

## What a FAIL means, and the top three causes

`1` means at least one member gate reported MISSING / DUPLICATED / DIVERGENT for
its anchor. The suite prints which entry failed; go read that gate's guide.

1. **A carrier genuinely lacks the anchor block.** The anchor landed in
   `Constitution.md` but its compact block was never added to `AGENTS.md` /
   `CLAUDE.md` / `QWEN.md` / `GEMINI.md`. Fix: add the block (byte-identical to
   its peers), not a bare `§11.4.N` citation — a citation is a *carrier*, not a
   block-start, and does not satisfy the check.
2. **A block diverged (the F7 class).** Two carriers both have the block but the
   bodies differ. Fix: make them byte-identical. This is the class a
   bare-literal-presence gate cannot see, which is why the family exists.
3. **A block was duplicated within one carrier.** An anchor restated twice in the
   same file is a FAIL, not "extra thorough". Fix: keep one.

## How §1.1 proves the family is not decoration

```bash
bash scripts/gates/covenant_propagation_suite.sh mutations
```

Each `cm_covenant_114_<N>_propagation_mutation_test.sh` mutates the condition its
gate asserts (deletes a block, duplicates it, diverges it) and requires the gate
to FAIL. A member whose mutation survives is unvalidated instrumentation
(§11.4.115(F)) — report it, do not document it as normal.

## Control-needle aspect (§11.4.201(7)(b))

This suite is a wrapper, so it adds no instrument of its own — but every member
it runs does, and the member's needle is the reason a "0 missing" verdict is
ever evidence: before trusting a zero-match MISSING on a carrier, the engine
self-tests its block-start regex against a synthetic line known to contain a
genuine block-start for *that* anchor, and aborts with exit 2 if the needle
itself fails to match. A `gates` run that reports everything PRESENT while
`bash scripts/gates/covenant_propagation_wrappers_generate.sh --check` says the
wrappers have drifted is a blind run, not a clean one.

## Internal behaviour

`gates` resolves the root once, prints the carrier-set size, then invokes each
wrapper with that same `--root`; it never re-derives the root per gate.
`mutations` delegates to the per-gate mutation wrappers. Neither mode writes to
the tree.

## Related scripts

- `covenant_propagation_wrappers_generate.sh` — generates the wrappers; `--check`
  is the drift gate.
- `lib/covenant_propagation_engine.sh` — the one real check every member shares.
- `covenant_propagation_anchors.tsv` — the data pack this suite iterates.
- `suite_verdict_set_check.sh` — validates a suite's *verdict set* (the
  `PASS: (x)/(y)/(z)` lines plus the tally) rather than its exit code alone.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_suite.sh`, 225 lines).
