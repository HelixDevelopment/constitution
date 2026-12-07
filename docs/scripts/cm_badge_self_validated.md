# cm_badge_self_validated.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:48:00Z |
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
Asserts **§11.4.259**: the consumer's **badge computer** — the mechanism that computes the README badge row's colours
and values — is **self-validated** per §11.4.107(10) / §11.4.201. Two checks:
1. it genuinely supports `--selftest` and that invocation **exits 0** (a real self-check run, not a claim);
2. its own source **statically names all three fixture classes** — golden-good, golden-bad, negative-control — so the
   selftest cannot be a vacuous no-op that always exits 0 whatever it is asked to validate.

Anchor reasoning, quoted from the header: "an analyzer that PASSes its golden-bad fixture is a bluff gate". A badge
row that is machine-computed but whose computer cannot be shown to fail on a wrong input is a green light with no
wiring behind it.

## Prerequisites
- `bash`, `grep`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`) — the only environment variable read.
- `--badge-computer` — the badge computer, relative to `--root` unless absolute (default
  `scripts/badges/compute_badges.sh`).
- The badge computer must support `--selftest`; the gate runs it.

## Usage examples
```bash
# the release-gating check with the default binding
bash scripts/gates/cm_badge_self_validated.sh

# a different project root / computer
bash scripts/gates/cm_badge_self_validated.sh --root /path/to/project \
  --badge-computer tools/badges/my_badges.sh
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — computer executable, names all three fixture classes, `--selftest` exits `0`. |
| `1` | FAIL — any of the above missing or failing. |
| `2` | Environment error — root not found. |

## Edge cases
- **Badge computer missing or not executable** → FAIL. Presence without runnability is the §11.4.108 layer-2 gap.
- **`--selftest` absent** → FAIL. A computer with no self-check cannot be self-validated.
- **A fixture class named only in a comment still counts** — this is a **presence** check, deliberately, so a
  legitimately-documented class reference is not false-refused (§11.4.201(1)).
- **Honest boundary (§11.4.6):** the gate proves the three classes are **named in source** and that `--selftest` exits
  `0`. It does **not** re-implement the computer's own internal proof (that its golden-bad fixture genuinely makes it
  fail); that proof lives inside the computer's `--selftest`, which this gate requires to have actually executed.

## Internal behaviour
1. Resolves `--root` and `--badge-computer`; a missing root is exit `2`.
2. Requires the computer to exist and be executable.
3. Greps its source for the three §11.4.107(10) fixture class names.
4. Invokes `<badge-computer> --selftest` and requires exit `0`.
5. Prints one `OK`/`FAIL` line per sub-check plus `SUMMARY ... fail=<n>` and the banner.

## Paired mutation
`scripts/gates/cm_badge_self_validated_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It strips the golden-bad class from a copy of the computer and makes `--selftest` exit non-zero, requiring
FAIL on each — proving both checks bind.

## Related scripts
- `scripts/badges/compute_badges.sh` — the badge computer (§11.4.259 binding).
- `cm_badge_closed_color_vocabulary.sh`, `cm_badge_machine_derived_source.sh`, `cm_readme_badge_row_at_top.sh` — the
  sibling §11.4.259 gates sharing `lib_badge_row.sh`.
- `cm_zero_findings_audit_sweep.sh`, `cm_evidence_analyzer_self_validated.sh` — the same self-validation pattern
  applied to other consumer-declared scripts.
- `Constitution.md` §11.4.259, §11.4.107, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:48:00Z — `bash scripts/gates/cm_badge_self_validated.sh` → exit `0`:

```text
CM-BADGE-SELF-VALIDATED: SUMMARY badge-computer=.../scripts/badges/compute_badges.sh fail=0
CM-BADGE-SELF-VALIDATED: PASS — badge-computer is executable, names all three fixture classes, and its selftest exits 0 (§11.4.259)
```
