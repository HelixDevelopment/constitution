# con018_codegraph_guard_variable_subcommand_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:06:47Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Assertions](#assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)

## Overview

A **LIVE regression guard** for CON-018. `scripts/codegraph/codegraph_guard.sh`
carries a mask rule that recognises `codegraph … || true` as an offender, but it
saw only a **bare-word** subcommand — so the undecidable form
`codegraph "$OP" . || true` slipped past it completely (review r1 F-CG3).

The defect is a property of the **real scanner's decision on real fixture bytes**,
never of the source text. This guard therefore builds a fixture tree, runs the
**deployed** guard as a process, and reads its own exit status and report.

## Prerequisites

- `bash` 4.3+, `python3` (the artifact's own scanner dependency), `mktemp`,
  `grep`.
- `scripts/lib/safe_rm.sh` — the fixture station is removed through `safe_rm_rf`
  (§11.4.287); its absence is an environment refusal (exit 2).
- The artifact under test. Default: this repository's own
  `scripts/codegraph/codegraph_guard.sh`; the custody pair passes the deployed bytes.

## Usage examples

```bash
# against this repository's own scanner
bash scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh

# against the deployed bytes installed by the live target
bash scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh \
    --artifact /tmp/custody-deploy-018/scripts/codegraph/codegraph_guard.sh

# the pre-fix artifact must FAIL (the guard's RED polarity)
bash scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh \
    --artifact <(git show ff5f6e16^:scripts/codegraph/codegraph_guard.sh)
```

## Assertions

One `<case-id> PASS|FAIL <detail>` line per assertion, then a `VERDICT: PASS|FAIL`:

| Case | What it observes |
| --- | --- |
| A1 | The item's fix: the **variable**-subcommand form is reported at its real line (`scripts/maskvar.sh:3`). |
| A2 | **Positive control needle**: the *same* scanner still reports a bare-word masked failure (`scripts/maskbare.sh:2`). A zero on A1 alone could not be distinguished from a blind scan; this needle proves the instrument sees. |
| A3 | **Negative control**: a file whose text merely *mentions* the launcher inside a quoted message stays a carrier, never an offender — no false positive. |
| A4 | A clean file is not flagged **and** the run is not `GUARD BLIND` (it really scanned files). |
| A5 | The exit status agrees with the report: an offender set means exit 1. |

## Edge cases

- **Artifact absent or unreadable** → exit 2, a refusal, never a PASS.
- **`python3` missing** → exit 2. The scanner cannot run, so no verdict is possible.
- **`scripts/lib/safe_rm.sh` missing** → exit 2 (§11.4.287).
- **Unknown argument** → exit 2 with a usage line.

## Internal behaviour

The guard lays out one `mktemp` fixture tree containing both the offending and the
carrier/clean fixtures, runs `bash "$ARTIFACT"` over it, and matches the artifact's
own report lines. Nothing is inferred from source text; the artifact is never
modified. Every verdict-bearing line carries its own case id so the harness can
compare verdict signatures across iterations (§11.4.50).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every live observation passed. |
| 1 | An observation failed — the deployed scanner still misses the variable form, or over-reports a carrier. |
| 2 | Environment or usage error. Never a PASS. |

## Related scripts

- `scripts/codegraph/codegraph_guard.sh` — the scanner under test; `MASK_CMD_VAR`
  is the rule this guard observes.
- `scripts/custody/probes/live_artifact_target.py` — supplies the deployed bytes.
- `scripts/custody/record_custody_pairs.sh` — records the custody pair at the
  `runtime` evidence class.

## Cross-references

CON-018 (review r1 F-CG3; fix landed in `ff5f6e16`, so `ff5f6e16^` holds the
artifact this guard never passed); §11.4.201(7)(b) and §11.4.273 (mandatory positive
and negative needles), §11.4.201(1) (a carrier must never fail the scan),
§11.4.115(F)/§11.4.50 (machine-written, deterministic verdicts), §11.4.292
(reproduce first), §11.4.287 (guarded delete).

**Last verified:** 2026-12-06 — `bash scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh`
prints `VERDICT: PASS` (A1–A5 all PASS) on this repository's own scanner.
