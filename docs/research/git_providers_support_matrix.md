# Git hosting providers — release and artifact API support matrix

**Revision:** 1
**Last modified:** 2026-12-05T00:00:00Z

This document establishes, per git hosting provider, what a "release" actually *is* there, what the
technical contract to create one looks like, and therefore what honest "support" can mean for
`scripts/release/release_all.sh`. It exists because a large fraction of the world's git hosts have **no
first-class release object at all** — for those, a publisher that reports "released" is either verifying
a tag or lying.

Scope note: `§11.4.6` governs everything here. An endpoint I could not verify from an authoritative
source is written `UNCONFIRMED:`, never guessed. A wrong endpoint in this file is worse than a gap.

---

## 1. What the engine does today

Source: `scripts/release/release_all.sh` (775 lines, read in full for this document).

| Mechanism | Location | Behaviour |
| --- | --- | --- |
| Platform registry | `PLATFORM_SET` (line 107) | `github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee` — 10 platform keys, matching `TARGET` rows in `config/release.conf` |
| Remote → target derivation | `derive_from_remotes()` (line 250) | Iterates `git remote -v` push URLs, calls `url_host_slot()`, and maps **exact hostnames** to an `add_target` call |
| URL normalisation | `url_host_slot()` (line 214) | Strips `.git`, `ssh://`/`git://`/`https://`/`http://`, userinfo and port; rewrites Azure DevOps `v3/<org>/<project>/<repo>` and `_git/<repo>`; rewrites CodeCommit `v1/repos/<repo>` |
| Target de-duplication | `add_target()` (line 264) | Deduplicates on `(platform, slot)` |
| Token loading | lines ~292-300 | Sources `~/api_keys.sh`; `tok_state()` reports `present`/`absent` by variable **name** only (`§11.4.10`) |

Publishers, each cited by function name:

| Platform key | Function | Line | What it actually does |
| --- | --- | --- | --- |
| `github` | `publish_github()` | 430 | `gh release create` first; on failure/absence falls back to `POST {base}/repos/{slot}/releases` with `Authorization: Bearer` + `Accept: application/vnd.github+json`, body `{tag_name,name,body,prerelease,draft}` |
| `gitlab` | `publish_gitlab()` | 476 | `POST {base}/api/v4/projects/{urlencoded slot}/releases`, header `PRIVATE-TOKEN`, body `{name,tag_name,description}` |
| `codeberg` | `publish_gitea codeberg` | 509 | `POST {base}/api/v1/repos/{slot}/releases`, header `Authorization: token`, body `{tag_name,name,body,prerelease}` |
| `m3w` | `publish_gitea m3w` | 509 | Same code path as Codeberg |
| `gitflic` | `publish_gitflic()` | 545 | `POST /project/{slot}/release`, header `Authorization: token`, body `{title,tagName,description,preRelease}` |
| `gitverse` | `publish_gitverse()` | 592 | `POST {base}/repos/{slot}/releases`, `Authorization: Bearer` **and** `Accept: application/vnd.gitverse.object+json;version=1`, body `{tag_name,name,body,prerelease}`; probes `GET .../releases/tags/{tag}` first |
| `bitbucket` | `publish_bitbucket()` | 658 | **No release object exists.** Verifies `GET {base}/repositories/{slot}/refs/tags/{tag}` = 200, then uploads the notes as a Download (`POST {base}/repositories/{slot}/downloads`) |
| `azuredevops` | `publish_azuredevops()` | 689 | **No release object in Azure Repos.** Verifies `GET {base}/{org}/{project}/_apis/git/repositories/{repo}/refs?filter=tags/{tag}&api-version=7.0`, Basic auth `-u ":$tok"` |
| `codecommit` | `publish_codecommit()` | 720 | **No release object, no HTTP token.** Uses the `aws` CLI (`get-repository` → ARN, `list-tags-for-resource`) |
| `gitee` | `publish_gitee()` | 747 | `POST {base}/repos/{slot}/releases?access_token=<tok>`, Gitea-shaped body |

Two defects found while reading, recorded here because they constrain what the matrix can promise:

1. `publish_gitflic()` accepts a `base` argument (line 553) but POSTs to a **hardcoded**
   `https://api.gitflic.ru/project/$slot/release` (line 571). Self-hosted GitFlic and the dry-run line
   (583) ignore the `base` slot. Fixing this is required before a GitFlic `TARGET` row can point at a
   non-default host.
2. `derive_from_remotes()` matches **exact hostnames only**. A GitHub Enterprise Server, a self-managed
   GitLab, a self-hosted Forgejo/Gitea, or any `*.corp.example` instance is reported as
   `remote not a release platform` and silently contributes nothing. Such hosts work only through an
   explicit `TARGET` row. This is why the "self-hosted" variants below are classed GAP even where the
   publisher code would work unchanged.

---

## 2. Taxonomy used in this document

The operator's question — "can we support this provider?" — has no single answer, so each provider is
classified on the axis that actually decides feasibility:

* **IMPLEMENTED (object)** — the provider has a first-class release object and the engine creates it.
* **IMPLEMENTED (tag-only)** — the provider has **no** release object; the engine honestly verifies the
  pushed tag (and, for Bitbucket Cloud, attaches the notes as a download). "PASS" here means *the tag is
  published*, never *a release was created*.
* **GAP** — a release object (or a materially equivalent artifact surface) exists and is reachable, but
  the engine does not publish it yet. Doable.
* **IMPOSSIBLE** — no release object and no honest equivalent beyond the tag we already pushed. The
  limitation is the provider's, not ours.

---

## 3. Providers with a real release object

### 3.1 GitHub (github.com) — IMPLEMENTED (object)

* **Remote forms** — `git@github.com:OWNER/REPO.git`, `https://github.com/OWNER/REPO.git`.
* **API base** — `https://api.github.com`.
* **Auth** — `Authorization: Bearer <token>` (fine-grained or classic PAT with `contents: write`).
  Header `Accept: application/vnd.github+json` is expected; `X-GitHub-Api-Version: 2022-11-28` pins the
  schema. Verified in the fetched docs page (16 hits on the `Accept` media type, 8 on
  `Authorization: Bearer`, 15 on `prerelease`).
* **Create** — `POST /repos/{owner}/{repo}/releases`; fields `tag_name`, `name`, `body`, `draft`,
  `prerelease`, `target_commitish`, `make_latest`.
* **Pre-release** — yes, real boolean `prerelease`.
* **Notes limit** — `body` is capped at 125,000 characters (the engine already truncates at 100,000 and
  says so).
* Source: <https://docs.github.com/en/rest/releases/releases?apiVersion=2022-11-28>

### 3.2 GitLab (gitlab.com and self-managed) — IMPLEMENTED (object) on gitlab.com

* **Remote forms** — `git@gitlab.com:GROUP/PROJECT.git`, `https://gitlab.com/GROUP/PROJECT.git`.
  Self-managed is the same shape on the customer's hostname.
* **API base** — `https://gitlab.com` (self-managed: `https://GITLAB.EXAMPLE`), path `/api/v4`.
* **Auth** — `PRIVATE-TOKEN: <token>` (or `Authorization: Bearer <oauth-token>`); scope `api`.
* **Create** — `POST /projects/:id/releases` where `:id` is the URL-encoded `group/project`; fields
  `name`, `tag_name`, `description`, `ref`, `milestones`, `released_at`, `assets`.
* **Pre-release — NO first-class flag.** Verified by grepping the fetched API page: `tag_name` (12),
  `released_at` (10), `upcoming_release` (1), and **zero** occurrences of a `prerelease` field. The only
  release-timing control is `upcoming_release` (a release dated in the future), which is *not* the same
  semantics as "prerelease". GitLab's own mechanism for pre-release is milestone-based.
  **Consequence:** a GitLab release cannot be marked prerelease through the API; the engine's GitLab
  publisher drops that distinction silently. The honest options are to carry the class in the release
  `name`/`description`, or to leave it out — never to claim a flag was set.
* Source: <https://docs.gitlab.com/api/releases/>

### 3.3 Gitea (self-hosted) — IMPLEMENTED (object) via the `m3w` key

* **Remote forms** — `git@HOST:OWNER/REPO.git`, `https://HOST/OWNER/REPO.git` (any hostname).
* **API base** — `https://HOST`, path `/api/v1`.
* **Auth** — `Authorization: token <token>`. The Gitea swagger declares several schemes
  (`AccessToken`, `AuthorizationHeaderToken`, `BasicAuth`, `SudoHeader`, `SudoParam`, `TOTPHeader`,
  `Token`), which is why both `token` and `Bearer` forms are accepted in practice.
* **Create** — `POST /repos/{owner}/{repo}/releases`; `CreateReleaseOption` fields verified from the live
  swagger: `body`, `draft`, `make_latest`, `name`, `prerelease`, `tag_message`, `tag_name`,
  `target_commitish`.
* **Pre-release** — yes, real boolean `prerelease`.
* **Assets** — `POST /repos/{owner}/{repo}/releases/{id}/assets` (arbitrary files) — the engine does not
  use this yet.
* Source: <https://gitea.com/swagger.v1.json> (the API definition served by Gitea itself);
  docs at <https://docs.gitea.com/api/1.22/>

### 3.4 Forgejo / Codeberg — IMPLEMENTED (object) on Codeberg

* **Remote forms** — `git@codeberg.org:OWNER/REPO.git`, `https://codeberg.org/OWNER/REPO.git`; a
  self-hosted Forgejo is the same on any hostname.
* **API base** — `https://codeberg.org`, path `/api/v1` (self-hosted: `https://FORGEJO.EXAMPLE`).
* **Auth** — `Authorization: token <token>`.
* **Create** — `POST /repos/{owner}/{repo}/releases`, same shape as Gitea (Forgejo is a fork). Live
  swagger at Codeberg confirms the identical path set (`/releases`, `/releases/latest`,
  `/releases/tags/{tag}`, `/releases/{id}`, `/releases/{id}/assets`) and the same security schemes minus
  `AccessToken`.
* **Pre-release** — yes, `prerelease`.
* Source: <https://codeberg.org/swagger.v1.json>; docs at <https://forgejo.org/docs/latest/user/api/>
* **Note** — because Codeberg runs Forgejo, the engine's `codeberg` key already exercises a Forgejo
  server. A dedicated `forgejo` key for self-hosted instances is a naming/derivation gap, not a protocol
  gap.

### 3.5 Gitee — IMPLEMENTED (object)

* **Remote forms** — `git@gitee.com:OWNER/REPO.git`, `https://gitee.com/OWNER/REPO.git`.
* **API base** — `https://gitee.com/api/v5`.
* **Auth** — **`access_token` query parameter** (not a header). This is the Gitee-specific deviation from
  the Gitea family it otherwise imitates.
* **Create** — `POST /repos/{owner}/{repo}/releases?access_token=<token>`; Gitea-shaped body
  (`tag_name`, `name`, `body`, `prerelease`).
* **Pre-release** — yes (`prerelease` in the release object).
* Source: <https://gitee.com/api/v5/swagger> (JS-rendered index; the endpoint shape above is the
  provider's documented `repos/{owner}/{repo}/releases` family). Body limit: the engine truncates at
  60,000 characters because Gitee rejects large bodies.

### 3.6 GitVerse — IMPLEMENTED (object)

* **Remote forms** — `git@gitverse.ru:OWNER/REPO.git`, `https://gitverse.ru/OWNER/REPO.git`.
* **API base** — `https://api.gitverse.ru` (GitHub-compatible paths, **no** `/api/v1` prefix).
* **Auth** — `Authorization: Bearer <token>` **plus a required custom media type on every request**:
  `Accept: application/vnd.gitverse.object+json;version=1`. Omitting it yields HTTP 415
  `UNSUPPORTED_MEDIA_TYPE` (or 400 `VALIDATION_ERROR` on some paths). This was learned the hard way and
  is documented at length in the engine (lines 592-600); a 415 here is a content-negotiation failure, not
  a network block.
* **Create** — `POST /repos/{owner}/{repo}/releases`; body `{tag_name,name,body,prerelease,draft}`.
* **Pre-release** — yes (`prerelease`).
* **Idempotency quirk** — an existing release for that tag returns **HTTP 422 "Request body must not be
  empty"**, not 409. The engine probes `GET .../releases/tags/{tag}` first and re-probes on 422 so the
  verdict rests on evidence rather than a guess.

### 3.7 GitFlic — IMPLEMENTED (object)

* **Remote forms** — `git@gitflic.ru:OWNER/PROJECT.git`, `https://gitflic.ru/OWNER/PROJECT.git`.
* **API base** — `https://api.gitflic.ru` (no version prefix).
* **Auth** — `Authorization: token <token>`. `Bearer` is rejected with 403 (measured).
* **Create** — `POST /project/{owner}/{project}/release`; body `{title,tagName,description,preRelease}`.
* **Pre-release** — yes (`preRelease` — note the camelCase `tagName`/`preRelease`, unlike every other
  provider here).
* **Measured limits** — `title` is length-capped (422 `error.release.title.length` at 48 chars), so the
  engine sends the tag as the title; `description` accepts ~9,188 bytes and rejects ~282,067 with a 422;
  a missing required field returns **HTTP 500 `NotReadablePropertyException`** instead of 400 (a provider
  defect worth knowing, not a client bug).
* **Engine limitation** — the hardcoded base (see §1 defect 1).

---

## 4. Providers with NO release object (IMPLEMENTED as tag-only)

These three are already published by the engine, and the engine says plainly what "PASS" means there.
They are listed under IMPOSSIBLE for a *release object* and IMPLEMENTED for the *tag-verification
equivalent*; the classification column in §8 records both facts.

### 4.1 Bitbucket Cloud — IMPLEMENTED (tag-only)

* **Remote forms** — `git@bitbucket.org:WORKSPACE/REPO.git`, `https://bitbucket.org/WORKSPACE/REPO.git`.
* **API base** — `https://api.bitbucket.org/2.0`.
* **Auth** — `Authorization: Bearer <access-token>` (repository/workspace access token with
  `repository:write`); app passwords use Basic.
* **Release object** — **none.** The Cloud REST resources are repository, refs, commits, downloads,
  pull requests, pipelines and deployments. Verified: the refs API group documents
  `repositories/{workspace}/{repo_slug}/refs/tags` (8 occurrences) and the repositories group documents
  `downloads` (10 occurrences); there is no `releases` resource.
* **Honest equivalent** — tag ref + files under **Downloads**
  (`POST /repositories/{workspace}/{repo_slug}/downloads`, multipart). The engine verifies the tag and
  uploads the notes as `<tag>.md`, reporting "tag present ... notes uploaded as a download".
* **Pre-release** — not applicable (no object to flag).
* Sources: <https://developer.atlassian.com/cloud/bitbucket/rest/api-group-refs/>,
  <https://developer.atlassian.com/cloud/bitbucket/rest/api-group-repositories/>

### 4.2 Azure DevOps / Azure Repos — IMPLEMENTED (tag-only; Pipelines release exists but is not a repo release)

* **Remote forms** — `git@ssh.dev.azure.com:v3/ORG/PROJECT/REPO`,
  `https://ORG@dev.azure.com/ORG/PROJECT/_git/REPO`, and the legacy
  `https://ORG.visualstudio.com/PROJECT/_git/REPO`.
* **API base** — `https://dev.azure.com` (Git); `https://vsrm.dev.azure.com` for the Release service.
* **Auth** — **HTTP Basic with an empty username and the PAT as the password** (`curl -u ":$PAT"`).
  Bearer also works with Entra tokens.
* **Release object in Repos** — **none.** `_apis/git/repositories/{repo}/refs` is the ref surface; the
  engine filters `refs/tags/<tag>` and requires `api-version=7.0`.
* **The one nuance** — Azure DevOps *does* have a resource called "Releases", but it lives in **Azure
  Pipelines** (`POST https://vsrm.dev.azure.com/{org}/{project}/_apis/release/releases?api-version=7.1`)
  and creates an execution of a **release definition** — a deployment run, not a published artifact with
  notes attached to a tag. Publishing one from a release script requires the project to already define a
  release pipeline; it cannot be synthesised. Marked GAP-in-principle, not a defect.
* Sources: <https://learn.microsoft.com/en-us/rest/api/azure/devops/git/refs/list?view=azure-devops-rest-7.0>,
  <https://learn.microsoft.com/en-us/rest/api/azure/devops/release/releases/create?view=azure-devops-rest-7.1>

### 4.3 AWS CodeCommit — IMPLEMENTED (tag-only; not an HTTP-token service)

* **Remote forms** — `https://git-codecommit.REGION.amazonaws.com/v1/repos/REPO`,
  `ssh://git-codecommit.REGION.amazonaws.com/v1/repos/REPO`, `codecommit::REGION://REPO` (credential
  helper).
* **API base** — the CodeCommit **JSON-RPC** API endpoint (`https://codecommit.REGION.amazonaws.com/`),
  signed with **SigV4**. There is no simple REST-with-a-token surface; the engine therefore requires the
  `aws` CLI.
* **Auth** — AWS credentials (profile/role) + SigV4, or git credentials derived from IAM (CodeCommit
  credential helper) for git operations.
* **Release object** — **none.** Releases are tags. The engine resolves the repository ARN
  (`get-repository`) then calls `list-tags-for-resource` — note that this reads the repository's *AWS
  resource tags*, not its git tags, which is a subtle mismatch worth a follow-up ticket.
* **Pre-release** — not applicable.
* Source: <https://docs.aws.amazon.com/codecommit/latest/APIReference/> (API reference)
* `UNCONFIRMED:` whether CodeCommit remains open to new AWS accounts. AWS has publicly restricted the
  service, but I could not retrieve an authoritative current statement (the userguide page is
  JS-rendered and my fetch of `welcome.html` returned no matching text). Do not assert either way without
  re-checking.

---

## 5. GAP — a release surface exists, we do not publish it yet

### 5.1 GitHub Enterprise Server (GHES) — GAP

* **Remote forms** — `git@GITHUB.EXAMPLE:OWNER/REPO.git`, `https://GITHUB.EXAMPLE/OWNER/REPO.git`.
* **API base** — `https://GITHUB.EXAMPLE/api/v3` (the `/api/v3` prefix is the difference from github.com).
* **Auth / create / fields** — identical to §3.1 (`Authorization: Bearer`, `Accept:
  application/vnd.github+json`, `POST /repos/{owner}/{repo}/releases`, real `prerelease`).
* **Why GAP** — `publish_github()` already accepts a `base`, so a `TARGET=github|https://ghe.example/api/v3|...`
  row works **today**. What does not work is automatic derivation: `derive_from_remotes()` only matches
  `github.com`, so a GHES remote is reported as an unmapped remote. The gap is host detection, not the
  publisher.

### 5.2 GitLab self-managed — GAP

* Same API shape as §3.2 on the customer's hostname, `PRIVATE-TOKEN`, `POST /api/v4/projects/:id/releases`.
* **Why GAP** — `publish_gitlab()` accepts a `base`; derivation matches only `gitlab.com`. Same
  host-detection gap as GHES.

### 5.3 Self-hosted Gitea / Forgejo — GAP (naming + derivation only)

* Protocol identical to §3.3/§3.4. Today a self-hosted instance can be reached with
  `TARGET=m3w|https://forgejo.example|owner/repo|TOKEN_VAR` (the `m3w` key is protocol-generic and only
  its *name* is instance-specific), which is confusing and undocumented.
* **Gap** — add `gitea` and `forgejo` platform keys (aliases of the same publisher) and generic
  derivation by host shape, so operators are not forced to pretend their instance is `m3w`.

### 5.4 GitCode (gitcode.com) — GAP

* **Remote forms** — `git@gitcode.com:OWNER/REPO.git`, `https://gitcode.com/OWNER/REPO.git`.
* **API base** — `https://api.gitcode.com/api/v5` (a `gitcode.com/api/v5` path also answers, but requires
  a `private-token` header — a second, GitLab-flavoured gateway; prefer `api.gitcode.com`).
* **Auth** — personal access token via the `Authorization` header, or the `access_token` query parameter
  (the release docs use `access_token` in the curl examples).
* **Release object** — **yes**, Gitea/Gitee-shaped, with a real `prerelease` boolean in the response.
* **Verified endpoints** — `GET /repos/{owner}/{repo}/releases`,
  `GET /repos/{owner}/{repo}/releases/tags/{tag}`,
  `PATCH /repos/{owner}/{repo}/releases/{id}` (body `{tag_name,name,body}`).
* `UNCONFIRMED:` the **create** endpoint. The English release documentation page
  (`docs.gitcode.com/en/docs/repos/release/`) documents update, read-by-tag and list, and contains **no
  POST**. A `POST /repos/{owner}/{repo}/releases` almost certainly exists (every read/update pair implies
  it) but I will not put an unverified endpoint in a portability table. Verify with the probe in §9
  before implementing.
* Sources: <https://docs.gitcode.com/docs/apis/>,
  <https://docs.gitcode.com/en/docs/repos/release/>

### 5.5 Bitbucket Data Center / Server (self-hosted) — GAP

* **Remote forms** — `ssh://git@BITBUCKET.EXAMPLE:7999/PROJECT/repo.git`,
  `https://BITBUCKET.EXAMPLE/scm/PROJECT/repo.git`.
* **API base** — `https://BITBUCKET.EXAMPLE/rest/api/1.0`.
* **Auth** — `Authorization: Bearer <personal access token>` (HTTP access tokens) or Basic with an app
  password.
* **Release object** — **none.** Measured: the Data Center/Server REST API index mentions `Tags` (6) and
  **zero** occurrences of `releases`.
* **Honest equivalent** — tag resource under
  `/rest/api/1.0/projects/{projectKey}/repos/{repositorySlug}/tags`; attachment/comment uploads exist per
  commit. `UNCONFIRMED:` the exact tags path spelling — I could not render the versioned resource page.
* **Why GAP** — the publisher must be a *different* function from Bitbucket Cloud (different base, paths,
  and `PROJECT` keys are uppercase project keys rather than workspace/repo_slug).

### 5.6 OneDev — GAP, with an UNCONFIRMED release object

* **Remote forms** — `ssh://git@ONEDEV.EXAMPLE:6611/PROJECT/REPO.git`,
  `https://ONEDEV.EXAMPLE/PROJECT/REPO.git`.
* **API base** — `https://ONEDEV.EXAMPLE/~api` (also written as `/:project/~api` for project-scoped
  calls). Authoritative statement: "RESTful API documentation is shipped together with your OneDev
  installation, and can be accessed from `http(s)://<your OneDev server url>/~help/api`".
* **Auth** — `Authorization: Bearer <personal access token>` (OneDev PATs).
* **Release object** — `UNCONFIRMED:`. OneDev organises delivery around **Build Specs** and **Packages**
  rather than a GitHub-style release; the per-installation API reference (not fetchable without a live
  instance) is the only authoritative source. Do not implement against a guessed path.
* Source: <https://docs.onedev.io/restful-api>

### 5.7 Gogs — GAP (documented API has no create)

* **Remote forms** — `git@GOGS.EXAMPLE:OWNER/REPO.git`, `https://GOGS.EXAMPLE/OWNER/REPO.git`.
* **API base** — `https://GOGS.EXAMPLE/api/v1`.
* **Auth** — `Authorization: token <token>` (Gogs PAT).
* **Release object** — the project's own API reference documents **only** `GET /repos/:owner/:repo/releases`
  (list). The response schema includes `prerelease` and `draft`, so the object exists in the data model,
  but **no create endpoint is documented**. `UNCONFIRMED:` whether an undocumented POST exists.
* **Why GAP not IMPOSSIBLE** — the honest path is tag verification (Gogs is Gitea's ancestor and the tag
  push already lands); a create call is not justified until a documented endpoint is found.
* Source: <https://github.com/gogs/docs-api/blob/master/Repositories/Releases.md>

### 5.8 Gitlink (gitlink.org.cn) — GAP, largely UNCONFIRMED

* **Remote forms** — `git@gitlink.org.cn:OWNER/REPO.git`, `https://gitlink.org.cn/OWNER/REPO.git`.
* **API base** — `UNCONFIRMED:`. Probing `https://gitlink.org.cn/api/v5/repos/...` and
  `https://api.gitlink.org.cn/api/v5/repos/...` both return the **HTML landing page with HTTP 200**, which
  proves nothing either way (a JSON API would not answer HTML). No published API documentation was found.
* **Release object** — `UNCONFIRMED:`.
* **Recommendation** — do not implement. If Gitlink matters, an operator with an account must first
  establish the API surface from inside an authenticated session.

---

## 6. IMPOSSIBLE — no release object, no honest equivalent

### 6.1 SourceHut (git.sr.ht)

* **Remote forms** — `git@git.sr.ht:~USER/REPO`, `https://git.sr.ht/~USER/REPO`.
* **API** — GraphQL at `https://git.sr.ht/query` (plus a legacy REST shim). Auth: OAuth2 bearer token.
* **Release object** — **none.** git.sr.ht's data model is repositories, refs/commits, and *annotations*
  attached to refs; there is no release entity, no notes body, and nothing projectable onto
  `{tag_name,name,body,prerelease}`.
* **Honest equivalent** — the tag itself (already pushed), optionally annotated via the API.
  `UNCONFIRMED:` the exact annotation mutation name — the GraphQL reference page failed to render for me,
  and inventing a mutation would be exactly the failure mode this document exists to prevent.
* Sources: <https://man.sr.ht/git.sr.ht/>, <https://man.sr.ht/git.sr.ht/graphql.md>

### 6.2 Radicle

* **Remote forms** — `rad://RID`, `rad://RID@SEED`; git remotes via `rad` remotes rather than a hostname.
* **API** — peer-to-peer; nodes expose `radicle-httpd` locally. There is no provider-owned API base URL.
* **Release object** — **none.** Radicle replicates a repository (and its patches/issues via COBs) across
  seeds; there is no central artifact surface to publish to.
* **Consequence** — a release is whatever the project commits to (typically a signed tag plus release
  notes in-repo). Our tag push *is* the release. Nothing to implement.
* `UNCONFIRMED:` the current `radicle-httpd` route list (it changes between node versions).

### 6.3 Gerrit

* **Remote forms** — `ssh://USER@GERRIT.EXAMPLE:29418/PROJECT`, `https://GERRIT.EXAMPLE/a/PROJECT`.
* **API base** — `https://GERRIT.EXAMPLE/` with `/a/` for authenticated calls; endpoints are
  `/projects/{project-id}` style.
* **Auth** — HTTP password (generated in the UI) → HTTP Basic, or `gitcookies` (`Gerrit` auth scheme).
  Bearer/OAuth exists only via plugins.
* **Release object** — **none.** Gerrit is a code-review server; verified REST resources include
  `/projects/.../tags` (16 occurrences in the project API page) and `/projects/.../branches`. There is no
  release entity, no notes attachment, no prerelease concept.
* **Honest equivalent** — the tag. Optionally a change/comment, which is not a release.
* Source: <https://gerrit-review.googlesource.com/Documentation/rest-api-projects.html>

### 6.4 Savannah (GNU) and Savane-based hosts

* **Remote forms** — `git@git.savannah.gnu.org:PROJECT.git`, `https://git.savannah.gnu.org/git/PROJECT.git`.
* **API** — `UNCONFIRMED:` none published. savannah.gnu.org runs Savane, which has no documented REST API
  for repository metadata; downloads/media are managed through the web UI and mailing lists.
* **Release object** — none.
* **Consequence** — impossible. There is not even a token to configure.

### 6.5 Google Cloud Source Repositories — IMPOSSIBLE (and going away)

* **Remote forms** — `https://source.developers.google.com/p/PROJECT/r/REPO`,
  `ssh://USER@source.developers.google.com:2022/p/PROJECT/r/REPO`.
* **Status — verified from Google's own release notes:** "Cloud Source Repositories is scheduled for end
  of sale on June 17, 2024. Starting June 17, 2024, if your organization hasn't previously used Cloud
  Source Repositories, you cannot enable the API or use Cloud Source Repositories. New projects not
  connected to an organization can't enable the Cloud Source Repositories API after June 17, 2024.
  Customers who have already enabled the API prior to this date will not be affected and can continue to
  use Cloud Source Repositories."
* **Release object** — **none** (CSR is a repository mirroring service; there is no releases resource).
* **Consequence** — do not implement. A project that cannot enable the API cannot be released to, and the
  service is on a sunset path with published migration guides.
* Source: <https://docs.cloud.google.com/source-repositories/docs/release-notes>

### 6.6 Assembla

* **Remote forms** — `git@git.assembla.com:SPACE.git`, `https://git.assembla.com/SPACE.git`.
* **API** — `UNCONFIRMED:` Assembla publishes a v1 REST API for spaces/tickets/users, but I could not
  verify any repository-release resource (their doc site did not render for me).
* **Release object** — `UNCONFIRMED:`; by observation of the product, releases are not a first-class
  object (it is tickets + git + SVN hosting).
* **Consequence** — treat as IMPOSSIBLE until verified; a tag push is the release.

### 6.7 Beanstalk

* **Remote forms** — `git@WORKSPACE.git.beanstalkapp.com:/REPO.git`,
  `https://WORKSPACE.git.beanstalkapp.com/REPO.git`.
* **API** — `UNCONFIRMED:` Beanstalk has a documented REST API (`api.beanstalkapp.com`) covering
  repositories, changesets, releases and deployments. Note the word **releases** there means a
  *deployment target's* release record, not a tag with notes — materially the same caveat as Azure
  Pipelines.
* **Consequence** — `UNCONFIRMED:`; do not implement against a guessed path.

### 6.8 RhodeCode

* **Remote forms** — `https://RHODECODE.EXAMPLE/REPO`, `ssh://git@RHODECODE.EXAMPLE:22/REPO`.
* **API** — RhodeCode ships a REST API under `/ _admin` and per-repository endpoints.
  `UNCONFIRMED:` — `docs.rhodecode.com/administrator/api/` returned HTTP 403 from my fetch path.
* **Release object** — `UNCONFIRMED:`; RhodeCode's artifact surface is "artifacts" attached to
  repositories/changesets rather than GitHub-style releases.
* **Consequence** — treat as IMPOSSIBLE until an authenticated doc read establishes otherwise.

---

## 7. Notable others considered and not recommended

| Provider | Why not in the matrix |
| --- | --- |
| **Gitblit** | Small self-hosted Java forge, no releases API documented; tickets + git only. |
| **Kallithea** | Gitea-adjacent Python forge; has repositories/pull requests, no release object documented. |
| **Pagure** | Fedora's forge; has issues/PRs and *releases are not an object* (downloads live under "releases" only in dist-git tooling, not the forge API). |
| **Launchpad** | Not a git forge first (Bazaar); has project series/milestones and `+download` files, no release object with notes. |
| **SourceForge** | REST at `https://sourceforge.net/rest/`; "releases" are file-manager folders on the download service, not tag-attached releases. |
| **Phabricator** | Hosted offering discontinued (2021); self-hosted only, no release object. |
| **GitLab Packages / GitHub Packages, CodeArtifact, Artifactory** | **Artifact registries, not git hosts** — a different axis (see §10). |

---

## 8. Portability table

`TARGET=` row shape for `config/release.conf` is `platform|api-base|owner/repo|TOKEN_VAR`.
`—` means the provider's object does not exist, so there is nothing to configure beyond the tag push.

| Provider | Support today | What "release" means there | `TARGET=` row (config shape) | Honest limitation |
| --- | --- | --- | --- | --- |
| GitHub (github.com) | **IMPLEMENTED (object)** | Release object with notes + prerelease flag | `github\|https://api.github.com\|OWNER/REPO\|GITHUB_TOKEN_PR_WRITE` | `body` capped at 125k chars; engine truncates at 100k |
| GitHub Enterprise Server | **GAP** (works via explicit `TARGET`; not derivable) | Same as GitHub | `github\|https://GHE.EXAMPLE/api/v3\|OWNER/REPO\|GITHUB_TOKEN_PR_WRITE` | `derive_from_remotes` matches only `github.com` |
| GitLab (gitlab.com) | **IMPLEMENTED (object)** | Release object; **no prerelease flag** | `gitlab\|https://gitlab.com\|GROUP/PROJECT\|GITLAB_TOKEN` | `prerelease` silently dropped; only `upcoming_release` exists |
| GitLab self-managed | **GAP** (explicit `TARGET` only) | Same as GitLab | `gitlab\|https://GL.EXAMPLE\|GROUP/PROJECT\|GITLAB_TOKEN` | Derivation matches only `gitlab.com` |
| Gitea (self-hosted) | **IMPLEMENTED (object)** via `m3w` key | Release object + assets | `m3w\|https://GITEA.EXAMPLE\|OWNER/REPO\|GITEA_TOKEN` | Key name is instance-specific; no generic `gitea` key |
| Forgejo (self-hosted) | **GAP** (protocol works, no key) | Release object + assets | `m3w\|https://FORGEJO.EXAMPLE\|OWNER/REPO\|FORGEJO_TOKEN` | Same as Gitea; needs a `forgejo` alias |
| Codeberg | **IMPLEMENTED (object)** | Forgejo release object | `codeberg\|https://codeberg.org\|OWNER/REPO\|CODEBERG_GITEA_TOKEN` | None known |
| Bitbucket Cloud | **IMPLEMENTED (tag-only)** | **No release object** — tag + Downloads | `bitbucket\|https://api.bitbucket.org/2.0\|WORKSPACE/REPO\|BITBUCKET_TOKEN` | PASS means "tag published + notes as a download", never "release created" |
| Bitbucket Data Center | **GAP** | **No release object** — tag only | `bitbucketdc\|https://BB.EXAMPLE/rest/api/1.0\|PROJECT/repo\|BITBUCKET_DC_TOKEN` | Different paths/auth from Cloud; tags resource path `UNCONFIRMED:` |
| Azure DevOps Repos | **IMPLEMENTED (tag-only)** | **No repo release** — tag; "Releases" live in Pipelines | `azuredevops\|https://dev.azure.com\|ORG/PROJECT/REPO\|AZURE_DEVOPS_TOKEN` | Basic auth `-u ":$PAT"`; a Pipelines release needs a pre-defined release definition |
| AWS CodeCommit | **IMPLEMENTED (tag-only)** | **No release object** — tag | `codecommit\|aws\|OWNER/REPO\|AWS_PROFILE` | Needs the `aws` CLI (SigV4); no HTTP token; new-customer status `UNCONFIRMED:` |
| Gitee | **IMPLEMENTED (object)** | Release object + prerelease | `gitee\|https://gitee.com/api/v5\|OWNER/REPO\|GITEE_TOKEN` | `access_token` **query param**, not a header; engine truncates body at 60k |
| GitVerse | **IMPLEMENTED (object)** | Release object + prerelease | `gitverse\|https://api.gitverse.ru\|OWNER/REPO\|GITVERSE_TOKEN` | Requires `Accept: application/vnd.gitverse.object+json;version=1` on **every** request or HTTP 415; duplicate tag returns 422 "body must not be empty" |
| GitFlic | **IMPLEMENTED (object)** | Release object + preRelease | `gitflic\|https://api.gitflic.ru\|OWNER/PROJECT\|GITFLIC_TOKEN` | `Authorization: token` (Bearer = 403); title ≤48 chars; 500 on missing field; base is hardcoded in the publisher |
| GitCode | **GAP** | Release object exists (Gitee-shaped, has `prerelease`) | `gitcode\|https://api.gitcode.com/api/v5\|OWNER/REPO\|GITCODE_TOKEN` | Create endpoint `UNCONFIRMED:` (docs show list/read/update only) |
| OneDev | **GAP** | `UNCONFIRMED:` (Build Specs / Packages, not releases) | `onedev\|https://ONEDEV.EXAMPLE/~api\|PROJECT/REPO\|ONEDEV_TOKEN` | API reference is per-installation (`/~help/api`); no release object confirmed |
| Gogs | **GAP** | Release object in the data model, **no documented create** | `gogs\|https://GOGS.EXAMPLE/api/v1\|OWNER/REPO\|GOGS_TOKEN` | Only list is documented → tag verification is the honest path |
| Gitlink | **GAP (UNCONFIRMED)** | `UNCONFIRMED:` | `gitlink\|UNCONFIRMED:\|OWNER/REPO\|GITLINK_TOKEN` | No published API docs; both probe bases return HTML |
| SourceHut | **IMPOSSIBLE** | Tag (+ optional ref annotation) | — | No release entity; GraphQL annotation mutation `UNCONFIRMED:` |
| Radicle | **IMPOSSIBLE** | The replicated repository itself | — | Peer-to-peer; no provider API |
| Gerrit | **IMPOSSIBLE** | Tag (+ change comment) | — | Code-review server; `/projects/.../tags` only |
| Savannah (GNU) | **IMPOSSIBLE** | Tag | — | No published API; no tokens |
| Google Cloud Source Repositories | **IMPOSSIBLE** | Tag | — | **End of sale 2024-06-17**; no releases resource |
| Assembla | **IMPOSSIBLE (UNCONFIRMED)** | Tag | — | No verified release resource |
| Beanstalk | **IMPOSSIBLE (UNCONFIRMED)** | Tag / deployment release | — | Its "releases" are deployment records, not tag releases |
| RhodeCode | **IMPOSSIBLE (UNCONFIRMED)** | Tag / artifacts | — | API docs not readable from my path (HTTP 403) |

### Counts

* **IMPLEMENTED — 10 providers.** 7 create a real release object (GitHub, GitLab, Gitea/m3w, Codeberg,
  Gitee, GitVerse, GitFlic); 3 verify a tag because no release object exists (Bitbucket Cloud, Azure
  DevOps Repos, AWS CodeCommit).
* **GAP — 9 providers.** GitHub Enterprise Server, GitLab self-managed, self-hosted Gitea, self-hosted
  Forgejo, GitCode, Bitbucket Data Center, OneDev, Gogs, Gitlink.
* **IMPOSSIBLE — 8 providers.** SourceHut, Radicle, Gerrit, Savannah, Google Cloud Source Repositories,
  Assembla, Beanstalk, RhodeCode.
* **Total covered in detail: 27**, plus 7 "notable others" assessed and excluded in §7.

---

## 9. How to verify

Every command below is read-only except where a create is explicitly shown. Run them yourself before
trusting any row in §8. Substitute `$T` with the token and never echo it (`§11.4.10`).

**Read-only probes (safe to run any time):**

```bash
# GitHub / GHES — 200 proves base + token; GHES uses /api/v3
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $T" \
  -H 'Accept: application/vnd.github+json' https://api.github.com/repos/OWNER/REPO

# GitLab — 200 proves base + token; project path must be URL-encoded (%2F)
curl -sS -o /dev/null -w '%{http_code}\n' -H "PRIVATE-TOKEN: $T" \
  https://gitlab.com/api/v4/projects/GROUP%2FPROJECT

# Gitea / Forgejo / Codeberg — 200 proves base + token
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: token $T" \
  https://codeberg.org/api/v1/repos/OWNER/REPO

# GitVerse — WITHOUT the Accept header this returns 415; with it, 200
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $T" \
  -H 'Accept: application/vnd.gitverse.object+json;version=1' \
  https://api.gitverse.ru/repos/OWNER/REPO
curl -sS -o /dev/null -w '%{http_code} (expected 415)\n' -H "Authorization: Bearer $T" \
  https://api.gitverse.ru/repos/OWNER/REPO

# Gitee — token travels as a query parameter
curl -sS -o /dev/null -w '%{http_code}\n' "https://gitee.com/api/v5/repos/OWNER/REPO?access_token=$T"

# GitFlic — 'Bearer' is rejected 403; 'token' is correct
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: token $T" \
  https://api.gitflic.ru/project/OWNER/PROJECT

# Bitbucket Cloud — proves there is no releases resource (404), and that tags exist (200)
curl -sS -o /dev/null -w '%{http_code} (expected 404)\n' -H "Authorization: Bearer $T" \
  https://api.bitbucket.org/2.0/repositories/WORKSPACE/REPO/releases
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $T" \
  https://api.bitbucket.org/2.0/repositories/WORKSPACE/REPO/refs/tags

# Azure DevOps Repos — proves there is no releases resource (404) and the tag ref surface (200)
curl -sS -o /dev/null -w '%{http_code} (expected 404)\n' -u ":$T" \
  'https://dev.azure.com/ORG/PROJECT/_apis/git/repositories/REPO/releases?api-version=7.0'
curl -sS -o /dev/null -w '%{http_code}\n' -u ":$T" \
  'https://dev.azure.com/ORG/PROJECT/_apis/git/repositories/REPO/refs?filter=tags/TAG&api-version=7.0'

# CodeCommit — no HTTP token at all; the CLI is the API
aws codecommit get-repository --repository-name REPO --query repositoryMetadata.Arn --output text

# GitCode — base + token, and what the docs actually expose (note: no POST in the docs)
curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: $T" \
  https://api.gitcode.com/api/v5/repos/OWNER/REPO/releases

# Gerrit — tags exist, releases do not
curl -sS -o /dev/null -w '%{http_code} (expected 404)\n' -u "USER:$HTTP_PASSWORD" \
  https://GERRIT.EXAMPLE/a/projects/PROJECT/releases

# Gitea-family: the API definition itself is downloadable and is the authority for paths + fields
curl -sS https://codeberg.org/swagger.v1.json | python3 -c \
 'import json,sys; d=json.load(sys.stdin); print([p for p in d["paths"] if "releases" in p])'
```

**Create shapes (mutating — use a throwaway repo/tag):**

```bash
# GitHub
curl -sS -X POST -H "Authorization: Bearer $T" -H 'Accept: application/vnd.github+json' \
  -H 'Content-Type: application/json' https://api.github.com/repos/OWNER/REPO/releases \
  -d '{"tag_name":"v0.0.1","name":"v0.0.1","body":"notes","prerelease":true,"draft":false}'

# GitLab (no prerelease field exists)
curl -sS -X POST -H "PRIVATE-TOKEN: $T" -H 'Content-Type: application/json' \
  https://gitlab.com/api/v4/projects/GROUP%2FPROJECT/releases \
  -d '{"name":"v0.0.1","tag_name":"v0.0.1","description":"notes"}'

# Gitea / Forgejo / Codeberg
curl -sS -X POST -H "Authorization: token $T" -H 'Content-Type: application/json' \
  https://codeberg.org/api/v1/repos/OWNER/REPO/releases \
  -d '{"tag_name":"v0.0.1","name":"v0.0.1","body":"notes","prerelease":true}'

# Gitee
curl -sS -X POST -H 'Content-Type: application/json' \
  "https://gitee.com/api/v5/repos/OWNER/REPO/releases?access_token=$T" \
  -d '{"tag_name":"v0.0.1","name":"v0.0.1","body":"notes","prerelease":true}'

# GitVerse (the Accept header is mandatory; a duplicate tag yields 422, not 409)
curl -sS -X POST -H "Authorization: Bearer $T" \
  -H 'Accept: application/vnd.gitverse.object+json;version=1' \
  -H 'Content-Type: application/json' https://api.gitverse.ru/repos/OWNER/REPO/releases \
  -d '{"tag_name":"v0.0.1","name":"v0.0.1","body":"notes","prerelease":true}'

# GitFlic (camelCase fields; title <= 48 chars)
curl -sS -X POST -H "Authorization: token $T" -H 'Content-Type: application/json' \
  https://api.gitflic.ru/project/OWNER/PROJECT/release \
  -d '{"title":"v0.0.1","tagName":"v0.0.1","description":"notes","preRelease":false}'

# Bitbucket Cloud: no release object — verify the tag and attach the notes as a download
curl -sS -H "Authorization: Bearer $T" \
  https://api.bitbucket.org/2.0/repositories/WORKSPACE/REPO/refs/tags/v0.0.1
curl -sS -X POST -H "Authorization: Bearer $T" -F "files=@notes.md;filename=v0.0.1.md" \
  https://api.bitbucket.org/2.0/repositories/WORKSPACE/REPO/downloads
```

**Verifying the engine end to end without publishing anything:**

```bash
scripts/release/release_all.sh --dry-run            # prints every target and the exact call it would make
scripts/release/release_all.sh --dry-run --platforms gitverse --verbose
```

---

## 10. What this matrix implies for the engine

1. **"Support" is two different promises.** For 7 providers it means "a release object exists and we
   created it". For 3 it means "the tag is published and verified". The release report must keep saying
   which, or `§11.4` PASS-bluff rules are violated at the delivery layer — the engine already does this in
   `publish_bitbucket`, `publish_azuredevops` and `publish_codecommit`; the pattern should be documented in
   the release guide, not just in code comments.
2. **Prerelease flag availability is not uniform.** Present: GitHub, Gitea, Forgejo/Codeberg, Gitee,
   GitVerse, GitFlic (`preRelease`), GitCode. Absent: **GitLab** (only `upcoming_release`), and every
   tag-only provider. The engine currently sends `prerelease` only where the field exists, which is
   correct — but the GitLab publisher silently loses the distinction, and the release summary should say so
   when the class is `prerelease`.
3. **Host derivation is the single biggest gap.** 4 of 9 GAPs (GHES, GitLab self-managed, self-hosted
   Gitea, self-hosted Forgejo) are *pure* derivation gaps: the publisher code already works when a `TARGET`
   row names the base. A host-shape-aware `derive_from_remotes` would close them with no new protocol code.
4. **Two real bugs to fix before widening the matrix:** the hardcoded GitFlic base (§1 defect 1) and
   CodeCommit's `list-tags-for-resource` reading AWS resource tags rather than git tags (§4.3).
5. **Artifact registries are a different axis.** GitHub Packages, GitLab's package registry, AWS
   CodeArtifact, JFrog Artifactory, Nexus and GHCR attach *binaries* to a version. They are not git hosts
   and do not belong in `PLATFORM_SET`; if release binaries must be attached, the portable target is
   "asset upload on the provider that has one" (Gitea/Forgejo `releases/{id}/assets`, GitHub
   `upload_url`, GitLab `assets.links`), with a separate registry publisher as a distinct concept.
6. **Never invent an endpoint.** GitCode's create, OneDev's release object, Gogs' create, Gitlink's entire
   API, and SourceHut's annotation mutation are all `UNCONFIRMED:` for good reasons documented above. Each
   one needs an authenticated probe before a line of publisher code is written.
