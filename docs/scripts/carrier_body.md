# scripts/gates/lib/carrier_body.sh — which file holds a carrier's full text (WP5a)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T20:49:57Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The one function every carrier-reading gate uses to find the file that holds a governance carrier's FULL text. A carrier (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) is declared in `config/carrier_forms.tsv` with a form (`full`, `core` or `cards`) and the path of its full text. For `full` the root file is the full text and is returned; for `core` and `cards` the declared path is returned. `cbp` is the gate helper: on an error it prints a path that does not exist, so the gate's own missing-file check fails loudly instead of skipping.

## Prerequisites

`bash`, `awk`, `cmp`, `mktemp` for the test only.

## Usage examples

```bash
bash scripts/gates/lib/carrier_body.sh . CLAUDE.md          # prints the path to read
. scripts/gates/lib/carrier_body.sh; carrier_body "$ROOT" GEMINI.md
```

## Exit codes

`0` the path is printed; `2` an error, nothing on stdout, the reason on stderr (no row, duplicate row, unknown form, a path that is not the carrier's own `carriers/full/<STEM>.full.md`, a missing target or dangling link, a target whose symlink resolution leaves the root, or a form that disagrees with the file: `full` with a file that differs from the full text, `core` or `cards` with a file equal to it).

## Edge cases

No `config/carrier_forms.tsv` and no `carriers/full` directory means a tree that has not adopted WP5a: the root file is returned. A `carriers/full` directory without a declaration is an error (a deleted declaration must not read as an unadopted tree). `carrier_body.sh --check <root>` (function `carrier_forms_check`) checks all four carriers at once: the gates call it and are BLIND (rc 2) when it fails; a gate whose tree declares carrier forms but cannot find this library is BLIND too, never a fall-back to the root file. A name that is not one of the four carriers (for example `Constitution.md`) is returned unchanged. The helper never guesses a path. Whether Claude Code's `@import` follows a symbolic link is NOT verified (no model call was made); the full-text links are therefore not imported by anything yet.

## Related scripts

`scripts/gates/test_carrier_body.sh`, `scripts/gates/cm_thin_carrier_delivery.sh`, `docs/scripts/cm_thin_carrier_delivery.md`.

## Last verified

2026-12-24T20:49:57Z: evidence under `docs/qa/ctx_wp5a/` (RED and GREEN runs, three-state gate matrix before and after, mutation run).
