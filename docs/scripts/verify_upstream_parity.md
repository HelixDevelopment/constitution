# verify_upstream_parity.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Verdict vocabulary](#verdict-vocabulary)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **read-only** proof that a merged `main` is on **every** declared upstream of a repository (§11.4.299).

A merge — a pull request merged on the hosting platform, or a local fast-forward — moves `main` on **one** host.
§11.4.299 says the work is not delivered until every declared upstream of the repository reads the merged sha.
This script enumerates the upstreams and **reads each one back** with `git ls-remote`.

It is strictly read-only: it never pushes, fetches, commits or changes any ref. Only `git ls-remote`,
`git rev-parse`, `git merge-base --is-ancestor`, `git remote` and `git config` are used. The companion that
actually pushes is `push_all_upstreams.sh`.

Two things make it more than a loop over remotes:

- **The upstream set is the union of two sources** — every *push* URL of every remote
  (`git remote get-url --all --push`, not the first-URL-only form) **and** every `UPSTREAMABLE_REPOSITORY` of
  every *enabled* recipe `upstreams/*.sh` / `Upstreams/*.sh` (a `*.sh.disabled` recipe is not enabled). Recipes
  are parsed, never sourced.
- **"Cannot determine" is its own exit code and is never a pass.** An unreachable upstream, a repository with
  no declared upstream, or an uninitialised submodule yields exit 2, not a green.

`--fleet` derives the tree from `.gitmodules` recursively rather than from a hand-maintained roster, so a
newly added submodule is covered without anyone remembering to list it.

## Prerequisites

- `git`, `bash`, `awk`, `sed`, `grep`, `mktemp`, `timeout`.
- A git work tree (for `--repo`) or a superproject root containing `.gitmodules` (for `--fleet`).
- Network/SSH reachability to the upstreams you want classified. `GIT_TERMINAL_PROMPT=0` and
  `GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes"` are set for every `ls-remote`, so an
  authentication prompt can never hang the run — an auth failure surfaces as `UNREACHABLE`.
- Optional env var `VUP_RAW=1` disables URL redaction (used by the push helper, which redacts in its own turn).

## Usage examples

```bash
# one repository (default: the current directory)
bash scripts/sync/verify_upstream_parity.sh --repo .

# the whole fleet: the root and every submodule .gitmodules declares, recursively
bash scripts/sync/verify_upstream_parity.sh --fleet . --own-org vasic-digital --own-org HelixDevelopment

# verify a specific merged sha (for example the sha a pull request produced)
bash scripts/sync/verify_upstream_parity.sh --repo . --sha 0123456789abcdef0123456789abcdef01234567

# exempt one declared mirror, with a reason that is printed on every run
bash scripts/sync/verify_upstream_parity.sh --repo . --exempt config/upstream_exempt.tsv

# leave one submodule out of the walk
bash scripts/sync/verify_upstream_parity.sh --fleet . --skip submodules/third_party_thing

# machine-readable-ish: suppress the per-upstream lines, keep the final RESULT line
bash scripts/sync/verify_upstream_parity.sh --fleet . --quiet

# the usage text is lines 2..38 of the script
bash scripts/sync/verify_upstream_parity.sh --help
```

## Exit codes

| Code | Final line | Meaning |
| --- | --- | --- |
| `0` | `RESULT: every upstream carries the sha -- exit 0` | every upstream is `CURRENT`, `AHEAD` or `EXEMPT` |
| `1` | `RESULT: BEHIND-OR-DIVERGED (N finding(s), M undetermined) -- exit 1` | at least one `BEHIND`, `DIVERGED`, `DIFFERS` or `NO-BRANCH` |
| `2` | `RESULT: CANNOT-DETERMINE (M undetermined) -- exit 2 (never a pass)` | a repository with no upstream, an `UNREACHABLE` upstream, a bad/empty exemption, an uninitialised own submodule, or a usage error |

Precedence is explicit: **1 outranks 2 outranks 0**.

## Verdict vocabulary

Per upstream:

| Verdict | Meaning |
| --- | --- |
| `CURRENT` | the upstream tip equals the expected sha |
| `AHEAD` | the upstream tip contains the sha (someone landed more on top) |
| `BEHIND` | the tip is an ancestor of the sha — the push is owed |
| `DIVERGED` | neither contains the other |
| `DIFFERS` | the tip is not in the local object store, so the direction is unknown — fetch to classify |
| `UNREACHABLE` | no answer (`ls-remote` failed) |
| `NO-BRANCH` | the upstream answered but has no `refs/heads/<branch>` |
| `EXEMPT` | matched an exemption row; its reason is printed on every run |

## Edge cases

- **An upstream URL beginning with `-`** (for example `--upload-pack=...`) is refused before any `git` call —
  it would otherwise be read by git as an option. That is a `CANNOT-DETERMINE`, not a silent skip.
- **No upstream declared at all** (no push URL and no enabled recipe) is exit 2 with an explicit message.
- **Every declared upstream exempt or refused** is exit 2 ("nothing was checked") — an empty check is not a pass.
- **A submodule not initialised** under `--fleet` is `CANNOT-DETERMINE`, never skipped silently.
- **A third-party submodule** (URL outside every `--own-org`) is a `NOTE` and not a verdict input. With no
  `--own-org` at all, *every* submodule is treated as own.
- **An exemption with an empty reason** is `BAD-EXEMPTION` and counts as undetermined — a blank reason is not a
  waiver.
- **Exemption matching is exact on the normalised URL**, so one row exempts exactly one declared mirror and never
  a whole substring class.
- **The expected sha defaults to `HEAD`**, with `refs/heads/<branch>` only as a fallback — because in worktrees
  and submodules the local branch ref is stale and would produce false `AHEAD`/`BEHIND` findings.
- **A sha newer than the local tip is accepted** (`--sha`), which is exactly the "merged on the platform" case.
- **URLs are redacted** — userinfo is stripped from every printed URL unless `VUP_RAW=1`.

## Internal behaviour

1. Clears repository-locating `GIT_*` variables, then parses options; `--repo` and `--fleet` are exclusive, and
   with neither the default is `.`. `--sha` must be 40 lower-case hex.
2. Defines `norm()` (strips scheme, userinfo, port, `.git`, trailing slashes; lower-cases) so the same mirror is
   recognised however it is spelled, and `redact()` (strips `://user:pass@` → `://`) for every printed URL.
3. `check_repo` collects push URLs and enabled-recipe URLs, refuses a `-`-prefixed URL, de-duplicates by
   normalised URL keeping the first spelling, then resolves the expected sha.
4. It launches one background `timeout <SEC> git ls-remote <url> refs/heads/<branch>` per upstream (bounded by
   `--timeout`, default 25 s), `wait`s for all of them, then classifies each in order:
   exemption → reachability → branch presence → equality → `cat-file -e` (`DIFFERS`) →
   `merge-base --is-ancestor` in each direction (`AHEAD` / `BEHIND`) → `DIVERGED`.
5. `walk` recurses into `.gitmodules`, computing each submodule's key as a path relative to the **outermost**
   superproject root (`.` for a top-level repo) — the same key rule in `--repo` and `--fleet` modes.
6. Prints `RESULT:` and exits with the precedence rule.

## Related scripts

- `scripts/sync/push_all_upstreams.sh` — the push side: fast-forwards a merged sha to every `BEHIND` upstream,
  then calls **this** script for its read-back.
- `scripts/sync/sync_all_upstreams.sh` / `.py` — the broader fetch/ integrate engine; this script answers a
  narrower question (one sha, every upstream) and shares no code with it.
- `scripts/sync/verify_constitution_latest.sh` — the same read-only discipline applied to a *constitution
  submodule* and its nested pins.
- `upstreams/*.sh` — the recipes whose `UPSTREAMABLE_REPOSITORY` lines contribute upstreams here.
- `docs/scripts/push_all_upstreams.md`, `docs/scripts/forge.md` — related delivery tooling.

## Last verified

2026-12-04 — `bash -n scripts/sync/verify_upstream_parity.sh` → exit 0;
`bash scripts/sync/verify_upstream_parity.sh --help` → exit 0 (prints lines 2–38 of the script).

Behaviour a reader can repeat in this checkout:

```bash
bash scripts/sync/verify_upstream_parity.sh --repo . --branch main; echo "rc=$?"
```

Expected: one `== <key>  branch=main sha=<12 hex>` line, one verdict line per upstream, then a `RESULT:` line;
`rc=0` when every upstream is `CURRENT`/`AHEAD`/`EXEMPT`, `1` on a `BEHIND`/`DIVERGED`/`DIFFERS`/`NO-BRANCH`,
`2` when nothing could be determined (for example offline, where every upstream reads `UNREACHABLE`).
