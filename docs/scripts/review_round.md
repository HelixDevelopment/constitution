# review_round.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:19:56Z |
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

`scripts/firebase/review_round.sh` is the §11.4.47 Firebase data review pass. Before every "bigger
working round" it queries all three axes — Crashlytics (fatals + non-fatals + ANRs), Analytics and
Performance — classifies each finding by the anchor's severity table, dedup-maps it onto an existing
tracker entry through the three-tier algorithm (exact issue id, then stacktrace-similarity cluster
hash, then operator merge review), and drafts a workable item for every finding that is not yet
recognised.

**What it does not do, stated up front.** It does not know your Firebase project, your app id or your
credential, and it will not invent one. It does not run a review against a stub and call the result
green — §11.4.289 forbids a mock-driven PASS as evidence about the real system. When a prerequisite is
genuinely absent it SKIPs with a closed reason code that NAMES the missing thing (variable names only,
never values) and says exactly what would have to be supplied. That SKIP is recorded, it is an honest
gap, and it is never a PASS.

The Firebase call sits behind ONE documented seam, `firebase_fetch_cmd`, so the classification,
dedup and drafting logic is exercisable against fixture inputs. Fixture runs prove the LOGIC; they
prove nothing about Firebase and the script says so in its own output.

## Prerequisites

- `bash`, `awk`, `sed`, `date`, `jq`, `sha256sum`. A missing `jq` or `sha256sum` is a CONFIG ERROR
  naming the tool, never a silent empty result.
- A consumer binding (§11.4.35 DATA) resolved from `--config`, `$FIREBASE_REVIEW_CONFIG`, or the
  project default — see `--print-example-config` for the schema.
- For a live run: the Firebase project id, a readable service-account credential (a path in
  `firebase_credentials`, or the NAME of an env var in `firebase_credentials_env`), and an
  executable `firebase_fetch_cmd` seam that prints each source's findings JSON.

## Usage examples

Print the binding template, including the exact JSON schema the seam must print:

```sh
scripts/firebase/review_round.sh --print-example-config
```

Run the full pass for a blocking trigger:

```sh
scripts/firebase/review_round.sh --config config/firebase.conf --trigger pre-build
```

Ask only "is the review fresh enough for this trigger?" — the mode a gate calls:

```sh
scripts/firebase/review_round.sh --config config/firebase.conf --mode check --trigger pre-tag
```

Run the classification/dedup/drafting logic over fixture inputs (gate-logic evidence only):

```sh
scripts/firebase/review_round.sh --mode fixture --fixtures qa-results/firebase_fixtures --out /tmp/fb
```

Run the 34-assertion self-test:

```sh
scripts/firebase/review_round.sh --mode selftest
```

## Edge cases

- **No binding at all** → exit 4 SKIP, `firebase_review_not_bound`, every missing prerequisite listed
  by name, plus the tracked item the gap owes. The state of this hub today.
- **Binding present, credential absent** → exit 4 SKIP, `firebase_credentials_absent`, naming the
  config key and the env var NAME — never the value.
- **One source fails or answers unparseable JSON** → exit 1 FAIL naming that source. A review that
  queried two of the three axes is the exact bluff §11.4.47 element 2 forbids.
- **All three sources answer with zero findings** → PASS, with a note that the pass ran and found
  nothing: a measured zero is evidence, an absent measurement is not.
- **`--severity-min`** filters what is DRAFTED, never whether the pass runs (the anchor's own reading
  of "the pass itself MUST execute").
- **`--mode check` with a stale/absent record** on a blocking trigger → exit 1. On `daily` or
  `post-deployment-burn-in` → exit 0: those are sweeps, not gates.
- **Corrupt `latest.json`** → exit 2 BLIND, never "stale": an unreadable record and an old record are
  different facts.
- **Credential handling** — the value is never read into a variable, never printed, never logged
  (§11.4.10). Only its presence and the variable's NAME appear in output.

## Internal behaviour

Seven named stages run in order and are echoed into the report so a reader can see the pipeline is
complete rather than infer it: `config`, `precondition`, `fetch`, `classify`, `dedup`, `draft`,
`report`. Findings travel from `jq` to the shell separated by `\x1f` (the ASCII unit separator), not
by tab: `read` with `IFS=<tab>` collapses runs of tab because tab is IFS whitespace, so an empty
`crash_class` silently shifted every later field — a real defect this script hit while it was built,
now impossible by construction. The Tier 2 cluster hash is `sha256` (first 8 hex) of the crash class
plus the first three NON-GENERIC frames, with platform plumbing filtered out, so two crashes through
the same dispatcher hash alike. The script DRAFTS entries; it never edits `Issues.md`, so a review
cannot corrupt the tracker.

## Related scripts

- `scripts/gates/cm_firebase_review_cadence.sh` — the gate that runs this script in `--mode check`
  and asserts existence, completeness and freshness.
- `scripts/gates/cm_firebase_review_cadence_mutation_test.sh` — the paired §1.1 mutations.
- `docs/scripts/cm_firebase_review_cadence.md` — the gate contract.

## Last verified

2026-12-05 — `bash -n` clean, `shellcheck -S warning` clean, `--mode selftest` 34/34 assertions pass,
`--mode check` exercised in all four outcomes (fresh, stale, unbound, corrupt) by the paired gate
mutation test. **No live Firebase run has ever been performed from this repository** — it has no
project and no credential, and this guide makes no claim that it does.
