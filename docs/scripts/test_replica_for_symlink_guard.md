# test_replica_for_symlink_guard.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases (the cases it drives)](#edge-cases-the-cases-it-drives)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

Permanent regression guard for **CON-037**: the fastcycle mutation runner's
`replica_for` must REFUSE a mutation target that is a symlink inside the replica.
The runner writes a mutant with `open(os.path.join(root, target), "w")`, which
**follows** a symlink, so a symlinked target makes the write land on the real
tree — the very thing the runner's own header forbids ("the real tree is never
written").

The `replica_for` body (and, once landed, its `_refuse_symlinked_target` helper)
is **extracted from the shipped runner** `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh`
and driven against a **synthetic** FC tree. Nothing is re-implemented — the
shipped code is what runs — and no symlink is ever planted in the real
repository.

## Prerequisites

- `bash`, `python3` (stdlib only).
- The shipped runner `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh`
  (the source the `replica_for` body is extracted from).

## Usage examples

```bash
# The whole battery
bash scripts/fastcycle/tests/test_replica_for_symlink_guard.sh

# As a suite entry, reading the verdict
bash scripts/fastcycle/tests/test_replica_for_symlink_guard.sh; echo "rc=$?"
```

## Edge cases (the cases it drives)

| Case | What it asserts |
| --- | --- |
| `[RF-plain]` | a regular-file target is replicated and written normally — no false positive |
| `[RF-inside-link]` | a symlink whose resolved target stays INSIDE the replica is still refused (the lexical half): the write would land on a different replica file than the mutant names |
| `[RF-followed]` | a symlink that `copytree` (with `symlinks=False`) already followed yields a regular file in the replica: allowed, and the real tree untouched — a guard must not fire on the copytree branch |
| `[RF-escape-abs]` | an ABSOLUTE symlink leaving the replica is refused (the reproduction of the defect) |
| `[RF-escape-rel]` | a RELATIVE symlink leaving the replica is refused |
| `[RF-dangling]` | a dangling symlink is refused (the lexical check sees it; `os.path.realpath` cannot) |
| `[RF-dir-ancestor]` | a symlinked DIRECTORY is refused when the target passes through it — the resolved check catches a path that is not itself a link |
| `[RF-mutation]` | the paired §1.1 mutation: the extracted `replica_for` with its guard call removed lets every escape case through, so the cases above FAIL — the mutation is killed |

## Internal behaviour

1. Resolve the shipped runner path; FAIL closed (`[RF-setup]`) when absent.
2. Create a `mktemp -d` scratch tree and remove it on exit.
3. A `python3 -I` block parses the runner with `ast`, extracts the `replica_for`
   body, and materialises it in the scratch tree so the shipped logic is what is
   executed.
4. Build one synthetic FC tree per case design, run the extracted body, and
   record a `PASS`/`FAIL` line per case.
5. Run the mutation case last: with the guard call removed, every escape case
   must FAIL, otherwise the guard is decorative.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every case held (including the mutation being killed) |
| 1 | at least one case failed, or the runner fixture was not found |

## Related scripts

- `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh` — the shipped runner
  the `replica_for` body is extracted from.
- `docs/scripts/test_fastcycle_r6_mutations.md` — that runner's guide.

Cross-references: §1.1 (mutation-paired gates), §11.4.115 (RED on the broken
artifact), §11.4.287 (sandbox hygiene), §11.4.18.
