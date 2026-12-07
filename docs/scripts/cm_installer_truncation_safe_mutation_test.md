# cm_installer_truncation_safe_mutation_test.sh — the §1.1 proof that a truncated download cannot execute a partial script

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_installer_truncation_safe.sh`
(`CM-INSTALLER-TRUNCATION-SAFE`, §11.4.252 fail-closed / §11.4.234). The gate asserts the installer
refuses to run when it received a **truncated** copy of itself — the failure mode where
`curl … | bash` is cut short and a prefix of the script executes with no sentinel ever checked.

The mechanism is a sentinel on the last line plus a check at the top of `main`, so the test mutates
each half of that pair:

| Id | Mutation | Which check must catch it |
| --- | --- | --- |
| `M1` | sentinel dropped from the last line (`main "$@"`) | static check (1) |
| `M2` | `main`'s sentinel check disabled | check (2) |
| `M3` | a top-level statement that does work **before** `main` is defined | dynamic check (3) |
| `A` | sentinel checked (and stripped) only when there is ≥ 1 argument | zero-argument check (4) |

Case `A` is the one a reviewer would miss: a `"$@"`-shaped guard is correct only if the zero-argument
invocation is also covered, because that is how `curl | bash` is actually run.

Golden: the real installer MUST PASS (`0`). Each mutation is applied to a scratch copy; the real file
is never touched. The mutator also asserts it applied (`cmp` and a `diff` line count for `A`'s
two-line change), so a mutation that changed nothing is caught rather than scored as a kill.

## Prerequisites

`bash`, `sed`, `cmp`, `diff`, `mktemp -d`, and the installer. No network.

## Usage examples

```bash
bash scripts/gates/cm_installer_truncation_safe_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-INSTALLER-TRUNCATION-SAFE kills every mutant` |
| `1` | a misclassified case, a survivor, or a mutation that did not apply |
| `2` | environment error |

House convention. Note the "mutation did not apply" path also lands on `1` — a suite that silently
scores an unapplied mutation as a kill is exactly the bluff this file exists to prevent, so failing
loudly there is deliberate.

## What a FAIL means, and the top three causes

1. **`M1` survived** — a truncated download runs: the sentinel was never on the last line, so no
   prefix of the script can know it is incomplete.
2. **`M2` survived** — the sentinel is present but never checked, which looks correct in review and
   protects nothing.
3. **`M3` survived** — a top-level statement runs before `main` is defined, so truncation executes
   real work even with the sentinel mechanism intact. This is the ordering half of the guarantee.

## Related scripts

- `scripts/gates/cm_installer_truncation_safe.sh` — the gate.
- `scripts/install_constitution.sh` — the installer carrying the sentinel.
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`, `cm_installer_script_modes_mutation_test.sh`, `cm_installer_snippets_consistent_mutation_test.sh` — the installer family.
- `Constitution.md` §1.1, §11.4.252, §11.4.234.

## Last verified

2026-12-05T04:24:00Z — read directly from
`scripts/gates/cm_installer_truncation_safe_mutation_test.sh` (lines 1–16 and the tail). Not executed here.
