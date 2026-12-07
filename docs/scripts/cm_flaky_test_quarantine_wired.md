# cm_flaky_test_quarantine_wired.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:59:50Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-FLAKY-TEST-QUARANTINE-WIRED` gate for **§11.4.248(A)**. Flaky tests are the silent anti-bluff
decay vector — "every flake conditions team to ignore red until real regression is dismissed as
'probably flaky, re-run'". The anchor bounds the remedy: a flaky test moves to `tests/quarantine/`,
**opens a tracked stabilisation deadline**, and the blocking suite runs **without** the quarantined
test "so green means green"; "deadline past = §11.4.66 extension or violation".

A quarantine directory alone is decoration. The gate asserts three conditions:
1. every quarantined test states a **stabilisation deadline** and a **tracked item** — an untracked
   flake is a permanent exemption;
2. an **elapsed** deadline without an extension record naming a still-future deadline is a violation,
   named (an extension that has itself elapsed is the same violation);
3. every declared blocking-suite runner **refuses** the quarantine directory — an exclusion idiom on
   a line that names it — otherwise the quarantined test still blocks.

## Prerequisites
- `bash`, coreutils. Read-only.

## Usage examples
```bash
# judge the default tests/quarantine with no runner declared
scripts/gates/cm_flaky_test_quarantine_wired.sh

# a consumer with its own runner, keys and quarantine location
CM_BLOCKING_SUITE_RUNNERS=scripts/run_tests.sh:scripts/ci/suite.sh \
CM_QUARANTINE_DIR=spec/quarantine \
CM_QUARANTINE_DEADLINE_KEY=stabilise-by \
CM_QUARANTINE_ITEM_KEY=tracks \
  scripts/gates/cm_flaky_test_quarantine_wired.sh

# deterministic verdicts (the mutation test pins this)
CM_TODAY=2026-06-15 scripts/gates/cm_flaky_test_quarantine_wired.sh --root /tmp/fixture
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (extractor blind or invents a deadline / bad config) ·
`3` SKIP (no quarantine directory **and** no declared runner: the discipline has no subject — latent,
never a PASS) · `64` usage.

## Edge cases
- **Empty (or not-yet-created) quarantine with a declared, excluding runner** PASSes: §11.4.50's ideal
  is an empty quarantine, and the runner still proves the exclusion.
- **A quarantined test with no deadline** FAILs even when the file is otherwise well-formed.
- **An extension record** (`stabilisation-extension: YYYY-MM-DD`) legitimises an elapsed deadline only
  while the new deadline is itself in the future.
- **A runner that merely mentions `tests`** never satisfies condition 3: the exclusion idiom must be
  on a line naming the quarantine directory.

## Internal behaviour
Each regular file under the quarantine directory is read for `<deadline-key>: YYYY-MM-DD`,
`<item-key>: <KEY>-NNN` and the optional extension key. Dates compare as ISO strings against
`CM_TODAY` (default `date -u +%F`), so no local-time drift enters the verdict. Before use, the
deadline extractor is certified in **both** directions: it must see a planted deadline and must not
invent one where none exists — a blind or over-eager instrument is BLIND (exit 2), never PASS.

## Related scripts
- `cm_protected_regression_spec_gate.sh` — §11.4.248(B), the sibling discipline.
- `cm_flaky_test_quarantine_wired_mutation_test.sh` — the §1.1 paired proof (12/12 GREEN).
- `scripts/testing/recent_work_validate.sh` — §11.4.46's validation pass that consumes a clean suite.

## Last verified date
2026-12-06 — live run SKIP (no `tests/quarantine` in this tree and no declared runner: honest latent
binding, never a PASS) and the paired mutation test 12/12 GREEN, covering the SKIP, the golden-goods,
the stable-neighbour control needle, the missing-deadline / missing-item / elapsed / extension-elapsed
mutations, a live extension, and the non-excluding runner mutation.
