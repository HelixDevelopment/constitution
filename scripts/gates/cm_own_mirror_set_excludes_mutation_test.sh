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
#   M7 a built-in branch-protection target NOT named codeberg but on
#      codeberg.org (`cb_mirror`)                        -> exit 1
# Re-add shapes the real consumers honour (review r1 TB1-TB6, F-1):
#   TB1 codeberg TARGET with an EMPTY api-base (the release engine defaults
#       it to https://codeberg.org)                     -> exit 1
#   TB2 codeberg TARGET line with leading spaces         -> exit 1
#   TB3 `PUSH_REMOTES = ... codeberg` (spaces round =)   -> exit 1
#   TB4 a second UPSTREAMABLE_REPOSITORY assignment in a recipe (the
#       installer sources the recipe; the LAST value wins) -> exit 1
#   TB5 the PUSH_REMOTES line deleted (the engine then pushes to EVERY git
#       remote)                                          -> exit 1
#   TB5b config/release.conf deleted (same fallback)     -> exit 1
#   TB6 a recipe whose host is computed (`H=codeberg.org; ...@${H}/...`)
#                                                        -> exit 1
# Gate mutants (one-place mutant COPIES of the gate):
#   GM0 identity copy                 -> passes G1, fails M1
#   GM1 matcher never matches         -> must PASS M1 (so M1 is load-bearing)
#   GM2 host extractor broken         -> must report BLIND on G1 (needles)
#   GM3 SKIP promoted to PASS         -> must exit 0 on G2 (so G2 is load-bearing)
#   OM1 reviewer mutant (r1, verbatim): the C3 HOST check deleted, the C3 name
#       check kept                    -> must PASS M7 (so M7 is load-bearing)
#   A gate mutant whose anchor text is not found in the gate is a FAIL of this
#   test (the mutant was never built), never a caught mutant (review r1 F-3).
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

M7F="$(mkfix m7)"; sed -i 's#^TARGETS=(#TARGETS=(\n  "cb_mirror|gitea|https://codeberg.org/api/v1|HelixDevelopment|constitution|CODEBERG_GITEA_TOKEN"#' "$M7F/scripts/security/forge_branch_protect.sh"
grep -q '"cb_mirror|gitea' "$M7F/scripts/security/forge_branch_protect.sh" || bad "M7 fixture: the mutation did not apply"
expect "M7 built-in target cb_mirror on codeberg.org" 1 "$GATE" "$M7F"

# ── re-add shapes the real consumers honour (review r1 TB1-TB6) ─────────────
F="$(mkfix tb1)"; echo 'TARGET=codeberg||HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN' >> "$F/config/release.conf"
expect "TB1 codeberg TARGET with an empty api-base" 1 "$GATE" "$F"
F="$(mkfix tb2)"; echo '  TARGET=codeberg|https://codeberg.org|HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN' >> "$F/config/release.conf"
expect "TB2 codeberg TARGET with leading spaces" 1 "$GATE" "$F"
F="$(mkfix tb3)"; sed -i 's/^PUSH_REMOTES=\(.*\)$/PUSH_REMOTES = \1 codeberg/' "$F/config/release.conf"
grep -q '^PUSH_REMOTES = .* codeberg$' "$F/config/release.conf" || bad "TB3 fixture: the mutation did not apply"
expect "TB3 'PUSH_REMOTES = ... codeberg'" 1 "$GATE" "$F"
F="$(mkfix tb4)"; printf 'export UPSTREAMABLE_REPOSITORY="%s"\n' "$CB_URL" >> "$F/upstreams/m3w.sh"
expect "TB4 second UPSTREAMABLE_REPOSITORY assignment in m3w.sh" 1 "$GATE" "$F"
F="$(mkfix tb5)"; sed -i '/^PUSH_REMOTES=/d' "$F/config/release.conf"
grep -q 'PUSH_REMOTES=' "$F/config/release.conf" && bad "TB5 fixture: the mutation did not apply"
expect "TB5 PUSH_REMOTES line deleted (engine falls back to every remote)" 1 "$GATE" "$F"
F="$(mkfix tb5b)"; mv -- "$F/config/release.conf" "$F/release.conf.moved"
expect "TB5b config/release.conf absent (engine derives from every remote)" 1 "$GATE" "$F"
F="$(mkfix tb6)"; printf 'H=codeberg.org\nexport UPSTREAMABLE_REPOSITORY="ssh://git@${H}/HelixDevelopment/constitution.git"\n' > "$F/upstreams/zz.sh"
expect "TB6 computed host in a recipe" 1 "$GATE" "$F"

# ── gate mutants ────────────────────────────────────────────────────────────
# mutant NAME FROM TO -> prints the mutant's path; prints nothing and returns
# non-zero (no file written) when FROM is not in the gate. Callers check with
# `built`, so a mutant that was never built is a FAIL of this test, never a
# caught mutant (review r1 F-3: rc 127 from a missing file used to count).
mutant(){ local n="$1" from="$2" to="$3" m="$TMP/gate_$1.sh"
    python3 -I - "$GATE" "$m" "$from" "$to" <<'PY' || return 1
import sys
src, dst, a, b = sys.argv[1:5]
s = open(src).read()
if a not in s: sys.exit("mutation anchor not found: " + a)
open(dst, "w").write(s.replace(a, b, 1))
PY
    printf '%s' "$m"; }
built(){ [ -n "$2" ] && [ -f "$2" ] && return 0; bad "$1: mutation anchor not found in the gate (mutant not built)"; return 1; }
M1F="$TMP/m1"
GM="$(mutant gm0 'ROOT=""' 'ROOT=""')"
if built GM0 "$GM"; then
    expect "GM0 identity copy passes G1" 0 "$GM" "$REPO"
    expect "GM0 identity copy fails M1" 1 "$GM" "$M1F"
fi
GM="$(mutant gm1 'is_ex_host(){ local h;' 'is_ex_host(){ return 1; local h;')"
if built GM1 "$GM"; then
    bash "$GM" --root "$M1F" >"$TMP/out" 2>&1; rc=$?
    [ "$rc" = 0 ] && ok "GM1 matcher neutered -> M1 reads PASS (rc $rc): M1 is load-bearing" || bad "GM1 matcher neutered: rc $rc on M1, want 0 (decorative check, or the mutant broke the gate)"
fi
GM="$(mutant gm2 'h="${h%%[:/]*}"' 'h="${h%%[/]*}"')"
built GM2 "$GM" && expect "GM2 host extractor broken -> BLIND" 2 "$GM" "$REPO"
GM="$(mutant gm3 'echo "RESULT: SKIP"
    exit 3' 'echo "RESULT: PASS"
    exit 0')"
if built GM3 "$GM"; then
    bash "$GM" --root "$D" >"$TMP/out" 2>&1; rc=$?
    [ "$rc" = 0 ] && ok "GM3 SKIP promoted -> G2 reads as PASS: G2 is load-bearing" || bad "GM3 mutant rc $rc, want 0"
fi
# OM1: the reviewer's mutant (review r1), verbatim: delete the C3 HOST check,
# keep the C3 name check. M7 must kill it.
GM="$(mutant om1 '        is_ex_host "$h" && fail "C3 forge_branch_protect built-in target $name on excluded host $h"
' '')"
if built OM1 "$GM"; then
    bash "$GM" --root "$M7F" >"$TMP/out" 2>&1; rc=$?
    [ "$rc" = 0 ] && ok "OM1 C3 host check deleted -> M7 reads PASS (rc $rc): M7 kills OM1" || bad "OM1 mutant rc $rc on M7, want 0 (M7 does not discriminate the host check)"
    expect "OM1 still passes G1 (the mutant is otherwise intact)" 0 "$GM" "$REPO"
fi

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
