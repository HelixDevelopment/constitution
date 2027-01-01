#!/usr/bin/env bash
# tests/test_v74_waivers_recorded.sh -- validates the two V74 operator-decided allowances recorded on 2027-01-01:
#   (a) the section 11.4.271 custody waiver W-v74-01 (docs/operator_decisions/waivers/), and
#   (b) the known-failures row for tests/test_run_full_suite_mutations.sh (config/full_suite_known_failures.tsv).
# Checks are made against the REAL tracked files (no test doubles): the waiver gate classifier is run on the
# repository's own register, once at the present time (must be VALID) and once after the expiry (must be
# REFUSED expiry-elapsed), so the expiry is load-bearing; the owed list must name exactly the 36 ids of the
# P4 proposal; the ratchet file must not name them (no ratchet change); the known-failures row must carry a
# reason code, an unelapsed expiry and its tracked item.
# Exit 0 = all checks hold, 1 = a check failed, 2 = environment error.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GATE="$ROOT/scripts/gates/cm_waiver_rostered_expiry_tracked.sh"
WD="$ROOT/docs/operator_decisions/waivers"
DEC="$ROOT/docs/operator_decisions/2027-01-01_v74_custody_harness_waivers.md"
KF="$ROOT/config/full_suite_known_failures.tsv"
P4="$ROOT/docs/mission/v74/P4_done_claims_proposal.md"
RAT="$ROOT/config/custody_ratchet.tsv"
[ -x "$GATE" ] || [ -f "$GATE" ] || { echo "ENV: gate missing"; exit 2; }
PASS=0; FAIL=0
chk() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "PASS $1"; else FAIL=$((FAIL+1)); echo "FAIL $1 (got '$2', want '$3')"; fi; }
has() { if grep -Eq -- "$2" "$3" 2>/dev/null; then PASS=$((PASS+1)); echo "PASS $1"; else FAIL=$((FAIL+1)); echo "FAIL $1 (no match for $2 in $3)"; fi; }

# --- (a) the custody waiver, judged by the real classifier on the real register ---
NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
out="$(bash "$GATE" --root "$ROOT" --at "$NOW" --waiver W-v74-01 2>&1)"; rc=$?
chk "a1 waiver gate rc on the real register" "$rc" "0"
echo "$out" | grep -q '^WAIVER: W-v74-01 VALID' && v=yes || v=no
chk "a2 W-v74-01 judged VALID now" "$v" "yes"
out2="$(bash "$GATE" --root "$ROOT" --at 2027-01-16T00:00:00Z --waiver W-v74-01 2>&1)"; rc2=$?
chk "a3 after the expiry the same waiver is refused (rc 1)" "$rc2" "1"
echo "$out2" | grep -q '^WAIVER: W-v74-01 REFUSED expiry-elapsed' && v=yes || v=no
chk "a4 refusal reason is expiry-elapsed" "$v" "yes"
has "a5 expiry is 2027-01-15" $'\tW-v74-01\t|^W-v74-01\t' "$WD/waivers.tsv"
awk -F'\t' '$1=="W-v74-01"{print $4}' "$WD/waivers.tsv" | grep -qx '2027-01-15' && v=yes || v=no
chk "a6 register expiry column is 2027-01-15" "$v" "yes"
awk -F'\t' '$1=="W-v74-01"{print $5}' "$WD/waivers.tsv" | grep -qx 'CON-PENDING-V74-CUSTODY-RATCHET' && v=yes || v=no
chk "a7 register names the tracked item" "$v" "yes"
awk -F'\t' '$1=="W-v74-01"{print $3}' "$WD/waivers.tsv" | grep -qx 'i@mvasic.ru' && v=yes || v=no
chk "a8 authoriser is the rostered operator identity" "$v" "yes"
awk -F'\t' '$1=="W-v74-01"{print $2}' "$WD/waivers.tsv" | grep -q 'scripts/custody/custody_sweep_mutation_test.sh' && v=yes || v=no
chk "a9 scope names the one unit" "$v" "yes"
chk "a10 exactly one waiver row" "$(awk -F'\t' 'NR>1&&NF>0' "$WD/waivers.tsv" | wc -l | tr -d ' ')" "1"
# golden-FALSE: a past-dated copy of the register must be refused by the same gate (the check can fail)
T="$(mktemp -d)"; trap 'rm -rf -- "${T:?}"' EXIT
cp "$WD"/*.tsv "$WD/binding.conf" "$T/"
sed -i 's/2027-01-15/2026-12-31/' "$T/waivers.tsv"
bash "$GATE" --root "$ROOT" --config "$T/binding.conf" --at "$NOW" --waiver W-v74-01 >/dev/null 2>&1; chk "a11 golden-bad: elapsed copy is refused" "$?" "1"

# --- the owed list: exactly the 36 ids of the P4 proposal, as owed guard chains ---
awk -F'|' '$2 ~ /CON-[0-9]+/ {gsub(/ /,"",$2); print $2}' "$P4" | sort -u > "$T/p4"
grep -oE 'CON-[0-9]{3}' <(sed -n '/^## Owed guard chains/,/^## /p' "$DEC") | sort -u > "$T/owed"
chk "b1 owed list has 36 ids" "$(wc -l < "$T/owed" | tr -d ' ')" "36"
diff -q "$T/p4" "$T/owed" >/dev/null && v=same || v=differs
chk "b2 owed ids equal the P4 proposal's 36" "$v" "same"
grep -qi 'owed guard chains' "$DEC" && v=yes || v=no; chk "b3 the list says 'owed guard chains'" "$v" yes
n=0; while read -r id; do grep -Eq "^${id}([^0-9]|\$)" "$RAT" && n=$((n+1)); done < "$T/owed"
chk "b4 none of the 36 is in the custody ratchet (no ratchet change)" "$n" "0"

# --- (b) the known-failures row for the stale-anchor mutation harness ---
row="$(awk -F'\t' '$1=="tests/test_run_full_suite_mutations.sh"' "$KF")"
chk "c1 exactly one row for the harness" "$(printf '%s\n' "$row" | grep -c .)" "1"
chk "c2 signature is a reason code" "$(printf '%s' "$row" | cut -f2 | grep -Ec '^reason:[a-z0-9_]+$')" "1"
chk "c3 tracked item named" "$(printf '%s' "$row" | cut -f3)" "CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS"
note="$(printf '%s' "$row" | cut -f4)"
exp="$(printf '%s' "$note" | grep -oE 'expiry 20[0-9]{2}-[0-9]{2}-[0-9]{2}' | head -1 | cut -d' ' -f2)"
chk "c4 note carries an expiry" "$([ -n "$exp" ] && echo yes || echo no)" "yes"
chk "c5 expiry is not elapsed" "$([ -n "$exp" ] && [ ! "$exp" \< "$(date -u +%F)" ] && echo yes || echo no)" "yes"
for w in "63 of 211" "M32" "repair"; do
  printf '%s' "$note" | grep -q -- "$w" && v=yes || v=no; chk "c6 note mentions '$w'" "$v" "yes"
done
# golden-FALSE: the exact-path rule -- no row matches a different unit
chk "c7 no row for the sibling mutations_table unit" "$(awk -F'\t' '$1=="tests/test_run_full_suite_mutations_table.sh"' "$KF" | grep -c .)" "0"
# the two pre-existing rows are kept
chk "c8 the two CON-047 rows are kept" "$(awk -F'\t' '$3=="CON-047"' "$KF" | grep -c .)" "2"

echo "RESULT: passed=$PASS failed=$FAIL"
[ "$FAIL" -eq 0 ]
