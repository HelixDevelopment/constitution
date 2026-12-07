# ext_yaml.py — strict parser and deterministic emitter for a restricted YAML subset

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The manifest parser of the extension engine. It exists for two stated reasons: `PyYAML` and `yq` may be
absent on a consumer host, and a full YAML loader is a larger attack surface than an extension manifest
needs. Standard library only.

The subset it accepts is small and written down: block mappings with plain keys matching
`[A-Za-z0-9_][A-Za-z0-9_.-]*`, block sequences (including at their parent key's indent), plain / single-
quoted / double-quoted scalars, `true`/`false`/`null`/`~`, plain integers, flat one-line flow lists, and
comments.

**The contract is that this parser and PyYAML never disagree silently.** A plain scalar that YAML 1.1
would read as something else is **rejected** rather than guessed at: octal/hex/binary/underscore/
sexagesimal numbers (`010`, `0x10`, `1_000`), floats (`1.0`, `.inf`, `.nan`), `yes`/`no`/`on`/`off`/
`y`/`n` and their case variants, `True`/`NULL` variants, timestamps, `=` and `<<`, and leading-sign
integers. Quote such values and they parse.

## Prerequisites

Python 3 standard library. No third-party dependency by design.

## Usage examples

```python
import ext_yaml

doc = ext_yaml.parse(open("extension.yml", encoding="utf-8").read())
text = ext_yaml.dump(doc)          # round-trips through parse, byte-stable
assert ext_yaml.parse(text) == doc
```

## Edge cases

**Rejection is the feature, not a limitation.** `YamlError` is raised for tabs in indentation, anchors
and aliases, tags, block scalars (`|` `>`), document markers, non-empty flow mappings, nested flow,
directives, duplicate keys, NUL and other C0/C1 control characters (bar tab, LF, CR), `U+2028`/`U+2029`
(line breaks to YAML 1.1 but not to this parser), a byte-order mark anywhere, integers longer than 18
digits, keys YAML 1.1 would type as non-string (`on:`, `010:`), bad indentation, `key: a: b` ambiguity,
and a top-level scalar or list.

**Limits are declared constants.** `MAX_BYTES` 262144, `MAX_LINES` 10000, `MAX_DEPTH` 20,
`MAX_SCALAR` 8192, `MAX_NODES` 50000. A manifest that exceeds one is an error, so a pathological file
cannot exhaust the parser.

**The emitter quotes every string and refuses one it could not read back.** Round-tripping is the
assertion: if `dump` produced text that `parse` would read differently, the emitter fails instead of
writing an ambiguous manifest.

**Duplicate keys are rejected, not last-wins.** Last-wins is the silent divergence between loaders that
makes a manifest mean two different things to two tools.

## Internal behaviour

`_strip_comment()` and `_scalar()` walk a line with the quote state in hand; `_dq()` / `_sq()` handle the
two quoted forms (`''` escape for single; `\\ \" \n \t \r \/` for double); `_flow_seq()` handles the
one-line flat list; `_looks_like_key()` / `_split_key()` resolve the `key: value` split without the
`a: b: c` ambiguity. `parse()` drives those over the text with the limits applied, and `_dump()` emits
through `_q()`/`_sc()` so quoting is decided in one place.

## Related scripts

`ext_engine.py` (the only in-tree consumer) · `constitution_ext.sh` (the CLI) ·
`docs/design/constitution_extensions_plan.md` §3.2 (the manifest schema this parser serves).

## Last verified

2026-11-20 (no in-source header block at that revision; behaviour unchanged since 2026-10-29).
