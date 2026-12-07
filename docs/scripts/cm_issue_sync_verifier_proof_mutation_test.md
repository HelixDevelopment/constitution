# cm_issue_sync_verifier_proof_mutation_test.sh — the §1.1 proof that an "always in sync" verifier cannot pass

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:28:00Z |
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

The paired mutation for `cm_issue_sync_verifier_proof.sh` (`CM-ISSUE-SYNC-VERIFIER-PROOF`, §11.4.300).
The gate asserts the three-valued verifier behind the workable-items mirror: `0` in sync, `1` drift,
`2` cannot determine — and, crucially, that `BLOCKED`/`UNCONFIRMED` legs are **never** counted as in
sync.

Eighteen mutations in a throwaway copy, each of which must make the gate FAIL, with the clean copy
passing:

| Id | Mutation |
| --- | --- |
| `V1` | verifier always reports in sync (the engine drift list emptied) |
| `V2` | verifier ignores titles |
| `V3` | blocked/unconfirmed legs treated as pass |
| `V4`–`V18` | visibility, proof, decision-routing, corpus, config and adoption mutations |

`V1` is the purest form of the defect this whole family exists for: a verifier that cannot report drift
is indistinguishable from a repo that has none. `V3` is the §11.4.201(6) false-null — an unconfirmed
leg and a clean leg both read zero unless the code distinguishes them.

The later cases reach into the payload builder rather than the verifier, and they are the interesting
ones for §11.4.300(D) redaction and §11.4.300(C) fingerprinting:

- `V15` sends the **DB description** instead of the generated summary (a §11.4.300(D) redaction
  violation, since the description is not in the allowed field set);
- `V16` allows a title without the whole title appearing in the body;
- `V17` stops fingerprinting `forensic_anchor`;
- `V18` matches the whole-title test **across body lines**, which would let a title assembled from
  unrelated words pass.

## Prerequisites

`bash`, `python3`, `sed`, `mktemp -d`, the verifier, the payload builder and their fixtures. Temp dir
only; the real repository is never written.

## Usage examples

```bash
bash scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-ISSUE-SYNC-VERIFIER-PROOF is a genuine gate` |
| `1` | a mutation survived |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`V1` or `V3` survived** — the verifier reports agreement it never established. Everything the
   §11.4.300 mirror claims rests on this one verdict.
2. **`V15`/`V16`/`V18` survived** — payload redaction or title-allowance is not enforced, so
   unrestricted DB text can be published to a remote tracker.
3. **`V17` survived** — `forensic_anchor` is not fingerprinted, so a change to the anchor does not
   register as drift and the mirror silently stops matching its source.

## Related scripts

- `scripts/gates/cm_issue_sync_verifier_proof.sh` — the gate.
- `scripts/issue_sync/` — the verifier, payload builder and config the mutations target.
- `scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh`, `cm_issues_sync_pipeline_proof_mutation_test.sh` — the other two §11.4.300 pairs.
- `Constitution.md` §1.1, §11.4.300, §11.4.201(6), §11.4.86.

## Last verified

2026-12-05T04:28:00Z — read directly from
`scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh` (lines 1–8 and the tail). Not executed here.
