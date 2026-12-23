#!/usr/bin/env bash
# scripts/fastcycle/tests/test_evidence_ref_red_leaves_no_sidecars.sh -- test_evidence_ref_red.sh must not leave
# docs/workable_items.db-shm / -wal in the checkout (review N6 of PR 115, CON-PENDING-OPERATOR-DECISIONS-1223).
# Oracle: DERIVED -- the file system after the run. Paired mutation: a copy of the script with the fix reverted (queries the
# live DB) must leave the sidecars, which proves this test can fail. SKIP (exit 0, said aloud) when sqlite3 is absent.
# Exit 0 pass or honest skip, 1 failure.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../../.." && pwd)
SUT="$HERE/test_evidence_ref_red.sh"; DB="$ROOT/docs/workable_items.db"
command -v sqlite3 >/dev/null 2>&1 && [ -f "$DB" ] || { echo "SKIP: sqlite3 or the tracker DB is unavailable"; exit 0; }
if [ -e "$DB-shm" ] || [ -e "$DB-wal" ]; then echo "SKIP: sidecars already present before the run (another process holds the DB)"; exit 0; fi
fail=0
bash "$SUT" >/dev/null 2>&1
if [ -e "$DB-shm" ] || [ -e "$DB-wal" ]; then echo "FAIL the unmodified test left a sidecar"; rm -f "$DB-shm" "$DB-wal"; fail=1; else echo "ok   the unmodified test leaves no sidecar"; fi
# The mutant runs against a scratch COPY of the database, so its sidecars cannot disturb a concurrent run in the real checkout.
SCR=$(mktemp -d "${TMPDIR:-/tmp}/er_red_sc.XXXXXX") || exit 1
: "${SCR:?}"; . "$ROOT/scripts/lib/safe_rm.sh" || exit 1
cp "$DB" "$SCR/w.db"
MUT="$HERE/.mut_evidence_ref_$$.sh"
sed -e 's|"${DBCOPY:-$DB}"|"$DB"|' -e "s|^DB=\"\$ROOT/docs/workable_items.db\"|DB=\"$SCR/w.db\"|" "$SUT" > "$MUT"
cmp -s "$SUT" "$MUT" && { echo "FAIL stale mutant: the replacement matched nothing"; rm -f "$MUT"; TMPDIR="$(dirname "$SCR")" safe_rm_rf "$SCR"; exit 1; }
grep -q "$SCR/w.db" "$MUT" || { echo "FAIL stale mutant: the scratch DB redirect matched nothing"; rm -f "$MUT"; TMPDIR="$(dirname "$SCR")" safe_rm_rf "$SCR"; exit 1; }
bash "$MUT" >/dev/null 2>&1
if [ -e "$SCR/w.db-shm" ] || [ -e "$SCR/w.db-wal" ]; then echo "ok   mutant (queries the live DB) leaves a sidecar: the test can fail"; else echo "FAIL mutant did not leave a sidecar: this test cannot discriminate"; fail=1; fi
rm -f "$MUT"; TMPDIR="$(dirname "$SCR")" safe_rm_rf "$SCR"
exit "$fail"
