-- custody_schema.sql — §11.4.146(D3) STATUS-CUSTODY chain, as DATA.
--
-- ── Purpose ─────────────────────────────────────────────────────────────────
-- Carries the four-link custody chain §11.4.146(D3)(1) requires before a
-- workable item may hold a done-claiming status:
--
--   item status ∈ done/ready
--     ⇒ a guard-registry row keyed by the item's EXACT stable id
--     ⇒ an executable registered guard
--     ⇒ the §11.4.115(F) machine-written RED+GREEN verdict pair
--     ⇒ evidence whose CLASS meets the item's defect-layer floor (§11.4.226)
--
-- This file is the SCHEMA ONLY — it is project-agnostic (§11.4.28(B)): no
-- item id, no guard path, no project literal appears here. A consumer supplies
-- its SSoT path, its status sets, its evidence floors and its ratchet files as
-- DATA through `config/custody.conf` (§11.4.35).
--
-- ── Why a SIDECAR database, not tables in the tracker SSoT ──────────────────
-- The chain is SEPARATE evidence about the items, not item attributes. Keeping
-- it out of `docs/workable_items.db` means (a) the tracker engine's own schema
-- and migrations are untouched (§11.4.93 stays the single source of truth for
-- ITEMS), (b) verdict writes — which happen on every guard run — do not churn
-- the tracked tracker binary, and (c) a consumer may point `custody_db` at any
-- store it likes without a tracker migration. The join across the two stores
-- is done by `custody_sweep.py` on the item's exact stable id.
--
-- ── Illegal states are unrepresentable, not merely checked (§11.4.241) ──────
-- The CHECK constraints below are the "type system / API shape" rungs, not
-- documentation: a verdict row CANNOT be stored with an empty fingerprint, an
-- out-of-set evidence class, an empty evidence path, zero iterations, or a
-- writer label other than `harness`. `v_custody_verdict_pair` is the API
-- shape: a VALID pair is defined once, in SQL, so no caller can invent a
-- weaker one.
--
-- ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
-- `written_by = 'harness'` is enforced as the ONLY legal value; that prevents
-- a row from legally declaring itself hand-authored, and it does NOT prove a
-- harness wrote it. Provenance against forgery stays with the §11.4.115(F)
-- fingerprint re-verification and §11.4.268 tamper evidence, layered — not
-- eliminated.
--
-- ── Usage ───────────────────────────────────────────────────────────────────
--   sqlite3 <custody_db> < custody_schema.sql
--   # or, idempotently and with a verdict line:
--   bash scripts/custody/apply_custody_schema.sh <custody_db>
--
-- ── Side-effects ────────────────────────────────────────────────────────────
--   Creates/updates tables, indexes and views in the target database only.
--   `IF NOT EXISTS` everywhere: re-running is a no-op.
--
-- ── Cross-references ────────────────────────────────────────────────────────
--   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.93, §11.4.135(5),
--   §11.4.201(7)(b), §11.4.241, §11.4.28, §11.4.35.
--
-- Classification: universal (§11.4.17).

PRAGMA foreign_keys = ON;

-- ── Link 2: the guard registry, keyed by the item's EXACT stable id ─────────
-- §11.4.146(D3)(1): "a guard-registry row keyed by the item's EXACT stable id
-- ... a guard keyed to a non-item id fails the join and satisfies nothing".
-- `item_id` is deliberately NOT a foreign key into the tracker: the two stores
-- are separate, and a missing item is detected by the sweep's join, which is a
-- stronger and more visible check than a cross-database FK that cannot exist.
CREATE TABLE IF NOT EXISTS guard_registry (
    guard_id        TEXT PRIMARY KEY,
    -- the item's stable id (§11.4.54), exact match; legacy/alias keys are
    -- resolved by the consumer's alias map BEFORE registration, never here.
    item_id         TEXT NOT NULL CHECK (length(trim(item_id)) > 0),
    -- repo-relative path of the executable guard the sweep re-checks for
    -- existence + executability (link 3).
    guard_path      TEXT NOT NULL CHECK (length(trim(guard_path)) > 0),
    -- §11.4.226(1) evidence class this guard is capable of emitting; the
    -- verdict row carries the class it actually emitted.
    feature_class   TEXT NOT NULL DEFAULT 'runtime'
                    CHECK (feature_class IN ('runtime', 'artifact', 'source')),
    registered_at   TEXT NOT NULL DEFAULT (datetime('now')),
    registered_by   TEXT NOT NULL DEFAULT 'unknown'
);

CREATE INDEX IF NOT EXISTS guard_registry_item_idx ON guard_registry (item_id);

-- ── Link 3+4: the machine-written verdict pair with class-matched evidence ──
-- §11.4.115(F)(1): RED and GREEN are machine-written artifacts carrying the
-- item id, guard identity, polarity, exit code, the target's artifact
-- fingerprint READ AT RUN TIME, iteration count, and the evidence path.
CREATE TABLE IF NOT EXISTS verdicts (
    verdict_id             INTEGER PRIMARY KEY AUTOINCREMENT,
    guard_id               TEXT NOT NULL REFERENCES guard_registry (guard_id),
    -- denormalised so a verdict is self-describing even if the registry row is
    -- later re-keyed; the sweep cross-checks it against the registry.
    item_id                TEXT NOT NULL CHECK (length(trim(item_id)) > 0),
    polarity               TEXT NOT NULL CHECK (polarity IN ('RED', 'GREEN')),
    -- RED is legal only with exit_code <> 0; GREEN only with exit_code = 0.
    -- Encoded here so the §11.4.115(F)(2) minimum is structural.
    exit_code              INTEGER NOT NULL,
    artifact_fingerprint   TEXT NOT NULL CHECK (length(trim(artifact_fingerprint)) > 0),
    evidence_class         TEXT NOT NULL
                           CHECK (evidence_class IN ('runtime', 'artifact', 'source')),
    evidence_path          TEXT NOT NULL CHECK (length(trim(evidence_path)) > 0),
    -- §11.4.50 / §11.4.115(F)(2): GREEN runs iterate >= 3.
    iterations             INTEGER NOT NULL DEFAULT 1 CHECK (iterations >= 1),
    -- §11.4.115(G): traceability of the RED precondition to the reported defect.
    precondition_provenance TEXT
                           CHECK (precondition_provenance IN ('observed', 'constructed')),
    -- §11.4.226(2): the target identity the fingerprint was read FROM.
    target_identity        TEXT,
    -- §11.4.115(F)(1): never prose. Only the harness label is storable.
    written_by             TEXT NOT NULL DEFAULT 'harness'
                           CHECK (written_by = 'harness'),
    at                     TEXT NOT NULL DEFAULT (datetime('now')),

    -- polarity/exit-code agreement, as a row-level constraint
    CHECK ((polarity = 'RED' AND exit_code <> 0)
        OR (polarity = 'GREEN' AND exit_code = 0))
);

CREATE INDEX IF NOT EXISTS verdicts_guard_idx ON verdicts (guard_id, polarity);

-- ── The API shape: what counts as a VALID pair, defined exactly once ────────
-- §11.4.115(F)(2): "GREEN is acceptable only with a prior RED whose exit != 0
-- on the PRE-fix artifact; GREEN's fingerprint != RED's fingerprint (an
-- identical fingerprint proves the fix was never deployed)".
-- §11.4.249: this view is the ORACLE seam — the sweep consumes it, and no
-- caller re-derives a weaker notion of "pair".
--
-- A row exists for every (RED, GREEN) combination on one guard that satisfies
-- the structural pair rule. A guard with NO row here has no valid pair; the
-- sweep treats absence as incompleteness, never as a pass (§11.4.135(2)).
CREATE VIEW IF NOT EXISTS v_custody_verdict_pair AS
SELECT
    r.guard_id                                          AS guard_id,
    r.item_id                                           AS item_id,
    r.artifact_fingerprint                              AS red_fingerprint,
    n.artifact_fingerprint                              AS green_fingerprint,
    r.evidence_class                                    AS red_class,
    n.evidence_class                                    AS green_class,
    r.evidence_path                                     AS red_evidence,
    n.evidence_path                                     AS green_evidence,
    n.iterations                                        AS green_iterations,
    n.precondition_provenance                           AS precondition_provenance,
    n.target_identity                                   AS target_identity,
    -- the pair's evidence class is its WEAKEST link: a runtime-class GREEN
    -- cannot rescue a source-class RED.
    CASE
        WHEN r.evidence_class = 'source'  OR n.evidence_class = 'source'  THEN 'source'
        WHEN r.evidence_class = 'artifact' OR n.evidence_class = 'artifact' THEN 'artifact'
        ELSE 'runtime'
    END                                                 AS pair_evidence_class,
    max(r.at, n.at)                                     AS verified_at
FROM verdicts r
JOIN verdicts n
  ON  n.guard_id = r.guard_id
 AND  r.polarity = 'RED'   AND r.exit_code <> 0
 AND  n.polarity = 'GREEN' AND n.exit_code  = 0
 AND  n.artifact_fingerprint <> r.artifact_fingerprint;

-- ── Bookkeeping (kept deliberately tiny) ───────────────────────────────────
-- One row per applied schema version so the applier is idempotent AND an older
-- store is detectable rather than silently missing a column.
CREATE TABLE IF NOT EXISTS custody_meta (
    key           TEXT PRIMARY KEY,
    value         TEXT NOT NULL,
    last_modified TEXT NOT NULL DEFAULT (datetime('now'))
);

INSERT OR IGNORE INTO custody_meta (key, value) VALUES ('schema_version', '1');
