# registry_login.md — guide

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

Source: `scripts/sonarqube/registry_login.sh` (a CLI, also sourceable — `rl_main` is only invoked when the file
is executed, so `.`-sourcing it yields functions without running anything).

## Overview

Non-interactive container-registry authentication for scans that pull images, for either podman or docker,
without a human and without a secret reaching argv, stdout, stderr or a log. It supports three credential
shapes: `DOCKER_REGISTRY` + `DOCKER_USERNAME` + `DOCKER_PASSWORD`/`DOCKER_TOKEN`; the usual
`DOCKER_AUTH_CONFIG` `{"auths":{host:{"auth":base64(user:pass)}}}` JSON, decoded in-process, one engine login
per entry; or an env file. It is the piece `sonarqube_container.sh up` calls before the compose pull.

It fails in four distinct ways on purpose — ok, failed, BLIND (config error), SKIP (credentials absent) — so a
caller can tell "nothing is configured" from "what is configured is broken". A SKIP is never faked as success
and a config error is never downgraded to a SKIP.

## Prerequisites

- `bash`, `base64`, `stat`, `grep`, `sed`, `tr`, `tail`; `python3` for the `DOCKER_AUTH_CONFIG` classifier and
  for URL-encoding.
- `podman` and/or `docker`. Podman is preferred when both exist; an explicitly requested engine that is
  missing is a hard failure, never a silent fallback.
- An env file, if used, must be owned by the caller, NOT a symlink, and mode 0600/0400 (no group/other bits).

## Usage examples

```sh
bash registry_login.sh discover         # report which auth files / helpers exist (presence only)
bash registry_login.sh auth-file-path   # print the private auth-file path this tool writes
bash registry_login.sh login            # credential from env / DOCKER_AUTH_CONFIG / env file
bash registry_login.sh login --env-file ~/.config/helix/sonar_registry.env
bash registry_login.sh login --auth-file-only   # write a podman-format auth.json instead of logging in
bash registry_login.sh verify --probe-image registry.example.test/team/base:1
bash registry_login.sh logout --registry registry.example.test
```

| Option | Meaning |
| --- | --- |
| `--env-file F` | source this file instead of the default; an explicitly given file MUST exist and pass the 0600/0400 check |
| `--engine podman\|docker` | wins over `SONAR_REGISTRY_ENGINE`; the value must exist on `PATH`, no fallback |
| `--registry HOST` | overrides `DOCKER_REGISTRY`; a host starting with `-` or containing characters outside `A-Za-z0-9._:/-` is refused |
| `--probe-image IMG` | the image `verify` pulls; absent → SKIP `probe_image_absent` |
| `--auth-file-only` | with `login`: write `${XDG_RUNTIME_DIR:-$HOME/.cache}/helix_sonar_registry/auth.json` (dir 0700, file 0600) and do NOT log in |

Measured on a clean host:

```text
$ bash registry_login.sh discover
[registry-login] SKIP credentials_absent: no existing auth file (REGISTRY_AUTH_FILE, XDG_RUNTIME_DIR/containers/auth.json, ~/.config/containers/auth.json, ~/.docker/config.json)
→ exit 3

$ bash registry_login.sh
[registry-login][ERROR] usage: registry_login.sh login|discover|verify|logout|auth-file-path [options]
→ exit 2

$ bash registry_login.sh auth-file-path
/run/user/1000/helix_sonar_registry/auth.json
→ exit 0

$ bash registry_login.sh verify
[registry-login] SKIP probe_image_absent: pass --probe-image or set SONAR_REGISTRY_PROBE_IMAGE (a private image to pull); nothing verified
→ exit 3
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok (or, for `discover`, an auth file was found; for `auth-file-path`, a path was printed) |
| 1 | the engine rejected the login (or `verify`'s pull failed, or `logout` failed) |
| 2 | BLIND / config error: bad arguments, no usable engine, unreadable env file, env file with group/other bits, unusable `DOCKER_AUTH_CONFIG`, incomplete or control-character credentials, `--auth-file-only` with docker, unknown mode |
| 3 | SKIP with a closed reason: `credentials_absent` (nothing configured, or an auth file holds only helper/identity-token entries), `probe_image_absent`, `registry_absent` |

## Edge cases — what a reader gets wrong

- **Exit 3 is SKIP, not failure — but it is also not success.** Callers must treat 3 as "no login attempted";
  `sq_registry_login_auto` deliberately maps 3 to a logged continue, while 2 is fail-closed.
- **`login --auth-file-only` does NOT verify anything.** It writes a podman-format `auth.json` and says so; the
  file only takes effect when the caller exports `REGISTRY_AUTH_FILE`, and docker ignores it entirely (which
  is why docker plus this flag is a config error).
- **The private auth directory must already be 0700 and not a symlink**; a pre-existing 0755 directory is
  refused rather than `chmod`-ed, so a tampering-shaped state is reported instead of silently fixed.
- **Credentials and control characters**: a username/password that is empty, whitespace-only or contains a
  control character is refused as a config error — such a value is never trimmed or split into another field.
- **The env file is refused unless it has NO group/other bits**, is a regular file, is not a symlink and is
  owned by the caller. `SONAR_REGISTRY_ENV_FILE` pointing at a missing file is exit 2, while an absent default
  file is simply "nothing configured" → SKIP.
- **`DOCKER_AUTH_CONFIG` that contains only credential helpers or identity tokens is a SKIP (3), but a
  malformed one is a config error (2).** The classifier is a hardened `python3 -I` program; it also refuses
  empty values, embedded tabs/newlines, and non-dict `auths`.
- **Every literal occurrence of the secret is masked** in engine output (`rl_mask`), and xtrace is switched off
  around the whole login body — including when the caller ran `bash -x`.
- **The password reaches the engine on stdin** via `--password-stdin` only, never argv. `--auth-file-only` is
  the one path that writes a secret to disk (0600, private dir).

## Side effects

`login`/`logout` mutate the engine's own credential store; `verify` pulls an image; `--auth-file-only` writes
`<runtime dir>/helix_sonar_registry/auth.json`. Nothing else is written and no secret is echoed.

## Internal behaviour

`rl_main` parses the mode then the options (an unknown option is exit 2) → each mode runs inside a subshell
that calls `rl_quiet_trace` (sets `BASH_XTRACEFD=9` to `/dev/null`, making `set -x` unable to leak) → the env
file is sourced in that subshell with `set -a` → credentials are assembled into parallel `T_REG`/`T_USER`/
`T_PASS` arrays → host names are validated → `rl_engine_login` runs `printf '%s' "$pass" | <engine> login
--username=… --password-stdin <host>` and masks the output. `DOCKER_AUTH_CONFIG` entries are decoded with a
byte-count cross-check (a NUL or a length mismatch is refused) before use.

## Related scripts

| File | Relation |
| --- | --- |
| [sonarqube_lib](sonarqube_lib.md) | `sq_registry_login_auto` calls `login` before the compose pull |
| [sonarqube_container](sonarqube_container.md) | The only image pull in the connector: `compose up` |
| [test_registry_login](test_registry_login.md) | The hermetic unit-class suite (fake engine, 17 case groups) |
| [test_registry_login_wiring](test_registry_login_wiring.md) | Proves login happens BEFORE the compose pull |
| [test_registry_login_mutation_test](test_registry_login_mutation_test.md) | Kills 40+ mutants of this script and its wiring |

## Last verified

2026-12-04 (source read in full; `discover`, `auth-file-path`, `verify` and the no-mode usage path executed —
all four outputs above are real, with their exit codes).
