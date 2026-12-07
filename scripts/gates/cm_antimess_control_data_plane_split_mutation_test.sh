#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_antimess_control_data_plane_split_mutation_test.sh — paired §1.1 mutation test for
# CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT (§11.4.233(F)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. This suite mutates the CONDITION — whether a
# declared control-plane detector INVOKES data-plane work — and, in both directions the
# anchor itself names: a planted invocation must be FAILED, and a line that merely MENTIONS
# the verb inside a message must be SPARED (§11.4.201(1): a false-positive refusal is a
# FAIL-bluff exactly as a false-negative pass is a PASS-bluff).
#
#   G0  golden-FALSE: the real detectors                      -> PASS (0)
#   M1  a detector invokes `git commit`                       -> FAIL (1), naming file:line
#   M2  a detector invokes the docs-only commit wrapper       -> FAIL (1)
#   M3  a detector invokes a build wrapper                    -> FAIL (1)
#   M4  a detector only MENTIONS the verb inside a message    -> PASS (0)  (carrier spared)
#   M5  the catalogue declares zero rows                      -> BLIND (2)
#   M6  gate mutation: the scanner returns no hits            -> the MUTANT returns 0 on M1's
#                                                               fixture
#   M6b …while the REAL gate FAILs it                          -> 1 (discriminating)
#   M7  --help                                                -> exit 0
#
# ── Usage / Inputs / Outputs / Side-effects ─────────────────────────────────
#   bash scripts/gates/cm_antimess_control_data_plane_split_mutation_test.sh
#   A throwaway detector tree plus catalogues are written under `$(mktemp -d)`; the measured
#   repository is READ for G0 and never written.
#   exit 0 = every assertion passed, exit 1 = at least one failed.
#
# ── Dependencies / Cross-references ─────────────────────────────────────────
#   bash, python3, mktemp. Gate under test:
#   scripts/gates/cm_antimess_control_data_plane_split.sh
#   §1.1 · §11.4.233(F) · §11.4.201(1) · §11.4.115(F)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_antimess_control_data_plane_split.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/amacdps_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf -- "${tmp:?}"' EXIT

# a throwaway detector tree: one catalogue row per fixture detector
det="$tmp/tree"; mkdir -p "$det/g"
mkdet() { printf '%s\n' "$2" >"$det/g/$1"; chmod +x "$det/g/$1"; printf 'INV-G-01\tG\tc\tg/%s\tnone\tauto-safe\texit-code\n' "$1" >>"$tmp/cat.tsv"; }
printf '#!/usr/bin/env bash\necho clean\nexit 0\n' >"$det/clean.sh"; chmod +x "$det/clean.sh"
mkdet commits '#!/usr/bin/env bash
git commit -m "a detector that became a participant"
exit 0'
mkdet docswrap '#!/usr/bin/env bash
scripts/commit_docs.sh --docs-only
exit 0'
mkdet buildwrap '#!/usr/bin/env bash
scripts/build.sh --all
exit 0'
mkdet carrier '#!/usr/bin/env bash
echo "refusing: run git commit yourself, never from the control plane"
exit 0'
run() { bash "$gate" --repo "$det" --config "$1" --quiet >/dev/null 2>&1; echo $?; }
one() { printf 'INV-G-01\tG\tc\tg/%s\tnone\tauto-safe\texit-code\n' "$1" >"$tmp/one.tsv"; echo "$tmp/one.tsv"; }

[ "$(bash "$gate" --repo "$repo" --config "$repo/config/antimess_invariants.tsv" --quiet >/dev/null 2>&1; echo $?)" -eq 0 ] \
    && ok "G0 golden-FALSE: the real detectors PASS" || bad "G0 the real detectors did not PASS"

c="$(one commits)"
[ "$(run "$c")" -eq 1 ] && ok "M1 a detector invoking git commit FAILs (rc=1)" || bad "M1 git-commit detector gave rc=$(run "$c"), want 1"
# captured FIRST, then grepped (a `| grep -q` pipeline dies of SIGPIPE under `pipefail`).
h_out="$(bash "$gate" --repo "$det" --config "$c" --quiet 2>/dev/null)"
printf '%s\n' "$h_out" | grep -q 'g/commits:2' \
    && ok "M1b the FAIL names file:line" || bad "M1b the FAIL did not name file:line"

c="$(one docswrap)"
[ "$(run "$c")" -eq 1 ] && ok "M2 a detector invoking the docs-only commit wrapper FAILs (rc=1)" || bad "M2 docs wrapper gave rc=$(run "$c"), want 1"
c="$(one buildwrap)"
[ "$(run "$c")" -eq 1 ] && ok "M3 a detector invoking a build wrapper FAILs (rc=1)" || bad "M3 build wrapper gave rc=$(run "$c"), want 1"
c="$(one carrier)"
[ "$(run "$c")" -eq 0 ] && ok "M4 a detector that only MENTIONS the verb in a message is SPARED (rc=0) — the §11.4.201(1) carrier case" \
                       || bad "M4 the carrier line was failed (rc=$(run "$c"), want 0)"

printf '# only a comment\n' >"$tmp/zero.tsv"
[ "$(run "$tmp/zero.tsv")" -eq 2 ] && ok "M5 a zero-row catalogue reports BLIND (rc=2), never PASS" || bad "M5 zero rows gave rc=$(run "$tmp/zero.tsv"), want 2"

sed 's|^    hits = \[\]$|    return []|' "$gate" >"$tmp/mut_noscan.sh"
if grep -q '^    return \[\]$' "$tmp/mut_noscan.sh"; then
    c="$(one commits)"
    # A single-site mutant cannot go silently green: the control needle runs the same scan,
    # so a scan that sees nothing makes the needle fail and the mutant reports BLIND (2).
    m="$(bash "$tmp/mut_noscan.sh" --repo "$det" --config "$c" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M6 the scan-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                  || bad "M6 the single-site mutant gave rc=$m, want 2"
    # M6c: remove BOTH the scan and the needle → GREEN on M1's fixture, which proves the scan
    # itself is the load-bearing line.
    python3 - "$gate" "$tmp/mut_noscan_twosite.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace("    hits = []", "    return []", 1)
t = t.replace('[ "$n_rc" -eq 0 ] || verdict_blind BLIND', ': "needle disabled"', 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut_noscan_twosite.sh" --repo "$det" --config "$c" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with BOTH the scan and the needle removed the mutant returns 0 on M1's fixture, so the scan is load-bearing" \
                  || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run "$c")" -eq 1 ] && ok "M6b the REAL gate FAILs that same fixture (the suite discriminates)" \
                  || bad "M6b the real gate did not FAIL M1's fixture"
else
    bad "M6 the scan mutation site was not found (the gate changed shape)"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
