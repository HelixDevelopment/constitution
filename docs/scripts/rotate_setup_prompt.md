# rotate_setup_prompt.sh — rotate the constitution setup prompt

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Maintains the numbered history of the constitution setup prompt. `docs/prompts/setup/` holds
`01_old.md`, `02_middle.md`, … plus `latest.md` (the current prompt, always that name). A rotation
archives the current `latest.md` as `NN_NAME.md` — `NN` being the highest existing numeric prefix plus
one, zero-padded to two digits, three after 99 and more after 999 — and makes the new content
`latest.md`. `latest.md` is present at **every** instant, which is what keeps the installer that reads it
from ever seeing a missing file.

## Prerequisites

`bash`, `git` for the clean-tree check, and a setup directory whose **real path ends in
`docs/prompts/setup`** (default: two levels above the script). An `--source` document must contain a
`## PROMPT` heading followed by a non-empty fenced block, because that block is what the installer reads.

## Usage examples

```bash
bash scripts/prompts/rotate_setup_prompt.sh my_new_prompt --source new_prompt.md
bash scripts/prompts/rotate_setup_prompt.sh my_new_prompt --dry-run
bash scripts/prompts/rotate_setup_prompt.sh my_new_prompt --source p.md --require-clean-git
bash scripts/prompts/rotate_setup_prompt.sh my_new_prompt --allow-dirty --dir /path/to/docs/prompts/setup
```

`NAME` must be lowercase snake_case (`^[a-z][a-z0-9]*(_[a-z0-9]+)*$`), at most 64 characters, and
`latest` is reserved. Without `--source`, the new `latest.md` is a copy of the archived one, to be edited
afterwards.

## Edge cases

**The directory guard is a real-path check.** A `--dir` whose real path does not end in
`/docs/prompts/setup` is refused, so a mistyped path cannot rotate some other directory's numbering.

**The rotation is locked, and a stale lock is recovered only with evidence.** A live lock refuses every
other run (`3`). If a `pid` recorded in the lock already exists, that is detected; and before a stale lock
is recovered the numbered history is re-read, so a recovery cannot silently reuse a number.

**Files that are not what the rotation expects are refused, not repaired.** A symlink where a regular
file is expected is refused (`3`) and left for a human; nothing in that directory is read or deleted on
that path.

**A re-run that names the same `NAME` is refused with `3`**, stating which content is now in `latest.md`
— so a retried rotation cannot overwrite a prompt someone has since changed.

**`--require-clean-git` refuses (`3`) unless the directory is inside a git work tree with no uncommitted
changes**, which is how the script avoids archiving unreviewed edits. `--allow-dirty` is the explicit
opt-out.

**`--dry-run` writes nothing at all — not even the lock**, so a plan can be produced on a read-only
checkout.

**No path outside `<dir>` is ever written, and nothing is ever deleted.** The staging step happens
inside the lock directory and the final move is a rename.

## Internal behaviour

The script validates `NAME` and the directory, takes the lock (with the pid record and the stale-lock
recovery path), re-reads the numbered history to compute the next `NN`, stages the new content inside
the lock directory, archives the current `latest.md` by renaming it to `NN_NAME.md`, then moves the
staged content into place as `latest.md` and releases the lock. Every refusal exits `3` with the specific
reason, and the lock is released on every exit path.

## Related scripts

`docs/prompts/setup/latest.md` (the rotated document) · the installer that consumes its `## PROMPT`
block · `scripts/amendment_log/status_summary_archive.py` (the same
archive-but-keep-the-live-file pattern applied to a metadata cell).

## Last verified

2026-11-04.
