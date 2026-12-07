# cm_mandatory_translation_review.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:31:36Z |
| Status | active |
| Status summary | Implements the §11.4.256 independent-review mechanism contract; runnable, closed provider registry, closed verdict vocabulary, fail-closed |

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

§11.4.256 requires every translated artifact to be independently reviewed before it
ships, with a STRICT machine-readable PASS/FAIL verdict, and it makes the decisive property
explicit: an UNAVAILABLE reviewer must BLOCK the artifact. §11.4.255 gives provenance;
§11.4.256 turns "a string was produced" into "a string was verified".

The failure mode this gate exists to catch is the tempting one — a reviewer that cannot
reach its provider returning PASS by default, which would make every unreviewed translation
look verified. So the gate asserts the mechanism's CONTRACT: driver and engine both present
and runnable; a CLOSED provider registry with at least two members so a reviewer distinct
from the translator is selectable; a strict verdict whose vocabulary is closed to
PASS/FAIL/ERROR; and an absent API key yielding ERROR, never PASS.

## Prerequisites

- bash 4+, coreutils and grep. `cm_no_byte_identical_fork` additionally needs
  `sha256sum`/`shasum` and `find`; `cm_mandatory_translation_review` needs `python3`
  for the syntax check only (absent → BLIND, never PASS).
- No credentials, no network, no engine binary: every one of these gates is read-only.
- Optional: git, for the tracked-file check in `cm_session_resumption_file_present`
  (skipped outside a work tree).

## Usage

```
scripts/gates/cm_mandatory_translation_review.sh [--root DIR]
```

Exit contract shared by all four gates: `0` PASS · `1` FAIL · `2` BLIND (an input the gate
cannot read) · `3` SKIP (declared disabled — never a fabricated PASS) · `64` usage error.
Every run prints a machine-readable `VERDICT:` line first, then one line per finding.

## Configuration (consumer DATA — §11.4.35)

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_TRANSLATION_DIR` | `scripts/translation` | mechanism directory; `-` = honestly disabled (SKIP) |
| `CM_REVIEW_DRIVER` | `review-translations.sh` | driver script name |
| `CM_REVIEW_ENGINE` | `review_translation.py` | reviewer engine name |

No project path is hardcoded: every location is consumer data with a sensible default, so
the gate travels to any incorporating project unchanged.

## Edge cases and honest boundaries

- **The engine is compiled, never imported.** `py_compile` into a throwaway temp
  directory: no network call, no API key, no side effect on the tree.
- **The verdict vocabulary is matched as whole upper-case tokens**, not anchored to the
  `verdict` key. An engine that derives its verdict from a scoring decision is a compliant
  shape; anchoring on the key would refuse it (a false positive).
- **Two providers minimum.** Independence (§11.4.256(a)) is a PAIRING property: a single
  provider means the reviewer cannot be distinct from the translator, and the gate says so.
- **`python3` unavailable** makes the compile check undecidable → BLIND (exit 2), never a
  silent PASS.
- **`CM_TRANSLATION_DIR=-`** is an honest SKIP (exit 3).
- **Honest boundary:** the gate proves the mechanism CAN produce a verdict and CANNOT
  default to PASS. It does not prove any given artifact was reviewed, nor that a review
  judged well — that needs a real credentialed run (§11.4.107(10)).

## Internal behaviour

Read-only. Driver: existence, exec bit, `bash -n`. Engine: existence, `py_compile`, then
three source-shaped greps — the closed `PROVIDERS` registry (member count parsed by awk
between the braces), the three verdict tokens, and the ERROR/missing-key fail-closed pair.
Findings accumulate. Exit contract: 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.

## Related scripts

- `scripts/gates/cm_mandatory_translation_review_mutation_test.sh` — the paired §1.1 test:
  golden-good, a third-provider control needle, and mutations for removed fail-closed path,
  single-provider registry, renamed verdict value, syntax error, missing engine.
- `scripts/gates/cm_mandatory_helixtranslate_pipeline.sh` — the §11.4.255 sibling.
- `scripts/translation/review-translations.sh` / `review_translation.py` — the mechanism this
  gate guards (§11.4.256).

## Last verified date

2026-12-06 — verified by running the gate on this tree (PASS) and running its paired
mutation test (all cases behaved).
