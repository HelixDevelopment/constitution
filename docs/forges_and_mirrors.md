# Forges and mirrors

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:42:11Z |
| Status | active |

## Table of contents

- [The rule in one sentence](#the-rule-in-one-sentence)
- [The Constitution's own mirror set](#the-constitutions-own-mirror-set)
- [What stays for consuming projects](#what-stays-for-consuming-projects)
- [How it is enforced](#how-it-is-enforced)
- [Existing checkouts](#existing-checkouts)
- [Honest boundary](#honest-boundary)

## The rule in one sentence

**The Constitution project itself has NO Codeberg mirror (operator decision
2026-12-09); Codeberg support remains for projects that incorporate the
Constitution.**

## The Constitution's own mirror set

The repository's own upstreams are the recipes under `upstreams/*.sh`; that
directory is the source of truth and `bash install_upstreams.sh` turns it into
git remotes. Since 2026-12-09 it declares seven upstreams on five hosting
services and none on `codeberg.org`:

| Recipe | Host |
| --- | --- |
| `github.sh` (primary) | github.com (HelixDevelopment) |
| `vasic_digital_github.sh` | github.com (vasic-digital) |
| `gitlab.sh` | gitlab.com (helixdevelopment1) |
| `vasic_digital_gitlab.sh` | gitlab.com (vasic-digital) |
| `gitflic.sh` | gitflic.ru |
| `gitverse.sh` | gitverse.ru |
| `m3w.sh` | git.m3w.org |

The same exclusion applies to the other places this repository declares its
own forges:

- `config/release.conf`: no `codeberg` in `PUSH_REMOTES` and no `codeberg`
  `TARGET` row (seven release targets).
- `scripts/security/forge_branch_protect.sh`: no built-in `codeberg` target and
  `codeberg` is not on the apply allowlist.

The exclusion is DATA in `config/own_mirror_policy.conf`
(`EXCLUDED_HOST=codeberg.org`, `EXCLUDED_REMOTE=codeberg`).

## What stays for consuming projects

Nothing in a consuming project's Codeberg support changed:

- `templates/upstreams/codeberg.sh.example`: an opt-in upstream recipe. Copy it
  to your project's `upstreams/codeberg.sh`, set `OWNER/REPO`, and run
  `bash install_upstreams.sh`.
- `install_upstreams.sh` still recognises `codeberg.org` URLs and names the
  remote `codeberg`.
- The release engine (`scripts/release/release_all.sh`) keeps the `codeberg`
  platform: it derives a Codeberg target from a project's remotes or takes a
  `TARGET=codeberg|https://codeberg.org|OWNER/REPO|CODEBERG_GITEA_TOKEN` row from
  the project's own `config/release.conf`.
- The Gitea/Forgejo forge adapter (`scripts/forge/providers/gitea.sh`), the
  Gitea release publisher (`scripts/release_publish_gitea.sh`), the issue-sync
  Gitea adapter (`scripts/issue_sync/adapters/gitea.py`) and the host table
  `config/forge/hosts.tsv` keep their Codeberg rows and tests.
- `forge_branch_protect.sh` still binds `CODEBERG_GITEA_TOKEN` to
  `codeberg.org`, so a targets file (`FORGE_PROTECT_TARGETS_FILE`) may name a
  Codeberg repository for `probe` and `plan`.

## How it is enforced

`scripts/gates/cm_own_mirror_set_excludes.sh` (gate
`CM-OWN-MIRROR-SET-EXCLUDES`) reads `config/own_mirror_policy.conf` and fails
when an excluded host or remote appears in `upstreams/*.sh`,
`config/release.conf` or the built-in branch-protection targets, when
`config/release.conf` or its `PUSH_REMOTES` is missing (the release engine
would then use every git remote), or when this page stops naming the excluded
host. Recipes are read by sourcing them as `install_upstreams.sh` does (a
subshell under `set -uo pipefail`; the gate also clears the environment), and
`config/release.conf` with the release engine's own line rules. The host of
every URL is read with the installer's own `url_host` and `base_name_for_host`,
loaded from `install_upstreams.sh`, so any URL the installer would turn into a
`codeberg` remote is refused: a trailing dot (`codeberg.org.`), a subdomain
(`www.codeberg.org`), an `@` in the path or in the userinfo, and any host the
installer names `codeberg`. A project with no policy file (every consuming
project) gets SKIP (exit 3), never PASS and never FAIL. Exit codes: 0 PASS,
1 FAIL, 2 BLIND, 3 SKIP, 64 usage.

The paired test `scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh`
proves the gate fails when a Codeberg recipe, release target, push remote or
branch-protection target is put back (in every URL shape above), runs the
removal block of the next section on three checkout layouts, and proves the
consumer recipe still installs a `codeberg` remote through the real
`install_upstreams.sh`.

## Existing checkouts

A checkout configured before 2026-12-09 can still carry a `codeberg` remote
and, when it was set up with `install_upstreams.sh`, a Codeberg push URL on
`origin`. Running `bash install_upstreams.sh` adds nothing for Codeberg any
more; remove the old configuration by hand, from the checkout's root:

```bash
git remote remove codeberg 2>/dev/null
if git remote get-url --all --push origin 2>/dev/null | grep -q 'codeberg\.org'; then
  git remote set-url --delete --push origin 'codeberg\.org'
fi
```

The second step runs only when `origin` exists and still lists a Codeberg push
URL, so the block exits 0 on every layout: a checkout with `origin` set up by
`install_upstreams.sh`, a checkout with named remotes and no `origin`, and a
checkout whose `origin` has no Codeberg push URL. The paired test runs this
block verbatim on all three layouts.

## Honest boundary

The gate checks what this repository DECLARES. It does not read a developer's
local remotes, does not contact any forge and does not delete or archive the
existing repository on codeberg.org; what happens to that repository is an
operator action outside this tree.
