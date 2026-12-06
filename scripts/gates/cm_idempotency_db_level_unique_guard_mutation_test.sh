#!/usr/bin/env bash
# cm_idempotency_db_level_unique_guard_mutation_test.sh — paired §1.1 meta-test for
# cm_idempotency_db_level_unique_guard.sh (CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD, §11.4.253).
#
# Mutation class (§1.1 / D43) — the CONDITION is the shipped DDL plus the live database, so each case
# writes a scratch DDL / builds a scratch database and plants the violation THERE (a keyless table, a
# database that accepts a duplicate key). No gate line is edited.
#
# Cases
#   G1 a DDL where every table declares a key, DB refuses duplicates -> exit 0 (golden-FALSE)
#   G2 the LIVE DDL and database of this repository                 -> exit 0
#   M1 a CREATE TABLE with no PRIMARY KEY/UNIQUE                    -> exit 1
#   M2 the constraint only in a COMMENT (text without force)        -> exit 1
#   M3 the live database ACCEPTS a duplicate key                    -> exit 1
#   M4 DDL present, no database                                     -> exit 3 SKIP (never PASS)
#   M5 no DDL at all                                                -> exit 3 SKIP (never PASS)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.253, §11.4.108, §11.4.201(1),
#   docs/scripts/cm_idempotency_db_level_unique_guard.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="${CM_IDEM_GATE_UNDER_TEST:-$HERE/cm_idempotency_db_level_unique_guard.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
command -v sqlite3 >/dev/null 2>&1 || { echo "BLIND: sqlite3 required" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_idem_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }

GOOD_DDL='create table meta (key text primary key, value text);
create table pairs (id integer primary key autoincrement, k text, unique(k));'
mk(){ # mk <name> <ddl> [build-db]
  local d="$TMP/$1"; mkdir -p "$d/schema"; printf '%s\n' "$2" > "$d/schema/schema.sql"
  if [ "${3:-yes}" = yes ]; then
    sqlite3 "$d/docs.db" < "$d/schema/schema.sql" >/dev/null 2>&1
    sqlite3 "$d/docs.db" "insert into meta values('k','v');" >/dev/null 2>&1
  fi
  printf '%s' "$d"
}
run(){ bash "$GATE" --root "$1" --ddl "schema/schema.sql" --db "docs.db" --quiet >"$TMP/out" 2>&1; echo $?; }
expect(){ if [ "$2" = "$1" ]; then ok "$3 -> exit $1"; else bad "$3 -> expected $1, got $2 ($(tail -1 "$TMP/out"))"; fi; }

D="$(mk g1 "$GOOD_DDL")"; expect 0 "$(run "$D")" "G1 every table keyed, duplicates refused"
expect 0 "$(bash "$GATE" --root "$ROOT" --quiet >/dev/null 2>&1; echo $?)" "G2 the live DDL and database"

D="$(mk m1 'create table meta (key text primary key, value text);
create table ledger (id integer, entry text);')"
expect 1 "$(run "$D")" "M1 a keyless table"

D="$(mk m2 'create table meta (key text primary key, value text);
create table ledger (id integer, entry text -- unique(id) once we decide
);')"
expect 1 "$(run "$D")" "M2 constraint present only in a comment"

# A database whose meta table has no key constraint: the duplicate insert SUCCEEDS and the gate must FAIL.
D="$TMP/m3"; mkdir -p "$D/schema"; printf '%s\n' "$GOOD_DDL" > "$D/schema/schema.sql"
sqlite3 "$D/docs.db" "create table meta (key text, value text); insert into meta values('k','v');" >/dev/null 2>&1
expect 1 "$(run "$D")" "M3 the live database accepts a duplicate key"

D="$(mk m4 "$GOOD_DDL" no)"
expect 3 "$(run "$D")" "M4 DDL with no database is SKIP, never PASS"

E="$TMP/m5"; mkdir -p "$E"
expect 3 "$(run "$E")" "M5 no DDL is SKIP, never PASS"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
