# render_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Inputs](#inputs)
- [Refusal rules](#refusal-rules)
- [Exit codes](#exit-codes)
- [Limits](#limits)
- [Related files](#related-files)

Source: `scripts/upstream_forks/render_register.py`.

## Overview

Renders the four generated blocks of the third-party register
(`docs/third_party/upstream_fork_register.md`) from tracked data. Each block sits between two fixed
marker lines: `register-table` (one row per `candidates.tsv` row, sorted by numeric TP id, with the
Reproduction and Investigation cells read from the item database and the fork pin count), `bindings`
(the binding line each row's item description must hold), `tp05-patches` (`codegraph_patches.tsv`,
each status cross-checked against the probe output named in `sources.tsv`) and `id-mapping`
(`id_mapping.tsv`). `render()` is a pure function of the collected data: no clock, no environment, no
network. The checker imports this module and compares its output with the committed register byte for
byte, so a hand edit inside a block is always caught. The module also holds the one character rule
(`char_ok`), the one GitHub parser (`parse_github_repo`) and the one output sink (`redact`) the checker
uses.

## Usage

```bash
# print the rendered blocks (each between its marker lines); writes nothing
python3 -I scripts/upstream_forks/render_register.py --print

# rewrite the blocks in place; every byte outside them is kept
python3 -I scripts/upstream_forks/render_register.py --write
```

Options: `--repo DIR` (default: the git top level of the current directory) and `--db SQLITE` (default
`docs/workable_items.db`, opened read-only). Exactly one of `--print` and `--write` is required.

## Inputs

`docs/third_party/candidates.tsv`, `id_mapping.tsv`, `codegraph_patches.tsv`, `sources.tsv` (and the
licence and probe files it names), `docs/dependencies/upstream_forks.tsv`, and the item database.
`external_names.tsv` is read by the checker only.

## Refusal rules

A source cell is refused, never escaped, when it holds a tab, CR, LF, backslash, `|`, or any character
outside printable ASCII plus U+00A7, so each cell has exactly one rendering. Also refused: an unknown
item, a bad upstream, a security-private TSV row (never written to a public register), licence sources
that disagree, a probe status that does not match its probe output, a repeated or non-numeric TP id, and
(with `--write`) a missing, duplicated or malformed marker, in which case nothing is written. A source
that cannot be read at all (an OS or database error) raises `Unreadable`, a subclass of `Refusal`; the
checker reports it as BLIND.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | rendered (and, with `--write`, written) |
| 1 | a source was refused or could not be read; the message names the file and row |
| 2 | internal error: an uncaught exception; its traceback is printed through `redact` |
| 64 | usage error (the argparse message is printed through `redact`) |

## Limits

- It renders what the data says; it does not check that the data is true. The checker's other checks
  (citations, manifest, SHA256SUMS, bindings, online probes) do that.
- `redact` rewrites absolute paths by a character class: a path holding spaces is cut at the first space
  and its basename is always printed.
- The database is opened read-only through a SQLite URI whose path is percent-encoded.

## Related files

- Checker: `scripts/upstream_forks/check_upstream_fork_register.py` ([guide](check_upstream_fork_register.md))
- Test: `scripts/upstream_forks/tests/test_render_register.py` ([guide](test_render_register.md))
- Register: `docs/third_party/upstream_fork_register.md`
