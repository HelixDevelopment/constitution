# trivy_run_scan.md — guide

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

Source: `scripts/trivy/trivy_run_scan.sh` (a CLI in `scripts/trivy/`, sourced library `trivy_lib.sh`).

## Overview

Runs a real `trivy <type>` scan against the invocation project and captures the REAL findings as
sink-side evidence: `findings.json` (Trivy's own JSON) plus a Markdown report, both under
`<root>/qa-results/trivy/<UTC stamp>/`. The verdict comes from the number of vulnerabilities Trivy
actually reported, never from the command's exit status alone — Trivy exits 0 even when it finds
severities at or above the filter unless the caller passes `--exit-code`, so deriving the verdict from
the exit code would report a vulnerable tree as clean.

## Prerequisites

- `trivy` on `PATH`. If it is missing the script exits **2** before creating any evidence directory.
- `jq` for exact counting; without `jq` it falls back to `grep -c '"VulnerabilityID"'`, which counts
  occurrences rather than JSON array length (same number in practice, different failure mode if the JSON
  is truncated).
- `TRIVY_SEVERITY` (default `CRITICAL,HIGH`), `TRIVY_SCAN_TYPE` (default `fs`; `image` and `repo` need
  their target appended through the extra-args channel).

## Usage examples

```sh
bash trivy_run_scan.sh                          # scan $PWD
bash trivy_run_scan.sh /path/to/project         # scan that project
bash trivy_run_scan.sh . -- --skip-dirs node_modules
TRIVY_SCAN_TYPE=image bash trivy_run_scan.sh . -- docker.io/library/alpine:3.20
```

| Argument | Meaning |
| --- | --- |
| first non-`--` word | project root (must exist; else exit 2). Any further bare words are ignored — only the FIRST is taken. |
| `--` | everything after it is passed verbatim to `trivy` (after the script's own `--severity`, `--format`, `--output`) |
| *(none)* | scans `$PWD` |

Measured on a host without Trivy: no arguments → `[trivy][ERROR] trivy not on PATH — run trivy_install_check.sh`, exit 2, and no `qa-results/` directory is created.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/findings.json` | Trivy's JSON report, the evidence for the count |
| `<evid>/trivy.log` | combined stdout+stderr of the `trivy` run |
| `<evid>/TRIVY_SCAN_REPORT.md` | one table: project root, scan type, severity filter, `trivy --version` first line, real vulnerability count |

The last stdout block is `PASS:`/`FAIL:` with the count and an `[evidence: <dir>]` line.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Scan ran and Trivy reported ZERO vulnerabilities at/above the severity filter |
| 1 | Scan ran and found at least one — `findings.json` holds them |
| 2 | `trivy` missing, project root missing, or `trivy` exited > 1 (scan error; the last 20 log lines are echoed) |

## Edge cases — what a reader gets wrong

- **Exit 1 is a FINDING, not a tool failure.** A caller that treats non-zero as "could not run" will
  mislabel a real vulnerability report as an infrastructure error.
- **`--` args are appended before the root but AFTER the script's own flags**, so a caller-supplied
  `--severity` overrides `TRIVY_SEVERITY`, and a caller-supplied `--output` makes Trivy write somewhere
  else while the script keeps writing its report around an empty/absent `findings.json` (the count then
  reads 0). Do not pass `--output` or `--format`.
- **Extra positional arguments after the first are silently ignored** — only the first bare word becomes
  the root, so a typo like `script proj1 proj2` scans `proj1` only.
- **A count of 0 can mean "nothing found" or "Trivy wrote no JSON"**; the script only distinguishes this
  through the exit code (`>1` becomes 2). Check that `findings.json` is non-empty and that `trivy.log`
  does not report a truncated database before quoting a zero.
- **The scan type is interpolated straight into the `trivy` subcommand**; `TRIVY_SCAN_TYPE=fs;rm` style
  values are not sanitised (the value is passed as one argument, so it cannot split into a second command,
  but an unknown type just makes Trivy fail, which becomes exit 2).
- **The vulnerability DB is fetched/refreshed by Trivy on first use** — that is a network call this script
  does not gate and does not record in the evidence.

## Side effects

Creates `<root>/qa-results/trivy/<stamp>/`; may populate Trivy's own cache (`~/.cache/trivy` by default).
Read-only against the scanned tree.

## Internal behaviour

Parse `[root] [-- extra...]` → resolve and validate the root → require `trivy` → build the evidence dir →
`trivy <type> --severity <sev> --format json --output findings.json [extra...] <root>` → treat exit > 1 as
an error → count findings (`jq '[.Results[]?.Vulnerabilities[]?] | length'`, else a `grep -c`) → write the
report → exit 0 or 1 from the count.

## Related scripts

| File | Relation |
| --- | --- |
| [trivy_lib](trivy_lib.md) | The sourced helpers (`tv_have_trivy`, `tv_evidence_dir`, `tv_severity`) |
| [trivy_install_check](trivy_install_check.md) | Run this first when the scan exits 2 |
| [gitleaks_run_scan](gitleaks_run_scan.md) / [zap_run_scan](zap_run_scan.md) / [sonarqube_run_scan](sonarqube_run_scan.md) | Sibling scan runners with the same PASS/FAIL-from-evidence contract |

## Last verified

2026-12-04 (source read in full; the no-Trivy path run — exit 2 before any evidence directory is created).
