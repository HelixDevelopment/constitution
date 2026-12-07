#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_workable_items_db_present.sh — CM-WORKABLE-ITEMS-DB-PRESENT gate (§11.4.93).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.93 makes the workable-items SQLite database the single source of truth
# for every workable item, and names this gate as
#
#   "`CM-WORKABLE-ITEMS-DB-PRESENT` (DB regen mechanism per §11.4.77 + DB
#    schema-version current)".
#
# "Present" therefore means more than "a file exists": the file must be a
# READABLE database in the shape the shipped engine expects, at the CURRENT
# schema version. A database frozen two migrations behind is present-but-stale —
# the exact §11.4 PASS-bluff shape (a claim that the SSoT is usable while the
# engine would have to migrate it before it could be trusted).
#
# Checks:
#   C0 control needle — the version-extraction instrument is certified on a
#      synthetic sample before any real extraction result is believed;
#   C1 the database file exists and is readable;
#   C2 the regeneration mechanism is present per §11.4.77 (the DDL the engine
#      applies: <root>/scripts/workable-items/schema.sql);
#   C3 the engine's own migration sources declare the current schema version;
#   C4 the database opens and passes `PRAGMA integrity_check`;
#   C5 `meta.schema_version` is present and a positive integer;
#   C6 that value EQUALS the version extracted from the engine's migration
#      sources — a lower value is a stale database, a higher value is a
#      database written by an engine this checkout does not have.
#
# ── Control needle (§11.4.201(7)(b)) ────────────────────────────────────────
# An extraction that finds no version and an extraction whose regexes cannot
# match both yield "nothing". Before C3 is believed, the SAME greps are run over
# a synthetic sample carrying one of each migration shape; if the needles are not
# found, the gate is BLIND (exit 2) and claims nothing about the database.
#
# ── Read-only guarantee (§11.4.84) ──────────────────────────────────────────
# The database is opened through a read-only URI (`file:<path>?mode=ro`), so the
# gate can never migrate, checkpoint or otherwise write the tracked artifact it
# is judging. Honest limit (§11.4.6): frames sitting in an un-checkpointed
# `-wal` sidecar are not replayed by a read-only open, so a schema version
# visible only there is not seen — the sidecar is gitignored (§11.4.95) and a
# checkpoint makes it visible.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_workable_items_db_present.sh [--root <project-root>] [--db <relpath>]
#                                   [--engine <reldir>] [--quiet]
#     --root DIR      project root (default: this script's repository)
#     --db RELPATH    DB path relative to the root (default: docs/workable_items.db)
#     --engine RELDIR engine tree holding the migration sources
#                     (default: scripts/workable-items)
#     --quiet         suppress PASS lines (FAIL/BLIND lines always print)
#     -h|--help       print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The database file and the engine's `.go` migration sources + `schema.sql`.
#   No environment variable affects the verdict.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. A needle sample lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, grep, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.93 (the anchor), §11.4.95 (the DB is tracked — CM-WORKABLE-ITEMS-
#   DB-TRACKED), §11.4.77 (a generated artifact needs a committed regeneration
#   mechanism), §11.4.201(1)/(6)/(7)(b), §11.4.6, §1.1 (paired mutation:
#   cm_workable_items_db_present_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_workable_items_db_present.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (an instrument could not be certified — never a
#   pass) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-WORKABLE-ITEMS-DB-PRESENT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DB="docs/workable_items.db"
ENGINE="scripts/workable-items"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db) [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB="$2"; shift 2 ;;
        --engine) [ $# -ge 2 ] || { echo "${GATE}: --engine needs a value" >&2; exit 64; }; ENGINE="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# The two migration shapes the engine actually uses:
#   UPDATE meta SET value='8' WHERE key='schema_version' ...
#   INSERT INTO meta(key,value,last_modified) VALUES('schema_version','3', ...)
EXTRACT_RE="SET value='[0-9]+' WHERE key='schema_version'|VALUES\('schema_version','[0-9]+'"

# extract_versions <dir> : every schema version the SHIPPED engine migrates to.
# `*_test.go` files are EXCLUDED (§11.4.201(7)(a) — carrier vs thing): the
# engine's own tests deliberately seed schema_version values such as '10' to
# catch lexicographic-comparison regressions, and such a literal is a TEST
# FIXTURE, not a migration the engine performs. Measured on this corpus before
# the exclusion landed: including test files raised the "current" version from
# 8 (db.go) to 10 (a test seed) and reported the real, current database as
# stale — a §11.4.201(1) false-positive refusal produced by a carrier match.
extract_versions() {
    local dir="$1"
    [ -d "$dir" ] || return 0
    grep -rhoE --include='*.go' --exclude='*_test.go' -- "$EXTRACT_RE" "$dir" 2>/dev/null \
        | grep -oE "'[0-9]+'" | tr -d "'" | LC_ALL=C sort -n -u
}

# ── C0: certify the extraction instrument on synthetic samples ──────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_widb_present.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
mkdir -p "${needle_dir:?}/needle"
{
    printf "const q = \`UPDATE meta SET value='7' WHERE key='schema_version' AND CAST(value AS INTEGER) < 7\`\n"
    printf "const r = \`INSERT INTO meta(key,value,last_modified) VALUES('schema_version','5',datetime('now'))\`\n"
} > "${needle_dir:?}/needle/needle.go"
# The exclusion needle: a TEST file declaring a bogus higher version MUST NOT be
# seen, or the test-carrier exclusion is broken.
printf "const t = \`UPDATE meta SET value='99' WHERE key='schema_version'\`\n" > "${needle_dir:?}/needle/needle_test.go"
needle_versions="$(extract_versions "${needle_dir:?}/needle")"
needle_saw_both=0
if printf '%s\n' "$needle_versions" | grep -qx '5' && printf '%s\n' "$needle_versions" | grep -qx '7'; then
    needle_saw_both=1
fi
[ "$needle_saw_both" -eq 1 ] \
    || blind "the version-extraction instrument did not see both synthetic migration samples (got '$(printf '%s' "$needle_versions" | tr '\n' ' ')') — a zero from it would be blindness, not absence"
if printf '%s\n' "$needle_versions" | grep -qx '99'; then
    blind "the version-extraction instrument read a version out of a *_test.go carrier (99) — the test-fixture exclusion is broken, so every 'current version' it reports is untrustworthy"
fi
say "✅ PASS  control needle: both migration shapes are visible and test-file carriers are excluded (versions: $(printf '%s' "$needle_versions" | tr '\n' ' ' | sed 's/ $//'))"

# ── C1: the database exists ─────────────────────────────────────────────────
if [ ! -f "$ROOT/$DB" ]; then
    fail "C1 no ${DB} at ${ROOT} — §11.4.93's single source of truth is absent"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
[ -r "$ROOT/$DB" ] || { fail "C1 ${DB} exists but is unreadable"; echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"; exit 1; }
pass "C1 database present at ${DB} ($(wc -c < "$ROOT/$DB" | tr -d ' ') bytes)"

# ── C2: the §11.4.77 regeneration mechanism (the DDL) ───────────────────────
if [ -f "$ROOT/$ENGINE/schema.sql" ]; then
    pass "C2 regeneration mechanism present ($ENGINE/schema.sql)"
else
    fail "C2 ${ENGINE}/schema.sql is missing — the §11.4.93 database has no committed regeneration mechanism (§11.4.77)"
fi

# ── C3: the engine declares a current schema version ────────────────────────
eng_dir="$ROOT/$ENGINE"
declared="$(extract_versions "$eng_dir" | tail -1)"
if [ -z "$declared" ]; then
    blind "no schema_version migration target found under ${ENGINE} — the current version is undeterminable, which is not a pass"
fi
pass "C3 engine declares schema version ${declared} (declared targets: $(extract_versions "$eng_dir" | tr '\n' ' ' | sed 's/ $//'))"

# ── C4/C5: the database opens, is intact, and carries a version ─────────────
command -v sqlite3 >/dev/null 2>&1 || blind "sqlite3 is required to read the database and is not available"
db_uri="file:$ROOT/$DB?mode=ro"
integrity="$(sqlite3 "$db_uri" 'PRAGMA integrity_check;' 2>&1)"
sqlite_rc=$?
if [ "$sqlite_rc" -ne 0 ] || [ "$integrity" != "ok" ]; then
    fail "C4 the database does not pass PRAGMA integrity_check (rc=${sqlite_rc}, answer=$(printf '%s' "$integrity" | head -1)) — corrupted or not a SQLite database"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
pass "C4 database integrity_check = ok"

db_version="$(sqlite3 "$db_uri" "SELECT value FROM meta WHERE key='schema_version';" 2>/dev/null | head -1 | tr -d '[:space:]')"
if [ -z "$db_version" ]; then
    fail "C5 meta.schema_version is absent from the database — its shape cannot be trusted"
elif ! printf '%s' "$db_version" | grep -qE '^[0-9]+$' || [ "$db_version" -le 0 ]; then
    fail "C5 meta.schema_version='${db_version}' is not a positive integer"
else
    pass "C5 meta.schema_version=${db_version}"
fi

# ── C6: the database's version matches the engine's current version ─────────
if printf '%s' "${db_version:-}" | grep -qE '^[0-9]+$'; then
    if [ "$db_version" -lt "$declared" ]; then
        fail "C6 the database is at schema ${db_version} but the shipped engine migrates to ${declared} — a stale database; run the engine's migration before treating the DB as the source of truth"
    elif [ "$db_version" -gt "$declared" ]; then
        fail "C6 the database is at schema ${db_version}, AHEAD of the shipped engine's ${declared} — the checkout does not contain the engine that produced it"
    else
        pass "C6 database schema ${db_version} matches the engine's current schema ${declared}"
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the workable-items database is present, intact, and schema-current"
exit 0
