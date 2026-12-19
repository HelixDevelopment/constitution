# update.sh user guide — rebase-based recursive update of the constitution and all its submodules

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-12-01 |
| Last modified | 2026-12-03T21:55:00Z |
| Status | draft (pending independent review) |
| Status summary | R10 2026-12-19: the poppler `pdftotext` requirement and the exit-code difference to `update_constitution.sh` documented (review r2 P2-4/P2-6). Task-oriented guide for `scripts/update.sh`: what it does, flags, exit codes, examples, conflict handling, recovery, FAQ, overlap with the other update tools. |
| Authority | Constitution §11.4.113 (no force, no push), §9.2 (no change lost), §11.4.287 (no recursive delete), §11.4.288 (own-org on main), §11.4.74 / §11.4.227 (reuse, no duplicate). The canonical text wins where this guide and the constitution disagree. |
| Scope | Universal (§11.4.17). |
| Issues | none |
| Issues summary | — |
| Fixed | revision 9: review round 2 residuals closed (residual 1: the fail-closed branch of `hidden_edits()` for a `git ls-files -v` that FAILS is now exercised — `tests/update/scenarios.inc` `hidden_unreadable` forces the failure at both call sites and shows nothing is written, with its paired mutant; residual 2: a repository holding a hidden edit ends `SKIPPED` with exit 0 is a DECISION, now stated explicitly in the script's exit-code table and here — a run that completed and touched nothing is not a `FAILED`, and a caller needing per-repository state reads the progress line or the `RESULT` `skipped=` count — pinned by `hidden_edit(A)` and a docs-sync unit check); revision 8: independent review round 2, fix round 3 (an uncommitted edit to a file marked `assume-unchanged` is invisible to `git status`, `git diff` and `git stash create`, so it was overwritten while the run said "local changes kept": such an edit is now found by comparing the file with the index and the repository is `SKIPPED` before anything is written, and checked again at the start of the publish step; a `.gitmodules` that exists but cannot be read, and a submodule directory that cannot be searched, are `FAILED` instead of "no submodules" / "not checked out"; `git config -f` answering exit 1 with an error text is a failure, not "no such key"; a failed `rev-parse --git-path` read is `FAILED`, not a false "in progress" `SKIPPED`; the dry-run `merge-tree` check no longer writes into the real object store; `--restore` validates every snapshot field before printing a command; the guide no longer claims more than the code does); revision 7: review round 6 (a deciding git read that FAILS, as opposed to answering no, is never read as no: ahead/behind counts, the merge count, the old checkout's state, the walk's tree/URL reads, the re-check before the hook and every other decision read are tri-state and a failure refuses the step or reports FAILED; publish checks that the recorded pre-state is an ancestor of the result before the branch moves; the last-moment interrupt check also covers the hook; the failure sweep test makes each git call fail in turn and checks that no local commit, uncommitted edit or merge fixup is ever lost); revision 6: review round 5 (a signal after the last interrupt check and before a write no longer starts it: one final check right before each of the three writes, no command substitution between check and write, every deciding read through a signal-proof helper that fails closed on an empty answer; the snapshot line is validated before it is written; an old checkout that cannot be entered is no longer read as absent; the publish child keeps the run lock after a kill -9 of the script; the result file is complete or ignored; the state after each kill -9 is documented per step); revision 5: review round 4 (the publish step runs as one child in its own process group, so a TERM/HUP can no longer cut it; HEAD is re-checked after the branch move, after the switch and after the re-apply, and the reported range is the recorded result; a saved submodule git directory whose old checkout was removed is still checked, and an unreadable one is refused; a dry run applies the same init checks; a clean switch that fails half-way names the files it wrote; the stash check-then-drop limit is stated); revision 4: review round 3 (publish moves the branch before touching the work tree, truthful messages, re-check after the move; no init over a saved submodule directory holding unpushed work; directory replaced by a file with untracked contents is a CONFLICT; absolute TMPDIR, refused inside the repository; LFS limit stated); revision 3: review round 2 (verify-before-rewrite in a temporary worktree, process-group interrupt model, no nested init inside third-party, `--rebase-merges` in the advice, namespace own-org match, relative URLs, dry-run verification); revision 2: review round 1 (merge-commit safety, hook guard, detached HEAD, nested init policy, exact own-org match, signals, portability); revision 1: initial guide |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [What it does](#what-it-does)
- [Quick start](#quick-start)
- [Policy per repository](#policy-per-repository)
- [Flags](#flags)
- [Exit codes](#exit-codes)
- [Safety and fallbacks](#safety-and-fallbacks)
- [Conflicts](#conflicts)
- [The parent pointer](#the-parent-pointer)
- [Recovery](#recovery)
- [Overlap with the other tools (audit, 2026-12-01)](#overlap-with-the-other-tools-audit-2026-12-01)
- [FAQ](#faq)
- [Honest limits (UNCONFIRMED where stated)](#honest-limits-unconfirmed-where-stated)


Related: [README](../../README.md) · [sync-upstreams guide](sync_upstreams_user_guide.md) · [installer user guide](installer_user_guide.md) · [tutorial 03 update](../tutorials/03_update_to_latest.md)

## What it does

Requirement: poppler's `pdftotext` is a hard setup dependency (see the [setup guide](setup_script.md#setup-dependency-poppler-pdftotext)). When the constitution moved, `update.sh` runs `scripts/post_update_hook.sh`, which stops on a missing tool and prints the install line; `update.sh` shows that as a warning, keeps the update and still exits 0 (its contract: a failing hook never fails the fleet update). `update_constitution.sh` exits 1 in the same case. The two differ on purpose; whether `update.sh` should fail too is an open operator decision recorded in the setup guide.

`scripts/update.sh` brings a constitution checkout, and every submodule below it at every depth, up to the
latest upstream, **by rebasing**. Local commits are put back on top of what was fetched and uncommitted tracked changes
are kept. **Every rewrite is verified before your repository is touched**: the rebase (and the re-application of your
uncommitted changes) runs in a temporary linked worktree on a detached HEAD; only a result that rebased cleanly, keeps
the manual changes of local merge commits and takes your uncommitted changes without a conflict is published, and a
conflict leaves your branch, index, working tree and stash list exactly as they were. After a clean run nothing needs
to be pushed unless you had local work before; a parent whose submodule pointer moved shows the gitlink as modified (see
"The parent pointer": commit it only when the pointer is a pushed commit that is not older than the recorded one).

It **never pushes**, never forces, never deletes a branch, never undoes history and runs no network command other than
`git fetch` (and `git submodule update --init` for a submodule that is not checked out yet).

Publishing a verified result is one step that runs as a single background child in its **own process group**: a Ctrl-C,
`kill -TERM`/`-HUP` to the script's process group never reaches it or its git calls, so it is never stopped half-way; the
script records the signal, waits for the step to finish and then reports what the step did (`an interrupt arrived during
the publish step, which was completed first`), with exit 130. The step, in this order:

1. check that HEAD and your uncommitted changes (index and work tree, compared with what was verified) are unchanged;
2. save the uncommitted changes as a `git stash` entry;
3. move the branch with `git update-ref <branch> <result> <old>`, a compare-and-swap that is refused if anything else
   moved it meanwhile. This happens **before** the work tree is touched: when it is refused, the stash entry is dropped
   and your index and work tree are exactly as they were (a commit made by someone else meanwhile stays as it is). The
   report says either `HEAD moved during the update (now <sha>)` or `could not move HEAD: <reason>`, and in both cases
   `your index and work tree were not touched`;
3a. check that HEAD is still the result. Between the move and the switch, HEAD names the result while index and work tree
   still hold the old files; a commit made by another git command in that window records the OLD files on top of the
   update (it would undo it). That is reported (`another git command moved the branch right after the update moved
   it ...`, CONFLICT, exit 3) with both commit ids and `git log --stat -2` to inspect it, and the work tree is left as it
   is (old files plus your changes). The update cannot prevent such a commit, only detect it; do not commit in the same
   repository while the update runs. HEAD is checked again after the switch and after the re-apply; the range the report
   prints is the recorded result, never a re-read of HEAD;
4. check your uncommitted changes once more; if they changed (an editor saved a file), the branch is moved back and the
   run stops with `your files changed during the update`, your files as they are now;
5. reset the index and tracked files to the old commit (`git read-tree --reset -u <old>`; your changes are in the stash
   entry), then switch the work tree with `git read-tree -m -u <old> <result>`; if either fails, the branch is moved
   back (compare-and-swap) and your changes are restored from the stash entry and checked before it is dropped. A
   switch can fail half-way (e.g. a read-only directory) after writing some files: with uncommitted changes the restore
   check catches it (the entry is kept, CONFLICT); without, the work tree is compared with the old commit and every file
   the switch already wrote is named with the command to put it back (CONFLICT, exit 3), never "nothing changed";
6. re-apply the stash entry (`git stash apply --index`, so what was staged stays staged) and drop it.

Anything that cannot be put back is reported with where it is (the stash entry is kept and named). Honest limit: a tracked
file saved by another program in the instant between the check of step 4 and the reset of step 5 is not seen and is
overwritten by the reset (the version in the stash entry is re-applied instead). That window is short (its length was
not measured) and is not closed; do not run the update while an editor is saving into the same repository. A second
honest limit: the stash entry is dropped by checking that `refs/stash` is still this run's entry and then running
`git stash drop`, two git calls; a `git stash` run by another process between them would have ITS entry dropped instead
(it is then an unreachable commit that `git fsck --unreachable` finds until `git gc` prunes it). Git has no atomic
compare-and-delete for one stash entry. When another entry is already on top of this run's entry, the run's entry is
not dropped: it stays in `git stash list` and the result line says so ("a copy of your uncommitted changes stays in
'git stash list'").

```mermaid
flowchart TD
  A[start: parse flags, take lock] --> B[repository R]
  B --> C{operation in progress,<br/>unmerged files or index.lock?}
  C -- yes --> S1[SKIPPED, nothing touched]
  C -- no --> D{own-org?}
  D -- third-party --> T[move to the commit the parent records<br/>UPDATED / UP-TO-DATE / SKIPPED]
  D -- own-org --> F[fetch every remote, bounded, interruptible;<br/>the freshest remote with the branch wins]
  F -- all fail --> X[FAILED: could not update, local state unchanged]
  F -- ok --> G{ahead / behind}
  G -- behind 0 --> U[UP-TO-DATE]
  G -- rebase or dirty --> V[temporary worktree: rebase --rebase-merges,<br/>merge-tree check, stash apply check]
  G -- clean fast-forward --> P
  V -- conflict / stop --> Y[CONFLICT or FAILED, nothing changed,<br/>files + commands]
  V -- ok --> P[untracked-collision check, snapshot,<br/>publish: stash store, CAS update-ref, read-tree, stash apply]
  P --> W[UPDATED / REBASED]
  S1 & T & U & W & Y & X --> N[next repository, depth first]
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
`FAILED`, `INTERRUPTED`), then a summary table, the parent gitlinks that now differ from what their parent records, conflict
instructions, and a `RESULT:` line with counts and elapsed time. Colour and icons appear on a terminal only
(`NO_COLOR=1` or `--no-color` turns them off).

## Policy per repository

| Repository | What happens |
| --- | --- |
| The `--root` repository | Treated as own-org. Rebased onto the upstream of its branch; a detached HEAD follows `main` (then `master`). |
| Own-org submodule (declared URL names an own org, see below) | Same: advances to latest upstream `main`, local commits rebased on top (§11.4.288). |
| Third-party submodule | Only moved to the commit the parent records (its pinned ref); never to upstream; local changes or commits are left alone (`SKIPPED`). |
| Submodule not checked out | Initialised at the recorded commit, then processed (`--no-init` skips it). Nested ones follow the `helix-deps.yaml` policy below. If git still keeps a saved directory for it (`.git/modules/<name>`, e.g. upstream moved the submodule to a new path) and that directory holds commits on no remote and no branch, or its old checkout has uncommitted changes, it is **not** initialised: `SKIPPED` with the command to keep that work (`git --git-dir=<dir> branch keep-work HEAD`, or push it); the old checkout is named and left as it is. The saved directory is read even when its old checkout was removed (git is pointed at it with `--git-dir`); when its HEAD, its history or the old checkout's status cannot be read, it is **not** initialised either (fail closed). `--dry-run` applies the same checks and says whether the real run would initialise. After a successful init over a moved path, the old checkout is named as no longer used by git (remove it yourself after checking). |
| Detached HEAD | Local commits = those on **no** remote ref. A HEAD already on a remote ref is only fast-forwarded; one that sits on another remote branch but not on the target is `SKIPPED` (it would be rebased into copies of pushed commits). |

**Which repositories are own-org.** The *declared* URL in `.gitmodules` is parsed (scp-like, `ssh://`, `https://`,
`file://`, with or without port and `.git`); a relative URL (`../x.git`, `./x`) is first resolved against the parent's
remote, as git does. A pattern without a slash must equal an **org (namespace) segment**: any path segment except the last,
which is the repository name. The default patterns `vasic-digital helixdevelopment helix helixconstitution` therefore match
`vasic-digital/x` and `ssh://git.m3w.org:2222/Helix/constitution.git`, but **not** `notvasic-digital/x`,
`someone/helixdevelopment-notes`, `someone/helix` or `helix-editor/helix`. A pattern with a slash (`org/repo`) must equal a
run of whole segments. The remotes of the checkout are *not* consulted, so a fork remote added to a third-party checkout
does not turn it into an own-org repository. A dependency marked `third_party: true` in the parent's `helix-deps.yaml` is
third-party whatever its URL says. Replace the pattern list with `UPDATE_OWN_ORGS`, add to it with `--own-org`.

**Nested submodule initialisation (canon §11.4.28(C), §11.4.31).** A submodule nested **inside a third-party submodule** is
never initialised (`SKIPPED`, "nested inside third-party"). When the parent has a `helix-deps.yaml`, an entry with
`third_party: true` is not initialised, and below an entry with `recursive_init: false` the nested submodules one level
down are not initialised either; each is reported `SKIPPED` with the reason. `--init-third-party` initialises them anyway.
A submodule that is already checked out is always processed.

## Flags

| Flag | Meaning |
| --- | --- |
| `--root DIR` | Repository to update. Default: the checkout that holds the script. Must be the top of a repository. |
| `--dry-run` | Print the plan from refs already present. No fetch, no lock, no snapshot, no change. A rebase or a dirty tree is verified in a temporary worktree whose new objects go to a temporary object directory (no object is written to your repository, not even by the `merge-tree` check of a local merge commit; hooks and rerere are off), so `WOULD-REBASE` / `WOULD-UPDATE` means the real run would succeed on the same refs. Run `git fetch` yourself first if you want it to see new upstream commits. |
| `--no-fetch` | Do not contact any remote; use the remote-tracking refs already present, and do the update. |
| `--only PATH` | Only PATH (relative to the root) and the repositories below it. |
| `--timeout SEC` | Per-network-call timeout, default 60 (`UPDATE_TIMEOUT`). A timed-out remote counts as unreachable; the others are still used. |
| `--own-org PAT` | Extra own-org URL pattern (repeatable). |
| `--no-init` | Do not initialise submodules that are not checked out. |
| `--init-third-party` | Also initialise third-party / `recursive_init: false` nested submodules that `helix-deps.yaml` says not to. |
| `--max-depth N` | Deepest submodule level visited, default 8. |
| `--no-hook` | Do not run `scripts/post_update_hook.sh`. |
| `--no-color`, `--quiet`, `--verbose` | Output control. `--quiet` prints problems and the `RESULT:` line only; `--verbose` also prints every git call (credentials removed). |
| `--restore FILE` | **Print** the commands that put every repository of a snapshot back. Nothing is run. A snapshot entry is printed only when its path is non-empty, its head is a full hexadecimal commit id and its branch does not start with `-`; any other line is reported and skipped. |
| `--help` | The header of the script. |

Environment: `UPDATE_STATE_DIR` (default `${XDG_STATE_HOME:-~/.local/state}/constitution-update`; a directory you name
is used with the permissions it has, the default one is created mode 0700), `UPDATE_BRANCH`
(default `main`), `UPDATE_TIMEOUT`, `UPDATE_OWN_ORGS`, `NO_COLOR`. Git variables that would point the run at another
repository or inject configuration (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_CONFIG`, `GIT_CONFIG_PARAMETERS`,
`GIT_CONFIG_COUNT`/`GIT_CONFIG_KEY_*`/`GIT_CONFIG_VALUE_*`, …) are cleared at start.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every repository updated or already current. **A `SKIPPED` does not fail the run**: an operation in progress, unmerged files, a held `index.lock`, a detached HEAD that would need a rebase, a third-party pin left where it is, a submodule left uninitialised, or — this is deliberate (review round 2, residual 2) — **an uncommitted edit to a file marked `assume-unchanged`**. In every one of those cases the run itself completed and that repository was **not touched**, and nothing was claimed to have been kept that was not kept. `exit 1` stays reserved for `FAILED`, a step the script could not decide or complete, so `exit 0` answers "did the run complete", **not** "is everything current": a caller that must know whether a *specific* repository is current reads its progress line or the `RESULT` counts (`skipped=`), never the exit code. |
| 1 | At least one `FAILED` (all remotes unreachable, rebase could not start, a git read that decides the step failed, …) and no conflict. |
| 2 | Usage error. |
| 3 | At least one `CONFLICT`. Takes precedence over 1. |
| 4 | Another update run holds the lock for this root. |
| 130 | Interrupted (INT / TERM / HUP); see "Interrupts". |

## Safety and fallbacks

- **Fetch and the freshest remote.** For each repository every remote is fetched (the branch's configured remote, then
  `origin`, then the rest alphabetically), each bounded by `--timeout`. The candidates are compared and the **freshest**
  wins: a remote whose branch is a descendant of the others ("mirror is ahead of origin, using mirror"). Remotes that
  diverge are reported and the preferred one is used. A remote that fails only matters when no remote answers; the progress
  line then says `via <remote> after: <why the earlier ones failed>`, and when every remote fails the repository is `FAILED`
  with "could not update, local state unchanged".
- **ssh.** The built-in non-interactive ssh options (`BatchMode`, `ConnectTimeout=10`) are used only when you configured
  nothing; `GIT_SSH_COMMAND`, `GIT_SSH` and `core.sshCommand` are honoured as they are.
- **Time bound.** `timeout`, else `gtimeout` (coreutils on macOS) bounds every network call. Without both, a built-in
  watchdog is used and the script says so on start: it kills the git it started after `--timeout` seconds, but a helper
  process git started (an `ext::` transport, an ssh ControlMaster) may outlive it.
- **Dirty tree.** Tracked changes are recorded with `git stash create`, verified to re-apply on the result in the temporary
  worktree, then saved as a stash entry, re-applied and dropped when the result is published. Untracked files stay where they
  are; an update that would overwrite one is a `CONFLICT` ("untracked files would be overwritten"), nothing changed.
- **Pre-update snapshot.** Before the first change of a repository its HEAD, branch and stash count are appended to
  `<state dir>/<UTC timestamp>-<pid>.jsonl` (mode 0600). The file is created only when the first change is made, so a run
  that changes nothing or is refused by the lock leaves none; if it cannot be written, that repository is `FAILED` and
  nothing is changed. `update.sh --restore FILE` prints the commands.
  A hard reset is never run automatically.
- **Lock.** One run per root at a time (`flock`, or an atomic `mkdir` lock with a liveness check where `flock` is missing: a
  lock whose pid is dead, or an empty lock directory older than a minute, is reclaimed). A second run exits 4 and changes
  nothing. Git children never inherit the lock descriptor, so a process a hook leaves behind cannot keep the lock. This lock is
  **not** shared with `scripts/update_constitution.sh`: do not run the two on the same project at the same time.
- **Interrupts.** Every git process runs in its own process group, so a Ctrl-C (SIGINT to the terminal's process group),
  TERM or HUP reaches this script only. Its trap records the interrupt and the script decides: a fetch or the verification
  in the temporary worktree is stopped (SIGTERM to that step's process group), the temporary worktree is removed, the
  repository is reported `INTERRUPTED ... nothing changed`, nothing new starts, the summary says `RESULT: INTERRUPTED`, the
  exit code is 130 and the lock is released. The publishing step, `git submodule update --init` and a third-party pin
  move each run in a child in its own process group that the signal never reaches; they finish first and their outcome
  is reported as it is. Because the user's repository is only written in those steps, an interrupt never leaves a rebase
  in progress in it. Nothing starts after an interrupt: the three writes (publish, third-party pin move, init) are each
  preceded by one last check of the interrupt flag with nothing between the check and the write (a test fails when a
  command substitution or backtick is put there), and every read that decides a write runs through a helper that a
  signal cannot cut (`gv` / `cap`: a signal-ignoring subshell writing to a file in the run's private directory, read back
  with the `read` builtin), so a signal can no longer turn an answer into an empty string. The safety snapshot line is
  built and checked (non-empty repository and path, a full hexadecimal HEAD, a numeric stash count) before the check; a
  line that is not valid is `FAILED ... nothing changed`, never written. An answer that cannot be had (an unreadable
  saved git directory, an old checkout that exists but cannot be entered, an unreadable config or HEAD) is a reason NOT
  to initialise, never read as "nothing there".
  The same holds for every read that decides anything, not only the ones before a write: git answers a question with 0
  (yes), 1 (no) or an error. The error is usually exit 128 (a lock, a damaged object), but not always: `git config -f
  .gitmodules` exits **1**, its "no such key" code, with a warning on stderr when the file cannot be read, and a shell
  file test (`[ -e ]`) is false on a permission error just as it is for a missing file. An error is never read as
  "no"/"zero"/"absent": an ahead or behind count that cannot be read is not 0 (the repository is not reported UPDATED
  over local commits), a merge count that cannot be read does not skip the merge-commit check, an old checkout whose
  parent cannot be searched is not "absent", a `.gitmodules` that exists but cannot be read (or is a dangling link or a
  directory) and a submodule directory that cannot be searched are `FAILED` (exit 1), never "no submodules" or "not
  checked out", and a `git rev-parse --git-path` that fails is `FAILED`, never "a rebase is in progress". Two things
  are not covered, and say so: git's own configuration (`branch.*`, `remote.*`, `core.*`) is read with exit 1 meaning
  "no such key" and an unreadable repository config makes the earlier reads fail first (UNCONFIRMED for every single
  call); the failure tests inject exit 128 at every git call and exit 1 with an error text at every `.gitmodules` read, and
  make a directory and a `.gitmodules` unreadable, not every possible failure of every read.
  **Edits git cannot see.** `git status`, `git diff` and `git stash create` honour the `assume-unchanged` bit
  (`git update-index --assume-unchanged`), so an uncommitted edit to such a file is in no stash entry and no check this
  script makes can see it; clearing or switching the work tree would overwrite it while the run said "local changes
  kept". Before the first write (and again when the publish step starts, and before a third-party checkout) every file
  that carries that bit is compared with the index (`git hash-object` applies the file's clean filters; a symbolic
  link by its target text; a deleted file counts); when one differs the repository is `SKIPPED`, naming the file, with
  nothing changed (also in `--dry-run`) and **the run still exits 0** — a `SKIPPED` repository was not touched and nothing
  was claimed kept, so it is not a `FAILED`; read the progress line or the `RESULT` `skipped=` count to see it (see
  "Exit codes"). When `git ls-files -v`, the listing the comparison starts from, itself **fails**, the answer is "cannot
  tell", never "no hidden edits": the repository is `FAILED` and nothing is written (both at the check before the first
  write and at the publish step). A repository that needs no update is not refused. Not covered: a changed mode
  bit alone, `skip-worktree` files (git leaves those alone), and the fsmonitor-valid bit (this script runs git with
  `core.fsmonitor=false`, which clears it); a file edited after the publish-step check and before the reset is the
  same few-millisecond window as the other "Not closed" cases.
  Before the branch moves, publish checks (`merge-base --is-ancestor`) that the commit it started from is an ancestor of
  the verified result; if that cannot be shown it refuses and nothing changes. The per-read classification is in
  `tests/update/READS.md`.
  Not covered: a signal sent to that child's own process group, and `kill -9`. What a `kill -9` leaves, by where it lands:
  - of the **script** while the publish step runs: only the script dies; the step is a child that keeps the run lock's
    file descriptor open, so it completes and a second run is refused (exit 4) until it has ended. This holds for the
    `flock` lock only: without `flock` (the `mkdir` lock) a dead pid frees the lock at once, and a `git submodule update
    --init` or third-party checkout in progress does not keep the lock either (UNCONFIRMED beyond the tests). The
    temporary worktree (`update-sh-wt.*`) and the run's private directory `${TMPDIR:-/tmp}/update-sh-run.<pid>.*` stay;
    the next run that holds the lock removes the private directories of dead pids, and `git worktree prune` removes
    the record of a left worktree once its directory is deleted (the directory itself is not removed automatically).
  - of the **publishing child** itself (reported `CONFLICT ... ended without reporting`; nothing is deleted):
    (a) before the branch moved: nothing changed, at most a stash entry exists that is a copy of your changes;
    (b) after the move, before your changes were cleared: HEAD is the result, index and work tree still hold the OLD
    files (`git status` shows the update reverted as staged changes), your changes are in the tree and in the stash;
    (c) after your changes were cleared (during the switch, or between the switch and the re-apply): HEAD is the
    result, the work tree holds the new files wholly or partly and your uncommitted changes are NOT in it: they live
    only in `git stash list` (`stash@{0}`, "update.sh: autostash before updating to ..."); run `git stash pop` after
    checking `git status`; (d) after the re-apply, before the drop: your changes are in the tree and a copy stays in
    the stash. With no uncommitted changes (a) and (c) mean the same without a stash. To go back to the old commit run
    the command `update.sh --restore <snapshot>` prints (its `reset --hard` discards uncommitted work), then `git stash pop`.
    The result file the child writes is renamed into place only when complete and ends with a marker line; a missing,
    truncated or marker-less file is "ended without reporting", never a success.
- **Skips.** A repository with a rebase / merge / cherry-pick / revert / bisect in progress, unmerged files, a held
  `index.lock` or an uncommitted edit to an `assume-unchanged` file (when it needs an update) is `SKIPPED` and left
  exactly as it was, and the run still exits 0 (nothing there was touched and nothing was claimed kept; `exit 1` is for
  `FAILED` — see "Exit codes"). If git cannot say whether an operation is in progress or the lock is held, or cannot read
  the list of `assume-unchanged` files, that is `FAILED`.
- **Output hygiene.** URL credentials, `token=` style values and well-known token prefixes are removed from everything printed.
- **Host safety.** Sequential, one git process at a time, every network call bounded (see "Time bound").
- **Post-update hook.** If the constitution checkout's HEAD moved and **no conflict was reported anywhere**,
  `scripts/post_update_hook.sh` runs from the root with `CONSTITUTION_JEV_HOOK=off` unless you set it (with a conflict the
  script says it did not run). `CONST_DIR` and `PROJECT_ROOT` are set from the resolved paths, never inherited from your
  shell (`PROJECT_ROOT` is unset when the root is the constitution itself), and a hook that declares
  `# HELIX_HOOK_CAPABILITIES: project-root` also gets `--project-root <root>`. Its failure is a warning, never a failed update.

## Conflicts

All of these are exit 3, and in every case **nothing was changed** unless the text says otherwise:

1. **Rebase conflict.** Your local commits do not apply on the new upstream (found in the temporary worktree). The report
   names the conflicting files and prints:
   ```
   git -C <repo> fetch && git -C <repo> rebase --autostash --rebase-merges <remote>/<branch>
   # fix the files, then: git add <files> && git rebase --continue
   # or give up: git rebase --abort
   ```
   `--rebase-merges` keeps your local merge commits (a plain `rebase` would flatten them). A rebase that stops without a
   conflicting file (for example commit signing fails) is `FAILED` with git's own error line, not a conflict.
2. **Uncommitted changes conflict.** The update itself is fine but your uncommitted changes would conflict with it. The
   report lists the files and prints `git -C <repo> stash`, then re-run the update, then `git -C <repo> stash pop` (and
   resolve the files). If the uncommitted changes conflict only when they are re-applied *after* publishing (they changed
   between the check and the publish step), the update is kept, the changes stay in `git stash list` and the files hold
   conflict markers; the report says so.
3. **Manual changes in a local merge commit.** `git rebase --rebase-merges` re-creates a local merge commit by merging
   again, which silently drops any manual change made inside it. When your local commits contain merge commits, the
   rebased tree is compared with a plain merge of both sides (`git merge-tree --write-tree`); a difference is reported as
   `CONFLICT` with `git merge --no-ff <remote>/<branch>` as the safe way to bring upstream in. With a git older than 2.38
   (no `merge-tree --write-tree`) such a repository is `SKIPPED` with the same advice.
4. **Untracked files in the way.** The update would create a file where an untracked file (or an untracked file standing
   where a directory must go) exists, or would replace a directory with a file while that directory still holds
   untracked or ignored files; the paths are listed. Move them away (or commit them) and run again.

If publishing a verified result fails after your uncommitted changes were set aside and they cannot be put back, the
status says so: they are safe in `git stash list`.

Other repositories are still processed.

## The parent pointer

Updating an own-org submodule moves its checkout, so its parent shows the gitlink as modified. That is expected; the
script lists these pointers at the end and does **not** commit them. Record a pointer in the parent only when it is a
**pushed** commit that is **not older** than the recorded one: the list marks pointers that are older or diverged
(`<-- OLDER` / `<-- DIVERGED`, for example a third-party checkout left behind because of local changes) and those whose
commit is `not on any remote` yet, so you do not record a pin that nobody else can fetch.

## Recovery

```bash
update.sh --restore ~/.local/state/constitution-update/20261201T101500Z-4242.jsonl   # prints; run what you want
```

The printed `reset --hard` lines discard uncommitted work in that repository: read them first. Uncommitted work the run
set aside and could not put back is in `git stash list` (`update.sh: autostash` entries).

## Overlap with the other tools (audit, 2026-12-01)

| Tool | Contract | Relation to `update.sh` |
| --- | --- | --- |
| `scripts/update_constitution.sh` | Consumer project updates its constitution submodule to the newest release tag or `main` by **fast-forward only**; refuses on local changes, unpushed commits or divergence; stages the gitlink; runs the hook. Pinned by 4 installer gates and `tests/install/test_updater.sh`. | Different contract (no rebase, no local work). **Kept unchanged**: forwarding it to `update.sh` would silently change its guarantees (§11.4.122). Use it to move a project to a release tag; use `update.sh` to follow upstream with local work. **The two must not run on the same project at the same time**: they use different locks (`update_constitution.sh` locks `<git dir>/helix-constitution-install.lock`, `update.sh` a file in its state directory). |
| `scripts/sync/sync_all_upstreams.sh` | Fetch every remote at every depth and report; `--apply` fast-forwards only, never rebases or writes a snapshot. | Complementary read/report engine (`--check`). `update.sh` shares its discovery idea but must rebase, so it has its own walker. |
| `scripts/setup.sh` | One-time hook wiring; optional `--sync-upstreams`. | Unrelated; does not update. |
| `scripts/install_constitution.sh` | First install, and its own update path. | Unrelated to the rebase flow. |
| `scripts/post_update_hook.sh` | Propagates new skills, hooks, MCP configs after a pull. | Called by `update.sh` after the constitution moved. |

## FAQ

**Does it push?** No, never. Push yourself with the project's sanctioned push path when you are ready.

**My submodule is on a detached HEAD.** That is the normal state. An own-org submodule is rebased onto upstream `main` and stays detached at the result.

**Why is the parent "modified" afterwards?** See "The parent pointer".

**Can I test what it would do?** `--dry-run` (no fetch). For a plan with fresh upstream state run `git fetch --all` and the script's dry-run. A run's changes are described by the snapshot (it records each repository's HEAD before the first change); `--restore` prints the commands, it does not run them, and a rebased history can only be put back by resetting, which discards what was rebased on top, so read the printed lines first.

**A third-party submodule did not update.** By design it only follows the parent's pinned commit.

**The constitution has local commits that were never pushed.** They are rebased onto upstream `main` and stay local; push them with your normal procedure.

## Honest limits (UNCONFIRMED where stated)

- Tested with real git repositories in sandboxes and local file remotes; never run against the real remotes of this repository
  other than one read-only `--dry-run`. Behaviour over ssh/https remotes, credential helpers and very large trees is UNCONFIRMED.
- `git rebase --rebase-merges` can still fail on exotic local merge topologies; the failure is reported as `FAILED` or `CONFLICT` and nothing is changed. The merge-commit check needs git 2.38 or newer; older gits skip such repositories (see "Conflicts", kind 3).
- Portability: the script avoids bash 4 features and GNU-only sed, and needs `git`, `awk`, `sed`, `cksum`, `find`, `mktemp`, `date`, `ps`. UNCONFIRMED: it was run on Linux with bash 5 and GNU tools only, not on bash 3.2 / macOS / BSD userland.
- `UPDATE_ASSUME_NO_MERGE_TREE=1` makes the script behave as on a git without `merge-tree --write-tree` (used by the tests; do not set it otherwise).
- Git hooks of the repository (`post-checkout`, `post-rewrite`, `reference-transaction`, …) run in the temporary worktree during the check, as they would in a normal rebase; in `--dry-run` hooks are switched off.
- Because git runs in its own process group, it cannot read from the terminal: an ssh key passphrase prompt or a commit-signing pinentry on the terminal cannot be answered (use an agent; a signing failure is reported `FAILED`).
- SIGINT, SIGTERM and SIGHUP delivered to the process group (as a terminal does) are covered by tests; a hang-up of a real terminal was not tested and stays UNCONFIRMED.
- `recursive_init: false` applies one level down only; deeper submodules follow their own parent's manifest.
- A `kill -9` of the script can leave a temporary worktree directory (`update-sh-wt.*`) under `$TMPDIR` (it is not removed automatically) and a private run directory (removed by the next locked run); a `kill -9` of the publishing child can leave the branch moved with the old index or your changes only in the stash (see "Interrupts" for the state by step and how to go back).
- A `kill` aimed at the publishing child's own process group is not ignored by git (git installs its own handlers); only signals to the script's process group are covered.
- `TMPDIR` is made absolute at start; a `TMPDIR` that is not a directory, or that lies inside the repository being updated, is refused (exit 2).
- Git LFS: the check in the temporary worktree runs with `GIT_LFS_SKIP_SMUDGE=1`, but the publish step (`read-tree -m -u`, `stash apply`) runs your configured filters, so a git-lfs smudge filter may download content then. It is not switched off there, because that would leave LFS pointer files in your work tree. UNCONFIRMED: not tested with a repository that uses git-lfs.
- `--dry-run` does not fetch, so it only sees upstream commits you have already fetched.
- Tests: `bash tests/update/run_all.sh` (unit, scenarios, paired mutations).
