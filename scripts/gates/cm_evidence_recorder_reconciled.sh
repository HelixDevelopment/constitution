#!/usr/bin/env bash
# cm_evidence_recorder_reconciled.sh — CM-EVIDENCE-RECORDER-RECONCILED
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.115(F) makes a verdict pair the unit of proof: a GREEN is meaningful
# only against a PRIOR RED taken on a DIFFERENT artifact fingerprint (the fix
# was actually deployed between the two runs), and every verdict must reconcile
# with the registry it claims to belong to (no orphan verdict, no drifted
# denormalised item id). A stream that does not reconcile is a record of runs,
# not of evidence.
#
# This gate asserts the RECONCILIATION of the verdict stream:
#   C1  no verdict cites a guard_id absent from the registry (orphan verdict);
#   C2  the verdict's denormalised item_id equals its registry row's item_id
#       (drift after a re-key would otherwise go unseen);
#   C3  every guard carrying a GREEN also carries a RED (a GREEN with no RED is
#       a post-hoc claim, unvalidated instrumentation — §11.4.115(F));
#   C4  every GREEN has a RED on a DIFFERENT artifact_fingerprint (identical
#       fingerprints prove the fix was never deployed — the anchor's own words);
#   C5  guard_id values are unique per registry row so the join is unambiguous.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the stream is INTERNALLY consistent. It does not prove the RED
# was run against the genuinely-broken artifact (§11.4.115(F) first-refusal),
# nor that the evidence class matches the defect layer (§11.4.226) — those stay
# with their own gates, stated here rather than silently widened.
#
# ── Control needle (§11.4.201(6)/(7)(b), §11.4.273) ────────────────────────
# The same checks run against a synthetic stream with one planted violation per
# check; a missed plant makes the instrument BLIND and no claim is made.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_evidence_recorder_reconciled.sh [--root DIR] [--db FILE] [--quiet]
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no store / empty stream) · 64 usage.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.115(F), §11.4.268, §11.4.5, §11.4.226, §11.4.251, §11.4.96,
#   §1.1 (paired mutation: cm_evidence_recorder_reconciled_mutation_test.sh,
#   which was RUN). Guide: docs/scripts/cm_evidence_recorder_reconciled.md.
#
# Classification: universal (§11.4.17).

set -u -o pipefail

GATE="CM-EVIDENCE-RECORDER-RECONCILED"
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
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_recon.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

check() {
    local db="$1" id="$2"
    case "$id" in
        C1) sqlite3 "$db" "SELECT count(*) FROM verdicts v
                           WHERE NOT EXISTS (SELECT 1 FROM guard_registry g WHERE g.guard_id=v.guard_id);;" ;;
        C2) sqlite3 "$db" "SELECT count(*) FROM verdicts v JOIN guard_registry g ON g.guard_id=v.guard_id
                           WHERE trim(v.item_id) <> trim(g.item_id);;" ;;
        C3) sqlite3 "$db" "SELECT count(*) FROM guard_registry g
                           WHERE EXISTS (SELECT 1 FROM verdicts v WHERE v.guard_id=g.guard_id AND v.polarity='GREEN')
                             AND NOT EXISTS (SELECT 1 FROM verdicts v WHERE v.guard_id=g.guard_id AND v.polarity='RED');;" ;;
        C4) sqlite3 "$db" "SELECT count(*) FROM (SELECT guard_id, artifact_fingerprint FROM verdicts WHERE polarity='GREEN') gr
                           WHERE NOT EXISTS (SELECT 1 FROM verdicts r
                                             WHERE r.guard_id=gr.guard_id AND r.polarity='RED'
                                               AND r.artifact_fingerprint <> gr.artifact_fingerprint);;" ;;
        C5) sqlite3 "$db" "SELECT count(*) FROM (SELECT guard_id FROM guard_registry GROUP BY guard_id HAVING count(*)>1);;" ;;
        *) echo "?" ;;
    esac
}

# ── needle fixture: one planted violation per check ─────────────────────────
NEEDLE="$TMP/needle.db"
sqlite3 "$NEEDLE" "
  CREATE TABLE guard_registry (guard_id TEXT, item_id TEXT);
  CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
                         polarity TEXT, artifact_fingerprint TEXT);
  -- C5: duplicate registry key
  INSERT INTO guard_registry VALUES ('g-dup','ITEM-1');
  INSERT INTO guard_registry VALUES ('g-dup','ITEM-1');
  -- C3: a GREEN with no RED at all
  INSERT INTO guard_registry VALUES ('g-greenonly','ITEM-2');
  INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g-greenonly','ITEM-2','GREEN','fp-A');
  -- C4: GREEN and RED on the SAME fingerprint
  INSERT INTO guard_registry VALUES ('g-samefp','ITEM-3');
  INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g-samefp','ITEM-3','RED','fp-S');
  INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g-samefp','ITEM-3','GREEN','fp-S');
  -- C1 + C2: orphan verdict and a drifted item_id
  INSERT INTO guard_registry VALUES ('g-drift','ITEM-4');
  INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g-drift','ITEM-OTHER','RED','fp-D');
  INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g-orphan','ITEM-9','RED','fp-O');" 2>/dev/null \
  || blind "cannot build the needle fixture"

for id in C1 C2 C3 C4 C5; do
    got="$(check "$NEEDLE" "$id")"
    [ "${got:-0}" != "0" ] || blind "control needle missed its planted violation for $id"
done

# ── real stream ─────────────────────────────────────────────────────────────
vrows="$(sqlite3 "$DB" "SELECT count(*) FROM verdicts;" 2>/dev/null)" || blind "cannot count verdicts"
if [ "${vrows:-0}" -eq 0 ]; then
    skip "empty verdict stream at $DB — nothing recorded is not a reconciled pass"
fi

for id in C1 C2 C3 C4 C5; do
    n="$(check "$DB" "$id")"
    [ -n "$n" ] || blind "check $id returned nothing on the real store"
    case "$id" in
        C1) label="C1 no verdict cites an unregistered guard" ;;
        C2) label="C2 the verdict item_id matches the registry item_id" ;;
        C3) label="C3 every GREEN guard also carries a RED" ;;
        C4) label="C4 every GREEN pairs a RED on a DIFFERENT fingerprint" ;;
        C5) label="C5 registry keys are unique so the join is unambiguous" ;;
    esac
    if [ "$n" = "0" ]; then pass "$label"; else fail "$label ($n violating row(s))"; fi
done

if [ "$FAILN" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
