#!/usr/bin/env bash
# cm_workable_items_db_present_mutation_test.sh — paired §1.1 meta-test for
# cm_workable_items_db_present.sh (CM-WORKABLE-ITEMS-DB-PRESENT, §11.4.93).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves every isolatable check of the gate can FAIL, on fixtures built from REAL
# SQLite databases created by a REAL sqlite3 (no doubles, §11.4.289).
#
# Cases (golden):
#   G1 DB at the engine's version, isolation intact            -> exit 0
#   G2 DB one migration BEHIND the engine (stale)              -> exit 1
#   G3 DB AHEAD of the shipped engine                          -> exit 1
#   G4 the DB file is not a SQLite database                    -> exit 1
#   G5 no DB on disk                                           -> exit 1
#   G6 the engine declares no migration target                 -> exit 2 (BLIND)
#   G7 the §11.4.77 DDL (schema.sql) is missing                -> exit 1
#   G8 a *_test.go carrier declares a bogus higher version     -> exit 0
#      (the shipped engine's own tests seed schema_version values; a test
#      fixture is a CARRIER, never a migration — §11.4.201(7)(a))
#
# Paired mutations (one-place mutant copies of the gate):
#   GM0 identity control              -> every case passes unchanged
#   GM1 stale branch disabled         -> G2 must be caught
#   GM2 ahead branch disabled         -> G3 must be caught
#   GM3 test-carrier exclusion dropped-> G8 must be caught (it goes BLIND instead)
#   GM4 absent DB returns 0           -> G5 must be caught
#   GM5 DDL requirement removed       -> G7 must be caught
#
# Honest limit (§11.4.6): C4's `PRAGMA integrity_check` has no mutation of its
# own. Its distinct detection would be a structurally-corrupt database that still
# answers `SELECT … FROM meta`; measured while building this harness, corrupting
# a b-tree page breaks the `meta` query as well, so such a fixture could not be
# constructed — C4 is stated as defence-in-depth (a clearer message for a
# non-database file, exercised by G4) and is NOT claimed mutation-verified.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_workable_items_db_present_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_WIDB_PRESENT_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). The real repository and the real
#   database are never touched (§11.4.84).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.93, §11.4.95, §11.4.77, §11.4.201(1)/(7)(a)/(7)(b), §11.4.289,
#   §11.4.18 (guide: docs/scripts/cm_workable_items_db_present.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_WIDB_PRESENT_GATE_UNDER_TEST:-$HERE/cm_workable_items_db_present.sh}"
for dep in sqlite3 python3; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_widb_present_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

ENGINE_REL="scripts/workable-items"

# engine_tree <root>  : the shipped-engine shape the gate reads
engine_tree() {
    local r="$1"
    mkdir -p "$r/$ENGINE_REL/cmd/workable-items"
    printf -- '-- needle DDL\nCREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);\n' \
        > "$r/$ENGINE_REL/schema.sql"
    cat > "$r/$ENGINE_REL/cmd/workable-items/db.go" <<'GO'
package main

func migrate(db x) {
	_, err := db.Exec(`UPDATE meta SET value='6' WHERE key='schema_version' AND CAST(value AS INTEGER) < 6`)
	_, err2 := db.Exec(`UPDATE meta SET value='8' WHERE key='schema_version' AND CAST(value AS INTEGER) < 8`)
	_ = err
	_ = err2
}
GO
}

# make_db <path> <version>
make_db() {
    local p="$1" v="$2"
    mkdir -p "$(dirname "$p")"
    sqlite3 "$p" "CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT); INSERT INTO meta VALUES('schema_version','$v');" >/dev/null
}

# fixture <dir> <mode>
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d"
    case "$mode" in
        current)
            engine_tree "$d"; make_db "$d/docs/workable_items.db" 8 ;;
        stale)
            engine_tree "$d"; make_db "$d/docs/workable_items.db" 7 ;;
        ahead)
            engine_tree "$d"; make_db "$d/docs/workable_items.db" 99 ;;
        not-a-db)
            engine_tree "$d"
            mkdir -p "$d/docs"
            printf 'this is not a sqlite database at all\n' > "$d/docs/workable_items.db" ;;
        absent)
            engine_tree "$d" ;;
        no-migrations)
            mkdir -p "$d/$ENGINE_REL/cmd/workable-items"
            printf -- '-- needle DDL\n' > "$d/$ENGINE_REL/schema.sql"
            printf 'package main\n' > "$d/$ENGINE_REL/cmd/workable-items/db.go"
            make_db "$d/docs/workable_items.db" 8 ;;
        no-ddl)
            mkdir -p "$d/$ENGINE_REL/cmd/workable-items"
            cat > "$d/$ENGINE_REL/cmd/workable-items/db.go" <<'GO'
package main

func migrate(db x) { db.Exec(`UPDATE meta SET value='8' WHERE key='schema_version'`) }
GO
            make_db "$d/docs/workable_items.db" 8 ;;
        test-carrier)
            engine_tree "$d"; make_db "$d/docs/workable_items.db" 8
            cat > "$d/$ENGINE_REL/cmd/workable-items/db_test.go" <<'GO'
package main

func seed(t x) { t.Exec(`UPDATE meta SET value='99' WHERE key='schema_version'`) }
GO
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "${id}: fixture setup failed"; return; }
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} -> exit ${rc} as expected"
    else
        bad "${id} -> exit ${rc}, expected ${want} | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() {
    expect G1 0 current       "$1"
    expect G2 1 stale         "$1"
    expect G3 1 ahead         "$1"
    expect G4 1 not-a-db      "$1"
    expect G5 1 absent        "$1"
    expect G6 2 no-migrations "$1"
    expect G7 1 no-ddl        "$1"
    expect G8 0 test-carrier  "$1"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then ok "GM0 identity control: an unmodified copy passes every case"
        else bad "GM0 identity control failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"; fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_stale_branch_disabled \
    '    if [ "$db_version" -lt "$declared" ]; then' \
    '    if false; then'
mutate GM2_ahead_branch_disabled \
    '    elif [ "$db_version" -gt "$declared" ]; then' \
    '    elif false; then'
mutate GM3_test_carrier_exclusion_dropped \
    "grep -rhoE --include='*.go' --exclude='*_test.go' -- \"\$EXTRACT_RE\" \"\$dir\"" \
    "grep -rhoE --include='*.go' -- \"\$EXTRACT_RE\" \"\$dir\""
mutate GM4_absent_db_passes \
    '    fail "C1 no ${DB} at ${ROOT} — §11.4.93'"'"'s single source of truth is absent"' \
    '    exit 0'
mutate GM5_ddl_requirement_removed \
    '    fail "C2 ${ENGINE}/schema.sql is missing — the §11.4.93 database has no committed regeneration mechanism (§11.4.77)"' \
    '    : "C2 disabled by the mutation harness"'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
