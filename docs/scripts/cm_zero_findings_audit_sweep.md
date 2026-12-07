# cm_zero_findings_audit_sweep.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:16:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.261(B)**: the consumer's mechanical **zero-findings audit-sweep script** exists, is executable,
parses clean, names **all ten** closed-vocabulary finding classes, names **all three** §11.4.107(10) fixture classes,
and its `--selftest` genuinely runs and exits 0.

This gate checks **the mechanism**, not the project's actual finding count. The count is
`cm_every_finding_closed_or_tracked.sh`'s and `cm_zero_findings_monotone_ratchet.sh`'s job — both read the ledger this
sweep emits.

The ten closed classes the sweep source must name: shortcomings, gaps, weak spots, danger zones,
TODO/FIXME/placeholder/dead-code, skipped tests, bluffs, unresolved §11.4.197 items, divergent/stale/orphan artifacts
(§11.4.233), un-catalogued anti-patterns. A script that silently drops a class from its vocabulary is the
narrowed-vocabulary fabrication §11.4.261(E) forbids.

## Prerequisites
- `bash`, `grep`, `sed`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`). The **only** environment variable this gate reads.
- `--sweep-script` — the sweep script, relative to `--root` unless absolute. Default
  `scripts/audit/zero_findings_sweep.sh` (the §11.4.261(B) binding).
- The sweep script must support `--selftest`; the gate invokes it and requires exit 0.

## Usage examples
```bash
# the release-gating check with the default binding
bash scripts/gates/cm_zero_findings_audit_sweep.sh

# a different project root
bash scripts/gates/cm_zero_findings_audit_sweep.sh --root /path/to/project

# a non-default sweep location
bash scripts/gates/cm_zero_findings_audit_sweep.sh --root /path/to/project \
  --sweep-script tools/audit/my_sweep.sh
```
Flags are `--root` and `--sweep-script`. There is no `--quiet`, no `--manifest` and no `--selftest` on this gate.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — script exists, is executable, parses clean, names all 10 vocabulary classes + all 3 fixture classes, `--selftest` exits 0. |
| `1` | FAIL — any of the above is missing or failing. |
| `2` | Environment error — root not found. |

## Edge cases
- **Sweep script missing** → FAIL (`1`), never a vacuous PASS — the §11.4.261 mechanism is the thing being asserted.
- **Sweep script present but not executable** → FAIL. Presence without runnability is the §11.4.108 layer-2 gap.
- **A class named only in an explanatory comment still counts.** This is a **presence** check, not a behavioural
  proof, and it must not refuse a legitimately-documented-but-present class reference.
- **`--selftest` exiting 0 is required but not re-verified.** The gate does not re-implement the sweep's own internal
  proof (that its golden-bad fixture makes it flag a finding); that proof lives inside the sweep's `--selftest`, which
  this gate requires to have actually executed. A `--selftest` that always exits 0 is a §11.4.201 false-negative-PASS
  bluff — the honest boundary is recorded, not hidden.
- **The gate itself makes one assumption about the consumer's script:** that `--selftest` is safe and
  side-effect-free, per the consumer's own self-test contract. The same assumption `cm_badge_self_validated.sh` makes
  of its badge computer.

## Internal behaviour
1. Resolves `--root` and `--sweep-script` (relative unless absolute); a missing root is exit `2`.
2. Requires the script to exist and to be executable.
3. Requires `bash -n` to parse it cleanly.
4. Greps the source for the ten closed-vocabulary class names and the three §11.4.107(10) fixture class names.
5. Invokes `<sweep-script> --selftest` and requires exit 0.
6. Prints one `OK`/`FAIL` line per sub-check, a `SUMMARY ... fail=<n>` line, then the PASS/FAIL banner.

## Paired mutation
`scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It strips one vocabulary class and one fixture class from a copy of the sweep script and makes
`--selftest` exit non-zero, requiring this gate to FAIL on each — proving the vocabulary and self-test checks are
load-bearing rather than decorative greps.

## Related scripts
- `scripts/audit/zero_findings_sweep.sh` — the sweep script this gate asserts (§11.4.261(B) binding).
- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — reads the ledger the sweep emits and enforces the ceiling.
- `scripts/gates/cm_every_finding_closed_or_tracked.sh` — reads the same ledger and enforces disposition discipline.
- `scripts/gates/cm_badge_self_validated.sh` — the same self-validation pattern applied to a badge computer.
- `Constitution.md` §11.4.261, §11.4.107, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:16:40Z — `bash scripts/gates/cm_zero_findings_audit_sweep.sh` → exit `0`:

```text
CM-ZERO-FINDINGS-AUDIT-SWEEP: SUMMARY sweep-script=.../scripts/audit/zero_findings_sweep.sh fail=0
CM-ZERO-FINDINGS-AUDIT-SWEEP: PASS — sweep-script is executable, parses clean, names all 10 vocabulary classes + all 3 fixture classes, and its selftest exits 0 (§11.4.261)
```
