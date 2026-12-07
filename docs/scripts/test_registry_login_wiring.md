# test_registry_login_wiring.md — guide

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
- [What it asserts](#what-it-asserts)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/tests/test_registry_login_wiring.sh` (a test, not a tool).

## Overview

UNIT-CLASS test of the CALL SITE rather than the login script: it proves that `sonarqube_container.sh up` runs
the registry login BEFORE the compose pull (the only image pull in `scripts/sonarqube/`), and that a refused or
rejected login stops the command instead of letting an unauthenticated pull proceed. A fake `podman` records
every subcommand in order, so the assertion is on the SEQUENCE, not on any real registry.

`REGISTRY_WIRING_SQ_DIR=<dir>` points the suite at a mutated copy of the connector, which is how the paired
mutation test exercises the `W*` mutants.

## Prerequisites

- `bash`, `python3`, `base64`, `curl` (stubbed away), `seq`, `sleep`; all reached through a private `PATH` of
  symlinks, so the host `PATH` does not leak in.
- Host `vm.max_map_count` >= 262144. When it is lower, the suite prints
  `SKIP host vm.max_map_count too low for the real 'up' preflight (reason: topology_unsupported)` and exits 0 —
  a SKIP, not a PASS, and the reason is a closed-vocabulary code.
- No network, no registry, no credentials.

## Usage examples

```sh
bash scripts/sonarqube/tests/test_registry_login_wiring.sh
REGISTRY_WIRING_SQ_DIR=/tmp/mutated-sq bash scripts/sonarqube/tests/test_registry_login_wiring.sh
```

Exit `0` all pass (or the topology SKIP), `1` any failure, `2` `mktemp -d` failure.

## What it asserts

| Assertion | Why it matters |
| --- | --- |
| `podman login` appears in the log for `up` | the login is wired at all |
| the login line NUMBER is lower than the compose line | the ordering that makes the login useful |
| an env file with mode 644 → `up` exits 2, no compose call follows, and the message says authentication failed | a bad credential file fails CLOSED, before the pull |
| a rejected login (`FAKE_RC=1`) → `up` exits 2 (not 0, not a SKIP), no compose call follows | a rejected login is never treated as "continue anonymously" |
| the rest of the file (below the first four cases) | the remaining branch coverage of the same wiring |

## Edge cases — what a reader gets wrong

- **This suite is about ORDER, not authentication.** A green run does not prove any credential works; it proves
  the script sequence and the fail-closed mapping.
- **The topology SKIP exits 0** — so a "0" here can mean "could not run". Check for the `SKIP` line if you need to
  know the suite really executed.
- **`SONAR_WAIT_TIMEOUT=0` and `SONAR_HOST_URL=http://127.0.0.1:1` are forced by the suite** so `up` never waits
  and never reaches a real server. A mutated copy that ignores `SONAR_WAIT_TIMEOUT` will hang — that is a
  finding, and the suite's timeout is why the mutation test stays usable.
- **The fake podman answers `login` by draining stdin**, which is required: the real script pipes the password
  through stdin and a fake that does not read it can deadlock the pipe.
- **It writes into a private `HOME` under the workspace**, so the real `~/.config/containers` cannot be read or
  written by the test.

## Side effects

One `mktemp -d` workspace (fake `podman`, private `HOME`, private `XDG_*`), removed on exit. Nothing outside it.

## Internal behaviour

Build the private `PATH` → write the fake `podman` that logs `podman <subcmd>` and returns `$FAKE_RC` for
`login` → `up()` runs `sonarqube_container.sh up` under `env -i` with the fake `PATH`, a private `HOME`, and
`SONAR_WAIT_TIMEOUT=0` → each case creates/repairs the env file with a given mode, runs `up`, and asserts on the
exit code plus the order of lines in the fake log.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_container](sonarqube_container.md) | The script whose `up` ordering this proves |
| [registry_login](registry_login.md) | The login it must invoke first |
| [test_registry_login](test_registry_login.md) | The companion suite for the login script itself |
| [test_registry_login_mutation_test](test_registry_login_mutation_test.md) | Drives this suite against `W*` mutants |

## Last verified

2026-12-04 (source read, including the first four assertions and the topology SKIP; NOT executed in this pass).
