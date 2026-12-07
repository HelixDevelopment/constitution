# zap_lib.md — guide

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

Source: `scripts/zap/zap_lib.sh` (a SOURCED library — never executed directly).

## Overview

Shared helpers for the OWASP ZAP integration. ZAP is delivered here as a one-shot rootless-podman
container run (`zap-baseline.py` inside the official image), not as a long-lived daemon, so this library
exposes no start/stop/wait helpers — only root resolution, logging, capability probes, the image resolver
and the evidence-directory layout. Sourcing it has no side-effects and it does not set `set -e`.

## Prerequisites

- `bash`.
- `podman` (rootless — the containing rule for container work) for anything that actually scans.
- A reachable target URL, supplied by the caller through `ZAP_TARGET`; the library only reads the variable.

## Usage examples

```sh
. "<constitution>/scripts/zap/zap_lib.sh"

zap_have_podman || { zap_err "podman missing"; exit 2; }
ROOT="$(zap_project_root "${1:-}")"
EVID="$(zap_evidence_dir "${ROOT}")"; mkdir -p "$EVID"
IMG="$(zap_image)"        # ZAP_IMAGE or docker.io/zaproxy/zap-stable
zap_log "target: ${ZAP_TARGET:?}"
```

| Function | Contract |
| --- | --- |
| `zap_project_root [dir]` | Absolute path of `dir` or `$PWD`; non-zero and no output if `dir` cannot be entered. |
| `zap_log` / `zap_err` | One `[zap]` / `[zap][ERROR]` line on stderr. |
| `zap_have_podman` | 0 if `podman` is on `PATH`. Presence only. |
| `zap_image` | Echoes `$ZAP_IMAGE`, default `docker.io/zaproxy/zap-stable`. |
| `zap_evidence_dir [root]` | Echoes `<root>/qa-results/zap/<YYYYMMDDTHHMMSSZ>`; does NOT create it. |

## Edge cases — what a reader gets wrong

- **`ZAP_TARGET` is not validated here.** The library reads it; the run script refuses when it is unset.
  A caller that only sources the library and assumes a target is configured will build a URL out of an
  empty string.
- **There is no `zap_wait_up` / `zap_is_up`**, unlike the SonarQube library — ZAP is not a service you can
  poll. Looking for a readiness helper here is a sign the caller wants the SonarQube shape instead.
- **`zap_evidence_dir` does not create the directory and stamps the current second**; resolve it once and
  `mkdir -p` it yourself, or two scans started in one second collide.
- **`$ZAP_IMAGE` is echoed verbatim** — a typo'd image name fails later at `podman run`, not here.

## Internal behaviour

Six functions plus `ZAP_LIB_DIR`. `zap_project_root` uses a subshell `cd`, so a bad argument leaves the
caller's cwd untouched. `zap_image` is a pure `${VAR:-default}` echo.

## Related scripts

| File | Relation |
| --- | --- |
| [zap_run_scan](zap_run_scan.md) | The baseline DAST runner and the only consumer that creates the evidence dir |
| [zap_install_check](zap_install_check.md) | Proves podman + image; run before the first scan |
| [sonarqube_lib](sonarqube_lib.md) | The other container-backed connector library (service-shaped, with `sq_wait_up`) |
| [trivy_lib](trivy_lib.md) / [gitleaks_lib](gitleaks_lib.md) / [hawkscan_lib](hawkscan_lib.md) | Siblings with the same resolver/probe/evidence contract |

## Last verified

2026-12-04 (source read in full; not executed — it is a library and produces no output when run).
