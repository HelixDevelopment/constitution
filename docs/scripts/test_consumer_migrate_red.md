# test_consumer_migrate_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

The T168 RED test for `consumers/migrate.sh` — SpecKit-004, Phase 10 / User Story 8, plan T-G05, FR-025,
SC-010. Contract: `contracts/consumer-audit-and-migration.md` **CA-019 (record form) … CA-028 (dry-run
default)**. At 3801 lines it is by far the largest suite in this group, because it is really a harness: a
mutation engine plus dozens of adversarial cases, each an exact anchored substitution into a copy of the tool.

The three claims:

- **(A)** the tool is absent today (measured, not assumed: `scripts/fastcycle/consumers/` held only `.gitkeep`).
- **(B)** the mechanisms the real tool will rely on — `git status --porcelain` dirty-tree detection, and a **real
  bare remote with a `pre-receive` hook that rejects every push** — are sound on this host, proven by real git
  invocations against fixtures the file builds itself.
- **(C)** the tool produces what CA-019..CA-028 predict for the contract's three RED fixtures —
  `ca_bad_dirty_local`, `ca_bad_rejecting_remote`, `ca_good_migrate` — with **no data change on any
  non-migration and no force-push anywhere**. The task line names the golden case verbatim: a clean fixture
  consumer "migrates and verifies CLEAN x2".

## Prerequisites

- `/bin/sh`, `python3`, real `git` (with `protocol.file.allow=always` usable for local bare remotes), `mktemp`.
- The three fixtures named above, plus a scratch `$FC_BARE` bare remote the suite creates and an isolated
  `$WORKDIR`.
- The consumer checkouts the fixtures describe. Nothing else is read from the ambient environment — a
  `git-env-hermetic` prelude is *not* present in this file, `UNCONFIRMED:` whether an enclosing hook's
  `GIT_DIR` could redirect its scratch repos.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_consumer_migrate_red.sh
```

```bash
# the two outcomes the contract distinguishes, as the suite asserts them
# 0 -> MIGRATED (a record with a review_ref and a sha256: backup content address)
# 1 -> NOT-MIGRATED (<phase: reason>), never partial data
```

No flags and no documented environment variables. `shellcheck disable=SC2016,SC1003` is applied **file-wide**
with a justification in the header: the harness embeds dozens of single-quoted shell/sed/python patch anchors
"compared/injected byte-for-byte, never meant to expand", many spanning multiple lines, so per-line disable
comments would corrupt them.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held (`== Summary: ok N / NOT ok 0 ==`). |
| `1` | Any `FAIL` recorded; also the expected RED result on a tree without `migrate.sh`. |

The suite itself only emits `0` or `1`. Three separate uses of other numbers exist and must not be confused:

- **`migrate.sh` is expected to exit `1` for every NOT-MIGRATED outcome** — that is C-001's "a finding" row used
  correctly, and the `NOT-MIGRATED (<phase>: <reason>)` string carries the classification, not the code. The
  reasons the suite pins include `preflight: divergent-branches`, `wiring: out-of-scope-diff`,
  `review: review-no-go`, `backup: backup-failed`, `consumer-gates: consumer-gates-red`,
  `verify: verification-not-clean`, `dirty-local` and `push:`.
- **`migrate.sh` is expected to exit `0` for MIGRATED**, and a `0` that also contains the substring
  `NOT-MIGRATED` fails the case — the record form and the status must agree.
- **`2` is a harness code, never a verdict.** Several mutation helpers write
  `if anchor not in content: sys.exit(2)` — "the anchor may have changed; re-derive it". Treating that `2` as a
  product finding is the single most likely misread of this file.
- The suite never emits `3` or `4`.

## Internal behaviour

- A `pre-receive` hook on the bare remote rejects **every** push, which is how "rejecting remote" is produced
  without a network or a hostile server; a separate case installs a hook that writes `HOOK_WROTE_HERE` to prove
  the tool detects an **out-of-scope diff** produced by a consumer hook rather than by the migration.
- `C1` asserts the dirty-tree refusal (`NOT-MIGRATED (dirty-local)`) *and* that the tree hash is identical
  before and after — "no data change on any non-migration" is proven by hash, not by absence of an error.
- `C3`/`E`/`F3` assert the golden path: `MIGRATED`, a `review_ref`, and a `backup_marker.content_address`
  starting with `sha256:`.
- **Force-push is policed two ways.** `C4d` runs a variable-indirection scanner over a scratch copy mutated to
  `RS="+${NEW_COMMIT}:refs/heads/${BRANCH}"`; `C4e` is the guard-viability **positive** check (the scanner must
  flag that bypass) and `C4f` the **negative control** (the scanner must not flag the real, unmutated tool). The
  push line itself is asserted to push `"$NEW_COMMIT":"refs/heads/$BRANCH"` from the isolated `$FC_BARE`, never
  from `$WORKDIR` — the T177 Round 21 re-derivation recorded inline.
- Mutations are built by exact single-occurrence substitution; a case whose anchor no longer matches fails with a
  message pointing at the anchor rather than silently passing.

## Edge cases

- **Every case is anchor-coupled to `migrate.sh`'s source text.** This file needed re-derivation across at least
  T177 rounds 9, 15 and 21; a reformat of the tool can fail a dozen cases at once with no product defect.
- **Local bare remotes need `protocol.file.allow=always`**, which is passed explicitly. Whether the tool's own
  transport handling is exercised under a *networked* remote is not tested.
- **Not covered:** the dry-run default (CA-028) is asserted only where a case happens to omit the apply flag —
  the header does not claim a dedicated dry-run case; the `push:` rejection path is asserted through the
  pre-receive hook only.
- **UNCONFIRMED:** whether the `pre-receive` hook's rejection text reaches the tool's `detail` field, or only its
  exit status; the cases assert the `NOT-MIGRATED (push:` prefix, not the remote's message.
- Producer ≠ verifier: this file writes only the RED test and its fixtures, never `migrate.sh` (T-G05/T172).

## Related scripts

- `scripts/fastcycle/consumers/migrate.sh` — the tool under guard (T-G05).
- `test_consumer_audit_red.sh` and `test_consumer_enumerate_red.sh` — the other two consumer-family suites; all
  three share the "mechanism first, tool second" structure, and only enumerate asserts a code outside C-001.
- `scripts/fastcycle/lib/fc_common.py` — `run_gate_reaped` / `safe_killpg`, the process-group discipline the tool
  side uses when it shells out to consumer gates.
