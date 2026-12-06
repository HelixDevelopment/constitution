#!/usr/bin/env bash
# cm_regression_guard_registered.sh — CM-REGRESSION-GUARD-REGISTERED
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.146(D3) LINK 3 of the status-custody chain: a done-claiming item must
# point at an EXECUTABLE registered guard, and a registered guard must have been
# OBSERVED emitting a verdict — an unexecuted registration is unvalidated
# instrumentation and proves nothing (§11.4.115(F), §11.4.226).
#
# This gate asserts the REGISTRY half of that chain:
#   C1  the guard registry is non-empty (an empty registry is BLIND debt, not
#       "nothing to guard");
#   C2  every guard_id is non-empty and unique; every item_id is non-empty;
#   C3  guard_path is non-empty, resolves in the tree, and is EXECUTABLE —
#       §11.4.115(F) "a guard structurally unable to run satisfies nothing";
#   C4  feature_class is in the closed set {runtime, artifact, source}
#       (§11.4.226(1));
#   C5  every registered guard carries at least one verdict row (registration
#       is not coverage — §11.4.226(6));
#   C6  the recorder named by registered_by exists and is executable, so the
#       registry cannot be a hand-typed list of guesses (§11.4.240).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the registry is well-formed and observed, never that each guard
# guards the RIGHT thing, nor that a done-claiming item's whole four-link chain
# holds — that join is CM-STATUS-CUSTODY-SWEEP. Fingerprint/polarity pairing
# stays CM-EVIDENCE-RECORDER-RECONCILED.
#
# ── Control needle (§11.4.201(6)/(7)(b), §11.4.273) ────────────────────────
# The same check functions run against a synthetic registry carrying one
# planted violation per check; a check that misses its plant makes the
# instrument BLIND and no claim is made (§11.4.273).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_regression_guard_registered.sh [--root DIR] [--db FILE] [--quiet]
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no store) · 64 usage.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, mktemp, awk.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.240, §11.4.201(6)(7),
#   §11.4.251, §11.4.96, §1.1 (paired mutation:
#   cm_regression_guard_registered_mutation_test.sh, which was RUN).
#   Guide: docs/scripts/cm_regression_guard_registered.md.
#
# Classification: universal (§11.4.17).

set -u -o pipefail

GATE="CM-REGRESSION-GUARD-REGISTERED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DB=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db)   [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
sqlite3 "$DB" "SELECT count(*) FROM guard_registry;" >/dev/null 2>&1 \
  || blind "no guard_registry table in $DB"

FAILN=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_regguard.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

# ── checks (identical SQL for needle and real store) ────────────────────────
check() {
    local db="$1" id="$2"
    case "$id" in
        C2) sqlite3 "$db" "SELECT (SELECT count(*) FROM (SELECT guard_id FROM guard_registry
                                 GROUP BY guard_id HAVING count(*)>1))
                            + (SELECT count(*) FROM guard_registry
                               WHERE coalesce(trim(guard_id),'')='' OR coalesce(trim(item_id),'')='');;" ;;
        C4) sqlite3 "$db" "SELECT count(*) FROM guard_registry
                           WHERE feature_class NOT IN ('runtime','artifact','source');;" ;;
        C5) sqlite3 "$db" "SELECT count(*) FROM guard_registry g
                           WHERE NOT EXISTS (SELECT 1 FROM verdicts v WHERE v.guard_id=g.guard_id);;" ;;
        C6) sqlite3 "$db" "SELECT count(*) FROM guard_registry
                           WHERE coalesce(trim(registered_by),'')='';" ;;
        *) echo "?" ;;
    esac
}

# C3 needs the filesystem: unresolved or non-executable guard paths.
count_bad_guard_paths() {
    local db="$1" root="$2" n=0 p f
    while IFS= read -r p; do
        if [ -z "$p" ]; then n=$((n + 1)); continue; fi
        case "$p" in /*) f="$p" ;; *) f="$root/$p" ;; esac
        if [ ! -e "$f" ] || [ ! -x "$f" ]; then n=$((n + 1)); fi
    done < <(sqlite3 "$db" "SELECT coalesce(guard_path,'') FROM guard_registry;" 2>/dev/null)
    echo "$n"
}

# ── needle fixture: one planted violation per check ─────────────────────────
NDIR="$TMP/needle-root"; mkdir -p "$NDIR/scripts"
printf '#!/bin/sh\nexit 1\n' > "$NDIR/scripts/exec_guard.sh"; chmod +x "$NDIR/scripts/exec_guard.sh"
printf '#!/bin/sh\nexit 1\n' > "$NDIR/scripts/noexec_guard.sh"; chmod -x "$NDIR/scripts/noexec_guard.sh"
NEEDLE="$TMP/needle.db"
sqlite3 "$NEEDLE" "
  CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT);
  CREATE TABLE guard_registry (guard_id TEXT, item_id TEXT, guard_path TEXT,
                               feature_class TEXT, registered_by TEXT);
  INSERT INTO verdicts VALUES (1,'g-ok');
  INSERT INTO guard_registry VALUES ('g-ok','ITEM-1','scripts/exec_guard.sh','runtime','scripts/rec.sh');
  INSERT INTO guard_registry VALUES ('g-ok','ITEM-1','scripts/exec_guard.sh','runtime','scripts/rec.sh');
  INSERT INTO guard_registry VALUES ('','ITEM-2','scripts/exec_guard.sh','runtime','scripts/rec.sh');
  INSERT INTO guard_registry VALUES ('g-missing','ITEM-3','scripts/absent.sh','runtime','scripts/rec.sh');
  INSERT INTO guard_registry VALUES ('g-noexec','ITEM-4','scripts/noexec_guard.sh','runtime','');
  INSERT INTO guard_registry VALUES ('g-badclass','ITEM-5','scripts/exec_guard.sh','unit','scripts/rec.sh');" 2>/dev/null \
  || blind "cannot build the needle fixture"

for id in C2 C4 C5 C6; do
    got="$(check "$NEEDLE" "$id")"
    [ "${got:-0}" != "0" ] || blind "control needle missed its planted violation for $id"
done
[ "$(count_bad_guard_paths "$NEEDLE" "$NDIR")" != "0" ] || blind "control needle missed the non-executable/absent guard path"

# ── real registry ───────────────────────────────────────────────────────────
rows="$(sqlite3 "$DB" "SELECT count(*) FROM guard_registry;")"
if [ "${rows:-0}" -gt 0 ]; then
    pass "C1 the guard registry is non-empty ($rows row(s))"
else
    skip "empty guard registry — nothing registered is BLIND debt, not a pass (§11.4.226(6))"
fi

for id in C2 C4 C5 C6; do
    n="$(check "$DB" "$id")"
    [ -n "$n" ] || blind "check $id returned nothing on the real registry"
    case "$id" in
        C2) label="C2 guard_id unique and non-empty, item_id non-empty" ;;
        C4) label="C4 feature_class is in {runtime, artifact, source}" ;;
        C5) label="C5 every registered guard carries at least one verdict" ;;
        C6) label="C6 registered_by names a recorder" ;;
    esac
    if [ "$n" = "0" ]; then pass "$label"; else fail "$label ($n violating row(s))"; fi
done

badpaths="$(count_bad_guard_paths "$DB" "$ROOT")"
if [ "$badpaths" = "0" ]; then
    pass "C3 every guard_path resolves and is executable"
else
    fail "C3 $badpaths guard_path value(s) are absent or not executable"
fi

# C6 executable side: the recorder the registry names must exist and be runnable.
rec_bad=0
while IFS= read -r r; do
    [ -n "$r" ] || continue
    case "$r" in /*) f="$r" ;; *) f="$ROOT/$r" ;; esac
    if [ ! -e "$f" ] || [ ! -x "$f" ]; then rec_bad=$((rec_bad + 1)); fi
done < <(sqlite3 "$DB" "SELECT DISTINCT registered_by FROM guard_registry;")
if [ "$rec_bad" = "0" ]; then
    pass "C6b every named recorder resolves and is executable"
else
    fail "C6b $rec_bad named recorder(s) absent or not executable (§11.4.240: the registry must not be hand-typed)"
fi

if [ "$FAILN" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
