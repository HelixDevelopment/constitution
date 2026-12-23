# test_tool_deferral_red.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T23:14:06Z |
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

T107 (SpecKit-004, User Story 4 / Phase E) RED test for T116's §11.4.272 tool/skill **deferral manifest**.
tasks.md T107's line: *"RED test … (every deferred capability stays listed and activatable per §11.4.272(B);
golden-bad: a deferral making a capability unlistable FAILs)"*; plan.md T-E04; SC-005.

T-E04 measures per-turn definition tokens and defers rarely-used capabilities *"through §11.4.272's
prune-to-core mechanism"* — explicitly **no new mechanism**. T116 is the implementation task that writes
`config/fastcycle/deferral.yaml` and applies it; T107 (this file) is its protecting test, authored and observed
RED before T116 exists.

The mechanism it reuses (constitution §11.4.251 / §11.4.274 — reuse, never reimplement) is
`constitution/scripts/skill_activation/{skill_activate.sh, skill_activation_lib.sh}`, which already implements
§11.4.272 in full: a manifest declares `core:` (always active) and `sources:` (pool dirs); anything not core is
on-demand; `list` always shows the WHOLE catalogue (clause B discoverability); `activate NAME` hot-loads it
(clause E); `prune`/`session-init` demote non-core **without deleting anything** (clause H). Its own 20-case
anti-bluff suite, `test_skill_activation.sh`, is untouched by this test. This file does not invent a second
engine — it drives that real one against scratch projects and, separately, reads the real live project
read-only.

## Prerequisites

- `bash`, `python3`, `constitution/scripts/skill_activation/` (both files), and its own suite for reference.
- Scratch project trees are created per case; the live project is only read.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_tool_deferral_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held. |
| `77` | Honest SKIP: every artefact-free check passed and at least one consumer-data section was skipped (not a full PASS). |
| `1` | Any case failed (including the golden-bad "deferral made a capability unlistable"). |
| `2` | Setup failure. |
| `130` / `143` | The `INT` / `TERM` traps fired: children reaped, temp dir removed, conventional status. |

The `SUMMARY pass=N fail=M total=N` line is the machine-readable result. Exit `77` = honest per-section SKIP (see below); no `4`.

## Internal behaviour

- **Scope choice, fixed here before T116 exists (§11.4.6):** T-E04's title is *"Tool, skill and MCP definition
  audit and deferral"*, but T107's own task line and its cited §11.4.272(B) are **SKILL-specific**. That
  narrowing is recorded as this file's own decision, binding on T116 unless T116 records an explicit,
  evidenced deviation — the same practice `test_core_ondemand_red.sh` used for the identical situation.
- The golden-bad case builds a deferral that removes a capability from the listing entirely and requires the
  assertion to FAIL on it — because §11.4.272(B) is discoverability, not just inactivity, a manifest that hides
  something has violated the clause it claims to implement.
- Cases drive `list`, `activate` and `prune`/`session-init` on scratch manifests, so the real project's
  activation state is never mutated.

## Edge cases

- The deferral manifest does not exist yet, so the RED state is "the manifest is absent", not "the manifest is
  wrong" — the two are different failures with the same status unless the banner is read.
- The live-project read is read-only; a concurrently running skill-activation session could change what it sees
  mid-run. That race is not guarded.
- Because §11.4.272's engine is shared, a change to `skill_activation_lib.sh` can fail this suite while
  `test_skill_activation.sh` stays green (different manifests), which is intentional but confusing at first
  glance.

## Related scripts

- `scripts/skill_activation/skill_activate.sh`, `skill_activation_lib.sh` — the reused engine.
- `test_skill_activation.sh` — the engine's own 20-case suite, untouched by this test.
- `test_token_stability_red.sh`, `test_tier_routing_red.sh` — the sibling Phase E suites.
- `config/fastcycle/deferral.yaml` — the manifest T116 writes (absent at RED).

## Honest SKIP while the implementation is absent

While `config/fastcycle/deferral.yaml` is absent under the resolved ROOT, only Sections 1 and 4 (the deferral.yaml checks) are skipped, one
`SKIP-SECTION:` line each (reason `topology_unsupported`, the code of `lib/consumer_section.sh`; tracked placeholder
`CON-PENDING-T119-T116-IMPL`, triage `CON-PENDING-TRIAGE-B2`), through `lib/consumer_section.sh`. Every other
section still runs and a failure there is a FAIL; with no failure the exit is **77**, which `run_all.sh` reports as
SKIP (not a PASS). The test prints the resolved ROOT. An artefact that is empty, unreadable, a dangling symlink, or
present under the canon repository root but not under ROOT is a **FAIL**, never a SKIP. The real after-check does judge the file: a deferral naming an unlistable capability FAILs.
The paired proof is [test_skip_t119_t116_mutation](test_skip_t119_t116_mutation.md).
