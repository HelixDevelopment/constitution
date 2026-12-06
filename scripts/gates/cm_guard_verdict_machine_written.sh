#!/usr/bin/env bash
# cm_guard_verdict_machine_written.sh — CM-GUARD-VERDICT-MACHINE-WRITTEN
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.115(F)(5)(1) is absolute: a verdict must be WRITTEN BY THE HARNESS,
# never by an agent's prose and never by the producer of the fix. A store that
# merely CONTAINS the string "harness" is not that guarantee — the guarantee is
# that a hand-written verdict is STRUCTURALLY IMPOSSIBLE (§11.4.240 capability,
# not instruction).
#
# This gate asserts the structural half, in both directions:
#   C1  the `written_by` column exists and its table DDL carries a CHECK that
#       constrains it to the literal 'harness';
#   C2  every stored row passes that constraint (no drift, no legacy rows);
#   C3  on a COPY of the store, an INSERT with written_by='hand' is REFUSED by
#       the database itself;
#   C4  on the same copy, a well-formed harness INSERT is ACCEPTED — the
#       control needle proving C3's refusal comes from the constraint and not
#       from an unrelated error (§11.4.201(6)(7)(b)).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the STORE refuses a labelled hand-written verdict. It cannot
# prove that the process which invoked the harness was the harness; that is
# bounded by producer/verifier separation (§11.4.240) and by
# CM-EVIDENCE-RECORDER-RECONCILED, and it is stated here, not claimed.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_guard_verdict_machine_written.sh [--root DIR] [--db FILE] [--quiet]
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no store) · 64 usage.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, mktemp, awk.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.115(F), §11.4.240, §11.4.249, §11.4.268, §11.4.201(6)(7), §11.4.96,
#   §1.1 (paired mutation: cm_guard_verdict_machine_written_mutation_test.sh,
#   which was RUN). Guide: docs/scripts/cm_guard_verdict_machine_written.md.
#
# Classification: universal (§11.4.17).

set -u -o pipefail

GATE="CM-GUARD-VERDICT-MACHINE-WRITTEN"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DB=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db)   [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
[ -n "$DB" ] || DB="$ROOT/docs/custody.db"

say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind(){ echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip() { echo "${GATE}: SKIP -- $1"; echo "VERDICT: SKIP"; exit 3; }

command -v sqlite3 >/dev/null 2>&1 || blind "sqlite3 is required"
[ -e "$DB" ] || skip "no_custody_store at $DB (§11.4.96 latent binding)"
[ -r "$DB" ] || blind "verdict store is not readable: $DB"

FAILN=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_mwverdict.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

ddl="$(sqlite3 "$DB" "SELECT sql FROM sqlite_master WHERE type='table' AND name='verdicts';")" \
  || blind "cannot read the verdicts DDL"
[ -n "$ddl" ] || blind "no verdicts table in $DB"
flat="$(printf '%s' "$ddl" | tr '\n\t' '  ')"

# ── C1: the constraint exists in the DDL ────────────────────────────────────
has_col="$(sqlite3 "$DB" "PRAGMA table_info(verdicts);" | awk -F'|' '$2=="written_by"{print "yes"}')"
if [ "$has_col" = "yes" ] \
   && printf '%s' "$flat" | grep -Eqi "check *\([^)]*written_by *= *'harness'" ; then
    pass "C1 the DDL constrains written_by to the literal 'harness'"
else
    fail "C1 no CHECK constraint pinning written_by to 'harness' (a hand-written verdict is storable)"
fi

# ── C2: no stored row violates it ───────────────────────────────────────────
if [ "$has_col" = "yes" ]; then
    n="$(sqlite3 "$DB" "SELECT count(*) FROM verdicts WHERE written_by IS NOT 'harness';")"
    if [ "${n:-1}" = "0" ]; then
        pass "C2 every stored verdict row is written_by='harness'"
    else
        fail "C2 $n stored verdict row(s) are not written_by='harness'"
    fi
else
    fail "C2 the written_by column is absent, so no row can be certified machine-written"
fi

# ── C3/C4: prove the refusal on a private COPY (§11.4.84 — never the live store)
COPY="$TMP/copy.db"
sqlite3 "$DB" ".backup '$COPY'" >/dev/null 2>&1 || blind "cannot copy the verdict store"
gid="$(sqlite3 "$COPY" "SELECT guard_id FROM guard_registry LIMIT 1;")"
[ -n "$gid" ] || gid="NEEDLE-GUARD"
ins() {  # ins <written_by> <artifact_fingerprint>
    sqlite3 "$COPY" "INSERT INTO verdicts
        (guard_id,item_id,polarity,exit_code,artifact_fingerprint,evidence_class,evidence_path,written_by)
        VALUES ('$gid','NEEDLE-ITEM','RED',1,'$2','source','docs/needle-evidence.txt','$1');" 2>/dev/null
}
if ins hand needle-fp; then
    fail "C3 the store ACCEPTED a written_by='hand' verdict — the constraint is not enforced"
else
    pass "C3 the store REFUSES a written_by='hand' verdict (enforced by the database)"
fi

# control needle: the SAME insert path must succeed when the writer is the harness
if ins harness needle-fp; then
    pass "C4 control needle: the identical INSERT succeeds as written_by='harness'"
    sqlite3 "$COPY" "DELETE FROM verdicts WHERE item_id='NEEDLE-ITEM';" >/dev/null 2>&1
else
    blind "control needle failed: a well-formed harness INSERT was refused, so C3's refusal proves nothing"
fi

if [ "$FAILN" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
