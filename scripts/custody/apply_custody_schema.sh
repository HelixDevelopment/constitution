#!/usr/bin/env bash
# apply_custody_schema.sh — create/upgrade the §11.4.146(D3) custody store.
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# Applies `custody_schema.sql` (the guard_registry + verdicts + views of the
# status-custody chain, plus the `evidence_closures` table that carries the
# `closure_kind` axis) to a custody database, idempotently. Kept as its own
# script, rather than an inline `sqlite3 < file` in the sweep, because creating
# schema is a MUTATION and the sweep is a READ (§11.4.233(F) control-plane /
# data-plane separation): a gate that writes the store it judges can make its
# own fixture true.
#
# The applier is project-agnostic (§11.4.28(B)): it takes the database path as
# an argument and carries no project literal. The consumer supplies the path as
# DATA (§11.4.35) — `custody_sweep.py --config <cfg>` reads `custody_db` from
# the same config file.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   apply_custody_schema.sh <custody-db-path> [--schema <schema.sql>]
#   apply_custody_schema.sh --help
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   $1                     target SQLite file (created if absent)
#   --schema <path>        override the schema file (default: sibling
#                          custody_schema.sql)
#   CUSTODY_SCHEMA_SQLITE  sqlite3 binary override (default: sqlite3)
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   stdout: machine-readable lines only
#     `SCHEMA: APPLIED <db> tables=<n> version=<n>`  (exit 0)
#     `SCHEMA: FAIL <reason>`                        (exit 1)
#     `SCHEMA: BLIND <reason>`                       (exit 2)
#     `SCHEMA: SKIP <reason>`                        (exit 4)
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Creates the target database file (and its parent directory) if absent, and
#   creates the schema objects inside it. Every statement is `IF NOT EXISTS`,
#   so a second run changes nothing. No network, no git, no commit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3 (>= 3.24 for the view + upsert-free `IF NOT EXISTS` forms
#   used here). Parses clean under `bash -n` (§11.4.67).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 — schema applied and verified.
#   1 — the schema apply or its verification failed.
#   2 — environment error (no sqlite3, unreadable schema, unusable target).
#   4 — nothing to do (informational; never a PASS shape).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/apply_custody_schema.md` (§11.4.18 external guide),
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.28, §11.4.35, §11.4.233(F),
#   §11.4.201 (BLIND never a pass).
#
# Classification: universal (§11.4.17).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
SCHEMA="${HERE}/custody_schema.sql"
SQLITE="${CUSTODY_SCHEMA_SQLITE:-sqlite3}"
DB=""
SHOW=0

while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h) SHOW=1; shift ;;
        --schema)  SCHEMA="${2:?--schema needs a path}"; shift 2 ;;
        --)        shift; break ;;
        -*)        echo "SCHEMA: BLIND unknown option '$1'" >&2; exit 2 ;;
        *)
            if [ -z "$DB" ]; then DB="$1"; shift
            else echo "SCHEMA: BLIND unexpected operand '$1'" >&2; exit 2; fi
            ;;
    esac
done
[ -n "${1:-}" ] && { echo "SCHEMA: BLIND unexpected operand '$1'" >&2; exit 2; }

if [ "$SHOW" -eq 1 ]; then
    [ -n "$DB" ] || { sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }
fi

[ -n "$DB" ] || { echo "SCHEMA: BLIND no target database given (see --help)" >&2; exit 2; }
[ -f "$SCHEMA" ] || { echo "SCHEMA: BLIND schema file not found: $SCHEMA" >&2; exit 2; }
[ -r "$SCHEMA" ] || { echo "SCHEMA: BLIND schema file not readable: $SCHEMA" >&2; exit 2; }
command -v "$SQLITE" >/dev/null 2>&1 || { echo "SCHEMA: BLIND sqlite3 not available ($SQLITE)" >&2; exit 2; }

# A target that exists but is not a database must be BLIND, never overwritten.
if [ -e "$DB" ]; then
    if ! "$SQLITE" -readonly "$DB" 'PRAGMA schema_version;' >/dev/null 2>&1; then
        echo "SCHEMA: BLIND target exists and is not a readable SQLite database: $DB" >&2
        exit 2
    fi
else
    # create the parent directory so a fresh consumer checkout does not need a
    # separate mkdir; fail loudly if that is impossible.
    d="$(dirname "$DB")"
    [ -d "$d" ] || mkdir -p "$d" 2>/dev/null || {
        echo "SCHEMA: BLIND cannot create parent directory: $d" >&2; exit 2; }
fi

err="$("$SQLITE" "$DB" < "$SCHEMA" 2>&1 >/dev/null)" || {
    echo "SCHEMA: FAIL applying $SCHEMA to $DB"
    # shellcheck disable=SC2001  # the reason is multi-line sqlite output; collapse for one machine line
    [ -n "$err" ] && echo "SCHEMA-DETAIL: $(printf '%s' "$err" | tr '\n' ' ')"
    exit 1
}

# CREATE TABLE IF NOT EXISTS cannot add a column to a store built from an older
# schema, so a store predating verdicts.evidence_sha256 would read APPLIED and still
# make the recorder fail on insert. Upgrade it in place (nullable, so every existing
# row stays valid), only when the column is genuinely absent (idempotent).
if [ "$("$SQLITE" -readonly "$DB" "SELECT COUNT(*) FROM pragma_table_info('verdicts') WHERE name='evidence_sha256';" 2>/dev/null)" = "0" ]; then
    "$SQLITE" "$DB" "ALTER TABLE verdicts ADD COLUMN evidence_sha256 TEXT;" 2>/dev/null || {
        echo "SCHEMA: FAIL could not add verdicts.evidence_sha256 to $DB"; exit 1; }
fi

# Verification is a READ-BACK of the applied state, not the apply's exit status
# (§11.4.200: a tool's own success message is not proof). Count the objects we
# promised and read the recorded schema version back out of the store.
tables="$("$SQLITE" -readonly "$DB" \
    "SELECT COUNT(*) FROM sqlite_master
      WHERE type='table' AND name IN ('guard_registry','verdicts','evidence_closures','custody_meta');" 2>/dev/null)" || {
    echo "SCHEMA: BLIND cannot read back $DB after apply" >&2; exit 2; }
views="$("$SQLITE" -readonly "$DB" \
    "SELECT COUNT(*) FROM sqlite_master WHERE type='view' AND name='v_custody_verdict_pair';" 2>/dev/null)" || {
    echo "SCHEMA: BLIND cannot read views back from $DB" >&2; exit 2; }
version="$("$SQLITE" -readonly "$DB" \
    "SELECT value FROM custody_meta WHERE key='schema_version';" 2>/dev/null)" || {
    echo "SCHEMA: BLIND cannot read schema_version from $DB" >&2; exit 2; }

# The version is compared, not merely read: a store that predates
# `evidence_closures` must be REPORTED, never silently accepted as current
# (§11.4.201(6) — an unverifiable read-back is not a pass).
if [ "${tables:-0}" -ne 4 ] || [ "${views:-0}" -ne 1 ] || [ "${version:-}" != "2" ]; then
    echo "SCHEMA: FAIL read-back mismatch on $DB (tables=$tables views=$views version='${version:-}')"
    exit 1
fi

echo "SCHEMA: APPLIED $DB tables=${tables} version=${version}"
exit 0
