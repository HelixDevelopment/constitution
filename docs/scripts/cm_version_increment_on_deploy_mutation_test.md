# cm_version_increment_on_deploy_mutation_test.sh — the §1.1 proof of a five-verdict exit contract, from a re-deploy case to the decimal-carry grammar

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:22:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The verdict classes](#the-verdict-classes)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_version_increment_on_deploy.sh`
(`CM-VERSION-INCREMENT-ON-DEPLOY`, §11.4.235(B)) **and** its `CM-VERSION-DECIMAL-CARRY` check
(§11.4.235(E.5)). It builds disposable deploy-ledger fixtures plus configs and asserts the gate's verdict
for each class.

This is the most exit-code-elaborate pair in the directory, and that is the first thing to understand about
it. The **gate** has five verdicts, each with its own code (see the contract below). Two of the cases exist
purely to prove a SKIP is no longer reported as a PASS-shaped `0` — "fix round 3" in the header.

### The verdict classes

| Class | Fixture | Gate verdict |
| --- | --- | --- |
| `BAD` | two distinct artifact fingerprints sharing ONE version id | FAIL — two deploys, one version id |
| `GOOD` | a distinct version id per distinct artifact | PASS |
| `NEG-CTRL` | the SAME artifact (identical fingerprint) re-deployed under the SAME version id | PASS — not a new-artifact deploy (§11.4.201(1)) |
| `SKIP-EMPTY` / `SKIP-NOCONF` / `SKIP-UNBOUND` | nothing to enforce | SKIP with its **own exit code `4`** and `VERDICT: SKIP` |
| `UNDECLARED` / `UNDECLARED-LEDGER-ABSENT` | a deploy ledger is bound but **no `version_scheme`** is declared | blocking exit `3`, `VERDICT: UNDECLARED` (was `NEG-CTRL-NOSCHEME`, which wrongly passed) |
| `MARKER-ABSENT` / `BAD-SCHEME` / `DUP-KEY` | config error | exit `2`, `VERDICT: ERROR` |
| `BAD-CARRY*` (`-MID`, `-NONLAST-ROW`, `-2POS`, `-LEADZERO`, `-4POS`, `-SUFFIX`, `-POSTMARKER`, `-PADDED-MARKER`) | a non-leftmost position of the LAST dotted numeric group is not a single digit `0..9` | exit **exactly `1`** (not merely non-zero) with `CARRY: FAIL` |
| `GOOD-CARRY` / `NEG-CTRL-*` (`-LEFTMOST`, `-NONDOTTED`, `-SUFFIX`, `-SEMVER`, `-PREMARKER`, `-DATAROW-MARKER`, `-POSTMARKER-COMMENT`) | legitimate shapes | PASS with the exact CARRY verdict (PASS **or** SKIP) |

The `NEG-CTRL-*` family is the §11.4.201(1) guard set: a growing leftmost position, an opaque non-dotted
id, a declared SemVer scheme, a `-rc1` suffix and a marker row must all pass, or the carry rule refuses
every real project.

Round 4 (2026-10-09) replaced the gate's config and ledger parsing with **one strict parser** and the carry
check with the shared **positional-digit ID grammar the version tool also implements**, so the gate and the
tool cannot disagree about what an id means.

## Prerequisites

`bash`, the gate, and a writable `${TMPDIR:-/tmp}`. Creates and removes a temp fixture dir (trap-cleaned).
No network, no commit.

## Usage examples

```bash
bash scripts/gates/cm_version_increment_on_deploy_mutation_test.sh
```

## Exit-code contract

**The gate (five verdicts, and this is the widest contract in the directory):**

| Code | `VERDICT:` | Meaning |
| --- | --- | --- |
| `0` | `PASS` | increment discipline satisfied |
| `1` | `FAIL` (and `CARRY: FAIL`) | a version id is reused, or the carry grammar is violated |
| `2` | `ERROR` | config error (marker absent, bad scheme, duplicate key) |
| `3` | `UNDECLARED` | a ledger is bound but no `version_scheme` is declared — **blocking**, distinct from a PASS |
| `4` | `SKIP` | nothing to enforce; a SKIP never looks like a PASS |

**This test's own contract:** `0` when every case produced its expected verdict, `1` otherwise (the tail is
`exit "$rc"` after the `❌ META FAIL` branch).

**Finding — a five-code gate contract.** Every `VERDICT:` line is machine-readable and every non-PASS
verdict has its own exit code, which is the right design (a SKIP must not be consumable as a PASS). But it
is the fourth distinct convention in this directory (`0/1/2`, `0/1/2/3`, `0/1/2/4`, and now
`0/1/2/3/4`), so a consumer that maps `2 → cannot determine` and treats everything else non-zero as `FAIL`
will read `UNDECLARED` and `SKIP` wrongly. Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`SKIP-*` returned `0`** — the regression "fix round 3" closed. A SKIP is not compliance, and the §11.4.30
   class of defect (an unenforced switch reported green) returns.
2. **A `BAD-CARRY*` case returned something other than exactly `1`** — the carry check is either absent
   (so `-0.0.10` passes) or refusing under the wrong code, which makes the verdict unreadable to callers.
3. **`NEG-CTRL-NONDOTTED` or `-SEMVER` failed** — the grammar is being applied to ids it does not govern,
   refusing legitimate projects.

## Related scripts

- `scripts/gates/cm_version_increment_on_deploy.sh` — the gate (it also contains the `CM-VERSION-DECIMAL-CARRY` check).
- `scripts/gates/cm_release_tag_carry_mutation_test.sh` — the release-tag half of the same carry rule, in both a tag-list and a real repository.
- `scripts/gates/cm_build_on_source_proven_not_test_side_mutation_test.sh` — the §11.4.235(A) sibling.
- `Constitution.md` §1.1, §11.4.235(B)(E.5), §11.4.151, §11.4.201(1).

## Last verified

2026-12-05T05:22:00Z — read directly from
`scripts/gates/cm_version_increment_on_deploy_mutation_test.sh` (lines 1–35 and the tail). Not executed here.
