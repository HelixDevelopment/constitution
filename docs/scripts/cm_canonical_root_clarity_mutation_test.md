# cm_canonical_root_clarity_mutation_test.sh — the §1.1 proof that a structure change, not a deleted string, fails the inheritance-direction gate

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:11:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The false-positive guards](#the-false-positive-guards)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_canonical_root_clarity.sh` (`CM-CANONICAL-ROOT-CLARITY`, §11.4.35). The
gate asserts the inheritance direction: the constitution submodule's `Constitution.md` /
`CLAUDE.md` / `AGENTS.md` are the **canonical root**, and a consumer's files are the ones that carry
the pointer — never the reverse.

Six mutations, and every one of them **adds or restructures** rather than deleting a greppable
string, which is the §11.4.115(F) discipline:

| Id | Mutation | Why a string-matching gate would miss it |
| --- | --- | --- |
| `M1` | ADD a live `## INHERITED FROM` heading to a canonical-root file | nothing deleted; the canonical root now declares itself a downstream consumer |
| `M2` | ADD a live `@constitution/...` import pointer to a canonical-root file | the second pointer form §11.4.35(a) names |
| `M3` | MOVE the consumer's pointer from live text **into a fenced code block** | the literal is still present **byte-for-byte**; only its structure changed from a live pointer to a carrier |
| `M4` | REMOVE one canonical file | invariant (b) |
| `M5` | ADD a live `@submodules/constitution/...` import (the standard-layout form) | nothing deleted |
| `M6` | standard layout with the consumer root **derived** (no `--consumer-root`); the pointer demoted to a fence | proves the gate audits the real consumer (`<root>`, not `<root>/submodules`) |

`M3` is the sharpest case and the header says so: a string-deletion tautology cannot express it. A
substring-matching gate passes, a structure-matching gate must refuse.

## The false-positive guards

| Case | Requirement |
| --- | --- |
| `G1` | a correct fixture whose canonical `CLAUDE.md` carries the pointer text **inside a fence** must PASS — that is the real corpus's own shape |
| `G2` | the gate must refuse **BLIND** (exit `2`) rather than report a false absence when its control needle cannot see |
| `G4` | a correct **standard-layout** tree (`<root>/submodules/constitution`, consumer root derived, pointer `@submodules/constitution/CLAUDE.md`) must PASS |

`G4` also rules out the failure mode `M6` probes: a gate that derived the wrong consumer root would
refuse `M6` for the wrong reason, and `G4` proves the same tree passes when correct.

## Prerequisites

`bash`, the gate, and a writable `${TMPDIR:-/tmp}`. Fixtures are built under a temp dir; the real tree
is only read.

## Usage examples

```bash
bash scripts/gates/cm_canonical_root_clarity_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META: PASS` — refuses every planted violation and refuses no correct fixture |
| `1` | `META: FAIL` — at least one sub-case produced the wrong verdict |
| `2` | environment error — the gate script is missing |

House convention including `2`. Round-11 reviewer cases are also present: a consumer with **no**
declaration must FAIL whatever its shape.

## What a FAIL means, and the top three causes

1. **`M3` passed** — the gate is matching substrings, so a pointer inside a fence counts as a live
   pointer. Every consumed project then looks like it declares the inheritance it merely documents.
2. **`G1` or `G4` failed** — the gate refuses the real corpus's own shape. That is a FAIL-bluff and it
   will be disabled rather than fixed.
3. **`G2` returned `0`** — the control needle went blind and the gate reported a confident absence.

## Related scripts

- `scripts/gates/cm_canonical_root_clarity.sh` — the gate.
- `scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh` — the sibling decoupling proof for the same canonical layer.
- `Constitution.md` §1.1, §11.4.35, §11.4.115(F), §11.4.201(1).

## Last verified

2026-12-05T04:11:00Z — read directly from `scripts/gates/cm_canonical_root_clarity_mutation_test.sh`
(lines 1–70 and the tail). Not executed here.
