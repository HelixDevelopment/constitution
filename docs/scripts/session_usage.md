# context/session_usage.py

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
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The measurement harness of the context-efficiency plan (WP0, `docs/superpowers/plans/2026-12-24-context-efficiency.md`).
It answers two different questions and never mixes them:

- **What does a session actually pay?** `usage` reads the API usage fields (input, cache creation, cache read,
  output) from a session transcript. These are exact. They are the only exact token numbers on the host.
- **What does the static text cost per turn?** `footprint` measures the always-loaded carriers and other text in bytes
  and in **estimated** tokens.

Two more subcommands support the BEFORE/AFTER protocol: `corpus` validates and hashes the frozen probe corpus, and
`compare` reports the field-by-field delta of two usage records.

The tokenizer is stated, not hidden: file tokens are `ceil(bytes / 4)`, an estimate. No Claude tokenizer is on the
host. If the optional `tiktoken` package loads, its `cl100k_base` count is added as `real_proxy_tokens`; that is a
different vocabulary, only a proxy, and `tokenizer.real` says whether it applied. On the host where this was written
the package was absent.

## Prerequisites
- `python3` (standard library only). No network, no model call.
- For `usage`: a Claude Code session transcript (JSONL). For `footprint`: a checkout root and, optionally,
  captured text files (a hook payload, a skill list, the user-scope index, the memory index).

## Usage examples
```bash
# exact usage of one arm
python3 -I scripts/context/session_usage.py usage --transcript session.jsonl --out arm_before.json

# static footprint of the carriers in this checkout, plus the operator's own index files
python3 -I scripts/context/session_usage.py footprint --root . \
  --item user:index=$HOME/.claude/CLAUDE.md --item hook:session_start=captured_hook.txt --out footprint.json

# freeze and check the probe corpus
python3 -I scripts/context/session_usage.py corpus --corpus config/context/probe_corpus.json \
  --check-freeze config/context/probe_corpus.sha256

# BEFORE/AFTER, same model and CLI version required
python3 -I scripts/context/session_usage.py compare --before arm_before.json --after arm_after.json --out delta.json
```

## Output
Every record is canonical JSON: sorted keys, no clock, no absolute path, no file content. Equal inputs give a
byte-identical record.

- `usage`: `turns`, `input`, `cache_creation`, `cache_read`, `output`, `first_turn`, `model`, `cli_version`,
  `transcript_sha256`. A message id that repeats in the transcript is counted once (the last copy wins).
- `footprint`: `items` (each carrier and `--item`, `present` with bytes, estimated tokens and sha256, or `absent`
  with null bytes), `imports` (`@path` files inside the root that a carrier pulls in), `totals` (including per-class
  totals), `tokenizer`, `controls`, and `determinism` (three runs, identical or not).
- `corpus`: prints the corpus sha256.
- `compare`: before, after, delta and ratio per field, kept separate; a lower total caused only by cache reads is not
  a saving.

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | measured, record written |
| 1 | a check failed: corpus invalid or differs from the freeze, the two arms differ in model or CLI version, or the three footprint runs differ |
| 2 | could not measure: transcript or item unreadable, no usage fields, a usage field missing, nothing present, a failed control. Never a pass, never a zero |

## Edge cases
- A transcript with no usage fields exits 2. A usage object missing one of the four fields exits 2: a missing field
  is not filled with zero. An explicit zero is a real zero and is recorded.
- An item that does not exist is reported `absent` with null bytes. It is not counted as 0 and is left out of totals.
- `@path` imports are followed only to files inside `--root`, at most 5 levels deep, once each.
- The usage reader reads only the message id, model and usage of each line. Content is parsed with the line (JSON
  parsing is whole-line) but never read out or stored.

## Internal behaviour
`footprint` first runs two control needles through the same measurement path: a generated 4000-byte file that must
measure exactly 4000 bytes and 1000 estimated tokens, and a path that cannot exist, which must be reported `absent`.
If either fails, no record is written (exit 2). It then measures three times and compares the three canonical
results; a difference exits 1. Records are written through a temporary file and a rename.

## Related scripts
- [test_session_usage](test_session_usage.md), [test_session_usage_mutation](test_session_usage_mutation.md)
- `scripts/fastcycle/tokens/transcript_ingest.py` (usage-only transcript ingest into the telemetry database)

## Last verified
2026-12-24: 52 test cases pass, 13 of 13 mutants killed (see `docs/qa/ctx_wp0/`).
