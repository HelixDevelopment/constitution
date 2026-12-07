# con044_oracle_basis_line_claim_live.sh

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

A **LIVE regression guard** for CON-044. The `CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT`
gate once carried a claim about the `# basis:` annotation — "is defined in no anchor,
guide or doc" — that its own guide refuted, alongside stale superproject counts.

The defect is a property of the **deployed gate's own printed output**, not of any
source text, so this guard runs the gate **as a process** and reads what it prints
(`--help`). It never greps the gate's source: the same bytes read as ordinary prose
either way, and only a live run says whether the self-falsifying sentence is still
being emitted.

## Prerequisites

- `bash` 4.3+, `mktemp`, `grep`.
- `scripts/lib/safe_rm.sh` — the cleanup station is removed through `safe_rm_rf`
  (§11.4.287); its absence is an environment refusal (exit 2), never a PASS.
- An artifact path. The default is this repository's own
  `scripts/gates/cm_oracle_strategy_named_and_independent.sh`; the CON-044 custody
  pair passes the **deployed** bytes instead.

## Usage examples

```bash
# against this repository's own gate
bash scripts/custody/guards/con044_oracle_basis_line_claim_live.sh

# against the artifact a live deployment target installed
bash scripts/custody/guards/con044_oracle_basis_line_claim_live.sh \
    --artifact /tmp/custody-deploy-044/scripts/gates/cm_oracle_strategy_named_and_independent.sh

# the pre-fix artifact must FAIL (the guard's RED polarity)
bash scripts/custody/guards/con044_oracle_basis_line_claim_live.sh \
    --artifact <(git show a3f75277^:scripts/gates/cm_oracle_strategy_named_and_independent.sh)
```

## Assertions

One `<case-id> PASS|FAIL <detail>` line per assertion, then a `VERDICT: PASS|FAIL`:

| Case | What it observes |
| --- | --- |
| A1 | The deployed gate's help states the `# basis:` line is **deliberately NOT enforced** and names CON-044 — the honest replacement statement. |
| A2 | The self-falsifying sentence ("defined in no anchor, guide or doc") is **not** printed. |
| A3 | **Positive control needle** (§11.4.201(7)(b)): the anchor reference §11.4.245 is present in the captured help, so the capture is genuinely reading the gate's text. |
| A4 | **Degeneracy guard**: the captured help is at least 100 lines, not a truncated fragment. |

## Edge cases

- **Artifact absent or unreadable** → `VERDICT: FAIL …` on stderr/stdout and exit 2
  (a refusal, never a PASS).
- **The gate prints no help text at all** → exit 2. The observation cannot be made,
  so no verdict is issued either way.
- **`scripts/lib/safe_rm.sh` missing** → exit 2; the station could not be cleaned up
  safely and §11.4.287 forbids an unguarded recursive delete.
- **Unknown argument** → exit 2 with a usage line.

## Internal behaviour

The guard captures `bash "$ARTIFACT" --help` into a single `mktemp` station and
matches against the captured text. The artifact is never modified and nothing is
written outside the station. Because the gate under test sources
`scripts/gates/lib/gate_env_override.sh` at load, a deployed copy needs that
`lib/` mirrored beside it — the check is a load-time dependency, not a text test.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every live observation passed. |
| 1 | An observation failed — the deployed gate still carries the defect. |
| 2 | Environment or usage error (artifact absent/unreadable, help unprintable, delete helper missing). Never a PASS. |

## Related scripts

- `scripts/gates/cm_oracle_strategy_named_and_independent.sh` — the gate under test;
  its `# basis:` block is the text this guard observes.
- `scripts/custody/record_custody_pairs.sh` — records the custody pair at the
  `runtime` evidence class using this guard's verdict signature.
- `scripts/custody/probes/live_artifact_target.py` — the live deployment target that
  supplies the deployed artifact bytes.
- `docs/scripts/con044_oracle_basis_line_claim_live.md` — this guide (§11.4.18).

## Cross-references

CON-044 (fix landed in `a3f75277`); §11.4.115(F) (machine-written verdicts),
§11.4.50 (determinism — every verdict line carries its case id so signatures can be
compared across iterations), §11.4.289(D) (the identity of what answered),
§11.4.292 (reproduce first), §11.4.273/§11.4.201(7)(b) (control needle),
§11.4.201(1) (false-positive refusal), §11.4.287 (guarded delete).

**Last verified:** 2026-12-06 — `bash scripts/custody/guards/con044_oracle_basis_line_claim_live.sh`
prints `VERDICT: PASS` (A1–A4 all PASS) on this repository's own gate.
