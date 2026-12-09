# cm_own_mirror_set_excludes_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:00:00Z |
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
statement each FAIL; M6 zero release targets BLIND; gate mutants GM0-GM3
(identity, neutered matcher, broken host extractor, SKIP promoted to PASS); K1
the opt-in recipe `templates/upstreams/codeberg.sh.example` installs a
`codeberg` remote and a Codeberg push URL on `origin`.

## Honest boundary

It proves the gate's decisions on fixtures and the installer's local
configuration; it does not push to or contact any forge.
