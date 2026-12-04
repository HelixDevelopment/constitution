# `release_all.sh` — user guide

| Field | Value |
|---|---|
| Revision | 11 |
| Last modified | 2026-12-04T14:20:41Z |
| Status | active |
| Authority | Tool documentation; no new anchor. §11.4.151 (version naming), §11.4.230(F) (release train), §11.4.290 (provisional labelling), §11.4.299 (upstream parity), §11.4.10 (credentials), §11.4.18, §11.4.44 govern. |
| Scope | Any project that incorporates the Constitution, and the Constitution itself. |

## Overview

`scripts/release/release_all.sh` is the ONE command that takes a git work tree from "uncommitted
work" to "released, published on every platform we can reach, next version opened".

It is **not** Constitution-specific. The engine reads everything that differs between projects from
the project it is run in:

- **The project is whatever git says it is.** `PROJECT_ROOT` comes from
  `git rev-parse --show-toplevel`, so running `scripts/release.sh` from any checkout releases *that*
  checkout. The script also compares the resolved project root against its own resolved location
  (following symlinks at the top of the file) to decide whether it is running **inside the
  Constitution itself** or **inside a consumer project**. That flag affects only the wording of the
  preflight report — the behaviour is identical.
- **The tag prefix, changelog path and release targets** come from the project's own
  `config/release.conf`, or are derived from the project's own tags and git remotes when that file
  is absent.
- **Preparation and validation steps** are each gated on the corresponding script existing in the
  project, so a project without the Constitution's tooling simply skips the steps it does not have
  (§11.4.96 latent binding).

The Constitution's own targets live in `config/release.conf` at this repository's root; a consumer
project carries its own file (or none, and derives from remotes).

**Default mode is a dry run.** Nothing is committed, tagged or published unless consent is given
(`--yes` / `-y`, or an interactive `y` at the prompt).

## The eight phases

Every phase prints `=== N/8 <name>` before it acts, so a log reader can see exactly where a run
stopped.

| # | Phase | What it does | What it refuses |
|---|---|---|---|
| 1 | `PREFLIGHT` | reports the project, whether it is the Constitution, the current tag, the derived next tag, the release tag and class, the config file, the number of distinct repository URLs, every target annotated `[will publish]` or `[SKIP — <VAR> absent]`, a `publishable targets: N of M` summary, the platform filter, and each token **present/absent by variable NAME**; checks `git`, `curl`, `python3`; notes when `gh` is absent | not inside a git work tree (2); unknown argument (2); unknown platform name (2); unreadable `--conf` file (2); unknown config key (2); a `TARGET` row with an unknown platform or no owner/repo slot (2); no version tag to derive a prefix from (2); no tag matching the prefix (2); a tag whose remainder is not a version (2); a missing required tool (2); `--publish-only` naming a tag that does not exist locally (2); an explicit `--tag` that already exists (1); no release targets at all (2) |
| 2 | `COMMIT pending work` | commits anything uncommitted so the tag is cut from a clean tree (a clean tree is a no-op, not an error) | a failing `git add`/`git commit` (1) |
| 3 | `PREPARE release artifacts` | promotes the changelog's `## Unreleased` heading to `## <tag> — <date> — PROVISIONAL pre-release` (or `— release` for `--production`), appends a fresh `## Unreleased … development toward <next>` heading, then runs whichever of the project's tooling exists: `scripts/testing/sync_issues_docs.sh`, `scripts/testing/update_readme_doc_links.sh`, `scripts/badges/compute_badges.sh --write`, `scripts/run_full_suite.sh --generate-manifest --write` — each gated on that script being **executable** — and `scripts/doc_revision_bump.sh` (gated only on the file existing) per `docs/scripts/*.md` | nothing — a preparation step that fails prints `WARNING` with the last line of its log and the run continues |
| 4 | `VALIDATE` | `compute_badges.sh --check` and `run_full_suite.sh --verify-manifest` when those scripts exist; with `--with-retest` also `run_full_suite.sh --include-heavy` (the §11.4.40 heavy suite) | **any validation failure aborts the run before the tag** (1), naming `/tmp/val_*.log` |
| 5 | `COMMIT + PUSH the prepared release` | commits the prepared work, then pushes through `scripts/sync/push_all_upstreams.sh --apply` (falling back to `git push --all`) | a failing release commit (1); a failing `push_all_upstreams.sh` (1) — a release whose commits are not on every upstream is not released (§11.4.299) |
| 6 | `TAG <tag>` | delegates to `scripts/release/tag_and_release.sh --tag <tag> --yes` when present, else `git tag -a` plus a push of the tag to `origin` | a dirty tree at tag time unless `--allow-dirty` (1); a failing tagger (1) |
| 7 | `PUBLISH platform releases` | one `PASS`/`SKIP`/`FAIL` line per target, in config/remote order, filtered by `--platforms` | nothing — a platform `FAIL` is recorded and the run continues, because the tag is already public |
| 8 | `HANDOVER — open the next development cycle` | ensures the `## Unreleased … development toward <next>` heading exists, commits it, pushes it again | nothing — a failed handover push prints `WARNING` |

`--publish-only` replaces phases 2–6 with a single `SKIPPED` line and skips phase 8 as well.

## Prerequisites

- A git work tree, with `git`, `curl` and `python3` on `PATH` (all three are checked; missing is
  exit `2`).
- `~/api_keys.sh` holding the platform tokens **by variable name**. The file is sourced with
  `set -a` so the values reach the child processes (`gh`, `curl`); values are never printed — a dry
  run shows `***`. When the file is absent the run says so and every platform reports `SKIP`.
- Either `config/release.conf` with at least one `TARGET` row, or at least one git remote on a
  supported platform. With neither, the run is an environment error (exit `2`).
- A tag to derive the next version from (see below). `--tag` still requires the prefix machinery to
  resolve, but removes the "next version" step.
- Optional: `gh` for the GitHub CLI path (the REST fallback is built in), `glab` is not used —
  GitLab publishing is the REST API.
- Optional, and used only when present and executable: `scripts/release/tag_and_release.sh`,
  `scripts/sync/push_all_upstreams.sh`, `scripts/badges/compute_badges.sh`,
  `scripts/run_full_suite.sh`, `scripts/testing/sync_issues_docs.sh`,
  `scripts/testing/update_readme_doc_links.sh`. `scripts/doc_revision_bump.sh` only has to exist
  (not be executable) to be used. The default path in each case is the plain `git`/`gh`/`curl`
  equivalent named in that phase.

## Usage examples

```bash
# full dry run: prints every phase, every target, every token state — touches nothing
bash scripts/release.sh

# interactive real release: prompts, listing every platform and repository it will publish to
bash scripts/release.sh --release

# unattended real release (automation; implies --release)
bash scripts/release.sh --yes

# a production release with the heavy §11.4.40 retest as the validation gate (hours)
bash scripts/release.sh --yes --production --with-retest

# only three platforms, leaving the other targets untouched
bash scripts/release.sh --yes --platforms "github gitlab codeberg"

# only some providers are configured (a token is missing or a provider is not used):
# it publishes to the ones that work, SKIPs the rest, and exits 0 if nothing else failed
bash scripts/release.sh --yes

# rehearse a narrow run without writing anything
bash scripts/release.sh --platforms "github gitlab"

# commit + tag + handover, no platform releases
bash scripts/release.sh --yes --no-publish

# re-publish ONE platform for the EXISTING tag after fixing its token:
# no commit, no new tag, no handover, no prompt
bash scripts/release.sh --yes --publish-only --platforms github

# re-publish every platform for the existing tag (idempotent: existing releases report SKIP)
bash scripts/release.sh --yes --publish-only

# an explicit tag instead of the derived one (refused if it already exists)
bash scripts/release.sh --yes --tag helixconstitution-v73.7

# a different configuration file
bash scripts/release.sh --conf /path/to/release.conf
```

`scripts/release.sh` is a symlink to this engine and forwards every argument, so both paths behave
identically. Inside this repository the symlink is `scripts/release.sh -> release/release_all.sh`.

## Flags

| Flag | Meaning |
|---|---|
| `--release` | perform a REAL release: ask for interactive confirmation listing every platform and repository, then proceed on `y`. This is what `/release` runs. |
| `--yes`, `-y` | real release without asking (implies `--release`) — for automation and for `/release --yes` |
| `--dry-run` | print every action, change nothing (the default when no consent flag is given) |
| `--tag TAG` | release an explicit tag instead of the derived next version; refused (exit 1) if the tag already exists |
| `--with-retest` | run the heavy full-suite retest (`run_full_suite.sh --include-heavy`) as the validation gate (§11.4.40) |
| `--production` | label the release a full release (`CLASS=release`) |
| `--prerelease` | label the release a provisional pre-release (the default) |
| `--no-publish` | skip phase 7 (commit, tag and handover only) |
| `--platforms "LIST"` | restrict the target list to a subset: `github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee`, or `all` (default). Targets not selected are not contacted at all. An unknown name is refused (exit 2) with the known set named |
| `--publish-only` | publish an EXISTING tag: no commit, no new tag, no handover |
| `--allow-dirty` | permit an uncommitted tree at tag time (off by default) |
| `--conf FILE` | read target/tag configuration from `FILE` instead of `<project>/config/release.conf` |
| `--quiet` | suppress per-step detail (`say`); phase headers, per-platform results, errors and the summary still print |
| `-h`, `--help` | print the header block (purpose, usage, inputs, outputs, side-effects, exit codes) and exit 0 |

Flags are processed left to right and the last one wins: `--yes --dry-run` is a dry run;
`--dry-run --yes` is a real release.

`--publish-only` needs consent too — it skips the prompt but it is still governed by `DO_IT`. A bare
`--publish-only` (or `--release --publish-only`) therefore prints the dry-run form of every publish
call and publishes nothing; use `--yes` / `-y` to actually re-publish.

## Configuration file

`config/release.conf` is DATA, never code, and contains **no credential** — only the NAME of the
variable that holds one (§11.4.10). The parser accepts `KEY=VALUE`, strips `#` comments (whole-line
and trailing), and recognises four keys; any other key is exit `2`.

| Key | Meaning |
|---|---|
| `TAG_PREFIX` | the prefix every version tag carries (§11.4.151) |
| `CHANGELOG` | repository-relative changelog path; the release notes are the tag's section of it (default `CHANGELOG.md`) |
| `TARGET` | one row per release target: `platform\|api-base\|owner/repo\|token-variable-name` |
| `PUSH_REMOTES` | optional, space-separated remote NAMES the tagger should push to (one per distinct push URL); every name must be a configured remote or the run is exit `2`. Absent, the tagger picks one remote name per distinct push URL itself. |

Annotated example (the Constitution's own file):

```bash
# The prefix versions carry. Without it the script derives a prefix from the newest version tag.
TAG_PREFIX=helixconstitution-v

# Release notes are taken from this tag's section of this file.
CHANGELOG=CHANGELOG.md

# platform | api-base | owner/repo | token variable name
# github  — `gh` CLI first, REST POST /repos/<slot>/releases as the fallback
TARGET=github|https://api.github.com|HelixDevelopment/constitution|GITHUB_TOKEN_PR_WRITE
TARGET=github|https://api.github.com|vasic-digital/HelixConstitution|GITHUB_TOKEN_PR_WRITE

# gitlab — the project path is URL-encoded by the script; rows use the plain `group/project` form
TARGET=gitlab|https://gitlab.com|helixdevelopment1/helixconstitution|GITLAB_TOKEN
TARGET=gitlab|https://gitlab.com|vasic-digital/HelixConstitution|GITLAB_TOKEN

# gitea-family
TARGET=codeberg|https://codeberg.org|HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN
TARGET=m3w|https://git.m3w.org|Helix/constitution|M3W_GITEA_TOKEN

# gitflic — api.gitflic.ru, `Authorization: token`, POST /project/{owner}/{project}/release
TARGET=gitflic|https://api.gitflic.ru|helixdevelopment/helixconstitution|GITFLIC_TOKEN

# gitverse — api.gitverse.ru, `Authorization: Bearer`, POST /repos/{owner}/{repo}/releases, and the
#            REQUIRED `Accept: application/vnd.gitverse.object+json;version=1` on every request
TARGET=gitverse|https://api.gitverse.ru|helixdevelopment/HelixConstitution|GITVERSE_TOKEN
```

Honest boundary on the columns: the token-name column IS honoured by every publisher except
`gitflic` (whose request header reads `GITFLIC_TOKEN` directly, so a renamed column there changes the
preflight and the `SKIP` line but not the credential the request sends). The `api-base` column is
honoured by `github`, `gitlab`, the Gitea family, `gitverse`, `gitflic`, `bitbucket`, `azuredevops`,
`codecommit` and `gitee`; every publisher resolves its credential through the column
(`${!3}` indirect expansion), so a renamed column works on every platform — `codecommit` is the one
exception in a different sense: it has no HTTP credential at all and uses the `aws` CLI's own chain.
When a column is left empty the platform's conventional value is used, which is the one the derivation
map names: `GITHUB_TOKEN_PR_WRITE` (with `GITHUB_TOKEN` accepted as the fallback
for the default variable only), `GITLAB_TOKEN`, `CODEBERG_GITEA_TOKEN`, `M3W_GITEA_TOKEN`,
`GITFLIC_TOKEN`, `GITVERSE_TOKEN`, `BITBUCKET_TOKEN`, `AZURE_DEVOPS_TOKEN`, `AWS_PROFILE`, `GITEE_TOKEN`.

## Targets derived from remotes (no config, or a config with no `TARGET` rows)

`git remote -v` push URLs (`awk '$3=="(push)"{print $2}' | sort -u`) are parsed and mapped:

1. a trailing `.git` is stripped, and so is any `ssh://`, `git://`, `https://` or `http://` scheme;
2. everything up to and including the last `@` is dropped (the `git@` user part);
3. the host is everything up to the first `:` or `/`;
4. the remaining `owner/repo` path has a leading `:port/`, `:` or `/` stripped.

The three shapes that matter all normalise to the same pair:

| Remote URL form | host | slot |
|---|---|---|
| `git@github.com:vasic-digital/HelixConstitution.git` (scp-style) | `github.com` | `vasic-digital/HelixConstitution` |
| `ssh://git@gitlab.com:2222/helixdevelopment1/helixconstitution.git` | `gitlab.com` | `helixdevelopment1/helixconstitution` |
| `https://codeberg.org/HelixDevelopment/constitution` | `codeberg.org` | `HelixDevelopment/constitution` |

Host map:

| Host | Platform | API base | Token variable |
|---|---|---|---|
| `github.com` | `github` | `https://api.github.com` | `GITHUB_TOKEN_PR_WRITE` |
| `gitlab.com` | `gitlab` | `https://gitlab.com` | `GITLAB_TOKEN` |
| `codeberg.org` | `codeberg` | `https://codeberg.org` | `CODEBERG_GITEA_TOKEN` |
| `git.m3w.org` | `m3w` | `https://git.m3w.org` | `M3W_GITEA_TOKEN` |
| `gitflic.ru` | `gitflic` | `https://api.gitflic.ru` | `GITFLIC_TOKEN` |
| `gitverse.ru` | `gitverse` | `https://api.gitverse.ru` | `GITVERSE_TOKEN` |
| `bitbucket.org` | `bitbucket` | `https://api.bitbucket.org/2.0` | `BITBUCKET_TOKEN` |
| `dev.azure.com`, `*.visualstudio.com` | `azuredevops` | `https://dev.azure.com` | `AZURE_DEVOPS_TOKEN` |
| `git-codecommit.*.amazonaws.com` | `codecommit` | `aws` (no URL; the AWS CLI) | `AWS_PROFILE` |
| `gitee.com` | `gitee` | `https://gitee.com/api/v5` | `GITEE_TOKEN` |

Three path shapes are normalised before the slot reaches a publisher, so every publisher receives an
`owner/repo`-like slot (`url_host_slot`):

| Remote URL | Normalised to |
|---|---|
| `ssh.dev.azure.com:v3/<org>/<project>/<repo>` | host `dev.azure.com`, slot `<org>/<project>/<repo>` (the `v3/` prefix is stripped) |
| `https://dev.azure.com/<org>/<project>/_git/<repo>` | host `dev.azure.com`, slot `<org>/<project>/<repo>` (`_git/` is removed) |
| `https://git-codecommit.<region>.amazonaws.com/v1/repos/<repo>` | host `git-codecommit.<region>.amazonaws.com`, slot `<repo>` (`v1/repos/` is stripped) |

Measured live on 2026-12-04 in a scratch repository with those five remotes and no tokens: one `target:`
line each, `bitbucket myws/myrepo`, `gitee myorg/myrepo4`, `azuredevops myorg2/myproj2/myrepo2` (HTTPS
`_git` form), `azuredevops myorg/myproj/myrepo` (SSH `v3` form) and `codecommit myrepo3`, summarised as
`publishable targets: 0 of 5 (the rest are skipped, not failures)`.

A host that is not in the map is reported as `remote not a release platform: <host> (<slot>)` and
skipped — never silently published somewhere unexpected, and never counted as a target. Targets are
deduplicated on platform + slot, so several remote names pointing at the same repository (an old
name the forge still answers to, an `origin`/`upstream` pair) collapse to one publish call.

Config rows, when present, are used instead of derivation. Mixed operation is not offered: it is
either the config's rows or the remotes.

## Partial provider coverage

A user rarely has every provider configured, so this is the normal case, not a degenerate one. The
target list is exactly the `TARGET` rows in the config, or exactly the supported remotes when there is
no config — never a fixed platform roster. All ten providers are documented below; a provider that is
not configured is simply not a target.

- **Only the configured providers are attempted.** A platform with no `TARGET` row and no matching
  remote is not contacted and not reported. Nothing crashes, and nothing is invented on its behalf.
- **A configured provider without a credential is `SKIP`, not `FAIL`.** The publisher returns before
  any request with `SKIP <VAR> absent`; the preflight has already annotated that target
  `[SKIP — <VAR> absent]` (against `[will publish]` for a target with a credential) and summarised it
  as `publishable targets: N of M (the rest are skipped, not failures)`.
- **`SKIP` never changes the exit code.** A run whose only non-`PASS` lines are `SKIP`s still ends
  `RELEASE COMPLETE` with exit `0`. Measured 2026-12-04 in a scratch repository with two configured
  targets and no tokens: `published: 0   skipped: 2   failures: 0`, `RELEASE COMPLETE`, exit `0`, plus
  the honest line `NOTHING PUBLISHED — 2 configured target(s) were skipped …`. The tag still goes out;
  no platform release does. The exit code reflects only real failures — a platform `FAIL`, a failed
  validation, a failed push, or an abort.
- **A run that publishes nothing says so, twice.** The summary block is always
  `published: N   skipped: N   failures: N` plus `evidence:  docs/qa/releases/<tag>.md`; when the
  published count is zero and the skipped count is not, the completion line becomes
  `RELEASE COMPLETE — <tag> (tagged and pushed)` followed by the notice
  `NOTHING PUBLISHED — <k> configured target(s) were skipped (no credential, or the provider` / `needs
  other tooling). The TAG exists on every upstream; no platform release was created.` A bare
  `RELEASE COMPLETE` therefore always means the tag *and* at least one platform release. A dry run
  with the same shape prints the two preflight notice lines instead: `NOTE: no configured platform has
  a usable credential — this run will TAG and open the next cycle` and `but will NOT publish a platform
  release. Add a token to ~/api_keys.sh to change that.`
- **CodeCommit is decided by tooling, not by a token.** A `codecommit` target is counted publishable
  only when the `aws` CLI answers `command -v aws`; the token check is overridden for that platform,
  so the annotation still reads `[SKIP — AWS_PROFILE absent]` even when `AWS_PROFILE` is set and only
  the CLI is missing. The publisher's own line states the real reason.
- **Releasing a subset deliberately.** `--platforms "github gitlab"` filters the target list itself,
  so unselected targets disappear from the preflight and are never contacted. Accepted names:
  `github`, `gitlab`, `codeberg`, `m3w`, `gitverse`, `gitflic`, `bitbucket`, `azuredevops`,
  `codecommit`, `gitee`, or `all` (the default); an unknown name is exit `2` with the known set named.
  The filter narrows *publishing* only — the commit, the push, the tag and the handover still apply to
  the whole repository.
- **Nothing configured at all** is an environment error (exit `2`, `no release targets: …`), not a
  silent local release.
- **A dry run writes nothing whatsoever** — no commit, no tag, no report, and not even the
  `docs/qa/releases/` directory (verified 2026-12-04: after a dry run in a clean scratch repository
  `git status --porcelain` was empty). So `--platforms` is safe to exercise in a dry run before it is
  used for real.

## Supported Git providers — all ten

The engine supports ten platforms. `PLATFORM_SET` in the engine is the authoritative list, and
`--platforms` rejects any name outside it:

```text
PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee"
unknown platform '<name>' (known: <the set>, or 'all')
```

"Release object" below is the point of the table. Six platforms have a first-class release object the
engine can create. **Four do not** — Bitbucket Cloud, Azure Repos, AWS CodeCommit and (for releases)
the release endpoints Gitee exposes are the four listed, of which the first three have no release
object at all; there `publish` means "verify the tag landed and report that", never "create a
release". Those publishers say so in their own result line, so a `PASS` there can never be misread as
a created release.

| `--platforms` name | Git host(s) auto-detected | API base | Auth scheme | Token variable | Release object? | What "publish" means |
|---|---|---|---|---|---|---|
| `github` | `github.com` | `https://api.github.com` | `GH_TOKEN` for `gh`; `Authorization: Bearer` for REST | `GITHUB_TOKEN_PR_WRITE` (`GITHUB_TOKEN` accepted as the fallback for the default variable only) | **yes** | create the release: `gh release create`, falling back to `POST /repos/<slot>/releases` |
| `gitlab` | `gitlab.com` | `https://gitlab.com` | `PRIVATE-TOKEN: <t>` | `GITLAB_TOKEN` | **yes** | create the release: `POST /api/v4/projects/<slot with / → %2F>/releases` |
| `codeberg` | `codeberg.org` | `https://codeberg.org` | `Authorization: token <t>` | `CODEBERG_GITEA_TOKEN` | **yes** | create the release: `POST /api/v1/repos/<slot>/releases` (Gitea family) |
| `m3w` | `git.m3w.org` | `https://git.m3w.org` | `Authorization: token <t>` | `M3W_GITEA_TOKEN` | **yes** | same publisher as `codeberg`, same endpoint shape |
| `gitverse` | `gitverse.ru` | `https://api.gitverse.ru` | `Authorization: Bearer`, plus the REQUIRED `Accept: application/vnd.gitverse.object+json;version=1` | `GITVERSE_TOKEN` | **yes** | probe `GET .../releases/tags/<tag>`, then `POST /repos/<slot>/releases` |
| `gitflic` | `gitflic.ru` | `https://api.gitflic.ru` | `Authorization: token <t>` (`Bearer` is rejected `403`) | `GITFLIC_TOKEN` | **yes** | create the release: `POST /project/<slot>/release`, no `/api/v1` prefix |
| `bitbucket` | `bitbucket.org` | `https://api.bitbucket.org/2.0` | `Authorization: Bearer` | `BITBUCKET_TOKEN` | **NO** | verify the tag (`GET /repositories/<slot>/refs/tags/<tag>`) and upload the notes to `/downloads` (best effort); `PASS` reads `tag present (Bitbucket has no release objects; tag verified)` |
| `azuredevops` | `dev.azure.com`, `*.visualstudio.com` (and `ssh.dev.azure.com` `v3` remotes, normalised) | `https://dev.azure.com` | HTTP Basic, empty user, PAT as the password (`curl -u ":<t>"`) | `AZURE_DEVOPS_TOKEN` | **NO** (Azure Releases live in Pipelines, not Repos) | verify the tag ref (`GET /<org>/<project>/_apis/git/repositories/<repo>/refs?filter=tags/<tag>&api-version=7.0`); slot is `org/project/repo`; `PASS` reads `tag present (Azure Repos has no release objects; tag verified)` |
| `codecommit` | `git-codecommit.<region>.amazonaws.com` | `aws` (no URL — the AWS CLI performs the call) | AWS SigV4 through the `aws` CLI, using its own credential chain | `AWS_PROFILE` | **NO** | verify the tag with the CLI (`aws codecommit get-repository`, then `list-tags-for-resource`); `SKIP` with the reason when the CLI is absent; `PASS` reads `tag present (CodeCommit has no release objects; tag verified)` |
| `gitee` | `gitee.com` | `https://gitee.com/api/v5` | token as a QUERY parameter — `?access_token=<t>`, not a header | `GITEE_TOKEN` | **yes** | create the release: `POST /repos/<slot>/releases?access_token=<t>` |

Honest boundary on the four new providers (`bitbucket`, `azuredevops`, `codecommit`, `gitee`): each is
**implemented to the provider's documented contract; not exercised live here.** This repository's
`config/release.conf` configures none of them (it carries `github` ×2, `gitlab` ×2, `codeberg`, `m3w`,
`gitflic`, `gitverse`), and `tests/release/test_release_all.sh` pins the GitFlic and GitVerse contracts
but has no per-provider case for these four. What IS verified live (2026-12-04) is their derivation
from remotes and their preflight `SKIP` annotation — see the host-map evidence above and
`tests/release/test_partial_providers.sh`.


## Tag derivation and the decimal-carry rule

The search is scoped by the prefix **on purpose**. Sorting every tag in a repository puts an
unrelated `v1.0.0` above `helixconstitution-v73.5`; stripping a prefix that does not match leaves the
version intact and bumps it into nonsense. An earlier revision did exactly that and produced
`helixconstitution-v0.0.1`.

1. **`TAG_PREFIX`** comes from `config/release.conf`. If there is none, the newest version-looking
   tag **by commit date** (`git for-each-ref --sort=-creatordate … | grep -E 'v[0-9]+\.[0-9]+'`) is
   taken and its prefix (everything up to and including the final `v` before the digits) is used.
   With no such tag the run is an environment error (exit 2): the script will not invent a starting
   version.
2. **`CUR_TAG`** is the highest tag matching `<prefix>[0-9]*` by version sort. No match is exit 2.
3. **The remainder must be a version.** `<prefix>` is stripped; the remainder must consist only of
   digits and dots, otherwise exit 2 — `refusing to guess a version`.
4. **`NEXT_VER`** is the decimal carry bump of `CUR_VER`: every position except the leftmost is a
   single digit `0..9`; adding 1 to the last position carries left through any `9`.
5. **`TAG`** is `--tag` when given, else `NEXT_TAG = <prefix><NEXT_VER>`. An existing tag is refused
   with exit 1 — `tag <tag> already exists — refusing to reuse a version` (§11.4.151).
6. **`--publish-only`** skips 4–5: `TAG` defaults to `CUR_TAG` and must exist locally.

Worked carry examples (§11.4.151):

| current | next |
|---|---|
| `v73.5` | `v73.6` |
| `v73.9` | `v74.0` |
| `v9.9.9` | `v10.0.0` |
| `v0.9.9` | `v1.0.0` |

A rollover is a carry, not a reset and not a skip: `0.0.9 → 0.1.0` is the immediate successor.

## Consent and confirmation

A release is irreversible in the ways that matter — a pushed tag, a public release — so the script
lists exactly what it is about to do and requires an explicit answer:

```text
  Release helixconstitution-v73.6 (prerelease) from constitution
  Platforms and repositories:
    - github    HelixDevelopment/constitution
    - github    vasic-digital/HelixConstitution
    - gitlab    helixdevelopment1/helixconstitution
    ...
  This will commit, push to every upstream, tag, and publish.
  Proceed? [y/N]
```

The list honours `--platforms`, so a filtered run lists only the targets it will actually touch. With
`--publish-only` an extra `Mode: PUBLISH ONLY (no commit, no new tag).` line is printed.

The answer is read from stdin when stdin is a terminal, otherwise from `/dev/tty` opened explicitly
on file descriptor 3 — `/dev/tty` is *reported* readable even with no controlling terminal, and the
failure only surfaces at read time, so the fd is opened first and "no terminal" is detected before
asking. The three outcomes are distinct:

| Answer / condition | Result |
|---|---|
| `y`, `Y`, `yes`, `YES` | proceeds (`DO_IT=1`) |
| anything else (`n`, a stray word) | `aborted by the operator — nothing was changed`, **exit 1** |
| an empty answer (EOF or bare Enter) | `no answer on the confirmation prompt — nothing was changed; re-run with --yes to release`, **exit 2** |
| no terminal available at all | `no terminal to confirm on — re-run with --yes (or -y) to release without a prompt`, **exit 2** |

`--yes` / `-y` grants consent up front and never prompts. **A dry run never prompts** — the prompt is
only reachable when a real run was requested, so `--release` with no `--yes` prompts and a bare
invocation does not.

## Platform contracts

Each publisher reports one line, `  <target>: PASS|SKIP|FAIL <detail>`, and every result is repeated
in the evidence report. No publisher fakes a result: a `FAIL` always carries the captured response
(truncated to 160 bytes), never a synthesized cause.

| Platform | Endpoint and auth | Payload | Result mapping |
|---|---|---|---|
| `github` | `GH_TOKEN=<tok> gh release create <tag> --repo <slot> --title <tag> --notes-file <notes> [--prerelease]`; fallback `POST https://api.github.com/repos/<slot>/releases` with `Authorization: Bearer`, `Accept: application/vnd.github+json` | `{tag_name, name, body, prerelease, draft:false}` | `200`/`201` PASS (`(gh)` or `(REST)`); `422`/`409` whose body contains `already_exists` → SKIP (idempotent re-run), otherwise FAIL; `401`/`403` and everything else FAIL |
| `gitlab` | `POST https://gitlab.com/api/v4/projects/<slot with / → %2F>/releases` with `PRIVATE-TOKEN` | `{name, tag_name, description}` | `200`/`201` PASS; `409` SKIP; `400` whose body says `already exists` → SKIP, otherwise FAIL; everything else FAIL |
| `codeberg`, `m3w` (Gitea family) | `POST <base>/api/v1/repos/<slot>/releases` with `Authorization: token` | `{tag_name, name, body, prerelease}` | `200`/`201` PASS; `409` SKIP; `403` FAIL; everything else FAIL |
| `gitflic` | `POST https://api.gitflic.ru/project/<slot>/release` with `Authorization: token` (a `Bearer` header is rejected `403`; there is no `/api/v1` prefix) | `{title, tagName, description, preRelease}` | `200`/`201` PASS; `422`/`409`/`500` whose body mentions already/exist/duplicate → SKIP; `403` FAIL with the auth-scheme note; everything else FAIL |
| `gitverse` | `POST https://api.gitverse.ru/repos/<slot>/releases` with `Authorization: Bearer` and the REQUIRED `Accept: application/vnd.gitverse.object+json;version=1` (GitHub-compatible shape, no `/api/v1` prefix). Before posting, `GET .../releases/tags/<tag>` is probed with the same `Accept`; `200` there means the release already exists and the row is `SKIP` without a POST | `{tag_name, name, body, prerelease}` | `200`/`201` PASS; probe `200` or `409` SKIP; `422` whose body says the request body must not be empty is GitVerse's duplicate-tag signature and is re-probed before the verdict (re-probe `200` SKIP, otherwise FAIL naming it a real payload rejection); `415` FAIL because the required media type was not accepted; `401`/`403` FAIL; everything else FAIL |

What the three verdicts mean:

- **PASS** — the platform answered with a success status for this exact tag.
- **SKIP** — nothing was attempted or nothing needed doing, and the reason is printed: `<VAR> absent`
  (the token is not in the environment), or `already exists` (an idempotent re-run; this is a
  success-shaped outcome and never counts as a failure).
- **FAIL** — the platform refused. The captured body travels with the line. A release with any FAIL
  exits `1` and is described as **PARTIAL**, never as complete.

Absent tokens are `SKIP`, not `FAIL`: a missing credential is a configuration fact, not a failed
attempt. `--no-publish` prints `publishing disabled (--no-publish)` and publishes nothing.

## Error handling and fallbacks

- **GitHub**: the `gh` CLI is tried first; any non-zero exit falls through to the REST call and the
  run notes `(gh failed; used the REST fallback)`. The REST path is the real API — same act, same
  result — not a simulation (§11.4.27).
- **GitLab**: REST only. `glab` is referenced in a preflight note and in a section comment but is
  never executed.
- **Gitea family**: one publisher for both `codeberg` and `m3w`.
- **Notes**: the release body is the tag's section of the changelog, located as the first `## ` line
  that contains the tag or starts with `## Unreleased`, up to the next `## `. With no changelog the
  body is derived from `git log` since the previous tag (or the last 20 commits). An empty body is
  refused — `release notes are empty — refusing to publish a blank release` (exit 1). Payloads are
  written to `/tmp` files and sent with `curl --data-binary @file`, so quoting cannot be mangled.
- **Pushing**: `scripts/sync/push_all_upstreams.sh --apply` is the sanctioned path and its failure
  aborts the run (§11.4.299: a release whose commits are not on every upstream is not released).
  Without that script the fallback is `git push --all`, and a failure there is a `WARNING` rather
  than an abort — verify upstreams manually in that case.
- **Delegated steps are advisory except validation**: preparation warnings never stop a release;
  validation failures always do.
- **No force-push anywhere**, and no history rewrite (§11.4.113).

## Exit codes

| Code | Meaning |
|---|---|
| `0` | release complete, or a clean dry run |
| `1` | aborted (operator said no, an existing tag, a dirty tree at tag time), validation failed, a push failed, or the release is PARTIAL because at least one platform failed |
| `2` | usage or environment error: unknown argument or platform, unreadable or invalid config, no tag to derive from, no release targets, a missing required tool, no terminal to confirm on, no answer to the prompt |

## Evidence report

After a real run the engine writes `docs/qa/releases/<tag>.md` (creating the directory if needed):

```markdown
# Release helixconstitution-v73.6

- project: `constitution`
- class: `prerelease`
- released: 2026-12-04T12:00:00Z
- commit: `<full sha>`

## Platforms

| target | result | detail |
|---|---|---|
| github:HelixDevelopment/constitution | PASS | (gh) |
| gitverse:helixdevelopment/HelixConstitution | PASS | (HTTP 201) |

## Next candidate

`helixconstitution-v73.7` (opened in this run)
```

The final summary always prints, on every path:

```text
  published: N   skipped: N   failures: N
  evidence:  docs/qa/releases/<tag>.md
```

followed by `RELEASE COMPLETE — <tag>` (exit 0) or
`RELEASE PARTIAL — <tag> is tagged and pushed; N platform(s) failed.` (exit 1). A dry run prints
`DRY RUN — nothing was committed, tagged or published. Re-run with --yes to release.` and exits 0
without writing a report or creating the `docs/qa/releases/` directory.

## Consumer projects

A project that incorporates the Constitution releases **itself**: its own tag prefix (or its own
`config/release.conf`), its own changelog, its own targets derived from its own remotes. Nothing
about the Constitution's versioning leaks into it, and the engine never treats a consumer as the
Constitution — the identity check compares the resolved project root against the engine's own
resolved root, and the symlink is followed before that comparison.

Give a project its shim once:

```bash
bash <constitution>/scripts/release/ensure_release_shim.sh /path/to/project
```

That creates `<project>/scripts/release.sh` as a **relative** symlink to the Constitution's engine, so
`bash scripts/release.sh` in the project runs the same code, by reference, with no copy to drift
(§11.4.177 inherit-by-reference, §11.4.28 decoupling). `scripts/install_constitution.sh`,
`scripts/update_constitution.sh`, `scripts/setup.sh` and `scripts/update.sh` all call the helper
non-fatally, so installed and updated projects get the shim without an extra step. See
`docs/scripts/ensure_release_shim.md`.

What a consumer typically does **not** have — and therefore skips in phases 3 and 4 — is the
Constitution's own tooling: issue/fixed summaries, the README doc-link table, the badge row, the
suite manifest, and the per-script revision bump. A project with a plain `CHANGELOG.md` and remotes
on two platforms gets: commit, changelog promotion, clean validation (nothing to check), push, tag,
two publishes, handover, report.

A consumer with no `config/release.conf` and no supported remote is an environment error (exit 2) —
`no release targets: no config TARGET rows and no remotes on a supported platform`.

## Edge cases

- **Re-running after a partial failure.** The tag exists, so a plain re-run refuses to reuse it. Use
  `--publish-only --yes --platforms <the ones that failed>`; existing releases report `SKIP
  already exists`, so repeating is safe.
- **Idempotent re-publish.** GitHub `422`/`409` (`already_exists`), GitLab `409`/`400`, Gitea `409`
  and GitFlic `422`/`409`/`500` are all reported as `SKIP`, never `FAIL`.
- **GitVerse requires its custom media type on EVERY request.** The API host is `api.gitverse.ru`,
authentication is `Authorization: Bearer <token>`, there is no `/api/v1` prefix, and every request
MUST send `Accept: application/vnd.gitverse.object+json;version=1`. Release creation is
`POST /repos/{owner}/{repo}/releases` with `tag_name`, `name`, `body`, `prerelease`. Omitting that
`Accept` header is what produces `415 UNSUPPORTED_MEDIA_TYPE` — re-measured 2026-12-04 from this
host: `GET /repos/helixdevelopment/HelixConstitution` with no `Accept` header answered `415`
(`UNSUPPORTED_MEDIA_TYPE`), and the identical request with the header present answered `401
UNAUTHORIZED` — i.e. it was parsed and reached authentication. A `415` is a content-negotiation
failure; an earlier revision of this page read it as a network block on the whole host, which was a
misdiagnosis and cost a release cycle. Recorded here so the next reader treats a `415` as a header
problem, not a firewall. With the header in place a real release for tag `helixconstitution-v73.7`
was created on GitVerse on 2026-12-04; the re-publish that followed recorded it in
`docs/qa/releases/helixconstitution-v73.7.md` as `SKIP already exists (probe: GET
.../releases/tags/helixconstitution-v73.7 = 200)` — that probe answering `200` is the positive proof
the release object exists on the service.
- **GitFlic is not Gitea-shaped.** Measured 2026-12-04 against the live service and
  `docs.gitflic.ru/latest/api/`: the API host is `api.gitflic.ru` (not `gitflic.ru`, where every path
  answers `302`/`404`); auth is `Authorization: token <token>` (a `Bearer` header is rejected with
  `403 AuthenticationException`, and the whole host is auth-gated); there is no `/api/v1` prefix; a
  release is `POST /project/{owner}/{project}/release` with `{title, tagName, description,
  preRelease}` and `tagName` is required (omitting it yields `500 NotReadablePropertyException`
  instead of a `400`); `title` is length-capped (a 48-character title returns
  `422 error.release.title.length`), so the tag name is sent as the title; a duplicate returns
  `409`/`422`/`500` with an "already exists" body and is reported `SKIP`.
- **`--production` is a label, not a gate.** The script cannot prove production readiness; it records
  the class in the changelog heading and in the report. `--with-retest` is what actually runs the
  heavy suite, and a red suite aborts at phase 4 — the honest outcome, not a bug.
- **Handover uses `NEXT_TAG`, which is derived from the newest existing tag.** After a run with an
  explicit `--tag` that is *lower* than the newest tag, the handover heading can name a version that
  is not the released tag plus one. Pass `--tag` only when you mean to depart from the derived
  sequence, and check the handover heading.
- **Duplicate remotes.** Several remote names pointing at one repository collapse to one publish
  call. This was a real bug: an unanchored match once swallowed a codeberg remote because its URL
  also contained the GitHub org path.
- **No tag to derive from.** Refused (exit 2) — the first version is a deliberate act, not a guess.
- **Clean tree.** Phase 2 commits nothing and phase 5 commits only what preparation changed.
- **A missing token** is `SKIP` with the variable name; the release continues and exits 0 if nothing
  else failed (see Partial provider coverage above).
- **`--quiet`** suppresses the per-step detail lines only; phase headers, per-platform results, errors
  and the summary always print.
- **`--help`** prints the file's own header block (lines 2–40), so it always matches the code.

## Related scripts

- `scripts/release.sh` — the per-project symlink to this engine; forwards every argument.
- `scripts/release/ensure_release_shim.sh` — creates/repoints that symlink
  (`docs/scripts/ensure_release_shim.md`).
- `scripts/release/tag_and_release.sh` — the tagger used by phase 6; it owns the atomic main+tag
  push, per-remote read-back and duplicate-remote detection.
- `scripts/sync/push_all_upstreams.sh` — the ff-only push path used by phases 5 and 8 (§11.4.299).
- `scripts/badges/compute_badges.sh` — the badge row written in phase 3 and checked in phase 4.
- `scripts/run_full_suite.sh` — `--generate-manifest` in phase 3, `--verify-manifest` in phase 4,
  `--include-heavy` for `--with-retest`.
- `scripts/forge/forge.sh` — the per-forge release API tool (`release-get`, `release-ensure …`), the
  read-back counterpart when you need to verify or repair one forge outside a full release; see
  `docs/guides/multiforge_release_guide.md`.
- `/release` — the registered action (`actions/registry.yaml` action `RELEASE`), generated into
  `plugins/helix/commands/release.md` and `actions/generated/{codex,gemini,qwen}/release.*`. It runs
  `bash <script> --release` and forwards every argument the operator typed, so `/release --yes`,
  `/release --platforms github` and `/release --production` pass straight through.
- `docs/guides/releasing_a_project.md` — the task-oriented walkthrough.
- Tests: `tests/release/test_release_all.sh` (engine) and `tests/release/test_ensure_release_shim.sh`
  (shim helper).

## Last verified

2026-12-04 — `bash tests/release/test_release_all.sh` → `total: PASS=51 FAIL=0`, covering: the
eight-phase contract, project identity from `git rev-parse --show-toplevel`, a self-contained root
reporting that it is its own Constitution, a linked consumer not being mistaken for the Constitution
(and using its own config and its own versioning), tag derivation scoped by prefix with the remainder
validated, the four decimal-carry shapes, existing-tag and missing-tag refusals, remote-URL parsing
for the scp / ssh / https forms, alias collapse, the `--platforms` filter with unknown-name refusal,
`--publish-only` (existing-tag default, phases 2–6 and 8 skipped, non-existent tag refused), the
GitHub / GitLab / Gitea / GitFlic / GitVerse contracts, the three confirmation outcomes (`n` changes
nothing and exits non-zero, an empty answer, no terminal refusing while naming `--yes`), a dry run
not prompting, the interactive prompt when a terminal exists, and paired mutations.

`bash tests/release/test_ensure_release_shim.sh` → `total: PASS=22 FAIL=0` (see
`docs/scripts/ensure_release_shim.md`).

The GitVerse media-type contract and the partial-provider behaviour were re-verified LIVE on
2026-12-04, not inferred:

- `GET https://api.gitverse.ru/repos/helixdevelopment/HelixConstitution` with no `Accept` header →
  `415`, body `{"error":{"code":"UNSUPPORTED_MEDIA_TYPE",…}}`; the SAME request with
  `Accept: application/vnd.gitverse.object+json;version=1` → `401`, body
  `{"error":{"code":"UNAUTHORIZED","message":"Authorization is required",…}}`. The 415 is a
  content-negotiation failure, and the request is accepted as soon as the header is present.
- Two scratch repositories (in `/tmp`, outside this repository) were released with only some
  providers configured. No tokens present: the preflight annotated both targets
  `[SKIP — <VAR> absent]` with `publishable targets: 0 of 2`, phase 7 printed
  `SKIP <VAR> absent` for each, no third platform was contacted, and the run finished
  `published: 0   skipped: 2   failures: 0` with exit `0` and `NOTHING PUBLISHED — …` where the push
  succeeded; the same run against a repository with no remote ended exit `1` on the upstream push,
  showing that `SKIP` and a push failure are counted separately.
- `--platforms "github"` on a config holding `github` and `gitverse` dropped the unselected target
  from the preflight entirely (`publishable targets: 1 of 1`) rather than reporting it `SKIP`;
  `--platforms "githbu"` (a deliberately misspelled name) exited `2` naming the accepted set; a dry
  run left `git status --porcelain` empty and created no `docs/qa/releases/` directory.
