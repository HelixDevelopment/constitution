# guard_paths.sh — the one repository/tag resolver for custody guards

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Resolution order (and why it is that order)](#resolution-order-and-why-it-is-that-order)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Mutation coverage](#mutation-coverage)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`scripts/custody/guards/lib/guard_paths.sh` is the single resolver the §11.4.146(D3)
custody guards use to answer two questions:

* **which repository am I guarding?** — `guard_repo_root <start-dir> <relative-fallback> [--allow-empty]`
* **which git tag is it at?** — `guard_git_tag <repo-dir>`

Before it existed, 28 of the 32 guards under `scripts/custody/guards/` each carried the
same line, `REPO="$(cd "$HERE/../../.." && pwd)"` — 28 near-identical copies of one
resolver (§11.4.251), each knowing only the guard's own depth inside *this* tree. A
consumer project that invoked a guard from another checkout, or from a copy vendored
elsewhere, had no way to say which tree the guard should observe, and the copy simply
refused (correctly fail-closed, but useless).

## Prerequisites

* `bash` (the library is sourced, not executed).
* `git` — optional. Without it the repository step degrades to the caller's relative
  fallback, never to an error.

## Usage examples

Inside a guard, right after `HERE` is set:

```bash
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load guard_paths.sh: tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || exit 2
TAG="$(guard_git_tag "$REPO")" || TAG=""
```

Pointing a guard that lives outside the repository at a checkout — the out-of-the-box
case the resolver exists for:

```bash
CUSTODY_GUARD_REPO=/path/to/checkout bash /tmp/con044_oracle_basis_line_claim_live.sh   # PASS
bash /tmp/con044_oracle_basis_line_claim_live.sh                                       # rc=2, refuses
```

## Resolution order (and why it is that order)

1. **`$CUSTODY_GUARD_REPO`** — the caller's explicit choice wins. It is *validated*: an
   override that does not name a directory is refused (exit 2), never silently ignored,
   because a typo that fell through to the fallback would quietly guard the wrong tree.
2. **`git rev-parse --show-toplevel` from the guard's own directory** — resolves the
   *innermost* enclosing repository. For a submodule checkout that is the submodule root,
   i.e. exactly the directory the relative fallback names, so the two agree wherever both
   apply.
3. **The caller's relative fallback** — a live-target deployment root
   (`scripts/custody/probes/live_artifact_probe.sh` copies a guard and its subject into a
   socket-served root) is **not** a git work tree; the guards must keep working there
   (§11.4.289(D)). Step 2 fails there and step 3 answers.
4. **Nothing** — exit 2 with a diagnostic, or with `--allow-empty` an empty stdout and
   exit 0, for a guard that has its own "no repository" path.

`guard_git_tag` is `$CUSTODY_GUARD_TAG` first, then `git describe --tags --always`
(degrading to a commit id rather than inventing a tag), then exit 1. It never
fabricates a tag (§11.4.6).

## Edge cases

| Case | Behaviour |
| --- | --- |
| `CUSTODY_GUARD_REPO` set to a non-directory | exit 2, nothing on stdout |
| start dir inside a git repo | that repo's toplevel |
| start dir not in any repo, fallback exists | the fallback, resolved |
| nothing resolvable, no fallback | exit 2 (or `--allow-empty` → empty + 0) |
| `git` absent | step 2 skipped; fallback still applies |
| guard copied outside the repo, no override | exit 2 — refuses, never guards the wrong tree |
| guard copied outside the repo, override set | loads the resolver from the override and passes |

## Internal behaviour

`guard_repo_root` prints **only** the resolved path on stdout (callers capture it with
`$(...)`); every diagnostic goes to stderr. The function is pure apart from two
read-only git calls (`rev-parse`, `describe`) and `cd` inside subshells, so the caller's
working directory is never changed.

## Mutation coverage

`scripts/custody/guards/lib/test_guard_paths_mutations.sh` proves the behaviour test is
genuinely load-bearing: it injects three mutants into a **copy** of the library (an
override that always wins / an override that is ignored / a resolver that never falls
back) and requires the behaviour test to go RED for each, then restores the copy.

## Related scripts

* `scripts/custody/guards/con*_live.sh` — the 28 guards that now use this resolver.
* `scripts/custody/guards/lib/test_guard_paths.sh` — the behaviour test (10 assertions).
* `scripts/custody/probes/live_artifact_probe.sh` — deploys guards into non-git roots.
* `docs/scripts/custody_sweep.md`, `docs/scripts/record_custody_pairs.md` — the chain.

## Last verified date

2026-12-07 — `test_guard_paths.sh` 10/10 GREEN; the three sampled guards
(`con044`, `con066`, `con120`) still `VERDICT: PASS` after the wiring; an out-of-tree
copy passes with `CUSTODY_GUARD_REPO` and refuses without it (rc=2).
