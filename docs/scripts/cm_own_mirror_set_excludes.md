# cm_own_mirror_set_excludes.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T13:12:18Z |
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

`bash` and the files it reads: `config/own_mirror_policy.conf`,
`install_upstreams.sh` (three function definitions are loaded from it; the
installer is never run), `upstreams/*.sh`, `config/release.conf`,
`scripts/security/forge_branch_protect.sh` (run with `--list`, which sends
nothing) and `docs/forges_and_mirrors.md`. A `bash` on `/usr/bin:/bin` for the
recipe runner, and a writable `${TMPDIR:-/tmp}` for its needle recipe. No
network, no git, no credentials.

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
- No `config/release.conf`, no `PUSH_REMOTES` assignment, or an empty one:
  FAIL. The release engine then derives targets from, or pushes to, every git
  remote, which the gate cannot see.
- A recipe that exits non-zero when sourced, or reads an unset variable: FAIL
  (`install_upstreams.sh` runs under `set -uo pipefail` and refuses it too).
- An unknown policy line: BLIND, exit 2.
- No `install_upstreams.sh`, or one of its three parsing functions missing:
  BLIND (the gate cannot read URLs the way the installer does).
- No `bash` for the recipe runner: BLIND naming the runner, never a FAIL that
  blames a recipe.
- A URL with a trailing-dot host (`codeberg.org.`), a subdomain
  (`www.codeberg.org`), an `@` in the path or in the userinfo: FAIL, because the
  installer would install a `codeberg` remote for each.
- A host such as `codeberg.example.net`: FAIL when `codeberg` is an
  `EXCLUDED_REMOTE`, because the installer names its remote `codeberg`.
- A host such as `notcodeberg.org`: not matched (no dot before the excluded
  host, and the installer names it `notcodeberg`).

## Internal behaviour

C1 upstream recipe hosts: each recipe is sourced the way
`install_upstreams.sh` sources it (a subshell under `set -uo pipefail`, the
final `UPSTREAMABLE_REPOSITORY` captured by an EXIT trap), so a second
assignment or a computed host is judged as the installer would use it. The
gate adds one thing the installer does not do: it runs that subshell under
`env -i` with `PATH=/usr/bin:/bin`, so a recipe is judged with no caller
variables. C2
`config/release.conf`, parsed with the release engine's own line rules (`#`
comment, trimmed line, blanks removed from the key, trimmed value): every
TARGET host, an empty api-base resolved to the platform's default host as the
engine does (`codeberg` to codeberg.org), and every name of every
`PUSH_REMOTES` assignment. C3 built-in branch-protection target names and
hosts. C4 the documentation page names every excluded host and carries the
statement "has NO <name> mirror", where <name> is the remote name the installer
gives that host (built from the policy, not written into the gate).

Host matching: the host is read with `install_upstreams.sh`'s own `url_host`
(the last `@` of the authority, the port dropped, lower-cased) and the remote
name with its own `base_name_for_host` and `normalise_token`. Each definition is
extracted from the installer (from its `name() {` line to the first line that is
exactly `}`) and loaded, so the gate and the installer cannot read a URL
differently. A URL is excluded when its host, with one trailing dot removed,
equals an `EXCLUDED_HOST` or ends in `.<EXCLUDED_HOST>`, or when the remote
name is an `EXCLUDED_REMOTE`.

Before any verdict the loaded extractor is certified on five known URLs (two of
them with an `@` in the path and in the userinfo), the matcher on every
`EXCLUDED_HOST` as given, with a trailing dot and as a subdomain, and on one
fabricated host that must NOT match, and the recipe runner on a needle recipe
(control needles, §11.4.273).

## Related scripts

- `scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh` (paired test)
- `install_upstreams.sh`, `scripts/release/release_all.sh`,
  `scripts/security/forge_branch_protect.sh`

## Honest boundary

The gate checks what the tree declares. It does not read local git remotes,
contact a forge, or touch the existing repository on codeberg.org. Recipes are
sourced with an empty environment, so a recipe that picks its URL from the
caller's environment is judged as it behaves with none. The installer itself
does not clear the environment, so such a recipe can behave differently under
the installer; that difference is not judged. Host matching follows the
installer's parsing; a URL shape the installer itself cannot parse is judged
by what the installer would make of it, not by intent.
