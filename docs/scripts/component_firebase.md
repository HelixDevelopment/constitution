# scripts/firebase — Firebase data review component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/firebase/review_round.sh` is the §11.4.47 Firebase data review pass. Before a bigger working round it
reads Crashlytics, Analytics and Performance findings, classifies each by the anchor's severity table, maps
each onto an existing tracker entry, and drafts a workable item for every finding that is not yet recognised.
It does not know a Firebase project or a credential, and it never invents one.

## Entry points

| File | Role |
| --- | --- |
| `review_round.sh` | the pass ([guide](review_round.md)) |

The cadence gate over it is `scripts/gates/cm_firebase_review_cadence.sh` ([guide](cm_firebase_review_cadence.md)).

## Usage

```bash
review_round.sh [--config <file>] [--trigger <t>] [--severity-min <s>] [--mode review|check|fixture|selftest] \
                [--fixtures <dir>] [--out <dir>] [--file-item] [--json]
review_round.sh --print-example-config
```

Triggers are `pre-build`, `pre-flash`, `pre-tag` (blocking) and `daily`, `post-deployment-burn-in`
(non-blocking). `--mode check` only decides whether the last review is fresh enough for a trigger.

## Inputs and outputs

- Input: a consumer key=value binding (`--config` or `$FIREBASE_REVIEW_CONFIG`). The Firebase call sits behind
  one seam, `firebase_fetch_cmd`, invoked as `<cmd> crashlytics|analytics|performance`, which must print that
  source's findings as JSON. The script never speaks the Firebase protocol itself.
- Output under the report directory: a Markdown report, `latest.json` (the record `--mode check` reads), and on
  stdout `SOURCE:`, `FINDING:`, `DRAFT:` lines ending in one `VERDICT:` line. It drafts entries and never edits
  `Issues.md`; `--file-item` is the one opt-in write and goes through the workable-items CLI.
- Exit codes: 0 PASS, 1 FAIL, 2 config error or blind, 4 honest SKIP (a prerequisite is genuinely absent, with
  a closed reason code that names the missing variable, never a value).

## Tests

`scripts/gates/cm_firebase_review_cadence_mutation_test.sh` is the paired test. `--mode selftest` plants known
inputs and asserts the exact severity, dedup tier and draft count. `--mode fixture` runs the classification
logic over fixture JSON and proves logic only (§11.4.289 clause C.2).

## Honest limits

- A fixture-driven run proves nothing about Firebase and is labelled as such in its own output.
- The real fetch seam is consumer-owned. `UNCONFIRMED:` any live Firebase run; none was made for this guide.
- A source that exits non-zero is a FAIL naming that source, and unparseable JSON is BLIND rather than empty.
- Needs `bash`, `awk`, `sed`, `date`, `jq`, `sha256sum`. A missing `jq` or `sha256sum` is listed as a missing
  prerequisite and the run ends as an honest SKIP (exit 4); the config-error exit 2 for them is only a later
  backstop.

## Related guides

- [review_round](review_round.md), [cm_firebase_review_cadence](cm_firebase_review_cadence.md), [Script guides index](README.md)
