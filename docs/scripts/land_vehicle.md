# land_vehicle — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-21T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/land_vehicle.sh` (1359 lines).
Tests: `tests/release/test_land_vehicle.sh`; class inventories under
`docs/qa/land_vehicle_r5_2026_11_13/` and `docs/qa/land_vehicle_r6_2026_11_14/`.

## Overview

Lands a **vehicle** — a git bundle holding commits that received an independent GO but were not
pushed — onto `main` of every upstream, **fast-forward only**, in two phases so the lander can run the
heavy derived-file work between them.

This is the §11.4.288 vehicle-landing mechanism: work item commits live in a bundle, receive a
review GO, and are landed deliberately rather than pushed from a scratch tree.

## Prerequisites

- `bash`, `git`, and the sourced library [`redact_cut`](redact_cut.md) plus
  [`landing_drift_checks`](landing_drift_checks.md).
- A bundle and the recorded GO for its head.

## Usage

```sh
bash scripts/release/land_vehicle.sh <subcommand> …     # see --help for the full surface
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | landed, or already landed (idempotent) |
| non-zero | refused; nothing was pushed, or a phase-2 check failed after a phase-1 push and the state is reported |

**The first statement of the file is `set +x +v`, on purpose.** Tracing turned on by the caller
(`bash -x`, `SHELLOPTS=xtrace`, a `BASH_ENV` running `set -x`) would print every remote URL — and any
credential inside it — to stderr (round 6, finding R5-C). A lander is the last place that should leak
a token into a CI log.

## Edge cases

- **Fast-forward only.** A bundle whose head is not a descendant of the remote `main` is refused, not
  force-pushed. Reconciling is a merge onto the latest `main`, never a rewrite (§11.4.113).
- **Two phases, with derived-file work between them.** The derived-file work (badges, exports) is what
  makes the second phase's checks meaningful; collapsing the phases loses the check.
- **`landing_drift_checks` runs from both landing paths** — this script's publish step 6b and
  [`pr_landing_check`](pr_landing_check.md) — so a pull-request merge cannot skip the drift checks
  that a vehicle landing performs. That shared library is why the two paths cannot drift apart.
- Every network command's stderr goes through `rc_err_class` (a closed-vocabulary class word), so a
  failed push reports `rejected-non-fast-forward` rather than echoing a URL with userinfo.
- A re-run after a partial landing is safe: the lander reads back remote state rather than assuming
  its own previous step succeeded.

## Internal behaviour

Validate the bundle and the GO → phase 1: push the bundle's commits to `main` fast-forward on each
upstream, reading each back → run the derived-file regeneration → phase 2: run the drift checks, commit
the regenerated files, push again, read back.

## `publish --accept-check-change NAME@<full id>` and the URL rule (CON-446 / CON-516)

`publish` takes `--accept-check-change NAME@<full lowercase id of the landed head commit or its tree>` (repeatable; the environment variable `LDC_ACCEPT_CHECK_CHANGES` is ignored). A remote URL in the
remotes file that carries a user name or password (`rc_url_has_userinfo` of `redact_cut.sh`) is refused with exit 2; the URL is never shown. A BLIND judge ends `publish` with exit 2.

## Related scripts

- [`pr_landing_check`](pr_landing_check.md) — the pull-request path that shares the drift checks.
- [`landing_drift_checks`](landing_drift_checks.md) — the ONE check list both paths run.
- [`redact_cut`](redact_cut.md) — the output controls.
- [`tag_and_release`](tag_and_release.md) — what follows a landing.

## Last verified date

2026-12-05 — the header's purpose, the `set +x +v` rationale and the two-phase/two-path structure
read at this revision. Not executed.
