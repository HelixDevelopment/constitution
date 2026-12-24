# cm_gemini_md_lockstep.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Implements the `CM-GEMINI-MD-LOCKSTEP` gate named by §11.4.157. That anchor
makes every per-agent context carrier (`GEMINI.md` alongside `CLAUDE.md`,
`AGENTS.md`, `QWEN.md` and any carrier a runtime adds) a FIRST-CLASS governance
document and states the gate as: *"GEMINI.md's highest §11.4.N is not less than
the other three mirrors' highest"*, plus clause (C) *"`GEMINI.md` restates the
SAME literal `11.4.N` anchors"*.

The gate asserts both halves against the carrier set the project declares in
`config/anchor_block_carriers.tsv` (§11.4.35 DATA — the anchor itself extends to
carriers a runtime introduces, so a hardcoded five-file list would silently stop
covering a carrier a project adds):

* **C1** exactly one `lockstep-subject` carrier and at least one `mirror`;
* **C2** the subject's highest anchor versus every mirror's highest —
  **reported**, and **decided by C3** (see "Internal behaviour");
* **C3** the subject's anchor-id set **equals** every mirror's set, in both
  directions, naming every id that differs.

Verdicts: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

## Prerequisites

`bash`, `python3` (the shared extractor
`scripts/gates/lib/anchor_block_scan.py`), `awk`, `comm`, `sort`, `mktemp`.
Read-only.

## Usage examples

```bash
# audit this repository: GEMINI.md against AGENTS.md / CLAUDE.md / QWEN.md
scripts/gates/cm_gemini_md_lockstep.sh

# audit another checkout or another declared carrier set
scripts/gates/cm_gemini_md_lockstep.sh --root /path/to/project --quiet
```

A lag FAIL names the literal the fleet propagates but the subject lacks:

```
❌ FAIL  C3 AGENTS.md carries anchor(s) GEMINI.md does not (subject is missing
         literals the fleet propagates): §11.4.142 §11.4.143 … §11.4.155
```

## Edge cases

* **A depth lag IS a set difference.** With the two id sets required to be
  equal, the subject can only lag by NOT CARRYING the mirror's higher anchors.
  A separate FAIL path on the depth number would therefore be unreachable on its
  own inputs — measured: such a check survived its own mutant, because the
  set-difference check already failed on the same fixture. The lag is printed
  (so the operator sees the number) and decided by C3 (so the operator sees the
  ids). This is the §1.1 discipline applied to the gate's own shape.
* **Reverse drift counts too.** A subject that carries an anchor the mirrors
  have lost is drift in the other direction and FAILs.
* **Bodies are not compared.** Compact mirrors legitimately restate a clause in
  fewer words, so a body hash reports drift that is not drift
  (§11.4.201(1)). Prose parity is a review obligation
  (§11.4.142 / §11.4.194), not a mechanical fact.
* **Zero blocks is BLIND.** A carrier present but yielding no block-start is a
  blind instrument, never a clean lockstep (§11.4.201(6)).
* **Registries with no subject or no mirror are BLIND.** "In lockstep with
  what?" is undecidable without both.

## Internal behaviour

1. **Needle first.** A synthetic mirror carries one planted bold block and one
   mid-body carrier; the extractor must see exactly one block, otherwise BLIND.
2. **Registry shape.** `config/anchor_block_carriers.tsv`, TAB-separated,
   `#` comments, columns `path` / `form` / `role`; exactly one
   `lockstep-subject` row, at least one `mirror` row, `form ∈ {heading, bold}`.
3. **Per mirror:** existence → extraction non-empty → depth comparison
   (reported) → id-set equality in both directions (`comm -23` / `comm -13`),
   each difference FAILed with the ids named.
4. **`CM_ANCHOR_BLOCK_SCAN`** overrides only WHERE the extractor loads from, so
   a one-place mutant copy of the gate in a scratch directory is judged with the
   real extractor and caught for the check it disables.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts

* `scripts/gates/lib/anchor_block_scan.py` — the shared extractor
  (guide: `docs/scripts/anchor_block_scan.md`).
* `scripts/gates/cm_gemini_md_lockstep_mutation_test.sh` — the paired §1.1
  mutation test (7 golden cases + identity control + 4 one-place mutants).
* `scripts/gates/cm_anchor_block_integrity.sh` — the within-file half
  (`CM-ANCHOR-BLOCK-INTEGRITY`, §11.4.227(B)).
* `config/anchor_block_carriers.tsv` — the declared carrier set (DATA).

## Last verified

2026-12-06 — real tree: PASS (GEMINI.md and all three mirrors carry the same 109
anchor ids; highest is §11.4.304 everywhere).
Mutation harness: `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID`
(G1 lockstep 0 · G2 subject lags 1 · G3 subject missing a literal 1 ·
G4 subject over-carries 1 · G5 subject absent 1 · G6 no mirror 2 BLIND ·
G7 subject zero blocks 2 BLIND).
