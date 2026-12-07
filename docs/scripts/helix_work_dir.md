# `scripts/lib/helix_work_dir.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T14:04:08Z |
| Status | active |
| Purpose | One resolved place for large, disposable work data so nothing lands on `/` |
| Applies to | every Helix script that writes scratch, logs, evidence or temp dirs |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Resolution order (first usable match wins)](#resolution-order-first-usable-match-wins)
- [API](#api)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

On 2026-12-03 the host's root filesystem filled to 100% (893 MB free) because agent
scratch, transcripts, logs and temp dirs defaulted to `/` (operator decision **D17**,
`docs/jev/DECISIONS.md`). This library gives every script a single resolved work root,
with an explicit override, and refuses to hand back a relative or unwritable path.

It is a *library*, not a command: source it and call the functions.

## Prerequisites

- `bash` ≥ 4 (uses arrays and `${BASH_SOURCE[0]}`).
- A writable large volume, or `$HELIX_WORK_DIR` pointing at one.
- Nothing else; it does not touch the network and never writes outside the resolved root.

## Usage

```bash
#!/usr/bin/env bash
. "$(dirname "$0")/lib/helix_work_dir.sh"

W="$( helix_work_dir )"                  # e.g. /mnt/DATA7TB/helix-work
E="$( helix_work_subdir evidence )"      # <W>/evidence, created 0700
T="$( helix_tmp_dir myscript )"          # <W>/tmp/myscript.XXXXXXXX, auto-removed
printf 'logs -> %s\n' "$E"
```

Diagnostics and provenance:

```bash
HELIX_WORK_VERBOSE=1 . scripts/lib/helix_work_dir.sh
helix_work_report      # resolved root, which rule won, every candidate tried
```

## Resolution order (first usable match wins)

| # | Rule | Notes |
| --- | --- | --- |
| 1 | `$HELIX_WORK_DIR` | must be absolute and writable; a relative value is refused |
| 2 | `$HELIX_WORK_DIR_FILE` | first non-empty line of that file is the root |
| 3 | `<project>/.helix/work` | project-local, git-ignored by convention |
| 4 | `/mnt/DATA7TB/helix-work` | the host's large volume (D17) |
| 5 | `/mnt/DATA1TB/helix-work` | second large volume |
| 6 | `$TMPDIR` | only if absolute and writable |
| 7 | `<project>/.helix/work` | last resort; fails loudly if even that cannot be created |

The project root is found by walking up from the library file to the nearest directory
containing `.git`, `Constitution.md` or `helix-deps.yaml` — never from `$PWD`, so calling
from a subdirectory or from a hook does not change the answer.

## API

| Function | Returns | Failure mode |
| --- | --- | --- |
| `helix_work_dir` | absolute path on stdout | exit 1 + diagnostics on stderr when nothing is usable |
| `helix_work_subdir NAME` | `<root>/NAME`, created 0700 | exit 2 for `..`, `.` or a name containing `/` |
| `helix_tmp_dir [PREFIX]` | fresh `<root>/tmp/PREFIX.XXXXXXXX` | exit 1 if the root is unusable |
| `helix_tmp_cleanup` | removes every dir it handed out | never removes outside `<root>/tmp` |
| `helix_work_report` | human-readable resolution provenance | — |

`helix_tmp_dir` installs `EXIT INT TERM HUP` traps once per shell; the cleanup removes
only paths matching `<root>/tmp/*` and every removal is `${VAR:?}`-guarded (§11.4.287).

## Edge cases

- **Relative `HELIX_WORK_DIR`** — refused; the resolver falls through and records the attempt
  in `helix_work_report`. A relative root is always a bug in the caller.
- **`HELIX_WORK_DIR` pointing at an unwritable path** — refused, falls through, no partial state.
- **No large volume present (CI, macOS laptop)** — resolves to `<project>/.helix/work`; add
  `.helix/` to the project's `.gitignore`.
- **Two scripts in one shell** — traps are installed once (`HELIX_TMP_TRAPPED`), and
  `helix_tmp_cleanup` is idempotent.
- **Subshell** — each subshell gets its own `HELIX_TMP_DIRS`; call `helix_tmp_dir` in the shell
  that owns the traps, or clean up explicitly.

## Internal behaviour

- `_helix_wd_usable` rejects anything that is not absolute, creates the directory if missing
  (`mkdir -p`), and requires write access — so a root that cannot be created is skipped rather
  than silently used.
- `_helix_wd_project_root` prefers `HELIX_PROJECT_ROOT` when set (tests and hooks use this),
  otherwise walks upward from the library path.
- All output is on stdout; every diagnostic goes to stderr and only when
  `HELIX_WORK_VERBOSE=1`, so `$( helix_work_dir )` is always safe to capture.

## Related

- `scripts/lib/tmp_run_dir.sh` — per-run `TMPDIR` jail for tests (complements this library).
- `docs/jev/DECISIONS.md` D17 — the storage-relocation decision this implements.
- `tests/lib/test_helix_work_dir.sh` — 11 behavioural checks (override, pointer file, relative
  refusal, subdir mode 0700, invalid name, temp-dir containment and cleanup, absolute default).

## Last verified

2026-12-03 — `bash tests/lib/test_helix_work_dir.sh` → `RESULT: test_helix_work_dir pass=11 fail=0`.
