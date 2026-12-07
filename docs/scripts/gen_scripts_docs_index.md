# `gen_scripts_docs_index.py` — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T01:14:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What the generated block is, and is not](#what-the-generated-block-is-and-is-not)
- [Edge cases](#edge-cases)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`scripts/testing/gen_scripts_docs_index.py` keeps `docs/scripts/README.md` COMPLETE, so that no script
guide is an orphan under §11.4.212. A whole directory becomes reachable through ONE link to its index, so
that one file is the single artifact making ~1500 companion guides reachable from `README.md`
(§11.4.18). It was hand maintained, and a hand-maintained index falls behind silently: measured
2026-12-07 it linked 1358 of 1551 guides, leaving 193 orphans — each one a guide a generator had just
added, with no human remembering to add the line. That is the §11.4.274 shape exactly: a mechanical
sequence performed by hand is a tooling defect, not a task.

The tool preserves the curated, hand-written area sections untouched and emits ONE generated, delimited,
alphabetical block at the end listing every guide those sections do not link. Re-running it is how a newly
added guide becomes reachable.

## Prerequisites

- `python3` 3.8 or newer; standard library only, no third-party dependency.
- The index file to exist (`docs/scripts/README.md` by default) and at least one of its curated links to
  point at a real guide — otherwise the tool reports BLIND rather than a false zero (see below).

## Usage examples

```bash
# Report only (the default). Exit 1 and name every unlinked guide.
python3 scripts/testing/gen_scripts_docs_index.py --check

# Rewrite the generated block so the index is complete again. Idempotent.
python3 scripts/testing/gen_scripts_docs_index.py --write

# Operate on another project, or a different index whose directory is the guide set.
python3 scripts/testing/gen_scripts_docs_index.py --root /path/to/project --write
python3 scripts/testing/gen_scripts_docs_index.py --root . --index docs/manuals/README.md --check

# Machine-readable only: the VERDICT line, no per-guide gap dump.
python3 scripts/testing/gen_scripts_docs_index.py --check --quiet
```

Typical output of a stale index:

```
GEN-INDEX-GAP	cm_antimess_loop_is_a_guard.md
GEN-INDEX-GAP	cm_binding_doc_in_repo.md
GEN-INDEX-VERDICT	FAIL	196	1553
gen_scripts_docs_index: FAIL — 196 of 1553 guide(s) are not linked from
docs/scripts/README.md; run with --write to regenerate the block (§11.4.212)
```

After `--write`, `--check` prints `GEN-INDEX-VERDICT	PASS	0	1554` and NO `GEN-INDEX-GAP` lines.
A gap line means "this guide is not indexed and a `--write` would add it", so it is emitted ONLY when
the index is actually stale. Measured 2026-12-07 before that rule was enforced: every run on a
COMPLETE index printed 197 gap lines beside `PASS 0 1554` — exactly the 197 rows of the generated
block, i.e. the tool reported the guides it had ALREADY indexed as gaps, a diagnostic contradicting
its own verdict (§11.4.201). `--quiet` suppresses the dump; the verdict line always prints.

## What the generated block is, and is not

The block lives between two HTML-comment markers:

```
<!-- gen-scripts-docs-index:begin … -->
## Complete index — guides not listed by area above
| Guide | Overview — first sentence of the guide's own `## Overview` |
| [`cm_binding_doc_in_repo`](cm_binding_doc_in_repo.md) | The `CM-BINDING-DOC-IN-REPO` gate for **§11.4.215**. |
<!-- gen-scripts-docs-index:end -->
```

- It lists ONLY the guides the curated sections above do not already link, so no guide is listed twice and
  the two listings cannot drift apart.
- Every row is the directory's own file listing; no name is invented.
- Every description is the FIRST SENTENCE of that guide's own `## Overview`. A guide with no
  `## Overview` heading still gets a row, carrying the literal marker
  `_no `## Overview` heading in this guide_` — the honest state, never a dropped row and never an
  invented description (§11.4.6).
- When the curated sections already link every guide, the block is removed entirely rather than left as an
  empty table.

To change a row, change its guide's `## Overview`, or add the guide to a curated section — never edit the
block by hand; `--write` would overwrite the edit and, until it did, the index would claim a link the next
regeneration removes.

## Edge cases

| Case | Behaviour |
| --- | --- |
| No index file at the given path | BLIND, exit 2 (`§11.4.212` has no subject here) |
| Guide directory absent | BLIND, exit 2 |
| Curated body links NO existing guide | BLIND, exit 2 — a zero under a blind reader is a FALSE-NULL (§11.4.201(6)), never "the index is complete" |
| Guide with no `## Overview` | Row emitted, description honestly marked as absent |
| Curated sections already complete | Generated block removed; `--check` PASS |
| `|` inside a guide's Overview | Escaped as `\|` so the table stays a table |
| Overview longer than 160 characters | Cut at a word boundary, suffixed ` …` |
| Overview paragraph spanning several lines | Lines joined into one cell |
| A link inside a fenced code block | Ignored — it is documentation, not a link (§11.4.201(7)(a)) |
| A link in the generated block itself | Ignored when computing what is unlinked, which is what makes a second `--write` a byte-identical no-op |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS — the index already covers every guide (check), or the block was written (write) |
| 1 | FAIL — the index is stale; the unlinked guides are named |
| 2 | BLIND — the subject or the instrument is unusable; never a PASS |

## Internal behaviour

1. Read the index; strip the generated region (between the markers) to get the CURATED body.
2. Extract every markdown link target from the curated body, outside fenced code, resolved relative to the
   index's own directory; keep the basenames that name a real guide.
3. Positive control (§11.4.201(7)(b)): at least one curated link must name an existing guide. If not, the
   reader is blind and the tool refuses to report a count.
4. Enumerate the guide set — every `*.md` in the index's directory except the index itself, sorted.
5. Unlinked = guide set minus linked set. Emit one row per unlinked guide, in that sorted order.
6. Render = curated body + blank line + block + trailing newline. Compare with the file on disk: equal
   means PASS (and, under `--write`, nothing is written — this is the idempotency guarantee). Different
   means FAIL under `--check`, or an atomic write (temp file + `os.replace`) under `--write`.

Because step 1 always strips the previous block, the tool's output depends only on the curated body and
the directory listing — never on the block it wrote last time. That is why it is deterministic and
idempotent, and why two runs over equal inputs are byte-identical.

## Honest boundary

The tool guarantees that every guide file in the directory is LINKED FROM THE INDEX. It does not prove the
index is itself reachable from `README.md` — that link is `README.md`'s own obligation, measured by
`CM-README-DOC-ENTRYPOINT-COMPLETE` (§11.4.212) and by `scripts/testing/doc_reachability_report.py`,
which walks the real graph. It also does not judge whether a guide is any good: a row proves only that a
link exists and that its description was copied from the guide, never that the guide documents its script
correctly (§11.4.18 compliance stays with the guide and its review). And it never edits a guide.

## Related scripts

- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` — the ratcheted gate that measures real README →
  document reachability; this tool is the fix for the largest class of its findings.
- `scripts/testing/doc_reachability_report.py` — the graph walk that reports every orphan, not only the
  `docs/scripts/` ones.
- `scripts/testing/generate_summaries.py`, `scripts/testing/generate_status_summary.py` — the sibling
  generators that keep other docs derived from their source rather than hand-copied.
- `tests/testing/test_gen_scripts_docs_index.sh` — the test-first artifact: completeness, determinism,
  idempotency, honest descriptions, the positive control needle, the no-gap-on-PASS guard (T10) and
  three paired mutants.

## Last verified date

2026-12-07 — `bash tests/testing/test_gen_scripts_docs_index.sh` reports 13 passed, 0 failed (T1-T10 and
M1-M3), including all three paired mutants; against this repository `--check` moved from `FAIL 197 1554`
to `PASS 0 1554` after one `--write`, i.e. 197 orphans under `docs/scripts/` became 0.
