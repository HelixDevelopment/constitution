# test_render_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2027-01-01T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Oracles](#oracles)
- [Exit codes](#exit-codes)
- [Limits](#limits)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/test_render_register.py`.

## Overview

Hermetic test of `scripts/upstream_forks/render_register.py`. It builds small fixture data in a scratch
directory under `${TMPDIR:-/tmp}`, calls the renderer, and compares the result with oracles that share
no code with the renderer. It also has one case per refusal rule (tab, CR, LF, backslash, `|`, a
character outside the allowed set, an unknown item, a bad upstream, a security-private row, a licence
disagreement, a probe-status mismatch, a repeated id, a non-numeric id, an old id mapped twice, a cell
holding security-private with more text) and cases for the `--write` splice (bytes outside the blocks
kept; bad markers refused). Command-line cases run the module as a program: an unknown option carrying
an absolute path exits 64 with the path redacted, and `--write` without a register exits 2 through the
excepthook with the path redacted. `collect` is run with the database under directory names holding
`#`, `?` and `%41`; it must open that file and create no stray file. No network is used; the scratch directory
is removed on exit.

## Usage

```bash
python3 scripts/upstream_forks/tests/test_render_register.py
# against another copy of the renderer (used by the mutation tool)
RENDERER_UNDER_TEST=/path/to/render_register.py python3 scripts/upstream_forks/tests/test_render_register.py
```

## Oracles

- Golden: expected Markdown for small fixture TSVs, typed by hand in the test file.
- Parse: the rendered register table is parsed by markdown-it-py (a third-party parser) and each cell's
  text must give back the source value.
- Real: `render()` of this repository's data, parsed by markdown-it-py, equals the cell text of the
  round-5 register table read with `git show 4b9cd97f:<register>`, except eight recorded cell rewrites and two re-minted
  line ranges (`docs/jev/troubleshooting.md:198-213` to `:199-214`, `:151-180` to `:152-181`), which are
  mapped in the round-5 text before parsing (a wrong range still fails)
  (six for the citation grammar of T15, two for the prose word grammar of review round 2). Skipped, with
  a printed reason, when that commit is not in the object store.

## Exit codes

0 every case passed; 1 at least one case failed; 2 setup failed (module or markdown-it-py missing).

## Limits

- The golden Markdown was typed by the author of the renderer; it is an independent statement of the
  expected output, not an independent author.

## Related files

- Renderer: [render_register.md](render_register.md)
- Checker suite: [test_check_upstream_fork_register.md](test_check_upstream_fork_register.md)
