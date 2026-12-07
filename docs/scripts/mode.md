# mode.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`mode.py` prints the **effective mode** of a `.workable-items-sync.yaml` as **one word**:

```text
off | dry-run | apply | invalid
```

It is a small CLI (it has its own shebang and is directly runnable), and it exists for one reason: **hooks
must not grep YAML.**

A pre-commit hook, a Docs Chain step, or any other seam that wants to know "is the mirror on, and will it
write?" needs that answer without parsing YAML itself. An ad-hoc `grep '^enabled:'` would disagree with the
real validator the moment the file's structure changed — and it would disagree *silently*, which is the
bad kind.

So `mode.py` asks the **same validator the engine uses** (`config.py`) and reduces the answer to one word.
The hook and the engine therefore cannot disagree about whether the mirror is enabled.

## Prerequisites

- `python3` and PyYAML.
- A `.workable-items-sync.yaml` path to inspect. A missing file is `off`, not an error.
- No credentials are read.

## Usage examples

```bash
# print the effective mode for the default config path
python3 scripts/issue_sync/mode.py

# inspect a specific declaration
python3 scripts/issue_sync/mode.py path/to/.workable-items-sync.yaml

# typical hook use: only proceed when the mirror is actually going to write
mode="$(python3 scripts/issue_sync/mode.py)" || exit 2
[ "$mode" = apply ] || exit 0
```

`UNCONFIRMED:` whether the config path is positional or defaulted-only was not read in full; check
`python3 scripts/issue_sync/mode.py` with no arguments first.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The mode is `off`, `dry-run` or `apply`. |
| `2` | The mode is `invalid`. **An invalid declaration is never ON.** |

That mapping is the contract: `off` and `dry-run` are both legitimate states and must not fail a hook.
`invalid` is a real problem and exits `2` so a hook refuses rather than treating a broken declaration as
"enabled".

## Output

Exactly one word on stdout: `off`, `dry-run`, `apply` or `invalid`. A caller compares that word rather than
parsing prose.

## Edge cases

- **No config file.** Prints `off`, exits `0` — default-OFF.
- **A malformed declaration.** Prints `invalid`, exits `2`. Never `apply`.
- **A declaration with a duplicate key.** `invalid` — the strict validator refuses it (see `config.py`).
- **A hook that greps the YAML instead of calling this.** The failure mode this tool exists to prevent:
  it can disagree with the engine about whether writes will happen.
- **`dry-run`.** A legitimate state; exits `0`. Do not treat "not applying" as "disabled".
- **PyYAML missing.** Cannot determine — the validator cannot run, so the mode cannot be trusted.

## Internal behaviour

1. Reads the config path.
2. Runs the **same validator** the engine uses (`config.effective`).
3. Reduces the validated state to one of the four words.
4. Prints it and exits `0` (or `2` for `invalid`).

## Related scripts

**Imports** `config.py` (the single source of truth for validation).

**Used by** hooks and Docs Chain steps that need the effective mode without parsing YAML.

**Sibling**: `offline_status.py` (the other hook-oriented helper — a network-free pending-change report).

See also `docs/scripts/config.md`, `docs/scripts/offline_status.md` and `docs/scripts/pipeline.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/issue_sync/mode.py').read())"` → exit `0`.
Running `python3 scripts/issue_sync/mode.py` with no `.workable-items-sync.yaml` present prints `off` and
exits `0`.
