# agent_label_frontmatter_check.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Output and exit codes](#output-and-exit-codes)
- [What it actually rejects](#what-it-actually-rejects)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.182 (extension 8) / §11.4.231(F) / §11.4.201
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/agent_label_frontmatter_check.py`

## Overview

A strict, **generator-independent** validator for agent-type label definitions
(`T<N>-<branch>-<model>-<effort>.md`). It exists so the test suite can judge the
generator's output with a parser that shares no code with the generator — the
§11.4.245 oracle-independence discipline applied to a config generator.

Both accepted type-name shapes are supported:

- `T<N>-<sanitised-branch>-<model>-<effort>` (model segment present, the default);
- `T<N>-<sanitised-branch>-<effort>` (model segment omitted, the
  `AGENT_LABEL_MODEL_NAMES=true` mode).

The model-bearing regex is tried first, so `T1-main-sonnet-low` is always read as
model `sonnet` + effort `low`, never as a model-less branch `main-sonnet`.

## Prerequisites

- `python3`. `PyYAML` is **optional** and used only as a second, cross-checking
  parse: when importable, `yaml.safe_load` must agree with the line parse; when
  absent, the check simply runs without that cross-check.

## Usage

```text
python3 -I agent_label_frontmatter_check.py FILE [FILE...]
```

`-I` (isolated mode) is the intended invocation: it keeps an ambient `PYTHONPATH`
or user site-packages from changing the verdict.

## Output and exit codes

One line per file: `OK <file>` or `BAD <file>: <reason>`.

| Code | Meaning |
| --- | --- |
| `0` | every file OK |
| `1` | at least one BAD |
| `2` | usage error (no arguments) |

## What it actually rejects

- no frontmatter (first line not `---`), or frontmatter never closed;
- a malformed frontmatter line, an unknown key, a duplicate key, a missing key;
- a YAML cross-parse disagreement when PyYAML is installed;
- a `name` over 256 chars or containing `:` or `/`;
- a `name` that does not match either type-name shape;
- `name + ".md"` not equal to the file's own basename;
- `model` outside `{sonnet, opus}`, `effort` outside
  `{low, medium, high, xhigh, max}`, `color` outside the supported set;
- `model` disagreeing with the name's model segment (when the name carries one);
- a `description` that does not begin with the §11.4.182 label text, or whose
  label track/effort/model/branch disagree with the name and frontmatter.

## Edge cases and failure modes

- **A model-less name takes its model from the frontmatter** — so a drifted
  frontmatter model is still caught, but the *name* check cannot catch it.
- Read-only: it writes nothing and prints one line per file.
- It validates **shape**, not intent: a definition that is internally consistent
  but semantically wrong for its track passes this check.

## Related scripts

- [`gen_agent_label_defs.sh`](gen_agent_label_defs.md) — the generator whose output
  this parses.
- [`install_agent_label_defs.sh`](install_agent_label_defs.md) — the installer.
- [`test_gen_agent_label_defs.sh`](test_gen_agent_label_defs.md) — the suite that
  pairs generator and checker.

## Last verified

2026-12-04 — `check()`'s rejection list, both name regexes and the exit codes
re-read from the working tree.
