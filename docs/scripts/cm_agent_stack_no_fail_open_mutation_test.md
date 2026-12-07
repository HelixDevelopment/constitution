# cm_agent_stack_no_fail_open_mutation_test.sh — the §1.1 proof that `CM-AGENT-STACK-NO-FAIL-OPEN` restores real defects, not deleted strings

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The four mutations](#the-four-mutations)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_agent_stack_no_fail_open.sh` (CON-656). The gate closes three
defect classes in the agent stack: **fail-open defaults**, **duplicate config authority**, and
**unbounded hooks** (plus a dangling MCP grant). Its mutation test is unusual in this tree in
a way worth reading before you trust any mutation test:

> *Deleting the literal strings the gate greps for would prove only that the gate can read its
> own source.*

So every mutation here **restores the real defect** while leaving every string in place, and
the test requires the **named assertion** (AS-1 … AS-3) to move PASS → FAIL and back on
restore. That is the §11.4.115(F) discipline stated explicitly.

## The four mutations

| Id | What it restores | Which assertion must flip |
| --- | --- | --- |
| `M1` | the detector goes blind: a row's `danger` cell is changed from its real dangerous value to an impossible one, so the rule can no longer fire on the artifact that genuinely holds the permissive setting | `AS-2` FAIL and `AS-3` FAIL |
| `M2` | the repository regresses: a repo-scope hook emitter loses its `timeout` token — the exact pre-fix state of `scripts/install_action_prefix.sh` | `AS-3` FAIL, naming the emitter rule |
| `M3` | the authority regresses: the repo `.mcp.json` is removed, restoring the SC-12 "the repository declares nothing" state | `AS-3` FAIL |
| `M4` | the mechanism is gone entirely: the analyzer is deleted | `AS-1` FAIL — and the gate must exit non-zero, never BLIND-as-pass |

`M1` is the §1.1 case in its purest form: with the detector blind, the analyzer's *own*
golden-bad fixture stops firing. The mutation is not aimed at the gate at all; it is aimed at
the instrument the gate trusts, which is where these defects actually live.

## Prerequisites

`bash`, the analyzer `scripts/gates/lib/agent_stack_lib.sh` (or the module the gate sources),
the gate `scripts/gates/cm_agent_stack_no_fail_open.sh`, and the repo's own `.mcp.json` and
`.claude/settings.json`. Every mutation runs against an **out-of-repo copy** — the tracked
files are never edited, and their `sha256` is captured before and after and compared, so
"restored" is a measured fact rather than an assumption (§11.4.84 single-resource-owner).

## Usage examples

```bash
bash scripts/gates/cm_agent_stack_no_fail_open_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the pair is VALID: each mutation flipped the named assertion, restore brought it back, tracked files untouched |
| `1` | the pair was NOT shown |

**Finding — this script has no BLIND/env-error code.** The house convention in this directory
is `0` pass / `1` fail / `2` environment error (and several neighbours additionally use `4`
for REFUSE). Here an environment failure — a missing analyzer, an unreadable `.mcp.json` —
lands on the same `1` as a genuine "the pair was NOT shown", so a consumer cannot tell *a gate
that failed to prove itself* from *a harness that could not run*. Reported to the conductor;
this guide documents the script as it is rather than pretending it conforms.

## What a FAIL means, and the top three causes

1. **A mutation left the named assertion green** — the gate does not enforce that class, or it
   enforces it through a path the mutation does not reach (defence in depth): the pair is not
   shown. Fix the gate's detection, not the fixture.
2. **Restore did not bring the assertion back** — a copy was written in place, or a `sha256`
   mismatch was reported: something edited the real tree, which is a §11.4.84 violation.
3. **`M4` exits `0` with the analyzer deleted** — the gate is reporting BLIND as a pass. This
   is the most serious outcome: absence of the mechanism must never read as health.

## Related scripts

- `scripts/gates/cm_agent_stack_no_fail_open.sh` — the gate.
- `scripts/gates/lib/agent_stack_lib.sh`, `verify_agent_stack_policy.sh`, `apply_agent_stack_policy.sh`, `agent_wiring_verdict.sh` — the analyzer, the read-only verifier, the applier, and the wiring classifier the post-update hook uses.
- `Constitution.md` §1.1, §11.4.252, §11.4.115(F), §11.4.84.

## Last verified

2026-12-05T03:15:00Z — read directly from `scripts/gates/cm_agent_stack_no_fail_open_mutation_test.sh`
(lines 1–40). Not executed here.
