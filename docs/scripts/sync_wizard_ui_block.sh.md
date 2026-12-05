# `scripts/lib/sync_wizard_ui_block.sh` — keep the embedded convention honest

**Revision:** 1
**Last modified:** 2026-12-05T00:00:00Z

## Overview

`scripts/setup.sh` is documented to be piped straight from curl, so it has no
checkout to source a library from and carries an **inline copy** of the output
convention whose canonical definition lives in `scripts/lib/wizard_ui.sh`. Two
copies of anything drift; this tool removes the drift instead of documenting it.

## Prerequisites

`bash` >= 4.2, `sed`, `awk`, `mktemp`.

## Usage examples

```bash
bash scripts/lib/sync_wizard_ui_block.sh              # sync every target
bash scripts/lib/sync_wizard_ui_block.sh --check      # verify only (exit 1 = stale)
bash scripts/lib/sync_wizard_ui_block.sh --target FILE
bash scripts/lib/sync_wizard_ui_block.sh --list
```

## Edge cases

* An unreadable canonical library is **BLIND** (exit 3), never "in sync".
* An extraction that yields an empty block is **BLIND** (exit 3) — a control needle,
  because an empty result from a broken instrument is not evidence.
* A missing or duplicated marker in a target is a failure (exit 1/2), never a guess.
* The rewritten file is `bash -n` checked **before** it replaces the original.

## Internal behaviour

The marked block is spliced: everything before `BEGIN`, the canonical block, then
everything after `END`. The write is atomic (temp file in the same directory +
rename) with the original mode preserved.

## Related scripts

* `scripts/lib/wizard_ui.sh` — canonical source.
* `scripts/gates/cm_wizard_ui_block_consistent.sh` — runs `--check` pre-build.

## Last verified

2026-12-05 — `--check` PASS; the paired gate mutation test kills 5/5 mutants.
