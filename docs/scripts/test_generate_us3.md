# `test_generate_us3.py` — the generator's behaviour and failure contracts

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What it pins](#what-it-pins)
- [Inputs](#inputs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_generate_us3.py` exercises the generator's two subcommands and, more importantly,
its FAILURE contracts. A generator that produces the right output when everything is well and the wrong exit
code when something is broken is a generator nobody can gate on.

## Caller contract

```
python3 scripts/anchors/tests/test_generate_us3.py      # no arguments, no options
```

## What it pins

- `generate` writes the expected group files and index.
- `check` reports drift on a stale index (exit 1).
- A malformed heading exits 2 and writes **no** output file.
- An unclassified anchor exits 3, also with no output.
- A hand-edited index is distinguished from an ordinary stale one: exit 4 versus exit 1.
- No partial output survives a mid-generation failure.

## Inputs

The canonical `Constitution.md` and the real generator; several cases write a deliberately malformed corpus
into a temporary directory.

## Side-effects

Temporary directories only; the real groups directory and index are never written.

## Exit codes

`0` all cases passed, `1` a case failed.

## BLIND vs PASS

The "no output file on failure" assertions are what make the exit codes trustworthy: an exit code that comes
with a half-written index would let a caller carry on with a corrupt artefact.

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/test_generate_minors.md`,
`docs/scripts/test_regeneration_matches_committed.md`,
`specs/003-reorganize-constitution-yaml/contracts/generator-cli.md`.
