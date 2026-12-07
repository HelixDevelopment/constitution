# gitea.md (scripts/forge/providers)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The provider contract (implemented by every file in this directory)](#the-provider-contract-implemented-by-every-file-in-this-directory)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d by `scripts/forge/forge.sh`, never executed.** No shebang, mode
`rw-rw-r--`.

Gitea and Forgejo adapter (Gitea/Forgejo REST API v1), used for the self-hosted `git.m3w.org` and for
**Codeberg** (`codeberg.org`, which runs Forgejo).

This file is also the **canonical statement of the provider contract**: every `providers/*.sh` defines the same
function set and the same state variables, so `forge.sh` can drive any forge through one code path. Read this
guide first; the other four provider guides reference it.

Two provider facts that change behaviour:

- **Auth header format is `Authorization: token %s`** — not `Bearer`.
- **Codeberg can have the Releases unit turned off.** `GET /repos/{o}/{r}` then carries `has_releases: false`,
  and every `/releases` URL answers `404`. That state is reported as **GAP `releases_disabled`**, never as
  "absent", and `--enable-releases` performs the single reversible
  `PATCH /repos/{o}/{r} {"has_releases":true}` and confirms it by re-reading the repository.
- **`FG_TARGET_DERIVED=0`** — Gitea/Forgejo store `target_commitish` exactly as it was sent, so a target read
  back is *the value the tool sent*, never proof of where the tag points. `forge.sh` therefore trusts the
  tag's commit (`/tags/{tag}`) and not the release target here.

## The provider contract (implemented by every file in this directory)

**`prov_init`** — no arguments. Sets:
`FG_AUTH_FMT` (a `printf` format with one `%s` for the token), `FG_HDRS[]` (extra request headers),
`FG_RPATH` (the repository path under the API base), `FG_PRE_SUPPORTED` (`1`/`0` — does this forge have a
pre-release flag?), `FG_TARGET_DERIVED` (`1` only where the release target read back is **derived by the forge
from the tag**; `0` where it is the stored field the tool itself sent).

**`prov_repo`** — GET the repository. Sets `FG_HAS_RELEASES` to `true` / `false` / `unknown`.

**`prov_release_get TAG`** — sets `FG_REL_STATE` (`present` | `absent` | `gap` | `error`), and when present
also `FG_REL_ID`, `FG_REL_TAG`, `FG_REL_PRE`, `FG_REL_TARGET`, `FG_REL_DRAFT`; when `gap`, also `FG_REL_GAP`.

**`prov_release_create TAG SHA TITLE NOTES_FILE PRE`** — sets `FG_CREATE` to
`created` | `exists` | `refused` | `error`.

**`prov_release_update ID TAG SHA TITLE NOTES_FILE PRE`** — sets `FG_UPDATE` to `updated` | `error`.

**`prov_tag_get TAG`** — sets `FG_TAG_STATE` to `present` | `absent` | `unknown` | `error`, and `FG_TAG_SHA`.

**`prov_enable_releases`** — *gitea only.* The one reversible settings change of `--enable-releases`. Sets
`FG_ENABLE` to `enabled` | `error`. The other providers do not define it (they have no such unit).

**`prov_probe`** — read-only GETs, printing `PROBE: <what> status=<code> <key names>`.

**Return-value rule:** every function returns `1` **only** when no HTTP answer arrived (with `FG_NET` set by
`fg_http`). An HTTP answer of any status is a *result*, not a failure, and is encoded in the state variables.

## Prerequisites

- Sourced by `forge.sh` after `lib/common.sh`, `lib/credentials.sh` and `lib/http.sh`, and after `FG_OWNER`,
  `FG_REPO`, `FG_REPO_FULL`, `FG_API_BASE` and `FG_API_ORIGIN` are set.
- `jq` for the JSON reads; `FG_TMP` initialised (`fg_tmp_init`).

## Usage examples

This file is not invoked directly. It is exercised through `forge.sh`:

```bash
# which provider answers for a Gitea/Forgejo host?
bash scripts/forge/forge.sh detect --remote origin

# read-only GETs: /version, repo, releases, tags — status and key names only
bash scripts/forge/forge.sh probe --remote origin

# Codeberg with the Releases unit off, then enabling it (the one settings change)
bash scripts/forge/forge.sh release-get --url git@codeberg.org:org/repo.git --tag v1.0.0
bash scripts/forge/forge.sh release-ensure --url git@codeberg.org:org/repo.git --tag v1.0.0 \
  --sha <sha40> --notes-file notes.md --enable-releases
```

A provider can also be inspected in isolation:

```bash
bash -c '. scripts/forge/lib/common.sh; . scripts/forge/providers/gitea.sh; \
  FG_OWNER=o FG_REPO=r; prov_init; echo "$FG_AUTH_FMT | $FG_RPATH | pre=$FG_PRE_SUPPORTED derived=$FG_TARGET_DERIVED"'
```

## Exit codes

Libraries do not exit. Function statuses are as in the contract above (`0` = an answer or a state was
determined, `1` = no HTTP answer). The user-visible exit codes belong to `forge.sh` — see `docs/scripts/forge.md`.

## Edge cases

- **`has_releases` is `false`** — `/releases` answers 404. Reported as `FG_REL_STATE=gap` with
  `FG_REL_GAP=releases_disabled`, so the caller can suggest `--enable-releases` instead of concluding "no
  release yet".
- **`has_releases` is `unknown`** (the repository read did not report it) — a 404 on the release lookup is
  treated as `absent`, because the disabled-unit hypothesis cannot be supported.
- **`prov_enable_releases` partially succeeds** — it re-reads the repository after the `PATCH` and only sets
  `FG_ENABLE=enabled` when the re-read shows `has_releases: true`. `forge.sh` turns anything else into FAIL
  `enable_releases_not_confirmed`.
- **An annotated tag** — `/tags/{tag}` reports `commit.sha`; a nested tag object would need a second lookup,
  and if the forge does not report a commit id the caller sees `TAG: present sha=unknown` rather than a guess.
- **A prerelease flag** — supported (`FG_PRE_SUPPORTED=1`); if the read-back does not report it, `forge.sh`
  prints `NOTE: prerelease_unverified` and does not claim it.
- **Write paths are LIVE-UNPROVEN** (`POST /releases`, `PATCH /releases/{id}`, `PATCH /repos/{o}/{r}`). The
  provider reports exactly what the HTTP answer said; it does not assert that a create is visible until
  `forge.sh` reads it back.

## Internal behaviour

1. `prov_init` sets the auth format, `Accept: application/json`, `FG_RPATH="/repos/$FG_OWNER/$FG_REPO"`,
   `FG_PRE_SUPPORTED=1`, `FG_TARGET_DERIVED=0`.
2. `prov_repo` GETs the repository and reduces `has_releases` through `fg_bool` into
   `true` / `false` / `unknown`.
3. `_gitea_rel_fields` extracts `id`, `tag_name`, `prerelease`, `draft`, `target_commitish` from the last body.
4. `prov_release_get` GETs `/releases/tags/{tag}`; `200` → `present`, `404` → `gap` (`releases_disabled`) when
   the unit is known off, otherwise `absent`.
5. `prov_release_create` / `prov_release_update` build a JSON payload with `jq -n` (`tag_name`,
   `target_commitish`, `name`, `body` from the notes file via `--rawfile`, `draft:false`, `prerelease`) into
   `$FG_TMP/payload.json`, then POST/PATCH. `201` → `created`, `409` → `exists`, `200` → `updated`.
6. `prov_tag_get` GETs `/tags/{tag}`: `200` → `present` with `.commit.sha`, `404` → `absent`.
7. `prov_enable_releases` PATCHes `{"has_releases":true}`, then re-reads the repository to confirm.
8. `prov_probe` issues four read-only GETs (`/version`, repo, releases, tags with `limit=1`).

## Related scripts

- `scripts/forge/forge.sh` — the driver; defines the state variables and the verdict logic.
- `scripts/forge/providers/github.sh`, `gitlab.sh`, `gitflic.sh`, `gitverse.sh` — the same contract.
- `scripts/forge/lib/http.sh` — the only HTTP client (`fg_http`, `fg_http_url`).
- `scripts/forge/lib/credentials.sh` — resolves the token named by the hosts map.
- `config/forge/hosts.tsv` — maps a host to `gitea` and names its token variables.
- `docs/scripts/forge.md` — the user-facing tool this adapter serves.

## Last verified

2026-12-04 — `bash -n scripts/forge/providers/gitea.sh` → exit 0. Contract check a reader can repeat:

```bash
bash -c '. scripts/forge/lib/common.sh; . scripts/forge/providers/gitea.sh; FG_OWNER=o FG_REPO=r; prov_init; \
  printf "%s|%s|%s|%s\n" "$FG_AUTH_FMT" "$FG_RPATH" "$FG_PRE_SUPPORTED" "$FG_TARGET_DERIVED"'
```

Expected: `Authorization: token %s|/repos/o/r|1|0`.
