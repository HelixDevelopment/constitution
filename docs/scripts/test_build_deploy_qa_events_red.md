# test_build_deploy_qa_events_red.sh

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

`test_build_deploy_qa_events_red.sh` is the T022 RED test (SpecKit-004 "fast-dev-cycles", Phase 3 / User Story
1; plan.md T-A08; FR-001, SC-001). It proves four things before any T-A08/T040 implementation exists.

- **(A)** TODAY `docs/build/resources/builds.tsv` build rows carry **only** a resource-sampler lifecycle status
  (written by `scripts/build_resource_monitor.sh`) and **no** build/QA "verdict" field at all — confirmed against
  the **real, currently-tracked project file**, not a fixture (§11.4.6: measured, not assumed).
- **(B) golden-bad** — a row whose "verdict" was naively copied from its sampler `status` **must be refused**.
  `KILLED` describes the resource-monitor **PROCESS** having been killed alongside the containerized build
  (`scripts/build_containerized.sh`'s `EXIT/INT/TERM/HUP` trap `_build_res_emergency_stop`, lines ~400–415),
  never whether the built artifact passed any check.
- **(C) golden** — a build event and a flash/deploy event sharing **one artifact fingerprint** join into a
  single verdict+deploy record.
- **(D) negative-control** (added for the mandatory C-005 self-validation triple) — a row whose sampler was
  `KILLED` but whose verdict field is genuinely, separately valid must **NOT** be refused, proving the
  golden-bad check targets the **INVALID VERDICT VALUE**, never merely "was the sampler killed".

## Prerequisites

- POSIX `sh`, `python3`.
- The real `docs/build/resources/builds.tsv` (the (A) half reads the tracked file, not a fixture).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_build_deploy_qa_events_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All four parts held (`[ "$FAIL" -eq 0 ] && exit 0`). |
| `1` | At least one part diverged (`exit 1` fallthrough). |

Only `0`/`1`; no `77` skip path, so an absent `builds.tsv` fails rather than skipping.

## Internal behaviour

- **The (B)/(D) pair is the whole design.** A naive rule "refuse a row whose sampler was KILLED" satisfies (B)
  and fails (D); a rule "accept anything with a verdict field" satisfies (D) and fails (B). Only a rule that
  reads the **verdict value's semantics** passes both — that is what the negative control exists to force.
- **`KILLED` is a resource-monitor lifecycle state, not a build outcome.** The header states the concrete
  mechanism: `_build_res_emergency_stop` runs on `EXIT/INT/TERM/HUP` and writes the sampler status, so
  `KILLED` means the monitor process was terminated alongside the build. Reading it as "the artifact failed" is
  the category error the file guards.
- **The fingerprint join in (C) is the positive capability**: a build event and a flash/deploy event tied by one
  artifact fingerprint become a single record, which is what a verdict document would need to be auditable.
- **A "T027 MUTATION CORRECTION" note records a §11.4.6 correction**: the dispatch instructions named the
  mutation "default a missing stage to 0" as *the* T027 mutation for this area, but verifying against
  `specs/004-fast-dev-cycles/tasks.md` line 109 and plan.md's T-A08 "Protecting tests" line showed that mutation
  belongs to T-A09 / `cycle/cycle_report.py`'s own RED test. The correction is recorded in-file rather than
  silently applied.

## Edge cases

- **The (A) half asserts a negative about the real tracked file**, so it flips to FAIL the moment T-A08 lands a
  verdict field — the intended RED → GREEN transition.
- **A portability/env-override hazard**: `test_baseline_replay_red.sh` documents the same class of problem (a
  naive "file is absent" check reading as PASS); here the risk is the reverse — the (A) assertion is only
  meaningful while the real TSV exists.
- **`KILLED` with a valid verdict** is the negative control's exact shape, and is the case a reviewer is most
  likely to "fix" by widening the refusal.
- **Not covered:** the sampler itself (`build_resource_monitor.sh`) and the containerized build trap
  (`build_containerized.sh`); both are referenced as the mechanism source, not exercised.

## Related scripts

- `scripts/build_resource_monitor.sh` — writes the sampler status `KILLED` that (B) must not confuse with a
  verdict.
- `scripts/build_containerized.sh` (`_build_res_emergency_stop`) — the trap that produces `KILLED`.
- `scripts/fastcycle/cycle/cycle_report.py` — the tool whose own mutation ("default a missing stage to 0") the
  in-file correction reassigns away from T027.
