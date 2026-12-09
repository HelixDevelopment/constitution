#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_own_mirror_set_excludes_mutation_test.sh — paired §1.1 meta-test for
# cm_own_mirror_set_excludes.sh (CM-OWN-MIRROR-SET-EXCLUDES).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate judges the CONDITION (the Constitution's own declared mirror
# set contains no excluded host) and that Codeberg support for CONSUMING
# projects still works. Every fixture is a scratch copy of the files the gate
# reads; the real repository is never edited.
#
# Cases:
#   G1 the real repository                              -> exit 0
#   G2 a consumer project (no policy file)              -> exit 3 (never 0)
#   M1 a codeberg recipe put back into upstreams/       -> exit 1
#   M2 `codeberg` put back into PUSH_REMOTES            -> exit 1
#   M3 a codeberg TARGET row put back                   -> exit 1
#   M4 a codeberg built-in branch-protection target     -> exit 1
#   M5 the docs statement removed                       -> exit 1
#   M6 release.conf with zero TARGET rows               -> exit 2 (BLIND)
# Gate mutants (one-place mutant COPIES of the gate):
#   GM0 identity copy                 -> passes G1, fails M1
#   GM1 matcher never matches         -> must PASS M1 (so M1 is load-bearing)
#   GM2 host extractor broken         -> must report BLIND on G1 (needles)
#   GM3 SKIP promoted to PASS         -> must exit 0 on G2 (so G2 is load-bearing)
# Consumer support:
#   K1 templates/upstreams/codeberg.sh.example copied into a scratch repo's
#      upstreams/ and run through the REAL install_upstreams.sh -> a remote
#      named `codeberg` with the Codeberg URL, and that URL among origin's push
#      URLs. No network: install_upstreams.sh only edits local git config.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_own_mirror_set_excludes_mutation_test.sh
#
# ── Outputs / exit ───────────────────────────────────────────────────────────
#   One `ok`/`FAIL` line per case, then `SUMMARY pass=N fail=M`; exit 0 only
#   when every case passed.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE="$HERE/cm_own_mirror_set_excludes.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_own_mirror.XXXXXX")"
[ -n "${TMP:-}" ] && [ -d "$TMP" ] || { echo "FAIL cannot create a scratch directory"; exit 1; }
trap 'rm -rf -- "${TMP:?}"' EXIT

pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $*"; }
bad(){ fail=$((fail+1)); echo "FAIL $*"; }
expect(){ # name expected_rc gate root
    local name="$1" want="$2" g="$3" root="$4" rc
    bash "$g" --root "$root" >"$TMP/out" 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$name (rc $rc)"; else bad "$name: rc $rc, want $want"; sed 's/^/     | /' "$TMP/out" | head -20; fi
}

# A scratch copy of exactly the files the gate reads.
mkfix(){ local d="$TMP/$1"; mkdir -p "$d/config" "$d/scripts/security" "$d/docs"
    cp -r "$REPO/upstreams" "$d/upstreams"
    cp "$REPO/config/own_mirror_policy.conf" "$REPO/config/release.conf" "$d/config/"
    cp "$REPO/scripts/security/forge_branch_protect.sh" "$d/scripts/security/"
    cp "$REPO/docs/forges_and_mirrors.md" "$d/docs/"
    printf '%s' "$d"; }

CB_URL='ssh://git@codeberg.org/HelixDevelopment/constitution.git'

expect "G1 real repository" 0 "$GATE" "$REPO"

D="$TMP/consumer"; mkdir -p "$D/upstreams"
printf 'export UPSTREAMABLE_REPOSITORY="%s"\n' "$CB_URL" > "$D/upstreams/codeberg.sh"
expect "G2 consumer project with a codeberg recipe, no policy" 3 "$GATE" "$D"

F="$(mkfix m1)"; printf 'export UPSTREAMABLE_REPOSITORY="%s"\n' "$CB_URL" > "$F/upstreams/codeberg.sh"
expect "M1 codeberg recipe restored" 1 "$GATE" "$F"

F="$(mkfix m2)"; sed -i 's/^PUSH_REMOTES=\(.*\)$/PUSH_REMOTES=\1 codeberg/' "$F/config/release.conf"
expect "M2 codeberg in PUSH_REMOTES" 1 "$GATE" "$F"

F="$(mkfix m3)"; echo 'TARGET=codeberg|https://codeberg.org|HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN' >> "$F/config/release.conf"
expect "M3 codeberg TARGET row" 1 "$GATE" "$F"

F="$(mkfix m4)"; sed -i 's#^TARGETS=(#TARGETS=(\n  "codeberg|gitea|https://codeberg.org/api/v1|HelixDevelopment|constitution|CODEBERG_GITEA_TOKEN"#' "$F/scripts/security/forge_branch_protect.sh"
grep -q '"codeberg|gitea' "$F/scripts/security/forge_branch_protect.sh" || bad "M4 fixture: the mutation did not apply"
expect "M4 codeberg built-in branch-protection target" 1 "$GATE" "$F"

F="$(mkfix m5)"; sed -i 's/has NO Codeberg mirror/has a mirror/g' "$F/docs/forges_and_mirrors.md"
expect "M5 docs statement removed" 1 "$GATE" "$F"

F="$(mkfix m6)"; sed -i '/^TARGET=/d' "$F/config/release.conf"
expect "M6 release.conf with zero TARGET rows" 2 "$GATE" "$F"

# ── gate mutants ────────────────────────────────────────────────────────────
mutant(){ local n="$1" from="$2" to="$3" m="$TMP/gate_$1.sh"
    python3 -I - "$GATE" "$m" "$from" "$to" <<'PY'
import sys
src, dst, a, b = sys.argv[1:5]
s = open(src).read()
if a not in s: sys.exit("mutation anchor not found: " + a)
open(dst, "w").write(s.replace(a, b, 1))
PY
    printf '%s' "$m"; }
M1F="$TMP/m1"
GM="$(mutant gm0 'ROOT=""' 'ROOT=""')"
expect "GM0 identity copy passes G1" 0 "$GM" "$REPO"
expect "GM0 identity copy fails M1" 1 "$GM" "$M1F"
GM="$(mutant gm1 'is_ex_host(){ local h;' 'is_ex_host(){ return 1; local h;')"
bash "$GM" --root "$M1F" >"$TMP/out" 2>&1; rc=$?
[ "$rc" != 1 ] && ok "GM1 matcher neutered -> M1 no longer caught (rc $rc): M1 is load-bearing" || bad "GM1 matcher neutered still failed M1 (decorative check)"
GM="$(mutant gm2 'h="${h%%[:/]*}"' 'h="${h%%[/]*}"')"
expect "GM2 host extractor broken -> BLIND" 2 "$GM" "$REPO"
GM="$(mutant gm3 'echo "RESULT: SKIP"
    exit 3' 'echo "RESULT: PASS"
    exit 0')"
bash "$GM" --root "$D" >"$TMP/out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "GM3 SKIP promoted -> G2 reads as PASS: G2 is load-bearing" || bad "GM3 mutant rc $rc (mutation did not take)"

# ── consumer support: the real installer with the opt-in recipe ─────────────
K="$TMP/consumer_repo"; mkdir -p "$K/upstreams"
cp "$REPO/install_upstreams.sh" "$K/"
cp "$REPO/upstreams/github.sh" "$K/upstreams/github.sh"
sed 's#OWNER/REPO#acme/widget#' "$REPO/templates/upstreams/codeberg.sh.example" > "$K/upstreams/codeberg.sh"
git -C "$K" init -q -b main && git -C "$K" config user.email t@example.invalid && git -C "$K" config user.name t
if bash "$K/install_upstreams.sh" >"$TMP/k1.out" 2>&1; then
    got="$(git -C "$K" remote get-url codeberg 2>/dev/null)"
    [ "$got" = "ssh://git@codeberg.org/acme/widget.git" ] && ok "K1 consumer recipe installs remote codeberg -> $got" || bad "K1 remote codeberg = '$got'"
    git -C "$K" remote get-url --all --push origin | grep -qxF "ssh://git@codeberg.org/acme/widget.git" \
        && ok "K1 origin pushes to the consumer Codeberg URL" || bad "K1 origin push set lacks the Codeberg URL"
else
    bad "K1 install_upstreams.sh failed"; sed 's/^/     | /' "$TMP/k1.out" | head -20
fi

echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
