# context/tests/test_session_usage.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T12:00:00Z |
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
(`docs/qa/ctx_wp0/red_run.txt`) shows 41 of 52 cases failing with no tool present.

## Prerequisites
`bash`, `python3`, `sha256sum`. Fixtures are in `tests/context/fixtures/`; the corpus is `config/context/probe_corpus.json`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_session_usage.sh
SESSION_USAGE=/path/to/mutated_copy.py bash tests/context/test_session_usage.sh   # used by the mutation test
```

## Cases it asserts
- U1-U8 usage: exact sums, repeated id counted once, no usage fields exits 2, missing field exits 2 (no zero fill),
  explicit zero accepted, absent transcript exits 2, no content in the record, identical record on rerun.
- F1-F11 footprint: bytes and estimated tokens, absent items are null not zero, imports listed and totalled, tokenizer
  stated, both control needles recorded, three identical runs, no absolute path or content, byte-identical rerun,
  bad root and empty root exit 2.
- C1-C8 corpus: frozen hash matches, duplicate id, fewer than 24 probes, missing oracle, a model statement as oracle,
  an edited corpus against the freeze, unreadable file, all three probe kinds present.
- M1-M2 compare: separate field deltas, model mismatch exits 1.

## Output and exit codes
One `PASS`/`FAIL` line per case and `RESULT pass=N fail=M`. Exit 0 only when no case failed.

## Edge cases
The fixture usage records carry a content marker; the test fails if the marker reaches a record.

## Internal behaviour
All scratch files live in one `mktemp -d` directory removed by a trap through `${T:?}`.

## Related scripts
[session_usage](session_usage.md), [test_session_usage_mutation](test_session_usage_mutation.md).

## Last verified
2026-12-24: 52 pass, 0 fail.
