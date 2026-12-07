# precheck_common.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:19:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`precheck_common.py` is a **library**: the ONE shared definition of the primitives that the pre-check gate
(`lib/precheck_pack_run.py`) and the pack builder / dispatch verifier (`lib/precheck_pack_build_run.py`) must
agree on **byte for byte**.

It exists for one reason, recorded as finding F13: the two sides each had their own copy of the `git diff`
argument vector and the change-id hash, and copies drift. Once they drift, the builder writes a `change_id` the
gate recomputes differently, and every pack looks tampered with — or, worse, a genuinely different diff
produces the same id.

## Prerequisites

- `python3`. Imported, not executed:
  `from precheck_common import _change_diff_argv, _git_env, …`

## Usage examples

```python
from precheck_common import _DIFF_PIN, _change_diff_argv, _git_env

argv = _change_diff_argv(change_range)     # the exact argv a change_id is the sha256 of
env  = _git_env()                          # GIT_* stripped, system+global config off, no prompt
```

## Exit codes

None — it is a library. Nothing in it exits.

## Internal behaviour

- **`_DIFF_PIN` is the pinned diff configuration.** Both sides build their argv through `_change_diff_argv`, so
  a config change (rename detection, context lines, whitespace handling) cannot be applied on one side only —
  which would change the hash without changing the diff, or change the diff without changing the hash.
- **`_git_env` strips all `GIT_*` variables and disables system AND global config with no prompt.** Three
  distinct hazards: an inherited `GIT_DIR` makes `git -C <clean-checkout>` answer about the *wrong* repository
  (the same trap `_layout.py` documents for the consumer tools); a global `diff.noprefix` or
  `core.autocrlf` silently changes what a diff contains; and a prompt makes a non-interactive gate hang forever
  waiting for credentials.
- **Only the primitives that must be identical live here.** The two sides keep their own higher-level logic, so
  this module cannot become a third, competing implementation.

## Edge cases

- **A caller that builds its own `git diff` argv** produces a different change id than the rest of the system.
  That is the failure this module exists to prevent, and it is not detectable from either side alone — only from
  the mismatch.
- **A repository whose local config sets `diff.noprefix`** is neutralised only if the call goes through
  `_git_env`; a direct `subprocess.run(["git", ...])` elsewhere inherits it.
- **Running under a hook that exports `GIT_INDEX_FILE`** is the everyday instance of the same hazard.

## Related scripts

- `precheck_pack_run.py` — the gate that consumes these primitives.
- `precheck_pack_build_run.py` — the builder/verifier that must agree with it.
- `scripts/fastcycle/consumers/_layout.py` — the same git-env scrub, applied to the consumer tools.
