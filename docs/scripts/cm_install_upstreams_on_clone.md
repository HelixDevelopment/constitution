# cm_install_upstreams_on_clone.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The `CM-INSTALL-UPSTREAMS-ON-CLONE` gate for **§11.4.36**. The anchor requires that a
repository whose tree declares upstreams (`upstreams/` or the legacy `Upstreams/`
spelling) be **installed** — `install_upstreams` reads the recipe files and configures
every declared upstream as a named git remote, fanning `origin` push URLs out to them.
Skipping that invocation breaks §2.1 (multi-upstream push is the norm) **silently**: the
recipes are still on disk, the repository still builds, and the only observable
difference is that a push lands on one mirror instead of all of them.

The gate therefore asserts the JOIN between the two facts `install_upstreams` is supposed
to make agree — what the tree DECLARES and what the repository has INSTALLED.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | the tree declares upstreams (`upstreams/`-or-`Upstreams/` × `*.sh` recipes); with none declared the gate is an honest SKIP (exit 3), never a PASS |
| `C2` | structural | every recipe declares `UPSTREAMABLE_REPOSITORY="…"` — a recipe that declares nothing installs nothing |
| `C3` | structural | every declared URL is configured as a **push URL** of some git remote; a declared-but-unconfigured URL *is* the skipped invocation |
| `C0` | instrument | the URL-matching instrument is certified **both ways** against the repository's own configured URL set |

`C3` is the §11.4.196(F) "configured ≠ in use" gap applied to upstreams: the tree says the
mirror exists, the repository cannot push to it.

## Prerequisites
- `git` on the host; `--root` must be the **top** of its work tree (a nested path would
  judge another repository's remotes, so the gate reports BLIND for it).
- The caller's repository-locating `GIT_*` variables are scrubbed first, so the read is
  always this root's.

## Usage examples
```bash
# this repository
scripts/gates/cm_install_upstreams_on_clone.sh

# a consumer checkout, quiet
scripts/gates/cm_install_upstreams_on_clone.sh --root ../myproject --quiet

# a tree that uses the legacy directory name explicitly
scripts/gates/cm_install_upstreams_on_clone.sh --dir Upstreams
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (nothing declared) · `64` usage.

## Edge cases
- **No `upstreams/` directory** ⇒ `SKIP` (exit 3). §11.4.36 binds only a tree that
  contains the recipes; a null is not a PASS.
- **An `upstreams/` directory with no `*.sh`** ⇒ `SKIP`, with the reason stated.
- **The legacy `Upstreams/` spelling** is accepted automatically when `upstreams/` is
  absent (§11.4.29 transition). Both present ⇒ the new spelling wins.
- **A recipe with no `UPSTREAMABLE_REPOSITORY`** ⇒ `C2` FAIL, naming the file.
- **No remotes at all** ⇒ `BLIND`: "declared but not installed" cannot be distinguished
  from "no remotes", so the gate claims nothing.
- **A non-git directory** ⇒ `BLIND`, exit 2.

## Internal behaviour
1. Resolve the upstreams directory (new spelling first, legacy second) and collect the
   recipes into a scratch list.
2. Read the repository's **push** URLs only (`git remote -v`, `(push)` rows, sorted) —
   a fetch-only remote is not an installed push target.
3. Certify the matcher: a URL just read from the repository MUST be found (the instrument
   can see a positive) and a fabricated URL MUST NOT be (it does not match everything).
   Either needle failing ⇒ `BLIND`.
4. For each recipe, extract the declared URL, then require it to be present in the
   configured push set.

**Measured on this tree (2026-12-06):** 8 recipes under `upstreams/`, 10 configured push
URLs, every declared URL installed ⇒ PASS.

## Related scripts
- `upstreams/*.sh` — the recipe files whose declared URLs this gate joins against.
- `scripts/sync/verify_upstream_parity.sh` — §11.4.299, the **next** link: after a push,
  reads back that every upstream actually carries the landed tip.
- `scripts/gates/cm_install_upstreams_on_clone_mutation_test.sh` — the paired §1.1
  mutation test (6 cases + 5 mutants), built on throwaway git repositories.

## Honest boundary
This proves the **declared** upstreams are installed as push targets. It does NOT prove a
remote is reachable, that a push succeeds, that remote names follow any convention, or
that `origin` fans out to all of them — parity after a push is §11.4.299's subject, read
back by `verify_upstream_parity.sh`, and is never implied here.

**Last verified:** 2026-12-06 (gate exit 0; mutation pair `pass=11 fail=0`).
