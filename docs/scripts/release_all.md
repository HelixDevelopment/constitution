# `release_all.sh` — user guide

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-04T02:10:00Z |
| Status | active |

## Overview

`scripts/release/release_all.sh` is the ONE command that takes this repository from "uncommitted work in a
working tree" to "released, published on every platform we can reach, next version opened". It exists because
cutting `helixconstitution-v73.5` by hand took a dozen careful steps and three separate mistakes — a commit made
while the retest ran, a tagger invoked with an alias remote that pointed at the same repository twice, and a
codeberg remote silently swallowed into the GitHub slot — and every one of those was a step a script can do
identically every time.

**Default mode is a dry run.** Nothing is committed, tagged or published unless you pass `--yes`.

## The eight phases

| # | phase | what it does | refusals |
|---|---|---|---|
| 1 | PREFLIGHT | sources `~/api_keys.sh` and reports every token **present/absent by NAME only**; derives the next version from the newest `helixconstitution-v*` tag; lists remotes and distinct repository URLs | no tag to derive from; the target tag already exists |
| 2 | COMMIT | commits pending work so the tag is cut from a clean tree | — |
| 3 | PREPARE | promotes the CHANGELOG entry to `## <tag> — <date> — PROVISIONAL pre-release\|release`, bumps §11.4.44 revision headers, regenerates summaries, the README doc-link table, the badge row, the suite manifest and the runner guide | — (individual regeneration problems are warnings, not silent passes) |
| 4 | VALIDATE | badge `--check`, `run_full_suite.sh --verify-manifest`, gate ledger; with `--with-retest` also the §11.4.40 heavy suite | **any failure aborts before the tag** |
| 5 | COMMIT+PUSH | commits the prepared release commit and pushes to **all** upstreams | a push failure aborts |
| 6 | TAG | delegates to `scripts/release/tag_and_release.sh` (atomic main+tag push, per-remote read-back, duplicate-remote detection) | the tagger's own preflights |
| 7 | PUBLISH | GitHub ×2 (`gh` CLI), GitLab ×2 (`glab` preferred, REST API used), Codeberg + m3w + GitVerse (Gitea API), GitFlic (reported SKIP — not a Gitea API) | a platform FAIL is recorded and the run continues (the tag is already published) |
| 8 | HANDOVER | opens the next cycle (`## Unreleased — <date> — development toward <next>`), commits, pushes again, verifies parity | — |

Phase 7 never fakes a result: each platform reports `PASS` with its HTTP code, `SKIP` with the reason (no token,
already exists, not that API shape), or `FAIL` with the captured response. A GitHub `403` from the organisation
token-lifetime policy therefore appears as a FAIL with the message, not as a PASS.

## Prerequisites

- `git`, `curl`, `python3`; `gh` for the GitHub CLI path; `glab` is optional (this host's snap build is broken —
  the script uses the GitLab REST API instead, which is the same act with the same result).
- `~/api_keys.sh` containing, by variable name: `GITHUB_TOKEN` and/or `GITHUB_TOKEN_PR_WRITE`, `GITLAB_TOKEN`,
  `CODEBERG_GITEA_TOKEN`, `M3W_GITEA_TOKEN`, `GITVERSE_TOKEN`, `GITFLIC_TOKEN`.
- A `helixconstitution-v*` tag to derive the next version from.

## Usage examples

```bash
# what would happen, in full detail, touching nothing
bash scripts/release/release_all.sh

# release a PROVISIONAL pre-release (default class)
bash scripts/release/release_all.sh --yes

# release with the heavy §11.4.40 retest as the validation gate (hours)
bash scripts/release/release_all.sh --yes --with-retest

# a production release, and do not publish platform releases
bash scripts/release/release_all.sh --yes --production --no-publish

# an explicit tag instead of the derived one (refused if it already exists)
bash scripts/release/release_all.sh --yes --tag helixconstitution-v73.7

# publish ONLY GitHub for the existing tag — no commit, no new tag, no handover.
# This is the path to use when one platform's token was just fixed:
bash scripts/release/release_all.sh --yes --publish-only --platforms github

# publish the current tag to every platform whose token works (idempotent:
# releases that already exist report SKIP, never FAIL)
bash scripts/release/release_all.sh --yes --publish-only --platforms all
```

### `--platforms` and `--publish-only`

`--platforms` accepts any subset of `github gitlab codeberg m3w gitverse gitflic`, or `all` (the default —
that is the "release everywhere" behaviour). An unknown name is refused with exit `2` and the offending
value named, so a typo can never silently publish to nothing.

`--publish-only` skips phases 2–6 and 8: no commit, no version bump, no tag, no handover. It runs the
preflight token report and phase 7 for the tag that **already exists** (defaulting to the newest one, and
refusing a tag that is not present). This is how a single platform is published after its token is fixed,
without cutting a spurious new version.

Exit codes: `0` complete (or a clean dry run) · `1` aborted, or a partial release where the tag is published but
some platform failed · `2` usage/environment error.

## Edge cases

- **`--production` is a label, not a gate.** The script cannot prove production readiness; it records the class in
  the CHANGELOG heading. If the retest is not green, `--with-retest` will abort at phase 4 — which is the honest
  outcome, not a bug.
- **A version ending in `.9`** carries: `v73.9 → v74.0`, `v9.9.9 → v10.0.0` (§11.4.151 decimal carry). The test
  proves the four carry shapes and kills a mutant with the carry removed.
- **Duplicate remote URLs.** Several remote names point at the same GitHub repository (an old name GitHub still
  answers to). Phase 6 collapses only `github.com` URLs into one slot; anything else keeps its own name. This was a
  real bug: an unanchored match swallowed codeberg because its URL also contains
  `HelixDevelopment/constitution`. There is now a regression test for exactly that.
- **No `helixconstitution-v*` tag.** Refused — the script will not invent a starting version.
- **Tree already clean.** Phase 2 commits nothing and phase 5 still commits the release preparation.
- **A platform token absent.** That platform reports `SKIP` with the variable name; the release continues.
- **Re-running the publish for a tag that already exists.** Every platform answers "already exists"
  (GitHub `422`, GitLab/Gitea `409`) and is reported `SKIP — idempotent re-run`, not `FAIL`. Publishing is
  therefore safe to repeat after a partial failure; only the missing platforms need re-running.
- **GitVerse: correct contract implemented, but its gateway refuses this host.** Measured 2026-12-04 from
  its own docs (`gitverse.ru/docs/developers/public-api/`): the API host is **`api.gitverse.ru`**, it is
  **GitHub-compatible** — `Authorization: Bearer <t>`, `POST /repos/{owner}/{repo}/releases` with
  `tag_name`/`name`/`body`/`prerelease`, **no `/api/v1` prefix** (that shape returns
  `400 VALIDATION_ERROR`). With the documented shape the service answers
  **`415 UNSUPPORTED_MEDIA_TYPE` to every request** — GET and POST, with and without credentials, with
  `Content-Type`/`Accept` set and a browser User-Agent — while `gitverse.ru` itself answers `200` for docs.
  That is a gateway-level refusal, **not a token problem**, so the call is implemented to the contract and
  the real answer is reported verbatim; it will publish the moment the gateway stops refusing, with no code
  change. (The older `gitverse.ru` host serves a `429` anti-bot stub, equally independent of the token.)
- **GitFlic is not Gitea-shaped** — its real contract, measured 2026-12-04 against the live service and
  `docs.gitflic.ru/latest/api/`:
  - API host is **`api.gitflic.ru`** (NOT `gitflic.ru`, where every path answers `302`/`404`);
  - auth is **`Authorization: token <token>`** — a `Bearer` header is rejected with
    `403 AuthenticationException`, and the whole `api.gitflic.ru` host is auth-gated, so it answers `403`
    even for `/` without one;
  - paths carry **no `/api/v1` prefix**: a release is
    `POST /project/{owner}/{project}/release` with `{title, tagName, description, preRelease}`
    (`tagName` is required — omitting it yields `500 NotReadablePropertyException`);
  - **`title` is length-capped** (a 48-character title returns `422 error.release.title.length`), so the
    script sends the tag name as the title;
  - a duplicate returns `409`/`422`/`500` with an "already exists" body, which the script reports as
    `SKIP`, never `FAIL`.
- **Re-running after a partial failure.** The tag exists, so the run refuses to reuse it (§11.4.151). Re-publish
  the missing platform directly with the command in `docs/qa/releases/<tag>.md`.

## Internal behaviour

Version arithmetic and CHANGELOG rewriting are Python embedded in the script (no jq dependency, no external tool
that a host might lack). Token values are read by name inside a subshell and never printed — the dry-run shows
`TOKEN=***`. Platform payloads are built into `/tmp` files so `curl --data-binary @file` cannot mangle quoting.
Every phase prints `=== N/8` so a log reader can see exactly which phase stopped. The evidence report
`docs/qa/releases/<tag>.md` records the tag object, the release commit, what was published, what was skipped and
how many failures occurred.

## Related

- `scripts/release/tag_and_release.sh` — the tagger this script delegates to; it owns atomic pushes and per-remote
  read-back.
- `scripts/sync/push_all_upstreams.sh` — the ff-only push path used in phases 5 and 8.
- `scripts/badges/compute_badges.sh` — the badge row regenerated in phase 3 and checked in phase 4.
- `tests/release/test_release_all.sh` — 18 checks: version arithmetic (4 shapes), existing-tag refusal,
  missing-tag refusal, dry-run writes nothing, `--help`, the alias-collapse regression, and a paired mutation.
- `docs/qa/release-runbook.md` — the manual path this script automates.
- §11.4.151 (version naming / decimal carry), §11.4.230(F.4) (release handover), §11.4.290 (provisional
  labelling), §11.4.299 (parity), §2.1 (all upstreams), §11.4.10 (credentials).

## Last verified

2026-12-04 (fourth pass) — `tests/release/test_release_all.sh` → `total: PASS=35 FAIL=0`, adding the
GitVerse contract (documented endpoint, Bearer scheme, explicit 415 reporting). Live `--platforms gitverse`
→ `gitverse: FAIL HTTP 415 UNSUPPORTED_MEDIA_TYPE` — recorded as the gateway refusal it is.

2026-12-04 (third pass) — `tests/release/test_release_all.sh` → `total: PASS=32 FAIL=0`, adding the
GitFlic contract (plan targets `api.gitflic.ru`, publish is wired not a stub, the `token` auth scheme,
the tag-as-title rule). Live: `--publish-only --platforms gitflic` created
`helixconstitution-v73.5` on GitFlic at commit `3f5eede4` with the full 9,188-character changelog body
(`preRelease=true`, release id `7c54e3bb-7009-4217-9395-69853793d62a`), and a second run reported
`SKIP already exists (HTTP 409)` with exit `0`.

2026-12-04 (second pass) — `bash tests/release/test_release_all.sh` → `total: PASS=28 FAIL=0`, adding the
`--platforms` filter (unknown name refused, filter actually suppresses non-selected calls), `--publish-only`
(defaults to the existing tag, skips phases 2–6 and 8, refuses a non-existent tag), and a paired mutation
that neuters `want_platform` and must leak the other platforms — which it does.

2026-12-04 — `bash tests/release/test_release_all.sh` → `total: PASS=18 FAIL=0`, and
`bash scripts/release/release_all.sh` (dry run against this repository) → `current tag: helixconstitution-v73.5`,
`next tag: helixconstitution-v73.6`, all seven tokens `present`, eight remotes after alias collapse, and every
platform call printed with `***` in place of the token.
