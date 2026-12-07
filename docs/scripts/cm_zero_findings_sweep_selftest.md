# cm_zero_findings_sweep_selftest.sh — the seam that stops a broken sweep being believed

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:05:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Proof it can fail (a gate that cannot fail is decoration)](#proof-it-can-fail-a-gate-that-cannot-fail-is-decoration)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [A mutation that nearly fooled this gate's own author](#a-mutation-that-nearly-fooled-this-gates-own-author)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

Runs `scripts/audit/zero_findings_sweep.sh --selftest` and FAILS if the sweep
cannot distinguish a clean tree from a dirty one.

**Why this exists (root cause, measured 2026-12-06).** An agent rewrote the
sweep's `danger_zone` detector. The result was syntactically valid (`bash -n`
passed), exited 2 with **zero findings** and an `Is a directory` runtime error,
and after a partial restore ran but failed its own `--selftest`
(`negative_control expected 0 findings, got 9`). **Nothing caught it.**

Every number in this project — `CODE_TOTAL`, `gap`, `weak_spot`, `danger_zone`,
the monotone ratchet, the release readout — is computed by that one script. A
broken sweep does not fail loudly; it reports a **smaller** number, which reads
as progress. Zero findings is the most dangerous output it can produce because it
looks like success.

The selftest existed, was correct, and **no seam ran it**. A check that runs only
when a human remembers is the §11.4.205 "a hook nobody wired" defect. This gate
is that seam.

Stated as a principle: the instrument measuring the project was editable by the
process it measures, with no integrity gate on the edit — the §11.4.240
producer=verifier collapse at the measurement layer.

## Prerequisites

- `bash` 4+
- `scripts/audit/zero_findings_sweep.sh` present and syntactically valid

## Usage

```bash
bash scripts/gates/cm_zero_findings_sweep_selftest.sh
bash scripts/gates/cm_zero_findings_sweep_selftest.sh --root /path/to/repo
```

Registered in `config/constitution_rules_sweep.tsv`, so the §11.4.32
post-constitution-pull sweep runs it automatically.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **PASS** — the sweep distinguishes clean from dirty |
| `1` | **FAIL** — the sweep is broken; do NOT trust any number it prints |
| `2` | **BLIND** — sweep absent, unparsable, timed out, or printed no recognisable verdict |

BLIND is deliberately not PASS. An absent measurement surface is strictly worse
than a failing one, and silence is never success (§11.4.201(6)).

## Proof it can fail (a gate that cannot fail is decoration)

| Case | Result |
| --- | --- |
| real sweep | `EXIT=0` `VERDICT: PASS` — "the sweep distinguishes clean from dirty (golden-good, golden-bad, negative control all behaved)" |
| sweep with `selftest() { return 1;` | `EXIT=1` `VERDICT: FAIL` |
| sweep absent (`--root` on an empty dir) | `EXIT=2` `VERDICT: BLIND` |

## Edge cases

- **A selftest that exits 0 but prints nothing recognisable is BLIND**, not PASS.
- **A 300s timeout is BLIND**, not FAIL — a timed-out instrument proved nothing.
- **`bash -n` is checked first**: an unparsable sweep FAILs with the first three
  syntax-error lines quoted, so the reason is diagnosable rather than a bare status.
- On FAIL the gate quotes the sweep's own diagnostics (`golden_bad`,
  `negative_control`, `expected`) — a bare non-zero exit is not diagnosable
  (§11.4.6).

## Internal behaviour

1. Resolve `ROOT` (default: repo root of this script), then `SWEEP`.
2. `[ -f "$SWEEP" ]` else BLIND.
3. `bash -n "$SWEEP"` else FAIL with quoted errors.
4. `timeout 300 bash "$SWEEP" --selftest 2>&1` captured into `out`.
5. `124` → BLIND; non-zero → FAIL quoting diagnostics; zero but no recognisable
   verdict → BLIND; otherwise PASS.

## A mutation that nearly fooled this gate's own author

The first mutation I wrote **appended `exit 1`** to the end of the sweep. It
proved nothing: the `--selftest` path exits long before that line, so the mutant
still passed. That is the D43 artefact-class mutation defect — it edits the file,
not the condition. The working mutation changes the `selftest()` return itself.

Recorded here because it is the exact failure this project keeps paying for: a
mutation that looks rigorous and proves nothing.

## Related scripts

- `scripts/audit/zero_findings_sweep.sh` — the instrument under test
- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — consumes the sweep's counts
- `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh` — the sweep's own tests

## Cross-references

§11.4.240 (producer ≠ verifier), §11.4.201(6) (a null needs a control needle),
§11.4.107(10) (self-validated instruments), §11.4.205 (wired, not remembered),
§11.4.32 (the pull sweep that runs this), §11.4.224 (test-first),
`docs/research/root_cause_mistake_pattern.md` addendum 2.

## Last verified

2026-12-06 — real sweep `EXIT=0` PASS; `selftest() { return 1;` mutant
`EXIT=1` FAIL; absent sweep `EXIT=2` BLIND.
