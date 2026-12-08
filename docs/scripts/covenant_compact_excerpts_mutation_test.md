# covenant_compact_excerpts_mutation_test.sh — §1.1 paired test of the compact-excerpt check

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T18:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why the check exists](#why-the-check-exists)
- [The data pack and the required form](#the-data-pack-and-the-required-form)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Changing an anchor whose compact block is in excerpt form](#changing-an-anchor-whose-compact-block-is-in-excerpt-form)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/covenant_compact_excerpts_mutation_test.sh` is the paired §1.1 test of the compact-excerpt step
(`_cpe_compact_excerpts`) in `scripts/gates/lib/covenant_propagation_engine.sh`. For an anchor listed in the data
pack `scripts/gates/covenant_compact_excerpt_anchors.tsv`, that step requires the compact block in every carrier
(`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) to be the canonical title followed by verbatim excerpts of the
canonical block in `Constitution.md`.

Each case copies the governance files, the engine and the data packs into a `mktemp` sandbox, removes the anchor's
clause-assertion rows, plants a known text, re-records the digest pack from the gate's own computed digests (so only
the excerpt step can decide the case), runs the real gate and checks its exit code and output. The tracked tree is
never edited, and a sha256 check at the end proves it.

## Why the check exists

Five rounds of independent review of §11.4.305 (2026-12-07 and 2026-12-08) found the compact carrier text saying
something different from the canonical text while every gate was green. The compact block was a separate
paraphrase: only 4 of 55 fragments of six or more words occurred verbatim in the canonical block. Each fix round had
to edit two texts by hand, and pinned literals and a digest lock were added on top; each layer had survivors
(§11.4.250). The structural fix removes the paraphrase: the compact block is made only of canonical sentences, and
the engine checks each one byte for byte.

## The data pack and the required form

`scripts/gates/covenant_compact_excerpt_anchors.tsv`: two tab-separated fields per row, `<anchor>` and `<reason>`
(the full format is in the file's header). For a listed anchor the compact block MUST be ONE line:

```
**§<anchor> — <canonical heading title>.** <excerpt> […] <excerpt> […] …
```

Every excerpt is a byte-for-byte substring of the canonical block, at least 40 characters long; it starts where a
canonical sentence or clause starts (after a line break, `**`, `. `, `; `, `: `, `) `, `? ` or `! `) with a capital,
digit, `(`, `*`, `§` or a backtick, and ends with `.`, `;`, `:` or `)`. The joiner is a bracketed ellipsis, the three
characters `[…]` with one space on each side. Because the joiner splits the line, the literal ` […] ` must never
appear inside canonical text of a listed anchor.

Row floor: when an anchor's canonical block names the pack file and the anchor has no row, the gate FAILs
(`COMPACT-EXCERPT-ROWS-MISSING`), so deleting the row cannot switch the check off. The step runs only in the canon
repository; in a consumer root it prints `COMPACT-EXCERPTS-NOT-APPLICABLE`.

## The cases

| Case | What it does | Expected |
| --- | --- | --- |
| X0 BASELINE | nothing | exit 0, `COMPACT-EXCERPTS-VERBATIM` |
| X1 WORD-CHANGED | one word of one excerpt changed in all four carriers | exit 1, `COMPACT-NOT-EXCERPT` |
| X2 SHORT-EXCERPT | an excerpt under 40 characters | exit 1 |
| X3 ENDS-MID-SENTENCE | an excerpt that stops inside a sentence | exit 1 |
| X4 STARTS-MID-SENTENCE | an excerpt that starts inside a canonical sentence | exit 1 |
| X5 TITLE-CHANGED | the bold title differs from the canonical heading | exit 1 |
| X6 POINTER-FORM | the block replaced by a pointer line | exit 1 |
| X7 ROWS-MISSING | the anchor's row deleted while the canonical names the pack | exit 1 |
| X8 PACK-MALFORMED | a row with one field | exit 2 BLIND |
| X9 FOREIGN-ROOT | `--root` a tree that is not the canon repository | exit 0, `COMPACT-EXCERPTS-NOT-APPLICABLE` |
| X10 ENGINE-MUTANT | the excerpt step disabled in the engine copy, then X1 | exit 0: proves the X1 FAIL comes from the step |
| X11 OLD-PARAPHRASE | the compact block of commit `4a941797` (the round-5 paraphrase) | exit 1 |
| X12 OTHER-ANCHOR | the §11.4.304 gate (not listed) | exit 0, no excerpt line |
| X13 TRAILING-TEXT | a second, unchecked line inside the block | exit 1 |
| UNTOUCHED | sha256 of the tracked files before and after | unchanged |

RED first, 2026-12-08: the fixed test with the new engine on the text of commit `4a941797` gave 9 pass / 6 fail,
with X0 failing on `COMPACT-NOT-EXCERPT` (`docs/qa/anchor_305_structural_2026-12-08/red_excerpt_test_on_4a941797_text.txt`).
An earlier draft gave 2 pass / 13 fail, partly because of a defect in the test itself (a sandbox path containing a
space was split, so several edits were never applied); that was fixed before any GREEN was taken. Engine mutants
OM4 to OM9 (start, end, length, title, trailing-text and row-floor checks removed) are each killed by this test
(`own_engine_mutants.txt` in the same folder).

## Prerequisites

`bash`, `python3` (used to plant texts), coreutils, and in the repository: `Constitution.md`, the four carriers,
`scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`,
`scripts/lib/gate_env_override.sh`, the anchors, clause-assertion, reviewed-digest and excerpt packs, and the
§11.4.305 and §11.4.304 wrappers.

## Usage examples

```bash
bash scripts/gates/covenant_compact_excerpts_mutation_test.sh
TMPDIR=/path/to/scratch bash scripts/gates/covenant_compact_excerpts_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected |
| `1` | at least one case not as expected (the case and the gate's last output lines are printed) |
| `2` | environment error: a prerequisite file or `python3` missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. X0 fails with `COMPACT-NOT-EXCERPT`: the canonical text changed and an excerpt no longer occurs in it, or the
   compact block was edited by hand. Rebuild the compact block from the canonical text (see below).
2. A plant reports "found N times": the planted sentence no longer occurs exactly once. Move the plant to the
   current text in the same change that changed the text.
3. X10 fails: the step's call in the engine was renamed or moved; update the plant to the new call.

## Changing an anchor whose compact block is in excerpt form

1. Edit only the canonical block in `Constitution.md`.
2. Rebuild the compact line from canonical sentences (for §11.4.305 the selection used in the 2026-12-08 re-scope
   is listed in its QA folder) and write the same line into all four carriers.
3. Run the anchor's propagation gate; every excerpt must pass, then record new digests only after an independent
   review (see `covenant_reviewed_digests_mutation_test.md`).

## Honest boundary

The check proves every compact sentence is a canonical sentence, unchanged. It does not prove WHICH sentences were
selected is a good summary, or that an important sentence was not left out: that stays review territory
(§11.4.227(C)), and the canonical block stays the authority. It applies only to anchors listed in the pack.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_compact_excerpts`).
- `scripts/gates/covenant_compact_excerpt_anchors.tsv` — the anchors in excerpt form.
- `scripts/gates/covenant_reviewed_digests_mutation_test.sh` and `covenant_clause_assertions_mutation_test.sh` — the
  paired tests of the other two data-pack steps.
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the gate with a row today.

## Last verified

2026-12-08: see the GREEN run in `docs/qa/anchor_305_structural_2026-12-08/green_excerpt_test.txt`.
