#!/usr/bin/env bash
# §1.1 paired mutation test for cm_item_integrity_status_type_id.sh
# (§11.4.15/.16/.33/.54). Every case mutates the CONDITION the gate asserts — a row
# value in the workable-items store. The real store is the PASS baseline; the
# violation classes are built in synthetic stores because atm_id is the PRIMARY KEY
# (a duplicate is structurally unrepresentable in the live store) and because a real
# row must never be edited by a test (§11.4.287).
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$G/cm_item_integrity_status_type_id.sh"; ROOT="$(cd "$G/../.." && pwd)"
SRC="$ROOT/docs/workable_items.db"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
command -v sqlite3 >/dev/null || { echo "SKIP no sqlite3"; exit 0; }
pass=0; fail=0
check() { local name="$1" want="$2" db="$3" out rc
    out="$(bash "$GATE" --db "$db" 2>&1)"; rc=$?
    if [ "$rc" = "$want" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$name" "$rc" "$(printf '%s' "$out" | tail -1)"
    else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s\n%s\n' "$name" "$rc" "$want" "$out"; fi; }
synth() { # file, then row-sql statements on stdin
    local f="$TMP/$1.db"; rm -f "$f"
    sqlite3 "$f" "create table items (atm_id TEXT PRIMARY KEY, type TEXT NOT NULL, status TEXT NOT NULL);"
    cat > "$TMP/$1.sql"; sqlite3 "$f" < "$TMP/$1.sql"; printf '%s' "$f"; }

[ -f "$SRC" ] && { cp "$SRC" "$TMP/live.db"; check "live store unmodified (PASS baseline)" 0 "$TMP/live.db"; }

d="$(synth ok <<'SQL'
insert into items values ('ATM-001','Bug','Fixed (→ Fixed.md)'), ('ATM-002','Feature','Implemented (→ Fixed.md)'), ('ATM-003','Task','Completed (→ Fixed.md)'), ('ATM-004','Task','Queued');
SQL
)"; check "well-formed store (PASS baseline)" 0 "$d"

d="$(synth vocab <<'SQL'
insert into items values ('ATM-001','Feature','Fixed (→ Fixed.md)');
SQL
)"; check "Bug closure word under Feature -> FAIL" 1 "$d"

d="$(synth taskimpl <<'SQL'
insert into items values ('ATM-002','Task','Implemented (→ Fixed.md)');
SQL
)"; check "Feature closure word under Task -> FAIL" 1 "$d"

d="$(synth status <<'SQL'
insert into items values ('ATM-003','Task','Bogus');
SQL
)"; check "Status outside closed set -> FAIL" 1 "$d"

d="$(synth badtype <<'SQL'
insert into items values ('ATM-004','Chore','Queued');
SQL
)"; check "Type outside closed set -> FAIL" 1 "$d"

d="$(synth malformed <<'SQL'
insert into items values ('not-an-id','Bug','Queued');
SQL
)"; check "malformed id -> FAIL" 1 "$d"

d="$TMP/dupe.db"; rm -f "$d"
sqlite3 "$d" "create table items (atm_id TEXT, type TEXT NOT NULL, status TEXT NOT NULL); insert into items values ('ATM-009','Bug','Queued'),('ATM-009','Task','Queued');"
check "duplicated id (store without PK) -> FAIL" 1 "$d"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
