# cm_mandatory_helixtranslate_pipeline.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:31:36Z |
| Status | active |
| Status summary | Implements the §11.4.255 single-engine pipeline shape check; engine source, no foreign engine, fail-loud, runnable |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Configuration (consumer DATA — §11.4.35)](#configuration-consumer-data-11435)
- [Edge cases and honest boundaries](#edge-cases-and-honest-boundaries)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

§11.4.255 makes the canonical pipeline the ONLY producer of a translated string and names
`scripts/translation/translate-pipeline.sh` as its landed location. For that to hold the
pipeline must be a real, runnable script that (a) takes the HelixTranslate engine from the
consumer through `HELIX_TRANSLATE_BIN` rather than baking a machine-specific path, (b)
contains NO second engine — a foreign translation API inside the canonical pipeline
re-opens exactly the "which engine produced this string" drift the anchor closes — and
(c) FAILS LOUD on engine exhaustion instead of quietly writing the source string, a
partial result or an empty file.

All three are mechanically decidable, so they are checked rather than restated. The gate
does NOT judge translation quality: accuracy is §11.4.256 / §11.4.237 territory and the
honest boundary is printed on every verdict.

## Prerequisites

- bash 4+, coreutils and grep. `cm_no_byte_identical_fork` additionally needs
  `sha256sum`/`shasum` and `find`; `cm_mandatory_translation_review` needs `python3`
  for the syntax check only (absent → BLIND, never PASS).
- No credentials, no network, no engine binary: every one of these gates is read-only.
- Optional: git, for the tracked-file check in `cm_session_resumption_file_present`
  (skipped outside a work tree).

## Usage

```
scripts/gates/cm_mandatory_helixtranslate_pipeline.sh [--root DIR]
```

Exit contract shared by all four gates: `0` PASS · `1` FAIL · `2` BLIND (an input the gate
cannot read) · `3` SKIP (declared disabled — never a fabricated PASS) · `64` usage error.
Every run prints a machine-readable `VERDICT:` line first, then one line per finding.

## Configuration (consumer DATA — §11.4.35)

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_TRANSLATION_DIR` | `scripts/translation` | pipeline directory; `-` = honestly disabled (SKIP) |
| `CM_TRANSLATE_PIPELINE` | `translate-pipeline.sh` | pipeline script name inside that directory |
| `CM_FOREIGN_ENGINE_RE` | the foreign translation APIs §11.4.255(b) names | ERE of engines that must not appear |

No project path is hardcoded: every location is consumer data with a sensible default, so
the gate travels to any incorporating project unchanged.

## Edge cases and honest boundaries

- **Comments are stripped before matching.** A pipeline that documents "deliberately not
  deepl.com — one engine only" PASSes; rejecting it would be the §11.4.201(1)
  false-positive refusal. Only non-comment matches are a foreign engine.
- **An assignment is required, not a mention.** The engine must be ASSIGNED from
  `HELIX_TRANSLATE_BIN`; an error message that merely names the variable does not make the
  engine consumer-supplied.
- **Fail-loud has two halves.** Some non-zero exit must exist, AND the engine invocation
  itself must be guarded (`set -e` in effect, an `if ! …ENGINE` test, or a `|| … exit N`).
  A usage branch that exits 64 does not make exhaustion loud: with the invocation's status
  discarded, a failed translation is written as if it had succeeded.
- **Statement-shaped, not line-leading.** A one-line `if …; then exit 1; fi` guards just as
  hard as a multi-line one and is accepted.
- **`CM_TRANSLATION_DIR=-`** is an honest SKIP (exit 3), never a PASS.

## Internal behaviour

Read-only, and nothing in the pipeline executes: `bash -n` parses without running, so no
engine binary, network call or credential is touched. Filename and exec bits are checked
first (a pipeline no caller can run produces nothing), then the three content conditions.
Findings accumulate so one run names every violation. Exit contract: 0 PASS · 1 FAIL ·
2 BLIND · 3 SKIP · 64 usage.

## Related scripts

- `scripts/gates/cm_mandatory_helixtranslate_pipeline_mutation_test.sh` — the paired §1.1
  test: golden-good, the comment control needle, and condition mutations for second engine,
  baked engine path, removed fail-loud, missing exec bit, missing pipeline.
- `scripts/gates/cm_mandatory_translation_review.sh` — the §11.4.256 sibling that gates the
  reviewer side of the same pipeline.
- `scripts/translation/translate-pipeline.sh` — the artefact this gate guards (§11.4.255).

## Last verified date

2026-12-06 — verified by running the gate on this tree (PASS) and running its paired
mutation test (all cases behaved).
