# live_artifact_target.py

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-06 |
| Last modified | 2027-01-01T18:00:00Z (revision 4: PR 208 round 3: writes contained too (R2-1): one write helper, unlink-first + O_EXCL|O_NOFOLLOW, identity via os.replace, explicit refusal of `.`/`..`/empty install paths); 2027-01-01T16:11:27Z (revision 3: PR 208 review round 1: containment judged on resolved paths (F1), walk errors, FIFO and leftover-incoming refusals, script_sha256, no bytecode); 2027-01-01T15:19:41Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Answers](#answers)
- [Edge cases](#edge-cases)
- [Files written](#files-written)
- [Exit codes](#exit-codes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)

## Overview

A **generalised LIVE deployment target** for custody runtime probes. The CON-020
target (`con020_live_target.py`) proved the pattern: a real, long-lived process owns
a deployment root, **installs** an artifact into it on request, and **answers** a
query about what it currently has installed. This file is that same pattern
parameterised so more than one item can be recorded at the `runtime` evidence class
without a parallel mechanism: same wire protocol, same three answer fields, same
deployment-root semantics. What differs per item is data passed on the command line
(where to install, which support tree to mirror, what command runs the guard), never
the mechanism (§11.4.17).

The evidence class is therefore derived from a live target's own report at run time,
not from a flag a caller passed (§11.4.226(2)).

## Prerequisites

- `python3` ≥ 3.9 (standard library only).
- `git` — only for `deploy git:<rev>:<path>` specs.
- A writable deployment root and a short socket path: `AF_UNIX` paths are limited to
  ~107 bytes, so keep the root shallow (e.g. `/tmp/custody-deploy-<item>`).
- A client capable of speaking one line per `AF_UNIX` connection (`socat`,
  `nc -U`, or a few lines of Python).

## Usage examples

```bash
# start a target owning a deployment root (the probe does this for you)
python3 scripts/custody/probes/live_artifact_target.py \
    --root /tmp/custody-deploy-044 --repo "$PWD" \
    --artifact-rel scripts/gates/cm_oracle_strategy_named_and_independent.sh \
    --mirror scripts/gates/lib:scripts/gates/lib \
    --idle-timeout 600 &

# install the pre-fix artifact and read back what the target now holds
printf 'deploy git:%s^:scripts/gates/cm_oracle_strategy_named_and_independent.sh\n' <fix-rev> \
  | socat - UNIX-CONNECT:/tmp/custody-deploy-044/target.sock

# liveness only (never needs a deployment)
printf 'identity\n' | socat - UNIX-CONNECT:/tmp/custody-deploy-044/target.sock

# ask it to stop, removing the socket
python3 scripts/custody/probes/live_artifact_target.py \
    --root /tmp/custody-deploy-044 --stop
```

Requests, one per connection: `deploy git:<rev>:<repo-relative-path>`,
`deploy file:<path>`, `identity`, `stop`.

## Answers

The target answers exactly the three `key=value` lines the custody harness reads
(`scripts/custody/record_custody_pairs.sh --runtime-probe`):

| Field | Meaning |
| --- | --- |
| `target=` | This process's identity, **read at answer time**: pid, its own executable path and content hash, host and boot id from `/proc`, and the deployment root it owns. |
| `fingerprint=` | sha256 of the artifact currently installed in the deployment root. |
| `guard_cmd=` | The command that runs the guard against that installed artifact. |

When declared, the identity also carries `shell=` and `shell_sha256=` (the real
interpreter/shell whose behaviour the defect lives in) and `nproc_soft=` (the live
soft process limit the target has capped **itself** to, read from its own
`/proc/self/limits`). §11.4.289(D) requires exactly this: the identity of what
actually answered.

`--nproc-soft N` lowers the target's **own** soft `RLIMIT_NPROC` to `N`, so every
shell it forks inherits a real, capped process tree — the guard then reads a genuine
kernel value rather than a fixture.

## Edge cases

- **No artifact deployed yet** — `identity` still answers. Liveness must not depend
  on a deployment, or a freshly started target would look dead.
- **A bad deploy spec** (unknown scheme, a revision that does not resolve) → the
  target answers `status=deploy-refused reason=…`; the probe exits 2.
- **A stale socket file with no listener** → removed before binding.
- **Idle timeout** (`--idle-timeout`, default 300 s) → the target shuts itself down
  and removes its socket.
- **`--mirror` with a colon** — the left side is repo-relative, the right
  root-relative; omit the right side to keep the same relative path.
- **`--stop` against a dead socket** → exit 2, not a hang.

## Files written

Everything is written **inside `--root`** only:

- the deployed artifact (at `--artifact-rel`),
- `target.identity` — the same identity fields, persisted for audit,
- `target.log` — the target's own log lines.

The socket is removed on exit. The deployment root itself is **never** deleted: no
unguarded recursive delete lives here (§11.4.287).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Clean stop. |
| 2 | Usage or environment error (bad arguments, root not writable, socket unusable, deploy refused). |

## Honest boundary

This target proves that a live process was **asked**, at run time, what it had
deployed, what interpreter/shell identity it carries and what live limit it runs
under — and that the fingerprint the pair records is the one that process read from
its own deployment. It does **not** prove the artifact correct (the guard does that),
and a target that lied would be a forged instrument (§11.4.273) which no harness can
distinguish from a lying guard.

## Directory artifacts

`deploy git:<rev>:<dir>` and `deploy file:<dir>` accept a DIRECTORY. The target reads the git tree blob by blob (`ls-tree -r` plus `cat-file blob`; a symlink, submodule or empty tree is refused), builds the tree next to the install path, checks it is fingerprintable, then swaps it in and removes the retired one; every write, rename and delete of a deploy goes through one of three helpers: `_within_root` (the parent of the path is passed through `realpath` and must lie strictly inside the RESOLVED `--root`; the last component is not followed), `_remove_inside_root` (deletes) and `_write_file` (unlinks whatever already sits at the name, then creates the file `O_EXCL|O_NOFOLLOW`). A symlink inside `--root` that points outside it (for example `<root>/docs -> ../victim`) therefore makes the deploy answer `status=deploy-refused`; a planted symlink or hard link at `<artifact>.incoming`, inside a mirrored support tree (`--mirror`) or at `target.identity` is replaced by the new file, never written through, and the file it pointed at is left intact (a mirrored destination directory that is a symlink is refused). `target.identity` is written to a temp file and moved into place with `os.replace`. An install path that is empty, `.`, absolute or holds a `..` component is refused with its own reason (`it must be a path strictly below --root`). Not excluded (honest limit): a symlink swapped in by another process that can write to the root, between a check and the operation that follows it (only the final file create is atomic, via `O_EXCL|O_NOFOLLOW`); the `--socket` path is an operator argument and is not contained by `--root`. A FIFO or other special file inside a `file:` directory, an unreadable sub-directory and a git entry that is not a regular blob (mode 100644 or 100755) are refused. A refused file deploy removes its own `.incoming` sibling. `fingerprint=` for a directory is `scripts/custody/tree_fingerprint.py`'s content hash, read from the deployed tree at answer time. A directory that cannot be fingerprinted answers `status=tree-unfingerprintable` (which the probe treats as a refusal). The identity line also carries `script_sha256=`, the content hash of this script. Loading `tree_fingerprint.py` writes no `__pycache__`. Before this change a `git:` spec naming a directory deployed the text of `git show` (a tree listing) as a file.

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — the harness (`--runtime-probe`) that
  starts this target, asks it for the pair, and records the `runtime` evidence class.
- `scripts/custody/probes/con020_live_target.py` — the original single-item target
  this one generalises; `docs/scripts/con020_live_target.md` is its guide.
- `scripts/custody/guards/con044_oracle_basis_line_claim_live.sh`,
  `scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh`,
  `scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh` — guards whose
  `--artifact` this target's `guard_cmd=` feeds.

## Cross-references

§11.4.289(D) (identity of what answered), §11.4.226(2) (evidence class proven by
machine fields, never a label), §11.4.17 (parameterised mechanism, not a per-item
copy), §11.4.273 (a forged instrument is undetectable — stated, not claimed solved),
§11.4.287 (no unguarded recursive delete), §11.4.111 (stable-name identity).

**Last verified:** 2026-12-06 — `python3 scripts/custody/probes/live_artifact_target.py --help`
parses and exits 0; the CON-044/CON-018/CON-100 custody pairs record at the
`runtime` class through it.
