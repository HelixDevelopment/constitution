# fc_timer_selftest_mutations.sh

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

`fc_timer_selftest_mutations.sh` is the paired §1.1 mutation runner for `timing/fc_timer.sh` and its
self-test `fc_timer_selftest.sh` (spec 004-fast-dev-cycles, T048 restart round 1). It exists to prove the
self-test is **load-bearing**: for every mutant it re-introduces one real defect into a *copy* of
`fc_timer.sh`, runs the **unmodified** self-test against that copy via `FC_TIMER_SELFTEST_LIB`, and demands
that the self-test both exit non-zero **and** print a `FAIL` line naming the expected assertion. A mutant
killed for an unrelated reason does not count as caught.

The catalogue is a record of review history, not a synthetic set: the reviewer's own mutants `M1..M6`
adopted verbatim in intent, the fixer's `MX1..MX3` for the new exit-flush code, the round-5
`FA*`/`FU1`/`FD1`/`FE*`/`FB*` rows for the opt-in signal flush and `fc_timer_run`, `F1G`/`FU2`/`R11`/`R12`
for the final bounded review, and the round-4 reviewer survivors `R13`/`R18` adopted verbatim.

## Prerequisites

- `bash`, `python3` (used for exact-anchor text replacement), and `mktemp -d`.
- `fc_timer.sh` and `fc_timer_selftest.sh` **next to this file**. No network, no repository writes: every
  mutant lives in a `mktemp` directory removed by an `EXIT` trap.
- No `FC_TIMER_REPO_ROOT` override. The runner deliberately does **not** export it, because the self-test's
  default-resolution assertion must exercise the library's own layout-aware resolution; an override makes
  that assertion test the override instead.

## Usage examples

```bash
# full catalogue: control run first, then every mutant
bash scripts/fastcycle/timing/fc_timer_selftest_mutations.sh
```

```bash
# targeted verification of one fix's paired mutations, without waiting out the whole catalogue
FC_TIMER_MUTATIONS_ONLY="RR1 FA2" bash scripts/fastcycle/timing/fc_timer_selftest_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every mutant killed **for the expected reason** — the self-test is proven load-bearing. |
| `1` | A mutant survived, or was killed but did not report the expected `FAIL` line. Also the control-run failure: the unmutated library failing through the mutation path means the runner is blind. |
| `2` | Setup error: `fc_timer.sh`/`fc_timer_selftest.sh` not found beside the runner, `python3` absent, or `mktemp -d` failed. |

Codes `3` and `4` from the C-001 house table are **not emitted**: this is a mutation harness, not a
result-emitting tool, so it has no `BLIND` and no self-test-failed state of its own. Note the polarity of
code 1 — it means "the guard is weak", never "a finding in the product".

## Internal behaviour

- **Control needle first.** The unmutated library is run through the *same* path before any mutant; it must
  PASS. A runner that kills everything proves nothing (§11.4.273), so a failing control aborts with `1`
  rather than reporting a clean sweep.
- **Mutations are literal source text.** Every anchor is single-quoted literal `fc_timer.sh` source with its
  own `$` expansions preserved — never expanded in the runner. The file carries a targeted
  `# shellcheck disable=SC2016` for exactly these anchors (29 flagged lines verified).
- **Two assertions per mutant.** Exit non-zero *and* a `FAIL` line containing the expected substring. The
  expected substring is the second argument of `mutate`, so "died for the wrong reason" is a distinct
  failure verdict from "survived".
- **Git-environment hermeticity.** The runner clears fourteen `GIT_*` repository-locating variables
  (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, …) before computing `ROOT` with
  `git rev-parse --show-toplevel`, so an ambient `GIT_DIR` from a caller cannot redirect the root.
- **Root is the canon itself** (three levels up), not one level above it (`CON-583`).

## Edge cases

- **`FC_TIMER_MUTATIONS_ONLY`** narrows the catalogue but never skips the control run. A typo'd id runs
  nothing and still passes on the control alone — that is a silent narrowing, so pass real ids.
- **No anchor found** for a mutation means the library text drifted; the anchor could not be applied and the
  run cannot claim the mutant was tested.
- **Every mutant copy is disposable**; a mutation never touches the real `fc_timer.sh`.
- **Not covered:** the runner does not assert *which* mutant a `FAIL` line belongs to beyond the substring
  match, so a self-test that emitted its whole expected-substring list unconditionally would satisfy it.

## Related scripts

- `fc_timer_selftest.sh` — the self-test this runner mutates; it is the same mechanism's target half.
- `fc_timer.sh` — the library whose defects the catalogue re-introduces.
- `scripts/fastcycle/lib/triple_harness.sh` — the generic fixture runner used by *other* fastcycle tools;
  ruled out here because it invokes tools by CLI-arg and hardcodes golden-bad at exit `1`.
