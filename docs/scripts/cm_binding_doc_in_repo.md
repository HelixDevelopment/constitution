# cm_binding_doc_in_repo.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Registry format](#registry-format)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-BINDING-DOC-IN-REPO` gate for **§11.4.215**. That anchor's forensic case was a document that *defined
a binding acceptance gate* yet lived **untracked, in an out-of-tree scratch directory belonging to a different
checkout** — so the gate could not be honoured (unreadable), reviewed (no diff or history), version-controlled
(no revision or rollback) or reconciled. The anchor's own test is mechanical: *"can someone who clones ONLY
that repository read the binding text at its declared path?"*

`scripts/gates/binding_docs_registry.tsv` is the consumer DATA the anchor calls for — the paths a project
**declares** as binding. For each registered path the gate asserts existence, tracked-ness, non-emptiness, and
that the path resolves **inside** the repository root.

| Reason code | Condition |
| --- | --- |
| `ABSENT` | the registered path does not exist here (the out-of-tree / sibling-checkout case) |
| `UNREADABLE` | present but not readable |
| `EMPTY` | zero-length: the text binds nothing |
| `UNTRACKED` | present on disk, invisible to a fresh clone |
| `ABSOLUTE_PATH` | declared as an absolute path instead of repository-relative |
| `ESCAPES_ROOT` | a `..` path reaching outside the repository |
| `RESOLVES_OUTSIDE_ROOT` | a tracked symlink whose target leaves the repository |
| `UNRESOLVABLE` | `readlink -f` could not resolve the target |

## Prerequisites
- `bash`, `git`, `readlink -f` (coreutils).
- A registry file (`--registry`, default `scripts/gates/binding_docs_registry.tsv`).
- An unreadable registry is **BLIND**, never treated as an empty one: a registry that cannot be read must not
  produce "nothing binds here" — that would be a false-clean verdict.

## Usage examples
```bash
scripts/gates/cm_binding_doc_in_repo.sh                        # this repository, default registry
scripts/gates/cm_binding_doc_in_repo.sh --root /path/to/project
scripts/gates/cm_binding_doc_in_repo.sh --registry docs/binding_docs.tsv --verbose
```

## Registry format
```
# <repository-relative-path>\t<why it binds>
Constitution.md	the canonical universal rule corpus every governed project is bound by
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | PASS — every registered document is in-repo, tracked and non-empty |
| 1 | FAIL — at least one registered document is absent, untracked, empty or resolves outside the root |
| 2 | BLIND — unusable root, not a git work-tree, unreadable registry, or a failed control needle |
| 3 | SKIP — the registry declares zero documents |

## Edge cases
- **`..` is refused before any filesystem access**, so a declaration cannot silently reach a sibling checkout
  through path normalisation.
- **Symlink handling is deliberate:** the declaration must be tracked (so the *link* is in the clone) and its
  **target** must be inside the root. A tracked symlink pointing at `/etc/hostname` fails
  `RESOLVES_OUTSIDE_ROOT` — a clone has the link but not the text, which is precisely the un-honourable case.
- **Directory declarations are allowed** (a whole binding directory), because the anchor speaks of documents in
  the repository, and a directory that is tracked and non-empty satisfies the same test.
- **The gate can only check what is DECLARED.** A binding obligation nobody registered is invisible to it by
  construction; the registry is reviewed data, not a discovered set.

## Internal behaviour
1. Two control needles FIRST: the registry reader must see a row it is known to contain, and the tracked-ness
   probe must see at least one file it knows is tracked. Either failing is BLIND — a zero-match registry must
   never be indistinguishable from a broken `ls-files` (§11.4.201(7)(b), §11.4.273).
2. Rows are read (comments and blanks skipped); zero rows → SKIP.
3. Per row: path-shape checks → existence → readability → non-emptiness → `readlink -f` containment →
   `git ls-files --error-unmatch` tracked-ness.
4. Summary + `VERDICT:` line.

## Honest boundary
The gate proves the registered binding text is **available, attributable and version-controlled inside this
repository**. It does not prove the document is **correct, current or well-seated** (§11.4.44 / §11.4.106 /
§11.4.120 keep those), and it cannot see an unregistered binding obligation.

## Related scripts
- `cm_binding_doc_in_repo_mutation_test.sh` — paired §1.1 mutation test (9 sub-cases).
- `scripts/gates/cm_covenant_114_215_propagation.sh` — the §11.4.215 propagation gate.
- `docs/scripts/cm_readme_doc_entrypoint_complete.md` — the reachability sibling (§11.4.212).

## Last verified date
2026-12-07 — gate PASS on this repository (5 registered binding documents, all `in-repo+tracked+nonempty`);
mutation test 9/9 sub-cases as required.
