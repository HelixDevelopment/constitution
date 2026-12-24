# tests/context/test_session_usage.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T18:28:09Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases it asserts](#cases-it-asserts)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/context/session_usage.py`. It was written before the tool: the recorded RED run
(`docs/qa/ctx_wp0/red_run.txt`) shows 41 of the first 52 cases failing with no tool present.

## Prerequisites
`bash`, `python3`, `sha256sum`. Fixtures are in `tests/context/fixtures/`; the corpus is `config/context/probe_corpus.json`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_session_usage.sh
SESSION_USAGE=/path/to/mutated_copy.py bash tests/context/test_session_usage.sh   # used by the mutation test
```

## Cases it asserts
- U1-U16 usage: exact sums, repeated id counted once with the per-field maximum, first-turn values, no usage fields
  exits 2, missing field exits 2 (no zero fill), only-zero and only-synthetic transcripts exit 2, synthetic rows and
  zero turns excluded and counted, a zeroed replay of a 200000-token turn keeps it, truncated lines counted, absent
  transcript exits 2, no content in the record, identical record on rerun.
- F1-F16 footprint (per-platform totals, Constitution.md not loaded, duplicate item exit 2, skipped imports counted,
  differing runs exit 1, a failed control exits 2; the last two run the tool through a patched module): bytes and estimated tokens, absent items are null not zero, imports listed and totalled, tokenizer
  stated, both control needles recorded, three identical runs, no absolute path or content, byte-identical rerun,
  bad root and empty root exit 2.
- C1-C14 corpus: frozen hash matches, duplicate id, fewer than 36 probes, per-kind minimum of 12, missing oracle, a
  model statement as oracle source or in the assert text, not sandboxed, an edited corpus against the freeze,
  unreadable file, all three probe kinds present, anchors present in all four carriers, live-evidence and host-safety
  rule probes present.
- M1-M8 compare: separate field deltas, model and CLI-version mismatch exit 1, a non-usage record exits 2, unknown
  model not comparable, a record missing a field or an unwritable output exits 2 without a traceback.

## Output and exit codes
One `PASS`/`FAIL` line per case and `RESULT pass=N fail=M`. Exit 0 only when no case failed.

## Edge cases
The fixture usage records carry a content marker; the test fails if the marker reaches a record.

## Internal behaviour
All scratch files live in one `mktemp -d` directory removed by a trap through `${T:?}`.

## Related scripts
[session_usage](session_usage.md), [test_session_usage_mutation](test_session_usage_mutation.md).

## Last verified
2026-12-24: round 2: 96 pass, 0 fail (the earlier 52 cases kept or tightened; 44 added).
2026-12-24: round 3: 114 pass, 0 fail (18 added: all-zero turn handling, compare type checks, per-platform shared imports).
