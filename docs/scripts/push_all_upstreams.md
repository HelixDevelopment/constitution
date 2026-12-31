# push_all_upstreams.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-31T17:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Per-upstream result lines](#per-upstream-result-lines)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §11.4.299 **guarded post-merge helper**: fast-forward push one merged sha to every upstream of one
repository that does not yet carry it, then read the result back.

It exists because "merged" and "delivered" are different facts. A pull request merged on a hosting platform moves
`main` on that host only; every other mirror still has the old tip. This script closes that gap for one
repository at a time, and it is deliberately narrow:

- **It only pushes upstreams that are `BEHIND`.** It does not push `CURRENT` (nothing to do), `AHEAD` (someone
  landed more on top — pushing would be a no-op or a lie) or `DIVERGED`/`DIFFERS`/`NO-BRANCH`/`UNREACHABLE`
  (pushing would be the wrong repair). Those are left to a human/agent decision.
- **It never forces.** The refspec is `SHA:refs/heads/BRANCH` with **no leading `+`**, and there is no
  `--force`, no `--force-with-lease`, no `--no-verify`. Git itself refuses a non-fast-forward, and that refusal
  is reported as `BLOCKED` — never bypassed.
- **It defaults to a dry run.** Without `--apply` nothing is pushed; you get `WOULD-PUSH` lines.
- **It reads back after pushing** by calling `verify_upstream_parity.sh` a second time, so "the push exited 0"
  is never mistaken for "the upstream carries the sha".

The upstream classification work is not duplicated here: it delegates to `verify_upstream_parity.sh` and acts on
its `BEHIND` lines.

## Prerequisites

- `bash`, `git`, `grep`, `sed`, `cut`, `timeout` (coreutils), `mktemp`, `wc`.
- A repository where `SHA` exists locally (`git cat-file -e "$SHA^{commit}"` is checked up front; a missing sha is
  a usage error, exit 2).
- SSH credentials for the upstreams you intend to push to, supplied the way git already expects them. The push
  runs with `GIT_TERMINAL_PROMPT=0` and `GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes"`, so an
  authentication problem surfaces as a `BLOCKED` line rather than a prompt.
- `--exempt FILE` (optional) — forwarded to `verify_upstream_parity.sh` so a deliberately-exempt mirror is not
  treated as owed.

## Usage examples

```bash
# dry run: print what would be pushed, push nothing (this is the default)
bash scripts/sync/push_all_upstreams.sh --repo . --sha 0123456789abcdef0123456789abcdef01234567

# actually push to every BEHIND upstream, then read back
bash scripts/sync/push_all_upstreams.sh --repo . --sha 0123456789abcdef0123456789abcdef01234567 --apply

# a non-main branch
bash scripts/sync/push_all_upstreams.sh --repo . --sha <sha40> --branch release/1.x --apply

# honour a mirror exemption list
bash scripts/sync/push_all_upstreams.sh --repo . --sha <sha40> --exempt config/upstream_exempt.tsv --apply

# parallel push: 4 at a time, 30 s limit per upstream (env HELIX_PUSH_TIMEOUT sets the default limit)
bash scripts/sync/push_all_upstreams.sh --repo . --sha <sha40> --jobs 4 --push-timeout 30 --apply

# usage text is lines 2..18 of the script
bash scripts/sync/push_all_upstreams.sh --help
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | every upstream reads the sha after the push (in a dry run: the parity verdict was clean) |
| `1` | a push was refused, or a read-back differs — a refused push is a finding and outranks 2 |
| `2` | cannot determine or usage error (`--repo`/`--sha` missing, `--jobs`/`--push-timeout`/`HELIX_PUSH_TIMEOUT` not a positive integer without leading zero (`0`, `00`, `08` are refused), the sha is not in the repository, or no upstream is declared) |

In dry-run mode the script exits with the **parity** result of the first pass, so a clean dry run and a clean
applied run agree.

## Per-upstream result lines

| Line | Meaning |
| --- | --- |
| `WOULD-PUSH <url>` | dry run: this upstream is `BEHIND` and would have been pushed |
| `PUSHED <url>` | the push exited 0 |
| `RETRY <url> (first push was refused, sequential retry accepted ...)` | the concurrent push was refused, but the single sequential retry (same unforced refspec) was accepted. Happens after a transient refusal, or when two declared URLs name one repository (the concurrent loser is rejected although the sha landed). Counts as pushed (exit 0 if the read-back is clean) |
| `TIMEOUT <url> (pending: no answer within Ns; ...)` | the push hit the per-upstream limit; counts as a refusal (exit 1) and is resumable by re-running. The sha may already have landed (a slow post-receive hook): the read-back shows it, but the exit stays 1 on purpose, because the push never confirmed (re-run: nothing is BEHIND any more, so the second run closes with 0) |
| `BLOCKED <url> (push refused; never forced): <git stderr, truncated to 300 chars>` | the push was refused — reported, never retried with force |
| `BLOCKED  refused URL beginning with -` | the upstream URL looked like a git option and was refused outright |

## Parallel pushing (S10)

- `--jobs N` (default 8; 1 = sequential) bounds how many pushes run at once; each push is wrapped in `timeout -k 5`.
- `--push-timeout SEC` (default 120) is the per-upstream limit; the environment variable `HELIX_PUSH_TIMEOUT` sets the
  default for callers that cannot pass flags, and the flag overrides it. `release_all.sh`-style callers that do not pass
  `--push-timeout` get the default (120 s, or `HELIX_PUSH_TIMEOUT` when exported); raise it for slow upstreams.
- Every push that is not accepted and did not time out is retried ONCE, sequentially, after the wave with the same unforced
  refspec; a real refusal (pre-receive hook, non-fast-forward) fails again and stays `BLOCKED` (exit 1). A `TIMEOUT` points at
  `HELIX_PUSH_TIMEOUT` (release_all.sh's push step names it in its failure message). Total retry time is bounded by (rejected upstreams) x (push timeout + 5 s kill grace), because retries run one after another.
- Interrupting the tool (INT, TERM, HUP), during the wave AND during the retry phase (the retry runs as a background job under the same armed trap), terminates the running push jobs (by their recorded pids), removes the result
  directory and exits 130; nothing is claimed delivered, re-run to resume.
- `-k 5` (kill grace), the defaults 8 and 120 are network-bound constants, annotated `host-limit: constant`.

## Edge cases

- **A `DIVERGED` upstream is not pushed.** Only `BEHIND` is actionable by a fast-forward; anything else is a
  finding for a human decision, and pushing it would either fail or require a force that this script will not do.
- **An upstream that already carries the sha** is simply not listed — there is nothing to push.
- **A URL beginning with `-`** is refused before any `git push`, so a hostile `upstreams/*.sh` recipe cannot turn
  into an option-injection (`--upload-pack=...`).
- **No upstream declared** is exit 2 (`no upstream is declared`), not a green.
- **A sha that is not in the local repository** is exit 2 up front — you cannot push what you do not have; fetch
  it first.
- **The sha need not be the local branch tip.** A merged sha read from the platform is accepted as long as it
  exists locally, which is exactly the post-merge case.
- **A `BLOCKED` push forces the final exit to 1** even when the second parity pass would otherwise be 2 —
  a refusal outranks an indeterminate read.
- **URLs are redacted** in every printed line (`://user:pass@` → `://`), and in the git stderr echoed on
  `BLOCKED`.

## Internal behaviour

1. Clears repository-locating `GIT_*` variables and parses `--repo`, `--sha`, `--branch`, `--exempt`, `--apply`.
2. Validates the numeric options, requires both `--repo` and `--sha`, then proves the sha is a commit in that repository.
3. Runs `verify_upstream_parity.sh --repo … --branch … --sha …` with `VUP_RAW=1`, captures its output, redacts
   it, and prints it. If parity could not find any declared upstream, exits 2 immediately.
4. Reads `BEHIND` lines from that output and, for each: refuses a `-`-prefixed URL; in dry-run prints
   `WOULD-PUSH`; with `--apply` runs up to `--jobs` pushes at once, each `timeout -k 5 <limit> git -C <repo> push <url> <sha>:refs/heads/<branch>`, and prints `PUSHED`, `TIMEOUT` or
   `BLOCKED` (truncating git's message to 300 characters, redacted).
5. Dry run ends here, exiting with the first parity result.
6. With `--apply`, prints `-- read-back --` and re-runs `verify_upstream_parity.sh`; a `BLOCKED` or `TIMEOUT` push forces the
   final exit to 1.

## Related scripts

- `scripts/sync/verify_upstream_parity.sh` — the read-only classifier this delegates to, and the read-back.
- `scripts/sync/sync_all_upstreams.sh` / `sync_all_upstreams.py` — the broader engine that fetches and integrates
  many repositories; it never pushes, so the two do not overlap.
- `scripts/sync/verify_constitution_latest.sh` — the constitution-submodule freshness check.
- `upstreams/*.sh` — the recipes that declare upstreams to the parity check.
- `docs/scripts/verify_upstream_parity.md` — the verdict vocabulary used here.

## Last verified

2026-12-04 — `bash -n scripts/sync/push_all_upstreams.sh` → exit 0;
`bash scripts/sync/push_all_upstreams.sh --help` → exit 0 (prints the whole header, line 2 up to the `# Classification` line).

Dry-run behaviour a reader can repeat (writes nothing):

```bash
bash scripts/sync/push_all_upstreams.sh --repo . --sha "$(git rev-parse HEAD)"; echo "rc=$?"
```

Expected: the parity output for this repository, then either `WOULD-PUSH <url>` lines followed by
`DRY-RUN: nothing pushed (use --apply)`, or no `WOULD-PUSH` lines at all when every upstream already carries the
sha. Nothing is pushed in either case.
