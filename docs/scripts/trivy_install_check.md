# trivy_install_check.md — guide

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
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/trivy/trivy_install_check.sh` (a CLI in `scripts/trivy/`).

## Overview

Proves the Trivy CLI is installed and runnable BEFORE any scan is attempted, and records the observed
version as evidence. It is the install/artifact layer of the four-layer verification discipline: a scan
that failed because the binary was absent tells you nothing about the code, so this check runs first and
fails on its own terms.

It also clears the caller's repository-locating git environment variables (`GIT_DIR`, `GIT_WORK_TREE`, …)
before doing anything, so being invoked from inside a git hook cannot make a later `git` call in this or a
child process resolve the wrong repository.

## Prerequisites

- `bash`.
- `trivy` on `PATH` (any of: package manager, the aquasecurity install script, a release binary).

## Usage examples

No arguments, no flags:

```sh
bash scripts/trivy/trivy_install_check.sh
```

Measured on a host without Trivy:

```text
=== Trivy integration — install check ===
FAIL  trivy NOT on PATH.
      Install: package manager (e.g. 'brew install trivy', or the
      apt/yum repo per https://aquasecurity.github.io/trivy) or the
      install.sh from https://github.com/aquasecurity/trivy/releases.
      No account required to run it; the vulnerability DB is fetched
      on first use and cached (refreshable offline thereafter).
=== install check exit 1 ===
```

On a host with Trivy the middle block is `PASS  trivy: <path> — <first line of trivy --version>` and the
exit is 0.

## Outputs

Two `=== … ===` banner lines around one PASS/FAIL line, all on stdout. Nothing is written to disk.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | `trivy` is on `PATH` and `trivy --version` produced a first line |
| 1 | `trivy` is absent, or present but `--version` produced no output (a broken install) |

## Edge cases — what a reader gets wrong

- **Exit 0 does NOT prove a scan will work**: it proves the binary answers `--version`. The vulnerability
  database is fetched on first scan and can fail later (offline host, registry outage), which this check
  cannot see.
- **A wrapper script on `PATH` that prints nothing for `--version` is reported as FAIL**, not as a pass —
  that is intentional, because a silent binary would make every later count meaningless.
- **There are no flags at all.** `--help` is not implemented; unknown arguments are ignored (the script
  never reads `$@`), so `bash trivy_install_check.sh --json` behaves exactly like the bare call.

## Internal behaviour

Scrub git env vars → source `trivy_lib.sh` → `tv_have_trivy` (which is `command -v trivy`) → on success take
`trivy --version | head -1` and require it non-empty → print the banner → exit.

## Related scripts

| File | Relation |
| --- | --- |
| [trivy_run_scan](trivy_run_scan.md) | The scan the check guards; it exits 2 with "run trivy_install_check.sh" |
| [trivy_lib](trivy_lib.md) | Provides `tv_have_trivy` and the `tv_log`/`tv_err` writers |
| [gitleaks_install_check](gitleaks_install_check.md) / [sonarqube_install_check](sonarqube_install_check.md) / [zap_install_check](zap_install_check.md) / [hawkscan_install_check](hawkscan_install_check.md) | Siblings, same banner shape, different prerequisites |

## Last verified

2026-12-04 (source read in full; executed on a host without Trivy — the FAIL path above is the real output).
