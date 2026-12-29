# scripts/context/install_context_hooks.py and install_context_hooks.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-29 |
| Last modified | 2026-12-29T14:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Context-efficiency WP10. The tracked project file `.claude/settings.json` registers the six context hooks of `scripts/context/context_hook.sh` in mode `dual` (the canonical table is `config/ctx_hook_commands.tsv`; `.gitignore` allows exactly this one file under `.claude/`). A checkout that already has an untracked `.claude/settings.json` (for example the label-sync hook) would refuse the pull. The installer prepares such a checkout without losing a key: `--check` reports the state, `--prepare` backs the file up (mode 0700 directory, 0600 files, sha256 manifest, verified), moves every key that the tracked file does not have into the ignored `settings.local.json`, and removes the collided file so the pull succeeds; `--apply` verifies the tracked file after the pull (it materialises it from `--from REF` when the pull has not run yet and refuses a differing file); `--undo` restores the original bytes from the backup.

## Prerequisites
`python3` (standard library only), `bash`, `git`. The wrapper runs the engine with `python3 -I`.

## Usage examples
```bash
bash scripts/context/install_context_hooks.sh --check   --root DIR --from github/main
bash scripts/context/install_context_hooks.sh --prepare --root DIR --from github/main   # before the pull; prints backup=DIR and the undo command
bash scripts/context/install_context_hooks.sh --apply   --root DIR --from github/main   # after the pull
bash scripts/context/install_context_hooks.sh --undo    --root DIR [--backup BACKUP_DIR]
```
Never run `--prepare` or `--apply` against a real checkout or settings without the operator's decision; the test suite uses `mktemp` sandboxes with a fake `HOME` (`env HOME=... cmd`).

## Output and exit codes
0 done; 1 refused or not ready (the line starts `refused:` or names `state=`); 2 usage or unreadable input. `--prepare` prints `backup=<dir>` and the `--undo` command.

## Edge cases
Refuses a root that is `HOME`, an ancestor of `HOME` or not the top of a git work tree. A scalar that differs between the local file and the tracked file is kept in `settings.local.json` (the tracked file wins in the merged view, the local file overrides it); a conflict with an existing `settings.local.json` refuses and changes nothing. `--undo` refuses when `settings.local.json` changed after `--prepare`, when the backup does not verify, or when the restored file does not match the recorded hash. `settings.local.json` stays ignored and is never committed.

**Accepted costs of the registered hooks (F-3), progressive mode only.** The hook decides on the original command text and does not parse a commit message. In `progressive` mode: a heredoc commit message that mentions `git push` or `rm -rf` is blocked; `git push --dry-run`, `gh release list|view` and `grep -r` are blocked for the classes they name. Workaround: write the message to a file and run `git commit -F file`. In `dual` mode (the registered mode) the hook never blocks; it only reports and logs. The suite pins both behaviours.

## Internal behaviour
Leaf-coverage proof before anything is touched: every leaf of the original file must be in the tracked file or in the new local file. All writes go through a temporary file and a rename; the backup is read back and compared with its manifest before the collided file is moved.

## Related scripts
[cm_context_hooks_registered](cm_context_hooks_registered.md), [context_hook](context_hook.md), [test_install_context_hooks](test_install_context_hooks.md).

## Last verified
2026-12-29: `tests/context/test_install_context_hooks.sh` 41 passed, 0 failed. PROVISIONAL: independent review owed; no live session has run the registered hooks yet. Owed operator step: start one real session and require the `HELIX-CTX DUAL` line and ledger rows (a registered file alone is not proof).
