# cm_wizard_ui_block_consistent_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The paired §1.1 mutation test for the gate
[`cm_wizard_ui_block_consistent`](cm_wizard_ui_block_consistent.md).

The gate refuses a run in which the inline output-convention block embedded in
`scripts/setup.sh` has drifted from its canonical definition in
`scripts/lib/wizard_ui.sh`. `setup.sh` is documented to be piped straight from
`curl`, so it cannot `source` a library — it carries a generated copy instead.
A generated copy is VERIFIED, not trusted (§11.4.227: extend, do not fork),
which is what the gate does.

This test exists to prove the gate is not decoration. A gate whose asserted
condition can be broken without the gate failing is instrumentation that mints
confidence it has not earned (§11.4.115(F)).

## Prerequisites

- `bash` >= 4
- the repo tree as-is (no build step)
- the three files under test: `scripts/gates/cm_wizard_ui_block_consistent.sh`,
  `scripts/lib/wizard_ui.sh`, `scripts/lib/sync_wizard_ui_block.sh`

## Usage examples

Run the mutation test on its own:

```bash
bash scripts/gates/cm_wizard_ui_block_consistent_mutation_test.sh
```

`0` means every mutation was KILLED — that is the pass condition. A non-zero
exit means at least one mutation SURVIVED, which is a defect in the gate, not a
flaky test.

## Edge cases

- **A surviving mutation is the finding.** Do not "fix" a survivor by relaxing
  the mutation. The mutation models a real drift; if the gate cannot see it,
  the gate is wrong.
- **The test edits carriers in a temporary tree.** It must never mutate the real
  `scripts/setup.sh` — if it does, the working tree is dirty and the gate will
  subsequently fail for the wrong reason.
- **A mutation that changes only whitespace** is deliberately included: the
  comparison is byte-exact, so an indentation change in the generated block is
  real drift and must be caught.
- The test is read-only against the canonical library. It mutates the *copy*,
  never the source of truth — mutating the library would prove nothing, since
  both sides would move together.

## Internal behaviour

Each case copies the tree to a scratch root, applies exactly one mutation to the
embedded block in the carrier, runs the gate against that root, and asserts the
gate returns FAIL with the drift naming the mutated carrier. The mutation set
covers the classes of drift the gate claims to catch: a changed character, a
removed line, an added line, a reordered pair of lines, and an indentation-only
change. A final case asserts the unmutated copy still PASSes, so the test cannot
pass by making the gate refuse everything — the §11.4.201(1) false-positive
guard.

## Related scripts

- [`cm_wizard_ui_block_consistent`](cm_wizard_ui_block_consistent.md) — the gate under test
- [`sync_wizard_ui_block`](sync_wizard_ui_block.md) — regenerates the embedded block
- [`wizard_ui`](wizard_ui.md) — the canonical definition of the block

## Last verified date

2026-12-05
