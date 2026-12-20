# cm_no_gate_lost_on_hook_disconnect.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-17T00:00:00Z |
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
The `CM-NO-GATE-LOST-ON-HOOK-DISCONNECT` gate for **§11.4.234(C)**. Clause (B) permits disconnecting
a blocking automatic hook; clause (C) forbids the silent consequence — "Dropping a check silently
because the hook no longer fires is a §11.4 PASS-bluff at the process layer ('the gate still exists'
while nothing invokes it); the script's stage list MUST name every check it runs and every check it
defers, with the deferral target recorded."

The gate reads the PRESERVED hook, extracts the check identities it invoked (repo-relative `.sh`/`.py`
paths and `CM-…` gate ids, never comment lines), and requires each one to be either **run** by the
dedicated script or named on an explicit **deferral record that carries a target** (`DEFERRED: <check>
-> <tag gate | scheduled run | …>`). A check in neither place is a LOST gate and is FAILed by name.

## Prerequisites
- `bash`, coreutils.
- Read-only; the hook and the script are never executed.

## Usage examples
```bash
scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh

# a consumer whose preserved hook and entrypoint live elsewhere
CM_PRESERVED_HOOK=scripts/hooks/pre-push.retired \
CM_HOOK_VALIDATION_SCRIPT=scripts/publish-all.sh \
  scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh --root /tmp/fixture

# a different deferral marker convention
CM_DEFERRAL_MARKER='OWED-CHECK:' scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (hook unreadable / the check extractor is blind) ·
`3` SKIP (no preserved hook in this tree, so nothing was disconnected and nothing can be proven
lost) · `64` usage.

## Edge cases
- **Declared boundary: echo, printf and heredoc carriers count as kept.** A line such as
  `echo "skipping $ROOT/scripts/gates/x.sh"` or a heredoc body that mentions the path is
  matched by text, so it satisfies the "script runs it" leg (probes L7, L9, L31 of review gm_s3).
  Telling a mention from a run needs a shell parser; the gate does not have one. Review catches it.
- **Declared boundary: `..` segments are not folded.** `"$ROOT"/other/../scripts/gates/x.sh` is
  reported LOST although it names the same file (probe L29): a refusal, the safe direction.
  Write the plain path. `./` segments after a root form are folded: `"$ROOT"/./scripts/gates/x.sh`
  is kept (probe L27, fixed in round 4), while `other/./scripts/gates/x.sh` is another file.
- **Whole names only.** A `CM-` gate id is matched as a whole name, by the boundary rule of
  `scripts/lib/gate_name_boundary.sh`: `CM-FOO` in the hook is not covered by `CM-FOO-BAR` or `CM-FOO_x`
  in the script or in a deferral record, and a name written right after a `\t`, `\n` or `\r` escape is seen.
- **A check named only inside a comment does NOT count as relocated.** Measured during construction:
  a raw substring match let `# DEFERRED: scripts/gates/cm_beta.sh` satisfy the "script runs it" leg,
  so a target-less deferral passed. The relocation leg now reads non-comment lines only, and the
  fixture for the target-less deferral is a mutation case.
- **A deferral record with no target** FAILs: the anchor requires "with the deferral target recorded".
- **Extra checks the hook never had** are irrelevant and never fire (control needle).
- **No check identities at all** PASSes, but only after the extractor is needle-certified.

## Internal behaviour
Check identities are extracted with one extended regex over non-comment lines, de-duplicated. A
synthetic hook invoking `scripts/gates/CM_NEEDLE_PROBE.sh` is extracted first and the token
`scripts/gates/CM_NEEDLE_PROBE.sh` must come back; otherwise the gate is BLIND (exit 2) rather than
silently clean. The deferral leg requires the marker, the check token and a `->` followed by
non-space text **on the same line**.

## Related scripts
- `cm_dedicated_hook_validation_script.sh` — §11.4.234(A): where the relocated checks must land.
- `cm_hooks_never_block_push.sh` — §11.4.234(B): why the hook was disconnected.
- `cm_no_gate_lost_on_hook_disconnect_mutation_test.sh` — the §1.1 paired proof (9/9 GREEN).

## Last verified date
2026-12-06 — live run SKIP (no preserved `scripts/hooks/pre-push` in this tree: honest latent
binding) and the paired mutation test 9/9 GREEN, covering golden-good, the extra-check needle, the
dropped-check mutation, the target-less deferral mutation, a targeted deferral, the absent-destination
mutation and a `CM-…`-id case with its restore.
