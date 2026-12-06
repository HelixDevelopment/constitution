#!/usr/bin/env bash
# cm_reproduction_record_before_fix_mutation_test.sh — paired §1.1 meta-test for
# cm_reproduction_record_before_fix.sh (CM-REPRODUCTION-RECORD-BEFORE-FIX, §11.4.292(C)/§11.4.294).
#
# Mutation class (§1.1 / D43) — the CONDITION is the STORE's content, so each case builds a scratch
# database from a scratch DDL and plants a real violation IN it (an evidence-less state, a GREEN with
# no RED, an out-of-vocabulary state). Nothing the gate reads is hand-written prose and no gate line
# is edited.
#
# Cases
#   G1 a coherent store                                  -> exit 0 (golden-FALSE)
#   G2 a coherent store with an UNSET item (debt)        -> exit 0 (debt is reported, not a FAIL)
#   M1 reproduced-live with NO evidence                  -> exit 1
#   M2 blocked-no-device… with NO blocker                -> exit 1
#   M3 root-cause-found-with-evidence, no evidence       -> exit 1
#   M4 a GREEN command with no RED                       -> exit 1
#   M5 an out-of-vocabulary state (no DB CHECK)          -> exit 1
#   M6 no store at all                                   -> exit 3 SKIP (never PASS)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.292(C)/(E), §11.4.294(A)/(C), §11.4.201(1),
#   docs/scripts/cm_reproduction_record_before_fix.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_REPRO_GATE_UNDER_TEST:-$HERE/cm_reproduction_record_before_fix.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
command -v sqlite3 >/dev/null 2>&1 || { echo "BLIND: sqlite3 required" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_repro_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
mkdir -p "$TMP/root/docs"
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }

mk(){ # mk <name> <rows-sql> [with-check]
  local d="$TMP/root-$1" db="$TMP/root-$1/docs/store.db"
  mkdir -p "$TMP/root-$1/docs"
  cat > "$TMP/ddl.sql" <<'SQL'
create table items (
  atm_id text primary key, status text, type text,
  reproduction_state text default 'UNSET', investigation_state text default 'UNSET',
  reproduction_evidence text, reproduction_blocker text,
  reproduction_red_cmd text, reproduction_green_cmd text,
  investigation_evidence text);
SQL
  sqlite3 "$db" < "$TMP/ddl.sql" >/dev/null 2>&1 || { echo BLIND; return; }
  sqlite3 "$db" "$2" >/dev/null 2>&1
  printf '%s' "$d"
}
run(){ bash "$GATE" --root "$1" --db "docs/store.db" --quiet >"$TMP/out" 2>&1; echo $?; }
expect(){ if [ "$2" = "$1" ]; then ok "$3 -> exit $1"; else bad "$3 -> expected $1, got $2 ($(tail -1 "$TMP/out"))"; fi; }

D="$(mk g1 "insert into items(atm_id,status,type,reproduction_state,reproduction_evidence,investigation_state,investigation_evidence,reproduction_red_cmd,reproduction_green_cmd)
  values('CON-1','Queued','Bug','reproduced-live','ev/red.log','root-cause-found-with-evidence','ev/rc.md','cmd red','cmd green');")"
expect 0 "$(run "$D")" "G1 coherent store"

D="$(mk g2 "insert into items(atm_id,status,type) values('CON-2','Queued','Bug');")"
expect 0 "$(run "$D")" "G2 UNSET item is debt, not a FAIL"

D="$(mk m1 "insert into items(atm_id,status,type,reproduction_state) values('CON-3','Queued','Bug','reproduced-live');")"
expect 1 "$(run "$D")" "M1 state without evidence"

D="$(mk m2 "insert into items(atm_id,status,type,reproduction_state) values('CON-4','Queued','Bug','blocked-no-device-with-recorded-blocker');")"
expect 1 "$(run "$D")" "M2 blocked state without its blocker record"

D="$(mk m3 "insert into items(atm_id,status,type,investigation_state) values('CON-5','Queued','Bug','root-cause-found-with-evidence');")"
expect 1 "$(run "$D")" "M3 root cause without its evidence"

D="$(mk m4 "insert into items(atm_id,status,type,reproduction_green_cmd) values('CON-6','Queued','Bug','cmd green');")"
expect 1 "$(run "$D")" "M4 GREEN with no RED"

D="$(mk m5 "insert into items(atm_id,status,type,reproduction_state) values('CON-7','Queued','Bug','bogus-state');")"
expect 1 "$(run "$D")" "M5 out-of-vocabulary state"

E="$TMP/nostore"; mkdir -p "$E/docs"
expect 3 "$(run "$E")" "M6 no store is SKIP, never PASS"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
