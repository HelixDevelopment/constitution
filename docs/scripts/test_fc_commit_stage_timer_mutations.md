# test_fc_commit_stage_timer_mutations.sh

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

The paired §1.1 mutation runner for `test_fc_commit_stage_timer_red.sh` (T048 restart round-1). It is the
**mutations variant** of that suite: the same mechanism (mutate the subject, run the unmodified test, require a
named failure), two files. Neither is meaningful alone — the suite proves the instrumentation works, this file
proves the suite would notice if it stopped working.

Each mutation re-introduces **one real defect** into a **COPY** of `scripts/commit_all.sh` and runs the
**UNMODIFIED** test against that copy. The catalogue is a who's-who of the reviewer's findings:

- **MA / MB / MG** — the reviewer's three, "verbatim in intent": every stage frame stripped; a detached push writing
  no per-remote rows; and a timer path that rewrites `COMMIT_MESSAGE` + stages a marker file. These are exactly the
  three that the *pre-rewrite* suite left GREEN, which is why they lead the catalogue.
- The **fixer's own**, one per new fix: exit flush, env leak, source-only suppression, dry-run network read-back,
  aggregate-rc push result.
- The **round-3 reviewer's CN1..CN4**, "verbatim in intent": child exit flush, `ls-remote` bound, `UNKNOWN` tip, tips
  on a failed push.

The accept criterion is stricter than "the mutant fails":

> requires a non-zero exit **AND** a `"NOT ok"` line naming the expected scenario: **a mutant killed for an unrelated
> reason does not count**.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- `scripts/commit_all.sh` (the mutation subject) and `test_fc_commit_stage_timer_red.sh` beside this file. A missing
  either is `FATAL` with `exit 2`; a missing `python3` likewise.
- `fc_require_consumer "$CA"` gating: the mutated input is a **consumer-root** script, so on canon alone the whole run
  is an honest **SKIP** naming the effective path (`exit 77`) — while a missing *canon* test file stays the FATAL
  above. That asymmetry is deliberate and documented (CON-093).
- **Time**: ~2 minutes **per mutant**, because the full hermetic test runs once per mutant. The header says to run it
  in the background (§11.4.89).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_commit_stage_timer_mutations.sh
```

```bash
# run only two mutants
FC_CST_MUTANTS="MA MG" bash scripts/fastcycle/tests/test_fc_commit_stage_timer_mutations.sh
```

`FC_CST_MUTANTS` is the single documented environment variable (space-separated mutant ids).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== COMMIT STAGE TIMER MUTATIONS: ALL KILLED ===` — every mutant killed **for the right reason**. |
| `1` | `=== COMMIT STAGE TIMER MUTATIONS: SURVIVORS ABOVE ===` — a survivor, or a *wrong-reason* kill. |
| `2` | **Setup error**: `FATAL: commit_all.sh / test not found`, or `FATAL: python3 required`. |
| `77` | **SKIP** via `fc_require_consumer` on canon alone — the consumer-root script is absent. |

Points that matter:

- **`2` here is a setup error, not C-001's usage/config row** — but it lands on the same number, which is fine because
  both mean "the run did not measure anything". The distinction is in the `FATAL:` prefix.
- **`1` conflates two different failures**: a survivor (the guard is a bluff) and a wrong-reason kill (the guard fails,
  but not for the reason it claims). Both are failures; only the per-mutant stdout distinguishes them.
- The tail is `exit "$fail"` where `fail` is a literal `1`, so no other status leaks.
- `FC_CST_MUTANTS` narrowing means a green run proves only the named mutants were killed — the output does not list
  the excluded ids.

## Internal behaviour

- Copies `scripts/commit_all.sh` to a temp path, applies **one literal-text** substitution whose anchor is the real
  source text, and runs the whole red test with `FC_COMMIT_STAGE_COMMIT_ALL` pointed at the copy. The test then
  rebuilds its own hermetic scratch project around the mutant.
- **Anchors are literal source text of `commit_all.sh` and are never expanded here** — `shellcheck disable=SC2016` is
  set file-wide with that reason, because the anchors contain `$VAR` sequences that must stay literal.
- The kill criterion is a **matched expected scenario string**, which is what makes "wrong-reason kill" detectable: a
  mutant that trips an earlier control needle still exits non-zero but names a different scenario, and is counted a
  failure.
- The `git-env-hermetic` prelude runs first, so the mutant's own git operations cannot be redirected by an enclosing
  hook's `GIT_DIR`.
- Every run writes only under `mktemp`; the live tree, its remotes and `qa-results/` are never touched.

## Edge cases

- **Cost is the dominant constraint.** One full hermetic test per mutant at ~2 min each means a full run is a
  background job, not an interactive check; the header says so explicitly.
- **Anchor drift is a maintenance tax with a specific signature**: a mutation whose anchor no longer matches cannot be
  applied, and the header does not describe a distinct status for that case — `UNCONFIRMED:` whether it reports as a
  survivor or as a setup error.
- **Killing a mutant via an unrelated control needle is the exact failure this file is built to reject**, yet the
  harness can only compare strings it was told to expect. A mutant that happens to trip an earlier needle with the
  *same* text would pass unnoticed.
- **Not covered:** mutations of the timer library itself (`fc_timer.sh`) — only `commit_all.sh` is mutated, so a
  broken timer with correct call sites is outside this file's reach.
- **Consumer-root dependence**: on canon alone this file SKIPs, so a CI job that only checks the constitution submodule
  learns nothing from it.

## Related scripts

- `test_fc_commit_stage_timer_red.sh` — the suite this file mutates against; its `FC_COMMIT_STAGE_COMMIT_ALL` override
  exists for exactly this runner.
- `scripts/commit_all.sh` — the mutation subject.
- `test_fastcycle_r6_mutations.sh` — the larger sibling harness for the same T048 restart effort; it adds reviewer
  mutants verbatim and has the `MAX_NEST` host-safety fence.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the gate behind the `77` skip.
