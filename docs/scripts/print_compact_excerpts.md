# print_compact_excerpts.sh — rebuild the compact carrier line of an excerpt-mode anchor

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it exists](#why-it-exists)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a failure means, and the top three causes](#what-a-failure-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/print_compact_excerpts.sh` rebuilds the compact carrier line of an anchor whose compact block is in
excerpt form, from the anchor's canonical block in `Constitution.md` and its selection rows in
`scripts/gates/covenant_compact_excerpt_anchors.tsv`, with the same program the propagation engine uses
(`scripts/gates/lib/compact_excerpts.awk`). It prints the line, writes it into the four carriers, or lists the
canonical sentences a selection can choose from.

## Why it exists

The carrier text of an excerpt-mode anchor is a function of the canonical text and the selection, and the engine
refuses any other text. Typing that line by hand invites exactly the drift the check exists to stop, so the line is
produced by a script (§11.4.274). The paired test checks the round trip: carriers corrupted, then `--write`, then the
gate passes (case O20 of `covenant_compact_excerpts_mutation_test.sh`).

## Prerequisites

`bash`, `awk`, coreutils, and in the repository `Constitution.md`, the selection pack and the awk program.

## Usage examples

```bash
bash scripts/gates/print_compact_excerpts.sh --segments 11.4.305    # number, paragraph and text of each sentence
bash scripts/gates/print_compact_excerpts.sh 11.4.305               # print the rebuilt line
bash scripts/gates/print_compact_excerpts.sh 11.4.305 --write       # rewrite the line in CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md
```

`--write` rewrites a carrier only when it holds exactly one line that starts with `**§<anchor> — `; otherwise it
writes nothing. Each carrier is rebuilt in a temporary file next to it and copied over it, so its mode is kept.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | done |
| `1` | the selection is invalid; the reasons are printed (`invalid selection: …`) |
| `2` | usage error, unreadable input, no canonical block or no selection rows, or a carrier without exactly one compact line |

## What a failure means, and the top three causes

1. Exit 1 after a canonical edit: a lead no longer starts a sentence, or a run now crosses a paragraph. Use
   `--segments` to see the new sentence boundaries and fix the rows.
2. Exit 2 "N compact lines": a carrier holds zero or two compact lines for the anchor. Repair the carrier by hand
   to exactly one line, then run `--write` again.
3. The gate still fails after `--write`: the reviewed-digest lock refuses the new carrier text until new digests are
   recorded (see `covenant_reviewed_digests_mutation_test.md`).

## Honest boundary

The script produces the line the engine requires; it does not choose the selection and does not judge whether the
selection is a fair summary of the anchor. That stays review territory (§11.4.227(C)).

## Related scripts

- `scripts/gates/lib/compact_excerpts.awk` — the program ([guide](compact_excerpts.md)).
- `scripts/gates/lib/covenant_propagation_engine.sh` — the step that checks the line (`_cpe_compact_excerpts`).
- `scripts/gates/covenant_compact_excerpts_mutation_test.sh` — the paired test
  ([guide](covenant_compact_excerpts_mutation_test.md)).

## Last verified

2026-12-08: the four carriers of §11.4.305 equal the printed line, and case O20 of the paired test passed
(`docs/qa/anchor_305_round2_2026-12-08/`).
