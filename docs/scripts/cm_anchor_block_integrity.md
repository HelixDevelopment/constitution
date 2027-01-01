# cm_anchor_block_integrity.sh — user guide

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

Implements the `CM-ANCHOR-BLOCK-INTEGRITY` gate named by §11.4.227(B). The
anchor forbids measuring governance propagation by counting a bare literal
("`§11.4.227` occurs at least once") and requires BLOCK-START counting instead:
an anchor is *defined* by a line-anchored heading, and a mid-body mention is a
CARRIER that never counts.

This gate asserts the WITHIN-FILE half of that clause:

* **C1** the declared carrier registry parses (path, form, role);
* **C2** every declared carrier file exists;
* **C3** each carrier yields a non-empty block-start set — a zero extraction
  from a non-empty governance file is BLINDNESS, never cleanliness;
* **C4** no anchor id is a block-start more than once in the SAME file
  (DUPLICATION, or an anchor NUMBER heading two mandates = a COLLISION),
  reported as `file:line1,line2`.

Verdicts: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

The CROSS-candidate half (do the per-agent mirrors restate the same anchors, and
does one of them lag?) is the sibling gate `cm_gemini_md_lockstep.sh`; one
mechanism per obligation (§11.4.251).

## Prerequisites

`bash`, `python3` (the shared extractor
`scripts/gates/lib/anchor_block_scan.py`), `awk`, `mktemp`. Read-only.

## Usage examples

```bash
# audit this repository's declared carriers
scripts/gates/cm_anchor_block_integrity.sh

# audit another checkout, or a different carrier registry
scripts/gates/cm_anchor_block_integrity.sh --root /path/to/project \
    --carriers config/anchor_block_carriers.tsv --quiet
```

A duplication FAIL reads:

```
❌ FAIL  C4 CLAUDE.md: anchor §11.4.27 heads 2 block-starts (lines 120 148)
         — §11.4.227(B) DUPLICATION or number COLLISION
```

## Edge cases

* **A sub-anchor is not a duplicate of its parent.** `§11.4.10.A` is captured as
  `§11.4.10.A`, never as a second `§11.4.10`. A prefix-matching extractor
  reported FIVE phantom duplicates on this corpus (measured 2026-12-06: 5
  reported, 0 real) — a §11.4.201(1) false refusal. That defect is why the
  extractor lives in one shared, documented file.
* **A mid-body citation never counts.** The patterns are anchored at column 1,
  so `See **§11.4.10 — …** for the carrier case` is not a block. The control
  needle asserts this negative explicitly.
* **Two block FORMS exist.** The canonical `Constitution.md` uses markdown
  headings (`heading` form); the compact per-agent mirrors use bold-led
  paragraphs (`bold` form). The registry declares which form each carrier uses —
  the gate never guesses from a file name.
* **Cross-layer variance is legitimate.** The canonical file and a compact
  mirror need not hold the same NUMBER of anchors, so this gate never compares
  counts across layers (§11.4.227(B)). It compares only within a file.
* **A malformed registry is a FAIL, an absent one is BLIND.** A registry row
  with an unknown `form`/`role` is a governance defect and prints a per-row
  FAIL; a registry that is missing, unreadable, or declares zero carriers is
  BLIND, because "no carriers" and "cannot read the carrier list" would
  otherwise produce the identical quiet pass.
* **`CM_ANCHOR_BLOCK_SCAN`** overrides only WHERE the extractor loads from. It
  exists so a one-place mutant copy of the gate, living in a scratch directory,
  still loads the real extractor and is caught for the check it disables rather
  than dying BLIND. It never changes what the gate asserts.

## Internal behaviour

1. **Needle first (§11.4.201(6)/(7)(b)).** A synthetic sample plants four facts
   at once: a parent block (must be counted, exactly twice in the heading
   sample because a duplicate is also planted), a sub-anchor (must be its own
   id), a mid-body citation (must not count), and a duplicate (must be counted
   twice). Any miss → BLIND, exit 2, and no claim about the governance files.
2. **Registry parse.** `config/anchor_block_carriers.tsv`, TAB-separated,
   `#` comments, columns `path` / `form` / `role`, where
   `role ∈ {canonical, mirror, lockstep-subject}`.
3. **Per carrier:** existence → extraction non-empty → duplicate detection
   (`awk` keyed on the id, reporting every line number).

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts

* `scripts/gates/lib/anchor_block_scan.py` — the shared extractor
  (guide: `docs/scripts/anchor_block_scan.md`).
* `scripts/gates/cm_anchor_block_integrity_mutation_test.sh` — the paired §1.1
  mutation test (7 golden cases + identity control + 4 one-place mutants).
* `scripts/gates/cm_gemini_md_lockstep.sh` — the cross-carrier half (§11.4.157).
* `config/anchor_block_carriers.tsv` — the declared carrier set (DATA).

## Last verified

2026-12-06 — real tree: PASS (Constitution.md 272 heading blocks; AGENTS.md,
CLAUDE.md, QWEN.md, GEMINI.md 109 bold blocks each; zero duplicates).
Mutation harness: `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID`
(G1 clean 0 · G2 duplicate in canonical 1 · G3 duplicate in mirror 1 ·
G4 missing carrier 1 · G5 zero blocks 2 BLIND · G6 bad registry 1 ·
G7 parent+sub-anchor 0).
