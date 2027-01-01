# `release_all.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 37 |
| Created | 2026-12-04 |
| Last modified | 2027-01-01T15:30:00Z (revision 37: evidence staleness diff is `--no-renames` with an exact mode rule, PR 203 round 2); 2027-01-01T13:11:00Z (revision 36: the docs-only allow-list names the CHANGELOG.html/pdf/docx twins); 2026-12-24T18:00:00Z (revision 35: garbled `--qa-after-tag` row sentence repaired); 2026-12-24T16:00:00Z (revision 34: `--qa-after-tag` also gates the gaps changelog, PR 133 round 2 B1); 2026-12-24T14:00:00Z (revision 33: PR 133 review F1/F3/F5); 2026-12-23T19:02:31Z (revision 32: tests for an inherited note and a non-regular passthrough path; revision 31: `HELIX_RETEST_ENV_PASSTHROUGH` documented) |
| Status | active |
| Authority | Tool documentation; no new anchor. §11.4.151 (version naming), §11.4.230(F) (release train), §11.4.290 (provisional labelling), §11.4.299 (upstream parity), §11.4.10 (credentials), §11.4.18, §11.4.44 govern. |
| Scope | Any project that incorporates the Constitution, and the Constitution itself. |

## Table of contents

- [Overview](#overview)
- [The eight phases](#the-eight-phases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Flags](#flags)
- [Configuration file](#configuration-file)
- [Targets derived from remotes (no config, or a config with no `TARGET` rows)](#targets-derived-from-remotes-no-config-or-a-config-with-no-target-rows)
- [Partial provider coverage](#partial-provider-coverage)
- [Supported Git providers — all ten](#supported-git-providers-all-ten)
- [Tag derivation and the decimal-carry rule](#tag-derivation-and-the-decimal-carry-rule)
- [Consent and confirmation](#consent-and-confirmation)
- [Exhaustive release logs (mechanical, not typed)](#exhaustive-release-logs-mechanical-not-typed)
- [Publish read-back — the create is a CLAIM, not proof](#publish-read-back-the-create-is-a-claim-not-proof)
  - [Which providers can be read back](#which-providers-can-be-read-back)
  - [Honest boundary](#honest-boundary)
- [Platform contracts](#platform-contracts)
- [Error handling and fallbacks](#error-handling-and-fallbacks)
- [Exit codes](#exit-codes)
- [Evidence report](#evidence-report)
- [Consumer projects](#consumer-projects)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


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
| --- | --- | --- | --- |
| 1 | `PREFLIGHT` | reports the project, whether it is the Constitution, the current tag, the derived next tag, the release tag and class, the config file, the number of distinct repository URLs, every target annotated `[will publish]` or `[SKIP — <VAR> absent]`, a `publishable targets: N of M` summary, the platform filter, and each token **present/absent by variable NAME**; checks `git`, `curl`, `python3`; notes when `gh` is absent | not inside a git work tree (2); unknown argument (2); unknown platform name (2); unreadable `--conf` file (2); unknown config key (2); a `TARGET` row with an unknown platform or no owner/repo slot (2); no version tag to derive a prefix from (2); no tag matching the prefix (2); a tag whose remainder is not a version (2); a missing required tool (2); `--publish-only` naming a tag that does not exist locally (2); an explicit `--tag` that already exists (1); no release targets at all (2) |
| 2 | `COMMIT pending work` | commits anything uncommitted so the tag is cut from a clean tree (a clean tree is a no-op, not an error) | a failing `git add`/`git commit` (1) |
| 3 | `PREPARE release artifacts` | promotes the changelog's `## Unreleased` heading to `## <tag> — <date> — PROVISIONAL pre-release` (or `— release` for `--production`) and appends a fresh `## Unreleased … development toward <next>` heading; bumps the revision header of every `docs/scripts/*.md` via `scripts/doc_revision_bump.sh`; then runs whichever of the project's tooling exists — `scripts/testing/sync_issues_docs.sh --skip-formats`, `scripts/testing/update_readme_doc_links.sh`, `scripts/run_full_suite.sh --generate-manifest --write`, `scripts/run_full_suite.sh --sync-guide`, one `scripts/testing/export_docs_formats.sh --root` pass (falling back to `sync_issues_docs.sh --skip-trackers`) — **then writes the release log document** `docs/changelogs/<tag>.md` (§11.4.41) from git history via `release_changelog.py --out-dir`, and finally `scripts/testing/update_readme_badges.sh`. The order is deliberate: every step that mutates a §11.4.60 document runs before the export pass, and the badge writer runs last because the twins badge counts fresh `.html`/`.pdf` siblings | nothing — a preparation step that fails prints `WARNING` with the last line of its log and the run continues (the release-log step included) |
| 4 | `VALIDATE` | `compute_badges.sh --check` and `run_full_suite.sh --verify-manifest` when those scripts exist; with `--with-retest` also `run_full_suite.sh --include-heavy` (the §11.4.40 heavy suite), which on success **records** `docs/qa/release-evidence/retest-latest.json` naming the retested commit. A `--production` run then additionally requires **both** evidence halves (see the `--production` row below) | **any validation failure aborts the run before the tag** (1), naming `/tmp/val_*.log`; so does absent or stale FULL-release evidence |
| 5 | `COMMIT + PUSH the prepared release` | commits the prepared work, then pushes through `scripts/sync/push_all_upstreams.sh --apply` (falling back to `git push --all`) | a failing release commit (1); a failing `push_all_upstreams.sh` (1) — a release whose commits are not on every upstream is not released (§11.4.299) |
| 6 | `TAG <tag>` | delegates to `scripts/release/tag_and_release.sh --tag <tag> --yes` when present, else `git tag -a` plus a push of the tag to `origin` | a dirty tree at tag time unless `--allow-dirty` (1); a failing tagger (1) |
| 7 | `PUBLISH platform releases` | one `PASS`/`SKIP`/`UNCONFIRMED`/`FAIL` line per target, in config/remote order, filtered by `--platforms`. Every successful create is **read back** before it may be called `PASS` (see "Publish read-back" below) | nothing — a platform `FAIL` is recorded and the run continues, because the tag is already public |
| 8 | `HANDOVER — open the next development cycle` | ensures the `## Unreleased … development toward <next>` heading exists, commits it, pushes it again | nothing — a failed handover push prints `WARNING` |

`--publish-only` replaces phases 2–6 with a single `SKIPPED` line and skips phase 8 as well.

## Prerequisites

- A git work tree, with `git`, `curl` and `python3` on `PATH` (all three are checked; missing is
  exit `2`).
- `~/api_keys.sh` holding the platform tokens **by variable name**. The file is sourced with
  `set -a` so the values reach the child processes (`gh`, `curl`); values are never printed — a dry
  run shows `***`. When the file is absent the run says so and every platform reports `SKIP`.
- A GitHub target resolves its credential from **`GITHUB_TOKEN_PR_WRITE`**, then **`GITHUB_TOKEN`**,
  then **`GH_TOKEN`** — any of the three satisfies it, tried in that order and in one place
  (`github_token()`), so the preflight annotation, the publisher and its `SKIP` reason cannot drift.
  The credential TYPE is what matters, not which variable carries it: a **classic** personal access
  token with the `repo` scope works, a **fine-grained** token needs `Contents: write`, and a
  **`gh auth login`** OAuth login works for the tag/push legs. An organisation policy that forbids a
  fine-grained token lifetime above 366 days constrains **creating** such a token — it never blocks
  using a classic token that already exists, so the release path never depends on one that policy
  forbids. A `SKIP` reason therefore names all three variables **and** those credential types
  (`GITHUB_CRED_HINT`), which makes the operator's next action one step rather than an investigation.
  A `TARGET` row that names its OWN token variable (e.g. `FIXTURE_TOKEN_A`) is honoured exactly as
  declared: it is never widened to the three GitHub names, and its `SKIP` reason names that variable.
- Either `config/release.conf` with at least one `TARGET` row, or at least one git remote on a
  supported platform. With neither, the run is an environment error (exit `2`).
- A tag to derive the next version from (see below). `--tag` still requires the prefix machinery to
  resolve, but removes the "next version" step.
- Optional: `gh` for the GitHub CLI path (the REST fallback is built in), `glab` is not used —
  GitLab publishing is the REST API.
- Optional, and used only when present and executable: `scripts/release/tag_and_release.sh`,
  `scripts/sync/push_all_upstreams.sh`, `scripts/badges/compute_badges.sh`,
  `scripts/run_full_suite.sh`, `scripts/testing/sync_issues_docs.sh`,
  `scripts/testing/update_readme_doc_links.sh`, `scripts/testing/export_docs_formats.sh`,
  `scripts/testing/update_readme_badges.sh`, and `scripts/release/release_changelog.py` (the
  exhaustive release-log generator). `scripts/doc_revision_bump.sh` only has to exist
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
| --- | --- |
| `--release` | perform a REAL release: ask for interactive confirmation listing every platform and repository, then proceed on `y`. This is what `/release` runs. |
| `--yes`, `-y` | real release without asking (implies `--release`) — for automation and for `/release --yes` |
| `--dry-run` | print every action, change nothing (the default when no consent flag is given) |
| `--tag TAG` | release an explicit tag instead of the derived next version; refused (exit 1) if the tag already exists |
| `--record-retest-evidence <log>` | record a retest that ran OUTSIDE the engine (the conductor running `run_full_suite.sh --include-heavy` directly, as §11.4.89 wants for a multi-hour op). Consumes the finished log and REFUSES anything that is not the runner's full-retest verdict `RESULT: PASS-FULL (` (the one word of class `retest` in `RETEST_RESULTS` of `scripts/full_suite/run_full_suite.py`; `PASS-FULL-WITH-KNOWN`, `FAIL` and every `PARTIAL-*` are refused) from a `mode=full` run whose `identity:` line says `dirty=clean`; the log must hold exactly ONE run (one `full-suite runner` header and one `identity:` line at column 0, so a log appended with `tee -a` or `>>` is refused: give each run its own log file), and the verdict line must end with that run's identity, tied to the CURRENT commit with a clean tree (the log's `head=` value is a 12-character abbreviation: it is accepted only as a lowercase-hex prefix of at least 12 characters of the full HEAD, CON-2022) — a record is only as good as the artefact behind it. A `PASS-FULL-WITH-TOPOLOGY-GAPS` log (runner exit 13) is recordable only when it was produced against the COMMITTED `config/full_suite_topology_skips.tsv` (PR 133 review F1): exactly one `topology map:` line whose sha256 equals the hash of HEAD's file and the RESULT line's, `unmapped=0`, `mapped` equal to the TOPOLOGY-SKIP count, every TOPOLOGY-SKIP path+reason a committed row; the evidence is written with `"rc":13`, `evidence_half_retest` accepts rc 13 only with that verdict and a gap list of the stated count, prints the gap count, and the tagging gate refuses the tag when the first changelog section omits a recorded gap (`render_release_entry.py --check-changelog-gaps`). The inline `--with-retest` path accepts exit 13 under the same checks and removes a stale gap list after a clean exit 0. Record mode runs after tag derivation and target resolution, so it needs a derivable release tag and at least one release target: without them it exits 2 before it reads the log (`no version tag …` or `no tag matches prefix …`; `no release targets …`) |
| `--with-retest` | run the heavy full-suite retest (`run_full_suite.sh --include-heavy`) as the validation gate (§11.4.40); on success it records `docs/qa/release-evidence/retest-latest.json` for the retested commit, which is one of the two prerequisites of `--production` |
| `HELIX_RETEST_ENV_PASSTHROUGH` (environment variable, not a flag) | with `--with-retest`: the path of an OUT-OF-TREE full-suite passthrough file (see `config/full_suite_env_passthrough.tsv`). Unset or empty: the runner is launched with exactly `--include-heavy` and uses its own default file. Set: it is launched with exactly one more pair `--env-passthrough <path>`, the path as ONE argument. The `retest-latest.json` evidence then also carries `passthrough_file` (base name, only `A-Za-z0-9._-`) and `passthrough_sha256`, never the file's contents; both are taken from the file as it is BEFORE the retest starts, so an edit during the run changes nothing in the record. Tests: `tests/release/test_release_all_retest_passthrough.sh` and its mutation script |
| `--production` | label the release a FULL release (`CLASS=release`). **Gated**, not merely a label: refused unless this tree carries a §11.4.40 retest record AND a human §11.4.185 manual-QA record, both naming an ancestor commit since which only generated documents have changed |
| `--qa-after-tag` | with `--production` only (exit 2 otherwise): cut the production tag BEFORE the human §11.4.185 record (operator decision 2026-12-20). A gaps retest (exit 13 record) also needs a changelog first section that lists every recorded gap, exactly as in the default mode. Still requires the §11.4.40 retest record, the §11.4.236 readiness checks (absent = FAIL), no open huge blocker (`docs/qa/release-evidence/huge_blockers.tsv`) and upstream parity read back after the push; the changelog, tag message, release notes and `docs/qa/releases/<tag>.md` state `manual QA: PENDING (post-tag confirmation)`. See `docs/qa/release-evidence/README.md`; also refused: `--qa-after-tag` with `--publish-only`, an unreadable, zero-byte or malformed register, a tag name that cannot be a file name, an earlier annotated PENDING tag whose `manual-qa-<tag>.confirmed` is absent, empty, for another commit, a placeholder or engine-written without approval, a parity verifier that printed no `RESULT:` line, and a tagger that dropped the PENDING message; opens the owed item file `manual-qa-owed-<tag>.md` (placeholder id `CON-PENDING-MANUAL-QA-<tag>`, not in the tracker) |
| `--confirm-manual-qa TAG --reviewer ID --what TEXT [--findings TEXT]` | post-tag mode: after an interactive yes on a terminal, writes `manual-qa-<TAG>.confirmed` and `manual-qa-latest.confirmed` naming the tagged commit; writes files only (no commit, push or tag); refuses no terminal, unknown tag, `UNCONFIRMED`/empty reviewer or what, and a repeat confirmation; exit 0 recorded, 1 answer not yes or record exists, 2 usage (no terminal, unusable tag name such as one containing `/`); the record states `independence: unverified` (a terminal proves a pty, not who answered) and `engine-written: yes`; the release gates do NOT accept such a record until `docs/qa/release-evidence/engine-written-qa-approval.txt` exists (operator approval, §11.4.66: PENDING); placeholders (`TBD`, `<id>`, `-`, ...) are refused for reviewer and what |
| `--prerelease` | label the release a provisional pre-release (the default) |
| `--no-publish` | skip phase 7 (commit, tag and handover only) |
| `--platforms "LIST"` | restrict the target list to a subset: `github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee`, or `all` (default). Targets not selected are not contacted at all. An unknown name is refused (exit 2) with the known set named. Every accepted name is documented in "Supported Git providers — all ten" |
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
| --- | --- |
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

# gitea-family (the Constitution itself has no Codeberg mirror, docs/forges_and_mirrors.md; a consuming
# project adds `TARGET=codeberg|https://codeberg.org|<owner>/<repo>|CODEBERG_GITEA_TOKEN` here)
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
| --- | --- | --- |
| `git@github.com:vasic-digital/HelixConstitution.git` (scp-style) | `github.com` | `vasic-digital/HelixConstitution` |
| `ssh://git@gitlab.com:2222/helixdevelopment1/helixconstitution.git` | `gitlab.com` | `helixdevelopment1/helixconstitution` |
| `https://codeberg.org/HelixDevelopment/constitution` | `codeberg.org` | `HelixDevelopment/constitution` |

Host map:

| Host | Platform | API base | Token variable |
| --- | --- | --- | --- |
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
| --- | --- |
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
  as `publishable targets: N of M (the rest are skipped, not failures)`. For a **GitHub** target the
  annotation names all three variables that can satisfy it
  (`[SKIP — GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN absent]`), the `SKIP` reason adds the two
  credential types documented under Prerequisites, and the preflight prints one more line —
  `NOTE: a GitHub target has no credential — set GITHUB_TOKEN_PR_WRITE (or GITHUB_TOKEN, or GH_TOKEN) …`
  — only when a GitHub target really was skipped. Measured 2026-12-04: the same GitHub target is
  annotated `[will publish]` when only `GH_TOKEN` is set, which is the false-negative this names.
- **`SKIP` never changes the exit code.** A run whose only non-`PASS` lines are `SKIP`s still ends
  `RELEASE COMPLETE` with exit `0`. Measured 2026-12-04 in a scratch repository with two configured
  targets and no tokens: `published: 0   skipped: 2   failures: 0`, `RELEASE COMPLETE`, exit `0`, plus
  the honest line `NOTHING PUBLISHED — 2 configured target(s) were skipped …`. The tag still goes out;
  no platform release does. The exit code reflects only real failures — a platform `FAIL`, a failed
  validation, a failed push, or an abort.
- **A run that publishes nothing says so, twice.** The summary block is always
  `published: N   skipped: N   unconfirmed: N   failures: N` plus
  `evidence:  docs/qa/releases/<tag>.md`; when the published count is zero and the skipped count is not,
  the completion line becomes
  `RELEASE COMPLETE — <tag> (tagged and pushed)` followed by the notice
  `NOTHING PUBLISHED — <k> configured target(s) were skipped (no credential, or the provider` / `needs
  other tooling). The TAG exists on every upstream; no platform release was created.` So
  `RELEASE COMPLETE — <tag> (tagged and pushed)` always means zero publishes, and a bare
  `RELEASE COMPLETE — <tag>` means at least one platform `PASS` — with one honest exception:
  `--no-publish`, or a `--platforms` filter that matches no configured target, has published and
  skipped zero targets and therefore also prints the bare line. A dry run
  with the same shape prints the two preflight notice lines instead: `NOTE: no configured platform has
  a usable credential — this run will TAG and open the next cycle` and `but will NOT publish a platform
  release. Add a token to ~/api_keys.sh to change that.`
- **`UNCONFIRMED` is counted and named, never folded into `published`.** When any target ends
  unconfirmed, the summary adds `NOT PROVEN PUBLISHED on N platform(s): <targets>` and one line saying
  the create was accepted but the release could not be read back. `published:` counts only verified
  releases; `unconfirmed:` is its own column, and the evidence report records the verdict per target.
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

"Release object" below is the point of the table. **Seven** of the ten platforms have a first-class
release object the engine can create (`github`, `gitlab`, `codeberg`, `m3w`, `gitverse`, `gitflic`,
`gitee`). **Three have none** — Bitbucket Cloud, Azure Repos and AWS CodeCommit — and there `publish`
means "verify the tag landed and report that", never "create a release". Those three publishers say so
in their own result line (`tag present (<provider> has no release objects; tag verified)`), so a
`PASS` there can never be misread as a created release.

| `--platforms` name | Git host(s) auto-detected | API base | Auth scheme | Token variable | Release object? | What "publish" means |
| --- | --- | --- | --- | --- | --- | --- |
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
`config/release.conf` configures none of them (it carries `github` ×2, `gitlab` ×2, `m3w`, `gitflic`,
`gitverse`; the Constitution itself has no Codeberg mirror since 2026-12-09), and `tests/release/test_release_all.sh` pins the GitFlic and GitVerse contracts
but has no per-provider case for these four. What IS verified live (2026-12-04) is their derivation
from remotes and their preflight `SKIP` annotation — see the host-map evidence above and
`tests/release/test_partial_providers.sh`.

## Tag derivation and the decimal-carry rule

The search is scoped by the prefix **on purpose**. Sorting every tag in a repository puts an
unrelated `v1.0.0` above `helixconstitution-v73.5`; stripping a prefix that does not match leaves the
version intact and bumps it into nonsense. An earlier revision did exactly that and produced
`helixconstitution-v0.0.1`.

1. **`TAG_PREFIX`** comes from `config/release.conf`. If there is none, the newest version-looking
   tag **by commit date** is taken and its prefix (everything up to and including the final `v` before the
   digits) is used. A tag is version-looking when its name ENDS in a `v`, digits and an optional
   `-dev-`/`-pre-` part (`grep -E 'v[0-9]+(\.[0-9]+)*(-(dev|pre)-[0-9]+(\.[0-9]+)*)?$'`): undotted ids such as
   `v73` and `v74-pre-1` count, and a name that merely contains `v1.2` (`backup-v1.2-snapshot`) does not. This
   pattern is wider than the version grammar: names that are not grammar ids, such as `v074`, `v73.10` and
   `v74-pre-01`, match it too. It only selects the tags the prefix is read from; the grammar filtering is done
   in step 2 by `version_grammar.py newest`, which ignores such tags (review r5 finding F9). The earlier
   pattern `v[0-9]+\.[0-9]+` was unanchored and dotted-only (round 3 of CON-PENDING-V74-PRE-N, tests B17 and B17b).
   With no such tag the run is an environment error (exit 2): the script will not invent a starting
   version.
2. **`CUR_TAG`** is the newest tag matching `<prefix>[0-9]*` in the order of the version tool
   `scripts/release/version_grammar.py` (never `git tag --sort=-v:refname`, which orders `v74-pre-1`
   after `v74`). No match is exit 2.
3. **The remainder must be a version id** of the grammar `REL`, `REL-dev-GROUP` (§11.4.230(F.1)) or
   `REL-pre-N` (the id form is an operator decision of 2026-12-09; N restarting at 1 per release is a PENDING operator decision, CON-PENDING-PRE-N-RESTART, and the next id after `REL-pre-N` being `REL` is INTERPRETATION awaiting confirmation, CON-PENDING-PRE-N-TO-FINAL), in the §11.4.235(E.5) carry form (the leftmost
   position is `0` or has no leading zero; every other position of `REL` and of `GROUP` is one digit `0..9`, so
   `v73.10` and `v74-dev-0.0.10` are refused, the same verdict as `CM-RELEASE-TAG-CARRY`), and
   `N` is `1, 2, 3 ...`. A prefixed tag outside the grammar (`v74-rc1`, `v74.01`) is ignored for the
   derivation and printed as `ignored (not the version grammar): <tag>` on stderr, `--quiet` included.
   Two spellings of one id (`v74`, `v74.0`; `v74-pre-1`, `v74.0-pre-1`), or one release carrying both
   `-dev-` and `-pre-` ids (under any spelling of the release), is exit 2 — the engine does not guess an order.
   Order: `REL-pre-1 < REL-pre-2 < ... < REL`, `REL-dev-G1 < REL-dev-G2 < ... < REL`, releases
   numerically.
   Behaviour change: an explicit `--tag` that BEGINS with the prefix and is not a grammar id
   (`helixconstitution-v74-rc1`, `helixconstitution-vnext`, `helixconstitution-v-pre-1`) is now refused
   (exit 2): the engine reads back only `<prefix>[0-9]*` tags, so it would never see such a tag again. A tag that
   does not begin with the prefix is foreign and is passed through as before. The earlier engine accepted any
   explicit tag.
   Without a config, the prefix is taken from the newest version-looking tag; when those tags carry MORE THAN
   ONE prefix (`helixconstitution-v`, `helixcode-v`) the run is refused (exit 2) and asks for `TAG_PREFIX`,
   instead of guessing the line by date (review finding F1, round 3). The release-notes fallback (used only when
   the notes generator and the changelog give nothing) lists `git log <prev>..<end>`, where `<prev>` is the
   grammar PREDECESSOR of `$TAG` (`version_grammar.py prev`: the newest grammar tag ordering before `$TAG`, `$TAG`
   excluded) and `<end>` is `$TAG` when that tag already exists, else `HEAD`. Publishing `v74` while `v75` exists
   therefore lists v74's own changes, never v75's (review r3 finding F5; the round-3 fallback took the newest
   OTHER tag). With no predecessor it is the last 20 commits ending at `<end>`.
   Known limit (CON-2022): the ambiguity refusals cover the whole tag history.
4. **`NEXT_VER`**: from `REL` the decimal carry bump (every position except the leftmost is a single
   digit `0..9`; adding 1 to the last position carries left through any `9`); from `REL-dev-G` the
   carry of the owned group; from `REL-pre-N` the release `REL` itself.
5. **`TAG`** is `--tag` when given, else `NEXT_TAG = <prefix><NEXT_VER>`. An existing tag is refused
   with exit 1 — `tag <tag> already exists — refusing to reuse a version` (§11.4.151). An explicit tag
   inside the prefix must order after the newest tag, and a `REL-pre-K` must use the next number for
   `REL` (1, or the highest existing plus 1) on a release not yet tagged; otherwise exit 2.
6. **`--publish-only`** skips 4–5: `TAG` defaults to `CUR_TAG` and must exist locally.

Worked carry examples (§11.4.151):

| current | next |
| --- | --- |
| `v73.5` | `v73.6` |
| `v73.9` | `v74.0` |
| `v9.9.9` | `v10.0.0` |
| `v0.9.9` | `v1.0.0` |
| `v74-pre-1` | `v74` (INTERPRETATION awaiting operator confirmation, CON-PENDING-PRE-N-TO-FINAL) |
| `v73.9-dev-0.0.9` | `v73.9-dev-0.1.0` |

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
| --- | --- |
| `y`, `Y`, `yes`, `YES` | proceeds (`DO_IT=1`) |
| anything else (`n`, a stray word) | `aborted by the operator — nothing was changed`, **exit 1** |
| an empty answer (EOF or bare Enter) | `no answer on the confirmation prompt — nothing was changed; re-run with --yes to release`, **exit 2** |
| no terminal available at all | `no terminal to confirm on — re-run with --yes (or -y) to release without a prompt`, **exit 2** |

`--yes` / `-y` grants consent up front and never prompts. **A dry run never prompts** — the prompt is
only reachable when a real run was requested, so `--release` with no `--yes` prompts and a bare
invocation does not.

## Exhaustive release logs (mechanical, not typed)

Two behaviours make the release log exhaustive. Both are in the engine, both are gated on the generator
file existing, and both were added because a hand-written log had already shipped short.

1. **The release body is GENERATED from the git commit range.** In phase 7 `make_notes` first calls
   `python3 scripts/release/release_changelog.py "$PROJECT_ROOT" "$TAG" --print` and uses its output as
   the body, printing `release notes generated from git history (<n> bytes)`. Only when the generator
   is absent, or returns nothing, does it fall back to scraping the changelog section, and only when
   that also yields nothing to a raw `### Changes` list from `git log`. The generator emits the tag,
   commit, date and previous release; totals for commits / files / insertions / deletions; commits
   grouped by conventional-commit type; an appendix listing every commit in the range; and a
   Verification section naming the commands that re-derive the document. Measured 2026-12-04:
   `python3 scripts/release/release_changelog.py . helixconstitution-v73.7 --print` produced 2795 bytes
   for a 9-commit range, and a live publish run in a scratch repository reported
   `release notes generated from git history (1459 bytes)` with the generated document captured from
   the request body.
2. **`docs/changelogs/<tag>.md` is written during PREPARE (phase 3), not left to a human.** The same
   generator is invoked with `--out-dir "$PROJECT_ROOT/docs/changelogs"` and the run reports
   `release log written: docs/changelogs/<tag>.md`; a failure there is
   `release log: WARNING (generator failed; the release continues)` — a warning, never a silent skip
   and never a fabricated document.

Why this is mechanical now: the generator's own header records that the `v73.7` release shipped a
**49-byte "log"** — a heading and nothing else — while `docs/changelogs/` was empty. That absence is
visible in this repository's history: `docs/changelogs/helixconstitution-v73.6.md` and
`docs/changelogs/helixconstitution-v73.7.md` were both first added in the commit that introduced the
generator (`git log --diff-filter=A` names one commit for both), so before it there was no per-release
log document for those tags at all. A log written from memory is a §11.4.6 bluff risk; one derived from
`git log` is verifiable and re-derivable by anyone.

Guards that did not change: an empty or placeholder body still aborts with exit `1`, and a body longer
than 100000 characters is truncated with `_Release notes truncated at 100000 characters. The full entry
is in `<CHANGELOG>`._` rather than failing the publish (GitHub refuses over 125000). GitFlic caps the
body at 8000 characters and Gitee at 60000, each appending its own truncation note.

## Publish read-back — the create is a CLAIM, not proof

A `200`/`201` from a create call means the provider **accepted the write**. It does not mean a
user-visible release now exists. Three real releases answer a success status and are not releases at
all:

- a **DRAFT** — created, invisible to every reader, indistinguishable from "released" in the status
  code (and on GitHub invisible even to the by-tag read API);
- a release created at a **different tag** than the one just pushed;
- a release whose **body the provider dropped or replaced**.

The same is true of the `gh` CLI: `gh release create` exits `0` for a draft and for `--repo` pointing
at a repository whose release carries nothing useful. Reporting `PASS` on the exit status alone is the
success-without-confirmation bluff (§11.4, §11.4.1, §11.4.201(2): a false-negative PASS is a bluff),
so **every create is read back and compared with what was claimed** before the run calls it published:

| Checked | Fails when |
| --- | --- |
| existence at the tag | the release is not readable at `releases/tags/<tag>` even though the create returned a success status — the create produced nothing |
| exact tag match | the provider reports any other tag — a different tag is a different release |
| not a draft | `draft: true` — a draft is not released, whatever the status code said |
| body present | the stored body is empty or whitespace only — what was published is not what was written |
| body length | the stored body is under half, or over twice-plus-4 KiB, of what was sent — the provider ate or replaced it |
| pre-release flag | the provider reports `prerelease`/`preRelease` contradicting the release class (where the provider carries the flag) |

The verdicts are therefore:

- **`PASS`** — created **and** read back with every applicable check passing. The detail names what was
  actually verified, e.g. `read back: tag, not-a-draft, body 1092/1092 bytes, pre-release flag`.
- **`FAIL`** — the provider refused, **or the read-back contradicted the claim**.
- **`UNCONFIRMED`** — the create was accepted but the read-back **could not be performed**: no read
  endpoint, an unreadable response, a provider that reports no such field, or an ambiguous answer. The
  release is **not proven**; it is never reported as `PASS`, and it never counts as a failure either.
- **`SKIP`** — unchanged: nothing was attempted, or nothing needed doing (token absent, already exists).

### Which providers can be read back

| Provider | Read-back | Verdict it can reach |
| --- | --- | --- |
| `github` (`gh` **and** REST) | `GET /repos/<slot>/releases/tags/<tag>`; a `404` is followed by the release list (`?per_page=100`) because a GitHub **draft is invisible to the by-tag read** (a fact measured in `scripts/forge/providers/github.sh`) | `PASS` / `FAIL` / `UNCONFIRMED` |
| `gitlab` | `GET /api/v4/projects/<enc>/releases/<tag>` (no pre-release flag exists, so that part of the claim is not made) | `PASS` / `FAIL` / `UNCONFIRMED` |
| `codeberg`, `m3w` (Gitea/Forgejo) | `GET /api/v1/repos/<slot>/releases/tags/<tag>`; a `404` is disambiguated against the repository's `has_releases`, because a repository with the Releases unit off answers `404` for every `/releases` URL (Codeberg ships it off) | `PASS` / `FAIL` / `UNCONFIRMED` |
| `gitverse` | `GET /repos/<slot>/releases/tags/<tag>`, then the release list. Measured: both answer `404` even for a repository that exists, and that state cannot be told apart from "no release yet" | `PASS` / `FAIL` / **mostly `UNCONFIRMED`** |
| `gitflic` | no get-by-tag exists: the release list is paged (`?page=N&size=50`, capped at 20 pages) and matched on `tagName`; the list row carries **no description**, so the body is only verified if `GET /project/<slot>/release/<id>` answers — an endpoint this project has **not** measured | `PASS` / `FAIL` / `UNCONFIRMED` (the body check usually lands here) |
| `gitee` | Gitea-shaped reads are attempted (`releases/tags/<tag>`, then the list) but **Gitee's release read endpoints are unmeasured in this project** | `PASS` / `FAIL` / **`UNCONFIRMED`** whenever neither read answers `200` |
| `bitbucket`, `azuredevops`, `codecommit` | **nothing to read back**: these providers have no release object at all. The publisher verifies the **TAG** (and says so in the detail), which is the whole deliverable there | `PASS` (tag verified) / `FAIL` |

### Honest boundary

- **`UNCONFIRMED` is not a soft `PASS`.** It is the honest statement "the provider accepted the write
  and we could not verify it". It is counted separately, named in the summary line
  `NOT PROVEN PUBLISHED on N platform(s): …`, and the evidence report records it as its own result.
- **An `UNCONFIRMED` platform does not fail the run** (exit stays `0`): the tag is published and nothing
  was refused. A `FAIL` still exits `1`. If your policy is "no unverified publish", gate on the
  summary line rather than on the exit code — the engine will not pretend to have verified something it
  could not.
- **Read-back proves the object, not the software.** It cannot tell whether the release body is *true*,
  whether the tag's commit is the one you meant to ship (that is `scripts/release/tag_and_release.sh`
  and §11.4.200's verify-after-write), or whether the release is any good. Those stay separate gates.
- **Gitee and GitFlic's by-id read are unproven against the live services.** Where they answer, they are
  believed for the fields they carry; where they do not, the verdict is `UNCONFIRMED`, never a guess.
- **A page cap is not absence.** GitFlic's release list is paged at most 20 deep (the service allows 500
  requests/hour, so the bound is deliberate); reaching the cap without a match is `UNCONFIRMED`, never a
  claimed absence — a false FAIL is as much a bluff as a false PASS (§11.4.201(1)).
- **Retries are bounded.** A read-back that gets *no HTTP answer at all* is retried (default 2 attempts,
  1 s apart) because a provider may need a moment before a fresh object is readable; an answered
  status is never retried, so a genuine `404` is reported at once. Tune with `RELEASE_READBACK_TRIES`
  and `RELEASE_READBACK_DELAY` (both are validated: a non-numeric value falls back to the default).
- **A redirect is followed, and a redirect that cannot be followed is NAMED.** A repository that is
  renamed upstream answers `301` to its old name (`vasic-digital/HelixConstitution` →
  `vasic-digital/helix_constitution`, measured 2026-12-07). Every read-back therefore sends `-L` and
  follows up to `RELEASE_READBACK_MAX_REDIRS` (default 5) hops, so what gets judged is the RELEASE
  OBJECT and not the redirect notice. If a `3xx` still comes back — the hop budget exhausted, or a
  `3xx` with no `Location` — the result is a `FAIL` whose detail names the redirect target and states
  in as many words that it is **not** a verdict on the release: the configured slot is stale, the
  release is not missing. Before 2026-12-07 the `301` fell into the per-provider catch-all and the
  target reported `UNCONFIRMED` for ever while the run still exited `0` — a §11.4.201(2) false
  negative in which the instrument, not the provider, was blind.
- **A dry run reads nothing back.** Every read-back sits inside the same `DO_IT` gate as the write.

## Platform contracts

Each publisher reports one line, `  <target>: PASS|SKIP|FAIL <detail>`, and every result is repeated
in the evidence report. No publisher fakes a result: a `FAIL` always carries the captured response
(truncated to 160 bytes), never a synthesized cause.

| Platform | Endpoint and auth | Payload | Result mapping |
| --- | --- | --- | --- |
| `github` | `GH_TOKEN=<tok> gh release create <tag> --repo <slot> --title <tag> --notes-file <notes> [--prerelease]`; fallback `POST https://api.github.com/repos/<slot>/releases` with `Authorization: Bearer`, `Accept: application/vnd.github+json` | `{tag_name, name, body, prerelease, draft:false}` | `200`/`201` → **read back** (by-tag, then the release list for a draft), then `PASS`/`FAIL`/`UNCONFIRMED`; `gh` exit `0` is treated exactly the same way — the `(gh)` verdict comes from the read-back, not from the exit status; `422`/`409` whose body contains `already_exists` → SKIP (idempotent re-run), otherwise FAIL; `401`/`403` and everything else FAIL |
| `gitlab` | `POST https://gitlab.com/api/v4/projects/<slot with / → %2F>/releases` with `PRIVATE-TOKEN` | `{name, tag_name, description}` | `200`/`201` → **read back** (`GET …/releases/<tag>`; GitLab has no pre-release flag, so that check is `n/a`), then `PASS`/`FAIL`/`UNCONFIRMED`; `409` SKIP; `400` whose body says `already exists` → SKIP, otherwise FAIL; everything else FAIL |
| `codeberg`, `m3w` (Gitea family) | `POST <base>/api/v1/repos/<slot>/releases` with `Authorization: token` | `{tag_name, name, body, prerelease}` | `200`/`201` → **read back** (`releases/tags/<tag>`, disambiguated against the repo's `has_releases` on a `404`), then `PASS`/`FAIL`/`UNCONFIRMED`; `409` SKIP; `403` FAIL; everything else FAIL |
| `gitflic` | `POST https://api.gitflic.ru/project/<slot>/release` with `Authorization: token` (a `Bearer` header is rejected `403`; there is no `/api/v1` prefix) | `{title, tagName, description, preRelease}` | `200`/`201` → **read back** (paged release list matched on `tagName`, then `GET …/release/<id>` for the description), then `PASS`/`FAIL`/`UNCONFIRMED`; `422`/`409`/`500` whose body mentions already/exist/duplicate → SKIP; `403` FAIL with the auth-scheme note; everything else FAIL |
| `gitverse` | `POST https://api.gitverse.ru/repos/<slot>/releases` with `Authorization: Bearer` and the REQUIRED `Accept: application/vnd.gitverse.object+json;version=1` (GitHub-compatible shape, no `/api/v1` prefix). Before posting, `GET .../releases/tags/<tag>` is probed with the same `Accept`; `200` there means the release already exists and the row is `SKIP` without a POST | `{tag_name, name, body, prerelease}` | `200`/`201` → **read back** (by-tag, then the list), then `PASS`/`FAIL`/`UNCONFIRMED`; probe `200` or `409` SKIP; `422` whose body says the request body must not be empty is GitVerse's duplicate-tag signature and is re-probed before the verdict (re-probe `200` SKIP, otherwise FAIL naming it a real payload rejection); `415` FAIL because the required media type was not accepted; `401`/`403` FAIL; everything else FAIL |
| `bitbucket` | **no release object.** `GET https://api.bitbucket.org/2.0/repositories/<slot>/refs/tags/<tag>` with `Authorization: Bearer`, then `POST .../downloads` with `-F "files=@<notes>;filename=<tag>.md"` (notes attachment is best effort and reported separately) | none — nothing is created | tag probe `200` → PASS `tag present (Bitbucket has no release objects; tag verified)`; `404` → FAIL `the tag is not on Bitbucket — the git push did not land`; `401`/`403` FAIL naming the access-token scope (`repository:write`); notes upload `200`/`201` prints `<target> notes uploaded as a download`, any other code prints `notes NOT uploaded (HTTP <n>) — the tag is still published` and does NOT change the verdict |
| `azuredevops` | **no release object** (Azure Releases live in Pipelines). `GET https://dev.azure.com/<org>/<project>/_apis/git/repositories/<repo>/refs?filter=tags/<tag>&api-version=7.0` with HTTP Basic `-u ":<PAT>"` | none — nothing is created | `200` whose body contains `refs/tags/<tag>` → PASS `tag present (Azure Repos has no release objects; tag verified)`; `200` without the ref → FAIL `the tag is not in Azure Repos (API reachable, ref absent)`; `401`/`403` FAIL naming the PAT scope (`Code (Read & Write)`); a slot that is not `org/project/repo` → SKIP naming the required shape; everything else FAIL |
| `codecommit` | **no release object**; not an HTTP-token service. `aws codecommit get-repository --repository-name <repo>` then `aws codecommit list-tags-for-resource --resource-arn <arn>` (SigV4 through the CLI's own credential chain) | none — nothing is created | `aws` absent → SKIP `the aws CLI is not installed — CodeCommit needs SigV4 (aws codecommit list-tags-for-resource)`; unresolvable repository → FAIL carrying the CLI's error; tag listed → PASS `tag present (CodeCommit has no release objects; tag verified)`; tag absent → FAIL `the tag is not on CodeCommit …` |
| `gitee` | `POST <base>/repos/<slot>/releases?access_token=<token>` — the credential is a QUERY parameter, not a header (base default `https://gitee.com/api/v5`) | `{tag_name, name, body, prerelease}`, body capped at 60000 characters with a truncation note | `200`/`201` → **read back** (`releases/tags/<tag>`, then the list; both are UNMEASURED here, so most read-backs end `UNCONFIRMED`), then `PASS`/`FAIL`/`UNCONFIRMED`; `400`/`409`/`422` whose body matches the duplicate test → SKIP; `401`/`403` FAIL naming the `projects` scope; everything else FAIL. Measured caveat 2026-12-04: the duplicate test does not match as written, so a duplicate response is reported FAIL — see the Gitee bullet under Edge cases |

What the four verdicts mean:

- **PASS** — the platform answered with a success status for this exact tag **and the release was read
  back and matched the claim** (present at the tag, tag exact, not a draft, body present and the length
  sent, pre-release flag as the class says where the provider has the flag). On `bitbucket`,
  `azuredevops` and `codecommit` it means the tag was verified there because the provider has no
  release object to create — those three `PASS` details say exactly that, and nothing is read back
  because there is nothing to read.
- **SKIP** — nothing was attempted or nothing needed doing, and the reason is printed: `<VAR> absent`
  (the token is not in the environment), or `already exists` (an idempotent re-run; this is a
  success-shaped outcome and never counts as a failure).
- **UNCONFIRMED** — the create was accepted but the provider could not be read back, so publication
  there is **not proven**. Named in the summary as `NOT PROVEN PUBLISHED on N platform(s): …` and
  counted separately. Never a `PASS`, and never a failure (see "Publish read-back").
- **FAIL** — the platform refused, **or the read-back contradicted the claim** (a draft, a wrong tag, an
  empty or truncated body, a pre-release flag that does not match the class). The captured body travels
  with the line. A release with any FAIL exits `1` and is described as **PARTIAL**, never as complete.

Absent tokens are `SKIP`, not `FAIL`: a missing credential is a configuration fact, not a failed
attempt. `--no-publish` prints `publishing disabled (--no-publish)` and publishes nothing.

## Error handling and fallbacks

- **GitHub**: the `gh` CLI is tried first; any non-zero exit falls through to the REST call and the
  run notes `(gh failed; used the REST fallback)`. The REST path is the real API — same act, same
  result — not a simulation (§11.4.27).
- **GitLab**: REST only. `glab` is referenced in a preflight note and in a section comment but is
  never executed.
- **Gitea family**: one publisher for both `codeberg` and `m3w`.
- **Notes**: the release body is **generated from the git commit range** by
  `scripts/release/release_changelog.py` (see "Exhaustive release logs" below); the tag's section of
  the changelog is the fallback, located as the first `## ` line that contains the tag or starts with
  `## Unreleased`, up to the next `## `. With neither a generator nor a changelog section the body is
  derived from `git log` from the grammar predecessor of the tag to the tag itself when it exists (else `HEAD`), or
  the last 20 commits. An empty or placeholder body
  is refused — `release notes are empty or a placeholder — refusing to publish a blank release body
  for <tag>` (exit 1). Payloads are written to a per-run temp directory and sent with
  `curl --data-binary @file`, so quoting cannot be mangled.
- **Pushing**: `scripts/sync/push_all_upstreams.sh --apply` is the sanctioned path and its failure
  aborts the run (§11.4.299: a release whose commits are not on every upstream is not released).
  Without that script the fallback is `git push --all`, and a failure there is a `WARNING` rather
  than an abort — verify upstreams manually in that case.
- **Delegated steps are advisory except validation**: preparation warnings never stop a release;
  validation failures always do.
- **No force-push anywhere**, and no history rewrite (§11.4.113).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | release complete, or a clean dry run. An `UNCONFIRMED` platform does **not** change this: the tag is published and nothing was refused — but the summary names it as `NOT PROVEN PUBLISHED`, so gate on that line if your policy is stricter than the exit code |
| `1` | aborted (operator said no, an existing tag, a dirty tree at tag time), validation failed, a push failed, or the release is PARTIAL because at least one platform failed — including a platform whose read-back contradicted the claim |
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
| --- | --- | --- |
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
- **Idempotent re-publish.** GitHub `422`/`409` (`already_exists`), GitLab `409`/`400`, Gitea `409`,
  GitFlic `422`/`409`/`500` and GitVerse's probe/`409` are reported as `SKIP`, never `FAIL`. Gitee is
  the exception — see the Gitee bullet below.
- **A `2xx` (or a `gh` exit `0`) is not a published release.** Every create is read back and compared
  with the claim; a draft, a wrong tag, an empty body or a body far shorter than what was sent is a
  `FAIL`, and a read-back that cannot be performed is `UNCONFIRMED` (never `PASS`). See "Publish
  read-back" above for the checks and for which providers cannot be read back at all.
- **Bitbucket Cloud, Azure Repos and AWS CodeCommit have NO release object.** Publish there means
  "verify the tag landed and say so", and the result line says exactly that:
  `tag present (Bitbucket has no release objects; tag verified)`,
  `tag present (Azure Repos has no release objects; tag verified)`,
  `tag present (CodeCommit has no release objects; tag verified)`. Reporting `PASS` there is NOT a
  claim that a release was created — and there is nothing to read back, so no read-back is attempted; the
  notes live in the repo changelog and, on Bitbucket only, also as an uploaded download (best effort,
  reported separately, and never able to turn the verdict into a `FAIL`). A `404` from Bitbucket's tag
  probe is the useful failure it looks like — `the tag is not on Bitbucket — the git push did not land`.
- **CodeCommit needs the `aws` CLI, not a token.** It authenticates with SigV4 through the `aws`
  command; the engine skips with `the aws CLI is not installed — CodeCommit needs SigV4 (aws codecommit
  list-tags-for-resource)` when the tool is absent, and a preflight target still prints
  `[SKIP — AWS_PROFILE absent]` because the token test is the one that gets overridden. Nothing is
  faked to make it look attempted.
- **Azure DevOps slots are `org/project/repo`.** A remote that normalises to two path segments is
  reported `slot must be org/project/repo (git@ssh.dev.azure.com:v3/<org>/<project>/<repo>)` as a
  `SKIP`, not a `FAIL`, because the configuration is incomplete rather than the provider refusing.
  The PAT is sent as HTTP Basic with an empty user (`curl -u ":<PAT>"`) and needs
  `Code (Read & Write)`.
- **Gitee authenticates with an `access_token` QUERY parameter.** The request is
  `POST <base>/repos/<slot>/releases?access_token=<token>` — no `Authorization` header — because the
  service takes the credential in the query string. Its body is capped at 60000 characters with a
  truncation note. Measured caveat 2026-12-04: the duplicate test in that publisher is written
  `grep -qi 'already\\|exist'` (a double backslash) where the GitFlic publisher uses
  `'already\|exist'`; with a control needle, a plain `'exist'` pattern matches `already exists` but
  neither of those two forms matches it, so a duplicate-tag response on Gitee is reported `FAIL`
  instead of `SKIP`. This page states what the code does; a re-run against Gitee therefore needs
  `--platforms` filtering rather than relying on `already exists` being tolerated.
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
problem, not a firewall. Re-measured 2026-12-06, the header must be the FULL versioned type: `Accept:
application/json` and `Accept: application/vnd.gitverse.object+json` (no `;version=1`) BOTH answer `415`, so a
near-miss on the media type is indistinguishable from sending no `Accept` at all — which is exactly how a
header defect reads as a gateway block. The write side was re-verified the same day without creating anything:
`POST .../releases` carrying the versioned type with an empty JSON body answers `422 "TagName: Required;
Title: Required"`, never `415`.
With the header in place a real release for tag `helixconstitution-v73.7`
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
- **`--production` IS a gate — this changed.** It used to be a label only, and the consequence is in this
  repository's history: v73.5, v73.6, v73.7 and v73.8 shipped labelled FULL while the §11.4.40 retest they
  imply (CON-381) was still `Queued`. Four unbacked labels. The engine now refuses `--production` without both
  halves recorded in `docs/qa/release-evidence/`:
  - `retest-latest.json` — written **by the engine** after `--include-heavy` passes;
  - `manual-qa-latest.confirmed` — written **by a human**, never by the engine, because §11.4.185 is a human
    judgement and a script that writes it would be certifying itself.
  Both name a commit that must be an ancestor of HEAD, and the diff since then must touch only generated
  documents (`docs/`, `CHANGELOG.md` and its twins `CHANGELOG.html`/`.pdf`/`.docx`, `README.*`, `VERSION`, `Stats.*`, `LICENSE`). A change to code makes the
  evidence **stale**, and the refusal names the offending file. The diff is taken with `--no-renames`
  and NUL-separated paths, so a pure rename lists BOTH paths: code moved from `scripts/` into `docs/` (or renamed
  to `README.html`) still voids the evidence and the refusal names the source path. Inside a generated path, a NEW
  symlink or gitlink (new mode `120000` / `160000`, also an edited or retargeted one) and a mode change of an
  EXISTING file to anything but `100644` (made executable, turned into a symlink) count as a code change. A newly
  ADDED file (mode `100644` or `100755`), an executable docs file moved within `docs/`, a deletion and an edit of
  an already-executable file do not. A failing `git diff` is treated as stale (refused). The keys are commit ids, not tree ids, because
  phase 2 commits pending work *before* phase 4 validates — a pre-run tree id cannot survive a run.
  When you cannot prove it, use `--prerelease`: a PROVISIONAL tag is honest, and it is what those four
  releases should have used.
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

2026-12-04 — `bash tests/release/test_release_all.sh` → `total: PASS=126 FAIL=0` (it was `97` before the
publish read-back landed; the 29 new assertions are the read-back cases). Covering: the eight-phase
contract, project identity from `git rev-parse --show-toplevel`, a self-contained root reporting that it
is its own Constitution, a linked consumer not being mistaken for the Constitution (and using its own
config and its own versioning), tag derivation scoped by prefix with the remainder validated, the four
decimal-carry shapes, existing-tag and missing-tag refusals, remote-URL parsing for the scp / ssh /
https forms, alias collapse, the `--platforms` filter with unknown-name refusal, `--publish-only`
(existing-tag default, phases 2–6 and 8 skipped, non-existent tag refused), the GitHub / GitLab / Gitea
/ GitFlic / GitVerse contracts, the three confirmation outcomes (`n` changes nothing and exits non-zero,
an empty answer, no terminal refusing while naming `--yes`), a dry run not prompting, the interactive
prompt when a terminal exists, and paired mutations.

The read-back cases drive the real engine against a stub forge (a `curl` and a `gh` on `PATH`, no
network), and assert: a matching read-back is the only path to `PASS`; a **draft** is refused **both**
when the by-tag read reports it and when it is hidden from that read and only visible on the release
list; a wrong tag, an empty body and a truncated body are each refused; an unperformable read-back is
`UNCONFIRMED` and the summary counts and NAMES it; an absent release after an accepted create is a
`FAIL`; `gh` exiting `0` on a draft is a `FAIL` (the exact defect a release preflight found); GitLab,
Gitea (`has_releases=false`), GitVerse (ambiguous 404s), GitFlic's 20-page cap and Gitee (unmeasured endpoints) each reach the
honest verdict for their shape; a dry run performs no read-back at all; and a **paired mutation** that
removes the read-back makes the draft case report `PASS` again, which the suite rejects.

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

Re-verified 2026-12-04 for THIS revision, against engine HEAD `1f59f176`:

- `bash tests/release/test_partial_providers.sh` → `TOTAL: 59 passed, 0 failed`. This suite forces
  `HOME` to an empty fixture directory AND unsets every provider token (both, because the engine reads
  the process environment, not only `~/api_keys.sh`), and its case `P0` asserts that isolation before
  any other case runs, so the suite cannot reach the network.
- `bash tests/release/test_release_changelog.sh` → `total: PASS=55 FAIL=0`, including its mutations
  (e.g. a truncated range is CAUGHT: 15 assertions fail, suite exit 1).
- Derivation of the four new providers from remotes, re-run at this HEAD in a scratch repository whose
  only remotes were `bitbucket.org`, `gitee.com`, the two Azure shapes and a CodeCommit URL, with every
  token unset: five `target:` lines with the slots shown in the host map above
  (`bitbucket myws/myrepo`, `gitee myorg/myrepo4`, `azuredevops myorg2/myproj2/myrepo2`,
  `azuredevops myorg/myproj/myrepo`, `codecommit myrepo3`),
  `publishable targets: 0 of 5 (the rest are skipped, not failures)`, exit `0`, nothing written.
- Notes generation, observed end to end in a scratch repository with a stub `curl` capturing the
  request body: the run reported `release notes generated from git history (1459 bytes)` and the
  captured payload carried the full generated document (headings, totals, per-type groups, full commit
  list) — so the published body is the generated one, not the changelog scrape and not the `git log`
  fallback.
- `gitee` duplicate detection: with a control needle, `printf 'already exists' | grep -qi 'exist'`
  matches while the engine's own pattern (`grep -qi 'already\\|exist'`, a double backslash) matches
  neither that string nor a literal `already\|exist`. That is why the Gitee row above says a duplicate
  arrives as `FAIL`, not the `SKIP` the GitFlic publisher produces with `'already\|exist'`. The engine
  is owned by another workstream; this page records the measured behaviour rather than an aspiration.

What is NOT verified: none of `bitbucket`, `azuredevops`, `codecommit` or `gitee` has been exercised
against its live API from this repository — no such target is configured here and no credential for
them is present. Their publishers are `implemented to the provider's documented contract; not
exercised live here`, and their `PASS` paths remain `UNCONFIRMED:` until a live run exists.
