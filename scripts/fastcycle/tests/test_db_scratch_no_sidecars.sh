#!/usr/bin/env bash
# scripts/fastcycle/tests/test_db_scratch_no_sidecars.sh -- the fastcycle tests that read the tracker database (docs/workable_items.db)
# must not leave docs/workable_items.db-shm / -wal behind (PR 115 review N6 / R3; CON-PENDING-OPERATOR-DECISIONS-B).
# Why a scratch tree: the tracker is a WAL-mode database and a sidecar next to the REAL one may belong to another process that has the
# database open. This test therefore NEVER looks at, removes or writes the real database or its sidecars (review R1, a data-safety
# regression of an earlier version, which deleted them). It copies scripts/fastcycle, scripts/lib and the database into a scratch
# consumer layout (<scratch>/docs/workable_items.db, <scratch>/canon/scripts/...) and runs each reader there, unmodified.
# Oracle: DERIVED -- the file system of the scratch tree after the run. Positive control per reader: its output must contain the
# `ok control needle #2` line (the run reached the database read; a reader that never gets there proves nothing and FAILs).
# Paired mutation: a reader with the fix reverted (queries the database itself) must leave a sidecar in the scratch tree, which
# proves this test can fail. EVIDENCE CLASS gate-logic.
# Exit: 0 pass, 1 failure, 77 honest SKIP (no sqlite3, no tracker database, or the scratch tree cannot be built).
# Env: FC_SIDECAR_TEST_TIMEOUT per-reader seconds (default 240; a host-limit of this test only), FC_SIDECAR_ONLY space separated test names.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); CANON=$(cd "$HERE/../../.." && pwd)
DBSRC="$CANON/docs/workable_items.db"
skip() { echo "SKIP: $1 reason=$2"; exit 77; }
command -v sqlite3 >/dev/null 2>&1 || skip "sqlite3 is not on PATH" topology_unsupported
[ -f "$DBSRC" ] || skip "no tracker database at docs/workable_items.db" topology_unsupported
. "$CANON/scripts/lib/safe_rm.sh" || { echo "FAIL cannot source safe_rm.sh"; exit 1; }
S=$(mktemp -d "${TMPDIR:-/tmp}/fc_sidecar.XXXXXX") || skip "cannot create a scratch directory" topology_unsupported
: "${S:?}"
cleanup() { TMPDIR="$(dirname "$S")" safe_rm_rf "${S:?}" >/dev/null 2>&1; }
trap cleanup EXIT
TMO=${FC_SIDECAR_TEST_TIMEOUT:-240}
mkdir -p "$S/canon/scripts" "$S/docs" || skip "cannot build the scratch tree" topology_unsupported
cp -R "$CANON/scripts/fastcycle" "$S/canon/scripts/fastcycle" && cp -R "$CANON/scripts/lib" "$S/canon/scripts/lib" && cp "$DBSRC" "$S/docs/workable_items.db" \
  || skip "cannot copy the readers into the scratch tree" topology_unsupported
cp -R "$CANON/config" "$S/canon/config" 2>/dev/null; mkdir -p "$S/canon/docs" && cp "$DBSRC" "$S/canon/docs/workable_items.db"
SDB="$S/docs/workable_items.db"; CDB="$S/canon/docs/workable_items.db"
T="$S/canon/scripts/fastcycle/tests"
READERS="test_evidence_ref_red.sh test_governance_subset_red.sh test_resume_revalidate_red.sh test_tier_routing_red.sh test_limit_class_red.sh test_alias_spread_red.sh"
[ -z "${FC_SIDECAR_ONLY:-}" ] || READERS=$FC_SIDECAR_ONLY
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
sidecars() { ls "$SDB-shm" "$SDB-wal" "$CDB-shm" "$CDB-wal" 2>/dev/null | tr '\n' ' '; }
rm_scratch_sidecars() { rm -f "$SDB-shm" "$SDB-wal" "$CDB-shm" "$CDB-wal"; }   # scratch copies only: $SDB and $CDB are under $S
run_reader() { # run_reader <script-path> <log> : stdin /dev/null, bounded, nice
  nice -n 15 timeout -k 5 "$TMO" bash "$1" </dev/null >"$2" 2>&1; }
driven=0; skipped=0
for r in $READERS; do
  rm_scratch_sidecars
  run_reader "$T/$r" "$S/$r.log"; rc=$?
  left=$(sidecars)
  if [ -n "$left" ]; then ko "$r left sidecars in the scratch tree: $left"; else ok "$r leaves no -shm/-wal (rc=$rc)"; fi
  if grep -q '^ok control needle #2' "$S/$r.log"; then driven=$((driven+1)); ok "$r reached the database read (control needle #2 ok)"
  elif [ "$rc" = 77 ] && grep -q 'reason=topology_unsupported' "$S/$r.log"; then
    # the reader's own honest SKIP: it needs consumer-project files that the canon does not carry. Reported, never counted as driven.
    skipped=$((skipped+1)); echo "SKIP $r not driven here (needs consumer-project files, its own exit 77): $(grep -m1 SKIP "$S/$r.log" | cut -c1-110)"
  else ko "$r never reached the database read (rc=$rc); a leak test on it proves nothing: $(grep -m1 -E 'NOT ok|FAIL' "$S/$r.log" | cut -c1-120)"; fi
done
[ -n "${FC_SIDECAR_ONLY:-}" ] || { [ "$driven" -ge 4 ] && ok "at least 4 readers were driven (driven=$driven skipped=$skipped)" || ko "only $driven readers were driven (skipped=$skipped): the measurement is too thin"; }
# paired mutation: the reverted reader (it queries the database file itself) must leave a sidecar
rm_scratch_sidecars
MUT="$T/.mut_reader_$$.sh"
sed -e 's|sqlite3 -readonly "${DBCOPY:?no scratch copy of the tracker DB (never the live file)}"|sqlite3 -readonly "$DB"|' "$T/test_governance_subset_red.sh" > "$MUT"
if cmp -s "$T/test_governance_subset_red.sh" "$MUT"; then ko "stale mutant: the replacement matched nothing"; else
  run_reader "$MUT" "$S/mut.log"
  if [ -n "$(sidecars)" ]; then ok "mutant (reads the database itself) leaves a sidecar: this test can fail"; else ko "mutant left no sidecar: this test cannot discriminate"; fi
fi
rm -f "$MUT"; rm_scratch_sidecars
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
