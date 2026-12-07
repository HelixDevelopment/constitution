# cm antimess saga forward no loss — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T23:30:00Z |
| Status | active |
| Anchor | §11.4.233(D) |
| Script | `scripts/gates/cm_antimess_saga_forward_no_loss.sh` |

## Table of contents

- [Overview](#overview)
- [Checks](#checks)
- [Edge cases](#edge-cases)
- [Honest boundary](#honest-boundary)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts no declared real-tree reconciler resolves a partially-applied state by DISCARDING the divergent side. It scans each catalogue row's detector — the seam that acts on the live tree — for the destructive reconciliation shapes §11.4.233(D) forbids: `git push --force`/`-f`/`--force-with-lease`, `git reset --hard`, `git checkout --ours|--theirs`, `git merge -s ours`/`-X ours`, a destructive `git clean`, `git branch -D`, `git update-ref -d`, `git reflog expire`, `git commit --no-verify`.

## Checks

- every declared detector exists (a reconciler the catalogue cannot read is not covered);
- no detector contains a destructive reconciliation shape, with comments stripped first so a rule that merely NAMES a shape is not flagged.

## Edge cases

- Paired §1.1 mutation tests are OUT of scope and stated so in the PASS banner: their job is to build a broken state in a disposable `mktemp -d` repo, so a `git reset --hard` there IS the mutation. Measured 2026-12-07, including them flagged two legitimate scratch-repo fixtures in `scripts/custody/custody_sweep_mutation_test.sh` — a wrong-STRUCTURE false positive (§11.4.201(7)(a)).
- A comment quoting a forbidden shape is a carrier and does not fail (T7 of the paired test).

## Honest boundary

Forbids the destructive SHAPES; it does not prove a reconciler completes every leg (that is each saga's §11.4.233(C) disposition plus its §1.1 test). It is a text scan, never a security boundary — an obfuscated invocation (`eval`, a variable-split flag) defeats it, exactly as §11.4.287 documents for its own guard class.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_antimess_saga_forward_no_loss.sh [--root <project-root>]
```

`--root` exists so the §1.1 paired mutation test can point the gate at a scratch
tree; the default is the repository this file lives in.

## Prerequisites

`bash` 4+ with `grep`, `sed`, `awk`. Read-only: the gate writes nothing, runs no
`git` command and mutates no state.

## Related

- §11.4.233(D) — the clause;
- §9.2 — no commit lost, hardlinked backup first;
- §11.4.113 — force-push forbidden;
- §11.4.41 — merge-first: zero markers, zero dropped files;
- §11.4.287 — the sibling destructive-path guard and its honest limits.
- `scripts/gates/cm_antimess_saga_forward_no_loss_mutation_test.sh` — the §1.1 paired test.
