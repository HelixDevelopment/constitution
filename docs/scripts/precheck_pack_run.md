# precheck_pack_run.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:21:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`precheck_pack_run.py` is the real implementation behind `review/precheck_pack.sh`: it runs the ten pre-checks
on a batch against a clean checkout and writes a `PreCheckReport`.

It is the shell script's **own internal library** (the house `gates/io_trace.sh` → `gates/lib/io_trace_parse.py`
split) — invoked only by that thin dispatcher, never by a contract-facing caller directly.

Contract: `review-batch-and-precheck.md` RB-002; data-model.md §10.3. Plan.md T-C11; tasks.md T078; FR-023,
SC-009, SC-002.

## Prerequisites

- `python3`, `--batch` (a `batch.json`), `--clean-checkout` (a directory), `--out`, optionally `--config`,
  `--baseline-repo` and `--baseline-ref`.

## Usage examples

```bash
python3 scripts/fastcycle/review/lib/precheck_pack_run.py \
  --batch batch.json --clean-checkout /tmp/clean --out precheck.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `all_pass` — every check passed. |
| `1` | Any check FAILed; the report is written. |
| `2` | Usage error / malformed `--batch`. |
| `4` | Self-test failed — `--determinism-check` only: two consecutive runs on the same inputs produced different `body_hash`, **or an inner run itself did not exit `0`/`1` cleanly**, so there is no honest verdict. |

The `4` row is the interesting one: a determinism check that treats an inner run's unexpected exit as "pass"
would certify anything. Here an unclean inner exit makes the verdict unavailable rather than optimistic.

## Internal behaviour

- **Ten checks, fixed order, C-003-deterministic**: `parse`, `shellcheck`, `affected-gates`,
  `touched-gate-mutations`, `secret-scan`, `doc-sync`, `closure-evidence-class`, `sibling-search`, and the two
  remaining members of data-model §10.3's enum. Fixed order matters because the report is compared byte-for-byte
  across runs.
- **`--baseline-repo [PREFIX=]PATH` / `--baseline-ref`** let a check compare against a repository other than the
  clean checkout — the `PREFIX=` form is how one baseline repo is bound to one gate prefix when several are
  supplied.
- **A failing check does not stop the run.** All ten run, so a report shows every problem at once instead of the
  first. That is a deliberate trade against fail-fast: this is the pre-dispatch gate, and one round trip beats
  five.

## Edge cases

- **A clean checkout that is dirty** — the checks read it as given; `--clean-checkout` is a promise from the
  caller, not something the tool verifies beyond what its checks observe.
- **`--determinism-check` on a batch with no changes** runs twice over an empty diff and passes trivially.
- **A check whose tool is absent** must not silently pass; it fails or is reported, never skipped silently.
- **A `change_id` the builder computed with a different diff argv** shows up as a mismatch, which is why both
  sides import `precheck_common.py`.

## Related scripts

- `precheck_common.py` — the shared diff-argv and git-env primitives.
- `precheck_pack_build_run.py` — the builder/verifier on the other side of the same contract.
- `scripts/fastcycle/review/precheck_pack.sh` — the dispatcher that invokes this.
- `scripts/fastcycle/review/slicer.py` — produces the batch this consumes.
