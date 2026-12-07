# review_record.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [Why `?` is an acceptable effort and a fabricated `xhigh` is not](#why-is-an-acceptable-effort-and-a-fabricated-xhigh-is-not)
  - [Refusal conditions (exit `1`)](#refusal-conditions-exit-1)
- [The classifier: three closed classes](#the-classifier-three-closed-classes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`review_record.py` records a reviewer's verdict as a canonical `ReviewVerdictRecord`, after
**classifying every finding** into a closed set.

It exists because "the reviewer found 12 issues" is not a usable fact. The question that decides what
happens next is: *which of these could a machine have caught?* A `mechanical` finding is a gap in the
pre-check pack; a `judgment` finding is the human contribution that justifies review existing at all; a
`false-positive` is noise about code that was already fixed. Recording a verdict without that split makes
the expensive signal indistinguishable from the cheap one.

It also enforces the review **substrate** itself (§11.4.209 as amended, §11.4.231(F.2)): the recorded
tier and effort must match the designated review tier, and a producer cannot record a verdict on its own
work (§11.4.240 producer ≠ verifier).

## Prerequisites

- `python3` (stdlib only).
- A **ReviewBatch** document (data-model #10.2) as `--batch`.
- A **PreCheckReport** (`precheck.json`, data-model #10.3), read from beside `--batch` unless
  `--precheck` overrides it. It supplies the `already-fixed-markers` check evidence used by the
  classifier.
- The reviewer's raw `--verdict-file`.
- No environment variables are read.

## Usage examples

```bash
# record one reviewer verdict against a batch
python3 scripts/fastcycle/review/review_record.py record \
  --batch packs/batch.json \
  --verdict-file reviewer-verdict.json \
  --tier opus --effort xhigh \
  --round 1 \
  --out review-record.json

# override the precheck location, and the review base/head the verdict is bound to
python3 scripts/fastcycle/review/review_record.py record \
  --batch packs/batch.json --precheck packs/precheck.json \
  --verdict-file reviewer-verdict.json \
  --tier opus --effort xhigh --round 2 \
  --out review-record.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Accepted and written. Requires the tier to equal the designated review tier **and** effort to be `xhigh` **or** the honest capability-gap token `?`. |
| `1` | Refused — **nothing is written**. See the refusal list below. |
| `2` | Usage/configuration error: bad arguments, `--round < 1`, etc. |
| `4` | No honest verdict possible: an admitted record's evidence failed, two rounds conflict between different bodies, or a record *and* its archive were detected as deleted. |

### Why `?` is an acceptable effort and a fabricated `xhigh` is not

§11.4.209 pins mandatory independent review to Opus at `xhigh`; §11.4.231(F.2) records that a dispatch
path may not be able to *set or report* effort. The honest response to that gap is the token `?`. The
dishonest response is to write `xhigh` because that is what the rule wants to see. So `?` is accepted and
a claimed-but-unverifiable `xhigh` is not — the field records what was **achieved**, never what was
aspired to.

### Refusal conditions (exit `1`)

- Tier mismatch against the designated review tier.
- Effort neither `xhigh` nor `?`.
- `--round` beyond the §11.4.276 review-round budget.
- The verdict file's reviewer model/effort disagreeing with the `--tier`/`--effort` arguments.
- `--producer-id` equal to the reviewer dispatch id — the producer cannot record its own verdict.
- A reviewer verdict bound to a different batch or change set, or to a `review_base`/`review_head` the
  batch declares differently.

## The classifier: three closed classes

Applied in this order — and the order is load-bearing:

1. **`false-positive`** — the finding's `(file, line)` matches an entry in `precheck.json`'s
   `already-fixed-markers` check `evidence.markers`. Both sides must genuinely carry a non-null `file`
   and `line`, and line numbers compare as **integers**, so `"87"` and `87` are the same location. This
   is DEC-33 *state-temporal misalignment*: the code was already fixed when the comment was filed.
2. **`mechanical`** — the finding carries a non-empty `rule` field (a named lint/style rule, e.g.
   `{"rule": "SC2086"}`). A machine could have found it.
3. **`judgment`** — everything else: a substantive design or architecture concern with no marker match
   and no lint rule.

**Why `false-positive` is checked before `mechanical`.** It is deliberately reversed from an earlier
revision. "Is this finding still about the code as it exists?" is a *logically prior* question to "if
the finding is real, what kind is it?". A finding that names a lint rule **and** matches an
already-fixed marker is a comment about code that no longer exists in that form; classing it
`mechanical` would inflate the RB-007 mechanical-share metric with something that was never a
present-tense issue. The reversal changes no existing fixture's classification (each fixture triggers
exactly one signal); it only settles the previously untested both-signals case.

## Edge cases

- **A finding with `file` but no `line`, or vice versa.** Not a marker match — both must be present.
- **Line given as a string.** Compared numerically, so `"87"` matches `87`.
- **`precheck.json` absent.** It is read from beside `--batch` by default; a missing report means no
  marker evidence exists, so nothing is classified `false-positive`.
- **A verdict bound to another batch.** Refused (`1`) — a verdict is not transferable between batches.
- **Two rounds from different bodies disagreeing.** Exit `4` rather than picking a winner.
- **A deleted record plus its archive.** Exit `4`; deletion of an accepted record is not a silent event.
- **`--round` beyond the review budget.** Refused (`1`) — §11.4.276 bounds the loop at the source.

## Internal behaviour

1. Loads the batch, and the precheck report (`--precheck`, else the sibling `precheck.json`).
2. Validates the substrate: tier, effort, round budget, producer/reviewer identity, batch and
   base/head binding. Any failure → exit `1`, nothing written.
3. Classifies each finding by the three rules above, in order.
4. Assembles one canonical `ReviewVerdictRecord` JSON document.
5. Writes `--out` and exits `0`.

## Related scripts

**Guarded by** `scripts/fastcycle/tests/test_review_record_red.sh`, fixtures under
`scripts/fastcycle/tests/fixtures/review_record/{golden-good,golden-bad,negative-control}`. Any
classifier reaching the same per-fixture verdict satisfies the contract.

Contracts: `specs/004-fast-dev-cycles/contracts/review-batch-and-precheck.md` and
`contracts/common-conventions.md` (C-001..C-007); data-model #10.1.

**Consumes** the output of `scripts/fastcycle/review/precheck_pack.sh` and
`scripts/fastcycle/review/precheck_pack_build.sh`.

See also `docs/scripts/precheck_pack.sh.md`, `docs/scripts/precheck_pack_build.sh.md` and
`docs/scripts/fc_common.py.md` (the C-001 table).

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/review/review_record.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/review/review_record.py` with no subcommand exits `2` with a
usage message.
