# testing / generate_status_summary.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
  - [Exit codes](#exit-codes)
- [Preserving hand-curated prose](#preserving-hand-curated-prose)
- [What is derived, from what](#what-is-derived-from-what)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/testing/generate_status_summary.sh` (engine: `scripts/testing/generate_status_summary.py`)
is the **section 11.4.56** two-audience generator: for a `docs/<domain>/<integration>/Status.md` it
writes the companion `Status_Summary.md` plus its `.html` + `.pdf` siblings.

| Page | Audience | Carries | Carries nothing of |
| --- | --- | --- | --- |
| 1 | the domain team, in plain language | what the record is, where things stand, how it has gone, what went wrong, what needs a person, and what the page cannot tell you | `§`-references, gate names, commit hashes, repository paths, backticks |
| 2 | software engineers | the anchors, gate names, commit hashes, evidence paths, the per-section inventory, the event ledger with a class per event, and this document's own provenance | — |

**The two pages are different documents**, not one document with two headings. The engine composes
page 1's sentences from the facts it read and then REFUSES to write the file (exit 4) if any
engineering vocabulary survives in page 1. That refusal is the mechanism; the paired test proves it
from the produced file with its own greps.

Before this landed, `docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md` (F1, row `11.4.56`)
recorded the mandated path as a **silent gap**: one hand-made partial pair existed
(`docs/codegraph/Status_Summary.md`, with placeholders like
`(populated on first codegraph_update.sh run)`), and the composite parity gate
`CM-DOCS-COMPOSITE-SYNC` carried a WARN explaining that a stale summary could not be regenerated
"with no in-tree §11.4.56 generator". That WARN is now a **FAIL**, exactly as the gate's own header
promised: the remedy exists.

## Prerequisites

- `bash` >= 4 and `python3` >= 3.9. The engine imports the sibling `generate_summaries.py` by
  absolute path (the ONE section 11.4.44 header implementation), so it works under `python3 -I`.
- For the format legs only: `pandoc` + `weasyprint`, and the formats switch ON
  (`docs/context/doc_export.policy` with `enabled=1`, or `DOCS_EXPORT=1` for one run).

## Usage

```bash
# write the companion beside a Status.md and refresh its exports
scripts/testing/generate_status_summary.sh docs/codegraph/Status.md

# read-only staleness verdict (what a gate or a commit hook calls)
scripts/testing/generate_status_summary.sh docs/codegraph/Status.md --check

# Markdown only, no format legs
scripts/testing/generate_status_summary.sh docs/codegraph/Status.md --no-export

# override the page-1 audience label (default: derived from the directory, re-spelled the way the
# source H1 spells it -- docs/codegraph/Status.md, H1 "CodeGraph — Status" -> "CodeGraph")
scripts/testing/generate_status_summary.sh docs/dolby/audio/Status.md --audience "Audio"
```

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the summary is written, or already current; exports current when requested |
| 1 | `--check`: the summary is absent or stale |
| 2 | usage or environment error (including a source not named `Status.md`) |
| 3 | **EXPORT SKIPPED (UNVERIFIED)**: the formats switch is OFF, the exporter is missing, or it exited 0 without a non-degenerate pair — never reported as 0 |
| 4 | internal refusal (page 1 still carried engineering vocabulary) |
| other | the exporter's own non-zero status, propagated |

## Preserving hand-curated prose

Everything on page 1 is derived, so where does an operator's own judgement go? Into a
`## Plain-language summary` section of the **source** `Status.md`. The generator carries that section
onto page 1 verbatim (it is already plain by construction), and derives the rest around it — so a
curated paragraph survives every regeneration while the counts and dates stay computed.

The live example is `docs/codegraph/Status.md`, whose `## Plain-language summary` carries the history
the machine cannot infer (the founding incident, the five identical September failures) while the
counts on the same page are read out of the ledger at generation time.

## What is derived, from what

| Fact on the page | Read from |
| --- | --- |
| header properties, revision, last modified | the source's header table **and** the `**Revision:**` / `**Last modified:**` bold form |
| dated entries, first/last date, per-class tally | `## <ISO-8601 stamp> — <title>` headings (classes: failed, rolled back, verified, no-op, updated, recorded) |
| "what went wrong" | the entries classified `failed` / `rolled back`, most recent three named |
| "what needs a person" | table cells marked `PENDING` / `TODO` / `TBD` |
| anchors, gate names, hashes, paths | regexes over the source body — **page 2 only** |
| derivation inventory | section count, table count and rows, event headings, body words |

Classification order is load-bearing: a title like `codegraph update FAILED` contains both `update`
and `FAILED`, and the failure is the fact a reader needs — measured on this repository's own ledger,
the reverse order reported 0 failures where the record holds 8.

## Edge cases

- **No dated entries** → page 1 says so plainly instead of inventing a state.
- **No tables** → the "what needs a person" section reports that nothing is marked pending.
- **A source not named `Status.md`** → refused (exit 2): the companion is defined as the summary of a
  `Status.md`, so minting one from any other document is out of scope by construction.
- **Exports OFF** → announced `EXPORT SKIPPED (UNVERIFIED)` and exit 3. A disabled switch is not
  compliance, so it is never reported as success (section 11.4.201(1)).
- **A no-op run** → the committed `**Revision:**` and `**Last modified:**` are preserved verbatim,
  never re-stamped (idempotent; verified in the paired test).
- **A real content change** → the revision is bumped by one and the timestamp is re-stamped through
  the shared section 11.4.44 implementation.

## Internal behaviour

1. `parse()` reads the source into one fact set: H1, header table, sections, dated events, tables,
   the plain-language section, and the vocabulary inventory.
2. `page_one()` composes plain sentences; `page_two()` composes the engineering page including its
   own provenance (source path, body sha256 prefix, the audience labels).
3. `render()` applies the leak refusal on page 1 before anything is written.
4. The shared `resolve_desired()` (from `generate_summaries.py`) applies the section 11.4.44 header
   rule, so a no-op run cannot churn the header.
5. Exports are delegated to `scripts/testing/export_docs_formats.sh` — the ONE exporter
   (section 11.4.60). There is no second pandoc invocation in this toolchain.
6. Exported siblings are verified non-degenerate (existence plus a size floor) before being reported
   as current.

## Related scripts

- `scripts/testing/generate_status_summary.py` — the engine (all derivation lives here).
- `scripts/testing/export_docs_formats.sh` — the ONE exporter used for the `.html`/`.pdf` legs.
- `scripts/testing/generate_summaries.py` — the imported sibling: the section 11.4.44 header rule and
  the deterministic `SOURCE_DATE_EPOCH`-aware timestamp.
- `scripts/gates/cm_docs_composite_sync.sh` — the gate whose `SUMMARY-STALE` leg this generator
  turned from a WARN into a FAIL.
- `tests/testing/test_generate_status_summary.sh` — the paired test, including the section 1.1
  mutations (a page-1 leak, a dropped page 2, and a generic filler page 1).

## Last verified

2026-12-05 — `bash tests/testing/test_generate_status_summary.sh` → `total: PASS=64 FAIL=0 SKIP=0`,
the three in-file mutations each CAUGHT; and `CM-DOCS-COMPOSITE-SYNC` went from
`⚠ WARN — Status_Summary.md is older than Status.md (no in-tree §11.4.56 generator …)` to
`✅ PASS — 9 check(s)` after one generator run against `docs/codegraph/Status.md`.
