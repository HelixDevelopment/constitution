# cm_submodule_pin_not_downgraded_mutation_test.sh — the §1.1 proof with eleven review rounds, parallel mutant jobs and a site-table census

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T11:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Two parts](#two-parts)
  - [Eleven rounds of reviewer mutants, adopted verbatim](#eleven-rounds-of-reviewer-mutants-adopted-verbatim)
  - [The date-skew rule](#the-date-skew-rule)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Sharding (MUT_SHARD) and run time](#sharding-mut_shard-and-run-time)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_submodule_pin_not_downgraded.sh`
(`CM-SUBMODULE-PIN-NOT-DOWNGRADED`) — a submodule pin may not move backwards. This is by far the most
heavily reviewed mutation test in `scripts/gates/`, and its structure is worth understanding before you
change either file.

### Two parts

- **Part 1 — fixtures against the gate.** `GATE_UNDER_TEST` overrides the gate path, which is how an
  *older* gate is shown RED. When it is set, Part 2 is **skipped**, because the mutant `sed` expressions
  are written against the current gate — an important detail: re-running Part 2 against an old gate would
  score meaningless survivors.
- **Part 2 — mutants of a scratch gate copy.** Each must change the verdict vector (be killed). The
  mutants run in **parallel**, `MUT_JOBS` at a time (default: `hc_jobs` of the host, capped at 8, 1 job when the library says not even one fits, exit 2 when it cannot measure memory), each in its own temp dir. `MUT_ONLY=<regex>`
  restricts Part 2 to matching mutant names for diagnosis only — **a full proof runs all of them.**

### Eleven rounds of reviewer mutants, adopted verbatim

The header is a chronology, and each round added killers for real defects:

| Round | What it added |
| --- | --- |
| 2 | reviewer mutants `RM1`–`RM5` |
| 3 | `RV1`, `RV3`–`RV7` |
| 4 | `RM8`–`RM14` with killer fixtures `K1`–`K14` |
| 5 | mutants for `M-1`, `M-2`, `N-4`; reviewer mutants `NM1`–`NM9` with killers `KNM1`–`KNM6`, `KNM9` |
| 6 | one mutant per remaining guard of the gate's class inventory (`inventory()`) |
| 8 | the round-7 reviewer probes adopted verbatim (`cm_submodule_pin_not_downgraded_probes/`); the "UNCONFIRMED-equivalent" category **retired** because its three claims were false; member mutants **generated** below the inventory's granularity |
| 9 | GNU `date` pinned first on `PATH` with the host's other `date` as the alternative — the real vector and every equivalence claim must hold under **both**; four false claims withdrawn; `RV8-01/02` adopted; the generator covers test bodies holding `]` and `[[ ]]` compares |
| 10 | every date/number compare gets a **boundary pair** from one table (`EXPBND`, `HORBND`, `DAYSBND`, `PFXBND`, `ITEMBND`, `LEVBND`); `strip()` fixtures use **all 29** python `isspace()` characters, not only `Zs`; three off-by-one mutants pair the new boundaries; every exact SHA equality gets a generated near-miss set |
| 11 | a **SITE TABLE** (`cm_submodule_pin_not_downgraded_sites.tsv`) with one row per exact-compare and character-set site, found by a **control-needled census** (`cm_submodule_pin_not_downgraded_sites.py`); the static site lint refuses a site without a row, a row without a site, and a data row without a near-miss fixture key |

Round 11 is the structural answer to "fixtures chosen per reported site": the sites are **enumerated by a
census**, so a new exact-compare cannot be added without a row and a fixture.

### The date-skew rule

Every date fixture is computed **inside the job that uses it**. A job that runs on a different date than
the real vector is **INCONCLUSIVE and re-run, never killed** — and a `date`-skew self-test proves the
detection works. That is the right call: killing a mutant because the clock moved would be a false
positive, but *passing* it would be a false negative.

## Prerequisites

`bash`, `python3`, `git`, `sed`, `cmp`, GNU `date` (and the host's alternative `date` for the round-9
cross-check), `mktemp -d`. Clears the caller's repository-locating git variables first
(`CL_GIT_SCRUB_VARS`). Each job's fixture tree is deleted once its result is written.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh
MUT_JOBS=6 bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh
bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_shard_1of6.sh          # 1/6 of the mutants (the full-suite rows)
MUT_SHARD=2/6 bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh
MUT_ONLY='^K0' bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh   # diagnosis only
```

## Sharding (MUT_SHARD) and run time

One process classifies about 576 mutants, each of about 200 gate runs (a gate run is process-creation bound: about 300
`execve`, 18 of them `git`), and measured runs of the un-sharded proof did not finish: 14400 s with 3 jobs (rc 124), and a run
with 8 jobs was stopped at 15100 s with 498 mutants launched (one process for all names is an extrapolated 9 h or more; the earlier "4 to 8 h" is withdrawn). The runner's maximum
per unit is 14400 s, so the proof is split into six shards, `MUT_SHARD=k/6`, run by the wrappers
`cm_submodule_pin_not_downgraded_mutation_shard_<k>of6.sh`. Every shard runs Part 1 and Part 3 in full (about 5 to 6 minutes of Part 1)
and 1/6 of Part 2. A mutant runs in the shard of the root of its connected group, so no cross-mutant check is split:
the dynamic lints judge the rows a shard owns and refuse a row split over shards. The partition is proved without running a mutant by
`tests/gates/test_pin_mutation_shards.sh` and `cm_submodule_pin_not_downgraded_shards.py check 6` (578 names, 351 groups, per shard
118, 100, 93, 93, 95, 79). `MUT_SHARD` and `MUT_ONLY` are exclusive. An unset `MUT_SHARD` is the whole proof in one process (not run by
the full suite). Measured: shard 1 (118 of 578 names, the largest) took 7009 s with 8 jobs at host load 8 to 33 (rc 0); shards 2 to 6 are NOT
measured, their rows in `config/full_suite_unit_timeouts.tsv` are proportional estimates and say so (evidence:
`docs/qa/slow_mutation_tests_2026_12_24/shard_runs.txt`). The 3600 s per shard target is missed: about 56 s per name needs about 12
shards for it (`N` is a parameter; open item). The earlier projection "4 h" in the code comment was wrong; one process for all
names would be 9 h or more (extrapolated).

**Scratch volume.** Part 2 writes and deletes many small git repositories. Measured on this host with the same 9 jobs, 3 at a time:
1932 s with `TMPDIR` on the rotating work volume (busier host) against 713 s on tmpfs. A RAM-backed or SSD `TMPDIR` is a cheap
speed-up (about 128 MiB per job, deleted when its result is written); it does not change any verdict. The runner's own per-unit
scratch follows `FULL_SUITE_TMPDIR`, else `TMPDIR`.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | proof holds — every mutant changed the verdict vector |
| `1` | a misclassified case, a survivor, or a hook failure |
| `2` | environment error |

The per-job verdicts are one of `killed` / `survived` / `inconclusive`; only `survived` counts as failure,
and `inconclusive` is re-run.

## What a FAIL means, and the top three causes

1. **A survivor in the `K*`/`KNM*` killer set** — a guard the site table says exists is not load-bearing.
   Fix the gate, then re-run the full proof (not `MUT_ONLY`).
2. **The site lint refused** — a site without a row, a row without a site, or a data row without a
   near-miss fixture key. The census must be re-run and the table extended deliberately.
3. **A hook end-to-end assertion failed** — the terminal block asserts the hook's behaviour
   (`p1`/`p2`/`p3`/`pkept`/`lr` plus a `SKIP` line in the log); a failure there means the wiring, not the
   gate's matching, is wrong.

## Related scripts

- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate; the `.tsv` inventories, members, sites and confusables files beside it; `_members.py` and `_sites.py` generators.
- `scripts/gates/cm_helix_deps_ref_matches_gitlink_mutation_test.sh`, `cm_gitlink_on_remote_mutation_test.sh` — the neighbouring submodule-pin pairs.
- `Constitution.md` §1.1, §11.4.31, §11.4.233(G), §11.4.276.

## Last verified

2026-12-24: sharding added (see above; shard timings in the evidence directory). Earlier text 2026-12-05T05:09:00Z — read directly from
`scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` (lines 1–30 and the tail). Not executed here.
