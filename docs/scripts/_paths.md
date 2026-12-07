# `_paths.py` — location-independent paths for the anchors tests

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Exported names](#exported-names)
- [Caller contract](#caller-contract)
- [Edge case worth knowing](#edge-case-worth-knowing)
- [Why this is a guide and not just a helper](#why-this-is-a-guide-and-not-just-a-helper)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/_paths.py` exists because the anchors tests used to open the cwd-relative path
`constitution/Constitution.md`, which only exists when the current directory is a CONSUMER root that vendors
the canon as a `constitution/` submodule. Run from the canon root — or from anywhere else — they failed for a
reason that had nothing to do with what they test.

It resolves the canon from **its own file location** instead, so the same command works from the canon root,
from a consumer root and from any unrelated directory.

## Exported names

```python
from _paths import CANON, SRC
# CANON -> the directory three levels above this file (the canon root)
# SRC   -> <CANON>/Constitution.md
```

Both are `os.path.realpath`-resolved, so a symlinked checkout behaves like a real one.

## Caller contract

Library; imported by every test in this directory. No CLI, no arguments.

## Edge case worth knowing

The logical prefix `constitution/groups/...` that the generator writes into an index `location` field is a
fixed OUTPUT contract, not a lookup. It is deliberately NOT made location-independent: changing it would
change the generated artefacts. Only the INPUT path is resolved dynamically.

## Why this is a guide and not just a helper

It is the fix for a ranked failure (`known_failures_v73` rank 1): a test suite that silently depended on the
caller's working directory reported failures that were really invocation mistakes. Every anchors test now
imports this module rather than composing a path.

## BLIND vs PASS

Importing `_paths` cannot report either. What matters is downstream: a test that cannot find the canon now
fails loudly at open time instead of comparing against a path that happens to exist.

## Related documents

`docs/scripts/run_all.md`, `docs/scripts/test_cwd_independence.md`,
`docs/scripts/constitution_generate.md`.
