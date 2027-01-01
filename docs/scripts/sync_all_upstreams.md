# sync_all_upstreams.sh / sync_all_upstreams.py

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-04 |
| Last modified | 2026-12-19T15:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Safety properties (what it will not do)](#safety-properties-what-it-will-not-do)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Outputs and evidence](#outputs-and-evidence)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Two files, one tool. This guide covers **both**, because they share a basename and are never used apart:

- `scripts/sync/sync_all_upstreams.sh` — a **thin wrapper**. It clears the `GIT_*` variables and does
  `exec python3 -I -B "$HERE/sync_all_upstreams.py" "$@"`. It contains no logic; every behaviour below belongs to
  the engine. `-I` means isolated mode (no `PYTHONPATH`, no user site), `-B` means no `.pyc` files.
- `scripts/sync/sync_all_upstreams.py` — the **engine**. ~2.8k lines, Python 3 **standard library only**.

It fetches every remote of a project and of every initialised submodule at every depth, reports
ahead / behind / diverged / unreachable state and the pin state of every submodule, and — **only with `--apply`**
— integrates by **fast-forward**.

The design is built around never mistaking "I could not tell" for "clean". Every git call is a *typed answer*: a
call site declares which exit statuses count as an answer, and anything else (a signal, a timeout, the run
deadline, an undeclared status including 128, unparsable output) is **NO ANSWER**. The engine then concludes
nothing about that repository, never changes it, and reports `BLIND` (exit 6) or `INCONCLUSIVE` (exit 5).

## Safety properties (what it will not do)

- **Never pushes, commits, forces, resets, rebases or deletes.** The only writes are `merge --ff-only`,
  `checkout --detach` and `add --`. A gate (`CM-SYNC-UPSTREAMS-FF-ONLY`) proves from the AST that
  `proc_run_git()` is the only spawn point and `proc_kill_group()` the only signal sender.
- **One guarded writer.** `write_git()` is the only write path; before each write it re-reads tree status (must
  answer and be clean), re-checks for an operation in progress, and checks that no ignored file would be
  overwritten.
- **Fetch is engine-owned**: explicit refspec into `refs/remotes/<remote>/*`, `--refmap=`, `--no-prune
  --no-prune-tags --no-tags --no-auto-gc`. A fetch never creates, moves or deletes a local branch or tag (tags
  only with `--tags`, and then only new ones, never forced).
- **`SAFE_CONFIG`** (`core.hooksPath=/dev/null`, `core.fsmonitor=false`, …) means no hook, fsmonitor or
  auto-maintenance runs, whatever the repository's own config says.
- **Fetched code is never run.**
- **A failed write is attributed from its own evidence.** When `merge --ff-only`, `checkout --detach` or `add --`
  ends in an error, the engine compares HEAD and the index with their pre-write state; unchanged, it also reads
  `git status` and `git ls-tree -r -z` of the write's target, so a tracked path that holds byte-for-byte the
  target tree's content is reported `write-left-changes:<op>` (FAILED, marker kept) rather than read as settled
  (CON-537). Untracked and deleted paths are compared too, through `git cat-file --filters` (eol, smudge, ident); a
  prefix of the target is a partial write and is blamed. Content equal to none of these is a user's edit and stays
  settled; what cannot be decided is not settled. Names are compared as exact bytes; case folding, a changed `.gitattributes`, a configured smudge or process filter, an `autocrlf` or `eol` that converts, and an undecodable listing are not decided (blamed); an assume-unchanged or skip-worktree path, and an ignored file the target adds (`git status` cannot show them), is judged by ONE rule (`hidden_path_verdict`: its state now, its index and target entries, its state before the write, so a removal, a half-written or rendered content, and a mode or type change by the write are the write's, and a user's edit or a path the write never reached is not), and the next run asks the same function the same question on the marker's recorded target and recorded pre-write state, so the two decisions cannot differ. A marker whose target object is absent from the repository is compared like one whose target cannot be read (no hidden path: nothing to decide; a hidden path: kept, note `write-marker-kept:target-object-absent:<id>`; one extra `git rev-parse --verify -q <id>^{commit}`). Cost: one extra `git status`, one `git ls-tree` on every failed write whose status read is clean, one `git ls-files -v -z` (plus one right before every merge or checkout), up to two `git config` reads and up to 64 `git cat-file` calls; on the next run the same reads plus one `git ls-files -s -z` for every earlier-write marker whose status is clean, also one that is then cleared ([inventory](../findings/con537_settle_decision_inventory.md)).
- **No terminal prompt and no askpass program** (`GIT_ASKPASS` and `core.askPass` emptied, no terminal). A
  credential helper or an ssh program *you* configured still runs — that is your configuration, not the engine's.

## Prerequisites

- `python3` (3.8+; standard library only), `git`.
- A git work tree for `--root` (default: the git top level of the current directory).
- For `--out`: a directory **outside** the project work tree (it holds the report).
- Network reachability for `--check` / `--apply` (not for `--dry-run` or `--no-fetch`).
- `--jobs` defaults to a derived value; `--timeout` (default 120 s) applies to each network git call and
  `--deadline` (default 1800 s) to the whole run — neither ends a write already in flight, which has its own
  `--write-timeout` (default 3600 s).

## Usage examples

```bash
# fetch everything and report; change nothing else (exit 3 when updates are available)
bash scripts/sync/sync_all_upstreams.sh --check --root .

# fully offline: no fetch, report from the refs already present
bash scripts/sync/sync_all_upstreams.sh --dry-run --root .

# fetch, then fast-forward repositories checked out on main; clean submodules follow their new gitlink
bash scripts/sync/sync_all_upstreams.sh --apply --root .

# also move own-org submodule pins to upstream main and STAGE them in the parent (never commits)
bash scripts/sync/sync_all_upstreams.sh --apply --root . --advance-pins

# ask on /dev/tty before fetching and before every change
bash scripts/sync/sync_all_upstreams.sh --apply --interactive --root .

# change nothing and stay quiet (the post-update-hook shape)
bash scripts/sync/sync_all_upstreams.sh --check --no-fetch --non-interactive --quiet --root .

# evidence into a chosen directory with a named run
bash scripts/sync/sync_all_upstreams.sh --apply --root . --out /tmp/sync-evidence --run-id r42

# offline read of only the root, treating both orgs as own
bash scripts/sync/sync_all_upstreams.sh --dry-run --root . \
  --own-org vasic-digital --own-org HelixDevelopment
```

Mode flags (mutually exclusive in intent): `--check`, `--dry-run`, `--apply`.
Other flags: `--root`, `--branch` (default `main`), `--no-fetch`, `--tags`, `--advance-pins`,
`--advance-third-party`, `--strict-pins`, `--own-org` (repeatable), `--jobs`, `--timeout`, `--deadline`,
`--write-timeout`, `--max-depth` (default 32), `--out`, `--run-id`, `--quiet`, `--interactive`,
`--non-interactive` (default).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | current / applied successfully |
| `1` | an integration step failed |
| `2` | usage error |
| `3` | updates available (`--check`, `--dry-run`; after `--apply`: something is still behind — a pin without `--advance-pins`, or a declined prompt) |
| `4` | attention needed: diverged, unreachable, dirty tree, operation in progress, pin not on main / unfetchable, root not on main, an ignored file in the way, a parent gitlink modified, upstream branch gone |
| `5` | `INCONCLUSIVE` — a git call gave no answer **in time**; nothing about that repository is concluded |
| `6` | `BLIND` — the control needle failed, or a call answered nothing for a reason other than time; the tree could not be inspected |
| `7` | `LOCKED` — another run holds the lock of this tree or of any repository in it; nothing was fetched or changed |
| `8` | `INTERRUPTED` — SIGINT / SIGTERM / SIGHUP; the write in flight finishes, nothing new starts, the report records what moved |

## Outputs and evidence

- `<out>/sync_report.json` — schema `helix.sync_upstreams/1`.
- `<out>/sync_report.tsv` — the same facts, flat.
- stdout ends with `REPORT_JSON=`, `CANONICAL_SHA256=` and `RESULT:`. **`CANONICAL_SHA256` is identical for
  identical repository states**, which is what makes the report comparable between runs.

## Edge cases

- **A dirty tree, an in-progress operation, or an `index.lock`** blocks **that repository only**; the run
  continues elsewhere and reports exit 4.
- **One run per repository**, enforced with kernel locks — so there is no stale lock file to reap by hand.
- **A diverged or unreachable upstream** is a finding (exit 4), never something the engine "fixes" by forcing.
- **A write interrupted by a signal completes** rather than being killed; only the write's own limit ends it, and
  a SIGTERM is preferred over SIGKILL (git removes its own lock files on SIGTERM). A write-in-progress marker
  (`helix-sync-upstreams.write-in-progress`) is written into the git dir before each write, so a marker found
  later proves an earlier write did not end normally — and what a repository shows is then attributed to that
  write instead of being trusted blindly.
- **A malformed or oversized git answer** (`OUT_CAP` = 128 MiB stdout, `ERR_TAIL` = 64 KiB stderr) is NO ANSWER,
  never truncated-and-trusted.
- **A ref name is resolved only by exact match** (`resolve_ref_exact`), because `rev-parse refs/remotes/<r>/<b>`
  falls back to `refs/tags/<name>` and `refs/heads/<name>` when the exact ref is absent — a fallback that would
  silently answer about the wrong ref.
- **A symbolic ref at the upstream name** (for example `refs/remotes/origin/main` pointing at a local branch) is
  reported `symbolic` and is never accepted as an upstream answer, so a local-only commit cannot masquerade as
  "current".
- **Honest boundary:** a clean/smudge filter or diff driver *you* configured still runs when git writes or
  compares files. The engine deliberately does **not** disable filters, because that would break LFS-style
  repositories.
- **URLs are logged without userinfo**, token-shaped strings are replaced, git stderr is redacted, and the whole
  report is redacted again before it is written.

## Internal behaviour

1. The wrapper clears repository-locating `GIT_*` variables and `exec`s the engine under `python3 -I -B`.
2. The engine pops the same `GIT_*` variables from `os.environ` (a belt-and-braces repeat, checked by
   `scripts/validation/git_env_class_census.py`).
3. It parses arguments, resolves the root to its git top level, discovers submodules to `--max-depth`, and
   acquires the per-repository run locks (exit 7 on contention).
4. It runs the fetch phase concurrently (`--jobs`), one engine-owned refspec per remote.
5. It evaluates state per repository, then — for `--apply` only — performs the guarded writes: fast-forward the
   root, let clean submodules follow their gitlink, and optionally stage advanced own-org pins.
6. It writes the JSON and TSV reports, then prints `REPORT_JSON=`, `CANONICAL_SHA256=` and `RESULT:` and exits.

## Related scripts

- `scripts/sync/sync_step_lib.sh` — the one integration seam; `scripts/setup.sh` and
  `scripts/post_update_hook.sh` call `sync_step` rather than the engine directly.
- `scripts/sync/verify_upstream_parity.sh` — answers a *different* question (is one merged sha on every upstream);
  read-only, no fetch, no integration.
- `scripts/sync/push_all_upstreams.sh` — the push side, which this engine deliberately never does.
- `scripts/sync/verify_constitution_latest.sh` — constitution-submodule freshness.
- `scripts/sync/fixture_lib.sh`, `scripts/sync/robustness_checks.py`, `scripts/sync/race_git_shim.py`,
  `scripts/sync/inproc_driver.py` — the test harness that drives this engine.
- `docs/manuals/sync_upstreams_manual.md`, `docs/guides/sync_upstreams_user_guide.md`,
  `docs/faq/sync_upstreams_faq.md`, `docs/design/sync_all_upstreams_design.md` — the long-form documentation.

## Last verified

2026-12-04 — `bash -n scripts/sync/sync_all_upstreams.sh` → exit 0;
`python3 -m py_compile scripts/sync/sync_all_upstreams.py` → exit 0.

Offline behaviour a reader can repeat (fetches nothing, changes nothing):

```bash
bash scripts/sync/sync_all_upstreams.sh --dry-run --root . --quiet; echo "rc=$?"
```

Expected: `REPORT_JSON=<path>`, `CANONICAL_SHA256=<64 hex>`, `RESULT: …`, and an exit code of `0` (everything
current), `3` (updates available), `4` (attention needed) — with `--dry-run` guaranteed to have written no git
state.
