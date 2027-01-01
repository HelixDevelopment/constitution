# tests/context/test_consumer_mode_shapes.sh — table-driven hook and fence shape suite for consumer_mode (WP12 follow-up round 2)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T01:40:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Runs `scripts/context/consumer_mode.sh check` and `pin-full` over tables of shapes (`tests/context/fixtures/consumer_shapes_data.py`, runner `consumer_shapes.py`). Hook shapes (the 161 shapes of the PR 149 review plus own ones): each command is EXECUTED with bash against a fixture and the verdict is checked for soundness (never ok unless the hook ran) and precision (ok exactly when it ran AND matches an independent template regex). Fence shapes (315 table entries, each run under gawk and mawk; decided by CommonMark parsers, pandoc must agree for "visible"): an import counts (`pin-full` exit 0) or is code (exit 2). Also exact-table cases (CRLF, missing final newline, FILE tied to COMMAND, `..`, absolute FILE), path cases (F2, `..`, `//`, a root with a space) and interpreter-fit cases (node is skipped when not on the sandbox PATH).

## Prerequisites

`bash`, `python3`, `jq`, `awk`, `nice`.

## Usage examples

```bash
bash tests/context/test_consumer_mode_shapes.sh [path-to-consumer_mode.sh]
```

## Exit codes

`0` all pass; `1` a case failed; `2` environment.

## Edge cases

Every run uses `env -i`, a fake HOME and a throwaway sandbox removed by a guarded trap. A mutant copy of the script may be given as the argument. The closed list refuses where unsure, so a shape that runs the hook but is not a declared form is expected to be refused.

## Related scripts

`scripts/context/consumer_mode.sh`, `tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_mode_safety.sh`, `tests/context/test_consumer_mode_mutation.sh`.

## Last verified

2026-12-26 (history, superseded by the round-6 line below): 258 passed, 0 failed on the follow-up branch. PROVISIONAL: independent review owed.

Round 3 of the follow-up: 495 checks, now with 78 more fence shapes (the reviewer's 57 shapes, thematic-break, NUL, tie and timeout cases), run once per awk variant (gawk and mawk). Shapes listed in `SAFE_REFUSALS` (fixtures/consumer_shapes_data.py) are allowed to be refused where CommonMark says visible, never the reverse. After the shape runner the suite runs `fixtures/consumer_fence_fuzz.py SCRIPT 4000 1 AWK` for each awk found (a false ok fails; no markdown-it is an honest SKIP); a failing shape run skips the fuzz.

Round 4: about 30 more fence shapes (the round-3 reviewer's quote-in-list-item class, link definitions, a lone CR, VT/FF after a tag name, textarea / details, an empty quote line and a quote ending in a break before a type 7 HTML start, a logical root given as `.` inside a symlink with a space). `MUST_REFUSE` pins a documented refusal (a refusal that turns into an acceptance fails). The fuzz script gained one vocabulary for quotes inside list items and the new refusals. Measured against markdown-it, a sample and not a proof: 0 false ok on 24000 fresh documents (gawk and mawk).

Round 5 (Roadmap-Item CON-PENDING-CTXOPT-WP12-STRUCT): about 134 shapes added (the reviewer's 87 fresh shapes, prefix `R5`, plus own shapes covering tabs in list indentation, one-line and tag-like HTML, `search`/`source`, link definitions and quote lines). Expected "visible" requires markdown-it AND pandoc to read the import as text. Refusals the reader now makes on purpose are listed in `SAFE_REFUSALS` (md-visible but refused: the safe side); `MUST_REFUSE` pins the shapes where the import is code and must never be counted. Two new fence-fuzz vocabularies (the three round-4 false-ok causes plus quote lines; a plain tab list) run on gawk and mawk.

Round 6 (PR 160 review round 1, F1/F4/F6): 19 shapes added (a block quote paragraph followed by `=`, `==`, `--`, `-`, a lazy line and an empty or non-1 marker, the CRLF form, and the positives that must still count) and one exact-table case (a path followed by `/` is not tied). Four earlier `R5 quote setext` shapes are now documented safe refusals. The fence fuzz gained three vocabularies with multi-line entries so the quote and underline shapes are reached by chance (with the round-5 reader the new vocabulary finds a false ok in 4000 documents on seeds 71 and 72; with the round-6 reader it finds none). 2026-12-28: 881 passed, 0 failed (this session, one suite at a time, TMPDIR in /dev/shm). PROVISIONAL: independent review owed.
