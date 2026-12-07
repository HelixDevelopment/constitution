# cm_hooks_never_block_push.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:59:50Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-HOOKS-NEVER-BLOCK-PUSH` gate for **§11.4.234(B)**. An automatic git hook may never take the
operator's only forward path hostage: the forensic anchor is a project that wired its full local CI
gate as a `pre-push` hook, so a failing or stalling stage rejected the push and stranded commits
locally with no legitimate way forward short of the forbidden `--no-verify` bypass.

The gate asserts the condition in two legs, without pushing anything:
1. **No automatic hook validates.** Every executable `pre-push` / `pre-commit` in the hooks directory
   git will actually run is read; one that invokes a validation (a gate path, a sweep, a build, a
   `CM-…` id) is the blocking hook and FAILs. git ignores a non-executable hook, so those are
   correctly ignored.
2. **The routine path never disables verification.** The declared commit/push script(s) must not
   carry `--no-verify` on an executable line. The same flag named inside a comment — documentation
   or a remediation hint — is not usage and does not fire.

## Prerequisites
- `bash`, coreutils, `git`.
- Nothing is written and no push is attempted: the gate is read-only.

## Usage examples
```bash
# judge this repository (auto-resolves core.hooksPath, else git's default hooks dir)
scripts/gates/cm_hooks_never_block_push.sh

# judge a scratch tree
scripts/gates/cm_hooks_never_block_push.sh --root /tmp/fixture

# a consumer whose entrypoint lives elsewhere, and a wider validation vocabulary
CM_ROUTINE_PUSH_SCRIPTS=scripts/publish.sh:scripts/sync.sh \
CM_VALIDATION_INVOKE_RE='gate|sweep|acceptance' \
  scripts/gates/cm_hooks_never_block_push.sh
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (config unusable / control needle blind) · `3` SKIP (the
root is not a git work tree, so no automatic hook can be wired — a latent binding, never a PASS) ·
`64` usage.

## Edge cases
- **Stock repository.** git's default hooks directory contains only non-executable `.sample` files,
  so a stock repository PASSes legitimately; the control needle proves the extractor can still see a
  validation invocation, so "nothing found" is evidence rather than blindness.
- **Empty `CM_HOOKS_PATH`.** Treated as *unset*, never as an exemption: an empty declaration would
  otherwise let a caller with a wired blocking hook hide it (measured during construction — the
  first version of this gate PASSed exactly that way, which is why the fixture now covers it).
- **`core.hooksPath` pointing at nothing.** A declared hooks path that is not a directory FAILs: git
  would run no hook, so the declaration is a lie about the validation posture.
- **A fast, non-validating hook** (a timestamp logger, a `exit 0` stub) never fires.
- **`--no-verify` in prose** never fires.

## Internal behaviour
`git rev-parse --is-inside-work-tree` decides git-ness; `core.hooksPath` is read with
`git config --get`, then `git rev-parse --git-path hooks` is the fallback. Hook executability is a
`-x` test (git's own rule) and each hook is matched against `CM_VALIDATION_INVOKE_RE` (an extended
regex, default a gate path / `sweep` / `mutation_test` / `pre_build` / `verif` / `build-all` / a
`CM-` id). Before either verdict the gate plants a synthetic validation invocation in a temp file and
requires the extractor to see it; a blind extractor is BLIND (exit 2), never PASS.

## Related scripts
- `cm_dedicated_hook_validation_script.sh` — §11.4.234(A): the destination the validation relocates
  into.
- `cm_no_gate_lost_on_hook_disconnect.sh` — §11.4.234(C): no check may be lost by the disconnect.
- `scripts/hooks/guard-forbidden-commands.sh` — the sibling guard over what a command may do.
- `cm_hooks_never_block_push_mutation_test.sh` — the §1.1 paired proof (9/9 GREEN).

## Last verified date
2026-12-06 — gate run on the live tree (PASS) and the paired mutation test run 9/9 GREEN, covering
the golden-good, two control needles, both blocking-hook mutations, the `--no-verify` mutation, the
comment-only needle and a restore-to-PASS.
