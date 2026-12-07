# mechanical/census_query.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Runs a counting query that **proves it can see**. Every census whose answer will drive a decision must carry, in the
same command and through the same path, a needle it **MUST find** (positive) and a needle it **MUST NOT** (negative);
this tool makes both mandatory and refuses to emit a count when either control fails.

Why both halves exist: §11.4.273 was minted from fifteen measured instrument errors in a single session, each of
which returned a confident, plausible, actionable number describing the **instrument** rather than the system — a
pattern matching only one of two block-opener forms, `comm` over numerically-sorted input, `$?` read after a
pipeline, `grep -w zai` matching `zai-coding-plan`, and a two-literal denylist searched with one literal while a live
credential was still present. The positive needle guards the too-narrow half; the **negative** needle guards the
too-broad half. `residue_scan.sh` and `anchor_census.sh` carry only the positive half, which is exactly the gap this
tool closes.

## Prerequisites
- `bash`, `grep -E`, `find`.
- A tree to search, at least one `--positive` and at least one `--negative` needle.

## Usage examples
```bash
# the canonical shape: both controls, a repeatable criterion member each
bash scripts/mechanical/census_query.sh \
  --tree scripts/mechanical --pattern 'mech_' \
  --positive 'mech_common' --negative 'ZZZ-NOT-THERE-ZZZ'

# a decision-bearing census with a declared expected count
bash scripts/mechanical/census_query.sh --tree docs/scripts --pattern '^## Exit codes$' \
  --positive 'Revision:' --neg 'Revision:' --expect-count 377 --label guides

# restrict the scope (applied identically to the query AND to both controls)
bash scripts/mechanical/census_query.sh --tree . --pattern '§11\.4\.273' \
  --include '*.md' --positive '11.4.273' --negative 'ZZZABSENTZZZ' --list-files
```

Flags: `--tree DIR` (required), `--pattern ERE` (required, `grep -E` semantics), `--positive NEEDLE`… (required,
repeatable, **every** one must be found), `--negative NEEDLE`… (required, repeatable, **every** one must be absent),
`--include GLOB`… (repeatable), `--label NAME` (default `census`), `--expect-count N`, `--list-files`.

## Output
```text
CENSUS <label>: matches=<n> files=<f> positive=<held>/<total> negative=<found>/<total> [OK|VIOLATION]
```
with the matching file list printed first when `--list-files` is given.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | ran; controls held; count emitted (and matched `--expect-count`, if given) |
| `1` | ran; controls held; count emitted but **violated** `--expect-count` (a finding) |
| `2` | **could not run** — missing arguments, missing tree, a failed control, or a grep error. **No count is emitted.** |

The `2` case emitting no count is deliberate: an unproven instrument's zero is not a clean result, and printing the
number anyway is how a false-null becomes a finding.

## Edge cases
- **Needles are ERE, not literal.** The controls run through the *same* matcher as the query, because a control on a
  different code path would not prove the query's path can see. A needle containing regex metacharacters must be
  escaped by the caller.
- **A positive control that is present in the tree but outside the `--include` scope fails.** That is the
  out-of-scope-positive trap: it reads as a broken instrument when the instrument is fine. The refusal names which of
  the two it is, so a reader does not hunt a defect that does not exist.
- **One needle does not certify a multi-member criterion** (§11.4.273(f)). Searching a two-literal denylist with one
  literal passes both controls while the answer is wrong; both needle lists are repeatable and **all** members must
  hold. This is the most dangerous of the recorded failure modes because both controls pass while the answer is wrong.
- **A missing `--positive` is exit 2 with an explicit reason.** Measured 2026-12-05:
  `--tree scripts/mechanical --pattern 'mech_'` → exit `2`,
  `ERROR: --positive is required: a census with no positive control cannot distinguish 'found nothing' from 'could
  not look'`.
- **Control needles prove present-vs-absent, never right-vs-wrong.** A correctly-needled census of the wrong thing is
  still the wrong answer; the anchor states this boundary and the tool inherits it.
- `--expect-count` mismatch is exit `1`, a **different fact** from an instrument failure (exit `2`). Keep them apart
  when wiring this into a gate.

## Internal behaviour
1. Validates arguments and dependency availability before touching the tree.
2. Runs the query once over `--tree` with `--include` applied, counting matching **lines** and matching **files**.
3. Runs each positive needle through the identical `grep` invocation (same tree, same includes); any miss → exit `2`,
   no count.
4. Runs each negative needle the same way; any **hit** → exit `2`, no count.
5. Only after both control sets hold is the single verdict line printed, and `--expect-count` compared.
6. It **counts**. It does not decide what the count means, whether the pattern was the right pattern, or whether a
   zero is good news (§11.4.274(d)).

## Related scripts
- `scripts/mechanical/residue_scan.sh` — positive needle only (`--control-needle`).
- `scripts/mechanical/anchor_census.sh` — positive needle only (`--control-needle`).
- `scripts/mechanical/lib/mech_common.sh` — `mech_die`, exit vocabulary.
- `scripts/mechanical/tests/test_census_query.sh` — 31 assertions, including both traps above.
- `Constitution.md` §11.4.273, §11.4.201(6)-(8), §11.4.274 — the anchors.

## Last verified
2026-12-05T09:00:00Z — both directions run live. Without controls → exit `2` with the `--positive is required`
error. With controls → exit `0`, `CENSUS census: matches=144 files=12 positive=1/1 negative=0/1 [OK]`.
`test_census_query.sh` → `31 passed 0 failed`.
