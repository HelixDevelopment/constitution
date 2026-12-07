# cm_jev_detection_mutation_test.sh — the §1.1 proof that `CM-JEV-DETECTION` catches a fabricated detection record

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Why this is behavioural, not textual (§11.4.115(F))](#why-this-is-behavioural-not-textual-114115f)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`cm_jev_detection.sh` asserts that the Jev decision layer's `jev-detection.json` is a
*measurement*, not a claim: every endpoint it names must answer, and every tool it cites
(`llmctl`, `claude_toolkit`) must exist at the recorded path. The defect it guards is
§11.4.279/E — a project that reports the decision layer as "detected" on the strength of a
hand-written file.

This mutation test fabricates exactly that file and requires the gate to refuse it. It builds
a record claiming **two reachable endpoints plus submodule provenance**, inside a sandbox
where neither checkout exists and no endpoint answers, and re-runs the gate against it. The
gate MUST fail — otherwise "detected" costs nothing to assert and the rule is decorative.

It also runs the gate GREEN on the genuine fixture **first**. That ordering is the whole
§1.1 discriminator: a mutation test on an already-red baseline proves nothing, so a setup
failure exits `2` and is reported as a setup failure rather than as a successful mutation.

## Prerequisites

- `scripts/gates/fixtures/jev/` — the genuine `evidence/jev-detection.json` and the two probe
  stubs `bin/jev-probe-ok.sh` / `bin/jev-probe-fail.sh`.
- `jq`, `python3`, `mktemp`; an absent one is `CANNOT-DETERMINE` (`rc 2`), never a pass and
  never a false RED.
- **Hermetic by construction.** The script `unset`s the caller's repository-locating git
  variables (the `CL_GIT_SCRUB_VARS` list from `scripts/lib/constitution_layout.sh`, checked by
  `scripts/validation/git_env_class_census.py`) and `unset`s `TYPESAFE_API_KEY`,
  `OPENROUTER_API_KEY`, `LLMCTL_API_KEY`. An operator key in the caller's environment must
  never decide a fixture verdict.

## Usage examples

```bash
bash scripts/gates/cm_jev_detection_mutation_test.sh
```

No arguments, no flags. `HELIX_TEST_MODE=1` is exported by the script itself — the guarded
overrides in `scripts/lib/gate_env_override.sh` need that switch, and setting it externally
would defeat the guard.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate GREEN on the genuine fixture AND refusing on the fabricated one |
| `1` | the mutation SURVIVED — the gate passed a fabricated record |
| `2` | cannot determine: a required tool is missing, or the gate was not GREEN on the genuine fixture (setup failure) |

The house `0/1/2` convention, with `2` doing double duty for "missing tool" and "baseline was
not green". Both are *cannot-determine*, never evidence either way — but note that a `2` from a
broken fixture is indistinguishable from a `2` from a missing `jq` unless you read the message.

## What a FAIL means, and the top three causes

1. **`MUTATION SURVIVED: gate passed on a fabricated detection record`** — the gate believes
   the file. Fix: the probe replay and the provenance-path check must both run before the file
   is trusted. A detection record is only as good as the probe that produced it.
2. **`SETUP FAILURE: gate not GREEN on genuine fixture`** (exit `2`) — the fixtures or the
   probe stub drifted from the gate's expected shape. This is not a mutation success; read the
   gate log the test cats.
3. **The gate silently used the caller's `llmctl`.** Round-6 finding `R5-11`: no leg may fall
   back to the `PATH` `llmctl`, because on an operator host that is the *real* one and its
   `decide status` would make the fixture verdict depend on the machine. Every leg here names
   an `llmctl` that does not exist via `JEV_LLMCTL_BIN`; `tests/jev/test_no_real_tools.sh N3`
   is the proof that the fallback is gone. If that regresses, this test starts passing on
   records it should refuse.

## Why this is behavioural, not textual (§11.4.115(F))

Nothing in this test deletes a string the gate greps for. It writes a *plausible record* into
a sandbox where the world it describes is absent, and asks the gate to decide. The gate
notices because it probes, not because a literal vanished.

## Related scripts

- `scripts/gates/cm_jev_detection.sh` — the gate.
- `tests/jev/test_detection_gate_blind_without_llmctl.sh` — the BLIND half; `cm_gate_env_reads_allowlisted_mutation_test.sh` mutant `F4` proves it bites.
- `scripts/gates/cm_jev_wiring_mutation_test.sh`, `cm_jev_bootstrap_idempotent_mutation_test.sh` — the sibling §1.1 pairs for the rest of the layer.
- `Constitution.md` §11.4.279, §11.4.277, §11.4.201(1), §11.4.115(F).

## Last verified

2026-12-05T03:14:00Z — read directly from `scripts/gates/cm_jev_detection_mutation_test.sh`
(lines 1–50). Not executed here.
