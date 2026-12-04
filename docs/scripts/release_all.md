# `release_all.sh` — user guide

| Field | Value |
|---|---|
| Revision | 8 |
| Last modified | 2026-12-04T13:04:28Z |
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
| 1 | `PREFLIGHT` | reports the project, whether it is the Constitution, the current tag, the derived next tag, the release tag and class, the config file, the number of distinct repository URLs, every target, the platform filter, and each token **present/absent by variable NAME**; checks `git`, `curl`, `python3`; notes when `gh` is absent | not inside a git work tree (2); unknown argument (2); unknown platform name (2); unreadable `--conf` file (2); unknown config key (2); a `TARGET` row with an unknown platform or no owner/repo slot (2); no version tag to derive a prefix from (2); no tag matching the prefix (2); a tag whose remainder is not a version (2); a missing required tool (2); `--publish-only` naming a tag that does not exist locally (2); an explicit `--tag` that already exists (1); no release targets at all (2) |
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
| `--platforms "LIST"` | restrict publishing to a subset of `github gitlab codeberg m3w gitverse gitflic`, or `all` (default). An unknown name is refused (exit 2) with the known set named |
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
and trailing), and recognises exactly three keys; any other key is exit `2`.

| Key | Meaning |
|---|---|
| `TAG_PREFIX` | the prefix every version tag carries (§11.4.151) |
| `CHANGELOG` | repository-relative changelog path; the release notes are the tag's section of it (default `CHANGELOG.md`) |
| `TARGET` | one row per release target: `platform\|api-base\|owner/repo\|token-variable-name` |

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

# gitverse — api.gitverse.ru, `Authorization: Bearer`, POST /repos/{owner}/{repo}/releases
TARGET=gitverse|https://api.gitverse.ru|helixdevelopment/HelixConstitution|GITVERSE_TOKEN
```

Honest boundary on the columns: the `api-base` and token-name columns are validated and echoed
(`token <NAME>: present|absent` in the preflight, `target: <platform> <owner/repo>` per row), but
the publishers call each platform's fixed API host and read that platform's conventional token
variable — `GITHUB_TOKEN_PR_WRITE` (or `GITHUB_TOKEN`), `GITLAB_TOKEN`, `CODEBERG_GITEA_TOKEN`,
`M3W_GITEA_TOKEN`, `GITFLIC_TOKEN`, `GITVERSE_TOKEN`. Changing a row's API base or token name in the
config does not redirect the request; it changes what the preflight reports. Treat those columns as
documentation of the fixed contract, and keep them accurate.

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

A host that is not in the map is reported as `remote not a release platform: <host> (<slot>)` and
skipped — never silently published somewhere unexpected, and never counted as a target. Targets are
deduplicated on platform + slot, so several remote names pointing at the same repository (an old
name the forge still answers to, an `origin`/`upstream` pair) collapse to one publish call.

Config rows, when present, are used instead of derivation. Mixed operation is not offered: it is
either the config's rows or the remotes.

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
| `gitverse` | `POST https://api.gitverse.ru/repos/<slot>/releases` with `Authorization: Bearer` and `Accept: application/json` (GitHub-compatible shape, no `/api/v1` prefix) | `{tag_name, name, body, prerelease}` | `200`/`201` PASS; `409`/`422` SKIP; `415` FAIL with the gateway explanation; `401`/`403` FAIL; everything else FAIL |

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
| gitverse:helixdevelopment/HelixConstitution | FAIL | HTTP 415 UNSUPPORTED_MEDIA_TYPE — … |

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
without writing a report (it does create the `docs/qa/releases/` directory if absent).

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
- **GitVerse's 415 is a gateway refusal, not a token problem.** Measured 2026-12-04, from its own
  developer documentation (`gitverse.ru/docs/developers/public-api/`): the API host is
  `api.gitverse.ru`, it is GitHub-compatible (`Authorization: Bearer`, `POST /repos/{owner}/{repo}/releases`
  with `tag_name`/`name`/`body`/`prerelease`, no `/api/v1` prefix — that shape answers
  `400 VALIDATION_ERROR`). With the documented shape the service answers
  `415 UNSUPPORTED_MEDIA_TYPE` to every request — GET and POST, with and without credentials, with
  `Content-Type`/`Accept` set and a browser User-Agent — while `gitverse.ru` itself answers `200` for
  its docs. The call is implemented to the contract and the real answer is reported verbatim; it will
  publish the moment the gateway stops refusing, with no code change. The older `gitverse.ru` host
  serves a `429` anti-bot stub, equally independent of the token.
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
  failed.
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
