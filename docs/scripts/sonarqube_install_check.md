# sonarqube_install_check.md — guide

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
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/sonarqube_install_check.sh` (a CLI in `scripts/sonarqube/`).

## Overview

Proves the SonarScanner CLI is installed and runnable before any analysis is attempted, and additionally
reports the supporting toolchain (podman, a compose runtime, curl) and the host Elasticsearch readiness. It is
the install/artifact layer for the connector: a scan that failed because the scanner was absent says nothing
about the code.

## Prerequisites

- `bash`.
- `sonar-scanner` on `PATH` (the expected home is `~/Factory/software/sonar-scanner/bin`, on `PATH` through a
  `Factory/software/*/bin` glob).
- `podman` + `podman-compose` (or `podman compose`), `curl`, and a readable `/proc/sys/vm/max_map_count`.

## Usage examples

No arguments, no flags:

```sh
bash scripts/sonarqube/sonarqube_install_check.sh
```

Measured on a host with podman but no scanner:

```text
=== SonarQube integration — install check ===
FAIL  sonar-scanner NOT on PATH.
      Install into ~/Factory/software/sonar-scanner/ (bin on PATH via the
      /home/<user>/Factory/software/*/bin glob) — see this dir's README.md.
PASS  podman: podman version 5.7.0
PASS  compose runtime: podman-compose
PASS  curl: present
PASS  host vm.max_map_count=1048576 (ES-ready)
=== install check exit 1 ===
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | scanner present and answering, podman + compose + curl present, host ready |
| 1 | the scanner is missing, or present but `--version` printed no `SonarScanner CLI x.y` banner (broken JRE) |
| 2 | a supporting tool is missing (podman, a compose runtime, or curl). NOTE: a later assignment can overwrite an earlier `1` — the scanner FAIL sets 1, then a missing podman sets 2, so 2 wins |

## Edge cases — what a reader gets wrong

- **The exit code is the LAST failure class, not the first.** The `rc` variable is assigned, not accumulated:
  a missing scanner (1) followed by a missing curl (2) exits 2, hiding the scanner problem. Read the printed
  lines, not only the code.
- **The host `vm.max_map_count` result is a `WARN`, never a failure** — it does not change `rc`, so a host that
  cannot start SonarQube still exits 0 when the tools are present. `sonarqube_container.sh up` is where that
  becomes blocking.
- **The scanner probe looks for a version banner**, so a scanner that runs but prints to stderr only, or prints
  a different banner shape, is reported as broken.
- **It never touches the network** and never contacts a server; "PASS" here says nothing about a running
  SonarQube.
- **No flags** — arguments are ignored.

## Internal behaviour

Source `sonarqube_lib.sh` → four numbered probes in order (scanner, podman + compose, curl, host ES readiness)
→ print the final banner with `rc`.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_lib](sonarqube_lib.md) | `sq_have_scanner`, `sq_compose_cmd`, `sq_check_max_map_count` |
| [sonarqube_container](sonarqube_container.md) | The command that actually gates on the host preflight |
| [sonarqube_run_scan](sonarqube_run_scan.md) | The analysis; exit 2 points here |
| [registry_login](registry_login.md) | Needed only for private-registry pulls |

## Last verified

2026-12-04 (source read in full; executed — the output above is the real one from this host).
