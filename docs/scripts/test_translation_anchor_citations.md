# `test_translation_anchor_citations.py` — stale translation-sense 140/141 citations

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What it pins, with its own fixtures first](#what-it-pins-with-its-own-fixtures-first)
- [Why the fixtures come first](#why-the-fixtures-come-first)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_translation_anchor_citations.py` guards a specific re-mint. The HelixTranslate
pipeline and the independent per-language review were moved from §11.4.140/§11.4.141 to §11.4.255/§11.4.256
(commit `5ed8c80`). §11.4.140 is now the action-prefix system and §11.4.141 token efficiency, so any sentence
that still cites 140/141 in the TRANSLATION sense points at the wrong rule.

## Caller contract

```
python3 scripts/anchors/tests/test_translation_anchor_citations.py      # no arguments, no options
```

## What it pins, with its own fixtures first

Before scanning the corpus, the file checks that the detector itself works:

- golden-bad: a translation-sense §11.4.140 citation is flagged.
- golden-bad: a per-language-review §11.4.141 citation is flagged.
- golden-FALSE carrier: an action-prefix-sense §11.4.140 sentence is NOT flagged.
- golden-FALSE carrier: a token-efficiency-sense §11.4.141 sentence is NOT flagged.
- golden-FALSE carrier: a re-mint note ("re-minted from 11.4.140 to 11.4.255") is NOT flagged.

Only then does it scan `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md` and `docs/translations.md`.

## Why the fixtures come first

Without them the check would be unfalsifiable: a detector that flags nothing would pass forever. The two
golden-bad cases prove it can fire; the three golden-FALSE carriers prove it does not fire on the same
numbers used in their CURRENT sense — which is the whole difficulty, since the number alone does not say
which sense is meant.

## Side-effects

Reads five files. Writes nothing beyond a temporary tree for its own fixtures.

## Exit codes

`0` every fixture held and no stale citation exists; `1` otherwise, with each stale sentence printed.

## Related documents

`docs/scripts/constitution_link_check.md`, `Constitution.md` §11.4.255, §11.4.256,
`docs/scripts/anchor_lib.md`.
