#!/usr/bin/env python3
"""cycle_report.py - Cycle-Time Report CLI (spec-004 "fast-dev-cycles", T041,
plan tasks T-A09/T-A10/T-D06, contract cycle-time-report-cli.md).

Purpose: reconstruct, from recorded evidence only, the per-stage elapsed-time
and token-cost timeline of workable items -- emitting the first-class token
UNMEASURED (plus the missing instrument's name) wherever no recording
instrument exists for a value. It measures; it never estimates, interpolates,
or averages a gap away (CT-004, data-model.md V-CR-2).

Invocation (production shape, per the contract):
    cycle_report.py --config <cfg> --as-of <YYYY-MM-DD> --window-days <N> \\
        [--min-per-type 5] [--include-reopened] [--hand-verified <file>] \\
        [--review-records-dir <dir>] \\
        --out <report.json> [--md <report.md>] [--determinism-check]

    --review-records-dir <dir>  Opt-in directory to recursively scan for
                                 T034 review_record.py output (schema
                                 review-record/v1) to measure the
                                 review_rounds stage. No default -- the
                                 contract names no single canonical
                                 directory for these records (they are
                                 written to whatever --out the reviewer
                                 chose), so this flag is never guessed
                                 (S11.4.6). Honoured in every invocation
                                 mode below (--item/--tracker-export/
                                 --window-json/full-sampling), not test-only.

Additional TEST-ONLY input modes (documented here, NOT part of the contract's
own Invocation grammar; they let the tool be exercised deterministically
against a single item or a fixed window -- select_sample.py (T043) and
closure/reopen_rate.py (T-D06) now exist, and the reopen block in EVERY mode
is computed by reopen_rate.py, see CT-006 below):
    --item <ItemId>          reconstruct ONE real item from the live tracker
                              DB (used e.g. for the CT-009 default needle item
                              ATM-953) instead of running full CT-001 sampling.
    --tracker-export <file>  reconstruct ONE item from a JSON fixture. Two
                              accepted shapes (auto-detected):
                                (a) the fixture supplies a top-level "stages"
                                    array of already-computed StageMeasurement
                                    objects (tests the aggregation/reporting
                                    path in isolation from reconstruction);
                                (b) the fixture supplies "item" + optional
                                    "item_history"/"git_log"/
                                    "evidence_files_present"/
                                    "evidence_files_deliberately_absent"
                                    (tests the reconstruction algorithm using
                                    the SAME detection rules as --item/full
                                    mode -- including the subject-only,
                                    token-boundary commit match
                                    subject_names_item() and the as-of
                                    cutoff -- applied to a synthetic item
                                    that does not exist in the live DB).
    --window-json <file>     take the analysis window's {from,to} from this
                              file's top-level "window" object instead of
                              deriving it from --as-of/--window-days, then run
                              the SAME real CT-001-ish live-DB sampling query
                              against that window (this is a genuine query,
                              not a "trust me it's empty" shortcut: if the
                              window is not actually empty the tool proceeds
                              with real sampling instead of forcing
                              NO_DATA_IN_WINDOW). window.to MUST equal
                              --as-of: every rule cuts at window.to and the
                              report is labelled as_of, so a mismatch is
                              refused with exit 2 (V3-7).
    --db-path <file>         override the tracker DB path (else
                              <repo_root>/docs/workable_items.db).
    --repo-root <dir>        override the auto-detected repo root.
    --needle-present-id / --needle-fixed-event / --needle-fixed-on-date /
    --needle-fabricated-id    override the CT-009 default needle
                              (ATM-953 Fixed 2026-07-28 present;
                              ATM-99999-NEGATIVE-CONTROL absent; derived at
                              the as-of when the default postdates it).

Exit codes (contract "Exit codes" table): 0 report written; 1 hand-verification
mismatch or a structural violation of the tool's own output (or a
--determinism-check mismatch); 2 usage/config error (including a --window-json
window whose `to` is not --as-of, V3-7); 3 needle failed; 4 BLIND -- the
tracker DB is unreadable, a sibling module (lib/fc_common.py,
cycle/select_sample.py, closure/reopen_rate.py) cannot be loaded (V3-4), an
item vanished mid-run, or a --determinism-check run timed out.

Contract-clause coverage in THIS implementation (honest boundary, §11.4.6):
  CT-001 (sample)         -- FULL, delegated to select_sample.py (T048
                             restart round 2, V2-2: ONE usable/excluded
                             classifier and ONE selection walk, imported --
                             cycle_report.py used to carry its own copies and
                             counted every record, retroactive and reopened
                             ones included, as stratum `n`). Window
                             candidates are classified by
                             select_sample.classify_exclusions() (bulk-import
                             cluster: >= --bulk-threshold closure rows, default
                             10 -- the contract states no value -- sharing one
                             evidence directory and one on_date, cross-type;
                             retroactive registration) and selected by
                             select_sample.select_from_histories(): exclude
                             first, then the most-recent --min-per-type USABLE
                             rows per type (OPERATOR-DECISION-RECORDED, see
                             select_sample.py point 1), plus every item
                             reopened in the window. Every excluded window
                             candidate is listed in `excluded[]`; an excluded
                             row walked past by the selection also gets a
                             record with `excluded: true`, which no median
                             counts. strata[T].n is the USABLE count
                             (n_usable) and `below_required` is n < required
                             (BELOW_REQUIRED_SAMPLE); the other select_sample
                             counts are reported beside it.
  CT-002 (stage set)      -- FULL. All 11 stages, fixed order, always present;
                             a stage with no source artefact is UNMEASURED +
                             missing_instrument naming the specific instrument
                             (R1-style default mapping, INSTRUMENT_TEMPLATES).
  CT-003 (time sources)   -- FULL for the instruments this tool implements:
                             every Instant carries time_source; item_history
                             `created_at` is always labelled db_write (never
                             event_occurred -- R1 Finding 2: DB write time is
                             not event time); a stage is never computed as
                             `elapsed` from two db_write instants (this
                             implementation simply never attempts to measure
                             a stage from db_write-only evidence -- such
                             stages are UNMEASURED, which trivially satisfies
                             the "never as elapsed" rule; git_author/
                             git_committer and file_mtime sources ARE used
                             for elapsed where genuinely available).
  CT-004 (no invention)  -- FULL. No interpolation, no averaging across items,
                             no zero for missing; medians exclude UNMEASURED
                             members and report n_measured/n_total.
  CT-005 (quality flags) -- PARTIAL (only BULK_WRITE is missing). Implemented:
                             DATE_ONLY_RESOLUTION
                             (on_date's calendar date disagrees with
                             created_at's), RETROACTIVE_REGISTRATION (open to
                             terminal-closure db_write gap < 60s),
                             STATUS_DESYNC (items.status vs the latest
                             status-defining item_history event),
                             COMMIT_ATTRIBUTION_BY_GREP (a matched commit
                             subject names >=2 distinct item ids),
                             DUPLICATE_HISTORY_ROWS (exact-duplicate rows),
                             REVIEW_SPAN_INVERTED (a review-record round's
                             end instant precedes its own start instant),
                             REVIEW_ELAPSED_NEGATIVE (the review_rounds
                             stage's own `elapsed` field computed negative;
                             such a value is excluded from medians -- counted
                             as n_negative_excluded -- and makes the record's
                             total_elapsed UNMEASURED, R5 M8),
                             REOPEN_WITHOUT_PRIOR_CLOSURE (a Reopened row with
                             no earlier closure in the deduplicated as-of
                             history; flag_reopen_without_prior_closure).
                             NOT implemented: BULK_WRITE -- a bulk-import row
                             is reported through `excluded`/`exclusion_reason`
                             (the CT-001 bulk-import path above) instead of a
                             flag.
  CT-006 (reopen denom.) -- DELEGATED. The block is closure/reopen_rate.py's
                             own derive_report(), imported in-process (one
                             implementation of the SC-004 metric, R5 I3),
                             over the WINDOW population (every item closed
                             or reopened in the window, as-of histories) in
                             full/--window-json mode, and over the single
                             item in --item/--tracker-export mode.
  CT-007 (hand verify)   -- FULL, in every mode (incl. --window-json): the
                             file must name >=3 distinct items (else exit 2);
                             any entry whose item/stage/field is absent from
                             the report, or whose value differs, exits 1
                             naming it; fewer than 3 items actually compared
                             exits 1 (R5 I4: nothing compared is not a pass).
  AS-OF (all modes)      -- every history-derived field reads only rows dated
                             <= --as-of (window.to in --window-json mode) and
                             commits / review rounds before the end of that
                             day; see the "AS-OF CUTOFF" block below for the
                             current-state exceptions (final_status and
                             STATUS_DESYNC -- reported but EXCLUDED from
                             body_hash and named in `live_fields`; items.type
                             -- not freezable) and the backdating boundary.
  CT-008 (empty window)  -- FULL.
  CT-009 (needles)       -- FULL. Always runs first, against the live tracker
                             DB, before any sampling/reconstruction; failure
                             exits 3 (needle failed) or 4 (DB unreadable) per
                             which half failed. The default needle row is
                             dated 2026-07-28; for an earlier --as-of and no
                             --needle-* flag it is derived at the as-of
                             (select_sample.resolve_needle, V2-8); the needle
                             used is recorded in run_meta.needle.

Stdlib only (Python >= 3.8, matching lib/fc_common.py's own convention);
imports `canon`/`body_hash_of` from the sibling lib/fc_common.py (C-002).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():    # noqa: SIM905 (canonical git-env hermetic scrub line; git_env_class_census.py matches this exact .split() form)
    _ge_os.environ.pop(_ge_v, None)
import argparse
import datetime
import json
import os
import re
import statistics
import subprocess
import sys
import tempfile

# ---------------------------------------------------------------------------
# Wiring to the sibling C-002 canonical-JSON / body_hash helpers. Imported by
# file path (not a package) since constitution/scripts/fastcycle has no
# __init__.py anywhere -- matches this tree's existing flat-script layout.
# ---------------------------------------------------------------------------
_LIB_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib")
if _LIB_DIR not in sys.path:
    sys.path.insert(0, _LIB_DIR)


def _blind_load_failure(what, exc):
    """V3-4 (T048 restart round 3): a sibling module that cannot be loaded
    (missing, unreadable, SyntaxError, or failing at its own import) is BLIND
    -- C-001 exit 4, "no honest report is possible" -- never the uncaught
    exception's exit 1, which this tool's exit table reserves for a hand-
    verification mismatch / determinism finding. Nothing is written."""
    print(f"cycle_report: BLIND: could not load {what} ({type(exc).__name__}: {exc}) -- no honest report is possible "
          "(C-001 exit 4)", file=sys.stderr)
    raise SystemExit(4)


# V4-4 (T048 restart round 4): a sibling that LOADS but lacks a function this
# tool uses (renamed or removed -- the refactor-drift case) is BLIND too, never
# an AttributeError exit 1 at first use. Every `<sibling>.<attr>` this file uses
# is listed here and resolved at load time (tests/test_cycle_report_red.sh
# R5-C17 inventories the uses by AST and fails on one missing from this table).
_REQUIRED_API = {
    "lib/fc_common.py": ("canon", "body_hash_of"),
    "closure/reopen_rate.py": ("_exact_dup_key", "dedup_history", "derive_report"),
    "cycle/select_sample.py": ("CURRENT_STATE_INPUTS", "closure_recency_key", "db_closures_in_window",
                               "db_reopened_in_window", "detect_retroactive_registration", "history_upto",
                               "latest_closure_event", "open_db_readonly", "parse_iso", "reopened_in_window",
                               "resolve_needle", "run_needle", "select_population", "selection_rule",
                               "window_for"),
}


def _require_api(module, what):
    """V4-4: BLIND (exit 4) when a loaded sibling lacks part of the API."""
    missing = [a for a in _REQUIRED_API[what] if not hasattr(module, a)]
    if missing:
        _blind_load_failure(what, AttributeError("the module loads but lacks {}".format(", ".join(missing))))
    return module


try:
    import fc_common  #  (path-inserted import, see above)
except Exception as _exc:  # noqa: BLE001 -- any load failure is BLIND
    _blind_load_failure("lib/fc_common.py", _exc)
_require_api(fc_common, "lib/fc_common.py")

canon = fc_common.canon
body_hash_of = fc_common.body_hash_of

# CT-006: the reopen block is computed by closure/reopen_rate.py -- "the single
# owner of the SC-004 metric" (contract cycle-time-report-cli.md CT-006). It is
# loaded by file path (this tree has no packages) and its derive_report() is
# called in-process, so there is exactly ONE implementation of the metric
# (R5 I3, T048 restart round 1: the previous inline copy had diverged -- it
# divided every reopened record by the sampled closures and counted reopens
# over all history). A missing or broken sibling is BLIND (exit 4, V3-4), never a silent
# fallback to a second copy.
import importlib.util

_REOPEN_RATE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "closure", "reopen_rate.py")


def _load_sibling(name, path):
    """Load a sibling tool by file path; any failure -- including a module
    that loads but lacks part of _REQUIRED_API (V4-4) -- is BLIND (V3-4)."""
    what = os.path.relpath(path, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    try:
        spec = importlib.util.spec_from_file_location(name, path)
        if spec is None or spec.loader is None:
            raise ImportError(f"no import spec/loader for {name} at {path}")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    except Exception as exc:  # noqa: BLE001 -- FileNotFoundError, SyntaxError, a failing import inside it
        _blind_load_failure(what, exc)
    return _require_api(module, what)


reopen_rate = _load_sibling("fc_reopen_rate", _REOPEN_RATE_PATH)

# CT-001 / as-of / needle: the sibling select_sample.py (T043) owns THE
# implementation of every sampling-and-cutoff rule both tools apply (T048
# restart round 2, V2-2 -- "two copies of one metric" is the defect class:
# this file used to carry its own history_upto, recency key, retroactive
# rule, bulk clustering, window queries and needle, and its own stratum
# count disagreed with select_sample's). Loaded by file path like
# reopen_rate above; a missing or broken sibling is BLIND (exit 4, V3-4).
_SS_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "select_sample.py")
select_sample = _load_sibling("fc_select_sample", _SS_PATH)

parse_iso = select_sample.parse_iso
open_db_readonly = select_sample.open_db_readonly
db_closures_in_window = select_sample.db_closures_in_window
db_reopened_in_window = select_sample.db_reopened_in_window
run_needle = select_sample.run_needle
history_upto = select_sample.history_upto
reopened_in_window = select_sample.reopened_in_window
latest_closure_event = select_sample.latest_closure_event
closure_recency_key = select_sample.closure_recency_key
# CT-005 RETROACTIVE_REGISTRATION is the same rule that excludes a row from
# duration statistics -- one function, so the flag and the exclusion agree.
flag_retroactive_registration = select_sample.detect_retroactive_registration

SCHEMA = "cycle-report/v1"

# CT-002: the 11 stages, FIXED order (data-model.md §1.1).
STAGES = [
    "intake", "investigation", "implementation", "test_authoring", "gate_runs",
    "build", "review_rounds", "fix_rounds", "commit_push", "deployment",
    "manual_qa_wait",
]

ITEM_TYPES = ("Bug", "Feature", "Task")
CLOSURE_EVENTS = ("Fixed", "Implemented", "Completed")
STATUS_DEFINING_EVENTS = ("Reopened", "Fixed", "Implemented", "Completed", "Obsolete")

# ATM-1055 fix: item_history.event_type stores the SHORT closure-event name
# ("Fixed"), while items.status stores the LONG §11.4.33 closed-set form
# ("Fixed (-> Fixed.md)") -- the SAME canonical mapping the Go tracker tool
# already establishes (parse.go normalizeStatus / crud.go's closeStatusMap --
# the "fixed"/"implemented"/"completed"/"obsolete" closure table, verified
# 2026-10-03 directly against
# scripts/workable-items/cmd/workable-items/{parse,crud}.go). A bare
# `event_type != items_status` string comparison (the pre-fix bug) therefore
# flags STATUS_DESYNC on every single correctly-closed item -- confirmed
# live against ATM-1025/ATM-343 (both "Fixed" events, both the canonical
# "Fixed (-> Fixed.md)" column value). "Reopened" carries no "(-> Fixed.md)"
# suffix and maps to itself.
#
# CITATION CORRECTION (S12-remediation round, F4.1, 2026-10-03): an earlier
# revision of this comment ALSO cited "the T044 column<->body guard (sync.go
# statusColumnBodyDesyncs)" as treating this SAME event->status mapping as
# authoritative. That citation was WRONG, confirmed directly against
# scripts/workable-items/cmd/workable-items/sync.go: statusColumnBodyDesyncs
# compares the item body's "**Status:**" line against the items.status
# COLUMN -- it carries NO item_history.event_type -> items.status mapping
# at all, so it cannot be "treating this mapping as authoritative". The
# mapping this module mirrors is crud.go's closeStatusMap ONLY (cited above);
# the T044 guard is an unrelated, orthogonal consistency check.
CLOSURE_EVENT_TO_STATUS = {
    "Reopened": "Reopened",
    "Fixed": "Fixed (→ Fixed.md)",
    "Implemented": "Implemented (→ Fixed.md)",
    "Completed": "Completed (→ Fixed.md)",
    "Obsolete": "Obsolete (→ Fixed.md)",
}

# R1-style default instrument-name mapping (CT-002's default mapping) -- one
# template per stage, `{item_id}` filled in at use. Updated 2026-10-03 after
# directly re-verifying, against the live repository, which of T-A04/T-A06/
# T-A08's tools have landed and whether each produces any REAL item-keyed
# data yet (never assumed from the task ids alone, S11.4.6) -- a tool having
# LANDED is not the same as an item-id JOIN existing or being POPULATED.
INSTRUMENT_TEMPLATES = {
    # intake/investigation: T-A06's docs/requests/agent_registry.jsonl DOES
    # carry real ATM-id-keyed Agent/Task dispatch rows now (71 real rows
    # confirmed 2026-10-03), but every row carries only a dispatch
    # timestamp + item id -- no field distinguishes an "intake" dispatch
    # from an "investigation" one, so splitting this ONE undifferentiated
    # signal into two independent per-stage elapsed values would itself be
    # invention (CT-004): the stage-level discriminator genuinely does not
    # exist yet.
    "intake": "docs/requests/agent_registry.jsonl session-to-item mapping row for {item_id} (T-A06 landed + item-keyed rows exist, but no intake-vs-investigation-vs-implementation-vs-test_authoring discriminator field exists on a dispatch row)",
    "investigation": "docs/requests/agent_registry.jsonl session-to-item mapping row for {item_id} (T-A06 landed + item-keyed rows exist, but no stage discriminator -- see intake)",
    # implementation/test_authoring: T038 (transcript_ingest.py) landed and
    # DOES item-attribute subagent-dispatch records when run, but its output
    # table (transcript_usage_events, in the WS1 usage_telemetry.db) does
    # not exist on disk yet -- confirmed 2026-10-03 via a live `sqlite3
    # .tables` query: `ingest` has never been run against a real transcript
    # in this repository, so there are zero rows to read, not merely an
    # unwired join.
    "implementation": "transcript usage ingest output (transcript_usage_events table) keyed to {item_id} (T038 landed, but the table does not exist on disk -- `ingest` has never been run against a real transcript in this repository)",
    "test_authoring": "transcript usage ingest output (transcript_usage_events table) keyed to {item_id} (T038 landed, but the table does not exist on disk -- see implementation)",
    # S12-remediation fix (F3): the PRE-fix text claimed "T-C0x gate timing
    # tooling not found in this repository" -- FALSE, verified 2026-10-03:
    # fc_timer.sh (T028) landed in the same commit as this file, is sourced
    # by pre_build_verification.sh and commit_all.sh, and produces REAL
    # per-gate-run TSVs at qa-results/fastcycle/<run-id>/prebuild_sections.tsv
    # (columns run_id/candidate_fingerprint/id/start_ns/end_ns/duration_ms/
    # verdict/checks/fails/warns/extra) keyed by candidate_fingerprint. The
    # instrument and its data genuinely exist; the real blocker is that no
    # fingerprint-to-item join exists yet to attribute a gate run to
    # {item_id} -- the same class of gap this module's commit_push stage
    # closes via git-subject grep, not yet applied here.
    "gate_runs": "per-gate-run duration log keyed to candidate fingerprint for {item_id} (fc_timer.sh (T028) landed and produces real per-gate-run TSVs at qa-results/fastcycle/<run-id>/prebuild_sections.tsv keyed by candidate_fingerprint -- the instrument and data genuinely exist; the blocker is specifically that no fingerprint-to-item join exists yet to attribute a gate run to {item_id})",
    "build": "per-item build-log/builds.tsv row keyed to {item_id} (R1's instrument table; contract CT-002 default mapping)",
    # review_rounds: T034 (review_record.py) landed and its review-record/v1
    # JSON documents are now genuinely read (see review_rounds_stage, below)
    # when --review-records-dir is supplied -- this default text is what a
    # caller sees when no matching, fully-timestamped record is found.
    "review_rounds": "review-round record (T034 review_record.py, schema review-record/v1) keyed to {item_id} -- none found under --review-records-dir (or the flag was not supplied / every matching record's started_at/ended_at is the honest \"UNKNOWN\" placeholder)",
    "fix_rounds": "fix-round record keyed to {item_id} (review_record.py (T034) records REVIEW rounds, not a distinct FIX-round-between-reviews instrument; no per-item fix-round log exists)",
    "commit_push": "git log author/committer timestamp for a commit whose subject references {item_id}",
    "deployment": "docs/build/resources/builds.tsv deploy row keyed to {item_id} (T040's build_deploy_qa_events.py landed as a validate+join core explicitly OUT OF SCOPE for item-id emission into builds.tsv -- confirmed 2026-10-03: builds.tsv itself still carries zero ATM-id rows)",
    "manual_qa_wait": "item_history/manual-qa sign-off event keyed to {item_id} (T040 landed but does not emit a QA-sign-off-to-item join -- see deployment)",
}

ITEM_ID_RE = re.compile(r"[A-Z]{2,5}-[0-9]{1,5}")
DATE_RE = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")


# ---------------------------------------------------------------------------
# Repo-root / path resolution
# ---------------------------------------------------------------------------
def default_repo_root():
    # cycle_report.py lives at <root>/constitution/scripts/fastcycle/cycle/
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.abspath(os.path.join(here, "..", "..", "..", ".."))


# ---------------------------------------------------------------------------
# Small time helpers
# ---------------------------------------------------------------------------
def to_ms(seconds):
    return round(seconds * 1000)


def date_of(iso_or_dt):
    if isinstance(iso_or_dt, str):
        m = DATE_RE.search(iso_or_dt)
        return m.group(0) if m else None
    return iso_or_dt.date().isoformat()


# ---------------------------------------------------------------------------
# AS-OF CUTOFF (R5 B1, T048 restart round 1). A report "as of" day D must not
# see anything dated after D, or a frozen baseline changes as the tracker and
# the repository grow. The ONE choke point for item_history is
# select_sample.history_upto() (rows dated ON D are kept); git commits and
# review records use cutoff_end_of() (the first instant AFTER D, 00:00 UTC of
# D+1; instants are compared offset-aware, so 2026-08-24T02:00+05:00 is
# inside 2026-08-23 UTC). Every history-derived field -- stratum ranking, the
# exclusion classifier, closure_event, reopen_count, every CT-005 flag except
# STATUS_DESYNC, the reopen block, commit_push, review_rounds -- reads only
# cut data. Proven by tests/test_cycle_report_red.sh R5-C1 (synthetic full vs
# cut: a rebased commit, non-UTC commits), R5-C15 (the GENERATED boundary
# matrix of fixtures/cycle_report/build_asof_scenario.py, round 3: a closure
# and a Reopened row one day before / ON / one day after window.from and the
# as-of day, in both on_date shapes; commit author and committer instants at
# cutoff-1s / cutoff / cutoff+1s; review rounds ending or starting at those
# instants and one straddling the cutoff -- every cell checked against an
# independent oracle) and R5-C8 (the reviewer's delete-the-future-rows
# experiment on a snapshot of the live DB, compared by body_hash).
# Honest boundaries (S11.4.6):
#   * the cutoff keys on item_history.on_date (the same field the window
#     query keys on); a row BACKDATED later (written after D with on_date <= D)
#     is still visible -- the tracker has no immutable ingestion log;
#   * `final_status` and STATUS_DESYNC compare items.status, a CURRENT-state
#     column with no history, so they are current-state observations and are
#     NOT frozen by --as-of (STATUS_DESYNC uses the item's FULL history so it
#     stays a consistent current-state check rather than a false desync
#     between today's status and a truncated history). V2-7: both are named
#     in the report's `live_fields` block and EXCLUDED from body_hash
#     (frozen_projection), so body_hash is genuinely frozen per as-of;
#   * items.type is ALSO current-state (no type history: `workable-items
#     update --type` writes only a generic 'Updated' row) but it is the
#     stratum key, so it cannot be excluded from the hash -- it is named in
#     `current_state_inputs` instead: a retype after D changes the report;
#   * git commits are cut on BOTH author and committer instant; a rebased
#     commit (authored before D, committed after) is invisible;
#   * THE DAY RULE (V4-6, round 4): item_history rows are placed on the
#     calendar day of their on_date's FIRST 10 CHARACTERS (select_sample.py
#     module docstring point 4) -- never created_at (the db-write time: 11
#     live Reopened rows were written days after their on_date) and never a
#     UTC conversion: an on_date with a time and an offset counts on its
#     LOCAL date, while git commits and review rounds are instants cut in UTC.
#     The live tracker stores only 10-char dates; the round-4 matrix (R5-C15)
#     pins every on_date shape, a created_at day on either side of the
#     on_date day, and commit/review instants in Z, +05:00, -04:00 and +05:30.
# ---------------------------------------------------------------------------
def cutoff_end_of(as_of):
    """First instant after the as-of day (exclusive upper bound), UTC."""
    return datetime.datetime.combine(
        datetime.date.fromisoformat(as_of) + datetime.timedelta(days=1),
        datetime.time(0, 0), tzinfo=datetime.UTC)


def _after_cutoff(author_iso, committer_iso, cutoff_end):
    try:
        return parse_iso(author_iso) >= cutoff_end or parse_iso(committer_iso) >= cutoff_end
    except (ValueError, TypeError, AttributeError):
        return True  # an unparseable instant cannot be shown to precede the cutoff


# ---------------------------------------------------------------------------
# StageMeasurement builders
# ---------------------------------------------------------------------------
def unmeasured_stage(stage, item_id):
    return {
        "stage": stage,
        "start": "UNMEASURED",
        "end": "UNMEASURED",
        "elapsed": "UNMEASURED",
        "missing_instrument": INSTRUMENT_TEMPLATES[stage].format(item_id=item_id),
    }


def measured_instant(value_iso, time_source, evidence_path=None):
    d = {"value": value_iso, "time_source": time_source}
    if evidence_path:
        d["evidence_path"] = evidence_path
    return d


def measured_stage(stage, start_iso, start_src, end_iso, end_src,
                    start_evidence=None, end_evidence=None, tokens=None):
    """Build a fully-measured StageMeasurement. CT-003: refuses (raises) if
    asked to label a span as `elapsed` between two db_write instants -- this
    tool never calls this builder with db_write on both ends (see module
    docstring, CT-003 coverage note); the guard exists so a future caller
    cannot silently violate the rule."""
    if start_src == "db_write" and end_src == "db_write":
        raise AssertionError(
            "CT-003 violation: refusing to label a db_write-to-db_write span as "
            f"elapsed for stage {stage!r} -- must be tracker_update_span, not elapsed")
    start = measured_instant(start_iso, start_src, start_evidence)
    end = measured_instant(end_iso, end_src, end_evidence)
    elapsed_s = (parse_iso(end_iso) - parse_iso(start_iso)).total_seconds()
    out = {"stage": stage, "start": start, "end": end, "elapsed": to_ms(elapsed_s)}
    if tokens is not None:
        out["tokens"] = int(tokens)
    return out


def passthrough_stage(raw):
    """Shape A: the fixture already supplies a computed StageMeasurement.
    Re-emit it in canonical shape (drop touch_vs_wait if absent -- CT-002
    does not force touch/wait; data-model.md: 'the split is reported when
    measurable'), converting a plain numeric `elapsed` (seconds, as fixtures
    author it) to the contract's integer-milliseconds convention (C-002)."""
    stage = raw["stage"]
    out = {"stage": stage}
    for key in ("start", "end"):
        v = raw.get(key)
        if v == "UNMEASURED" or v is None:
            out[key] = "UNMEASURED"
        elif isinstance(v, dict):
            d = {"value": v["value"], "time_source": v["time_source"]}
            if v.get("evidence_path"):
                d["evidence_path"] = v["evidence_path"]
            out[key] = d
        else:
            raise ValueError(f"stage {stage!r}: bad {key} value {v!r}")
    elapsed = raw.get("elapsed")
    if elapsed == "UNMEASURED" or elapsed is None:
        out["elapsed"] = "UNMEASURED"
    elif isinstance(elapsed, (int, float)):
        out["elapsed"] = to_ms(elapsed)
    else:
        raise ValueError(f"stage {stage!r}: bad elapsed value {elapsed!r}")
    if out["start"] == "UNMEASURED" or out["end"] == "UNMEASURED" or out["elapsed"] == "UNMEASURED":
        mi = raw.get("missing_instrument")
        out["missing_instrument"] = mi if mi else INSTRUMENT_TEMPLATES[stage].format(item_id="?")
    if "evidence_path" in raw and raw["evidence_path"] and "evidence_path" not in out.get("start", {}):
        # A single top-level evidence_path (as negative_control_all_present
        # supplies) is attached to BOTH endpoints when the per-Instant form
        # did not already carry one -- see Shape A fixture's flat schema.
        for key in ("start", "end"):
            if isinstance(out.get(key), dict) and "evidence_path" not in out[key]:
                out[key]["evidence_path"] = raw["evidence_path"]
    tokens = raw.get("tokens")
    if tokens is not None:
        out["tokens"] = int(tokens)
    return out


# ---------------------------------------------------------------------------
# Tracker DB access (read-only, C-006)
# ---------------------------------------------------------------------------
def db_item_history(conn, item_id):
    cur = conn.execute(
        "SELECT id, event_type, by, on_date, reason, evidence_path, created_at "
        "FROM item_history WHERE atm_id = ? ORDER BY id",
        (item_id,),
    )
    cols = ("id", "event_type", "by", "on_date", "reason", "evidence_path", "created_at")
    # strict=True: `cols` names exactly the seven columns the SELECT above asks for; a
    # truncated `zip` would build a history row with fields silently missing, and the
    # cycle report would print it as though the event carried no reason/evidence.
    return [dict(zip(cols, row, strict=True)) for row in cur.fetchall()]


def db_item_row(conn, item_id):
    cur = conn.execute(
        "SELECT atm_id, type, status, created_at, last_modified FROM items "
        "WHERE atm_id = ? ORDER BY current_location, representation LIMIT 1",
        (item_id,),
    )
    row = cur.fetchone()
    if not row:
        return None
    cols = ("atm_id", "type", "status", "created_at", "last_modified")
    # strict=True: `cols` names exactly the five columns the SELECT above asks for; a
    # schema drift must raise here, not produce a row dict missing its status.
    return dict(zip(cols, row, strict=True))


# ---------------------------------------------------------------------------
# Data-quality flags (CT-005)
# ---------------------------------------------------------------------------
def flag_date_only_resolution(history):
    for row in history:
        try:
            created_date = date_of(row["created_at"])
        except Exception:  # noqa: BLE001, S112 -- deliberate broad catch at a tool boundary that reports rather than raises
            continue
        on_date = row.get("on_date")
        if on_date and created_date and on_date != created_date:
            return True
    return False


# The exact-duplicate key (every content column except the autoincrement id,
# created_at INCLUDED -- two real Updated rows minutes apart are not duplicates,
# verified on ATM-953) is closure/reopen_rate.py's: the reopen block dedups
# with it, so the flags and reopen_count here dedup with the SAME rule (T048
# restart round 2, "two copies of one metric").
_exact_dup_key = reopen_rate._exact_dup_key


def flag_duplicate_history_rows(history):
    seen = set()
    for row in history:
        key = _exact_dup_key(row)
        if key in seen:
            return True
        seen.add(key)
    return False


def flag_reopen_without_prior_closure(history):
    """R5 M8 fix: walks the DEDUPLICATED history -- an exact-duplicate
    Reopened row (a retry re-insert, already reported as
    DUPLICATE_HISTORY_ROWS) is not a second reopen and must not read as a
    reopen-without-prior-closure. dedup_history() is defined below; it is
    resolved at call time."""
    closed_yet = False
    for row in dedup_history(history):
        if row["event_type"] in CLOSURE_EVENTS:
            closed_yet = True
        elif row["event_type"] == "Reopened":
            if not closed_yet:
                return True
            closed_yet = False
    return False


#   S12-remediation fix (F4.2, 2026-10-03): the CLOSED-SET terminal-status
#   TEXT forms (the four closure events' long §11.4.33 column values) --
#   used to recognise "items_status currently claims the item is DONE"
#   independently of which closure event produced that text. Deliberately
#   EXCLUDES "Reopened" (a non-terminal, still-open form).
CLOSED_STATUS_FORMS = frozenset(
    CLOSURE_EVENT_TO_STATUS[_e] for _e in ("Fixed", "Implemented", "Completed", "Obsolete"))


def flag_status_desync(items_status, history):
    """ATM-1055 fix: compares items_status against the §11.4.33 CANONICAL
    column-form of the latest status-defining event (CLOSURE_EVENT_TO_STATUS),
    never the bare event_type string. A direct `event_type != items_status`
    comparison flags STATUS_DESYNC on essentially every correctly-closed item
    (event_type="Fixed" vs items.status="Fixed (-> Fixed.md)" are, by design,
    never byte-identical) -- confirmed live against ATM-1025 and ATM-343.

    S12-remediation fix (F4.2, 2026-10-03): the above mapping alone still
    false-flagged every REOPENED-THEN-PROGRESSING item (ATM-353: events
    Reopened -> Updated, items.status="Ready for testing") -- the latest
    STATUS_DEFINING_EVENT resolves to the Reopened row (CLOSURE_EVENT_TO_STATUS
    maps "Reopened" -> "Reopened"), but a correctly-progressing item's status
    has since moved on to an ordinary NON-TERMINAL value ("Ready for testing"/
    "In progress"/"In testing"/"Queued"/...) that has no entry in
    CLOSURE_EVENT_TO_STATUS at all -- there is nothing wrong here: the item
    reopened and is progressing toward resolution again, it has not yet
    re-claimed to be done. Fix: when the latest status-defining event is
    "Reopened", a desync is flagged ONLY if items_status is ITSELF one of
    the CLOSED_STATUS_FORMS (i.e. the item claims to be done again with NO
    new closure event in the history to justify it -- a genuine desync,
    distinct from ordinary post-reopen progress). A NON-terminal
    items_status after a Reopened event is honest, un-fabricated progress
    and is NOT flagged.

    This does NOT suppress a genuine desync: an item whose LATEST
    status-defining event is a real closure (Fixed/Implemented/Completed/
    Obsolete) but whose items_status disagrees -- e.g. ATM-789 (Fixed, no
    Reopened event, status="Ready for testing") or the 58 SPK bulk-import
    rows (Fixed/Completed, status="Queued") -- is UNAFFECTED by this clause
    (event_type != "Reopened" there) and remains flagged exactly as before;
    confirmed live 2026-10-03: DB-wide sweep count unchanged at 59 for those
    two classes, only ATM-353 (the Reopened-then-progressing pattern) drops
    out, 60 -> 59."""
    last_status_event = next(
        (r for r in reversed(history) if r["event_type"] in STATUS_DEFINING_EVENTS), None)
    if last_status_event is None or items_status is None:
        return False
    event_type = last_status_event["event_type"]
    expected_status = CLOSURE_EVENT_TO_STATUS.get(event_type, event_type)
    if event_type == "Reopened" and items_status not in CLOSED_STATUS_FORMS:
        return False
    return expected_status != items_status


def dedup_history(history):
    """reopen_rate.dedup_history()'s rows (one dedup rule for every tool)."""
    return reopen_rate.dedup_history(history)[0]


def reopen_count(history):
    return sum(1 for r in dedup_history(history) if r["event_type"] == "Reopened")


# ---------------------------------------------------------------------------
# git log -- subject-only item-id attribution (avoids false COMMIT_ATTRIBUTION
# matches from body-only mentions; see module docstring / research notes)
# ---------------------------------------------------------------------------
def subject_names_item(subject, item_id):
    """THE item-to-commit match rule, shared by the live git path and the
    Shape-B fixture path (R5 I6: the fixture path previously used a plain
    substring test over the WHOLE message, so ATM-95 matched ATM-953 in a
    subject and ATM-9512 in a body). Token boundary: item_id must be preceded
    by start-of-string or a char that is not alnum/hyphen, and followed by
    end-of-string or a non-digit (T043 round-4 finding B2)."""
    item_re = re.compile(r"(?:^|[^A-Za-z0-9-])" + re.escape(item_id) + r"(?:[^0-9]|$)")
    return item_re.search(subject) is not None


def git_subject_matches(repo_root, item_id, cutoff_end=None, timeout_s=60):
    """Returns ("ok", matches) or ("error", reason).

    matches: a list of {sha, author_date, committer_date, subject} dicts for
    every commit whose SUBJECT LINE (not full body) names item_id
    (subject_names_item), dated before `cutoff_end` (R5 B1: a commit made
    after the as-of day is invisible to an as-of report), ordered by
    sort_matches() -- the parsed, offset-aware AUTHOR instant, never the
    ISO string (V2-3).

    R5 I5 fix: a git failure (timeout, OSError, non-zero exit -- e.g. "not a
    git repository") is returned as ("error", reason), NEVER as an empty
    match list: "git could not be read" is not evidence that no commit
    exists (S11.4.201(6)). Previously all three returned [] and produced the
    same UNMEASURED text as a genuine no-match. Git's own --grep matches the full message; this
    filters to subject-only in Python (verified 2026-09-28: a %B-message
    grep for ATM-953 on this tree returns 3 commits, but only 1 of them
    actually names ATM-953 in its subject -- the other 2 match a body-only
    mention, which is materially weaker evidence and would corrupt
    COMMIT_ATTRIBUTION_BY_GREP if trusted)."""
    try:
        out = subprocess.run(
            ["git", "log", "--all", "-i", f"--grep={item_id}",
             "--pretty=format:%H|%ad|%cd|%s", "--date=iso-strict"],
            cwd=repo_root, capture_output=True, text=True, timeout=timeout_s,
         check=False)
    except subprocess.TimeoutExpired:
        return "error", f"git log timed out after {int(timeout_s)}s"
    except OSError as exc:
        return "error", f"git log could not be started: {exc}"
    if out.returncode != 0:
        err_lines = (out.stderr or "").strip().splitlines()
        return "error", f'''git log rc={int(out.returncode)}: {(err_lines[-1] if err_lines else "(no stderr)")}'''
    # T043 round-4 finding B2 (BLOCKING, agent ad5d869e28efdddbd, 2026-09-28):
    # `item_id in subject` is a plain substring test, so ATM-103 matches
    # inside ATM-1038, ATM-95 matches inside ATM-953, etc. -- this function
    # was the ORIGINAL of the same bug reproduced independently in
    # baseline_replay.sh's git_subject_freeze() (fixed the same way there).
    # The token-boundary rule itself lives in subject_names_item().
    matches = []
    for line in out.stdout.splitlines():
        parts = line.split("|", 3)
        if len(parts) != 4:
            continue
        sha, ad, cd, subject = parts
        if not subject_names_item(subject, item_id):
            continue
        if cutoff_end is not None and _after_cutoff(ad, cd, cutoff_end):
            continue
        matches.append({"sha": sha, "author_date": ad, "committer_date": cd, "subject": subject})
    return "ok", sort_matches(matches)


def _instant_key(iso, sha):
    """Offset-aware instant as the sort key (V2-3, the R6-F4 class): git
    prints --date=iso-strict in each commit's OWN offset, so the strings
    "2026-07-10T08:00:00+03:00" (05:00Z) and "2026-07-10T09:00:00+05:00"
    (04:00Z) sort lexically in the WRONG order. An unparseable instant sorts
    last; callers only see one when no cutoff was applied."""
    try:
        return (0, parse_iso(iso).timestamp(), sha)
    except (ValueError, TypeError, AttributeError):
        return (1, 0.0, sha)


def sort_matches(matches):
    """THE commit order for both the live git path and the Shape-B fixture
    path: earliest AUTHOR instant first (one copy, V2-3)."""
    return sorted(matches, key=lambda m: _instant_key(m["author_date"], m["sha"]))


PUSH_MISSING_INSTRUMENT = (
    "no instrument records the push instant: git log carries only author and "
    "committer instants, so commit_push spans first-commit author_date -> "
    "last-commit committer_date (all refs, --all) and a single commit can "
    "measure 0 ms (R5 M9)")


def unmeasured_git_failure(item_id, err):
    """R5 I5: commit_push when git itself failed -- distinct from 'no commit
    names this item'."""
    st = unmeasured_stage("commit_push", item_id)
    st["missing_instrument"] = (
        f"git log FAILED while looking for commits naming {item_id} ({err}) -- commit_push "
        "could not be measured; this is NOT evidence that no commit exists")
    st["instrument_error"] = err
    return st


def commit_push_from_matches(item_id, matches, subject_of):
    """Shared commit_push builder for the live and fixture paths (R5 I6).
    start = the earliest AUTHOR instant, end = the latest COMMITTER instant
    over every matched commit (V2-3: previously the committer instant of the
    latest-AUTHORED commit, which is not the latest committer instant when a
    commit was authored earlier but committed -- e.g. rebased or cherry-
    picked -- later)."""
    if not matches:
        return unmeasured_stage("commit_push", item_id), False
    matches = sort_matches(matches)
    start_m = matches[0]
    end_m = max(matches, key=lambda m: _instant_key(m["committer_date"], m["sha"]))
    stage = measured_stage(
        "commit_push",
        start_m["author_date"], "git_author",
        end_m["committer_date"], "git_committer",
        start_evidence="git_log#{}".format(start_m["sha"]),
        end_evidence="git_log#{}".format(end_m["sha"]),
    )
    stage["push_instant"] = "UNMEASURED"
    stage["push_missing_instrument"] = PUSH_MISSING_INSTRUMENT
    multi_item = any(len(set(ITEM_ID_RE.findall(subject_of(m)))) >= 2 for m in matches)
    return stage, multi_item


def commit_push_stage(repo_root, item_id, cutoff_end=None):
    status, payload = git_subject_matches(repo_root, item_id, cutoff_end)
    if status != "ok":
        err = payload
        return unmeasured_git_failure(item_id, err), False
    return commit_push_from_matches(item_id, payload, lambda m: m["subject"])


# ---------------------------------------------------------------------------
# Build one Cycle Record
# ---------------------------------------------------------------------------


def review_rounds_stage(records_dir, item_id, repo_root=None, cutoff_end=None):
    """ATM-1055-batch fix (S12): genuinely reads T034's landed review_record.py
    output (schema `review-record/v1`) instead of hardcoding UNMEASURED.
    Recursively scans `records_dir` for *.json documents whose `item_id`
    matches, using ONLY entries whose `started_at`/`ended_at` are BOTH real,
    parseable instants -- never the literal "UNKNOWN" placeholder
    review_record.py itself emits for an un-timestamped round (CT-004: no
    invention). A corrupt/unrelated/non-JSON file anywhere under the tree is
    silently skipped, never crashes the whole report. `records_dir` is an
    explicit, caller-supplied opt-in (--review-records-dir) -- the contract
    names no single canonical default directory for these records (they are
    written to whatever `--out` the reviewer chose), so this function never
    guesses a repo-wide scan location (S11.4.6).

    Returns a StageMeasurement dict, or None when records_dir is falsy (the
    caller falls back to unmeasured_stage with the honest INSTRUMENT_TEMPLATES
    text).

    S12-remediation fixes (2026-10-03):
      F1 (evidence-path attribution + determinism) -- the PRE-fix version
      kept a SINGLE shared `evidence_path` variable overwritten by whichever
      valid record os.walk visited LAST, then used that ONE path for BOTH
      start_evidence and end_evidence -- but the real minimum-start and
      maximum-end instants can come from DIFFERENT files (repro: round 1 =
      10:00-11:00 in rr/a/r1.json, round 2 = 14:00-15:00 in rr/z/r2.json;
      pre-fix output cited end=15:00Z with evidence_path=rr/a/r1.json, which
      is WRONG -- that instant actually comes from r2.json). Fix: the
      earliest start and latest end are tracked INDEPENDENTLY, each with its
      OWN evidence file, via a running best-so-far comparison (never a
      shared "last visited" variable). `dirnames` is also sorted in-place
      during the os.walk traversal so the scan order -- and therefore which
      record wins a start/end TIE -- is deterministic rather than
      filesystem-dependent (os.walk's default `dirnames` order is otherwise
      unspecified).
      F2 (token overclaim) -- the PRE-fix version added a record's `tokens`
      field UNCONDITIONALLY, even for records whose start/end timestamps
      were the honest "UNKNOWN" placeholder (or otherwise unparseable) and
      therefore contributed NOTHING to the elapsed-time computation (repro:
      a 3rd record with UNKNOWN/UNKNOWN timestamps and tokens=99999 raised
      the reported total by the full 99999 even though the elapsed span only
      ever came from the first two valid records). Fix: a record's tokens
      are added ONLY inside the SAME branch that validated its start/end
      timestamps -- a record with no valid timed span contributes NEITHER
      to elapsed time NOR to the token total (CT-004: a round that cannot be
      timed is not counted as having happened within this measured span).

    S12-remediation follow-up round (2026-10-03), further fixes found
    against this same function:
      F5 (elapsed-time semantics) -- the returned stage's `elapsed` field is
      the OVERALL WALL-CLOCK SPAN from the earliest round's start to the
      latest round's end. This is DELIBERATE and matches this module's own
      established convention for every OTHER multi-occurrence stage --
      commit_push_stage() likewise spans the earliest commit's author_date
      to the latest commit's committer_date across potentially many
      commits, and that span likewise includes any gap time between
      commits. `elapsed` therefore INCLUDES any gap between review rounds
      (e.g. fix-time between Round N's review ending and Round N+1's review
      starting) -- it is the wall-clock duration of the review_rounds
      STAGE, not "time spent reviewing". A caller wanting the latter reads
      the separate `summed_review_duration_ms` field added below: the SUM
      of each individual round's own (end - start) duration, which is the
      actual measured review-time figure. Both are genuine, non-invented
      (CT-004) measurements of two DIFFERENT things; neither replaces the
      other. Also: `time_source="registry_ts"` honestly describes these as
      REVIEWER-ENTERED timestamps -- review_record.py's `--started-at`/
      `--ended-at` CLI flags, filled in by whoever ran the review -- never
      automatically-instrumented clock readings (confirmed directly against
      review_record.py's own argparse definitions, 2026-10-03).

    S12-remediation round (2026-10-03), fix found against the F5 field added
    above:
      F13 (inverted-span corruption of summed_review_duration_ms) --
      review_record.py's own `--started-at`/`--ended-at` flags carry NO
      end->=start validation (confirmed against its argparse definitions,
      same as F5's note immediately above), so a reviewer-entered record
      with an INVERTED span (end before start -- a data-entry error) is
      structurally possible. The PRE-fix `summed_review_duration_ms`
      accumulation added every record's (end - start) UNCONDITIONALLY,
      including a negative duration from an inverted record, which could
      silently CANCEL OUT a real positive duration from another round
      (repro: round a 10:00->12:00 [+2h], round b 15:00->13:00 [inverted,
      -2h] -> pre-fix summed_review_duration_ms reported 0, hiding the real
      2h review that genuinely happened). Fix: an inverted round's duration
      is excluded from this sum entirely (never added, never subtracted),
      matching this SAME function's existing UNKNOWN-timestamp exclusion
      precedent -- an un-timeable round contributes NOTHING to a duration
      total (CT-004). This fix is scoped STRICTLY to the
      summed_review_duration_ms accumulation: an inverted record's own
      instants still compete normally for the `elapsed` field's overall
      min-start/max-end span-evidence attribution (F1, above) and its
      tokens still contribute to the token total (F2, above) -- both are
      PRE-EXISTING behaviour this fix deliberately leaves untouched, not a
      new defect this fix introduces or masks.

    S12-remediation round-3 review (2026-10-03), two FURTHER findings against
    this same function (M1, M2 below) -- this function now returns a 3-tuple
    `(stage_or_None, review_span_inverted, review_elapsed_negative)` instead
    of a bare `stage_or_None`, so the two new booleans below can be threaded
    up to build_record_for_item()'s `data_quality_flags` list (the SAME
    flag-adding mechanism used by flag_date_only_resolution() et al., per
    this module's established "report truthfully, add a flag, never invent
    a corrected value" convention -- CT-004):
      M1 (REVIEW_SPAN_INVERTED) -- the F13 fix above correctly EXCLUDES an
      inverted round's negative duration from summed_review_duration_ms, but
      does so with ZERO trace anywhere in the record: a record with one good
      round plus one corrupt/inverted round is, on data_quality_flags alone,
      indistinguishable from a record with just the one good round. Fix:
      `review_span_inverted` is set True the moment ANY round's `e_dt` is
      found earlier than its own `s_dt` (the same per-record test the F13
      guard already performs), independently of whether that round happens
      to also win the min-start/max-end competition for `elapsed` (M1 is
      SCOPED to "did an inversion occur at all", not to the `elapsed` field).
      M2 (REVIEW_ELAPSED_NEGATIVE) -- a PRE-EXISTING bug, present before and
      untouched by F1/F2/F5/F6/F13/M1 above: when the ONLY round with a
      parseable (start, end) pair is itself inverted, it has nothing else to
      compete against in the F1 min-start/max-end selection, so
      `best_start == that round's (later) start` and
      `best_end == that round's (earlier) end` -- measured_stage() computes
      `elapsed_s = end - start` with NO sign check anywhere in that shared
      builder (confirmed directly against its own source immediately below
      this function), so the stage's `elapsed` field comes out NEGATIVE with
      no indication anything is wrong. Fix: `review_elapsed_negative` is set
      True when the built stage's own `elapsed` is < 0. Per this module's
      CT-004 convention (never invent/alter a genuine measurement to make it
      look sane), the negative `elapsed` value itself is reported AS-IS --
      NOT clamped to zero -- because a flagged negative number a downstream
      consumer can see and reason about is strictly more honest than a
      silently-zeroed value that hides the fact a reviewer-entered span was
      corrupt; this mirrors the identical choice this module already makes
      for an un-timeable round (contributes nothing, never a silently
      corrected number) rather than inventing a value that never happened."""
    # R5 B1 (T048 restart round 1): a round that started or ended at/after
    # `cutoff_end` (the instant after the as-of day) did not exist yet on the
    # as-of day and is skipped -- the SAME as-of cutoff every other
    # history-derived field applies.
    if not records_dir or not os.path.isdir(records_dir):
        return None, False, False
    best_start_iso, best_start_dt, best_start_evidence = None, None, None
    best_end_iso, best_end_dt, best_end_evidence = None, None, None
    summed_duration_ms = 0
    total_tokens, any_tokens = 0, False
    # M1 fix (2026-10-03): set True the moment ANY round's (end - start) is
    # negative, independently of the F13 summed_duration_ms exclusion below
    # -- this is a SEPARATE trace of "did an inversion occur at all",
    # threaded up to data_quality_flags so it is never silently invisible.
    any_inverted_round = False
    for dirpath, dirnames, filenames in os.walk(records_dir):
        dirnames.sort()  # F1: deterministic traversal order
        for fn in sorted(filenames):
            if not fn.endswith(".json"):
                continue
            path = os.path.join(dirpath, fn)
            try:
                with open(path, encoding="utf-8") as fh:
                    doc = json.load(fh)
            except (OSError, ValueError):
                continue
            if not isinstance(doc, dict) or doc.get("schema") != "review-record/v1":
                continue
            if doc.get("item_id") != item_id:
                continue
            s, e = doc.get("started_at"), doc.get("ended_at")
            if isinstance(s, str) and s != "UNKNOWN" and isinstance(e, str) and e != "UNKNOWN":
                try:
                    s_dt = parse_iso(s)
                    e_dt = parse_iso(e)
                except (ValueError, TypeError):
                    continue
                if cutoff_end is not None and (s_dt >= cutoff_end or e_dt >= cutoff_end):
                    continue
                if repo_root and path.startswith(repo_root):
                    evidence_path = os.path.relpath(path, repo_root)
                else:
                    evidence_path = path
                # F1: track the MINIMUM start and MAXIMUM end independently,
                # each with its OWN evidence file, never a shared variable.
                if best_start_dt is None or s_dt < best_start_dt:
                    best_start_iso, best_start_dt, best_start_evidence = s, s_dt, evidence_path
                if best_end_dt is None or e_dt > best_end_dt:
                    best_end_iso, best_end_dt, best_end_evidence = e, e_dt, evidence_path
                # F2: tokens are added ONLY here, inside the branch that just
                # validated this record's timed span -- never unconditionally.
                tok = doc.get("tokens")
                if isinstance(tok, int):
                    total_tokens += tok
                    any_tokens = True
                # F5: this record's OWN (end - start) duration is summed
                # independently of the min-start/max-end span tracked above
                # -- see this function's docstring for why `elapsed` (the
                # span) and `summed_review_duration_ms` (this sum) measure
                # two different things.
                #
                # S12-remediation fix (F13, 2026-10-03): review_record.py's
                # own --started-at/--ended-at CLI flags (confirmed directly
                # against its argparse definitions, F5's docstring note
                # above) carry NO end->=start validation -- a reviewer-
                # entered record with an INVERTED span (end before start, a
                # data-entry error) is therefore structurally possible, and
                # the PRE-fix unconditional `+=` let its NEGATIVE duration
                # silently cancel out a real positive duration from another
                # round (repro: round a 10:00->12:00 [+2h], round b
                # 15:00->13:00 [inverted, -2h] -> pre-fix summed_duration_ms
                # reported 0, hiding the real 2h review that happened).
                # Fix: an inverted round's duration is treated as UNTIMED and
                # EXCLUDED from this sum entirely -- never added, never
                # subtracted -- matching this SAME function's existing
                # UNKNOWN-timestamp precedent (an un-timeable round
                # contributes NOTHING to a duration total, CT-004: no
                # invented/corrupted measurement). This guard touches ONLY
                # the summed_review_duration_ms accumulation: the record's
                # own `best_start`/`best_end` span-evidence attribution
                # (F1, above) and its `tokens` contribution (F2, above) are
                # DELIBERATELY left untouched by this fix -- that is
                # PRE-EXISTING behaviour of this function (an inverted
                # record's own start/end instants still compete normally for
                # the overall `elapsed` span's min-start/max-end, exactly as
                # any other validly-parsed timestamp pair would), not a new
                # defect this round introduces or silently masks.
                if e_dt >= s_dt:
                    summed_duration_ms += to_ms((e_dt - s_dt).total_seconds())
                # M1 fix (2026-10-03): a SEPARATE, standalone test for the
                # SAME inversion condition F13 immediately above excludes
                # from the sum -- deliberately NOT an `else:` of the `if`
                # directly above (the paired §1.1 mutation for F13, below,
                # mechanically deletes that `if` guard's own two lines in
                # isolation; coupling this check to it via `else:` would
                # leave a dangling `else:` with no `if`, a SyntaxError that
                # has nothing to do with what that mutation is testing).
                # Record that an inversion occurred so the caller can surface
                # it as a data_quality_flags trace, never silently
                # indistinguishable from "no inverted round was ever
                # present".
                if e_dt < s_dt:
                    any_inverted_round = True
    if best_start_iso is None:
        return None, False, False
    stage = measured_stage(
        "review_rounds", best_start_iso, "registry_ts", best_end_iso, "registry_ts",
        start_evidence=best_start_evidence, end_evidence=best_end_evidence,
        tokens=total_tokens if any_tokens else None)
    # F5: a field DISTINCT from `elapsed` (the overall span, which includes
    # inter-round gaps) -- the sum of each individual round's own measured
    # duration, i.e. the actual review-time figure.
    stage["summed_review_duration_ms"] = summed_duration_ms
    # M2 fix (2026-10-03): measured_stage() computes elapsed_s = end - start
    # with no sign check -- when the SOLE round with a parseable span is
    # itself inverted, best_start/best_end both come from that one round and
    # `elapsed` comes out negative. CT-004: the negative value is reported
    # AS-IS (never clamped/invented) -- this flag is the caller's ONLY signal
    # that something is wrong with the measurement it is looking at.
    review_elapsed_negative = stage["elapsed"] < 0
    return stage, any_inverted_round, review_elapsed_negative


def fixture_subject_matches(git_log_entries, item_id, cutoff_end=None):
    """Shape-B fixture path: the SAME rules as git_subject_matches() -- the
    subject is the first line of `message`, matched with subject_names_item(),
    cut at the as-of instant (R5 I6)."""
    matches = []
    for g in git_log_entries:
        subject = (g.get("message") or "").split("\n", 1)[0]
        if not subject_names_item(subject, item_id):
            continue
        if cutoff_end is not None and _after_cutoff(g["author_date"], g["committer_date"], cutoff_end):
            continue
        matches.append(dict(g, subject=subject))
    return sort_matches(matches)


def reconstruct_from_evidence(item_id, item_history, git_log_entries, evidence_files_present,
                               repo_root=None, review_records_dir=None, cutoff_end=None):
    """The shared reconstruction algorithm used by --item (live DB) and
    Shape-B --tracker-export fixtures. `git_log_entries` may be a literal
    list of {sha, author_date, committer_date, message} (fixture-supplied,
    Shape B) OR None (meaning: look the item up live via git log, --item
    mode). Both paths apply the same subject-only, token-boundary, as-of-cut
    match rule (R5 I6)."""
    stages = {}

    # commit_push
    multi_item_commit = False
    if git_log_entries is not None:
        stages["commit_push"], multi_item_commit = commit_push_from_matches(
            item_id, fixture_subject_matches(git_log_entries, item_id, cutoff_end),
            lambda m: m["subject"])
    elif repo_root:
        stages["commit_push"], multi_item_commit = commit_push_stage(repo_root, item_id, cutoff_end)
    else:
        stages["commit_push"] = unmeasured_stage("commit_push", item_id)

    # build: no per-item build-log/builds.tsv JOIN exists in this repo yet
    # (verified 2026-09-28 against docs/build/resources/builds.tsv: keyed by
    # an opaque build_id, zero rows mention any item id) -- always
    # UNMEASURED for the live-DB path; for Shape-B fixtures, a real
    # path-pattern scan of evidence_files_present is attempted first.
    #
    # ATM-1055-batch fix (S12, defect 3): `build_found` was computed and then
    # genuinely never consumed (git history: introduced + never touched since
    # commit 7c2e1d5, T041's original landing) -- `stages["build"]` was
    # hardcoded to `unmeasured_stage(...)` regardless of its value, so the
    # comment's own "attempted first" promise was never fulfilled. The
    # detection result is now wired into the output's missing_instrument text
    # instead of being silently discarded: a caller can see WHETHER a
    # build-evidence file was found at all, which is real, non-fabricated,
    # newly-surfaced information the dead variable was computing and
    # throwing away.
    #
    # S12-remediation fix (F11.3, 2026-10-03): the PRE-fix build_found text
    # (and this comment) claimed "a SINGLE file mtime cannot derive a
    # two-sided elapsed value without inventing one" as THE reason the stage
    # stays UNMEASURED -- true ONLY for the Shape-B evidence_files_present
    # mtime checked above, but FALSE as a description of builds.tsv itself:
    # R1 Finding 2 confirms docs/build/resources/builds.tsv rows DO carry a
    # real two-sided start_ts/end_ts span plus a short-sha build_id (e.g.
    # "26a274387d2-20260728T062804Z 06:28:04-06:49:46"). The REAL blocker is
    # the SAME class of gap as the gate_runs stage above: no
    # build_id-to-item join exists yet to attribute a builds.tsv row to
    # {item_id} -- the stage correctly STAYS UNMEASURED, but for the
    # accurate reason.
    build_found = False
    build_evidence_path = None
    for f in (evidence_files_present or []):
        path = f.get("path", "")
        if re.search(r"build", path, re.IGNORECASE) and "builds.tsv" in path.lower():
            build_found = True
            build_evidence_path = path
            break
    build_stage = unmeasured_stage("build", item_id)
    if build_found:
        build_stage["missing_instrument"] = (
            f"per-item build-log/builds.tsv row keyed to {item_id}: a build-evidence "
            f"file ({build_evidence_path}) was found among evidence_files_present. "
            "docs/build/resources/builds.tsv rows DO carry a real two-sided "
            "start_ts/end_ts span plus a short-sha build_id (R1 Finding 2) -- "
            "the real blocker is the SAME class of gap as the gate_runs "
            "stage: no build_id-to-item join exists yet to attribute a "
            f"builds.tsv row to {item_id} -- correctly UNMEASURED, not merely "
            "unattempted.")
    stages["build"] = build_stage

    # review_rounds: ATM-1055-batch fix (S12, defect 2) -- T034's
    # review_record.py is now genuinely read when the caller opts in via
    # --review-records-dir; see review_rounds_stage's own docstring for why
    # this is an explicit opt-in rather than a guessed default directory.
    #
    # S12-remediation round-3 review (2026-10-03, M1/M2): review_rounds_stage
    # now returns a 3-tuple -- the two extra booleans are threaded through
    # this function's OWN return value (the SAME pattern already used for
    # `multi_item_commit` above, which build_record_for_item() turns into the
    # COMMIT_ATTRIBUTION_BY_GREP flag) so build_record_for_item() can turn
    # them into REVIEW_SPAN_INVERTED / REVIEW_ELAPSED_NEGATIVE data_quality_
    # flags entries.
    review_stage, review_span_inverted, review_elapsed_negative = review_rounds_stage(
        review_records_dir, item_id, repo_root=repo_root, cutoff_end=cutoff_end)
    if review_stage is not None:
        stages["review_rounds"] = review_stage

    # Every other stage: no wired instrument in this repository pass for
    # ANY item -- confirmed directly, live, 2026-10-03 (see the per-stage
    # INSTRUMENT_TEMPLATES text above for which tool has landed vs. which
    # join/data genuinely does not exist yet) -- honestly UNMEASURED.
    for stage in STAGES:
        if stage not in stages:
            stages[stage] = unmeasured_stage(stage, item_id)

    return ([stages[s] for s in STAGES], multi_item_commit,
            review_span_inverted, review_elapsed_negative)


def history_flags(item_status, full_history, as_of_history):
    """CT-005 flags derivable from item_history. Every flag reads the AS-OF
    history except STATUS_DESYNC, which compares the CURRENT items.status
    column against the item's FULL history (both current-state -- comparing
    today's status with a truncated history would invent a desync for every
    item that moved after the as-of day; see the AS-OF CUTOFF note)."""
    flags = []
    if as_of_history:
        if flag_date_only_resolution(as_of_history):
            flags.append("DATE_ONLY_RESOLUTION")
        if flag_retroactive_registration(as_of_history):
            flags.append("RETROACTIVE_REGISTRATION")
        if flag_duplicate_history_rows(as_of_history):
            flags.append("DUPLICATE_HISTORY_ROWS")
        if flag_reopen_without_prior_closure(as_of_history):
            flags.append("REOPEN_WITHOUT_PRIOR_CLOSURE")
    if full_history and flag_status_desync(item_status, full_history):
        flags.append("STATUS_DESYNC")
    return flags


def build_record_for_item(item_id, item_type, item_status, history,
                           selection_reason, window, as_of, git_log_entries=None,
                           evidence_files_present=None, repo_root=None,
                           review_records_dir=None, exclusion_reason=None):
    """`history` is the item's FULL item_history; this function applies the
    as-of cutoff itself (history_upto), so no caller can hand it future rows
    by accident (R5 B1). `exclusion_reason` comes from
    select_sample.classify_exclusions() (V2-2); a record with one is
    `excluded: true` and is not a median member."""
    cut = history_upto(history or [], as_of)
    cutoff_end = cutoff_end_of(as_of)
    stages, multi_item_commit, review_span_inverted, review_elapsed_negative = (
        reconstruct_from_evidence(
            item_id, cut, git_log_entries, evidence_files_present, repo_root=repo_root,
            review_records_dir=review_records_dir, cutoff_end=cutoff_end))

    flags = history_flags(item_status, history or [], cut)
    if multi_item_commit:
        flags.append("COMMIT_ATTRIBUTION_BY_GREP")
    # S12-remediation round-3 review (2026-10-03, M1): a review-record round
    # with an inverted (end before start) span is correctly EXCLUDED from
    # summed_review_duration_ms (F13) but was otherwise untraceable anywhere
    # in the record -- see review_rounds_stage()'s own docstring for M1/M2.
    if review_span_inverted:
        flags.append("REVIEW_SPAN_INVERTED")
    # (M2) the review_rounds stage's own `elapsed` field computed negative
    # (a sole inverted round, with nothing else to compete against in the
    # min-start/max-end selection) -- CT-004: the negative value is left
    # as-is in the stage, this flag is the only signal something is wrong.
    if review_elapsed_negative:
        flags.append("REVIEW_ELAPSED_NEGATIVE")

    total_elapsed = total_of(stages)
    token_stages = [s["tokens"] for s in stages if "tokens" in s]
    total_tokens = sum(token_stages) if token_stages else "UNMEASURED"

    rc = reopen_count(cut)

    record = {
        "item_id": item_id,
        "item_type": item_type,
        "window": window,
        "selection_reason": selection_reason,
        "excluded": exclusion_reason is not None,
        "exclusion_reason": exclusion_reason,
        "stages": stages,
        "total_elapsed": total_elapsed,
        "total_tokens": total_tokens,
        "final_status": item_status,
        "reopen_count": rc,
        "data_quality_flags": sorted(set(flags)),
    }
    closure = latest_closure_event(cut)
    if closure:
        record["closure_event"] = {
            "event_type": closure["event_type"],
            "on_date": closure.get("on_date"),
            "evidence_path": closure.get("evidence_path"),
            "by": closure.get("by"),
        }
    return record


def total_of(stages):
    """Record total: UNMEASURED unless every stage is measured AND
    non-negative (R5 M8: a negative stage elapsed is already flagged
    REVIEW_ELAPSED_NEGATIVE; summing it would silently shrink the total)."""
    if all(isinstance(s["elapsed"], int) and s["elapsed"] >= 0 for s in stages):
        return sum(s["elapsed"] for s in stages)
    return "UNMEASURED"


# ---------------------------------------------------------------------------
# Aggregation (medians per type + overall)
# ---------------------------------------------------------------------------
def compute_medians(records):
    """Medians over records that are NOT `excluded` (DEC-03: bulk-import rows
    and retroactive registrations are excluded from duration statistics but
    listed); report_body() states how many records were left out.

    R5 M8: a NEGATIVE stage elapsed is not a duration; it is kept visible in
    its record but is not a median member, and the exclusion is counted,
    never silent. Two stages can produce one (V2-10 correction): review_rounds
    (a sole inverted reviewer-entered round, flagged REVIEW_ELAPSED_NEGATIVE)
    and commit_push (git permits a committer instant earlier than the
    earliest author instant; no flag exists for that yet, the count here is
    the only trace)."""
    records = [r for r in records if not r.get("excluded")]
    def stage_values(recs, stage):
        vals = []
        n_total = 0
        n_negative = 0
        for r in recs:
            n_total += 1
            for s in r["stages"]:
                if s["stage"] == stage:
                    if isinstance(s["elapsed"], int):
                        if s["elapsed"] >= 0:
                            vals.append(s["elapsed"])
                        else:
                            n_negative += 1
                    break
        return vals, n_total, n_negative

    def per_group(recs):
        out = {}
        for stage in STAGES:
            vals, n_total, n_negative = stage_values(recs, stage)
            out[stage] = {
                "value_ms": round(statistics.median(vals)) if vals else "UNMEASURED",
                "n_measured": len(vals),
                "n_total": n_total,
            }
            if n_negative:
                out[stage]["n_negative_excluded"] = n_negative
        return out

    medians = {"overall": per_group(records)}
    for t in ITEM_TYPES:
        by_type = [r for r in records if r["item_type"] == t]
        if by_type:
            medians[t] = per_group(by_type)
    return medians


def render_strata(shared_strata, min_per_type):
    """Contract shape {n, required, below_required} built ONLY from
    select_sample.select_from_histories()'s counts (V2-2: one count, never a
    second copy over this tool's records). `n` is the USABLE count
    (n_usable): a retroactive registration or a bulk-import row is listed but
    is not part of the >= required sample; a reopened-only record (no closure
    in the window) is not a completed item of its type. The other shared
    counts are reported beside it."""
    strata = {}
    for t in ITEM_TYPES:
        sh = shared_strata[t]
        strata[t] = {"n": sh["n_usable"], "required": min_per_type,
                     "below_required": sh["below_required"],
                     "n_available": sh["n_available"], "n_usable_available": sh["n_usable_available"],
                     "n_selected": sh["n_selected"], "n_listed_excluded": sh["n_listed_excluded"]}
    return strata


def shared_selection(type_of, full_hist, window, as_of, min_per_type, bulk_threshold, take_all):
    """select_sample.select_population() -- THE selection, exclusion and
    stratum count -- over this tool's population, histories cut at the
    as-of first (V2-2). type_of: {atm_id: type}; full_hist: {atm_id: FULL
    history}. Returns select_population's dict plus `excluded`, the
    contract's excluded[] list ({item_id, reason} for EVERY excluded
    candidate, listed or not)."""
    cut = {i: history_upto(full_hist.get(i) or [], as_of) for i in type_of}
    sel = select_sample.select_population(type_of, cut, window, min_per_type, bulk_threshold,
                                          take_all=take_all)
    sel["take_all"] = take_all
    sel["excluded"] = [{"item_id": i, "reason": r}
                       for i, r in sorted(sel["exclusion_by_id"].items()) if r is not None]
    return sel


def compute_reopen_block(population, window, as_of):
    """CT-006: the reopen block is closure/reopen_rate.py's derive_report()
    (the single owner of the SC-004 metric), called in-process -- never a
    second copy (R5 I3, T048 restart round 1; the inline copy this replaces
    divided every reopened RECORD -- reopens counted over the item's whole
    history -- by the sampled closures, and hardcoded dedup_rows_removed=0).

    `population` = [(atm_id, type, full_history)] -- the items whose closure
    or Reopened event falls in the window (full-sampling / --window-json: the
    whole window population, not just the sampled records; --item /
    --tracker-export: the single reconstructed item). Histories are cut at
    as-of first (R5 B1). Output: reopen_rate's own `overall` block
    ({reopened, closed, window, dedup_rows_removed, rate | RATE_NOT_COMPUTABLE,
    [excluded_retroactive], [mismatched_items]}) plus `by_type`, `population`
    (item count) and, for RATE_NOT_COMPUTABLE, the `reason`."""
    items, rows = [], []
    for atm_id, itype, history in sorted(population, key=lambda p: p[0]):
        items.append({"atm_id": atm_id, "type": itype})
        for r in history_upto(history or [], as_of):
            rows.append(dict(r, atm_id=atm_id))
    _state, by_type, overall, _excluded = reopen_rate.derive_report(
        items, rows, window["from"], window["to"])
    block = dict(overall)
    block["by_type"] = by_type
    block["population"] = len(items)
    if block.get("rate") == "RATE_NOT_COMPUTABLE":
        if block.get("mismatched_items"):
            block["reason"] = ("population mismatch: reopened in window but never closed: {}".format(", ".join(block["mismatched_items"])))
        else:
            block["reason"] = "no closed items in the population"
    return block


def compute_instrument_gaps(records):
    """One gap per (stage, instrument text with the item id replaced by the
    literal "{item_id}"). R5 M8: the previous version keyed by stage only and
    reused the FIRST item's id-bearing text for every affected item (its
    computed `key` was never used); a stage whose items fail for DIFFERENT
    reasons (e.g. a git failure vs no matching commit) now yields separate
    gaps."""
    gaps = {}
    for r in records:
        for s in r["stages"]:
            mi = s.get("missing_instrument")
            if mi:
                text = mi.replace(r["item_id"], "{item_id}")
                g = gaps.setdefault((s["stage"], text), {
                    "stage": s["stage"], "missing_instrument": text, "items_affected": []})
                g["items_affected"].append(r["item_id"])
    for g in gaps.values():
        g["items_affected"] = sorted(set(g["items_affected"]))
    return [gaps[k] for k in sorted(gaps)]


# ---------------------------------------------------------------------------
# --hand-verified (CT-007)
# ---------------------------------------------------------------------------
def check_hand_verified(records, hand_verified_path):
    """CT-007. Returns (rc, message): 0 every listed figure matched; 1 any
    mismatch; 2 unusable file. R5 I4 fix: an entry whose item is not in this
    report, whose stage is absent, or whose field is missing is a MISMATCH
    (exit 1) -- previously such entries were skipped and a file naming three
    nonexistent items reported "all 3 entries matched" having compared
    nothing. The >=3-distinct-items breadth rule (CT-007/FR-001) is applied
    to the items actually COMPARED, not merely listed."""
    try:
        with open(hand_verified_path, encoding="utf-8") as fh:
            entries = json.load(fh)
    except (OSError, ValueError) as exc:
        return 2, f"hand-verified file unreadable: {exc}"
    if not isinstance(entries, list) or not all(isinstance(e, dict) for e in entries):
        return 2, "hand-verified file must be a JSON list of objects"
    distinct_items = {e.get("item_id") for e in entries}
    if len(distinct_items) < 3:
        return 2, f"hand-verified file must name >=3 distinct items (CT-007), found {len(distinct_items)}"
    by_item = {r["item_id"]: r for r in records}
    mismatches = []
    compared_items = set()
    for e in entries:
        item_id, stage, field, expected = e.get("item_id"), e.get("stage"), e.get("field"), e.get("expected_value")
        rec = by_item.get(item_id)
        if rec is None:
            mismatches.append(f"item {item_id} is not in this report")
            continue
        stage_rec = next((s for s in rec["stages"] if s["stage"] == stage), None)
        if stage_rec is None:
            mismatches.append(f"item={item_id} stage={stage}: no such stage")
            continue
        if field not in stage_rec:
            mismatches.append(f"item={item_id} stage={stage} field={field}: field absent")
            continue
        actual = stage_rec[field]
        if actual != expected:
            mismatches.append(f"item={item_id} stage={stage} field={field} expected={expected!r} actual={actual!r}")
            continue
        compared_items.add(item_id)
    if mismatches:
        return 1, "hand-verification mismatch: " + "; ".join(mismatches)
    if len(compared_items) < 3:
        return 1, f"hand-verification compared only {len(compared_items)} distinct item(s) (CT-007 needs >=3)"
    return 0, f"hand-verification: all {len(entries)} entries matched across {len(compared_items)} items"


# ---------------------------------------------------------------------------
# Output assembly (C-002 canonical JSON + body_hash)
# ---------------------------------------------------------------------------
# V2-7: CURRENT-state values written into an as-of report. They are reported
# (an operator wants today's status beside the as-of figures) but they are
# NOT frozen by --as-of, so body_hash is computed over frozen_projection(),
# which drops them; the block below names them machine-readably in every
# report. items.type is current-state too but is the stratum key and cannot
# be dropped -- it is named in select_sample.CURRENT_STATE_INPUTS instead.
LIVE_FIELDS = {
    "frozen_by_as_of": False,
    "excluded_from_body_hash": True,
    "paths": ["records[].final_status", "records[].data_quality_flags[STATUS_DESYNC]"],
    "reason": "items.status is a current-state column with no history; final_status and "
              "STATUS_DESYNC describe the item TODAY, not on --as-of",
}


def frozen_projection(doc):
    """The as-of-frozen part of a report: the document with every LIVE_FIELDS
    path removed. body_hash is computed over this, so the same --as-of over
    the same history gives the same body_hash however items.status moves."""
    out = dict(doc)
    if "records" in out:
        recs = []
        for r in out["records"]:
            r = dict(r)
            r.pop("final_status", None)
            r["data_quality_flags"] = [f for f in r.get("data_quality_flags", []) if f != "STATUS_DESYNC"]
            recs.append(r)
        out["records"] = recs
    return out


def write_report(out_path, body, run_meta):
    doc = dict(body)
    doc["schema"] = SCHEMA
    doc["body_hash"] = body_hash_of(frozen_projection(doc))
    doc["run_meta"] = run_meta
    data = (canon(doc) + "\n").encode("utf-8")
    out_dir = os.path.dirname(os.path.abspath(out_path)) or "."
    os.makedirs(out_dir, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=out_dir, prefix=".cycle_report.")
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
        os.replace(tmp, out_path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    return doc


def render_md(doc):
    lines = ["# Cycle-Time Report", ""]
    if doc.get("state") == "NO_DATA_IN_WINDOW":
        w = doc["window"]
        lines.append("no data in window [{}, {}]".format(w["from"], w["to"]))
        return "\n".join(lines) + "\n"
    lines.append("as_of: {}".format(doc.get("as_of")))
    lines.append("window: {} .. {}".format(doc["window"]["from"], doc["window"]["to"]))
    lines.append("")
    for r in doc.get("records", []):
        lines.append("## {} ({})".format(r["item_id"], r["item_type"]))
        for s in r["stages"]:
            elapsed = s["elapsed"]
            lines.append("- {}: {}".format(s["stage"], elapsed if elapsed == "UNMEASURED" else f"{int(elapsed)}ms"))
        lines.append("")
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
def require_as_of(as_of):
    if not as_of:
        print("cycle_report: --as-of YYYY-MM-DD is required (no default to today, C-003)", file=sys.stderr)
        return False
    if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", as_of):
        print(f"cycle_report: --as-of must be YYYY-MM-DD, got {as_of!r}", file=sys.stderr)
        return False
    try:
        datetime.date.fromisoformat(as_of)
    except ValueError:
        print(f"cycle_report: --as-of is not a valid calendar date: {as_of!r}", file=sys.stderr)
        return False
    return True


def build_arg_parser():
    # `__doc__` is `None` under `python -OO`; narrow to the empty description
    # argparse accepts rather than raising (custody_sweep.py's R9b-I1 fix).
    p = argparse.ArgumentParser(prog="cycle_report.py", description=(__doc__ or "").split("\n\n")[0])
    p.add_argument("--config")
    p.add_argument("--as-of", required=True)
    p.add_argument("--window-days", type=int, default=90)  # DEC-03
    p.add_argument("--min-per-type", type=int, default=5)
    # Accepted for CLI-shape compatibility with the contract's Invocation
    # grammar; not separately consulted. CT-001's own sample-selection rule
    # ("Takes ... plus every item with a Reopened event in the window") is
    # unconditional -- reopened-in-window items are always included by the
    # full-sampling and --window-json paths regardless of this flag's value.
    p.add_argument("--include-reopened", action="store_true", default=True)
    p.add_argument("--hand-verified")
    p.add_argument("--out", required=True)
    p.add_argument("--md")
    p.add_argument("--determinism-check", action="store_true")
    p.add_argument("--bulk-threshold", type=int, default=10)
    # ATM-1055-batch fix (S12, defect 2): explicit opt-in directory to scan
    # for T034 review_record.py output (schema review-record/v1) to measure
    # the review_rounds stage -- no default (the contract names no single
    # canonical directory for these records, S11.4.6 never-guess).
    p.add_argument("--review-records-dir")
    # test-only extensions
    p.add_argument("--item")
    p.add_argument("--tracker-export")
    p.add_argument("--window-json")
    p.add_argument("--db-path")
    p.add_argument("--repo-root")
    # None = not given: select_sample.resolve_needle() applies the default, or
    # derives the needle at the as-of when the default postdates it (V2-8).
    p.add_argument("--needle-present-id")
    p.add_argument("--needle-fixed-event")
    p.add_argument("--needle-fixed-on-date")
    p.add_argument("--needle-fabricated-id")
    return p


def main(argv):
    args = build_arg_parser().parse_args(argv)

    if not require_as_of(args.as_of):
        return 2
    # Round 4: the SAME usage rules select_sample.py enforces, so the two
    # cycle tools accept the same windows (V2-2: one sample): --window-days
    # and --min-per-type must be positive. Before this, a negative window was
    # an empty [from > to] window reported as "no data", and 0 was accepted
    # here ([D, D]) while select_sample refused it. (closure/escape_classify.py
    # -- another tool, another contract -- reads --window-days 0 as [D, D].)
    # --window-json mode takes its bounds from the file; the flags are still
    # validated.
    if args.window_days <= 0:
        print(f"cycle_report: --window-days must be a positive integer, got {args.window_days!r}", file=sys.stderr)
        return 2
    if args.min_per_type <= 0:
        print(f"cycle_report: --min-per-type must be a positive integer, got {args.min_per_type!r}", file=sys.stderr)
        return 2

    # F6 fix (S12-remediation follow-up round, 2026-10-03): a mistyped or
    # nonexistent --review-records-dir path previously fell straight through
    # to review_rounds_stage()'s own `not os.path.isdir(records_dir)` guard,
    # which returns None -- indistinguishable, to the caller, from the
    # legitimate "this is a real, existing, but genuinely-empty directory"
    # state (no review records exist yet). A blind/broken instrument (a path
    # that does not exist at all) must never be read as the SAME honest
    # "zero records found" result a real empty directory produces
    # (S11.4.201(6)) -- refuse closed rather than silently degrade. A
    # genuinely-empty EXISTING directory is unaffected (os.path.isdir is
    # True for it) and still correctly falls through to UNMEASURED.
    if args.review_records_dir is not None and not os.path.isdir(args.review_records_dir):
        print(
            "cycle_report: --review-records-dir path does not exist (or is "
            f"not a directory): {args.review_records_dir!r} -- refusing rather than silently treating "
            "a likely operator typo/mistyped path the SAME as a genuinely-"
            "empty-but-valid directory (S11.4.201(6): a blind instrument and "
            "a clean artifact must never return the identical quiet result)", file=sys.stderr)
        return 2

    repo_root = os.path.abspath(args.repo_root) if args.repo_root else default_repo_root()
    db_path = args.db_path or os.path.join(repo_root, "docs", "workable_items.db")

    if args.determinism_check:
        return run_determinism_check(argv, args, repo_root)

    conn = open_db_readonly(db_path)
    if conn is None:
        print(f"cycle_report: tracker DB unreadable at {db_path}", file=sys.stderr)
        return 4

    # The as-of every rule below cuts at: window.to in --window-json mode
    # (that mode's own end), --as-of everywhere else.
    wdoc = None
    if args.window_json:
        with open(args.window_json, encoding="utf-8") as fh:
            wdoc = json.load(fh)
        window = {"from": wdoc["window"]["from"], "to": wdoc["window"]["to"]}
        as_of = window["to"]
        # V3-7 (T048 restart round 3): the body is labelled with --as-of, and
        # every rule cuts at window.to -- a report labelled as of one day but
        # cut at another misstates what it measured. The two must agree; a
        # mismatch is a usage error, refused before anything is written.
        if args.as_of != as_of:
            print(f"cycle_report: --window-json window.to ({as_of}) differs from --as-of ({args.as_of}): the report "
                  f"would be labelled as of {args.as_of} but cut at {as_of} -- refusing (pass --as-of {as_of})", file=sys.stderr)
            return 2
    else:
        as_of = args.as_of
        window = select_sample.window_for(args.as_of, args.window_days)

    # CT-009: needle BEFORE any sampling (V2-8: derived at the as-of when the
    # default needle row postdates it -- select_sample.resolve_needle).
    needle = select_sample.resolve_needle(
        conn, args.needle_present_id, args.needle_fixed_event, args.needle_fixed_on_date,
        args.needle_fabricated_id, as_of)
    ok, detail = run_needle(conn, needle["present_id"], needle["present_event"],
                            needle["present_on_date"], needle["fabricated_id"])
    print("cycle_report: {} (needle source: {})".format(detail, needle["source"]), file=sys.stderr)
    if not ok:
        return 3

    run_meta = {"host": os.uname().nodename if hasattr(os, "uname") else "unknown", "needle": needle}
    min_n, bulk = args.min_per_type, args.bulk_threshold

    # --- Mode: --window-json (empty-window / real-window live query) ---
    # Every candidate in the window becomes a record (take_all); the strata,
    # exclusions and usable counts still come from the shared selection.
    if args.window_json:
        closures = db_closures_in_window(conn, window["from"], window["to"])
        reopens = db_reopened_in_window(conn, window["from"], window["to"])
        type_of = {atm_id: itype for atm_id, itype in list(closures) + list(reopens)}
        if not type_of:
            body = {"as_of": as_of, "window": window, "state": "NO_DATA_IN_WINDOW"}
            return finish(args, body, run_meta,
                          "cycle_report: no data in window [{}, {}]".format(window["from"], window["to"]))
        rows_by_id = {}
        for item_id in sorted(type_of):
            item_row = db_item_row(conn, item_id)
            if item_row is None:
                return blind_missing_item(item_id)
            rows_by_id[item_id] = (item_row, db_item_history(conn, item_id))
        sel = shared_selection(type_of, {i: h for i, (_r, h) in rows_by_id.items()},
                               window, as_of, min_n, bulk, take_all=True)
        records = records_for_selection(sel, rows_by_id, window, as_of, repo_root, args.review_records_dir)
        population = [(i, type_of[i], h) for i, (_r, h) in rows_by_id.items()]
        body = report_body(args, window, records, sel, population, as_of)
        return finish(args, body, run_meta, None, records)

    # --- Mode: --tracker-export (single synthetic item, Shape A or B) ---
    if args.tracker_export:
        with open(args.tracker_export, encoding="utf-8") as fh:
            fx = json.load(fh)
        item = fx["item"]
        history = fx.get("item_history", [])
        iid = item["atm_id"]
        sel = shared_selection({iid: item["type"]}, {iid: history}, window, as_of, min_n, bulk, take_all=True)
        sel_item = sel["items"][0]
        if "stages" in fx:
            stages = [passthrough_stage(s) for s in fx["stages"]]
            # Preserve the contract's fixed stage order regardless of input order.
            by_stage = {s["stage"]: s for s in stages}
            stages = [by_stage[s] for s in STAGES]
            token_stages = [s["tokens"] for s in stages if "tokens" in s]
            cut = history_upto(history, as_of)
            # R5 I7: Shape A no longer hardcodes `data_quality_flags: []` --
            # when the fixture supplies item_history the SAME flag code runs;
            # when it supplies none, nothing was evaluated and the record says
            # so (data_quality_flags_evaluated: false) instead of presenting an
            # unevaluated empty list as "zero flags found".
            record = {
                "item_id": iid, "item_type": item["type"], "window": window,
                "selection_reason": sel_item["selection_reason"],
                "excluded": sel_item["excluded_from_duration"],
                "exclusion_reason": sel_item["exclusion_reason"], "stages": stages,
                "total_elapsed": total_of(stages),
                "total_tokens": sum(token_stages) if token_stages else "UNMEASURED",
                "final_status": item.get("status"), "reopen_count": reopen_count(cut),
                "data_quality_flags": sorted(set(history_flags(item.get("status"), history, cut))),
            }
            if not history:
                record["data_quality_flags_evaluated"] = False
        else:
            git_log_entries = [
                {"sha": g["sha"], "author_date": g["author_date"],
                 "committer_date": g["committer_date"], "message": g.get("message", "")}
                for g in fx.get("git_log", [])
            ]
            record = build_record_for_item(
                iid, item["type"], item.get("status"), history,
                sel_item["selection_reason"], window, as_of,
                git_log_entries=git_log_entries,
                evidence_files_present=fx.get("evidence_files_present"),
                repo_root=repo_root, review_records_dir=args.review_records_dir,
                exclusion_reason=sel_item["exclusion_reason"],
            )
        records = [record]
        body = report_body(args, window, records, sel, [(iid, item["type"], history)], as_of)
        return finish(args, body, run_meta, None, records)

    # --- Mode: --item (single real item, live DB) ---
    if args.item:
        item_row = db_item_row(conn, args.item)
        if item_row is None:
            print(f"cycle_report: item {args.item} not found in tracker DB", file=sys.stderr)
            return 4
        history = db_item_history(conn, args.item)
        rows_by_id = {args.item: (item_row, history)}
        sel = shared_selection({args.item: item_row["type"]}, {args.item: history},
                               window, as_of, min_n, bulk, take_all=True)
        records = records_for_selection(sel, rows_by_id, window, as_of, repo_root, args.review_records_dir)
        body = report_body(args, window, records, sel, [(args.item, item_row["type"], history)], as_of)
        return finish(args, body, run_meta, None, records)

    # --- Full production mode: CT-001 live sampling in [window.from, window.to] ---
    if not args.config:
        print("cycle_report: --config is required in full-sampling mode "
              "(no test-only override given); fails closed rather than "
              "guessing a config path (common-conventions.md Placement "
              "clause, §11.4.6)", file=sys.stderr)
        return 2

    closures = db_closures_in_window(conn, window["from"], window["to"])
    reopens = db_reopened_in_window(conn, window["from"], window["to"])
    type_of = {atm_id: itype for atm_id, itype in list(closures) + list(reopens)}
    # Every candidate's FULL history is read once; the as-of cut is applied
    # by history_upto() at each use (R5 B1).
    full_hist = {atm_id: db_item_history(conn, atm_id) for atm_id in sorted(type_of)}
    sel = shared_selection(type_of, full_hist, window, as_of, min_n, bulk, take_all=False)
    if not sel["items"]:
        body = {"as_of": as_of, "window": window, "state": "NO_DATA_IN_WINDOW"}
        return finish(args, body, run_meta,
                      "cycle_report: no data in window [{}, {}]".format(window["from"], window["to"]))

    rows_by_id = {}
    for it in sel["items"]:
        item_row = db_item_row(conn, it["item_id"])
        if item_row is None:
            return blind_missing_item(it["item_id"])
        rows_by_id[it["item_id"]] = (item_row, full_hist[it["item_id"]])
    records = records_for_selection(sel, rows_by_id, window, as_of, repo_root, args.review_records_dir)
    population = [(i, type_of[i], full_hist[i]) for i in type_of]
    body = report_body(args, window, records, sel, population, as_of)
    return finish(args, body, run_meta, None, records)


def records_for_selection(sel, rows_by_id, window, as_of, repo_root, review_records_dir):
    """One record per item of the shared selection, carrying its selection
    reason and exclusion from select_sample (V2-2)."""
    records = []
    for it in sel["items"]:
        item_row, history = rows_by_id[it["item_id"]]
        records.append(build_record_for_item(
            it["item_id"], item_row["type"], item_row["status"], history,
            it["selection_reason"], window, as_of, repo_root=repo_root,
            review_records_dir=review_records_dir, exclusion_reason=it["exclusion_reason"]))
    return records


def blind_missing_item(item_id):
    """An id returned by the window query (which JOINs items) with no items
    row by the time it is read: BLIND (C-001 exit 4) -- never a defaulted
    "Task" type and a None status (the pre-fix behaviour, which invented a
    type for an item it could not read)."""
    print(f"cycle_report: BLIND: {item_id} appeared in the window query but has no items row "
          "(concurrent write?) -- no honest report is possible", file=sys.stderr)
    return 4


def report_body(args, window, records, sel, population, as_of):
    return {
        "as_of": as_of, "window": window,
        "selection_rule": select_sample.selection_rule(sel["take_all"]),
        "current_state_inputs": select_sample.CURRENT_STATE_INPUTS,
        "live_fields": LIVE_FIELDS,
        "strata": render_strata(sel["strata"], args.min_per_type),
        "excluded": sel["excluded"],
        "records": sorted(records, key=lambda r: r["item_id"]),
        "medians": compute_medians(records),
        "medians_excluded_records": sorted(r["item_id"] for r in records if r.get("excluded")),
        "reopen": compute_reopen_block(population, window, as_of),
        "instrument_gaps": compute_instrument_gaps(records),
    }


def finish(args, body, run_meta, message, records=None):
    """CT-007 is applied in EVERY mode that produces records (R5 I4: the
    --window-json mode previously ignored --hand-verified), then the report
    is written."""
    if args.hand_verified and records is not None:
        rc, msg = check_hand_verified(records, args.hand_verified)
        print(f"cycle_report: {msg}", file=sys.stderr)
        if rc != 0:
            return rc
    elif args.hand_verified:
        print("cycle_report: --hand-verified given but the window is empty -- nothing "
              "to compare (CT-007 needs >=3 items)", file=sys.stderr)
        return 1
    doc = write_report(args.out, body, run_meta)
    if args.md:
        with open(args.md, "w", encoding="utf-8") as fh:
            fh.write(render_md(doc))
    if message:
        print(message)
    return 0


def _strip_flag_with_value(argv, flag):
    """Remove `flag VALUE` and `flag=VALUE` occurrences from argv."""
    out, skip = [], False
    for a in argv:
        if skip:
            skip = False
            continue
        if a == flag:
            skip = True
            continue
        if a.startswith(flag + "="):
            continue
        out.append(a)
    return out


def run_determinism_check(argv, args, repo_root):
    """C-003: run twice in fresh subprocesses (each with its own hash seed)
    and compare body_hash. R5 M10 fixes: the caller's --out/--md are stripped
    from the inner runs (previously both runs wrote the caller's --md and
    --out was never written); on a deterministic verdict run 1's document is
    written to --out and --md rendered once. A child exiting 1/2/3/4 has its
    own code propagated (a hand-verification mismatch, a usage error or a
    failed needle is not a determinism finding); a timeout is BLIND (exit 4,
    C-001 "no honest verdict is possible") and is reported as a timeout, not
    as an unreadable DB."""
    inner = _strip_flag_with_value(_strip_flag_with_value(
        [a for a in argv if a != "--determinism-check"], "--out"), "--md")
    hashes, docs = [], []
    with tempfile.TemporaryDirectory() as tmp:
        for i in (1, 2):
            out_i = os.path.join(tmp, f"run{int(i)}.json")
            cmd = [sys.executable, os.path.abspath(__file__)] + inner + ["--out", out_i]
            try:
                proc = subprocess.run(cmd, cwd=repo_root, capture_output=True, text=True, timeout=120, check=False)
            except subprocess.TimeoutExpired:
                print(f"cycle_report: BLIND: determinism-check run {int(i)} timed out after 120s -- no determinism verdict is possible (C-001 exit 4)", file=sys.stderr)
                return 4
            if proc.returncode != 0 or not os.path.exists(out_i):
                sys.stderr.write(proc.stderr)
                print(f"cycle_report: determinism-check run {int(i)} exited {int(proc.returncode)} -- propagating it (no determinism verdict)", file=sys.stderr)
                return proc.returncode if proc.returncode in (1, 2, 3, 4) else 4
            with open(out_i, encoding="utf-8") as fh:
                doc = json.load(fh)
            hashes.append(doc.get("body_hash"))
            docs.append(doc)
    if hashes[0] is None or hashes[0] != hashes[1]:
        print(f"cycle_report: nondeterministic: run1={hashes[0]} run2={hashes[1]}", file=sys.stderr)
        return 1
    body = {k: v for k, v in docs[0].items() if k not in ("schema", "body_hash", "run_meta")}
    doc = write_report(args.out, body, docs[0].get("run_meta", {}))
    if args.md:
        with open(args.md, "w", encoding="utf-8") as fh:
            fh.write(render_md(doc))
    print(f"cycle_report: deterministic (body_hash={hashes[0]})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
