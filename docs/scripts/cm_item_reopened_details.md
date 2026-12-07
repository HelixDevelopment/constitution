# cm_item_reopened_details.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:23:12Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-ITEM-REOPENED-DETAILS` gate for **§11.4.34**, which requires that a `Reopened` item says WHO
reopened it and WHY — without it, reopen-thrash cannot be diagnosed and the §11.4.7 demotion-evidence rule
loses its counterparty. The anchor states the gate's shape verbatim: *"walks every actionable heading,
scans 8 non-blank lines for a `**Status:** Reopened` line, then continues scanning for
`**Reopened-Details:**`. Missing details line emits WARN initially, hardens to FAIL once backlog is fully
populated."*

**The WARN phase is over here.** Measured 2026-12-06, every `Reopened` item in `docs/Issues.md` carries a
fully-populated `**Reopened-Details:**` line, so this gate runs at its hardened FAIL setting. `--warn-only`
preserves the anchor's pre-hardening mode for a project whose backlog is not yet populated — and it prints
`WARN` lines, so the deferral is never silent.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: a synthetic tracker with one compliant reopen and one bare reopen must flag exactly the bare one |
| `C1` | structural | at least one tracker exists (neither ⇒ SKIP, exit 3) |
| `C2` | structural | the extractor sees items; zero items is BLIND (`C2`..`C4` share one verdict) |
| `C3` | semantic | every `Reopened` item carries `**Reopened-Details:**` inside the window |
| `C4` | semantic | that line carries all four sub-facts: `By:` ∈ {AI, User}, `On:` ISO `YYYY-MM-DD`, non-empty `Reason:`, non-empty `Evidence:` |

## Prerequisites
- `bash`, `python3` (3.8+), `mktemp`.
- `scripts/gates/lib/issues_item_blocks.py` — the shared tracker item-block extractor.

## Usage examples
```bash
# the pre-build check (hardened: a bare reopen FAILs)
bash scripts/gates/cm_item_reopened_details.sh

# the anchor's pre-hardening phase for a project whose backlog is not yet populated
bash scripts/gates/cm_item_reopened_details.sh --warn-only

# other trackers / a wider audit window
bash scripts/gates/cm_item_reopened_details.sh --root /path/to/project \
    --issues docs/Issues.md --fixed docs/Fixed.md --window 10

# quiet
bash scripts/gates/cm_item_reopened_details.sh --quiet
```

## Edge cases
- **A `Reopened` item with no details line** → `C4` FAILs. This is the defect the anchor names ("A
  `Reopened` entry without `**Reopened-Details:**` is a §11.4.34 violation").
- **`By: Robot`** → FAILs. The vocabulary is `AI` or `User`: AI covers in-loop reopens, User covers
  operator-side observations.
- **`On: 4 Dec 2026`** → FAILs. The anchor requires an ISO `YYYY-MM-DD` date; a prose date cannot be
  swept.
- **`Reason:` empty, or no `Evidence:`** → FAILs. A reopen IS a demotion from Fixed (§11.4.7), and a
  demotion without captured evidence is the guessing §11.4.6 forbids.
- **`Reason:` free text outside the closed vocabulary** (e.g. a full sentence) → REPORTED as a `NOTE`, not
  failed: the anchor says "Other values are permitted with explicit `Reason: <free text>` annotation but
  the closed list MUST be tried first". Mutant `GM6` makes the gate reject free text to prove this
  false-positive guard is load-bearing.
- **No `Reopened` item at all** → PASS, and the summary says "0 subjects checked" so a clean result is never
  confused with an unread tracker.
- **No tracker** → SKIP (exit 3); **a tracker with zero items** → BLIND (exit 2).
- **Sub-fact order** → any order is accepted; the auditor matches each `Key:` independently, because the
  anchor fixes the four facts, not their sequence.

## Internal behaviour
1. Certifies the auditor on the needle tracker (`NEED-001` compliant, `NEED-002` bare).
2. Extracts each existing tracker to a JSON file; a non-zero extractor exit is BLIND.
3. The Python auditor emits one verdict per `Reopened` item — `NO-DETAILS`, `INCOMPLETE` (naming the missing
   sub-facts), `NON-CLOSED-REASON`, or `OK` — and the shell folds them into the verdict, accumulating every
   offender into a single FAIL line.
4. `--warn-only` downgrades that line to `WARN` and exits 0 with a `PASS-with-WARN` summary.

## Related scripts
- `scripts/gates/cm_item_reopened_details_mutation_test.sh` — the paired §1.1 meta-test (11 golden cases
  including two golden-FALSE shapes, 6 mutants caught in BOTH directions; `SUMMARY pass=19 fail=0`).
- `scripts/gates/lib/issues_item_blocks.py` — the shared item-block extractor.
- `scripts/gates/cm_item_operator_blocked_details.sh` — the §11.4.21 sibling audit-line gate this one mirrors.
- `scripts/gates/cm_closure_vocab_type_aware.sh` — the Status↔Type gate the reopen interacts with.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep.

**Last verified:** 2026-12-06 — gate exit 0 on this repository (2 `Reopened` items, both fully attributed);
mutation test `SUMMARY pass=19 fail=0`, `MUTATION PAIR VALID`.
