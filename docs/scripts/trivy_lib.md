# trivy_lib.md — guide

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/trivy/trivy_lib.sh` (a SOURCED library — never executed directly, and it has no `main`).

## Overview

Shared helpers for the Trivy (filesystem vulnerability scanner) integration. Every other script in
`scripts/trivy/` sources it; nothing else should. It defines only functions and two configuration
resolvers, so sourcing it has no side-effects and it deliberately does NOT set `set -e` — every caller
owns its own error policy, and a library that turned on `-e` would silently change the behaviour of the
script that sourced it.

The library never hardcodes a project path: `tv_project_root` resolves the root from its argument, else
from `$PWD` (the invocation directory, §11.4.177), so the same library works on any consumer's tree.

## Prerequisites

- `bash` (arrays, `printf`, `command -v`).
- `trivy` on `PATH` for anything that actually scans; this library only REPORTS whether it is there.
- No network access at source time (the vulnerability DB is fetched by `trivy` itself on first scan).

## Usage examples

```sh
. "<constitution>/scripts/trivy/trivy_lib.sh"

tv_have_trivy || { tv_err "trivy missing"; exit 2; }   # 0 = present on PATH
ROOT="$(tv_project_root "${1:-}")"                     # arg, else $PWD
EVID="$(tv_evidence_dir "${ROOT}")"                    # <root>/qa-results/trivy/<UTC ts>
mkdir -p "$EVID"
```

| Function | Contract |
| --- | --- |
| `tv_project_root [dir]` | Echoes the absolute path of `dir` (or `$PWD`); a `cd` failure returns non-zero and echoes nothing. |
| `tv_log msg...` / `tv_err msg...` | One `[trivy]` / `[trivy][ERROR]` line on **stderr**. Callers' stdout stays clean for data. |
| `tv_have_trivy` | 0 if `trivy` is on `PATH`. Presence only — it does not run the binary. |
| `tv_severity` | Echoes `$TRIVY_SEVERITY`, default `CRITICAL,HIGH`. |
| `tv_evidence_dir [root]` | Echoes `<root>/qa-results/trivy/<YYYYMMDDTHHMMSSZ>`; it does NOT create the directory, the caller must `mkdir -p`. |

## Edge cases

- `tv_evidence_dir` stamps the directory with the current UTC time. Two scans started in the same second
  resolve to the same directory and the second one overwrites the first's `findings.json`; stagger starts.
- Calling `tv_evidence_dir` twice in one run can produce two different paths (different second), so resolve
  it ONCE into a variable, as the run script does.
- An empty `TRIVY_SEVERITY` (`TRIVY_SEVERITY=` exported as empty) yields an empty severity string, not the
  default, because `${VAR:-default}` only substitutes for UNSET or empty — an empty value does fall back
  here, but a value of only spaces does not.
- The directory is created by the CALLER. A script that assumes the library made it will fail with
  `No such file or directory` when writing the report.

## Internal behaviour

Eight one-line functions plus the `TV_LIB_DIR` constant holding the library's own directory. There is no
argument parsing, no state, and no I/O beyond `printf` to stderr. `tv_project_root` uses a subshell `cd`
so a bad argument does not move the caller's working directory.

## Related scripts

| File | Relation |
| --- | --- |
| [trivy_run_scan](trivy_run_scan.md) | The scan runner: the only consumer that creates the evidence directory |
| [trivy_install_check](trivy_install_check.md) | The install verifier that guards the runner |
| [zap_lib](zap_lib.md) / [gitleaks_lib](gitleaks_lib.md) / [hawkscan_lib](hawkscan_lib.md) / [sonarqube_lib](sonarqube_lib.md) | The sibling connector libraries, same shape and the same `*_project_root` / `*_evidence_dir` contract |

## Last verified

2026-12-04 (source read in full; not executed — it is a library and running it directly produces no output).
