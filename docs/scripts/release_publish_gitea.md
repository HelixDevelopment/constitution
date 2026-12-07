# release_publish_gitea.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Flags](#flags)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Publishes (creates **or updates**) a **Gitea/Forgejo release** for an existing git tag, through the Gitea REST API.

Why it exists: GitHub and GitLab releases are cut with `gh` / `glab`, but the `m3w.org` upstream runs **Gitea**, which
has no such CLI on our hosts — so the API is used directly.

Run it when: a tag already exists and you want a platform release for it on a Gitea/Forgejo host. Usually
`scripts/release.sh` calls it for you as the `m3w` platform; run it by hand for a one-off or a re-publish.

Safe to re-run: for an existing release the script **updates** it (last write wins for title, notes, and the
draft/prerelease flags).

## Prerequisites

- `jq` and `curl` on `PATH` — absent → exit `3`.
- The tag must exist **locally**: `git rev-parse -q --verify refs/tags/<tag>` — else exit `3`.
- **`--token-var NAME` is REQUIRED.** There is no default variable any more (B-M2, 2026-11-16), so a token is never
  sent to a host it does not belong to. The variable must hold the token for the `--base-url` host.
- **The `(base URL, variable NAME)` pair must be bound in `config/forge/hosts.tsv`**: a row with provider `gitea` whose
  `api_base` is `<BASE_URL>/api/v1` and whose `token_vars` column lists `NAME`. Examples: `https://git.m3w.org` with
  `M3W_GITEA_TOKEN`; `https://codeberg.org` with `CODEBERG_GITEA_TOKEN` or `CODEBERG_TOKEN`. A **loopback test URL**
  takes `GITEA_LOOPBACK_TEST_TOKEN` only. An unbound pair, an unknown host, or an unreadable table is refused with
  exit `2` **before any network call**.
- The token is read from the **environment only** — never argv, never printed, never written to a file, never
  inherited by a child. It is validated against the charset `[A-Za-z0-9._~+/=-]` and sent to `curl` on **standard
  input** (`-K -`).
- `CHANGELOG.md` in the current directory, unless `--notes-file` or `--generic-notes` is given.
- Env vars (NAMES only): the token variable you name with `--token-var`. Nothing else is required.

## Usage examples

```bash
# Publish, taking the notes from the `## <tag>` section of CHANGELOG.md
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN --tag helixconstitution-v9.4.0

# Notes from a file
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN \
  --tag helixconstitution-v9.4.0 --notes-file /tmp/notes.md

# One-line placeholder notes (for a tag with no changelog section)
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN \
  --tag helixconstitution-v9.4.0 --generic-notes

# Mark it a draft pre-release, on a different repo
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN \
  --tag helixconstitution-v9.4.0 --repo Helix/other --draft --prerelease

# See what would be sent, make no network call
M3W_GITEA_TOKEN=... scripts/release_publish_gitea.sh --token-var M3W_GITEA_TOKEN \
  --tag helixconstitution-v9.4.0 --dry-run

# Help (prints the script's header, exit 0)
bash scripts/release_publish_gitea.sh --help
```

What you should see on success: `CREATED release <tag> (id <n>) on <base>/<repo>` or
`UPDATED release <tag> (id <n>) on <base>/<repo>`. With `--dry-run`:
`DRY-RUN: would publish <tag> on <base>/<repo> (target <sha>, notes <n> bytes)`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Published / updated (also: `--dry-run` completed) |
| `2` | Usage — including no `--token-var`, a `--token-var` **not bound to the base URL**, an unsafe tag or repo, a non-`https` base URL (loopback `http` allowed), an unknown argument, an unreadable `config/forge/hosts.tsv` |
| `3` | Precondition missing or refused — **token variable unset (reported as `SKIPPED-NO-TOKEN`)**, bad token charset, tag not in the local repository, `jq`/`curl` missing, no matching changelog section, unreachable notes file, cannot build the payload, cannot create a temp dir |
| `4` | API / network failure |

A missing token is reported as `SKIPPED-NO-TOKEN`, **never as success** (§11.4.201).

## Flags

`--tag TAG` (required), `--token-var NAME` (required), `--notes-file FILE`, `--generic-notes`, `--title TITLE`
(default: the tag), `--base-url URL` (default `https://git.m3w.org`), `--repo OWNER/REPO` (default
`Helix/constitution`), `--prerelease`, `--draft`, `--dry-run`, `-h|--help`.

## Edge cases

- **Token variable unset.** If `--dry-run` was given, the run continues (nothing is sent). Without `--dry-run` it prints
  `SKIPPED-NO-TOKEN: env var <NAME> is not set; nothing was published` and exits `3`.
- **Token variable not bound to the host.** Refused with exit `2` **before any network call**. This is the guard that
  stops a Codeberg token from being presented to `git.m3w.org`.
- **No matching changelog section.** The script accepts a heading exactly `## TAG` or `## [TAG]` (up to the next
  `## `). With none, it **refuses** (exit `3`) unless `--notes-file` or `--generic-notes` is given. It **never**
  publishes an `[Unreleased]` / `[vNEXT]` section under a tag.
- **Tag not in the local repository** → exit `3`, before any network call.
- **Insecure base URL.** `https://` always; `http://` only for `127.0.0.1:port`, `localhost:port` or `[::1]:port`
  (loopback tests). No userinfo, no path, no query (`rc_safe_url`).
- **Unsafe tag or repo names.** Refused if the tag does not match `^[A-Za-z0-9][A-Za-z0-9._-]*$`, if the repo is not
  `OWNER/REPO` shaped, or if the repo contains dot segments (`..`, `./`, `/.`).
- **`curl`'s own stderr is never printed** — it can carry a credential. A failure prints `curl`'s **exit status** and
  one word of a closed set (`timeout` for exit 28, else the class from `scripts/release/redact_cut.sh`).
- **Redirects are not followed** (`--max-redirs 0`), protocols are allow-listed (`--proto`), and there is a connect
  timeout (20 s) and total timeout (60 s).
- **`~/.curlrc` is ignored** (`-q`), so a user's curl config cannot alter the request.
- **`set +x` runs first**, so an inherited xtrace (`bash -x`, `SHELLOPTS=xtrace`) traces exactly one line — not the
  line carrying the token.
- **Every temp file lives in one `0700` directory** removed on `EXIT`, `HUP`, `INT`, `TERM`. Only `SIGKILL` leaves it.
- **A `409` on create** (created concurrently, or not yet visible to the tag lookup) is handled by re-reading once and
  updating — not treated as failure.
- **A server-returned release id is printed only when it is 1–20 digits**; anything else is refused with exit `4`
  rather than echoed.
- **Inherited git variables** are cleared (`git-env-hermetic`), so the tag lookup cannot be pointed at another
  repository by the caller's environment.

## Internal behaviour

1. `set +x`; unset the repository-locating `GIT_*` variables; `LC_ALL=C`.
2. Load `scripts/release/redact_cut.sh`; pre-scan argv for `--token-var` (so the value can be carried over the
   environment lockdown), then call `rc_env_clean` to build a clean environment for children. A `--token-var` naming a
   variable bash gives its own meaning to is refused (`2`).
3. `rc_git_env` — no git trace anywhere, no terminal prompt.
4. Parse flags. Read the token **once** into a shell variable and **`unset` the named variable** so no child inherits
   it. `--help` prints the header and exits.
5. Validate: `--token-var` shape, `--tag` required and safe, `--repo` shape and dot segments, `--base-url` scheme.
6. `rc_gitea_binding "$BASE_URL" "$TOKEN_VAR"` — refuse an unbound pair before any network call.
7. Require `jq`, `curl`, and that the tag exists locally.
8. `SKIPPED-NO-TOKEN` (exit `3`) when the token is empty and this is not a dry run; validate the token charset.
9. Build the body: `--notes-file` → copy; `--generic-notes` → `Release <tag>`; else the `## <tag>` / `## [<tag>]`
   changelog section via `awk`.
10. Build the JSON payload with `jq -n` (`tag_name`, `name`, `body`, `target_commitish`, `draft`, `prerelease`).
11. Dry run → print and exit `0`.
12. `GET /releases/tags/<tag>`: `200` → `PATCH`; `404` → `POST` (with `409` → re-read then `PATCH`);
    `401`/`403` → an explicit authentication/permission message; anything else → exit `4`.

## Related scripts

- `scripts/release.sh` / `scripts/release/release_all.sh` — the release pipeline that calls this for the `m3w`
  platform. `docs/scripts/release.md`.
- `scripts/release_tag.sh` — creates the tag this script publishes against. `docs/scripts/release_tag.md`.
- `scripts/release_prefix.sh` — the tag prefix. `docs/scripts/release_prefix.md`.
- `scripts/release/redact_cut.sh` — supplies `rc_env_clean`, `rc_git_env`, `rc_safe_url`, `rc_gitea_binding`,
  `rc_gitea_token_shape_ok`, `rc_err_class`, `rc_redact_cut`.
- `config/forge/hosts.tsv` — the host ↔ token-variable binding table.

## Last verified

2026-12-04 — `bash -n` clean, and two refusal paths executed for real (both **before any network call**, so nothing
was published):

```bash
$ bash -n scripts/release_publish_gitea.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/release_publish_gitea.sh; echo "RC=$?"
release_publish_gitea: --token-var NAME is required (the variable that holds the gitea token of the --base-url host; see config/forge/hosts.tsv)
RC=2

$ bash scripts/release_publish_gitea.sh --tag v9.9.9; echo "RC=$?"
release_publish_gitea: --token-var NAME is required (the variable that holds the gitea token of the --base-url host; see config/forge/hosts.tsv)
RC=2
```

`--help` also runs read-only and exits `0`. Note its output keeps the `#` prefixes (unlike sibling helpers that strip
them) — a cosmetic difference, not a defect. **No release was published** in this pass.
