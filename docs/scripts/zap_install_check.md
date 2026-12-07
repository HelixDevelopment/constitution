# zap_install_check.md — guide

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

Source: `scripts/zap/zap_install_check.sh` (a CLI in `scripts/zap/`).

## Overview

Proves the LOCAL prerequisites for the ZAP integration are met before any scan: rootless podman on `PATH`
and the ZAP image present or pullable. There is no host-installed `zap` binary to look for — ZAP only
exists here as a container image — so this check replaces the "is the CLI installed" probe the other
scanners use.

## Prerequisites

- `bash`, `podman` (rootless).
- Network and registry reachability the FIRST time (the image is not cached), unless `ZAP_IMAGE` names an
  image already present locally.

## Usage examples

No arguments, no flags:

```sh
bash scripts/zap/zap_install_check.sh
```

Expected shapes:

```text
=== OWASP ZAP integration — install check ===
PASS  podman: podman version 5.7.0
PASS  ZAP image already present locally: docker.io/zaproxy/zap-stable
=== install check exit 0 ===
```

and, when podman is absent:

```text
=== OWASP ZAP integration — install check ===
FAIL  podman NOT on PATH (rootless podman is required, §11.4.161)
=== install check exit 1 ===
```

(the podman-absent output above is reconstructed from the script's own format lines; the podman-present
branch was not run on this host because it would pull a several-hundred-MB image.)

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | podman present and the image is cached or pulled |
| 1 | podman missing (checked before anything else, so this wins) |
| 2 | the image could not be pulled (network/registry problem) |

## Edge cases — what a reader gets wrong

- **This check can download hundreds of megabytes.** It is not a read-only probe; running it on a metered
  link is a real cost. `podman image exists` is the only cheap path and it only fires when the image is
  already cached.
- **Exit 1 vs 2 mean different things**: 1 is a local environment gap you must fix (install podman), 2 is
  a transient/external one (registry unreachable). A caller that treats both as "not installed" will send
  operators down the wrong path.
- **No flags are parsed** — arguments are ignored entirely.
- **ZAP_IMAGE is honoured**, so pointing it at a private image makes this check the place where registry
  authentication would be needed; the ZAP integration has no registry-login support of its own (unlike the
  SonarQube connector).

## Internal behaviour

Source `zap_lib.sh` → print the banner → `zap_have_podman` (fail 1 if absent) → `podman --version` echoed →
`podman image exists <image>`, else `podman pull <image>` (fail 2 on pull failure) → banner with the final
exit.

## Related scripts

| File | Relation |
| --- | --- |
| [zap_run_scan](zap_run_scan.md) | The scan; its exit 2 message points here |
| [zap_lib](zap_lib.md) | `zap_have_podman`, `zap_image` |
| [hawkscan_install_check](hawkscan_install_check.md) | Same runtime probe, but fail-OPEN on the credential half |
| [sonarqube_install_check](sonarqube_install_check.md) | Same podman probe plus a host `vm.max_map_count` gate |

## Last verified

2026-12-04 (source read in full; the pull branch deliberately not run to avoid a large download — the
output block for that path is the script's own format string, marked as such above).
