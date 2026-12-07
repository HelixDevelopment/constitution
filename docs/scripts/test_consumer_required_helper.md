# test_consumer_required_helper.sh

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

The suite for the sourced consumer-data guard `tests/lib/consumer_required.sh` — the file whose
`fc_require_consumer` / `fc_require_items` decide whether a fastcycle suite should **SKIP** (the consumer's
data is genuinely absent) or run. Review F1, F2, F9 of the manifest-triage vehicle, round 2; it has since grown
to eight rounds of legs (L11..L29).

Four parts, each with a different pretext:

| Part | What it drives |
| --- | --- |
| 1 | the **real helper**, *linked* (not copied) into a fake test placed in a scratch consumer layout, run under **both `bash` and `dash`** |
| 2 | two **real callers** in this checkout, only where the consumer data they default to is genuinely absent (canon alone) |
| 3 | `fc_require_items` against fixture tracker DBs — SKIP `77` **only** for another consumer's register |
| 4 | the two **real `cycle_report` suites** from a scratch layout whose `constitution/scripts/fastcycle` links to this checkout |

The F1 forensics are worth keeping: **`BASH_SOURCE` is empty under `dash`**, so the root resolved to `/` and the
helper produced a **false SKIP** — data present, declared absent. That is why Part 1 runs the dash leg at all.

## Prerequisites

- `bash`, real `sqlite3` (Part 3 builds fixture DBs; without it the suite still runs Parts 1/2 but can never be
  green), `mktemp`, `safe_rm.sh` (`scripts/lib/safe_rm.sh`).
- `dash` for the second Part-1 leg. **Absent `dash` is a `77`**, not a skip you can ignore — the header states
  the bash leg still ran and passed, but the run is not green.
- A real consumer register for Part 3's "real register" case, and the two `cycle_report` suites for Part 4.
- `FC_HELPER_UNDER_TEST` (set by the mutation sweep to point at a copy) and `FC_L29_CANDIDATES` (the documented
  test hook that replaces the locale list).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_consumer_required_helper.sh
```

```bash
# simulate a host with no usable UTF-8 locale, and say so in the output
FC_L29_CANDIDATES=zz_ZZ.UTF-8 bash scripts/fastcycle/tests/test_consumer_required_helper.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every leg ran and passed: `F=0`, `P>0`, `dash` present, `S=0`. |
| `1` | `F>0` (a leg failed) **or** `P=0` (nothing actually ran — a green-looking empty run is refused). |
| `77` | **`SKIP` with `reason=topology_unsupported`**: no `dash`, or at least one leg recorded a SKIP (today only `L29`, a host without a usable locale). |
| `2` | The scratch root could not be created (`mktemp failed`). |

This is the most surprising exit contract in the group and the reason the file exists in its current shape:

- **`77` is a first-class verdict, not a failure and not a pass.** CON-222's rule is that *a skipped leg is never
  folded into a green exit `0`*. Before that rule the suite printed `SUMMARY: N pass / 0 fail` and exited `0`
  while a whole leg had not run — and the reviewer mutants RV-E (SKIP counted through `ok`) and RV-F (SKIP line
  dropped) both survived.
- **`77` is not in the fastcycle C-001 table** (`0` verdict, `1` finding, `2` usage/config, `3` self-test, `4`
  BLIND). It follows the autoconf "skipped test" convention instead. A caller that treats every non-zero status
  as failure will report a topology-absent host as a broken suite; a caller that treats non-zero as "not green"
  gets the intended behaviour.
- **`2` for a `mktemp` failure is arguably misfiled** — it is an infrastructure fault, not a usage or config
  error, and C-001 has no row for it. Recorded as a defect finding rather than a design choice.
- The `SUMMARY` line is the authoritative count and it *names* the skipped leg: `SUMMARY: N pass / F fail /
  S skip (skipped: L29)` — so a status-only reader loses the only information that distinguishes "clean" from
  "clean because nothing ran".
- The final block is sequenced deliberately: fail first, then "no passes at all", then missing `dash`, then any
  skip. Only if all four pass does it reach `exit 0`.

## Internal behaviour

- Part 1 builds `<consumer>/<canon>/scripts/fastcycle/tests/` with the helper **symlinked**, drops a fake test
  in place, and runs it under each available shell. It covers: data absent → `rc 77` with the missing path
  named; data present → `rc 0` and the body runs; an absolute (effective) path checked as given, present and
  absent; several paths → only the missing ones named; a relative `$0` run from another `cwd`; and a consumer
  root containing a **space**.
- Part 3's fixture matrix is the substance: SKIP `77` only for a register that *has* items but none with the
  named ids' prefix; **no** SKIP for the real register, for a register that **lost** a named item, for a query
  error (no id column, not a database), for an empty table, for no database at all, for a data query that errors
  *after* the pragma answered, and for `sqlite3` absent from PATH. Both `atm_id` **and** `ticket_id` are
  examined, including a register with both columns whose named items sit only in the second.
- Round 5+ legs are named singularly because each pins one input axis: **L11** rows, **L11b** row count, **L12**
  prefix shape, **L13** column names, **L14** read-only calls and side files, **L15** id case, **L16** NULL ids,
  **L17** whitespace and other tables, **L18..L23** quoted path / view / empty ids / BLOB ids / stdout-stderr
  contract, **L26** content only in the `-wal`, **L27** a column named `k`, **L28** a path ending in a newline,
  **L29** locale, **L22b** the whole SKIP line.
- Ids are interpolated into SQL, so a **prefix shape** check (`[A-Z][A-Z0-9]*-[0-9]+`) is a security leg: `A'X-1`
  must be a usage error (`2`, message on stderr only, body not run), never reach the query.
- A `git-env` hermeticity leg asserts the helper leaves the caller's `GIT_*` variables untouched (`AFTER` lines
  compared against `<unset>`).

## Edge cases

- **`L29` is host-dependent by definition.** On a host with a usable UTF-8 locale the leg runs; on one without,
  it SKIPs and the whole suite exits `77`. Two hosts therefore disagree about the same commit, by design.
- **`FC_L29_CANDIDATES` may not be set silently** (CON-223): whenever it is set at all, a note line names its
  value. Setting it is a test hook, not a supported operator control.
- **Part 4 needs a symlinked-canon scratch layout.** A copy that lacks `<root>/Constitution.md` fails the
  `monday_dryrun` leg — measured, and the reason
  `test_consumer_required_helper_l29_skip_r1_regression.sh` copies `Constitution.md` alongside `scripts/`.
- **Not covered:** Windows/`busybox` `dash` variants, and any behaviour with a *concurrent* writer to the
  tracker DB — read-only-ness is measured (L14), transaction isolation is not.

## Related scripts

- `scripts/fastcycle/tests/lib/consumer_required.sh` — the helper under test.
- `test_consumer_required_mutations.sh` — the paired §1.1 mutation sweep over the same helper; it runs **this**
  file against mutated copies via `FC_HELPER_UNDER_TEST`.
- `test_consumer_required_helper_l29_skip_r1_regression.sh` — the CON-222/CON-223 guard for the `L29` leg and
  the `77` contract; it asserts this file's skipped verdict *and* kills mutants that would hide it.
- `scripts/lib/safe_rm.sh` — `safe_rm_rf`, restricted to the single temp root.
