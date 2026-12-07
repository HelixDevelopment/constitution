# gitleaks_install_check.md — guide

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

Source: `scripts/gitleaks/gitleaks_install_check.sh` (a CLI in `scripts/gitleaks/`).

## Overview

Proves the gitleaks CLI is installed and answers before any scan is attempted, and records the observed
version as evidence. It clears the caller's repository-locating git variables first so it behaves the same
inside a git hook as on a plain shell.

## Prerequisites

- `bash`, `gitleaks` on `PATH`.

## Usage examples

No arguments, no flags:

```sh
bash scripts/gitleaks/gitleaks_install_check.sh
```

Measured on a host without gitleaks:

```text
=== gitleaks integration — install check ===
FAIL  gitleaks NOT on PATH.
      Install: package manager (e.g. 'brew install gitleaks', 'apt install gitleaks'
      where packaged) or download a release binary from
      https://github.com/gitleaks/gitleaks/releases and place it on PATH.
      No account, no server, no network callout required to run it.
=== install check exit 1 ===
```

## Outputs

Three banner/PASS-FAIL lines on stdout, nothing on disk.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | `gitleaks` on `PATH` and `gitleaks version` printed a first line |
| 1 | `gitleaks` absent, or present with an empty `version` output |

## Edge cases — what a reader gets wrong

- **It calls `gitleaks version`, not `--version`.** Older/newer builds that only answer one of the two make
  this check FAIL even though a scan would work; that is the failure mode to suspect if the binary is
  clearly installed.
- **Presence proves nothing about the scan.** An old gitleaks without `--log-opts` support would pass here
  and fail at scan time; the runner is where that shows up.
- **No flags** — arguments are ignored.
- **Exit 0 is not evidence a scan can see attribute-hidden diffs**; only the runner's control needles prove
  that.

## Internal behaviour

Clear the git env vars → source `gitleaks_lib.sh` → `gl_have_gitleaks` → `gitleaks version | head -1`,
required non-empty → print banner and the final exit line.

## Related scripts

| File | Relation |
| --- | --- |
| [gitleaks_run_scan](gitleaks_run_scan.md) | The scan; it exits 2 with "run gitleaks_install_check.sh" |
| [gitleaks_lib](gitleaks_lib.md) | `gl_have_gitleaks` |
| [trivy_install_check](trivy_install_check.md) / [sonarqube_install_check](sonarqube_install_check.md) / [zap_install_check](zap_install_check.md) / [hawkscan_install_check](hawkscan_install_check.md) | Sibling install verifiers |

## Last verified

2026-12-04 (source read in full; executed on a host without gitleaks — the output above is real).
