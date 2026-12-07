# cm_constitution_extensions_auto_wired.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:56:39Z |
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
Implements **CM-CONSTITUTION-EXTENSIONS-AUTO-WIRED** (§11.4.228(D), with §11.4.177): every
detected agent platform's skill surface exposes each constitution skill **by reference**. A copy
in a platform directory, a dangling symlink, or a missing entry is a FAIL — a copy is where
provenance drifts silently.

## Prerequisites
`bash`, `find`, `readlink`. A `<root>/skills/` source tree with `SKILL.md` files and at least
one platform skills directory (`.claude/skills`, `.opencode/skills`, …).

## Usage examples
```bash
scripts/gates/cm_constitution_extensions_auto_wired.sh
scripts/gates/cm_constitution_extensions_auto_wired.sh --root /path/to/project
```
Exit codes: `0` PASS, `1` FAIL, `3` SKIP (no constitution skills dir / no skills / no platform
skills dir detected).

## Edge cases
- No detected platform → `SKIP no_platform_skills_dir_detected` (honest latent binding, §11.4.96).
- An absolute symlink and a relative symlink are equally valid: comparison is by resolved target.
- A real directory at the platform path is reported `COPY-NOT-REFERENCE` even if its content is
  identical — provenance, not content, is the asserted condition.
- Wiring debt found at landing: `skills/tiered-code-retrieval` was unwired on both platforms; the
  symlinks were added (the condition was fixed, the gate was not weakened).

## Internal behaviour
Enumerates `<root>/skills/*/` containing `SKILL.md`, detects platform `skills/` dirs, then for each
pair checks existence, symlink-ness, dangling-ness and resolved-target equality.

## Related scripts
`scripts/gates/cm_constitution_extensions_auto_wired_mutation_test.sh` (paired §1.1 test),
`scripts/post_update_hook.sh` STEP 2, `scripts/skill_activation/skill_activate.sh`.

## Last verified date
2026-12-06 — gate PASS (24 skills wired by reference across `.claude` and `.opencode`);
mutation test 6 passed / 0 failed.
