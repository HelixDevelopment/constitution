# forge_branch_protect.md — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

## Table of contents

- [Status](#status)
- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Per-provider behaviour (what actually gets sent)](#per-provider-behaviour-what-actually-gets-sent)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/security/forge_branch_protect.sh` (a CLI in `scripts/security/`).

## Status

PROVISIONAL (per the file's own banner). The write paths are tested only against a loopback fixture; no `apply` has
been run against a real forge. `probe` (read-only) was run on 2026-11-12.

## Overview

Blocks force-push and deletion of ONE branch (default `main`) on the forges that host this project, and nothing
else. Fast-forward pushes by accounts with write access keep working, so the normal workflow is unaffected. No
review rule, status-check, signature requirement or PR rule is added — the protected property is exactly
"`refs/heads/<branch>` cannot be force-pushed or deleted".

Three modes, default `plan`:

- `probe` — read-only GETs; current state of every selected target.
- `plan` — probe, then print the exact request `apply` WOULD send.
- `apply` — send the write, read it back, and check the protection FIELDS.

`apply` is refused (exit 3) unless ALL of these hold: `FORGE_PROTECT_APPLY=yes`; exactly one `--target`;
`--apply-confirm` names that same target; the target is on the apply allowlist (`github_hd`, `m3w`; `codeberg` was removed
2026-12-09 because the Constitution itself has no Codeberg mirror, see [forges and mirrors](../forges_and_mirrors.md));
the selected target is the BUILT-IN target of that name (same provider, API base, owner, repo and token variable —
a test fixture may replace only the API base, and only with a loopback one under `FORGE_PROTECT_TEST_LOOPBACK=yes`);
and, when the targets came from `FORGE_PROTECT_TARGETS_FILE`, `FORGE_PROTECT_ALLOW_TARGETS_OVERRIDE=yes` is set too.

## Prerequisites

- `bash`, `curl`, `jq`, `python3`.
- A keys file (default `~/api_keys.sh`, override `KEYS_FILE`) readable by the caller and by nobody else, or the gh
  keyring token for `github.com` (`gh auth token --hostname github.com`).
- Per-provider tokens: `GITLAB_TOKEN`, `M3W_GITEA_TOKEN`, `CODEBERG_GITEA_TOKEN`, `GITFLIC_TOKEN`,
  `GITVERSE_TOKEN`, and `-` meaning "the gh keyring token".

## Usage examples

```sh
bash forge_branch_protect.sh --list
bash forge_branch_protect.sh probe --target github_hd
bash forge_branch_protect.sh plan  --target m3w --branch main
FORGE_PROTECT_APPLY=yes bash forge_branch_protect.sh apply --target m3w --apply-confirm m3w
bash forge_branch_protect.sh plan --target github_hd --branch release
```

| Flag | Meaning |
| --- | --- |
| `probe` \| `plan` \| `apply` | mode; default `plan` |
| `--target NAME` | repeatable; each name must be a built-in target (or one from `FORGE_PROTECT_TARGETS_FILE`) |
| `--branch B` | the branch to protect, default `main` |
| `--apply-confirm NAME` | must equal the single `--target` for `apply` |
| `--list` | print the built-in target table (`name`, `provider`, api base, owner, repo, token variable) and exit |

Measured (`--list`, 2026-12-09, after Codeberg was removed from the built-in targets):

```text
github_hd|github|https://api.github.com|HelixDevelopment|constitution|-
github_vd|github|https://api.github.com|vasic-digital|HelixConstitution|-
gitlab_hd1|gitlab|https://gitlab.com/api/v4|helixdevelopment1|helixconstitution|GITLAB_TOKEN
gitlab_vd|gitlab|https://gitlab.com/api/v4|vasic-digital|HelixConstitution|GITLAB_TOKEN
m3w|gitea|https://git.m3w.org/api/v1|Helix|constitution|M3W_GITEA_TOKEN
gitflic|gitflic|https://api.gitflic.ru|helixdevelopment|helixconstitution|GITFLIC_TOKEN
gitverse|gitverse|https://api.gitverse.ru|helixdevelopment|HelixConstitution|GITVERSE_TOKEN
→ exit 0
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok / compliant |
| 1 | a request failed, the read-back did not show the protection, or a target is NON-COMPLIANT / UNCONFIRMED / NOT CONFIRMED |
| 2 | usage or config error (unknown target, bad branch, bad targets file, a token not bound to the target's host) |
| 3 | `apply` refused (gating) |
| 4 | rate limited |
| 5 | missing prerequisite (`curl`, `jq`, `python3`) |
| 6 | done, but something is UNCONFIRMED (the forge has no force-push read-back field, or a Gitea glob rule may also match the branch) |
| 7 | a target is not protectable (BLOCKED-PLAN: GitHub Free + private repo) |

Several outcomes at once resolve as `4 > 1 > 7 > 6 > 0` — the worst wins.

## Per-provider behaviour (what actually gets sent)

- **GitHub**: a ruleset with `{deletion, non_fast_forward}` on `refs/heads/<branch>`, enforcement `active`, no
  bypass actors. "Already present" is decided by CONTENT — target `branch`, active, include lists
  `refs/heads/<branch>`, empty/absent exclude, both rule types, and a `bypass_actors` field that is PRESENT and
  empty. GitHub omits that field for a caller who cannot read it, and such a ruleset is UNCONFIRMED (exit 1,
  nothing sent). A ruleset that reads compliant still needs `GET /rules/branches/<branch>` to list both rule types
  before it counts. The ruleset list is read as ONE page of 100; a full page is UNKNOWN (exit 1), never guessed. A
  private repo on the Free plan answers 403 "Upgrade to GitHub Pro…" and is reported BLOCKED-PLAN (exit 7, never 0).
- **Gitea/Forgejo**: `POST /branch_protections` with `enable_push: true`, `enable_push_whitelist: false`, and
  `enable_force_push: false` only when the instance's swagger has that field. An existing non-compliant rule is
  reported and NOT modified. When the instance shows no `enable_force_push` field (Forgejo on Codeberg),
  force-push blocking cannot be read back: printed UNCONFIRMED, exit 6. A glob-named rule that may also match the
  branch is printed and yields exit 6.
- **GitLab, GitFlic, GitVerse**: `probe` only (out of the apply scope); `plan` prints the manual UI step.

## Edge cases — what a reader gets wrong

- **`apply` can only touch three targets**, and only after a cluster of gates. A reader who expects
  `apply --target gitlab_vd` to work finds a refusal (exit 3), not a write.
- **The target list is BUILT IN** — `--target` names must exist there (or in a targets file, which then requires
  the override env). You cannot point this at an arbitrary repository.
- **A token is BOUND to one host** and sent only over https to that host on port 443. A target naming another
  variable, another host (including a host that only starts or ends with the bound one), another port, plain http
  or a URL with user info is refused at start-up (2) and again per request. The only exception is a loopback base
  under `FORGE_PROTECT_TEST_LOOPBACK=yes`, which itself refuses to start while ANY proxy variable is set.
- **No force push is ever attempted to test the protection**; the evidence is the read-back of the fields.
- **The token reaches `curl` on stdin (`curl -K -`)**, never argv/a URL/a file/a log, and `curl` runs with `-q`
  (no `.curlrc`), without `-L` (no redirect followed) and without `-n`.
- **A group/other-readable keys file is refused**, and a token containing `"`, `\`, CR or LF is refused.
- **Exit 6 is "done but unconfirmed"** — a caller that treats only 0 as success is right, but a caller that treats 6
  as a hard failure will chase a forge capability that does not exist.
- **`plan` is the default**, so an accidental bare invocation is read-only.

## Side effects

`probe`/`plan` perform read-only HTTPS GETs. `apply` sends one write and reads it back. Nothing is written locally.

## Internal behaviour

`die`/`refuse` for the two error classes → `token_for` resolves the bound token by NAME inside a subshell →
`req` performs `curl -K -` with the token on stdin and masks the output → `check_response` maps HTTP status to the
rate-limit / plan / failure classes → `gh_verdict`/`branch_rules_ok` decide compliance by content →
`github_flow`, `gitea_flow`, `gitea_check`, `probe_only_flow` implement the per-provider probe/plan/apply/read-back →
the top level prints `EXIT <rc>` and exits with the worst outcome.

## Related scripts

| File | Relation |
| --- | --- |
| [github_actions_inventory_disable](github_actions_inventory_disable.md) | The other PROVISIONAL forge-mutation script; same gate-everything posture |
| [history_secret_scan](history_secret_scan.md) | Read-only repository scanning with in-mirror control needles |
| [registry_login](registry_login.md) | The other credential-handling script: token on stdin, never argv |

## Last verified

2026-12-04 (source read in full; `--list` executed — the table above is real, exit 0. `probe`/`plan`/`apply` were NOT
run: they contact real forges and `apply` would mutate protection state).
