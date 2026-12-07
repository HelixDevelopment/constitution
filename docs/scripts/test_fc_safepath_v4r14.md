# test_fc_safepath_v4r14.sh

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

T048 V4 round 14 — the round-7 review of the round-13 pack returned NO-GO with `V4R14-1` (**IMPORTANT**
source-defect), `V4R14-2` (MINOR census escapes), `V4R14-3` (MINOR doc overclaims + the `/tmp` lock pre-plant),
NIT-A (`RV7-06`) and NIT-B.

`V4R14-1` is closed as a **CLASS** (§11.4.276(C)): *"a group-private / ownership certification that ignores a
non-mode-bit access grant."* A POSIX ACL granting `u:<foreign>:rwx` on a `0700` directory of ours passed the
round-13 `_group_private` verdict as "ours alone" — the agent then certified it as an exclusive namespace while
a foreign uid could write in it. Every class member is either **CLOSED** (a row, with a *real* foreign uid where
the oracle needs one) or **SCOPED OUT** with its reason recorded in
`docs/qa/v4_round8_20261013/CONVERGENCE.md`. Operator decision 2026-10-13: a scoped follow-up structural item
with a **fresh** review budget (ATM-1041 follow-up), which is why this file can exist after `R_max = 7`.

## Prerequisites

- `bash`, `python3`, `git`, `setfacl`/`getfacl` (the ACL rows), `mktemp`.
- **Subordinate uids** — the foreign uid is *real*, obtained with
  `unshare --map-users=auto ... setpriv --reuid/--regid --clear-groups`: a distinct kernel uid with no group of
  ours, not a simulation. Rows needing it print `SKIP` (not counted) on hosts without subordinate ids.
- A filesystem that supports POSIX ACLs. On a `noacl` mount the whole class is unobservable.
- `FC_BR_UNDER_TEST` / `FC_SUP_UNDER_TEST` / `FC_CENSUS_UNDER_TEST`; `R14_ONLY` selects row groups.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_safepath_v4r14.sh

# only the ACL rows
R14_ONLY="ACL" bash scripts/fastcycle/tests/test_fc_safepath_v4r14.sh

# census self-test plus the reviewer's escape needles
R14_ONLY="CENSUS" bash scripts/fastcycle/tests/test_fc_safepath_v4r14.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every counted row held; `SUMMARY pass=N fail=0 skip=M`. |
| `1` | A counted row failed, or a file under test is missing. |

The suite emits **only `0`/`1`**; it is a harness, not a C-001 result tool. `4` is the *asserted* exit code of
`safepath check|mkdir|write|rmtree` throughout, so `rc=4` in the transcript is normally the PASS polarity, and
`0` appears only in the explicit `[R14ACL-cleared]` / `[R14ACL-masknow]` control rows.

## Internal behaviour

- `[R14ACL-grant]` is the **fixture oracle**: `setfacl -m u:<foreign>:rwx D` on a `0700` directory of ours must
  really let the foreign uid create in `D`, and must not without it. Without this row the rest of the class
  could pass by the ACL simply being inert.
- `[R14ACL-check]` / `[R14ACL-mkdir]` / `[R14ACL-write]` / `[R14ACL-walk]` each drive a different helper entry
  point against the granted directory: all must yield `4`, and the `walk` refusal must **name the extended ACL
  and the remedy** — a bare refusal is not enough.
- `[R14ACL-attack]` is the end-to-end statement: whatever the helper answered, the foreign uid could not rename
  or plant inside a directory the helper **certified** as this user's alone. Round 13 certified it and it *was*
  planted; the row asserts the negative.
- `[R14ACL-default]` covers the conservative member — `0770` private-group with **only** a default ACL: no
  exemption, because `system.posix_acl_default` counts like every `system.*` name.
- `[R14ACL-cleared]` asserts `setfacl -b` restores `0` on `check`/`mkdir`/`write`, so the `umask 002` exemption
  from `V4R13-1` is kept for a directory with no ACL. This is the false-refusal guard (§11.4.201(1)).
- `[R14ACL-masknow]` — an ACL whose **mask** grants no write (`m::rx`, mode `0750`) must be accepted, *and* the
  foreign uid must really be unable to create there. An ACL that grants nothing is not a grant.
- `[R14ACL-sticky]` — `1770` plus an ACL grant: trusted as a **parent** (`check D/x` → `0`, shown by a real
  foreign `mv` failing on the sticky bit), refused as a **namespace** (`--exclusive` → `4`).
- `[R14ACL-inherit]` — a directory carrying a *default* ACL granting the foreign uid `rwx` (+ traverse): what
  this tool creates in it inherits an entry **masked by the creation mode**, so `open_owned_file` at `0600` and
  `safepath mkdir --exclusive` at `0700` remain unwritable for the foreign uid. Verified with the real uid.
- `[R14ACL-unreadable]` is the **SIMULATED** row and says so: `listxattr` failing (`ENOTSUP`, `EACCES`, `EIO`),
  a `ref` of `None`, and a `system.nfs4_acl` / `system.richacl` name all yield no exemption — **fail closed**.
- `[R14ACL-synthetic]` runs `_trusted_ok` / `_owned_ok` over synthetic `stat` results with `_acl_free False`.
- `[R14CENSUS-self]` requires `cases >= 132` and `failed = 0`, and `[R14CENSUS-escape]` greps the self-test
  output for **verbatim** adoption of the reviewer's hardest needles — including
  `type(os).__getattribute__(os, "unlink")(p)`, `select.__builtins__["open"](p, "w")`,
  `argparse.FileType("w")(p)`, `printf -v _wr %s /etc; rm -rf "$_wr/x"`, `local -n _rvref=_wr; _rvref=/etc`, and
  `unset _FC_TMPDIR; rm -rf "$_FC_TMPDIR/x"`. Each must appear as `ok ... REFUSES` for **its own rule**, not
  merely be absent from the output.

## Edge cases

- On a host without subordinate uids, the entire `[R14ACL-*]` core (including the `attack` row) prints `SKIP`
  and the suite can still report `fail=0`. A green on such a host does **not** prove `V4R14-1` is fixed; only
  `[R14ACL-synthetic]` and the census rows run.
- `[R14ACL-unreadable]` is explicitly **SIMULATED** — it injects a kernel answer the host cannot be made to
  give, so it proves the branch, not a real kernel behaviour. Treat it as weaker evidence than the real-uid rows.
- POSIX ACL support is a hard prerequisite; on `noacl` the `setfacl` fixture cannot be created and the rows that
  depend on it do not degrade gracefully.
- The exemption is deliberately kept for ACL-free directories, so a future change that refuses
  group-writable-by-my-own-group directories unconditionally will pass `[R14ACL-*]` and fail `[R14ACL-cleared]`
  — the two rows must be read together.

## Related scripts

- `scripts/fastcycle/tests/test_fc_safepath_v4r13.sh` — round 13; introduced `_group_private`, whose ACL blind
  spot this round closes.
- `scripts/fastcycle/tests/test_fc_safepath_v4r15.sh` — round 15 continuation under the fresh budget.
- `scripts/fastcycle/tests/check_safepath_census.py` — the census and its `--self-test`.
- `scripts/fastcycle/cycle/fc_supervisor.py` — `safepath check|mkdir|write|rmtree`, `_trusted_ok`, `_owned_ok`,
  `open_owned_file`.
- `docs/qa/v4_round8_20261013/CONVERGENCE.md` — where each scoped-out class member's reason is recorded.
