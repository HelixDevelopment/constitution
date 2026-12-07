# test_registry_login.md — guide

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
- [What it actually asserts (case groups, in file order)](#what-it-actually-asserts-case-groups-in-file-order)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/tests/test_registry_login.sh` (a test, not a tool).

## Overview

UNIT-CLASS gate-logic test of `registry_login.sh`: it proves the script's own DECISIONS, not that a real
registry login works. A local FAKE `podman`/`docker` records its argv and its stdin, so the assertions are
about what the script chose to pass and what it refused to pass — never about a live registry. It makes no
live claim and needs no network, no registry and no real credential.

It is also the harness the paired mutation test drives: `REGISTRY_LOGIN_UNDER_TEST=<path>` points the whole
suite at a mutated copy.

## Prerequisites

- `bash`, `python3`, `base64`, `stat`, and the usual coreutils; each is symlinked into a private `PATH`
  directory so the test does not depend on the caller's `PATH` contents.
- No network, no engine, no credentials.

## Usage examples

```sh
bash scripts/sonarqube/tests/test_registry_login.sh
REGISTRY_LOGIN_UNDER_TEST=/tmp/mutated.sh bash scripts/sonarqube/tests/test_registry_login.sh
```

Exit `0` when every check passes (`ok …` lines), `1` when any fails (`FAIL … lines`), `2` when `mktemp -d`
fails. Every run makes its own `mktemp -d` workspace and removes it on exit.

## What it actually asserts (case groups, in file order)

| Group | Assertion |
| --- | --- |
| 1 | golden-good: env file 0600 + podman present → login via `--password-stdin`, exit 0, podman preferred over docker, registry host passed, and NO secret in output or argv |
| 2 | docker fallback when podman is absent |
| 3 | negative control: `SONAR_REGISTRY_ENGINE=docker` forces docker even when podman exists |
| 4 | golden-bad: env-file modes 040/060/070/640/604/644/660/777/004/020 → exit 2, no engine call, no secret |
| 5 | SKIP `credentials_absent` names variables only |
| 6 | credentials from the environment (no file) work |
| 7 | engine failure → exit 1 with masked output |
| 8 | no engine on `PATH` → exit 2 |
| 9a | `--auth-file-only` writes podman-format JSON, 0600, private 0700 dir, nothing echoed |
| 9b | `DOCKER_AUTH_CONFIG` auths JSON is decoded in-process and logged in via stdin |
| 9c | the docker branch must not leak the password into argv |
| 9d | an option without a value exits 2 and never hangs |
| 9d2 | credential-helper/identity-token-only config → honest SKIP, no engine call |
| 9d2b | config errors are NEVER a SKIP (each exits 2 with no engine call) |
| 9e | full matrix over registry × user × password × token × auth-config |
| 9f | the `python3` classifier hardening (wrong types, empty values, control characters, non-dicts) |
| 9g | the field-splitting class: decoded and plain user/password are validated, never trimmed or split |
| 9d3 | a two-host auths JSON logs in to BOTH; a >57-byte credential survives base64 line wrapping |
| 9d4 | a registry host starting with `-` or holding odd characters never reaches the engine |
| 9d5 | `verify` masks secrets that came from the env file |
| 9d6 | a pre-made 0755 auth dir is refused, not trusted or `chmod`-ed |
| 9e(2) | a symlinked env file is refused; a not-owned file is refused with the owner message |
| 9f(2) | an env file that itself does `set -x` must not leak — also when the suite runs under `bash -x` |
| 9g(2) | `--engine` beats `SONAR_REGISTRY_ENGINE`; an explicitly-missing env file is exit 2, not SKIP |
| 9h | a `logout` engine failure must not be reported as success |
| 10 | `discover` reports presence only, and detects a credential-helper configuration |
| 11 | `verify` (probe-image absent → SKIP; failure → exit 1) |
| 12 | `logout` |
| 13 | bad usage → 2, and xtrace cannot leak the secret |
| 14 | CONTROL NEEDLES: the leak detector itself can see a planted secret (so a "no leak" result is evidence) |

## Edge cases — what a reader gets wrong

- **A green run here is NOT proof that registry login works.** It is proof of the decision logic against a
  fake engine. A live login remains an unproven (and separately owed) claim.
- **The secret is a fixed literal** (`S3cr3t-Pa$$w0rd/x&y`) assembled in the test, and case 14 plants it in
  the output path on purpose — that is the control needle, not a bug.
- **The fake engine echoes `REGISTRY_AUTH_FILE` and, if `FAKE_ECHO_SECRET` is set, the secret itself** so the
  masking can be tested; the test asserts the mask, so a real leak fails the suite.
- **It depends on `python3` being available**; the `DOCKER_AUTH_CONFIG` classifier cannot run without it and
  the corresponding cases would fail rather than skip.
- **Do not run it as a live smoke test.** It spawns dozens of subshells with a fake `PATH`; it is a unit suite.

## Side effects

Creates one `mktemp -d` workspace under `${TMPDIR}` (mode owned by the caller), writes fake engine scripts and
log files inside it, removes it in an `EXIT` trap. Nothing outside the workspace is touched.

## Internal behaviour

Builds a private `PATH` of symlinked tools → writes two fake engines (`fakeP/podman`, `fakeD/docker`) plus a
combined `fakeB` dir → `run()` executes the SUT under `env -i` with only `PATH`, `HOME`, `XDG_CONFIG_HOME`,
`XDG_RUNTIME_DIR` and `$ENVS` → each case resets the workspace and asserts an exit code, an argv line in
`FAKE_LOG`, a stdin payload, or the absence of the secret.

## Related scripts

| File | Relation |
| --- | --- |
| [registry_login](registry_login.md) | The system under test |
| [test_registry_login_mutation_test](test_registry_login_mutation_test.md) | Drives this suite against mutants |
| [test_registry_login_wiring](test_registry_login_wiring.md) | The companion suite for the call-site ordering |
| [sonarqube_lib](sonarqube_lib.md) | The other side of the wiring test |

## Last verified

2026-12-04 (source read; the case inventory above is taken from the file's own numbered case comments. NOT
executed in this pass — the suite was run by the mutation test's baseline in an earlier session, and running it
here would add nothing to the guide).
