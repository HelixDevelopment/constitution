#!/usr/bin/env bash
# cm_item_integrity_status_type_id.sh — §11.4.15/.16/.33/.54 CM-ITEM-INTEGRITY-STATUS-TYPE-ID
#
# Purpose:  FAIL when the workable-items store holds a row whose id is malformed or
#           duplicated, whose Type is outside the closed set {Bug,Feature,Task}
#           (§11.4.16), whose Status is outside the §11.4.15 closed set, or whose
#           type-aware closure word contradicts its Type (§11.4.33).
# Usage:    cm_item_integrity_status_type_id.sh [--db FILE]
# Inputs:   --db  sqlite3 workable-items database (default <root>/docs/workable_items.db)
# Outputs:  one line per offending id, then "VERDICT: PASS|FAIL|BLIND|SKIP <reason>".
#           Exit 0 PASS, 1 FAIL, 2 BLIND (sqlite3 absent / unreadable), 3 SKIP (no store).
# Side-effects: none (read-only queries).
# Dependencies: bash, sqlite3.
# Cross-refs:  Constitution.md §11.4.15/.16/.33/.54; docs/scripts/cm_item_integrity_status_type_id.md;
#              paired §1.1 scripts/gates/cm_item_integrity_status_type_id_mutation_test.sh.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DB="$ROOT/docs/workable_items.db"
while [ $# -gt 0 ]; do
    case "$1" in
        --db) DB="${2:?}"; shift 2 ;;
        -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) printf 'usage: %s [--db FILE]\n' "$(basename "$0")" >&2; exit 2 ;;
    esac
done
command -v sqlite3 >/dev/null 2>&1 || { printf 'VERDICT: BLIND no_sqlite3\n'; exit 2; }
[ -f "$DB" ] || { printf 'VERDICT: SKIP no_workable_items_db (%s)\n' "$DB"; exit 3; }
q() { sqlite3 -separator '|' "$DB" "$1" 2>/dev/null; }
total="$(q 'select count(*) from items;')"
[ -n "$total" ] || { printf 'VERDICT: BLIND unreadable_store (%s)\n' "$DB"; exit 2; }
[ "$total" -gt 0 ] || { printf 'VERDICT: SKIP empty_items_table\n'; exit 3; }

bad=0
emit() { printf '%s %s: %s\n' "$1" "$2" "$3"; bad=$((bad + 1)); }

while IFS='|' read -r id typ st; do
    [ -n "$id" ] || continue
    case "$id" in
        *[!A-Z0-9-]*|*[a-z]*) emit MALFORMED-ID "$id" "id does not match <KEY>-<number> (§11.4.54)" ;;
    esac
    case "$id" in
        *[0-9]) : ;;
        *) emit MALFORMED-ID "$id" "id carries no numeric suffix (§11.4.54)" ;;
    esac
done < <(q 'select atm_id,type,status from items;')

while IFS='|' read -r id n; do
    [ -n "$id" ] || continue
    [ "$n" -gt 1 ] && emit DUPLICATE-ID "$id" "id used by $n rows (§11.4.54 uniqueness)"
done < <(q 'select atm_id,count(*) from items group by atm_id having count(*) > 1;')

while IFS='|' read -r id typ; do
    [ -n "$id" ] || continue
    emit INVALID-TYPE "$id" "Type '$typ' not in closed set {Bug,Feature,Task} (§11.4.16)"
done < <(q "select atm_id,type from items where type not in ('Bug','Feature','Task');")

OPEN_SET="'Queued','In progress','Ready for testing','In testing','Reopened','Operator-blocked'"
while IFS='|' read -r id st; do
    [ -n "$id" ] || continue
    emit INVALID-STATUS "$id" "Status '$st' not in the §11.4.15/.33/.90 closed set"
done < <(q "select atm_id,status from items where status not in ($OPEN_SET,'Fixed (→ Fixed.md)','Implemented (→ Fixed.md)','Completed (→ Fixed.md)','Obsolete (→ Fixed.md)');")

while IFS='|' read -r id typ st; do
    [ -n "$id" ] || continue
    case "$typ/$st" in
        "Feature/Implemented (→ Fixed.md)"|"Task/Completed (→ Fixed.md)"|"Bug/Fixed (→ Fixed.md)") : ;;
        Bug/*|Feature/*|Task/*) emit CLOSURE-VOCAB "$id" "Type $typ closed as '$st' (§11.4.33 type-aware closure)" ;;
    esac
done < <(q "select atm_id,type,status from items where status in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)','Completed (→ Fixed.md)');")

if [ "$bad" -gt 0 ]; then
    printf 'VERDICT: FAIL %d integrity violation(s) across %s item(s)\n' "$bad" "$total"
    exit 1
fi
printf 'VERDICT: PASS %s item(s): ids unique+well-formed, Type and Status in their closed sets, closure words type-aware\n' "$total"
exit 0
