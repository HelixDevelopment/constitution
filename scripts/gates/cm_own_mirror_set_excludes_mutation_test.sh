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
# URL grammar (follow-ups review r1, R1-1): git, curl and ssh read these hosts
# differently from a lexical parser; every one must FAIL as a recipe:
#   U1 '#' · U2 '?' · U3 https %2e · U4 ssh %2e · U5 code%62erg · U6 backslash
#   U7 tab · U8 ideographic dot · U9 two '@' · U10 IPv4 literal · U11 hex IP
#   U12 single-label host (an ssh/hosts alias) · U13 brackets · U14 '::'
#   transport helper · U15 ftp scheme                         -> exit 1
#   GG1 '@' in the path of a github.com URL (golden-good)     -> exit 0
#   T1..T6 the same classes as a release.conf TARGET api-base -> exit 1
#   N1 `Codeberg` in PUSH_REMOTES · N2 `codeberg_helixdevelopment` in
#   PUSH_REMOTES · N3 a built-in target named `Codeberg_hd` on git.m3w.org
#                                                             -> exit 1
#   C3L forge_branch_protect --list exits non-zero            -> exit 2
#   C3P --list prints a listing and exits 1 (NM10 witness)   -> exit 2
# Reviewer mutants RM1..RM13 (follow-ups review r1, verbatim), each run on a
# witness fixture with the real gate's exact expected rc:
#   RM1 C3 name check removed (N0: target named codeberg on git.m3w.org, 1)
#   RM2 matcher always matches (G1, 0) · RM3 key blanks kept (PUSH_REMOTES = ..., 0)
#   RM4 unknown platform, empty base skipped (1) · RM5 recipe with no URL
#   skipped (1) · RM6 zero-recipe BLIND removed (2) · RM7 policy host not
#   lower-cased (1) · RM8 C4 host grep removed (1) · RM9 comment stripping
#   removed (trailing comment naming codeberg, 0) · RM10 suffix without the dot
#   (B5, 0) · RM11 zero-target BLIND removed (2) · RM12 Upstreams/ fallback
#   dropped (1) · RM13 C2 TARGET host check removed (gitea TARGET on
#   codeberg.org, 1)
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
#       runner -> BLIND naming the runner. A mutant is caught only when the
#       REAL gate gives the fixture's exact expected rc AND the mutant gives
#       another one (killed NAME GATE FIXTURE WANT); a fixture on which the
#       real gate itself is wrong is a FAIL of this test, never a caught mutant.
#   A gate mutant whose anchor text is not found in the gate is a FAIL of this
#   test (the mutant was never built), never a caught mutant (review r1 F-3).
# Consumer support:
#   K1 templates/upstreams/codeberg.sh.example copied into a scratch repo's
#      upstreams/ and run through the REAL install_upstreams.sh -> a remote
#      named `codeberg` with the Codeberg URL, and that URL among origin's push
#      URLs. No network: install_upstreams.sh only edits local git config.
# Documented removal commands (review r2 NEW-3):
#   D1 the bash block under "## Existing checkouts" in docs/forges_and_mirrors.md
#      run verbatim, under `bash` and under `bash -e`, on twelve layouts: L1
#      installer origin, L2 named remotes and no origin (scp URL), L3 origin
#      without a Codeberg push URL, L4 origin whose only push URL is Codeberg,
#      L5 an upper-case CODEBERG.ORG push URL, L6 a GitHub URL with codeberg.org
#      in its PATH (must be KEPT), L7 a www.codeberg.org subdomain, L8 a remote
#      named codeberg_helixdevelopment, L9 a Codeberg fetch URL with a GitLab
#      push URL (the push URL is kept and promoted), L10 a second fetch URL on
#      Codeberg (review r2 R2-3: rc 128 before), L11 a mixed-case scp URL,
#      L12 a trailing-dot Codeberg host -> rc 0, no Codeberg remote or URL
#      left, every non-Codeberg URL kept
# API-base grammar (follow-ups review r2, R2-1): a release.conf TARGET api-base
# is read by curl, not git; a scheme-less or userinfo base makes curl connect to
# the host after the '@'. tcase2 T8..T16 -> exit 1, TG1 a mixed-case https base
# with a port -> 0, CC1 codecommit on codeberg.org -> 1, CC2 codecommit `aws`
# -> 0. DR1: the installer patched to read another host than the grammar
# (drift) -> 1. Recipe cases U16..U20 (hex IP, empty port, `..` host, file
# scheme, user:password userinfo) -> 1.
# Reviewer mutants NM1..NM12 (follow-ups review r2, verbatim from rv/nmutants.py)
# and AM1 (C2 back on the git grammar), each killed on its witness; NM4's anchor
# was removed with the unreachable empty-host line (witness T8), NM12 is
# equivalent (a host containing '/' never passes the DNS-label rule).
#   D2 CHANGELOG.md carries the same block verbatim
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

# ── URL grammar (follow-ups review r1, R1-1) ───────────────────────────────
# Shapes git, curl or ssh read as codeberg.org while a lexical parser reads
# another host (or none). The recipe is written in single quotes, byte for byte.
sq_recipe(){ local q; q="$(printf '%s' "$2" | sed "s/'/'\\\\''/g")"; printf "export UPSTREAMABLE_REPOSITORY='%s'\n" "$q" > "$1/upstreams/zz.sh"; }
ucase(){ local id="$1" url="$2" desc="$3" F; F="$(mkfix "$id")"; sq_recipe "$F" "$url"; expect "${id^^} $desc" 1 "$GATE" "$F"; }
ucase u1  'https://codeberg.org#@github.com/H/c.git'        "'#' before the authority (curl goes to codeberg.org)"
ucase u2  'https://codeberg.org?@github.com/H/c.git'        "'?' before the authority (curl goes to codeberg.org)"
ucase u3  'https://codeberg%2eorg/H/c.git'                  "percent-encoded dot in an https host"
ucase u4  'ssh://git@codeberg%2eorg/H/c.git'                "percent-encoded dot in an ssh host"
ucase u5  'ssh://git@code%62erg.org/H/c.git'                "percent-encoded letter in an ssh host"
ucase u6  'https://github.com\@codeberg.org/H/c.git'        "backslash in the authority"
ucase u7  $'https://codeberg.org\t/H/c.git'                 "a tab in the URL"
ucase u8  $'https://codeberg\xe3\x80\x82org/H/c.git'        "an ideographic full stop (non-ASCII) in the host"
ucase u9  'ssh://a@b@codeberg.org/H/c.git'                  "two '@' in the authority"
ucase u10 'ssh://git@217.197.91.145/H/c.git'                "an IPv4 literal host"
ucase u11 'https://0xd9c55b91/H/c.git'                      "a hex IP literal host"
ucase u12 'git@cb:H/c.git'                                  "a single-label host (an ssh or hosts alias)"
ucase u13 'ssh://git@[codeberg.org]/H/c.git'                "a bracketed host"
ucase u14 'foo::https://codeberg.org/H/c.git'               "a git transport helper ('::')"
ucase u15 'ftp://codeberg.org/H/c.git'                      "a scheme outside the allowlist"
F="$(mkfix gg1)"; sq_recipe "$F" 'https://github.com/HelixDevelopment/consti@tution.git'
GG1F="$F"; expect "GG1 '@' in the path of a github.com URL stays PASS (golden-good)" 0 "$GATE" "$F"
# The same classes as a release.conf TARGET api-base (the release engine and the
# branch-protection tool hand the base to curl).
tcase(){ local id="$1" base="$2" desc="$3" F; F="$(mkfix "$id")"; printf 'TARGET=gitea|%s|x/y|X_TOKEN\n' "$base" >> "$F/config/release.conf"; expect "${id^^} TARGET $desc" 1 "$GATE" "$F"; }
tcase t1 'https://codeberg%2eorg/api/v1'                    "percent-encoded host"
tcase t2 'https://codeberg.org?@api.github.com'             "'?' before the authority"
tcase t3 'https://api.github.com\@codeberg.org'             "backslash in the authority"
tcase t4 $'https://codeberg\xe3\x80\x82org/api/v1'          "ideographic full stop"
tcase t5 'https://217.197.91.145/api/v1'                    "IPv4 literal"
tcase t6 'https://codeberg.org#@api.github.com'             "'#' (the engine strips it as a comment: codeberg.org)"
tcase t7 'codeberg.org'                                     "no scheme"
# An api-base is handed to curl, not git (follow-ups review r2, R2-1): curl reads
# a scheme-less 'a:b@host' as userinfo a:b and host 'host', so the scp form the
# recipe grammar accepts must never be accepted as an api-base.
tcase2(){ local id="$1" plat="$2" base="$3" var="$4" desc="$5" want="${6:-1}" F; F="$(mkfix "$id")"; printf 'TARGET=%s|%s|x/y|%s\n' "$plat" "$base" "$var" >> "$F/config/release.conf"; expect "${id^^} TARGET $desc" "$want" "$GATE" "$F"; }
tcase2 t8  m3w    '/srv/api'                          M3W_GITEA_TOKEN       "an absolute path, no host (NM4 witness)"
tcase2 t9  m3w    'https://0xd9.0xc55b91'             M3W_GITEA_TOKEN       "a two-part hex IP literal (NM3 witness)"
tcase2 t10 m3w    'git.m3w.org:x@codeberg.org'        M3W_GITEA_TOKEN       "scp shape: curl reads userinfo git.m3w.org:x, host codeberg.org"
tcase2 t11 github 'api.github.com:443@codeberg.org'   GITHUB_TOKEN_PR_WRITE "scp shape with a port-like userinfo"
tcase2 t12 m3w    'git.m3w.org:@codeberg.org'         M3W_GITEA_TOKEN       "scp shape with an empty password"
tcase2 t13 github 'api.github.com:x@www.codeberg.org' GITHUB_TOKEN_PR_WRITE "scp shape to a Codeberg subdomain"
tcase2 t14 m3w    'git.m3w.org:x@codeberg.org.'       M3W_GITEA_TOKEN       "scp shape to a trailing-dot Codeberg host"
tcase2 t15 m3w    'https://git.m3w.org@codeberg.org'  M3W_GITEA_TOKEN       "userinfo in an https api-base"
tcase2 t16 m3w    'git.m3w.org'                       M3W_GITEA_TOKEN       "no scheme on an own host (curl guesses http)"
tcase2 tg1 m3w    'HTTPS://Git.M3W.org:443/api'       M3W_GITEA_TOKEN       "upper-case scheme and host, a port and a path (golden-good)" 0
tcase2 cc1 codecommit 'https://codeberg.org'          AWS_PROFILE           "codecommit with an explicit Codeberg api-base (NM5 witness)"
tcase2 cc2 codecommit 'aws'                           AWS_PROFILE           "codecommit with the engine's own 'aws' api-base (golden-good)" 0
# Recipe witnesses for the reviewer mutants NM3, NM6-NM9 (follow-ups review r2).
ucase u16 'https://0xd9.0xc55b91/H/c.git'                   "a two-part hex IP literal host (NM3 witness)"
ucase u17 'ssh://git@github.com:/H/c.git'                   "an empty port (NM9 witness)"
ucase u18 'ssh://git@github.com../H/c.git'                  "two trailing dots (NM6 witness)"
ucase u19 'file://github.com/H/c.git'                       "a file:// URL (NM7 witness)"
ucase u20 'https://user:pw@github.com/H/c.git'              "a password in the userinfo (NM8 witness)"
# DR1: the installer's url_host drifts (it reads another host for one URL); the
# gate must refuse the URL instead of judging a host the installer will not use.
F="$(mkfix dr1)"; sed -i '/^url_host() {$/a\    case "${1:-}" in *drift.example.net*) printf %s other.example.net; return 0 ;; esac' "$F/install_upstreams.sh"
grep -q 'other.example.net' "$F/install_upstreams.sh" || bad "DR1 fixture: the mutation did not apply"
sq_recipe "$F" 'https://drift.example.net/H/c.git'
DR1F="$F"; expect "DR1 the installer reads another host than the grammar (drift)" 1 "$GATE" "$F"
# EXCLUDED_REMOTE names without case and in the installer's collision form
# (follow-ups review r1, R1-3).
F="$(mkfix n1)"; sed -i 's/^PUSH_REMOTES=\(.*\)$/PUSH_REMOTES=\1 Codeberg/' "$F/config/release.conf"
expect "N1 'Codeberg' (upper case) in PUSH_REMOTES" 1 "$GATE" "$F"
F="$(mkfix n2)"; sed -i 's/^PUSH_REMOTES=\(.*\)$/PUSH_REMOTES=\1 codeberg_helixdevelopment/' "$F/config/release.conf"
expect "N2 'codeberg_helixdevelopment' (installer collision form) in PUSH_REMOTES" 1 "$GATE" "$F"
F="$(mkfix n3)"; sed -i 's#^TARGETS=(#TARGETS=(\n  "codeberg_hd|gitea|https://git.m3w.org/api/v1|Helix|constitution2|M3W_GITEA_TOKEN"#' "$F/scripts/security/forge_branch_protect.sh"
grep -q '"codeberg_hd|gitea' "$F/scripts/security/forge_branch_protect.sh" || bad "N3 fixture: the mutation did not apply"
expect "N3 built-in target named codeberg_hd on git.m3w.org" 1 "$GATE" "$F"
F="$(mkfix n0)"; sed -i 's#^TARGETS=(#TARGETS=(\n  "codeberg|gitea|https://git.m3w.org/api/v1|Helix|constitution2|M3W_GITEA_TOKEN"#' "$F/scripts/security/forge_branch_protect.sh"
grep -q '"codeberg|gitea|https://git.m3w.org' "$F/scripts/security/forge_branch_protect.sh" || bad "N0 fixture: the mutation did not apply"
N0F="$F"; expect "N0 built-in target named codeberg on git.m3w.org" 1 "$GATE" "$F"
F="$(mkfix c3l)"; sed -i 's#^TARGETS=(#TARGETS=(\n  "zz|gitea|https://git.example.net/api/v1|Helix|constitution2|M3W_GITEA_TOKEN"#' "$F/scripts/security/forge_branch_protect.sh"
expect "C3L forge_branch_protect --list refuses a built-in target (exit non-zero) -> BLIND" 2 "$GATE" "$F"
# C3P (NM10 witness): a --list that PRINTS a valid listing and still exits
# non-zero. The listing is a gate-logic fixture (§11.4.289(C)(2)); with no
# exit-status check the gate would judge the printed rows and PASS.
F="$(mkfix c3p)"; printf '%s\n' '#!/usr/bin/env bash' 'echo "github_hd|github|https://api.github.com|HelixDevelopment|constitution|-"' 'exit 1' > "$F/scripts/security/forge_branch_protect.sh"
expect "C3P --list prints a listing but exits 1 -> BLIND" 2 "$GATE" "$F"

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


# killed NAME GATE FIXTURE WANT: the REAL gate must give exactly WANT on the
# fixture (otherwise the fixture proves nothing and this test FAILs), and the
# mutant must give any other rc.
killed(){ local n="$1" g="$2" f="$3" want="$4" rc rr
    bash "$GATE" --root "$f" >"$TMP/out" 2>&1; rr=$?
    if [ "$rr" != "$want" ]; then bad "$n witness: the real gate gives rc $rr, want $want (the fixture does not hold)"; sed 's/^/     | /' "$TMP/out" | head -6; return; fi
    bash "$g" --root "$f" >"$TMP/out" 2>&1; rc=$?
    if [ "$rc" != "$want" ]; then ok "$n killed (mutant rc $rc, real gate rc $want)"; else bad "$n SURVIVES: mutant also gives rc $want"; fi; }
# OM3/OM4: the reviewer's round-2 mutants, verbatim (review r2 NEW-2).
GM="$(mutant om3 '[ "$rrc" -eq 0 ] || {' 'false && {')"
built OM3 "$GM" && killed "OM3 recipe exit-status check removed (R1)" "$GM" "$R1F" 1
GM="$(mutant om4 'elif [ -z "$push_val" ]; then' 'elif false; then')"
built OM4 "$GM" && killed "OM4 empty PUSH_REMOTES branch removed (R2)" "$GM" "$R2F" 1
# OM7: the pre-r2 host extraction (first '@' over the whole URL) in place of
# the installer's url_host (review r2 NEW-1).
OLDX='url_host_of(){ printf %s "$1" | sed -E "s#^[^:]*://##; s#^[^@]*@##; s#[:/].*##" | tr A-Z a-z; }'
GM="$(mutant om7 'url_host_of(){ url_host "$1"; }' "$OLDX")"
if built OM7 "$GM"; then killed "OM7 first-'@' extraction (needles)" "$GM" "$TMP/b1" 1
    # OM7b: the same extraction with the two '@' needles also removed, so only
    # the B1/B2 fixtures can catch it.
    GM2b="$(mutant om7a "[ \"\$(url_host_of 'https://h.example/a@b.git')\" = h.example ] || blind \"host extractor: '@' in the path needle\"" ':' "$GM")"
    GM2c="$(mutant om7b "[ \"\$(url_host_of 'ssh://u@v@h.example/a.git')\" = h.example ] || blind \"host extractor: '@' in the userinfo needle\"" ':' "$GM2b")"
    if built OM7b "$GM2c"; then killed "OM7b first-'@' extraction, no '@' needles (GG1, installer/grammar agreement)" "$GM2c" "$GG1F" 0; fi
fi
GM="$(mutant om8 'h="${raw%.}"' 'h="$raw"')"
built OM8 "$GM" && killed "OM8 trailing dot kept (B3h)" "$GM" "$B3H" 1
GM="$(mutant om9 '[[ "$h" == *".$x" ]] && return 0' ':')"
built OM9 "$GM" && killed "OM9 suffix match removed (B4h)" "$GM" "$B4H" 1
GM="$(mutant om10 'is_ex_remote "$(remote_base_for_host "$raw")" && return 0' ':')"
built OM10 "$GM" && killed "OM10 installer remote-name check removed (B6)" "$GM" "$TMP/b6" 1
GM="$(mutant om11 'set -uo pipefail; unset UPSTREAMABLE_REPOSITORY;' 'unset UPSTREAMABLE_REPOSITORY;')"
built OM11 "$GM" && killed "OM11 recipe sourced without set -u (R3)" "$GM" "$R3F" 1
# NEW-6: the recipe runner cannot start bash -> BLIND naming the runner,
# never a FAIL blaming the recipe.
GM="$(mutant om12 'RECIPE_PATH=/usr/bin:/bin' 'RECIPE_PATH=/nonexistent')"
if built OM12 "$GM"; then
    bash "$GM" --root "$REPO" >"$TMP/out" 2>&1; rc=$?
    if [ "$rc" = 2 ] && grep -q 'recipe runner' "$TMP/out" && ! grep -q '^❌ FAIL C1' "$TMP/out"; then
        ok "OM12 no bash for the recipe runner -> BLIND naming the runner (rc $rc)"
    else bad "OM12 no bash for the recipe runner: rc $rc, want 2 with a 'recipe runner' BLIND and no C1 FAIL"; sed 's/^/     | /' "$TMP/out" | head -8; fi
fi

# ── reviewer mutants RM1..RM13 (follow-ups review r1, R1-2), verbatim ──────
# Each is built from the reviewer's exact anchor and replacement and run on a
# witness fixture with the real gate's exact expected rc (killed ... WANT).
GM="$(mutant rm1 '        is_ex_remote "$name" && fail "C3 forge_branch_protect built-in target named $name"
' '')"
built RM1 "$GM" && killed "RM1 C3 name check removed (N0)" "$GM" "$N0F" 1
GM="$(mutant rm2 'is_ex_url_host(){
    local raw="$1" h x' 'is_ex_url_host(){ return 0
    local raw="$1" h x')"
built RM2 "$GM" && killed "RM2 matcher always matches (G1)" "$GM" "$REPO" 0
GM="$(mutant rm3 'key="${key//[[:space:]]/}"; ' '')"
F="$(mkfix rm3w)"; sed -i 's/^PUSH_REMOTES=\(.*\)$/PUSH_REMOTES = \1/' "$F/config/release.conf"
built RM3 "$GM" && killed "RM3 C2 key blank-removal dropped ('PUSH_REMOTES = ...', golden-good)" "$GM" "$F" 0
GM="$(mutant rm4 '|| { fail "C2 release.conf TARGET $plat has an empty api-base and no known default host"; continue; }' '|| continue')"
F="$(mkfix rm4w)"; echo 'TARGET=frobnicate||x/y|X_TOKEN' >> "$F/config/release.conf"
built RM4 "$GM" && killed "RM4 unknown platform with an empty api-base skipped" "$GM" "$F" 1
GM="$(mutant rm5 '[ -n "$url" ] || { fail "C1 $(basename "$f") declares no UPSTREAMABLE_REPOSITORY"; continue; }' '[ -n "$url" ] || continue')"
F="$(mkfix rm5w)"; printf ': # a recipe that declares nothing\n' > "$F/upstreams/zz.sh"
built RM5 "$GM" && killed "RM5 recipe with no UPSTREAMABLE_REPOSITORY skipped" "$GM" "$F" 1
GM="$(mutant rm6 '[ "$n" -gt 0 ] || blind "C1 recipe directory $UPD parsed to zero declared URLs"' ':')"
F="$(mkfix rm6w)"; mv -- "$F/upstreams" "$F/upstreams.moved"; mkdir "$F/upstreams"
built RM6 "$GM" && killed "RM6 zero-recipe BLIND removed (BLIND must not become PASS)" "$GM" "$F" 2
GM="$(mutant rm7 'EX_HOSTS+=("${v,,}")' 'EX_HOSTS+=("$v")')"
F="$(mkfix rm7w)"; sed -i 's/^EXCLUDED_HOST=codeberg.org/EXCLUDED_HOST=CODEBERG.ORG/; /^EXCLUDED_REMOTE=/d' "$F/config/own_mirror_policy.conf"; sq_recipe "$F" 'ssh://git@www.codeberg.org/H/c.git'
built RM7 "$GM" && killed "RM7 policy host not lower-cased" "$GM" "$F" 1
GM="$(mutant rm8 'grep -qiF "$h" "$DOC" || fail "C4 docs/forges_and_mirrors.md does not name excluded host $h"' ':')"
F="$(mkfix rm8w)"; python3 -I - "$F/docs/forges_and_mirrors.md" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(re.sub(r"codeberg\.org", "cb-host", s, flags=re.I))
PY
built RM8 "$GM" && killed "RM8 C4 host-name grep removed" "$GM" "$F" 1
GM="$(mutant rm9 'line="${line%%#*}"; line="$(trim "$line")"' 'line="$(trim "$line")"')"
F="$(mkfix rm9w)"; sed -i 's/^\(PUSH_REMOTES=.*\)$/\1   # codeberg was removed 2026-12-09/' "$F/config/release.conf"
built RM9 "$GM" && killed "RM9 C2 comment stripping removed (trailing comment names codeberg, golden-good)" "$GM" "$F" 0
GM="$(mutant rm10 '[[ "$h" == *".$x" ]] && return 0' '[[ "$h" == *"$x" ]] && return 0')"
built RM10 "$GM" && killed "RM10 suffix match without the dot (B5, golden-good)" "$GM" "$TMP/b5" 0
GM="$(mutant rm11 '[ "$t" -gt 0 ] || blind "C3 forge_branch_protect.sh --list printed zero targets"' ':')"
F="$(mkfix rm11w)"; sed -i 's#^TARGETS=(#TARGETS=(\n#; /^  "[a-z_0-9]*|/d' "$F/scripts/security/forge_branch_protect.sh"
built RM11 "$GM" && killed "RM11 C3 zero-target BLIND removed (BLIND must not become PASS)" "$GM" "$F" 2
GM="$(mutant rm12 '[ -d "$UPD" ] || UPD="$ROOT/Upstreams"' ':')"
F="$(mkfix rm12w)"; mv -- "$F/upstreams" "$F/Upstreams"; printf 'export UPSTREAMABLE_REPOSITORY="ssh://git@codeberg.org/H/c.git"\n' > "$F/Upstreams/zz.sh"
built RM12 "$GM" && killed "RM12 legacy Upstreams/ fallback dropped" "$GM" "$F" 1
GM="$(mutant rm13 '                is_ex_url_host "$h" && fail "C2 release.conf TARGET $plat on excluded host $h"
' '')"
F="$(mkfix rm13w)"; echo 'TARGET=gitea|https://codeberg.org/api/v1|x/y|X_TOKEN' >> "$F/config/release.conf"
built RM13 "$GM" && killed "RM13 C2 TARGET host check removed (gitea TARGET on codeberg.org)" "$GM" "$F" 1

# ── reviewer mutants NM1..NM12 (follow-ups review r2, R2-2), verbatim ──────
# NM4's anchor (the C2 empty-host check) no longer exists: the api-base grammar
# never yields an empty host, so the check was unreachable and was removed; its
# witness is T8. NM12 ('/' allowed in the scp host) is equivalent: a host
# containing '/' can never match the DNS-label rule that follows it.
GM="$(mutant nm1 '[ "$ih" = "$h" ] || {' 'true || {')"
built NM1 "$GM" && killed "NM1 installer/grammar agreement check removed (DR1)" "$GM" "$DR1F" 1
GM="$(mutant nm2 '[ "$allnum" = 0 ] || {' 'true || {')"
built NM2 "$GM" && killed "NM2 IP-literal refusal disabled (U10)" "$GM" "$TMP/u10" 1
GM="$(mutant nm3 '[[ "$lab" =~ ^([0-9]+|0x[0-9a-f]*)$ ]] || allnum=0' '[[ "$lab" =~ ^[0-9]+$ ]] || allnum=0')"
built NM3 "$GM" && killed "NM3 hex labels not numeric (U16)" "$GM" "$TMP/u16" 1
built NM3 "$GM" && killed "NM3 hex labels not numeric (T9)" "$GM" "$TMP/t9" 1
GM="$(mutant nm5 '                if [ -z "$base" ]; then
                    base="$(default_base' '                [ "$plat" = codecommit ] && continue
                if [ -z "$base" ]; then
                    base="$(default_base')"
built NM5 "$GM" && killed "NM5 codecommit skip widened to any api-base (CC1)" "$GM" "$TMP/cc1" 1
GM="$(mutant nm6 '(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\.?$ ]]' '(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\.*$ ]]')"
built NM6 "$GM" && killed "NM6 any number of trailing dots (U18)" "$GM" "$TMP/u18" 1
GM="$(mutant nm7 'ssh|git+ssh|ssh+git|git|http|https) ;;' 'ssh|git+ssh|ssh+git|git|http|https|file) ;;')"
built NM7 "$GM" && killed "NM7 scheme allowlist adds file (U19)" "$GM" "$TMP/u19" 1
GM="$(mutant nm8 '[[ "$auth" =~ ^([A-Za-z0-9._~-]+@)?' '[[ "$auth" =~ ^([A-Za-z0-9._~:-]+@)?')"
built NM8 "$GM" && killed "NM8 ':' allowed in the userinfo (U20)" "$GM" "$TMP/u20" 1
GM="$(mutant nm9 '(:([0-9]{1,5}))?$ ]]' '(:([0-9]*))?$ ]]')"
built NM9 "$GM" && killed "NM9 port length unbounded (U17)" "$GM" "$TMP/u17" 1
GM="$(mutant nm10 '[ "$lrc" -eq 0 ] || blind' 'true || blind')"
built NM10 "$GM" && killed "NM10 C3 --list exit-status BLIND removed (C3P)" "$GM" "$TMP/c3p" 2
GM="$(mutant nm11 '[[ "$n" == "$r"_* ]] && return 0;' '')"
built NM11 "$GM" && killed "NM11 is_ex_remote collision form removed (N2)" "$GM" "$TMP/n2" 1
# AM1 (own): C2 judged with the recipe grammar instead of the api-base grammar.
GM="$(mutant am1 'h="$(api_checked_host "$base")" || { fail "C2' 'h="$(url_checked_host "$base")" || { fail "C2')"
built AM1 "$GM" && killed "AM1 C2 api-base read with the recipe grammar (T10)" "$GM" "$TMP/t10" 1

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
# is run verbatim under `bash` and under `bash -e` on eight layouts (follow-ups
# review r1, R1-4); it must exit 0, leave no remote or push URL whose HOST is
# codeberg.org (or a subdomain, any case) and keep every other URL. CHANGELOG.md
# must carry the same block verbatim.
blk="$(awk '/^## Existing checkouts/{s=1} s&&/^```bash/{c=1;next} c&&/^```/{exit} c{print}' "$REPO/docs/forges_and_mirrors.md")"
[ -n "$blk" ] || bad "D0 no bash block under '## Existing checkouts' in docs/forges_and_mirrors.md"
CB='ssh://git@codeberg.org/HelixDevelopment/constitution.git'; GH='git@github.com:HelixDevelopment/HelixConstitution.git'
GL='git@gitlab.com:helixdevelopment1/helixconstitution.git'
CBHOST='^([a-z][a-z0-9+.-]*://)?([^/@]*@)?([a-z0-9-]+\.)*codeberg\.org\.?([:/]|$)'
layout(){ # dir layout
    local r="$1"; git init -q "$r"
    case "$2" in
        L1) git -C "$r" remote add codeberg "$CB"; git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GH"; git -C "$r" remote set-url --add --push origin "$CB" ;;
        L2) git -C "$r" remote add codeberg 'git@codeberg.org:HelixDevelopment/constitution.git'; git -C "$r" remote add github "$GH" ;;
        L3) git -C "$r" remote add codeberg "$CB"; git -C "$r" remote add origin "$GH" ;;
        L4) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$CB" ;;
        L5) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GH"; git -C "$r" remote set-url --add --push origin 'ssh://git@CODEBERG.ORG/HelixDevelopment/constitution.git' ;;
        L6) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GH"; git -C "$r" remote set-url --add --push origin 'git@github.com:HelixDevelopment/codeberg.org.git' ;;
        L7) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GL"; git -C "$r" remote set-url --add --push origin 'https://www.codeberg.org/HelixDevelopment/constitution.git' ;;
        L8) git -C "$r" remote add codeberg_helixdevelopment "$CB"; git -C "$r" remote add github "$GH" ;;
        L9) git -C "$r" remote add mirror "$CB"; git -C "$r" remote set-url --add --push mirror "$GL" ;;
        L10) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add origin "$CB" ;;
        L11) git -C "$r" remote add cb2 'git@CodeBerg.Org:HelixDevelopment/constitution.git'; git -C "$r" remote add github "$GH" ;;
        L12) git -C "$r" remote add origin "$GH"; git -C "$r" remote set-url --add --push origin "$GH"; git -C "$r" remote set-url --add --push origin 'ssh://git@codeberg.org./HelixDevelopment/constitution.git' ;;
    esac; }
urls(){ local r="$1" n; for n in $(git -C "$r" remote); do git -C "$r" remote get-url --all "$n"; git -C "$r" remote get-url --all --push "$n"; done | sort -u; }
for shell in bash 'bash -e'; do
    for lay in L1 L2 L3 L4 L5 L6 L7 L8 L9 L10 L11 L12; do
        r="$TMP/remove_${lay}_${shell// /}"; layout "$r" "$lay"
        keep="$(urls "$r" | grep -viE "$CBHOST")"
        ( cd "$r" && $shell -c "$blk" ) >"$TMP/out" 2>&1; rc=$?
        left="$(urls "$r" | grep -ciE "$CBHOST")"
        lost=""; while IFS= read -r k; do [ -z "$k" ] || urls "$r" | grep -qxF -- "$k" || lost="$lost $k"; done <<< "$keep"
        if [ "$rc" = 0 ] && [ "$left" = 0 ] && [ -z "$lost" ]; then
            ok "D1 documented removal ($shell) on layout $lay: rc 0, no Codeberg URL left, every other URL kept"
        else bad "D1 documented removal ($shell) on layout $lay: rc $rc, Codeberg URLs left $left, lost:${lost:- none}"; sed 's/^/     | /' "$TMP/out" | head -5; fi
    done
done
if [ -n "$blk" ] && python3 -I -c 'import sys; sys.exit(0 if sys.argv[2] in open(sys.argv[1]).read() else 1)' "$REPO/CHANGELOG.md" "$blk"; then
    ok "D2 CHANGELOG.md carries the removal block verbatim"
else bad "D2 CHANGELOG.md lacks the removal block of docs/forges_and_mirrors.md verbatim"; fi

echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
