# cm_installer_script_modes_mutation_test.sh — the §1.1 proof that the INDEX mode decides, not the working tree

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:22:00Z |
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

The paired mutation for `cm_installer_script_modes.sh` (`CM-INSTALLER-SCRIPT-MODES`, §11.4.30 /
§11.4.234). The gate asserts every scoped shebang script is recorded executable (`100755`) **in the
index** — a script that is only `chmod +x` locally ships non-executable to every clone.

Fixtures are scratch git repositories built by the test itself; the real repository is never touched.

| Fixture | State | Gate code |
| --- | --- | --- |
| golden | every scoped shebang script `100755`, plus a shebang-less fragment at `0644` | `0` PASS |
| `F1` | an **untracked** scoped script at `0644` | `1` FAIL |
| `F2` | a **tracked** scoped script recorded `100644` (working tree `0755` — only the index counts) | `1` FAIL |
| `F3` | nothing in scope | `2` BLIND |
| `F4` | golden-FALSE: only the shebang-less fragment is `0644` | `0` PASS |
| `F5` | hook-chmod scope: a `scripts/*.sh` direct child at `0644` | `1` FAIL |

`F2` is the case that makes the rule real: `ls -l` says executable and the index says otherwise. `F4`
is the false-positive guard — a fragment with no shebang is not a script, and demanding `0755` of it
would be an over-refusal.

Three gate mutants are applied to a scratch copy and must not PASS the golden-bad fixture `F1`:

- `K1` the shebang test removed;
- `K2` the index mode ignored (worktree `-x` only);
- `K3` the untracked branch always PASS.

## Prerequisites

`bash`, `git`, `mktemp -d`. Clears the caller's repository-locating git variables first
(`CL_GIT_SCRUB_VARS`), so a fixture repo is never confused with the caller's.

## Usage examples

```bash
bash scripts/gates/cm_installer_script_modes_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-INSTALLER-SCRIPT-MODES classifies every fixture and kills every mutant` |
| `1` | a misclassification or a survivor |
| `2` | environment error |

House convention including `2`; `mutant … SURVIVED (f1 rc=<n>, f2 rc=<n>)` prints both fixture
codes so a survivor is attributable.

## What a FAIL means, and the top three causes

1. **`K2` survived** — the gate reads the working-tree mode only. Every developer whose `chmod +x`
   never reached the index believes the script ships executable.
2. **`F3` classified PASS** — nothing in scope is being reported as clean. An empty scope is BLIND,
   never a pass (§11.4.201(6)).
3. **`F4` FAILed** — a shebang-less fragment is being demanded executable, which over-refuses and
   makes the gate noisy enough to disable.

## Related scripts

- `scripts/gates/cm_installer_script_modes.sh` — the gate.
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`, `cm_installer_truncation_safe_mutation_test.sh`, `cm_installer_snippets_consistent_mutation_test.sh` — the installer family.
- `Constitution.md` §1.1, §11.4.30, §11.4.234, §11.4.201(6).

## Last verified

2026-12-05T04:22:00Z — read directly from `scripts/gates/cm_installer_script_modes_mutation_test.sh`
(lines 1–25 and the mutant tail). Not executed here.
