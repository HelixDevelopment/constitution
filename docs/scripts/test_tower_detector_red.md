# test_tower_detector_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

TDD-first (§11.4.224) RED/GREEN suite for the git-history **patch-tower** detector —
`review/tower_detector.sh` → `review/lib/tower_detector_run.py` — which mechanically triggers §11.4.250 (the
heuristic-tower rule) before the third patch round. It comes from research item 4 in
`docs/research/fast_dev_cycles_acceleration_2026-10/FINDINGS.md` §6: *"A git-history tower detector flags any
symbol with 3+ branch-adding commits under one item in a cycle."*

The rule it enforces: a symbol whose history shows three or more branch-adding commits under one item is a
tower — the primitive underneath is broken and the next patch would be layer N+1.

## Prerequisites

- `bash`, `git`, `python3`.
- The suite unsets every repository-locating `GIT_*` variable first (`GIT_DIR`, `GIT_WORK_TREE`,
  `GIT_INDEX_FILE`, `GIT_PREFIX`, … — the `CL_GIT_SCRUB_VARS` list), so a caller inside another repository
  cannot redirect the synthetic fixture repos.
- Each case builds a **disposable synthetic git repository**; no committed nested `.git` fixture exists (which
  would create submodule/tooling footguns).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_tower_detector_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases hold (`exit "$fail"` with `fail` 0). |
| `1` | Any case failed (`SUMMARY: FAILURES present`). |

No `2`, `3`, `4` or `77`: setup failures surface as case failures, since every case builds its own repo.

## Internal behaviour

**Unit cases (U1–U7, no git):** `normalize_symbol`, `message_is_removal`, `item_token_regex` and
`classify_hunk` are driven directly against literal strings, so a pure-function regression is caught even when
the integration path still happens to flag.

**Integration cases, each either a golden-TRUE or a golden-FALSE fixture (§11.4.201(1) false-positive guard):**

| Case | Fixture | Expectation |
| --- | --- | --- |
| I1 | golden-bad: a real 3-commit tower, same item/symbol | MUST flag |
| I2 | golden-good: clean history | MUST NOT flag |
| I3 | negative control: 3 commits each adding an `if`, but each commit's message states removal/refactor intent **and/or** the hunk deletes roughly as much as it adds | MUST NOT flag despite matching keywords |
| I4 | cross-item isolation: two items touch the same file/symbol | commits under item B never count toward item A |
| I5 | file-level fallback: git reports no function context | the tower is still flagged at `FILE:` granularity |
| I6 | usage error: neither `--item`/`--range`/`--path` | the tool's usage-error exit code |

I3 is the case that makes the detector usable: it is the exact "keyword matches but the shape is a refactor"
shape the design brief asked for, and it is the one a naive grep implementation fails.

## Edge cases

- The detector needs `git log`-style history; a shallow clone or squashed import produces no tower, which reads
  as "clean" rather than "unmeasurable". UNCONFIRMED: whether the tool distinguishes those.
- I4's isolation relies on the item token appearing in the commit message; a commit that mentions two items
  would attribute to whichever the regex picks first.
- The 3-commit threshold is a literal in the tool; the suite pins behaviour at 3 and (via I2/I3) below it, but a
  cycle boundary that splits a 3-commit tower across two cycles is not covered.

## Related scripts

- `review/tower_detector.sh`, `review/lib/tower_detector_run.py` — the tool under test.
- `test_repo_verify_red.sh` — the other suite in this group that clears the same `GIT_*` scrub list before
  building fixtures.
- `run_all.sh` — executes this suite.
