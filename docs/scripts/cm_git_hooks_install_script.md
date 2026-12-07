# cm_git_hooks_install_script.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-GIT-HOOKS-INSTALL-SCRIPT` asserts the prerequisite both §11.4.164 and §11.4.234(D) assume:
that ONE trusted, safe hook installer exists and that both wiring seams really call it. §11.4.287
records the failure shape — a helper copied and hand-modified for a second path — and the
installer's own header claims to be "the ONE implementation ... shared by `scripts/setup.sh` and
`scripts/post_update_hook.sh`". Nothing checked that sentence, so a dropped `source` line or a
second copy would silently stop wiring every consumer while every gate stayed green.

## Prerequisites
`bash`, `git`, `python3`, `mktemp`; `scripts/lib/hook_install.sh` plus both seams
(`scripts/setup.sh`, `scripts/post_update_hook.sh`).

## Usage
```bash
bash scripts/gates/cm_git_hooks_install_script.sh [--repo DIR] [--quiet]
```
Exit `0` PASS, `1` FAIL (each unmet clause printed), `2` BLIND.

## What it does NOT check
It proves the seam WIRING and that the refusal, backup and idempotency PATHS exist in source.
It does not execute an install, so it cannot prove a specific consumer's hooks-dir policy is
correct — that behaviour belongs to the installer's own suite.

## Edge cases
* A seam may bind the path to a local variable first
  (`hlib="${SCRIPT_DIR}/lib/hook_install.sh"`) and source `"$hlib"`; requiring the inline literal
  spelling would assert a shape neither seam uses, so the gate accepts either binding form.
* A second `chi_install_hook()` definition anywhere in a tracked shell file FAILs — the
  fork-by-another-spelling shape.
* A seam file missing entirely FAILs: the installer would be wired into nothing.
* The needle plants a second definition; if it is not flagged the gate refuses to report a zero.

## Internal behaviour
One embedded Python comparator shared by the real run and the needle. Read-only; the needle
builds one throwaway tree under `$(mktemp -d)` and removes only that tree.

## Related
`scripts/lib/hook_install.sh`, `scripts/setup.sh`, `scripts/post_update_hook.sh`,
`scripts/gates/cm_hooks_never_block_push.sh`. Paired suite:
`cm_git_hooks_install_script_mutation_test.sh`.

## Last verified
2026-12-08 — `PASS` on this tree (one installer, both seams source it, no fork, refusal +
backup + idempotency paths present; needle PASS); paired suite 10/10.
