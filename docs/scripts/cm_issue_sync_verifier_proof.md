# cm_issue_sync_verifier_proof.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:50:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.300(E)** (and its §1.1 paired mutation) that the issue-sync **verifier itself can fail**: it runs
`scripts/verify_issues_sync.sh --prove-failure` and the `issue_sync` unit tests, and requires that the control mirror
verifies 0 while **every mutation flips the verdict to its expected non-zero code**.

The mutation set the verifier must catch: a deleted issue, an edited title, a wrongly closed or reopened issue, a
duplicate key, a stripped footer, a corrupted hash, a DB change without sync, an orphan, stripped labels, a redaction
canary, a private-to-public target, a 429 everywhere, and an unreadable repo.

Anchor: **§11.4.300** — workable items are mirrored to the Issues of every declared upstream, always in sync. A
verifier that cannot refuse is the presence-without-enforcement bluff §11.4.201 forbids; this gate is the proof that
the verifier has teeth.

## Prerequisites
- `bash`, `python3` **+ PyYAML** (missing either → exit `2`, BLIND).
- `scripts/verify_issues_sync.sh` — the verifier under proof (supports `--prove-failure`).
- `scripts/issue_sync/tests` — the unit-test package discovered by `python3 -m unittest discover`.
- No network, no credentials: the proof runs against a temp dir.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_issue_sync_verifier_proof.sh

# a different repository root
bash scripts/gates/cm_issue_sync_verifier_proof.sh --root /path/to/repo
```
The only flag is `--root` (default: two directories above this script).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — `--prove-failure` passes and the unit tests pass. |
| `1` | FAIL — a mutation survived, the proof errored, or a unit test failed. |
| `2` | BLIND — `python3` or PyYAML is missing, or an unknown argument. |

## Edge cases
- **`python3`/PyYAML missing** → exit `2` with `BLIND -- python3/PyYAML missing`, never a PASS.
- **A survived mutation** → exit `1`, and the last 25 lines of the proof output are printed so the surviving case is
  identifiable. Similarly a test failure prints the last 15 lines of the unittest output.
- **This gate shells out to the verifier**, so its own verdict is only as strong as the verifier's mutation set — the
  gate proves the verifier *can* fail, not that the set is exhaustive (§11.4.118 discovery pressure remains a separate
  job).
- **No credentials, no network**: the proof's fixtures live in a temp dir, so it is safe to run on a release seam.
- **Honest boundary (§11.4.6):** a passing proof is evidence about the verifier, not about the live mirror. Whether
  the real mirror is in sync is what the verifier reports on its normal (non-proof) path.

## Internal behaviour
1. Parses `--root`; an unknown argument is exit `2`.
2. Requires `python3` and PyYAML; absent ⇒ BLIND (`2`).
3. Runs `bash scripts/verify_issues_sync.sh --prove-failure`; a non-zero exit is FAIL (`1`) with the tail of its output.
4. Runs `python3 -W ignore -m unittest discover -s issue_sync/tests` from `scripts/`; a non-zero exit is FAIL (`1`).
5. Prints `PASS -- <last proof line>; unit tests pass`, with the case count (measured: 23 cases).

## Paired mutation
`scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It removes one verifier check (so the corresponding mutation survives) and requires this gate to FAIL —
proving the gate refuses a verifier that has lost a tooth, rather than merely reporting the verifier's self-assessment.

## Related scripts
- `scripts/verify_issues_sync.sh` — the verifier under proof (`--prove-failure`).
- `scripts/issue_sync/` — the sync engine and its `tests` package.
- `cm_issue_sync_template_default_off.sh`, `cm_issues_sync_pipeline_proof.sh`,
  `cm_github_issues_source_anchor_wired.sh` — the sibling §11.4.296/§11.4.300 gates.
- `Constitution.md` §11.4.300, §11.4.296, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:50:30Z — `bash scripts/gates/cm_issue_sync_verifier_proof.sh` → exit `0`:

```text
CM-ISSUE-SYNC-VERIFIER-PROOF: PASS -- PROVE-FAILURE: PASS (23 cases); unit tests pass
```
