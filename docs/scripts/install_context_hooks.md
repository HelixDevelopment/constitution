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

**Refusals and safety (round-1 fixes).** `--prepare` refuses: a `settings.local.json` that overrides `HELIX_CONSTITUTION_MODE` (so a local progressive mode is never carried over; `--apply` refuses it too), a symlinked `.claude/backups` or one resolving outside `.claude`, a tracked file with a staged change, and a missing `HOME` with no passwd entry. For a tracked file with local edits it proves no key is lost against both HEAD and the tracked ref, rewrites the working file with the HEAD bytes so the merge is not refused, and does not copy old context hooks into the local file. `--undo` verifies the manifest (only the two known file names, hashes equal) before it writes anything, refuses when `settings.local.json` changed or when `settings.json` was edited after `--prepare`, and restores the original file modes. Inherited `GIT_*` variables are removed. `--prepare` also does not copy our own context hooks (a single hook whose command runs `/scripts/context/context_hook.sh`) of the old file into `settings.local.json` (the tracked file registers them; an edited timeout stays only in the backup, with a warning). Every other hook is kept, including an operator hook in the same group as ours and one whose file name merely contains `context_hook`. `--check` reports `state=mode-override` for a local mode override and `state=local-invalid` for an unreadable local file (rc 1); `--apply` refuses an invalid local file. **Install note (Jev and other hooks):** the Jev hook, and any other hook of yours, must stay in user settings or in `settings.local.json`; `cm_context_hooks_registered.sh` fails on any extra hook in the tracked `.claude/settings.json`. **Caveat:** the installer arrives in the pull it must precede, so run it from another checkout or with `--root <checkout>`.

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

**Accepted costs of the registered hooks (F-3), progressive mode only.** The hook decides on the original command text and does not parse a commit message. In `progressive` mode: a heredoc commit message that mentions `git push` or `rm -rf` is blocked; `git push --dry-run` and `gh release list|view` are blocked for the classes they name; a plain `grep -r` is allowed, only risky words or paths block. Workaround: write the message to a file and run `git commit -F file`. In `dual` mode (the registered mode) the hook never blocks; it only reports and logs. The suite pins both behaviours.

## Internal behaviour
Leaf-coverage proof before anything is touched: every leaf of the original file must be in the tracked file or in the new local file. All writes go through a temporary file and a rename; the backup is read back and compared with its manifest before the collided file is moved.

## Related scripts
[cm_context_hooks_registered](cm_context_hooks_registered.md), [context_hook](context_hook.md), [test_install_context_hooks](test_install_context_hooks.md).

## Last verified
2026-12-29: `tests/context/test_install_context_hooks.sh` 101 passed, 0 failed; dual mode never blocks (no `onFailure`, every command ends in exit 0, lock-out modes tested through the registered command). PROVISIONAL: independent review owed; no live session has run the registered hooks yet. Owed operator step: start one real session and require the `HELIX-CTX DUAL` line and ledger rows (a registered file alone is not proof).
