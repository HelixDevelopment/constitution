# anchor_block_scan.py — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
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

The single anchor-link-block extractor for §11.4.227(B). That clause forbids
measuring governance propagation by counting a bare literal and requires
BLOCK-START counting: an anchor is *defined* by a line-anchored heading, and a
mid-body mention is a CARRIER that never counts.

Two §11.4.227(B)/§11.4.157 obligations need the same extraction, so it lives
here ONCE and both gates call it by reference (§11.4.227 "no second
implementation exists", §11.4.251):

* `cm_anchor_block_integrity.sh` — exactly one block-start per anchor per file;
* `cm_gemini_md_lockstep.sh` — the per-agent carriers restate the same ids.

Exit status: `0` extracted (including zero rows — the CALLER decides whether
that is BLIND, §11.4.201(6)) · `2` usage error or unreadable file.

## Prerequisites

`python3` 3.6+. No third-party module, no network, no writes.

## Usage examples

```bash
# the canonical file's heading-form blocks
scripts/gates/lib/anchor_block_scan.py --file Constitution.md --form heading

# a compact per-agent carrier's bold-form blocks
scripts/gates/lib/anchor_block_scan.py --file AGENTS.md --form bold

# just the ids, e.g. to compare two carriers
scripts/gates/lib/anchor_block_scan.py --file GEMINI.md --form bold | cut -f1 | sort -u
```

Output is one `id<TAB>line<TAB>title` row per block-start, in file order:

```
§11.4.162	133	— OpenDesign UI design system mandate (User mandate, 2026-06-21).** …
```

## Edge cases

* **Full dotted ids.** `§11.4.10.A` is emitted as `§11.4.10.A` and is NEVER
  counted as a second `§11.4.10`. A prefix-matching regex reported five phantom
  duplicates on this corpus (measured 2026-12-06: 5 reported, 0 real) — a
  §11.4.201(1) false refusal, and the reason this file exists.
* **A mid-body citation is not a block.** Both patterns are anchored at column
  1, so `See **§11.4.10 — …** for the carrier case` is never extracted.
* **Two forms, declared not guessed.** `--form heading` matches
  `^#{1,6} <space> §11.4.N[.X]`; `--form bold` matches `^**§11.4.N[.X]`. The
  caller states which form a file uses; the tool never infers it from a name.
* **An id must be followed by a delimiter** (`whitespace`, `—`, `:`) or the end
  of the line, so `§11.4.10.A` never swallows into `§11.4.10` and a longer
  number is never truncated.
* **A broken pipe is not an error.** Piping into `head` yields exit 0.
* **Zero rows is a legitimate output**, and printing nothing is what the caller
  must distinguish from blindness — the tool itself makes no judgement.

## Internal behaviour

1. Parse `--file` / `--form` (unknown or incomplete → usage, exit 2).
2. Read the file with `errors="replace"` so a stray byte never aborts a scan; an
   unreadable path exits 2.
3. Match every line against the declared form, capture the whole dotted id, and
   strip the trailing `**` from the title.
4. Emit TSV rows; emit nothing on zero matches.

## Related scripts

* `scripts/gates/cm_anchor_block_integrity.sh` — within-file duplication
  (§11.4.227(B)).
* `scripts/gates/cm_gemini_md_lockstep.sh` — cross-carrier parity (§11.4.157).
* `config/anchor_block_carriers.tsv` — which files each gate scans, and in
  which form (DATA, §11.4.35).

## Last verified

2026-12-06 — measured on the live corpus: `Constitution.md` (heading form) 272
blocks, 272 distinct; `AGENTS.md` / `CLAUDE.md` / `QWEN.md` / `GEMINI.md` (bold
form) 109 blocks each, 109 distinct, identical id sets. Both consumer gates
pass on that measurement.
