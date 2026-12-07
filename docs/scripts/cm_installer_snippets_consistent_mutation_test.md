# cm_installer_snippets_consistent_mutation_test.sh — the §1.1 proof that every published install snippet is the same canonical one

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:23:00Z |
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

The paired mutation for `cm_installer_snippets_consistent.sh`
(`CM-INSTALLER-SNIPPETS-CONSISTENT`, §11.4.257 / §11.4.234). The gate asserts that every install
snippet the project publishes — in the installer output **and** in documents under a docs root —
carries the same canonical upstream URL and the same form.

Golden: the real installer PASSES, and it PASSES again with a docs root holding only canonical URLs
plus a **web (non-raw) link** — because a human-facing link is not a snippet.

Four mutants on scratch copies (the real file is never touched), each of which MUST FAIL (`1`):

| Id | Mutation |
| --- | --- |
| `M1` | one upstream URL altered |
| `M2` | the snippet format changed to a `sh` pipe form |
| `M3` | a duplicate snippet line inserted into `hi_print_snippets()` |
| `M4` | a doc carrying a non-canonical raw URL |

`M3` is the interesting one mechanically: `awk` inserts a line right after the
`hi_print_snippets() {` opening, so the mutant is a real behavioural change inside the function rather
than a text substitution — and a duplicate snippet is a genuine defect because two different commands
in one paste block is how a wrong URL gets copied.

## Prerequisites

`bash`, `awk`, `sed`, `mktemp -d`, and the installer. The docs-root fixtures are built in the same
temp dir.

## Usage examples

```bash
bash scripts/gates/cm_installer_snippets_consistent_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-INSTALLER-SNIPPETS-CONSISTENT kills every mutant` |
| `1` | a survivor |
| `2` | environment error |

House convention. Each `expect "<label>" <want-rc> …` line names the case, so a survivor reads as the
mutant that escaped rather than a bare count.

## What a FAIL means, and the top three causes

1. **`M1` or `M4` survived** — a non-canonical upstream URL is published. Users paste it, and the
   failure is silent until an install breaks — the classic documentation bluff.
2. **`M2` survived** — a differently-formed snippet (`| sh` versus the canonical form) is accepted, so
   two incompatible install instructions coexist in the same docs set.
3. **`M3` survived** — duplicate snippets are tolerated, meaning the function can print two commands
   and nobody notices which one is real.

## Related scripts

- `scripts/gates/cm_installer_snippets_consistent.sh` — the gate.
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`, `cm_installer_script_modes_mutation_test.sh`, `cm_installer_truncation_safe_mutation_test.sh` — the installer family.
- `Constitution.md` §1.1, §11.4.257, §11.4.234, §11.4.212.

## Last verified

2026-12-05T04:23:00Z — read directly from
`scripts/gates/cm_installer_snippets_consistent_mutation_test.sh` (lines 1–14 and the tail). Not
executed here.
