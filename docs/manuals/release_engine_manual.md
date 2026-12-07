# Release Engine Manual — `scripts/release/` (eight phases, publishing reality, evidence)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-07T00:30:01Z |
| Status | active |
| Status summary | Reference for the one-command release engine: the eight phases and what each proves, dry-run versus `--yes`, `--production` versus provisional, `--platforms` and partial-provider semantics, the generated per-release log, and — stated plainly — which providers create a real release object and which only have their tag verified. |
| Authority | The scripts govern. §11.4.151 (version naming), §11.4.230(F) (release train), §11.4.290 (provisional labelling), §11.4.299 (upstream parity), §11.4.10 (credentials), §11.4.30 (never publish an artefact), §11.4.41 (`docs/changelogs/<tag>.md`), §11.4.201 (a SKIP is never a PASS), §11.4.18 / §11.4.44 / §11.4.257. Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). Any project that incorporates the Constitution, and the Constitution itself. Nothing here names project hardware; the project supplies `config/release.conf` and `~/api_keys.sh` as DATA. |
| Measured | 2026-12-04, at the revision of this document: `bash scripts/release.sh --help`; `bash scripts/release.sh --dry-run` (exit 0, 141 lines, quoted in §2.3); the source of `release_all.sh`, `release_changelog.py`, `changelog_edit.py`, `ensure_release_shim.sh`, `tag_and_release.sh`. No command in this document publishes, pushes, installs or mutates anything. |
| Twins | none exist. Measured 2026-12-06: `docs/manuals/` holds zero `.html` / `.pdf` / `.docx` files, so this document has no siblings at all — nothing is stale, because there is nothing to be stale. `formats_export=false` in `config/formats_export.conf` (operator order 2026-10-26) and manuals are not one of the eight §11.4.60 class instances, so no exporter produces them; the absence is announced here rather than left silent (§11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What the engine is](#1-what-the-engine-is)
- [2. Interface: invocation, flags, exit codes](#2-interface-invocation-flags-exit-codes)
  - [2.1 Flags](#21-flags)
  - [2.2 Exit status](#22-exit-status)
  - [2.3 A real dry run, quoted](#23-a-real-dry-run-quoted)
- [3. The eight phases, and what each one proves](#3-the-eight-phases-and-what-each-one-proves)
- [4. Release class: `--production` versus provisional](#4-release-class---production-versus-provisional)
- [5. Targets, `--platforms`, and partial-provider semantics](#5-targets---platforms-and-partial-provider-semantics)
  - [5.1 How targets are resolved](#51-how-targets-are-resolved)
  - [5.2 Partial-provider semantics — a SKIP is never a failure](#52-partial-provider-semantics-a-skip-is-never-a-failure)
  - [5.3 What each target result word means](#53-what-each-target-result-word-means)
- [6. Per-provider publication reality](#6-per-provider-publication-reality)
- [7. The exhaustive per-release log](#7-the-exhaustive-per-release-log)
- [8. Changelog promotion and handover](#8-changelog-promotion-and-handover)
- [9. Version derivation](#9-version-derivation)
- [10. Configuration reference (`config/release.conf`)](#10-configuration-reference-configreleaseconf)
- [11. Evidence artefacts](#11-evidence-artefacts)
- [12. Installing the shim](#12-installing-the-shim)
- [13. Recovering from a partial release](#13-recovering-from-a-partial-release)
- [14. Honest limits](#14-honest-limits)
- [15. Reference tables](#15-reference-tables)
  - [15.1 Exit codes seen by a caller](#151-exit-codes-seen-by-a-caller)
  - [15.2 Files the engine writes on a real run](#152-files-the-engine-writes-on-a-real-run)


Related: [release runbook](../qa/release-runbook.md) · [release publishing guide](../guides/release_publishing_guide.md) · [multi-forge release guide](../guides/multiforge_release_guide.md) · [release engine FAQ](../faq/release_engine_faq.md) · script companions [`release_all.md`](../scripts/release_all.md) · [`release_changelog.md`](../scripts/release_changelog.md) · [`ensure_release_shim.md`](../scripts/ensure_release_shim.md)

## Contents

- [1. What the engine is](#1-what-the-engine-is)
- [2. Interface: invocation, flags, exit codes](#2-interface-invocation-flags-exit-codes)
- [3. The eight phases, and what each one proves](#3-the-eight-phases-and-what-each-one-proves)
- [4. Release class: `--production` versus provisional](#4-release-class---production-versus-provisional)
- [5. Targets, `--platforms`, and partial-provider semantics](#5-targets---platforms-and-partial-provider-semantics)
- [6. Per-provider publication reality](#6-per-provider-publication-reality)
- [7. The exhaustive per-release log](#7-the-exhaustive-per-release-log)
- [8. Changelog promotion and handover](#8-changelog-promotion-and-handover)
- [9. Version derivation](#9-version-derivation)
- [10. Configuration reference (`config/release.conf`)](#10-configuration-reference-configreleaseconf)
- [11. Evidence artefacts](#11-evidence-artefacts)
- [12. Installing the shim](#12-installing-the-shim)
- [13. Recovering from a partial release](#13-recovering-from-a-partial-release)
- [14. Honest limits](#14-honest-limits)
- [15. Reference tables](#15-reference-tables)

## 1. What the engine is

`scripts/release/release_all.sh` is one script that takes a git work tree from "uncommitted work" to
"released, published wherever credentials and APIs allow, next version opened". It is not
Constitution-specific: every value that differs between projects is read from the project it is run in.

| Reads | From |
| --- | --- |
| which project is being released | `git rev-parse --show-toplevel` — running the shim from any checkout releases **that** checkout |
| tag prefix, changelog path, targets, push remotes | `<project>/config/release.conf`, else derived from the project's own tags and `git remote -v` |
| credentials | `~/api_keys.sh`, sourced with `set -a`; **variable names only** are printed, never a value (§11.4.10) |
| preparation steps | each is gated on the project's own script existing, so a project without the Constitution's tooling skips the steps it does not have (§11.4.96 latent binding) |

Two entry points, one program:

| Path | What it is |
| --- | --- |
| `scripts/release.sh` | a **symlink** to `release_all.sh`, installed per project by `ensure_release_shim.sh` (§12). It forwards every argument and adds nothing. |
| `scripts/release/release_all.sh` | the engine. Resolves its own symlinks first, so its location — not the link's — decides the Constitution root. |

The engine compares the resolved project root against its own resolved location and reports either
`constitution: this project IS the Constitution` or `constitution: <path>`. That flag changes the
**wording** of the preflight report only; behaviour is identical.

## 2. Interface: invocation, flags, exit codes

### 2.1 Flags

Verbatim from `bash scripts/release.sh --help` (the flags are parsed in the same file, so the help text
and the code cannot drift without the parser changing):

| Flag | Effect (as implemented) |
| --- | --- |
| `--release` | performs a REAL release; sets `WANT_REAL=1` and asks for interactive confirmation listing every platform and repository. It does **not** itself set the do-it flag — the operator's `y` does. |
| `--yes`, `-y` | real release without asking; sets `DO_IT=1` and `WANT_REAL=1` (implies `--release`). |
| `--dry-run` | prints every action and changes nothing. It is **the default**: `DO_IT` starts at `0` and no other flag but `--yes`/a confirmed `--release` sets it. |
| `--tag TAG` | release an explicit tag instead of the derived next version. |
| `--with-retest` | adds the heavy full-suite retest to the validation gate (§11.4.40). |
| `--production` | `CLASS=release` — a full release (see §4). |
| `--prerelease` | `CLASS=prerelease` — a provisional pre-release. **The default.** |
| `--no-publish` | skips phase 7 entirely; commit + tag + handover only. Phase 7 prints `publishing disabled (--no-publish)`. |
| `--platforms "<p> ...\|all"` | restricts targets. `<p>` ∈ `github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee`; default `all`; an unknown name is exit 2. |
| `--publish-only` | publish an EXISTING tag: phases 2–6 and 8 are skipped, no commit, no new tag, no handover. |
| `--allow-dirty` | permit a dirty tree at tag time. Phase 5 commits everything first, so this only covers files a hook or generator writes **after** that commit. It is not a way to protect uncommitted work. |
| `--conf FILE` | read tag/target configuration from `FILE` instead of `<project>/config/release.conf`. |
| `--quiet` | suppresses per-step detail (`say`). Phase headers, errors and the final summary still print. |
| `-h`, `--help` | prints the header comment block (lines 2–40) and exits 0. |

An unrecognised argument is `release: unknown argument '<x>' (try --help)` and **exit 2**.

### 2.2 Exit status

| Code | Meaning |
| --- | --- |
| `0` | complete, **or** a clean dry run, **or** a real release where every configured target was SKIPPED (tag pushed, nothing published — the summary says so explicitly) |
| `1` | aborted, or partially published / partially pushed |
| `2` | usage or environment error |

The final summary is the machine-readable verdict, and it distinguishes three outcomes rather than two:

```text
  published: 8   skipped: 0   failures: 0
RELEASE COMPLETE — helixconstitution-v73.9
```

```text
RELEASE COMPLETE — <tag> (tagged and pushed)
NOTHING PUBLISHED — <n> configured target(s) were skipped (no credential, or the provider
needs other tooling). The TAG exists on every upstream; no platform release was created.
```

```text
RELEASE PARTIAL — <tag> is tagged locally but NOT on every upstream (§11.4.299).
RELEASE PARTIAL — <tag> is tagged and pushed; <n> platform(s) failed.
```

### 2.3 A real dry run, quoted

Run at the revision of this document (`bash scripts/release.sh --dry-run`, exit 0). Abridged to the
phase headers and one line per phase; the full run is 141 lines.

```text
=== 1/8 PREFLIGHT
  project:     <checkout> (<abs path>)
  current tag: helixconstitution-v73.8
  next tag:    helixconstitution-v73.9
  release tag: helixconstitution-v73.9 (prerelease)
  config:      <checkout>/config/release.conf
  distinct repository URLs: 6
  token CODEBERG_GITEA_TOKEN: present
  target: github HelixDevelopment/constitution  [will publish]
  target: gitverse helixdevelopment/HelixConstitution  [will publish]
  publishable targets: 8 of 8 (the rest are skipped, not failures)
  DRY RUN — nothing will be committed, tagged or published
=== 2/8 COMMIT pending work
  [dry-run] would commit pending work
=== 3/8 PREPARE release artifacts
  [dry-run] promote CHANGELOG entry for helixconstitution-v73.9
=== 4/8 VALIDATE
  [dry-run] badge --check, manifest --verify
=== 5/8 COMMIT + PUSH the prepared release
  [dry-run] push_all_upstreams.sh --apply
=== 6/8 TAG helixconstitution-v73.9
  [dry-run] git tag -a helixconstitution-v73.9 -m 'helixconstitution-v73.9' && push the tag to every upstream
=== 7/8 PUBLISH platform releases
  [dry-run] gh release create helixconstitution-v73.9 --repo HelixDevelopment/constitution (GH_TOKEN=***)  [REST fallback available]
  [dry-run] POST https://api.gitverse.ru/repos/helixdevelopment/HelixConstitution/releases (GITVERSE_TOKEN=***; Accept: application/vnd.gitverse.object+json;version=1; probes tags/helixconstitution-v73.9 first)
=== 8/8 HANDOVER — open the next development cycle
  [dry-run] open the helixconstitution-v74.0 cycle and push it
DRY RUN — nothing was committed, tagged or published. Re-run with --yes to release.
```

Two things to read out of that transcript: a dry run reaches **no network** for publishing (phase 7
prints the request it *would* make, with `***` where the token goes), and the handover target is the
version *after* the released one (`v73.9` released → `v74.0` opened, §9).

## 3. The eight phases, and what each one proves

Every phase prints `=== N/8 <NAME>` before it acts, so a log reader can see exactly where a run
stopped. "Proves" below is the claim a PASS at that phase licenses — nothing wider.

| # | Phase | What it does | What it proves | What it refuses |
| --- | --- | --- | --- | --- |
| 1 | `PREFLIGHT` | reports project, Constitution-or-consumer, current tag, derived next tag, release tag + class, config file, count of distinct repository URLs, every token **present/absent by name**, the platform filter, one line per target annotated `[will publish]` or `[SKIP — <VAR> absent]`, a `publishable targets: N of M` line, and `git`/`curl`/`python3` presence (plus notes when `gh`/`glab` are absent) | that the run's inputs resolve: a project root, a version line, at least one target, the three required tools | not inside a git work tree, no derivable prefix, no tag matching the prefix, a tag remainder that is not a version, an unreadable `--conf`, an unknown config key, a `TARGET` row with an unknown platform or no owner/repo slot, an unknown platform name, a missing required tool, `--publish-only` naming a tag that does not exist locally — all exit 2; an explicit `--tag` that already exists — exit 1 |
| 2 | `COMMIT pending work` | lists and commits pending changes so the tag is cut from a clean tree (a clean tree is a no-op) | that what is about to be pushed and published is committed, and that nothing forbidden is in that set | a staged path matching the forbidden pattern (`.env*`, `id_rsa*`, `*.pem\|key\|p12\|keystore`, `__pycache__/`, `node_modules/`, `*.log\|pyc\|class\|so\|exe`) — exit 1 naming each path (§11.4.30); a failing `git add`/`git commit` — exit 1 |
| 3 | `PREPARE release artifacts` | promotes the changelog heading (§8), bumps every `docs/scripts/*.md` revision header, regenerates the tracker docs (`sync_issues_docs.sh --skip-formats`), README doc links, suite manifest + runner-guide census, then **one** export pass, then the per-release log (§7), then the README badges | that the documentation set and the release log were regenerated **in an order that cannot publish a stale badge or a stale sibling**, from the project's own tools | nothing — a failing preparation step prints `WARNING` plus the last line of its log and the run continues (the release-log step included) |
| 4 | `VALIDATE` | `compute_badges.sh --check`, `run_full_suite.sh --verify-manifest`, and with `--with-retest` `run_full_suite.sh --include-heavy` | that the project's own checks pass at the tree that is about to be tagged | **any** validation failure — exit 1, before the tag exists |
| 5 | `COMMIT + PUSH the prepared release` | commits the prepared work, then pushes through `scripts/sync/push_all_upstreams.sh --apply` (falling back to `git push --all`) | that the released commits are on **every** upstream, not one (§11.4.299) | a failing release commit — exit 1; a failing `push_all_upstreams.sh` — exit 1 |
| 6 | `TAG <tag>` | delegates to `scripts/release/tag_and_release.sh --tag <tag> --sha <HEAD> --remotes "<one name per distinct repository>" [--prerelease] --message <tag>` | that the tag exists, is annotated, and reached every remote **atomically with the main commit** (the tagger re-fetches, requires every remote's `main` to be an ancestor of the SHA, requires a clean tree and the tag as the changelog's first `## ` heading, and checks badges) | a dirty tree unless `--allow-dirty` — exit 1; a failing tagger — exit 1; a `PUSH_REMOTES` name that is not a configured remote — exit 2 |
| 7 | `PUBLISH platform releases` | one `PASS`/`SKIP`/`FAIL` line per target, in config/remote order, filtered by `--platforms` (§6) | for each target, exactly what its line says — `PASS (object)` means a release object was created, `PASS tag present` means only the tag was verified, `SKIP` means the credential or tooling was absent | nothing — a platform `FAIL` is recorded and the run continues, because the tag is already public |
| 8 | `HANDOVER — open the next development cycle` | ensures the `## Unreleased … development toward <next>` heading exists, commits it together with the release evidence report, and pushes again | that the next cycle is open in the changelog and the evidence is committed and pushed | nothing — a failed handover push prints `WARNING` |

`--publish-only` replaces phases 2–6 with one `SKIPPED` line and skips phase 8 as well; the evidence
report is then committed on its own (`docs(release): <tag> publish evidence`).

## 4. Release class: `--production` versus provisional

`CLASS` is `prerelease` unless `--production` is given. The class travels to exactly four places:

| Consumer | `prerelease` (default) | `release` (`--production`) |
| --- | --- | --- |
| the changelog heading written in phase 3 | `## <tag> — <date> — PROVISIONAL pre-release` | `## <tag> — <date> — release` |
| the release-notes first line | `<tag> (prerelease) — released <date>` | `<tag> (release) — released <date>` |
| GitHub / Gitea / GitVerse / Gitee / GitFlic payloads | `prerelease: true` (GitFlic: `preRelease: true`) | `false` |
| `tag_and_release.sh` | receives `--prerelease` | receives no such flag |

GitLab is the one gap, and it is the provider's: the GitLab release payload carries no pre-release flag
(the tagger's own comment records that `glab 1.129.0` has no `--prerelease` either), so a provisional
release on GitLab looks like a final one.

The default is deliberately the honest one: an unproven cut is labelled provisional (§11.4.290) rather
than being presented as a full release.

## 5. Targets, `--platforms`, and partial-provider semantics

### 5.1 How targets are resolved

1. If `config/release.conf` carries `TARGET` rows, they are used verbatim (`platform|api-base|owner/repo|token-var`).
2. Otherwise every **push URL** in `git remote -v` is parsed and mapped to a platform by host; a host with
   no mapping is reported as `remote not a release platform: <host> (<slot>)` and dropped **by name**,
   never silently. Provider-specific path shapes are normalised (`ssh.dev.azure.com:v3/<org>/<project>/<repo>`,
   `dev.azure.com/<org>/<project>/_git/<repo>`, `<region>.amazonaws.com/v1/repos/<repo>`).
3. Two targets with the same platform *and* the same slot are merged (`add_target` deduplicates).
4. No targets at all is exit 2: `no release targets: no config TARGET rows and no remotes on a supported platform`.

### 5.2 Partial-provider semantics — a SKIP is never a failure

- `--platforms` filters the **configured** targets, and it filters them everywhere they are listed: preflight
  prints only the targets that pass the filter, and its `publishable targets: N of M` line counts only those.
  It cannot invent a target the project does not configure.
- A configured platform whose token variable is empty is reported `SKIP` with the variable **name**.
  A GitHub target resolves that name from `GITHUB_TOKEN_PR_WRITE`, then `GITHUB_TOKEN`, then
  `GH_TOKEN` (any of the three, in that order), so its `SKIP` names all three and adds the credential
  types that satisfy a GitHub release:
  `github:owner/repo SKIP GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN absent — set GITHUB_TOKEN_PR_WRITE
  (or GITHUB_TOKEN, or GH_TOKEN) to a credential that can write repository contents …`. It is not a
  FAIL, it is not counted in `failures`, and it does not change the exit code. A `TARGET` row that
  names its own token variable is honoured as declared and its `SKIP` names that variable.
- CodeCommit is special-cased: it carries no HTTP token, so it is usable only when the `aws` CLI is on
  `PATH`; otherwise it is `SKIP` with that reason.
- If **every** configured target is skipped, the release still completes and the summary says
  `NOTHING PUBLISHED`, with the tag confirmed pushed. Exit 0 — the tag is the release; the platform
  objects are a convenience (§11.4.201: an honest SKIP is a result, not a success claim).
- A genuine `FAIL` (bad token, 403, wrong slot, missing object) is counted, the run continues, and the
  exit code becomes 1 with `RELEASE PARTIAL`.

### 5.3 What each target result word means

| Word | Meaning |
| --- | --- |
| `PASS (gh)` / `PASS (REST)` | GitHub release object created (by the CLI, or by the REST fallback). |
| `PASS (HTTP 200\|201)` | the provider created the release object. |
| `PASS tag present …` | the provider **has no release object**; the tag was verified instead (§6). |
| `SKIP <var> absent` | no credential: nothing was attempted. |
| `SKIP already exists (…)` | an idempotent re-run: the release was there. |
| `SKIP slot must be org/project/repo` | an Azure slot that cannot address a repository. |
| `FAIL HTTP <code>: <body head>` | the provider refused; the body head is quoted so the cause is readable. |

## 6. Per-provider publication reality

This is the section to read before promising anyone that "the release is on every platform". Seven of
the ten supported platforms have a **release object**; three do not, and for those a PASS means the
**tag was verified**, nothing more.

| Platform | Auth | Endpoint | Release object? | Idempotency signal |
| --- | --- | --- | --- | --- |
| `github` | `Authorization: Bearer <GITHUB_TOKEN_PR_WRITE>` (falls back to `GITHUB_TOKEN` **only** for the default variable name); `gh` first if present | `POST /repos/{owner}/{repo}/releases` | **yes** | `422`/`409` with `already_exists` → `SKIP` |
| `gitlab` | `PRIVATE-TOKEN: <GITLAB_TOKEN>` | `POST /api/v4/projects/{url-encoded path}/releases` | **yes** | `409`, or `400` whose body says "already exists" → `SKIP` |
| `codeberg`, `m3w` | `Authorization: token <VAR>` | `POST {base}/api/v1/repos/{owner}/{repo}/releases` | **yes** (Gitea/Forgejo) | `409` → `SKIP` |
| `gitflic` | `Authorization: token <GITFLIC_TOKEN>` (**`Bearer` is rejected 403**) | `POST /project/{owner}/{project}/release` | **yes** | `422`/`409`/`500` whose body says already/exist/duplicate → `SKIP` |
| `gitverse` | `Authorization: Bearer <GITVERSE_TOKEN>` **and** `Accept: application/vnd.gitverse.object+json;version=1` on every request | `POST /repos/{owner}/{repo}/releases` | **yes** | probes `GET .../releases/tags/<tag>` first; `200` → `SKIP` |
| `gitee` | `access_token` **query parameter** (not a header) | `POST /api/v5/repos/{owner}/{repo}/releases` | **yes** | `400`/`409`/`422` whose body says already/exist → `SKIP` |
| `bitbucket` | `Authorization: Bearer <BITBUCKET_TOKEN>` | `GET /repositories/{workspace}/{repo}/refs/tags/<tag>` | **no release object** — the "release" is the tag plus optional Downloads | `200` → `PASS tag present`; `404` → `FAIL` ("the git push did not land") |
| `azuredevops` | HTTP Basic `-u ":$AZURE_DEVOPS_TOKEN"` | `GET /{org}/{project}/_apis/git/repositories/{repo}/refs?filter=tags/<tag>` | **no release object** (Releases live in Pipelines) | `200` + the ref present → `PASS tag present` |
| `codecommit` | AWS credentials + the `aws` CLI (SigV4) | `aws codecommit list-tags-for-resource` | **no release object** | the tag listed → `PASS tag present`; no `aws` CLI → `SKIP` |

Three measured provider quirks worth knowing before you read a failure as your own mistake:

1. **GitVerse requires its custom media type on every request.** Without
   `Accept: application/vnd.gitverse.object+json;version=1` the service answers **HTTP 415** (or a
   `400 VALIDATION_ERROR` on some paths). A 415 is a content-negotiation failure, not a network block —
   the engine keeps that lesson in the source precisely because reading it as "the gateway refuses this
   host" cost a release cycle.
2. **GitVerse answers HTTP 422 with the misleading message "Request body must not be empty" when a
   release for that tag already exists.** That is why the publisher probes
   `GET .../releases/tags/<tag>` **first** (idempotent by construction), and why, on a 422, it re-probes
   and reports `SKIP already exists` only when the tag really is there — otherwise it reports the 422 as
   a real payload rejection.
3. **GitFlic caps the release title** (a 422 `error.release.title.length` at 48 characters), so the tag
   is used as the title; a missing required field comes back as `500 NotReadablePropertyException`
   instead of a 400.

Notes payloads are capped per provider so a large log cannot cost the whole release: 100 000 bytes
overall, 8 000 for GitFlic, 60 000 for Gitee, each truncated with a line saying where the full entry
lives.

An empty or placeholder release body aborts the run (`release notes are empty or a placeholder —
refusing to publish a blank release body`), and the notes are **generated** from git history, never typed
(§7).

## 7. The exhaustive per-release log

`scripts/release/release_changelog.py <repo> <tag> [--out-dir DIR] [--print] [--rev REV]` derives the
release log from git. It exists because a hand-written log is a §11.4.6 bluff risk and because one
release shipped a 49-byte "log" — a heading and nothing else.

It emits, all derived from git and none of it invented:

- the tag, its commit, its date and the previous tag **in the same version line**;
- totals: commits in range, files changed, insertions, deletions;
- commits grouped by conventional-commit type (`feat`, `fix`, `perf`, `refactor`, `docs`, `test`,
  `build`, `ci`, `chore`, `style`, `revert`, plus `Other changes`), each with its short hash;
- an **exhaustive appendix** listing every commit in range with subject, short hash and author date;
- a `## Verification` section naming the exact commands that reproduce every figure, including a
  `diff` against the committed file.

The §11.4.44 header is written by the tool (`**Revision:** 1`, `**Last modified:** <the tag's own date>`).

**The ordering trap.** Phase 3 runs **before** the tag exists. A generator that insists on resolving
`refs/tags/<tag>` therefore fails exactly where it is needed, which is why the engine calls it with
`--rev HEAD`:

```bash
python3 scripts/release/release_changelog.py "$PROJECT_ROOT" "$TAG" --rev HEAD \
    --out-dir "$PROJECT_ROOT/docs/changelogs"
```

Two consequences, both deliberate:

- the document **rides inside the release commit** instead of being written after publication, so it is
  part of what was tagged (and `docs/changelogs/<tag>.md` — the path §11.4.41 names — is never empty);
- because the tag does not exist yet, the document says so in its own field table
  (`| Generated from | \`HEAD\` (the tag did not exist yet at generation time) |`), and `previous_tag()`
  steps back past the tag it is documenting so a log can never claim the release as its own predecessor.

The same tool is also called by `make_notes()` **without** `--out-dir`/`--rev` (i.e. `--print`) to build
the release-notes body, so the platform objects and the committed log come from one generator.

Exit codes: `0` written, `1` nothing to do (the tag is absent and no `--rev` was given), `2` usage or git
error. An `--out-dir` containing `..` is refused (2).

## 8. Changelog promotion and handover

`tag_and_release.sh` refuses to tag unless the **first** `## ` heading of the tagged changelog starts
with the tag. A changelog that keeps older prose above its release headings fails that check, so the
engine performs the surgery with its own tested tool instead of a `sed` one-liner:

```bash
python3 scripts/release/changelog_edit.py promote  <changelog> <tag> <label> <handover-tag> <date>
python3 scripts/release/changelog_edit.py handover <changelog> <handover-tag> <date>
```

| Mode | Guarantees |
| --- | --- |
| `promote` | collapses the bodies of any existing `## <tag>` and `## Unreleased` sections into **one** release section placed as the first `## ` heading, then puts the next-cycle `## Unreleased — <date> — development toward <handover-tag>` immediately after it, so the tag stays first. Idempotent: a re-run after a partial failure cannot duplicate a heading. |
| `handover` | ensures exactly **one** `## Unreleased` heading naming `<handover-tag>`, placed immediately after the first `## ` heading; rewrites a heading that names a different version and never adds a second one. |

Exit codes for both: `0` written (or already correct), `1` nothing to do, `2` usage/IO error. The tool
refuses a path containing `..`, and refuses to write into a parent directory that does not exist.

Phase 3 treats a promotion failure as a `WARNING` (`the tagger may refuse`) and phase 6 is where that
becomes fatal — one honest consequence, not two guesses.

## 9. Version derivation

The release tag is `TAG_PREFIX + <version>`, and the next version is computed with the **decimal carry**
rule of §11.4.151: every position right of the first is a single digit, and 9 carries left.

| Step | Rule (as implemented) |
| --- | --- |
| prefix | `TAG_PREFIX` from the config; otherwise derived from the newest version-looking tag by **commit date**, by stripping the trailing version |
| current version | `git tag -l "<prefix>[0-9]*" --sort=-v:refname \| head -1` — the search is scoped by prefix first, so an unrelated `v1.0.0` can never sort above `helixconstitution-v73.5` |
| owned pre-release group | a version may be `<release>-dev-<group>` (§11.4.230(F.1)); the group is split off and **it** is what gets bumped, so `73.5-dev-0.0.3 → 73.5-dev-0.0.4` |
| validation | each half must be dotted digits only; anything else is exit 2 (`refusing to guess a version`) |
| next | decimal carry on the owned half: `9 → 0` with `+1` to the left (`0.0.9 → 0.1.0`) |
| handover | the version **after** the released one, so the next cycle heading never names the version just released |

Measured at this revision: current `helixconstitution-v73.8` → next `helixconstitution-v73.9` →
handover opens `helixconstitution-v74.0`. An explicit `--tag` whose version part is not dotted digits
falls back to the derived next version for the handover (`HANDOVER_VER="$NEXT_VER"`).

An already-existing tag is a hard refusal (`tag <tag> already exists — refusing to reuse a version`),
exit 1. Versions are never reused and never skipped.

## 10. Configuration reference (`config/release.conf`)

`KEY=VALUE`, `#` starts a comment, surrounding whitespace is trimmed. **Four** keys are understood; any
other key is exit 2 with the known set named.

| Key | Meaning |
| --- | --- |
| `TAG_PREFIX` | the prefix every version carries (e.g. `helixconstitution-v`) |
| `CHANGELOG` | repository-relative changelog path (default `CHANGELOG.md`); also the file the release notes fall back to |
| `PUSH_REMOTES` | remote **names** — one per distinct repository — for the atomic main+tag push. Each name is validated against `git remote get-url` and an unknown name is exit 2 |
| `TARGET` | repeatable: `platform\|api-base\|owner/repo\|token-var`. The token-var may be omitted, in which case the platform's documented default is used |

`PUSH_REMOTES` exists because several remote names can reach the same repository (an old name GitHub
still answers to), and the tagger refuses an ambiguous set outright. The list is DATA, not a guess: URL
comparison cannot detect a rename.

No config file is not an error — targets are then derived from the remotes (§5.1).

Tokens live in `~/api_keys.sh` (sourced by the engine) or in the environment; the engine prints only
`present`/`absent` per variable **name** (§11.4.10). The config file itself contains no credential, only
variable names.

## 11. Evidence artefacts

| Path | Written by | Contents |
| --- | --- | --- |
| `docs/qa/releases/<tag>.md` | phase 7/8 of the engine | project, class, release timestamp, commit, a `\| target \| result \| detail \|` table with one row per attempted platform, and a `Next candidate` line naming the tag opened by the handover (or `(not opened: --publish-only)`) |
| `docs/changelogs/<tag>.md` | phase 3 (`release_changelog.py`) | the exhaustive generated log of §7, including its own reproduction commands |
| `CHANGELOG.md` | phase 3 (`changelog_edit.py promote`) and phase 8 (`handover`) | the release section named for the tag, first `## ` heading, plus the next-cycle `## Unreleased` heading |

The evidence report is written **before** the handover commit on purpose: writing it afterwards left a
permanently dirty tree and meant the release's own evidence was never committed — found by the handover
regression test, not by inspection.

## 12. Installing the shim

`scripts/release/ensure_release_shim.sh [--check|--force|--quiet] <project-root>` gives a project its
`scripts/release.sh` symlink, computed with `os.path.relpath` so an absolute path is never baked into a
checkout that may move. It is run by the Constitution's install, setup and update entry points.

| Mode | Behaviour | Exit |
| --- | --- | --- |
| default (apply) | idempotent and non-destructive: creates the link, or repoints a link that points elsewhere; **never** clobbers a real file | `0` ok, `1` a real (non-symlink) file is in the way and was left untouched, `2` usage/environment |
| `--check` | verify only, writes **nothing**: the shim must exist, be a symlink, not dangle, point at the computed target and resolve to a readable+executable file | `0` ok, `1` any of those fails, `2` usage |
| `--force` | replaces a real file or a wrong link; refuses to replace a real **directory** | `0` ok, `2` refused |

`--quiet` prints problems only. After creating a link, the helper proves it resolves (`-r` and `-x`) —
"a broken link is worse than no link: it looks installed".

## 13. Recovering from a partial release

A partial is a real state with one correct remedy, and it is never a second tag.

1. Read the failing target's own message in `docs/qa/releases/<tag>.md` (`FAIL HTTP 403: …`).
2. Fix the cause (token scope, slot, provider header).
3. Re-publish **that platform for the existing tag**:

   ```bash
   bash scripts/release.sh --publish-only --platforms <platform> --tag <tag>
   ```

   No commit, no new tag, no handover. Every publisher is idempotent, so a target that already succeeded
   reports `SKIP already exists` rather than failing.
4. If the *push* was incomplete (`RELEASE PARTIAL … NOT on every upstream`), repair parity with
   `bash scripts/sync/push_all_upstreams.sh --repo . --branch main --apply` — fast-forward only, never
   force (§11.4.113). `scripts/sync/verify_upstream_parity.sh` reads it back.

## 14. Honest limits

- **The engine proves process, not product.** A PASS at phase 4 means the project's own checks passed at
  that tree; it does not prove the release works for its users (§11.4.108, §11.4.185).
- **A SKIP proves an absence of credentials or tooling**, not that the platform is unreachable. The
  target may well accept a release the moment a token is present.
- **`PASS tag present` is not a release object** on Bitbucket, Azure DevOps and CodeCommit (§6). Never
  report those three as "the release page is live".
- **The dry run performs no publishing and no network for phase 7**, so it cannot prove a credential
  works — only that it is present (§11.4.201: an untested credential is unproven, not good).
- **A clean tree is not a clean history.** Phase 2 stages `git add -A`; it does not review what it
  staged beyond the forbidden-artefact list. Review before consenting.
- **Provider behaviours are measured, not guaranteed.** The GitVerse 415/422 and GitFlic 48-character
  title behaviours were measured in 2026-12; a far-side change would surface as a new HTTP code or body,
  which the engine reports verbatim rather than interpreting.
- **UNCONFIRMED:** whether any provider accepts an oversized body beyond the caps imposed here; whether
  Azure DevOps `refs?filter=tags/<tag>` can paginate past a large tag list; whether GitVerse accepts a
  request body that ends with a newline in every case (the engine sends the notes file verbatim,
  newline included, and a real release with that payload has not been re-recorded at this revision).
- **The `--help` text is the header comment block**, so it is accurate by construction for the flags it
  lists; behaviour beyond the flags (phase ordering, refusal reasons) is documented here from the source.

## 15. Reference tables

### 15.1 Exit codes seen by a caller

| Situation | Code |
| --- | --- |
| clean dry run | 0 |
| real release, ≥1 target published, no failures, push complete | 0 |
| real release, every target skipped (tag pushed) | 0 |
| `--release` with no terminal to confirm on | 2 (`re-run with --yes`) |
| operator answered anything but yes | 1 |
| validation failed, forbidden artefact staged, tagger failed, push failed | 1 |
| ≥1 platform FAILed, or the tag/push was incomplete | 1 |
| usage / environment (unknown flag or platform, bad config key, missing tool, no targets) | 2 |

### 15.2 Files the engine writes on a real run

| Path | Phase |
| --- | --- |
| `CHANGELOG.md` (promotion, then handover heading) | 3, 8 |
| `docs/scripts/*.md` revision headers, tracker docs, README links, suite manifest, HTML/PDF exports, README badges | 3 |
| `docs/changelogs/<tag>.md` | 3 |
| `docs/qa/releases/<tag>.md` | 7/8 |
| git: one pre-release commit, one release commit, one tag, one handover commit | 2, 5, 6, 8 |

A dry run writes none of them (it creates and removes one private temp directory).
