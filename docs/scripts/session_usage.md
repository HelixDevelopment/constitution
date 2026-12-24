# scripts/context/session_usage.py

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
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The measurement harness of the context-efficiency plan (WP0). The plan document (revision 3, commit `a8ee23e5b` of the planning branch) is not on `main` at the time of
writing; land it before WP8 relies on the interface. The plan writes the usage call as
`session_usage.py --transcript ... --out ...`; the tool needs the `usage` subcommand (`session_usage.py usage --transcript ... --out ...`).
It answers two different questions and never mixes them:

- **What does a session actually pay?** `usage` reads the API usage fields (input, cache creation, cache read,
  output) from a session transcript. These are exact. They are the only exact token numbers on the host.
- **How big is the static text?** `footprint` measures the always-loaded carriers and other text in bytes and in
  **estimated** tokens, reported **per platform**: one session loads its own carrier plus the user and memory indexes,
  not all four carriers and not `Constitution.md`. The sum of every file (`all_files_*`) is not a per-turn cost.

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

# freeze and check the probe corpus (the anchors must occur in all four carriers)
python3 -I scripts/context/session_usage.py corpus --corpus config/context/probe_corpus.json \
  --check-freeze config/context/probe_corpus.sha256 --carriers-root .

# BEFORE/AFTER, same model and CLI version required
python3 -I scripts/context/session_usage.py compare --before arm_before.json --after arm_after.json --out delta.json
```

## Output
Every record is canonical JSON: sorted keys, no clock, no absolute path, no file content. Equal inputs give a
byte-identical record.

- `usage`: `turns`, `input`, `cache_creation`, `cache_read`, `output`, `first_turn`, `model`, `cli_version`,
  `transcript_sha256`, `excluded_synthetic_rows`, `excluded_all_zero_turns`, `repeated_ids_with_differing_usage`,
  `skipped_unparsable_lines`. Client-made `<synthetic>` rows and all-zero replayed turns are excluded and counted. A
  message id that repeats is counted once, taking the per-field maximum (a resumed transcript can replay a turn with
  zeroed usage).
- `footprint`: `items` (each carrier and `--item`, `present` with bytes, estimated tokens and sha256, or `absent`
  with null bytes), `imports` (`@path` files inside the root that a carrier or user index pulls in), `skipped_imports`
  (counts of `@path` references not followed: outside the root, not a file), `totals` (`per_session_load` per
  platform, `not_loaded_reference`, `all_files_*`, per-class totals), `tokenizer`, `controls`, and `determinism` (three runs, identical or not).
- `corpus`: prints the corpus sha256. It needs at least 12 probes of each of the three kinds, every probe sandboxed
  with an oracle from tool calls, file state or the delivery ledger (an oracle that describes what the model says is
  refused), and with `--carriers-root` every rule anchor present in all four carriers.
- `compare`: before, after, delta and ratio per field, kept separate; a lower total caused only by cache reads is not
  a saving.

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | measured, record written |
| 1 | a check failed: corpus invalid or differs from the freeze, the two arms differ in model or CLI version, or the three footprint runs differ |
| 2 | could not measure: transcript or item unreadable, no real usage rows (only `<synthetic>` or all-zero turns), a usage field missing, nothing present, a failed control, a usage record missing a field, an output that cannot be written, a duplicate `--item`. Never a pass, never a zero |

## Edge cases
- A transcript with no usage fields exits 2. A usage object missing one of the four fields exits 2: a missing field
  is not filled with zero. A turn whose four fields are all zero is a replay, not a measurement: it is excluded and
  counted, and a transcript with only such turns exits 2.
- `compare` refuses (exit 1) arms whose model or CLI version differ, or is `unknown` in either arm.
- An item that does not exist is reported `absent` with null bytes. It is not counted as 0 and is left out of totals.
- `@path` imports are followed only to files inside `--root`, at most 5 levels deep, once each; references outside the
  root or to missing files are counted in `skipped_imports`, never dropped silently. An `@path` inside backticks is
  not an import. Whether the CLI follows an `@path` outside the project is not checked here.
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
2026-12-24: round 2 (review of PR 139): 36 of 36 mutants killed, 96 test cases pass (see `docs/qa/ctx_wp0/`). The usage baseline (N=3) is `docs/qa/ctx_wp0/baseline_usage.json`.
2026-12-24: round 3 (R2-1 per-platform imports, R2-2 to R2-4): 44 of 44 mutants killed, 114 test cases pass. Imports in per_session_load are resolved per platform; only all_files_with_imports_* is the de-duplicated union.
