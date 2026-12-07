# validate_bridge_mutation_test.sh — paired §1.1 mutation for `validate_bridge.sh` check 6

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:12:09Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Proves that check 6 of `validate_bridge.sh` (*"superb check passes on constitution files"*) is a real
gate and not decoration. The obligation is stated in the task it comes from: *uninstall L4 → the
validator MUST report it, not keep passing.* A check that cannot fail is not a check.

The suite is built from three roles, deliberately separated:

- **GOLDEN-GOOD** — `superb` genuinely registered and enabled (a simulated "L4 installed" state): the
  check must PASS.
- **M1 (the mutation)** — the *same* sandbox with `superb` removed from the registration state: check
  6 must FAIL.
- **NEGATIVE CONTROL** — the mutation must not flip any other check (2, 3, 4, 7). This is the part
  that makes the proof meaningful: a gate that fails on *any* state change would also "catch" M1,
  but for the wrong reason, and would equally misreport an unrelated regression as an L4 one.

## Prerequisites

`bash`, a fake `specify` binary written by the suite itself, and `mktemp -d`. No network, no real
`.specify/` tree, no host mutation.

## Usage examples

```bash
bash scripts/extensions/validate_bridge_mutation_test.sh
bash scripts/extensions/validate_bridge_mutation_test.sh --quiet
```

Exit `0` when golden-good passes, M1 flips check 6, and the control checks stay put; `1` when any of
those three does not hold; `2` when the sandbox itself cannot be built.

## Edge cases

**Three cases guard the INSTRUMENT, not the extensions.** Beyond the paired §1.1 mutation on check 6,
the suite pins three measurement defects found on 2026-12-05, each observed RED before it was fixed:

- `DEFAULT-ROOT` — run with no `--root` from a foreign cwd, the validator must resolve to a root that
truly holds a project (VCS plus project scaffolding). Before the fix it resolved to the workspace
directory holding the repository and printed a confident `0/7` against nothing.
- `check-8 DEPTH` — a running `rpc-server` planted at the real vendored path
(`…/llama.cpp/build/bin/`, seven components deep) must make check 8 PASS. Before the fix the
`-maxdepth 6` search could not reach it and the check reported "not running" for a live binary.
- `SKILL INTEGRITY` — a skill directory whose `SKILL.md` does not resolve is a broken skill: offered to
an agent, unable to load. The sandbox half plants a dangling link and requires it to be reported; the
real half requires every existing skill directory in this repo to resolve. This one was found by
walking into it (see below), not by inspection.

All three are false nulls or false greens: a measurement that cannot see reported as a finding, or a
capability reported present while its loader is broken.

**The whole mutation runs inside a `mktemp -d` sandbox with a fake `specify`.** Nothing in the real
`.specify/` is uninstalled, which is what makes the mutation safe to run on a developer machine and
in CI. The fake binary answers `extension list` and the registration-state queries check 6 consults.

**An end-to-end run against the real repo root is included as well.** It shows the honest 4/7 result
this validator produces at the canon root on the measured host (checks 2–5 PASS; 6 superb, 7 the LLM
gateway and 8 the llama.cpp RPC backend are genuinely absent), so a reader can see the sandboxed proof
and the live
score side by side. When the real root has no `.specify/` that leg reports the environment reason and
does not silently count as a pass.

**A surviving mutation is a finding about check 6, not about this test.** If M1 does not flip check
6, the failure message names check 6 as the party at fault, so the fix lands in the right file.

## Internal behaviour

Each case builds a fresh fixture directory with a `specify` stub on `PATH` and a registration state
the case controls, runs `validate_bridge.sh --report-file …` (or the full CLI when the case needs
it), and reads the per-check verdicts out of the produced `validate_report.json` rather than off the
narration. Mutating memory is confined to the fixture: M1 rewrites only the fixture's registration
state, then the same assertions re-run against the unchanged validator.

## Related scripts

`validate_bridge.sh` (the artifact under mutation) · `probe_bridge_layers.sh` (the layer report the
fixtures imitate) · `bridge_supply_chain_check.sh` (why L4 is the layer whose absence must be
visible).

## Last verified

2026-12-05.
