# test_dispatch_stamp_class.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`test_dispatch_stamp_class.sh` proves the **TIER CLASS check** of `dispatch_stamp.sh` — the rule that no heavy
agent may be dispatched onto a simple task (operator order 2026-10-23 task 10 / 2026-10-26).

Covered: the class cap matrix, the no-class case (**never refused**), honest `?` labels, an unknown class,
`tool_input.model` override, the DATA policy (env file, project file, unreadable file, a bad cap row), the
`jq`-less awk path, that EXTRACTION mode is untouched, and **paired mutants** — each broken copy of the hook must
make a named assertion fail.

## Prerequisites

- `bash`, `mktemp`, `dispatch_stamp.sh` beside the file, `python3` for the mutation anchors.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp_class.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions passed **and** every mutant verdict was right. |
| `1` | An assertion failed, or a mutant survived (it should have been caught). |
| `2` | Setup error. |

Note that a **surviving mutant is exit `1`, not `2`**: it is a finding about the check's strength, not about the
harness. The distinction matters when triaging — `1` means "the tier cap can be bypassed", `2` means "this run
proved nothing".

## Internal behaviour

- **The no-class case must never be refused.** A dispatch carrying no tier class is legitimate, and a cap that
  fires on it would block all ordinary work. This is the most important negative control in the file.
- **`dispatch_stamp.sh` must NEVER refuse with a made-up class.** An unknown class produces an honest `?` label
  rather than a guess, and the suite asserts the `?`.
- **`tool_input.model` overrides the derivation** — the caller can state the model explicitly, and the cap check
  must use that rather than a derived guess.
- **Mutants are applied with `mutate M1 …`** to a copy (for example replacing `_fc_tier_check || exit 2` with
  `true`), and each is required to make a *named* assertion fail. That is the §1.1 pairing inside one file.
- The DATA policy is exercised four ways (env file, project file, unreadable file, bad cap row) because a policy
  that only works when the file is well-formed is not a policy.

## Edge cases

- **An unreadable policy file** must degrade honestly (capture/allow with `?`), never silently apply a default cap.
- **A bad cap row** is ignored with the rest of the file still applied, or the whole policy refuses — either way
  the suite pins which, so the behaviour cannot drift unnoticed.
- **`jq` absent** exercises the awk path; a parity break shows up here first.
- **EXTRACTION mode** must stay untouched by the class logic, which is why it has its own assertion.

## Related scripts

- `scripts/fastcycle/tokens/dispatch_stamp.sh` — the hook under test.
- `test_dispatch_stamp.sh` — the base suite; this file adds the class dimension.
- `test_dispatch_stamp_r6_mutations.sh`, `test_dispatch_stamp_r7_matrix.sh` — the broader mutation and generated
  matrices that also exercise this code.
