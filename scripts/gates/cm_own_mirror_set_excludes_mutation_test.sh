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
# Host-parse class (review r2 NEW-1, r1 F-4): the gate reads URLs with the
# installer's own url_host / base_name_for_host:
#   B1 '@' in the URL path · B2 '@' in the userinfo · B3 trailing-dot host ·
#   B4 subdomain · B6 a host the installer names `codeberg`  -> exit 1
#   B3h/B4h the same with EXCLUDED_REMOTE removed            -> exit 1
#   B5 `notcodeberg.org` (not the excluded host)             -> exit 0
#   B7 install_upstreams.sh absent                           -> exit 2
# Branches that had no case (review r2 NEW-2) and policy cases (F-4):
#   R1 recipe exits non-zero · R2 `PUSH_REMOTES=` empty · R3 recipe reads an
#   unset variable                                           -> exit 1
#   P1 unknown policy line -> exit 2 · P2 policy excludes gitverse.ru -> exit 1
# Gate mutants (one-place mutant COPIES of the gate):
#   GM0 identity copy                 -> passes G1, fails M1
#   GM1 matcher never matches         -> must PASS M1 (so M1 is load-bearing)
#   GM2 host extractor broken         -> must report BLIND on G1 (needles)
#   GM3 SKIP promoted to PASS         -> must exit 0 on G2 (so G2 is load-bearing)
#   OM1 reviewer mutant (r1, verbatim): the C3 HOST check deleted, the C3 name
#       check kept                    -> must PASS M7 (so M7 is load-bearing)
#   OM3/OM4 reviewer mutants (r2): R1/R2 must catch them; OM7/OM7b the old
#       first-'@' extraction (needles, then B1/B2); OM8 trailing dot kept (B3h);
#       OM9 suffix match removed (B4h); OM10 remote-name check removed (B6);
#       OM11 recipe sourced without set -u (R3); OM12 no bash for the recipe
#       runner -> BLIND naming the runner. A mutant is caught when it does not
#       give the real gate's rc 1 on its fixture.
#   A gate mutant whose anchor text is not found in the gate is a FAIL of this
#   test (the mutant was never built), never a caught mutant (review r1 F-3).
# Consumer support:
#   K1 templates/upstreams/codeberg.sh.example copied into a scratch repo's
#      upstreams/ and run through the REAL install_upstreams.sh -> a remote
#      named `codeberg` with the Codeberg URL, and that URL among origin's push
#      URLs. No network: install_upstreams.sh only edits local git config.
# Documented removal commands (review r2 NEW-3):
#   D1 the bash block under "## Existing checkouts" in docs/forges_and_mirrors.md
#      run verbatim on three layouts (installer origin, named remotes with no
#      origin, origin without a Codeberg push URL) -> rc 0, nothing left
#   D2 CHANGELOG.md carries the same conditional form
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
    cp "$REPO/install_upstreams.sh" "$d/"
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


# ── host-parse class (review r2 NEW-1, F-4): the installer's own parsing ────
# Each shape below makes the REAL install_upstreams.sh install a remote named
# `codeberg` (review r2 rv/bypass_host.txt); the gate must FAIL every one.
cb_recipe(){ printf 'export UPSTREAMABLE_REPOSITORY="%s"\n' "$2" > "$1/upstreams/zz.sh"; }
F="$(mkfix b1)"; cb_recipe "$F" 'https://codeberg.org/HelixDevelopment/consti@tution.git'
expect "B1 '@' in the URL path" 1 "$GATE" "$F"
F="$(mkfix b2)"; cb_recipe "$F" 'ssh://git@x@codeberg.org/HelixDevelopment/constitution.git'
expect "B2 '@' inside the userinfo" 1 "$GATE" "$F"
F="$(mkfix b3)"; cb_recipe "$F" 'ssh://git@codeberg.org./HelixDevelopment/constitution.git'
expect "B3 trailing-dot host" 1 "$GATE" "$F"
F="$(mkfix b4)"; cb_recipe "$F" 'ssh://git@www.codeberg.org/HelixDevelopment/constitution.git'
expect "B4 subdomain of the excluded host" 1 "$GATE" "$F"
F="$(mkfix b6)"; cb_recipe "$F" 'ssh://git@codeberg.mirror.example/HelixDevelopment/constitution.git'
expect "B6 a host the installer names 'codeberg' (EXCLUDED_REMOTE)" 1 "$GATE" "$F"
# The same shapes with EXCLUDED_REMOTE removed from the policy: only the host
# rule (trailing dot stripped, suffix match) can catch them.
F="$(mkfix b3h)"; sed -i '/^EXCLUDED_REMOTE=/d' "$F/config/own_mirror_policy.conf"; cb_recipe "$F" 'ssh://git@codeberg.org./HelixDevelopment/constitution.git'
B3H="$F"; expect "B3h trailing-dot host, policy without EXCLUDED_REMOTE" 1 "$GATE" "$F"
F="$(mkfix b4h)"; sed -i '/^EXCLUDED_REMOTE=/d' "$F/config/own_mirror_policy.conf"; cb_recipe "$F" 'ssh://git@www.codeberg.org/HelixDevelopment/constitution.git'
B4H="$F"; expect "B4h subdomain, policy without EXCLUDED_REMOTE" 1 "$GATE" "$F"
F="$(mkfix b5)"; cb_recipe "$F" 'git@notcodeberg.org:HelixDevelopment/constitution.git'
expect "B5 a different host ending in the excluded name (no dot) stays PASS" 0 "$GATE" "$F"
F="$(mkfix b7)"; cb_recipe "$F" 'https://codeberg.org/HelixDevelopment/constitution.git'
mv -- "$F/install_upstreams.sh" "$F/install_upstreams.sh.moved"
expect "B7 installer absent: host parsing cannot be reused -> BLIND" 2 "$GATE" "$F"

# ── recipe and release-config branches that had no case (review r2 NEW-2) ──
F="$(mkfix r1)"; printf 'export UPSTREAMABLE_REPOSITORY="git@github.com:a/b.git"\nexit 1\n' > "$F/upstreams/zz.sh"
R1F="$F"; expect "R1 a recipe that exits non-zero when sourced" 1 "$GATE" "$F"
F="$(mkfix r2)"; sed -i 's/^PUSH_REMOTES=.*$/PUSH_REMOTES=/' "$F/config/release.conf"
grep -qx 'PUSH_REMOTES=' "$F/config/release.conf" || bad "R2 fixture: the mutation did not apply"
R2F="$F"; expect "R2 PUSH_REMOTES= (empty)" 1 "$GATE" "$F"
F="$(mkfix r3)"; printf 'export UPSTREAMABLE_REPOSITORY="git@github.com:${NO_SUCH_VAR_IN_RECIPE}/b.git"\n' > "$F/upstreams/zz.sh"
R3F="$F"; expect "R3 a recipe reading an unset variable (the installer runs set -u)" 1 "$GATE" "$F"

# ── policy file and documentation statement (review r1 F-4) ────────────────
F="$(mkfix p1)"; echo 'EXCLUDE_HOST=typo.example' >> "$F/config/own_mirror_policy.conf"
expect "P1 an unknown policy line -> BLIND" 2 "$GATE" "$F"
F="$(mkfix p2)"; printf 'EXCLUDED_HOST=gitverse.ru\nEXCLUDED_REMOTE=gitverse\n' > "$F/config/own_mirror_policy.conf"
expect "P2 policy excludes a host the own set uses (gitverse.ru)" 1 "$GATE" "$F"

# ── gate mutants ────────────────────────────────────────────────────────────
# mutant NAME FROM TO -> prints the mutant's path; prints nothing and returns
# non-zero (no file written) when FROM is not in the gate. Callers check with
# `built`, so a mutant that was never built is a FAIL of this test, never a
# caught mutant (review r1 F-3: rc 127 from a missing file used to count).
mutant(){ local n="$1" from="$2" to="$3" src="${4:-$GATE}" m="$TMP/gate_$1.sh"
    [ -f "$src" ] || return 1
    python3 -I - "$src" "$m" "$from" "$to" <<'PY' || return 1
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
GM="$(mutant gm1 'if is_ex_url_host "$h"; then fail "C1' 'if false; then fail "C1')"
if built GM1 "$GM"; then
    bash "$GM" --root "$M1F" >"$TMP/out" 2>&1; rc=$?
    [ "$rc" = 0 ] && ok "GM1 matcher neutered -> M1 reads PASS (rc $rc): M1 is load-bearing" || bad "GM1 matcher neutered: rc $rc on M1, want 0 (decorative check, or the mutant broke the gate)"
fi
GM="$(mutant gm2 'url_host_of(){ url_host "$1"; }' 'url_host_of(){ printf %s "${1%%/*}"; }')"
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
GM="$(mutant om1 '        is_ex_url_host "$h" && fail "C3 forge_branch_protect built-in target $name on excluded host $h"
' '')"
if built OM1 "$GM"; then
    bash "$GM" --root "$M7F" >"$TMP/out" 2>&1; rc=$?
    [ "$rc" = 0 ] && ok "OM1 C3 host check deleted -> M7 reads PASS (rc $rc): M7 kills OM1" || bad "OM1 mutant rc $rc on M7, want 0 (M7 does not discriminate the host check)"
    expect "OM1 still passes G1 (the mutant is otherwise intact)" 0 "$GM" "$REPO"
fi


# killed NAME GATE FIXTURE: the mutant must NOT give the correct verdict (1)
# on a fixture the real gate FAILs; any other rc means the suite catches it.
killed(){ local n="$1" g="$2" f="$3" rc
    bash "$g" --root "$f" >"$TMP/out" 2>&1; rc=$?
    if [ "$rc" != 1 ]; then ok "$n killed (mutant rc $rc, real gate rc 1)"; else bad "$n SURVIVES: mutant still FAILs the fixture (rc 1)"; fi; }
# OM3/OM4: the reviewer's round-2 mutants, verbatim (review r2 NEW-2).
GM="$(mutant om3 '[ "$rrc" -eq 0 ] || {' 'false && {')"
built OM3 "$GM" && killed "OM3 recipe exit-status check removed (R1)" "$GM" "$R1F"
GM="$(mutant om4 'elif [ -z "$push_val" ]; then' 'elif false; then')"
built OM4 "$GM" && killed "OM4 empty PUSH_REMOTES branch removed (R2)" "$GM" "$R2F"
# OM7: the pre-r2 host extraction (first '@' over the whole URL) in place of
# the installer's url_host (review r2 NEW-1).
OLDX='url_host_of(){ printf %s "$1" | sed -E "s#^[^:]*://##; s#^[^@]*@##; s#[:/].*##" | tr A-Z a-z; }'
GM="$(mutant om7 'url_host_of(){ url_host "$1"; }' "$OLDX")"
if built OM7 "$GM"; then killed "OM7 first-'@' extraction (needles)" "$GM" "$TMP/b1"
    # OM7b: the same extraction with the two '@' needles also removed, so only
    # the B1/B2 fixtures can catch it.
    GM2b="$(mutant om7a "[ \"\$(url_host_of 'https://h.example/a@b.git')\" = h.example ] || blind \"host extractor: '@' in the path needle\"" ':' "$GM")"
    GM2c="$(mutant om7b "[ \"\$(url_host_of 'ssh://u@v@h.example/a.git')\" = h.example ] || blind \"host extractor: '@' in the userinfo needle\"" ':' "$GM2b")"
    if built OM7b "$GM2c"; then killed "OM7b first-'@' extraction, no '@' needles (B1)" "$GM2c" "$TMP/b1"; killed "OM7b first-'@' extraction, no '@' needles (B2)" "$GM2c" "$TMP/b2"; fi
fi
GM="$(mutant om8 'h="${raw%.}"' 'h="$raw"')"
built OM8 "$GM" && killed "OM8 trailing dot kept (B3h)" "$GM" "$B3H"
GM="$(mutant om9 '[[ "$h" == *".$x" ]] && return 0' ':')"
built OM9 "$GM" && killed "OM9 suffix match removed (B4h)" "$GM" "$B4H"
GM="$(mutant om10 'is_ex_remote "$(remote_base_for_host "$raw")" && return 0' ':')"
built OM10 "$GM" && killed "OM10 installer remote-name check removed (B6)" "$GM" "$TMP/b6"
GM="$(mutant om11 'set -uo pipefail; unset UPSTREAMABLE_REPOSITORY;' 'unset UPSTREAMABLE_REPOSITORY;')"
built OM11 "$GM" && killed "OM11 recipe sourced without set -u (R3)" "$GM" "$R3F"
# NEW-6: the recipe runner cannot start bash -> BLIND naming the runner,
# never a FAIL blaming the recipe.
GM="$(mutant om12 'RECIPE_PATH=/usr/bin:/bin' 'RECIPE_PATH=/nonexistent')"
if built OM12 "$GM"; then
    bash "$GM" --root "$REPO" >"$TMP/out" 2>&1; rc=$?
    if [ "$rc" = 2 ] && grep -q 'recipe runner' "$TMP/out" && ! grep -q '^❌ FAIL C1' "$TMP/out"; then
        ok "OM12 no bash for the recipe runner -> BLIND naming the runner (rc $rc)"
    else bad "OM12 no bash for the recipe runner: rc $rc, want 2 with a 'recipe runner' BLIND and no C1 FAIL"; sed 's/^/     | /' "$TMP/out" | head -8; fi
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


# ── documented removal commands for existing checkouts (review r2 NEW-3) ───
# The fenced block under "## Existing checkouts" in docs/forges_and_mirrors.md
# is run verbatim in the three real layouts; it must exit 0 and leave no
# Codeberg remote and no Codeberg push URL. CHANGELOG.md must carry the same
# conditional form.
blk="$(awk '/^## Existing checkouts/{s=1} s&&/^```bash/{c=1;next} c&&/^```/{exit} c{print}' "$REPO/docs/forges_and_mirrors.md")"
[ -n "$blk" ] || bad "D0 no bash block under '## Existing checkouts' in docs/forges_and_mirrors.md"
CB='ssh://git@codeberg.org/HelixDevelopment/constitution.git'; GH='git@github.com:HelixDevelopment/HelixConstitution.git'
for lay in L1 L2 L3; do
    r="$TMP/remove_$lay"; git init -q "$r"
    git -C "$r" remote add codeberg "$CB"
    case "$lay" in
        L1) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GH"; git -C "$r" remote set-url --add --push origin "$CB" ;;
        L2) git -C "$r" remote add github "$GH" ;;
        L3) git -C "$r" remote add origin "$GH" ;;
    esac
    ( cd "$r" && bash -c "$blk" ) >"$TMP/out" 2>&1; rc=$?
    left="$(git -C "$r" remote -v | grep -c 'codeberg\.org')"
    if [ "$rc" = 0 ] && [ "$left" = 0 ] && ! git -C "$r" remote | grep -qx codeberg; then
        ok "D1 documented removal on layout $lay: rc 0, no Codeberg remote or URL left"
    else bad "D1 documented removal on layout $lay: rc $rc, Codeberg rows left $left"; sed 's/^/     | /' "$TMP/out" | head -5; fi
    if [ "$lay" = L1 ]; then
        git -C "$r" remote get-url --all --push origin | grep -qxF "$GH" && ok "D1 layout L1 keeps origin's GitHub push URL" || bad "D1 layout L1 lost origin's GitHub push URL"
    fi
done
cond="$(printf '%s\n' "$blk" | grep -m1 'git remote get-url --all --push origin')"
[ -n "$cond" ] && grep -qF -- "$cond" "$REPO/CHANGELOG.md" && ok "D2 CHANGELOG.md carries the conditional removal form" || bad "D2 CHANGELOG.md lacks the conditional removal form of docs/forges_and_mirrors.md"

echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
