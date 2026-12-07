# sonarqube_lib.md — guide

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
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/sonarqube_lib.sh` (a SOURCED library — never executed directly).

## Overview

Shared helpers for the SonarQube integration: config resolvers, a host-readiness preflight, tool presence,
server-status probes, the evidence-directory layout, and the automatic registry login that must happen
before the compose stack pulls its images. SonarQube is modelled here as ONE singleton server per host
(rootless podman-compose) that every project and track shares, with analyses separated by `projectKey` —
that is why there is no per-project container naming and no collision rule.

The `vm.max_map_count` preflight is a host precondition, not something the library tries to fix: Elasticsearch
(embedded in SonarQube) refuses to start below 262144, and a rootless container shares the host sysctl and
cannot raise it without privilege. So the check ASSERTS the value and prints the one-time remediation.

## Prerequisites

- `bash`, `curl` (all server probes are `curl`), `podman` + `podman-compose` (or `podman compose`) for the
  container half, rootless.
- `SONAR_TOKEN` for analysis and API reads; `SONAR_HOST_URL` / `SONAR_HOST_PORT`; optional `SONAR_DB_USER` /
  `SONAR_DB_PASSWORD` for the compose stack.
- Optional registry credentials (`DOCKER_*` or an env file) so the compose pull can authenticate.

## Usage examples

```sh
. "<constitution>/scripts/sonarqube/sonarqube_lib.sh"

sq_check_max_map_count || exit 1              # host gate; prints the sysctl remediation
sq_is_up && echo "server up"                  # curl /api/system/status, greps "status":"UP"
sq_wait_up 180 || sq_err "server never came up"
EVID="$(sq_evidence_dir "$ROOT")"; mkdir -p "$EVID"
```

| Function | Contract |
| --- | --- |
| `sq_host_port` / `sq_host_url` | `$SONAR_HOST_PORT` (9000) and `$SONAR_HOST_URL` (default `http://localhost:<port>`). |
| `sq_project_root [dir]` | Absolute path of `dir` or `$PWD` (§11.4.177). |
| `sq_log` / `sq_err` | `[sonarqube]` / `[sonarqube][ERROR]` on stderr; never prints `SONAR_TOKEN`. |
| `sq_check_max_map_count` | 0 when `/proc/sys/vm/max_map_count` >= 262144; on failure prints the exact `sudo sysctl -w` remedy and returns 1. |
| `sq_have_scanner` / `sq_have_podman` | Presence of `sonar-scanner` / `podman`. |
| `sq_compose_cmd` | Echoes `podman-compose` or `podman compose`; returns non-zero when neither works. |
| `sq_status_json` | Raw `/api/system/status` JSON via `curl -fsS --max-time 8`; empty when unreachable. |
| `sq_is_up` | 0 when that JSON contains `"status":"UP"`. |
| `sq_wait_up [timeout=180]` | Polls every 5 s; 0 UP, 1 timeout. Treats `STARTING` and the two `DB_MIGRATION_*` values as "keep waiting". |
| `sq_evidence_dir [root]` | Echoes `<root>/qa-results/sonarqube/<UTC stamp>`; does NOT create it. |
| `sq_registry_login_auto` | Runs `registry_login.sh login` before the compose pull: 0 ok or honest SKIP, non-zero on config error / rejected login (caller fails closed). `SONAR_REGISTRY_LOGIN=off` disables. |

## Edge cases — what a reader gets wrong

- **`sq_registry_login_auto` SKIPs (returns 0) when nothing is configured.** That is a documented decision,
  not a swallowed error: no credentials means "no private registry", and the pull proceeds anonymously. A
  configured-but-broken credential returns non-zero, and the caller must fail closed — `sonarqube_container.sh`
  does.
- **`sq_wait_up` prints through `sq_log` (stderr); its exit status is the only signal.** A caller that greps
  stdout for "UP" sees nothing.
- **`sq_is_up` matches only `"UP"`**, so a server in `DB_MIGRATION_RUNNING` reads as not up — correct, but it
  means "not up" during a long first boot is normal.
- **`sq_check_max_map_count` never writes the sysctl** (§11.4.161: no privilege escalation). Reading 0 when
  `/proc` is unreadable is treated as too low, i.e. it fails closed.
- **The library defines no start/stop**; container control lives in `sonarqube_container.sh`.
- **`sq_evidence_dir` does not create the directory** and stamps the current second.

## Internal behaviour

Constants (`SQ_COMPOSE_FILE`, project name `helix_sonarqube`, the 262144 floor) plus pure resolver functions;
`sq_registry_login_auto` is a wrapper that switches xtrace off around the login body and restores it, and
which exports any `DOCKER_*` names that a *sourced* (non-exporting) `.env` set, so the child process can see
them.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_container](sonarqube_container.md) | up/down/status/wait/logs/restart for the singleton stack |
| [sonarqube_run_scan](sonarqube_run_scan.md) | Analysis + server-side findings pull |
| [sonarqube_install_check](sonarqube_install_check.md) | Proves scanner/podman/curl/host readiness |
| [registry_login](registry_login.md) | The registry authentication this library invokes |

## Last verified

2026-12-04 (source read in full; not executed directly — `sq_check_max_map_count` and `sq_status_json` were
exercised through `sonarqube_install_check.sh` and `sonarqube_container.sh status`, whose measured output is
in their guides).
