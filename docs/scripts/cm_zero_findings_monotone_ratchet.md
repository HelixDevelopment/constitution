# cm_zero_findings_monotone_ratchet.sh
**Revision:** 1
**Last modified:** 2026-12-04T19:16:40Z

## Overview
Asserts **§11.4.261(C)**: the per-class **and** total finding count in the zero-findings ledger never exceeds its
checked-in **ratchet-snapshot ceiling**. The ratchet is the monotone-decreasing adoption mechanism for brownfield
backlogs (§11.4.66 / §11.4.224(E)) — day one is green against a captured baseline, and the disease cannot silently
spread.

Four rules:
1. The ratchet-snapshot file must **exist**. A missing snapshot is a **hard FAIL** — "we never recorded a baseline"
   is not compliance, it is the absence of the very mechanism the anchor mandates (§11.4.6).
2. For every class named in the snapshot, the ledger's current count must be `<=` the ceiling. **Equality is PASS**;
   the invariant is `<=`, not `<`.
3. A class present in the **ledger** but absent from the snapshot has an implicit ceiling of **0** — a new finding
   class must be explicitly ratcheted, even at 0, before any instance is tolerated.
4. The reserved class name `TOTAL` ceilings the **sum** of all per-class ledger counts.

## Prerequisites
- `bash`, `grep`, `sed`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`); the only environment variable read.
- `--ledger` — JSONL findings ledger, default `docs/findings/zero_findings_ledger.jsonl` (the same default as
  `cm_every_finding_closed_or_tracked.sh`, so both gates read **one shared ledger**).
- `--ratchet` — ratchet-snapshot TSV, one `<class>\t<max-count>` per line, `#` comments and blank lines tolerated,
  default `docs/findings/zero_findings_ratchet.tsv`.
- Read-only; nothing is written.

## Usage examples
```bash
# the release-gating check with both defaults
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh

# a different project root
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh --root /path/to/project

# explicit ledger and snapshot
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh --root /path/to/project \
  --ledger docs/findings/zero_findings_ledger.jsonl \
  --ratchet docs/findings/zero_findings_ratchet.tsv
```
Flags are `--root`, `--ledger`, `--ratchet`. There is no `--quiet` and no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every class's live count is within its ceiling (or has zero findings and no entry). |
| `1` | FAIL — at least one class's live count exceeds its ceiling. |
| `2` | Environment error — root not found, **or the ratchet-snapshot is missing**. |

Note the documentation/behaviour nuance: the prose says a missing snapshot is a "hard **FAIL**, never a
BLIND/skip", while the exit-code table places it under `2`. Read the `SUMMARY`/banner text as well as the code — do
not infer "PASS" from anything but `0`.

## Edge cases
- **Missing ratchet-snapshot** → exit `2`, never a vacuous PASS. This is the anchor's explicit rule: "we never
  recorded a baseline" is the absence of the mechanism, not compliance.
- **`TOTAL` is reserved.** A snapshot row for `TOTAL` ceilings the sum, so per-class headroom cannot be played off
  against a total that is quietly ignored. Conversely, per-class ceilings that did not constrain the total would be
  decoration — hence both.
- **An un-ratcheted class in the ledger** has an implicit ceiling of `0`; the first instance FAILs until the class is
  explicitly ratcheted. This is deliberate: a brand-new class must be declared, not silently absorbed.
- **Equality passes.** `live == ceiling` is the healthy state, not a warning.
- **Honest boundary (§11.4.6): stateless per-run check.** It proves the *current* ledger is within the *current*
  checked-in ceiling. It does **not** audit git history to prove the ceiling value was never raised — that
  cross-commit audit is a heavier, separate verification a consuming project may layer on top.

## Internal behaviour
1. Resolves `--root`, `--ledger`, `--ratchet`; a missing root or snapshot is exit `2`.
2. Parses the snapshot TSV into `class → ceiling`, reserving `TOTAL`.
3. Parses the ledger, counting findings per class, and computes the total.
4. For each snapshot class, compares the live count with the ceiling; for any ledger class not in the snapshot,
   compares against an implicit `0`; for `TOTAL`, compares the summed counts.
5. Prints one `OK`/`FAIL` line per class plus a `SUMMARY ... total_live=<n> fail=<n>` line and the banner.

## Paired mutation
`scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It adds a ledger row that pushes one class above its ceiling (must FAIL), adds a ledger class
absent from the snapshot (must FAIL against the implicit 0), and removes the snapshot file (must exit `2`) — proving
all three rules fire.

## Related scripts
- `scripts/gates/cm_zero_findings_audit_sweep.sh` — the sweep that *emits* the ledger.
- `scripts/gates/cm_every_finding_closed_or_tracked.sh` — the disposition half, reading the same ledger.
- `docs/findings/zero_findings_ledger.jsonl`, `docs/findings/zero_findings_ratchet.tsv` — the shared ledger and the
  checked-in ceilings.
- `scripts/gates/cm_escape_ratchet.sh` — the §11.4.238 escape-count ratchet, the same pattern for a different metric.
- `Constitution.md` §11.4.261, §11.4.135, §11.4.66, §11.4.224 — the anchors.

## Last verified
2026-12-04T19:16:40Z — `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` → exit `0`:

```text
CM-ZERO-FINDINGS-MONOTONE-RATCHET: SUMMARY ledger=.../docs/findings/zero_findings_ledger.jsonl ratchet=.../docs/findings/zero_findings_ratchet.tsv total_live=1311 fail=0
CM-ZERO-FINDINGS-MONOTONE-RATCHET: PASS — every class's live finding count is within its ratchet ceiling (§11.4.261)
```
