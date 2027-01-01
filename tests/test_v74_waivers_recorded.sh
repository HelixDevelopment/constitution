#!/usr/bin/env bash
# tests/test_v74_waivers_recorded.sh -- validates what the 2027-01-01 V74 record (FALLBACK record, round 2) adds:
#   (a) the section 11.4.271 custody waiver W-v74-01 (docs/operator_decisions/waivers/): the WHOLE register, the whole roster
#       (equal to config/full_suite_operators.roster), the whole binding (no tracked-item pattern override, no private
#       tracked-item store) and the honest verdict of the real classifier on the real register: REFUSED tracked-item-malformed,
#       because the tracked id is still a placeholder. The other legs (roster, expiry) are measured on a TEST-ONLY binding
#       built in a temp dir, which is labelled as such and never a substitute for the real verdict;
#   (b) config/full_suite_known_failures.tsv holds exactly the two CON-047 rows; no row excuses the stale mutation harness
#       (its real verdict is TIMEOUT per_unit_timeout_reached, which no row may honestly match).
# Checks run against the REAL tracked files. Exit 0 = all hold, 1 = a check failed, 2 = environment error.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GATE="$ROOT/scripts/gates/cm_waiver_rostered_expiry_tracked.sh"
WD="$ROOT/docs/operator_decisions/waivers"
DEC="$ROOT/docs/operator_decisions/2027-01-01_v74_custody_harness_waivers.md"
KF="$ROOT/config/full_suite_known_failures.tsv"
OPS="$ROOT/config/full_suite_operators.roster"
P4="$ROOT/docs/mission/v74/P4_done_claims_proposal.md"
RAT="$ROOT/config/custody_ratchet.tsv"
[ -f "$GATE" ] || { echo "ENV: gate missing"; exit 2; }
T="$(mktemp -d)" || exit 2
# shellcheck source=/dev/null
. "$ROOT/scripts/lib/safe_rm.sh" || exit 2
trap 'safe_rm_rf "${T:?}"' EXIT
PASS=0; FAIL=0
chk() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "PASS $1"; else FAIL=$((FAIL+1)); echo "FAIL $1 (got '$2', want '$3')"; fi; }

# --- (a) the register, roster and binding, compared whole ---
exp_hdr="$(printf 'waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason')"
exp_row="$(printf 'W-v74-01\tscripts/custody/custody_sweep_mutation_test.sh (CM-STATUS-CUSTODY-SWEEP), helixconstitution-v74 only\ti@mvasic.ru\t2027-01-15\tCON-PENDING-V74-CUSTODY-RATCHET\tagent sessions (Claude)\t36 done-claims have no guard chain; operator decided 2027-01-01 (chat): waiver now, real guards later. Owed guard chains listed in docs/operator_decisions/2027-01-01_v74_custody_harness_waivers.md. No ratchet change.')"
chk "a1 register is exactly the header plus the one W-v74-01 row (whole-file compare: scope, authoriser, expiry, item, producer, reason)" "$(cat "$WD/waivers.tsv")" "$exp_hdr
$exp_row"
# roster: data ids must equal the operators roster ids exactly (no agent identity added)
awk -F'\t' 'NR>1&&NF>0{print $1}' "$WD/roster.tsv" | sort > "$T/roster_ids"
awk -F'\t' '!/^#/&&NF>=1&&$1!=""{print $1}' "$OPS" | sort > "$T/ops_ids"
chk "a2 waiver roster ids equal config/full_suite_operators.roster ids" "$(cat "$T/roster_ids")" "$(cat "$T/ops_ids")"
chk "a3 roster has exactly one data row" "$(wc -l < "$T/roster_ids" | tr -d ' ')" "1"
chk "a4 roster ids are not an agent identity" "$(grep -ci -E 'claude|agent' "$T/roster_ids")" "0"
# binding: exactly the two keys, no override of the tracked-id shape, no private store
chk "a5 binding holds exactly waiver_register + authoriser_roster (no pattern override, no tracked_items key)" "$(grep -v -E '^[[:space:]]*(#|$)' "$WD/binding.conf" | tr -d ' ' | sort | tr '\n' ' ')" "authoriser_roster=roster.tsv waiver_register=waivers.tsv "
chk "a6 no private tracked-item store file" "$([ -e "$WD/tracked_items.tsv" ] && echo present || echo absent)" "absent"
chk "a7 the waiver directory holds exactly binding, roster, register" "$(ls "$WD" | tr '\n' ' ')" "binding.conf roster.tsv waivers.tsv "

# --- the real classifier on the real register: HONEST verdict (placeholder id refused), both before and after expiry ---
NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
out="$(bash "$GATE" --root "$ROOT" --at "$NOW" --waiver W-v74-01 2>&1)"; rc=$?
chk "a8 the real register is judged (not SKIP): rc 1" "$rc" "1"
echo "$out" | grep -q '^WAIVER: W-v74-01 REFUSED tracked-item-malformed' && v=yes || v=no
chk "a9 refusal reason is tracked-item-malformed (placeholder id, no artificial pass)" "$v" "yes"

# --- the other legs, on a TEST-ONLY binding (pattern override + item store live only in $T) ---
cp "$WD/waivers.tsv" "$WD/roster.tsv" "$T/"
printf 'item_id\ttype\tstatus\nCON-PENDING-V74-CUSTODY-RATCHET\tTask\tQueued\n' > "$T/items.tsv"
printf 'waiver_register = waivers.tsv\nauthoriser_roster = roster.tsv\ntracked_items = items.tsv\ntracked_item_pattern = ^CON-PENDING-V74-[A-Z0-9-]+$\n' > "$T/binding.conf"
out="$(bash "$GATE" --root "$ROOT" --config "$T/binding.conf" --at 2027-01-02T00:00:00Z --waiver W-v74-01 2>&1)"; rc=$?
echo "$out" | grep -q '^WAIVER: W-v74-01 VALID' && v=yes || v=no
chk "a10 test-only binding: roster + expiry legs hold before the expiry (VALID)" "$v.$rc" "yes.0"
out2="$(bash "$GATE" --root "$ROOT" --config "$T/binding.conf" --at 2027-01-16T00:00:00Z --waiver W-v74-01 2>&1)"; rc2=$?
echo "$out2" | grep -q '^WAIVER: W-v74-01 REFUSED expiry-elapsed' && v=yes || v=no
chk "a11 test-only binding: after 2027-01-15 the waiver is refused expiry-elapsed" "$v.$rc2" "yes.1"
sed 's/i@mvasic.ru/claude-agent/' "$T/waivers.tsv" > "$T/w2" && mv "$T/w2" "$T/waivers.tsv"
out3="$(bash "$GATE" --root "$ROOT" --config "$T/binding.conf" --at 2027-01-02T00:00:00Z --waiver W-v74-01 2>&1)"; rc3=$?
chk "a12 golden-bad: an unrostered authoriser is refused (rc 1)" "$rc3" "1"

# --- the owed list: exactly the 36 ids of the P4 proposal, as owed guard chains ---
awk -F'|' '$2 ~ /CON-[0-9]+/ {gsub(/ /,"",$2); print $2}' "$P4" | sort -u > "$T/p4"
grep -oE 'CON-[0-9]{3}' <(sed -n '/^## Owed guard chains/,/^## /p' "$DEC") | sort -u > "$T/owed"
chk "b1 owed list has 36 ids" "$(wc -l < "$T/owed" | tr -d ' ')" "36"
diff -q "$T/p4" "$T/owed" >/dev/null && v=same || v=differs
chk "b2 owed ids equal the P4 proposal's 36" "$v" "same"
grep -qi 'owed guard chains' "$DEC" && v=yes || v=no; chk "b3 the list says 'owed guard chains'" "$v" yes
n=0; while read -r id; do grep -Eq "^${id}([^0-9]|\$)" "$RAT" && n=$((n+1)); done < "$T/owed"
chk "b4 none of the 36 is in the custody ratchet (no ratchet change)" "$n" "0"

# --- (b) known failures: exactly the two CON-047 rows; nothing excuses the stale mutation harness ---
awk -F'\t' '!/^#/&&NF>=3{print $1}' "$KF" | sort > "$T/kf_paths"
printf 'tests/gates/test_gate_env_census_closure.sh\ntests/gates/test_gate_env_census_jq_regions.sh\n' | sort > "$T/kf_want"
chk "c1 known-failures path set is exactly the two CON-047 paths" "$(cat "$T/kf_paths")" "$(cat "$T/kf_want")"
chk "c2 no known-failures row for the stale mutation harness" "$(awk -F'\t' '$1=="tests/test_run_full_suite_mutations.sh"' "$KF" | grep -c .)" "0"
chk "c3 both remaining rows are tracked under CON-047" "$(awk -F'\t' '!/^#/&&NF>=3{print $3}' "$KF" | sort -u | tr '\n' ' ')" "CON-047 "
# the reason the row was refused is pinned: the engine gives the unit's timeout a reason no row may honestly match
grep -q 'return "TIMEOUT", "per_unit_timeout_reached"' "$ROOT/scripts/full_suite/run_full_suite.py" && v=yes || v=no
chk "c4 engine still judges a unit timeout as per_unit_timeout_reached (why no honest row exists)" "$v" "yes"

# --- the decision record states the limits (F5, F10, F2, F7) ---
for w in "PASS-FULL-WITH-TOPOLOGY-GAPS" "PASS-FULL-WITH-KNOWN" "2026-12-30" "FINAL answer" "needs operator confirmation\|Needs operator confirmation" "cm_status_custody_sweep_mutation_test.sh" "all 211 ids unique"; do
  grep -q -- "$w" "$DEC" && v=yes || v=no; chk "d1 record mentions '$w'" "$v" "yes"
done

echo "RESULT: passed=$PASS failed=$FAIL"
[ "$FAIL" -eq 0 ]
