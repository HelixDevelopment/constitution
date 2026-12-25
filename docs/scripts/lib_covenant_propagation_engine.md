# lib_covenant_propagation_engine.sh — the one §11.4.227(B) anchor-block check the whole propagation family shares

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Data-pack steps in the canon repository](#data-pack-steps-in-the-canon-repository)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The single implementation behind all 110 `cm_covenant_114_<N>_propagation.sh`
gates. Each wrapper is a generated thin file carrying only its gate name; it
resolves that name to an anchor number through
`scripts/gates/covenant_propagation_anchors.tsv` and calls
`covenant_propagation_main <GATE> "$@"` here.

It ASSERTS §11.4.227(B) anchor-block integrity: **the anchor's BLOCK appears
exactly once in every owned governance carrier, and every such block is
byte-identical across carriers.**

Four rules, each closing a specific bluff:

- **BLOCK-STARTS, never bare literals.** A block-start is a line-anchored marker
  (`^**§11.4.<N>`, `^### §11.4.<N>`, `^- §11.4.<N>`), boundary-checked so `270`
  never prefix-matches `27`. A mid-sentence citation is a *carrier* and never
  counts (§11.4.201(7)(a)).
- **0 = MISSING → FAIL.**
- **>1 in one carrier = DUPLICATION (the F7 class) → FAIL.**
- **Full-block sha256 lockstep.** The compared unit is the whole block (heading
  through the line before the next block-start of any anchor, or EOF), so a
  divergent-but-present duplicate FAILs — the class a presence-only gate cannot
  see.

**§11.4.35 pointer-inheritance carriers** (a real, non-fenced, line-anchored
`## INHERITED FROM …` heading) legitimately carry zero per-anchor blocks. A zero
on such a carrier is an honest SKIP **line**, never a MISSING. The predicate is
fence-aware and inherited by reference from `lib/pointer_carrier.sh`.

## Prerequisites

`bash`, POSIX `find`/`grep`/`awk`/`sed`, `sha256sum` (or `shasum -a 256`),
`lib/pointer_carrier.sh`, and the data pack beside `lib/`. An unknown gate name is
a hard `2` — the engine NEVER derives an anchor last digit from the wrapper's
spelling (§11.4.6: a mis-derived anchor would silently check the wrong rule).

## Usage examples

```bash
# normally invoked through a wrapper, not directly:
bash scripts/gates/cm_covenant_114_292_propagation.sh --root ../consumer --quiet

# directly, from a shell that has sourced it:
. scripts/gates/lib/covenant_propagation_engine.sh
covenant_propagation_main CM-COVENANT-114-292-PROPAGATION --root "$PWD"
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every discovered owned carrier carries exactly one block for the anchor, all byte-identical |
| `1` | at least one carrier is MISSING it, carries it more than once, or carries a divergent block |
| `2` | environment error / BLIND — unknown gate name, data pack or root not found, no carriers discovered, or the control-needle self-test failed |

No SKIP code exists. A pointer-inheritance carrier's `SKIP` is a *line*; the
overall verdict stays `0` or `1`. Widening this contract is how "unrun" starts
reading as "pass".

## What a FAIL means, and the top three causes

1. **MISSING** — the anchor is in `Constitution.md` but its compact block was
   never added to a carrier. Add the block; a bare citation does not count.
2. **DUPLICATED** — the block is restated in one file. Keep one copy; the second
   is what drifts.
3. **DIVERGENT** — all carriers have it but the bodies differ. Make them
   byte-identical. If the divergence is a deliberate cross-layer compact-vs-full
   variance, that is §11.4.227(B)'s legitimate case and must be modelled as a
   pointer/compact carrier, not silently tolerated.

## How §1.1 proves it is not decoration

`lib/covenant_propagation_mutation_engine.sh` is the shared mutation driver; each
wrapper's `*_mutation_test.sh` calls it to delete, duplicate and diverge the block
on a disposable fixture root and require FAIL each time. Because the engine is
shared, one regression moves all 110 gates at once — which is the argument for the
design and the reason a change here must re-run
`bash scripts/gates/covenant_propagation_suite.sh mutations`.

## Control-needle aspect (§11.4.201(7)(b))

Before trusting a zero-match MISSING on a carrier the engine self-tests the
extractor against a synthetic line known to contain a genuine block-start for
*this exact anchor and regex class*, with a paired negative control (a mid-body
citation) that must NOT match. If the needle fails, the run aborts `2` instead of
reporting absence. This is the mechanism that makes "everything PRESENT" evidence
rather than a claim.

## Internal behaviour

Discovers carriers by name under the root, excluding vendored trees
(`node_modules`, `.git`, `out`, `build`, `dist`, `prebuilts`, `external`,
`vendor`, `target`) plus any checked-in per-row-justified exclusions TSV (class
from the closed set `vendored-third-party | generated-code |
non-shipping-fixtures | filename-collision`, justification required, every applied
exclusion printed). A malformed row fails closed (`2`).

Overrides, both guarded: `CONSUMER_ROOT` (beaten by `--root`) and
`COVENANT_PROPAGATION_ANCHORS` (honoured only under `HELIX_TEST_MODE=1` with a
temp-root path, via `scripts/lib/gate_env_override.sh`).

## Data-pack steps in the canon repository

After the block check, three further steps run for an anchor that has rows in their data pack, and only when
the root is the canon repository (the repository the engine copy lives in); in a consumer root each prints a
`...-NOT-APPLICABLE` line. A malformed row in any pack makes every propagation gate BLIND (exit 2).

| Step | Data pack | What it checks | Paired test |
| --- | --- | --- | --- |
| `_cpe_clause_assertions` | `covenant_clause_assertions.tsv` | pinned literals that must be present in, or absent from, the canonical and the compact block | `covenant_clause_assertions_mutation_test.sh` |
| `_cpe_reviewed_digests` | `covenant_reviewed_digests.tsv` | the sha256 of each locked body equals the recorded digest; the review field is `producer: <text>` or `independent-review: <tracked review file> <its sha256>[ text]`, and an `independent-review:` row is accepted only when that tracked file is unchanged and holds the line `REVIEWED-DIGEST <anchor> <body> <digest> GO` (else BLIND: a label alone proves nothing); an anchor with rows, or in the engine's static floor `_CPE_DIGEST_FLOOR`, keeps both block rows; `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` (set by the release seam `scripts/release/lib/require_independent_digests.sh`) refuses a `producer: ` row | `covenant_reviewed_digests_mutation_test.sh` |
| `_cpe_compact_excerpts` | `covenant_compact_excerpt_anchors.tsv` | the compact block is one line equal, byte for byte, to the line `lib/compact_excerpts.awk` rebuilds from the canonical block and the selection rows (place, length in sentences, first words): the canonical title, then whole canonical sentences in canonical order, runs adjacent in one paragraph joined by one space and every other pair by ` […] `; a reordered, dropped, duplicated, cut, injected or pointer-only line FAILs, and so does a selection whose runs are out of order, adjacent without a paragraph break, or unbalanced; an anchor in the engine's static floor `_CPE_EXCERPT_FLOOR`, or whose canonical block names the pack, must have rows; the program is control-needled on every run (BLIND when it cannot tell the rebuilt line from the same line plus one byte) | `covenant_compact_excerpts_mutation_test.sh` |

The order is clause assertions, then digests, then excerpts. Any step's FAIL (exit 1) makes the gate FAIL, and a FAIL beats a BLIND: the gate is BLIND (exit 2) only when no step failed and at least one could not be evaluated. The floors are engine code, so removing an anchor from a floor is an engine edit a review sees, not a data-pack edit.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. A carrier is mapped wherever its directory declares carrier forms (the audited root, or a hub nested in a consumer root). If the declaration exists and the library is missing, or `carrier_body` returns an error, the audit is BLIND with the reason; the thin or root file is never kept. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts

- `covenant_propagation_anchors.tsv` — the gate-name → anchor data pack.
- `covenant_propagation_wrappers_generate.sh` — generates the wrappers.
- `covenant_propagation_suite.sh` — runs the whole family.
- `lib/pointer_carrier.sh` — the §11.4.35 pointer predicate, inherited by reference.

## Last verified date

2026-12-08 (read against `scripts/gates/lib/covenant_propagation_engine.sh` after the second structural round of §11.4.305: review-file binding of `independent-review:` digests, the static digest and excerpt floors, and the sentence-selection excerpt check; earlier the same day for the structural re-scope, and 2026-12-04).
