# sonarqube_container.md — guide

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
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/sonarqube_container.sh` (a CLI in `scripts/sonarqube/`).

## Overview

Controls the singleton SonarQube Community Build + PostgreSQL stack through rootless `podman-compose` on the
declarative compose file in `./compose`. It deliberately does not hand-roll `podman run`: the compose file is
the orchestration surface, so `down` keeps the named volumes and only removes containers.

The command word is the FIRST argument and has a default: running the script with no arguments is
`status`, not an error.

## Prerequisites

- `podman` + `podman-compose` (or `podman compose`), rootless; `curl` for the status probe.
- Host `vm.max_map_count` >= 262144 for `up` (the preflight refuses otherwise).
- Optional registry credentials, consumed before the compose pull.

## Usage examples

```sh
bash sonarqube_container.sh              # same as `status`
bash sonarqube_container.sh up           # preflight + compose up -d + wait for UP
bash sonarqube_container.sh wait
bash sonarqube_container.sh logs 200     # tail 200 lines
bash sonarqube_container.sh down         # containers only; named volumes preserved
bash sonarqube_container.sh restart
bash sonarqube_container.sh bogus        # unknown command -> exit 2, prints the valid list
```

| Command | What it does |
| --- | --- |
| `up` (the header text calls it the default, but the code defaults to `status`) | `sq_check_max_map_count` (exit 1 on failure), `sq_registry_login_auto` (exit 2 on failure), `podman-compose -p helix_sonarqube -f <compose> up -d`, `podman ps` filtered to sonar, then `sq_wait_up ${SONAR_WAIT_TIMEOUT:-180}` |
| `down` | `compose down` (no `-v`, so volumes survive) |
| `status` | `podman ps` filtered to sonar + the raw `/api/system/status` JSON |
| `wait` | `sq_wait_up ${SONAR_WAIT_TIMEOUT:-180}` |
| `logs [n=80]` | `podman logs --tail n helix_sonarqube`, falling back to `compose logs` |
| `restart` | `down` then `up` |

Measured on a host with podman but no stack running:

```text
=== podman ps ===
(no sonar containers running)
=== /api/system/status (http://localhost:9000) ===
(server unreachable)
```

exit 0.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the command completed |
| 1 | the host preflight failed (`vm.max_map_count` too low) or `compose up` failed, or the server never reached UP within the timeout |
| 2 | no usable compose command, podman missing, unknown command, or registry authentication failed/was refused |

## Edge cases — what a reader gets wrong

- **`status` exits 0 even when nothing is running and the server is unreachable.** It is an observation
  command; a "server down" state is printed, not signalled through the exit code. Anything that must fail on
  a down server has to use `wait` (or parse the status output) instead.
- **The header comment says the default mode is `up`; the code's default is `status`** (`case "${1:-status}"`).
  The code is authoritative.
- **`up` waits and can therefore take minutes** on a cold first start (DB migration); `SONAR_WAIT_TIMEOUT`
  bounds it, and the default is 180 s.
- **`down` preserves the named volumes** on purpose. A "clean slate" needs an explicit `podman volume rm`,
  which this script does not do — deleting the database is a destructive act outside its remit.
- **`logs` falls back to `compose logs`** if `podman logs` on the fixed container name fails; the fallback
  prints from the compose service, which may be a different stream after a restart.
- **The compose project name is fixed** (`helix_sonarqube`), so two checkouts share one stack by design.
- **Registry login failure is fail-closed (exit 2)** while a plain "nothing configured" is a SKIP that
  continues — the difference matters when the pull starts 401-ing.

## Side effects

Creates/removes rootless containers and, on first `up`, pulls the SonarQube and PostgreSQL images and
creates named volumes. `down` stops containers and preserves volumes.

## Internal behaviour

Source `sonarqube_lib.sh` → `_compose()` resolves the compose command once (exit 2 when absent) and forwards
`-p helix_sonarqube -f <compose>` → `main` dispatches on `$1` with `status` as the default → each command is a
thin wrapper over the library helpers.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_lib](sonarqube_lib.md) | All the helpers: preflight, wait, compose resolver, registry login |
| [registry_login](registry_login.md) | Runs before the compose pull in `up` |
| [sonarqube_run_scan](sonarqube_run_scan.md) | Needs this stack UP before analysing |
| [test_registry_login_wiring](test_registry_login_wiring.md) | Proves the login-before-pull ordering against a fake podman |

## Last verified

2026-12-04 (source read in full; `status` executed — the output above is real. `up`/`down`/`restart` were NOT
run: they would create or destroy a container stack on this host).
