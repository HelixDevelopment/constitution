# cm_own_mirror_set_excludes.sh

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview

The `CM-OWN-MIRROR-SET-EXCLUDES` gate. Operator decision 2026-12-09: the
Constitution project itself has NO Codeberg mirror; projects that incorporate
the Constitution keep Codeberg support. The policy is DATA in
`config/own_mirror_policy.conf`; the gate fails when an excluded host or remote
name appears where this repository declares its own forges. See
[forges and mirrors](../forges_and_mirrors.md).

## Prerequisites

`bash` and the files it reads: `config/own_mirror_policy.conf`, `upstreams/*.sh`,
`config/release.conf`, `scripts/security/forge_branch_protect.sh` (run with
`--list`, which sends nothing) and `docs/forges_and_mirrors.md`. No network,
no git, no credentials.

## Usage examples

```sh
bash scripts/gates/cm_own_mirror_set_excludes.sh
bash scripts/gates/cm_own_mirror_set_excludes.sh --root /path/to/checkout --quiet
```

Exit codes: 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP (no policy file: a consuming
project), 64 usage error. 2 and 3 are never a pass.

## Edge cases

- No `config/own_mirror_policy.conf` (every consuming project): SKIP, exit 3.
- A policy file with no `EXCLUDED_HOST` row: BLIND.
- A recipe directory, release config or target list that parses to zero rows:
  BLIND, never a clean pass.
- An unknown policy line: usage error, exit 64.

## Internal behaviour

C1 upstream recipe hosts, C2 `config/release.conf` TARGET hosts and
`PUSH_REMOTES` names, C3 built-in branch-protection target names and hosts, C4
the documentation page names every excluded host and carries the statement.
Before any verdict the host extractor is certified on three known URLs and the
matcher on one fabricated host (control needles, §11.4.273).

## Related scripts

- `scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh` (paired test)
- `install_upstreams.sh`, `scripts/release/release_all.sh`,
  `scripts/security/forge_branch_protect.sh`

## Honest boundary

The gate checks what the tree declares. It does not read local git remotes,
contact a forge, or touch the existing repository on codeberg.org.
