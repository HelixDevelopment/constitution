# sonarqube_run_scan.md — guide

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

Source: `scripts/sonarqube/sonarqube_run_scan.sh` (a CLI in `scripts/sonarqube/`).

## Overview

Analyses the invocation project with `sonar-scanner`, waits for the server-side Compute-Engine task to
finish, then pulls the ACTUAL findings (issues, measures, quality gate) back from the SonarQube Web API into
a captured-evidence directory. This is the anti-bluff spine of the connector: a PASS cites the real
server-side issue count, never "the scanner exited 0".

It also sources `<root>/.env` (only when `SONAR_TOKEN` is not already set) so a project-local, gitignored
token works without exporting it first — and it never echoes the token.

## Prerequisites

- `sonar-scanner` on `PATH` (missing → exit 2, checked before the token).
- A SonarQube server that answers `/api/system/status` with `"UP"` — run `sonarqube_container.sh up` first.
- `SONAR_TOKEN` in the environment or in `<root>/.env`.
- `curl`; `jq` optional (grep fallbacks are used without it).

## Usage examples

```sh
bash sonarqube_run_scan.sh
bash sonarqube_run_scan.sh /path/to/project
bash sonarqube_run_scan.sh /path/to/project -- -Dsonar.sources=src -Dsonar.exclusions=**/vendor/**
SONAR_PROJECT_KEY=my-key bash sonarqube_run_scan.sh .
```

| Argument / env | Meaning |
| --- | --- |
| first non-`--` word | project root (must be a directory, else exit 2) |
| `--` | extra `-D…` args appended after the script's own (so a caller can override `sonar.sources`, `sonar.exclusions`, …) |
| `SONAR_PROJECT_KEY` | default: the basename of the root, with every character outside `A-Za-z0-9_.:-` replaced by `-` and leading/trailing dashes stripped; empty becomes `helix-project` |
| `SONAR_PROJECT_NAME` | default: the project key |
| `SONAR_SCAN_EVIDENCE_DIR` | overrides the evidence directory |
| `SONAR_HOST_URL` | default `http://localhost:9000` |

Measured on a host without the scanner:

```text
[sonarqube][ERROR] sonar-scanner not on PATH — run sonarqube_install_check.sh
```

exit 2, no evidence directory created.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/scanner.log` | the scanner's combined output |
| `<evid>/report-task.txt` | copied from `<root>/.scannerwork/` — carries `ceTaskId` (optional; a copy failure is ignored) |
| `<evid>/ce_task.json` | the Compute-Engine task JSON (last polled state, or the FAILED/CANCELED payload) |
| `<evid>/issues.json`, `measures.json`, `quality_gate.json` | the server-side findings — the actual evidence |
| `<evid>/SONARQUBE_SCAN_REPORT.md` | key, host, scanner version, real issue count, quality-gate status, dashboard URL |

On success it also prints an `ab_pass_with_evidence`-style block: the count, `[evidence: <dir>]` and the
dashboard URL.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | scanner ran, the CE task reached SUCCESS (or there was no `ceTaskId`) and the findings were captured |
| 1 | the scanner exited non-zero, or the CE task FAILED/CANCELED |
| 2 | `sonar-scanner` missing, `SONAR_TOKEN` unset, project root missing, or the server is not UP |

## Edge cases — what a reader gets wrong

- **Exit 0 does not mean "no issues".** It means the analysis ran and the findings were pulled; the count and
  the quality-gate status are in the report and are what you must read. There is no threshold in this script.
- **The quality gate is reported, never enforced.** A FAILED gate still exits 0 — enforcement is the caller's
  job.
- **`jq` absence changes the counting path** (grep on `"total"`), which is why the fallback exists; the number
  is the same in practice but the parsing is weaker.
- **A missing `report-task.txt` is not an error**: the script logs "no ceTaskId", sleeps 6 s to let the server
  settle, and then fetches findings that may still be from the PREVIOUS analysis. If the count looks stale,
  that is why.
- **The CE wait loops at most 60 times with 3 s sleeps (~3 minutes)**; a task slower than that is silently
  abandoned mid-wait — the script then writes whatever the last poll returned and still fetches findings and
  exits 0.
- **`.scannerwork/` is created inside the project** (a side-effect in the scanned tree).
- **A `.env` in the project root is sourced** (in a `set +u` window) when `SONAR_TOKEN` is unset — a `.env`
  that assigns other variables will influence this process.
- **`-Dsonar.sources=.` and `-Dsonar.scm.disabled=true` are always passed**; caller `-D` args come after them,
  so they win when repeated.
- **The server-side findings are written even when the API call failed**: `curl` errors are `|| true`, so an
  empty `issues.json` can mean "request failed" and the count then reads 0. Check that the file has content.

## Side effects

Creates `.scannerwork/` in the project, creates the evidence directory, and submits an analysis to the server
(creating the SonarQube project on first scan). `docs_chain sync` is invoked when that command exists
(best-effort, failure ignored).

## Internal behaviour

Parse `[root] [-- extra…]` → resolve/validate root → source `<root>/.env` when the token is unset → require
`sonar-scanner` and `SONAR_TOKEN` → require `sq_is_up` → derive the project key → run `sonar-scanner` with the
fixed `-D` set plus extras → copy `report-task.txt` → poll `/api/ce/task` until SUCCESS/FAILED → fetch
`/api/issues/search`, `/api/measures/component`, `/api/qualitygates/project_status` → count with `jq` or grep
→ write the report → optional `docs_chain sync` → print the PASS block → exit 0.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_container](sonarqube_container.md) | Brings the server up; this script needs it UP |
| [sonarqube_lib](sonarqube_lib.md) | `sq_is_up`, `sq_evidence_dir`, `sq_have_scanner`, `sq_host_url` |
| [sonarqube_install_check](sonarqube_install_check.md) | Proves the scanner and the host preconditions |
| [registry_login](registry_login.md) | Authenticates the image pull the container command performs |

## Last verified

2026-12-04 (source read in full; the missing-scanner path was executed — the output above is real). No
analysis was run: there is no server on this host.
