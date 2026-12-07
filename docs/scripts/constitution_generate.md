# `constitution_generate.py` — generate and verify the index

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Side-effects, and the atomicity guarantee](#side-effects-and-the-atomicity-guarantee)
- [Exit codes (the contract's own table)](#exit-codes-the-contracts-own-table)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/constitution_generate.py` turns the canonical `Constitution.md` into the machine-readable
artefacts: one grouped Markdown file per anchor group under `constitution/groups/`, plus
`constitution_index.yaml`. `check` runs the same generation into a temporary directory and compares it with
what is committed.

## Caller contract

```
python3 scripts/anchors/constitution_generate.py generate --source PATH --groups-dir DIR --index-out FILE
python3 scripts/anchors/constitution_generate.py check    --source PATH --groups-dir DIR --index-out FILE
```

Two subcommands, three required options each, **no optional flags**. Run `check_deps.sh` first if PyYAML's
presence is in doubt.

## Inputs

The source Markdown, the groups directory and the index path. Parsing goes through `anchor_lib`, so the same
opener forms are recognised here as everywhere else.

## Outputs

`generate` writes the group files and the index. `check` writes only under a temporary directory and reports
what differs.

## Side-effects, and the atomicity guarantee

`generate` writes the real paths, but never partially: it builds into a sibling scratch location and moves
the result into place only on full success. This closes two real failures — a later anchor's malformed
heading after earlier groups were already written, and a `--groups-dir` with a trailing separator that made
the scratch directory a CHILD of the output directory (so the cleanup step deleted the work it had just
written). `os.path.normpath` collapses the trailing separator before scratch is derived.

`check` writes nothing in the tree.

## Exit codes (the contract's own table)

- `0` — success.
- `1` — drift detected (`check` only): the source moved since the last `generate`. This is the benign state
  while the constitution is being actively edited.
- `2` — a malformed heading. No output file is written.
- `3` — an unclassified anchor. No output file is written.
- `4` — hand-edit divergence (`check` only): the source is byte-identical to what the committed index
  records, yet the committed output differs from what `generate` would now produce. Nothing legitimate
  explains that, so it is a tamper signal distinct from ordinary staleness.
- `5` — PyYAML missing.
- `6` — I/O failure or an unusable path. No output file is written.

## Edge cases

- Exit 1 and exit 4 are genuinely different conditions, not a cosmetic split: 1 means the source changed, 4
  means only the OUTPUT changed.
- The source's own content hash is used for that comparison, not a git commit id — a first attempt keyed on
  the commit was wrong both outside a git repository and inside one where an unrelated commit moved `HEAD`.

## BLIND vs PASS

`check` exits 0 only when a freshly generated index matches the committed one. It never reports "cannot
tell": a missing source, a missing index or a malformed heading is a named non-zero exit.

## Related documents

`docs/scripts/anchor_lib.md`, `docs/scripts/constitution_link_check.md`,
`docs/scripts/constitution_wiring_audit.md`, `docs/scripts/test_generate_us3.md`,
`docs/scripts/test_regeneration_matches_committed.md`,
`specs/003-reorganize-constitution-yaml/contracts/generator-cli.md`.
