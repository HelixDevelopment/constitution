# cm_dedicated_hook_validation_script.sh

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
The `CM-DEDICATED-HOOK-VALIDATION-SCRIPT` gate for **§11.4.234(A)**. Moving validation OUT of an
automatic hook is only lawful when a dedicated commit/push entrypoint becomes its destination;
otherwise the disconnect silently deleted the validation. The anchor names the script's five stages,
in order: (1) submodule/workspace sync, (2) commit of pending state, (3) the hook validations as an
explicit stage, (4) push to all upstreams, (5) closing green/clean verification.

The gate asserts the mechanism's shape, mechanically: the declared script exists, is **executable**,
**parses** under the interpreter its own shebang names (§11.4.67), carries **no `--no-verify`** on an
executable line, and names **all five stage markers in the mandated order**.

## Prerequisites
- `bash`, coreutils; `git` only for the `CM_HOOK_WIRING=auto` probe.
- The script is never executed — only `-n`-parsed. Nothing is written.

## Usage examples
```bash
# auto: FAIL if hooks are wired and the script is missing, SKIP if neither exists
scripts/gates/cm_dedicated_hook_validation_script.sh

# a consumer with a different entrypoint and its own stage vocabulary
CM_HOOK_VALIDATION_SCRIPT=scripts/publish-all.sh \
CM_HOOK_VALIDATION_STAGES="sync commit lint test publish confirm" \
  scripts/gates/cm_dedicated_hook_validation_script.sh

# force the wired/unwired decision (the mutation test uses this)
CM_HOOK_WIRING=on scripts/gates/cm_dedicated_hook_validation_script.sh --root /tmp/fixture
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (interpreter unavailable / bad config) · `3` SKIP (no
hook wiring **and** no dedicated script: the mechanism is absent, not proven absent-by-design) ·
`64` usage.

## Edge cases
- **Half a mechanism.** Hooks wired + script absent is a FAIL, not a SKIP: the validation has nowhere
  to relocate to, which is exactly the loss §11.4.234(C) forbids.
- **Unwired and scriptless.** SKIP (exit 3) — never a PASS.
- **A `#!/bin/sh` script using bash-only syntax** fails `sh -n` and FAILs; the runners derive the
  interpreter from the shebang, so this is the incident class §11.4.67 covers.
- **Stage words in prose** do not count: markers are only read from non-comment lines.
- **Rows renumbered but reordered** still FAIL: the assertion is ORDER, not the printed number.

## Internal behaviour
The shebang selects `bash -n` or `sh -n`. `--no-verify` is matched only outside comment lines. Each
stage marker is located with a word-boundary extended regex over non-comment lines and the first hit
line numbers must be **strictly increasing**. A synthetic probe carrying an impossible marker
certifies the extractor before any verdict, so "all stages in order" can never be a blind PASS.

## Related scripts
- `cm_hooks_never_block_push.sh` — §11.4.234(B): the hook that must not block.
- `cm_no_gate_lost_on_hook_disconnect.sh` — §11.4.234(C): every hook check must survive here or be
  deferred with a target.
- `cm_dedicated_hook_validation_script_mutation_test.sh` — the §1.1 paired proof (10/10 GREEN).

## Last verified date
2026-12-06 — live run SKIP (this tree has neither wiring nor such a script: honest latent binding,
never a PASS) and the paired mutation test 10/10 GREEN, covering golden-good, a benign neighbour, the
absent/exec/stage/order/parse/bypass mutations and a restore-to-PASS.
