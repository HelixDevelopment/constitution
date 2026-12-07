# `ensure_release_shim.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T14:04:05Z |
| Status | active |
| Authority | Tool documentation; no new anchor. §11.4.177 (inherit by reference), §11.4.28 (decoupling), §11.4.29 (naming), §11.4.18, §11.4.44 govern. |
| Scope | Operators and installers giving a project its `scripts/release.sh` shim. |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

`scripts/release/ensure_release_shim.sh` gives a project its `scripts/release.sh` — a **symlink** to
the Constitution's release engine (`scripts/release/release_all.sh`), which forwards every argument it
is given.

The shim exists so that every incorporating project can release itself with one command, from its own
root, using the same engine the Constitution uses:

- **By reference, never a copy.** A copied script drifts the moment the engine changes; a symlink
  cannot. This is §11.4.177 inherit-by-reference and §11.4.28 decoupling in their smallest form: the
  engine carries no project knowledge, and the project carries no engine.
- **Relative, never absolute.** An absolute link breaks when the checkout moves, and a link that
  escapes the repository is surprising in review. The target is computed with `os.path.relpath`
  (Python, so no `realpath --relative-to` portability question).
- **Idempotent and non-destructive.** Re-running it on an already-correct shim changes nothing;
  a wrong or dangling link is repointed; a real file at that path is never clobbered without
  `--force`.

The helper is invoked non-fatally by `scripts/install_constitution.sh`,
`scripts/update_constitution.sh`, `scripts/setup.sh` and `scripts/update.sh`, so an installed or
updated project gets the shim without an extra step. It can equally be run by hand.

## Prerequisites

- `bash` and `python3` (relative-path computation only); `readlink` for link resolution.
- A writable `<project-root>/scripts/` directory. The helper creates it when missing.
- The Constitution checkout must still sit where the engine can be found next to this helper
  (`<constitution>/scripts/release/release_all.sh`). If it does not, the helper exits `2` with
  `release engine not found next to this helper (<path>)`.

Nothing else: the helper reads no configuration and touches no network.

## Usage examples

```bash
# apply (create, or repoint a wrong/dangling link). Idempotent.
bash <constitution>/scripts/release/ensure_release_shim.sh /path/to/project

# relative root works too — run from the project
bash /path/to/constitution/scripts/release/ensure_release_shim.sh .

# verify only: writes NOTHING, exit 1 when the shim is missing or wrong. Use this in CI.
bash <constitution>/scripts/release/ensure_release_shim.sh --check .

# replace a real file (or a directory) at scripts/release.sh
bash <constitution>/scripts/release/ensure_release_shim.sh --force .

# only print problems
bash <constitution>/scripts/release/ensure_release_shim.sh --quiet .
```

Outcomes print one line:

```text
  release shim created: /path/to/project/scripts/release.sh -> ../constitution/scripts/release/release_all.sh
  release shim already correct: … (idempotent re-run)
  release shim repointed: …      (it pointed somewhere else, including a dangling link)
  release shim replaced: …       (--force)
  release shim OK: …             (--check, exit 0)
```

Inside a consumer project (that is, whenever the project root is not the Constitution's own root) the
helper also prints:

```text
  consumer project: it releases ITSELF (its own tags, changelog and targets), not the Constitution
```

Exit codes: `0` ok · `1` a check failed, or a real non-symlink already occupies the path (apply mode)
· `2` usage or environment error (no project root, more than one root argument, a root that is not a
directory, an unknown option, a missing engine).

## Edge cases

| Situation | Behaviour |
| --- | --- |
| Shim already correct | `already correct`, exit 0, nothing written (idempotent re-run is a no-op) |
| Shim points somewhere else, or is dangling | repointed to the correct relative target, exit 0 |
| A **real file** exists at `scripts/release.sh` | left untouched, `… already exists and is NOT a symlink — left untouched (use --force if it should be replaced)`, exit **1**. A project may legitimately have its own release script there; clobbering it would destroy work. |
| `--force` with a real file | replaced by the symlink, exit 0 |
| `--force` with a directory at that path | the link replaces the path (`ln -sfn`), exit 0 |
| `scripts/` missing | created (apply and `--force` only; `--check` never creates anything) |
| `--check` on a missing shim | `missing: <path> (a project without it cannot release itself)`, exit 1 |
| `--check` on a wrong target | names the current and expected target, exit 1. An absolute link is reported as wrong — the mutation test proves this. |
| Shim that does not resolve (broken link target) | apply mode repoints it; `--check` reports it; after creating, the helper re-tests `-r` and `-x` on the shim and exits 1 if it does not resolve |
| More than one non-option argument | exit 2 (`only one project root`) |
| Unknown option (`-x`, `--chek`) | exit 2 |
| No supported remote and no `config/release.conf` in the project | the shim is still created correctly; the *engine* is what reports the environment error (exit 2) at release time, naming both missing pieces |
| Only SOME providers configured in the project (some tokens absent, a provider not used) | the shim is unaffected and needs no per-provider setup: it is a link, not a configuration. A release through it covers only the providers the project configures or has remotes for, reports `SKIP <VAR> absent` for a provider whose token is missing, and still exits 0 when nothing else failed — see `docs/guides/releasing_a_project.md` section 8a |
| Constitution path moved after the shim was written | the relative link now dangles; re-run the helper (or `--check` in CI) to repoint it |

## Internal behaviour

1. Argument parsing: `--check` sets the mode to verify, `--force` to replace, `--quiet` silences the
   success lines (`say`); exactly one positional argument is the project root.
2. The root is resolved with `cd -P` (symlinks followed) so the relative target is computed against
   the real directory.
3. The helper resolves **its own** path through any symlinks (`while [ -L "$SELF" ]`), because it may
   itself be reached through one; `ENGINE` is then `release_all.sh` in the helper's own directory.
   That is why moving the Constitution keeps working as long as the shim is regenerated.
4. `desired_target()` shells out to Python `os.path.relpath(engine, <root>/scripts)`. The result is the
   single source of truth for "correct": `--check` compares against it, apply mode repoints to it.
5. Modes:
   - `check` — requires `-e`, then `-L` (symlink), then an exact target match, then `-x`/`-r` on the
     shim. Any failure prints the reason and exits 1. Writes nothing.
   - `force` — creates `scripts/` if needed, `ln -sfn` the target, exit 0.
   - `apply` (default) — creates `scripts/` if needed; if the path is a symlink and already correct,
     exit 0; if it is a symlink and wrong, repoint; if a non-symlink exists, report and exit 1; else
     create, then prove `-r` and `-x` on the new link.
6. Nothing is read from `~/api_keys.sh`, nothing is committed, nothing is pushed. The helper's only
   side effect is the link (and the `scripts/` directory when missing).

## Related scripts

- `scripts/release/release_all.sh` — the engine the shim points at (`docs/scripts/release_all.md`).
- `scripts/release.sh` — in this repository, the link the helper would produce
  (`release/release_all.sh`).
- `scripts/install_constitution.sh`, `scripts/update_constitution.sh`, `scripts/setup.sh`,
  `scripts/update.sh` — call the helper non-fatally, so a failure to write the shim never aborts an
  install or update.
- `docs/guides/releasing_a_project.md` — the task-oriented walkthrough that starts with this step.
- `tests/release/test_ensure_release_shim.sh` — the test suite behind the counts below.

## Last verified

2026-12-04 — `bash tests/release/test_ensure_release_shim.sh` → `total: PASS=22 FAIL=0`. The 22
assertions cover: `--check` failing on a project with no shim and saying it is missing; apply
succeeding; the created path being a symlink and not a copy; the link target being relative and naming
the engine; the link resolving to a readable engine; `--check` passing once the shim exists; a second
apply exiting 0, reporting `already correct` and leaving the target unchanged; refusing to replace a
real file, explaining why, and leaving it untouched; `--force` replacing a real file with a symlink;
repointing a dangling/wrong symlink so it resolves again; the shim running the engine (a dry run
through the shim exits 0); the shim forwarding to the engine and deriving the project's OWN next
version in a linked consumer project; a project with no targets (no config, no supported remote) being
an environment error through the shim, with the reason explained; and the paired mutation that reports
an absolute link as wrong under `--check`.

Behaviours described above that the suite does not assert (exit 2 for an unknown option or a root that
is not a directory, and the consumer-project notice line) are read from the code, not claimed as tested.
