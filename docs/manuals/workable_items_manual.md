# Workable-Item Tracker — User Manual

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |
**Status summary:** Reference manual for `scripts/workable-items/`: the mental model, the data model with its closed vocabularies, every subcommand with its real flags, and the exit codes.
**Authority:** Constitution §11.4.93 (SQLite SSoT) and the anchors it composes (§11.4.15, §11.4.16, §11.4.19, §11.4.21, §11.4.33, §11.4.34, §11.4.54, §11.4.90, §11.4.149, §11.4.176, §11.4.226, §11.4.292). Where this manual and the code disagree, the code governs — and the disagreement is a defect in this manual.
**Scope:** Universal (§11.4.17). Every project-specific value (DB path, id prefix, markdown paths) is consumer DATA.

Related: [task guide](../guides/workable_items_guide.md) · [FAQ](../faq/workable_items_faq.md) · script companions [intake_lint](../scripts/README.md) · `scripts/workable-items/README.md` (implementation notes)

## Table of contents

- [1. The mental model](#1-the-mental-model)
- [2. Layout and the one file that matters](#2-layout-and-the-one-file-that-matters)
- [3. The data model](#3-the-data-model)
- [4. The closed vocabularies](#4-the-closed-vocabularies)
- [5. The §11.4.292 reproduction gate](#5-the-114292-reproduction-gate)
- [6. Subcommand reference](#6-subcommand-reference)
- [7. Exit codes](#7-exit-codes)
- [8. Worked read-only observations](#8-worked-read-only-observations)
- [9. What this tool does not do](#9-what-this-tool-does-not-do)

## 1. The mental model

Hold four facts and the rest follows.

1. **One SQLite database is the single source of truth.** `docs/workable_items.db`. Every other surface — `docs/Issues.md`, `docs/Fixed.md`, their summaries, HTML, PDF, DOCX — is *generated output* derived from that database. The database is not a cache of the markdown; the markdown is a rendering of the database.
2. **Markdown is an input only during an import.** `sync md-to-db` parses the two tracker documents and upserts rows. `sync db-to-md` and `export` go the other way. A hand edit to `Fixed.md` is not a state change until something imports it — so if you edit markdown by hand and never import, you have created drift, not state.
3. **Every change is an audited, single-writer operation.** Nothing writes the DB except this one binary. Each write also appends an `item_history` row, which is why the history table is the place to look when you need to know who moved an item and why.
4. **Closure is the constrained transition.** Most subcommands are ordinary field edits; closure is the one that runs a gate (section 5). Practically every surprise in this tool is a closure being refused.

`atm_id` is the ticket identifier (Constitution §11.4.54): monotonic, never renumbered, never reused. A ticket can legitimately exist **twice** — once as a tombstone row in `Issues` and once as the closure row in `Fixed` — so the identity of a row is the *pair* `(atm_id, current_location)`, not `atm_id` alone.

## 2. Layout and the one file that matters

| Path | What it is |
| --- | --- |
| `scripts/workable-items/bin/workable-items` | The built binary. This manual documents the binary, not a wrapper. |
| `scripts/workable-items/cmd/workable-items/` | Go source: one file per subcommand family. |
| `scripts/workable-items/schema.sql` | The DDL as a readable reference mirror. **Not** what the binary applies — see the note below. |
| `scripts/workable-items/cmd/workable-items/schema_embed.sql` | The DDL the binary actually applies (embedded into the executable). |
| `docs/workable_items.db` | The live tracker database in this repository. |
| `scripts/workable-items/mutation/` | Paired §1.1 mutation runners for the tracker's own guards. |

> **The two DDLs agree, and `schema.sql` is a generated mirror.** It used to drift: until 2026-12-07 it seeded `meta.schema_version = '4'`, carried 32 `items` columns and had no `test_diary` table, while the embedded schema the binary applies seeded `'8'`. It has since been regenerated from `schema_embed.sql`, and from `PRAGMA foreign_keys` to EOF the two files are now **byte-identical** (`schema.sql` lines 171-604 == `schema_embed.sql` lines 17-450). Both seed `'8'`, and the live database reports `8`.
>
> `schema_embed.sql` is still the authority — it is the copy every `openDB` re-execs and the one the migrations build on; `schema.sql` exists because three tools read that path and cannot read the embedded copy. Do not hand-edit the mirror's body: edit `schema_embed.sql` and regenerate, or the mirror invariant breaks. One measured difference from the live database remains and **must stay**: a fresh create from either DDL alone has **0** `idx_items_*` indexes, while the live database has **11**, because the engine creates them in `db.go` after `migrateColumns` has ensured each column exists. Moving them into the DDL would make a legacy database unopenable — see the `INDEX-OBJECT PARITY` note at the top of `schema.sql`.

Verify which binary you are actually invoking:

```bash
ls -l scripts/workable-items/bin/workable-items scripts/workable-items/bin/workable-items-linux
cat  scripts/workable-items/bin/.source.sha256
```

The digest covers every `*.go`, `go.mod`, `go.sum` and every `go:embed` input (derived from the `//go:embed` directives: today `schema_embed.sql` and `history_effects.json`); `scripts/workable-items/source_hash.sh --check` recomputes it and says `OK` or `STALE` ([guide](../scripts/source_hash.md)).

## 3. The data model

Eight tables. `PRAGMA journal_mode = WAL`, `synchronous = NORMAL`, `foreign_keys = ON`.

| Table | Purpose | Key |
| --- | --- | --- |
| `items` | The primary registry: one row per item per *current location*. | `PRIMARY KEY (atm_id, current_location)` |
| `item_history` | Append-only audit log; every state transition lands here. | `id INTEGER PRIMARY KEY AUTOINCREMENT` |
| `obsolete_details` | The §11.4.90 triple-check record for an `Obsolete` item. | `atm_id` |
| `operator_block_details` | The §11.4.21 WHAT / WHY / UNBLOCK / WHO record for `Operator-blocked`. | `atm_id` |
| `firebase_metadata` | Per-item Firebase telemetry (§11.4.47): issue ids, console URL, cluster hash, KPI, funnel. | `atm_id` |
| `logic_groups` | Group-atomic track assignment (§11.4.176): one group a track may claim. | `group_id` |
| `group_paths` | File-scope manifest: repo-relative globs owned by a group (§11.4.191). | `(group_id, path_glob)` unique |
| `doc_segments` | The byte-identical-round-trip ledger: the source document decomposed into ordered `item` and `raw` segments. | `(document, seq)` unique |
| `meta` | Schema version and last-sync state. | `key` |
| `repro_gate_exemptions` | Items already closed when the §11.4.292 closure gate was armed. | `(atm_id, representation)` |

### `items` — the columns that carry behaviour

| Column | Notes |
| --- | --- |
| `atm_id`, `type`, `status` | The identity and the two closed vocubularies (section 4). |
| `severity` | Informational. **Not** a closed set. |
| `title` | The full H2 heading text, including the id token. |
| `description` | Created items must clear the §11.4.91 floor: ≥ 6 words **or** ≥ 40 characters, enforced at insert. |
| `forensic_anchor`, `closure_criteria`, `composes_with` | Body material; `composes_with` is a JSON-encoded array. |
| `destination`, `logic_group` | Group-atomic assignment. `NULL` means *not yet classified*, never "no group". `destination` is `main` or `feature:<slug>`. |
| `created_by`, `assigned_to` | Attribution. Empty string is the legacy "no attribution recorded" default — it is not a user. |
| `current_location` | `Issues` or `Fixed`. The closure mover flips this. |
| `body_md` | The verbatim markdown block this row was parsed from. This is what makes the round trip byte-identical: `db-to-md` concatenates `body_md` for items and `doc_segments.raw` for prose. |
| `reproduction_*`, `investigation_*` | The §11.4.292 records (section 5). Eleven columns. |
| `created_at`, `last_modified` | Row timestamps. `created_at` is not an event time; see `item_history.occurred_at` for that. |

### `item_history` — read this when you need the story

`event_type` ∈ `{Opened, Updated, Reopened, Fixed, Implemented, Completed, Obsolete}`. Three distinctions matter:

- `by` ∈ `{AI, User, NULL}` with `on_date` and, for reopen/obsolete, a closed-set `reason` plus `evidence_path`.
- `occurred_at` is the event's **own provable time**, distinct from `created_at` (the row-insert wall clock). It is `NULL` unless a requester supplied it or a provable artefact backfilled it. `occurred_at_source` records `commit:<sha>`, `evidence:<path>`, `registry:<field>`, or the literal `UNKNOWN` — so "no time was knowable" is machine-distinguishable from "column not set".
- Closure events are the ones that pair with a `Fixed`-location row. A non-closure history row is never a closure, which is what `correct-history-evidence` checks before it rewrites anything.

## 4. The closed vocabularies

These are enforced by `CHECK` constraints, the Go layer, or both. Passing anything else is a usage error, not a silent coercion.

| Concept | Values |
| --- | --- |
| `items.type` (§11.4.16) | `Bug`, `Feature`, `Task` |
| `items.status` (§11.4.15/§11.4.21/§11.4.33/§11.4.90) | `Queued`, `In progress`, `Ready for testing`, `In testing`, `Reopened`, `Operator-blocked`, `Fixed (→ Fixed.md)`, `Implemented (→ Fixed.md)`, `Completed (→ Fixed.md)`, `Obsolete (→ Fixed.md)` — **ten** values |
| `items.current_location` | `Issues`, `Fixed` |
| `items.reproduction_state` (§11.4.292) | `UNSET`, `UNREPRODUCED`, `reproduced-live`, `reproduced-host-fixture`, `not-reproducible-with-evidence`, `blocked-no-device-with-recorded-blocker` |
| `items.reproduction_surface` | `live-target`, `host-only` (or `NULL`) |
| `items.investigation_state` | `UNSET`, `not-started`, `in-progress`, `root-cause-found-with-evidence`, `root-cause-unconfirmed`, `closed-no-defect` |
| `item_history.event_type` | `Opened`, `Updated`, `Reopened`, `Fixed`, `Implemented`, `Completed`, `Obsolete` |
| `obsolete_details.reason` (§11.4.90) | `superseded-by-design-change`, `superseded-by-later-mandate`, `feature-removed`, `duplicate-of`, `unsupported-topology` |
| `logic_groups.state` | `open`, `in-progress`, `group-complete` |
| `diary --tested-by` (§11.4.149) | `User`, `Operator`, `AI-agent`, `HelixQA` |
| `diary --result` | `PASS`, `FAIL`, `SKIP` |
| `--status` on `close` (§11.4.33) | `fixed`, `implemented`, `completed`, `obsolete` — and the keyword must match the item's Type: `Bug`→`fixed`, `Feature`→`implemented`, `Task`→`completed`. `obsolete` is valid for any Type. |

One input alias exists on the reproduction state: `blocked-no-device` is accepted on a flag or an import cell and normalised to the long form. The long form is what is stored, rendered and quoted. Do not store the alias.

## 5. The §11.4.292 reproduction gate

This is the behaviour that surprises people, and it is correct. Read this section before you are puzzled by a refusal.

**The rule in one sentence:** a *verified* closure (`fixed`, `implemented`, `completed`) of an item whose reproduction record is not labelled `REPRODUCED` is refused, before anything is written.

Three things are being separated:

| Label | Meaning |
| --- | --- |
| `UNSET` | The record was never assessed. Not the same as "unreproduced". |
| `UNREPRODUCED` | A record exists but does not establish a reproduction. The item may stay `Ready for testing` / `In testing` — it may not reach a **verified** terminal status. |
| `REPRODUCED` | Computed, never stored: the record satisfies every requirement below. |

**What makes a `reproduced-*` record label as `REPRODUCED`.** All five fields must be present and non-empty:

1. `surface` (`live-target` or `host-only`)
2. `evidence`
3. `red-command`
4. `env`
5. `signature`

Plus two disqualifiers:

- any detail field whose value begins with `UNCONFIRMED` forces `UNREPRODUCED`;
- `reproduced-host-fixture` on a `live-target` surface forces `UNREPRODUCED` — a live-target defect reproduced only on a fixture stays unreproduced until its live RED exists.

**Also refused:** once the gate is armed (`states freeze`), a **Bug** closed to a verified status with `reproduction_state = UNSET` is refused too, unless the item carries a `repro_gate_exemptions` row (arming exempts items already closed at that moment).

**Not refused:** an `Obsolete` closure is judged later, by `validate`, against its §11.4.90 reason. `Obsolete` with reason `not-reproducible` additionally requires `reproduction_state = not-reproducible-with-evidence`.

Check whether the gate is armed, and when:

```bash
sqlite3 docs/workable_items.db \
  "select key, value from meta where key like 'repro_gate%';"
```

Measured in this repository on 2026-12-04:

```text
repro_gate_armed_at|2026-12-04T16:16:36Z
repro_gate_armed_by|Conductor
```

The gate is **live here**. Arm it deliberately, once, with `states freeze`; it is not a per-item switch, and it exempts what is already closed rather than retro-failing history.

## 6. Subcommand reference

Run `workable-items --help` for the same list the binary prints. `--help` exits 0; an unknown subcommand prints the help and exits 1.

### Sync and inspection

| Command | Flags | Touches the DB? |
| --- | --- | --- |
| `sync md-to-db` | `--db <p>` `[--issues <p>]` `[--fixed <p>]` | yes (upsert) |
| `sync db-to-md` | `--db <p>` `[--out-issues <p>]` `[--out-fixed <p>]` | no (writes markdown) |
| `diff` | `--db <p>`, plus `--issues <p>` or `--fixed <p>` | no |
| `diff --db-only` | `--db <p>` | no |
| `validate` | `--db <p>` | no |
| `repair-bodies` | `--db <p>` `[--dry-run]` | yes unless `--dry-run` |
| `report` | `--db <p>` one of `--by-type` `--by-status` `--by-severity` `--by-assigned` `--by-creator` `--obsolete-audit` | no |
| `export` | `--db <p>` `[--out-dir <d>]` `[--issues <p>]` `[--fixed <p>]` `[--out-issues <p>]` `[--out-fixed <p>]` | no (writes docs + HTML/PDF/DOCX) |
| `version-tags` | `--db <p>` `--repo <p>` `[--issues <p>]` `[--fixed <p>]` | yes (persists the tag column) |

`diff` deliberately refuses to answer "in sync?" without reading markdown: without `--issues`/`--fixed` (or `--db-only`) it exits 1 and says why. A DB-vs-markdown verdict that read no markdown would be a §11.4.201 false-pass, so the refusal is the feature.

### Item lifecycle

| Command | Flags |
| --- | --- |
| `add <type> <severity>` | `--db` `--title` `--description` `[--id]` `[--prefix <P>]` `[--created-by]` `[--assigned-to]` plus the §11.4.292 record flags below |
| `update --id <ID>` | `--db` and any of `--title` `--severity` `--description` `--type` `--status` `--created-by` `--assigned-to` `--location` (Issues or Fixed) plus the state flags and `--states-updated-by` |
| `close <atm-id>` | `--db` `--status` (fixed, implemented, completed, or obsolete) `--evidence <p>` |
| `reopen --id <ID>` | `--db` `--why` `--who` (AI or User) `--when <ISO>` `--incident <p>` `[--location]` |
| `move --id <ID>` | `--db` `--to` (Issues or Fixed) `--why` `[--status <S>]` `[--evidence <p>]` — sets `Status=Reopened` with §11.4.34 attribution |
| `block --id <ID>` | `--db` `--details` `[--why]` `[--unblock]` `[--who]` `[--location]` — sets `Status=Operator-blocked` with §11.4.21 details |
| `obsolete-details <atm-id>` | `--db` `--since <ISO>` `--reason` `--superseding` `--evidence` |

The §11.4.292 record flags (accepted by `add` and `update`):

```text
--reproduction-state S          --reproduction-surface live-target|host-only
--reproduction-evidence P       --reproduction-red-cmd C
--reproduction-green-cmd C      --reproduction-env E
--reproduction-signature T      --reproduction-blocker T
--investigation-state S         --investigation-root-cause T
--investigation-evidence P
--states-updated-by <who>       [--states-updated-at <RFC3339Z>]
```

### States

| Command | Flags | Notes |
| --- | --- | --- |
| `states import` | `--db` `--tsv <file>` `--by <who>` `[--at]` `[--dry-run]` | One transaction, all-or-nothing, idempotent |
| `states freeze` | `--db` `--by <who>` `[--at]` `[--dry-run]` | Arms the closure gate once; exempts already-closed items |

The import TSV must carry this exact tab-separated header, in this order:

```text
atm_id  location  reproduction_state  reproduction_surface
```

An empty state cell means "leave the block unchanged" and is an error if a detail cell alongside it is set. An unknown state is refused with the closed set named in the message.

### Diary (§11.4.149)

| Command | Flags |
| --- | --- |
| `diary add --id <atm>` | `--db` `--tested-by` `--result` `[--detail]` `[--observations]` `[--evidence path]` `[--feature-class]` `[--action-taken]` `[--status-from]` `[--status-to]` `[--date-time ISO]` |
| `diary list --id <atm>` | `--db` |
| `diary summary` | `--db` `[--id <atm>]` |

`--result PASS` requires evidence that actually exists on disk. A PASS without a resolvable artefact is refused.

### Groups and assignment (§11.4.176 / §11.4.191)

| Command | Purpose |
| --- | --- |
| `group add <group_id> <destination> <priority>` | `--title` `[--state]` `[--scope-note]` `[--roadmap-ref]` `--db` |
| `group list` | `[--destination]` `[--state]` `--db` (read-only) |
| `group set <group_id>` | edit fields, or `--item <ATM-ID> --group <group_id>` to classify one item |
| `group state <group_id> <open\|in-progress\|group-complete>` | raw setter |
| `group branch <group_id>` | `[--repo <dir>]` `[--print-only]` — sanctioned `feature/<slug>` mint |
| `validate-groups` | group-atomic invariants |
| `assign next-group --track T --destinations D1,D2` | `--claim-script <path>` `[--ttl]` `--db` |
| `assign next-item --track T --group <group_id>` | `[--exclude ID1,ID2]` `--db` |
| `assign group-complete <group_id>` | `--db` |
| `classify --propose` | `--db` `[--out <path-prefix>]` — writes a review file, never the DB |

### Custody, intake and repair

| Command | Purpose |
| --- | --- |
| `closure-check` | `--config` `--item` `--to` `--attempt` `--out` — **dry-run** status-custody seam; read-only on the tracker |
| `intake-match` | `--config` `--report` `--out` `[--apply]` — §11.4.214 dedup matcher |
| `correct-history-evidence` | `--db` `--atm-id` `--history-id` `--evidence-path` `[--reason]` |
| `restore-created-at` | `--db` `--id` `--value` `--evidence` `--evidence-sha256` `--reason` `[--location]` `[--representation]` `[--by]` `[--dry-run]` |

`closure-check` is the dry-run face of the custody seam. It writes a decision JSON (`ACCEPTED` or a refusal) and never touches the tracker. It is **not** wired into `close` — see section 9.

## 7. Exit codes

Captured from the binary and the source; there is no per-subcommand code zoo.

| Code | Meaning | Seen on |
| --- | --- | --- |
| `0` | Success. For `assign next-group` / `next-item`: a candidate **was** found and claimed. | everything |
| `1` | Usage error, missing required flag, or an outright refusal (including every §11.4.292 refusal and every guard refusal). Nothing was written. | everything |
| `3` | `assign` only: **no candidate right now** — a legitimate, non-error outcome, deliberately distinct from `0` and `1` so a caller can tell "nothing to do" from "broken". Chosen to match `multitrack_claim.sh`'s own exit-3 convention. | `assign next-group`, `assign next-item` |

Two refusals are exit `1` but carry an explicit `correct command:` hint in the message (the type↔status mismatch guard). Read the message, not just the code.

## 8. Worked read-only observations

Measured 2026-12-06 against the live database, **read-only in place** (every command below only
reads; copying the DB elsewhere is not needed, and a copy is actively misleading — see the note
under the block):

```bash
scripts/workable-items/bin/workable-items validate --db docs/workable_items.db
# validate: OK — 637 items, all invariants satisfied          (exit 0)

scripts/workable-items/bin/workable-items diff --db docs/workable_items.db --db-only
# diff: DB-internal checks passed — 637 item(s) inspected; no Markdown compared (--db-only)

scripts/workable-items/bin/workable-items report --db docs/workable_items.db --by-status
```

```text
Workable items by Status:
  Queued                      489
  Fixed (→ Fixed.md)          45
  Completed (→ Fixed.md)      40
  In progress                 37
  Ready for testing           16
  Implemented (→ Fixed.md)    3
  Obsolete (→ Fixed.md)       3
  Operator-blocked           2
  Reopened                    2
  -------------------------------
  TOTAL                       637
```

By type: `Task 435`, `Bug 179`, `Feature 23`. By location: `Issues 546`, `Fixed 91`. Reproduction states in this DB: `UNSET 491`, `reproduced-host-fixture 85`, `UNREPRODUCED 46`, `reproduced-live 15`. `logic_groups` is empty (0 rows) — the group machinery exists here but is unpopulated.

**Do not copy the DB to `/tmp` first.** The §11.4.294 state columns carry evidence paths that
`validate` resolves **relative to the directory holding the DB**, so a copy elsewhere reports every
one of them unresolvable (measured 2026-12-06: 253 such findings on a `/tmp` copy of a database that
validates cleanly in place). The earlier form of this section told you to copy; that recipe no
longer produces `OK` and the "failures" it printed were an artefact of the copy, not defects.

Note what the tally teaches: `In testing` is a valid status with **zero** rows here, and `Reopened`
once read zero too — it reads `2` at this measurement. An absent row in a tally is not evidence that
the status is unused by the vocabulary, and a quoted tally is a dated measurement, not a constant.

## 9. What this tool does not do

- **It does not gate `close` on `closure-check`.** `closure-check` is a dry-run seam with its own decision contract; nothing in `close` invokes it. The gate `close` enforces is the §11.4.292 reproduction gate plus the type↔status vocabulary guard. `UNCONFIRMED:` whether a later phase wires the custody seam into the close path — the source comment says it is out of that file's scope, and no test in the tree exercises the wiring.
- **It does not resolve the contract file it cites.** `closure-check`'s help text points at `contracts/closure-refusal.md`; no such file exists in this repository (measured: content search finds the string only inside scripts and tests, and the path itself is absent). The behaviour is defined by `closure_seam.go` and its tests.
- **It does not notify anyone.** No mail, no issue creation, no webhook. Attribution columns exist; delivery is somebody else's job.
- **It does not edit prose for you.** `export` regenerates whole documents from the DB; hand-added prose survives only if it was captured as a `doc_segments.raw` row by an import.
- **It does not validate semantic truth.** `validate` checks closed sets, invariants and the §11.4.91 description floor. It cannot tell whether a description is honest.
