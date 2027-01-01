# landing_drift_checks — guide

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
- [Why "required if in base OR head"](#why-required-if-in-base-or-head)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/lib/landing_drift_checks.sh` (62 lines).
Consumers: [`land_vehicle`](land_vehicle.md) publish step 6b, and
[`pr_landing_check`](pr_landing_check.md).

## Overview

The **ONE** list and runner of the derived-file drift checks that **every** landing path onto `main`
must run (CON-144 recurrence; audit 2026-11-16 F5/F6; CON-443). Sourced, never run:

```sh
. scripts/release/lib/landing_drift_checks.sh
ldc_run <root> <base> <head> <evidence dir>
```

Both landing paths call `ldc_run`, so both run the same checks with the same rules, and a new check is
added here **once**.

## Prerequisites

- `bash`, `git`, the check scripts in the candidate tree.

## Usage

| Argument | Meaning |
| --- | --- |
| `<root>` | a clean working tree whose checked-out commit (`refs/heads/main` for the lander, a detached HEAD for the PR check) is the landing candidate; checks run there with `--root <root>` |
| `<base>` | the commit `main` had before the landing |
| `<head>` | the landing candidate commit |
| `<evidence dir>` | where `drift_checks.tsv` is written |

## Round 3 structure (CON-446 round 3)

`ldc_run` is now a **trampoline** plus a **tripwire**. The tripwire (`ldc_runner_trusted`) compares the running library, the judge, `scripts/lib/safe_rm.sh`,
`scripts/lib/protected_paths.list` and the calling script with the base commit's copies and refuses (`FAIL-runner-untrusted`) on a difference. The tripwire
is **not** the defence, because it runs inside the file it verifies. The verdict comes from the **base's** `ldc_judge.sh`, run in a child process with a
cleared environment from a tree extracted from the base; it loads only the base's list and runs the base's check scripts. A landing that introduces
the judge is judged by the running tree's judge (the log says so). Scratch cleanup loads the trusted `safe_rm.sh` in a subshell. An empty check list
is `FAIL-no-checks`. A check changed together with the data it judges (base copy fails, candidate copy passes) is `FAIL-check-changed` until a
reviewer accepts it by name (`LDC_ACCEPT_CHECK_CHANGES`, `pr_landing_check.sh --accept-check-change NAME`), then `PASS-candidate-check`. The only
complete defence is to start the landing scripts from a checkout of `main`. See [`ldc_judge`](ldc_judge.md).

## Exit codes / failure contract

A check is **REQUIRED** when its script is present in the tree of `<base>` **or** of `<head>`. The
following are all FAILs:

- a required script **missing** from `<head>` or from the working tree;
- a **non-zero** exit (including `2 = BLIND`);
- a **timeout** (`DRIFT_TIMEOUT` seconds).

After the checks, the working tree must be **clean** and the candidate ref must still point at
`<head>`. Results go to `<evidence dir>/drift_checks.tsv`.

## Why "required if in base OR head"

Taking only the head's scripts lets a change **delete a check** and pass. Taking only the base's lets a
change add a check that silently never runs. The union closes both: a check that exists on either side
must run, and its absence on the head is itself the finding.

## Edge cases

- **Blindness (`2`) is a FAIL.** A drift check that cannot determine its answer is exactly as blocking
  as one that found drift; scoring it as "not drift" is the false-null this library exists to prevent.
- **A hung check is a FAIL.** Without the timeout, one wedged script blocks the landing path forever
  and the operator learns to skip the step.
- The **clean-tree requirement after the run** catches a check that repairs the tree instead of
  reporting: a check that edits the candidate makes the landing candidate something other than what
  was reviewed.
- The **candidate ref must still point at `<head>`** afterwards — a check that commits or checks out
  would otherwise land something the reviewer never saw.
- The evidence TSV is per-run and append-free: one landing, one record.

## Internal behaviour

Resolve the check scripts from both trees → run each against `<root>` with a per-check timeout →
record `check / result / detail` → assert the tree is clean and the ref unmoved → return.

## CON-446 structural update (2026-12-21)

`DRIFT_CHECKS` rows now have a fourth field, the comma list of closure paths (`name|script|args|closure`). `ldc_run <root> <base> <head> <evidence dir> [<accept list NAME@id,...>] [<reviewed head>]`
returns 0, 1 or 2 (BLIND). It builds one private scratch tree (`t` read-only trusted tree, `w` judge scratch, `h` empty HOME, `tmp`) and starts the judge with
`env -i PATH=/usr/bin:/bin LC_ALL=C HOME TMPDIR GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_NO_REPLACE_OBJECTS=1`. `LDC_ACCEPT_CHECK_CHANGES` is unset at load with a
visible warning (ignored). `LDC_KEEP_LOGS=1` keeps the scratch (never published). `ldc_sandbox.sh` is in `LDC_TRUSTED_FILES`. The closures of `badges` and `gate-env-allowlist`
are UNCONFIRMED until the staged-mode runs of both real checks are repeated after every change to either check.

## Related scripts

- [`pr_landing_check`](pr_landing_check.md) — the pull-request caller.
- [`land_vehicle`](land_vehicle.md) — the vehicle caller.
- `scripts/badges/compute_badges.sh --check` — one of the drift checks it runs.

## Last verified date

2026-12-05 — the whole file (62 lines) header, the required-check rule and the FAIL set read at this
revision. Not executed.
