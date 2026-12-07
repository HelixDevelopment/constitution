# test_fc_safepath_v4r13.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T048 V4 round 13 — the round-6 review of the round-12 pack returned NO-GO with `V4R13-1` (MINOR
source-defect), `V4R13-2`/`V4R13-3` (MINOR test-instrumentation), `V4R13-4` (process-doc) and NITs 1–5. This is
the **last budget round** under §11.4.276 (`R_max = 7`), so the file is written to close the remaining class
rather than to start a new one.

`V4R13-1` is the interesting defect: the supervisor treated a directory whose mode was group-writable as
"ours" whenever the group was *this user's own*. Under `umask 002` that is the normal state of every directory
a developer creates, so the default flow — no `--worktree-root` at all — went **BLIND 4** on a perfectly
healthy repository. The fix introduced `_group_private`, and `V4R13-1(b)` additionally requires that a BLIND
line names the `--worktree-root` it could not create rather than printing an empty path.

## Prerequisites

- `bash`, `python3`, `git`, `getent`/`grp`/`pwd` (the group rows read the **real** group database).
- `mktemp`; no root required for the `R13TRUST-*` rows (synthetic `stat` results).
- `FC_BR_UNDER_TEST` / `FC_SUP_UNDER_TEST` / `FC_CENSUS_UNDER_TEST` for replicas; `R13_ONLY` selects groups
  (`PY`, `CLI`, `SH`, `LOCK`, `CENSUS`).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_safepath_v4r13.sh

# just the pure-function and group-database rows (no git, no replay)
R13_ONLY="PY" bash scripts/fastcycle/tests/test_fc_safepath_v4r13.sh

# the census self-test alone
R13_ONLY="CENSUS" bash scripts/fastcycle/tests/test_fc_safepath_v4r13.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every counted row held; `SUMMARY pass=N fail=0 skip=M`. |
| `1` | A counted row failed, or a file under test is missing. |

**Only `0`/`1`** are emitted by the suite — it is a harness, not a C-001 result tool. `4` (BLIND) appears as
the *asserted* exit code of `baseline_replay.sh` / `fc_supervisor.py` and as the expected helper result, so a
`rc=4` in the transcript usually means PASS.

## Internal behaviour

- `[R13TRUST-*]` drives `_trusted_ok` as a **pure function over synthetic `stat` results**, so the rule can be
  tested clause by clause with no root and no real ownership: root's `0777` non-sticky → refused (`RV6-15`),
  root's `1777`/`0755` → trusted, ours `0775` whose group has another member → refused (`RV6-02`), ours `0775`
  whose group is ours alone → trusted (`V4R13-1`), ours `0777`/`1777` → per the sticky rule.
- `[R13GROUP-*]` checks `_group_private` against the **real group database**, with each expectation recomputed
  inside the test from `grp`/`pwd` rather than copied from the implementation: this user's own primary group
  (private), a wheel-like group with another member, a users-like group whose member list is only this user but
  which is *another account's primary group*, and a tty-like group that is not this user's at all. Only the
  first is private — the second and third cases are the ones a naive "member list is just me" check gets wrong.
- `[R13REAL-*]` repeats it on real directories with `chgrp`, and additionally asserts the refusal **message**
  contains `writable by group <gid>` and a remedy — a refusal with no diagnosable reason is a finding.
- `[R13WALK-*]` is NIT-5: `<untrusted dir>/..` names the proved parent and is trusted, while
  `<untrusted dir>/x` stays refused. The `..` resolution must be lexical, not a filesystem walk.
- `[R13RM-*]` pins `_rmtree_at` to a **single plain entry**: `..`, `.` and `a/b` are refused so a parent's
  contents are never reachable; a top directory swapped between the look and the open is not cleared; an empty
  directory swapped under the name before the final `rmdir` is not removed.
- `[R13EXCL-*]` asserts `safepath check --exclusive` refuses ours-`1777` and root-owned `/usr`.
- `[R13LOCK-*]` (NIT-1) — lock files are created `0600`; an old `0644` lock file is **replaced while its lock is
  held**, and because the old inode stays locked a replay that opened it before still finds it busy. This is
  the only row where "the file changed but the lock still holds" is the correct answer.
- `[R13CLI-newline]` — a path argument containing a newline yields `4` with nothing created.
- `[R13UMASK-*]` is `V4R13-1` end to end: the **default** flow on a repo made under `umask 002` exits `0` and
  writes a report (round 6 gave BLIND `4`); the same repo with a group that has another member goes BLIND `4`
  naming both the group and the offending path.
- `[R13CENSUS-self]` requires the census self-test to report `cases >= 100` and `failed = 0`; the case count
  floor is asserted, not merely "no failures".
- `[R13MSG-sites]` is a static row: no site may assign `_fc_safe mkdir --exclusive` over the same variable its
  message prints (the `V4R13-1(b)` empty-path failure).

## Edge cases

- Every `SKIP` is silently tolerated. The group-database rows assume the host actually has a group with another
  member and a group that is another account's primary group; on a minimal container both may be absent and the
  suite will still print `fail=0`.
- `[R13UMASK-*]` must run where `umask 002` and `chgrp` are permitted on a temp filesystem. On a filesystem
  mounted with a fixed `gid` option the whole group half of the rule is unobservable.
- `[R13CENSUS-self]`'s `cases >= 100` floor will fail a census that legitimately shrinks below it — the floor
  is a ratchet, not a derived count.
- The `..` row makes `_walk` **lexically** resolve, which is a deliberate asymmetry with `[R13RM-*]`'s refusal
  of `..` as a deletion name: the same token is trusted as a path and refused as an operand.

## Related scripts

- `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh` — round 12, the trusted-parent rule this round refines.
- `scripts/fastcycle/tests/test_fc_safepath_v4r14.sh` — round 14, closes the POSIX-ACL grant class.
- `scripts/fastcycle/tests/test_fc_safepath_v4r15.sh` — round 15, lock-directory home and `XDG_RUNTIME_DIR`.
- `scripts/fastcycle/tests/check_safepath_census.py` — the census whose `--self-test` is `[R13CENSUS-self]`.
- `scripts/fastcycle/cycle/fc_supervisor.py` — `_trusted_ok`, `_group_private`, `_walk`, `_rmtree_at`.
- `scripts/fastcycle/cycle/baseline_replay.sh` — the replay whose default flow `[R13UMASK-*]` drives.
