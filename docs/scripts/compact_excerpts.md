# compact_excerpts.awk — sentence splitter and compact-line builder of the compact-excerpt step

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The sentence rule](#the-sentence-rule)
- [Modes and inputs](#modes-and-inputs)
- [Output and exit status](#output-and-exit-status)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/lib/compact_excerpts.awk` splits a canonical anchor block into whole sentences by one fixed rule and
builds the compact carrier line `**§<anchor> — <title>.** <run> […] <run> …` from the selection rows of
`scripts/gates/covenant_compact_excerpt_anchors.tsv`. The propagation engine runs it in check mode to compare every
carrier line with that function, and `scripts/gates/print_compact_excerpts.sh` runs it in print and segments mode.

## The sentence rule

In every non-blank line after the heading, a sentence ends at `.`, `?` or `!`, optionally followed by `**`, a double
quote or `)`, where one space and then an upper-case letter, a digit, `(`, `*`, a backtick, a double quote or the
first byte of `§` follow; the end of a line also ends a sentence. A run is `count` consecutive sentences of one line
(one canonical paragraph), starting at the first sentence after the previous run whose text starts with `lead`. A
run with unbalanced `**`, backticks or parentheses, a lead that does not start a sentence, a run that leaves its
paragraph, places out of order, and two adjacent runs in one paragraph are refused.

## Modes and inputs

Run with `LC_ALL=C` (every length and position is in bytes); tested with gawk, mawk, nawk and busybox awk (case O21
of the paired test requires byte-identical output from every implementation present).

```bash
LC_ALL=C awk -v mode=print -v anchor=11.4.305 -f compact_excerpts.awk CANON_BLOCK SELECTION
LC_ALL=C awk -v mode=check -v anchor=11.4.305 -f compact_excerpts.awk CANON_BLOCK SELECTION CARRIER_LINE
LC_ALL=C awk -v mode=segments -f compact_excerpts.awk CANON_BLOCK
```

`CANON_BLOCK`: the canonical block, first line `### §<anchor> — <title>`. `SELECTION`: rows
`<place> TAB <count> TAB <lead>` for one anchor. `CARRIER_LINE`: the carrier's compact block.

## Output and exit status

Print mode prints the expected line (or `VIOL` lines for an invalid selection). Check mode prints `VIOL <message>`
lines and then `RESULT OK <runs>` or `RESULT FAIL <violations>`. Segments mode prints one sentence per line:
number, paragraph, text. The exit status is 0 whenever the input could be read; the caller reads the `RESULT` line,
and a missing `RESULT` line is BLIND. The engine runs two control needles first: the program must accept the rebuilt
line and refuse it with one extra byte.

## Honest boundary

The rule is a fixed byte rule, not a grammar: an abbreviation followed by a capital (for example "e.g. The") would
end a sentence. The canonical text of an excerpt-mode anchor must therefore be written so that the rule splits it as
intended; `--segments` shows how it splits.

## Related scripts

- `scripts/gates/print_compact_excerpts.sh` ([guide](print_compact_excerpts.md)).
- `scripts/gates/lib/covenant_propagation_engine.sh` — `_cpe_compact_excerpts`.
- `scripts/gates/covenant_compact_excerpts_mutation_test.sh` ([guide](covenant_compact_excerpts_mutation_test.md)).

## Last verified

2026-12-08: gawk and mawk segment output byte-identical over the §11.4.305 block; the paired test 32 of 32
(`docs/qa/anchor_305_round2_2026-12-08/`).
