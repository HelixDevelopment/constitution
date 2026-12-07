# GitHub release blocker — the 366-day fine-grained-PAT policy, and why it does not block the release

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:33:11Z |
| Status | active |
| Authority | Evidence record; no new anchor. §11.4.10 (credentials — values never printed), §11.4.6 (no guessing), §11.4.201 (a guard/announcement must assert the REAL condition), §11.4.18 / §11.4.44 (doc discipline) govern. |
| Scope | The GitHub legs of `scripts/release/release_all.sh` for this repository. |

## Verdict

**No operator action is required to release on GitHub.** The blocker is real but it is scoped to
*creating* one kind of credential, not to *using* the credentials this host already holds. Measured
2026-12-07:

| Question | Measured answer |
| --- | --- |
| Is there a credential that can create a GitHub release? | **Yes.** `GITHUB_TOKEN_PR_WRITE` and `GITHUB_TOKEN` are both set and both are **classic** PATs (type read from the prefix only — never the value). `gh api /repos/HelixDevelopment/constitution` authenticated with `GITHUB_TOKEN_PR_WRITE` answers `permissions {"admin":true,…,"push":true}`. |
| Does the release tooling already prefer it? | **Yes.** `publish_github()` reads `GITHUB_TOKEN_PR_WRITE` first, then `GITHUB_TOKEN`, and passes it to `gh` as `GH_TOKEN` with a REST fallback. |
| Is the release path proven? | **Yes, by dry run.** `scripts/release.sh --dry-run` exits `0` and reports `publishable targets: 8 of 8`, including both GitHub targets `[will publish]`. |
| Have GitHub releases actually been created with it? | **Yes.** `helixconstitution-v73.8` exists, non-draft, on all three GitHub repositories (published `2026-12-04T14:11:54Z` / `…:56Z`), i.e. 50 s after the tag object was created. |
| Are the credentials durable across shells? | **Yes.** Both names are declared in `~/api_keys.sh`, which the engine sources with `set -a`; a run with `GITHUB_TOKEN_PR_WRITE`/`GITHUB_TOKEN` removed from the environment still printed `token GITHUB_TOKEN_PR_WRITE: present`. |

## Where the 366-day error comes from (it is not our code)

The error is produced by **GitHub's own API/UI when a fine-grained personal access token is created**,
not by anything in this repository. Verified by census, control-needled:

- Zero code paths create a personal access token: a search for `personal-access-token` /
  `personal_access_token` across `*.sh`, `*.py`, `*.md` returns **2 hits, both documentation**, not code
  (`CHANGELOG.md`, `docs/jev/MASTER_TODO.md`).
- A search for `366` across `scripts/` and `docs/` reaches only unrelated gate fixtures
  (`cm_submodule_pin_not_downgraded_*`), never a token lifetime.
- The recorded history of this exact blocker is `docs/jev/MASTER_TODO.md` (line 173): the fine-grained
  token at `https://github.com/settings/personal-access-tokens/23895343` had to be shortened to ≤366
  days **or a classic token installed**, and the stated unblock condition was
  `gh repo view HelixDevelopment/constitution` exiting 0. **That condition now exits 0**
  (`viewerPermission: ADMIN`).

So: an organisation policy that caps a fine-grained token's lifetime at 366 days blocks **creating** a
longer-lived fine-grained token. It does not block **using** a classic PAT (scope `repo`) or a `gh`
OAuth login that already exists — and the release path therefore never requires a token that policy
forbids.

## Credential inventory (names only — no value appears in this document or in any log)

| Credential | Type (from prefix only) | Scope evidence | Can create a release |
| --- | --- | --- | --- |
| `GITHUB_TOKEN_PR_WRITE` (env + `~/api_keys.sh`) | classic PAT (`ghp_`, 40 chars) | `repo` + `admin:org` + … (`gh auth status`) | **yes** — `permissions.push=true`, `admin=true` |
| `GITHUB_TOKEN` (env + `~/api_keys.sh`) | classic PAT (`ghp_`, 40 chars) | `repo` + `admin:org` + … (`gh auth status`, active account) | **yes** |
| `gh` keyring login (`gho_`, 40 chars) | OAuth (device-flow `gh auth login`) | `repo`, `gist`, `read:org` | **yes** (used by `tag_and_release.sh`, which scrubs token env from its children) |

No fine-grained token is required anywhere on this path, which is precisely why the 366-day policy does
not gate the release.

## What changed in this work (wiring + message), and why

The engine read exactly **two** variable names. On a host whose only GitHub credential is `GH_TOKEN` —
`gh`'s own documented variable, which an operator who followed gh's docs already exports — the GitHub
leg was annotated `[SKIP … absent]` and the release published nothing, even though the credential in
hand could have published. That is a false-negative announcement (§11.4.201(1)), i.e. the same class
of defect as a false PASS. `scripts/release/release_all.sh` now:

1. resolves a GitHub credential from **`GITHUB_TOKEN_PR_WRITE` → `GITHUB_TOKEN` → `GH_TOKEN`**, in one
   place (`github_token()` / `github_token_var()`), so the preflight annotation, the publisher and the
   `SKIP` reason cannot drift apart;
2. annotates a GitHub target `[will publish]` when **any** of the three carries it, naming the
   resolvable set (`GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN`) when none does;
3. states **which credential types satisfy a GitHub release** in the `SKIP` reason
   (`GITHUB_CRED_HINT`): a classic PAT with `repo`, a fine-grained token with `Contents: write`, or a
   `gh auth login` — and says explicitly that the 366-day cap constrains *creating* a fine-grained
   token, not using a classic one. The message names variables and types only; **no value is ever
   printed**;
4. honours a `TARGET` row that names its **own** token variable exactly as declared — a custom variable
   is never widened to the three GitHub names.

The `tag_and_release.sh` leg is unchanged by design: it scrubs `GH_TOKEN`/`GITHUB_TOKEN` from its
children and relies on `gh`'s stored login, which is measured working (it reaches `milos85vasic` with
both variables unset).

### One fallback deliberately NOT added: `gh auth token`

`release_all.sh` does **not** shell out to `gh auth token` as a fourth resolution step, and that is a
decision, not an omission. Measured 2026-12-07: a `gh` login stored in the **system keyring** is scoped
to the USER, not to `$HOME`, so it still answers with `HOME` redirected to an empty directory
(`HOME=<empty tmpdir> gh auth token` printed a token). `tests/release/test_partial_providers.sh`
isolates itself by unsetting provider tokens and redirecting `HOME` — a fallback that read the keyring
would defeat both isolations, and every "all tokens absent" case in that suite would then publish REAL
public releases. Env-only resolution keeps that safety property intact; an operator who relies on the
keyring alone runs the `tag_and_release.sh` path, which uses the login directly.

## The exact operator action, IF the credential ever goes absent

One step, in `~/api_keys.sh` (sourced by name by this engine; never commit the file — §11.4.10):

```sh
# classic token with the `repo` scope — no 366-day cap applies to classic tokens
GITHUB_TOKEN_PR_WRITE=<classic personal access token, scope `repo`>
```

or, if a fine-grained token is preferred, give it **`Contents: read and write`** on
`HelixDevelopment/constitution`, `HelixDevelopment/HelixConstitution` and
`vasic-digital/HelixConstitution`, with a lifetime **at or below** the organisation's cap (≤366 days).
Either satisfies the release; neither has to be created through this repository.

To confirm without publishing anything:

```
scripts/release.sh --dry-run      # expect: token GITHUB_TOKEN_PR_WRITE: present
                                  #         target: github <owner>/<repo>  [will publish]
                                  #         publishable targets: 8 of 8
```

## Evidence index (all read-only; nothing was committed, tagged or published by this work)

- `scripts/release.sh --dry-run` → exit `0`, `publishable targets: 8 of 8`, both GitHub targets
  `[will publish]`, closing `DRY RUN — nothing was committed, tagged or published.`
- `gh repo view HelixDevelopment/constitution --json viewerPermission` → `ADMIN`, exit `0`
- `GH_TOKEN="$GITHUB_TOKEN_PR_WRITE" gh api /repos/HelixDevelopment/constitution --jq .permissions`
  → `{"admin":true,"maintain":true,"pull":true,"push":true,"triage":true}`
- `gh release view helixconstitution-v73.8 -R <each GitHub repo> --json tagName,isDraft,isPrerelease`
  → `tag=helixconstitution-v73.8 draft=false pre=false` on all three
- `env -u GITHUB_TOKEN -u GITHUB_TOKEN_PR_WRITE gh api /user --jq .login` → `milos85vasic`, exit `0`
  (the `gh` stored login alone is a working credential)
- `bash tests/release/test_partial_providers.sh` → `TOTAL: 69 passed, 0 failed`, exit `0`, including
  the new `CASE 3c` proving a `GH_TOKEN`-only GitHub target is planned publishable (dry run, no network
  leg) and the new assertions proving no credential **value** is printed.

## Honest boundary (§11.4.6)

- This record proves a credential **exists, is reachable and carries write permission**, and that the
  engine plans a publish with it. It does not itself create a release — the run that publishes is
  `scripts/release.sh --release`, deliberately not executed here.
- It proves the *plan* and the *historical* creates (`v73.8` on three repositories); it does not prove
  the next publish will succeed for reasons outside the credential (a platform outage, a rate limit, a
  changed token between now and then). Those surface as a `FAIL`/`UNCONFIRMED` per target, never as a
  `PASS`.
- The credential **types** above are read from token prefixes and `gh auth status` scope lists only. No
  token value was printed, logged, stored or committed in producing this record (§11.4.10).
