# hawkscan_lib.md — guide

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

Source: `scripts/hawkscan/hawkscan_lib.sh` (a SOURCED library — never executed directly).

## Overview

Shared helpers for the HawkScan (StackHawk DAST) integration. HawkScan is the one scanner in this family
that is SaaS-backed: the image always authenticates against StackHawk's backend, so it has no
fully-local, no-account mode. The library therefore carries a readiness predicate (`hs_ready`) whose
contract is the opposite of the other connectors: a missing third-party credential is an operator setup
gap that must NEVER fail a build, so callers fail OPEN (exit 0 with a loud warning) rather than closed.

## Prerequisites

- `bash`; `podman` OR `docker` (unlike the ZAP/Trivy connectors, docker is accepted here).
- `HAWK_API_KEY` for a real scan (from the project's gitignored `.env`, runtime only — never committed).
- A `stackhawk.yml` (default `<project-root>/stackhawk.yml`) with a REAL `applicationId`; the template's
  placeholder is detected.

## Usage examples

```sh
. "<constitution>/scripts/hawkscan/hawkscan_lib.sh"

if hs_ready; then
    RT="$(hs_runtime)"; cfg="$(hs_config_path "$ROOT")"
    EVID="$(hs_evidence_dir "$ROOT")"; mkdir -p "$EVID"
else
    hs_log "not ready — operator setup gap, NOT a build failure"
fi
```

| Function | Contract |
| --- | --- |
| `hs_project_root [dir]` | Absolute path of `dir` or `$PWD`. |
| `hs_log` / `hs_err` | `[hawkscan]` / `[hawkscan][ERROR]` on stderr. |
| `hs_image` | `$HAWKSCAN_IMAGE`, default `docker.io/stackhawk/hawkscan`. |
| `hs_have_runtime` | 0 if `podman` OR `docker` is on `PATH`. |
| `hs_runtime` | Echoes `podman` (preferred) or `docker`; non-zero when neither exists. |
| `hs_config_path [root]` | `$HAWKSCAN_CONFIG`, else `<root>/stackhawk.yml`. |
| `hs_ready [cfg]` | 0 only when ALL of: `HAWK_API_KEY` non-empty, the config file exists, the config does NOT still contain `REPLACE_WITH_REAL_STACKHAWK_APPLICATION_ID`, and a runtime exists. |
| `hs_evidence_dir [root]` | Echoes `<root>/qa-results/hawkscan/<UTC stamp>`; does not create it. |

## Edge cases — what a reader gets wrong

- **`hs_ready` returning 1 is not an error.** Its documented contract is "caller must print a warning and
  exit 0". A caller that maps 1 to a non-zero exit converts an operator setup gap into a red build — the
  exact failure mode the fail-open rule exists to prevent.
- **The placeholder check is a `grep -q` for one literal string.** A config edited to some other
  non-working id passes `hs_ready` and fails at scan time against StackHawk's backend.
- **`hs_ready` proves LOCAL preconditions only** — never that the key or applicationId are valid.
- **Podman is preferred over docker** when both exist; a docker-only host still works, but the two runtimes
  keep different image caches, so the "image present" state is runtime-specific.
- **The config path is taken verbatim from `HAWKSCAN_CONFIG`** even if it points outside the project; the
  run script mounts exactly that file read-only.

## Internal behaviour

Nine functions plus `HS_LIB_DIR`. `hs_ready` is a sequence of short-circuit tests in the documented order
(credential, config existence, placeholder, runtime); no I/O beyond `grep` on the config. No `set -e`.

## Related scripts

| File | Relation |
| --- | --- |
| [hawkscan_run_scan](hawkscan_run_scan.md) | The fail-open scan runner built on `hs_ready` |
| [hawkscan_install_check](hawkscan_install_check.md) | Reports runtime + credential state, always exit 0 unless the runtime is missing |
| [zap_lib](zap_lib.md) | The self-contained DAST connector — fail-CLOSED, unlike this one |
| [sonarqube_lib](sonarqube_lib.md) | Carries the registry-login mechanism HawkScan does not have |

## Last verified

2026-12-04 (source read in full; not executed — it is a library, and `hs_ready`'s branch was exercised
indirectly through `hawkscan_run_scan.sh`, whose measured output is in that guide).
