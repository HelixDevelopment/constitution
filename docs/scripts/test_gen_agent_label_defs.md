# test_gen_agent_label_defs.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What it covers](#what-it-covers)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.182 / §11.4.231(F) / §11.4.224(A) / §11.4.201
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_gen_agent_label_defs.sh`

## Overview

Hermetic test suite for
[`gen_agent_label_defs.sh`](gen_agent_label_defs.md) and the independent checker
[`agent_label_frontmatter_check.py`](agent_label_frontmatter_check.md).

It proves the generator emits one definition per (model × effort) named exactly
`T<N>-<sanitised-branch>-<model>-<effort>`, deterministically and idempotently;
REFUSES to clobber hand-made or hand-edited files; and that `--check` detects
drift, missing and extra generated files. Every emitted file is parsed by a
parser that shares no code with the generator — the independence that makes the
verdict meaningful.

## Prerequisites

- `bash`, `sha256sum`, `python3` (PyYAML optional, used only as a cross-check),
  optionally `shellcheck`.
- A scratch dir under `${TMPDIR:-/tmp}`, created and removed by the suite.

## How to run

```text
bash scripts/multitrack/test_gen_agent_label_defs.sh
```

No arguments, no environment inputs, no RED_MODE switch.

## What it covers

- name shape and the sanitised-branch derivation;
- `model` in `{sonnet, opus}`, `effort` in the five-rung ladder, colour in the
  supported set, `name == file name`;
- the description label agreeing with the name and the frontmatter;
- **determinism/idempotency**: a second run is byte-identical (no timestamps);
- **refusals**: a hand-made target (exit 3) and a hand-edited generated file
  (hash mismatch, exit 4) are both left untouched;
- `--check` returning 1 on drift, missing or extra generated files.

## Exit codes

`0` only if every case passes; non-zero otherwise, with one `PASS`/`FAIL` line per
case naming the failing assertion.

## Edge cases and failure modes

- **The checker is the oracle, and the checker is itself a file** — if you change
  the generator and loosen the checker in the same commit, the suite still passes
  while proving nothing. Keep generator and checker changes reviewed together.
- PyYAML present vs absent changes strictness (a second cross-parse runs when it is
  importable). A "passes locally, fails in CI" result usually means that.
- It only proves the generated FORM. Whether a track's definitions are the right
  ones for that track is
  [`test_install_agent_label_defs.sh`](test_install_agent_label_defs.md)'s job.

## Related scripts

- [`gen_agent_label_defs.sh`](gen_agent_label_defs.md) — generator.
- [`agent_label_frontmatter_check.py`](agent_label_frontmatter_check.md) — checker.
- [`install_agent_label_defs.sh`](install_agent_label_defs.md) — installer.
- [`test_install_agent_label_defs.sh`](test_install_agent_label_defs.md) — the
  installer's suite.

## Last verified

2026-12-04 — the asserted properties and the dependency list re-read from the
working tree.
