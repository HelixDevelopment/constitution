#!/usr/bin/env bash
# cm_release_toggle_tracked_expiry_mutation_test.sh — paired §1.1 meta-test for
# cm_release_toggle_tracked_expiry.sh (CM-RELEASE-TOGGLE-TRACKED-EXPIRY, §11.4.230(D.2)).
#
# Mutation class (§1.1) — the condition is the REGISTRY's content (a tracked removal item, an
# unexpired expiry, a location that still exists), so each case writes a scratch registry and a
# scratch tracker DB and mutates the SUBJECT: drop the expiry, elapse it, point the removal item at
# an id that does not exist, point the location at a file that is gone. No line of the gate is edited.
#
# Cases
#   G1 zero declared toggles                          -> exit 0 (the instrumented-zero case)
#   G2 one valid unexpired toggle                     -> exit 0 (golden-FALSE: no false refusal)
#   M1 toggle with NO expiry                          -> exit 1
#   M2 toggle whose expiry has elapsed                -> exit 1
#   M3 removal item absent from the tracker           -> exit 1
#   M4 location that does not resolve                 -> exit 1
#   M5 header line missing                            -> exit 1
#
# Exit codes: 0 all good · 1 a case failed · 2 environment (no sqlite3 to build the fixture DB).
# Cross-references: §1.1, §11.4.230(D.2), §11.4.201(1), docs/scripts/cm_release_toggle_tracked_expiry.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_TOGGLE_GATE_UNDER_TEST:-$HERE/cm_release_toggle_tracked_expiry.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
command -v sqlite3 >/dev/null 2>&1 || { echo "BLIND: sqlite3 required to build the fixture tracker" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_toggle_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }
HDR="$(printf 'name\tlocation\tremoval_item\texpiry\towner')"
DB="$TMP/tracker.db"
sqlite3 "$DB" "create table items (atm_id text primary key, status text); insert into items values ('CON-900','Queued');" >/dev/null
mkdir -p "$TMP/root/scripts"; : > "$TMP/root/scripts/switch.sh"
run(){ bash "$GATE" --root "$TMP/root" --registry "$1" --db "$DB" --quiet >"$TMP/out" 2>&1; echo $?; }
reg(){ # reg <file> <row...>
  local f=$1; shift
  { echo "$HDR"; for r in "$@"; do printf '%s\n' "$r"; done; } > "$f"
}
row(){ printf '%s\t%s\t%s\t%s\t%s' "$1" "$2" "$3" "$4" "${5:-track-2}"; }
FUT="$(date -u -d '+30 days' +%Y-%m-%d 2>/dev/null || date -u -v+30d +%Y-%m-%d)"
PAST="$(date -u -d '-30 days' +%Y-%m-%d 2>/dev/null || date -u -v-30d +%Y-%m-%d)"

reg "$TMP/g1.tsv"
[ "$(run "$TMP/g1.tsv")" = 0 ] && ok "G1 zero declared toggles: PASS (instrumented zero)" || { bad "G1 expected 0"; sed -n '1,5p' "$TMP/out"; }

reg "$TMP/g2.tsv" "$(row new-checkout scripts/switch.sh CON-900 "$FUT")"
[ "$(run "$TMP/g2.tsv")" = 0 ] && ok "G2 valid unexpired toggle: PASS" || { bad "G2 expected 0"; sed -n '1,5p' "$TMP/out"; }

reg "$TMP/m1.tsv" "$(row new-checkout scripts/switch.sh CON-900 '')"
[ "$(run "$TMP/m1.tsv")" = 1 ] && ok "M1 no expiry: FAIL" || bad "M1 expected 1"

reg "$TMP/m2.tsv" "$(row new-checkout scripts/switch.sh CON-900 "$PAST")"
[ "$(run "$TMP/m2.tsv")" = 1 ] && ok "M2 elapsed expiry: FAIL" || bad "M2 expected 1"

reg "$TMP/m3.tsv" "$(row new-checkout scripts/switch.sh CON-999 "$FUT")"
[ "$(run "$TMP/m3.tsv")" = 1 ] && ok "M3 removal item absent from the tracker: FAIL" || bad "M3 expected 1"

reg "$TMP/m4.tsv" "$(row new-checkout scripts/gone.sh CON-900 "$FUT")"
[ "$(run "$TMP/m4.tsv")" = 1 ] && ok "M4 unresolvable location: FAIL" || bad "M4 expected 1"

{ echo "$(row new-checkout scripts/switch.sh CON-900 "$FUT")"; } > "$TMP/m5.tsv"
[ "$(run "$TMP/m5.tsv")" = 1 ] && ok "M5 header line missing: FAIL" || bad "M5 expected 1"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
