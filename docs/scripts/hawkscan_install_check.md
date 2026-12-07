# hawkscan_install_check.md — guide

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

Source: `scripts/hawkscan/hawkscan_install_check.sh` (a CLI in `scripts/hawkscan/`).

## Overview

Reports whether the LOCAL prerequisites for HawkScan are met (a container runtime, and the image cached or
pullable) and then reports — WITHOUT failing — the state of the operator-only StackHawk account setup.
Its PASS bar is deliberately "correctly scaffolded with a fail-open guard", never "an account exists": a
missing third-party credential is an operator setup gap, not a build failure.

## Prerequisites

- `bash`; `podman` or `docker`.
- Optionally `HAWK_API_KEY` and a real `stackhawk.yml` for the fully-green branch.

## Usage examples

```sh
bash hawkscan_install_check.sh              # root = $PWD
bash hawkscan_install_check.sh /path/to/project
```

| Argument | Meaning |
| --- | --- |
| `$1` (optional) | project root used to resolve the default `stackhawk.yml` path |

Output on a host with a runtime but no key (fourth line depends on the config file):

```text
=== HawkScan integration — install check ===
project root: /path/to/project
PASS  container runtime: podman (podman version 5.7.0)
PASS  HawkScan image already present locally: docker.io/stackhawk/hawkscan
WARN  HAWK_API_KEY is not set — HawkScan is SaaS-backed and cannot run without it.
      This is expected until an operator completes StackHawk account setup.
      See README.md in this directory for the step-by-step key-acquisition guide.
=== install check exit 0 (fail-open on credential state, §11.4.184(I)) ===
```

(the WARN lines above are the script's own format strings; this file was NOT executed on this host because
the image-absent branch would pull the HawkScan image.)

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ALWAYS, unless the container runtime itself is missing — including when the API key, the config file or a real `applicationId` is absent |
| 1 | neither podman nor docker is available (a real local-environment gap) |

## Edge cases — what a reader gets wrong

- **A 0 here does not mean HawkScan can scan.** It means the local prerequisites are as good as they can be
  without an operator logging into StackHawk. The `WARN` line is the actual state; the exit code is not.
- **A failed image pull is a `WARN`, not a failure** — unlike `zap_install_check.sh`, where the same
  condition is exit 2. The two scripts disagree on purpose: for a SaaS-backed scanner the local image is
  not the blocking prerequisite.
- **The credential branch is a first-match chain**: missing key wins over missing config, which wins over the
  placeholder check. Three problems at once reports only the first.
- **Presence of a key and an `applicationId` is not proof they are VALID** — the script says so itself.

## Side effects

May pull the HawkScan image if it is not cached (a large download). Nothing else; no files written.

## Internal behaviour

Source `hawkscan_lib.sh` → print banner + project root → `hs_have_runtime` (exit 1 when absent) → probe
`<rt> image exists` then `<rt> images -q` → pull when absent (WARN on failure) → one of four credential
branches → print the fail-open exit banner → `exit 0`.

## Related scripts

| File | Relation |
| --- | --- |
| [hawkscan_run_scan](hawkscan_run_scan.md) | The scan this check fronts; it SKIPs (exit 0) on the same conditions |
| [hawkscan_lib](hawkscan_lib.md) | `hs_have_runtime`, `hs_runtime`, `hs_image`, `hs_config_path` |
| [zap_install_check](zap_install_check.md) | Same runtime probe but fail-CLOSED on the image |

## Last verified

2026-12-04 (source read in full; the credential branches are the script's own printed format strings, not
captured output — the image branch was deliberately not executed to avoid a large pull).
