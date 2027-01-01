# render_release_entry — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T14:00:00Z (revision 2: gap set comparison, --gaps, --check-changelog-gaps); 2026-12-05T09:58:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/render_release_entry.py` (268 lines).
Tests: `tests/release/`.

## Overview

Fills a release-entry template mechanically (§11.4.274). Derived numbers come from
[`derive_release_facts`](derive_release_facts.md); the parts a script cannot know come from a
separate MANUAL file with an explicit syntax.

## Prerequisites

- `python3` (run with `-I` — isolated mode, no `PYTHONPATH` surprises).
- A template, a FACTS file, and a MANUAL file.

## Usage

```sh
python3 -I scripts/release/render_release_entry.py [--draft] TEMPLATE FACTS MANUAL > entry.md
```

| Input | Content |
| --- | --- |
| `TEMPLATE` | Markdown with `{{key}}` placeholders (keys of FACTS) and `{{MANUAL:name}}` placeholders; a leading HTML comment (the template's own instructions) is dropped |
| `FACTS` | the `KEY=VALUE` output of `derive_release_facts.sh` |
| `MANUAL` | hand-supplied values: blocks starting with a line `@@name`, running to the next `@@` line or EOF (multi-line values allowed) |

Derived keys built here from FACTS: `states_block` (one line per non-UNSET state with its ids),
`unmerged_refs_block` (one line per remote counted).

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | entry rendered on stdout |
| non-zero | a placeholder has no value, or an input is unreadable |

**An empty FACTS value renders as `(none recorded in the tracker)`** — visibly empty, not silently
blank. A blank line in a release note reads as "nothing to report", which is a different claim from
"the tracker recorded nothing".

## Edge cases

- **An unresolved placeholder is refused, not left as `{{key}}`.** A shipped release note containing
  a literal placeholder is the most embarrassing possible bluff: it advertises that a machine was
  supposed to fill it.
- The MANUAL file's `@@name` syntax is how a human's paragraph survives the renderer: it is quoted
  verbatim, never reformatted. Re-wrapping an operator's sentence is how a note stops saying what the
  operator said.
- `--draft` renders for review without the final-state marker, so a draft cannot be mistaken for the
  released text.
- Template instructions are an HTML comment and are **dropped** from the output: comments survive
  renderers and end up visible in rendered Markdown.

## Internal behaviour

Read the template → drop the leading instruction comment → substitute `{{key}}` from FACTS → build
`states_block` / `unmerged_refs_block` → substitute `{{MANUAL:name}}` from the `@@` blocks →
substitute empty FACTS values with the explicit phrase → print.

## Related scripts

- [`derive_release_facts`](derive_release_facts.md) — the FACTS producer.
- [`release_all`](release_all.md) — the orchestrator that renders and commits the entry.
- [`changelog_edit`](changelog_edit.md) — places the promoted section first.

## Last verified date

2026-12-05 — docstring usage, the derived keys and the empty-value phrase read at this revision. Not
executed.

## Gap list check (PR 133 review F2/F3)

A `retest_statement` that opens with a gaps verdict needs `--gaps FILE` (the `TOPOLOGY-SKIP` lines of `docs/qa/release-evidence/retest-topology-gaps.txt`) and must list exactly that set after a `Topology gaps:` line (count and members, not only a count); `--check-changelog-gaps GAPFILE CHANGELOG` makes the same comparison on the first section of a changelog (exit 3 on a mismatch) and is what the tagging gate of `release_all.sh` runs.
