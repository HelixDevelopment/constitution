# cm_git_hooks_source_dir.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the condition is](#what-the-condition-is)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
The `CM-GIT-HOOKS-SOURCE-DIR` gate for **§11.4.75** ("Mechanical Enforcement Without Exception"). Its sibling
`CM-GIT-HOOKS-INSTALL-SCRIPT` proves the installer exists; this gate proves the hook SOURCE the installer
wires is real — present, tracked, non-empty and parse-clean. A hook that cannot parse fails at install or at
invocation time and silently disables the seam it exists to enforce, which is the "mechanical enforcement in
name only" failure the anchor forbids.

## What the condition is
For the declared hooks source directory (`--hooks-dir`, default `scripts/hooks`):

1. the directory EXISTS;
2. it holds at least one **tracked** file (`git ls-files`) — an untracked hooks dir means a fresh clone
   receives no hook body at all;
3. every tracked file in it is **non-empty**;
4. every tracked `*.sh` hook body **parses** (`bash -n`).

## Prerequisites
`bash`, `git`, `mktemp`. Run from inside the repository (or pass `--root`).

## Usage examples
```bash
# live tree, default hooks dir
bash scripts/gates/cm_git_hooks_source_dir.sh

# a consumer project whose hooks live elsewhere
bash scripts/gates/cm_git_hooks_source_dir.sh --root /path/to/project --hooks-dir ci/hooks
```
Verdict lines: `VERDICT: PASS` (0), `VERDICT: FAIL` (1), `VERDICT: SKIP` (3), or a BLIND refusal (2) that
prints **no** verdict line — a BLIND is not a verdict.

## Edge cases
| Case | Result |
| --- | --- |
| hooks dir absent | FAIL `reason=ABSENT` |
| hooks dir present but untracked | FAIL `reason=UNTRACKED` |
| zero-length file in the dir | FAIL `reason=EMPTY` |
| hook body rejected by `bash -n` | FAIL `reason=UNPARSABLE` |
| tracked dir with no `*.sh` body | SKIP (exit 3) — nothing to install, never a PASS |
| not a git work-tree | BLIND (exit 2), no verdict line |
| `git ls-files` blind / `bash -n` blind | BLIND (exit 2) via the control needles |

## Internal behaviour
Three control needles run **before** any verdict and use the same instruments the real check uses
(§11.4.201(7)(b), §11.4.273): the tracked-file reader must see a known-tracked file; `bash -n` must REJECT a
script that cannot parse *and* ACCEPT one that parses cleanly. Any needle failure exits 2 — a blind instrument
is never read as "no problems found". Every problem is reported per file with a `reason=` code, then a
`SUMMARY` line, then exactly one verdict.

## Honest boundary (§11.4.6)
Proves the hook SOURCE is present, tracked, non-empty and parse-clean. It does **not** prove any hook is
installed in a live `core.hooksPath`, that a hook's logic is correct, or that it fires — those stay with the
install script (`CM-GIT-HOOKS-INSTALL-SCRIPT`) and each hook's own paired test.

## Related
- `Constitution.md` §11.4.75, §11.4.201, §11.4.273
- `scripts/gates/cm_git_hooks_source_dir_mutation_test.sh` — paired §1.1 mutation test (8 sub-cases)
- `config/constitution_rules_sweep.tsv` — §11.4.32 sweep row

## Last verified
2026-12-07 — live tree `PASS`; paired mutation test `PASS` (8 sub-cases, including a planted syntax-error hook,
an untracked hooks dir, a zero-length body, the honest SKIP and the BLIND path).
