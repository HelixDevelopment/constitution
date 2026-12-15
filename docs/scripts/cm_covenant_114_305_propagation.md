# cm_covenant_114_305_propagation.sh — §11.4.305 anchor-block integrity (CM-COVENANT-114-305-PROPAGATION)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T05:26:55Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves this gate is not decoration](#how-11-proves-this-gate-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Asserts that anchor **§11.4.305** reaches every owned governance carrier as a
real BLOCK, exactly once, byte-identical everywhere.

The anchor it enforces, in one line from `Constitution.md`:
> Upstream fork-fix-contribute-return: a defect found in a third-party component is root-caused, fixed in a fork the project controls, pinned to that fork at a recorded commit only for as long as it is needed, contributed back through the upstream's official contribution channel, and the pin returns to the mainstream release or upstream `main` once a re-run of the original reproduction proves the defect gone there: …

What a block is, and is not: the engine counts **block-starts** — a line that
begins with the anchor marker (`**§11.4.305`, `### §11.4.305`, or `- §11.4.305`,
boundary-checked so `3000` never prefix-matches `300`). A mid-sentence citation
such as "per §11.4.305(A) …" is a **carrier** and never counts (§11.4.201(7)(a)).
Zero block-starts in a discovered carrier is MISSING; more than one is
DUPLICATION (the F7 class); one block per carrier whose full body differs from its
peers is DIVERGENT. All three are FAIL.

This file is a GENERATED THIN WRAPPER (§11.4.251 role-as-data-pack): its only
content is the gate name, which it resolves to `11.4.305` through
`covenant_propagation_anchors.tsv`. The check itself lives once in
`lib/covenant_propagation_engine.sh`. **Edit the engine or the data pack, never
this file** — `covenant_propagation_wrappers_generate.sh --check` will fail you.

### Compact-vs-canonical clause assertions (added 2026-12-07, round 2)

The block check above proves the four carrier blocks equal EACH OTHER; it cannot see a compact text that
contradicts the canonical `Constitution.md` block. The independent review of §11.4.305 found exactly that in
clauses (A) and (D) while this gate was green. The engine therefore also reads the data pack
`scripts/gates/covenant_clause_assertions.tsv` (format in its header): for §11.4.305 it pins 50 literals
(Terms and clauses (A), (C), (D), (E), (F), (G), (H), (I), since the round-5 fix of 2026-12-08), each one a phrase that MUST appear (require) or MUST NOT appear (forbid) in the canonical block, in every compact
carrier block, or both. Matching is a fixed-string containment test, never a pattern; a control needle
(the anchor token must be seen in every text, a fabricated literal must not) runs first.

- On success the gate prints `CLAUSE-LITERALS-PRESENT §11.4.305 — 50 pinned literal(s), 146 check(s), …` (also
  under `--quiet`). The verdict says only that the pinned phrases are present or absent as required, never
  that the compact text means the same as the canonical text (it was named `CLAUSE-CONSISTENT` until
  2026-12-07, which claimed more than the step proves).
- A malformed data-pack row of ANY anchor makes this gate BLIND (exit 2): the pack is validated as a whole
  before rows are filtered by anchor, fail-closed by design.
- A violated literal prints `CLAUSE-DIVERGENT (<clause>) <file> — required literal missing: …` or
  `… forbidden literal present: …` and the gate exits 1.
- The step applies only when `--root` is the repository the engine lives in, or a consumer that vendors it
  as `constitution/`. Any other root (the synthetic fixtures of the per-anchor §1.1 tests, a foreign
  checkout) prints `CLAUSE-ASSERTIONS-NOT-APPLICABLE` and adds no verdict. A consumer that vendors the
  constitution under another path is not covered by this step (honest gap, §11.4.6).
- Semantic equivalence of two different texts is not decidable (§11.4.227(C)); the step proves only the
  pinned phrases. A contradiction phrased with none of them passes it, and review stays the check for that.

### Reviewed-digest lock (added 2026-12-08, round 5)

Rounds 2 to 4 of the review each found a meaning change that neither the block check nor the pinned literals
saw. Since round 5 the engine also reads `scripts/gates/covenant_reviewed_digests.tsv` (format in its header)
and compares the sha256 of every locked body with the recorded digest. For §11.4.305 four bodies are locked:
the canonical block, the compact carrier block, and the two amendment-note lines of 2026-12-07 (in §11.4.288 and
§11.4.302), each checked in `Constitution.md` and in every carrier.

- On success the gate prints `REVIEWED-DIGESTS-MATCH §11.4.305 — 4 locked bod(ies), 15 file check(s); record: …`
  with the review field of the first row.
- A changed body prints `REVIEWED-DIGEST-MISMATCH §11.4.305 <body> <file> — recorded …, computed …` and the gate
  exits 1. Record a new digest only after a new independent review (§11.4.142, §11.4.209).
- An absent pack in the canon repository, an unreadable pack, a malformed or duplicated row of any anchor, or a
  canonical block that is absent or duplicated makes the gate BLIND (exit 2). A hash self-test (the sha256 of
  `abc`) runs before any digest is believed.
- Any other root (a consumer that vendors the canon, a test fixture) prints `REVIEWED-DIGESTS-NOT-APPLICABLE`
  and adds no verdict.
- The lock proves the text is the one recorded, not that it is right. Paired test:
  `covenant_reviewed_digests_mutation_test.sh` (companion `covenant_reviewed_digests_mutation_test.md`).

## Prerequisites

`bash`, `lib/covenant_propagation_engine.sh`, `lib/pointer_carrier.sh`, and the
data pack, all under `scripts/gates/`. At least one carrier (`CLAUDE.md`,
`AGENTS.md`, `QWEN.md`, `GEMINI.md`) discoverable under the root. The engine
excludes vendored trees (`node_modules`, `.git`, `out`, `build`, `dist`,
`prebuilts`, `external`, `vendor`, `target`) plus any checked-in, per-row
justified exclusions TSV.

## Usage examples

```bash
# against the canonical repo root
bash scripts/gates/cm_covenant_114_305_propagation.sh

# against a consumer fleet
bash scripts/gates/cm_covenant_114_305_propagation.sh --root /path/to/consumer --quiet
```

`--quiet` suppresses per-file PASS lines; FAIL lines always print.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every discovered owned carrier carries exactly ONE §11.4.305 block, all byte-identical |
| `1` | MISSING, DUPLICATED, or DIVERGENT in at least one owned carrier, or a CLAUSE-DIVERGENT pinned literal |
| `2` | environment error / BLIND — unknown gate name, data pack or root not found, no carriers discovered, the control-needle self-test failed, or the clause assertions could not be evaluated (malformed clause row, canonical file unreadable, canonical block absent or duplicated, clause control needle failed); a real FAIL is never masked by BLIND |

There is **no SKIP exit code**. A §11.4.35 pointer-inheritance carrier (one with a
real, non-fenced, line-anchored `## INHERITED FROM …` heading) legitimately
carries zero per-anchor blocks and is reported as a per-carrier `SKIP` **line**
inside an overall `0`/`1` verdict — never as an exit status. Do not invent one;
an unrun check must not be readable as a pass.

## What a FAIL means, and the top three causes

1. **MISSING** — the anchor landed in `Constitution.md` but its compact block was
   never added to a carrier. Fix: add the block. Adding a bare `§11.4.305`
   citation does NOT fix it; it is a carrier and never counts.
2. **DUPLICATED** — the block appears twice in one carrier. Fix: keep one. "Extra
   thorough" is a FAIL here because the second copy is what drifts.
3. **DIVERGENT** — every carrier has the block but the bodies differ (the F7
   class). Fix: make them byte-identical. This is the class a bare-literal
   presence gate cannot see, and the reason the family exists at all.

## How §1.1 proves this gate is not decoration

```bash
bash scripts/gates/cm_covenant_114_305_propagation_mutation_test.sh
```

The paired mutation deletes the block (MISSING must FAIL), duplicates it
(DUPLICATION must FAIL), and diverges it across carriers (DIVERGENCE must FAIL),
against a disposable fixture root — the real tree is never modified. A gate whose
mutation survives is unvalidated instrumentation (§11.4.115(F)); report it rather
than documenting it as normal.

## Control-needle aspect (§11.4.201(7)(b))

Before trusting a zero-match MISSING on any carrier, the engine self-tests its
block-start regex against a synthetic line KNOWN to contain a genuine §11.4.305
block-start, and pairs it with a negative control (a mid-body citation) that must
NOT match. If the needle itself fails, the run aborts `2` rather than reporting a
false absence. A run that reports all-PRESENT while
`covenant_propagation_wrappers_generate.sh --check` says the wrappers drifted is
blind, not clean.

## Related scripts

- `lib/covenant_propagation_engine.sh` — the one real check.
- `covenant_propagation_anchors.tsv` — the data pack row for this gate:
  `CM-COVENANT-114-305-PROPAGATION\t11.4.305`.
- `covenant_propagation_suite.sh` — runs the whole family.
- `covenant_propagation_wrappers_generate.sh --check` — drift gate for the wrappers.
- `covenant_clause_assertions.tsv` — the pinned clause literals; `covenant_clause_assertions_mutation_test.sh`
  — its paired §1.1 test (companion `covenant_clause_assertions_mutation_test.md`).

## Last verified date

2026-12-07 (generated from `covenant_propagation_anchors.tsv` + the anchor headings
in `Constitution.md`; engine read at `scripts/gates/lib/covenant_propagation_engine.sh`). Round 2, 2026-12-07:
clause-assertion section added by hand; the gate run on the review worktree printed `CLAUSE-CONSISTENT` (the
verdict's name at the time) and exit 0, and on an export of commit `31c5cb2c` printed 33 CLAUSE-DIVERGENT lines
and exit 1. Round 3, 2026-12-07: 23 pinned literals; the gate on the review worktree printed
`CLAUSE-LITERALS-PRESENT §11.4.305 — 23 pinned literal(s), 84 check(s)` and exit 0. Round 5, 2026-12-08:
reviewed-digest section added by hand; the gate on the round-5 worktree printed
`CLAUSE-LITERALS-PRESENT §11.4.305 — 50 pinned literal(s), 146 check(s)` and `REVIEWED-DIGESTS-MATCH §11.4.305 —
4 locked bod(ies), 15 file check(s)` and exit 0.
