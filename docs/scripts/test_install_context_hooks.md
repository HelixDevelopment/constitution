# tests/context/test_install_context_hooks.sh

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
Behaviour suite of the installer and of the tracked `.claude/settings.json` (108 cases): ignore rule, the pull collision, `--check/--prepare/--apply/--undo`, byte-identical backup, no key lost, undo refusals (changed local file, tampered backup, missing backup), refusals of `HOME` as root, the gate on the real tree, the registered commands run by hand, the router-safe property (the hook never emits a `permissionDecision`), the PreToolUse matcher `*` with no `onFailure`, the F-3 caveats in both modes (plain `grep -r` is allowed in progressive; only risky words or paths block), nested ignore, undo safety (post-prepare edits, tampered or foreign backup manifest, symlinked backups dir, file modes), refusal of a local mode override, a modified tracked file, `HOME` unset and inherited `GIT_*`, and the lock-out modes run through the real registered command (unusable TMPDIR, state dir that is a file, python3 missing, conflict markers, syntax error or missing wrapper, bad payloads): every one exits 0 in dual mode, plus 16 parallel calls on a 45,000-row ledger. RED run: `docs/qa/ctx_wp10/red_run.txt`.

## Prerequisites
`bash`, `python3`, `git`.

## Usage examples
```bash
bash tests/context/test_install_context_hooks.sh
```

## Output and exit codes
One `ok`/`FAIL` line per case and `N passed, M failed`; exit 0 only when none failed.

## Edge cases
About 40 s. Works only in `mktemp` sandboxes under a fake `HOME`; the real checkout's `.claude/settings.json` is hash-checked unchanged.

## Internal behaviour
Drives the real installer; sandboxes are git repositories with a `main` and an `up` branch.

## Related scripts
[install_context_hooks](install_context_hooks.md), [cm_context_hooks_registered](cm_context_hooks_registered.md).

## Last verified
2026-12-29: 101 passed, 0 failed (round 2 added: broken `delivery_log.py` in progressive and dual, held ledger lock, incomplete last ledger row, staged change, manifest name set, edited context hook, `--check` with a local override or invalid local file, dual degraded wording).

2026-12-29 (round-3 fix, P1/P4): 108 passed, 0 failed. RED first on the round-2 code: P1a and P1b failed (operator hook lost), recorded in docs/qa/ctx_wp10/red_run_r3.txt. Added: operator hook in our group kept, operator hook named like ours kept, settings.local.json valid JSON but not an object reported by --check.
