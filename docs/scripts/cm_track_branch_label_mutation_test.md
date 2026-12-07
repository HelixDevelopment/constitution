# cm_track_branch_label_mutation_test.sh — the §1.1 proof that a format-only label hook fails, because alias validation is the load-bearing half

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:15:00Z |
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

The paired mutation for `cm_track_branch_label.sh` (`CM-TRACK-BRANCH-LABEL`, §11.4.182). The gate asserts
the label hook **validates the alias field**, not merely the label format.

The mutation targets exactly that split: a **format-only stub hook** that checks the label's shape but
skips the alias check — the precise PRE-FIX behaviour, where a stale `claude4` label was allowed while the
live alias was `claude3`.

| Case | Fixture | Required |
| --- | --- | --- |
| 1 `CLEAN` | the REAL shipped hook + labeler + doc | PASS |
| 2a `MUTATION` | the format-only stub hook (checks FORMAT, skips the alias check) | FAIL, on `ALIAS-VALIDATION` — the WRONG alias is not blocked |
| 2b `RESTORED` | re-run CLEAN | PASS again — proves the FAIL was the mutation, not a leaked side-effect |
| 3 `DOC-MISSING` | `--doc` pointed at a non-existent path | FAIL, on `DOC` |
| 4 `PARSE-BROKEN` | a hook copy with an unbalanced quote | FAIL, on `PARSEABILITY` |

`2b` is the discipline that makes `2a` attributable: without a restore, a hook that left a temp file
behind would produce the same FAIL on every later run and the mutation would look permanently "caught".

## Prerequisites

`bash`, the sibling gate, the real hook, the labeler and the doc it defaults to. Creates and removes a temp
fixture dir under `$TMPDIR` (trap-cleaned). No network, no commit, no mutation of the real
hook/labeler/doc. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_track_branch_label_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case produced the expected PASS/FAIL verdict |
| `1` | at least one sub-case produced the wrong verdict — bluff, or false alarm |
| `2` | environment error — gate, hook or labeler missing |

## What a FAIL means, and the top three causes

1. **`2a` passed** — the format-only hook satisfies the gate. Alias validation is then unenforced, and a
   label can name an alias that is not driving the session — the §11.4.182 correctness defect this rule
   exists for.
2. **`2b` failed** — the CLEAN run does not pass after the restore, so the mutation run's FAIL is
   unattributable (a leaked side-effect).
3. **`4` passed** — a hook with an unbalanced quote is accepted, so a hook that cannot even parse is
   reported as validating.

## Related scripts

- `scripts/gates/cm_track_branch_label.sh` — the gate.
- `scripts/multitrack/track_branch_label.sh`, `scripts/multitrack/install_agent_label_defs.sh` — the labeler and installer.
- `scripts/gates/cm_agent_type_label_mutation_test.sh` — the wider §11.4.182 surface (generator, installer, hook).
- `Constitution.md` §1.1, §11.4.182, §11.4.108, §11.4.67.

## Last verified

2026-12-05T05:15:00Z — read directly from `scripts/gates/cm_track_branch_label_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
