# cm_fixed_column_alignment.sh — CM-FIXED-COLUMN-ALIGNMENT gate user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Environment variables](#environment-variables)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

§11.4.19 requires the CLOSED tracker to mirror the OPEN tracker along the same
lifecycle axes. `CM-FIXED-COLUMN-ALIGNMENT` checks the five invariants the anchor
enumerates, in one pass:

1. every closed-tracker item heading carries `**Status:**` within the audit
   window, with a §11.4.33 terminal value;
2. every item heading carries `**Type:**` within the window, with a §11.4.16
   value (`Bug` / `Feature` / `Task`);
3. the companion summary's table header carries every declared column
   (default `Status` and `Type`);
4. every declared export format exists for the tracker AND the summary, and is at
   least as new as its Markdown (§11.4.60 mtime parity);
5. a generator script exists AND the single-shot sync wrapper names the summary
   and invokes that generator.

Out of the box: no project name, path or id is compiled in; every path is
consumer DATA with a default.

## Prerequisites

* `bash` 4.2+, `python3` (the field and header extractors), `stat`, `mktemp`.
* A closed tracker (default `docs/Fixed.md`), its companion summary
  (default `docs/Fixed_Summary.md`), the rendered siblings, and the project's
  export tooling.

## Usage examples

```bash
# default layout
scripts/gates/cm_fixed_column_alignment.sh

# explicit root and file names
scripts/gates/cm_fixed_column_alignment.sh \
  --root /path/to/project \
  --fixed docs/Done.md --summary docs/Done_Summary.md

# a project whose export wiring lives elsewhere
CM_FCA_SYNC_WRAPPER=scripts/sync_docs.sh \
CM_FCA_GENERATOR=scripts/gen_summaries.py \
  scripts/gates/cm_fixed_column_alignment.sh

# a project that has not adopted exports yet: report that leg as a gap, not a FAIL
CM_FCA_REQUIRE_EXPORTS=0 CM_FCA_REQUIRE_WIRING=0 \
  scripts/gates/cm_fixed_column_alignment.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_FCA_ROOT` | git top-level of `$PWD`, else the tree above the script | project root |
| `CM_FCA_FIXED` | `docs/Fixed.md` | closed tracker |
| `CM_FCA_SUMMARY` | `docs/Fixed_Summary.md` | companion summary |
| `CM_FCA_STATUS_SET` | the four §11.4.33 terminal values | allowed Status values |
| `CM_FCA_TYPE_SET` | `Bug\|Feature\|Task` | allowed Type values |
| `CM_FCA_COLUMNS` | `Status Type` | summary columns that must be present |
| `CM_FCA_FORMATS` | `html pdf` | required render formats |
| `CM_FCA_GENERATOR` | `scripts/testing/generate_summaries.sh,`<br>`scripts/testing/generate_fixed_summary.sh,`<br>`scripts/testing/generate_summaries.py` | comma-separated candidates, first existing wins |
| `CM_FCA_SYNC_WRAPPER` | `scripts/testing/sync_issues_docs.sh` | the single-shot wrapper |
| `CM_FCA_WINDOW` | `8` | non-blank lines scanned after a heading |
| `CM_FCA_REQUIRE_EXPORTS` | `1` | `0` downgrades C5 to an INFO gap |
| `CM_FCA_REQUIRE_WIRING` | `1` | `0` downgrades C6 to an INFO gap |
| `CM_FCA_QUIET` | `0` | `1` suppresses PASS lines |

## Edge cases

* **Closed tracker absent** ⇒ `SKIP 3` (absent subject, never PASS).
* **Zero item headings** ⇒ `BLIND 2`: an empty parse cannot be distinguished from
  a compliant one (§11.4.201(6)).
* **Control needle** — synthetic tracker + summary fixtures with one item missing
  `**Status:**`, one missing `**Type:**` and a summary header missing a column.
  If fewer than two field violations or zero missing columns are seen, the gate
  exits `BLIND 2` (§11.4.201(6)-(7)).
* **Summary absent while the tracker exists** ⇒ `FAIL` on C4: §11.4.19(2) makes
  the companion mandatory, so its absence is a finding, not a gap.
* **Comparisons are equality-tolerant** — a render with the SAME mtime as its
  Markdown passes; refusing it would be the §11.4.201(1) false-positive failure
  for single-second pipelines.
* **A consumer with no export pipeline yet** sets `CM_FCA_REQUIRE_EXPORTS=0`
  and `CM_FCA_REQUIRE_WIRING=0`, which reports those legs as honest gaps instead
  of refusing the whole gate.

## Internal behaviour

1. Parse arguments and environment; discover the root.
2. Run two checkers over needle fixtures (C0).
3. `field_checker` (Python) walks `^#{2,4} ` headings, reads at most `W`
   non-blank lines after each, and emits `missing-status` / `missing-type` /
   `bad-status` / `bad-type` per item.
4. `summary_checker` (Python) reads the FIRST `|`-prefixed line of the summary and
   reports each declared column absent from it.
5. C5 compares mtimes with `test "$exp" -ot "$abs"`.
6. C6 resolves the first existing generator candidate and greps the wrapper for
   the summary basename and the generator basename.

## Related scripts

* `scripts/gates/cm_fixed_column_alignment_mutation_test.sh` — the paired §1.1
  mutation test (removes a field, removes a summary column, deletes an export,
  backdates an export, all in scratch trees; proves a clean tree is not refused).
* `scripts/gates/cm_universal_markdown_export_sync.sh` — the §11.4.60 composite
  mtime sweep this gate's C5 leg specialises for one class.
* `scripts/gates/cm_closure.sh` — the §11.4.15 vocabulary gate over the same
  trackers.
* `scripts/gates/cm_docs_composite_sync.sh` — the whole-document-set parity gate.

## Last verified date

2026-12-07 — run against this repository: `71 closed items, 0 violation(s)`;
paired mutation test `9/9` cases behaved as required.
