# cm_setup_prompt_latest_present_mutation_test.sh — the §1.1 proof for the setup-prompt rotation, with the LEGACY and DOT-PATH traps

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:04:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Part 1 — fixture classification](#part-1-fixture-classification)
  - [Part 2 — gate mutants](#part-2-gate-mutants)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_setup_prompt_latest_present.sh` (`CM-SETUP-PROMPT-LATEST-PRESENT`). The gate
asserts `docs/prompts/setup/latest.md` exists, has a prompt heading, closes its fences, is non-empty,
rotates history canonically (`01`, `02`, …) and cites scripts that exist.

Three parts, and the third is unusual: **Part 3 runs the gate on the real repository** and prints its
verdict, so a green mutation suite cannot coexist with a red real tree unnoticed.

### Part 1 — fixture classification

| Expected | Fixtures |
| --- | --- |
| PASS | `GOOD` · `LEGACY-MENTION` (a `./constitution` line that says "legacy") · `NO-FOLLOWUPS` (an absent follow-up directory is not a defect) · `SUBMODULE-PATH` (`submodules/constitution/...` citations) |
| FAIL | `NO-LATEST` · `NO-PROMPT-HEADING` · `UNCLOSED-FENCE` · `EMPTY-BLOCK` · `MISSING-SCRIPT` · `MISSING-BARE-SCRIPT` · `LEGACY-ADD` (`git submodule add <url> constitution` without "legacy") · `LEGACY-IMPORT` (`@constitution/CLAUDE.md`) · `DOT-PATH` (`./constitution/...`) · `GAP` (`01`, `03`) · `DUP` (`02_a`, `02_b`) · `BAD-NAME` (`03_Bad.md`) · `LOCK` (a left `.rotate.lock`) · `FOLLOWUP-NO-FM` · `FOLLOWUP-BAD-BOOL` · `FOLLOWUP-GAP` · `LATER-HEADING-FENCE` (the only fence sits under a later level-two heading, which the installer rejects) · `PAD-003` / `PAD-3` · `LEGACY-SUBSTRING` ("legacy" only inside a file name) · `FOLLOWUP-MISSING-SCRIPT` · `FOLLOWUP-BAD-FLAG` |
| PASS (round 2 additions) | `TILDE-FENCE` (`~~~`, accepted by the installer) · `TEN-PLUS` (`01`..`11`, proving **numeric** not lexical order) · `FOLLOWUP-GOOD-CITE` |
| BLIND | `NO-DIR` (the prompt directory is absent) · `NO-CITATION` (the citation instrument found zero script citations — its **control needle** failed) |

`LEGACY-MENTION` versus `LEGACY-ADD`/`LEGACY-IMPORT`/`LEGACY-SUBSTRING` is the discrimination that
matters: a document may *mention* the legacy layout, but must not *instruct* its use. `TEN-PLUS` catches
the classical lexical-sort bug where `10` sorts before `2`. `LATER-HEADING-FENCE` mirrors the installer's
own acceptance rule, so the gate and the installer agree about what is installable.

### Part 2 — gate mutants

The gate is copied, one defect injected per mutant, and every fixture re-classified. Each mutant MUST
change at least one verdict (be KILLED).

## Prerequisites

`bash`, `sed`, `cmp`, `mktemp`, and the gate. Clears the caller's repository-locating git variables first
(`CL_GIT_SCRUB_VARS`). Throwaway fixtures only.

## Usage examples

```bash
bash scripts/gates/cm_setup_prompt_latest_present_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META RESULT: PASS (all fixtures classified, all mutants killed)` |
| `1` | `META RESULT: FAIL (<n> problems)`, or a `BAD mutant <id> SURVIVED` line |
| `2` | environment error |

`bash "$gate" --root "$repo"; echo "real-repo rc=$?"` prints the live verdict for this repository.

## What a FAIL means, and the top three causes

1. **`TEN-PLUS` failed** — history ordering is lexical, so `10` sorts before `2` and the rotation breaks
   once a project reaches double digits.
2. **`NO-CITATION` classified PASS** — the citation instrument's control needle failed and the empty
   result was read as clean. That is the §11.4.201(7)(b) false-null this file exists to prevent.
3. **`LATER-HEADING-FENCE` passed** — the gate accepts a prompt the installer rejects, so the gate and the
   installer disagree about what is installable.

## Related scripts

- `scripts/gates/cm_setup_prompt_latest_present.sh` — the gate.
- `scripts/install.sh` — the installer whose acceptance rule `LATER-HEADING-FENCE` mirrors.
- `docs/prompts/setup/latest.md` — the document under test; `docs/prompts/setup/` history and follow-ups.
- `Constitution.md` §1.1, §11.4.201(7)(b), §11.4.24.

## Last verified

2026-12-05T05:04:00Z — read directly from
`scripts/gates/cm_setup_prompt_latest_present_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
