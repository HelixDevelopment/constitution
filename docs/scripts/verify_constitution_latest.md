# verify_constitution_latest.sh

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **read-only** check that a consuming project's `constitution` submodule really is the latest upstream codebase,
and that every nested submodule inside it is initialised and at its recorded pin (§11.4.299, §11.4.26,
§11.4.35).

You call it when you want to answer "is the governance I am following the current governance?" without changing
anything. It performs four independent checks, from cheap-and-local to remote:

1. The **recorded gitlink** (the index entry) equals the **checked-out HEAD** — i.e. nobody moved the pin in the
   working tree without staging it.
2. **HEAD equals the upstream `refs/heads/<branch>`.** Being an ancestor is `BEHIND` (a fast-forward is owed);
   the remote tip being an ancestor is `AHEAD` (the checkout carries unpublished commits); a tip absent from the
   local object store is `DIFFERS` (fetch to classify).
3. `git submodule status --recursive` inside the constitution: a `-` row (uninitialised), a `+` row (checkout ≠
   recorded) or a `U` row (merge conflict) is a finding.
4. Each nested submodule's HEAD against the remote default-branch head of its declared URL — unless
   `--no-nested-remote` is given.

Note the asymmetry that check 4 encodes: a nested pin that is **intentionally older** must be recorded by the
project as DATA. This script assumes nothing, so an older pin reads as `BEHIND` and must be justified elsewhere
rather than being silently tolerated here.

## Prerequisites

- `bash`, `git`, `awk`, `timeout`, `mktemp`.
- A project root that is a git work tree, and an **initialised** constitution submodule at `--path`.
- Network/SSH reachability for checks 2 and 4 (`--no-nested-remote` removes only check 4).
- `git ls-remote` runs under `timeout <SEC>` (default 25), so an unreachable remote becomes `UNREACHABLE`/exit 2
  rather than a hang.

## Usage examples

```bash
# the standard check for a consuming project
bash scripts/sync/verify_constitution_latest.sh --root /path/to/project

# a project that vendored the constitution somewhere else
bash scripts/sync/verify_constitution_latest.sh --root /path/to/project --path constitution

# a non-main upstream branch
bash scripts/sync/verify_constitution_latest.sh --root . --branch master

# skip the per-nested-submodule remote checks (local pins only)
bash scripts/sync/verify_constitution_latest.sh --root . --no-nested-remote

# quiet: findings and the final RESULT line only
bash scripts/sync/verify_constitution_latest.sh --root . --quiet

# usage text is lines 2..19 of the script
bash scripts/sync/verify_constitution_latest.sh --help
```

## Exit codes

| Code | Final line | Meaning |
| --- | --- | --- |
| `0` | `RESULT: constitution is the latest upstream and its submodules are initialised and current -- exit 0` | everything current |
| `1` | `RESULT: NOT-LATEST (N finding(s), M undetermined) -- exit 1` | any finding: `DRIFT`, `BEHIND`, `AHEAD`, `DIFFERS`, `UNINITIALISED`, `NOT-AT-PIN`, `CONFLICT`, or a nested `BEHIND`/`AHEAD`/`DIFFERS` |
| `2` | `RESULT: CANNOT-DETERMINE (M) -- exit 2 (never a pass)` | an unreachable remote, a missing/uninitialised submodule, no gitlink recorded, no `origin` on a nested submodule, a failed recursive status, or a usage error |

Precedence is explicit: **`1` outranks `2`**, and `2` is **never** a pass.

## Edge cases

- **The project root is not a git tree** — immediate `CANNOT-DETERMINE`, exit 2.
- **The constitution submodule is not initialised** — immediate `CANNOT-DETERMINE`, exit 2 (it is not reported as
  "missing", which could be mistaken for "fine").
- **No gitlink recorded for the path** — `CANNOT-DETERMINE` and the drill-down still runs, so you get both facts.
- **`AHEAD`** (the checkout carries commits upstream lacks) is a **finding**, not a pass: unpublished local
  governance edits are exactly the drift this check exists to surface.
- **`DIFFERS`** (the tip is not in the local object store) is a finding that explicitly says "fetch to classify"
  — the direction is unknown and is not guessed.
- **A nested submodule without an `origin` remote** is `CANNOT-DETERMINE` for that row.
- **Zero nested submodule rows** is `CANNOT-DETERMINE` with the reasoning stated in the message: a constitution
  with zero submodules is not this constitution, so an empty listing means the instrument is blind rather than
  that there is nothing to check.
- **`--no-nested-remote`** skips only check 4; checks 1–3 still run.
- **`--quiet`** suppresses the per-check lines but never the final `RESULT:` line, so a caller cannot lose the
  verdict by asking for quiet.

## Internal behaviour

1. Clears repository-locating `GIT_*` variables and parses `--root` (required), `--path`
   (default `submodules/constitution`), `--branch` (default `main`), `--no-nested-remote`, `--timeout`
   (default 25), `--quiet`.
2. Verifies the root is a git tree, then that `$ROOT/$PATH` is initialised.
3. Reads `HEAD_SHA` from the submodule and the recorded gitlink with `git ls-files -s` filtered to mode
   `160000`; compares them (`CURRENT` / `DRIFT`).
4. Reads `origin`'s URL and `ls-remote`s `refs/heads/<branch>` under `timeout`; classifies
   `CURRENT` / `UNREACHABLE` / `DIFFERS` (via `cat-file -e`) / `BEHIND` / `AHEAD` (via
   `merge-base --is-ancestor`).
5. Runs `git submodule status --recursive` into a temp file, counts rows and flags `-`, `+`, `U` prefixes; a
   failed status command itself is `CANNOT-DETERMINE`.
6. If `--no-nested-remote` is absent and no row was flagged, reads `git submodule status` (non-recursive) and for
   each row `ls-remote`s the nested submodule's own `origin` `HEAD`, classifying `CURRENT` / `UNREACHABLE` /
   `DIFFERS` / `BEHIND` / `AHEAD`.
7. Prints `RESULT:` with the `1`-outranks-`2` precedence and exits.

## Related scripts

- `scripts/sync/verify_upstream_parity.sh` — the same read-only discipline for "is one merged sha on every
  upstream"; this script instead asks "is the governance checkout current and at its pins".
- `scripts/sync/push_all_upstreams.sh` — the push side (never used here; this script writes nothing).
- `scripts/sync/sync_all_upstreams.sh` — the fetch/integrate engine, which can actually move things.
- `scripts/post_update_hook.sh` — runs on a constitution pull; related context for *why* freshness is checked.
- `docs/scripts/verify_upstream_parity.md`, `docs/scripts/sync_all_upstreams.md` — sibling guides.

## Last verified

2026-12-04 — `bash -n scripts/sync/verify_constitution_latest.sh` → exit 0;
`bash scripts/sync/verify_constitution_latest.sh --help` → exit 0 (prints lines 2–19 of the script).

Behaviour a reader can repeat against this checkout (it is the constitution itself, so the path differs):

```bash
bash scripts/sync/verify_constitution_latest.sh --root . --path . --no-nested-remote; echo "rc=$?"
```

Expected: a `CURRENT   gitlink == checkout …` line (with `--path .` the gitlink check reads this tree's own
entry, so a `CANNOT-DETERMINE  no gitlink recorded for .` is also a legitimate outcome here), the
`CURRENT`/`BEHIND`/`AHEAD` constitution-vs-upstream line, a `NESTED   N submodule row(s), M not
initialised/at pin` line, and then the `RESULT:` line. Offline, the constitution line reads
`UNREACHABLE constitution origin` and the exit code is `2`.
