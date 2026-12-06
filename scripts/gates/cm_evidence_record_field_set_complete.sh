#!/usr/bin/env bash
# cm_evidence_record_field_set_complete.sh — CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.268(A)/(C) and §11.4.115(F) require an accepted evidence record to be
# SELF-DESCRIBING: the fields that make a verdict machine-checkable (its guard,
# its item, its polarity, its exit code, the artifact fingerprint it was taken
# on, its evidence class, its evidence path, and the run count a GREEN needs)
# must all exist and all carry a valid value. A record missing any of them is
# metadata-only evidence and can never back a closure (§11.4.226).
#
# This gate asserts the FIELD SET of the verdict store, and nothing else:
#   C1  the required columns exist;
#   C2  no required field is NULL or blank;
#   C3  every closed-set field is in its set, and polarity agrees with the
#       exit code (§11.4.115(F)(2): RED => exit != 0, GREEN => exit == 0);
#   C4  a GREEN row carries iterations >= 3 (§11.4.50);
#   C5  every evidence_path actually resolves in the tree (§11.4.5): a path
#       that points nowhere is not evidence.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves a record is COMPLETE, never that it is TRUE. Whether the record
# was written by the harness is CM-GUARD-VERDICT-MACHINE-WRITTEN; whether the
# registry and the verdict stream reconcile is
# CM-EVIDENCE-RECORDER-RECONCILED; whether a live-labelled record names a real
# target is CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS. One mechanism per
# obligation (§11.4.251) — no check is duplicated across the four.
#
# ── Control needle (§11.4.201(6)/(7)(b), §11.4.273) ────────────────────────
# Before any verdict the SAME check functions run, through the SAME code path,
# against a synthetic fixture store carrying one planted violation PER CHECK.
# A check that does not report its planted violation makes the instrument BLIND
# (exit 2) and no claim is made about the real store.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_evidence_record_field_set_complete.sh [--root DIR] [--db FILE] [--quiet]
#     --root DIR   project root (default: this script's repository)
#     --db FILE    verdict store (default: <root>/docs/custody.db)
#     --quiet      suppress PASS lines
#     -h|--help    print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then `VERDICT: PASS|FAIL`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only against the real store. The needle fixture lives in `mktemp -d`.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, mktemp, awk. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.268, §11.4.115(F), §11.4.226, §11.4.5, §11.4.50, §11.4.201(6)(7),
#   §11.4.251, §11.4.96 (latent binding), §1.1 (paired mutation:
#   cm_evidence_record_field_set_complete_mutation_test.sh, which was RUN).
#   Guide: docs/scripts/cm_evidence_record_field_set_complete.md.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (needle failed / store unreadable) · 3 SKIP (no
#   verdict store in this project — latent binding, never a PASS) · 64 usage.
#
# Classification: universal (§11.4.17).

set -u -o pipefail

GATE="CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DB=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db)   [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# ── the checks, as SQL over ONE table name (identical for needle and real) ───
REQUIRED_COLS="verdict_id guard_id item_id polarity exit_code artifact_fingerprint evidence_class evidence_path iterations"

cols_of() { sqlite3 "$1" "PRAGMA table_info(verdicts);" 2>/dev/null | awk -F'|' '{print $2}'; }

# check <db> <id> -> prints the violation COUNT for that check id
check() {
    local db="$1" id="$2"
    case "$id" in
        C2) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE
                 coalesce(trim(guard_id),'')='' OR coalesce(trim(item_id),'')=''
              OR coalesce(trim(artifact_fingerprint),'')='' OR coalesce(trim(evidence_path),'')='' ;;" ;;
        C3) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE
                 polarity NOT IN ('RED','GREEN')
              OR evidence_class NOT IN ('runtime','artifact','source')
              OR (precondition_provenance IS NOT NULL AND trim(precondition_provenance)<>''
                  AND precondition_provenance NOT IN ('observed','constructed')) ;;" ;;
        C3b) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE
                 (polarity='GREEN' AND exit_code<>0) OR (polarity='RED' AND exit_code=0) ;;" ;;
        C4) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE polarity='GREEN' AND iterations<3 ;;" ;;
        *) echo "?" ;;
    esac
}

# C5 is a filesystem resolution check, not SQL: it needs the root.
count_unresolved_paths() {
    local db="$1" root="$2" n=0 p f
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        case "$p" in
            /*) f="$p" ;;
            *)  f="$root/$p" ;;
        esac
        [ -e "$f" ] || n=$((n + 1))
    done < <(sqlite3 "$db" "SELECT evidence_path FROM verdicts;" 2>/dev/null)
    echo "$n"
}

# ── needle fixture: one planted violation per check ─────────────────────────
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_evfield.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT
NEEDLE="$TMP/needle.db"
sqlite3 "$NEEDLE" "
  CREATE TABLE verdicts (
    verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT, polarity TEXT,
    exit_code INTEGER, artifact_fingerprint TEXT, evidence_class TEXT,
    evidence_path TEXT, iterations INTEGER, precondition_provenance TEXT);
  INSERT INTO verdicts VALUES (1,'g1','i1','GREEN',0,'','noclass','   ',1,'observed');
  INSERT INTO verdicts VALUES (2,'g2','i2','GREEN',1,'fp2','source','docs/nope-does-not-exist.txt',1,'weird');" 2>/dev/null \
  || blind "cannot build the needle fixture"

for id in C2 C3 C3b C4; do
    got="$(check "$NEEDLE" "$id")"
    [ "${got:-0}" != "0" ] || blind "control needle missed its planted violation for $id"
done
[ "$(count_unresolved_paths "$NEEDLE" "$ROOT")" != "0" ] || blind "control needle missed the unresolvable evidence_path"

# ── real store ──────────────────────────────────────────────────────────────
declare -A HAVE=()
while IFS= read -r c; do HAVE["$c"]=1; done < <(cols_of "$DB")
missing=""
for c in $REQUIRED_COLS; do [ -n "${HAVE[$c]:-}" ] || missing="$missing $c"; done
if [ -z "$missing" ]; then
    pass "C1 every required column is present in the verdict store"
else
    fail "C1 required column(s) absent:$missing"
    echo "VERDICT: FAIL"
    exit 1
fi

for id in C2 C3 C3b C4; do
    n="$(check "$DB" "$id")"
    [ -n "$n" ] || blind "check $id returned nothing on the real store"
    case "$id" in
        C2)  label="C2 no required field is NULL or blank" ;;
        C3)  label="C3 closed-set fields carry in-set values" ;;
        C3b) label="C3b polarity agrees with the exit code" ;;
        C4)  label="C4 a GREEN row ran iterations >= 3" ;;
    esac
    if [ "$n" = "0" ]; then pass "$label"; else fail "$label ($n violating row(s))"; fi
done

unres="$(count_unresolved_paths "$DB" "$ROOT")"
if [ "$unres" = "0" ]; then
    pass "C5 every evidence_path resolves in the tree"
else
    fail "C5 $unres evidence_path value(s) do not resolve in the tree"
fi

if [ "$FAILN" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
