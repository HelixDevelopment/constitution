#!/usr/bin/env bash
# cm_review_finding_class_recorded_mutation_test.sh — paired §1.1 meta-test for
# cm_review_finding_class_recorded.sh (CM-REVIEW-FINDING-CLASS-RECORDED, §11.4.235(D)).
#
# Mutation class (§1.1 / D43) — the CONDITION is the writer's own contract, so each case copies the
# real writer into a scratch tree and CHANGES THE CODE under test (drop a vocabulary member, remove
# the rejection path, drop the conservative default, drop the per-slice validation). No line of the
# gate is edited and no artefact the gate reads is hand-written.
#
# Cases
#   G1 the real writer, untouched                       -> exit 0 (golden-FALSE: no false refusal)
#   G2 a scratch copy with an extra comment             -> exit 0 (a benign edit is not a violation)
#   M1 closed vocabulary loses `process-doc`            -> exit 1
#   M2 the rejection path is removed                    -> exit 1
#   M3 the conservative default is removed              -> exit 1
#   M4 per-slice verdict validation is removed          -> exit 1
#   M5 writer absent                                    -> exit 3 SKIP (never PASS)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.235(D), §11.4.201(1), docs/scripts/cm_review_finding_class_recorded.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="${CM_RFL_GATE_UNDER_TEST:-$HERE/cm_review_finding_class_recorded.sh}"
WRITER_REL="scripts/fastcycle/review/review_record.py"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_rfl_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }

mk(){ # mk <name> → a scratch root whose writer is an editable copy of the real one
  local d="$TMP/$1"; mkdir -p "$d/$(dirname "$WRITER_REL")"
  cp -- "$ROOT/$WRITER_REL" "$d/$WRITER_REL"; printf '%s' "$d"
}
run(){ bash "$GATE" --root "$1" --quiet >"$TMP/out" 2>&1; echo $?; }
expect(){ # expect <want> <got> <label>
  if [ "$2" = "$1" ]; then ok "$3 -> exit $1"; else bad "$3 -> expected $1, got $2 ($(tail -1 "$TMP/out"))"; fi
}

expect 0 "$(run "$ROOT")" "G1 real writer untouched"

D="$(mk g2)"; printf '# a harmless comment\n' >> "$D/$WRITER_REL"
expect 0 "$(run "$D")" "G2 benign edit"

D="$(mk m1)"; sed -i 's/process-doc/proc-docx/g' "$D/$WRITER_REL"
expect 1 "$(run "$D")" "M1 vocabulary member renamed away"

D="$(mk m2)"; sed -i -E 's/(must be one of|outside the closed|invalid.*finding_layer|_validated_finding_layer)/XREMOVED/g' "$D/$WRITER_REL"
expect 1 "$(run "$D")" "M2 rejection path removed"

D="$(mk m3)"; sed -i -E 's/if layer is None or layer == "source-defect":/if layer == "source-defect":/; s/if not layer:/if False:/' "$D/$WRITER_REL"
expect 1 "$(run "$D")" "M3 conservative default removed"

D="$(mk m4)"; sed -i -E 's/(slice_verdict|slice_id)/XREMOVED/g' "$D/$WRITER_REL"
expect 1 "$(run "$D")" "M4 per-slice validation removed"

E="$TMP/empty"; mkdir -p "$E"
expect 3 "$(run "$E")" "M5 writer absent is SKIP, never PASS"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
