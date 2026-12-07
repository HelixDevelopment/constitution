# Workable-Item Tracker — FAQ

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-07T17:24:49Z |
| Status | active |
**Status summary:** Concrete answers to recurring questions about `scripts/workable-items/`, including the honest "this does not do X" answers and the known limits.
**Authority:** Constitution §11.4.93 and the composed anchors named in the [manual](../manuals/workable_items_manual.md). Measured statements below were captured on 2026-12-04 from the binary, the source and a copy of the live database; anything I could not verify is marked `UNCONFIRMED:`.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/workable_items_manual.md) · [task guide](../guides/workable_items_guide.md)

## Table of contents

- [Orientation](#orientation)
- [Closure and the reproduction gate](#closure-and-the-reproduction-gate)
- [Drift, sync and round trips](#drift-sync-and-round-trips)
- [Exit codes and automation](#exit-codes-and-automation)
- [Groups and assignment](#groups-and-assignment)
- [Known limits](#known-limits)

## Orientation

**1. Is the database or the markdown the source of truth?**
The database. `docs/workable_items.db` is authoritative; `Issues.md`, `Fixed.md`, their summaries, HTML, PDF and DOCX are generated from it. Markdown is read only during an import (`sync md-to-db`). A hand edit to markdown that is never imported is drift, not state.

**2. Why can one ticket id appear twice?**
Because the row identity is `(atm_id, current_location)`, not `atm_id`. A closed ticket legitimately exists as a tombstone row in `Issues` and again as the closure row in `Fixed`. Queries that assume `atm_id` alone is unique will double-count.

**3. How many items are there, and does the number mean anything?**
In this repository, 605 (measured: 553 in `Issues`, 52 in `Fixed`). The number is a census, not a health metric. `validate: OK — 605 items, all invariants satisfied` means the closed sets and invariants hold — it says nothing about whether any description is honest.

**4. Which statuses exist, and why did the schema comment once say eight?**
Ten: `Queued`, `In progress`, `Ready for testing`, `In testing`, `Reopened`, `Operator-blocked`, `Fixed (→ Fixed.md)`, `Implemented (→ Fixed.md)`, `Completed (→ Fixed.md)`, `Obsolete (→ Fixed.md)`. The comment used to read "(8 values)" while listing all ten; that count was a documentation defect and has been corrected to "(10 values)" in both DDLs. The list and the `CHECK` constraint were always correct.

**5. Do all ten appear in practice?**
No. In this database `In testing` and `Reopened` have zero rows. An empty line in a `report --by-status` tally means "no rows right now", never "not a valid status".

## Closure and the reproduction gate

**6. I have a genuinely verified fix and `close` still refuses. Why?**
Because "verified" here is a claim about evidence, and the tool checks it. A verified closure (`fixed` / `implemented` / `completed`) of an item whose reproduction record is not labelled `REPRODUCED` is refused before anything is written. This is correct behaviour, not a bug: an unreproduced item may be `Ready for testing` / `In testing` (provisional), never verified.

**7. What exactly makes a record `REPRODUCED`?**
Five fields present and non-empty — `surface`, `evidence`, `red-command`, `env`, `signature` — plus two disqualifiers: any detail whose value begins with `UNCONFIRMED`, and `reproduced-host-fixture` on a `live-target` surface. The label is computed from the record every time; it is never stored, so you cannot set it directly.

**8. Can I set `REPRODUCED` by hand?**
No, and that is deliberate. Setting the state to `reproduced-live` with a missing `env` yields a record that *computes* to `UNREPRODUCED`, and the refusal message lists the missing fields. Filling the fields is the only path.

**9. My item is a `Bug` with no reproduction record at all. Why is that also refused?**
Because the closure gate is armed in this repository (`meta.repro_gate_armed_at = 2026-12-04T16:16:36Z`, armed by `Conductor`). Once armed, a `Bug` closed to a verified status with `reproduction_state = UNSET` is refused unless it is exempt. Arming exempted everything already closed at that moment, so nothing historical was retro-failed.

**10. How do I make the refusal go away for a legacy item?**
By recording the truth: either a reproduction record that earns the label, or an honest `not-reproducible-with-evidence` + an `Obsolete` closure with reason `not-reproducible`. Do not fabricate fields to satisfy the gate — the label exists precisely to prevent a fabricated `REPRODUCED`. `repro_gate_exemptions` is written by `states freeze` for already-closed items; it is not a per-item escape hatch you are meant to use.

**11. Does `Obsolete` go through the same gate?**
Not the same path. `Obsolete` is not a verified closure; it is judged later by `validate` against its §11.4.90 reason. One special case: reason `not-reproducible` additionally requires `reproduction_state = not-reproducible-with-evidence`. `Obsolete` with any of the five §11.4.90 reasons is accepted for any Type.

**12. Why does `close` reject my `--status` keyword for a Feature?**
§11.4.33 is type-aware: `Bug`→`fixed`, `Feature`→`implemented`, `Task`→`completed`, and `obsolete` for any Type. The refusal prints the corrected command verbatim — copy that line.

**13. Does `close` also run `closure-check`?**
No. `closure-check` is a read-only dry-run of the status-custody seam: it writes a decision JSON and never touches the tracker. The source states the wiring is out of that file's scope, and no test in this tree exercises it. So the gate `close` enforces is the §11.4.292 reproduction gate plus the type↔status guard. `UNCONFIRMED:` whether a later phase wires the custody seam in.

## Drift, sync and round trips

**14. `diff` refuses to run. Is that a bug?**
No. `diff` requires at least one markdown path (`--issues` or `--fixed`) or the explicit `--db-only` flag, and exits 1 otherwise with a message saying why. A "DB vs markdown" verdict that read no markdown would be a false pass, so the refusal is the feature.

**15. Which direction should I sync?**
Whichever surface is authoritative for the change you are making. Markdown was hand-edited and is right → `sync md-to-db`. Markdown was damaged and the DB is right → `sync db-to-md` (or `export`). When unsure, `diff` first: it names the files it read.

**16. What does "byte-identical round trip" actually guarantee?**
That `md-to-db` then `db-to-md` reproduces the same bytes (modulo whitespace). It is achieved by storing the source block verbatim in `items.body_md` and the non-item prose in `doc_segments.raw`, then replaying both in order. It guarantees fidelity, not correctness: a faithful round trip of a wrong sentence is still wrong.

**17. `validate` passes but the documents look stale. Why?**
`validate` checks the database only. Document freshness is a separate step: run `export` (or the project's doc-sync wrapper) after any DB change. `close` and `update` do not regenerate markdown.

**18. What is `repair-bodies` for?**
Items whose `body_md` carries a stale `**Status:**` line, or whose body is empty while columns are populated. Dry-run first (`--dry-run`), then apply. It canonicalises bodies; it does not change columns or status.

**19. Is `schema.sql` the schema?**
Not the one that runs — but it is no longer *wrong*. `schema_embed.sql` is authoritative (it is what the binary embeds and re-execs). `schema.sql` is a generated mirror, and since 2026-12-07 its body is byte-identical to the embedded copy: both seed `meta.schema_version = '8'`, and the live DB reports `8`. Read `schema_embed.sql` for what exists. One expected difference: a fresh create from the DDL alone has no `idx_items_*` indexes (the engine creates all 11 in `db.go` after the columns exist, so a legacy DB stays openable).

## Exit codes and automation

**20. What exit codes should a wrapper handle?**
Three: `0` success, `1` usage/refusal (nothing written), `3` from `assign` only meaning *no candidate right now* — a legitimate empty result, not a failure. The 3 exists so a scheduler can distinguish "nothing to do" from "broken".

**21. Can I use it in `set -e` scripts?**
Yes, with the caveat that `assign` returning 3 will abort under `set -e`. Capture it explicitly: `if $WI assign next-item …; then …; else rc=$?; [ "$rc" -eq 3 ] && exit 0; fi`.

**22. Does it lock?**
Not at the database level. The binary exposes no advisory lock; it relies on SQLite WAL with `synchronous = NORMAL`, so concurrent writers are serialised by SQLite itself (a second writer waits or fails per SQLite semantics, not per a project mutex). The one flock in this area belongs to the *claim registry*, not the DB: `assign` delegates exactly-once claiming to the script named by `--claim-script` (conventionally `multitrack_claim.sh`), which holds its own flock critical section. "One writer" for the DB is therefore your wrapper's convention, not something the binary enforces.

## Groups and assignment

**23. `logic_groups` is empty. Is the group machinery broken?**
No; it is unpopulated in this repository (0 rows, measured). `group add` / `validate-groups` / `assign` work against whatever rows exist. An item with `logic_group` `NULL` means *not yet classified*, never "belongs to no group".

**24. What is `destination` versus `logic_group`?**
`destination` is the branch (`main` or `feature:<slug>`); `logic_group` is the mutually exclusive set the item belongs to. Both are `NULL` until classified. `group set --item <ATM-ID> --group <g>` classifies one item and inherits the group's destination.

**25. Does `classify --propose` change anything?**
It writes a review file and never the DB. That is its contract: classification is a proposal a human or a later gated step accepts.

**26. Why does `group branch` refuse my group?**
It only mints `feature/<slug>` from a group whose registered destination is a feature destination, refuses unknown groups, and is idempotent when the canonical branch already exists. Use `--print-only` to see what it would resolve without touching git.

## Known limits

**27. Is `closure-check` usable today?**
As a dry-run, yes: it evaluates a `ClosureAttempt` JSON against the cited item and writes `ACCEPTED` or a refusal, read-only on the tracker. Its help text cites `contracts/closure-refusal.md`, which does **not** exist in this repository (measured: the string appears only inside scripts and tests; the path is absent). The behaviour is defined by `closure_seam.go` and its tests — that missing citation is a documentation defect, tracked here rather than papered over.

**28. Does it validate the `validate`-only invariants of my mind?**
No. `validate` checks closed sets, the §11.4.91 description floor, group invariants and cross-references. It cannot check whether a title is meaningful or an evidence path tells the truth.

**29. Can I bypass a refusal with a direct `UPDATE`?**
You can, and it is a bad idea: the DB is the source of truth for every other surface, and a hand-written row skips the `item_history` row that audits and reopen accounting depend on. If a refusal is genuinely wrong, file it as a Bug with the exact stderr text.

**30. Does anything notify people about changes?**
No. No mail, no webhook, no issue creation. Attribution columns exist; delivery is somebody else's job.

**31. Is there an undo?**
No. There is no transaction log to roll back and no `un-close`. Keep a copy (`cp docs/workable_items.db /tmp/wi.db`) before a first-of-its-kind operation. The hardlinked-backup discipline of Constitution §9 is what protects you here; the tool does not.
