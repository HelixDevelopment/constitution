# cm_own_mirror_set_excludes_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:42:11Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases](#cases)
- [Honest boundary](#honest-boundary)

## Overview

The paired §1.1 meta-test for `cm_own_mirror_set_excludes.sh`
(`CM-OWN-MIRROR-SET-EXCLUDES`). It proves the gate fails when Codeberg is put
back into the Constitution's own mirror set, and proves Codeberg support for
consuming projects still works through the real `install_upstreams.sh`.

## Prerequisites

`bash`, `git`, `python3`. No network: every fixture is a scratch copy, and the
consumer case only edits local git config in a scratch repository.

## Usage examples

```sh
bash scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh
bwrap --dev-bind / / --unshare-net bash scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh
```

Prints one `ok`/`FAIL` line per case and `SUMMARY pass=N fail=M`; exit 0 only
when every case passed.

## Cases

G1 real repository PASS; G2 consumer project SKIP; M1-M5 a Codeberg recipe,
push remote, release target, branch-protection target or the missing docs
statement each FAIL; M6 zero release targets BLIND; M7 a built-in
branch-protection target with another name (`cb_mirror`) on codeberg.org FAIL.
TB1-TB6 (the re-add shapes of review r1, each honoured by the real consumer of
the file) each FAIL: a codeberg TARGET with an empty api-base, a TARGET line
with leading blanks, `PUSH_REMOTES = ... codeberg`, a second
`UPSTREAMABLE_REPOSITORY` assignment in a recipe, the `PUSH_REMOTES` line
deleted, `config/release.conf` absent (TB5b), and a recipe with a computed
host. Gate mutants GM0-GM3 (identity, neutered matcher, broken host extractor,
SKIP promoted to PASS) and the reviewer mutant OM1 (the C3 host check deleted,
killed by M7). A mutant whose anchor text is not found in the gate is a FAIL of
the test, never a caught mutant. K1 the opt-in recipe
`templates/upstreams/codeberg.sh.example` installs a `codeberg` remote and a
Codeberg push URL on `origin`.

## Honest boundary

It proves the gate's decisions on fixtures and the installer's local
configuration; it does not push to or contact any forge.
