# Supported git providers for the release engine

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-07T00:30:01Z |
| Status | active |
| Status summary | One page per provider for `scripts/release/release_all.sh`: the `TARGET=` line shape, the token variable, what "release" actually means on that platform, and the hostname auto-detected from a git remote. |
| Scope | Operators who run `/release` or `scripts/release.sh` and need the platform leg to publish; contributors adding a platform the engine does not support yet. |
| Authority | Tool documentation. No new anchor and no new CM-* token. §11.4.10 (credentials by name only), §11.4.18 (script documentation), §11.4.289 (evidence classes), §11.4.299 (a release whose commits are not on every upstream is not released) govern. |
| Source of truth | `scripts/release/release_all.sh` at the revision this guide was read from. If the script and this page disagree, the script wins. |

## Table of contents

- [What the engine actually supports](#what-the-engine-actually-supports)
- [Summary](#summary)
- [Where the target list comes from](#where-the-target-list-comes-from)
  - [`TARGET=` row shape](#target-row-shape)
- [Provider-by-provider](#provider-by-provider)
  - [GitHub](#github)
  - [GitLab](#gitlab)
  - [Codeberg (Forgejo) and git.m3w.org (Gitea)](#codeberg-forgejo-and-gitm3worg-gitea)
  - [GitVerse](#gitverse)
  - [GitFlic](#gitflic)
  - [Bitbucket Cloud — no release object](#bitbucket-cloud-no-release-object)
  - [Azure Repos — no release object](#azure-repos-no-release-object)
  - [AWS CodeCommit — no release object, and not an HTTP-token service](#aws-codecommit-no-release-object-and-not-an-http-token-service)
  - [Gitee](#gitee)
- [Partial configuration — the common case](#partial-configuration-the-common-case)
- [Adding a provider this engine does not support](#adding-a-provider-this-engine-does-not-support)
- [What is and is not verified](#what-is-and-is-not-verified)
- [Cross-references](#cross-references)


## What the engine actually supports

The engine's own platform set is one line of the script:

```bash
PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee"
```

Ten names, ten publisher functions in phase 7 (`publish_github`, `publish_gitlab`, one shared
`publish_gitea` serving both `codeberg` and `m3w`, `publish_gitflic`, `publish_gitverse`,
`publish_bitbucket`, `publish_azuredevops`, `publish_codecommit`, `publish_gitee`). Any other
platform name in `--platforms` or in a `TARGET=` row is refused with exit 2 — it is not silently ignored.

Three of these ten have **no release object at all** on the provider side: Bitbucket Cloud, Azure
Repos and AWS CodeCommit. For those the engine verifies the tag (and, on Bitbucket, additionally
uploads the notes as a download). It never reports that as "a release was created". That distinction
matters and is spelled out per provider below.

## Summary

| Provider | `TARGET=` platform name | Token variable (default) | Has release objects? | Auto-detected from this host |
| --- | --- | --- | --- | --- |
| GitHub | `github` | `GITHUB_TOKEN_PR_WRITE` | yes | `github.com` |
| GitLab | `gitlab` | `GITLAB_TOKEN` | yes | `gitlab.com` |
| Codeberg (Forgejo) | `codeberg` | `CODEBERG_GITEA_TOKEN` | yes (Gitea-family API) | `codeberg.org` |
| git.m3w.org (Gitea) | `m3w` | `M3W_GITEA_TOKEN` | yes (Gitea-family API) | `git.m3w.org` |
| GitVerse | `gitverse` | `GITVERSE_TOKEN` | yes | `gitverse.ru` |
| GitFlic | `gitflic` | `GITFLIC_TOKEN` | yes | `gitflic.ru` |
| Bitbucket Cloud | `bitbucket` | `BITBUCKET_TOKEN` | **no** — tag verified, notes uploaded as a download | `bitbucket.org` |
| Azure Repos | `azuredevops` | `AZURE_DEVOPS_TOKEN` | **no** — tag verified | `dev.azure.com`, `*.visualstudio.com`, `ssh.dev.azure.com` |
| AWS CodeCommit | `codecommit` | `AWS_PROFILE` (not an HTTP token) | **no** — tag verified through the `aws` CLI | `git-codecommit.*.amazonaws.com` |
| Gitee | `gitee` | `GITEE_TOKEN` | yes | `gitee.com` |

## Where the target list comes from

Targets are read in this order (`CONF_FILE` resolution):

1. `--conf FILE`, if given;
2. otherwise `<project-root>/config/release.conf`, if that file exists;
3. otherwise `derive_from_remotes`, which maps the host of every `(push)` URL in `git remote -v`.

A `config/release.conf` is parsed for exactly four keys. Any other key aborts the run:

```text
TAG_PREFIX=helixconstitution-v
CHANGELOG=CHANGELOG.md
PUSH_REMOTES=origin gitlab
TARGET=github|https://api.github.com|owner/repo|GITHUB_TOKEN_PR_WRITE
```

Unknown key: `die 2 "config '<file>': unknown key '<key>' (known: TAG_PREFIX, CHANGELOG, PUSH_REMOTES, TARGET)"`.

### `TARGET=` row shape

```text
TARGET=<platform>|<api-base>|<owner/repo or provider-specific slot>|<TOKEN_VAR>
```

- **platform** — one of the ten names above; anything else is `die 2`.
- **api-base** — the API root. May be left empty (`TARGET=gitflic||owner/repo|GITFLIC_TOKEN`), in which
  case the publisher's built-in default is used. It is the *API* base, not the web URL.
- **slot** — required; an empty slot is `die 2 "... has no owner/repo slot"`. Shape depends on provider
  (`owner/repo` for most, `org/project/repo` for Azure, workspace/repo for Bitbucket).
- **TOKEN_VAR** — optional. If empty, the engine fills in the platform default from this table:

| platform | default `TOKEN_VAR` |
| --- | --- |
| `github` | `GITHUB_TOKEN_PR_WRITE` |
| `gitlab` | `GITLAB_TOKEN` |
| `codeberg` | `CODEBERG_GITEA_TOKEN` |
| `m3w` | `M3W_GITEA_TOKEN` |
| `gitflic` | `GITFLIC_TOKEN` |
| `gitverse` | `GITVERSE_TOKEN` |
| `bitbucket` | `BITBUCKET_TOKEN` |
| `azuredevops` | `AZURE_DEVOPS_TOKEN` |
| `codecommit` | `AWS_PROFILE` |
| `gitee` | `GITEE_TOKEN` |

Tokens are read from `~/api_keys.sh` by **variable name only** if that file exists (`set -a; . ~/api_keys.sh`),
and are never printed; the preflight prints only `token <VAR>: present` or `absent`.

> A config file with at least one `TARGET=` row **disables remote derivation entirely** — the script runs
> `derive_from_remotes` only in the `else` branch of `if [ "${#CONF_TARGETS[@]}" -gt 0 ]`. If you write one
> row for GitHub, you will not get your GitLab remote published unless you also write a row for it.

## Provider-by-provider

Each section states: the token and what it must be allowed to do, the exact `TARGET=` line, what a PASS
actually means, and the auto-detected host. Where the code names no scope, the scope is marked
`UNCONFIRMED:` with the behaviour the code does prove.

### GitHub

Auto-detected host: `github.com` → `add_target github "https://api.github.com" "$slot" GITHUB_TOKEN_PR_WRITE`.

```text
TARGET=github|https://api.github.com|HelixDevelopment/HelixConstitution|GITHUB_TOKEN_PR_WRITE
```

- **Token** — `GITHUB_TOKEN_PR_WRITE`. For the *default* variable name only, the engine falls back to
  `GITHUB_TOKEN` when the primary is empty:
  `if [ -z "$tok" ] && [ "$var" = "GITHUB_TOKEN_PR_WRITE" ]; then tok="${GITHUB_TOKEN:-}"; fi`.
  A custom `TOKEN_VAR` gets no fallback.
- **Required permission** — the token must be able to create a release on that repository.
  `UNCONFIRMED:` the code names no scope string; it only reports the API's answer (a `401`/`403` is
  published verbatim as `FAIL "HTTP <code>: <body>"`).
- **What PASS means** — a real release object exists **and was read back**: after the create, the engine
  re-reads `GET {base}/repos/{slot}/releases/tags/{TAG}` and refuses the `PASS` if the release is absent,
  is a **draft**, sits at a different tag, or carries an empty/truncated body. A `404` by tag is followed
  by the release list (`?per_page=100`) because a GitHub draft is invisible to the by-tag read. Two
  create paths, same act: `gh release create "$TAG" --repo "$slot" --title "$TAG" --notes-file
  "$NOTES"` with `GH_TOKEN` in the environment — the verdict reads `PASS "(gh)"` only when the read-back
  agreed, never because `gh` exited `0`; if `gh` is absent or fails, the REST fallback
  `POST {base}/repos/{slot}/releases` (`Authorization: Bearer`, `Accept: application/vnd.github+json`)
  is read back the same way and reported `PASS "(REST)"`. A read-back that cannot be performed is
  `UNCONFIRMED`, never `PASS`.
- **Idempotent re-run** — `422`/`409` whose body contains `already_exists` is reported
  `SKIP "already exists (HTTP <code>) — idempotent re-run"`, not a failure.
- **Notes limit** — the notes body is capped at 100000 characters with a truncation footnote, because the
  platform rejects an oversized body.

### GitLab

Auto-detected host: `gitlab.com` → `add_target gitlab "https://gitlab.com" "$slot" GITLAB_TOKEN`.

```text
TARGET=gitlab|https://gitlab.com|HelixDevelopment/HelixConstitution|GITLAB_TOKEN
```

- **Token** — `GITLAB_TOKEN`, sent as the `PRIVATE-TOKEN` header.
- **Required permission** — must be able to create a release on the project.
  `UNCONFIRMED:` no scope string appears in the code.
- **What PASS means** — a real GitLab release object **that was read back**: after the create the engine
  re-reads `GET {base}/api/v4/projects/{enc}/releases/{TAG}` and refuses the `PASS` when the release is
  absent or the tag does not match. GitLab has no pre-release flag, so that part of the claim is simply
  not made here (and not checked). The create is `POST {base}/api/v4/projects/{enc}/releases`,
  where `enc` is the slot with `/` percent-encoded (`sed 's|/|%2F|g'`). Payload keys are exactly
  `name`, `tag_name`, `description` — there is **no** `prerelease` field on this provider's payload.
- **Idempotent re-run** — `409` is `SKIP "already exists (409)"`; `400` is a SKIP only when the body says
  `already exists`, otherwise a FAIL.
- **Note** — the section comment reads "GitLab (glab, then REST fallback)", but the function contains no
  `glab` leg: it is REST-only. The preflight says so itself (`glab absent — GitLab publishing uses the
  REST API`).

### Codeberg (Forgejo) and git.m3w.org (Gitea)

These two share one publisher, `publish_gitea <name> <base> <slot> <tokenvar>`:

```text
TARGET=codeberg|https://codeberg.org|owner/repo|CODEBERG_GITEA_TOKEN
TARGET=m3w|https://git.m3w.org|Helix/constitution|M3W_GITEA_TOKEN
```

- **Tokens** — `CODEBERG_GITEA_TOKEN` and `M3W_GITEA_TOKEN`, sent as `Authorization: token <t>`.
- **Required permission** — `UNCONFIRMED:` no scope string in the code; a `403` is reported with the body.
  Note the publisher first rejects an unusable variable *name*:
  `SKIP "token variable name '<var>' is not a valid identifier"` — the name must match `[A-Za-z0-9_]+`.
- **What PASS means** — a real release object on the Gitea/Forgejo instance **that was read back**:
  `POST {base}/api/v1/repos/{slot}/releases` with `tag_name`, `name`, `body`, `prerelease`, then
  `GET {base}/api/v1/repos/{slot}/releases/tags/{TAG}` to confirm the release is present at that tag, is
  not a draft, carries the body that was sent and the pre-release flag the class claims. A `404` on that
  read is disambiguated against the repository's `has_releases`: a repository whose Releases unit is off
  (Codeberg ships it off) answers `404` for every `/releases` URL, so that state is reported
  `UNCONFIRMED` — a configuration fact, not a proven absence — while a `404` with releases enabled is a
  `FAIL`.
- **Idempotent re-run** — `409` is `SKIP "already exists (409)"`.
- **Auto-detected hosts** — `codeberg.org`; `git.m3w.org`. Both are derived with their Gitea token names.

### GitVerse

Auto-detected host: `gitverse.ru` → `add_target gitverse "https://api.gitverse.ru" "$slot" GITVERSE_TOKEN`.

```text
TARGET=gitverse|https://api.gitverse.ru|owner/repo|GITVERSE_TOKEN
```

- **Token** — `GITVERSE_TOKEN`, sent as `Authorization: Bearer <t>`.
- **Mandatory header** — every request must carry
  `Accept: application/vnd.gitverse.object+json;version=1`. Without it the service answers
  `415 UNSUPPORTED_MEDIA_TYPE`, which the publisher reports explicitly as
  `FAIL "HTTP 415 — the required 'Accept: application/vnd.gitverse.object+json;version=1' was not accepted"`
  rather than as a network problem.
- **Required permission** — `UNCONFIRMED:` no scope string in the code.
- **What PASS means** — a release object that was read back through `GET
  {base}/repos/{slot}/releases/tags/{TAG}`, then the release list. Measured: on GitVerse BOTH of those
  answer `404` for a repository that exists, and that state cannot be told apart from "no release yet",
  so a GitVerse row very often ends `UNCONFIRMED` — the honest verdict, never a `PASS`. The create is
  `POST {base}/repos/{slot}/releases` with `tag_name`, `name`, `body`, `prerelease`.
- **Idempotent re-run** — probed first: `GET {base}/repos/{slot}/releases/tags/{TAG}` returning `200`
  short-circuits to `SKIP "already exists (probe: GET .../releases/tags/<tag> = 200)"`. A `422` whose body
  says `must not be empty` is the service's duplicate-tag signature; the publisher re-probes and only
  SKIPs when the tag really exists (`GET tags/{TAG} = 200`), otherwise it FAILs as a genuine payload
  rejection.

### GitFlic

Auto-detected host: `gitflic.ru` → `add_target gitflic "https://api.gitflic.ru" "$slot" GITFLIC_TOKEN`.

```text
TARGET=gitflic|https://api.gitflic.ru|owner/project|GITFLIC_TOKEN
```

- **Token** — `GITFLIC_TOKEN`. The auth scheme is `Authorization: token <t>`; **`Bearer` is rejected with
  `403`**, which the publisher reports as
  `FAIL "HTTP 403 (token rejected: the service expects 'Authorization: token <t>')"`.
- **Required permission** — `UNCONFIRMED:` no scope string in the code.
- **What PASS means** — a release object, with quirks the code documents from measurement: the create is
  `POST https://api.gitflic.ru/project/{slot}/release` (there is **no** `/api/v1` prefix) with
  `title`, `tagName`, `description`, `preRelease`. The title is length-capped, so the title is set to the
  tag itself; the description is truncated at 8000 characters with a footnote; a missing required field
  comes back as `500 NotReadablePropertyException` rather than `400`. **The read-back is partial by
  nature**: GitFlic has no get-by-tag, so the engine pages its release list (`?page=N&size=50`, capped at
  20 pages) and matches `tagName`; that row carries **no description**, so the body is verified only if
  `GET /project/{slot}/release/{id}` answers. When it does not, the verdict is `UNCONFIRMED` naming the
  unverified body — existence, tag and `preRelease` are confirmed, the body is not.
- **Idempotent re-run** — `422`/`409`/`500` count as SKIP only when the body matches
  `already|exist|duplicate`, otherwise FAIL.
- **Caveat removed (corrected 2026-12-04, read-back revision)** — an earlier revision of this guide said
  the header was built from a literal `$GITFLIC_TOKEN` and that the endpoint ignored `api-base`. Both are
  now false in the code: the header is `-H "Authorization: token $tok"` where `tok` is resolved from the
  configured `TOKEN_VAR` (falling back to `GITFLIC_TOKEN` only for the default), and the URL is
  `${base%/}/project/$slot/release`, so a self-hosted GitFlic or a renamed variable works. Both facts are
  pinned by `tests/release/test_release_all.sh`, which fails if either regresses.

### Bitbucket Cloud — no release object

Auto-detected host: `bitbucket.org` → `add_target bitbucket "https://api.bitbucket.org/2.0" "$slot" BITBUCKET_TOKEN`.

```text
TARGET=bitbucket|https://api.bitbucket.org/2.0|workspace/repo|BITBUCKET_TOKEN
```

- **Token** — `BITBUCKET_TOKEN`, sent as `Authorization: Bearer <t>`.
- **Required permission** — the code names it exactly in its 401/403 branch:
  `FAIL "HTTP <code>: token rejected (needs a workspace/repo access token with repository:write)"`.
- **What PASS means — not a release** — Bitbucket Cloud has no release object. The publisher verifies the
  tag ref and says so: `GET {base}/repositories/{slot}/refs/tags/{TAG}` returning `200` is reported
  `PASS "tag present (Bitbucket has no release objects; tag verified)"`. A `404` is a FAIL with the real
  cause: `FAIL "the tag is not on Bitbucket — the git push did not land (HTTP 404)"`.
- **Notes artefact** — after the tag verdict it makes a best-effort
  `POST {base}/repositories/{slot}/downloads` (multipart `files=@<notes>;filename=<tag>.md`). Success prints
  `notes uploaded as a download`; any other status prints `notes NOT uploaded (HTTP <code>) — the tag is
  still published`. The upload does not change the PASS/SKIP/FAIL verdict of the target.
- **Never call this "a release was created"** — it is a verified tag plus an attached file.

### Azure Repos — no release object

Auto-detected hosts: `dev.azure.com`, `*.visualstudio.com`, and `ssh.dev.azure.com`
(the SSH host is normalised to `dev.azure.com` with the leading `v3/` stripped) →
`add_target azuredevops "https://dev.azure.com" "$slot" AZURE_DEVOPS_TOKEN`.

```text
TARGET=azuredevops|https://dev.azure.com|org/project/repo|AZURE_DEVOPS_TOKEN
```

- **Token** — `AZURE_DEVOPS_TOKEN`, a PAT, sent as HTTP Basic with an empty user and the PAT as password
  (`curl -u ":$tok"`).
- **Required permission** — the code names it in its 401/403 branch:
  `FAIL "HTTP <code>: PAT rejected (needs Code (Read & Write))"`.
- **Slot shape is strict** — `org/project/repo`. A two-segment slot is refused up front with
  `SKIP "slot must be org/project/repo (git@ssh.dev.azure.com:v3/<org>/<project>/<repo>)"`.
- **What PASS means — not a release** — Azure Repos has no release object (releases live in Pipelines).
  The publisher reads
  `GET {base}/{org}/{project}/_apis/git/repositories/{repo}/refs?filter=tags/{TAG}&api-version=7.0`
  and reports `PASS "tag present (Azure Repos has no release objects; tag verified)"` only when the
  response body contains `refs/tags/<tag>`. Reachable API + absent ref is
  `FAIL "the tag is not in Azure Repos (API reachable, ref absent)"`.

### AWS CodeCommit — no release object, and not an HTTP-token service

Auto-detected host: `git-codecommit.*.amazonaws.com` (the `v1/repos/` path prefix is stripped so the slot
ends up as `region/repo` or similar) →
`add_target codecommit "aws" "$slot" AWS_PROFILE`.

```text
TARGET=codecommit|aws|eu-central-1/myrepo|AWS_PROFILE
```

- **Credential** — not a token. `AWS_PROFILE` names an AWS profile used by the `aws` CLI (SigV4). The
  preflight does not read it as a token at all; a CodeCommit target is counted usable purely on tool
  presence: `command -v aws >/dev/null 2>&1`.
- **Required permission** — the code makes exactly two calls, so the credentials must permit them:
  `aws codecommit get-repository` and `aws codecommit list-tags-for-resource`.
  `UNCONFIRMED:` the code does not name the IAM action strings.
- **What PASS means — not a release** — `aws codecommit list-tags-for-resource --resource-arn <arn>`
  containing `"<tag>"` is reported `PASS "tag present (CodeCommit has no release objects; tag verified)"`.
  A missing tag is `FAIL "the tag is not on CodeCommit (git push to the CodeCommit remote may not have landed)"`;
  an unresolvable repository is a FAIL carrying the CLI's own error text.
- **Without the CLI** — `SKIP "the aws CLI is not installed — CodeCommit needs SigV4 (aws codecommit list-tags-for-resource)"`.

### Gitee

Auto-detected host: `gitee.com` → `add_target gitee "https://gitee.com/api/v5" "$slot" GITEE_TOKEN`.

```text
TARGET=gitee|https://gitee.com/api/v5|owner/repo|GITEE_TOKEN
```

- **Token** — `GITEE_TOKEN`, sent as an `access_token` **query parameter**
  (`${base}/repos/$slot/releases?access_token=$tok`), not as a header.
- **Required permission** — the code names it in its 401/403 branch:
  `FAIL "HTTP <code>: token rejected (needs projects scope)"`.
- **What PASS means** — a release object that was read back (`releases/tags/{TAG}`, then the release
  list), with `tag_name`, `name`, `body`, `prerelease`; the body is truncated at 60000 characters with a
  footnote. **Gitee's release READ endpoints are unmeasured in this project**, so a read-back that cannot
  be performed is reported `UNCONFIRMED` naming that fact — never a guessed `PASS`, and never a guessed
  `FAIL`.
- **Idempotent re-run** — `400`/`409`/`422` with a body matching `already|exist` is SKIP, otherwise FAIL.

## Partial configuration — the common case

Most operators have only one or two of these configured. The engine is built for that:

- **Only configured platforms are attempted.** Each target is gated by `want_platform`, and the target
  list itself comes from `config/release.conf` `TARGET=` rows **or** from `git remote -v`. There is no
  built-in list of "all platforms it will try anyway".
- **A configured platform without a credential is a SKIP, not a failure.** The preflight iterates the
  targets and prints, per target:

  ```
  target: github owner/repo  [will publish]
  target: gitlab owner/repo  [SKIP — GITLAB_TOKEN absent]
  ```

  and then the count:

  ```
  publishable targets: 1 of 2 (the rest are skipped, not failures)
  ```

  The publisher itself repeats the SKIP, e.g.
  `github:owner/repo: SKIP GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN absent — set GITHUB_TOKEN_PR_WRITE (or GITHUB_TOKEN, or GH_TOKEN) to a credential that can write repository contents …`
  or `gitee:owner/repo: SKIP GITEE_TOKEN absent`. The GitHub reason also names the credential TYPES that
  satisfy it (classic PAT with `repo`, fine-grained token with `Contents: write`, or a `gh auth login`),
  which matters because an organisation may cap a **fine-grained** token's lifetime at 366 days — a cap
  that constrains creating such a token, never using a classic one. A SKIP never turns the run into a
  failure; only a publisher returning FAIL does (`release:` exit 1).
- **Zero usable credentials is still a release.** With `--publish` on and nothing usable the preflight says:
  `NOTE: no configured platform has a usable credential — this run will TAG and open the next cycle` and
  `but will NOT publish a platform release. Add a token to ~/api_keys.sh to change that.`
- **`--no-publish`** skips phase 7 entirely (`publishing disabled (--no-publish)`), which is the honest
  choice for a commit-and-tag-only run.
- **`--platforms "<p> ..."`** narrows the run to a subset; an unknown name is refused with exit 2 rather
  than dropped.
- **Remotes that are not a platform** are reported, never silently discarded:
  `remote not a release platform: <host> (<slot>)`.

## Adding a provider this engine does not support

The pattern is uniform; follow it rather than inventing a second mechanism.

1. Add the name to `PLATFORM_SET` (and to the `--help` text's platform enumeration).
2. Write `publish_<provider>() { # base slot tokenvar ... }` following this shape, which every existing
   publisher uses:

   ```bash
   publish_example() { # base slot tokenvar
       local base="${1:-https://api.example.com}" slot="$2" var="${3:-EXAMPLE_TOKEN}" tok="${!3:-${EXAMPLE_TOKEN:-}}"
       [ -n "$tok" ] || { rec "example:$slot" SKIP "$var absent"; return; }
       if [ "$DO_IT" -eq 1 ]; then
           make_notes                       # builds $NOTES from the changelog; dies if empty
           local code
           code="$(curl -sS -o "$RUN_TMP"/ex_resp.json -w '%{http_code}' -X POST \
               -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' \
               --data-binary @"$RUN_TMP"/ex_payload.json "$url")"
           case "$code" in
               200|201) rec "example:$slot" PASS "(HTTP $code)" ;;
               409)     rec "example:$slot" SKIP "already exists (409)" ;;
               *)       rec "example:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/ex_resp.json | tr -d '\n')" ;;
           esac
       else
           say "[dry-run] POST $url ($var=***)"
       fi
   }
   ```

3. Add the dispatch arm in phase 7's `case "${T_PLAT[$i]}" in ... esac`.
4. Add the default `TOKEN_VAR` mapping in the `TARGET=` parsing `case "$p" in ... esac`.
5. Add the host to `derive_from_remotes` if it should be auto-detected (map `host` → platform + API base
   + slot + token variable). Normalise unusual path shapes inside `url_host_slot` so the publisher always
   receives an `owner/repo`-like slot.
6. Honour the invariants every publisher keeps, because the rest of the engine depends on them:
   - **token check first**, and a **SKIP** when it is absent — never a FAIL, never a fake PASS;
   - **never print a token**; report by variable name only (§11.4.10);
   - honour `$DO_IT` — the `else` branch prints a `[dry-run]` line and touches nothing;
   - write everything into `$RUN_TMP`, whose lifetime is managed by the script's `trap` (§11.4.287);
   - report through `rec <target> <PASS|SKIP|FAIL> <detail>` with an **honest reason** — if the provider
     has no release object, say "tag verified", never "release created";
   - treat `409`/`already exists` as SKIP so a re-run is idempotent;
   - truncate an oversized notes body and say that you did.

## What is and is not verified

- Everything above was read from `scripts/release/release_all.sh` (functions, `PLATFORM_SET`, the
  `TARGET=` parser, `derive_from_remotes`, `url_host_slot`, the preflight `say` strings) — it is
  **implemented**, and the strings quoted here were copied from the file.
- **No provider was exercised while writing this guide.** Do not read this page as evidence that any
  endpoint answers today. Several publishers carry dated `measured` comments in the code (GitFlic and
  GitVerse record measurements dated 2026-12-04, including the GitVerse `Accept` media type and the
  GitFlic `Bearer`-rejected `403`); those are the code's own record, attributed to the code, not a claim
  of this guide.
- **Every create is read back, and the read-back has its own measured provenance.** The read endpoints
  the engine uses are the ones already measured in `scripts/forge/providers/*.sh` (by-tag reads for
  GitHub / Gitea / GitVerse / Gitee, project-scoped for GitLab, a paged list for GitFlic, plus the
  GitHub fact that a **draft is invisible to the by-tag read**). The engine reuses that knowledge rather
  than re-deriving it. What it does with it — the checks, the tolerance and the verdicts — is documented
  in `docs/scripts/release_all.md` § "Publish read-back".
- **Four verdicts, and only one of them claims a release exists.** `PASS` means created **and** read back
  and matching. `UNCONFIRMED` means the create was accepted and could not be verified — **not** a soft
  PASS, counted and named separately. `SKIP` means nothing was attempted or nothing needed doing. `FAIL`
  means refused **or contradicted by the read-back**.
- The evidence a real run produces is written by the engine itself to `docs/qa/releases/<tag>.md`
  (a `Platforms` table of target / result / detail, a `platform results: V verified, U unconfirmed,
  S skipped, F failed` line, and the per-target verdicts), so a run leaves per-target proof rather than
  a summary sentence.
- Bitbucket, Azure Repos and CodeCommit cannot be tested for "release object created" because no such
  object exists there. Their PASS means **the tag is published and readable through the API** — a weaker,
  and honestly stated, claim than the seven providers that do create releases. There is nothing to read
  back on those three, so no read-back is attempted, and their detail line says so.

## Cross-references

- `docs/scripts/release_all.md` — the full operator manual for the engine (§11.4.18).
- `docs/guides/multiforge_release_guide.md` — the sibling `scripts/forge/forge.sh` tool, which talks the
  same provider APIs with read and write verbs instead of running a whole release.
- `docs/guides/release_publishing_guide.md` — the older single-purpose Gitea publisher.
- `§11.4.10` (credentials by name), `§11.4.18` (script documentation), `§11.4.151` (version/tag
  discipline), `§11.4.289` (live-versus-fixture evidence), `§11.4.299` (a release is not released until
  it is on every upstream).
