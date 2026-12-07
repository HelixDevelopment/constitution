# test_fc_safepath_v4r15.sh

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

ATM-1220 round 9 (fixer round 15; independent review round 1 of the **fresh** budget —
`qa-results/fastcycle/reviews/atm1220_r8_review_20261014.md`, NO-GO, 3 MINOR + 2 NIT). It continues the
safepath/ACL work under a new budget rather than a new class, and its centre of gravity is the **replay lock
directory**.

`V4R15-1` (source-defect): two `_take_locks` of the **same user** on the **same filesystem**, with the lock
directory a `1777` directory (the `/tmp` default class) but **different `$HOME`**, both succeeded — in two
different directories. The lock exists to make "one replay per filesystem" true; keying it on `$HOME` made it
true only per `$HOME`. The fix keys it on the **password-database home**, and `[R15LOCK-noxdg]` extends the same
class to `$XDG_RUNTIME_DIR`, which cron does not set.

## Prerequisites

- `bash`, `python3`, `git`, `getent` (the `[R15LOCK-nopasswd]` row checks namespace uid `54321` has **no**
  passwd entry with `getent`, never assumed), `mktemp`.
- A subordinate-uid namespace (`unshare --map-users=auto`) for the foreign-uid rows.
- `FC_BR_UNDER_TEST` / `FC_SUP_UNDER_TEST` / `FC_CENSUS_UNDER_TEST`; `R15_ONLY` selects groups (`LOCK`, `EXCL`,
  `CENSUS`, `SH`).
- The header's own warning applies: the LOCK rows **do** create and release a lock file under the real
  password-database home's `.cache/fc_baseline_replay/locks`. That is the behaviour under test, and it touches
  the invoking user's real cache directory.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_safepath_v4r15.sh

# the lock class only
R15_ONLY="LOCK" bash scripts/fastcycle/tests/test_fc_safepath_v4r15.sh

# census only (no lock file is taken under the real home)
R15_ONLY="CENSUS" bash scripts/fastcycle/tests/test_fc_safepath_v4r15.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every counted row held; `SUMMARY pass=N fail=0 skip=M`. |
| `1` | A counted row failed, or a file under test is missing. |

Only `0`/`1` are emitted — this is a harness, not a C-001 result tool. `4` (BLIND) is the *asserted* result of
the replay/helper throughout, and the `[R15LOCK-home-same]` control also expects `4`, so BLIND is the PASS
polarity for most of the lock rows. The one row expecting `0` is `[R15LOCK-noxdg]`.

## Internal behaviour

- `[R15LOCK-home-env]` is the RED row for `V4R15-1`: two `_take_locks` on the same filesystem, same user, a
  `1777` lock dir, **different `$HOME`** — the second must be refused with BLIND `4` and
  `another ... replay is running`. On `655ff86` both reported `LOCKED`, in two different directories; that
  transcript is the definition of the defect.
- `[R15LOCK-home-same]` is the control (the second lock is refused under the old code too, so a green there
  alone proves nothing).
- `[R15LOCK-pwhome]` asserts `_passwd_home()` equals the passwd home for this uid whatever `$HOME` says —
  unset, relative, or pointing elsewhere.
- `[R15LOCK-nopasswd]` is a **real** check, not a simulation: inside the namespace `FX` uses, uid `1000` *is*
  this user's passwd entry, so the row switches to namespace uid `54321`, which has none, and asserts
  `_passwd_home() == ''`. The absence is verified with `getent`.
- `[R15LOCK-cache-shared]` (`RV8-02`) pre-makes `<passwd home>/.cache/fc_baseline_replay/locks` `1777` and
  requires BLIND `4` with **no lock file created in it** — never "used anyway, then complained".
- `[R15LOCK-lockdir-sharedgroup]` (`RV8-03`) — a lock directory of ours at `1770` is trusted as a *parent*
  through the sticky bit (so the walk accepts it) but is not ours **alone**, because a group member may create
  the predictable lock name first; the lock is therefore taken under `<passwd home>/.cache/...` instead.
- `[R15LOCK-lockdir-privgroup]` is the `V4R13-1` parity control: `0770` in this user's **private** group with no
  ACL is used as-is; a `1770` one **with** an ACL grant is redirected (the `ref` threading at
  `_private_lock_dir`). A `0770` shared-group or ACL directory *without* the sticky bit is refused earlier by
  the trusted-parent rule, at BLIND `4`.
- `[R15EXCL-mkdir-0775]` / `[R15EXCL-mkdtemp-0775]` (`RV8-05` / `RV8-04`) — `mkdir --exclusive` on an
  **existing** `0775` private-group directory yields `0`; the same directory with an ACL yields `4` with nothing
  made. `mkdtemp --exclusive-parent` behaves identically and must create a `0700` child in the accepted case.
- `[R15CENSUS-self]` requires the census self-test to pass with `0` failed.
- `[R15CENSUS-rv8-sh]` / `[R15CENSUS-rv8-py]` replay the round-8 reviewer's needle files
  (`rv8_review/cen/sh_needles.txt`, `n2.txt`) **verbatim** and require each to be refused by the rule the census
  claims for it — a NAME read through the lexer's quote removal, a non-literal NAME in any name position, every
  assignment form of a proved variable, and every **suffixed** use of a proved variable must be `${V:?}` so an
  empty value can never become `"/suffix"`.
- `[R15CENSUS-heredoc]` — a here-document with an **unquoted** delimiter is expanded by the shell, so
  `${_wr:=/etc}` in its body is refused **at its line**; the same text under a quoted delimiter is data and must
  not be refused.
- `[R15CENSUS-param-guard]` reverts the ledger `mktemp` to `"$_FC_TMPDIR/ledger..."` in a copy and requires a
  VIOLATION at that line while the unmodified script reports `0` — the false-positive guard for the suffixed-use
  rule.
- `[R15LOCK-noxdg]` runs a real `replay-sample` with `FC_REPLAY_LOCK_DIR` unset and
  `XDG_RUNTIME_DIR=<private dir>`: `rc 0`, **nothing** in `$XDG_RUNTIME_DIR`, and the per-filesystem lock under
  `<passwd home>/.cache/fc_baseline_replay/locks/fc_baseline_replay.fs-<dev>.lock`. Round 14 took it in
  `$XDG_RUNTIME_DIR`.

## Edge cases

- The suite **writes to the invoking user's real `$HOME/.cache/fc_baseline_replay/locks`** and releases it at the
  end of each row. A killed run can leave a lock file behind; the rows are written to tolerate a stale file, but
  a concurrent real replay in the same session will be seen as "another replay is running" and the LOCK rows
  will fail for a legitimate reason.
- `SKIP` rows (no subordinate uid) are not counted, so a host without `unshare --map-users=auto` can print
  `fail=0` without having exercised the foreign-uid half of the class.
- `[R15LOCK-nopasswd]` depends on namespace uid `54321` genuinely having no passwd entry **on this host**; that is
  verified with `getent` at run time, which is why the row can be a real assertion rather than a fixture.
- The `1770`-without-sticky distinction means the same mode can be refused at two different layers (trusted-parent
  vs `_private_lock_dir`) depending on the sticky bit; a change that merges the layers will fail
  `[R15LOCK-lockdir-sharedgroup]` while `[R15LOCK-lockdir-privgroup]` stays green.

## Related scripts

- `scripts/fastcycle/tests/test_fc_safepath_v4r14.sh` — the round whose lock-dir behaviour `[R15LOCK-noxdg]`
  supersedes.
- `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh`, `test_fc_safepath_v4r13.sh` — the trusted-parent and
  group-privacy rules these rows build on.
- `scripts/fastcycle/tests/check_safepath_census.py` — the census and its `--self-test`.
- `scripts/fastcycle/cycle/baseline_replay.sh` — `_take_locks`, `_passwd_home`, `_private_lock_dir`,
  `replay-sample`.
