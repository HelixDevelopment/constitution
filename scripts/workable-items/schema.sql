-- workable-items DDL — §11.4.93 SQLite-SSoT for workable items
--
-- Canonical authority: constitution/Constitution.md §11.4.93
-- Forensic anchor: User mandate 2026-05-27.
--
-- ============================================================================
-- THIS FILE IS A GENERATED MIRROR. IT IS NOT THE SOURCE OF TRUTH.
-- ============================================================================
--
-- The DDL the engine actually executes is EMBEDDED in the binary:
--
--     scripts/workable-items/cmd/workable-items/schema_embed.sql
--
-- (Go `//go:embed`; see cmd/workable-items/db.go, "no runtime dependency on the
-- schema.sql file location"). That embedded copy is authoritative because it is
-- the one every `openDB` re-execs, and it is the one the migrations build on.
--
-- WHY THIS FILE EXISTS AT ALL. Three consumers read THIS PATH and cannot read
-- the embedded copy:
--
--   scripts/gates/cm_workable_items_db_present.sh          presence of the
--                                                          committed DDL (§11.4.77)
--   scripts/gates/cm_idempotency_db_level_unique_guard.sh  builds a scratch DB
--                                                          from this DDL, then
--                                                          asserts every table
--                                                          declares a real
--                                                          PRIMARY KEY / UNIQUE
--   scripts/testing/tests/test_generate_summaries.sh       builds its fixture DB
--                                                          from this DDL
--
-- Deleting this file would break those three. So it is a MIRROR, and the mirror
-- invariant below is what keeps it honest.
--
-- ----------------------------------------------------------------------------
-- THE MIRROR INVARIANT (check this whenever either file changes)
-- ----------------------------------------------------------------------------
--
-- Every line from `PRAGMA foreign_keys` to EOF below is BYTE-IDENTICAL to the
-- same range of schema_embed.sql. Verify:
--
--     diff <(sed -n '/^PRAGMA foreign_keys/,$p' scripts/workable-items/schema.sql) \
--          <(sed -n '/^PRAGMA foreign_keys/,$p' \
--                scripts/workable-items/cmd/workable-items/schema_embed.sql) \
--       && echo "MIRROR INTACT"
--
-- Regenerate (the whole file, header included):
--
--     { sed -n '1,/^-- THIS FILE IS A GENERATED MIRROR/p' scripts/workable-items/schema.sql
--       sed -n '/^-- ============================================================================$/,$p' \
--           scripts/workable-items/cmd/workable-items/schema_embed.sql
--     } > /tmp/schema.sql   # then move it into place
--
-- ...or, more simply, take the reliable route and rebuild from the embed body:
--
--     python3 - <<'PY'
--     import pathlib, re
--     root = pathlib.Path("scripts/workable-items")
--     head = (root / "schema.sql").read_text().split("PRAGMA foreign_keys", 1)[0]
--     body = ("PRAGMA foreign_keys" +
--             (root / "cmd/workable-items/schema_embed.sql").read_text().split("PRAGMA foreign_keys", 1)[1])
--     (root / "schema.sql").write_text(head + body)
--     PY
--
-- OWED (§11.4.197, tracked — not claimed shipped): a generator script under
-- scripts/workable-items/ plus a gate that asserts the mirror invariant, so
-- drift fails a build instead of relying on this comment. Until that lands the
-- invariant is honoured by hand at every change to schema_embed.sql.
--
-- ----------------------------------------------------------------------------
-- THE DIVERGENCE THIS MIRROR CLOSES (measured 2026-12-07, this checkout)
-- ----------------------------------------------------------------------------
--
-- Before this regeneration the file was NOT a mirror of the embedded DDL. It
-- had been left behind while the engine's schema moved on, and it was being
-- consumed by all three tools listed above as if it were the real DDL:
--
--                                  before            schema_embed.sql / live DB
--   meta.schema_version seed        4                 8
--   items columns                   32                38
--   test_diary table                absent            present
--   group_paths table               present           absent
--
-- The six `items` columns it lacked: closure_date, commit_ref, parent_atm_id,
-- representation, round, session_ref.
--
-- WHY THAT WAS DANGEROUS, not merely untidy (measured by experiment, not
-- inferred). A DB materialised from the old file and then opened by the engine
-- does NOT come out equal to production:
--
--   $ sqlite3 /tmp/stale.db < scripts/workable-items/schema.sql        # v4
--   $ scripts/workable-items/workable-items validate --db /tmp/stale.db
--   $ sqlite3 /tmp/stale.db "select value from meta where key='schema_version'"   # -> 8
--   $ sqlite3 /tmp/stale.db 'PRAGMA table_info(items)' | wc -l                    # -> 39
--
-- It reaches version 8, but with 39 `items` columns rather than 38, because a
-- v4-shaped `items` table lacks `representation`, which puts `openDB` on the
-- legacy `migrateRepresentationColumn` rebuild path (db.go); that rebuild
-- creates `items_new` with an unconditional `version_tags` column, so the
-- column materialises even though nothing ever asked for it. The phantom
-- `group_paths` table it also creates is never dropped. Result: a schema shape
-- the production database has never had, produced silently, by a file whose
-- whole purpose is to be the readable reference.
--
-- Measured, the other way round — `schema_embed.sql` + engine == the live DB,
-- exactly, with no difference in either direction:
--
--   items columns 38 == 38;  user tables 10 == 10;  schema_version 8 == 8;
--   comm -3 of the two `PRAGMA table_info(items)` name lists is empty.
--
-- That is the evidence for which DDL is authoritative. It is schema_embed.sql.
--
-- ----------------------------------------------------------------------------
-- group_paths — read this before wondering where the table went
-- ----------------------------------------------------------------------------
--
-- The old file declared a `group_paths` table (§11.4.191 file-scope manifest).
-- The live database has never had it, no Go code creates or queries it, and its
-- only references are prose comments in `cmd/workable-items/pathresolve.go` and
-- `scripts/hooks/guard-work-track-binding.sh`, plus that guard's own standalone
-- test fixture (`scripts/hooks/test_guard_work_track_binding.sh`, which builds
-- the table itself and does not read this file). It was a DECLARED-BUT-UNLANDED
-- table, not live schema, so the mirror does not carry it. §11.4.191's file-scope
-- manifest is still owed as real work — this note is where that is recorded, so
-- dropping the declaration does not drop the requirement. Tracked per §11.4.197;
-- NOT claimed implemented.
--
-- ----------------------------------------------------------------------------
-- INDEX-OBJECT PARITY — the one measured difference, and why it must STAY
-- (measured 2026-12-07 at this revision)
-- ----------------------------------------------------------------------------
--
-- A fresh create from THIS file ALONE (or from schema_embed.sql alone) is NOT
-- identical to the live database in INDEX OBJECTS. Tables, views, the 38
-- `items` columns and meta.schema_version (8) all match exactly; the difference
-- is the eleven `idx_items_*` secondary indexes:
--
--                                DDL alone        live DB / DDL + engine
--   named indexes on `items`          0                    11
--
-- The eleven are idx_items_assigned_to, idx_items_created_by,
-- idx_items_current_location, idx_items_destination, idx_items_investigation_state,
-- idx_items_logic_group, idx_items_parent, idx_items_reproduction_state,
-- idx_items_status, idx_items_status_type and idx_items_type. They are created
-- by the ENGINE, in `cmd/workable-items/db.go` (migrateColumns /
-- migrateStatesColumns) — which is exactly why the parity claim above is worded
-- `schema_embed.sql` + engine == live, NEVER DDL alone == live.
--
-- THEY MUST NOT BE MOVED INTO THE DDL. `openDB` re-execs this DDL on EVERY
-- open, including on a legacy database, and `CREATE INDEX IF NOT EXISTS
-- idx_items_parent ON items(parent_atm_id)` would reference a column that a
-- pre-v4 `items` table does not yet have — openDB would fail and the tracker
-- would become unopenable. The engine creates each index only AFTER
-- migrateColumns has ensured its column exists (see the NOTE that follows the
-- `items` CREATE TABLE below). Adding these statements here would be a
-- DATA-SAFETY REGRESSION, not a fix. Verify it holds; do not "complete" it:
--
--     sqlite3 /tmp/fresh.db < scripts/workable-items/schema.sql
--     sqlite3 /tmp/fresh.db "select count(*) from sqlite_master \
--       where type='index' and tbl_name='items' and sql is not null"   # -> 0
--     scripts/workable-items/workable-items validate --db /tmp/fresh.db
--     sqlite3 /tmp/fresh.db "select count(*) from sqlite_master \
--       where type='index' and tbl_name='items' and sql is not null"   # -> 11
--
-- The three consumers of this path that build a scratch DB from the DDL alone
-- therefore get a CORRECT but unindexed `items` table, which is sound for each:
-- the presence gate reads the file, the idempotency guard asserts PRIMARY KEY /
-- UNIQUE (declared in the DDL), and the summaries fixture needs correctness
-- rather than speed. No consumer asserts on index objects.
--
-- ============================================================================
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;       -- crash-resistant + concurrent read
PRAGMA synchronous = NORMAL;     -- balance durability vs throughput

-- ============================================================
-- §11.4.93 — items: primary registry
-- ============================================================
CREATE TABLE IF NOT EXISTS items (
    -- §11.4.54 ATM-NNN ticket identifier (monotonic, append-only, never
    -- renumbered, never reused). NOT a bare PRIMARY KEY: the SAME ticket id
    -- legitimately appears in BOTH trackers — a tombstone in Issues.md AND a
    -- closure row in Fixed.md (e.g. HXC-017). The identity is therefore
    -- (atm_id, current_location); see the composite PRIMARY KEY below.
    atm_id           TEXT NOT NULL,

    -- §11.4.16 Type closed-set
    type             TEXT NOT NULL CHECK (type IN ('Bug', 'Feature', 'Task')),

    -- §11.4.15 + §11.4.21 + §11.4.90 Status closed-set (10 values)
    status           TEXT NOT NULL CHECK (status IN (
                         'Queued', 'In progress', 'Ready for testing',
                         'In testing', 'Reopened', 'Operator-blocked',
                         'Fixed (→ Fixed.md)', 'Implemented (→ Fixed.md)',
                         'Completed (→ Fixed.md)', 'Obsolete (→ Fixed.md)'
                     )),

    -- Severity (informational only; not closed-set, but recommended)
    severity         TEXT,

    -- Heading line text (full H2 heading including code prefix per §11.4.54)
    title            TEXT NOT NULL,

    -- §11.4.91 description floor: ≥ 6 words OR ≥ 40 chars (enforced at insert)
    description      TEXT NOT NULL,

    -- Forensic anchor — verbatim user mandate or operator quote
    forensic_anchor  TEXT,

    -- Closure criteria (markdown body)
    closure_criteria TEXT,

    -- Composes-with cross-references — JSON array of §-letter or ATM-NNN refs
    composes_with    TEXT,                    -- JSON-encoded array

    -- Group-atomic track-assignment (docs/tracks/ASSIGNMENT_MECHANISM_DESIGN.md
    -- §3.1; §11.4.176/§11.4.119/§11.4.111 — v6). destination = the branch this
    -- item lands on ('main' | 'feature:<slug>'); logic_group = the single
    -- mutually-exclusive set the item belongs to. Referential integrity
    -- (logic_group -> logic_groups.group_id) is enforced at the Go layer by
    -- `validate-groups` (a later phase) — no DB-level FOREIGN KEY, consistent
    -- with the obsolete_details / operator_block_details / firebase_metadata
    -- precedent of Go-side-validated cross-references rather than SQL FK. Both
    -- columns are NULL until classified (one-time seeding, a later phase); NULL
    -- means "not yet classified", never "no group" — every item whose status is
    -- open MUST carry non-null values before it is dispatchable (a later
    -- phase's totality invariant). Additive + nullable: existing rows are
    -- unaffected (migrateColumns ADDs them on a pre-v6 DB).
    destination      TEXT,
    logic_group      TEXT,

    -- Participant attribution (§11.4.104 / Herald PARTICIPANT_ATTRIBUTION.md).
    -- created_by  = canonical handle that opened the item; assigned_to = canonical
    -- handle the item is assigned to. Canonical handle closed set: "Claude" (the
    -- system agent; never tagged), or a subscriber's @username. Empty '' = legacy
    -- item with no attribution recorded (back-compat default).
    created_by       TEXT NOT NULL DEFAULT '',
    assigned_to      TEXT NOT NULL DEFAULT '',

    -- Current document location for atomic-move discipline per §11.4.19
    current_location TEXT NOT NULL CHECK (current_location IN ('Issues', 'Fixed')) DEFAULT 'Issues',

    -- §11.4.93 byte-identical-round-trip mechanism: the verbatim raw Markdown
    -- block (Issues H2 item) or raw table row (Fixed) this item was parsed
    -- from. db→md regeneration concatenates these (interleaved with
    -- doc_segments raw prose) to reproduce the source byte-for-byte.
    body_md          TEXT,

    -- Representation discriminator (GAP A). The SAME ticket id can be present in
    -- the SAME tracker under TWO surface forms: a pipe-table closure ROW
    -- ('table') AND a detailed H2 SECTION ('section') — e.g. HXC-044 in Fixed.md.
    -- (atm_id, current_location) alone collided; the identity is therefore
    -- (atm_id, current_location, representation). Default 'section': CRUD-created
    -- items + every H2-form item are 'section'; only legacy pipe-table rows are
    -- 'table'. A DB materialised before this column carries the old 2-tuple PK
    -- and is rebuilt by migrateRepresentationColumn (lossless, idempotent).
    representation   TEXT NOT NULL DEFAULT 'section'
                     CHECK (representation IN ('section', 'table')),

    -- Per-item closure metadata (GAP B). Parsed FROM a Fixed.md pipe-table row
    -- (`| Closure | Title | Type | Status | Round | Commit(s) | Evidence |`) so
    -- db→md can SYNTHESIZE a pipe row from DB fields (not only replay raw
    -- body_md). NULL when the item has no pipe-table representation. Additive +
    -- nullable: existing rows are unaffected (migrateColumns ADDs them).
    closure_date     TEXT,
    round            TEXT,
    commit_ref       TEXT,

    -- §11.4.148/§11.4.149 sub-task hierarchy. A testing session against a parent
    -- item is itself a first-class workable item distinguished by a non-NULL
    -- parent_atm_id (the parent's id). session_ref is the human session label.
    -- NULL parent_atm_id = a top-level item. Back-compat: rows materialised under
    -- an older schema have these columns ADDed by migrateColumns (NULL = top-level).
    parent_atm_id    TEXT,
    session_ref      TEXT,

    -- §11.4.292 reproduce-first (v8): the reproduction + investigation state
    -- machines carried by EVERY item, rendered into body_md as one
    -- `**Reproduction:**` and one `**Investigation:**` record line (states.go).
    -- 'UNSET' = never assessed (no record line); a state is never invented.
    -- Closed sets mirror states.go reproStates / investigationStates /
    -- reproSurfaces (TestStates_SchemaCheckMatchesGoClosedSets pins them).
    -- Details are NULL when not recorded. Additive: a pre-v8 DB gets these
    -- columns from migrateStatesColumns (ALTER TABLE ADD COLUMN, idempotent).
    reproduction_state       TEXT NOT NULL DEFAULT 'UNSET'
                             CHECK (reproduction_state IN ('UNSET', 'UNREPRODUCED',
                                 'reproduced-live', 'reproduced-host-fixture',
                                 'not-reproducible-with-evidence',
                                 'blocked-no-device-with-recorded-blocker')),
    reproduction_surface     TEXT CHECK (reproduction_surface IS NULL OR
                                 reproduction_surface IN ('live-target', 'host-only')),
    reproduction_evidence    TEXT,
    reproduction_red_cmd     TEXT,
    reproduction_green_cmd   TEXT,
    reproduction_env         TEXT,
    reproduction_signature   TEXT,
    reproduction_blocker     TEXT,
    reproduction_updated_at  TEXT,
    reproduction_updated_by  TEXT,
    investigation_state      TEXT NOT NULL DEFAULT 'UNSET'
                             CHECK (investigation_state IN ('UNSET', 'not-started',
                                 'in-progress', 'root-cause-found-with-evidence',
                                 'root-cause-unconfirmed', 'closed-no-defect')),
    investigation_root_cause TEXT,
    investigation_evidence   TEXT,
    investigation_updated_at TEXT,
    investigation_updated_by TEXT,

    -- Timestamps
    created_at       TEXT NOT NULL DEFAULT (datetime('now')),
    last_modified    TEXT NOT NULL DEFAULT (datetime('now')),

    -- Composite identity: a ticket may be present in both trackers at once AND,
    -- within ONE tracker, under both a pipe-table row + an H2 section (GAP A).
    PRIMARY KEY (atm_id, current_location, representation)
);

-- NOTE: idx_items_parent (on items.parent_atm_id) is created in migrateColumns
-- AFTER the parent_atm_id column is ensured present — a CREATE INDEX here would
-- reference a not-yet-added column when an older (pre-v4) items table is opened.
--
-- Same reasoning applies to idx_items_logic_group / idx_items_destination
-- (v6, ASSIGNMENT_MECHANISM_DESIGN.md §3.1): both are created in migrateColumns
-- AFTER destination/logic_group are ensured present.

-- ============================================================
-- §11.4.93 — item_history: append-only audit log
-- Covers §11.4.34 Reopened attribution + §11.4.90 Obsolete attribution +
-- §11.4.42 iteration discipline state transitions.
-- ============================================================
CREATE TABLE IF NOT EXISTS item_history (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    atm_id           TEXT NOT NULL,

    -- Event type — closed-set
    event_type       TEXT NOT NULL CHECK (event_type IN (
                         'Opened', 'Updated', 'Reopened',
                         'Fixed', 'Implemented', 'Completed', 'Obsolete'
                     )),

    -- §11.4.34 source attribution
    by               TEXT CHECK (by IN ('AI', 'User', NULL)),

    -- ISO date
    on_date          TEXT NOT NULL,

    -- §11.4.34 / §11.4.90 closed-set Reason vocabulary
    reason           TEXT,

    -- Captured-evidence per §11.4.5 — path to artefact under qa-results/ etc.
    evidence_path    TEXT,

    -- T-A05 (SpecKit-004): the event's OWN provable occurrence time (UTC
    -- ISO-8601, seconds), DISTINCT from created_at (row-INSERT wall-clock
    -- time, §11.4.226 evidence-class-at-closure). NULL unless a requester
    -- supplied it or a provable artefact backfilled it. NEVER guessed
    -- (§11.4.6) and NEVER copied from created_at (§11.4.226). Additive +
    -- nullable: existing rows are unaffected (migrateItemHistoryOccurredAt
    -- ADDs it on a pre-existing DB, mirroring migrateColumns' pattern).
    occurred_at      TEXT,

    -- Provenance of occurred_at: "commit:<sha>", "evidence:<path>",
    -- "registry:<field>", or the literal "UNKNOWN" when occurred_at is
    -- NULL. Set automatically by recordHistoryWithTime — never left NULL
    -- itself, so an UNKNOWN time is always machine-distinguishable from an
    -- unset column.
    occurred_at_source TEXT,

    created_at       TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_item_history_atm_id ON item_history(atm_id);
CREATE INDEX IF NOT EXISTS idx_item_history_event_type ON item_history(event_type);

-- ============================================================
-- §11.4.90 — obsolete_details: triple-check evidence for Obsolete items
-- ============================================================
CREATE TABLE IF NOT EXISTS obsolete_details (
    atm_id                  TEXT PRIMARY KEY,

    -- ISO date of obsolescence determination
    since                   TEXT NOT NULL,

    -- §11.4.90 closed-set Reason vocabulary
    -- 'not-reproducible' = a reported defect that does NOT reproduce on the
    -- canonical tree/baseline (environment / isolated-worktree artifact), not a
    -- real product defect; triple_check_evidence captures the non-reproduction.
    reason                  TEXT NOT NULL CHECK (reason IN (
                                'superseded-by-design-change',
                                'superseded-by-later-mandate',
                                'feature-removed',
                                'duplicate-of',
                                'unsupported-topology',
                                'not-reproducible'
                            )),

    -- §-letter / ATM-NNN reference of the work that obsoleted this item
    superseding_item        TEXT NOT NULL,

    -- §11.4.90 triple-check: positive captured evidence (NOT bare assertion)
    triple_check_evidence   TEXT NOT NULL
);

-- ============================================================
-- §11.4.21 — operator_block_details: when Status=Operator-blocked
-- ============================================================
CREATE TABLE IF NOT EXISTS operator_block_details (
    atm_id                       TEXT PRIMARY KEY,
    what                         TEXT NOT NULL,
    why_exhausted_alternatives   TEXT NOT NULL,
    unblock_condition            TEXT NOT NULL,
    who                          TEXT
);

-- ============================================================
-- §11.4.47 — firebase_metadata: per-item Firebase-sourced telemetry
-- ============================================================
CREATE TABLE IF NOT EXISTS firebase_metadata (
    atm_id                 TEXT PRIMARY KEY,
    firebase_issue_ids     TEXT,           -- JSON array
    firebase_url           TEXT,
    stacktrace_cluster_hash TEXT,
    kpi                    TEXT,           -- Performance KPI ref
    funnel                 TEXT            -- Analytics funnel ref
);

-- ============================================================
-- docs/tracks/ASSIGNMENT_MECHANISM_DESIGN.md §3.2 (v6) — logic_groups: the
-- group-atomic track-assignment mechanism's authoritative group registry
-- (§11.4.176/§11.4.119/§11.4.111). A track claims ONE group_id at a time
-- (exactly-once, multitrack_claim.sh) and works every item whose
-- items.logic_group equals that group_id to full completion before freeing.
-- Referential integrity (items.logic_group -> logic_groups.group_id) is
-- enforced at the Go layer (a later phase's `validate-groups`) rather than a
-- SQL FOREIGN KEY, consistent with the rest of this schema's cross-reference
-- style (obsolete_details / operator_block_details / firebase_metadata). A
-- brand-new table: CREATE TABLE IF NOT EXISTS is naturally idempotent for both
-- a fresh DB and a pre-v6 DB re-opened after this change — no ALTER-TABLE-
-- style Go migration is needed for the table itself (unlike the two new
-- `items` columns above, which DO need migrateColumns' ADD COLUMN because
-- SQLite cannot conditionally add a column via CREATE TABLE IF NOT EXISTS).
-- ============================================================
CREATE TABLE IF NOT EXISTS logic_groups (
    -- Stable id, lowercase snake/kebab (§11.4.29), e.g. 'mistiq-vader-rebrand',
    -- 'audio-5.1-multichannel', 'video-bugs', 'urgent-main', 'unassigned-triage'.
    group_id     TEXT PRIMARY KEY,

    -- Human title (>= 6 words / §11.4.91 clarity floor).
    title        TEXT NOT NULL,

    -- The single branch every member of this group lands on: 'main' |
    -- 'feature:<slug>'. A group is homogeneous in destination (design §3.1
    -- destination-agreement invariant, Go-validated by a later phase).
    destination  TEXT NOT NULL,

    -- Lower = sooner. Derived from ROADMAP ordering; 'urgent-main' = 0.
    priority     INTEGER NOT NULL,

    -- Group lifecycle state machine (ASSIGNMENT_MECHANISM_DESIGN.md §4).
    -- 'open': >=1 open member, unowned. 'in-progress': exactly one track owns
    -- it (multitrack_claim.sh). 'group-complete': every member terminal +
    -- destination merge confirmed; the owning track has freed.
    state        TEXT NOT NULL DEFAULT 'open'
                 CHECK (state IN ('open', 'in-progress', 'group-complete')),

    -- Plain-language membership definition for audit — NOT a matcher (the
    -- defect this mechanism replaces was substring-matching free text; this
    -- field is documentation only, never consulted by the assigner).
    scope_note   TEXT,

    -- Pointer to the ROADMAP / priority-doc line that set this group's
    -- priority (audit trail for §11.4.66 operator-confirmed priorities).
    roadmap_ref  TEXT
);

CREATE INDEX IF NOT EXISTS idx_logic_groups_destination ON logic_groups(destination);
CREATE INDEX IF NOT EXISTS idx_logic_groups_state ON logic_groups(state);

-- ============================================================
-- §11.4.93 — doc_segments: ordered byte-identical-round-trip ledger
--
-- Each source document (Issues.md / Fixed.md) is decomposed into an
-- ordered sequence of segments. A segment is either:
--   kind='item' — a parsed workable item; raw text lives in items.body_md,
--                 referenced by atm_id. (Queryable + validatable.)
--   kind='raw'  — verbatim prose (preamble, prefix-convention section,
--                 inter-item separators, table header/footer) that is NOT
--                 a workable item; raw text lives in `raw`.
--
-- db→md walks this table in (document, seq) order, emitting raw segments
-- verbatim and item segments from items.body_md — reproducing the source
-- byte-for-byte (modulo trailing whitespace tolerance).
-- ============================================================
CREATE TABLE IF NOT EXISTS doc_segments (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    document    TEXT NOT NULL CHECK (document IN ('Issues', 'Fixed')),
    seq         INTEGER NOT NULL,
    kind        TEXT NOT NULL CHECK (kind IN ('item', 'raw')),
    atm_id      TEXT,          -- set when kind='item' (FK-ish to items.atm_id)
    -- Which item REPRESENTATION this segment points to (GAP A): a 'table' segment
    -- references the pipe-table row, a 'section' segment the H2 block, so the
    -- renderer disambiguates when the SAME atm_id has both in one document.
    -- Default 'section' (raw segments + legacy DBs); raw segments ignore it.
    representation TEXT NOT NULL DEFAULT 'section',
    raw         TEXT,          -- set when kind='raw'
    UNIQUE(document, seq)
);

CREATE INDEX IF NOT EXISTS idx_doc_segments_document ON doc_segments(document);

-- ============================================================
-- §11.4.149 — test_diary: append-only per-item testing diary.
--
-- One row per TEST RUN against an item / ATM-NNN-SSS sub-task. Distinct from
-- item_history (lifecycle STATE transitions): the diary records test EXECUTIONS
-- (which may or may not change status). The diary is the in-depth forensic
-- record; test_diary_summary is the DERIVED at-a-glance rollup (never a second
-- source of truth — §11.4.93).
--
-- §11.4.149 PASS-requires-evidence: the CHECK makes a PASS row with an empty /
-- NULL evidence_path IMPOSSIBLE at the storage layer — a PASS-bluff is rejected
-- by the schema itself, independent of any CLI guard.
-- ============================================================
CREATE TABLE IF NOT EXISTS test_diary (
    entry_id       INTEGER PRIMARY KEY AUTOINCREMENT,
    atm_id         TEXT NOT NULL,
    date_time      TEXT NOT NULL,            -- ISO-8601 UTC
    tested_by      TEXT NOT NULL CHECK (tested_by IN ('User', 'Operator', 'AI-agent', 'HelixQA')),
    result         TEXT NOT NULL CHECK (result IN ('PASS', 'FAIL', 'SKIP')),
    result_detail  TEXT,
    observations   TEXT NOT NULL,
    action_taken   TEXT NOT NULL,
    status_changed INTEGER NOT NULL DEFAULT 0,
    status_from    TEXT,
    status_to      TEXT,
    evidence_path  TEXT,                     -- §11.4.69 captured-evidence path
    feature_class  TEXT,                     -- §11.4.69 sink-side feature class
    created_at     TEXT NOT NULL DEFAULT (datetime('now')),
    -- §11.4.149: a PASS run MUST cite captured evidence.
    CHECK (result <> 'PASS' OR (evidence_path IS NOT NULL AND evidence_path <> ''))
);

CREATE INDEX IF NOT EXISTS idx_test_diary_atm_id ON test_diary(atm_id);

-- Derived at-a-glance rollup per item (§11.4.149(b)). last_result is the result
-- of the newest run (by date_time, then entry_id).
CREATE VIEW IF NOT EXISTS test_diary_summary AS
SELECT
    d.atm_id                                                   AS atm_id,
    COUNT(*)                                                   AS total_runs,
    SUM(CASE WHEN d.result = 'PASS' THEN 1 ELSE 0 END)         AS pass_runs,
    SUM(CASE WHEN d.result = 'FAIL' THEN 1 ELSE 0 END)         AS fail_runs,
    SUM(CASE WHEN d.result = 'SKIP' THEN 1 ELSE 0 END)         AS skip_runs,
    MAX(d.date_time)                                           AS last_run,
    (SELECT l.result FROM test_diary l WHERE l.atm_id = d.atm_id
        ORDER BY l.date_time DESC, l.entry_id DESC LIMIT 1)    AS last_result,
    SUM(d.status_changed)                                      AS status_changes,
    (SELECT GROUP_CONCAT(t) FROM (SELECT DISTINCT tested_by AS t
        FROM test_diary WHERE atm_id = d.atm_id ORDER BY t))   AS testers,
    (SELECT GROUP_CONCAT(c) FROM (SELECT DISTINCT feature_class AS c
        FROM test_diary WHERE atm_id = d.atm_id AND feature_class IS NOT NULL
        AND feature_class <> '' ORDER BY c))                   AS feature_classes
FROM test_diary d
GROUP BY d.atm_id;

-- ============================================================
-- §11.4.292 (v8) — repro_gate_exemptions: items that were ALREADY closed when
-- the reproduction closure gate was armed (`states freeze`, one-time). The
-- gate's "a closed defect carries a reproduction record" checks skip an item
-- only while it still sits at (atm_id, Fixed, representation) in the frozen
-- status; an exemption is pruned the moment the item leaves Fixed (reopen,
-- move, md→db), so a re-closure is always checked. Never grows after arming.
-- ============================================================
CREATE TABLE IF NOT EXISTS repro_gate_exemptions (
    atm_id          TEXT NOT NULL,
    representation  TEXT NOT NULL DEFAULT 'section',
    status          TEXT NOT NULL,
    frozen_at       TEXT NOT NULL,
    PRIMARY KEY (atm_id, representation)
);

-- ============================================================
-- meta: schema version + sync state
-- ============================================================
CREATE TABLE IF NOT EXISTS meta (
    key                  TEXT PRIMARY KEY,
    value                TEXT NOT NULL,
    last_modified        TEXT NOT NULL DEFAULT (datetime('now'))
);

-- INSERT OR IGNORE (NOT OR REPLACE): the schema is re-exec'd on every openDB, so
-- OR REPLACE would clobber live sync state ('last_sync_direction' etc.) back to
-- the seed values on every re-open. OR IGNORE seeds these keys ONLY when absent
-- (first materialisation), preserving subsequent sync updates. migrateColumns
-- advances 'schema_version' to '6' on an older DB (v6 = destination/logic_group
-- + logic_groups, ASSIGNMENT_MECHANISM_DESIGN.md); migrateItemHistoryOccurredAt
-- (T-A05) further advances it to '7' (v7 = item_history.occurred_at +
-- occurred_at_source); migrateStatesColumns advances it to '8' (v8 = the
-- §11.4.292 reproduction / investigation state columns +
-- repro_gate_exemptions); a fresh DB is seeded '8' here directly.
INSERT OR IGNORE INTO meta(key, value) VALUES
    ('schema_version', '8'),
    ('last_sync_direction', 'none'),
    ('last_sync_timestamp', ''),
    ('integrity_hash', '');
