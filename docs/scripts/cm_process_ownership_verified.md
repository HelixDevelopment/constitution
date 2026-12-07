# cm_process_ownership_verified.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-PROCESS-OWNERSHIP-VERIFIED` keeps the RB-02 footgun fixed. §11.4.196(D) records the FACT:
a host-budget guard using a bare `pgrep -f` "false-REFUSED EVERY §11.4.187 spawn on a host with
ZERO real builds", because a live worker's prompt merely quoted the pattern. The remedy is to
identify a resource by its ACTUAL command line read from `/proc/<pid>/cmdline` and exclude the
carrier/engine/self classes. That remedy lives in one file proved by one test, so a refactor can
delete either half while the footgun's signature stays invisible — a green run on an idle host.

## Prerequisites
`bash`, `python3`, `mktemp`; `scripts/multitrack/multitrack_host_budget.sh`, its
`test_multitrack_host_budget_rb02_pgrep.sh`, and the guard set `scripts/hooks/guard-*`.

## Usage
```bash
bash scripts/gates/cm_process_ownership_verified.sh [--repo DIR] [--quiet]
```
Exit `0` PASS, `1` FAIL (each unmet clause printed), `2` BLIND.

## What it does NOT check
C4 is a per-FILE pairing, not a per-call-site proof: a file that reads cmdline in one branch
and decides on a bare count in another passes. The per-call-site half is the RB-02 test's job, and
the anchor's conservative unreadable-cmdline rule is a property of the code C1/C2 locate. The gate
states this rather than implying full coverage.

## Edge cases
* Renaming `cmdline` with a `_RENAMED` suffix would still contain the needle — the paired suite
  renames past it (`cmdxline`), because a mutation that leaves the needle is a §11.4.273
  instrument error, not a passing test.
* C1 and C2 are INDEPENDENT assertions about the same file: deleting one leaves the other firing,
  so the single-site mutant still FAILs and the two-site mutant is what proves the pair
  load-bearing.
* A missing or non-executable RB-02 test FAILs: the fix would ship unproven (§11.4.115(F)).
* A newly added guard that counts bare `pgrep` hits FAILs — new decision guards inherit the
  discipline.

## Internal behaviour
One embedded Python comparator, shared by the real run and the needle (the needle evaluates
clause C4 only, over a scratch guard set, and also asserts the comparator does NOT flag a
`/proc`-reading guard — the false-positive guard). Read-only.

## Related
`scripts/multitrack/multitrack_host_budget.sh`,
`scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh`, `scripts/lib/critical_blocker_gate.sh`.
Paired suite: `cm_process_ownership_verified_mutation_test.sh`.

## Last verified
2026-12-08 — `PASS` on this tree (decision guard resolves identities from `/proc`, excludes
carriers, RB-02 test runnable, 8 guard files with no bare-pgrep decision; needle PASS in both
polarities); paired suite 10/10.
