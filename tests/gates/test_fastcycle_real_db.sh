#!/usr/bin/env bash
# test_fastcycle_real_db.sh -- run the fastcycle tracker-DB-dependent tests
# against a REAL workable-items tracker DB (§11.4.289: real engine binary, real
# SQLite file, no mocks), and prove S5/S6/S3 and reopen_rate "control needle #2"
# are genuinely exercised (known_failures_v73.md row 11).
#
# Documentation (§11.4.18)
#   What it does : 1. tests/lib/make_fixture_tracker.sh builds the engine with
#                     go and seeds a fixture consumer project under mktemp.
#                  2. Prints DB evidence (row counts, ids ATM-953/ATM-603).
#                  3. Runs scripts/fastcycle/tests/test_select_sample_r5_regression.sh
#                     and test_reopen_rate_red.sh THROUGH the fixture's
#                     constitution symlink (their ROOT is then the fixture, so
#                     docs/workable_items.db resolves); no test file is edited.
#                  4. Asserts rc=0 AND the specific "ok" lines for S3, S5, S6
#                     and control needle #2 (a SKIP/absence is not a pass).
#                  5. Paired mutations: (M1) the DB emptied of rows, (M2) the DB
#                     replaced by garbage bytes -> the suites MUST then FAIL
#                     and S5/S6 must report NOT ok.
#   Usage        : bash tests/gates/test_fastcycle_real_db.sh
#                  FASTCYCLE_REDB_TEST_TOPO_FORCE=absent  force the absent-topology path (M1 self-check)
#                  FIXTURE_OVERRIDE=<file>                use another fixture builder (M2 self-check)
#   Exit         : 0 all assertions held; 1 any failed; 77 SKIP carrying a closed section 11.4.69
#                  reason code (last line `SKIP reason=<code>`).
#   Duration     : a few minutes (the select_sample suite runs its own mutations).
#
# TOPOLOGY (§11.4.69): the suite builds the fixture tracker with `go` and reads the fixture DB with
# the `sqlite3` CLI, so those two binaries are its required topology. When either is absent nothing
# about the fastcycle suites has been disproved, and a FAIL there makes a green full suite impossible
# on a clean host -- which either blocks every release or trains people to ignore red. An absent
# external tool is `hardware_not_present`, the same code the lumen and codegraph suites use for an
# absent binary (CON-636 precedent). A SKIP never hides a real failure: the M1/M2 self-check below
# proves both directions (removing the skip logic makes M1 fail; a broken fixture builder with the
# topology PRESENT still exits 1), and every real assertion runs whenever the topology IS present.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
# ---- required topology, measured ONCE, independently of the code under test -----------------------
TOPO=ok; TOPO_WHY=""
if [ "${FASTCYCLE_REDB_TEST_TOPO_FORCE:-}" = absent ]; then
    TOPO=hardware_not_present; TOPO_WHY="FASTCYCLE_REDB_TEST_TOPO_FORCE=absent (test hook: exercise the absent-topology path)"
else
    MISSING=""
    command -v go >/dev/null 2>&1 || MISSING="$MISSING go"
    command -v sqlite3 >/dev/null 2>&1 || MISSING="$MISSING sqlite3"
    if [ -n "$MISSING" ]; then TOPO=hardware_not_present; TOPO_WHY="required tool(s) not on PATH:${MISSING}"; fi
fi
if [ "$TOPO" != ok ]; then
    # Fail-closed on the reason code itself (the scripts/codegraph/tests/lib_test.sh t_skip precedent):
    # a code outside the closed section 11.4.69 set is a HARNESS defect, reported as a FAIL, so no
    # invented reason -- and no blanket skip that keeps the code "ok" -- can ever look legitimate.
    case "$TOPO" in
        geo_restricted|operator_attended|hardware_not_present|topology_unsupported|\
        network_unreachable_external|feature_disabled_by_config|artifact_not_yet_built) ;;
        *) echo "FAIL: SKIP refused: reason '${TOPO}' is outside the closed section 11.4.69 set" >&2; exit 1 ;;
    esac
    # rc 77 is the full-suite runner's SKIP verdict; its last non-empty output line carries the reason.
    echo "SKIP: the fastcycle real-DB suites cannot be exercised: ${TOPO_WHY}"
    echo "SKIP reason=${TOPO}"
    exit 77
fi
fail=0
ok()  { echo "ok   $*"; }
bad() { echo "NOT ok $*"; fail=1; }
FIX="$(mktemp -d)"
cleanup() { [ -n "${FIX:-}" ] && [ -d "$FIX" ] && rm -rf "${FIX:?}"; }
trap cleanup EXIT
FX="$FIX/p"
MK="${FIXTURE_OVERRIDE:-$REPO/tests/lib/make_fixture_tracker.sh}"
DB="$(nice -n 15 bash "$MK" "$FX" 2>"$FIX/mk.err")" || { cat "$FIX/mk.err"; bad "fixture build failed"; exit 1; }
[ "$DB" = "$FX/docs/workable_items.db" ] && [ -s "$DB" ] || { bad "helper printed unexpected DB path: $DB"; exit 1; }
nitems=$(sqlite3 "$DB" 'select count(*) from items'); nhist=$(sqlite3 "$DB" 'select count(*) from item_history')
echo "EVIDENCE db=$DB items=$nitems item_history=$nhist"
echo "EVIDENCE ATM-953: $(sqlite3 "$DB" "select i.type,i.status,h.event_type,h.on_date from items i join item_history h using(atm_id) where atm_id='ATM-953' and h.event_type='Fixed'")"
echo "EVIDENCE ATM-603: $(sqlite3 "$DB" "select i.type,i.status,h.event_type,h.on_date from items i join item_history h using(atm_id) where atm_id='ATM-603' and h.event_type='Completed'")"
echo "EVIDENCE rows after 2026-08-23: $(sqlite3 "$DB" "select count(*) from item_history where on_date>'2026-08-23'")  engine: $("$FX/bin/workable-items" validate --db "$DB" 2>&1 | tail -1)"
[ "$nitems" -ge 15 ] && [ "$nhist" -ge 30 ] && ok "fixture DB is populated by the real engine (items=$nitems history=$nhist)" || bad "fixture DB too small"

T="$FX/constitution/scripts/fastcycle/tests"
run_suites() { # $1 = fixture root, $2 = out prefix
  nice -n 15 bash "$1/constitution/scripts/fastcycle/tests/test_select_sample_r5_regression.sh" >"$2.ss" 2>&1; echo $? >"$2.ss.rc"
  nice -n 15 bash "$1/constitution/scripts/fastcycle/tests/test_reopen_rate_red.sh" >"$2.rr" 2>&1; echo $? >"$2.rr.rc"
}
echo "=== real DB: run both suites ==="
run_suites "$FX" "$FIX/real"
[ "$(cat "$FIX/real.ss.rc")" = 0 ] && ok "select_sample suite rc=0 ($(grep -c '^ok' "$FIX/real.ss") ok lines, $(grep -c '^NOT ok' "$FIX/real.ss") NOT ok)" || bad "select_sample suite rc=$(cat "$FIX/real.ss.rc")"
[ "$(cat "$FIX/real.rr.rc")" = 0 ] && ok "reopen_rate suite rc=0" || bad "reopen_rate suite rc=$(cat "$FIX/real.rr.rc")"
for pat in '^ok S3 live experiment: deleted [1-9][0-9]* future rows' '^ok S5 live as-of 2026-08-23: usable taken/available' '^ok S6 as-of 07-20 derives the needle' ; do
  l="$(grep -E "$pat" "$FIX/real.ss" | head -1)"; [ -n "$l" ] && ok "genuinely exercised: ${l#ok }" || bad "missing line /$pat/"
done
l="$(grep -E '^ok control needle #2' "$FIX/real.rr" | head -1)"; [ -n "$l" ] && ok "genuinely exercised: ${l#ok }" || bad "reopen_rate needle#2 line missing"
grep -q 'SKIPPED' "$FIX/real.rr" && bad "reopen_rate reports a SKIPPED needle" || ok "no SKIPPED needle in reopen_rate output"

mutate() { # $1 name, $2 sql-or-garbage mode
  local M="$FIX/m_$1"; mkdir -p "$M/docs" && ln -s "$REPO" "$M/constitution" && cp "$DB" "$M/docs/workable_items.db" || { bad "mutation $1 setup"; return; }
  case "$2" in
    empty)   sqlite3 "$M/docs/workable_items.db" "DELETE FROM item_history; DELETE FROM items;" ;;
    garbage) head -c 4096 /dev/urandom >"$M/docs/workable_items.db" ;;
  esac
  run_suites "$M" "$FIX/mut_$1"
  local rc="$(cat "$FIX/mut_$1.ss.rc")"
  if [ "$rc" != 0 ] && grep -qE '^NOT ok S5' "$FIX/mut_$1.ss" && grep -qE '^NOT ok S6|^NOT ok S3' "$FIX/mut_$1.ss"; then
    ok "mutation $1 killed: select_sample rc=$rc, S5 and S6/S3 report NOT ok"
  else bad "mutation $1 SURVIVED (rc=$rc) -- the test does not depend on the real DB"; fi
  if [ "$1" = garbage ]; then
    [ "$(cat "$FIX/mut_$1.rr.rc")" != 0 ] && grep -q '^NOT ok control needle #2' "$FIX/mut_$1.rr" && ok "mutation $1 killed: reopen_rate needle #2 NOT ok" || bad "mutation $1 SURVIVED in reopen_rate needle #2"
  fi
}
echo "=== paired mutations ==="
mutate empty empty
mutate garbage garbage

# ---- §1.1 paired mutation: the SKIP/FAIL split is load-bearing ------------------------------------
# This suite now SKIPs when its topology is absent, so the SKIP must never become a way to hide a real
# failure. Prove BOTH directions by re-running this suite on itself (recursion guarded by
# FASTCYCLE_REDB_TEST_SELFTEST=1):
#   M1  topology forced ABSENT      -> "SKIP reason=hardware_not_present", exit 77, and NEVER a PASS.
#       Reverting the skip logic (the old exit 2) makes M1 fail: that is the mutation.
#   M2  topology PRESENT, fixture builder BROKEN -> exit 1, never a SKIP (a skip never swallows it).
if [ "${FASTCYCLE_REDB_TEST_SELFTEST:-0}" = 1 ]; then
    echo "SKIP: M1/M2 self-checks (this run IS the child of a self-check; FASTCYCLE_REDB_TEST_SELFTEST=1)"
else
    SELF="$HERE/$(basename "$0")"
    out1="$(FASTCYCLE_REDB_TEST_SELFTEST=1 FASTCYCLE_REDB_TEST_TOPO_FORCE=absent bash "$SELF" 2>&1)"; r1=$?
    printf '%s\n' "$out1" | grep -q 'SKIP reason=hardware_not_present' && a1=0 || a1=1
    [ "$r1" -eq 77 ] && a2=0 || a2=1
    printf '%s\n' "$out1" | grep -q 'RESULT: PASS' && a3=1 || a3=0     # a SKIP must never read as a PASS
    BROKEN="$FIX/broken_fixture.sh"
    printf '#!/bin/sh\n# broken fixture builder for the M2 self-check: it prints nothing and fails, so the\n# suite must report a FAILURE (exit 1), never a SKIP, with the topology PRESENT.\necho "broken builder: no DB produced" >&2\nexit 1\n' > "$BROKEN"
    chmod +x "$BROKEN"
    out2="$(FASTCYCLE_REDB_TEST_SELFTEST=1 FIXTURE_OVERRIDE="$BROKEN" bash "$SELF" 2>&1)"; r2=$?
    printf '%s\n' "$out2" | grep -q 'SKIP reason=' && b1=1 || b1=0
    [ "$r2" -eq 1 ] && b2=0 || b2=1
    t=$((a1 + a2 + a3 + b1 + b2))
    if [ "$t" -eq 0 ]; then
        ok "absent topology SKIPs with a closed reason (exit 77, never PASS) while a broken fixture builder still FAILs (exit 1, never a SKIP)"
    else
        bad "SKIP/FAIL split not load-bearing (skip_line=$a1 exit77=$a2 not_pass=$a3 no_skip_on_broken=$b1 exit1=$b2)"
    fi
fi

[ "$fail" = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"
exit "$fail"
