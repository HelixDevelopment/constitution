# con118_persistent_launch_user_bus_live

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it asserts](#what-it-asserts)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

`scripts/custody/guards/con118_persistent_launch_user_bus_live.sh` — live guard / driver script

Part of the custody / multi-track tooling that produces machine-written
evidence for §11.4.146(D3) status custody and §11.4.187 multi-track
orchestration.

## Prerequisites

- `bash` 4+
- Whatever live target the script probes (a device, the user systemd bus, a
  process, or a fixture root); the script's own header names exactly what it
  requires and how it reports an absent target.

## Usage

```bash
bash scripts/custody/guards/con118_persistent_launch_user_bus_live.sh
```

The script's in-source header documents its arguments, environment variables and
output artefact; this guide does not restate them, so the two cannot drift.

## What it asserts

A live guard prints one line per assertion and a final `VERDICT: PASS|FAIL`, and
exits non-zero on failure. Its evidence is captured to the path named in the
item's `Reproduction:` record.

## Edge cases

- **An absent target is a SKIP with a reason, never a PASS** (§11.4.3). A guard
  that silently passes when its subject is missing is a false pass.
- A guard must be observed FAILING on the broken artifact before its PASS is
  trusted (§11.4.115(F)); an unobserved guard is unvalidated instrumentation.

## Internal behaviour

See the in-source `# Purpose / Usage / Outputs / Side-effects` block at the top
of `scripts/custody/guards/con118_persistent_launch_user_bus_live.sh`. Documentation authority for behaviour is the script; this guide covers
intent and usage.

## Related scripts

- `scripts/custody/custody_sweep.py` — the §11.4.146(D3) Seam B sweep that
  consumes guard evidence
- `scripts/custody/record_custody_pairs.sh` — records verdict pairs
- `docs/research/tui_glitch_root_cause.md` — the host-pressure context these
  guards run under

## Cross-references

§11.4.146(D3) (status custody), §11.4.115(F) (machine-written verdicts),
§11.4.3 (SKIP-with-reason), §11.4.201 (a guard must assert the real condition).

## Last verified

2026-12-06 — guide added in the §11.4.18 documentation-debt remediation.
