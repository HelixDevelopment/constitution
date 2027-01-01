# gitleaks_lib.md — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-04T21:39:40Z |
| Status | active |

> **Structural replacement (2026-12-21, PROVISIONAL):** `gitleaks_run_scan.sh` and `history_secret_scan.sh` now delegate scanning to `scripts/security/lib/scan_engine.py`; where this guide describes this library's role in those two scripts it is superseded. See `docs/scripts/scan_engine.md`.

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/gitleaks/gitleaks_lib.sh` (a SOURCED library — never executed directly).

## Overview

Shared helpers for the gitleaks (secrets-in-history) integration. It is intentionally thin: root
resolution, logging, a presence probe, the config override and the evidence-directory layout. All the
non-obvious work — forcing git to show attribute-hidden and merge-only diffs, and proving it can see them
— lives in the runner, not here.

It complements, and does not replace, the constitution's own credential-scanning library used at the
pre-commit seam: nothing declares that detector exclusive, and this one scans persisted history rather
than staged content.

## Prerequisites

- `bash`.
- `gitleaks` on `PATH` for any real scan (the library only reports presence).
- A git repository for the history scan; the library itself never touches git.

## Usage examples

```sh
. "<constitution>/scripts/gitleaks/gitleaks_lib.sh"

gl_have_gitleaks || { gl_err "gitleaks missing"; exit 2; }
ROOT="$(gl_project_root "${1:-}")"
EVID="$(gl_evidence_dir "$ROOT")"; mkdir -p "$EVID"
```

| Function | Contract |
| --- | --- |
| `gl_project_root [dir]` | Absolute path of `dir` or `$PWD`; non-zero and silent when `dir` cannot be entered. |
| `gl_log` / `gl_err` | `[gitleaks]` / `[gitleaks][ERROR]` on stderr. |
| `gl_have_gitleaks` | 0 if `gitleaks` is on `PATH`. Presence only. |
| `gl_evidence_dir [root]` | Echoes `<root>/qa-results/gitleaks/<YYYYMMDDTHHMMSSZ>`; does NOT create it. |

## Edge cases — what a reader gets wrong

- **No config resolver exists here.** `GITLEAKS_CONFIG` is read by the RUNNER, which also falls back to
  `<root>/.gitleaks.toml`. A caller expecting a `gl_config` helper will not find one.
- **`gl_evidence_dir` does not create the directory**, and stamps the current second; two scans in the same
  second collide.
- **There is no sanitisation of the root argument**: a relative path is resolved by `cd`, so a path the
  caller cannot enter yields empty output and a non-zero status the caller must check.
- **Sourcing this library sets nothing** (no `set -e`, no traps, no `export`), which is deliberate: the
  runner sets `GIT_NO_REPLACE_OBJECTS` and the graft/shallow pointers itself, AFTER clearing the caller's
  git environment.

## Internal behaviour

Four functions plus `GL_LIB_DIR`. Every function is a single command substitution or `printf`; there is no
state and no file I/O.

## Related scripts

| File | Relation |
| --- | --- |
| [gitleaks_run_scan](gitleaks_run_scan.md) | The only consumer: history scan + attribute control needles |
| [gitleaks_install_check](gitleaks_install_check.md) | Proves the binary before the first scan |
| [history_secret_scan](history_secret_scan.md) | A wider scan across ALL remotes of one repository, with its own needles |
| [credscan](credscan.md) | Counts-only credential shapes in local transcripts, a different scope |

## Last verified

2026-12-04 (source read in full; not executed — it is a library and produces no output when run).
