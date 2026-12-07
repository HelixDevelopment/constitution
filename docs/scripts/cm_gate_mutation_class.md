# cm_gate_mutation_class.sh — does a paired mutation test mutate the CONDITION or only the ARTEFACT?

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why this exists](#why-this-exists)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [How it decides — and what it refuses to decide](#how-it-decides-and-what-it-refuses-to-decide)
- [The ratchet](#the-ratchet)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution submodule `docs/research/root_cause_mistake_pattern.md` §4.1–4.2 · §11.4.249 (gate ≠ verifier) · §11.4.201(1), §11.4.201(6)–(8) · §11.4.240 · §11.4.6 · §11.4.135 · §1.1
**Classification:** universal (§11.4.17)

## Overview

`CM-GATE-MUTATION-CLASS` answers one question per gate: **when the paired
mutation test fails the gate, what did the mutation actually change?**

- **`condition`** — the mutation moves the TREE, or the document/code the
  assertion is *about*. The gate fails, and that proves the gate is
  falsifiable with respect to the thing it claims to check. This is a real
  mutation.
- **`artefact`** — the mutation moves only a proxy RECORD the gate READS (a
  ledger, a manifest, a registry, a ratchet baseline). The gate fails, and it
  proves *nothing* about the condition. **Dangerous, because it looks
  rigorous.**
- **`none`** — no paired mutation test exists at all.
- **`unknown`** — nobody examined this gate. Reported as `unknown`, never
  silently rounded to `condition`.

## Why this exists

Five instruments in this repository reported a proxy as the condition and were
believed for weeks. The paired-mutation discipline did not catch them, and the
root-cause analysis states exactly why:

> "They mutate the ledger and assert the gate notices. They pass. And the gate
> still could not tell a clean tree from a stale ledger, because mutating the
> artefact the gate reads makes gate and mutation test change together. That is
> §11.4.249's third collapse — gate = verifier — and it is invisible to
> mutation tests that operate on the artefact instead of the condition."

A mutation test proves a gate is falsifiable **with respect to its inputs**. It
cannot prove those inputs are the right ones. This gate is the instrument that
tells the two cases apart, by name, for every gate it can.

## Prerequisites

- `bash` 4+ (associative arrays), `python3`, `sha256sum` (optional — absent is
  reported, never fabricated).
- A coverage table and a ratchet file (both ship in this repository).

## Usage examples

Measure the whole tree and enforce the ratchet:

```sh
scripts/gates/cm_gate_mutation_class.sh --root .
```

Show one line per gate with its class and the mechanical hint:

```sh
scripts/gates/cm_gate_mutation_class.sh --root . --list
```

See what a *parser* proposes for the gates nobody has declared yet — this is
how the next declaration is chosen (one interpreter start per pair, so it is
slow by design and never runs in the default path):

```sh
scripts/gates/cm_gate_mutation_class.sh --root . --hints --list | grep '	unknown	'
```

Point it at a scratch population (what the §1.1 mutation test does):

```sh
scripts/gates/cm_gate_mutation_class.sh \
    --root /tmp/scratch --coverage /tmp/cov.tsv --ratchet /tmp/rat.tsv \
    --gates-dir /tmp/scratch/scripts/gates
```

## How it decides — and what it refuses to decide

The distinction between "a proxy record" and "the thing the assertion is
about" is a **judgement**, so this gate does not make it by parsing. It reads a
declared table (`scripts/gates/gate_mutation_class_coverage.tsv`) in which a
human recorded the class **and the evidence they read**, then does three
mechanical things a declaration cannot fake:

1. **`none` is derived, never declared.** Whether a paired mutation test exists
   is a filesystem fact, recomputed every run. A `condition`/`artefact` row
   whose mutation test has vanished — or a `none` row whose mutation test has
   appeared — is a `STALE-DECLARATION` finding and the gate FAILs. A class
   cannot outlive its evidence.
2. **`condition` is cross-checked.** For every gate declared `condition`, a
   hint engine (`gate_mutation_class_hint.py`) measures what the mutation test
   actually writes. If the **entire** write set is gate-named proxy records
   while the table claims `condition`, that is a `CONTRADICTION` and the gate
   FAILs — and it quotes the contradicted declaration's own evidence so the
   correction can be argued rather than re-derived.
3. **A blind hint is not agreement.** With an unusable artefact vocabulary the
   hint reports `vocab=degraded`; a degraded hint can never corroborate a
   `condition` row, so the row is flagged `HINT-DEGRADED` and the gate FAILs.
   An unmeasured row that reads as verified is the exact bluff class this gate
   exists to stop.

A gate absent from the coverage table is `unknown`. It is **never** inferred to
be `condition`. The parser's proposal is printed as a hint for the next reader,
never written down as a class — because the parser was measured against
hand-read pairs and produced false `artefact` (a vocabulary hit on the word
"ratchet" inside a gate's own filename), false `condition` (setup `cp` copies
read as mutations) and 125/244 `unresolved` results. See the hint engine's own
guide for those measurements.

## The ratchet

`artefact`, `unknown` and `none` are debt and may only **decrease**. Ceilings
live in `scripts/gates/gate_mutation_class_ratchet.tsv`; exceeding one FAILs.

- Lowering `artefact` = rewrite the mutation test so it plants the tree file,
  then re-declare the pair.
- Lowering `unknown` = **read** a pair and add a row. There is no other path;
  the number cannot fall by inference, by a parser's proposal, or by assuming a
  gate is fine.
- `none` is ratcheted **because a gate moving from `unknown` to `none` lowers
  `unknown`**: without that ceiling, deleting a mutation test would read as an
  improvement.
- `condition` is not ratcheted. A rising `condition` count is the goal.

Raising a ceiling is the only way to admit more debt. It shows in the diff and
needs a recorded operator decision naming the gate and the reason (§11.4.66).
Silence cannot raise it.

## Edge cases

- **A pair whose mutation plants a STUB measurer.** `cm_zero_findings_monotone_ratchet`
  plants a canned-count sweep, which the static parser reads as a `tree`
  mutation. The declared class is `artefact`, with the reasoning recorded in its
  evidence column. The parser's disagreement is reported (`disagrees=1` in the
  `HINT-CROSSCHECK` line) rather than tuned away.
- **A pair whose scratch root is `$(mktemp -d /case_…)`.** The redirect
  tokenizer stops at the closing paren and the hint says `unresolved`. That is
  the correct outcome — the tool refuses to guess.
- **A gate whose write targets are passed as `$1`.** The write set is not fully
  known, so `artefact-only` is never claimed (`unresolved`).
- **Nested self-reference.** The gate does not classify itself; it stays
  `unknown`. A verifier that audits itself is the collapse this anchor names
  (§11.4.249).

## Internal behaviour

- Enumerates `cm_*.sh` under `--gates-dir` with `find -maxdepth 1 -type f | sort`
  so the output is deterministic (§11.4.50); excludes `*_mutation_test` and
  `*_selftest`.
- Validates the coverage table fully before classifying: out-of-set class,
  duplicate row, row naming an absent gate, and a row with no evidence are each
  a distinct finding. No row is silently ignored.
- Requires the `artefact`, `unknown` and `none` ceilings to be present — a
  missing ceiling is a FAIL, because an unratcheted metric is the silent-pass
  shape this whole instrument refuses.
- Prints a `PROVENANCE` line carrying the coverage path, its sha256, row count,
  the ratchet path and the exact command, so every count above it is
  re-derivable rather than trusted (root_cause_mistake_pattern.md §4.3).
- Read-only. Writes nothing.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every gate is `condition`/`none` or its debt is within ceiling; no stale declaration, contradiction or table defect |
| 1 | at least one finding: `RATCHET_EXCEEDED`, `STALE-DECLARATION`, `CONTRADICTION`, `HINT-DEGRADED`, or a coverage/ratchet table defect |
| 2 | BLIND — project root, gates directory or hint engine absent, or the coverage/ratchet file missing |

## Related scripts

- `scripts/gates/gate_mutation_class_hint.py` — the mechanical hint engine.
- `scripts/gates/gate_mutation_class_coverage.tsv` — the declared classes and
  the evidence for each.
- `scripts/gates/gate_mutation_class_ratchet.tsv` — the ceilings.
- `scripts/gates/gate_mutation_class_artefact_vocab.txt` — what counts as a
  proxy record (consumer DATA).
- `scripts/gates/cm_gate_mutation_class_mutation_test.sh` — the §1.1 proof.
- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the flagship
  `artefact` case.

## Last verified

2026-12-06 — gate PASS (`condition=11 artefact=2 none=1 unknown=232` of 246
gates, 14 declared); §1.1 mutation test PASS, 15/15 sub-cases.
