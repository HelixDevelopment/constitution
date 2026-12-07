# gate_mutation_class_hint.py — mechanical hint engine for CM-GATE-MUTATION-CLASS

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it is not allowed to author a classification](#why-it-is-not-allowed-to-author-a-classification)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases, all resolved in the safe direction](#edge-cases-all-resolved-in-the-safe-direction)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution submodule `docs/research/root_cause_mistake_pattern.md` §4.1 · §11.4.201(1), §11.4.201(6)–(8) · §11.4.249 · §11.4.273 · §11.4.6 · §1.1
**Classification:** universal (§11.4.17)

## Overview

Given one gate script and its paired `_mutation_test.sh`, report **what the
mutation test's write targets are** and **whether they land on files the gate
names**. It prints exactly three TAB-separated fields:

```
<hint>\t<vocab-state>\t<detail>
```

| `hint` | meaning |
| --- | --- |
| `no-mutation-test` | the mutation file is absent or empty |
| `artefact-only` | the ENTIRE write set is proxy records, and at least one is named by the gate |
| `tree` | the write set includes a non-record file the gate names |
| `unresolved` | not determinable — and it says so rather than guessing |

| `vocab-state` | meaning |
| --- | --- |
| `ok` | the artefact vocabulary loaded and parsed |
| `degraded` | the vocabulary is unusable, so `artefact`-ness cannot be decided |

## Why it is not allowed to author a classification

This engine is deliberately separated from the classifier's authority. The
first prototype was asked to classify all 244 gate/mutation pairs directly.
Measured against pairs read by hand, it produced:

1. **a false `artefact`** for `cm_script_docs_ratchet` — the artefact
   vocabulary matched the word *ratchet* inside the **gate's own filename**
   (`needle_rel="scripts/gates/cm_script_docs_ratchet.sh"`), which that pair
   mutates as a documentation needle, not as the condition;
2. **false `condition`** hits from `cp -r` **setup** copies inside
   `fresh_tree()` — a test that copies the tree to scratch and then edits one
   file was read as "writes every file it copies";
3. **`unresolved` for 125 of 244 pairs**, because write targets are assembled
   at run time (inline `python3 -c 'open(path,"w")'`, helpers taking `$1`,
   `sed -i`).

A parser with that error profile must not be the thing that decides whether a
gate's verification is real. So the class comes from a declared, human-read
table; this engine only narrows what a human must read next, and raises a
`CONTRADICTION` when a `condition` declaration is contradicted by an
unmistakably artefact-only write set.

## Prerequisites

`python3` (stdlib only). A vocabulary file (ships as
`gate_mutation_class_artefact_vocab.txt`).

## Usage examples

```sh
scripts/gates/gate_mutation_class_hint.py \
    --gate scripts/gates/cm_zero_findings_monotone_ratchet.sh \
    --mutation scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh
# -> tree	ok	the mutation also writes non-record files: zero_findings_sweep.sh …
```

Show blindness explicitly rather than silently:

```sh
printf '# empty\n' > /tmp/vocab.txt
scripts/gates/gate_mutation_class_hint.py --gate G --mutation M --vocab /tmp/vocab.txt
# -> unresolved	degraded	artefact vocabulary unusable at /tmp/vocab.txt …
```

## Edge cases, all resolved in the safe direction

- **Unresolved write target** (`cat > "$1"`): the write set is *not fully
  known*, so `artefact-only` is never claimable. Measured 2026-12-06: ignoring
  this produced a false `CONTRADICTION` on `cm_script_docs_ratchet`, whose real
  mutations are planted by a `$1` helper.
- **`/tmp` and `${TMPDIR}` captures** are the harness recording its own output,
  not writes into the tree under test, and are skipped. Counting them made
  every pair look like a `tree` mutation and hid the artefact-only signal.
- **A `$(mktemp -d)` scratch prefix** is collapsed to an opaque token so the
  final path component survives. Dropping such targets wholesale hid every
  write in this repository.
- **A nested substitution remnant** is recorded as unresolved, never guessed.
- **Comment lines are stripped** before parsing. The first prototype turned
  prose arrows (`-> FAILs`) into fake redirect targets.
- **Purely numeric dotted tokens** (`ANCHOR="11.4.261"`) are rejected as file
  names.
- **The gate's own basename** and any `*_mutation_test.sh` are excluded from the
  intersection: self-reference is not a mutation of the condition.
- **`degraded` vocabulary** ⇒ neither class is claimed. A blind instrument's
  silence is never agreement (§11.4.201(1)/(6)).

## Internal behaviour

- `gate_named_files()` collects path literals the gate names anywhere —
  `VAR=…` assignments (the §11.4.18 declared inputs such as `--ledger`,
  `--ratchet`, `--matrix`, `--registry` defaults) and any dotted filename token.
- `mutation_write_targets()` collects redirect targets (`>`, `>>`), with a
  negative lookbehind so `->`, `=>` and `>=` are not read as redirects, simple
  variable expansion (including `${VAR:-default}`), the scratch-prefix collapse,
  and `/tmp`/`TMPDIR` capture exclusion. `cp`/`mv`/`sed -i` are deliberately
  **not** treated as mutations — measured, they are overwhelmingly setup.
- Read-only, no network, no writes. Exit 0 even when unresolved: an unresolved
  hint is a measurement result, not an error.

## Related scripts

- `scripts/gates/cm_gate_mutation_class.sh` — the gate that owns the verdict.
- `scripts/gates/gate_mutation_class_artefact_vocab.txt` — the vocabulary.
- `scripts/gates/cm_gate_mutation_class_mutation_test.sh` — proves the
  vocabulary is load-bearing (sub-case T10).

## Last verified

2026-12-06 — hint cross-check over 14 declared rows: corroborated=8, silent=4,
disagrees=1 (the documented stub-sweep case).
