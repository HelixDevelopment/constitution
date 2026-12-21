#!/usr/bin/env bash
# tests/release/test_evidence_structure.sh - the structural test of the evidence census (pass 1a, design note rev 5 section 7.1 step 2).
#
# Class (section 11.4.289(C)): unit test of the structure. It runs the real census wrapper under `env -i` and asserts:
#  * every FAIL row of the engine (release_all.sh) is in the frozen EXPECTED RED set tests/release/evidence_structure_expected_red.txt
#    and every frozen row is still a FAIL row: the engine is still unwired (this file is the red that pass 1b turns green; the suite
#    stays green because the red is asserted, not ignored);
#  * every file other than release_all.sh has zero FAIL rows;
#  * the git-add class counts are 4 (release_all.sh), 1 (land_vehicle.sh), 0 (all others);
#  * the allowlist holds only the closed kinds and reasons and no row is stale.
# Prints "RESULT: pass=N fail=M".
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
CEN="$ROOT/scripts/release/lib/evidence_census.sh"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
W="$(mktemp -d "${TMPDIR:-/tmp}/evs_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
mkdir -p "$W/home"
env -i PATH=/usr/bin:/bin HOME="$W/home" nice -n 15 bash "$CEN" --root "$ROOT" >"$W/census" 2>"$W/err" </dev/null; rc=$?
[ "$rc" = 0 ] && ok "the census runs (rc 0, $(wc -l <"$W/census") rows)" || bad "the census rc=$rc: $(head -3 "$W/err")"
awk -F'\t' '$3=="FAIL"' "$W/census" | LC_ALL=C sort >"$W/fails"  # byte-order sort: the frozen file is C-sorted, so the result never depends on the caller's locale (section 11.4.50)
LC_ALL=C sort -c "$HERE/evidence_structure_expected_red.txt" 2>/dev/null && ok "the frozen expected red file is C-sorted" || bad "the frozen expected red file is not C-sorted (regenerate it with LC_ALL=C sort)"
if cmp -s "$W/fails" "$HERE/evidence_structure_expected_red.txt"; then ok "the engine FAIL rows equal the frozen expected red set ($(wc -l <"$W/fails") rows: release_all.sh still reads evidence raw)"
else bad "FAIL rows differ from the frozen set: $(diff "$W/fails" "$HERE/evidence_structure_expected_red.txt" | head -6)"; fi
n="$(awk -F'\t' '$3=="FAIL" && $1!="scripts/release/release_all.sh"' "$W/census" | wc -l)"
[ "$n" = 0 ] && ok "no FAIL row outside release_all.sh" || bad "$n FAIL rows outside release_all.sh"
env -i PATH=/usr/bin:/bin HOME="$W/home" nice -n 15 bash "$CEN" --root "$ROOT" --mode counts >"$W/counts" 2>&1 </dev/null
ra=$(awk -F'\t' '$1=="scripts/release/release_all.sh"{print $2}' "$W/counts"); lv=$(awk -F'\t' '$1=="scripts/release/land_vehicle.sh"{print $2}' "$W/counts")
oth=$(awk -F'\t' '$1!="scripts/release/release_all.sh" && $1!="scripts/release/land_vehicle.sh"{s+=$2}END{print s+0}' "$W/counts")
[ "$ra" = 4 ] && [ "$lv" = 1 ] && [ "$oth" = 0 ] && ok "git add -A class counts: release_all.sh=4 land_vehicle.sh=1 others=0" || bad "git add counts ra=$ra lv=$lv others=$oth"
env -i PATH=/usr/bin:/bin HOME="$W/home" nice -n 15 bash "$CEN" --root "$ROOT" --mode check >/dev/null 2>"$W/err" </dev/null; rc=$?
[ "$rc" = 0 ] && ok "the allowlist uses only the closed kinds and reasons and has no stale or duplicate row" || bad "allowlist check rc=$rc: $(head -3 "$W/err")"
# ---- structural rules (design 1.5, 1.6, 3.1), each backed by golden-TRUE and golden-FALSE control needles inside the census (rc 2 = blind)
rule() { env -i PATH=/usr/bin:/bin HOME="$W/home" nice -n 15 bash "$CEN" --root "$ROOT" --mode rules --rule "$1" --file "$2" 2>"$W/err" </dev/null; }
# guard adjacency: expected RED in 1a. release_all.sh has exactly the four git add -A class statements of design 3.1 sites 1-4 and no guard
# function yet, so exactly those four are reported (frozen below, C-sorted); pass 1b adds the guard and flips this to empty. Scope: release_all.sh only.
# land_vehicle.sh:800 (g add -A) is explicitly OUT of scope: mint() refuses any change outside LANDER_TRACKER_PATHS (land_vehicle.sh:817-819, re-read), the
# statement runs in the landing work clone through its own g wrapper, and the engine's guard is not available in that script (its count is asserted above).
rule guard "$ROOT/scripts/release/release_all.sh" | cut -f1-2,4 | LC_ALL=C sort >"$W/guard"
if cmp -s "$W/guard" "$HERE/evidence_structure_expected_guard_red.txt"; then ok "guard rule: exactly the four unguarded git add -A sites of release_all.sh are reported ($(wc -l <"$W/guard") rows; pass 1b turns this empty)"
else bad "guard rule rows differ from the frozen set: $(diff "$W/guard" "$HERE/evidence_structure_expected_guard_red.txt" | head -6)"; fi
n=0; for f in "$ROOT"/scripts/release/*.sh; do [ "$(basename "$f")" = evidence_census.sh ] && continue; c="$(rule arms "$f" | wc -l)"; n=$((n+c)); done
[ "$n" = 0 ] && ok "arms rule: every ev_probe site in scripts/release/*.sh has the four literal case arms (0 violations; no site exists before 1b)" || bad "arms rule: $n violations"
n=0; for f in "$ROOT"/scripts/release/*.sh; do [ "$(basename "$f")" = evidence_census.sh ] && continue; c="$(rule placement "$f" | wc -l)"; n=$((n+c)); done
[ "$n" = 0 ] && ok "placement rule: no ev_write / *-written kind outside its functions in scripts/release/*.sh (0 violations; no site exists before 1b)" || bad "placement rule: $n violations"
m="$(rule module "$ROOT/scripts/release/lib/evidence.sh")"
[ -z "$m" ] && ok "module self-scan: every _ev_k_* reader is called only by ev_probe and sets an outcome" || bad "module self-scan: $m"
# the guard rule must still be RED when the frozen file is wrong: the rule runs on the real engine, so a dropped row is a failure above
# the module path the census treats as its own exclusion exists and is tracked once pass 1a lands
[ -f "$ROOT/scripts/release/lib/evidence.sh" ] && ok "the declared exclusion scripts/release/lib/evidence.sh exists" || bad "scripts/release/lib/evidence.sh missing"
echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
