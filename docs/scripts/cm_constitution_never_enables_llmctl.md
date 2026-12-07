# cm_constitution_never_enables_llmctl.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-CONSTITUTION-NEVER-ENABLES-LLMCTL` gate for **§11.4.291(G)**. Constitution automation may `llmctl
start` after a fitting placement verdict and `llmctl stop` what it started once it releases the last lease —
but it **never enables** a model. `enable` / `disable`, creating or enabling a boot unit, and an evicting
`llmctl switch` are **operator-only** choices; a governed repository script that runs one has silently promoted
a convenience call into standing host policy the operator never agreed to.

The gate scans the repository's **tracked** shell scripts and service units for three forbidden classes:

| Class | Pattern |
| --- | --- |
| `enable-class` | `llmctl enable …`, `llmctl disable …` |
| `boot-unit-class` | `systemctl [--user] enable …` on a line that also names `llmctl` |
| `eviction-class` | `llmctl switch …` |

Sanctioned calls — `start`, `stop`, `capacity`, `plan`, `validate`, `status`, `require-validated` — are
deliberately **not** matched: a check that refused the anchor's own required on-demand path would be a
§11.4.201(1) FAIL-bluff of its own.

## Prerequisites
- `bash`, `git`, `awk`, `grep`.
- The project root must be a git work-tree: only **tracked** files are SHIPPED automation, and an uncommitted
  scratch script is out of scope by design.

## Usage examples
```bash
scripts/gates/cm_constitution_never_enables_llmctl.sh              # this repository
scripts/gates/cm_constitution_never_enables_llmctl.sh --root /path/to/project --verbose
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | PASS — no tracked script or unit contains a forbidden invocation |
| 1 | FAIL — at least one forbidden invocation, each cited with `file:line` and class |
| 2 | BLIND — unusable root, not a git work-tree, or a control needle failed |
| 3 | SKIP — the repository tracks no shell script or service unit (an empty corpus is not a clean one) |

## Edge cases
- **Comments are carriers, not executions** (§11.4.201(7)(a)): a line whose first non-space character is `#`
  is skipped, so documenting "do NOT run `llmctl enable`" is not a violation. A line that really runs the
  command and merely contains a `#` later is still caught.
- **The gate and its own mutation test necessarily contain the literals they search for**, so both are excluded
  by exact repository-relative path — a *declared* exclusion, never a silent skip.
- **`systemctl --user enable llmctl@vision.service`** matches `boot-unit-class`; an unrelated
  `systemctl --user enable other.service` does not, because the line must also name `llmctl`.
- **Self-needle both ways:** before reporting, the matcher must (a) see a planted `llmctl enable vision` and
  (b) NOT fire on a commented mention nor on the sanctioned `llmctl start`. A matcher that fails either
  direction is BLIND, because it would then either miss real violations or refuse correct automation.

## Internal behaviour
1. Resolve the root, require a git work-tree.
2. Positive + negative control needles (§11.4.273).
3. Enumerate `git ls-files -- '*.sh' '*.service'`, excluding this gate and its mutation test.
4. Classify each file with an `awk` scanner that strips leading whitespace, skips comments, and matches the
   three classes in priority order.
5. Summary + `VERDICT:` line.

## Honest boundary
A text scan, not a sandbox. An invocation assembled at run time (`eval` of a decoded string, a variable command
word) is not seen; a Python/Go `subprocess` call is caught only when it names the literal. It also cannot see an
operator's own shell history, or a host-level unit that no repository ships. §11.4.201(7)(c): the path is part
of the instrument, and this instrument is a tripwire over **shipped automation only** — never a proof that
nothing on the host enables llmctl.

## Related scripts
- `cm_constitution_never_enables_llmctl_mutation_test.sh` — paired §1.1 mutation test (8 sub-cases).
- `scripts/gates/cm_covenant_114_291_propagation.sh` — the §11.4.291 propagation gate.
- `docs/scripts/cm_payg_default_cheap_tier.md` — the sibling cost/tier guard for metered aliases (§11.4.301).

## Last verified date
2026-12-07 — gate PASS on this repository (1855 tracked shell scripts / units scanned, 0 forbidden
invocations); mutation test 8/8 sub-cases as required.
