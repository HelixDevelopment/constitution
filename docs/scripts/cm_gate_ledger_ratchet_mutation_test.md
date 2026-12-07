# cm_gate_ledger_ratchet_mutation_test.sh — the §1.1 proof that gate-ledger debt and vanished names are both caught

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:34:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_gate_ledger_ratchet.sh` (§11.4.227(A)). That gate is the
**§11.4.227 member of the ratchet family**: every `CM-*` gate named in the governance corpus must
be either implemented in an executable gate site or covered by a registered deferral, the
unimplemented count may only come down against a checked-in baseline, and a gate name may not
quietly vanish from the corpus.

This test is the file the release suite actually invokes (`config/full_suite_manifest.tsv`), and
it drives five primary sub-cases plus a seven-case rotation block:

| Case | What it plants | Required |
| --- | --- | --- |
| `T1` | nothing — the real tree as committed | PASS (golden-TRUE) |
| `T2` | a brand-new `CM-*` gate named in the corpus with **neither** an implementation **nor** a deferral | FAIL — the unimplemented count exceeds the baseline by exactly one |
| `T3` | register a deferral for that same new gate (still no implementation) | PASS restored — the gate moves from UNIMPLEMENTED to DEFERRED |
| `T4` | delete **every** occurrence of a real, previously-named gate without a removal citation | FAIL |
| `T5` | add that removal citation | PASS restored |
| `T7`–`T12` | the `Status summary` cell rotated into the archive it declares, added 2026-10-27 | see below |

The `T7`–`T12` block is fixture-based, so it is independent of the live cell: `T7` a verbatim
rotation must stay ledger-neutral, with `T7m` a fix-reverted mutant proving the result depends on
the gate's archive read; `T8` a severed pointer; `T9` a missing archive; `T10` a silent deletion
from the archive (restored only by a cited removal, `T11`); `T12` an unsafe or empty pointer —
none of these may pass.

`T4`/`T5` are the pair that matters politically: deleting a name is the cheapest way to lower an
unimplemented count, and the removal-citation requirement is the channel §11.4.227(A) closes.

## Prerequisites

`bash`, the gate, and the four checked-in registries it reads
(`gate_ledger_deferrals.tsv`, `gate_ledger_baseline.txt`, `gate_ledger_prev_names.txt`,
`gate_ledger_removals.tsv`). Everything runs against a **disposable scratch copy of the real
tree** — §11.4.84 quiescence; a mutation test must never leave residue in the checkout it is
verifying.

## Usage examples

```bash
bash scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required — the ratchet is proven load-bearing |
| `1` | at least one sub-case did not |

**Finding — no environment/BLIND code.** As with several siblings, a missing registry or an
unwritable temp root is reported as a case failure. That is worse here than elsewhere: this test
is on the release path, and "the harness could not run" would read as "the gate is a bluff".
Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`T2` passed** — a named gate with no implementation and no deferral does **not** raise the
   count. The ledger has become a presence census, which is exactly the §11.4.227 defect.
2. **`T4` passed** — a name vanished and the gate did not care. The unimplemented count can now be
   lowered by deleting names, and every downstream gate that cites them loses its anchor.
3. **`T1` failed** — the real tree is above its own baseline. Regenerate the baseline
   deliberately (`--print-baseline`) rather than raising it by hand, and say why in the commit.

## Related scripts

- `scripts/gates/cm_gate_ledger_ratchet.sh` — the gate; `scripts/gates/gate_ledger.sh` — the reusable engine.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh`, `cm_rule_binds_to_seam_mutation_test.sh` — the sibling ledger/seam sweeps.
- `docs/scripts/cm_gate_ledger_ratchet.md` — the gate's own guide.
- `Constitution.md` §1.1, §11.4.227(A), §11.4.84.

## Last verified

2026-12-05T03:34:00Z — read directly from
`scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh` (lines 1–38). Not executed here.
