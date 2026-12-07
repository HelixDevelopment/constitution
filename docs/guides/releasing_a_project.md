# Releasing a project that incorporates the Constitution

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T13:27:20Z |
| Status | active |
| Authority | Task guide; no new anchor. §11.4.257 (guides), §11.4.151 (version naming), §11.4.299 (upstream parity), §11.4.230(F) (release train), §11.4.290 (provisional labelling), §11.4.10 (credentials), §11.4.44 govern. |
| Scope | A human or an agent cutting a release of any project that incorporates the Constitution. |

## Table of contents

- [The three ways a release can legitimately end](#the-three-ways-a-release-can-legitimately-end)
- [1. First-time setup: give the project its shim](#1-first-time-setup-give-the-project-its-shim)
- [2. Make sure the tokens are where the engine looks](#2-make-sure-the-tokens-are-where-the-engine-looks)
- [3. Dry run first, and read it](#3-dry-run-first-and-read-it)
- [4. Cut the release](#4-cut-the-release)
- [5. What to expect in each phase](#5-what-to-expect-in-each-phase)
- [6. Verify, then tell the truth about it](#6-verify-then-tell-the-truth-about-it)
- [7. Re-publish a single platform after fixing its token](#7-re-publish-a-single-platform-after-fixing-its-token)
- [8. Release only some platforms](#8-release-only-some-platforms)
- [8a. Releasing with only some providers configured (the normal case)](#8a-releasing-with-only-some-providers-configured-the-normal-case)
- [9. When a platform FAILs](#9-when-a-platform-fails)
- [10. What the release does not do](#10-what-the-release-does-not-do)
- [Cheat sheet](#cheat-sheet)
- [Related](#related)


This guide is the practical path from "work is done" to "released, and I know exactly what happened".
The reference for every flag and every contract is `docs/scripts/release_all.md`; the shim step has its
own companion at `docs/scripts/ensure_release_shim.md`.

## The three ways a release can legitimately end

Know these before you start, so you never mistake one for another:

| Ending | Output | Exit | What it means | What to do next |
| --- | --- | --- | --- | --- |
| Complete | `RELEASE COMPLETE — <tag>` | `0` | Tag cut, pushed to every upstream, every selected platform published | Read the evidence report, verify the next-cycle heading |
| Partial | `RELEASE PARTIAL — <tag> is tagged and pushed; N platform(s) failed.` | `1` | **The release exists.** The tag is public; one or more platforms refused. Not a failure of the release, a failure of a mirror. | Fix the cause, then re-publish only the affected platforms |
| Nothing happened | `aborted by the operator`, `no terminal to confirm on`, `tag … already exists`, `validation failed`, or a dry-run banner | `1` or `2` | Nothing was committed, tagged or published | Correct the cause and run again |

A dry run is its own thing: it exits `0`, prints what it *would* do, and changes nothing. Never
describe a dry run as a release, and never treat exit `0` from a dry run as evidence that a release
happened — read the summary line.

## 1. First-time setup: give the project its shim

Every incorporating project carries `scripts/release.sh` — a relative symlink to the Constitution's
release engine. It is what makes "release this project" a one-command act with no per-project copy to
drift.

```bash
# from the project root
bash /path/to/constitution/scripts/release/ensure_release_shim.sh .
```

Expected: `release shim created: <project>/scripts/release.sh -> ../constitution/scripts/release/release_all.sh`
(and, for a consumer, the notice that it releases **itself** — its own tags, changelog and targets —
not the Constitution).

Already installed, re-pointing after the Constitution moved, CI verification, and the `--force` case
are all covered in `docs/scripts/ensure_release_shim.md`. In short:

```bash
bash <constitution>/scripts/release/ensure_release_shim.sh --check .   # writes nothing; exit 1 if wrong
```

Installer- and updater-driven projects already have the shim: `install_constitution.sh`,
`update_constitution.sh`, `setup.sh` and `update.sh` call the helper non-fatally.

## 2. Make sure the tokens are where the engine looks

The engine reads `~/api_keys.sh` and uses the variables it finds **by name**. Values are never
printed: the dry run shows `***`, and the preflight reports only `token <NAME>: present|absent`.

```bash
export GITHUB_TOKEN_PR_WRITE=...   # or put the line in ~/api_keys.sh, one NAME=value per line
export GITLAB_TOKEN=...
export CODEBERG_GITEA_TOKEN=...
export M3W_GITEA_TOKEN=...
export GITFLIC_TOKEN=...
export GITVERSE_TOKEN=...
```

Rules that are not negotiable (§11.4.10): the keys file is never committed, never echoed, never
quoted into a document, and a token is never pasted into an issue, a chat or a command line that
history keeps. If you are unsure whether a token is set, ask the engine — the preflight line is the
answer, and reading the file yourself is not needed.

A platform whose token is absent is `SKIP`, not `FAIL`. You can release with three of six tokens: the
other three report the missing variable name and the release still completes with exit `0`. The
preflight tells you which is which before anything happens — each target is annotated `[will publish]`
or `[SKIP — <VAR> absent]`, summarised as `publishable targets: N of M (the rest are skipped, not
failures)`. Section 8 covers partial-provider releases in full.

## 3. Dry run first, and read it

```bash
bash scripts/release.sh
```

This is always safe: nothing is written at all — no commit, no tag, no report, not even the
`docs/qa/releases/` directory. Read three things:

1. **`next tag:`** — is that the version you intend to cut? The number is derived by decimal carry
   from the newest tag matching the project's prefix (`v73.5 → v73.6`, `v73.9 → v74.0`,
   `v9.9.9 → v10.0.0`), so an unexpected value usually means an unexpected tag exists.
2. **`token <NAME>:`** lines — every one you expect should say `present`.
3. **`target:`** lines — one per platform and repository. This is the complete list of places the
   release will appear. If a repository is missing, its remote is either absent or on a host the
   engine does not support; the preflight names such remotes as `remote not a release platform`.

## 4. Cut the release

Interactive (recommended for a human, and what `/release` does):

```bash
bash scripts/release.sh --release
```

The script prints the tag, the class and the full list of platforms and repositories, then asks
`Proceed? [y/N]`. Three answers matter:

- `y` — proceeds.
- anything else (`n`, a stray word) — aborts, **exit 1**, nothing changed.
- an empty answer, or no terminal at all — refuses, **exit 2**, nothing changed, and the message names
  the fix (`--yes`). This is deliberate: an unattended shell that forgot `--yes` gets a clear refusal,
  not a hang and not a silent release.

Unattended / automation:

```bash
bash scripts/release.sh --yes                       # provisional pre-release (the default class)
bash scripts/release.sh --yes --production          # full release (a label, not a gate)
bash scripts/release.sh --yes --with-retest         # + the heavy full-suite retest (hours)
```

If an agent is driving, it runs the same script through the registered `/release` action, which
forwards your arguments verbatim: `/release --yes`, `/release --platforms github gitlab`,
`/release --production`. Never let an agent re-implement the steps by hand.

## 5. What to expect in each phase

The engine prints `=== N/8` before each phase. What you should see, and what each phase can stop for:

| Phase | You will see | It stops only for |
| --- | --- | --- |
| 1 PREFLIGHT | project, whether it is the Constitution, current/next/release tag, config source, target list, token states, tool checks | a usage or environment problem (exit 2), or an explicit `--tag` that already exists (exit 1) |
| 2 COMMIT | `tree already clean` or `committed pending work` | a failing commit (exit 1) |
| 3 PREPARE | the changelog promoted to `## <tag> — <date> — PROVISIONAL pre-release` (or `— release`), then whichever project tooling exists (`sync_issues_docs`, `update_readme_doc_links`, `compute_badges`, `run_full_suite --generate-manifest`, per-script revision bumps) | nothing — a failing step is a `WARNING` that names the last log line |
| 4 VALIDATE | `badges: ok`, `suite manifest: ok`, and `full retest: ok` with `--with-retest` | **any validation failure aborts before the tag** (exit 1) and points at `/tmp/val_*.log` |
| 5 COMMIT + PUSH | `pushed to every upstream` | a failing push (exit 1) — a release whose commits are not on every upstream is not released (§11.4.299) |
| 6 TAG | `tagged <tag>` | a dirty tree at tag time unless `--allow-dirty` (exit 1), or a failing tagger |
| 7 PUBLISH | one `PASS`/`SKIP`/`FAIL` line per platform | nothing — a `FAIL` is recorded and the run continues, because the tag is already public |
| 8 HANDOVER | the next `## Unreleased … development toward <next>` cycle opened and pushed | nothing — a failed handover push is a `WARNING` |

A project without the Constitution's own tooling simply skips the phase-3 and phase-4 steps it does
not have; that is not a degraded release, it is the engine being project-agnostic.

## 6. Verify, then tell the truth about it

After a run, read the evidence report the engine wrote:

```text
docs/qa/releases/<tag>.md
```

It records the project, the class, the release timestamp, the commit sha, one row per platform with
its verdict and captured detail, and which candidate was opened next. To double-check one forge
independently, use the forge tool:

```bash
bash scripts/forge/forge.sh release-get --remote origin --tag <tag>
```

Then report exactly what happened: `RELEASE COMPLETE` means everything published; `RELEASE PARTIAL`
means the tag is out and N platforms are missing. There is no third story, and "probably fine" is not
one of them.

## 7. Re-publish a single platform after fixing its token

This is the common case: a token was expired, the release completed on five platforms and failed on
one. Do **not** cut a new version. Re-publish the existing tag:

```bash
# fix the token, then:
bash scripts/release.sh --yes --publish-only --platforms github
```

- No commit, no new tag, no handover — phases 2–6 and 8 are skipped.
- `--platforms` names exactly what to touch; use the platform name from the failing report row.
- `--yes` is required: `--publish-only` skips the prompt but still obeys consent, so a bare
  `--publish-only` prints the dry-run form and publishes nothing.
- Re-running is safe: a release that already exists reports `SKIP already exists`, never `FAIL`.

Re-publish everything for the existing tag (idempotent, so it is also the "just retry it all" path):

```bash
bash scripts/release.sh --yes --publish-only
```

If the tag itself is missing from a forge, that is a *push* problem, not a publish problem — fix the
remote push first (§11.4.299); `forge.sh release-ensure` refuses to create a release for a tag the
forge does not have.

## 8. Release only some platforms

```bash
bash scripts/release.sh --yes --platforms "github gitlab codeberg"
```

Valid names: `github`, `gitlab`, `codeberg`, `m3w`, `gitflic`, `gitverse`, `bitbucket`,
`azuredevops`, `codecommit`, `gitee`, or `all` (the default). An unknown name is refused with exit `2`
and the known set printed — a typo can never publish nowhere silently. The confirmation prompt lists
only the selected targets, and unselected targets do not appear in the preflight at all: they are not
contacted, not even to report a `SKIP`.

Note what this does **not** do: it filters *publishing*. Pushing, tagging and handover still apply to
the whole repository.

## 8a. Releasing with only some providers configured (the normal case)

Most users do not have all providers. The engine is built for that: nothing crashes and nothing is
invented.

**Where the target list comes from.** Targets are the `TARGET=` rows in `config/release.conf`; with no
config file, or a config file with no `TARGET=` rows, they are derived from `git remote -v` push URLs
mapped to the platforms the engine supports (`github.com`, `gitlab.com`, `codeberg.org`,
`git.m3w.org`, `gitflic.ru`, `gitverse.ru`, plus `bitbucket.org`, `gitee.com`, `dev.azure.com` and
CodeCommit hosts). A remote on any other host is reported as
`remote not a release platform: <host> (<slot>)` and skipped. Config rows and derivation are not
mixed: it is one or the other.

**Only the configured providers are covered.** A provider with no `TARGET` row and no matching remote
is simply not attempted. A project with two providers releases to two providers.

**A configured provider whose token is missing is `SKIP <VAR> absent`, and it is not a failure.** The
publisher returns before making any request. The release still completes for the providers that do
work, and the exit code reflects only real failures:

| Line you see | Counted as | Effect on the exit code |
| --- | --- | --- |
| `PASS` | published | none |
| `SKIP <VAR> absent` | skipped | none — a `SKIP` never fails a release |
| `SKIP already exists` | skipped | none (idempotent re-run) |
| `FAIL …` | failure | exit `1`, and the release is described as PARTIAL |

Measured 2026-12-04 in a scratch repository with two configured targets and no credentials:
`published: 0   skipped: 2   failures: 0`, `RELEASE COMPLETE`, exit `0`, with the honest line
`NOTHING PUBLISHED — 2 configured target(s) were skipped (no credential, or the provider needs other
tooling). The TAG exists on every upstream; no platform release was created.`

**Releasing a subset on purpose** — `--platforms` (section 8) is the tool; it removes the unselected
targets from the run rather than skipping them.

**Exit codes**, so a partial-provider run is never misread:

| Code | Meaning |
| --- | --- |
| `0` | release complete (or a clean dry run) — including a run where every provider was a `SKIP` |
| `1` | aborted (you said no, the tag exists, the tree was dirty at tag time), validation failed, a push failed, or at least one platform `FAIL`ed (PARTIAL) |
| `2` | usage or environment error: unknown argument or platform name, unreadable or invalid config, no tag to derive a version from, no targets at all, a missing required tool, no terminal to confirm on, no answer to the prompt |

**A dry run writes nothing.** No commit, no tag, no evidence report, and not even the
`docs/qa/releases/` directory — verified 2026-12-04 (`git status --porcelain` empty afterwards). Run a
dry run first with whatever subset you intend to publish.

## 9. When a platform FAILs

The `FAIL` line always carries the captured response. Work from it:

| What you see | Likely cause | What to do |
| --- | --- | --- |
| `SKIP <VAR> absent` | the token variable is not in the environment | add it to `~/api_keys.sh`, re-publish that platform |
| `FAIL HTTP 401` / `403` | token expired, revoked, or lacks release scope on that repository | reissue the token with release rights, re-publish that platform |
| `FAIL HTTP 404` | wrong owner/repo slot, or the token cannot see a private repository | fix the `TARGET` row or the token's visibility |
| `FAIL HTTP 422` (GitHub) whose body is not `already_exists` | usually a tag the repository does not know about | push the tag to that remote, then re-publish |
| `FAIL HTTP 415` (**GitVerse**) | the request did not carry the media type GitVerse requires on every call: `Accept: application/vnd.gitverse.object+json;version=1`. A `415` is a content-negotiation failure, not a network block — an earlier revision of this guide misread it as a gateway refusal, which was wrong and cost a release cycle | re-publish that platform once the fix carries the header; the host, the auth (`Authorization: Bearer`) and the endpoint (`POST /repos/{owner}/{repo}/releases`, no `/api/v1` prefix) were never the problem |
| `FAIL HTTP 403` (**GitFlic**) with the auth-scheme note | GitFlic wants `Authorization: token <t>`; a `Bearer` header is rejected | use the GitFlic token variable the engine reads; do not hand-craft the request |
| every platform `SKIP` | `~/api_keys.sh` missing or empty, or you ran with `--no-publish` | set the tokens; check the preflight `token …` lines |

Never "fix" a `FAIL` by editing the report, by re-running until something changes, or by publishing by
hand with a different tool and calling it done. The two legitimate responses are: fix the cause and
re-publish that platform, or record the platform as genuinely unavailable with the captured reason.

## 10. What the release does not do

- **It does not prove the product works.** It runs the project's validation gates (`--with-retest`
  adds the heavy suite); it is not a substitute for §11.4.185 manual QA before a release tag in a
  release class that requires it, and `--production` is a label, not evidence.
- **It does not force anything.** No force-push, no history rewrite, no tag reuse (§11.4.113,
  §11.4.151). A refused tag is a refused tag.
- **It does not invent versions.** With no tag to derive from, it stops (exit 2) rather than guess.
- **It does not fix a mirror.** A failing platform stays failed until you fix it; the report and the
  exit code carry that.
- **It does not decide your next work.** Phase 8 opens the next `## Unreleased` cycle in the
  changelog and pushes it; what goes in it is yours.

## Cheat sheet

```bash
bash scripts/release.sh                                    # dry run: read the plan
bash scripts/release.sh --release                          # interactive release (asks y/N)
bash scripts/release.sh --yes                              # unattended release
bash scripts/release.sh --yes --production --with-retest   # full release + heavy suite
bash scripts/release.sh --yes --platforms "github gitlab"  # publish to two platforms only
bash scripts/release.sh --yes --no-publish                 # commit + tag + handover only
bash scripts/release.sh --yes --publish-only --platforms X # re-publish one platform, same tag
bash scripts/release.sh --yes --publish-only               # re-publish every platform, same tag
bash scripts/release.sh --help                             # the engine's own header block
```

## Related

- `docs/scripts/release_all.md` — every flag, the config file format, the platform contract table,
  exit codes and the evidence report.
- `docs/scripts/ensure_release_shim.md` — the shim step.
- `docs/guides/multiforge_release_guide.md` — the per-forge `forge.sh` tool, for inspecting or
  repairing one forge release outside a full release run.
- `docs/guides/release_publishing_guide.md` — the older manual publishing path.
- `docs/qa/releases/` — past evidence reports.
- §11.4.151 (version naming and decimal carry), §11.4.230(F) (release train and handover), §11.4.290
  (provisional vs verified done), §11.4.299 (pushes are part of the release), §11.4.10 (credentials).
