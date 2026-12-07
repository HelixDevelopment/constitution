# hawkscan_run_scan.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/hawkscan/hawkscan_run_scan.sh` (a CLI in `scripts/hawkscan/`).

## Overview

Runs a real HawkScan (StackHawk) DAST scan through StackHawk's backend, or FAILS OPEN with a loud warning
when the operator-only account setup is incomplete. It is the only scan runner in this family that exits
0 when it did NOT scan: a missing `HAWK_API_KEY`, a missing `stackhawk.yml`, the untouched placeholder
`applicationId`, or no container runtime all print a warning block and `exit 0`.

## Prerequisites

- `podman` or `docker`.
- `HAWK_API_KEY` (never committed; runtime only).
- A real `stackhawk.yml` (default `<project-root>/stackhawk.yml`; `HAWKSCAN_CONFIG` overrides).
- Network access to StackHawk's backend for a real run.

## Usage examples

```sh
bash hawkscan_run_scan.sh                        # project root = $PWD
bash hawkscan_run_scan.sh /path/to/project
HAWKSCAN_TARGET_OVERRIDE=https://app.test bash hawkscan_run_scan.sh . -- -D app.environment=qa
```

| Argument | Meaning |
| --- | --- |
| first non-`--` word | project root (must be a directory, else exit 2); extra bare words ignored |
| `--` | appended raw to the `hawkscan` container args |
| `HAWKSCAN_TARGET_OVERRIDE` (env) | adds `-e app.host=<value>` before the container's own args |

Measured on a host without `HAWK_API_KEY`:

```text
⚠️  HawkScan SKIPPED — HAWK_API_KEY is not set in the environment.

    This does NOT block your work. HawkScan is a third-party DAST scanner
    (StackHawk) requiring an account and API key this host does not have
    configured. See scripts/hawkscan/README.md for setup steps. Per
    §11.4.184(I), a missing third-party credential is an operator setup
    gap, never a build/gate failure.

```

exit 0. No `qa-results/hawkscan/` directory is created on this path.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/hawkscan.log` | the container's console output (StackHawk keeps the structured findings in its dashboard) |
| `<evid>/HAWKSCAN_SCAN_REPORT.md` | project root, config path, image, exit code — and a note that findings live in the dashboard |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | SKIPPED (credential/config/runtime missing) **or** a scan that found nothing above the policy threshold |
| 1 | scan ran; findings above the policy threshold (HawkScan's own convention) |
| 2 | scan itself errored (`hawkscan` exit > 1), or the project root is not a directory |

## Edge cases — what a reader gets wrong

- **Exit 0 does not mean "scanned and clean".** It means EITHER clean OR skipped. Any gate built on this
  script's exit code must distinguish the two by looking for the warning block or by pre-checking
  `hs_ready` — otherwise "no credential configured" silently reads as a passing DAST run. This is the
  single most important thing to get right about this script.
- **The evidence directory is only created on the scanning path**, so its absence is a usable signal that
  the run was skipped.
- **`HAWKSCAN_TARGET_OVERRIDE` is appended as `-e app.host=…` BEFORE the caller's `--` args**, so a caller
  passing its own `app.host` wins.
- **`--` args go to the container entrypoint unchanged**; `-e KEY=VAL` needs to be expressed as the
  container's own hawk arguments (`-D`/`-e`), not as podman flags — the podman `-e` flags are already fixed
  by the script.
- **A scan costs StackHawk account quota**, so this is not a cheap probe to sprinkle into loops.
- **The api key is passed as `-e HAWK_API_KEY=…`**, i.e. it appears in the container's argv inside the
  host's process list. It is not echoed by the script, but it is visible to `ps` during the run.
- **Findings are NOT mirrored locally** beyond the console log; a report that cites "local evidence" must
  say the authoritative findings are server-side.

## Side effects

On a real run: creates the evidence dir, submits a scan to StackHawk, authenticates with the key. Read-only
on the project tree.

## Internal behaviour

Parse `[root] [-- extra...]` → validate root → `CFG=hs_config_path` → four fail-open guards in order
(key, config file, placeholder, runtime) → resolve runtime/image/evidence → optional
`-e app.host=<override>` → `podman|docker run --rm --network host -e HAWK_API_KEY=… -v <cfg>:/hawk/stackhawk.yml:ro <image> [target] [extra...]` →
map `>1` to exit 2 → write the report → exit with the container's 0/1.

## Related scripts

| File | Relation |
| --- | --- |
| [hawkscan_lib](hawkscan_lib.md) | Provides `hs_ready`, `hs_runtime`, `hs_config_path`, `hs_evidence_dir` |
| [hawkscan_install_check](hawkscan_install_check.md) | Reports the same readiness state without scanning |
| [zap_run_scan](zap_run_scan.md) | The fail-CLOSED DAST alternative that needs no account |
| [history_secret_scan](history_secret_scan.md) | The security script with its own PROVISIONAL status banner |

## Last verified

2026-12-04 (source read in full; executed the missing-key path — the warning block above is the real
output, exit 0, no evidence directory created). No live scan was run.
