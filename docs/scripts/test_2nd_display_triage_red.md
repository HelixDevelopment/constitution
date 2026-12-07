# test_2nd_display_triage_red.sh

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

`test_2nd_display_triage_red.sh` is the T092 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 3) for
T101's triage of the **13-item 2nd-display defect family**. It pins the **expected post-triage state** T101
must produce — T092's own task line: *"every one of the 13 items carries a verdict with an evidence path"* —
and it proves the **R1:66 control needle**: a title-only search misses a known body-text/evidence-file match,
so a correct triage (and this test's own checker) reads bodies and evidence files, **never titles alone**.

The RED baseline was confirmed live against the real tracker on 2026-09-29: none of the 13 items carried any
`item_history` row matching the closed-set verdict vocabulary the file defines, so every one of the 13 `chk()`
calls in the "Core RED assertion" section was expected to FAIL that day. The file does **not** perform the
triage — that is T101's own later, separate, `[SERIAL]` job, applied through the existing tracker writer
`constitution/scripts/workable-items/bin/workable-items` after a §9.2 backup.

## Prerequisites

- `bash`, a readable `docs/workable_items.db` (SQLite), and `sqlite3`.
- Read access to the 13 items' bodies and their evidence files; the test is **strictly READ-ONLY** against the
  tracker throughout (§11.4.240 — the author of this RED test never performs the mutation it gates).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_2nd_display_triage_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every one of the 13 items carries a verdict from the closed-set vocabulary with an evidence path. |
| `1` | At least one `chk()` failed — today's expected RED state. |
| `2` | `mktemp -d` failed (`TMPDIR` unusable). |
| `130` / `143` | Killed by `SIGINT` / `SIGTERM`; the trap reaps children, removes the temp dir, then re-raises. |

Only `0`/`1`/`2` are emitted by the assertions. A caller must not read `1` as a tool fault: in the RED phase
`1` is the *expected* verdict and the test's job is to stay RED until T101 lands.

## Internal behaviour

- **The verdict vocabulary is a closed set** the file defines, and each of the 13 items must carry a verdict
  drawn from it plus an evidence path. That maps onto §11.4.214's three triage outcomes (recurrence → linked +
  reopened / distinct → candidate link kept / undetermined → evidence named).
- **The control needle is the load-bearing mechanism**: the file demonstrates that a title-only search misses
  a known body-text/evidence-file match. That is why the checker queries `item_history` and evidence files
  rather than item titles — a checker that searched titles alone would report all 13 as untriaged forever.
- **Strict read-only**: no `UPDATE`/`INSERT` against `docs/workable_items.db`. T101 performs the mutations; this
  file only observes them, so the author of the gate is not the author of the change.
- **Per-item `chk()` calls rather than one aggregate assertion**, so the output names which item is still
  untriaged.

## Edge cases

- **A missing tracker DB** fails inside the queries; `UNCONFIRMED:` whether that surfaces as a skip or a plain
  FAIL — the header defines no skip path for it.
- **A present-but-empty `item_history` table** is indistinguishable from "no triage performed" here.
- **An item whose evidence path exists but is unreadable** is not detected; the assertion is on the recorded
  path, not on the file's readability.
- **Not covered:** the triage itself, and whether an applied verdict is *correct* — only that a verdict of the
  right vocabulary with an evidence path exists.

## Related scripts

- `constitution/scripts/workable-items/bin/workable-items` — the single tracker writer T101 must use.
- `test_alias_spread_red.sh`, `test_affected_set_red.sh` — sibling RED baselines in the same fastcycle batch.
- `consumer_required.sh` — the helper this family uses when the tracker DB is absent altogether.
