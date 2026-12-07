# cm_multitrack_engine_in_constitution_mutation_test.sh — the §1.1 proof across presence, decoupling and parseability, including the python-vs-shell trap

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:48:00Z |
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

The paired mutation for `cm_multitrack_engine_in_constitution.sh`
(`CM-MULTITRACK-ENGINE-IN-CONSTITUTION`, §11.4.187). The gate carries three invariants —
**presence**, **decoupling** and **parseability** — and this pair exercises each, plus the gate's
narrow self-referential-comment exemption.

| Case | Fixture | Required |
| --- | --- | --- |
| `1a` | CLEAN generic scripts, including a comment that self-documents "no atmosphere literal here" (exercises the exemption) | PASS |
| `1b` | too few scripts (below `--min-scripts`) | PRESENCE FAIL |
| `2a` | a **non-comment** code line embedding a track-mount+basename coupling literal | DECOUPLING FAIL |
| `2b` | a comment-only "atmosphere" mention (mirroring the real `multitrack_bootstrap.sh:107`) | PASS — the exemption fires correctly |
| `3` | an unbalanced quote | PARSEABILITY FAIL |
| `4a` | a python-declaring script whose content is valid python but **invalid shell** — the exact shape of `agent_label_frontmatter_check.py` (`MODELS = ("sonnet", "opus")`) | PASS |
| `4b` | a python-declaring script with a python syntax error | FAIL — the python parse is a real parse |
| `4c` | a **bash**-declaring script carrying that same python-only content | still FAIL (the python rule did not relax the bash rule), and likewise `#!/bin/sh` |
| `4d` | `#!/usr/bin/env -S python3 -I` (env options) | read as python; a python-declaring script on a host with **no** `python3` FAILs — fail closed, never a silent skip |
| `5` | COMPILE-stage errors `ast.parse` accepts but `python3` refuses before running a line (top-level `return`/`break`/`continue`/`yield`/`await`, bad `nonlocal`, global-after-use, misplaced `from __future__`, `def f(a, a)`) | FAIL with exit `1`; each fixture carries a control needle (ast accepts, compile rejects) |
| `6` | env options that take an ARGUMENT (`-u X`, `-C X`, `-P X`, `--unset X`, `--chdir X`) | skipped before the interpreter word; the python match is exactly `python` / `pythonN` / `pythonN.M` — not `python3-config`, not `pythonista`, not a `# python` comment on a `#!/bin/sh` line |
| `7` | a `PYTHONPATH` `sitecustomize` and a planted `ast.py` in the working directory | never executed, each with a control needle proving the vector works on this host |
| `8` | `TMPDIR` unusable | exit `2`, not a crash — an exit 2 or a crash is **not** a correct FAIL |

`4a`/`4c` are the trap that this gate was RED on before it learned the distinction: `sh -n` was being
demanded of a declared-python script, so a correct file failed. `5` is the follow-on: `ast.parse` is a
*parse*, and the gate had to reach for `compile()` to see errors that occur before a single line runs.
Case `7` is the injection surface — a scanner that executes code from the directory it scans is a
supply-chain defect in the scanner.

## Prerequisites

`bash`, `python3` (and a deliberate absence of it for `4d`), `mktemp -d`, and the gate. Temp fixtures
only; the real tree is never mutated.

## Usage examples

```bash
bash scripts/gates/cm_multitrack_engine_in_constitution_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved as required |
| `1` | a case did not — the `❌ META FAIL` line names it |
| `2` | used *by the gate* for the unusable-`TMPDIR` case; a crash is not an acceptable substitute for either code |

Case `9` mutants are checked with a survivor message: `❌ META FAIL: 9 mutant <label> SURVIVED (<fn> is
not load-bearing for it)`.

## What a FAIL means, and the top three causes

1. **`4a` failed** — the gate demands shell syntax of a python script again, so a correct engine file is
   refused. That is a §11.4.201(1) FAIL-bluff and it blocked real work once already.
2. **`2b` failed** — the comment exemption over-fires, so a self-documenting comment is read as a
   coupling literal. The opposite (`2a` passing) means a real literal in code is invisible.
3. **`7` failed** — the scanner executed `sitecustomize` or a planted `ast.py`. Treat that as a
   supply-chain defect in the gate itself, not a test flake.

## Related scripts

- `scripts/gates/cm_multitrack_engine_in_constitution.sh` — the gate.
- `scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh` — the sibling decoupling proof for the constitution layer.
- `scripts/multitrack/` — the engine scripts the fixtures model.
- `Constitution.md` §1.1, §11.4.187, §11.4.28(B), §11.4.67, §11.4.201(1).

## Last verified

2026-12-05T04:48:00Z — read directly from
`scripts/gates/cm_multitrack_engine_in_constitution_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
