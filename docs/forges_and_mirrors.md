# Forges and mirrors

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T17:03:24Z |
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
`config/release.conf` with the release engine's own line rules.

Every URL must first match an allowlist grammar, and which program reads the
URL is part of the grammar. A recipe URL is read by git and ssh; a `TARGET`
api-base and a branch-protection api-base are read by curl, which reads a
scheme-less `git.m3w.org:x@codeberg.org` as user `git.m3w.org:x` on host
`codeberg.org`, where git would read the scp host `git.m3w.org`. So an
api-base has its own grammar: `http(s)://host[:port][/path]`, no `@` anywhere,
no scheme-less or scp form, and the character and host rules below. A recipe
URL must match the git grammar, because git, curl and ssh are what connect and they
do not read a URL the way a simple parser does: `https://codeberg.org#@github.com/x`
and `https://codeberg%2eorg/x` reach codeberg.org, while a lexical parser reads
`github.com` and `codeberg%2eorg`. The grammar is `scheme://[user@]host[:port][/path]`
(scheme `ssh`, `git+ssh`, `ssh+git`, `git`, `http` or `https`),
`[user@]host:path` or `/absolute/path`; the URL must be printable ASCII with no
blank and no `#`, `?`, `%`, backslash or `::`, carry at most one `@` and not
start with `-`; the host must be two or more DNS labels (one trailing dot
allowed) and not an IP literal in any notation. A URL outside the grammar is a
FAIL, never a PASS. The host of an accepted URL must also be the host the
installer's own `url_host` reads (loaded from `install_upstreams.sh`). A URL is
excluded when that host, one trailing dot removed, is `codeberg.org` or a
subdomain of it, or when the installer would name its remote `codeberg`. A
remote name in `PUSH_REMOTES` or a built-in branch-protection target name is
excluded when it is `codeberg` in any case, or the installer's collision form
`codeberg_<suffix>`. A project with no policy file (every consuming project)
gets SKIP (exit 3), never PASS and never FAIL. Exit codes: 0 PASS, 1 FAIL,
2 BLIND, 3 SKIP, 64 usage.

The class census `docs/qa/no_codeberg_own_mirror_2026-12-09/url_host_census.py`
runs 92 URL shapes in 18 families (16 shape families plus positive and negative
controls) through git, curl and ssh in a no-network sandbox. Each URL is judged
twice: as a recipe (git and ssh read it) and as a `TARGET` api-base (curl reads
`<api-base>/api/v1/...`, whatever the shape). The census checks that the gate
never passes a URL a program would send to codeberg.org, and never passes a URL
whose host that program and the gate's own reading for that use disagree on.

The paired test `scripts/gates/cm_own_mirror_set_excludes_mutation_test.sh`
proves the gate fails when a Codeberg recipe, release target, push remote or
branch-protection target is put back (in every URL shape above), runs the
removal block of the next section on twelve checkout layouts under `bash` and
`bash -e`, and proves the
consumer recipe still installs a `codeberg` remote through the real
`install_upstreams.sh`.

## Existing checkouts

A checkout configured before 2026-12-09 can still carry a Codeberg remote
(named `codeberg`, or `codeberg_<org>` when the installer had to tell two apart)
and, when it was set up with `install_upstreams.sh`, a Codeberg push URL on
`origin`. Running `bash install_upstreams.sh` adds nothing for Codeberg any
more; remove the old configuration by hand, from the checkout's root:

```bash
cb='^([a-z][a-z0-9+.-]*://)?([^/@]*@)?([a-z0-9-]+\.)*codeberg\.org\.?([:/]|$)'
for r in $(git remote); do
  for k in url pushurl; do
    for u in $(git config --get-all "remote.$r.$k" | grep -iE "$cb" || true); do
      git config --unset-all --fixed-value "remote.$r.$k" "$u"
    done
  done
  if [ -z "$(git config --get-all "remote.$r.url" || true)" ]; then
    p="$(git config --get-all "remote.$r.pushurl" | head -n 1 || true)"
    if [ -n "$p" ]; then git config "remote.$r.url" "$p"; else git remote remove "$r"; fi
  fi
done
```

The pattern matches the HOST of a URL, in any case: `codeberg.org` or a
subdomain of it after an optional scheme and user, never `codeberg.org` in a
path. For every remote, whatever its name, the block deletes by its exact text
(`--fixed-value`, git 2.30 or later) every Codeberg fetch URL and every
Codeberg push URL. A remote left with no fetch URL then gets its first
remaining push URL as fetch URL, or is removed when it has none. So a remote
whose only URL was on Codeberg disappears, a second Codeberg fetch URL on
`origin` is dropped while its GitHub URL stays, and a remote that fetched from
Codeberg but pushed to GitLab keeps pointing at GitLab. The block exits 0 under
`bash` and under `bash -e` on every layout the paired test runs (twelve: an
installer `origin`, named remotes and no `origin`, `origin` without a Codeberg
push URL, `origin` whose only push URL is Codeberg, an upper-case
`CODEBERG.ORG` push URL, a GitHub URL with `codeberg.org` in its path, which is
kept, a `www.codeberg.org` push URL, a remote named
`codeberg_helixdevelopment`, a Codeberg fetch URL with a GitLab push URL, a
second fetch URL on Codeberg, a mixed-case scp URL, and a trailing-dot
Codeberg host).

## Honest boundary

The gate checks what this repository DECLARES. It does not read a developer's
local remotes, does not contact any forge and does not delete or archive the
existing repository on codeberg.org; what happens to that repository is an
operator action outside this tree.

It judges host NAMES. It cannot see what a name resolves to: a host that is a
DNS alias (CNAME) of codeberg.org, or a host your resolver points at
Codeberg's addresses, passes. IP literals are refused for that reason (an
address cannot be judged by name), and so are single-label hosts, because they
can be aliases in `~/.ssh/config` or `/etc/hosts`. Per-user git configuration
is outside the gate as well: a `url.<base>.insteadOf` rule or an ssh `Host`
alias can send an allowed URL elsewhere. Internationalised host names are
refused (non-ASCII); whether a given curl or ssh build would have mapped one to
codeberg.org was not established (the census build did not).
