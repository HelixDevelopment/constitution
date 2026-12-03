#!/usr/bin/env bash
# test_generate_summaries.sh -- behavioural test for
# scripts/testing/generate_summaries.sh (+ its §11.4.44 header helper).
#
# Purpose
# -------
# §11.4.224 (test-first), §1.1 (paired mutation), §11.4.6 (no bluff). Proves,
# against a REAL SQLite database built from the canonical schema and the REAL
# engine binary, that the generator:
#   T1 produces BOTH summary files;
#   T2 emits the committed column contract (exact header lines);
#   T3 emits the §11.4.44 revision header;
#   T4 writes row counts that MATCH the database;
#   T5 is deterministic -- a second run is byte-identical;
#   T6 `--check` exits 0 on a fresh tree and writes nothing;
#   T7 `--check` exits 1 after the DATABASE changed (stale detection);
#   T8 PAIRED MUTATION: deleting one row from the DB makes `--check` FAIL
#      (the mutation proves T7's staleness detection is genuinely load-bearing,
#      not an accident of a missing file);
#   T9 `--write` after the change restores freshness and bumps the Revision;
#   T10 an absent target is treated as STALE, never as up-to-date.
#
# Usage
#   scripts/testing/tests/test_generate_summaries.sh
#   TMPDIR=/mnt/DATA7TB/helix-work/tmp scripts/testing/tests/test_generate_summaries.sh
#
# Inputs    the workable-items binary + scripts/workable-items/schema.sql.
# Outputs   "PASS <name>" / "FAIL <name> -- <reason>" lines and a summary.
# Side-effects  creates and removes one guarded temp tree; never touches docs/.
# Dependencies  bash, sqlite3, python3, the engine binary.
# Cross-references  Constitution.md §1.1, §11.4.224, §11.4.44, §11.4.53,
#   §11.4.6; docs/scripts/generate_summaries.md.
#
# Exit codes  0 all tests passed   1 at least one failed   2 harness problem
#
# Last verified: 2026-12-03

set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(cd -- "${SCRIPT_DIR}/../../.." && pwd -P)"
GEN="${ROOT_DIR}/scripts/testing/generate_summaries.sh"
SCHEMA="${ROOT_DIR}/scripts/workable-items/schema.sql"

if [ -n "${WORKABLE_ITEMS_BIN:-}" ]; then
    ENGINE="${WORKABLE_ITEMS_BIN}"
elif [ -x "${ROOT_DIR}/scripts/workable-items/bin/workable-items" ]; then
    ENGINE="${ROOT_DIR}/scripts/workable-items/bin/workable-items"
else
    ENGINE="$(command -v workable-items 2>/dev/null || true)"
fi

for dep in "$GEN" "$SCHEMA" "$ENGINE"; do
    if [ -z "$dep" ] || [ ! -e "$dep" ]; then
        echo "harness problem: missing dependency '${dep:-<empty>}'" >&2
        exit 2
    fi
done
for tool in sqlite3 python3 mktemp; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "harness problem: '$tool' not on PATH" >&2
        exit 2
    }
done

TMP_BASE="${TMPDIR:-/tmp}"
case "$TMP_BASE" in
    /?*/?*) ;;
    *)
        echo "harness problem: TMPDIR must be an absolute path >= 3 components" >&2
        exit 2
        ;;
esac

WORK="$(mktemp -d "${TMP_BASE}/test-gen-summaries.XXXXXXXX")"
cleanup() { [ -d "${WORK:-}" ] && rm -rf -- "${WORK:?}" 2>/dev/null; }
trap cleanup EXIT INT TERM

DB="${WORK}/items.db"
SUMMARY_DIR="${WORK}/docs"
mkdir -p "$SUMMARY_DIR"

PASS=0
FAIL=0
pass() {
    PASS=$((PASS + 1))
    printf 'PASS %s\n' "$1"
}
fail() {
    FAIL=$((FAIL + 1))
    printf 'FAIL %s -- %s\n' "$1" "$2"
}

# --- a known 3-open / 2-closed fixture DB -----------------------------------
sqlite3 "$DB" <"$SCHEMA" || {
    echo "harness problem: schema failed to load" >&2
    exit 2
}
sqlite3 "$DB" <<'SQL'
INSERT INTO items (atm_id,type,status,title,description,severity,current_location)
VALUES
 ('TST-001','Bug','Queued','first open bug','first open bug','High','Issues'),
 ('TST-002','Task','In progress','second open task','second open task','Low','Issues'),
 ('TST-003','Feature','Operator-blocked','third open feature','third open feature','Medium','Issues'),
 ('TST-004','Bug','Fixed (→ Fixed.md)','first closed bug','first closed bug','High','Fixed'),
 ('TST-005','Task','Completed (→ Fixed.md)','second closed task','second closed task','Low','Fixed');
SQL

open_count="$(sqlite3 "$DB" "select count(*) from items where current_location='Issues';")"
closed_count="$(sqlite3 "$DB" "select count(*) from items where current_location='Fixed';")"

run_gen() { "$GEN" --db "$DB" --docs-dir "$SUMMARY_DIR" "$@"; }

# --- T1: both files produced by --write (explicit) -------------------------
if run_gen --write >"${WORK}/t1.log" 2>&1; then
    if [ -s "${SUMMARY_DIR}/Issues_Summary.md" ] && [ -s "${SUMMARY_DIR}/Fixed_Summary.md" ]; then
        pass "T1 both summaries produced"
    else
        fail "T1 both summaries produced" "one or both files missing/empty"
    fi
else
    fail "T1 both summaries produced" "generator exited non-zero: $(tail -3 "${WORK}/t1.log" | tr '\n' ' ')"
fi

# --- T2: committed column contract -----------------------------------------
ISSUES_HDR='| ATM ID | Type | Status | Severity | Description | Reproduction | Investigation |'
FIXED_HDR='| # | Level | Status | Type | Fixed-In Tag(s) | One-line description | Reproduction | Investigation |'
if grep -Fxq "$ISSUES_HDR" "${SUMMARY_DIR}/Issues_Summary.md" 2>/dev/null; then
    pass "T2a Issues_Summary column contract"
else
    fail "T2a Issues_Summary column contract" "expected exact header not found"
fi
if grep -Fxq "$FIXED_HDR" "${SUMMARY_DIR}/Fixed_Summary.md" 2>/dev/null; then
    pass "T2b Fixed_Summary column contract"
else
    fail "T2b Fixed_Summary column contract" "expected exact header not found"
fi

# --- T3: §11.4.44 revision header ------------------------------------------
rev_ok=1
for f in Issues_Summary.md Fixed_Summary.md; do
    grep -Eq '^\*\*Revision:\*\* [0-9]+$' "${SUMMARY_DIR}/${f}" 2>/dev/null || rev_ok=0
    grep -Eq '^\*\*Last modified:\*\* [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' \
        "${SUMMARY_DIR}/${f}" 2>/dev/null || rev_ok=0
done
if [ "$rev_ok" -eq 1 ]; then
    pass "T3 §11.4.44 revision header on both"
else
    fail "T3 §11.4.44 revision header on both" "missing/unparsable Revision or Last modified"
fi

# --- T4: counts match the database -----------------------------------------
issues_total="$(grep -F '| **TOTAL** | | **' "${SUMMARY_DIR}/Issues_Summary.md" | head -1 | grep -Eo '[0-9]+' | tail -1)"
fixed_total="$(grep -F '| **TOTAL** | | **' "${SUMMARY_DIR}/Fixed_Summary.md" | head -1 | grep -Eo '[0-9]+' | tail -1)"
if [ "$issues_total" = "$open_count" ] && [ "$fixed_total" = "$closed_count" ]; then
    pass "T4 counts match database (open=${open_count}, closed=${closed_count})"
else
    fail "T4 counts match database" "issues=${issues_total:-none} (want ${open_count}), fixed=${fixed_total:-none} (want ${closed_count})"
fi

# --- T5: determinism (byte-identical second run) ---------------------------
cp "${SUMMARY_DIR}/Issues_Summary.md" "${WORK}/issues.1"
cp "${SUMMARY_DIR}/Fixed_Summary.md" "${WORK}/fixed.1"
if run_gen --write >"${WORK}/t5.log" 2>&1; then
    if cmp -s "${WORK}/issues.1" "${SUMMARY_DIR}/Issues_Summary.md" \
        && cmp -s "${WORK}/fixed.1" "${SUMMARY_DIR}/Fixed_Summary.md"; then
        pass "T5 determinism (second run byte-identical)"
    else
        fail "T5 determinism" "second run changed the output for an unchanged database"
    fi
else
    fail "T5 determinism" "second run failed: $(tail -3 "${WORK}/t5.log" | tr '\n' ' ')"
fi

# --- T6: --check exits 0 and writes nothing on a fresh tree ----------------
rm -f "${WORK}/t6.log"
if run_gen --check >"${WORK}/t6.log" 2>&1; then
    if cmp -s "${WORK}/issues.1" "${SUMMARY_DIR}/Issues_Summary.md"; then
        pass "T6 --check fresh exits 0, no rewrite"
    else
        fail "T6 --check fresh" "--check mutated the output"
    fi
else
    fail "T6 --check fresh exits 0" "rc=$? out=$(tr '\n' ' ' <"${WORK}/t6.log")"
fi

# --- T7/T8: paired mutation -- remove one row, --check must FAIL -----------
sqlite3 "$DB" "delete from items where atm_id='TST-003';" || fail "T7 mutation applied" "delete failed"
if [ "$(sqlite3 "$DB" "select count(*) from items where atm_id='TST-003';")" = "0" ]; then
    pass "T7 mutation applied (row TST-003 deleted)"
else
    fail "T7 mutation applied" "row still present"
fi
set +e
run_gen --check >"${WORK}/t8.log" 2>&1
t8_rc=$?
set -e
if [ "$t8_rc" -eq 1 ]; then
    pass "T8 --check exits 1 after DB mutation (paired mutation)"
else
    fail "T8 --check exits 1 after DB mutation" "rc=${t8_rc} (want 1): $(tr '\n' ' ' <"${WORK}/t8.log")"
fi
# and it must not have written anything while checking
if cmp -s "${WORK}/issues.1" "${SUMMARY_DIR}/Issues_Summary.md"; then
    pass "T8b --check wrote nothing while stale"
else
    fail "T8b --check wrote nothing while stale" "stale --check rewrote the file"
fi

# --- T9: --write restores freshness and bumps the Revision ----------------
rev_before="$(grep -Eo '^\*\*Revision:\*\* [0-9]+' "${SUMMARY_DIR}/Issues_Summary.md" | grep -Eo '[0-9]+' | head -1)"
if run_gen --write >"${WORK}/t9.log" 2>&1; then
    rev_after="$(grep -Eo '^\*\*Revision:\*\* [0-9]+' "${SUMMARY_DIR}/Issues_Summary.md" | grep -Eo '[0-9]+' | head -1)"
    if [ -n "$rev_before" ] && [ -n "$rev_after" ] && [ "$rev_after" -gt "$rev_before" ]; then
        pass "T9 write restores freshness and bumps Revision (${rev_before} -> ${rev_after})"
    else
        fail "T9 write bumps Revision" "before=${rev_before:-none} after=${rev_after:-none}"
    fi
    if run_gen --check >/dev/null 2>&1; then
        pass "T9b --check green after regeneration"
    else
        fail "T9b --check green after regeneration" "still stale after --write"
    fi
else
    fail "T9 write restores freshness" "rc=$? $(tail -3 "${WORK}/t9.log" | tr '\n' ' ')"
fi

# --- T10: absent target is STALE, never up to date ------------------------
rm -f "${SUMMARY_DIR}/Fixed_Summary.md"
set +e
run_gen --check >/dev/null 2>&1
t10_rc=$?
set -e
if [ "$t10_rc" -eq 1 ]; then
    pass "T10 absent target reported STALE"
else
    fail "T10 absent target reported STALE" "rc=${t10_rc} (want 1)"
fi

# --- summary ---------------------------------------------------------------
printf '\n%s\n' "-----"
printf 'generate_summaries test: %d passed, %d failed\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
exit 0
