# cm_git_hooks_installed_mutation_test.sh — the §1.1 proof that the two-derivation declared-hook set is what catches the omission

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_git_hooks_installed.sh` (`CM-GIT-HOOKS-INSTALLED`). The gate asserts
every **declared** git hook is actually installed — where "declared" is derived **twice,
independently**: `D1` the consumer hook map, cross-checked against `D2` a canonical-filtered scan of
the source roots.

The mutation replaces that pair with the installer's own `HOOKS=` literal — the self-referential
list that is simultaneously the installer's *declared* set and its *install* set:

> the gate stops reporting the missing declared hook, reproducing exactly the D-6 blindness measured
> on the tree: `--verify` returning `ok=4 missing=0` rc=0 while `post-merge` was absent.

If the mutated gate still fired, the two-derivation logic would not be what catches the omission,
and the gate's GREEN would prove nothing. This is the clearest statement in the directory of *why*
a self-referential declared set is a bluff: it can only ever be missing something it also installs.

## Cases

| Case | Fixture | Required |
| --- | --- | --- |
| `case0` | baseline: a tree where a declared hook (`post-merge`) is absent | FAIL (`1`), **naming `post-merge`** |
| `case1` | the mutation: declared set swapped for the installer literal | gate goes **silent** (`rc=0`) — `MUTATION SURVIVED` if it still names `post-merge` |
| `case2` | **negative control**: clean fixture, unmutated gate, every declared hook installed | PASS (`0`) |

`case2` is the §11.4.201(1) guard. A mutation test that only shows a gate can be made silent,
without showing it is otherwise quiet on a clean tree, cannot distinguish a real detector from a
gate that fires on everything.

## Prerequisites

POSIX `sh` (shebang `#!/bin/sh`), the installer, the consumer hook map, and the gate. The mutation
is applied to a **copy in a temp dir outside the repo**; the in-repo gate is never edited and its
checksum is compared before and after (§11.4.84).

## Usage examples

```bash
sh scripts/gates/cm_git_hooks_installed_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all cases held |
| `1` | a case failed |
| `-` | **no environment/BLIND code** |

Note the deliberate reversal inside the run: `case1` *expects* the gate to return `0`. A reader who
assumes "non-zero means the mutation held" gets the polarity exactly backwards here, which is why
each case prints its own verdict line rather than relying on the aggregate.

## What a FAIL means, and the top three causes

1. **`case1` says `MUTATION SURVIVED`** — the gate is back on a self-referential declared set, so a
   declared-but-uninstalled hook is invisible. The D-6 shape is live again.
2. **`case0` did not name `post-merge`** — the gate failed for some other reason. The named hook is
   the discriminator; a bare `rc=1` proves nothing.
3. **`case2` refused** — the clean fixture is being reported as a violation. That false-positive
   refusal teaches people to bypass the gate.

## Related scripts

- `scripts/gates/cm_git_hooks_installed.sh` — the gate.
- `scripts/install_git_hooks.sh` (or the installer the consumer hook map names) — the `HOOKS=` literal the mutation substitutes.
- `Constitution.md` §1.1, §11.4.109, §11.4.201(1), §11.4.84.

## Last verified

2026-12-05T03:52:00Z — read directly from `scripts/gates/cm_git_hooks_installed_mutation_test.sh`
(lines 1–28 and the case lines). Not executed here.
