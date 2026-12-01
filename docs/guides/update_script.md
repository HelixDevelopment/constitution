# update.sh user guide — rebase-based recursive update of the constitution and all its submodules

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-01 |
| Last modified | 2026-12-01T00:00:00Z |
| Status | draft (pending independent review) |
| Status summary | Task-oriented guide for `scripts/update.sh`: what it does, flags, exit codes, examples, conflict handling, recovery, FAQ, overlap with the other update tools. |
| Authority | Constitution §11.4.113 (no force, no push), §9.2 (no change lost), §11.4.287 (no recursive delete), §11.4.288 (own-org on main), §11.4.74 / §11.4.227 (reuse, no duplicate). The canonical text wins where this guide and the constitution disagree. |
| Scope | Universal (§11.4.17). |
| Issues | none |
| Issues summary | — |
| Fixed | revision 1: initial guide |
| Fixed summary | — |
| Continuation | — |

Related: [README](../../README.md) · [sync-upstreams guide](sync_upstreams_user_guide.md) · [installer user guide](installer_user_guide.md) · [tutorial 03 update](../tutorials/03_update_to_latest.md)

## What it does

`scripts/update.sh` brings a constitution checkout, and every submodule below it at every depth, up to the
latest upstream, **by rebasing**. Local commits are put back on top of what was fetched, uncommitted tracked
changes are stashed and re-applied, and a conflict never leaves a half-done repository: the rebase is aborted,
the repository is restored, and you get the exact files and commands. After a clean run nothing needs to be
committed or pushed, unless you had local work before.

It **never pushes**, never forces, never resets, never deletes a branch, and runs no network command other than
`git fetch` (and `git submodule update --init` for a submodule that is not checked out yet).

```mermaid
flowchart TD
  A[start: parse flags, take lock, open snapshot] --> B[repository R]
  B --> C{operation in progress,<br/>unmerged files or index.lock?}
  C -- yes --> S1[SKIPPED, nothing touched]
  C -- no --> D{own-org?}
  D -- third-party --> T[move to the commit the parent records<br/>UPDATED / UP-TO-DATE / SKIPPED]
  D -- own-org --> E[record HEAD in snapshot]
  E --> F[fetch remotes in order,<br/>first that answers and has the branch wins]
  F -- all fail --> X[FAILED: could not update, local state unchanged]
  F -- ok --> G{ahead / behind}
  G -- behind 0 --> U[UP-TO-DATE]
  G -- ahead 0 --> V[UPDATED: fast-forward]
  G -- both --> H[git rebase --autostash --rebase-merges]
  H -- ok --> W[REBASED, or CONFLICT if the stash re-apply conflicts]
  H -- conflict --> Y[git rebase --abort, verify restore<br/>CONFLICT + files + commands]
  S1 & T & U & V & W & Y & X --> N[next repository, depth first]
  N --> Z[summary, pointer report, post_update_hook if the constitution moved, exit code]
```

## Quick start

```bash
bash scripts/update.sh --dry-run          # plan from the refs already present, changes nothing
bash scripts/update.sh                    # update the constitution checkout this script lives in
# from a consuming project:
bash submodules/constitution/scripts/update.sh --root submodules/constitution
bash submodules/constitution/scripts/update.sh --root .          # the project itself and ALL its submodules
```

Output: one line per repository while it runs (`UPDATED`, `UP-TO-DATE`, `REBASED`, `CONFLICT`, `SKIPPED`,
`FAILED`), then a summary table, the parent gitlinks that now differ from what their parent records, conflict
instructions, and a `RESULT:` line with counts and elapsed time. Colour and icons appear on a terminal only
(`NO_COLOR=1` or `--no-color` turns them off).

## Policy per repository

| Repository | What happens |
|---|---|
| The `--root` repository | Treated as own-org. Rebased onto the upstream of its branch; a detached HEAD follows `main` (then `master`). |
| Own-org submodule (URL matches `--own-org` / `UPDATE_OWN_ORGS`) | Same: advances to latest upstream `main`, local commits rebased on top (§11.4.288). |
| Third-party submodule | Only moved to the commit the parent records (its pinned ref); never to upstream; local changes or commits are left alone (`SKIPPED`). |
| Submodule not checked out | Initialised at the recorded commit, then processed (`--no-init` skips it). |

Own-org default patterns: `vasic-digital helixdevelopment helixconstitution` (substring, case-insensitive, matched
against the `.gitmodules` URL and every remote URL of the checkout). Replace the list with `UPDATE_OWN_ORGS`, add to
it with `--own-org`.

## Flags

| Flag | Meaning |
|---|---|
| `--root DIR` | Repository to update. Default: the checkout that holds the script. Must be the top of a repository. |
| `--dry-run` | Print the plan from refs already present. No fetch, no lock, no snapshot, no change. Run `git fetch` yourself first if you want it to see new upstream commits. |
| `--no-fetch` | Do not contact any remote; use the remote-tracking refs already present, and do the update. |
| `--only PATH` | Only PATH (relative to the root) and the repositories below it. |
| `--timeout SEC` | Per-network-call timeout, default 60 (`UPDATE_TIMEOUT`). A timed-out remote counts as unreachable and the next remote is tried. |
| `--own-org PAT` | Extra own-org URL pattern (repeatable). |
| `--no-init` | Do not initialise submodules that are not checked out. |
| `--max-depth N` | Deepest submodule level visited, default 8. |
| `--no-hook` | Do not run `scripts/post_update_hook.sh`. |
| `--no-color`, `--quiet`, `--verbose` | Output control. `--quiet` prints problems and the `RESULT:` line only; `--verbose` also prints every git call (credentials removed). |
| `--restore FILE` | **Print** the commands that put every repository of a snapshot back. Nothing is run. |
| `--help` | The header of the script. |

Environment: `UPDATE_STATE_DIR` (default `${XDG_STATE_HOME:-~/.local/state}/constitution-update`), `UPDATE_BRANCH`
(default `main`), `UPDATE_TIMEOUT`, `UPDATE_OWN_ORGS`, `NO_COLOR`.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Every repository updated or already current (a documented `SKIPPED` does not fail the run). |
| 1 | At least one `FAILED` (all remotes unreachable, rebase could not start, …) and no conflict. |
| 2 | Usage error. |
| 3 | At least one `CONFLICT`. Takes precedence over 1. |
| 4 | Another update run holds the lock for this root. |
| 130 | Interrupted (INT / TERM / HUP). |

## Safety and fallbacks

- **Fetch order and fallback.** For each repository the remotes are tried in order: the branch's configured remote,
  then `origin`, then the rest alphabetically. The first remote that answers within `--timeout` and has the branch
  is used; a failure moves on to the next, and the progress line says `via <remote> after: <why the earlier ones failed>`.
  When every remote fails the repository is `FAILED` with "could not update, local state unchanged".
- **Dirty tree.** Tracked changes are stashed by `git rebase --autostash` and re-applied. Untracked files stay where they are.
- **Pre-update snapshot.** Before the first change of a repository its HEAD, branch and stash count are appended to
  `<state dir>/<UTC timestamp>-<pid>.jsonl` (mode 0600, directory 0700). `update.sh --restore FILE` prints the commands.
  A hard reset is never run automatically.
- **Lock.** One run per root at a time (`flock`, or an atomic `mkdir` lock with a liveness check where `flock` is missing). A
  second run exits 4 and changes nothing.
- **Interrupts.** INT/TERM/HUP never kill a git step in flight. The step finishes, nothing new starts, the summary is
  printed, the exit code is 130, the lock is released.
- **Skips.** A repository with a rebase / merge / cherry-pick / revert / bisect in progress, unmerged files or a held
  `index.lock` is `SKIPPED` and left exactly as it was.
- **Output hygiene.** URL credentials, `token=` style values and well-known token prefixes are removed from everything printed.
- **Host safety.** Sequential, one git process at a time, every network call bounded by `timeout`.
- **Post-update hook.** If the constitution checkout's HEAD moved and there was no conflict, `scripts/post_update_hook.sh` runs
  from the root (with `CONSTITUTION_JEV_HOOK=off` unless you set it). Its failure is a warning, never a failed update.

## Conflicts

Two kinds, both exit 3:

1. **Rebase conflict.** Your local commits do not apply on the new upstream. The rebase is aborted and the script checks
   that HEAD, the branch and the stash are exactly as before; the report names the conflicting files and prints:
   ```
   git -C <repo> fetch && git -C <repo> rebase --autostash <remote>/<branch>
   # fix the files, then: git add <files> && git rebase --continue
   # or give up: git rebase --abort
   ```
   If the automatic abort cannot fully restore, the status says so ("ABORT DID NOT FULLY RESTORE") with the pre-update
   HEAD; nothing is discarded.
2. **Stash conflict.** The rebase succeeded but your uncommitted changes conflict with the new upstream. Git keeps them
   safe in `git stash list` and leaves conflict markers in the files; the report lists the files and the two ways forward
   (resolve then `git stash drop`, or `git checkout -- <files> && git stash pop`).

Other repositories are still processed.

## The parent pointer

Updating an own-org submodule moves its checkout, so its parent shows the gitlink as modified. That is expected; the
script lists these pointers at the end and does **not** commit them. Commit the parent when you want to record the new
pointer.

## Recovery

```bash
update.sh --restore ~/.local/state/constitution-update/20261201T101500Z-4242.jsonl   # prints; run what you want
```

The printed `reset --hard` lines discard uncommitted work in that repository: read them first. Work that was stashed by the
run is in `git stash list` (`autostash` entries).

## Overlap with the other tools (audit, 2026-12-01)

| Tool | Contract | Relation to `update.sh` |
|---|---|---|
| `scripts/update_constitution.sh` | Consumer project updates its constitution submodule to the newest release tag or `main` by **fast-forward only**; refuses on local changes, unpushed commits or divergence; stages the gitlink; runs the hook. Pinned by 4 installer gates and `tests/install/test_updater.sh`. | Different contract (no rebase, no local work). **Kept unchanged**: forwarding it to `update.sh` would silently change its guarantees (§11.4.122). Use it to move a project to a release tag; use `update.sh` to follow upstream with local work. |
| `scripts/sync/sync_all_upstreams.sh` | Fetch every remote at every depth and report; `--apply` fast-forwards only, never rebases or writes a snapshot. | Complementary read/report engine (`--check`). `update.sh` shares its discovery idea but must rebase, so it has its own walker. |
| `scripts/setup.sh` | One-time hook wiring; optional `--sync-upstreams`. | Unrelated; does not update. |
| `scripts/install_constitution.sh` | First install, and its own update path. | Unrelated to the rebase flow. |
| `scripts/post_update_hook.sh` | Propagates new skills, hooks, MCP configs after a pull. | Called by `update.sh` after the constitution moved. |

## FAQ

**Does it push?** No, never. Push yourself with the project's sanctioned push path when you are ready.

**My submodule is on a detached HEAD.** That is the normal state. An own-org submodule is rebased onto upstream `main` and stays detached at the result.

**Why is the parent "modified" afterwards?** See "The parent pointer".

**Can I test what it would do?** `--dry-run` (no fetch). For a plan with fresh upstream state run `git fetch --all` and the script's dry-run, or just run it: every change is recoverable from the snapshot.

**A third-party submodule did not update.** By design it only follows the parent's pinned commit.

**The constitution has local commits that were never pushed.** They are rebased onto upstream `main` and stay local; push them with your normal procedure.

## Honest limits (UNCONFIRMED where stated)

- Tested with real git repositories in sandboxes and local file remotes; never run against the real remotes of this repository
  other than one read-only `--dry-run`. Behaviour over ssh/https remotes, credential helpers and very large trees is UNCONFIRMED.
- `git rebase --rebase-merges` can still fail on exotic local merge topologies; the failure is reported as `FAILED` or `CONFLICT` with state restored.
- After a stash conflict the working tree holds conflict markers by git's own design; the report says so.
- Untracked files are not stashed; a rebase that would overwrite one fails (`FAILED`, state unchanged).
- `--dry-run` does not fetch, so it only sees upstream commits you have already fetched.
- Tests: `bash tests/update/run_all.sh` (unit, scenarios, paired mutations).
