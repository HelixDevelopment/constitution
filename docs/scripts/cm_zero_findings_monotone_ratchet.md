# cm_zero_findings_monotone_ratchet.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T19:31:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why there are two totals and not one (measured 2026-12-06)](#why-there-are-two-totals-and-not-one-measured-2026-12-06)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.261(C)**: neither of the two live finding metrics — the per-class counts, nor the two
composite metrics `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` that each ceiling one share — ever exceeds
its checked-in **ratchet-snapshot ceiling**. By default the counts come from a **live sweep of the tree**
(`--live`, the default since 2026-12-06); `--from-ledger` reads the checked-in JSONL ledger instead. The
ratchet is the monotone-decreasing adoption mechanism for brownfield
backlogs (§11.4.66 / §11.4.224(E)) — day one is green against a captured baseline, and the disease cannot silently
spread.

Four rules:
1. The ratchet-snapshot file must **exist**. A missing snapshot is a **hard FAIL** — "we never recorded a baseline"
   is not compliance, it is the absence of the very mechanism the anchor mandates (§11.4.6).
2. For every class named in the snapshot, the ledger's current count must be `<=` the ceiling. **Equality is PASS**;
   the invariant is `<=`, not `<`.
3. A class present in the **ledger** but absent from the snapshot has an implicit ceiling of **0** — a new finding
   class must be explicitly ratcheted, even at 0, before any instance is tolerated.
4. The **two reserved keys each ceiling ONE metric**, never a shared total:
   `CODE_TOTAL` ceilings the SUM of the CODEBASE classes and `UNIMPLEMENTED_GATE_DEBT` ceilings the SUM of the
   REGISTER classes. Each has its own ceiling, so promise-list rows can neither spend code headroom nor mask code
   growth.

### Why there are two totals and not one (measured 2026-12-06)

§11.4.261(A)'s closed vocabulary mixes two **incompatible** measurements. Nine classes are findings an auditor finds
by **scanning the tree**; class 2 (`gap`) is the **size of a promise list** — one row per gate name registered as owed
in `scripts/gates/gate_ledger_deferrals.tsv`, read from a file and never from the codebase. Summing them made the
single `TOTAL` meaningless as a code-debt number: measured then, **585 of the 1885 rows** the sweep emitted were
registry rows, i.e. 31% of what was reported as "findings" were not code findings at all.

So `TOTAL` was **decomposed, not re-baselined** — `CODE_TOTAL` (1299) plus `UNIMPLEMENTED_GATE_DEBT` (585) is exactly
the previous `TOTAL` (1884), with each share now on its own ceiling. Which classes are register-kind is **data**:
`docs/findings/zero_findings_class_kinds.tsv` (one `<class>\t<kind>` row, kind ∈ `{code, register}`; a class not
listed counts as `code`, the conservative direction). A snapshot still carrying the retired bare `TOTAL` key is
**refused** (`LEGACY_TOTAL_KEY_AMBIGUOUS`) because that key does not record which metric its number meant; the fix is
one line — regenerate from `scripts/audit/zero_findings_sweep.sh --summary-only`.

## Prerequisites
- `bash`, `grep`, `sed`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`); the only environment variable read.
- `--ledger` — JSONL findings ledger, default `docs/findings/zero_findings_ledger.jsonl` (the same default as
  `cm_every_finding_closed_or_tracked.sh`, so both gates read **one shared ledger**).
- `--ratchet` — ratchet-snapshot TSV, one `<class>\t<max-count>` per line, `#` comments and blank lines tolerated,
  default `docs/findings/zero_findings_ratchet.tsv`.
- `--class-kinds` — class-kind registry TSV, one `<class>\t<code|register>` per line, default
  `docs/findings/zero_findings_class_kinds.tsv`. **Required**: without it the code-vs-register split cannot be
  computed and the gate FAILs `CLASS_KINDS_MISSING` rather than guessing one total.
- Read-only; nothing is written.

## Usage examples
```bash
# the release-gating check with both defaults
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh

# a different project root
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh --root /path/to/project

# explicit ledger, snapshot and class-kind registry
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh --root /path/to/project \
  --ledger docs/findings/zero_findings_ledger.jsonl \
  --ratchet docs/findings/zero_findings_ratchet.tsv \
  --class-kinds docs/findings/zero_findings_class_kinds.tsv
```
Flags are `--root`, `--ledger`, `--ratchet`, `--class-kinds`, `--live` (default), `--from-ledger`, `--standalone-canon`.
There is no `--quiet` and no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every per-class count and both metric ceilings hold. |
| `1` | FAIL — a class, `CODE_TOTAL` or `UNIMPLEMENTED_GATE_DEBT` exceeds its ceiling; or the class-kind registry is missing/malformed; or the snapshot carries the retired `TOTAL` key. |
| `2` | Environment error — root not found, **or the ratchet-snapshot is missing** (in `--live` mode: the sweep is absent or produced no ledger). |
| `3` | `SKIP` — `--standalone-canon` declared and no snapshot exists (honest SKIP, never a PASS). |

Note the documentation/behaviour nuance: the prose says a missing snapshot is a "hard **FAIL**, never a
BLIND/skip", while the exit-code table places it under `2`. Read the `SUMMARY`/banner text as well as the code — do
not infer "PASS" from anything but `0`.

## Edge cases
- **Missing ratchet-snapshot** → exit `2`, never a vacuous PASS. This is the anchor's explicit rule: "we never
  recorded a baseline" is the absence of the mechanism, not compliance.
- **`TOTAL` is retired, not reserved.** A snapshot row for the bare `TOTAL` key is refused
  (`LEGACY_TOTAL_KEY_AMBIGUOUS`): its number does not say whether it meant code findings, register rows, or their
  sum, and guessing is precisely the ambiguity the split removes. `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT`
  replace it — regenerate the snapshot from `scripts/audit/zero_findings_sweep.sh --summary-only`.
- **A missing class-kind registry is a FAIL** (`CLASS_KINDS_MISSING`), never a single merged total: a consumer
  ships `docs/findings/zero_findings_class_kinds.tsv` beside its snapshot.
- **An un-ratcheted class in the ledger** has an implicit ceiling of `0`; the first instance FAILs until the class is
  explicitly ratcheted. This is deliberate: a brand-new class must be declared, not silently absorbed.
- **Equality passes.** `live == ceiling` is the healthy state, not a warning.
- **Honest boundary (§11.4.6): stateless per-run check.** It proves the *current* ledger is within the *current*
  checked-in ceiling. It does **not** audit git history to prove the ceiling value was never raised — that
  cross-commit audit is a heavier, separate verification a consuming project may layer on top.

## Internal behaviour
1. Resolves `--root`, `--ledger`, `--ratchet`, `--class-kinds`; a missing root or snapshot is exit `2`, a missing
   registry is exit `1`.
2. Parses the class-kind registry into a `register`-class set (a malformed kind row is exit `1`).
3. Parses the snapshot TSV into `class → ceiling`, reserving `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` and
   refusing the retired `TOTAL`.
4. Parses the ledger, counting findings per class, and splitting them into the code sum and the register sum.
5. For each snapshot class, compares the live count with the ceiling; for any ledger class not in the snapshot,
   compares against an implicit `0`; then compares `CODE_TOTAL` with the code sum and `UNIMPLEMENTED_GATE_DEBT` with
   the register sum.
6. Prints one `OK`/`FAIL` line per class and per metric, plus a
   `SUMMARY ... code_total=<n> unimplemented_gate_debt=<n> rows=<n> fail=<n>` line and the banner.

## Paired mutation
`scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. Besides the ceiling/equality/missing-snapshot cases it carries the **separation** cases
(`T10`–`T14`): the retired `TOTAL` key is refused, register rows that breach only the debt metric do NOT touch
`CODE_TOTAL` (`T11`), promise-list debt inside its own ceiling never fails a zero code ceiling (`T12`, the
false-positive guard), code rows fail the code metric (`T13`), and a missing class-kind registry fails closed (`T14`).

## Related scripts
- `scripts/gates/cm_zero_findings_audit_sweep.sh` — the sweep that *emits* the ledger.
- `scripts/gates/cm_every_finding_closed_or_tracked.sh` — the disposition half, reading the same ledger.
- `docs/findings/zero_findings_ledger.jsonl`, `docs/findings/zero_findings_ratchet.tsv`,
  `docs/findings/zero_findings_class_kinds.tsv` — the shared ledger, the checked-in ceilings, and the code-vs-register
  class-kind registry.
- `scripts/gates/cm_escape_ratchet.sh` — the §11.4.238 escape-count ratchet, the same pattern for a different metric.
- `Constitution.md` §11.4.261, §11.4.135, §11.4.66, §11.4.224 — the anchors.

## Last verified
2026-12-06T19:33Z — `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` on the live tree → exit `1`
(the **honest** verdict at this revision: one class genuinely sits over its ceiling):

```text
CM-ZERO-FINDINGS-MONOTONE-RATCHET: OK class='unresolved_item' live=549 <= ceiling=549
CM-ZERO-FINDINGS-MONOTONE-RATCHET: OK metric='CODE_TOTAL' live=695 <= ceiling=863
CM-ZERO-FINDINGS-MONOTONE-RATCHET: OK metric='UNIMPLEMENTED_GATE_DEBT' live=569 <= ceiling=581
CM-ZERO-FINDINGS-MONOTONE-RATCHET: FAIL class='shortcoming' reason=RATCHET_EXCEEDED (live=6 > ceiling=5)
CM-ZERO-FINDINGS-MONOTONE-RATCHET: SUMMARY ledger=<mktemp> ratchet=.../docs/findings/zero_findings_ratchet.tsv class-kinds=.../docs/findings/zero_findings_class_kinds.tsv mode=live-tree code_total=695 unimplemented_gate_debt=569 rows=1264 fail=1
CM-ZERO-FINDINGS-MONOTONE-RATCHET: FAIL — 1 check(s) exceed their ratchet ceiling (§11.4.261)
```

Read the shape, not only the verdict: there is **no `total_live=` field** any more (an older example in
this spot showed `total_live=1311 ... PASS`, a single-total contract this gate no longer has, read from
a ledger rather than the tree), the two metrics are reported **separately**, and `mode=` names which
source the counts came from. The ≤ ceilings stay at their captured values (863 / 581) and may only
shrink; the live metrics are **moving** — they read 1164/585, 1004/585, 863/581 and 695/569 within one
day — so quote them with their reading time or not at all.
