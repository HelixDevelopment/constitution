#!/usr/bin/env bash
# cm_live_evidence_has_real_target_fields.sh — CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.289(D): a record LABELLED live must carry machine fields proving a REAL
# target — the artifact fingerprint read from the target, the identity of what
# answered, and an evidence artefact that exists. A label is not a class:
# §11.4.226(2) makes class a property of MACHINE FIELDS, never of a tag.
#
# This gate asserts the field half of that clause, for every verdict whose
# evidence_class is 'runtime' (the class that can only come from a real run):
#   C1  target_identity is present and is NOT a placeholder (unknown, none,
#       n/a, tbd, todo, '-' — the §11.4.6 no-guessing residue);
#   C2  artifact_fingerprint is present and is not a placeholder;
#   C3  the evidence artefact that backs the record resolves in the tree;
#   C4  the fingerprints of a RED and a GREEN on the same guard are DIFFERENT,
#       so the two runs were on two artifacts (§11.4.115(F)(2)) — the same
#       shape a fabricated "live" pair would collapse.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the FIELDS exist and are non-placeholder. It does NOT prove that
# the recorded identity was the INTENDED target, that the answering process was
# not a double, or that the fingerprint was read at run time: verifying identity
# against the target is §11.4.200's flash/read-back seam, and double detection
# is the deferred CM-NO-STUB-IN-LIVE-EVIDENCE. Stated here, not claimed.
#
# ── Control needle (§11.4.201(6)/(7)(b), §11.4.273) ────────────────────────
# The same checks run against a synthetic record set with one planted violation
# per check; a missed plant makes the instrument BLIND and no claim is made.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_live_evidence_has_real_target_fields.sh [--root DIR] [--db FILE] [--quiet]
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no store / no runtime-class record) ·
#   64 usage.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sqlite3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.289(D), §11.4.226(2), §11.4.115(F)(2), §11.4.200, §11.4.6, §11.4.96,
#   §11.4.251, §1.1 (paired mutation:
#   cm_live_evidence_has_real_target_fields_mutation_test.sh, which was RUN).
#   Guide: docs/scripts/cm_live_evidence_has_real_target_fields.md.
#
# Classification: universal (§11.4.17).

set -u -o pipefail

GATE="CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS"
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
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_livetgt.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

# The placeholder set is DATA-shaped but closed here: anything in it is the
# residue §11.4.6 forbids being counted as an identity.
PLACEHOLDERS="'', 'unknown', 'none', 'n/a', 'na', 'tbd', 'todo', '-', '?', 'null'"

check() {
    local db="$1" id="$2"
    case "$id" in
        C1) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE evidence_class='runtime'
                           AND lower(trim(coalesce(target_identity,''))) IN ($PLACEHOLDERS);;" ;;
        C2) sqlite3 "$db" "SELECT count(*) FROM verdicts WHERE evidence_class='runtime'
                           AND lower(trim(coalesce(artifact_fingerprint,''))) IN ($PLACEHOLDERS);;" ;;
        C4) sqlite3 "$db" "SELECT count(*) FROM (SELECT guard_id, artifact_fingerprint FROM verdicts
                                                 WHERE evidence_class='runtime' AND polarity='GREEN') gr
                           WHERE NOT EXISTS (SELECT 1 FROM verdicts r
                                             WHERE r.guard_id=gr.guard_id AND r.polarity='RED'
                                               AND r.evidence_class='runtime'
                                               AND r.artifact_fingerprint <> gr.artifact_fingerprint);;" ;;
        *) echo "?" ;;
    esac
}

count_unresolved_evidence() {
    local db="$1" root="$2" n=0 p f
    while IFS= read -r p; do
        case "$p" in /*) f="$p" ;; *) f="$root/$p" ;; esac
        [ -e "$f" ] || n=$((n + 1))
    done < <(sqlite3 "$db" "SELECT coalesce(evidence_path,'') FROM verdicts WHERE evidence_class='runtime';" 2>/dev/null)
    echo "$n"
}

# ── needle fixture: one planted violation per check ─────────────────────────
NEEDLE="$TMP/needle.db"
sqlite3 "$NEEDLE" "
  CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, polarity TEXT,
                         evidence_class TEXT, artifact_fingerprint TEXT,
                         evidence_path TEXT, target_identity TEXT);
  -- C1: placeholder identity
  INSERT INTO verdicts VALUES (1,'g1','RED','runtime','fp1','docs/nope.txt','unknown');
  -- C2: placeholder fingerprint
  INSERT INTO verdicts VALUES (2,'g2','RED','runtime','n/a','docs/nope.txt','board:serial-1');
  -- C3: unresolvable evidence artefact (row 1 and 2 already carry one)
  -- C4: a live GREEN with no live RED on a different fingerprint
  INSERT INTO verdicts VALUES (4,'g4','GREEN','runtime','fp4','docs/nope.txt','board:serial-9');" 2>/dev/null \
  || blind "cannot build the needle fixture"

for id in C1 C2 C4; do
    got="$(check "$NEEDLE" "$id")"
    [ "${got:-0}" != "0" ] || blind "control needle missed its planted violation for $id"
done
[ "$(count_unresolved_evidence "$NEEDLE" "$ROOT")" != "0" ] || blind "control needle missed the unresolvable evidence artefact"

# ── real store ──────────────────────────────────────────────────────────────
n_runtime="$(sqlite3 "$DB" "SELECT count(*) FROM verdicts WHERE evidence_class='runtime';")" \
  || blind "cannot count runtime-class verdicts"
if [ "${n_runtime:-0}" -eq 0 ]; then
    skip "no runtime-class verdict in $DB — nothing live-labelled to check (§11.4.96)"
fi

for id in C1 C2 C4; do
    n="$(check "$DB" "$id")"
    [ -n "$n" ] || blind "check $id returned nothing on the real store"
    case "$id" in
        C1) label="C1 every runtime verdict carries a non-placeholder target_identity" ;;
        C2) label="C2 every runtime verdict carries a non-placeholder artifact fingerprint" ;;
        C4) label="C4 every runtime GREEN pairs a runtime RED on a different fingerprint" ;;
    esac
    if [ "$n" = "0" ]; then pass "$label"; else fail "$label ($n violating row(s))"; fi
done

unres="$(count_unresolved_evidence "$DB" "$ROOT")"
if [ "$unres" = "0" ]; then
    pass "C3 every runtime verdict's evidence artefact resolves in the tree"
else
    fail "C3 $unres runtime verdict(s) cite an evidence artefact that does not resolve"
fi

if [ "$FAILN" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
